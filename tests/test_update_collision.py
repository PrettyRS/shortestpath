from contextlib import closing
import base64
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from update_collision import Plane, add_objects, cache_index_hashes, encode_plane, old_coverage, publish, terrain_planes, update
from collision_reference import decode_squares, reference_files, reference_path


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
            connection.execute("INSERT INTO cache_index VALUES (?)", (f"index-{index}".encode(),))
    return export, cache, root / "collision"


def published(output):
    return {path.name: (path.read_bytes(), path.stat().st_mtime_ns) for path in output.iterdir()}


def generated_at(output):
    return re.search(r'generatedAt="([^"]+)"', (output / "manifest.lua").read_text()).group(1)


class CollisionImportTests(unittest.TestCase):
    def setUp(self):
        self.entries = patch("update_collision.load_reachability", return_value=(
            [(x, 64, level) for x in (64, 128) for level in range(4)], []))
        self.entries.start()
        self.addCleanup(self.entries.stop)

    def test_tile_indices_and_multibyte_object_flags(self):
        plane = Plane({0, 127, 4095}, {0: 2, 128: 511})
        terrain, objects = encode_plane(plane)
        self.assertEqual(base64.b64decode(terrain), bytes([1, 127, 128, 31]))
        self.assertEqual(base64.b64decode(objects), bytes([1, 2, 128, 1, 255, 3]))
        self.assertEqual(encode_plane(Plane()), ("", ""))

    def test_bridge_tiles_lower_collision_without_underflow(self):
        data = [{}] * 16384
        data[66] = {"settings": 1}
        data[4096 + 66] = {"settings": 3}
        data[8192 + 66] = {"settings": 1}
        data[8192 + 67] = {"settings": 1}
        planes = terrain_planes({"dim": [4, 64, 64], "data": data})
        self.assertEqual(planes[0].nomove, {66})
        self.assertEqual(planes[1].nomove, {66})
        self.assertEqual(planes[2].nomove, {67})
        self.assertEqual(planes[3].nomove, set())

    def test_rejects_incomplete_terrain(self):
        with self.assertRaises(ValueError):
            terrain_planes({"dim": [4, 64, 64], "data": []})

    def test_object_edges_do_not_create_open_unmapped_terrain(self):
        with tempfile.TemporaryDirectory() as name:
            export = Path(name)
            (export / "locations").mkdir()
            (export / "location_configs.json").write_text(json.dumps([{"id": 1}]))
            (export / "locations" / "1_1.json").write_text(json.dumps([
                {"id": 1, "i": 1, "j": 1, "x": 0, "y": 0, "plane": 0, "type": 0, "rotation": 0}
            ]))
            squares = {(1, 1): [Plane() for _ in range(4)]}
            add_objects(export, squares)
            self.assertEqual(set(squares), {(1, 1)})
            self.assertEqual(squares[(1, 1)][0].objects, {0: 2})

    def test_failed_config_export_preserves_existing_shards(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            output = root / "collision"
            output.mkdir()
            shard = output / "1.lua"
            original = "return {[1]={[0]={\"AQ==\",\"\"}}}\n"
            shard.write_text(original)
            with self.assertRaisesRegex(ValueError, "location_configs.json"):
                update(root / "missing-export", root / "cache", output)
            self.assertEqual(shard.read_text(), original)
            self.assertEqual(list(output.iterdir()), [shard])


    def test_identical_run_leaves_manifest_shard_and_curated_files_untouched(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            (output / "curated.lua").write_text("return {handEdited=true}\n")
            for path in output.iterdir():
                os.utime(path, ns=(1_600_000_000_000_000_000, 1_600_000_000_000_000_000))
            original = published(output)
            update(export, cache, output)
            self.assertEqual(published(output), original)

    def test_changed_terrain_updates_shard_and_manifest(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), squares=((1, 1), (2, 1)))
            update(export, cache, output)
            os.utime(output / "2.lua", ns=(1_600_000_000_000_000_000, 1_600_000_000_000_000_000))
            original = published(output)
            previous_generated = generated_at(output)
            tiles = {"dim": [4, 64, 64], "data": [{}] * 16384}
            tiles["data"][0] = {"settings": 1}
            (export / "tiles" / "1_1.json").write_text(json.dumps(tiles))
            update(export, cache, output)
            self.assertNotEqual((output / "1.lua").read_bytes(), original["1.lua"][0])
            self.assertNotEqual((output / "manifest.lua").read_bytes(), original["manifest.lua"][0])
            self.assertEqual(published(output)["2.lua"], original["2.lua"])
            self.assertNotEqual(generated_at(output), previous_generated)

    def test_missing_mapsquare_rejected_before_publication_unless_opted_in(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), squares=((1, 1), (2, 1)))
            update(export, cache, output)
            (output / "curated.lua").write_text("return {handEdited=true}\n")
            original = published(output)
            (export / "tiles" / "2_1.json").unlink()
            with self.assertRaisesRegex(ValueError, "mapsquares missing"):
                update(export, cache, output)
            self.assertEqual(published(output), original)
            update(export, cache, output, allow_removed_mapsquares=True)
            self.assertFalse((output / "2.lua").exists())
            self.assertIn("mapSquareCount=1", (output / "manifest.lua").read_text())
            self.assertEqual(published(output)["curated.lua"], original["curated.lua"])

    def test_source_hash_change_updates_provenance_once_without_replacing_shard(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            old_manifest = (output / "manifest.lua").read_bytes()
            old_generated = generated_at(output)
            shard = output / "1.lua"
            os.utime(shard, ns=(1_600_000_000_000_000_000, 1_600_000_000_000_000_000))
            old_shard = published(output)["1.lua"]
            with closing(sqlite3.connect(cache / "js5-5.jcache")) as connection, connection:
                connection.execute("UPDATE cache_index SET DATA=?", (b"new-index-5",))
            expected = cache_index_hashes(cache)
            update(export, cache, output, expected_hashes=expected)
            self.assertEqual(published(output)["1.lua"], old_shard)
            self.assertNotEqual((output / "manifest.lua").read_bytes(), old_manifest)
            self.assertNotEqual(generated_at(output), old_generated)
            self.assertIn(expected[5], (output / "manifest.lua").read_text())
            published_once = published(output)
            update(export, cache, output, expected_hashes=expected)
            self.assertEqual(published(output), published_once)

    def test_export_source_hash_mismatch_fails_before_reading_export_or_publishing(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            expected = cache_index_hashes(cache)
            with closing(sqlite3.connect(cache / "js5-5.jcache")) as connection, connection:
                connection.execute("UPDATE cache_index SET DATA=?", (b"changed-during-export",))
            (export / "tiles" / "1_1.json").write_text("invalid json")
            with self.assertRaisesRegex(ValueError, "cache indexes changed since the export started"):
                update(export, cache, output, expected_hashes=expected)
            self.assertEqual(published(output), original)

    def test_cache_changing_during_generation_fails_before_publication(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            expected = cache_index_hashes(cache)

            def change_cache(_export, _squares):
                with closing(sqlite3.connect(cache / "js5-16.jcache")) as connection, connection:
                    connection.execute("UPDATE cache_index SET DATA=?", (b"changed-during-generation",))
                return 0

            with patch("update_collision.add_objects", side_effect=change_cache):
                with self.assertRaisesRegex(ValueError, "cache indexes changed during generation"):
                    update(export, cache, output, expected_hashes=expected)
            self.assertEqual(published(output), original)

    def test_reference_preserves_pruned_squares_for_corrected_entries(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), squares=((1, 1), (3, 1)))
            update(export, cache, output)
            self.assertFalse((output / "3.lua").exists())
            reference = reference_path(output)
            original_reference = reference.read_bytes(), reference.stat().st_mtime_ns
            files = reference_files(reference)
            restored = decode_squares(files, Plane)
            self.assertEqual(set(restored), {(1, 1), (3, 1)})
            self.assertEqual(old_coverage(output), set(restored))
            with patch("update_collision.load_reachability", return_value=(
                    [(64, 64, 0), (192, 64, 0)], [])):
                publish(restored, cache_index_hashes(cache), output, source_files=files)
            self.assertTrue((output / "3.lua").exists())
            self.assertEqual((reference.read_bytes(), reference.stat().st_mtime_ns), original_reference)

    def test_reference_keeps_flags_omitted_from_runtime(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            tiles = {"dim": [4, 64, 64], "data": [{}] * 16384}
            # A sealed plane outside the seeded ground floor is omitted.
            tiles["data"][4096 + 127] = {"settings": 1}
            (export / "tiles" / "1_1.json").write_text(json.dumps(tiles))
            with patch("update_collision.load_reachability", return_value=([(64, 64, 0)], [])):
                update(export, cache, output)
            restored = decode_squares(reference_files(reference_path(output)), Plane)
            self.assertEqual(restored[(1, 1)][1].nomove, {127})
            self.assertIn('[1]={"","",""}', (output / "1.lua").read_text())

    def test_missing_unreachable_reference_square_is_still_rejected(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name), squares=((1, 1), (3, 1)))
            update(export, cache, output)
            self.assertFalse((output / "3.lua").exists())
            original = published(output)
            reference = reference_path(output).read_bytes()
            (export / "tiles" / "3_1.json").unlink()
            with self.assertRaisesRegex(ValueError, "mapsquares missing"):
                update(export, cache, output)
            self.assertEqual(published(output), original)
            self.assertEqual(reference_path(output).read_bytes(), reference)

    def test_no_reachable_tiles_does_not_replace_runtime_or_reference(self):
        with tempfile.TemporaryDirectory() as name:
            export, cache, output = fixture(Path(name))
            update(export, cache, output)
            original = published(output)
            reference = reference_path(output).read_bytes()
            with patch("update_collision.load_reachability", return_value=([], [])):
                with self.assertRaisesRegex(ValueError, "no collision tiles reachable"):
                    update(export, cache, output)
            self.assertEqual(published(output), original)
            self.assertEqual(reference_path(output).read_bytes(), reference)

    def test_reference_rejects_pruned_input_instead_of_losing_original_flags(self):
        with self.assertRaisesRegex(ValueError, "unpruned"):
            decode_squares({"1.lua": b'return {[1]={[0]={"","",""},[1]={"","",""},[2]={"","",""},[3]={"","",""}}}\n'}, Plane)


if __name__ == "__main__":
    unittest.main()
