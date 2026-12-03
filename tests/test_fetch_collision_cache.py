from contextlib import closing
import bz2
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import gzip
import hashlib
import json
import lzma
from pathlib import Path
import sqlite3
import struct
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import fetch_collision_cache as fetcher


def signed_crc(data):
    crc = zlib.crc32(data)
    return crc - 0x100000000 if crc & 0x80000000 else crc


def container(data, compression=0):
    if compression == 0:
        return b"\x00" + struct.pack(">I", len(data)) + data
    if compression == 1:
        encoded = bz2.compress(data, compresslevel=1)[4:]
    elif compression == 2:
        encoded = gzip.compress(data, mtime=0)
    elif compression == 3:
        alone = lzma.compress(data, format=lzma.FORMAT_ALONE)
        encoded = alone[:5] + alone[13:]
    else:
        raise ValueError(compression)
    return bytes([compression]) + struct.pack(">II", len(encoded), len(data)) + encoded


def native(data):
    return b"ZLB\x01" + struct.pack(">I", len(data)) + zlib.compress(data)


def striped(*stripes):
    """Create a wire-format multi-child payload from each stripe's child segments."""
    data = bytearray()
    table = bytearray()
    for parts in stripes:
        previous = 0
        for part in parts:
            data += part
            table += struct.pack(">i", len(part) - previous)
            previous = len(part)
    return bytes(data + table + bytes([len(stripes)]))


def native_files(encoded, count):
    payload = fetcher._decompress_container(encoded, fetcher.MAX_REFERENCE_SIZE)
    offsets = struct.unpack_from(f">{count + 1}i", payload, 1)
    return tuple(payload[start:end] for start, end in zip(offsets, offsets[1:]))


def smart32(number):
    return struct.pack(">I", number | 0x80000000) if number >= 0x7FFF else struct.pack(">H", number)


def reference(entries, protocol=7, flags=0, compression=0):
    """Build a real JS5 reference from (group ID, container, version, child IDs)."""
    number = smart32 if protocol == 7 else lambda value: struct.pack(">H", value)
    raw = bytearray([protocol])
    if protocol >= 6:
        raw += struct.pack(">i", 32)
    raw.append(flags)
    raw += number(len(entries))
    previous = 0
    for group_id, _, _, _ in entries:
        raw += number(group_id - previous)
        previous = group_id
    if flags & 1:
        raw += b"\x12\x34\x56\x78" * len(entries)
    for _, payload, _, _ in entries:
        raw += struct.pack(">i", signed_crc(payload))
    if flags & 8:
        raw += struct.pack(">i", -42) * len(entries)
    if flags & 2:
        raw += bytes(range(64)) * len(entries)
    if flags & 4:
        raw += struct.pack(">II", 128, 256) * len(entries)
    for _, _, version, _ in entries:
        raw += struct.pack(">i", version)
    for _, _, _, children in entries:
        raw += number(len(children))
    for _, _, _, children in entries:
        previous = 0
        for child_id in children:
            raw += number(child_id - previous)
            previous = child_id
    if flags & 1:
        raw += b"\x87\x65\x43\x21" * sum(len(children) for _, _, _, children in entries)
    return container(bytes(raw), compression)


def catalog_entry(cache_id, timestamp="2026-12-01T12:00:00Z", **changes):
    item = {
        "id": cache_id,
        "scope": "runescape",
        "game": "runescape",
        "environment": "live",
        "language": "en",
        "sources": ["Jagex"],
        "timestamp": timestamp,
        "builds": [{"major": 952, "minor": 1}],
        "indexes": 68,
        "valid_indexes": 68,
        "groups": 450,
        "valid_groups": 450,
    }
    item.update(changes)
    return item


class FetchCollisionCacheTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.output = Path(self.temp.name) / "cache"
        self.routes = {}
        self.requests = Counter()
        lock = threading.Lock()
        routes, requests = self.routes, self.requests

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                with lock:
                    requests[self.path] += 1
                    data = routes.get(self.path)
                if data is None:
                    self.send_error(404)
                    return
                self.send_response(200)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *_):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.thread.join)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        base_url = f"http://127.0.0.1:{self.server.server_port}"
        patched = patch.object(fetcher, "BASE_URL", base_url)
        patched.start()
        self.addCleanup(patched.stop)

    def set_catalog(self, *entries):
        self.routes["/caches.json"] = json.dumps(entries).encode()

    def set_index(self, cache_id, index, entries, protocol=7, flags=0, compression=0):
        ref = reference(entries, protocol, flags, compression)
        self.routes[f"/caches/runescape/{cache_id}/archives/255/groups/{index}.dat"] = ref
        for group_id, payload, version, _ in entries:
            path = (f"/caches/runescape/archives/{index}/groups/{group_id}"
                    f"/versions/{version}/checksums/{signed_crc(payload)}.dat")
            self.routes[path] = payload
        return ref

    def rows(self, index):
        with closing(sqlite3.connect(self.output / f"js5-{index}.jcache")) as db:
            return db.execute("SELECT KEY, DATA, CRC, VERSION FROM cache ORDER BY KEY").fetchall()

    def row_hashes(self, index):
        with closing(sqlite3.connect(self.output / f"js5-{index}.jcache")) as db:
            return db.execute("SELECT KEY, DATA_SHA256 FROM cache ORDER BY KEY").fetchall()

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
                                 native(fetcher._decompress_container(ref, fetcher.MAX_REFERENCE_SIZE)))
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
        self.assertEqual(fetcher._reference_groups(ref), {
            group_id: fetcher.GroupReference(signed_crc(payload), version, tuple(children))
            for group_id, payload, version, children in entries
        })
        self.set_catalog(catalog_entry(7))
        self.set_index(7, 5, entries, flags=15, compression=2)
        self.set_index(7, 16, [(0, raw, 1, [0, 32770])], protocol=5, compression=0)
        fetcher.fetch_cache(self.output, 7)
        self.assertEqual(self.rows(5), [
            (group_id, fetcher._native_group(payload, tuple(children)), signed_crc(payload) + 1, version)
            for group_id, payload, version, children in entries
        ])
        self.assertEqual(native_files(self.rows(5)[0][1], 2), (b"abc", b"xyz"))

    def test_protocol5_6_7_reference_compressions_and_malformed_lengths(self):
        entries = [(1, container(b"group"), 93, [0, 2])]
        for protocol, compression in ((5, 0), (6, 1), (7, 2), (7, 3)):
            with self.subTest(protocol=protocol, compression=compression):
                ref = reference(entries, protocol=protocol, flags=7, compression=compression)
                self.assertEqual(fetcher._reference_groups(ref), {
                    1: fetcher.GroupReference(signed_crc(entries[0][1]), 93, (0, 2)),
                })
                with self.assertRaises(ValueError):
                    fetcher._reference_groups(ref[:-1])
                with self.assertRaises(ValueError):
                    fetcher._reference_groups(ref + b"x")
        with self.assertRaisesRegex(ValueError, "unsupported"):
            fetcher._reference_groups(b"\x04\0\0\0\0")

    def test_independent_reference_size_and_uncompressed_checksum_flags(self):
        entries = [(129, container(striped((b"a", b"bb")), 1), -5, [0, 3])]
        for flags in (0, 4, 8, 12):
            with self.subTest(flags=flags):
                self.assertEqual(fetcher._reference_groups(reference(entries, flags=flags)), {
                    129: fetcher.GroupReference(signed_crc(entries[0][1]), -5, (0, 3)),
                })
        with self.assertRaisesRegex(ValueError, "unsupported JS5 reference flags"):
            fetcher._reference_groups(reference(entries, flags=16))
        with self.assertRaisesRegex(ValueError, "empty JS5 group"):
            fetcher._reference_groups(reference([(129, container(b""), 1, [])]))

    def test_container_types_limits_and_stream_end(self):
        data = b"round-trip" * 17
        for compression in range(4):
            encoded = container(data, compression)
            with self.subTest(compression=compression):
                self.assertEqual(fetcher._decompress_container(encoded, len(data)), data)
                with self.assertRaises(ValueError):
                    fetcher._decompress_container(encoded, len(data) - 1)
                with self.assertRaises(ValueError):
                    fetcher._decompress_container(encoded[:-1], len(data))
                with self.assertRaises(ValueError):
                    fetcher._decompress_container(encoded + b"x", len(data))
                if compression:
                    with self.assertRaises(ValueError):
                        fetcher._decompress_container(encoded[:5] + struct.pack(">I", len(data) + 1) + encoded[9:], len(data) + 1)
                    with self.assertRaises(ValueError):
                        fetcher._decompress_container(encoded[:1] + struct.pack(">I", len(encoded) - 8)
                                                      + encoded[5:] + b"x", len(data))
        self.assertEqual(fetcher._decompress_container(native(data), len(data)), data)
        with self.assertRaises(ValueError):
            fetcher._decompress_container(native(data) + b"x", len(data))

    def test_stripes_negative_deltas_empty_children_and_single_child_marker(self):
        packed = striped((b"abcd", b"q", b""), (b"e", b"rst", b"z"))
        encoded = fetcher._native_group(container(packed, 2), (0, 3, 10))
        self.assertEqual(native_files(encoded, 3), (b"abcde", b"qrst", b"z"))
        self.assertEqual(native_files(fetcher._native_group(container(b"\0"), (0, 3)), 2), (b"", b""))
        self.assertEqual(fetcher._decompress_container(fetcher._native_group(container(b"\x01payload"), (7,)),
                                                       fetcher.MAX_REFERENCE_SIZE), b"\x01payload")
        with self.assertRaisesRegex(ValueError, "no children"):
            fetcher._native_group(container(b"payload"), ())

    def test_bad_stripe_tables_fail_closed(self):
        samples = (
            b"", b"x\0", b"data\x01", striped((b"ab", b"c"))[:-2] + b"\x01",
            b"extra\0", b"abc" + struct.pack(">ii", -1, 0) + b"\x01",
            b"abc" + struct.pack(">ii", 4, -4) + b"\x01",
        )
        for payload in samples:
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                fetcher._native_group(container(payload), (0, 3))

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
