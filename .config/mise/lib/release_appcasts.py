from __future__ import annotations

from collections import Counter
from dataclasses import dataclass
import json
import pathlib
import re
import subprocess
from urllib.parse import unquote, urlsplit
import xml.etree.ElementTree as ET

from crest_version import Version, VersionError


SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
MAC_FEEDS = {
    "stable": ("appcast.xml", "appcast-webkit.xml"),
    "nightly": ("appcast.xml", "appcast-webkit.xml"),
    "development": ("appcast-development.xml", "appcast-development-webkit.xml"),
    "experimental": ("appcast-experimental.xml", "appcast-experimental-webkit.xml"),
}
WINDOWS_FEED = "appcast-development-windows.xml"
APPCAST_FILENAMES = (*dict.fromkeys(feed for pair in MAC_FEEDS.values() for feed in pair), WINDOWS_FEED)
RESERVATIONS = "release-build-reservations.json"
EXPERIMENTAL_TAG = re.compile(r"^experimental-[0-9.]+-(?P<branch>.+)-\d{4}-\d{2}-\d{2}-\d+-r\d+\.\d+$")


def git(*arguments: str, **kwargs) -> bytes:
    return subprocess.check_output(["git", *arguments], **kwargs)


def read_blob(revision: str, filename: str) -> bytes | None:
    if not git("ls-tree", "--name-only", revision, "--", filename):
        return None
    return git("show", f"{revision}:{filename}")


@dataclass(frozen=True)
class Item:
    channel: str
    build: int
    url: str
    version: Version | None
    element: ET.Element

    @property
    def tag(self) -> str:
        return pathlib.PurePosixPath(unquote(urlsplit(self.url).path)).parent.name


def read_items(appcast: bytes | None) -> list[Item]:
    if appcast is None:
        return []
    root = ET.fromstring(appcast)
    if root.tag != "rss":
        raise ValueError("Expected an RSS appcast")
    items = []
    for item in root.findall("channel/item"):
        enclosures = item.findall("enclosure")
        if len(enclosures) > 1:
            raise ValueError("Sparkle item has multiple enclosures")
        attributes = enclosures[0].attrib if enclosures else {}
        build = item_value(item, attributes, "version")
        if not re.fullmatch(r"[0-9]+", build) or int(build) < 1:
            raise ValueError(f"Invalid Sparkle build number: {build!r}")
        version_text = item_value(item, attributes, "shortVersionString")
        try:
            version = Version.parse(version_text.strip())
        except VersionError:
            version = None
        channel = item_value(item, {}, "channel") or "stable"
        items.append(Item(channel, int(build), attributes.get("url", ""), version, item))
    return items


def item_value(item: ET.Element, enclosure: dict[str, str], suffix: str) -> str:
    name = SPARKLE + suffix
    elements = item.findall(name)
    value = (elements[0].text or "").strip() if elements else ""
    attribute = enclosure.get(name, "").strip()
    if len(elements) > 1 or (elements and name in enclosure and value != attribute):
        raise ValueError(f"Ambiguous Sparkle {suffix}")
    return value or attribute


def appcasts(revision: str) -> dict[str, list[Item]]:
    return {filename: read_items(read_blob(revision, filename)) for filename in APPCAST_FILENAMES}


def reservations_at(revision: str) -> dict[int, str]:
    data = read_blob(revision, RESERVATIONS)
    return {int(build): tag for build, tag in json.loads(data)["builds"].items()} if data is not None else {}


def plan_publication(
    feeds: dict[str, list[Item]], channel: str, build: int, url: str, version: Version, source_sha: str,
) -> list[str]:
    """Return only feeds that need this release, or none if either has moved on."""
    windows_url = (url.replace("/download/development-", "/download/windows-development-")
                   .removesuffix(".dmg") + "-windows-x64.exe")
    for filename, items in feeds.items():
        matches = [item for item in items if item.build == build]
        expected_url = windows_url if filename == WINDOWS_FEED and channel == "development" else url
        if len(matches) > 1 or any((item.channel, item.url, item.version) != (channel, expected_url, version)
                                   for item in matches):
            raise ValueError(f"Sparkle build {build} conflicts with an existing item in {filename}")
        if any(item.url == expected_url and item.build != build for item in items):
            raise ValueError(f"The installer for Sparkle build {build} already has a different build in {filename}")

    tag = pathlib.PurePosixPath(urlsplit(url).path).parent.name
    experimental = EXPERIMENTAL_TAG.fullmatch(tag)
    missing = []
    for filename in MAC_FEEDS[channel]:
        items = [item for item in feeds[filename] if item.channel == channel]
        if any(item.build > build for item in items):
            return []
        for item in items:
            if item.version is None or item.version < version:
                continue
            if experimental:
                previous = EXPERIMENTAL_TAG.fullmatch(item.tag)
                if previous and previous['branch'] == experimental['branch'] and item.version > version:
                    return []
            else:
                match = re.search(r"-([0-9a-f]{7,40})(?:-arm64)?\.dmg$", item.url)
                same_source = item.tag == tag or (match is not None and source_sha.startswith(match[1]))
                if item.version > version or not same_source:
                    return []
        if all(item.build != build for item in items):
            missing.append(filename)
    return missing


def item_content(element: ET.Element) -> tuple:
    """Compare feed content independent of XML indentation and attribute order."""
    return (element.tag, tuple(sorted(element.attrib.items())),
            (element.text or "").strip() if len(element) else (element.text or ""),
            tuple((item_content(child), (child.tail or "").strip()) for child in element))


def validate_generation(
    original: list[Item], generated: list[Item], channel: str, build: int, url: str, version: Version,
) -> None:
    target = [item for item in generated if item.build == build]
    if len(target) != 1 or (target[0].channel, target[0].url, target[0].version) != (channel, url, version):
        raise ValueError(f"Expected one generated {channel} item with Sparkle build {build} and URL {url}")
    previous = {item.build: item for item in original}
    seen = set()
    for item in generated:
        if item.build in seen:
            raise ValueError(f"Generated duplicate Sparkle build {item.build}")
        seen.add(item.build)
        if item.build == build:
            continue
        existing = previous.get(item.build)
        if existing is None or item_content(item.element) != item_content(existing.element):
            raise ValueError(f"Generation changed an existing item or introduced unexpected build {item.build}")
    # Sparkle can retain fewer previous versions in the single-channel feeds.
    keep_all = channel in ("stable", "nightly")
    required = Counter(item_content(item.element) for item in original if keep_all or item.channel != channel)
    preserved = Counter(item_content(item.element) for item in generated if item.build != build)
    if required - preserved:
        raise ValueError("Generation did not preserve all required existing items")
