"""Decode JS5 references, containers and native archive groups."""

import bz2
from dataclasses import dataclass
import lzma
import struct
import zlib


MAX_REFERENCE_SIZE = 64 * 1024 * 1024


def signed32(value: int) -> int:
    return value - 0x100000000 if value & 0x80000000 else value


@dataclass(frozen=True, slots=True)
class GroupReference:
    crc: int
    version: int
    children: tuple[int, ...]


def container_length(data: bytes) -> tuple[int, int, int]:
    if data[:4] == b"ZLB\x01":
        if len(data) < 8:
            raise ValueError("truncated native ZLB container")
        return -1, 8, struct.unpack_from(">I", data, 4)[0]
    if len(data) < 5 or data[0] not in (0, 1, 2, 3):
        raise ValueError("unsupported or truncated JS5 container")
    compression = data[0]
    compressed_size = struct.unpack_from(">I", data, 1)[0]
    header = 5 if compression == 0 else 9
    if len(data) < header or len(data) != header + compressed_size:
        raise ValueError("JS5 container length does not match header")
    decoded_size = compressed_size if compression == 0 else struct.unpack_from(">I", data, 5)[0]
    return compression, header, decoded_size


def decompress_container(data: bytes, max_size: int) -> bytes:
    compression, header, decoded_size = container_length(data)
    if decoded_size > max_size:
        raise ValueError("JS5 container exceeds decoded size limit")
    if compression == 0:
        return data[header:]
    compressed = data[header:]
    try:
        if compression == 1:
            decoder = bz2.BZ2Decompressor()
            decoded = decoder.decompress(b"BZh1" + compressed, max_length=decoded_size + 1)
            valid = decoder.eof and not decoder.unused_data
        elif compression == 3:
            if len(compressed) < 5:
                raise ValueError("truncated LZMA properties")
            decoder = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE)
            framed = compressed[:5] + decoded_size.to_bytes(8, "little") + compressed[5:]
            decoded = decoder.decompress(framed, max_length=decoded_size + 1)
            valid = decoder.eof and not decoder.unused_data
        else:
            decoder = zlib.decompressobj(wbits=31 if compression == 2 else zlib.MAX_WBITS)
            decoded = decoder.decompress(compressed, decoded_size + 1)
            valid = decoder.eof and not decoder.unused_data and not decoder.unconsumed_tail
    except (OSError, EOFError, ValueError, zlib.error, lzma.LZMAError) as error:
        raise ValueError("invalid compressed JS5 container") from error
    if not valid or len(decoded) != decoded_size:
        raise ValueError("incomplete, trailing or incorrectly sized JS5 container")
    return decoded


def decompress_reference(data: bytes) -> bytes:
    return decompress_container(data, MAX_REFERENCE_SIZE)


class _Reader:
    def __init__(self, data: bytes):
        self.data = memoryview(data)
        self.pos = 0

    def take(self, size: int) -> memoryview:
        end = self.pos + size
        if end > len(self.data):
            raise ValueError("truncated JS5 reference")
        result = self.data[self.pos:end]
        self.pos = end
        return result

    def number(self, size: int, signed: bool = False) -> int:
        return int.from_bytes(self.take(size), "big", signed=signed)

    def smart32(self) -> int:
        if self.pos >= len(self.data):
            raise ValueError("truncated JS5 smart32")
        if self.data[self.pos] & 0x80:
            return self.number(4) & 0x7FFFFFFF
        value = self.number(2)
        if value == 0x7FFF:
            raise ValueError("null JS5 smart32")
        return value


def reference_groups(data: bytes) -> dict[int, GroupReference]:
    reader = _Reader(decompress_reference(data))
    protocol = reader.number(1)
    if protocol not in (5, 6, 7):
        raise ValueError(f"unsupported JS5 reference protocol {protocol}")
    if protocol >= 6:
        reader.number(4)  # index revision
    flags = reader.number(1)
    if flags & ~15:
        raise ValueError(f"unsupported JS5 reference flags {flags}")
    count = reader.smart32() if protocol == 7 else reader.number(2)
    if not count or count > (len(reader.data) - reader.pos) // 2:
        raise ValueError("empty or invalid JS5 reference group count")

    def group_number() -> int:
        return reader.smart32() if protocol == 7 else reader.number(2)

    ids = []
    previous = 0
    for _ in range(count):
        previous += group_number()
        if ids and previous <= ids[-1]:
            raise ValueError("duplicate JS5 group ID")
        ids.append(previous)
    if flags & 1:  # group name hashes
        reader.take(4 * count)
    crcs = [reader.number(4, signed=True) for _ in ids]
    if flags & 8:  # uncompressed group CRCs
        reader.take(4 * count)
    if flags & 2:  # Whirlpool digests
        reader.take(64 * count)
    if flags & 4:
        reader.take(8 * count)  # compressed and uncompressed sizes
    versions = [reader.number(4, signed=True) for _ in ids]
    child_counts = [group_number() for _ in ids]
    if sum(child_counts) > (len(reader.data) - reader.pos) // 2:
        raise ValueError("invalid JS5 child count")
    children = []
    for child_count in child_counts:
        if not child_count:
            raise ValueError("empty JS5 group")
        previous = 0
        child_ids = []
        for child in range(child_count):
            current = previous + group_number()
            if child and current <= previous:
                raise ValueError("duplicate JS5 child ID")
            child_ids.append(current)
            previous = current
        children.append(tuple(child_ids))
    if flags & 1:  # child name hashes follow the child-ID lists
        reader.take(4 * sum(child_counts))
    if reader.pos != len(reader.data):
        raise ValueError("unexpected trailing JS5 reference metadata")
    return {
        group_id: GroupReference(crc, version, child_ids)
        for group_id, crc, version, child_ids in zip(ids, crcs, versions, children)
    }


def native_layout(payload: bytes, children: tuple[int, ...]) -> bool:
    if not children:
        return False
    if len(children) == 1:
        return True
    header = 1 + 4 * (len(children) + 1)
    if len(payload) < header or payload[0] != 1:
        return False
    offsets = struct.unpack_from(f">{len(children) + 1}i", payload, 1)
    return offsets[0] == header and offsets[-1] == len(payload) and all(
        start <= end for start, end in zip(offsets, offsets[1:])
    )


def native_group(data: bytes, children: tuple[int, ...]) -> bytes:
    if not children:
        raise ValueError("JS5 group has no children")
    compression, _, _ = container_length(data)
    if compression == -1:
        raise ValueError("expected wire JS5 group, not native ZLB")
    decoded = decompress_container(data, MAX_REFERENCE_SIZE)
    if len(children) == 1:
        payload = decoded
    else:
        stripes = decoded[-1] if decoded else 0
        table_size = stripes * len(children) * 4
        table_start = len(decoded) - 1 - table_size
        if table_start < 0 or (not stripes and table_start != 0):
            raise ValueError("invalid JS5 stripe table")
        source = memoryview(decoded)
        segments = [[] for _ in children]
        offset = 0
        for stripe in range(stripes):
            cumulative = 0
            for child in range(len(children)):
                delta = struct.unpack_from(">i", decoded, table_start + 4 * (stripe * len(children) + child))[0]
                cumulative += delta
                if cumulative < 0 or offset + cumulative > table_start:
                    raise ValueError("invalid JS5 stripe length")
                segments[child].append(source[offset:offset + cumulative])
                offset += cumulative
        if offset != table_start:
            raise ValueError("JS5 stripe data does not match table")
        files = [b"".join(parts) for parts in segments]
        start = 1 + 4 * (len(children) + 1)
        offsets = [start]
        for child in files:
            start += len(child)
            if start > 0x7FFFFFFF:
                raise ValueError("native JS5 archive exceeds signed offset limit")
            offsets.append(start)
        payload = b"\x01" + struct.pack(f">{len(offsets)}i", *offsets) + b"".join(files)
    return b"ZLB\x01" + struct.pack(">I", len(payload)) + zlib.compress(payload)
