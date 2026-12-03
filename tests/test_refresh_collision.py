from contextlib import closing
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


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


if __name__ == "__main__":
    unittest.main()
