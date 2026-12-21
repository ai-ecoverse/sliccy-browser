#!/usr/bin/env python3
#MISE description="CI: fetch Chromium's pinned PGO profile for a non-Mac engine build"
#MISE hide=true
#MISE raw_args=true
"""Fetch Chromium's pinned PGO profile for a non-Mac host build.

Reads the profile name pinned in the verified Chromium source tree
(`chrome/build/<target>.pgo.txt`), caches the download under `--downloads`, and
places it under `chrome/build/pgo_profiles/` where Chromium's GN PGO rules
(`//tools/update_pgo_profiles.py get_profile_path`) locate it when
`chrome_pgo_phase = 2`.
"""

import argparse
import os
from pathlib import Path
import shutil
import urllib.request

PGO_BUCKET_URL = "https://storage.googleapis.com/chromium-optimization-profiles/pgo_profiles"
# LLVM indexed instrprof magic bytes (little-endian 0x8169666f72706cff).
LLVM_INDEXED_PROFILE_MAGIC = b"\xfflprofi\x81"


def valid_profile(path: Path) -> bool:
    if not path.is_file() or path.stat().st_size < 1024:
        return False
    with path.open("rb") as stream:
        return stream.read(len(LLVM_INDEXED_PROFILE_MAGIC)) == LLVM_INDEXED_PROFILE_MAGIC


def fetch(name: str, cached: Path) -> Path:
    if valid_profile(cached):
        return cached
    cached.parent.mkdir(parents=True, exist_ok=True)
    partial = cached.with_name(cached.name + ".partial")
    url = f"{PGO_BUCKET_URL}/{name}"
    print(f"Downloading PGO profile {name}", flush=True)
    try:
        with urllib.request.urlopen(url, timeout=600) as response, partial.open("wb") as output:
            shutil.copyfileobj(response, output)
        if not valid_profile(partial):
            raise SystemExit(f"Downloaded PGO profile is not a valid LLVM indexed profile: {url}")
        partial.replace(cached)
    finally:
        partial.unlink(missing_ok=True)
    return cached


def place(cached: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if valid_profile(destination) and destination.stat().st_size == cached.stat().st_size:
        return
    if destination.exists():
        destination.unlink()
    try:
        os.link(cached, destination)
    except OSError:
        shutil.copyfile(cached, destination)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path, help="Prepared Chromium source directory")
    parser.add_argument("--downloads", required=True, type=Path, help="Shared download cache directory")
    parser.add_argument("--target", default="win64", help="Chromium PGO target name (default: win64)")
    args = parser.parse_args()

    source = args.source.resolve()
    downloads = args.downloads.resolve()
    marker = source / "chrome/build" / f"{args.target}.pgo.txt"
    if not marker.is_file():
        parser.error(f"Missing Chromium PGO pin file: {marker}")

    name = marker.read_text(encoding="utf-8").strip()
    if not name or "/" in name or "\\" in name or not name.endswith(".profdata"):
        parser.error(f"Unexpected PGO profile name in {marker}: {name!r}")

    cached = fetch(name, downloads / "pgo_profiles" / name)
    destination = source / "chrome/build/pgo_profiles" / name
    place(cached, destination)

    # Remove stale profiles from earlier Chromium versions in the source tree.
    for existing in destination.parent.glob("*.profdata"):
        if existing.name != name:
            existing.unlink(missing_ok=True)

    print(f"PGO profile ready at {destination}")


if __name__ == "__main__":
    main()
