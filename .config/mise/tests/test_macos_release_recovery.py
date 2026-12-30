"""Interrupted Mac uploads may resume only on their original private draft."""

import argparse
import hashlib
import importlib.util
import json
import pathlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "tasks/release/recover-macos-installer.py"
spec = importlib.util.spec_from_file_location("macos_installer", SCRIPT)
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class DraftRecoveryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        output = pathlib.Path(temporary.name)
        self.args = argparse.Namespace(repository="example/repo", source_sha="f" * 40, channel="development",
                                       tag="development-test", asset_base="Crest-test", output=output,
                                       title="Crest Development", publish_notes=output / "notes.md")
        self.files = {}
        dmg = "Installer-Crest-test.dmg"
        content = b"fixture installer"
        checksum = f"{hashlib.sha256(content).hexdigest()}  {dmg}\n".encode()
        for name, data in ((dmg, content), ("Checksum-Crest-test.dmg.sha256", checksum),
                           ("Debug-Symbols-Crest-test.dSYM.zip", b"fixture symbols")):
            (output / name).write_bytes(data)
            self.files[name] = {"name": name, "state": "uploaded", "digest": "sha256:" + hashlib.sha256(data).hexdigest()}
        self.release = {"databaseId": 25, "tagName": self.args.tag, "targetCommitish": self.args.source_sha,
                        "isDraft": True, "isPrerelease": True, "assets": []}
        self.uploads = []
        self.corrupt_upload = False

    def gh(self, command, **kwargs):
        action = command[2]
        if action == "view":
            return subprocess.CompletedProcess(command, 0, stdout=json.dumps(self.release))
        self.assertTrue(self.release["isDraft"])
        if action == "upload":
            paths = command[4:command.index("--repo")]
            self.uploads.extend(path.name for path in paths)
            staged = {asset["name"]: asset for asset in self.release["assets"]}
            for path in paths:
                staged[path.name] = self.files[path.name].copy()
                if self.corrupt_upload:
                    staged[path.name]["digest"] = "sha256:wrong"
            self.release["assets"] = list(staged.values())
        elif action == "edit":
            self.assertIn("--draft=false", command)
            self.assertIn("--latest" if self.args.channel == "stable" else "--latest=false", command)
            self.release["isDraft"] = False
        else:
            self.fail(f"Unexpected release operation: {action}")
        return subprocess.CompletedProcess(command, 0)

    def test_interrupted_upload_reconciles_the_signed_asset_set_before_publication(self):
        dmg, checksum, symbols = self.files.values()
        for channel in ("development", "nightly", "experimental", "stable"):
            with self.subTest(channel=channel):
                self.args.channel = channel
                self.release.update(isDraft=True, isPrerelease=channel != "stable",
                                    targetCommitish="main" if channel == "stable" else self.args.source_sha,
                                    assets=[dmg, checksum | {"state": "starter", "digest": None}])
                self.uploads.clear()
                peeled = f"{self.args.source_sha}\trefs/tags/{self.args.tag}^{{}}\n" if channel == "stable" else ""
                with patch.object(installer.subprocess, "run", self.gh), patch.object(
                        installer.subprocess, "check_output", return_value=peeled):
                    self.assertIsNone(installer.recover_installer(self.args))
                    installer.publish_installer(self.args)
                    self.assertFalse(self.release["isDraft"])
                    self.assertCountEqual(self.uploads, [checksum["name"], symbols["name"]])
                    self.assertCountEqual(self.release["assets"], self.files.values())

    def test_wrong_source_unrelated_assets_public_releases_and_bad_uploads_are_refused(self):
        cases = (
            ({"targetCommitish": "another-commit"}, "", False, "targets another commit"),
            ({}, f"{'a' * 40}\trefs/tags/{self.args.tag}", False, "does not name"),
            ({"isPrerelease": False}, "", False, "visibility"),
            ({"assets": [{"name": "other.dmg"}]}, "", False, "Unexpected assets"),
            ({"isDraft": False}, f"{self.args.source_sha}\trefs/tags/{self.args.tag}", False, "already public"),
            ({}, "", True, "complete draft asset set"),
        )
        initial = self.release.copy()
        for changes, ref, corrupt, error in cases:
            with self.subTest(error=error):
                self.release = initial | changes
                self.uploads.clear()
                self.corrupt_upload = corrupt
                with patch.object(installer.subprocess, "run", self.gh), patch.object(
                        installer.subprocess, "check_output", return_value=ref):
                    with self.assertRaisesRegex(ValueError, error):
                        installer.publish_installer(self.args)
                if corrupt:
                    self.assertTrue(self.release["isDraft"])
                else:
                    self.assertEqual(self.uploads, [])

    def test_new_release_requires_a_matching_checksum_and_an_available_tag(self):
        absent = subprocess.CompletedProcess([], 1, stderr="release not found\n")
        with patch.object(installer.subprocess, "run", side_effect=[absent, None]) as github, patch.object(
                installer.subprocess, "check_output", return_value=""):
            installer.publish_installer(self.args)
            create = github.call_args.args[0]
            self.assertEqual(create[:4], ["gh", "release", "create", self.args.tag])
            self.assertEqual(create[create.index("--target") + 1], self.args.source_sha)
            self.assertIn("--prerelease", create)
        (self.args.output / "Installer-Crest-test.dmg").write_bytes(b"changed after signing")
        with patch.object(installer.subprocess, "run") as github:
            with self.assertRaisesRegex(ValueError, "checksum"):
                installer.publish_installer(self.args)
            github.assert_not_called()
