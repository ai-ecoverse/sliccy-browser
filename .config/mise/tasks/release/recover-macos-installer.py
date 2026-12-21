#!/usr/bin/env python3
#MISE description="CI: recover a public Mac installer or finish uploading its private release draft"
#MISE hide=true
#MISE raw_args=true
"""Recover a public Mac installer or finish uploading its private release draft."""

import argparse
import hashlib
import json
import os
import pathlib
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "lib"))
from release_attestation import verify_installer  # noqa: E402


def installer_build(installer: pathlib.Path, version: str, channel: str) -> str:
    export_options = pathlib.Path(__file__).resolve().parents[4] / "Config/DeveloperIDExportOptions.plist"
    with export_options.open("rb") as stream:
        team = plistlib.load(stream)["teamID"]
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("Invalid Developer ID team in export options")
    developer_id = ('=anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists '
                    'and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
                    f'and certificate leaf[subject.OU] = "{team}"')
    subprocess.run(["codesign", "--verify", "--strict", "-R", developer_id, str(installer)], check=True)
    subprocess.run(["xcrun", "stapler", "validate", str(installer)], stdout=subprocess.DEVNULL, check=True)
    subprocess.run(["spctl", "--assess", "--type", "open", "--context", "context:primary-signature",
                    str(installer)], check=True)
    with tempfile.TemporaryDirectory() as mountpoint:
        subprocess.run(
            ["hdiutil", "attach", str(installer), "-readonly", "-nobrowse", "-mountpoint", mountpoint],
            stdout=subprocess.DEVNULL, check=True,
        )
        try:
            app = pathlib.Path(mountpoint) / "Crest.app"
            subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
            subprocess.run(["codesign", "--verify", "-R", developer_id + ' and identifier "com.pauldavis.crest"',
                            str(app)], check=True)
            subprocess.run(["xcrun", "stapler", "validate", str(app)], stdout=subprocess.DEVNULL, check=True)
            subprocess.run(["spctl", "--assess", "--type", "execute", str(app)], check=True)
            with (app / "Contents/Info.plist").open("rb") as stream:
                info = plistlib.load(stream)
            for key, expected in (
                ("CFBundleIdentifier", "com.pauldavis.crest"),
                ("CFBundleShortVersionString", version),
                ("CrestDefaultUpdateChannel", channel),
            ):
                if info.get(key) != expected:
                    raise ValueError(f"Published installer has {key}={info.get(key)!r}, expected {expected!r}")
            build = info.get("CFBundleVersion")
            if not isinstance(build, str) or re.fullmatch(r"[1-9][0-9]*", build) is None:
                raise ValueError(f"Invalid CFBundleVersion in published installer: {build!r}")
            return build
        finally:
            subprocess.run(["hdiutil", "detach", mountpoint], stdout=subprocess.DEVNULL, check=True)


def release_for_source(args: argparse.Namespace) -> dict | None:
    # The REST tag endpoint can miss a draft until its Git tag exists.
    # 'gh release view' also looks up the draft's pending tag name.
    release = subprocess.run(
        ["gh", "release", "view", args.tag, "--repo", args.repository,
         "--json", "databaseId,tagName,isDraft,isPrerelease,targetCommitish,assets"],
        capture_output=True, text=True,
    )
    if release.returncode and release.stderr.strip() != "release not found":
        raise RuntimeError(release.stderr.strip())
    info = None if release.returncode else json.loads(release.stdout)
    if info and (info["tagName"] != args.tag or info["isPrerelease"] != (args.channel != "stable")):
        raise ValueError(f"Unexpected release tag or visibility for {args.tag}")

    ref = f"refs/tags/{args.tag}"
    remote = subprocess.check_output(["git", "ls-remote", "origin", ref, f"{ref}^{{}}"], text=True)
    commits = {name: sha for sha, name in (line.split() for line in remote.splitlines())}
    tagged = commits.get(f"{ref}^{{}}", commits.get(ref))
    needs_tag = args.channel == "stable" or (info is not None and not info["isDraft"])
    if tagged != args.source_sha and (tagged is not None or needs_tag):
        raise ValueError(f"Release tag {args.tag} does not name {args.source_sha}")
    # Stable uses an existing, possibly annotated tag. Rolling drafts name
    # their source explicitly and GitHub creates the tag on publication.
    if info and info["isDraft"] and args.channel != "stable" and info["targetCommitish"] != args.source_sha:
        raise ValueError(f"Draft {args.tag} targets another commit")
    return info


def recover_installer(args: argparse.Namespace) -> str | None:
    release = release_for_source(args)
    if release is None or release["isDraft"]:
        return None

    installer = f"Installer-{args.asset_base}.dmg"
    checksum = f"Checksum-{args.asset_base}.dmg.sha256"
    # Verify the downloaded pair before putting the installer in the feed's staging directory.
    with tempfile.TemporaryDirectory() as download:
        subprocess.run(
            ["gh", "release", "download", args.tag, "--repo", args.repository,
             "--dir", download, "--pattern", installer, "--pattern", checksum],
            stdout=subprocess.DEVNULL, check=True,
        )
        downloaded_installer = pathlib.Path(download) / installer
        with downloaded_installer.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        verify_checksum(pathlib.Path(download) / checksum, installer, digest)
        # Experimental dispatch can check out a different source branch. Its
        # certificate identifies the dispatch revision and the original run.
        experimental = args.channel == "experimental"
        verify_installer(downloaded_installer, args.repository, os.environ["GITHUB_SHA"] if experimental else args.source_sha,
                         "experimental-release.yml" if experimental else "release-publish.yml",
                         stable_tag=args.tag if args.channel == "stable" else None)
        # Final Experimental builds are offered on Experimental and switch the app to Development.
        app_channel = "development" if args.channel == "experimental" else args.channel
        build = installer_build(downloaded_installer, args.version, app_channel)
        args.output.mkdir(parents=True, exist_ok=True)
        # The runner's work files can be replaced. The public release is read-only here.
        shutil.copyfile(downloaded_installer, args.output / installer)
        return build


def verify_checksum(checksum: pathlib.Path, installer: str, digest: str) -> None:
    if checksum.read_text().split() != [digest, installer]:
        raise ValueError(f"Release checksum does not match {installer}")


def publish_installer(args: argparse.Namespace) -> None:
    files = [args.output / name for name in (
        f"Installer-{args.asset_base}.dmg", f"Checksum-{args.asset_base}.dmg.sha256",
        f"Debug-Symbols-{args.asset_base}.dSYM.zip",
    )]
    digests = {}
    for path in files:
        with path.open("rb") as stream:
            digests[path.name] = hashlib.file_digest(stream, "sha256").hexdigest()
    dmg, checksum, _ = files
    verify_checksum(checksum, dmg.name, digests[dmg.name])

    release = release_for_source(args)
    latest = "--latest" if args.channel == "stable" else "--latest=false"
    metadata = ["--title", args.title, "--notes-file", args.publish_notes, latest]
    if release is None:
        options = ["--verify-tag"] if args.channel == "stable" else ["--prerelease"]
        subprocess.run(["gh", "release", "create", args.tag, *files, "--repo", args.repository,
                        "--target", args.source_sha, *options, *metadata], check=True)
        return
    if not release["isDraft"]:
        raise ValueError(f"{args.tag} is already public; retry with its published installer")

    # The DMG, checksum and symbols belong to the same signed build.
    staged = {asset["name"]: asset for asset in release["assets"]}
    if staged.keys() - digests.keys():
        raise ValueError(f"Unexpected assets on draft {args.tag}")

    def verified(asset: dict) -> bool:
        return asset["state"] == "uploaded" and asset.get("digest") == "sha256:" + digests[asset["name"]]

    missing = [path for path in files if path.name not in staged or not verified(staged[path.name])]
    if missing:
        subprocess.run(["gh", "release", "upload", args.tag, *missing, "--repo", args.repository,
                        "--clobber"], check=True)
    ready = release_for_source(args)
    if (not ready or ready["databaseId"] != release["databaseId"] or not ready["isDraft"]
            or {asset["name"] for asset in ready["assets"]} != digests.keys()
            or not all(verified(asset) for asset in ready["assets"])):
        raise ValueError(f"Could not verify the complete draft asset set for {args.tag}")
    subprocess.run(["gh", "release", "edit", args.tag, "--repo", args.repository,
                    "--draft=false", *metadata], check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--channel", choices=("stable", "nightly", "development", "experimental"), required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--asset-base", required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--publish-notes", type=pathlib.Path)
    parser.add_argument("--title")
    args = parser.parse_args()
    if args.publish_notes:
        if not args.title:
            parser.error("--publish-notes requires --title")
        publish_installer(args)
    else:
        build = recover_installer(args)
        if build is not None:
            print(build)


if __name__ == "__main__":
    main()
