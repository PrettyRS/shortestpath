#!/usr/bin/env python3
"""Scan rs3cache location exports for traversable LOCs missing from the base dataset.

Produces data/generated/traversable_locs.lua and an optional human-review markdown
diff report so cache updates can open a separate review PR for new traversable LOCs.
"""

import argparse
from collections import defaultdict
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from collision_objects import BLOCK_TILE, EAST, NORTH, SOUTH, WEST, add_location
from fetch_collision_cache import fetch_cache
from refresh_collision import build_exporter
from update_collision import Plane, cache_index_hashes, square_key, terrain_planes
from update_features import indices as decode_feature_varints, read_shard as read_feature_shard


ROOT = Path(__file__).resolve().parents[1]
TILE_NOMOVE = 32
_CARDINAL_WALLS = ((-1, 0, WEST, EAST), (0, 1, NORTH, SOUTH), (1, 0, EAST, WEST), (0, -1, SOUTH, NORTH))
_STILE_ACTIONS = frozenset(("climb over", "climb-over"))
_RAILING_ACTIONS = frozenset(("squeeze-through", "squeeze through", "climb-over", "climb over"))
_RAILING_NAMES = frozenset(("loose railing", "broken fence"))
_UP_ACTIONS = frozenset(("climb-up", "climb up", "climb"))
_DOWN_ACTIONS = frozenset(("climb-down", "climb down", "climb"))

ORDINARY_DOOR_NAMES = frozenset((
    "door",
    "large door",
    "large doors",
    "gate",
    "church door",
    "castle door",
    "wooden door",
    "long hall door",
    "bamboo door",
    "tent door",
    "barbarian door",
    "bedroom door",
    "side door",
))

# Excluded stile config IDs (gated, minigame-only, or quest instances):
# - 29460: minigame/quest arena (1622..1641, 4697..4710)
# - 33842: quest instance (2301, 5772)
# - 39508, 39509, 49916: underground minigame arena (2965..2970, 9696..9703)
# - 45205: Falconry (paid/equipment-gated) and Battle of Lumbridge / quest instances
EXCLUDED_STILE_IDS = frozenset((29460, 33842, 39508, 39509, 45205, 49916))

# Individual stile placements that carry an Agility requirement (handled conditionally):
# - (2380, 3467, 0): Tree Gnome Stronghold river crossing stile (61 Agility)
EXCLUDED_STILE_COORDS = frozenset(((2380, 3467, 0),))

# Excluded railing/fence config IDs (quest-gated):
# - 19171: Combat Training Camp loose railing (Biohazard)
EXCLUDED_RAILING_IDS = frozenset((19171,))

# Excluded Open-only door/gate config IDs (key, quest, guild, prison, or special-state):
# - 99: Ikov key door
# - 1805: Champions' Guild door (33 Quest points)
# - 2623: Taverley Dungeon Dusty key gate
# - 5244: Ghosts Ahoy Bone key door
# - 18047, 18057, 18091, 74758: key-locked dungeon doors
# - 21170, 21243: Penguin Iceberg / penguin-disguise doors
# - 87024: Dark Warriors' Fortress prison door
# - 134963: upper-floor restricted quest door
EXCLUDED_DOOR_IDS = frozenset((
    99, 1805, 2623, 5244, 18047, 18057, 18091, 21170, 21243, 74758, 87024, 134963,
))

# Excluded vertical connector IDs (quest/minigame/one-way/non-standard):
EXCLUDED_VERTICAL_IDS = frozenset()

_ROW_RE = re.compile(
    r'\{\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*"((?:[^"\\]|\\.)*)"'
)
_MAPLINK_RE = re.compile(
    r'\{\s*"[^"]+"\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*"[^"]+"\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,'
)
_SUPPRESSION_RE = re.compile(
    r"\{\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\}"
)
_FEATURE_SQUARE_RE = re.compile(r"\[(\d+)\]=\{")
_SECTION_RE = re.compile(r"^\s+(stiles|railings|doors|verticals)\s*=\s*\{")


@dataclass(frozen=True, slots=True)
class PassageRecord:
    from_x: int
    from_z: int
    from_level: int
    to_x: int
    to_z: int
    to_level: int
    label: str
    loc_id: int = 0
    loc_name: str = ""

    def tuple_key(self) -> tuple[int, int, int, int, int, int, str]:
        return (self.from_x, self.from_z, self.from_level, self.to_x, self.to_z, self.to_level, self.label)


def load_active_squares(features_dir: Path, curated_features: Path | None = None) -> set[tuple[int, int]]:
    """Return map squares covered by the feature raster or curated feature regions."""
    squares: set[tuple[int, int]] = set()
    if features_dir.is_dir():
        for path in features_dir.glob("*.lua"):
            if not path.stem.isdigit():
                continue
            sx = int(path.stem)
            text = path.read_text(encoding="ascii", errors="ignore")
            for match in _FEATURE_SQUARE_RE.finditer(text):
                squares.add((sx, int(match.group(1))))
    if curated_features is not None and curated_features.is_file():
        text = curated_features.read_text(encoding="utf-8", errors="ignore")
        for match in re.finditer(
            r"minX\s*=\s*(\d+)\s*,\s*maxX\s*=\s*(\d+)\s*,\s*minZ\s*=\s*(\d+)\s*,\s*maxZ\s*=\s*(\d+)",
            text,
        ):
            min_x, max_x, min_z, max_z = map(int, match.groups())
            for sx in range(min_x // 64, max_x // 64 + 1):
                for sz in range(min_z // 64, max_z // 64 + 1):
                    squares.add((sx, sz))
    return squares


def load_existing_coverage(paths: list[Path]) -> tuple[set[tuple[int, int, int]], set[tuple[int, int, int]]]:
    """Collect tiles already covered by horizontal 1-tile doors/gates and vertical links."""
    horizontal_tiles: set[tuple[int, int, int]] = set()
    vertical_tiles: set[tuple[int, int, int]] = set()
    for path in paths:
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        for pattern in (_ROW_RE, _MAPLINK_RE, _SUPPRESSION_RE):
            for match in pattern.finditer(text):
                x1, z1, l1, x2, z2, l2 = map(int, match.groups()[:6])
                if l1 != l2:
                    vertical_tiles.add((x1, z1, l1))
                    vertical_tiles.add((x2, z2, l2))
                elif abs(x2 - x1) + abs(z2 - z1) == 1:
                    horizontal_tiles.add((x1, z1, l1))
                    horizontal_tiles.add((x2, z2, l2))
    horizontal_near = {
        (x + dx, z + dz, level)
        for (x, z, level) in horizontal_tiles
        for dx in (-1, 0, 1)
        for dz in (-1, 0, 1)
    }
    vertical_near = {
        (x + dx, z + dz, level)
        for (x, z, level) in vertical_tiles
        for dx in range(-3, 4)
        for dz in range(-3, 4)
    }
    return horizontal_near, vertical_near


def _tile_base(squares: dict[tuple[int, int], list[Plane]], x: int, z: int, level: int) -> int | None:
    if not (0 <= x < 128 * 64 and 0 <= z < 256 * 64 and 0 <= level <= 3):
        return None
    square = squares.get((x // 64, z // 64))
    if square is None:
        return None
    return square[level].base[(x % 64) * 64 + (z % 64)]


def _is_walkable_tile(squares: dict[tuple[int, int], list[Plane]], x: int, z: int, level: int) -> bool:
    base = _tile_base(squares, x, z, level)
    return base is not None and (base & (TILE_NOMOVE | BLOCK_TILE)) == 0


def _has_open_neighbor(squares: dict[tuple[int, int], list[Plane]], x: int, z: int, level: int) -> bool:
    base = _tile_base(squares, x, z, level)
    if base is None or (base & (TILE_NOMOVE | BLOCK_TILE)):
        return False
    for dx, dz, forward_wall, reverse_wall in _CARDINAL_WALLS:
        neighbor = _tile_base(squares, x + dx, z + dz, level)
        if neighbor is None or (neighbor & (TILE_NOMOVE | BLOCK_TILE)):
            continue
        if (base & forward_wall) == 0 and (neighbor & reverse_wall) == 0:
            return True
    return False


def _clean_actions(config: dict) -> list[str]:
    actions = config.get("actions")
    if not isinstance(actions, list):
        return []
    return [action.strip() for action in actions if isinstance(action, str) and action.strip()]


def is_unconditional_stile_config(config: dict) -> bool:
    if config.get("id") in EXCLUDED_STILE_IDS:
        return False
    if config.get("name") != "Stile":
        return False
    if config.get("breakroutefinding") is True:
        return False
    return any(action.lower() in _STILE_ACTIONS for action in _clean_actions(config))


def is_unconditional_railing_config(config: dict) -> bool:
    if config.get("id") in EXCLUDED_RAILING_IDS:
        return False
    if config.get("unknown_17") is False or config.get("breakroutefinding") is True:
        return False
    name = (config.get("name") or "").strip().lower()
    if name not in _RAILING_NAMES:
        return False
    return any(action.lower() in _RAILING_ACTIONS for action in _clean_actions(config))


def is_ordinary_door_config(config: dict) -> bool:
    if config.get("id") in EXCLUDED_DOOR_IDS:
        return False
    if config.get("unknown_17") is False or config.get("breakroutefinding") is True:
        return False
    name = (config.get("name") or "").strip().lower()
    if name not in ORDINARY_DOOR_NAMES:
        return False
    return _clean_actions(config) == ["Open"]


def stile_record(location: dict, config: dict, squares: dict[tuple[int, int], list[Plane]]) -> PassageRecord | None:
    if location.get("type") != 10:
        return None
    level = location.get("plane")
    if not isinstance(level, int) or not 0 <= level <= 3:
        return None
    rotation = location.get("rotation")
    if rotation not in range(4):
        return None
    if not is_unconditional_stile_config(config):
        return None

    x = location["i"] * 64 + location["x"]
    z = location["j"] * 64 + location["y"]
    if (x, z, level) in EXCLUDED_STILE_COORDS:
        return None
    dim_x = config.get("dim_x", 1)
    dim_y = config.get("dim_y", 1)
    span_x, span_z = (dim_y, dim_x) if (rotation & 1) else (dim_x, dim_y)

    if rotation & 1:
        dx, dz = 1, 0
        length = span_x
        if span_z != 1 or length not in (1, 2):
            return None
        forward_wall, reverse_wall = EAST, WEST
    else:
        dx, dz = 0, 1
        length = span_z
        if span_x != 1 or length not in (1, 2):
            return None
        forward_wall, reverse_wall = NORTH, SOUTH

    if config.get("unknown_17") is False:
        if length != 2:
            return None
        from_x, from_z = x, z
        to_x, to_z = x + dx, z + dz
        base_from = _tile_base(squares, from_x, from_z, level)
        base_to = _tile_base(squares, to_x, to_z, level)
        if base_from is None or base_to is None:
            return None
        if (base_from & (TILE_NOMOVE | BLOCK_TILE)) or (base_to & (TILE_NOMOVE | BLOCK_TILE)):
            return None
        if not ((base_from & forward_wall) or (base_to & reverse_wall)):
            return None
        return PassageRecord(from_x, from_z, level, to_x, to_z, level, "Climb over Stile", config["id"], "Stile")

    from_x, from_z = x - dx, z - dz
    to_x, to_z = x + dx * length, z + dz * length
    if not (_is_walkable_tile(squares, from_x, from_z, level) and _is_walkable_tile(squares, to_x, to_z, level)):
        return None
    for step in range(length):
        mid = _tile_base(squares, x + dx * step, z + dz * step, level)
        if mid is None or (mid & TILE_NOMOVE):
            return None
    return PassageRecord(from_x, from_z, level, to_x, to_z, level, "Climb over Stile", config["id"], "Stile")


def wall_passage_record(
    location: dict, config: dict, squares: dict[tuple[int, int], list[Plane]], label: str
) -> PassageRecord | None:
    if location.get("type") != 0:
        return None
    level = location.get("plane")
    if not isinstance(level, int) or not 0 <= level <= 3:
        return None
    rotation = location.get("rotation")
    if rotation not in range(4):
        return None

    x = location["i"] * 64 + location["x"]
    z = location["j"] * 64 + location["y"]
    if (x, z, level) in EXCLUDED_STILE_COORDS:
        return None
    dx, dz, forward_wall, reverse_wall = _CARDINAL_WALLS[rotation]
    nx, nz = x + dx, z + dz
    base_from = _tile_base(squares, x, z, level)
    base_to = _tile_base(squares, nx, nz, level)
    if base_from is None or base_to is None:
        return None
    if (base_from & (TILE_NOMOVE | BLOCK_TILE)) or (base_to & (TILE_NOMOVE | BLOCK_TILE)):
        return None
    if not ((base_from & forward_wall) or (base_to & reverse_wall)):
        return None
    if (x, z) <= (nx, nz):
        from_x, from_z, to_x, to_z = x, z, nx, nz
    else:
        from_x, from_z, to_x, to_z = nx, nz, x, z
    name = (config.get("name") or "").strip()
    return PassageRecord(from_x, from_z, level, to_x, to_z, level, label, config["id"], name)


def _vertical_family(name: str) -> str | None:
    lower = name.lower()
    if "ladder" in lower:
        return "ladder"
    if "stair" in lower or "step" in lower:
        return "stairs"
    if "gangplank" in lower:
        return "gangplank"
    return None


class FeatureRaster:
    """Lazy reader for data/generated/features/<sx>.lua rasters."""

    def __init__(self, features_dir: Path | None):
        self._dir = features_dir
        self._shards: dict[int, dict[int, dict[int, str]]] = {}
        self._planes: dict[tuple[int, int, int], list[int] | None] = {}

    def feature_at(self, x: int, z: int, level: int) -> int:
        if self._dir is None or not (0 <= x < 128 * 64 and 0 <= z < 256 * 64 and 0 <= level <= 3):
            return 0
        sx, sz = x // 64, z // 64
        key = (sx, sz, level)
        if key not in self._planes:
            if sx not in self._shards:
                self._shards[sx] = read_feature_shard(self._dir / f"{sx}.lua")
            encoded = self._shards[sx].get(sz, {}).get(level)
            if not encoded:
                self._planes[key] = None
            else:
                values: list[int] = []
                stream = iter(decode_feature_varints(encoded))
                for length in stream:
                    feature = next(stream, 0)
                    values.extend([feature] * length)
                    if len(values) >= 4096:
                        break
                self._planes[key] = values[:4096] if len(values) >= 4096 else None
        plane = self._planes[key]
        if plane is None:
            return 0
        return plane[(x % 64) * 64 + (z % 64)]


def _walkable_landing(
    squares: dict[tuple[int, int], list[Plane]],
    x: int,
    z: int,
    level: int,
    span_x: int,
    span_z: int,
    feature_raster: FeatureRaster | None = None,
) -> tuple[int, int] | None:
    """Find a deterministic walkable, feature-backed tile adjacent to (or on) a vertical loc."""
    def valid(tx: int, tz: int) -> bool:
        if not _has_open_neighbor(squares, tx, tz, level):
            return False
        if feature_raster is not None and feature_raster.feature_at(tx, tz, level) == 0:
            return False
        return True

    for ix in range(span_x):
        for iz in range(span_z):
            tx, tz = x + ix, z + iz
            if valid(tx, tz):
                return (tx, tz)
    candidates: list[tuple[int, int, int]] = []
    cx, cz = x + (span_x - 1) / 2, z + (span_z - 1) / 2
    for tx in range(x - 1, x + span_x + 1):
        for tz in range(z - 1, z + span_z + 1):
            if x <= tx < x + span_x and z <= tz < z + span_z:
                continue
            in_x = x <= tx < x + span_x
            in_z = z <= tz < z + span_z
            if not (in_x or in_z):
                continue
            if valid(tx, tz):
                dist = int(round((tx - cx) ** 2 + (tz - cz) ** 2))
                candidates.append((dist, tx, tz))
    if not candidates:
        return None
    candidates.sort()
    return (candidates[0][1], candidates[0][2])


def load_scoped_squares(
    export: Path, configs: dict[int, dict], active_squares: set[tuple[int, int]] | None
) -> tuple[dict[tuple[int, int], list[Plane]], dict[tuple[int, int], list[dict]]]:
    """Load terrain and locations for active squares plus a 1-square collision border."""
    tile_paths = {square_key(path): path for path in sorted((export / "tiles").glob("*.json"))}
    if active_squares is None:
        needed = set(tile_paths)
        scan_squares = set(tile_paths)
    else:
        scan_squares = active_squares & set(tile_paths)
        needed = {
            (sx + dx, sz + dz)
            for (sx, sz) in scan_squares
            for dx in (-1, 0, 1)
            for dz in (-1, 0, 1)
        } & set(tile_paths)

    squares: dict[tuple[int, int], list[Plane]] = {}
    for coord in sorted(needed):
        with tile_paths[coord].open() as source:
            squares[coord] = terrain_planes(json.load(source))

    def mark(tx: int, tz: int, plane: int, flags: int) -> None:
        square = squares.get((tx // 64, tz // 64))
        if square is not None:
            target = square[plane]
            index = (tx % 64) * 64 + (tz % 64)
            target.base[index] |= flags & 31
            if flags >> 5:
                if target.corners is None:
                    target.corners = bytearray(4096)
                target.corners[index] |= (flags >> 5) & 15

    locations_dir = export / "locations"
    locations_by_square: dict[tuple[int, int], list[dict]] = {}
    for coord in sorted(needed):
        path = locations_dir / f"{coord[0]}_{coord[1]}.json"
        if not path.is_file():
            continue
        with path.open() as source:
            locs = json.load(source)
        for loc in locs:
            add_location(loc, configs[loc["id"]], mark)
        if coord in scan_squares:
            locations_by_square[coord] = locs
    return squares, locations_by_square


def scan_traversable_locs(
    export: Path,
    active_squares: set[tuple[int, int]] | None = None,
    existing_horizontal: set[tuple[int, int, int]] = frozenset(),
    existing_vertical: set[tuple[int, int, int]] = frozenset(),
    features_dir: Path | None = None,
) -> dict[str, list[PassageRecord]]:
    """Scan an rs3cache export and return sorted, validated traversable LOC records by category."""
    with (export / "location_configs.json").open() as source:
        configs = {row["id"]: row for row in json.load(source)}

    squares, locations_by_square = load_scoped_squares(export, configs, active_squares)
    feature_raster = FeatureRaster(features_dir) if features_dir is not None and features_dir.is_dir() else None

    stiles_by_key: dict[tuple, PassageRecord] = {}
    railings_by_key: dict[tuple, PassageRecord] = {}
    doors_by_key: dict[tuple, PassageRecord] = {}

    ups_by_plane: dict[int, list[tuple]] = defaultdict(list)
    downs_by_plane: dict[int, list[tuple]] = defaultdict(list)
    gangplanks_by_plane: dict[int, list[tuple]] = defaultdict(list)

    for coord in sorted(locations_by_square):
        for loc in locations_by_square[coord]:
            cid = loc["id"]
            config = configs[cid]
            plane = loc.get("plane")
            if not isinstance(plane, int) or not 0 <= plane <= 3:
                continue
            x = loc["i"] * 64 + loc["x"]
            z = loc["j"] * 64 + loc["y"]

            # 1. Stiles
            if is_unconditional_stile_config(config):
                record = stile_record(loc, config, squares)
                if record is not None:
                    stiles_by_key[record.tuple_key()] = record
                continue

            # 2. Unconditional loose railings / broken fences
            if is_unconditional_railing_config(config):
                name = (config.get("name") or "").strip()
                action = _clean_actions(config)[0]
                record = wall_passage_record(loc, config, squares, f"{action} {name}")
                if record is not None:
                    railings_by_key[record.tuple_key()] = record
                continue

            # 3. Uncovered ordinary Open-only doors & gates
            if is_ordinary_door_config(config) and (x, z, plane) not in existing_horizontal:
                name = (config.get("name") or "").strip()
                record = wall_passage_record(loc, config, squares, f"Open {name}")
                if record is not None:
                    if (
                        (record.from_x, record.from_z, plane) not in existing_horizontal
                        and (record.to_x, record.to_z, plane) not in existing_horizontal
                    ):
                        doors_by_key[record.tuple_key()] = record
                continue

            # 4. Vertical connectors (collect for cross-plane pairing)
            if cid in EXCLUDED_VERTICAL_IDS or config.get("breakroutefinding") is True:
                continue
            if loc.get("type") not in (10, 11):
                continue
            name = (config.get("name") or "").strip()
            family = _vertical_family(name)
            if family is None:
                continue
            actions = [action.lower() for action in _clean_actions(config)]
            if not actions:
                continue
            rotation = loc.get("rotation", 0)
            span_x, span_z = config.get("dim_x", 1), config.get("dim_y", 1)
            if rotation & 1:
                span_x, span_z = span_z, span_x
            entry = (x, z, plane, cid, name, family, span_x, span_z)
            if family == "gangplank":
                if "cross" in actions:
                    gangplanks_by_plane[plane].append(entry)
            else:
                if plane < 3 and any(action in _UP_ACTIONS for action in actions):
                    ups_by_plane[plane].append(entry)
                if plane > 0 and any(action in _DOWN_ACTIONS for action in actions):
                    downs_by_plane[plane].append(entry)

    # Pair vertical connectors between plane and plane + 1
    verticals_by_key: dict[tuple, PassageRecord] = {}
    for plane in range(3):
        down_candidates = downs_by_plane[plane + 1]
        for up in ups_by_plane[plane]:
            ux, uz, _, uid, uname, ufam, usx, usz = up
            if (ux, uz, plane) in existing_vertical:
                continue
            max_dist = 1 if ufam == "ladder" else 4
            cx1, cz1 = ux + (usx - 1) / 2, uz + (usz - 1) / 2
            best = None
            best_dist = float("inf")
            for down in down_candidates:
                dx, dz, _, did, dname, dfam, dsx, dsz = down
                if dfam != ufam:
                    continue
                if (dx, dz, plane + 1) in existing_vertical:
                    continue
                cx2, cz2 = dx + (dsx - 1) / 2, dz + (dsz - 1) / 2
                dist = max(abs(cx1 - cx2), abs(cz1 - cz2))
                if dist <= max_dist and dist < best_dist:
                    best_dist = dist
                    best = down
            if best is None:
                continue
            dx, dz, _, did, dname, _, dsx, dsz = best
            lower_tile = _walkable_landing(squares, ux, uz, plane, usx, usz, feature_raster)
            upper_tile = _walkable_landing(squares, dx, dz, plane + 1, dsx, dsz, feature_raster)
            if lower_tile is None or upper_tile is None:
                continue
            up_rec = PassageRecord(
                lower_tile[0], lower_tile[1], plane,
                upper_tile[0], upper_tile[1], plane + 1,
                f"Climb-up {uname}", uid, uname,
            )
            down_rec = PassageRecord(
                upper_tile[0], upper_tile[1], plane + 1,
                lower_tile[0], lower_tile[1], plane,
                f"Climb-down {dname}", did, dname,
            )
            verticals_by_key[up_rec.tuple_key()] = up_rec
            verticals_by_key[down_rec.tuple_key()] = down_rec

    # Pair gangplanks between plane 0 and plane 1
    for gp0 in gangplanks_by_plane[0]:
        x0, z0, _, id0, name0, _, sx0, sz0 = gp0
        if (x0, z0, 0) in existing_vertical:
            continue
        best = None
        best_dist = float("inf")
        for gp1 in gangplanks_by_plane[1]:
            x1, z1, _, id1, name1, _, sx1, sz1 = gp1
            if (x1, z1, 1) in existing_vertical:
                continue
            dist = max(abs(x0 - x1), abs(z0 - z1))
            if dist <= 2 and dist < best_dist:
                best_dist = dist
                best = gp1
        if best is None:
            continue
        x1, z1, _, id1, name1, _, sx1, sz1 = best
        lower_tile = _walkable_landing(squares, x0, z0, 0, sx0, sz0, feature_raster)
        upper_tile = _walkable_landing(squares, x1, z1, 1, sx1, sz1, feature_raster)
        if lower_tile is None or upper_tile is None:
            continue
        up_rec = PassageRecord(
            lower_tile[0], lower_tile[1], 0, upper_tile[0], upper_tile[1], 1,
            f"Cross {name0}", id0, name0,
        )
        down_rec = PassageRecord(
            upper_tile[0], upper_tile[1], 1, lower_tile[0], lower_tile[1], 0,
            f"Cross {name1}", id1, name1,
        )
        verticals_by_key[up_rec.tuple_key()] = up_rec
        verticals_by_key[down_rec.tuple_key()] = down_rec

    feature_aliases: set[tuple[str, str]] = set()
    if feature_raster is not None:
        for mapping in (stiles_by_key, railings_by_key, doors_by_key):
            for rec in mapping.values():
                if rec.from_level != rec.to_level or (rec.from_x != rec.to_x and rec.from_z != rec.to_z):
                    continue
                dx = 0 if rec.to_x == rec.from_x else (1 if rec.to_x > rec.from_x else -1)
                dz = 0 if rec.to_z == rec.from_z else (1 if rec.to_z > rec.from_z else -1)
                f1 = (
                    feature_raster.feature_at(rec.from_x, rec.from_z, rec.from_level)
                    or feature_raster.feature_at(rec.from_x - dx, rec.from_z - dz, rec.from_level)
                )
                f2 = (
                    feature_raster.feature_at(rec.to_x, rec.to_z, rec.to_level)
                    or feature_raster.feature_at(rec.to_x + dx, rec.to_z + dz, rec.to_level)
                )
                if f1 and f2 and f1 != f2:
                    lo, hi = (f1, f2) if f1 < f2 else (f2, f1)
                    feature_aliases.add((f"{rec.from_level}_{hi}", f"{rec.from_level}_{lo}"))

    def sort_records(mapping: dict[tuple, PassageRecord]) -> list[PassageRecord]:
        return sorted(
            mapping.values(),
            key=lambda r: (r.from_level, r.from_x, r.from_z, r.to_level, r.to_x, r.to_z, r.label),
        )

    return {
        "stiles": sort_records(stiles_by_key),
        "railings": sort_records(railings_by_key),
        "doors": sort_records(doors_by_key),
        "verticals": sort_records(verticals_by_key),
        "featureAliases": sorted(
            feature_aliases,
            key=lambda pair: tuple(int(part) for item in pair for part in item.split("_")),
        ),
    }


def read_existing_traversable_locs(path: Path) -> dict[str, set[tuple[int, int, int, int, int, int, str]]]:
    """Parse an existing data/generated/traversable_locs.lua without executing Lua."""
    result: dict[str, set[tuple[int, int, int, int, int, int, str]]] = {
        "stiles": set(),
        "railings": set(),
        "doors": set(),
        "verticals": set(),
    }
    if not path.is_file():
        return result
    section = None
    for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        sec_match = _SECTION_RE.match(line)
        if sec_match:
            section = sec_match.group(1)
            continue
        if section is None:
            continue
        if line.strip() == "},":
            section = None
            continue
        row_match = _ROW_RE.search(line)
        if row_match:
            label = row_match.group(7).replace('\\"', '"')
            result[section].add((
                int(row_match.group(1)),
                int(row_match.group(2)),
                int(row_match.group(3)),
                int(row_match.group(4)),
                int(row_match.group(5)),
                int(row_match.group(6)),
                label,
            ))
    return result


def format_traversable_locs_lua(scanned: dict[str, list]) -> bytes:
    """Format scanned traversable LOCs as a deterministic Lua module."""
    lines = [
        "-- Generated from rs3cache location exports by tools/update_traversable_locs.py.",
        "return {",
        "    version = 1,",
    ]
    aliases = scanned.get("featureAliases") or []
    if not aliases:
        lines.append("    featureAliases = {},")
    else:
        lines.append("    featureAliases = {")
        for alias, canonical in aliases:
            lines.append(f"        {{ {json.dumps(alias)}, {json.dumps(canonical)} }},")
        lines.append("    },")
    for section in ("stiles", "railings", "doors", "verticals"):
        rows = scanned[section]
        if not rows:
            lines.append(f"    {section} = {{}},")
            continue
        lines.append(f"    {section} = {{")
        for row in rows:
            lines.append(
                f"        {{ {row.from_x}, {row.from_z}, {row.from_level}, "
                f"{row.to_x}, {row.to_z}, {row.to_level}, {json.dumps(row.label)} }},"
            )
        lines.append("    },")
    lines.append("}")
    return ("\n".join(lines) + "\n").encode("ascii")


def build_review_report(
    previous: dict[str, set[tuple[int, int, int, int, int, int, str]]],
    scanned: dict[str, list[PassageRecord]],
    source_label: str,
) -> str:
    """Build a human-readable Markdown PR review summary for added/removed traversable LOCs."""
    lines = [
        "## Traversable LOC Scan Summary",
        "",
        f"Source: {source_label}",
        "",
        "| Category | Total | Added | Removed |",
        "| --- | ---: | ---: | ---: |",
    ]
    details: list[str] = []
    total_added = 0
    total_removed = 0
    for section in ("stiles", "railings", "doors", "verticals"):
        current_map = {row.tuple_key(): row for row in scanned[section]}
        prev_keys = previous.get(section, set())
        added_keys = sorted(set(current_map) - prev_keys)
        removed_keys = sorted(prev_keys - set(current_map))
        total_added += len(added_keys)
        total_removed += len(removed_keys)
        lines.append(f"| `{section}` | {len(current_map)} | +{len(added_keys)} | -{len(removed_keys)} |")
        if added_keys or removed_keys:
            details.append(f"### `{section}` (+{len(added_keys)} / -{len(removed_keys)})")
            details.append("")
            for key in added_keys[:100]:
                rec = current_map[key]
                loc_tag = f" (loc `#{rec.loc_id}`)" if rec.loc_id else ""
                details.append(
                    f"- **ADD** `({rec.from_x},{rec.from_z},{rec.from_level})` -> "
                    f"`({rec.to_x},{rec.to_z},{rec.to_level})` `{rec.label}`{loc_tag}"
                )
            if len(added_keys) > 100:
                details.append(f"- ... and {len(added_keys) - 100} more added `{section}` entries")
            for key in removed_keys[:100]:
                details.append(
                    f"- **REMOVE** `({key[0]},{key[1]},{key[2]})` -> "
                    f"`({key[3]},{key[4]},{key[5]})` `{key[6]}`"
                )
            if len(removed_keys) > 100:
                details.append(f"- ... and {len(removed_keys) - 100} more removed `{section}` entries")
            details.append("")

    lines.append("")
    if total_added == 0 and total_removed == 0:
        lines.append("No new or removed traversable LOCs detected.")
    else:
        lines.append(
            "Please review newly discovered entries for quest, key, guild, or skill requirements "
            "before merging. Exclude any gated loc IDs in `tools/update_traversable_locs.py`."
        )
        lines.append("")
        lines.extend(details)
    return "\n".join(lines) + "\n"


def publish_traversable_locs(output: Path, content: bytes) -> bool:
    """Atomically write traversable_locs.lua only when its bytes change."""
    if output.is_file() and output.read_bytes() == content:
        return False
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".traversable-stage-", dir=output.parent) as temp_dir:
        staged = Path(temp_dir) / output.name
        staged.write_bytes(content)
        staged.replace(output)
    return True


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--export", type=Path, help="existing rs3cache dump directory (tiles, locations, location_configs)")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--cache", type=Path, help="existing client cache; used when --export is omitted")
    source.add_argument("--cache-id", type=int, help="specific OpenRS2 cache ID; used when --export is omitted")
    parser.add_argument("--work-dir", type=Path, default=ROOT / ".cache" / "collision")
    parser.add_argument("--exporter", type=Path, help="already-built compatible rs3 executable")
    parser.add_argument("--features", type=Path, default=ROOT / "data" / "generated" / "features")
    parser.add_argument("--curated-features", type=Path, default=ROOT / "data" / "curated" / "features.lua")
    parser.add_argument("--output", type=Path, default=ROOT / "data" / "generated" / "traversable_locs.lua")
    parser.add_argument("--report", type=Path, help="optional path to write a Markdown human-review diff report")
    args = parser.parse_args()

    existing_paths = [
        ROOT / "data" / "generated" / "map_transports.lua",
        ROOT / "data" / "curated" / "physical_links.lua",
        ROOT / "data" / "curated" / "collision.lua",
        ROOT / "data" / "generated" / "map_links.lua",
        ROOT / "data" / "curated" / "links.lua",
    ]
    active_squares = load_active_squares(args.features.expanduser().resolve(), args.curated_features.expanduser().resolve())
    existing_horizontal, existing_vertical = load_existing_coverage(existing_paths)
    output = args.output.expanduser().resolve()
    previous = read_existing_traversable_locs(output)

    def run_scan(export_dir: Path, source_label: str) -> None:
        scanned = scan_traversable_locs(
            export_dir,
            active_squares=active_squares or None,
            existing_horizontal=existing_horizontal,
            existing_vertical=existing_vertical,
            features_dir=args.features.expanduser().resolve(),
        )
        content = format_traversable_locs_lua(scanned)
        changed = publish_traversable_locs(output, content)
        report = build_review_report(previous, scanned, source_label)
        if args.report is not None:
            report_path = args.report.expanduser().resolve()
            report_path.parent.mkdir(parents=True, exist_ok=True)
            report_path.write_text(report, encoding="utf-8")
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
                summary.write(report)
        counts = ", ".join(f"{k}={len(v)}" for k, v in scanned.items())
        print(f"Scanned traversable LOCs ({counts}); changed={changed}.")

    if args.export is not None:
        run_scan(args.export.expanduser().resolve(), f"export `{args.export}`")
        return

    work = args.work_dir.expanduser().resolve()
    work.mkdir(parents=True, exist_ok=True)
    source_meta = None
    if args.cache is not None:
        cache = args.cache.expanduser().resolve()
        source_label = "local client cache"
    else:
        cache = work / "cache"
        source_meta = fetch_cache(cache, args.cache_id)
        source_label = f"OpenRS2 cache `{source_meta['id']}` ({source_meta['timestamp']})"

    before = cache_index_hashes(cache)
    exporter = args.exporter.expanduser().resolve() if args.exporter is not None else build_exporter(work)
    if not exporter.is_file() or not os.access(exporter, os.X_OK):
        raise ValueError(f"exporter is not executable: {exporter}")

    with tempfile.TemporaryDirectory(prefix="traversable-export-", dir=work) as temp_dir:
        export_dir = Path(temp_dir)
        subprocess.run(
            [str(exporter), "--input", str(cache), "--output", str(export_dir),
             "--dump", "tiles_each", "locations_each", "location_configs"],
            check=True,
        )
        if cache_index_hashes(cache) != before:
            raise ValueError("cache indexes changed during export; run again on a stable cache")
        run_scan(export_dir, source_label)


if __name__ == "__main__":
    main()
