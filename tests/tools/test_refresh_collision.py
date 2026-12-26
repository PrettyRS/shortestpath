from contextlib import closing
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import struct
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import fetch_collision_cache as fetcher
import js5
from refresh_collision import refresh
from collision_cache_fixture import container, reference


ROOT = Path(__file__).resolve().parents[2]


class RefreshCollisionTests(unittest.TestCase):
    def run_refresh(self, root, *arguments):
        output = root / "collision"
        output.mkdir()
        shard = output / "1.lua"
        shard.write_text("return {[1]={[0]={\"AQ==\",\"\"}}}\n")
        original = shard.read_bytes()
        result = subprocess.run(
            [sys.executable, "-B", str(ROOT / "tools" / "refresh_collision.py"),
             "--work-dir", str(root / "work"), "--output", str(output), *map(str, arguments)],
            capture_output=True,
            text=True,
            timeout=5,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(shard.read_bytes(), original)
        self.assertEqual(list(output.iterdir()), [shard])
        self.assertEqual(list((root / "work").glob("collision-export-*")), [])
        return result

    def test_missing_local_cache_does_not_build_or_replace_output(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            result = self.run_refresh(root, "--cache", root / "missing-cache")
            self.assertIn("Collision refresh failed", result.stderr)

    def test_exporter_failure_does_not_publish_partial_exports(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            cache = root / "cache"
            cache.mkdir()
            for index in (5, 16):
                with closing(sqlite3.connect(cache / f"js5-{index}.jcache")) as connection, connection:
                    connection.execute("CREATE TABLE cache_index (DATA BLOB)")
                    connection.execute("INSERT INTO cache_index VALUES (?)", (b"fixture reference",))
            exporter = root / "failing-exporter"
            exporter.write_text('#!/bin/sh\nprintf partial > "$4/location_configs.json"\nexit 7\n')
            exporter.chmod(0o755)
            result = self.run_refresh(root, "--cache", cache, "--exporter", exporter)
            self.assertIn("exit status 7", result.stderr)

    def test_real_reader_sparse_children_independent_flags_and_lua_movement(self):
        exporter = Path(os.environ.get("COLLISION_EXPORTER", ROOT / ".cache/collision/bin/rs3"))
        if not exporter.is_file() or not os.access(exporter, os.X_OK):
            self.skipTest("pinned patched collision exporter unavailable")
        self.assertTrue(exporter.is_file() and os.access(exporter, os.X_OK),
                        "build the pinned patched exporter and set COLLISION_EXPORTER")

        def striped(children):
            payload = bytearray().join(children)
            previous = 0
            for child in children:
                payload += struct.pack(">i", len(child) - previous)
                previous = len(child)
            payload.append(1)
            return container(bytes(payload))

        settings = {130: 1, 4096 + 130: 3, 8192 + 130: 1, 12288 + 195: 1}
        tiles = bytearray(b"jagx\x01")
        for index in range(16384):
            tiles.extend((2, settings[index]) if index in settings else (0,))
        tiles.extend(bytes(8))
        map_group = striped((bytes.fromhex("02 42 28 00 00"), bytes(tiles)))
        config_group = striped((bytes.fromhex("0e 02 0f 03 00"), bytes.fromhex("11 00")))

        for flags in (0, 4, 8, 12):
            with self.subTest(flags=flags), tempfile.TemporaryDirectory() as name:
                root = Path(name)
                cache = root / "cache"
                cache.mkdir()
                for index, group_id, payload, children in (
                    (5, 129, map_group, (0, 3)), (16, 0, config_group, (1, 5))
                ):
                    raw_reference = reference([(group_id, payload, 0x12345, children)], flags=flags)
                    groups = js5.reference_groups(raw_reference)
                    with patch.object(fetcher, "_get", return_value=payload):
                        fetcher._populate_index(index, raw_reference, groups,
                                                cache / f"js5-{index}.jcache", root / "absent")
                dump = root / "dump"
                subprocess.run([str(exporter), "--input", str(cache), "--output", str(dump),
                                "--dump", "tiles_each", "locations_each", "location_configs"],
                               check=True, capture_output=True, text=True, timeout=10)
                decoded_tiles = json.loads((dump / "tiles/1_1.json").read_text())
                self.assertEqual(decoded_tiles["dim"], [4, 64, 64])
                self.assertEqual({i: tile["settings"] for i, tile in enumerate(decoded_tiles["data"])
                                  if tile["settings"] is not None}, settings)
                locations = json.loads((dump / "locations/1_1.json").read_text())
                self.assertEqual(len(locations), 1)
                self.assertEqual({key: locations[0][key] for key in
                                  ("id", "i", "j", "x", "y", "plane", "type", "rotation")},
                                 {"id": 1, "i": 1, "j": 1, "x": 1, "y": 1, "plane": 0, "type": 10, "rotation": 0})
                configs = {row["id"]: row for row in json.loads((dump / "location_configs.json").read_text())}
                self.assertEqual(set(configs), {1, 5})
                self.assertEqual((configs[1]["dim_x"], configs[1]["dim_y"]), (2, 3))
                self.assertIs(configs[5]["unknown_17"], False)
                from update_collision import update
                output = root / "collision"
                update(dump, cache, output)
                lua = r'''
local Collision = require("src/collision/grid")
local output = OUTPUT
Collision._SetLoaderForTests(function(name)
    local stem = name:match("^data/generated/collision/([^/]+)$")
    if stem then return assert(loadfile(output .. "/" .. stem .. ".lua"))() end
    return require(name)
end)
assert(Collision.HasMapSquare(64, 64))
assert(not Collision.CanStep(64, 65, 65, 65, 0), "2x3 object footprint must block entry")
assert(Collision.CanStep(64, 68, 65, 68, 0), "ordinary adjacent edge remains open")
assert(not Collision.CanStep(66, 65, 66, 66, 0), "bridge-adjusted terrain remains blocked")
assert(not Collision.CanStep(66, 65, 66, 66, 1), "terrain lowers once")
assert(Collision.CanStep(66, 65, 66, 66, 2), "lowered terrain does not remain on old plane")
assert(not Collision.CanStep(67, 66, 67, 67, 3), "plane 3 terrain survives")
'''
                subprocess.run(["lua5.4", "-"], input=lua.replace("OUTPUT", json.dumps(str(output))),
                               check=True, text=True, capture_output=True, cwd=ROOT, timeout=5)

    def test_local_refresh_reports_hashes_without_invented_archive_identity(self):
        exporter = Path(os.environ.get("COLLISION_EXPORTER", ROOT / ".cache/collision/bin/rs3"))
        if not exporter.is_file() or not os.access(exporter, os.X_OK):
            self.skipTest("pinned patched collision exporter unavailable")
        self.assertTrue(exporter.is_file() and os.access(exporter, os.X_OK))
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            from test_update_collision import fixture
            export, cache, output = fixture(root)
            work = root / "work"
            summary = root / "summary"
            args = SimpleNamespace(cache=cache, cache_id=None, work_dir=work, exporter=exporter,
                                   output=output, allow_removed_mapsquares=False)
            def export_fixture(command, **_kwargs):
                import shutil
                shutil.copytree(export, Path(command[4]), dirs_exist_ok=True)
            with patch("refresh_collision.subprocess.run", side_effect=export_fixture), \
                    patch.dict(os.environ, GITHUB_STEP_SUMMARY=str(summary)):
                refresh(args)
            manifest = (output / "manifest.lua").read_text()
            self.assertIn("sourceIndexSHA256=", manifest)
            self.assertNotIn("sourceCacheId=", manifest)
            self.assertIn("Local cache; no OpenRS2 archive identity", summary.read_text())
            self.assertIn("ZIP/deflate bytes:", summary.read_text())


if __name__ == "__main__":
    unittest.main()
