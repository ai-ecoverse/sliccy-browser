#!/usr/bin/env python3
"""Send a Sliccy Browser build to its TestFlight groups through a recorded App Store Connect, and write its notes."""

from __future__ import annotations

import argparse
import contextlib
import importlib.util
import io
import pathlib
import sys
import types
import unittest
from unittest import mock


REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]


def load_testflight():
    path = REPOSITORY_ROOT / ".github/fork/testflight.py"
    specification = importlib.util.spec_from_file_location("fork_testflight", path)
    if specification is None or specification.loader is None:
        raise RuntimeError(f"Unable to load {path}")
    module = importlib.util.module_from_spec(specification)
    # Dataclasses look their module up while it loads.
    sys.modules["fork_testflight"] = module
    specification.loader.exec_module(module)
    return module


testflight = load_testflight()


class Clock:
    """A clock that only sleeping moves."""

    def __init__(self) -> None:
        self.now = 0.0

    def monotonic(self) -> float:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.now += seconds


class RecordedAppStoreConnect(testflight.AppStoreConnect):
    """Lists one processed build, which its groups refuse with `status` until `known_after` seconds passed."""

    def __init__(self, clock: Clock, known_after: float, status: int = 404) -> None:
        super().__init__("KEY", "ISSUER", pathlib.Path("unused.p8"))
        self.clock = clock
        self.known_after = known_after
        self.status = status
        self.added: list[str] = []
        self.submitted = False

    def request(self, method: str, path: str, query: dict | None = None, body: dict | None = None) -> dict:
        query = query or {}
        if (method, path) == ("GET", "/v1/builds"):
            if "filter[betaGroups]" in query or "filter[betaAppReviewSubmission.betaReviewState]" in query:
                return {"data": []}
            return {
                "data": [{
                    "id": "build",
                    "attributes": {"version": "2612291804", "processingState": "VALID"},
                    "relationships": {
                        "preReleaseVersion": {"data": {"type": "preReleaseVersions", "id": "version"}},
                        "buildBetaDetail": {"data": {"type": "buildBetaDetails", "id": "detail"}},
                    },
                }],
                "included": [
                    {"type": "preReleaseVersions", "id": "version", "attributes": {"version": "0.14.0", "platform": "IOS"}},
                    {"type": "buildBetaDetails", "id": "detail",
                     "attributes": {"externalBuildState": "READY_FOR_BETA_SUBMISSION"}},
                ],
            }
        if method == "GET" and path.startswith("/v1/betaGroups/"):
            internal = path.endswith(testflight.INTERNAL_GROUP)
            return {"data": {"attributes": {"name": "Internal" if internal else "Public", "isInternalGroup": internal}}}
        if (method, path) == ("POST", "/v1/builds/build/relationships/betaGroups"):
            if self.clock.now < self.known_after:
                raise testflight.RequestRefused(method, path, self.status, "There is no resource of type 'builds'")
            self.added += [group["id"] for group in body["data"]]
            return {}
        if (method, path) == ("POST", "/v1/betaAppReviewSubmissions"):
            self.submitted = True
            return {"data": {"attributes": {"betaReviewState": "WAITING_FOR_REVIEW"}}}
        raise AssertionError(f"Unexpected request {method} {path}")


class GroupTests(unittest.TestCase):
    def distribute(self, api: RecordedAppStoreConnect) -> None:
        arguments = argparse.Namespace(build="2612291804", platform="ios", what_to_test=None, timeout_minutes=60,
                                       internal_only=False, dry_run=False)
        with mock.patch.object(testflight.AppStoreConnect, "from_environment", return_value=api), \
                mock.patch.object(testflight, "time", api.clock), contextlib.redirect_stdout(io.StringIO()):
            testflight.distribute(arguments)

    def test_a_build_its_groups_do_not_know_yet_reaches_both_once_they_do(self) -> None:
        api = RecordedAppStoreConnect(Clock(), known_after=8 * 60)
        self.distribute(api)
        self.assertEqual(api.added, [testflight.INTERNAL_GROUP, testflight.PUBLIC_GROUP])
        self.assertTrue(api.submitted)

    def test_a_build_its_groups_never_know_fails_in_the_end(self) -> None:
        api = RecordedAppStoreConnect(Clock(), known_after=float("inf"))
        with self.assertRaises(testflight.RequestRefused):
            self.distribute(api)
        self.assertLess(api.clock.now, 2 * testflight.NEW_BUILD_TIMEOUT + 2 * testflight.POLL_INTERVAL)
        self.assertFalse(api.submitted)

    def test_another_refusal_fails_at_once(self) -> None:
        api = RecordedAppStoreConnect(Clock(), known_after=60, status=403)
        with self.assertRaises(testflight.RequestRefused):
            self.distribute(api)
        self.assertEqual(api.clock.now, 0)


class NotesTests(unittest.TestCase):
    def test_only_the_macs_notes_leave_out_what_the_mac_app_does_not_have(self) -> None:
        left_out = sorted(testflight.MAC_LEFT_OUT)[0]
        entries = {
            identifier: testflight.ReleaseNoteEntry(identifier, "new", identifier, ())
            for identifier in (left_out, "typing-stays-fast")
        }
        catalogs = {"HEAD": types.SimpleNamespace(entries=entries), "before": types.SimpleNamespace(entries={})}
        with mock.patch.object(testflight, "read_catalog_at", side_effect=lambda _, treeish: catalogs[treeish]):
            noted = {
                platform: [entry.identifier for entry in testflight.changes_since("before", platform)]
                for platform in testflight.PLATFORMS
            }
        self.assertEqual(noted, {
            "ios": [left_out, "typing-stays-fast"], "visionos": [left_out, "typing-stays-fast"],
            "macos": ["typing-stays-fast"],
        })


if __name__ == "__main__":
    unittest.main()
