import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from collision_objects import BLOCK_TILE, EAST, NORTH, SOUTH, WEST
from test_update_collision import fixture
from update_collision import Plane
from update_features import encode_features, shard_text
from update_traversable_locs import (
    EXCLUDED_DOOR_IDS,
    EXCLUDED_RAILING_IDS,
    EXCLUDED_STILE_COORDS,
    EXCLUDED_STILE_IDS,
    TILE_NOMOVE,
    build_review_report,
    format_traversable_locs_lua,
    is_ordinary_door_config,
    is_unconditional_railing_config,
    is_unconditional_stile_config,
    publish_traversable_locs,
    read_existing_traversable_locs,
    scan_traversable_locs,
    stile_record,
)


def make_squares(*coords):
    return {coord: [Plane() for _ in range(4)] for coord in coords}


def set_base(squares, x, z, level, value):
    squares[(x // 64, z // 64)][level].base[(x % 64) * 64 + (z % 64)] |= value


class UpdateTraversableLocsTests(unittest.TestCase):
    def test_config_filters_accept_unconditional_and_reject_gated_or_excluded(self):
        self.assertTrue(is_unconditional_stile_config({"id": 112215, "name": "Stile", "actions": ["Climb over"]}))
        for excluded in EXCLUDED_STILE_IDS:
            self.assertFalse(is_unconditional_stile_config({"id": excluded, "name": "Stile", "actions": ["Climb over"]}))
        self.assertFalse(is_unconditional_stile_config({"id": 44378, "name": "Bone stile", "actions": ["Climb-over"]}))

        self.assertTrue(is_unconditional_railing_config({"id": 51, "name": "Loose railing", "actions": ["Squeeze-through"]}))
        for excluded in EXCLUDED_RAILING_IDS:
            self.assertFalse(is_unconditional_railing_config({"id": excluded, "name": "Loose railing", "actions": ["Squeeze-through"]}))

        self.assertTrue(is_ordinary_door_config({"id": 36999, "name": "Church door", "actions": ["Open"]}))
        self.assertTrue(is_ordinary_door_config({"id": 24376, "name": "Door", "actions": ["Open", None]}))
        self.assertFalse(is_ordinary_door_config({"id": 2555, "name": "Door", "actions": ["Open", "Pick-lock"]}))
        self.assertFalse(is_ordinary_door_config({"id": 1600, "name": "Magic guild door", "actions": ["Open"]}))
        for excluded in EXCLUDED_DOOR_IDS:
            self.assertFalse(is_ordinary_door_config({"id": excluded, "name": "Door", "actions": ["Open"]}))

    def test_stile_record_validates_walkable_and_solid_geometry(self):
        walkable_cfg = {
            "id": 112215,
            "name": "Stile",
            "actions": ["Climb over"],
            "dim_x": 1,
            "dim_y": 2,
            "unknown_17": False,
        }
        squares = make_squares((1, 1))
        set_base(squares, 65, 66, 0, NORTH)
        set_base(squares, 65, 67, 0, SOUTH)
        rec = stile_record(
            {"id": 112215, "i": 1, "j": 1, "x": 1, "y": 2, "plane": 0, "type": 10, "rotation": 0},
            walkable_cfg,
            squares,
        )
        self.assertIsNotNone(rec)
        self.assertEqual(rec.tuple_key(), (65, 66, 0, 65, 67, 0, "Climb over Stile"))

        # Missing wall between tiles is rejected.
        self.assertIsNone(
            stile_record(
                {"id": 112215, "i": 1, "j": 1, "x": 10, "y": 10, "plane": 0, "type": 10, "rotation": 0},
                walkable_cfg,
                squares,
            )
        )

        # Solid 2-tile stile extracts outer endpoints and rejects nomove middle tiles.
        solid_cfg = {"id": 85080, "name": "Stile", "actions": ["Climb over"], "dim_x": 1, "dim_y": 2}
        set_base(squares, 80, 80, 0, BLOCK_TILE | NORTH)
        set_base(squares, 80, 81, 0, BLOCK_TILE | SOUTH)
        solid_rec = stile_record(
            {"id": 85080, "i": 1, "j": 1, "x": 16, "y": 16, "plane": 0, "type": 10, "rotation": 2},
            solid_cfg,
            squares,
        )
        self.assertIsNotNone(solid_rec)
        self.assertEqual(solid_rec.tuple_key(), (80, 79, 0, 80, 82, 0, "Climb over Stile"))
        set_base(squares, 80, 80, 0, TILE_NOMOVE)
        self.assertIsNone(
            stile_record(
                {"id": 85080, "i": 1, "j": 1, "x": 16, "y": 16, "plane": 0, "type": 10, "rotation": 2},
                solid_cfg,
                squares,
            )
        )

    def test_excluded_stile_coords_drops_requirement_gated_gnome_river_stile(self):
        self.assertIn((2380, 3467, 0), EXCLUDED_STILE_COORDS)
        cfg = {
            "id": 112215,
            "name": "Stile",
            "actions": ["Climb over"],
            "dim_x": 1,
            "dim_y": 2,
            "unknown_17": False,
        }
        squares = make_squares((37, 54))
        set_base(squares, 2379, 3467, 0, EAST)
        set_base(squares, 2380, 3467, 0, WEST)
        self.assertIsNone(
            stile_record(
                {"id": 112215, "i": 37, "j": 54, "x": 12, "y": 11, "plane": 0, "type": 10, "rotation": 1},
                cfg,
                squares,
            )
        )

    def test_scan_extracts_all_categories_and_validates_feature_backed_verticals(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            export, _, _ = fixture(root, squares=((1, 1),))
            features_dir = root / "features"
            features_dir.mkdir()
            # Feature raster covers plane 0 with two distinct components separated at z=70,
            # and plane 1 only near (74, 74) — NOT near (85, 85).
            plane0 = [1 if z < 70 - 64 else 3 for _x in range(64) for z in range(64)]
            plane1 = [0] * 4096
            for x in range(8, 14):
                for z in range(8, 14):
                    plane1[x * 64 + z] = 2
            (features_dir / "1.lua").write_text(
                shard_text({1: {0: encode_features(plane0), 1: encode_features(plane1)}}),
                encoding="ascii",
            )

            configs = [
                {"id": 84},  # fence
                {"id": 112215, "name": "Stile", "actions": ["Climb over"], "dim_x": 1, "dim_y": 2, "unknown_17": False},
                {"id": 51, "name": "Loose railing", "actions": ["Squeeze-through"]},
                {"id": 36999, "name": "Church door", "actions": ["Open"]},
                {"id": 1805, "name": "Door", "actions": ["Open"]},  # excluded guild door
                {"id": 136688, "name": "Ladder", "actions": ["Climb up"], "dim_x": 1, "dim_y": 1},
                {"id": 136689, "name": "Ladder", "actions": ["Climb down"], "dim_x": 1, "dim_y": 1},
            ]
            locations = [
                # Stile at (69, 69) <-> (69, 70)
                {"id": 84, "i": 1, "j": 1, "x": 5, "y": 5, "plane": 0, "type": 0, "rotation": 1},
                {"id": 112215, "i": 1, "j": 1, "x": 5, "y": 5, "plane": 0, "type": 10, "rotation": 0},
                # Loose railing at (70, 72) rot=0 -> (69, 72) <-> (70, 72)
                {"id": 51, "i": 1, "j": 1, "x": 6, "y": 8, "plane": 0, "type": 0, "rotation": 0},
                # Church door at (72, 72) rot=2 -> (72, 72) <-> (73, 72)
                {"id": 36999, "i": 1, "j": 1, "x": 8, "y": 8, "plane": 0, "type": 0, "rotation": 2},
                # Excluded Champions' Guild door at (75, 75)
                {"id": 1805, "i": 1, "j": 1, "x": 11, "y": 11, "plane": 0, "type": 0, "rotation": 1},
                # Valid feature-backed ladder pair at (74, 74) planes 0 <-> 1
                {"id": 136688, "i": 1, "j": 1, "x": 10, "y": 10, "plane": 0, "type": 10, "rotation": 0},
                {"id": 136689, "i": 1, "j": 1, "x": 10, "y": 10, "plane": 1, "type": 10, "rotation": 0},
                # Featureless upper-floor ladder pair at (85, 85) — must be rejected
                {"id": 136688, "i": 1, "j": 1, "x": 21, "y": 21, "plane": 0, "type": 10, "rotation": 0},
                {"id": 136689, "i": 1, "j": 1, "x": 21, "y": 21, "plane": 1, "type": 10, "rotation": 0},
            ]
            (export / "location_configs.json").write_text(json.dumps(configs))
            (export / "locations/1_1.json").write_text(json.dumps(locations))

            scanned = scan_traversable_locs(export, active_squares={(1, 1)}, features_dir=features_dir)
            self.assertEqual([r.tuple_key() for r in scanned["stiles"]], [(69, 69, 0, 69, 70, 0, "Climb over Stile")])
            self.assertEqual(scanned["featureAliases"], [("0_3", "0_1")])
            self.assertEqual(
                [r.tuple_key() for r in scanned["railings"]],
                [(69, 72, 0, 70, 72, 0, "Squeeze-through Loose railing")],
            )
            self.assertEqual([r.tuple_key() for r in scanned["doors"]], [(72, 72, 0, 73, 72, 0, "Open Church door")])
            self.assertEqual(len(scanned["verticals"]), 2)
            self.assertTrue(all(r.from_x < 80 and r.to_x < 80 for r in scanned["verticals"]))

            # Round-trip Lua formatting, idempotent publish, and human-review diff report.
            output = root / "traversable_locs.lua"
            content = format_traversable_locs_lua(scanned)
            self.assertTrue(publish_traversable_locs(output, content))
            os.utime(output, ns=(1600000000000000000, 1600000000000000000))
            self.assertFalse(publish_traversable_locs(output, content))
            self.assertEqual(output.stat().st_mtime_ns, 1600000000000000000)

            parsed = read_existing_traversable_locs(output)
            for section in ("stiles", "railings", "doors", "verticals"):
                self.assertEqual(parsed[section], {r.tuple_key() for r in scanned[section]})

            empty_report = build_review_report(parsed, scanned, "fixture")
            self.assertIn("No new or removed traversable LOCs detected.", empty_report)
            initial_report = build_review_report({"stiles": set(), "railings": set(), "doors": set(), "verticals": set()}, scanned, "fixture")
            self.assertIn("| `doors` | 1 | +1 | -0 |", initial_report)
            self.assertIn("Open Church door", initial_report)


if __name__ == "__main__":
    unittest.main()
