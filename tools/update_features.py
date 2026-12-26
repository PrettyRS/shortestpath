#!/usr/bin/env python3
"""Compile large collision-only regions into the existing lazy feature raster."""

import argparse
import base64
from collections import deque
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
STRIDE = 16384
FEATURE_BASE = 1 << 28  # Separate collision-derived IDs from imported feature IDs.
DIRECTIONS = (-STRIDE, STRIDE, -1, 1, -STRIDE - 1, STRIDE - 1, -STRIDE + 1, STRIDE + 1)
REVERSE = (1, 0, 3, 2, 7, 6, 5, 4)
PLANE = re.compile(r'\[([0-3])\]="([A-Za-z0-9+/=]*)"')
SQUARE = re.compile(r'\[(\d+)\]=\{((?:\[[0-3]\]="[A-Za-z0-9+/=]*",?)+)\}')

# Use the runtime's actual movement rules, including doors and bridge overrides.
# This runs offline, never in a client callback.
DUMP_MASKS = r'''
package.path = "./?.lua;./?/init.lua;" .. package.path
local Collision = require("src/collision/grid")
assert(require("data/generated/collision/manifest").version == 4,
    "feature compilation requires v4 collision data")
for index, region in ipairs(require("data/curated/features").generatedRegions or {}) do
    assert(region.minX % 64 == 0 and region.minZ % 64 == 0
        and region.maxX % 64 == 63 and region.maxZ % 64 == 63,
        "generated feature bounds must cover complete map squares")
    io.write(string.format("R %d %s %d %d %d %d %d %d\n", index, region.id,
        region.minX, region.maxX, region.minZ, region.maxZ, region.minLevel, region.maxLevel))
    for sx = region.minX // 64, region.maxX // 64 do
        for sz = region.minZ // 64, region.maxZ // 64 do
            if Collision.HasMapSquare(sx * 64, sz * 64) then
                for level = region.minLevel, region.maxLevel do
                    for x = sx * 64, sx * 64 + 63 do
                        for z = sz * 64, sz * 64 + 63 do
                            local mask = Collision.NeighborMask(x, z, level)
                            if mask ~= 0 then
                                io.write(string.format("M %d %d %d %d\n",
                                    index, level, x * 16384 + z, mask))
                            end
                        end
                    end
                end
            end
        end
    end
end
'''


def append_varint(output, value):
    if value < 0:
        raise ValueError("negative feature varint")
    while value >= 128:
        output.append((value & 127) | 128)
        value >>= 7
    output.append(value)


def indices(encoded):
    value = shift = 0
    for byte in base64.b64decode(encoded, validate=True):
        value |= (byte & 127) << shift
        if byte & 128:
            shift += 7
            if shift > 28:
                raise ValueError("oversized feature varint")
        else:
            yield value
            value = shift = 0
    if shift:
        raise ValueError("incomplete feature varint")


def components(masks):
    """Label walking components without joining banks through blocked spawn tiles."""
    mutual = {}
    for key, mask in masks.items():
        edges = 0
        for direction, delta in enumerate(DIRECTIONS):
            if mask & (1 << direction) and masks.get(key + delta, 0) & (1 << REVERSE[direction]):
                edges |= 1 << direction
        if edges:
            mutual[key] = edges

    features = {}
    for start in mutual:
        if start in features:
            continue
        queue = deque([start])
        members = []
        features[start] = -1
        minimum = start
        while queue:
            key = queue.popleft()
            members.append(key)
            minimum = min(minimum, key)
            for direction, delta in enumerate(DIRECTIONS):
                neighbor = key + delta
                if mutual[key] & (1 << direction) and neighbor not in features:
                    features[neighbor] = -1
                    queue.append(neighbor)
        feature = FEATURE_BASE + minimum
        for key in members:
            features[key] = feature

    # Collision permits stepping out of blocked transport arrivals. Attach only
    # unambiguous arrivals; they must never merge two otherwise separate banks.
    for key, mask in masks.items():
        if key in features:
            continue
        adjacent = {features[key + delta] for direction, delta in enumerate(DIRECTIONS)
                    if mask & (1 << direction) and key + delta in mutual}
        if len(adjacent) == 1:
            features[key] = adjacent.pop()
    return features


def encode_features(values):
    encoded = bytearray()
    previous, length = values[0], 0
    for feature in values:
        if feature != previous:
            append_varint(encoded, length)
            append_varint(encoded, previous)
            previous, length = feature, 0
        length += 1
    append_varint(encoded, length)
    append_varint(encoded, previous)
    return base64.b64encode(encoded).decode("ascii")


def read_shard(path):
    if not path.exists():
        return {}
    text = path.read_text(encoding="ascii")
    if not text.startswith("return {") or not text.endswith("}\n"):
        raise ValueError(f"invalid feature shard: {path}")
    body = text[8:-2]
    rows = list(SQUARE.finditer(body))
    if ",".join(row[0] for row in rows) != body:
        raise ValueError(f"invalid feature rows: {path}")
    return {int(row[1]): {int(plane[1]): plane[2] for plane in PLANE.finditer(row[2])}
            for row in rows}


def require_owned(row):
    for encoded in row.values():
        values = iter(indices(encoded))
        for length in values:
            feature = next(values)
            if length <= 0 or 0 < feature < FEATURE_BASE:
                raise ValueError("generated region overlaps imported feature data")


def shard_text(rows):
    return "return {" + ",".join(
        f'[{z}]={{' + ",".join(f'[{level}]="{encoded}"' for level, encoded in sorted(planes.items())) + "}"
        for z, planes in sorted(rows.items())) + "}\n"


def compile_regions(output, regions):
    """Replace only generated squares; preserve imported squares in shared shards."""
    columns = {}
    old_count = new_count = 0
    for region in regions:
        planes = {level: components(masks) for level, masks in region["masks"].items()}
        for sx in range(region["minX"] // 64, region["maxX"] // 64 + 1):
            if sx not in columns:
                columns[sx] = read_shard(output / f"{sx}.lua")
            rows = columns[sx]
            for sz in range(region["minZ"] // 64, region["maxZ"] // 64 + 1):
                previous = rows.get(sz)
                if previous is not None:
                    require_owned(previous)
                    old_count += 1
                row = {}
                for level, features in planes.items():
                    values = [features.get(x * STRIDE + z, 0)
                              for x in range(sx * 64, sx * 64 + 64)
                              for z in range(sz * 64, sz * 64 + 64)]
                    if any(values):
                        row[level] = encode_features(values)
                if row:
                    rows[sz] = row
                    new_count += 1
                else:
                    rows.pop(sz, None)
    manifest_path = output / "manifest.lua"
    manifest = manifest_path.read_text(encoding="ascii")
    match = re.search(r"mapSquareCount=(\d+)", manifest)
    if not match:
        raise ValueError("missing feature mapSquareCount")
    count = int(match[1]) + new_count - old_count
    manifest = manifest[:match.start(1)] + str(count) + manifest[match.end(1):]
    updates = {f"{sx}.lua": shard_text(rows) for sx, rows in columns.items()}
    updates["manifest.lua"] = manifest
    with tempfile.TemporaryDirectory(prefix="features-stage-", dir=output.parent) as name:
        stage = Path(name)
        for filename, text in updates.items():
            (stage / filename).write_text(text, encoding="ascii")
        for filename, text in updates.items():
            destination = output / filename
            if not destination.exists() or destination.read_text(encoding="ascii") != text:
                (stage / filename).replace(destination)
    print(f"Compiled {new_count} collision-derived feature squares; {count} total.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "data/generated/features")
    args = parser.parse_args()
    lua = shutil.which("lua5.4") or shutil.which("lua")
    if not lua:
        parser.error("Lua 5.4 is required to read collision movement masks")
    result = subprocess.run([lua, "-"], input=DUMP_MASKS, cwd=ROOT, text=True,
                            capture_output=True, check=True)
    regions = {}
    for line in result.stdout.splitlines():
        kind, *fields = line.split()
        if kind == "R":
            index, name, *bounds = fields
            regions[int(index)] = dict(zip(
                ("minX", "maxX", "minZ", "maxZ", "minLevel", "maxLevel"), map(int, bounds)),
                id=name, masks={})
        elif kind == "M":
            index, level, key, mask = map(int, fields)
            regions[index]["masks"].setdefault(level, {})[key] = mask
        else:
            raise ValueError(f"unexpected movement-mask record: {line}")
    compile_regions(args.output, regions.values())


if __name__ == "__main__":
    main()
