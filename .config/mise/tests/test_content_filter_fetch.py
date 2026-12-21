#!/usr/bin/env python3
"""Which content filter archives a build trusts, and when a release stops."""

from __future__ import annotations

import importlib.util
import os
import pathlib
import re
import sys
import unittest
from unittest import mock


REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]


def load_fetch():
    path = REPOSITORY_ROOT / ".config/mise/tasks/filter/fetch.py"
    specification = importlib.util.spec_from_file_location("content_filter_fetch", path)
    if specification is None or specification.loader is None:
        raise RuntimeError(f"Unable to load {path}")
    module = importlib.util.module_from_spec(specification)
    sys.modules["content_filter_fetch"] = module
    specification.loader.exec_module(module)
    return module


class ContentFilterFetchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.fetch = load_fetch()

    def test_attestations_count_only_from_main_and_its_merge_queue(self) -> None:
        identity = re.compile(self.fetch.signer_identity("crest-browser/Crest"))
        workflow = "https://github.com/crest-browser/Crest/.github/workflows/content-filter.yml"
        for trusted in (
            f"{workflow}@refs/heads/main",
            f"{workflow}@refs/heads/gh-readonly-queue/main/pr-1629-27df28a5272db288c0ae1688fddae459f6162e43",
            f"{workflow.replace('crest-browser/Crest', 'Crest-Browser/crest')}@refs/heads/main",
        ):
            with self.subTest(trusted=trusted):
                self.assertIsNotNone(identity.fullmatch(trusted))
        for untrusted in (
            f"{workflow}@refs/heads/feature",
            f"{workflow}@refs/heads/main-fork",
            f"{workflow}@refs/heads/MAIN",
            f"{workflow}@refs/tags/main",
            f"{workflow}@refs/heads/gh-readonly-queue/other/pr-1-abc",
            f"{workflow}@refs/pull/1629/merge",
            f"{workflow.replace('crest-browser/Crest', 'someone/Crest')}@refs/heads/main",
            f"{workflow.replace('content-filter.yml', 'ci.yml')}@refs/heads/main",
        ):
            with self.subTest(untrusted=untrusted):
                self.assertIsNone(identity.fullmatch(untrusted))

    def test_a_release_stops_where_another_build_compiles_from_source(self) -> None:
        unpublished = self.fetch.Unpublished("Cannot download the archive: HTTP Error 404")
        with mock.patch.object(self.fetch, "located", side_effect=unpublished) as located, \
                mock.patch.object(self.fetch.content_filter, "cargo", return_value="cargo"):
            with mock.patch.dict(os.environ, {"CREST_CONTENT_FILTER_ATTESTATION": "require"}):
                with self.assertRaises(SystemExit):
                    self.fetch.resolve("osx-arm64", pathlib.Path("cache"), "crest-browser/Crest", False)
            self.assertEqual(located.call_count, 1)

            located.reset_mock()
            located.side_effect = [unpublished, pathlib.Path("library")]
            with mock.patch.dict(os.environ, {"CREST_CONTENT_FILTER_ATTESTATION": ""}):
                self.fetch.resolve("osx-arm64", pathlib.Path("cache"), "crest-browser/Crest", False)
            self.assertTrue(located.call_args.args[3])


if __name__ == "__main__":
    unittest.main()
