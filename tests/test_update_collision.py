from contextlib import closing
import io
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import tempfile
import tarfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from update_collision import Plane, add_objects, cache_index_hashes, old_coverage, publish, square_key, terrain_planes, update
from collision_codec import decode_runs, read_groups
from test_fetch_collision_cache import container, reference


def set_reference(cache, squares, flags=0):
    entries = [(x + (z << 7), container(b""), 1, (0, 3)) for x, z in squares]
    with closing(sqlite3.connect(cache / "js5-5.jcache")) as connection, connection:
        connection.execute("UPDATE cache_index SET DATA=?", (reference(sorted(entries), flags=flags),))


def fixture(root, squares=((1, 1),)):
    export = root / "export"
    (export / "tiles").mkdir(parents=True)
    (export / "locations").mkdir()
    (export / "location_configs.json").write_text("[]")
    tiles = json.dumps({"dim": [4, 64, 64], "data": [{}] * 16384})
    for x, z in squares:
        (export / "tiles" / f"{x}_{z}.json").write_text(tiles)
    cache = root / "cache"
    cache.mkdir()
    for index in (5, 16):
        with closing(sqlite3.connect(cache / f"js5-{index}.jcache")) as connection, connection:
            connection.execute("CREATE TABLE cache_index (DATA BLOB)")
            connection.execute("INSERT INTO cache_index VALUES (?)", (reference([(0, container(b""), 1, (1,))]),))
    set_reference(cache, squares)
    return export, cache, root / "collision"


def published(output):
    return {path.name: (path.read_bytes(), path.stat().st_mtime_ns) for path in output.iterdir()}


def generated_at(output):
    return re.search(r'generatedAt="([^"]+)"', (output / "manifest.lua").read_text()).group(1)


class CollisionImportTests(unittest.TestCase):
    def test_packed_flags_and_upper_planes_survive_publication(self):
        with tempfile.TemporaryDirectory() as name:
            output = Path(name) / "collision"
            planes = [Plane() for _ in range(4)]
            planes[3].base[4095] = 63
            planes[3].corners = bytearray(4096)
            planes[3].corners[4095] = 15
            publish({(127, 255): planes, (4, 4): [Plane() for _ in range(4)]}, {5: "a", 16: "b"}, output)
            groups = read_groups(output)
            self.assertEqual(groups[(4, 4)], ("", "", "", ""))
            self.assertEqual(decode_runs(groups[(127, 255)][3])[4095], 63)
            self.assertEqual(decode_runs(groups[(127, 255)][7], 15)[4095], 15)
            self.assertEqual(old_coverage(output), {(127, 255), (4, 4)})

    def test_bridge_tiles_lower_once_without_underflow(self):
        data = [{}] * 16384
        data[66] = {"settings": 1}
        data[4096 + 66] = {"settings": 3}
        data[8192 + 66] = {"settings": 1}
        data[8192 + 67] = {"settings": 1}
        data[12288 + 68] = {"settings": 1}
        planes = terrain_planes({"dim": [4, 64, 64], "data": data})
        self.assertEqual([{i for i, value in enumerate(p.base) if value & 32} for p in planes],
                         [{66}, {66}, {67}, {68}])

    def test_rejects_incomplete_terrain_and_invalid_addressing(self):
        with self.assertRaises(ValueError):
            terrain_planes({"dim": [4, 64, 64], "data": []})
        self.assertEqual(square_key(Path("127_255.json")), (127, 255))
        for filename in ("128_1.json", "1_256.json", "-1_0.json"):
            with self.subTest(filename=filename), self.assertRaises(ValueError):
                square_key(Path(filename))

    def test_objects_do_not_manufacture_coverage_and_keep_corners(self):
        with tempfile.TemporaryDirectory() as name:
            export, _, _ = fixture(Path(name))
            (export / "location_configs.json").write_text('[{"id":1}]')
            location = {"id": 1, "i": 1, "j": 1, "x": 0, "y": 63, "plane": 0, "type": 1, "rotation": 0}
            (export / "locations/1_1.json").write_text(json.dumps([location, dict(location, plane=-1)]))
            squares = {(1, 1): [Plane() for _ in range(4)]}
            add_objects(export, squares)
            self.assertEqual(set(squares), {(1, 1)})
            self.assertEqual(squares[(1, 1)][0].corners[63], 1)
            self.assertFalse(any(squares[(1, 1)][0].base))

    def test_failed_config_export_preserves_existing_shards(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            output = root / "collision"
            output.mkdir()
            shard = output / "1.lua"
            shard.write_text('return {[1]={[0]={"AQ==",""}}}\n')
            original = published(output)
            with self.assertRaisesRegex(ValueError, "location_configs.json"):
                update(root / "missing-export", root / "cache", output)
            self.assertEqual(published(output), original)

    def test_identical_run_preserves_bytes_mtimes_generated_at_and_curated_files(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            (output / "curated.lua").write_text("return {handEdited=true}\n")
            for path in output.iterdir():
                os.utime(path, ns=(1600000000000000000, 1600000000000000000))
            original = published(output)
            update(export, cache, output)
            self.assertEqual(published(output), original)

    def test_changed_terrain_updates_only_affected_group_and_manifest(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), ((1, 1), (4, 1)))
            update(export, cache, output)
            original = published(output)
            tiles = {"dim": [4, 64, 64], "data": [{}] * 16384}
            tiles["data"][0] = {"settings": 1}
            (export / "tiles/1_1.json").write_text(json.dumps(tiles))
            update(export, cache, output)
            self.assertNotEqual(published(output)["0_0.lua"], original["0_0.lua"])
            self.assertNotEqual(published(output)["manifest.lua"], original["manifest.lua"])
            self.assertEqual(published(output)["1_0.lua"], original["1_0.lua"])

    def test_missing_referenced_terrain_rejected_even_with_removal_opt_in(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), ((1, 1), (4, 1)))
            update(export, cache, output)
            original = published(output)
            (export / "tiles/4_1.json").unlink()
            for opt_in in (False, True):
                with self.subTest(opt_in=opt_in), self.assertRaisesRegex(ValueError, "index 5"):
                    update(export, cache, output, allow_removed_mapsquares=opt_in)
                self.assertEqual(published(output), original)

    def test_source_removals_require_opt_in_and_preserve_unrelated_files(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), ((1, 1), (4, 1)))
            update(export, cache, output)
            (output / "curated.lua").write_text("return {}\n")
            original = published(output)
            (export / "tiles/4_1.json").unlink()
            set_reference(cache, ((1, 1),))
            with self.assertRaisesRegex(ValueError, "mapsquares missing"):
                update(export, cache, output)
            self.assertEqual(published(output), original)
            update(export, cache, output, allow_removed_mapsquares=True)
            self.assertFalse((output / "1_0.lua").exists())
            self.assertEqual(published(output)["curated.lua"], original["curated.lua"])

    def test_provenance_change_updates_manifest_once_without_replacing_data(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            set_reference(cache, ((1, 1),), flags=8)
            metadata = {"id": 42, "timestamp": "2026-12-01T00:00:00Z"}
            update(export, cache, output, source_metadata=metadata)
            current = published(output)
            self.assertEqual(current["0_0.lua"], original["0_0.lua"])
            self.assertNotEqual(current["manifest.lua"], original["manifest.lua"])
            self.assertIn("sourceCacheId=42", current["manifest.lua"][0].decode())
            update(export, cache, output, source_metadata=metadata)
            self.assertEqual(published(output), current)

    def test_hash_guards_preserve_old_output(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            expected = cache_index_hashes(cache)
            set_reference(cache, ((1, 1),), flags=8)
            with self.assertRaisesRegex(ValueError, "since the export started"):
                update(export, cache, output, expected_hashes=expected)
            self.assertEqual(published(output), original)
            def change_cache(_export, _squares):
                set_reference(cache, ((1, 1),), flags=4)
                return 0
            with patch("update_collision.add_objects", side_effect=change_cache):
                with self.assertRaisesRegex(ValueError, "during generation"):
                    update(export, cache, output)
            self.assertEqual(published(output), original)

    def test_invalid_configs_and_locations_leave_output_untouched(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            location = {"id": 1, "i": 1, "j": 1, "x": 0, "y": 0, "plane": 0, "type": 10, "rotation": 0}
            (export / "locations/1_1.json").write_text(json.dumps([location]))
            with self.assertRaisesRegex(ValueError, "missing location config"):
                update(export, cache, output)
            self.assertEqual(published(output), original)
            (export / "locations/1_1.json").rename(export / "locations/2_1.json")
            with self.assertRaisesRegex(ValueError, "no terrain"):
                update(export, cache, output)
            self.assertEqual(published(output), original)

    def test_v3_migration_reads_membership_not_discarded_flags(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            output.mkdir()
            (output / "1.lua").write_text('return {[1]={[0]={"","",""},[1]={"","",""},[2]={"","",""},[3]={"","",""}}}\n')
            (output / "manifest.lua").write_text("return {version=3,referenceMapSquareCount=2}\n")
            self.assertEqual(old_coverage(output), {(1, 1)})
            original = published(output)
            with self.assertRaisesRegex(ValueError, "old reference count"):
                update(export, cache, output)
            self.assertEqual(published(output), original)
            update(export, cache, output, allow_removed_mapsquares=True)
            self.assertFalse((output / "1.lua").exists())
            self.assertEqual(read_groups(output)[(1, 1)], ("", "", "", ""))

    def test_v3_migration_compares_runtime_and_reference_membership_independently(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            output.mkdir()
            def legacy(*zs):
                return ("return {" + ",".join(
                    f'[{z}]={{[0]={{"","",""}},[1]={{"","",""}},[2]={{"","",""}},[3]={{"","",""}}}}'
                    for z in zs) + "}\n").encode()
            (output / "1.lua").write_bytes(legacy(1, 2))
            (output / "manifest.lua").write_text("return {version=3,referenceMapSquareCount=2}\n")
            with tarfile.open(output.with_name("collision-reference.tar.xz"), "w:xz") as archive:
                data = legacy(1, 3)
                member = tarfile.TarInfo("1.lua")
                member.size = len(data)
                archive.addfile(member, io.BytesIO(data))
            self.assertEqual(old_coverage(output), {(1, 1), (1, 2), (1, 3)})
            original = published(output)
            with self.assertRaisesRegex(ValueError, "mapsquares missing"):
                update(export, cache, output)
            self.assertEqual(published(output), original)


if __name__ == "__main__":
    unittest.main()
