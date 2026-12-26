import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from package_release import package_release
from validate_release import validate_release


class ReleaseScriptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def create_plugin_tree(self, manifest_version="1.0.0"):
        (self.root / "plugin.json").write_text(
            json.dumps({"name": "Shortest Path", "version": manifest_version}, indent=2) + "\n",
            encoding="utf-8",
        )
        (self.root / "main.lua").write_text("return {}\n", encoding="utf-8")
        (self.root / "README.md").write_text("# Shortest Path\n", encoding="utf-8")
        (self.root / "src").mkdir(parents=True, exist_ok=True)
        (self.root / "src" / "coordinates.lua").write_text("return {}\n", encoding="utf-8")
        (self.root / "data" / "curated").mkdir(parents=True, exist_ok=True)
        (self.root / "data" / "curated" / "links.lua").write_text("return {}\n", encoding="utf-8")
        (self.root / "data" / "generated" / "collision").mkdir(parents=True, exist_ok=True)
        (self.root / "data" / "generated" / "collision" / "0_0.lua").write_text("return {}\n", encoding="utf-8")
        (self.root / "tests").mkdir(parents=True, exist_ok=True)
        (self.root / "tests" / "test_example.lua").write_text("assert(true)\n", encoding="utf-8")
        (self.root / "tools").mkdir(parents=True, exist_ok=True)
        (self.root / "tools" / "check_lua.sh").write_text("#!/usr/bin/env bash\n", encoding="utf-8")

    def test_version_normalization_and_source_preservation(self):
        for suffix in ("1.2.3", "v1.2.3", "1.2.3-rc.1", "v1.2.3+build.4"):
            with self.subTest(suffix=suffix):
                version = suffix.removeprefix("v")
                self.create_plugin_tree(version)
                before = (self.root / "plugin.json").read_bytes()
                self.assertEqual(validate_release(f"release/{suffix}", self.root), version)
                self.assertEqual((self.root / "plugin.json").read_bytes(), before)

    def test_ordinary_pr_does_not_require_release_files(self):
        self.assertIsNone(validate_release("feature/new-transport", self.root))

    def test_invalid_release_branch(self):
        for suffix in ("", "next", "1.2", "1.2.3/extra", "1.2.3\n", "1.2.3;echo unsafe"):
            with self.subTest(suffix=suffix), self.assertRaisesRegex(ValueError, "Release branch must"):
                validate_release(f"release/{suffix}", self.root)

    def test_manifest_version_must_match_release_branch(self):
        for manifest in ("1.2.2", "v1.2.3"):
            with self.subTest(manifest=manifest):
                self.create_plugin_tree(manifest)
                with self.assertRaises(ValueError):
                    validate_release("release/1.2.3", self.root)

    def test_package_release_builds_flat_plugin_zip_and_syncs_version(self):
        self.create_plugin_tree("1.0.0")
        output = self.root / "dist" / "ShortestPath-v1.2.3.zip"

        version = package_release("v1.2.3", self.root, output)

        self.assertEqual(version, "1.2.3")
        manifest = json.loads((self.root / "plugin.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["version"], "1.2.3")

        with ZipFile(output, "r") as archive:
            names = archive.namelist()
            self.assertEqual(
                names,
                [
                    "plugin.json",
                    "main.lua",
                    "data/",
                    "data/curated/links.lua",
                    "data/generated/collision/0_0.lua",
                    "src/",
                    "src/coordinates.lua",
                ],
            )
            packaged_manifest = json.loads(archive.read("plugin.json").decode("utf-8"))
            self.assertEqual(packaged_manifest["version"], "1.2.3")

    def test_package_release_rejects_invalid_tag(self):
        self.create_plugin_tree("1.0.0")
        with self.assertRaisesRegex(ValueError, "release tag must be a version"):
            package_release("not-a-version", self.root, self.root / "out.zip")


if __name__ == "__main__":
    unittest.main()
