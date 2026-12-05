"""Wire-format fixtures shared by cache, importer and refresh tests."""

import bz2
import gzip
import lzma
from pathlib import Path
import struct
import sys
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import js5


def signed_crc(data):
    crc = zlib.crc32(data)
    return crc - 0x100000000 if crc & 0x80000000 else crc


def container(data, compression=0):
    if compression == 0:
        return b"\x00" + struct.pack(">I", len(data)) + data
    if compression == 1:
        encoded = bz2.compress(data, compresslevel=1)[4:]
    elif compression == 2:
        encoded = gzip.compress(data, mtime=0)
    elif compression == 3:
        alone = lzma.compress(data, format=lzma.FORMAT_ALONE)
        encoded = alone[:5] + alone[13:]
    else:
        raise ValueError(compression)
    return bytes([compression]) + struct.pack(">II", len(encoded), len(data)) + encoded


def native(data):
    return b"ZLB\x01" + struct.pack(">I", len(data)) + zlib.compress(data)


def striped(*stripes):
    """Create a wire-format multi-child payload from each stripe's child segments."""
    data = bytearray()
    table = bytearray()
    for parts in stripes:
        previous = 0
        for part in parts:
            data += part
            table += struct.pack(">i", len(part) - previous)
            previous = len(part)
    return bytes(data + table + bytes([len(stripes)]))


def native_files(encoded, count):
    payload = js5.decompress_container(encoded, js5.MAX_REFERENCE_SIZE)
    offsets = struct.unpack_from(f">{count + 1}i", payload, 1)
    return tuple(payload[start:end] for start, end in zip(offsets, offsets[1:]))


def smart32(number):
    return struct.pack(">I", number | 0x80000000) if number >= 0x7FFF else struct.pack(">H", number)


def reference(entries, protocol=7, flags=0, compression=0):
    """Build a real JS5 reference from (group ID, container, version, child IDs)."""
    number = smart32 if protocol == 7 else lambda value: struct.pack(">H", value)
    raw = bytearray([protocol])
    if protocol >= 6:
        raw += struct.pack(">i", 32)
    raw.append(flags)
    raw += number(len(entries))
    previous = 0
    for group_id, _, _, _ in entries:
        raw += number(group_id - previous)
        previous = group_id
    if flags & 1:
        raw += b"\x12\x34\x56\x78" * len(entries)
    for _, payload, _, _ in entries:
        raw += struct.pack(">i", signed_crc(payload))
    if flags & 8:
        raw += struct.pack(">i", -42) * len(entries)
    if flags & 2:
        raw += bytes(range(64)) * len(entries)
    if flags & 4:
        raw += struct.pack(">II", 128, 256) * len(entries)
    for _, _, version, _ in entries:
        raw += struct.pack(">i", version)
    for _, _, _, children in entries:
        raw += number(len(children))
    for _, _, _, children in entries:
        previous = 0
        for child_id in children:
            raw += number(child_id - previous)
            previous = child_id
    if flags & 1:
        raw += b"\x87\x65\x43\x21" * sum(len(children) for _, _, _, children in entries)
    return container(bytes(raw), compression)


def catalog_entry(cache_id, timestamp="2026-12-01T12:00:00Z", **changes):
    item = {
        "id": cache_id,
        "scope": "runescape",
        "game": "runescape",
        "environment": "live",
        "language": "en",
        "sources": ["Jagex"],
        "timestamp": timestamp,
        "builds": [{"major": 952, "minor": 1}],
        "indexes": 68,
        "valid_indexes": 68,
        "groups": 450,
        "valid_groups": 450,
    }
    item.update(changes)
    return item
