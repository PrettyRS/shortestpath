import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from collision_codec import ALPHABET, decode_runs, encode_plane, encode_runs, read_groups


class PackedPlane:
    def __init__(self, base=None, corners=None):
        self.base = bytearray(4096) if base is None else base
        self.corners = corners


class CollisionCodecTests(unittest.TestCase):
    def test_every_base_and_corner_value_round_trips(self):
        for value in range(64):
            with self.subTest(base=value):
                values = bytearray([value]) * 4096
                encoded = encode_runs(values)
                self.assertEqual(encoded, "" if value == 0 else ALPHABET[value] + "ggE")
                self.assertEqual(decode_runs(encoded), values)
        for value in range(16):
            with self.subTest(corner=value):
                values = bytearray([value]) * 4096
                self.assertEqual(decode_runs(encode_runs(values), 15), values)

    def test_run_boundaries_and_last_tile(self):
        for count in (1, 31, 32, 1023, 1024, 4096):
            with self.subTest(length=count):
                values = bytearray([63]) * count + bytearray(4096 - count)
                encoded = encode_runs(values)
                digits = []
                remainder = count
                while remainder >= 32:
                    digits.append(ALPHABET[(remainder & 31) | 32])
                    remainder >>= 5
                digits.append(ALPHABET[remainder])
                self.assertTrue(encoded.startswith("_" + "".join(digits)))
                self.assertEqual(decode_runs(encoded), values)
        values = bytearray(4096)
        values[4095] = 37
        self.assertEqual(decode_runs(encode_runs(values))[4095], 37)
        self.assertEqual(decode_runs(""), bytes(4096))

    def test_plane_separates_object_corners_from_terrain(self):
        plane = PackedPlane()
        plane.base[64] = 32 | 2 | 4
        plane.base[4095] = 31
        plane.corners = bytearray(4096)
        plane.corners[64] = 15
        base, corners = encode_plane(plane)
        self.assertEqual(decode_runs(base), plane.base)
        self.assertEqual(decode_runs(corners, 15), plane.corners)
        self.assertEqual(encode_plane(PackedPlane()), ("", ""))
        with self.assertRaises(ValueError):
            encode_plane(PackedPlane(bytearray(4095)))
        plane.corners[64] = 16
        with self.assertRaises(ValueError):
            encode_plane(plane)

    def test_invalid_runs_fail_closed(self):
        invalid = ("A", "BA", "Bgg", "BgggA", "BgA", "BggF", "B!", "?B",
                   "BB", "BggEAB", "BggEA", "BggE\n")
        for text in invalid:
            with self.subTest(text=text), self.assertRaises(ValueError):
                decode_runs(text)
        with self.assertRaises(ValueError):
            decode_runs("AB" * 4097)
        with self.assertRaises(ValueError):
            decode_runs(encode_runs(bytearray([16]) * 4096), 15)
        with self.assertRaises(ValueError):
            encode_runs([64] * 4096)
        with self.assertRaises(ValueError):
            encode_runs([-1] * 4096)
        with self.assertRaises(ValueError):
            encode_runs(bytearray(4095))

    def test_group_coordinates_and_absent_squares(self):
        with tempfile.TemporaryDirectory() as name:
            output = Path(name)
            (output / "0_0.lua").write_text('return {[0]={"","","",""},[5]={"","","",""}}\n')
            (output / "31_63.lua").write_text('return {[15]={"","","","","","","",""}}\n')
            (output / "manifest.lua").write_text('return {version=4}\n')
            (output / "curated.lua").write_text('return {unrelated=true}\n')
            groups = read_groups(output)
            self.assertEqual(groups, {
                (0, 0): ("",) * 4,
                (1, 1): ("",) * 4,
                (127, 255): ("",) * 8,
            })
            self.assertNotIn((127, 254), groups)

    def test_bad_group_names_and_entries_are_rejected(self):
        malformed = (
            ("32_0.lua", 'return {[0]={"","","",""}}'),
            ("0_64.lua", 'return {[0]={"","","",""}}'),
            ("00_0.lua", 'return {[0]={"","","",""}}'),
            ("0_0.lua", 'return {[16]={"","","",""}}'),
            ("0_0.lua", 'return {[00]={"","","",""}}'),
            ("0_0.lua", 'return {[0]={"","","",""},[0]={"","","",""}}'),
            ("0_0.lua", 'return {[0]={"","",""}}'),
            ("0_0.lua", 'return {[0]={"","","","",""}}'),
            ("0_0.lua", 'return {[0]={"","","","","","",""}}'),
            ("0_0.lua", 'return {[0]={"A","","",""}}'),
            ("0_0.lua", 'return {[0]={"","","","","","","gB",""}}'),
            ("0_0.lua", 'return {[0]={"","","",""}} os.execute("bad")'),
            ("0_0.lua", 'return {[0]={"","","",""},untrusted=true}'),
        )
        for filename, content in malformed:
            with self.subTest(filename=filename, content=content), tempfile.TemporaryDirectory() as name:
                (Path(name) / filename).write_text(content)
                with self.assertRaises(ValueError):
                    read_groups(Path(name))


if __name__ == "__main__":
    unittest.main()
