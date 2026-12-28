#!/usr/bin/env python3
"""Behavioral coverage for resolving what a channel last published."""

from __future__ import annotations

import importlib.util
import pathlib
import sys
import unittest


REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]


def load_script_module(name: str, filename: str):
    path = REPOSITORY_ROOT / filename
    specification = importlib.util.spec_from_file_location(name, path)
    if specification is None or specification.loader is None:
        raise RuntimeError(f"Unable to load {path}")
    module = importlib.util.module_from_spec(specification)
    # Dataclasses look their module up while it loads.
    sys.modules[name] = module
    specification.loader.exec_module(module)
    return module


class PublishedReleaseResolutionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.resolver = load_script_module("resolve_published_release", ".config/mise/tasks/release/resolve-published.py",
        )

    def test_development_baseline_comes_from_the_latest_appcast_installer(self) -> None:
        appcast = """\
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item>
      <sparkle:channel>development</sparkle:channel>
      <enclosure url="https://github.com/crest-browser/Crest/releases/download/development/Installer-Crest-0.4.0-development-2026-08-17-3e67cd3-arm64.dmg" />
    </item>
    <item>
      <sparkle:channel>development</sparkle:channel>
      <enclosure url="https://github.com/crest-browser/Crest/releases/download/development/Crest-0.4.0-development-2026-08-17-0c2900b-arm64.dmg" />
    </item>
  </channel>
</rss>
"""

        commit = self.resolver.published_commit_prefix(appcast, "development")

        self.assertEqual(commit, "3e67cd3")


if __name__ == "__main__":
    unittest.main()
