#!/usr/bin/env python3
"""Convert rs3 --dump tiles_each locations_each location_configs into Lua shards."""

import argparse
import base64
from dataclasses import dataclass, field
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import tempfile

from collision_objects import add_location
from collision_reachability import encode_retained, prune_squares
from collision_reference import archive_bytes, decode_squares, reference_files, reference_path


ROOT = Path(__file__).resolve().parents[1]


@dataclass
class Plane:
    nomove: set = field(default_factory=set)
    objects: dict = field(default_factory=dict)
    retained: int | None = None


def append_varint(output, value):
    if value < 0:
        raise ValueError("negative collision varint")
    while value >= 128:
        output.append((value & 127) | 128)
        value >>= 7
    output.append(value)


def encode_plane(plane):
    terrain = bytearray()
    previous = -1
    for index in sorted(plane.nomove):
        append_varint(terrain, index - previous)
        previous = index
    objects = bytearray()
    previous = -1
    for index, flags in sorted(plane.objects.items()):
        append_varint(objects, index - previous)
        append_varint(objects, flags)
        previous = index
    return base64.b64encode(terrain).decode("ascii"), base64.b64encode(objects).decode("ascii")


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
            planes[effective_plane].nomove.add(local_index)
    return planes


def square_key(path):
    x, z = map(int, path.stem.split("_"))
    if not (0 <= x < 200 and 0 <= z < 200):
        raise ValueError(f"mapsquare out of world bounds: {path.name}")
    return x, z


def load_squares(export):
    squares = {}
    for path in sorted((export / "tiles").glob("*_*.json")):
        with path.open() as source:
            squares[square_key(path)] = terrain_planes(json.load(source))
    if not squares:
        raise ValueError("no rs3cache tile exports found")
    return squares


def add_objects(export, squares):
    with (export / "location_configs.json").open() as source:
        configs = {row["id"]: row for row in json.load(source)}

    def mark(x, z, plane, flags):
        square = squares.get((x // 64, z // 64))
        # Never create apparently open mapsquares from objects crossing into
        # terrain that is not present in the cache export.
        if square is not None:
            objects = square[plane].objects
            index = (x % 64) * 64 + z % 64
            objects[index] = objects.get(index, 0) | flags

    locations = export / "locations"
    if not locations.is_dir():
        raise ValueError("missing rs3cache locations_each export")
    count = 0
    for path in sorted(locations.glob("*_*.json")):
        if square_key(path) not in squares:
            raise ValueError(f"locations have no terrain export: {path.name}")
        with path.open() as source:
            for location in json.load(source):
                add_location(location, configs[location["id"]], mark)
                count += 1
    return count


def shard_text(squares, x):
    rows = []
    for z in sorted(z for square_x, z in squares if square_x == x):
        planes = []
        for level, plane in enumerate(squares[(x, z)]):
            terrain, objects = encode_plane(plane)
            fields = [terrain, objects]
            if plane.retained is not None:
                fields.append(encode_retained(plane.retained))
            planes.append(f"[{level}]={{{','.join(json.dumps(value) for value in fields)}}}")
        rows.append(f"[{z}]={{{','.join(planes)}}}")
    return "return {" + ",".join(rows) + "}\n"


def cache_index_hashes(cache):
    digests = {}
    for index in (5, 16):
        path = (cache / f"js5-{index}.jcache").resolve()
        connection = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)
        try:
            data, = connection.execute("SELECT DATA FROM cache_index").fetchone()
            digests[index] = hashlib.sha256(data).hexdigest()
        finally:
            connection.close()
    return digests


def old_coverage(output):
    reference = reference_path(output)
    if reference.is_file():
        files = reference_files(reference)
    else:
        files = {path.name: path.read_bytes() for path in output.glob("*.lua") if path.stem.isdigit()}
    return {
        (int(Path(name).stem), int(z))
        for name, content in files.items() if Path(name).stem.isdigit()
        for z in re.findall(rb"\[(\d+)\]=\{\[0\]", content)
    }


def load_reachability():
    lua = shutil.which("lua5.4") or shutil.which("lua")
    if lua is None:
        raise ValueError("Lua 5.4 is required to read collision entry points")
    result = subprocess.run(
        [lua, str(ROOT / "tools" / "collision_entries.lua")],
        cwd=ROOT, check=True, capture_output=True, text=True,
    )
    seeds, edges = [], []
    for line in result.stdout.splitlines():
        kind, *coordinates = line.split()
        values = tuple(map(int, coordinates))
        if kind == "S" and len(values) == 3:
            seeds.append(values)
        elif kind == "E" and len(values) == 6:
            edges.append((values[:3], values[3:]))
        else:
            raise ValueError(f"invalid collision reachability input: {line}")
    return seeds, edges


def source_manifest(squares, hashes, generated):
    digests = ",".join(f'[{index}]="{digest}"' for index, digest in sorted(hashes.items()))
    return (
        f'return {{version=2,mapSquareCount={len(squares)},encoding="base64-delta-varint",'
        f'sharding="mapSquareX",source="rs3cache",generatedAt="{generated}",'
        f'sourceIndexSHA256={{{digests}}}}}\n'
    ).encode("utf-8")


def generated_at(manifest):
    match = re.search(rb'generatedAt="([^"]+)"', manifest)
    return match.group(1).decode("ascii") if match else None


def publish(squares, hashes, output, source_files=None):
    reference = reference_path(output)
    old_reference = reference_files(reference) if reference.is_file() else None
    if source_files is None:
        source_files = {
            f"{x}.lua": shard_text(squares, x).encode("utf-8")
            for x in sorted({x for x, _ in squares})
        }
        old_generated = generated_at(old_reference["manifest.lua"]) if old_reference else None
        source_files["manifest.lua"] = source_manifest(squares, hashes, old_generated or "")
        if old_reference != source_files:
            source_files["manifest.lua"] = source_manifest(
                squares, hashes, datetime.now(timezone.utc).isoformat(timespec="microseconds"))
    reference_changed = old_reference != source_files
    reference_content = archive_bytes(source_files) if reference_changed else None
    seeds, edges = load_reachability()
    retained = prune_squares(squares, seeds, edges)
    if not retained:
        raise ValueError("no collision tiles reachable from configured entry points")
    columns = sorted({x for x, _ in retained})
    changed = {}
    for x in columns:
        name = f"{x}.lua"
        content = shard_text(retained, x).encode("utf-8")
        destination = output / name
        if not destination.is_file() or destination.read_bytes() != content:
            changed[name] = content
    removed = [
        path for path in output.glob("*.lua")
        if path.stem.isdigit() and int(path.stem) not in columns
    ]
    retained_tiles = sum(plane.retained.bit_count() for planes in retained.values() for plane in planes)
    digests = ",".join(f'[{index}]="{digest}"' for index, digest in sorted(hashes.items()))

    def manifest_text(generated):
        return (
            f'return {{version=3,mapSquareCount={len(retained)},referenceMapSquareCount={len(squares)},'
            f'retainedTileCount={retained_tiles},encoding="base64-delta-varint-retained-runs",'
            f'sharding="mapSquareX",source="rs3cache",generatedAt="{generated}",'
            f'sourceIndexSHA256={{{digests}}}}}\n'
        ).encode("utf-8")

    manifest_path = output / "manifest.lua"
    old_manifest = manifest_path.read_bytes() if manifest_path.is_file() else b""
    old_generated = generated_at(old_manifest)
    unchanged = (
        not changed and not removed and not reference_changed and old_generated is not None
        and old_manifest == manifest_text(old_generated)
    )
    if not unchanged:
        generated = datetime.now(timezone.utc).isoformat(timespec="microseconds")
        output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="collision-stage-", dir=output.parent) as stage_name:
            stage = Path(stage_name)
            for name, content in changed.items():
                (stage / name).write_bytes(content)
            (stage / "manifest.lua").write_bytes(manifest_text(generated))
            if reference_changed:
                (stage / reference.name).write_bytes(reference_content)
            output.mkdir(parents=True, exist_ok=True)
            if reference_changed:
                (stage / reference.name).replace(reference)
            for name in changed:
                (stage / name).replace(output / name)
            (stage / "manifest.lua").replace(manifest_path)
            for path in removed:
                path.unlink()
    original_size = sum(len(content) for content in source_files.values())
    runtime_size = sum(path.stat().st_size for path in output.glob("*.lua") if path.stem.isdigit())
    runtime_size += manifest_path.stat().st_size
    print(f"Retained {retained_tiles:,} / {len(squares) * 16384:,} tiles in {len(retained)} mapsquares.")
    print(f"Collision bytes: {original_size:,} reference; {runtime_size:,} runtime; "
          f"{reference.stat().st_size:,} archived reference.")


def update(export, cache, output, expected_hashes=None, allow_removed_mapsquares=False):
    # Read all inputs before publishing anything. A failed/missing config export
    # must leave the plugin's current collision data untouched.
    if not (export / "location_configs.json").is_file():
        raise ValueError("missing location_configs.json; the rs3cache export must finish successfully")
    before = cache_index_hashes(cache)
    if expected_hashes is not None and before != expected_hashes:
        raise ValueError("cache indexes changed since the export started; export again from a stable cache")
    previous = old_coverage(output)
    squares = load_squares(export)
    current = set(squares)
    missing = previous - current
    if missing and not allow_removed_mapsquares:
        raise ValueError(
            f"{len(missing)} mapsquares missing from the export; "
            "use --allow-removed-mapsquares to publish intentional removals"
        )
    location_count = add_objects(export, squares)
    if cache_index_hashes(cache) != before:
        raise ValueError("cache indexes changed during generation; export again from a stable cache")

    columns = sorted({x for x, _ in squares})
    publish(squares, before, output)
    print(f"Generated {len(squares)} mapsquares in {len(columns)} shards from {location_count} locations.")
    print(f"Coverage: {len(current - previous)} added, {len(missing)} removed.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--export", type=Path, help="directory containing successful rs3cache dumps")
    source.add_argument("--reference", type=Path, nargs="?", const=Path("data/generated/collision-reference.tar.xz"),
                        help="regenerate from an unpruned archive; initially snapshot existing shards if absent")
    parser.add_argument("--cache", type=Path, help="cache used for exports (for source-index hashes)")
    parser.add_argument("--output", type=Path, default=Path("data/generated/collision"))
    parser.add_argument("--allow-removed-mapsquares", action="store_true", help="permit removal of existing coverage")
    args = parser.parse_args()
    if args.export is not None:
        if args.cache is None:
            parser.error("--cache is required with --export")
        update(args.export, args.cache, args.output, allow_removed_mapsquares=args.allow_removed_mapsquares)
    else:
        if args.reference.is_file():
            files = reference_files(args.reference)
        else:
            if args.reference != reference_path(args.output):
                parser.error(f"collision reference does not exist: {args.reference}")
            files = {
                path.name: path.read_bytes() for path in args.output.glob("*.lua")
                if path.stem.isdigit() or path.name == "manifest.lua"
            }
        squares = decode_squares(files, Plane)
        hashes = {
            int(index): digest.decode("ascii")
            for index, digest in re.findall(rb'\[(5|16)\]="([0-9a-f]{64})"', files["manifest.lua"])
        }
        if set(hashes) != {5, 16}:
            parser.error("reference has no complete source-index hashes")
        publish(squares, hashes, args.output, source_files=files)


if __name__ == "__main__":
    main()
