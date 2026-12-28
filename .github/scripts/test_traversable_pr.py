import struct
import tempfile
import unittest
from pathlib import Path

from check_traversable_pr import (
    COMMENT_MARKER,
    ROOT,
    build_pr_comment,
    diff_snapshots,
    extract_snapshot,
    generate_previews,
    validate_requirement_references,
)


def write_tree(root: Path, *, requirements: str, collision: str, links: str, physical: str, scanner: str = "") -> None:
    (root / "data" / "curated").mkdir(parents=True, exist_ok=True)
    (root / "tools").mkdir(parents=True, exist_ok=True)
    (root / "data" / "curated" / "requirements.lua").write_text(requirements, encoding="utf-8")
    (root / "data" / "curated" / "collision.lua").write_text(collision, encoding="utf-8")
    (root / "data" / "curated" / "links.lua").write_text(links, encoding="utf-8")
    (root / "data" / "curated" / "physical_links.lua").write_text(physical, encoding="utf-8")
    (root / "tools" / "update_traversable_locs.py").write_text(scanner, encoding="utf-8")


class CheckTraversablePrTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base_dir = Path(self.temp.name) / "base"
        self.head_dir = Path(self.temp.name) / "head"

    def test_lists_introduced_mappings_and_collapses_bidirectional_pairs(self):
        write_tree(
            self.base_dir,
            requirements='return { { id = "baseReq", quest = "Cook\'s Assistant" } }\n',
            collision="return { always = {}, conditional = {} }\n",
            links="return { additions = {}, suppressions = {}, metadata = {} }\n",
            physical="return {}\n",
            scanner="EXCLUDED_STILE_COORDS = frozenset()\n",
        )
        write_tree(
            self.head_dir,
            requirements=(
                'return {\n'
                '    { id = "baseReq", quest = "Cook\'s Assistant" },\n'
                '    { id = "craftingGuild", skill = "CRAFTING", level = 40 },\n'
                '    { id = "agility61", skill = "AGILITY", level = 61 },\n'
                '}\n'
            ),
            collision=(
                'return {\n'
                '    always = {},\n'
                '    conditional = {\n'
                '        { 2935, 3291, 0, 2935, 3292, 0, "Crafting Guild door", "craftingGuild" },\n'
                '    },\n'
                '}\n'
            ),
            links=(
                'return {\n'
                '    additions = {},\n'
                '    suppressions = {},\n'
                '    metadata = {\n'
                '        { originX = 2379, originZ = 3467, originLevel = 0, destinationX = 2381, destinationZ = 3467, destinationLevel = 0, requirement = "agility61" },\n'
                '        { originX = 2381, originZ = 3467, originLevel = 0, destinationX = 2379, destinationZ = 3467, destinationLevel = 0, requirement = "agility61" },\n'
                '    },\n'
                '}\n'
            ),
            physical=(
                'return {\n'
                '    { 2935, 3293, 0, 2935, 3290, 0, "Open Crafting Guild door", requirement = "craftingGuild" },\n'
                '    { 2935, 3290, 0, 2935, 3293, 0, "Open Crafting Guild door", requirement = "craftingGuild" },\n'
                '}\n'
            ),
            scanner="EXCLUDED_STILE_COORDS = frozenset(((2380, 3467, 0),))\n",
        )

        base = extract_snapshot(self.base_dir)
        head = extract_snapshot(self.head_dir)
        errors = validate_requirement_references(head)
        self.assertEqual(errors, [])

        diff = diff_snapshots(base, head)
        comment = build_pr_comment(
            diff,
            [
                "data/curated/requirements.lua",
                "data/curated/collision.lua",
                "data/curated/links.lua",
                "data/curated/physical_links.lua",
                "tools/update_traversable_locs.py",
                "tests/collision/test_collision_overrides.lua",
            ],
            errors,
        )

        self.assertTrue(comment.startswith(COMMENT_MARKER))
        self.assertIn("`craftingGuild` — CRAFTING >= 40", comment)
        self.assertIn("`agility61` — AGILITY >= 61", comment)
        self.assertIn("`(2935, 3291, 0) → (2935, 3292, 0)` ([RS3 Map](https://mejrs.github.io/rs3?m=-1&z=4&p=0&x=2935&y=3291)) — **Crafting Guild door** (`craftingGuild`)", comment)
        self.assertIn("`(2379, 3467, 0) ↔ (2381, 3467, 0)` ([RS3 Map](https://mejrs.github.io/rs3?m=-1&z=4&p=0&x=2380&y=3467)) — `agility61`", comment)
        self.assertIn("`(2935, 3290, 0) ↔ (2935, 3293, 0)` ([RS3 Map](https://mejrs.github.io/rs3?m=-1&z=4&p=0&x=2935&y=3291)) — **Open Crafting Guild door** (`craftingGuild`)", comment)
        self.assertIn("`EXCLUDED_STILE_COORDS`: `(2380, 3467, 0)`", comment)
        self.assertNotIn("[!WARNING]", comment)

    def test_generates_valid_pinned_map_previews_and_embeds_them(self):
        write_tree(
            self.base_dir,
            requirements="return {}\n",
            collision="return { always = {}, conditional = {} }\n",
            links="return { additions = {}, suppressions = {}, metadata = {} }\n",
            physical="return {}\n",
        )
        write_tree(
            self.head_dir,
            requirements='return { { id = "craftingGuild", skill = "CRAFTING", level = 40 } }\n',
            collision=(
                'return {\n'
                '    always = {},\n'
                '    conditional = {\n'
                '        { 2935, 3291, 0, 2935, 3292, 0, "Crafting Guild door", "craftingGuild" },\n'
                '    },\n'
                '}\n'
            ),
            links="return { additions = {}, suppressions = {}, metadata = {} }\n",
            physical="return {}\n",
        )
        base = extract_snapshot(self.base_dir)
        head = extract_snapshot(self.head_dir)
        diff = diff_snapshots(base, head)
        previews_dir = Path(self.temp.name) / "previews"
        previews, omitted = generate_previews(diff, ROOT / "data" / "generated" / "collision", previews_dir)

        self.assertEqual(len(previews), 1)
        self.assertEqual(omitted, 0)
        png_path = previews_dir / previews[0]["filename"]
        raw = png_path.read_bytes()
        self.assertTrue(raw.startswith(b"\x89PNG\r\n\x1a\n"))
        width, height = struct.unpack(">II", raw[16:24])
        self.assertEqual(width, 328)
        self.assertEqual(height, 356)

        comment = build_pr_comment(
            diff,
            ["data/curated/collision.lua", "tests/collision/test_collision_overrides.lua"],
            [],
            previews=previews,
            preview_base_url="https://raw.githubusercontent.com/example/repo/pr-previews/pr-42",
        )
        self.assertIn(
            "![Crafting Guild door map preview](https://raw.githubusercontent.com/example/repo/pr-previews/pr-42/pin_2935_3291_0_2935_3292_0.png)",
            comment,
        )

        fallback = build_pr_comment(
            diff,
            ["data/curated/collision.lua", "tests/collision/test_collision_overrides.lua"],
            [],
            previews=previews,
            preview_base_url=None,
            artifact_run_url="https://github.com/example/repo/actions/runs/123",
        )
        self.assertNotIn("![", fallback)
        self.assertIn("https://github.com/example/repo/actions/runs/123", fallback)

    def test_flags_undefined_requirements_and_missing_tests(self):
        write_tree(
            self.base_dir,
            requirements="return {}\n",
            collision="return { always = {}, conditional = {} }\n",
            links="return { additions = {}, suppressions = {}, metadata = {} }\n",
            physical="return {}\n",
        )
        write_tree(
            self.head_dir,
            requirements="return {}\n",
            collision=(
                'return {\n'
                '    always = {},\n'
                '    conditional = {\n'
                '        { 1, 2, 0, 1, 3, 0, "Mystery door", "nonExistentReq" },\n'
                '    },\n'
                '}\n'
            ),
            links="return { additions = {}, suppressions = {}, metadata = {} }\n",
            physical="return {}\n",
        )

        base = extract_snapshot(self.base_dir)
        head = extract_snapshot(self.head_dir)
        errors = validate_requirement_references(head)
        self.assertEqual(len(errors), 1)
        self.assertIn("nonExistentReq", errors[0])

        diff = diff_snapshots(base, head)
        comment = build_pr_comment(diff, ["data/curated/collision.lua"], errors)
        self.assertIn("[!CAUTION]", comment)
        self.assertIn("nonExistentReq", comment)
        self.assertIn("[!WARNING]", comment)


if __name__ == "__main__":
    unittest.main()
