#!/usr/bin/env python3
"""Behavioral coverage for Crest's repository-lock guardrails."""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

REPOSITORY_ROOT = Path(__file__).resolve().parents[3]
ARCHITECTURE_SCRIPT = REPOSITORY_ROOT / ".config/mise/tasks/lint/architecture.py"
REPOSITORY_CHECK = REPOSITORY_ROOT / ".config/mise/tasks/lint/repository.py"

def load_architecture_module():
    spec = importlib.util.spec_from_file_location(
        "crest_architecture_guard", ARCHITECTURE_SCRIPT
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("Unable to load .config/mise/tasks/lint/architecture.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

class ArchitectureGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.guard = load_architecture_module()

    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.fixture_root = Path(self.temporary_directory.name)
        for source_root in ("CrestShared", "CrestMac", "CrestMobile"):
            (self.fixture_root / source_root).mkdir()
        self.config_path = self.fixture_root / "guardrails.json"
        self.write_config()

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def write_config(
        self,
        *,
        excluded_paths: list[dict[str, str]] | None = None,
        import_exemptions: list[dict[str, str]] | None = None,
        xcode_exemptions: list[dict[str, str]] | None = None,
    ) -> None:
        self.config_path.write_text(
            json.dumps(
                {
                    "excludedPathPrefixes": excluded_paths or [],
                    "importExemptions": import_exemptions or [],
                    "xcode27PatternExemptions": xcode_exemptions or [],
                }
            )
        )

    def write_source(self, relative_path: str, source: str) -> None:
        destination = self.fixture_root / relative_path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(source)

    def violations(self):
        config = self.guard.load_configuration(self.config_path)
        return self.guard.scan_repository(self.fixture_root, config)

    def violation_rules(self) -> set[str]:
        return {violation.rule for violation in self.violations()}

    def test_domain_and_application_reject_outer_layer_frameworks(self) -> None:
        self.write_source(
            "CrestShared/Domain/BadDomain.swift",
            "import SwiftUI\nstruct BadDomain {}\n",
        )
        self.write_source(
            "CrestShared/Application/BadApplication.swift",
            "import WebKit\nstruct BadApplication {}\n",
        )

        self.assertEqual(
            self.violation_rules(),
            {"engine-import", "layer-import"},
        )

    def test_only_the_chromium_engine_tests_its_host_condition(self) -> None:
        self.write_source(
            "CrestShared/Application/Conditioned.swift",
            "#if CREST_CHROMIUM_HOST\nstruct A {}\n#elseif DEBUG && CREST_CHROMIUM_HOST\nstruct B {}\n#endif\n",
        )
        self.write_source(
            "CrestShared/Application/Named.swift",
            'let flagName = "CREST_CHROMIUM_HOST"\n',
        )

        self.assertEqual(
            [(violation.rule, violation.path, violation.line) for violation in self.violations()],
            [
                ("engine-condition", "CrestShared/Application/Conditioned.swift", 1),
                ("engine-condition", "CrestShared/Application/Conditioned.swift", 3),
            ],
        )

    def test_xcode_27_state_and_builder_hazards_are_rejected(self) -> None:
        self.write_source(
            "CrestShared/Features/Compatibility.swift",
            """import SwiftUI
struct Compatibility: View {
    let title: String
    @State private var counter = 0

    init(title: String) {
        self.counter = 42
        self.title = title
    }

    var body: some View {
        Text(title)
            .overlay(Color.blue.opacity(0.7))
    }
}

extension Compatibility where Body == TupleView<(Text, Text)> {}
""",
        )

        self.assertEqual(
            self.violation_rules(),
            {
                "xcode27-builder-modifier",
                "xcode27-state-default-init",
                "xcode27-state-initialization-order",
                "xcode27-tuple-view-constraint",
            },
        )

class SwiftFormatGuardTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.fixture_root = Path(self.temporary_directory.name)
        subprocess.run(["git", "init", "-q"], cwd=self.fixture_root, check=True)
        subprocess.run(
            ["git", "config", "user.email", "crest-tests@example.com"],
            cwd=self.fixture_root,
            check=True,
        )
        subprocess.run(
            ["git", "config", "user.name", "Crest Tests"],
            cwd=self.fixture_root,
            check=True,
        )
        (self.fixture_root / ".swift-format").write_text('{"version": 1}\n')
        (self.fixture_root / "Changed.swift").write_text("struct Changed {}\n")
        subprocess.run(
            ["git", "add", "."], cwd=self.fixture_root, check=True
        )
        subprocess.run(
            ["git", "commit", "-qm", "fixture"],
            cwd=self.fixture_root,
            check=True,
        )
        (self.fixture_root / "Changed.swift").write_text("struct Changed{ }\n")
        (self.fixture_root / "Untracked.swift").write_text("struct New{ }\n")
        (self.fixture_root / "notes.txt").write_text("not Swift\n")

        self.argument_log = self.fixture_root / "formatter-arguments.txt"
        self.fake_formatter = self.fixture_root / "swift-format"
        self.fake_formatter.write_text(
            "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$CREST_TEST_ARGUMENT_LOG\"\n"
        )
        self.fake_formatter.chmod(0o755)

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

class CacheHygieneTests(unittest.TestCase):
    CORE_SYMBOLS = "CrestCore.Native.dylib.dSYM"
    MAC_CORE = "CrestCore/artifacts/mac-core"
    CORE_RELEASE = "CrestCore/src/CrestCore.Native/bin/Release/net10.0"

    def setUp(self) -> None:
        temporary_directory = tempfile.TemporaryDirectory()
        self.addCleanup(temporary_directory.cleanup)
        # The check resolves its root, and macOS links /var to /private/var.
        self.root = Path(temporary_directory.name).resolve() / "Crest [copy] one"
        self.root.mkdir()

    def make_directories(self, *paths: str) -> None:
        for path in paths:
            (self.root / path).mkdir(parents=True)

    def rejected(self, root: str | None = None, cwd: Path | None = None) -> set[str]:
        """The paths, relative to the root, that the check reports."""
        result = subprocess.run(
            [sys.executable, str(REPOSITORY_CHECK), "cache-hygiene", root or str(self.root)],
            cwd=cwd, capture_output=True, text=True,
        )
        reported = {
            str(Path(line.strip()).relative_to(self.root))
            for line in result.stderr.splitlines()[1:]
        }
        self.assertEqual(result.returncode, 1 if reported else 0, result.stderr)
        return reported

    def test_core_debug_symbols_pass_where_the_core_builds(self) -> None:
        self.make_directories(
            *(f"{self.MAC_CORE}/publish-{runtime}/{self.CORE_SYMBOLS}"
              for runtime in ("osx-arm64", "osx-x64")),
            *(f"{self.MAC_CORE}/intermediates/bin/CrestCore.Native/release_{runtime}/native/{self.CORE_SYMBOLS}"
              for runtime in ("osx-arm64", "osx-x64")),
            *(f"{self.CORE_RELEASE}/{runtime}/native/{self.CORE_SYMBOLS}"
              for runtime in ("osx-arm64", "osx-x64", "ios-arm64", "iossimulator-arm64")),
        )

        self.assertEqual(self.rejected(), set())

    def test_stray_products_are_rejected(self) -> None:
        stray = {
            "DerivedData",
            "build",
            ".build",
            ".swiftpm",
            "Results.xcresult",
            "CrestMac/Tests.xctestproducts",
            "out put/Crest.xcarchive",
            "Crest.ipa",
            "Crest.app.dSYM",
            "Debug-Symbols.dSYM.zip",
            # The core's symbols anywhere but its own build folders.
            self.CORE_SYMBOLS,
            f"CrestCore/{self.CORE_SYMBOLS}",
            f"{self.MAC_CORE}/{self.CORE_SYMBOLS}",
            f"{self.MAC_CORE}/publish-osx-arm64/extra/{self.CORE_SYMBOLS}",
            f"{self.CORE_RELEASE}/osx-arm64/extra/native/{self.CORE_SYMBOLS}",
            f"Copy/{self.MAC_CORE}/publish-osx-arm64/{self.CORE_SYMBOLS}",
            # Other products inside the core's build folders.
            f"{self.MAC_CORE}/publish-osx-arm64/Crest.app.dSYM",
            f"{self.MAC_CORE}/publish-osx-arm64/{self.CORE_SYMBOLS}.zip",
            f"{self.CORE_RELEASE}/osx-arm64/native/Crest.xcarchive",
        }
        self.make_directories(*stray)

        self.assertEqual(self.rejected(), stray)
        self.assertEqual(self.rejected(".", cwd=self.root), stray)
        self.assertEqual(self.rejected(f"{self.root}/"), stray)

    def test_only_linked_worktrees_are_skipped(self) -> None:
        git = ["git", "-c", "user.name=Crest Tests", "-c", "user.email=crest-tests@example.com",
               "-c", "commit.gpgsign=false"]
        subprocess.run([*git, "init", "-q"], cwd=self.root, check=True)
        subprocess.run([*git, "commit", "-q", "--allow-empty", "-m", "fixture"], cwd=self.root, check=True)
        worktree = ".claude/worktrees/other work"
        subprocess.run([*git, "worktree", "add", "-q", "--detach", worktree], cwd=self.root, check=True)
        self.make_directories(
            f"{worktree}/Nested/Crest.xcarchive",
            ".claude/worktrees/leftover/Crest.xcarchive",
            "Marked/Crest.xcarchive",
        )
        (self.root / "Marked/.git").write_text("")

        self.assertEqual(
            self.rejected(),
            {".claude/worktrees/leftover/Crest.xcarchive", "Marked/Crest.xcarchive"},
        )

        # A linked worktree given as the root is checked itself.
        self.assertEqual(
            self.rejected(str(self.root / worktree)),
            {f"{worktree}/Nested/Crest.xcarchive"},
        )

if __name__ == "__main__":
    unittest.main()
