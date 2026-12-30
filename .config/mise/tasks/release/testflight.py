#!/usr/bin/env python3
#MISE description="CI: follow an iPhone and iPad build through TestFlight"
#MISE hide=true
#MISE raw_args=true
"""Follow an iPhone and iPad build through TestFlight.

    mise run release:testflight state --version V --build B
        prints the build's processing state in App Store Connect, or
        `missing` while App Store Connect doesn't list it
    mise run release:testflight notes --version V [--since COMMIT]
        prints the build's What to Test: the public release-note entries for
        iPhone and iPad that HEAD has and COMMIT, the previous TestFlight
        build, lacked; without COMMIT, the entries of version V
    mise run release:testflight distribute --version V --build B [--group NAME ...] [--what-to-test FILE]
        waits until App Store Connect has processed the build, sets its What to
        Test to FILE's text, adds it to each named group, and submits it for
        Beta App Review when a group is external
    mise run release:testflight record FILE --commit SHA --version V --build B
        writes the TestFlight record the release preflight reads, unless FILE
        already records a newer build; prints `changed` or `unchanged`

`state` and `distribute` use the App Store Connect API with the key in
TESTFLIGHT_API_KEY_ID, TESTFLIGHT_API_ISSUER_ID and TESTFLIGHT_API_KEY_PATH,
the downloaded .p8 file. The key needs the App Manager role. Internal groups
that distribute automatically receive every upload without this script.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Optional

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "lib"))
from crest_version import Version, VersionError  # noqa: E402
from release_note_catalog import CatalogValidationError, ReleaseNoteEntry, read_catalog_at  # noqa: E402


API = "https://api.appstoreconnect.apple.com"
BUNDLE_IDENTIFIER = "com.pauldavis.crest"
# Apple accepts tokens for at most 20 minutes.
TOKEN_LIFETIME = 15 * 60
POLL_INTERVAL = 30
RECORD_SCHEMA = 1
# App Store Connect keeps at most 4,000 characters of What to Test.
WHAT_TO_TEST_LIMIT = 4000
PLATFORM = "ios"
RELEASE_PAGES = "https://crestbrowser.com/releases/ios/testflight"
CATEGORY_HEADINGS = (("new", "New"), ("improved", "Improved"), ("fixed", "Fixed"))
# What to Test is plain text, so release-note markup (bold, code and links)
# gives way to its words.
MARKUP = re.compile(r"\*\*(?P<strong>.+?)\*\*|`(?P<code>[^`]+)`|\[(?P<label>[^\]]+)\]\([^)\s]+\)")


class TestFlightError(RuntimeError):
    """App Store Connect refused a request, or a build can't reach TestFlight."""


# MARK: - Types


@dataclass(frozen=True)
class Build:
    """A build App Store Connect lists for the app."""

    identifier: str
    processing_state: str


@dataclass(frozen=True)
class BetaGroup:
    """A TestFlight group of the app."""

    identifier: str
    name: str
    internal: bool


@dataclass(frozen=True)
class Record:
    """The newest build the release workflows uploaded to TestFlight."""

    commit: str
    version: Version
    build: int

    @classmethod
    def read(cls, path: pathlib.Path) -> Optional["Record"]:
        if not path.exists():
            return None
        data = json.loads(path.read_text())
        return cls(data["commit"], Version.parse(data["version"]), int(data["build"]))

    def supersedes(self, other: Optional["Record"]) -> bool:
        return other is None or (self.version, self.build) > (other.version, other.build)

    def write(self, path: pathlib.Path) -> None:
        data = {"schemaVersion": RECORD_SCHEMA, "commit": self.commit, "version": str(self.version), "build": self.build}
        path.write_text(json.dumps(data, indent=2) + "\n")


# MARK: - App Store Connect


class AppStoreConnect:
    """Signs requests to the App Store Connect API with a team API key."""

    def __init__(self, key_identifier: str, issuer: str, key_path: pathlib.Path) -> None:
        self.key_identifier = key_identifier
        self.issuer = issuer
        self.key_path = key_path
        self._token: Optional[str] = None
        self._token_expiry = 0.0

    @classmethod
    def from_environment(cls) -> "AppStoreConnect":
        names = ("TESTFLIGHT_API_KEY_ID", "TESTFLIGHT_API_ISSUER_ID", "TESTFLIGHT_API_KEY_PATH")
        missing = [name for name in names if not os.environ.get(name)]
        if missing:
            raise TestFlightError(f"Set {', '.join(missing)} to reach App Store Connect")
        key_identifier, issuer, key_path = (os.environ[name] for name in names)
        return cls(key_identifier, issuer, pathlib.Path(key_path))

    def token(self) -> str:
        now = time.time()
        if self._token is None or now > self._token_expiry - 60:
            header = {"alg": "ES256", "kid": self.key_identifier, "typ": "JWT"}
            claims = {"iss": self.issuer, "iat": int(now), "exp": int(now) + TOKEN_LIFETIME, "aud": "appstoreconnect-v1"}
            message = f"{encode_segment(header)}.{encode_segment(claims)}".encode()
            signature = sign_es256(message, self.key_path)
            self._token = f"{message.decode()}.{base64url(signature)}"
            self._token_expiry = now + TOKEN_LIFETIME
        return self._token

    def request(self, method: str, path: str, query: Optional[dict] = None, body: Optional[dict] = None) -> dict:
        url = API + path + (f"?{urllib.parse.urlencode(query)}" if query else "")
        data = json.dumps(body).encode() if body is not None else None
        for attempt in range(1, 6):
            request = urllib.request.Request(url, data=data, method=method)
            request.add_header("Authorization", f"Bearer {self.token()}")
            if data is not None:
                request.add_header("Content-Type", "application/json")
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    payload = response.read()
                    return json.loads(payload) if payload else {}
            except urllib.error.HTTPError as error:
                if (error.code == 429 or error.code >= 500) and attempt < 5:
                    time.sleep(attempt * 5)
                    continue
                raise TestFlightError(f"{method} {path} failed: {error.code} {describe(error)}") from error
            except urllib.error.URLError as error:
                if attempt < 5:
                    time.sleep(attempt * 5)
                    continue
                raise TestFlightError(f"{method} {path} failed: {error.reason}") from error
        raise AssertionError("unreachable")

    # MARK: - Reading

    def app(self) -> str:
        apps = self.request("GET", "/v1/apps", {"filter[bundleId]": BUNDLE_IDENTIFIER})["data"]
        matches = [app["id"] for app in apps if app["attributes"]["bundleId"] == BUNDLE_IDENTIFIER]
        if len(matches) != 1:
            raise TestFlightError(f"App Store Connect has no single app for {BUNDLE_IDENTIFIER}")
        return matches[0]

    def primary_locale(self, app: str) -> str:
        return self.request("GET", f"/v1/apps/{app}", {"fields[apps]": "primaryLocale"})["data"]["attributes"]["primaryLocale"]

    def build(self, app: str, version: Version, build: int, group: Optional[str] = None) -> Optional[Build]:
        query = {
            "filter[app]": app,
            "filter[version]": str(build),
            "filter[preReleaseVersion.version]": str(version),
            "fields[builds]": "processingState",
            "limit": "2",
        }
        if group is not None:
            query["filter[betaGroups]"] = group
        builds = self.request("GET", "/v1/builds", query)["data"]
        if len(builds) > 1:
            raise TestFlightError(f"App Store Connect lists more than one build {version} ({build})")
        return Build(builds[0]["id"], builds[0]["attributes"]["processingState"]) if builds else None

    def groups(self, app: str) -> list[BetaGroup]:
        query = {"fields[betaGroups]": "name,isInternalGroup", "limit": "200"}
        groups = self.request("GET", f"/v1/apps/{app}/betaGroups", query)["data"]
        return [
            BetaGroup(group["id"], group["attributes"]["name"], bool(group["attributes"]["isInternalGroup"]))
            for group in groups
        ]

    def external_state(self, build: Build) -> str:
        detail = self.request("GET", f"/v1/builds/{build.identifier}/buildBetaDetail")["data"]
        return detail["attributes"]["externalBuildState"]

    # MARK: - Distribution

    def wait_until_processed(self, app: str, version: Version, build: int, timeout: float) -> Build:
        deadline = time.monotonic() + timeout
        while True:
            found = self.build(app, version, build)
            if found is not None and found.processing_state == "VALID":
                return found
            if found is not None and found.processing_state in ("FAILED", "INVALID"):
                raise TestFlightError(f"App Store Connect could not process {version} ({build}): {found.processing_state}")
            if time.monotonic() > deadline:
                state = found.processing_state if found else "not listed"
                raise TestFlightError(f"{version} ({build}) is still {state} in App Store Connect")
            time.sleep(POLL_INTERVAL)

    def set_what_to_test(self, build: Build, app: str, text: str, version: Version, number: int) -> None:
        """Sets What to Test in the app's primary language, which testers see when no other matches theirs."""
        locale = self.primary_locale(app)
        query = {"fields[betaBuildLocalizations]": "locale", "limit": "50"}
        localizations = self.request("GET", f"/v1/builds/{build.identifier}/betaBuildLocalizations", query)["data"]
        existing = next((item["id"] for item in localizations if item["attributes"]["locale"] == locale), None)
        if existing is not None:
            body = {"data": {"type": "betaBuildLocalizations", "id": existing, "attributes": {"whatsNew": text}}}
            self.request("PATCH", f"/v1/betaBuildLocalizations/{existing}", body=body)
        else:
            body = {
                "data": {
                    "type": "betaBuildLocalizations",
                    "attributes": {"locale": locale, "whatsNew": text},
                    "relationships": {"build": {"data": {"type": "builds", "id": build.identifier}}},
                }
            }
            self.request("POST", "/v1/betaBuildLocalizations", body=body)
        print(f"Set What to Test for {version} ({number}) in {locale}.")

    def add(self, build: Build, group: BetaGroup, app: str, version: Version, number: int) -> None:
        if self.build(app, version, number, group=group.identifier) is not None:
            print(f"{version} ({number}) is already in {group.name}.")
            return
        body = {"data": [{"type": "builds", "id": build.identifier}]}
        self.request("POST", f"/v1/betaGroups/{group.identifier}/relationships/builds", body=body)
        print(f"Added {version} ({number}) to {group.name}.")

    def submit_for_review(self, build: Build, version: Version, number: int, timeout: float) -> None:
        # The external state follows processing by a moment.
        deadline = time.monotonic() + timeout
        state = self.external_state(build)
        while state == "PROCESSING" and time.monotonic() < deadline:
            time.sleep(POLL_INTERVAL)
            state = self.external_state(build)
        if state == "READY_FOR_BETA_SUBMISSION":
            body = {
                "data": {
                    "type": "betaAppReviewSubmissions",
                    "relationships": {"build": {"data": {"type": "builds", "id": build.identifier}}},
                }
            }
            self.request("POST", "/v1/betaAppReviewSubmissions", body=body)
            print(f"Submitted {version} ({number}) for Beta App Review.")
        elif state in ("WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW", "BETA_APPROVED", "IN_BETA_TESTING"):
            print(f"{version} ({number}) is already {state.lower().replace('_', ' ')}.")
        else:
            raise TestFlightError(f"{version} ({number}) can't be submitted for Beta App Review: {state}")


# MARK: - What to Test


def plain(text: str) -> str:
    return MARKUP.sub(lambda match: match.group("strong") or match.group("code") or match.group("label"), text)


def changes_for(repository_root: pathlib.Path, version: Version, since: Optional[str]) -> list[ReleaseNoteEntry]:
    """The public entries for iPhone and iPad that HEAD has and `since` lacked, in release order.

    Without `since`, the entries of `version` alone.
    """
    catalog = read_catalog_at(repository_root, "HEAD")
    if catalog is None:
        raise TestFlightError("HEAD has no release notes")
    if since is None:
        notes = catalog.notes(version)
        return notes.public_entries(PLATFORM) if notes else []
    previous = read_catalog_at(repository_root, since)
    published = set(previous.entries) if previous else set()
    return [
        entry
        for identifier, entry in catalog.entries.items()
        if identifier not in published and entry.is_public and entry.reaches(PLATFORM)
    ]


def what_to_test(changes: list[ReleaseNoteEntry], version: Version) -> str:
    """The changes by category, newest kept when they don't all fit, and the release's page."""
    footer = f"All changes: {RELEASE_PAGES}/{version}/"
    shown = list(changes)
    while True:
        lines: list[str] = []
        if len(shown) < len(changes):
            lines += [f"The {len(shown)} newest of {len(changes)} changes:", ""]
        if not changes:
            lines += ["Behind-the-scenes improvements.", ""]
        for category, heading in CATEGORY_HEADINGS:
            messages = [plain(change.message) for change in shown if change.category == category]
            if messages:
                lines += [heading, *(f"- {message}" for message in messages), ""]
        text = "\n".join([*lines, footer])
        if len(text) <= WHAT_TO_TEST_LIMIT or not shown:
            return text[:WHAT_TO_TEST_LIMIT]
        shown.pop(0)


# MARK: - Tokens


def base64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def encode_segment(value: dict) -> str:
    return base64url(json.dumps(value, separators=(",", ":")).encode())


def sign_es256(message: bytes, key_path: pathlib.Path) -> bytes:
    """Sign with openssl, which answers DER, and convert to the JOSE form r || s."""
    result = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", str(key_path)],
        input=message, capture_output=True, check=False,
    )
    if result.returncode != 0:
        raise TestFlightError("openssl could not sign with the App Store Connect key")
    der = result.stdout
    if len(der) < 8 or der[0] != 0x30 or der[1] != len(der) - 2:
        raise TestFlightError("openssl answered an unexpected signature")
    parts = []
    index = 2
    for _ in range(2):
        if der[index] != 0x02:
            raise TestFlightError("openssl answered an unexpected signature")
        length = der[index + 1]
        parts.append(der[index + 2:index + 2 + length].lstrip(b"\0").rjust(32, b"\0"))
        index += 2 + length
    return b"".join(parts)


def describe(error: urllib.error.HTTPError) -> str:
    try:
        errors = json.loads(error.read()).get("errors", [])
    except (ValueError, OSError):
        return error.reason
    return "; ".join(item.get("detail") or item.get("title", "") for item in errors) or error.reason


# MARK: - Commands


def state(arguments: argparse.Namespace) -> None:
    api = AppStoreConnect.from_environment()
    found = api.build(api.app(), arguments.version, arguments.build)
    print(found.processing_state if found else "missing")


def notes(arguments: argparse.Namespace) -> None:
    changes = changes_for(pathlib.Path.cwd(), arguments.version, arguments.since)
    print(what_to_test(changes, arguments.version))


def distribute(arguments: argparse.Namespace) -> None:
    text = arguments.what_to_test.read_text().strip() if arguments.what_to_test else None
    api = AppStoreConnect.from_environment()
    app = api.app()
    timeout = arguments.timeout_minutes * 60
    build = api.wait_until_processed(app, arguments.version, arguments.build, timeout)
    print(f"App Store Connect processed {arguments.version} ({arguments.build}).")
    if text:
        # What to Test informs testers; failing to set it holds no build back.
        try:
            api.set_what_to_test(build, app, text, arguments.version, arguments.build)
        except (TestFlightError, KeyError) as error:
            print(f"::warning::Could not set What to Test: {error}")
    groups = {group.name: group for group in api.groups(app)}
    missing = [name for name in arguments.group if name not in groups]
    if missing:
        raise TestFlightError(f"The app has no TestFlight group named {', '.join(missing)}")
    chosen = [groups[name] for name in arguments.group]
    for group in chosen:
        api.add(build, group, app, arguments.version, arguments.build)
    if any(not group.internal for group in chosen):
        api.submit_for_review(build, arguments.version, arguments.build, timeout)


def record(arguments: argparse.Namespace) -> None:
    candidate = Record(arguments.commit, arguments.version, arguments.build)
    if candidate.supersedes(Record.read(arguments.file)):
        candidate.write(arguments.file)
        print("changed")
    else:
        print("unchanged")


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)

    def build_arguments(command: argparse.ArgumentParser) -> None:
        command.add_argument("--version", required=True, type=Version.parse)
        command.add_argument("--build", required=True, type=int)

    state_command = commands.add_parser("state")
    build_arguments(state_command)
    state_command.set_defaults(run=state)

    notes_command = commands.add_parser("notes")
    notes_command.add_argument("--version", required=True, type=Version.parse)
    notes_command.add_argument("--since", help="the commit of the previous TestFlight build")
    notes_command.set_defaults(run=notes)

    distribute_command = commands.add_parser("distribute")
    build_arguments(distribute_command)
    distribute_command.add_argument("--group", action="append", default=[])
    distribute_command.add_argument("--what-to-test", type=pathlib.Path, help="a file with the build's What to Test")
    distribute_command.add_argument("--timeout-minutes", type=float, default=60)
    distribute_command.set_defaults(run=distribute)

    record_command = commands.add_parser("record")
    record_command.add_argument("file", type=pathlib.Path)
    record_command.add_argument("--commit", required=True)
    build_arguments(record_command)
    record_command.set_defaults(run=record)
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    try:
        arguments.run(arguments)
    except (TestFlightError, VersionError, CatalogValidationError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
