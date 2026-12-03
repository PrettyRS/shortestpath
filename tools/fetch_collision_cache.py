#!/usr/bin/env python3
"""Fetch only the RuneScape live map and location-config JS5 indexes from OpenRS2."""

import argparse
import bz2
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import closing
from dataclasses import dataclass
from datetime import datetime
import hashlib
import json
import lzma
import os
from pathlib import Path
import sqlite3
import struct
import tempfile
from urllib.parse import quote
from urllib.request import urlopen
import zlib


BASE_URL = "https://archive.openrs2.org"
INDEXES = (5, 16)
TIMEOUT = 30
MAX_REFERENCE_SIZE = 64 * 1024 * 1024


def _get(url: str) -> bytes:
    with urlopen(url, timeout=TIMEOUT) as response:
        return response.read()


def _signed32(value: int) -> int:
    return value - 0x100000000 if value & 0x80000000 else value


@dataclass(frozen=True, slots=True)
class GroupReference:
    crc: int
    version: int
    children: tuple[int, ...]


def _container_length(data: bytes) -> tuple[int, int, int]:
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


def _decompress_container(data: bytes, max_size: int) -> bytes:
    compression, header, decoded_size = _container_length(data)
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


def _decompress_reference(data: bytes) -> bytes:
    return _decompress_container(data, MAX_REFERENCE_SIZE)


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


def _reference_groups(data: bytes) -> dict[int, GroupReference]:
    reader = _Reader(_decompress_reference(data))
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


def _timestamp(value: object) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else None


def _eligible(cache: dict) -> bool:
    return (
        cache.get("scope") == "runescape"
        and cache.get("game") == "runescape"
        and cache.get("environment") == "live"
        and cache.get("language") == "en"
        and "Jagex" in cache.get("sources", ())
        and _timestamp(cache.get("timestamp")) is not None
        and all(
            isinstance(cache.get(key), int) and not isinstance(cache[key], bool) and cache[key] > 0
            for key in ("indexes", "groups")
        )
        and cache.get("valid_indexes") == cache["indexes"]
        and cache.get("valid_groups") == cache["groups"]
    )


def _select_cache(catalog: list[dict], cache_id: int | None) -> dict:
    if cache_id is not None:
        matches = [cache for cache in catalog if cache.get("id") == cache_id]
        if not matches or not _eligible(matches[0]):
            raise ValueError(f"cache {cache_id} is not a complete Jagex RuneScape live/en cache")
        return matches[0]
    candidates = [cache for cache in catalog if _eligible(cache)]
    if not candidates:
        raise ValueError("no complete Jagex RuneScape live/en cache in OpenRS2 catalog")
    return max(candidates, key=lambda cache: (_timestamp(cache["timestamp"]), cache["id"]))


def _native_layout(payload: bytes, children: tuple[int, ...]) -> bool:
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


def _native_group(data: bytes, children: tuple[int, ...]) -> bytes:
    if not children:
        raise ValueError("JS5 group has no children")
    compression, _, _ = _container_length(data)
    if compression == -1:
        raise ValueError("expected wire JS5 group, not native ZLB")
    decoded = _decompress_container(data, MAX_REFERENCE_SIZE)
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


def _valid_group(data: bytes, digest: str, children: tuple[int, ...]) -> bool:
    if not isinstance(data, bytes) or hashlib.sha256(data).hexdigest() != digest:
        return False
    try:
        if not data.startswith(b"ZLB\x01"):
            return False
        payload = _decompress_container(data, MAX_REFERENCE_SIZE + 1 + 4 * (len(children) + 1))
    except ValueError:
        return False
    return _native_layout(payload, children)


def _fetch_group(index: int, group_id: int, group: GroupReference) -> tuple[int, bytes]:
    url = (f"{BASE_URL}/caches/runescape/archives/{index}/groups/{group_id}"
           f"/versions/{group.version}/checksums/{group.crc}.dat")
    payload = _get(url)
    if _signed32(zlib.crc32(payload)) != group.crc:
        raise ValueError(f"CRC mismatch for JS5 index {index} group {group_id}")
    return group_id, _native_group(payload, group.children)


def _populate_index(index: int, reference: bytes, groups: dict[int, GroupReference],
                    destination: Path, previous: Path) -> None:
    with closing(sqlite3.connect(destination)) as target:
        target.execute("PRAGMA user_version=2")
        target.execute("CREATE TABLE cache_index (DATA BLOB)")
        target.execute("CREATE TABLE cache (KEY INTEGER PRIMARY KEY, DATA BLOB, CRC INTEGER, VERSION INTEGER, DATA_SHA256 TEXT NOT NULL)")
        decoded_reference = _decompress_reference(reference)
        native_reference = b"ZLB\x01" + struct.pack(">I", len(decoded_reference))
        target.execute("INSERT INTO cache_index (DATA) VALUES (?)",
                       (native_reference + zlib.compress(decoded_reference),))
        old = None
        if previous.is_file():
            candidate = sqlite3.connect(f"file:{quote(str(previous.resolve()))}?mode=ro", uri=True)
            if candidate.execute("PRAGMA user_version").fetchone()[0] == 2 and {
                "KEY", "DATA", "CRC", "VERSION", "DATA_SHA256"
            } <= {column[1] for column in candidate.execute("PRAGMA table_info(cache)")}:
                old = candidate
            else:
                candidate.close()
        try:
            missing = []
            for group_id, group in groups.items():
                row = old.execute("SELECT DATA, CRC, VERSION, DATA_SHA256 FROM cache WHERE KEY=?", (group_id,)).fetchone() if old else None
                if row and row[1:3] == (group.crc + 1, group.version) and _valid_group(row[0], row[3], group.children):
                    target.execute("INSERT INTO cache VALUES (?, ?, ?, ?, ?)",
                                   (group_id, row[0], group.crc + 1, group.version, row[3]))
                else:
                    missing.append((group_id, group))
            with ThreadPoolExecutor(max_workers=4) as pool:
                remaining = iter(missing)
                pending = set()
                for _ in range(4):
                    item = next(remaining, None)
                    if item is not None:
                        pending.add(pool.submit(_fetch_group, index, *item))
                while pending:
                    future = next(as_completed(pending))
                    pending.remove(future)
                    group_id, data = future.result()
                    group = groups[group_id]
                    target.execute("INSERT INTO cache VALUES (?, ?, ?, ?, ?)",
                                   (group_id, data, group.crc + 1, group.version,
                                    hashlib.sha256(data).hexdigest()))
                    item = next(remaining, None)
                    if item is not None:
                        pending.add(pool.submit(_fetch_group, index, *item))
            target.commit()
        finally:
            if old:
                old.close()


def fetch_cache(output: Path, cache_id: int | None = None) -> dict:
    """Fetch selected JS5 indexes into `output`, retaining existing files on download failure."""
    catalog_url = f"{BASE_URL}/caches.json"
    cache = _select_cache(json.loads(_get(catalog_url)), cache_id)
    selected_id = cache["id"]
    cache_url = f"{BASE_URL}/caches/runescape/{selected_id}"
    references = {}
    groups_by_index = {}
    for index in INDEXES:
        reference = _get(f"{cache_url}/archives/255/groups/{index}.dat")
        references[index] = reference
        groups_by_index[index] = _reference_groups(reference)
    metadata = {
        "id": selected_id,
        "timestamp": cache["timestamp"],
        "builds": cache["builds"],
        "catalog_url": catalog_url,
        "cache_url": cache_url,
        "formatVersion": 2,
        "completeness": {
            "indexes": cache["indexes"],
            "validIndexes": cache["valid_indexes"],
            "groups": cache["groups"],
            "validGroups": cache["valid_groups"],
        },
        "indexGroupCounts": {str(index): len(groups_by_index[index]) for index in INDEXES},
        "referenceSHA256": {str(index): hashlib.sha256(references[index]).hexdigest()
                            for index in INDEXES},
    }
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".collision-cache-", dir=output) as temp:
        staging = Path(temp)
        for index in INDEXES:
            filename = f"js5-{index}.jcache"
            _populate_index(index, references[index], groups_by_index[index],
                            staging / filename, output / filename)
        staged_metadata = staging / "cache-source.json"
        staged_metadata.write_text(json.dumps(metadata, indent=2) + "\n")
        for index in INDEXES:
            filename = f"js5-{index}.jcache"
            os.replace(staging / filename, output / filename)
        os.replace(staged_metadata, output / "cache-source.json")
    return metadata


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--cache-id", type=int)
    args = parser.parse_args()
    print(json.dumps(fetch_cache(args.output, args.cache_id), indent=2))


if __name__ == "__main__":
    main()
