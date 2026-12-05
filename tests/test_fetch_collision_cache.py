from contextlib import closing
import hashlib
import json
from pathlib import Path
import sqlite3
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import fetch_collision_cache as fetcher
import js5
from collision_cache_fixture import catalog_entry, container, native, native_files, reference, signed_crc, striped
from collision_cache_server_fixture import CacheServerFixture


class FetchCollisionCacheTests(CacheServerFixture, unittest.TestCase):
    def test_select_latest_complete_jagex_live_english_not_oldschool_or_beta(self):
        self.set_catalog(
            catalog_entry(11, "2026-12-01T12:00:00Z"),
            catalog_entry(12, "2026-12-01T12:00:00.500Z"),
            catalog_entry(13, "2026-12-02T12:00:00Z", valid_groups=449),
            catalog_entry(14, "2026-12-03T12:00:00Z", game="oldschool"),
            catalog_entry(15, "2026-12-04T12:00:00Z", environment="beta"),
            catalog_entry(16, "2026-12-05T12:00:00Z", language="de"),
            catalog_entry(17, "2026-12-06T12:00:00Z", sources=["Third party"]),
        )
        entries = [(0, container(b"tiles"), 14, [0])]
        ref5 = self.set_index(12, 5, entries, flags=15, compression=2)
        ref16 = self.set_index(12, 16, entries, protocol=6, flags=2, compression=1)
        metadata = fetcher.fetch_cache(self.output)
        self.assertEqual(metadata["id"], 12)
        self.assertEqual(metadata, json.loads((self.output / "cache-source.json").read_text()))
        self.assertEqual(metadata["builds"], [{"major": 952, "minor": 1}])
        self.assertEqual(metadata["cache_url"], f"{fetcher.BASE_URL}/caches/runescape/12")
        self.assertEqual(metadata["catalog_url"], f"{fetcher.BASE_URL}/caches.json")
        self.assertEqual(metadata["formatVersion"], 2)
        self.assertEqual(metadata["indexGroupCounts"], {"5": 1, "16": 1})
        self.assertEqual(metadata["referenceSHA256"], {
            "5": hashlib.sha256(ref5).hexdigest(),
            "16": hashlib.sha256(ref16).hexdigest(),
        })
        self.assertEqual(metadata["completeness"], {
            "indexes": 68, "validIndexes": 68, "groups": 450, "validGroups": 450,
        })
        for index, ref in ((5, ref5), (16, ref16)):
            with closing(sqlite3.connect(self.output / f"js5-{index}.jcache")) as db:
                self.assertEqual(db.execute("PRAGMA user_version").fetchone()[0], 2)
                self.assertEqual(db.execute("SELECT DATA FROM cache_index").fetchone()[0],
                                 native(js5.decompress_container(ref, js5.MAX_REFERENCE_SIZE)))
                self.assertEqual(db.execute("SELECT COUNT(*) FROM cache_index").fetchone()[0], 1)
            expected = native(b"tiles")
            self.assertEqual(self.rows(index), [(0, expected, signed_crc(entries[0][1]) + 1, 14)])
            self.assertEqual(self.row_hashes(index), [(0, hashlib.sha256(expected).hexdigest())])

    def test_explicit_complete_id_can_choose_older_cache(self):
        self.set_catalog(catalog_entry(11), catalog_entry(12, "2026-12-02T12:00:00Z"))
        entries = [(1, container(b"older"), 3, [0])]
        self.set_index(11, 5, entries)
        self.set_index(11, 16, entries)
        self.assertEqual(fetcher.fetch_cache(self.output, 11)["id"], 11)
        self.assertEqual(self.rows(5)[0][1], native(b"older"))

    def test_explicit_id_requires_same_completeness_and_identity(self):
        invalid = [
            catalog_entry(18, valid_indexes=67),
            catalog_entry(19, groups=None),
            catalog_entry(20, indexes=0, valid_indexes=0),
            catalog_entry(21, game="oldschool"),
            catalog_entry(22, environment="beta"),
            catalog_entry(23, language="fr"),
            catalog_entry(24, sources=["Anonymous"]),
        ]
        self.set_catalog(catalog_entry(12), *invalid)
        for cache_id in [18, 19, 20, 21, 22, 23, 24, 999]:
            with self.subTest(cache_id=cache_id), self.assertRaisesRegex(ValueError, "complete Jagex"):
                fetcher.fetch_cache(self.output, cache_id)
        self.assertFalse(self.output.exists())

    def test_no_complete_cache_errors_instead_of_falling_back(self):
        self.set_catalog(catalog_entry(2, valid_indexes=None), catalog_entry(3, environment="beta"))
        with self.assertRaisesRegex(ValueError, "no complete Jagex"):
            fetcher.fetch_cache(self.output)
        self.assertFalse(self.output.exists())

    def test_protocol7_sparse_ids_named_hashed_sized_and_four_compressions(self):
        raw = container(striped((b"ab", b"x"), (b"c", b"yz")), 0)
        gzip_group = container(b"gzip group", 2)
        bzip_group = container(b"bzip group", 1)
        lzma_group = container(b"lzma group", 3)
        entries = [
            (0, raw, -9, [0, 32770]),
            (33000, gzip_group, 65538, [7]),
            (66000, bzip_group, 17, [1]),
            (99000, lzma_group, 18, [2]),
        ]
        ref = reference(entries, protocol=7, flags=15, compression=2)
        self.assertEqual(js5.reference_groups(ref), {
            group_id: js5.GroupReference(signed_crc(payload), version, tuple(children))
            for group_id, payload, version, children in entries
        })
        self.set_catalog(catalog_entry(7))
        self.set_index(7, 5, entries, flags=15, compression=2)
        self.set_index(7, 16, [(0, raw, 1, [0, 32770])], protocol=5, compression=0)
        fetcher.fetch_cache(self.output, 7)
        self.assertEqual(self.rows(5), [
            (group_id, js5.native_group(payload, tuple(children)), signed_crc(payload) + 1, version)
            for group_id, payload, version, children in entries
        ])
        self.assertEqual(native_files(self.rows(5)[0][1], 2), (b"abc", b"xyz"))


    def test_bad_group_payload_leaves_previous_databases_and_source_untouched(self):
        self.set_catalog(catalog_entry(10))
        first = container(b"first", 0)
        changed = container(b"changed", 0)
        self.set_index(10, 5, [(0, first, 1, [0])])
        self.set_index(10, 16, [(0, first, 1, [0])])
        fetcher.fetch_cache(self.output)
        original = {name: (self.output / name).read_bytes() for name in
                    ("js5-5.jcache", "js5-16.jcache", "cache-source.json")}
        self.set_catalog(catalog_entry(11, "2026-12-02T12:00:00Z"))
        self.set_index(11, 5, [(0, first, 1, [0])])
        self.set_index(11, 16, [(0, changed, 2, [0])])
        bad = f"/caches/runescape/archives/16/groups/0/versions/2/checksums/{signed_crc(changed)}.dat"
        self.routes[bad] = container(b"corrupt", 0)
        with self.assertRaisesRegex(ValueError, "CRC mismatch"):
            fetcher.fetch_cache(self.output)
        for name, old_bytes in original.items():
            self.assertEqual((self.output / name).read_bytes(), old_bytes)

    def test_bad_stripes_and_reference_leave_published_pair_untouched(self):
        self.set_catalog(catalog_entry(10))
        original_group = container(b"first")
        entries = [(1, original_group, 1, [0])]
        self.set_index(10, 5, entries)
        self.set_index(10, 16, entries)
        fetcher.fetch_cache(self.output)
        names = ("js5-5.jcache", "js5-16.jcache", "cache-source.json")
        original = {name: (self.output / name).read_bytes() for name in names}

        self.set_catalog(catalog_entry(11, "2026-12-02T12:00:00Z"))
        self.set_index(11, 5, entries)
        malformed = container(b"not-a-stripe-table")
        self.set_index(11, 16, [(2, malformed, 2, [0, 3])])
        with self.assertRaises(ValueError):
            fetcher.fetch_cache(self.output)
        self.assertEqual({name: (self.output / name).read_bytes() for name in names}, original)

        reference_url = "/caches/runescape/11/archives/255/groups/16.dat"
        self.routes[reference_url] = self.routes[reference_url][:-1]
        with self.assertRaises(ValueError):
            fetcher.fetch_cache(self.output)
        self.assertEqual({name: (self.output / name).read_bytes() for name in names}, original)

    def test_wire_database_and_bad_native_layout_are_refetched(self):
        self.set_catalog(catalog_entry(10))
        wire = container(b"\x01single-child")
        entries = [(1, wire, 1, [7])]
        self.set_index(10, 5, entries)
        self.set_index(10, 16, entries)
        self.output.mkdir()
        with closing(sqlite3.connect(self.output / "js5-5.jcache")) as db, db:
            db.execute("PRAGMA user_version=1")
            db.execute("CREATE TABLE cache (KEY INTEGER PRIMARY KEY, DATA BLOB, CRC INTEGER, VERSION INTEGER)")
            db.execute("INSERT INTO cache VALUES (?, ?, ?, ?)",
                       (1, wire + b"\0\x01", signed_crc(wire) + 1, 1))
        path = f"/caches/runescape/archives/5/groups/1/versions/1/checksums/{signed_crc(wire)}.dat"
        fetcher.fetch_cache(self.output)
        self.assertEqual(self.requests[path], 1)
        self.assertEqual(self.rows(5)[0][1], native(b"\x01single-child"))
        wire_filled = wire + b"\0\x01"
        with closing(sqlite3.connect(self.output / "js5-5.jcache")) as db, db:
            db.execute("UPDATE cache SET DATA=?, DATA_SHA256=? WHERE KEY=1",
                       (wire_filled, hashlib.sha256(wire_filled).hexdigest()))
        fetcher.fetch_cache(self.output)
        self.assertEqual(self.requests[path], 2)
        self.assertEqual(self.rows(5)[0][1], native(b"\x01single-child"))

        multi = container(striped((b"one", b"two")))
        self.set_index(10, 5, [(1, multi, 2, [0, 7])])
        fetcher.fetch_cache(self.output)
        multi_path = f"/caches/runescape/archives/5/groups/1/versions/2/checksums/{signed_crc(multi)}.dat"
        self.assertEqual(self.requests[multi_path], 1)

        malformed = native(b"\x01" + struct.pack(">3i", 13, 15, 14) + b"x")
        with closing(sqlite3.connect(self.output / "js5-5.jcache")) as db, db:
            db.execute("UPDATE cache SET DATA=?, DATA_SHA256=? WHERE KEY=1",
                       (malformed, hashlib.sha256(malformed).hexdigest()))
        fetcher.fetch_cache(self.output)
        self.assertEqual(self.requests[multi_path], 2)
        self.assertEqual(native_files(self.rows(5)[0][1], 2), (b"one", b"two"))

    def test_incremental_reuses_only_verified_groups_and_removes_absent_groups(self):
        self.set_catalog(catalog_entry(10))
        kept = container(b"kept", 0)
        removed = container(b"removed", 2)
        entries5 = [(1, kept, 1, [0]), (2, removed, 2, [0])]
        self.set_index(10, 5, entries5)
        self.set_index(10, 16, [(0, kept, 3, [0])])
        fetcher.fetch_cache(self.output)
        group_urls = [path for path in self.routes if "/versions/" in path]
        requests_before = {path: self.requests[path] for path in group_urls}

        self.set_catalog(catalog_entry(11, "2026-12-02T12:00:00Z"))
        self.set_index(11, 5, [entries5[0]])
        self.set_index(11, 16, [(0, kept, 3, [0])])
        fetcher.fetch_cache(self.output)
        self.assertEqual(self.rows(5), [(1, native(b"kept"), signed_crc(kept) + 1, 1)])
        self.assertEqual({path: self.requests[path] for path in group_urls}, requests_before)

        with closing(sqlite3.connect(self.output / "js5-5.jcache")) as db, db:
            db.execute("UPDATE cache SET DATA=? WHERE KEY=1", (native(b"tampered"),))
        fetcher.fetch_cache(self.output)
        kept_url = f"/caches/runescape/archives/5/groups/1/versions/1/checksums/{signed_crc(kept)}.dat"
        self.assertEqual(self.requests[kept_url], requests_before[kept_url] + 1)
        self.assertEqual(self.rows(5)[0][1], native(b"kept"))

        updated = container(b"updated", 1)
        self.set_index(11, 5, [(1, updated, 4, [0])])
        fetcher.fetch_cache(self.output)
        updated_url = f"/caches/runescape/archives/5/groups/1/versions/4/checksums/{signed_crc(updated)}.dat"
        self.assertEqual(self.requests[updated_url], 1)
        self.assertEqual(self.requests[kept_url], requests_before[kept_url] + 1)
        self.assertEqual(self.rows(5), [(1, native(b"updated"), signed_crc(updated) + 1, 4)])


if __name__ == "__main__":
    unittest.main()
