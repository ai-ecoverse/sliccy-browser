#!/usr/bin/env python3
"""Send a Sliccy Browser build on through TestFlight once build-ios.sh or build-mac.sh uploaded it.

    testflight.py builds [--limit N]
        lists the app's newest builds with their platform and their
        processing, TestFlight and Beta App Review states
    testflight.py build-number
        prints a build number for the next upload: the UTC time as yymmddHHMM,
        or one more than the newest build App Store Connect lists when that is
        higher
    testflight.py notes [--platform ios|visionos|macos] [--since COMMIT]
                        [--title TITLE]
        prints the build's What to Test: the public release-note entries for
        the platform that HEAD has and COMMIT, the previous TestFlight
        build, lacked; without COMMIT, the ones HEAD adds to its first parent.
        The Mac's leave out MAC_LEFT_OUT, on what the Mac app doesn't have.
        Without such entries, TITLE, the merged pull request's title, or else
        HEAD's subject
    testflight.py distribute --build B [--platform ios|visionos|macos]
                             [--what-to-test FILE] [--internal-only] [--dry-run]
        waits until App Store Connect has processed build B of the platform,
        by default ios, sets its What to Test to FILE's text, adds it to the
        internal group Internal, which has it at once, then to the external
        group Public and submits it for Beta App Review. Apple reviews one
        build of a platform's version at a time: while another waits for
        review or is in review, the build stays in Public as Ready to Submit
        and the command still succeeds. --internal-only stops after
        Internal: the build goes neither to Public nor to review, and failing
        to add it to Internal fails the command. --dry-run reads everything
        and says what it would change, changing nothing

The Vision Pro app is the iPhone and iPad app built for visionOS, so the notes
for iPhone and iPad are its notes too.

`builds`, `build-number` and `distribute` use the App Store Connect API key
ASC_KEY_ID of issuer ASC_ISSUER_ID, read from ASC_KEY_PATH, by default
~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8, as the build
scripts do. The key needs the App Manager role.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
import datetime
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

REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPOSITORY_ROOT / ".config/mise/lib"))
from release_note_catalog import CatalogValidationError, ReleaseNoteEntry, read_catalog_at  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
# Sliccy Browser, ai.sliccy.browser, in App Store Connect.
APP = "6845716259"
# Public, the external TestFlight group every build of main goes to.
PUBLIC_GROUP = "2d740c70-0791-42bc-bb49-a46b1f26d854"
# Internal, the team's own TestFlight group. Its testers get every build of
# main too, without waiting for Beta App Review.
INTERNAL_GROUP = "eabb6370-00cb-432d-abaa-b3c4f717978e"
# What to Test is written in the app's primary language, which testers see
# when no other matches theirs.
LOCALE = "en-US"
# Apple accepts tokens for at most 20 minutes.
TOKEN_LIFETIME = 15 * 60
POLL_INTERVAL = 30
# How long a build App Store Connect lists as processed may still be unknown to
# the TestFlight groups. Two builds refused at first were taken within
# eight minutes.
NEW_BUILD_TIMEOUT = 10 * 60
# App Store Connect keeps at most 4,000 characters of What to Test.
WHAT_TO_TEST_LIMIT = 4000
# The platforms the app is on: the names the build scripts give them, and App
# Store Connect's, which numbers and reviews each platform's builds on their own.
PLATFORMS = {"ios": "IOS", "visionos": "VISION_OS", "macos": "MAC_OS"}
# The release notes' name for each platform's app.
NOTES_PLATFORMS = {"ios": "ios", "visionos": "ios", "macos": "mac"}
# Entries for the Mac on what Sliccy Browser for Mac leaves out, which
# Fork/Sliccy/README.md lists. Merging an upstream release adds its own here.
MAC_LEFT_OUT = frozenset({
    # Agents reach Crest through its helper, crest-browser.
    "agent-snapshot-unboxed-wrappers",
    "agents-run-crest-commands",
    # Crest's Picture in Picture window.
    "pip-minimize-and-pause-on-close-setting",
    "pip-mute-button",
    # A second engine, and the extensions only Chromium runs.
    "extension-menu-closes-side-panel",
    "extension-notification-names",
    "extension-notifications-ask-macos",
    "jiohotstar-opens-in-webkit",
    "reload-keeps-the-engine",
    "shortcuts-with-extensions",
    # Crest's What's New page after an update.
    "open-whats-new-after-update-setting",
})
CATEGORY_HEADINGS = (("new", "New"), ("improved", "Improved"), ("fixed", "Fixed"))
# What to Test is plain text, so release-note markup (bold, code and links)
# gives way to its words.
MARKUP = re.compile(r"\*\*(?P<strong>.+?)\*\*|`(?P<code>[^`]+)`|\[(?P<label>[^\]]+)\]\([^)\s]+\)")
# Beta App Review states in which Apple refuses another build of the version.
REVIEW_PENDING = ("WAITING_FOR_REVIEW", "IN_REVIEW")


class TestFlightError(RuntimeError):
    """App Store Connect refused a request, or a build can't reach TestFlight."""


class RequestRefused(TestFlightError):
    """App Store Connect answered a request with an error status."""

    def __init__(self, method: str, path: str, status: int, detail: str) -> None:
        super().__init__(f"{method} {path} failed: {status} {detail}")
        self.status = status


# MARK: - Types


@dataclass(frozen=True)
class Build:
    """A build App Store Connect lists for the app, with the states TestFlight gives it."""

    identifier: str
    number: str
    version: str
    platform: str
    processing_state: str
    external_state: Optional[str]
    review_state: Optional[str]
    uploaded: str

    @property
    def label(self) -> str:
        return f"{self.version} ({self.number})"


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
        missing = [name for name in ("ASC_KEY_ID", "ASC_ISSUER_ID") if not os.environ.get(name)]
        if missing:
            raise TestFlightError(f"Set {' and '.join(missing)} to reach App Store Connect")
        key_identifier = os.environ["ASC_KEY_ID"]
        default_path = pathlib.Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{key_identifier}.p8"
        key_path = pathlib.Path(os.environ.get("ASC_KEY_PATH") or default_path)
        if not key_path.is_file():
            raise TestFlightError(f"No App Store Connect key at {key_path}")
        return cls(key_identifier, os.environ["ASC_ISSUER_ID"], key_path)

    def token(self) -> str:
        now = time.time()
        if self._token is None or now > self._token_expiry - 60:
            header = {"alg": "ES256", "kid": self.key_identifier, "typ": "JWT"}
            claims = {"iss": self.issuer, "iat": int(now), "exp": int(now) + TOKEN_LIFETIME, "aud": "appstoreconnect-v1"}
            message = f"{encode_segment(header)}.{encode_segment(claims)}".encode()
            self._token = f"{message.decode()}.{base64url(sign_es256(message, self.key_path))}"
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
                raise RequestRefused(method, path, error.code, describe(error)) from error
            except urllib.error.URLError as error:
                if attempt < 5:
                    time.sleep(attempt * 5)
                    continue
                raise TestFlightError(f"{method} {path} failed: {error.reason}") from error
        raise AssertionError("unreachable")

    # MARK: - Reading

    def builds(self, limit: int, **filters: str) -> list[Build]:
        """The app's builds matching `filters`, newest upload first."""
        query = {
            "filter[app]": APP,
            "sort": "-uploadedDate",
            "limit": str(limit),
            "include": "preReleaseVersion,buildBetaDetail,betaAppReviewSubmission",
            "fields[builds]": "version,processingState,uploadedDate,preReleaseVersion,buildBetaDetail,betaAppReviewSubmission",
            "fields[preReleaseVersions]": "version,platform",
            "fields[buildBetaDetails]": "externalBuildState",
            "fields[betaAppReviewSubmissions]": "betaReviewState",
            **{f"filter[{name}]": value for name, value in filters.items()},
        }
        answer = self.request("GET", "/v1/builds", query)
        included = {(item["type"], item["id"]): item["attributes"] for item in answer.get("included", [])}

        def related(build: dict, name: str, key: str) -> Optional[str]:
            reference = (build.get("relationships", {}).get(name) or {}).get("data")
            return included.get((reference["type"], reference["id"]), {}).get(key) if reference else None

        return [
            Build(
                identifier=build["id"],
                number=build["attributes"]["version"],
                version=related(build, "preReleaseVersion", "version") or "?",
                platform=related(build, "preReleaseVersion", "platform") or "?",
                processing_state=build["attributes"]["processingState"],
                external_state=related(build, "buildBetaDetail", "externalBuildState"),
                review_state=related(build, "betaAppReviewSubmission", "betaReviewState"),
                uploaded=build["attributes"].get("uploadedDate", ""),
            )
            for build in answer["data"]
        ]

    def build(self, number: str, platform: str) -> Optional[Build]:
        """The build `number` of `platform`, as App Store Connect names it."""
        found = self.builds(2, version=number, **{"preReleaseVersion.platform": platform})
        if len(found) > 1:
            raise TestFlightError(f"App Store Connect lists more than one {platform} build {number}")
        return found[0] if found else None

    def build_in_review(self, build: Build) -> Optional[Build]:
        """Another build of `build`'s platform and version that waits for Beta App Review or is in it."""
        found = self.builds(
            5,
            **{
                "preReleaseVersion.version": build.version,
                "preReleaseVersion.platform": build.platform,
                "betaAppReviewSubmission.betaReviewState": ",".join(REVIEW_PENDING),
                "expired": "false",
            },
        )
        return next((other for other in found if other.identifier != build.identifier), None)

    def group_name(self, group: str, internal: bool) -> str:
        """The name of `group`, after checking it is an internal or an external one."""
        answer = self.request("GET", f"/v1/betaGroups/{group}", {"fields[betaGroups]": "name,isInternalGroup,app"})
        attributes = answer["data"]["attributes"]
        if attributes["isInternalGroup"] and not internal:
            raise TestFlightError(f"{attributes['name']} is an internal group, so its builds take no Beta App Review")
        if internal and not attributes["isInternalGroup"]:
            raise TestFlightError(f"{attributes['name']} is an external group, so its builds wait for Beta App Review")
        return attributes["name"]

    def in_group(self, build: Build, group: str) -> bool:
        # Builds don't list their groups, so ask for the build among the group's.
        found = self.request("GET", "/v1/builds", {
            "filter[app]": APP,
            "filter[id]": build.identifier,
            "filter[betaGroups]": group,
            "fields[builds]": "version",
            "limit": "1",
        })["data"]
        return bool(found)

    # MARK: - Distribution

    def wait_until_processed(self, number: str, platform: str, timeout: float) -> Build:
        deadline = time.monotonic() + timeout
        while True:
            found = self.build(number, platform)
            if found is not None and found.processing_state == "VALID":
                return found
            if found is not None and found.processing_state in ("FAILED", "INVALID"):
                raise TestFlightError(f"App Store Connect could not process {found.label}: {found.processing_state}")
            if time.monotonic() > deadline:
                state = found.processing_state if found else "not listed"
                raise TestFlightError(f"{platform} build {number} is still {state} in App Store Connect")
            print(f"{platform} build {number} is {found.processing_state if found else 'not listed yet'}; waiting.", flush=True)
            time.sleep(POLL_INTERVAL)

    def set_what_to_test(self, build: Build, text: str, dry_run: bool) -> None:
        query = {"fields[betaBuildLocalizations]": "locale", "limit": "50"}
        localizations = self.request("GET", f"/v1/builds/{build.identifier}/betaBuildLocalizations", query)["data"]
        existing = next((item["id"] for item in localizations if item["attributes"]["locale"] == LOCALE), None)
        if dry_run:
            action = "update its" if existing else "add an"
            print(f"Would {action} {LOCALE} What to Test for {build.label}, {len(text)} characters.")
            return
        if existing is not None:
            body = {"data": {"type": "betaBuildLocalizations", "id": existing, "attributes": {"whatsNew": text}}}
            self.request("PATCH", f"/v1/betaBuildLocalizations/{existing}", body=body)
        else:
            body = {
                "data": {
                    "type": "betaBuildLocalizations",
                    "attributes": {"locale": LOCALE, "whatsNew": text},
                    "relationships": {"build": {"data": {"type": "builds", "id": build.identifier}}},
                }
            }
            self.request("POST", "/v1/betaBuildLocalizations", body=body)
        print(f"Set What to Test for {build.label} in {LOCALE}.")

    def add_to_group(self, build: Build, group: str, group_name: str, dry_run: bool) -> None:
        if self.in_group(build, group):
            print(f"{build.label} is already in {group_name}.")
            return
        if dry_run:
            print(f"Would add {build.label} to {group_name}.")
            return
        # The build's side of the relationship: the group's side answers 404
        # for a build processed moments ago. This side can too, for minutes.
        body = {"data": [{"type": "betaGroups", "id": group}]}
        deadline = time.monotonic() + NEW_BUILD_TIMEOUT
        while True:
            try:
                self.request("POST", f"/v1/builds/{build.identifier}/relationships/betaGroups", body=body)
                break
            except RequestRefused as error:
                if error.status != 404 or time.monotonic() >= deadline:
                    raise
            print(f"App Store Connect can't add {build.label} to {group_name} yet; trying again.", flush=True)
            time.sleep(POLL_INTERVAL)
        print(f"Added {build.label} to {group_name}.")

    def submit_for_review(self, build: Build, group_name: str, timeout: float, dry_run: bool) -> None:
        # The external state follows processing by a moment.
        deadline = time.monotonic() + timeout
        while build.external_state in (None, "PROCESSING") and time.monotonic() < deadline and not dry_run:
            time.sleep(POLL_INTERVAL)
            build = self.build(build.number, build.platform) or build
        if build.review_state is not None:
            print(f"{build.label} is already submitted for Beta App Review: {build.review_state}.")
            return
        if build.external_state != "READY_FOR_BETA_SUBMISSION" and not dry_run:
            raise TestFlightError(f"{build.label} can't be submitted for Beta App Review: {build.external_state}")
        if self.waits_behind_review(build, group_name):
            return
        if dry_run:
            print(f"Would submit {build.label} for Beta App Review (external state {build.external_state}).")
            return
        body = {
            "data": {
                "type": "betaAppReviewSubmissions",
                "relationships": {"build": {"data": {"type": "builds", "id": build.identifier}}},
            }
        }
        try:
            answer = self.request("POST", "/v1/betaAppReviewSubmissions", body=body)
        except RequestRefused as error:
            # Another build's review can start between the check and the
            # submission: Apple then answers 422, "Another build is in review".
            if error.status in (409, 422) and self.waits_behind_review(build, group_name):
                return
            raise
        print(f"Submitted {build.label} for Beta App Review: {answer['data']['attributes']['betaReviewState']}.")

    def waits_behind_review(self, build: Build, group_name: str) -> bool:
        """Whether another build of the version holds the review, which leaves this one Ready to Submit."""
        blocking = self.build_in_review(build)
        if blocking is None:
            return False
        print(
            f"::notice title=Beta App Review::{build.label} stays in {group_name} as Ready to Submit while "
            f"{blocking.label} is {blocking.review_state}. Submit it in App Store Connect once that review ends."
        )
        return True


# MARK: - What to Test


def changes_since(since: Optional[str], platform: str) -> list[ReleaseNoteEntry]:
    """The public entries for `platform` that HEAD has and `since` (by default HEAD's first parent) lacked."""
    catalog = read_catalog_at(REPOSITORY_ROOT, "HEAD")
    if catalog is None:
        return []
    previous = read_catalog_at(REPOSITORY_ROOT, since or "HEAD^1")
    published = set(previous.entries) if previous else set()
    return [
        entry
        for identifier, entry in catalog.entries.items()
        if identifier not in published and entry.is_public and entry.reaches(NOTES_PLATFORMS[platform])
        and not (platform == "macos" and identifier in MAC_LEFT_OUT)
    ]


def what_to_test(changes: list[ReleaseNoteEntry], title: str) -> str:
    """The changes by category, newest kept when they don't all fit; `title` when there are none."""
    if not changes:
        return title[:WHAT_TO_TEST_LIMIT]
    shown = list(changes)
    while True:
        lines: list[str] = []
        if len(shown) < len(changes):
            lines += [f"The {len(shown)} newest of {len(changes)} changes:", ""]
        for category, heading in CATEGORY_HEADINGS:
            messages = [plain(change.message) for change in shown if change.category == category]
            if messages:
                lines += [heading, *(f"- {message}" for message in messages), ""]
        text = "\n".join(lines).strip()
        if len(text) <= WHAT_TO_TEST_LIMIT or len(shown) == 1:
            return text[:WHAT_TO_TEST_LIMIT]
        shown.pop(0)


def plain(text: str) -> str:
    return MARKUP.sub(lambda match: match.group("strong") or match.group("code") or match.group("label"), text)


def head_subject() -> str:
    result = subprocess.run(["git", "log", "-1", "--format=%s", "HEAD"], cwd=REPOSITORY_ROOT,
                            capture_output=True, text=True, check=True)
    return result.stdout.strip()


# MARK: - Tokens


def base64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def encode_segment(value: dict) -> str:
    return base64url(json.dumps(value, separators=(",", ":")).encode())


def sign_es256(message: bytes, key_path: pathlib.Path) -> bytes:
    """Sign with openssl, which answers DER, and convert to the JOSE form r || s."""
    result = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(key_path)],
                            input=message, capture_output=True, check=False)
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
        return str(error.reason)
    return "; ".join(item.get("detail") or item.get("title", "") for item in errors) or str(error.reason)


# MARK: - Commands


def list_builds(arguments: argparse.Namespace) -> None:
    for build in AppStoreConnect.from_environment().builds(arguments.limit):
        print(f"{build.label:<20} {build.platform:<9} {build.uploaded[:16]:<16} {build.processing_state:<10} "
              f"{build.external_state or '-':<26} {build.review_state or '-'}")


def build_number(arguments: argparse.Namespace) -> None:
    now = int(datetime.datetime.now(datetime.timezone.utc).strftime("%y%m%d%H%M"))
    numbers = [int(build.number) for build in AppStoreConnect.from_environment().builds(50) if build.number.isdigit()]
    print(max([now, *(number + 1 for number in numbers)]))


def notes(arguments: argparse.Namespace) -> None:
    print(what_to_test(changes_since(arguments.since, arguments.platform), arguments.title or head_subject()))


def distribute(arguments: argparse.Namespace) -> None:
    text = arguments.what_to_test.read_text().strip()[:WHAT_TO_TEST_LIMIT] if arguments.what_to_test else ""
    api = AppStoreConnect.from_environment()
    platform = PLATFORMS[arguments.platform]
    timeout = arguments.timeout_minutes * 60
    public_name = None if arguments.internal_only else api.group_name(PUBLIC_GROUP, internal=False)
    if arguments.dry_run:
        build = api.build(arguments.build, platform)
        if build is None:
            raise TestFlightError(f"App Store Connect lists no {platform} build {arguments.build}")
        print(f"{build.label} is {build.processing_state}; external state {build.external_state}.")
    else:
        build = api.wait_until_processed(arguments.build, platform, timeout)
        print(f"App Store Connect processed {build.label}.")
    if text:
        # What to Test informs testers; failing to set it holds no build back.
        try:
            api.set_what_to_test(build, text, arguments.dry_run)
        except (TestFlightError, KeyError) as error:
            print(f"::warning::Could not set What to Test: {error}")
    # Internal comes first, so the team has the build even when App Store
    # Connect refuses to add it to Public or to review it. Failing to add it to
    # Internal fails the run only when the build goes nowhere else.
    try:
        internal_name = api.group_name(INTERNAL_GROUP, internal=True)
        api.add_to_group(build, INTERNAL_GROUP, internal_name, arguments.dry_run)
    except (TestFlightError, KeyError) as error:
        if public_name is None:
            raise
        print(f"::warning::Could not add {build.label} to the internal group: {error}")
    if public_name is None:
        print(
            f"::notice title=TestFlight::{build.label} goes to {internal_name} only: {arguments.platform} builds are "
            "paused for Public and Beta App Review."
        )
        return
    api.add_to_group(build, PUBLIC_GROUP, public_name, arguments.dry_run)
    api.submit_for_review(build, public_name, timeout, arguments.dry_run)


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)

    builds_command = commands.add_parser("builds")
    builds_command.add_argument("--limit", type=int, default=10)
    builds_command.set_defaults(run=list_builds)

    commands.add_parser("build-number").set_defaults(run=build_number)

    notes_command = commands.add_parser("notes")
    notes_command.add_argument("--platform", choices=sorted(PLATFORMS), default="ios", help="the build's platform")
    notes_command.add_argument("--since", help="the commit of the previous TestFlight build")
    notes_command.add_argument("--title", help="the merged pull request's title, for a build without release notes")
    notes_command.set_defaults(run=notes)

    distribute_command = commands.add_parser("distribute")
    distribute_command.add_argument("--build", required=True, help="the build number the build script uploaded")
    distribute_command.add_argument("--platform", choices=sorted(PLATFORMS), default="ios", help="the build's platform")
    distribute_command.add_argument("--what-to-test", type=pathlib.Path, help="a file with the build's What to Test")
    distribute_command.add_argument("--timeout-minutes", type=float, default=60)
    distribute_command.add_argument("--internal-only", action="store_true",
                                    help="add the build to Internal and stop: no Public, no Beta App Review")
    distribute_command.add_argument("--dry-run", action="store_true", help="read only, and say what would change")
    distribute_command.set_defaults(run=distribute)
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    try:
        arguments.run(arguments)
    except (TestFlightError, CatalogValidationError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
