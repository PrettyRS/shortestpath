#!/usr/bin/env python3
"""Fetch only the RuneScape live map and location-config JS5 indexes from OpenRS2."""

import argparse
import bz2
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime
from contextlib import closing
import json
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


def _container_length(data: bytes) -> tuple[int, int, int]:
    if len(data) < 5 or data[0] not in (0, 1, 2):
        raise ValueError("unsupported or truncated JS5 container")
    compression = data[0]
    compressed_size = struct.unpack_from(">I", data, 1)[0]
    header = 5 if compression == 0 else 9
    if len(data) != header + compressed_size:
        raise ValueError("JS5 container length does not match header")
    decoded_size = compressed_size if compression == 0 else struct.unpack_from(">I", data, 5)[0]
    return compression, header, decoded_size


def _decompress_reference(data: bytes) -> bytes:
    compression, header, decoded_size = _container_length(data)
    if decoded_size > MAX_REFERENCE_SIZE:
        raise ValueError("JS5 reference is too large")
    if compression == 0:
        return data[header:]
    compressed = data[header:]
    try:
        if compression == 1:
            decoder = bz2.BZ2Decompressor()
            decoded = decoder.decompress(b"BZh1" + compressed, max_length=decoded_size + 1)
            if not decoder.eof or decoder.unused_data:
                raise ValueError("incomplete or trailing BZip2 data")
        else:
            decoder = zlib.decompressobj(wbits=31)
            decoded = decoder.decompress(compressed, decoded_size + 1)
            if not decoder.eof or decoder.unused_data or decoder.unconsumed_tail:
                raise ValueError("incomplete or trailing GZIP data")
    except (OSError, EOFError, zlib.error) as error:
        raise ValueError("invalid compressed JS5 reference") from error
    if len(decoded) != decoded_size:
        raise ValueError("JS5 reference decoded length does not match header")
    return decoded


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


def _reference_groups(data: bytes) -> dict[int, tuple[int, int]]:
    reader = _Reader(_decompress_reference(data))
    protocol = reader.number(1)
    if protocol not in (5, 6, 7):
        raise ValueError(f"unsupported JS5 reference protocol {protocol}")
    if protocol >= 6:
        reader.number(4)  # index revision
    flags = reader.number(1)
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
    for child_count in child_counts:
        previous = 0
        for child in range(child_count):
            current = previous + group_number()
            if child and current <= previous:
                raise ValueError("duplicate JS5 child ID")
            previous = current
    if flags & 1:  # child name hashes follow the child-ID lists
        reader.take(4 * sum(child_counts))
    if reader.pos != len(reader.data):
        raise ValueError("unexpected trailing JS5 reference metadata")
    return dict(zip(ids, zip(crcs, versions)))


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


def _valid_group(data: bytes, crc: int, version: int) -> bool:
    if not isinstance(data, bytes) or len(data) < 7 or data[-2:] != struct.pack(">H", version & 0xFFFF):
        return False
    try:
        _container_length(memoryview(data)[:-2])
    except ValueError:
        return False
    return _signed32(zlib.crc32(memoryview(data)[:-2])) == crc


def _fetch_group(index: int, group_id: int, crc: int, version: int) -> tuple[int, bytes]:
    url = (f"{BASE_URL}/caches/runescape/archives/{index}/groups/{group_id}"
           f"/versions/{version}/checksums/{crc}.dat")
    payload = _get(url)
    _container_length(payload)
    if _signed32(zlib.crc32(payload)) != crc:
        raise ValueError(f"CRC mismatch for JS5 index {index} group {group_id}")
    return group_id, payload + struct.pack(">H", version & 0xFFFF)


def _populate_index(index: int, reference: bytes, groups: dict[int, tuple[int, int]],
                    destination: Path, previous: Path) -> None:
    with closing(sqlite3.connect(destination)) as target:
        target.execute("CREATE TABLE cache_index (DATA BLOB)")
        target.execute("CREATE TABLE cache (KEY INTEGER PRIMARY KEY, DATA BLOB, CRC INTEGER, VERSION INTEGER)")
        target.execute("INSERT INTO cache_index (DATA) VALUES (?)", (reference + b"\0\0",))
        old = None
        if previous.is_file():
            old = sqlite3.connect(f"file:{quote(str(previous.resolve()))}?mode=ro", uri=True)
        try:
            missing = []
            for group_id, (crc, version) in groups.items():
                row = old.execute("SELECT DATA, CRC, VERSION FROM cache WHERE KEY=?", (group_id,)).fetchone() if old else None
                if row and row[1:] == (crc + 1, version) and _valid_group(row[0], crc, version):
                    target.execute("INSERT INTO cache VALUES (?, ?, ?, ?)", (group_id, row[0], crc + 1, version))
                else:
                    missing.append((group_id, crc, version))
            with ThreadPoolExecutor(max_workers=4) as pool:
                remaining = iter(missing)
                pending = set()
                for _ in range(4):
                    group = next(remaining, None)
                    if group is not None:
                        pending.add(pool.submit(_fetch_group, index, *group))
                while pending:
                    future = next(as_completed(pending))
                    pending.remove(future)
                    group_id, data = future.result()
                    crc, version = groups[group_id]
                    target.execute("INSERT INTO cache VALUES (?, ?, ?, ?)", (group_id, data, crc + 1, version))
                    next_group = next(remaining, None)
                    if next_group is not None:
                        pending.add(pool.submit(_fetch_group, index, *next_group))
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
