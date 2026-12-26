#!/usr/bin/env python3
"""Synchronize release version and optionally build the RuneScape plugin ZIP."""

import argparse
import json
from pathlib import Path
import re
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[2]
TAG_VERSION = re.compile(r"v?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?)\Z")
RUNTIME_FILES = ("plugin.json", "main.lua")
RUNTIME_DIRS = ("data", "src")


def package_release(tag: str, root: Path, output: Path | None = None) -> str:
    match = TAG_VERSION.fullmatch(tag)
    if not match:
        raise ValueError("release tag must be a version such as 1.2.3 or v1.2.3")
    version = match.group(1)

    manifest_path = root / "plugin.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("version") != version:
        manifest["version"] = version
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    if output is not None:
        output.parent.mkdir(parents=True, exist_ok=True)
        with ZipFile(output, "w", ZIP_DEFLATED) as archive:
            for filename in RUNTIME_FILES:
                file_path = root / filename
                if not file_path.is_file():
                    raise FileNotFoundError(f"Missing required plugin file: {filename}")
                archive.write(file_path, filename)
            for directory in RUNTIME_DIRS:
                dir_path = root / directory
                if not dir_path.is_dir():
                    raise FileNotFoundError(f"Missing required plugin directory: {directory}")
                archive.writestr(f"{directory}/", "")
                for path in sorted(dir_path.rglob("*")):
                    if path.is_file():
                        archive.write(path, path.relative_to(root).as_posix())

    return version


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag", help="Release tag (1.2.3 or v1.2.3)")
    parser.add_argument("--output", type=Path, help="Build a flat plugin ZIP at this path")
    args = parser.parse_args()

    try:
        package_release(args.tag, ROOT, args.output)
    except (ValueError, KeyError, OSError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
