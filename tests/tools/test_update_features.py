from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from update_features import (DUMP_MASKS, FEATURE_BASE, STRIDE, compile_regions, components,
                             encode_features, indices, read_shard, shard_text)


def key(x, z):
    return x * STRIDE + z


def decode(encoded):
    values = iter(indices(encoded))
    result = []
    for length in values:
        result.extend([next(values)] * length)
    return result


class FeatureCompilationTests(unittest.TestCase):
    def test_blocked_arrival_cannot_join_separate_riverbanks(self):
        masks = {
            key(8, 10): 2, key(9, 10): 1,
            key(10, 10): 3,  # Can step out onto either bank, but not back in.
            key(11, 10): 2, key(12, 10): 1,
        }
        features = components(masks)
        self.assertNotEqual(features[key(9, 10)], features[key(11, 10)])
        self.assertNotIn(key(10, 10), features)
        self.assertEqual(features, components(dict(reversed(list(masks.items())))))

    def test_unambiguous_transport_arrival_inherits_its_bank(self):
        features = components({key(8, 10): 2, key(9, 10): 1, key(10, 10): 1})
        self.assertEqual(features[key(10, 10)], features[key(9, 10)])
        self.assertGreaterEqual(features[key(10, 10)], FEATURE_BASE)

    def test_diagonal_connections_and_isolated_tiles(self):
        features = components({key(8, 10): 1 << 7, key(9, 11): 1 << 4,
                               key(20, 20): 0})
        self.assertEqual(features[key(8, 10)], features[key(9, 11)])
        self.assertNotIn(key(20, 20), features)

    def test_present_open_square_compiles_and_absent_square_does_not(self):
        lua = shutil.which("lua5.4")
        self.assertIsNotNone(lua, "Lua 5.4 is required for the movement-mask fixture")
        fixture = r'''
package.preload["data/generated/collision/manifest"] = function()
    return {version=4}
end
package.preload["data/curated/features"] = function()
    return {generatedRegions={{
        id="open", minX=0, maxX=127, minZ=0, maxZ=63,
        minLevel=0, maxLevel=2
    }}}
end
package.preload["src/collision/grid"] = function()
    return {
        HasMapSquare=function(x, z)
            assert(x % 64 == 0 and z % 64 == 0)
            return x == 0 and z == 0
        end,
        NeighborMask=function(x, z, level)
            assert(x < 64 and z < 64, "absent square must not be scanned")
            if z ~= 10 or (x ~= 8 and x ~= 9) or level == 1 then
                return 0
            end
            return x == 8 and 2 or 1
        end
    }
end
'''
        result = subprocess.run([lua, "-"], input=fixture + DUMP_MASKS,
                                cwd=Path(__file__).resolve().parents[2], text=True,
                                capture_output=True, check=True)
        expected = ["R 1 open 0 127 0 63 0 2"]
        for level in (0, 2):
            expected.extend((f"M 1 {level} {key(8, 10)} 2",
                             f"M 1 {level} {key(9, 10)} 1"))
        self.assertEqual(result.stdout.splitlines(), expected)

        with tempfile.TemporaryDirectory() as name:
            output = Path(name)
            (output / "manifest.lua").write_text("return {version=2,mapSquareCount=0}\n")
            masks = {}
            for record in result.stdout.splitlines()[1:]:
                _, _, level, tile, mask = record.split()
                masks.setdefault(int(level), {})[int(tile)] = int(mask)
            compile_regions(output, [dict(minX=0, maxX=127, minZ=0, maxZ=63,
                                          masks=masks)])
            rows = read_shard(output / "0.lua")
            for level in (0, 2):
                raster = decode(rows[0][level])
                self.assertEqual(raster[8 * 64 + 10], FEATURE_BASE + key(8, 10))
                self.assertEqual(raster[9 * 64 + 10], FEATURE_BASE + key(8, 10))
            self.assertNotIn(1, rows)
            self.assertEqual(read_shard(output / "1.lua"), {})
            self.assertIn("mapSquareCount=1", (output / "manifest.lua").read_text())

    def test_raster_preserves_imported_squares_floors_and_repeatability(self):
        with tempfile.TemporaryDirectory() as name:
            output = Path(name)
            imported = {9: {0: encode_features([42] * 4096)}}
            (output / "0.lua").write_text(shard_text(imported))
            (output / "manifest.lua").write_text("return {version=2,mapSquareCount=1,linkCount=2}\n")
            masks = {key(8, 10): 2, key(9, 10): 1}
            region = dict(minX=0, maxX=63, minZ=0, maxZ=63, masks={0: masks, 2: masks})
            compile_regions(output, [region])
            rows = read_shard(output / "0.lua")
            self.assertEqual(rows[9], imported[9])
            for level in (0, 2):
                raster = decode(rows[0][level])
                self.assertEqual(len(raster), 4096)
                self.assertEqual(raster[8 * 64 + 10], raster[9 * 64 + 10])
                self.assertGreaterEqual(raster[8 * 64 + 10], FEATURE_BASE)
                self.assertEqual(raster[8 * 64 + 11], 0)
            self.assertNotIn(1, rows[0])
            self.assertIn("mapSquareCount=2", (output / "manifest.lua").read_text())
            previous = {path.name: path.read_bytes() for path in output.iterdir()}
            compile_regions(output, [region])
            self.assertEqual(previous, {path.name: path.read_bytes() for path in output.iterdir()})

    def test_imported_coverage_is_not_overwritten(self):
        with tempfile.TemporaryDirectory() as name:
            output = Path(name)
            original = shard_text({0: {0: encode_features([42] * 4096)}})
            (output / "0.lua").write_text(original)
            (output / "manifest.lua").write_text("return {version=2,mapSquareCount=1}\n")
            region = dict(minX=0, maxX=63, minZ=0, maxZ=63,
                          masks={0: {key(8, 10): 2, key(9, 10): 1}})
            with self.assertRaisesRegex(ValueError, "overlaps imported"):
                compile_regions(output, [region])
            self.assertEqual((output / "0.lua").read_text(), original)


if __name__ == "__main__":
    unittest.main()
