#!/usr/bin/env python
#MISE description="CI: allocate a Sparkle build across published feeds and in-flight releases"
#MISE hide=true
#MISE raw_args=true
"""Allocate a Sparkle build across published feeds and in-flight releases."""

from __future__ import annotations

import argparse
from collections import defaultdict
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from release_appcasts import MAC_FEEDS, RESERVATIONS, appcasts, git, read_blob, read_items, reservations_at  # noqa: E402


ROLLING_TAG = re.compile(r"(?:windows-)?(?:development|nightly|experimental)-.+-(\d+)-r\d+\.\d+")
STABLE_TAG = re.compile(r"v(\d+\.\d+\.\d+)")


def owner(tag: str) -> str:
    # The two Development products share one reservation when built together.
    return tag.removeprefix("windows-")


def feed_builds(git_ref: str) -> dict[int, set[str]]:
    builds = defaultdict(set)
    for items in appcasts(git_ref).values():
        for item in items:
            builds[item.build].add(owner(item.tag))
    return builds


def historical_stable_build(git_ref: str, tag: str, assets: set[str]) -> int | None:
    """Read legacy Stable builds from the actual signed-feed history."""
    feeds = MAC_FEEDS["stable"]
    revisions = git("log", "--format=%H", "-G", f"/download/{re.escape(tag)}/", git_ref, "--", *feeds)
    for revision in (git_ref, *revisions.decode().splitlines()):
        for feed in feeds:
            for item in read_items(read_blob(revision, feed)):
                if (item.channel == "stable" and item.tag == tag
                        and PurePosixPath(urlsplit(item.url).path).name in assets):
                    return item.build
    return None


def public_builds(
    git_ref: str, releases: list[list[dict]], reservations: dict[int, str],
) -> tuple[dict[int, set[str]], set[str]]:
    builds = feed_builds(git_ref)
    unknown = set()
    reserved = set(reservations.values())
    for page in releases:
        for release in page:
            tag = release["tag_name"]
            if release["draft"] or owner(tag) in reserved:
                continue
            rolling = ROLLING_TAG.fullmatch(tag)
            if rolling:
                builds[int(rolling[1])].add(owner(tag))
            stable = STABLE_TAG.fullmatch(tag)
            if not stable or release["prerelease"]:
                continue
            pattern = re.compile(rf"Installer-Crest-{re.escape(stable[1])}(?:-arm64)?\.dmg")
            assets = {asset["name"] for asset in release.get("assets", []) if pattern.fullmatch(asset["name"])}
            if not assets:
                continue
            build = historical_stable_build(git_ref, tag, assets)
            if build is None:
                unknown.add(tag)
            else:
                builds[build].add(tag)
    return builds, unknown


def write_reservation(git_ref: str, build: int, tag: str, reservations: dict[int, str]) -> None:
    reservations[build] = tag
    data = (json.dumps({"builds": reservations}, indent=2, sort_keys=True) + "\n").encode()
    # Commit against exactly the snapshot that was read, without mixing
    # updates into the app checkout. A non-fast-forward push must be replanned.
    with tempfile.TemporaryDirectory() as directory:
        env = os.environ | {
            "GIT_INDEX_FILE": str(Path(directory) / "index"),
            "GIT_AUTHOR_NAME": "github-actions[bot]",
            "GIT_AUTHOR_EMAIL": "41898282+github-actions[bot]@users.noreply.github.com",
            "GIT_COMMITTER_NAME": "github-actions[bot]",
            "GIT_COMMITTER_EMAIL": "41898282+github-actions[bot]@users.noreply.github.com",
        }
        git("read-tree", git_ref, env=env)
        blob = git("hash-object", "-w", "--stdin", input=data).decode().strip()
        git("update-index", "--add", "--cacheinfo", f"100644,{blob},{RESERVATIONS}", env=env)
        tree = git("write-tree", env=env).decode().strip()
    commit = git("commit-tree", tree, "-p", git_ref, "-m", f"Reserve Sparkle build {build} for {tag}", env=env)
    subprocess.run(["git", "push", "origin", f"{commit.decode().strip()}:refs/heads/updates"], check=True, stdout=sys.stderr)


def reserve(git_ref: str, minimum: int, template: str, releases: list[list[dict]], adopt: int | None) -> int:
    reservations = reservations_at(git_ref)
    builds, unknown = public_builds(git_ref, releases, reservations)
    for build, tag in reservations.items():
        if tag == template.replace("{build}", str(build)):
            if (adopt is not None and adopt != build) or builds.get(build, set()) - {tag}:
                raise ValueError(f"Sparkle build {build} for {tag} conflicts with a different release")
            return build
        builds[build].add(tag)

    if adopt is not None:
        if adopt < 1 or template not in unknown or builds.get(adopt, set()) - {template}:
            raise ValueError(f"Cannot reserve recovered Sparkle build {adopt} for {template}")
        build = adopt
    elif template in unknown:
        # Only the original public DMG can supply this build. The Mac job
        # will inspect and reserve it before proceeding with feed publication.
        return 0
    else:
        known = [build for build, tags in builds.items() if template in tags]
        if len(known) > 1:
            raise ValueError(f"Multiple Sparkle builds already belong to {template}")
        if not known and unknown:
            raise ValueError(f"Reserve the original Mac installer build by recovering {', '.join(sorted(unknown))} first")
        build = known[0] if known else max(minimum, max(builds, default=0) + 1)
        if builds.get(build, set()) - {template}:
            raise ValueError(f"Sparkle build {build} for {template} conflicts with a different release")
    write_reservation(git_ref, build, template.replace("{build}", str(build)), reservations)
    return build


def next_build_number(git_ref: str, minimum: int) -> int:
    known = feed_builds(git_ref).keys() | reservations_at(git_ref).keys()
    return max(minimum, max(known, default=0) + 1)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-ref", required=True)
    parser.add_argument("--minimum", required=True, type=int)
    parser.add_argument("--reserve-for", help="release tag with an optional {build} placeholder")
    parser.add_argument("--releases", type=Path, help="paginated GitHub Releases JSON")
    parser.add_argument("--adopt", type=int, help="record the build read from a legacy public Stable installer")
    args = parser.parse_args()
    if args.minimum < 1:
        parser.error("The minimum build number must be positive")
    revision = git("rev-parse", "--verify", args.git_ref).decode().strip()
    try:
        if args.reserve_for:
            if args.releases is None:
                parser.error("--reserve-for requires --releases")
            print(reserve(revision, args.minimum, args.reserve_for, json.loads(args.releases.read_bytes()), args.adopt))
        else:
            print(next_build_number(revision, args.minimum))
    except (ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"error: {error}\n")


if __name__ == "__main__":
    main()
