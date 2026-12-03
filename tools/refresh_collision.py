#!/usr/bin/env python3
"""Refresh collision data from OpenRS2 or an existing RuneScape client cache."""

import argparse
import hashlib
import os
from pathlib import Path
import platform
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile

from fetch_collision_cache import fetch_cache
from update_collision import EXPORTER_REVISION, cache_index_hashes, update


ROOT = Path(__file__).resolve().parents[1]
RUST_TOOLCHAIN = "nightly-2026-07-05"


def build_exporter(work):
    patch = ROOT / "tools" / "rs3cache-current-configs.patch"
    identity = f"{EXPORTER_REVISION}:{RUST_TOOLCHAIN}:{platform.system()}:{platform.machine()}".encode()
    fingerprint = hashlib.sha256(identity + patch.read_bytes()).hexdigest()
    binary = work / "bin" / "rs3"
    marker = work / "bin" / "fingerprint"
    if binary.is_file() and os.access(binary, os.X_OK) and marker.is_file() and marker.read_text() == fingerprint:
        return binary

    for command in ("cargo", "rustup", "patch"):
        if shutil.which(command) is None:
            raise ValueError(f"{command} is required to build the exporter; install Rust and patch, or pass --exporter")
    subprocess.run(["rustup", "toolchain", "install", RUST_TOOLCHAIN, "--profile", "minimal"], check=True)
    with tempfile.TemporaryDirectory(prefix="exporter-build-", dir=work) as name:
        build = Path(name)
        archive_path = build / "source.tar.gz"
        url = f"https://codeload.github.com/mejrs/rs3cache/tar.gz/{EXPORTER_REVISION}"
        request = urllib.request.Request(url, headers={"User-Agent": "shortestpath-collision-updater"})
        with urllib.request.urlopen(request, timeout=60) as response, archive_path.open("wb") as destination:
            shutil.copyfileobj(response, destination)
        with tarfile.open(archive_path) as archive:
            archive.extractall(build, filter="data")
        source = build / f"rs3cache-{EXPORTER_REVISION}"
        subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-i", str(patch)], cwd=source, check=True)
        subprocess.run(
            ["cargo", f"+{RUST_TOOLCHAIN}", "build", "--release", "--locked", "--features", "rs3", "--bin", "rs3"],
            cwd=source,
            check=True,
        )
        binary.parent.mkdir(parents=True, exist_ok=True)
        staged = binary.with_suffix(".tmp")
        shutil.copy2(source / "target" / "release" / "rs3", staged)
        staged.replace(binary)
        marker.write_text(fingerprint)
    return binary


def refresh(args):
    work = args.work_dir.expanduser().resolve()
    work.mkdir(parents=True, exist_ok=True)
    source = None
    if args.cache is not None:
        cache = args.cache.expanduser().resolve()
    else:
        cache = work / "cache"
        source = fetch_cache(cache, args.cache_id)
        print(f"Using OpenRS2 cache {source['id']}", flush=True)

    # Capture these before building/exporting: a live client must not change the
    # source reference tables unnoticed while the exporter is reading them.
    before = cache_index_hashes(cache)
    if args.exporter is not None:
        exporter = args.exporter.expanduser().resolve()
        if not exporter.is_file() or not os.access(exporter, os.X_OK):
            raise ValueError(f"exporter is not executable: {exporter}")
    else:
        exporter = build_exporter(work)

    with tempfile.TemporaryDirectory(prefix="collision-export-", dir=work) as name:
        export = Path(name)
        subprocess.run(
            [str(exporter), "--input", str(cache), "--output", str(export),
             "--dump", "tiles_each", "locations_each", "location_configs"],
            check=True,
        )
        coverage = update(
            export,
            cache,
            args.output.expanduser().resolve(),
            expected_hashes=before,
            allow_removed_mapsquares=args.allow_removed_mapsquares,
            source_metadata=source,
        )
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            output = args.output.expanduser().resolve()
            files = sorted(path for path in output.glob("*.lua")
                           if path.name == "manifest.lua" or path.stem.replace("_", "").isdigit())
            with tempfile.TemporaryFile() as compressed:
                with zipfile.ZipFile(compressed, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
                    for path in files:
                        archive.write(path, path.name)
                zip_bytes = compressed.tell()
            identity = (f"OpenRS2 cache {source['id']} ({source['timestamp']})"
                        if source is not None else "Local cache; no OpenRS2 archive identity")
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
                summary.write(
                    f"### Collision source\n{identity}\n\n"
                    f"Squares: {coverage['mapSquares']}; added: {coverage['added']}; removed: {coverage['removed']}.\n\n"
                    f"Lua bytes: {sum(path.stat().st_size for path in files):,}; ZIP/deflate bytes: {zip_bytes:,}.\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--cache", type=Path, help="existing client cache; otherwise download the latest complete live cache")
    source.add_argument("--cache-id", type=int, help="use a specific complete OpenRS2 cache instead of the latest")
    parser.add_argument("--work-dir", type=Path, default=ROOT / ".cache" / "collision")
    parser.add_argument("--output", type=Path, default=ROOT / "data" / "generated" / "collision")
    parser.add_argument("--exporter", type=Path, help="use an already-built compatible rs3 executable")
    parser.add_argument("--allow-removed-mapsquares", action="store_true", help="explicitly permit coverage removals")
    args = parser.parse_args()
    if sys.version_info < (3, 12):
        parser.error("Python 3.12 or newer is required")
    try:
        refresh(args)
    except (OSError, ValueError, sqlite3.Error, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Collision refresh failed: {error}\n")


if __name__ == "__main__":
    main()
