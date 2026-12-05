from pathlib import Path
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import js5
from collision_cache_fixture import container, native, native_files, reference, signed_crc, striped


class JS5Tests(unittest.TestCase):
    def test_protocol5_6_7_reference_compressions_and_malformed_lengths(self):
        entries = [(1, container(b"group"), 93, [0, 2])]
        for protocol, compression in ((5, 0), (6, 1), (7, 2), (7, 3)):
            with self.subTest(protocol=protocol, compression=compression):
                ref = reference(entries, protocol=protocol, flags=7, compression=compression)
                self.assertEqual(js5.reference_groups(ref), {
                    1: js5.GroupReference(signed_crc(entries[0][1]), 93, (0, 2)),
                })
                with self.assertRaises(ValueError):
                    js5.reference_groups(ref[:-1])
                with self.assertRaises(ValueError):
                    js5.reference_groups(ref + b"x")
        with self.assertRaisesRegex(ValueError, "unsupported"):
            js5.reference_groups(b"\x04\0\0\0\0")

    def test_independent_reference_size_and_uncompressed_checksum_flags(self):
        entries = [(129, container(striped((b"a", b"bb")), 1), -5, [0, 3])]
        for flags in (0, 4, 8, 12):
            with self.subTest(flags=flags):
                self.assertEqual(js5.reference_groups(reference(entries, flags=flags)), {
                    129: js5.GroupReference(signed_crc(entries[0][1]), -5, (0, 3)),
                })
        with self.assertRaisesRegex(ValueError, "unsupported JS5 reference flags"):
            js5.reference_groups(reference(entries, flags=16))
        with self.assertRaisesRegex(ValueError, "empty JS5 group"):
            js5.reference_groups(reference([(129, container(b""), 1, [])]))

    def test_container_types_limits_and_stream_end(self):
        data = b"round-trip" * 17
        for compression in range(4):
            encoded = container(data, compression)
            with self.subTest(compression=compression):
                self.assertEqual(js5.decompress_container(encoded, len(data)), data)
                with self.assertRaises(ValueError):
                    js5.decompress_container(encoded, len(data) - 1)
                with self.assertRaises(ValueError):
                    js5.decompress_container(encoded[:-1], len(data))
                with self.assertRaises(ValueError):
                    js5.decompress_container(encoded + b"x", len(data))
                if compression:
                    with self.assertRaises(ValueError):
                        js5.decompress_container(encoded[:5] + struct.pack(">I", len(data) + 1) + encoded[9:], len(data) + 1)
                    with self.assertRaises(ValueError):
                        js5.decompress_container(encoded[:1] + struct.pack(">I", len(encoded) - 8)
                                                 + encoded[5:] + b"x", len(data))
        self.assertEqual(js5.decompress_container(native(data), len(data)), data)
        with self.assertRaises(ValueError):
            js5.decompress_container(native(data) + b"x", len(data))

    def test_stripes_negative_deltas_empty_children_and_single_child_marker(self):
        packed = striped((b"abcd", b"q", b""), (b"e", b"rst", b"z"))
        encoded = js5.native_group(container(packed, 2), (0, 3, 10))
        self.assertEqual(native_files(encoded, 3), (b"abcde", b"qrst", b"z"))
        self.assertEqual(native_files(js5.native_group(container(b"\0"), (0, 3)), 2), (b"", b""))
        self.assertEqual(js5.decompress_container(js5.native_group(container(b"\x01payload"), (7,)),
                                                   js5.MAX_REFERENCE_SIZE), b"\x01payload")
        with self.assertRaisesRegex(ValueError, "no children"):
            js5.native_group(container(b"payload"), ())

    def test_bad_stripe_tables_fail_closed(self):
        samples = (
            b"", b"x\0", b"data\x01", striped((b"ab", b"c"))[:-2] + b"\x01",
            b"extra\0", b"abc" + struct.pack(">ii", -1, 0) + b"\x01",
            b"abc" + struct.pack(">ii", 4, -4) + b"\x01",
        )
        for payload in samples:
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                js5.native_group(container(payload), (0, 3))


if __name__ == "__main__":
    unittest.main()
