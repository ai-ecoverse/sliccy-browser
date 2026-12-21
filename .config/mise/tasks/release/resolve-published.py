#!/usr/bin/env python
#MISE description="CI: read what a channel's appcast already publishes"
#MISE hide=true
#MISE raw_args=true
"""Read what a channel's appcast already publishes.

Without `--require-newer`, prints the source commit of the channel's latest
published item. With it, fails unless the version about to be published is
newer than every version the channel offers, because Crest refuses an update
that isn't. The one exception is the commit the channel already publishes,
which keeps its version: the installer names it, and a Stable release's tag
names its version, which belongs to one commit on main. An experimental build
is compared only with its own branch's, since experimental versions follow each
branch's merge base; a tie there is reported, not refused.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import pathlib
import re
import subprocess
import sys
import urllib.parse
import xml.etree.ElementTree as ElementTree

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "lib"))
from crest_version import Version, VersionError  # noqa: E402


SPARKLE_NAMESPACE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ROLLING_CHANNELS = ("development", "nightly")
CHANNELS = ("stable", *ROLLING_CHANNELS, "experimental")
# experimental-<version>-<branch>-<date>-<build>-r<run>.<attempt>
EXPERIMENTAL_TAG = re.compile(r"^experimental-[0-9.]+-(?P<branch>.+)-\d{4}-\d{2}-\d{2}-\d+-r\d+\.\d+$")


@dataclass(frozen=True)
class Publication:
    """An item a channel's appcast offers."""

    # None when the item names no strict version.
    version: Version | None
    # The source commit's prefix, from the installer's name; Stable installers name none.
    commit_prefix: str | None
    release_tag: str
    build: int = 0

    @property
    def branch_slug(self) -> str | None:
        """The branch an experimental release was built from."""
        match = EXPERIMENTAL_TAG.fullmatch(self.release_tag)
        return match.group("branch") if match else None

    def is_commit(self, source_sha: str, version: Version) -> bool:
        """Whether this item publishes `source_sha`, which carries `version`."""
        if self.commit_prefix is not None:
            return source_sha.startswith(self.commit_prefix)
        return self.release_tag == f"v{version}"


def publications(appcast: str, channel: str, platform: str = "mac") -> list[Publication]:
    """The channel's items by build number. Stable items carry no channel."""
    root = ElementTree.fromstring(appcast)
    channel_element = f"{{{SPARKLE_NAMESPACE}}}channel"
    version_element = f"{{{SPARKLE_NAMESPACE}}}shortVersionString"
    build_element = f"{{{SPARKLE_NAMESPACE}}}version"
    # Universal installers carry no architecture; earlier ones end in -arm64.
    suffix = r"-windows-x64\.exe" if platform == "windows" else r"(?:-arm64)?\.dmg"
    asset_pattern = re.compile(
        rf"^(?:Installer-)?Crest-.+-{re.escape(channel)}-"
        rf"\d{{4}}-\d{{2}}-\d{{2}}-([0-9a-f]{{7,40}}){suffix}$"
    )

    found = []
    for item in root.findall(".//item"):
        item_channel = (item.findtext(channel_element) or "").strip() or "stable"
        enclosure = item.find("enclosure")
        if item_channel != channel or enclosure is None:
            continue
        path = pathlib.PurePosixPath(urllib.parse.unquote(urllib.parse.urlparse(enclosure.get("url", "")).path))
        match = asset_pattern.fullmatch(path.name)
        text = (item.findtext(version_element) or enclosure.get(version_element) or "").strip()
        try:
            version: Version | None = Version.parse(text)
        except VersionError:
            version = None
        build = (item.findtext(build_element) or enclosure.get(build_element) or "").strip()
        found.append(Publication(version, match.group(1) if match else None, path.parent.name,
                                 int(build) if build.isascii() and build.isdigit() else 0))
    return sorted(found, key=lambda item: item.build, reverse=True)


def published_commit_prefix(appcast: str, channel: str) -> str | None:
    return next((item.commit_prefix for item in publications(appcast, channel) if item.commit_prefix), None)


def newer_than_published(
    appcast: str,
    channel: str,
    version: Version,
    source_sha: str,
    branch_slug: str | None = None,
    platform: str = "mac",
) -> str | None:
    """None when `version` may be published, a note on a tolerated tie, or a refusal as VersionError."""
    items = [item for item in publications(appcast, channel, platform) if item.version is not None]
    if branch_slug is not None:
        items = [item for item in items if item.branch_slug == branch_slug]
    if not items:
        return None
    highest = max(item.version for item in items)
    if version > highest:
        return None
    same_commit = any(item.version == version and item.is_commit(source_sha, version) for item in items)
    if version == highest and (same_commit or branch_slug is not None):
        return (
            f"Crest {version} ties the {channel} channel's newest version; copies that already have "
            f"{highest} won't be offered this build."
        )
    offered = f"{branch_slug}'s experimental builds already carry" if branch_slug else f"the {channel} channel already offers"
    raise VersionError(
        f"Crest {version} is not newer than {highest}, which {offered}, and Crest refuses an update that "
        f"isn't newer. The anchor in Config/Version.xcconfig was probably lowered; versions on main must only rise."
    )


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--appcast", type=pathlib.Path)
    source.add_argument("--updates-ref", help="read the platform's feed from this Git revision")
    parser.add_argument("--channel", choices=CHANNELS, required=True)
    parser.add_argument("--platform", choices=("mac", "windows"), default="mac")
    parser.add_argument("--published-tag", action="store_true", help="print the newest item's release tag")
    parser.add_argument("--build-number", type=int, help="print whether a queued build can still advance the feed")
    parser.add_argument("--require-newer", metavar="VERSION", help="fail unless VERSION is newer than the channel's")
    parser.add_argument("--source-sha", help="the commit about to be published, with --require-newer")
    parser.add_argument("--branch-slug", help="an experimental build's branch, with --require-newer")
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    if arguments.updates_ref:
        filename = "appcast-development-windows.xml" if arguments.platform == "windows" else (
            "appcast-development.xml" if arguments.channel == "development" else "appcast.xml"
        )
        reference = f"{arguments.updates_ref}:{filename}"
        subprocess.run(["git", "rev-parse", "--verify", arguments.updates_ref],
                       check=True, capture_output=True)
        exists = subprocess.run(["git", "cat-file", "-e", reference], capture_output=True)
        appcast = subprocess.check_output(["git", "show", reference], encoding="utf-8") if not exists.returncode else "<rss/>"
    else:
        appcast = arguments.appcast.read_text(encoding="utf-8")
    if arguments.build_number is not None:
        if arguments.require_newer is None:
            raise SystemExit("--build-number requires --require-newer")
        items = publications(appcast, arguments.channel, arguments.platform)
        version = Version.parse(arguments.require_newer)
        current = all(
            item.build < arguments.build_number
            and (item.version is None or item.version < version
                 or (item.version == version and item.is_commit(arguments.source_sha or "", version)))
            for item in items
        )
        print(str(current).lower())
        return 0
    if arguments.require_newer is None:
        items = publications(appcast, arguments.channel, arguments.platform)
        if items:
            value = items[0].release_tag if arguments.published_tag else items[0].commit_prefix
            if value:
                print(value)
        return 0
    try:
        note = newer_than_published(
            appcast,
            arguments.channel,
            Version.parse(arguments.require_newer),
            arguments.source_sha or "",
            arguments.branch_slug,
            arguments.platform,
        )
    except VersionError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    if note is not None:
        print(note)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
