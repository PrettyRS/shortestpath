#!/usr/bin/env python3
"""Fetch only the RuneScape live map and location-config JS5 indexes from OpenRS2."""

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import closing
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import struct
import tempfile
from urllib.parse import quote
from urllib.request import urlopen
import zlib

import js5


BASE_URL = "https://archive.openrs2.org"
INDEXES = (5, 16)
TIMEOUT = 30


def _get(url: str) -> bytes:
    with urlopen(url, timeout=TIMEOUT) as response:
        return response.read()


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


def _valid_group(data: bytes, digest: str, children: tuple[int, ...]) -> bool:
    if not isinstance(data, bytes) or hashlib.sha256(data).hexdigest() != digest:
        return False
    try:
        if not data.startswith(b"ZLB\x01"):
            return False
        payload = js5.decompress_container(data, js5.MAX_REFERENCE_SIZE + 1 + 4 * (len(children) + 1))
    except ValueError:
        return False
    return js5.native_layout(payload, children)


def _fetch_group(index: int, group_id: int, group: js5.GroupReference) -> tuple[int, bytes]:
    url = (f"{BASE_URL}/caches/runescape/archives/{index}/groups/{group_id}"
           f"/versions/{group.version}/checksums/{group.crc}.dat")
    payload = _get(url)
    if js5.signed32(zlib.crc32(payload)) != group.crc:
        raise ValueError(f"CRC mismatch for JS5 index {index} group {group_id}")
    return group_id, js5.native_group(payload, group.children)


def _populate_index(index: int, reference: bytes, groups: dict[int, js5.GroupReference],
                    destination: Path, previous: Path) -> None:
    with closing(sqlite3.connect(destination)) as target:
        target.execute("PRAGMA user_version=2")
        target.execute("CREATE TABLE cache_index (DATA BLOB)")
        target.execute("CREATE TABLE cache (KEY INTEGER PRIMARY KEY, DATA BLOB, CRC INTEGER, VERSION INTEGER, DATA_SHA256 TEXT NOT NULL)")
        decoded_reference = js5.decompress_reference(reference)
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
        groups_by_index[index] = js5.reference_groups(reference)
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
