#!/usr/bin/env python3
"""Convert complete rs3cache terrain/location exports into lossless grouped Lua."""

import argparse
from dataclasses import dataclass, field
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import tarfile
import tempfile

from collision_codec import decode_runs, encode_plane, read_groups
from collision_objects import add_location
from fetch_collision_cache import _reference_groups


ROOT = Path(__file__).resolve().parents[1]
EXPORTER_REVISION = "d96a12b06b775a1a9461f357a45b5349d5c59073"
GENERATED_SHARD = re.compile(r"(?:\d+|\d+_\d+)\.lua")


@dataclass
class Plane:
    base: bytearray = field(default_factory=lambda: bytearray(4096))
    corners: bytearray | None = None


def terrain_planes(tiles):
    if tiles["dim"] != [4, 64, 64] or len(tiles["data"]) != 16384:
        raise ValueError("expected a complete 4 x 64 x 64 tile array")
    planes = [Plane() for _ in range(4)]
    data = tiles["data"]
    for index, tile in enumerate(data):
        if not (tile.get("settings") or 0) & 1:
            continue
        plane, local_index = divmod(index, 4096)
        bridge = (data[4096 + local_index].get("settings") or 0) & 2
        effective_plane = plane - bool(bridge)
        if effective_plane >= 0:
            planes[effective_plane].base[local_index] |= 32
    return planes


def square_key(path):
    if not re.fullmatch(r"\d+_\d+", path.stem):
        raise ValueError(f"invalid mapsquare filename: {path.name}")
    x, z = map(int, path.stem.split("_"))
    if not (0 <= x < 128 and 0 <= z < 256):
        raise ValueError(f"mapsquare out of world bounds: {path.name}")
    return x, z


def load_squares(export):
    squares = {}
    for path in sorted((export / "tiles").glob("*.json")):
        key = square_key(path)
        if key in squares:
            raise ValueError(f"duplicate terrain export: {path.name}")
        with path.open() as source:
            squares[key] = terrain_planes(json.load(source))
    if not squares:
        raise ValueError("no rs3cache tile exports found")
    return squares


def add_objects(export, squares):
    with (export / "location_configs.json").open() as source:
        rows = json.load(source)
    configs = {row["id"]: row for row in rows}
    if len(configs) != len(rows):
        raise ValueError("duplicate location config ID")

    def mark(x, z, plane, flags):
        square = squares.get((x // 64, z // 64))
        # A cross-square footprint must never manufacture terrain coverage.
        if square is not None:
            target = square[plane]
            index = (x % 64) * 64 + z % 64
            target.base[index] |= flags & 31
            if flags >> 5:
                if target.corners is None:
                    target.corners = bytearray(4096)
                target.corners[index] |= (flags >> 5) & 15

    locations = export / "locations"
    if not locations.is_dir():
        raise ValueError("missing rs3cache locations_each export")
    count = 0
    for path in sorted(locations.glob("*.json")):
        key = square_key(path)
        if key not in squares:
            raise ValueError(f"locations have no terrain export: {path.name}")
        with path.open() as source:
            for location in json.load(source):
                if (location["i"], location["j"]) != key:
                    raise ValueError(f"location coordinates disagree with export: {path.name}")
                try:
                    config = configs[location["id"]]
                except KeyError as error:
                    raise ValueError(f"missing location config {location['id']}") from error
                add_location(location, config, mark)
                count += 1
    return count


def cache_index_data(cache, index):
    path = (cache / f"js5-{index}.jcache").resolve()
    connection = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)
    try:
        rows = connection.execute("SELECT DATA FROM cache_index").fetchall()
        if len(rows) != 1 or not isinstance(rows[0][0], bytes):
            raise ValueError(f"invalid cache_index DATA in {path}")
        return rows[0][0]
    finally:
        connection.close()


def cache_index_hashes(cache):
    return {index: hashlib.sha256(cache_index_data(cache, index)).hexdigest() for index in (5, 16)}


def terrain_membership(cache):
    groups = _reference_groups(cache_index_data(cache, 5))
    squares = set()
    for group_id, reference in groups.items():
        if not 0 <= group_id < 128 * 256:
            raise ValueError(f"mapsquare group ID out of bounds: {group_id}")
        if 3 in reference.children:
            squares.add((group_id & 127, group_id >> 7))
    if not squares:
        raise ValueError("index 5 has no referenced terrain")
    return squares


def old_coverage(output):
    manifest = output / "manifest.lua"
    if manifest.is_file() and re.search(rb"\bversion=4\b", manifest.read_bytes()):
        return set(read_groups(output))
    files = [(path.name, path.read_bytes()) for path in output.glob("*.lua") if path.stem.isdigit()]
    reference = output.with_name(output.name + "-reference.tar.xz")
    if reference.is_file():
        with tarfile.open(reference, "r:xz") as archive:
            for member in archive:
                if member.isfile() and re.fullmatch(r"\d+\.lua", member.name):
                    files.append((member.name, archive.extractfile(member).read()))
    # Migration reads identities only, never tries to restore discarded flags.
    return {
        (int(Path(name).stem), int(z))
        for name, content in files
        for z in re.findall(rb"\[(\d+)\]=\{\[0\]", content)
    }


def source_manifest(squares, hashes, generated, source_metadata=None):
    digests = ",".join(f'[{index}]="{digest}"' for index, digest in sorted(hashes.items()))
    patch_hash = hashlib.sha256((ROOT / "tools/rs3cache-current-configs.patch").read_bytes()).hexdigest()
    source = ""
    if source_metadata is not None:
        source = (f',sourceCacheId={int(source_metadata["id"])},'
                  f'sourceTimestamp={json.dumps(source_metadata["timestamp"])}')
    return (
        f'return {{version=4,mapSquareCount={len(squares)},encoding="base64url-rle6",'
        f'sharding="4x4",source="rs3cache",generatedAt="{generated}",'
        f'exporterRevision="{EXPORTER_REVISION}",exporterPatchSHA256="{patch_hash}",'
        f'sourceIndexSHA256={{{digests}}}{source}}}\n'
    ).encode("utf-8")


def generated_at(manifest):
    match = re.search(rb'generatedAt="([^"]+)"', manifest)
    return match.group(1).decode("ascii") if match else None


def group_files(squares):
    groups = {}
    for (sx, sz), planes in sorted(squares.items()):
        if not (0 <= sx < 128 and 0 <= sz < 256) or len(planes) != 4:
            raise ValueError("invalid mapsquare dimensions")
        encoded = [encode_plane(plane) for plane in planes]
        fields = [base for base, _ in encoded]
        if any(corners for _, corners in encoded):
            fields.extend(corners for _, corners in encoded)
        groups.setdefault((sx // 4, sz // 4), []).append(
            ((sx % 4) * 4 + sz % 4, fields))
    return {
        f"{gx}_{gz}.lua": ("return {" + ",".join(
            f"[{key}]={{{','.join(json.dumps(value) for value in fields)}}}"
            for key, fields in sorted(entries)) + "}\n").encode("ascii")
        for (gx, gz), entries in sorted(groups.items())
    }


def publish(squares, hashes, output, source_metadata=None):
    files = group_files(squares)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="collision-stage-", dir=output.parent) as name:
        stage = Path(name)
        for filename, content in files.items():
            (stage / filename).write_bytes(content)
        decoded = read_groups(stage)
        if set(decoded) != set(squares):
            raise ValueError("collision round-trip membership mismatch")
        zero = bytes(4096)
        for key, planes in squares.items():
            fields = decoded[key]
            for level, plane in enumerate(planes):
                if decode_runs(fields[level]) != plane.base:
                    raise ValueError(f"collision base round-trip mismatch: {key}/{level}")
                corners = decode_runs(fields[4 + level], 15) if len(fields) == 8 else zero
                if corners != (plane.corners if plane.corners is not None else zero):
                    raise ValueError(f"collision corner round-trip mismatch: {key}/{level}")
        changed = {
            filename: content for filename, content in files.items()
            if not (output / filename).is_file() or (output / filename).read_bytes() != content
        }
        removed = [path for path in output.glob("*.lua")
                   if GENERATED_SHARD.fullmatch(path.name) and path.name not in files]
        manifest_path = output / "manifest.lua"
        old_manifest = manifest_path.read_bytes() if manifest_path.is_file() else b""
        old_generated = generated_at(old_manifest)
        if (changed or removed or old_generated is None
                or old_manifest != source_manifest(squares, hashes, old_generated, source_metadata)):
            generated = datetime.now(timezone.utc).isoformat(timespec="microseconds")
            (stage / "manifest.lua").write_bytes(source_manifest(squares, hashes, generated, source_metadata))
            output.mkdir(parents=True, exist_ok=True)
            for filename in changed:
                (stage / filename).replace(output / filename)
            for path in removed:
                path.unlink()
            (stage / "manifest.lua").replace(manifest_path)
    print(f"Collision Lua bytes: {sum(len(content) for content in files.values()) + manifest_path.stat().st_size:,}.")


def update(export, cache, output, expected_hashes=None, allow_removed_mapsquares=False, source_metadata=None):
    if not (export / "location_configs.json").is_file():
        raise ValueError("missing location_configs.json; the rs3cache export must finish successfully")
    before = cache_index_hashes(cache)
    if expected_hashes is not None and before != expected_hashes:
        raise ValueError("cache indexes changed since the export started; export again from a stable cache")
    previous = old_coverage(output)
    squares = load_squares(export)
    current = set(squares)
    required = terrain_membership(cache)
    if current != required:
        raise ValueError(f"terrain export disagrees with index 5: {len(required - current)} missing, "
                         f"{len(current - required)} unexpected mapsquares")
    missing = previous - current
    old_manifest = output / "manifest.lua"
    old_count = None
    if old_manifest.is_file():
        match = re.search(rb"\breferenceMapSquareCount=(\d+)", old_manifest.read_bytes())
        old_count = int(match[1]) if match else None
    if not allow_removed_mapsquares and (missing or (old_count is not None and len(current) < old_count)):
        raise ValueError(f"{len(missing)} mapsquares missing or coverage below old reference count; "
                         "use --allow-removed-mapsquares to publish intentional removals")
    location_count = add_objects(export, squares)
    if cache_index_hashes(cache) != before:
        raise ValueError("cache indexes changed during generation; export again from a stable cache")
    publish(squares, before, output, source_metadata=source_metadata)
    print(f"Generated {len(squares)} mapsquares from {location_count} locations.")
    print(f"Coverage: {len(current - previous)} added, {len(missing)} removed.")
    return {"mapSquares": len(squares), "added": len(current - previous), "removed": len(missing)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--export", type=Path, required=True, help="directory containing successful rs3cache dumps")
    parser.add_argument("--cache", type=Path, required=True, help="cache used for exports")
    parser.add_argument("--output", type=Path, default=Path("data/generated/collision"))
    parser.add_argument("--allow-removed-mapsquares", action="store_true", help="permit removal of existing coverage")
    args = parser.parse_args()
    update(args.export, args.cache, args.output, allow_removed_mapsquares=args.allow_removed_mapsquares)


if __name__ == "__main__":
    main()
