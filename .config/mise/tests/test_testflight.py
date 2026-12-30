#!/usr/bin/env python3
"""Send a TestFlight build its What to Test through a recorded App Store Connect."""

from __future__ import annotations

import argparse
import contextlib
import importlib.util
import io
import pathlib
import sys
import tempfile
import unittest
from unittest import mock


REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]


def load_testflight():
    path = REPOSITORY_ROOT / ".config/mise/tasks/release/testflight.py"
    specification = importlib.util.spec_from_file_location("testflight", path)
    if specification is None or specification.loader is None:
        raise RuntimeError(f"Unable to load {path}")
    module = importlib.util.module_from_spec(specification)
    # Dataclasses look their module up while it loads.
    sys.modules["testflight"] = module
    specification.loader.exec_module(module)
    return module


testflight = load_testflight()


class RecordedAppStoreConnect(testflight.AppStoreConnect):
    """Answers as App Store Connect does for one processed build and its internal group."""

    def __init__(self, localizations: list[dict], refuses_localizations: bool = False) -> None:
        super().__init__("KEY", "ISSUER", pathlib.Path("unused.p8"))
        self.localizations = localizations
        self.refuses_localizations = refuses_localizations
        self.calls: list[tuple[str, str, dict | None]] = []

    def request(self, method: str, path: str, query: dict | None = None, body: dict | None = None) -> dict:
        self.calls.append((method, path, body))
        query = query or {}
        if (method, path) == ("GET", "/v1/apps"):
            return {"data": [{"id": "app", "attributes": {"bundleId": testflight.BUNDLE_IDENTIFIER}}]}
        if (method, path) == ("GET", "/v1/apps/app"):
            return {"data": {"attributes": {"primaryLocale": "en-US"}}}
        if (method, path) == ("GET", "/v1/builds"):
            if "filter[betaGroups]" in query:
                return {"data": []}
            return {"data": [{"id": "build", "attributes": {"processingState": "VALID"}}]}
        if path == "/v1/builds/build/betaBuildLocalizations":
            if self.refuses_localizations:
                raise testflight.TestFlightError(f"{method} {path} failed: 403 Forbidden")
            return {"data": self.localizations}
        if (method, path) == ("GET", "/v1/apps/app/betaGroups"):
            return {"data": [{"id": "internal", "attributes": {"name": "Crest Internal", "isInternalGroup": True}}]}
        if method in ("PATCH", "POST"):
            return {}
        raise AssertionError(f"Unexpected request {method} {path}")


class WhatToTestTests(unittest.TestCase):
    def distribute(self, api: RecordedAppStoreConnect) -> str:
        with tempfile.TemporaryDirectory() as temporary:
            notes = pathlib.Path(temporary) / "what-to-test.txt"
            notes.write_text("Fixed\n- The Start Page opens what you type.\n")
            arguments = argparse.Namespace(
                version=testflight.Version.parse("0.12.9"), build=1900, group=["Crest Internal"],
                timeout_minutes=1, what_to_test=notes,
            )
            output = io.StringIO()
            with mock.patch.object(testflight.AppStoreConnect, "from_environment", return_value=api), \
                    contextlib.redirect_stdout(output):
                testflight.distribute(arguments)
            return output.getvalue()

    def writes(self, api: RecordedAppStoreConnect) -> list[tuple[str, str, dict | None]]:
        return [call for call in api.calls if call[0] in ("PATCH", "POST")]

    def test_what_to_test_updates_the_primary_language_before_the_build_reaches_a_group(self) -> None:
        api = RecordedAppStoreConnect([
            {"id": "arabic", "attributes": {"locale": "ar-SA"}},
            {"id": "english", "attributes": {"locale": "en-US"}},
        ])
        self.distribute(api)
        self.assertEqual(self.writes(api), [
            ("PATCH", "/v1/betaBuildLocalizations/english", {"data": {
                "type": "betaBuildLocalizations", "id": "english",
                "attributes": {"whatsNew": "Fixed\n- The Start Page opens what you type."},
            }}),
            ("POST", "/v1/betaGroups/internal/relationships/builds", {"data": [{"type": "builds", "id": "build"}]}),
        ])

    def test_what_to_test_creates_the_primary_language_when_the_build_has_none(self) -> None:
        api = RecordedAppStoreConnect([])
        self.distribute(api)
        self.assertEqual(self.writes(api)[0], ("POST", "/v1/betaBuildLocalizations", {"data": {
            "type": "betaBuildLocalizations",
            "attributes": {"locale": "en-US", "whatsNew": "Fixed\n- The Start Page opens what you type."},
            "relationships": {"build": {"data": {"type": "builds", "id": "build"}}},
        }}))

    def test_a_refused_what_to_test_still_sends_the_build_to_its_testers(self) -> None:
        api = RecordedAppStoreConnect([], refuses_localizations=True)
        output = self.distribute(api)
        self.assertIn("::warning::Could not set What to Test", output)
        self.assertEqual(self.writes(api), [
            ("POST", "/v1/betaGroups/internal/relationships/builds", {"data": [{"type": "builds", "id": "build"}]}),
        ])


if __name__ == "__main__":
    unittest.main()
