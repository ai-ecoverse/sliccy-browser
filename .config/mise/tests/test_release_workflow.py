#!/usr/bin/env python3
"""Run release preflight against a local Git repository and recorded GitHub data."""

from __future__ import annotations

import hashlib
import json
import os
import pathlib
import plistlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]
TRIGGERS = REPOSITORY_ROOT / ".github/workflows/release.yml"
WORKFLOW = REPOSITORY_ROOT / ".github/workflows/release-publish.yml"
WINDOWS_WORKFLOW = REPOSITORY_ROOT / ".github/workflows/windows-release.yml"
EXPERIMENTAL_WORKFLOW = REPOSITORY_ROOT / ".github/workflows/experimental-release.yml"


def workflow_script(step_name: str, workflow: pathlib.Path = WORKFLOW) -> str:
    step = workflow.read_text().split(f"      - name: {step_name}\n", 1)[1]
    match = re.search(r"(?m)^        run: \|\n((?: {10}.*\n|\n)+)", step)
    if match is None:
        raise AssertionError(f"No shell script in {step_name}")
    return textwrap.dedent(match.group(1))


class ReleasePreflightTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = pathlib.Path(temporary.name)
        self.repository = self.root / "repository"
        self.repository.mkdir()
        self.git("init", "--initial-branch=main")
        self.git("config", "user.name", "Crest Tests")
        self.git("config", "user.email", "crest-tests@example.invalid")
        self.git("remote", "add", "origin", str(self.repository))
        (self.repository / "Config").mkdir()
        (self.repository / "Config/Version.xcconfig").write_text("MARKETING_VERSION = 0.5.25\n")
        notes = self.repository / "Documentation/ReleaseNotes/0.5/0.5.25.json"
        notes.parent.mkdir(parents=True)
        notes.write_text(
            '{"entries": [{"id": "release-history", "category": "fixed", "message": "Keep release history"}]}\n'
        )
        (self.repository / ".config/mise").mkdir(parents=True)
        for folder in ("lib", "tasks"):
            (self.repository / ".config/mise" / folder).symlink_to(REPOSITORY_ROOT / ".config/mise" / folder)
        self.git("add", "Config", "Documentation")
        self.git("commit", "-m", "Previous build")
        self.previous_commit = self.git("rev-parse", "HEAD")
        self.git("tag", "v0.5.24")
        (self.repository / "change.txt").write_text("New change\n")
        self.git("add", "change.txt")
        self.git("commit", "-m", "Current build")
        self.current_commit = self.git("rev-parse", "HEAD")
        self.git("checkout", "-b", "updates")
        (self.repository / "release-note-publication.json").write_text(
            '{"schemaVersion": 1, "channels": {"stable": "release-history", '
            '"development": "release-history", "nightly": "release-history"}}\n'
        )
        self.git("add", "release-note-publication.json")
        self.git("commit", "-m", "Publication cursors")
        self.git("checkout", "main")

        bin_directory = self.root / "bin"
        bin_directory.mkdir()
        self.github_log = self.root / "github.log"
        github = bin_directory / "gh"
        github.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "arguments = sys.argv[1:]\n"
            "with open(os.environ['TEST_GITHUB_LOG'], 'a') as log:\n"
            "    log.write(json.dumps(arguments) + '\\n')\n"
            "responses = json.loads(os.environ.get('TEST_GITHUB_RESPONSES', '{}'))\n"
            "if arguments[0] == 'api' and arguments[-1] in responses:\n"
            "    response = responses[arguments[-1]]\n"
            "    if isinstance(response, dict) and 'calls' in response:\n"
            "        with open(os.environ['TEST_GITHUB_LOG']) as log:\n"
            "            calls = sum(json.loads(line) == arguments for line in log)\n"
            "        response = response['calls'][min(calls, len(response['calls'])) - 1]\n"
            "    if response is None:\n"
            "        sys.exit('GitHub is unreachable')\n"
            "    print(json.dumps(response))\n"
            "    sys.exit(0)\n"
            "if arguments[0] == 'api' and 'releases?per_page=100' in arguments[-1]:\n"
            "    prereleases = [{'tag_name': 'nightly-old', 'draft': False, 'prerelease': True}] * 100\n"
            "    stable = [{'tag_name': 'v0.5.24', 'draft': False, 'prerelease': False}]\n"
            "    print(json.dumps([prereleases, stable] if '--slurp' in arguments else prereleases))\n"
            "    sys.exit(0)\n"
            "sys.exit('Unexpected GitHub request: ' + repr(arguments))\n"
        )
        github.chmod(0o755)
        # Retries wait for nothing here.
        (bin_directory / "sleep").write_text("#!/bin/sh\n")
        (bin_directory / "sleep").chmod(0o755)
        self.environment = os.environ | {
            "PATH": f"{bin_directory}{os.pathsep}{os.environ['PATH']}",
            "GH_TOKEN": "",
            "GITHUB_TOKEN": "",
            "GITHUB_EVENT_NAME": "schedule",
            "GITHUB_REF_TYPE": "branch",
            "GITHUB_REF_NAME": "main",
            "GITHUB_REPOSITORY": "crest-browser/Crest",
            "GITHUB_SHA": self.current_commit,
            "GITHUB_RUN_NUMBER": "61",
            "GITHUB_RUN_ATTEMPT": "1",
            "GITHUB_OUTPUT": str(self.root / "output"),
            "GITHUB_STEP_SUMMARY": str(self.root / "summary"),
            "RUNNER_TEMP": str(self.root),
            "REQUESTED_CHANNEL": "",
            "TEST_GITHUB_LOG": str(self.github_log),
        }

    def git(self, *arguments: str) -> str:
        return subprocess.run(
            ["git", "-C", str(self.repository), *arguments],
            check=True, capture_output=True, text=True,
        ).stdout.strip()

    def publish_appcast(
        self, channel: str, commit: str, tag: str, build: int = 1060, version: str | None = None,
        platform: str = "mac",
    ) -> None:
        self.git("checkout", "updates")
        filename = "appcast-development.xml" if channel == "development" else "appcast.xml"
        if channel == "experimental":
            filename = "appcast-experimental.xml"
        if platform == "windows":
            filename = "appcast-development-windows.xml"
        short_version = f"<sparkle:shortVersionString>{version}</sparkle:shortVersionString>" if version else ""
        # Stable items carry no channel, and their installers name no commit.
        item_channel = "" if channel == "stable" else f"<sparkle:channel>{channel}</sparkle:channel>"
        installer = (
            f"Installer-Crest-{version}.dmg" if channel == "stable"
            else f"Installer-Crest-{version or '0.5.25'}-{channel}-2026-09-03-{commit[:7]}"
                 + ("-windows-x64.exe" if platform == "windows" else ".dmg")
        )
        (self.repository / filename).write_text(
            '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
            f"<channel><item>{item_channel}"
            f"<sparkle:version>{build}</sparkle:version>{short_version}"
            f'<enclosure url="https://github.com/crest-browser/Crest/releases/download/{tag}/'
            f'{installer}" />'
            "</item></channel></rss>"
        )
        self.git("add", filename)
        self.git("commit", "-m", "Publish appcast")
        self.git("checkout", "main")

    def preflight(self, **environment: str) -> tuple[subprocess.CompletedProcess[str], dict[str, str]]:
        return self.run_script(workflow_script("Resolve release identity and previous publication"), **environment)

    def commit_paths(self, *paths: str) -> str:
        for filename in paths:
            path = self.repository / filename
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("Changed product source\n")
        self.git("add", *paths)
        self.git("commit", "-m", "Merge changes")
        return self.git("rev-parse", "HEAD")

    def run_script(
        self, script: str, *, shell: str = "bash", **environment: str,
    ) -> tuple[subprocess.CompletedProcess[str], dict[str, str]]:
        output_path = self.root / "output"
        output_path.unlink(missing_ok=True)
        self.github_log.unlink(missing_ok=True)
        variables = self.environment | environment
        # A machine's /etc/zshenv may put its own tools before this test's stand-ins.
        script = f"export PATH={shlex.quote(variables['PATH'])}\n{script}"
        result = subprocess.run(
            [shell, "-c", script],
            cwd=self.repository, env=variables,
            capture_output=True, text=True, timeout=20,
        )
        outputs = dict(line.split("=", 1) for line in output_path.read_text().splitlines()) if output_path.exists() else {}
        return result, outputs

    def test_stable_dispatch_and_mismatched_tags_are_rejected(self) -> None:
        scenarios = (
            {"GITHUB_EVENT_NAME": "workflow_dispatch", "REQUESTED_CHANNEL": "stable", "GITHUB_REF_TYPE": "tag", "GITHUB_REF_NAME": "v0.5.25"},
            {"GITHUB_EVENT_NAME": "push", "GITHUB_REF_TYPE": "tag", "GITHUB_REF_NAME": "v0.5.24"},
        )
        for environment in scenarios:
            with self.subTest(environment=environment):
                result, outputs = self.preflight(**environment)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(outputs, {})

    def test_the_release_never_runs_for_a_pull_request_event(self) -> None:
        # The release holds the signing secrets, so it runs only for pushes to
        # main and its tags, the schedule, and dispatch, and checks out only
        # the commit its event names. Only a run that publishes joins the
        # queue, so a push that publishes nothing cannot replace one waiting.
        triggers = TRIGGERS.read_text()
        events = re.search(r"(?ms)^on:\n(.*?)^\S", triggers).group(1)
        self.assertEqual(set(re.findall(r"(?m)^  ([a-z_]+):", events)), {"push", "schedule", "workflow_dispatch"})
        push = events.split("  push:\n", 1)[1].split("\n  schedule:", 1)[0]
        self.assertIn("    branches: [main]", push)
        self.assertIn('      - "v*.*.*"', push)
        publish = WORKFLOW.read_text()
        self.assertEqual(re.search(r"(?ms)^on:\n(.*?)^\S", publish).group(1).splitlines()[0], "  workflow_call:")
        for workflow in (triggers, publish):
            self.assertNotIn("allow-unsafe-pr-checkout", workflow)
            self.assertNotRegex(workflow, r"(?m)^concurrency:")
        queued = triggers.split("\n  publish:\n", 1)[1]
        self.assertIn("needs.merge.outputs.pull_request != ''", queued.split("    concurrency:\n", 1)[0])
        self.assertIn("      group: crest-macos-release\n", queued)

    def test_a_push_to_main_publishes_only_a_pull_requests_merge_commit(self) -> None:
        def merged(number: int, merge_commit: str, base: str = "main",
                   merged_at: str = "2026-11-27T22:48:12Z") -> dict[str, object]:
            return {"number": number, "merged_at": merged_at, "base": {"ref": base}, "merge_commit_sha": merge_commit}

        listed = f"repos/crest-browser/Crest/commits/{self.current_commit}/pulls"
        named = "repos/crest-browser/Crest/pulls/1415"
        recent = "repos/crest-browser/Crest/pulls?state=closed&base=main&sort=updated&direction=desc&per_page=100"
        merge = merged(1415, self.current_commit)

        def find(message: str, responses: dict[str, object]) -> tuple[subprocess.CompletedProcess[str], str | None]:
            result, outputs = self.run_script(
                workflow_script("Find the pull request this push merged", TRIGGERS),
                GITHUB_EVENT_NAME="push", HEAD_COMMIT_MESSAGE=message,
                TEST_GITHUB_RESPONSES=json.dumps({recent: [merge, merged(1414, self.previous_commit,
                                                                       merged_at="2026-11-27T22:33:45Z")]}
                                                 | responses),
            )
            return result, outputs.get("pull_request")

        def assert_found(message: str, responses: dict[str, object], expected: str) -> None:
            result, pull_request = find(message, responses)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(pull_request, expected)

        assert_found("Current build", {listed: [merge]}, "1415")
        self.assertIn("the merge commit of #1415", (self.root / "summary").read_text())

        # A direct push, a pull request merged with another commit or into
        # another branch, and one still open publish nothing, without failing.
        for pull_requests in (
            [],
            [merged(1404, self.previous_commit)],
            [merged(1415, self.current_commit, base="release")],
            [merge | {"merged_at": None}],
        ):
            with self.subTest(pull_requests=pull_requests):
                assert_found("Current build", {listed: pull_requests}, "")

        # When GitHub's list lags behind the push, the subject GitHub gives a
        # squash or a merge names the pull request, which must still be merged
        # as this commit. A subject that names none waits for the list.
        for message in ("Walk background tabs (#1415)\n\nKeep the tab beside it (#99)",
                        "Merge pull request #1415 from crest-browser/close-tab\n\nWalk background tabs"):
            with self.subTest(message=message):
                assert_found(message, {listed: [], named: merge}, "1415")
                assert_found(message, {listed: [], named: merged(1415, self.previous_commit)}, "")
                assert_found(message, {listed: None, named: merge}, "1415")
        assert_found("Walk background tabs", {listed: {"calls": [[], [], [merge]]}}, "1415")
        self.assertEqual(self.github_log.read_text().count("/pulls\""), 3)

        # A pull request merged into main after this one has a run that
        # publishes both, so this run stands aside.
        newer = merged(1416, "0" * 40, merged_at="2026-11-27T22:49:02Z")
        assert_found("Current build", {listed: [merge], recent: [newer, merge]}, "")
        self.assertIn("#1416 merged into main after #1415", (self.root / "summary").read_text())

        # When GitHub answers nothing at all, the run fails instead of passing
        # for a direct push.
        result, pull_request = find("Walk background tabs (#1415)", {listed: None, named: None})
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("could not say which pull request", result.stderr)
        self.assertIsNone(pull_request)

        # The publication it starts is Development, from the pushed commit.
        result, outputs = self.preflight(GITHUB_EVENT_NAME="push")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            (outputs["channel"], outputs["should_publish"], outputs["source_sha"], outputs["marketing_version"]),
            ("development", "true", self.current_commit, "0.5.26"),
        )

    def test_stable_tag_must_name_the_version_git_gives_its_commit_on_main(self) -> None:
        stable = {"GITHUB_EVENT_NAME": "push", "GITHUB_REF_TYPE": "tag"}
        # The file holds the anchor, 0.5.25; the commit after it is 0.5.26.
        anchor, outputs = self.preflight(**stable, GITHUB_REF_NAME="v0.5.25")
        self.assertNotEqual(anchor.returncode, 0)
        self.assertIn("its tag is v0.5.26", anchor.stderr)
        self.assertEqual(outputs, {})

        result, outputs = self.preflight(**stable, GITHUB_REF_NAME="v0.5.26")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            (outputs["channel"], outputs["marketing_version"], outputs["release_tag"], outputs["previous_commit"]),
            ("stable", "0.5.26", "v0.5.26", self.previous_commit),
        )

        self.git("switch", "-c", "release-candidate")
        (self.repository / "change.txt").write_text("Branch change\n")
        self.git("commit", "-am", "Branch build")
        branch, outputs = self.preflight(**stable, GITHUB_REF_NAME="v0.5.26")
        self.git("switch", "main")
        self.assertNotEqual(branch.returncode, 0)
        self.assertIn("not on main's first-parent history", branch.stderr)
        self.assertEqual(outputs, {})

    def test_a_channel_only_publishes_a_version_newer_than_it_offers(self) -> None:
        # This commit is 0.5.26. Crest refuses an update that isn't newer, so a
        # channel already at or past it from another commit stops the run.
        for published in ("0.5.27", "0.5.26"):
            with self.subTest(published=published):
                self.publish_appcast("nightly", self.previous_commit, "nightly-build", version=published)
                result, outputs = self.preflight()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(f"Crest 0.5.26 is not newer than {published}", result.stderr)
                self.assertEqual(outputs, {})

        # The commit the channel already publishes keeps its version.
        self.publish_appcast("nightly", self.current_commit, "nightly-current", version="0.5.26")
        unchanged, outputs = self.preflight()
        self.assertEqual(unchanged.returncode, 0, unchanged.stderr)
        self.assertEqual(outputs["should_publish"], "false")

        # A Stable installer names no commit, but its tag names its version,
        # which belongs to one commit, so the same Stable release keeps it too.
        self.git("tag", "v0.5.26")
        self.publish_appcast("stable", self.current_commit, "v0.5.26", version="0.5.26")
        stable, outputs = self.preflight(GITHUB_EVENT_NAME="push", GITHUB_REF_TYPE="tag", GITHUB_REF_NAME="v0.5.26")
        self.assertEqual(stable.returncode, 0, stable.stderr)
        self.assertEqual(outputs["release_tag"], "v0.5.26")

    def test_interrupted_publications_cannot_reuse_another_runs_sparkle_build(self) -> None:
        self.publish_appcast("nightly", self.previous_commit, "nightly-build", build=1070)
        tags = set()
        for run, build in (("61", "1071"), ("62", "1072")):
            result, outputs = self.preflight(GITHUB_RUN_NUMBER=run)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(outputs["build_number"], build)
            tags.add(outputs["release_tag"])
        self.assertEqual(len(tags), 2)

    def test_rolling_releases_follow_their_own_feeds_after_skipped_and_cancelled_runs(self):
        self.publish_appcast("development", self.current_commit, "mac-current", build=1070, version="0.5.26")
        self.publish_appcast("development", self.current_commit, "windows-current",
                             build=1072, version="0.5.26", platform="windows")

        def publish(expected):
            result, outputs = self.preflight(GITHUB_EVENT_NAME="push", WINDOWS_ENABLED="true")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((outputs["mac"], outputs["windows"]), expected)
            return outputs

        windows = self.commit_paths("CrestEngines/Chromium/Layers/Desktop/Patches/series")
        outputs = publish(("false", "true"))
        self.assertEqual(outputs["build_number"], "1073")
        self.assertEqual(outputs["windows_previous_commit"], self.current_commit)

        # Cancel before the Windows feed push. A later Mac change still carries
        # the queued Windows changes, even after the Mac job finishes.
        mac = self.commit_paths("CrestMac/Browser.swift")
        publish(("true", "true"))
        self.publish_appcast("development", mac, "mac-new", build=1073, version="0.5.28")
        outputs = publish(("false", "true"))
        self.assertEqual(outputs["windows_previous_commit"], self.current_commit)
        self.publish_appcast("development", mac, "windows-development-new", build=1074,
                             version="0.5.28", platform="windows")
        publish(("false", "false"))

        # A delayed older run cannot replace either platform with its ancestor.
        self.git("checkout", windows)
        publish(("false", "false"))
        self.git("checkout", "main")
        self.commit_paths("CrestMac/Other.swift")
        publish(("true", "false"))

    def test_manual_promotion_and_windows_opt_in(self):
        self.publish_appcast("development", self.current_commit, "mac-current", version="0.5.26")
        self.publish_appcast("development", self.current_commit, "windows-current",
                             version="0.5.26", platform="windows")
        for enabled, windows in (("true", "true"), ("false", "false")):
            result, outputs = self.preflight(GITHUB_EVENT_NAME="workflow_dispatch",
                                             REQUESTED_CHANNEL="development", WINDOWS_ENABLED=enabled)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((outputs["mac"], outputs["windows"]), ("true", windows))

    def test_every_channel_sends_ios_to_testflight_only_after_it_changed(self):
        self.publish_appcast("nightly", self.current_commit, "nightly-current", build=1070, version="0.5.26")

        def record(commit: str, build: str = "1070") -> None:
            self.git("checkout", "updates")
            (self.repository / "testflight.json").write_text(
                json.dumps({"schemaVersion": 1, "commit": commit, "version": "0.5.26", "build": int(build)}) + "\n"
            )
            self.git("add", "testflight.json")
            self.git("commit", "-m", "Record TestFlight build")
            self.git("checkout", "main")

        def publish(expected, **environment) -> dict[str, str]:
            result, outputs = self.preflight(**({"IOS_ENABLED": "true"} | environment))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((outputs["mac"], outputs["ios"], outputs["should_publish"]), expected)
            return outputs

        # Nothing on TestFlight yet; then the recorded commit needs no new build.
        publish(("false", "true", "true"))
        publish(("false", "false", "false"), IOS_ENABLED="")
        record(self.current_commit)
        publish(("false", "false", "false"))
        self.commit_paths("CrestMac/Browser.swift")
        publish(("true", "false", "true"))
        self.commit_paths("CrestMobile/App/Browser.swift")
        publish(("true", "true", "true"))
        # A merge sends it to TestFlight too, as it publishes Development.
        publish(("true", "true", "true"), GITHUB_EVENT_NAME="push")

        # A merge that changes only the iOS app publishes nothing for the Mac
        # or Windows, but still reserves its build number like every release.
        head = self.git("rev-parse", "HEAD")
        self.publish_appcast("development", head, "development-current", build=1075, version="0.5.27")
        self.publish_appcast("development", head, "windows-development-current", build=1075,
                             version="0.5.27", platform="windows")
        mobile = self.commit_paths("CrestMobile/App/Settings.swift")
        development = publish(("false", "true", "true"), GITHUB_EVENT_NAME="push", WINDOWS_ENABLED="true")
        self.assertEqual(development["windows"], "false")
        self.assertGreater(int(development["build_number"]), 1075)
        self.assertRegex(development["release_tag"], rf"^development-.+-{development['build_number']}-r61\.1$")
        record(mobile, development["build_number"])

        # Nightly then skips the build TestFlight has, and a later change gets
        # a build number above the Development upload's.
        publish(("true", "false", "true"))
        self.commit_paths("CrestMobile/App/Tabs.swift")
        nightly = publish(("true", "true", "true"), GITHUB_RUN_NUMBER="62")
        self.assertGreater(int(nightly["build_number"]), int(development["build_number"]))
        # A delayed run of an older commit can't replace the newer upload.
        self.git("checkout", "--detach", head)
        publish(("false", "false", "false"), GITHUB_EVENT_NAME="push")
        self.git("checkout", "main")

    def test_nightly_cannot_displace_waiting_windows_development(self):
        def concurrency(workflow: pathlib.Path) -> dict[str, str]:
            block = re.search(r"(?m)^( *)concurrency:\n((?:\1  [^\n]+\n)+)", workflow.read_text())
            return dict(line.strip().split(": ", 1) for line in block.group(2).splitlines())

        production = concurrency(TRIGGERS)
        experimental = concurrency(EXPERIMENTAL_WORKFLOW)
        self.assertEqual(production["group"], experimental["group"])
        self.publish_appcast("development", self.current_commit, "mac-current", build=1070, version="0.5.26")
        self.publish_appcast("development", self.current_commit, "windows-current", build=1071,
                             version="0.5.26", platform="windows")
        self.publish_appcast("nightly", self.current_commit, "nightly-current", build=1072, version="0.5.26")
        windows_commit = self.commit_paths("CrestDesktop/ui/app/src/Session.ts")

        # An Experimental release is already running. Model GitHub's pending
        # queue as the merge and schedule arrive, with no later merges.
        waiting = []
        for event in ("push", "schedule"):
            self.assertNotEqual(production.get("cancel-in-progress"), "true")
            if production.get("queue", "single") == "single":
                waiting.clear()
            waiting.append(event)
        self.assertEqual(waiting, ["push", "schedule"])
        self.assertEqual(experimental.get("queue"), "max")

        # Its completed publication raises the next build's floor.
        self.publish_appcast("experimental", self.current_commit, "experimental-completed", build=1080)
        for event, expected in zip(waiting, (("false", "true"), ("false", "false")), strict=True):
            result, outputs = self.preflight(GITHUB_EVENT_NAME=event, WINDOWS_ENABLED="true")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((outputs["mac"], outputs["windows"]), expected)
            if event == "push":
                self.assertEqual(outputs["source_sha"], windows_commit)
                self.assertEqual(outputs["build_number"], "1081")
                self.publish_appcast("development", windows_commit, outputs["release_tag"],
                                     build=1081, version="0.5.27", platform="windows")

    def test_a_retried_job_cannot_advance_a_feed_that_already_shipped_its_build(self):
        for platform in ("mac", "windows"):
            self.publish_appcast("development", self.current_commit, "published",
                                 build=1070, version="0.5.26", platform=platform)
            for build, expected in ((1069, "false"), (1070, "false"), (1071, "true")):
                result = subprocess.check_output(
                    [sys.executable, ".config/mise/tasks/release/resolve-published.py", "--updates-ref", "updates",
                     "--channel", "development", "--platform", platform, "--require-newer", "0.5.26",
                     "--source-sha", self.current_commit, "--build-number", str(build)],
                    cwd=self.repository, text=True,
                )
                self.assertEqual(result.strip(), expected)

    def test_experimental_failed_job_skips_a_newer_webkit_feed_and_repairs_a_matching_peer(self):
        # The workflow archives its policy from its own commit, so commit it.
        mise = self.repository / ".config/mise"
        for folder in ("lib", "tasks"):
            (mise / folder).unlink()
        for name in ("lib/crest_version.py", "lib/release_appcasts.py", "lib/release_attestation.py",
                     "tasks/release/appcasts.py", "tasks/release/recover-macos-installer.py"):
            (mise / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY_ROOT / ".config/mise" / name, mise / name)
        export_options = "Config/DeveloperIDExportOptions.plist"
        shutil.copyfile(REPOSITORY_ROOT / export_options, self.repository / export_options)
        self.git("add", ".config", export_options)
        self.git("commit", "-m", "Release workflow policy")
        workflow_sha = self.git("rev-parse", "HEAD")
        tag = "experimental-0.5.26-preview-2026-09-03-1081-r81.1"
        asset_base = f"Crest-0.5.26-experimental-2026-09-03-{self.current_commit[:7]}"
        self.publish_appcast("experimental", self.current_commit, tag, build=1081, version="0.5.26")
        gate = workflow_script("Check both Experimental feeds before signing", EXPERIMENTAL_WORKFLOW)
        environment = dict(GITHUB_WORKFLOW_SHA=workflow_sha, SOURCE_SHA=self.current_commit,
                           RELEASE_BUILD_NUMBER="1081", RELEASE_MARKETING_VERSION="0.5.26",
                           RELEASE_TAG=tag, RELEASE_ASSET_BASE=asset_base)
        result, outputs = self.run_script(gate, **environment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(outputs, {"publish": "true", "repair": "true"})

        self.git("checkout", "updates")
        primary = self.repository / "appcast-experimental.xml"
        webkit = self.repository / "appcast-experimental-webkit.xml"
        webkit.write_text(primary.read_text().replace("1081", "1082"))
        self.git("add", webkit.name)
        self.git("commit", "-m", "Publish a newer Experimental build for WebKit")
        self.git("checkout", "main")
        result, outputs = self.run_script(gate, **environment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(outputs, {})

    def test_stable_retry_uses_the_public_installers_build_after_another_channel_advances(self):
        stable = {"GITHUB_EVENT_NAME": "push", "GITHUB_REF_TYPE": "tag", "GITHUB_REF_NAME": "v0.5.26"}
        self.git("tag", "-a", "v0.5.26", "-m", "Stable")
        self.publish_appcast("development", self.previous_commit, "development-old", build=1080)
        result, original = self.preflight(**stable)
        self.assertEqual(result.returncode, 0, result.stderr)
        stable_releases = [[{"tag_name": tag, "draft": False, "prerelease": False}
                            for tag in ("v0.5.26", "v0.5.24")]]
        stable_releases[0][0]["assets"] = [{"name": "Installer-Crest-0.5.26.dmg"}]
        releases_response = json.dumps({"repos/crest-browser/Crest/releases?per_page=100": stable_releases})
        nightly_note = self.repository / "Documentation/ReleaseNotes/0.5/0.5.27.json"
        nightly_note.write_text(json.dumps({"entries": [
            {"id": "nightly-change", "category": "fixed", "message": "Restore closed pages"},
        ]}))
        self.git("add", str(nightly_note.relative_to(self.repository)))
        self.git("commit", "-m", "Add a release note after the Stable tag")
        nightly_commit = self.git("rev-parse", "HEAD")
        result, nightly = self.preflight(GITHUB_RUN_NUMBER="62", TEST_GITHUB_RESPONSES=releases_response)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(nightly["build_number"], "1082")
        self.publish_appcast("nightly", nightly_commit, nightly["release_tag"], build=1082, version="0.5.27")
        self.git("checkout", "updates")
        cursor_path = self.repository / "release-note-publication.json"
        cursors = json.loads(cursor_path.read_text())
        cursors["channels"]["nightly"] = "nightly-change"
        cursor_path.write_text(json.dumps(cursors))
        self.git("commit", "-am", "Advance the Nightly release notes")
        self.git("checkout", "--detach", "v0.5.26")
        result, retry = self.preflight(
            **stable, TEST_GITHUB_RESPONSES=releases_response,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((original["build_number"], retry["build_number"]), ("1081", "1081"))
        self.assertEqual(retry["previous_commit"], self.previous_commit)
        self.assertEqual(retry["release_note_marker"], "release-history")

        asset_base = retry["asset_base"]
        public = self.root / "public"
        public.mkdir()
        installer = public / f"Installer-{asset_base}.dmg"
        installer.write_bytes(b"immutable public installer")
        (public / f"Checksum-{asset_base}.dmg.sha256").write_text(
            f"{hashlib.sha256(installer.read_bytes()).hexdigest()}  {installer.name}\n"
        )
        # The fake hdiutil exposes a bundled plist, as a read-only mount would.
        plist = self.root / "Info.plist"
        info = {"CFBundleIdentifier": "com.pauldavis.crest", "CFBundleShortVersionString": "0.5.26",
                "CrestDefaultUpdateChannel": "stable", "CFBundleVersion": original["build_number"]}
        plist.write_bytes(plistlib.dumps(info))
        stubs = {
            "gh": """#!/usr/bin/env python3
                import hashlib, json, os, pathlib, shutil, sys
                args = sys.argv[1:]
                if args[:2] == ["release", "view"]:
                    if os.environ.get("TEST_RELEASE_MISSING"):
                        sys.exit("release not found")
                    print(json.dumps({"tagName": args[2], "isDraft": False, "isPrerelease": False}))
                elif args[:2] == ["release", "download"]:
                    destination = pathlib.Path(args[args.index("--dir") + 1])
                    if args[2] == "2.9.6":
                        (destination / "Sparkle-2.9.6.tar.xz").touch()
                    else:
                        for pattern in (args[i + 1] for i, arg in enumerate(args) if arg == "--pattern"):
                            shutil.copyfile(pathlib.Path(os.environ["TEST_PUBLIC"]) / pattern, destination / pattern)
                elif args[:2] == ["attestation", "verify"]:
                    assert args[args.index("--repo")+1] == "crest-browser/Crest"
                    assert args[args.index("--signer-workflow")+1] == "crest-browser/Crest/.github/workflows/release-publish.yml"
                    assert args[args.index("--source-digest")+1] == os.environ["SOURCE_SHA"]
                    assert args[args.index("--source-ref")+1] == "refs/tags/v0.5.26"
                    if hashlib.sha256(pathlib.Path(args[2]).read_bytes()).hexdigest() != os.environ["TEST_ATTESTED_DIGEST"]:
                        sys.exit("No matching build attestation")
                else:
                    sys.exit("Unexpected attempt to modify a release")
                """,
            "hdiutil": """#!/bin/bash
                set -eu
                if [[ "$1" == attach ]]; then
                    [[ "$3" == -readonly && "$5" == -mountpoint ]]
                    mkdir -p "$6/Crest.app/Contents"
                    cp "$TEST_PLIST" "$6/Crest.app/Contents/Info.plist"
                fi
                """,
            "codesign": """#!/bin/bash
                set -eu
                [[ "$1" == --verify ]]
                if [[ "$2" == --deep ]]; then exit 0; fi
                [[ "$*" == *'anchor apple generic'* && "$*" == *'1.2.840.113635.100.6.1.13'* ]]
                [[ "$*" == *'certificate leaf[subject.OU] = "3U2R97HLXF"'* ]]
                if [[ "${!#}" == *.app ]]; then
                  [[ "$*" == *'identifier "com.pauldavis.crest"'* ]]
                fi
                [[ -z "${TEST_REFUSE_SIGNATURE:-}" ]]
                """,
            "xcrun": "#!/bin/sh\ntest \"$1 $2\" = 'stapler validate' && test -z \"${TEST_REFUSE_TICKET:-}\"\n",
            "spctl": "#!/bin/sh\ntest \"$1\" = --assess && test -z \"${TEST_REFUSE_ASSESSMENT:-}\"\n",
            "shasum": """#!/bin/bash
                test "$*" = '-a 256 -c -' && cat >/dev/null
                """,
            "tar": """#!/bin/bash
                mkdir -p "$4/bin"
                cp "$TEST_GENERATOR" "$4/bin/generate_appcast"
                """,
            "generate_appcast": """#!/usr/bin/env python3
                import os, pathlib, sys
                args = sys.argv[1:]
                build = args[args.index("--versions") + 1]
                assert build == os.environ["TEST_ORIGINAL_BUILD"]
                source = pathlib.Path(args[-1])
                installer, = source.glob("*.dmg")
                assert installer.read_bytes() == (pathlib.Path(os.environ["TEST_PUBLIC"]) / installer.name).read_bytes()
                prefix = args[args.index("--download-url-prefix") + 1]
                output = pathlib.Path(args[args.index("-o") + 1])
                existing = (output.read_text() if output.exists() else
                            '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
                            '<channel></channel></rss>')
                output.write_text(existing.replace('</channel>',
                    f'<item><sparkle:version>{build}</sparkle:version>'
                    f'<sparkle:shortVersionString>0.5.26</sparkle:shortVersionString>'
                    f'<enclosure url="{prefix}{installer.name}"/></item></channel>'))
                """,
        }
        bins = self.root / "bin"
        for name, script in stubs.items():
            executable = bins / name
            lines = script.splitlines(keepends=True)
            executable.write_text(lines[0] + textwrap.dedent("".join(lines[1:])))
            executable.chmod(0o755)

        # Point the workflow's push at a detached local repository fixture.
        server = self.root / "server"
        remote = server / "crest-browser/Crest.git"
        remote.parent.mkdir(parents=True)
        self.git("clone", "--bare", str(self.repository), str(remote))
        self.git("remote", "set-url", "origin", str(remote))
        self.git("config", f"http.{server}/.extraheader", "fixture authorization")
        environment = dict(
            RELEASE_ASSET_BASE=asset_base, RELEASE_BUILD_NUMBER=retry["build_number"],
            RELEASE_CHANNEL="stable", RELEASE_MARKETING_VERSION="0.5.26", RELEASE_TAG=retry["release_tag"],
            SOURCE_SHA=self.current_commit, TEST_PUBLIC=str(public), TEST_PLIST=str(plist),
            TEST_ATTESTED_DIGEST=hashlib.sha256(installer.read_bytes()).hexdigest(),
        )
        recover = workflow_script("Resolve the Mac installer and check its feed")
        result, outputs = self.run_script(recover, **environment, TEST_RELEASE_MISSING="true")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(outputs, {"build_number": "1081", "publish": "true"})
        for refusal in ({"TEST_ATTESTED_DIGEST": "0" * 64}, {"TEST_REFUSE_SIGNATURE": "1"},
                        {"TEST_REFUSE_TICKET": "1"}, {"TEST_REFUSE_ASSESSMENT": "1"}):
            with self.subTest(refusal=refusal):
                invalid, outputs = self.run_script(recover, **(environment | refusal))
                self.assertNotEqual(invalid.returncode, 0)
                self.assertEqual(outputs, {})
                self.assertFalse((self.root / "crest-release/publish" / installer.name).exists())
        for key, wrong in (("CFBundleVersion", "1081.1"), ("CFBundleShortVersionString", "0.5.27"),
                           ("CFBundleIdentifier", "other.app"), ("CrestDefaultUpdateChannel", "development")):
            with self.subTest(key=key):
                plist.write_bytes(plistlib.dumps(info | {key: wrong}))
                invalid, outputs = self.run_script(recover, **environment)
                self.assertNotEqual(invalid.returncode, 0)
                self.assertIn(key, invalid.stderr)
                self.assertEqual(outputs, {})
        plist.write_bytes(plistlib.dumps(info))
        result, outputs = self.run_script(recover, **environment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(outputs, {"recovered": "true", "build_number": "1081", "publish": "true"})

        (self.root / "crest-release/release-notes.md").write_text("Stable notes")
        feed_step = WORKFLOW.read_text().split("- name: Publish signed Sparkle appcast", 1)[1].split("run: |", 1)[0]
        build_output, = re.findall(r"RELEASE_BUILD_NUMBER: \$\{\{ steps.installer.outputs.(\w+) \}\}", feed_step)
        result, _ = self.run_script(
            workflow_script("Publish signed Sparkle appcast"), shell="zsh",
            **(environment | {"RELEASE_BUILD_NUMBER": outputs[build_output]}),
            GITHUB_SERVER_URL=str(server), TEST_ORIGINAL_BUILD=original["build_number"],
            TEST_GENERATOR=str(bins / "generate_appcast"),
            SPARKLE_EDDSA_PRIVATE_KEY="fixture",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.git("fetch", "origin", "updates")
        self.assertEqual(json.loads(self.git("show", "FETCH_HEAD:release-note-publication.json")), cursors)
        for feed in ("appcast.xml", "appcast-webkit.xml"):
            appcast = self.git("show", f"FETCH_HEAD:{feed}")
            self.assertIn("<sparkle:version>1081</sparkle:version>", appcast)
            self.assertIn(f"/v0.5.26/{installer.name}", appcast)
            if feed == "appcast.xml":
                self.assertIn(f"/{nightly['release_tag']}/", appcast)
        self.assertEqual(installer.read_bytes(), b"immutable public installer")
        result, outputs = self.run_script(recover, **environment, TEST_RELEASE_MISSING="true")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(outputs, {"publish": "false"})

    def test_windows_prerelease_stages_setup_and_keeps_public_assets_on_retry(self):
        tag = "windows-development-0.5.26-r61.1"
        bins = self.root / "bin"
        (bins / "python").symlink_to(sys.executable)
        cygpath = bins / "cygpath"
        cygpath.write_text('#!/bin/sh\nprintf "%s\\n" "$2"\n')
        cygpath.chmod(0o755)
        (bins / "gh").write_text(textwrap.dedent("""\
            #!/usr/bin/env python3
            import json, os, pathlib, sys
            args = sys.argv[1:]
            logged = pathlib.Path(os.environ["TEST_GITHUB_LOG"])
            before = logged.read_text() if logged.exists() else ""
            logged.write_text(before + json.dumps(args) + "\\n")
            if args[1] == "view":
                if os.environ["STATE"] == "missing" and "create" not in before:
                    sys.exit(1)
                draft = "false" if os.environ["STATE"] == "public" else "true"
                print(draft, "true", os.environ["SOURCE_SHA"], sep="\\t")
            elif args[1] == "download":
                # The public files are preloaded by the fixture.
                pass
            elif args[:2] == ["attestation", "verify"]:
                assert args[args.index("--signer-workflow")+1] == "crest-browser/Crest/.github/workflows/windows-release.yml"
                assert args[args.index("--source-digest")+1] == os.environ["SOURCE_SHA"]
                print("https://github.com/crest-browser/Crest/actions/runs/61/attempts/1")
            elif args[1] not in ("create", "upload"):
                sys.exit("Unexpected GitHub command")
            """))
        self.git("tag", tag)
        out = self.root / "crest-windows/out"
        out.mkdir(parents=True)
        asset_base = "Crest-test"
        installer = out / f"Installer-{asset_base}-windows-x64.exe"
        installer.write_bytes(b"fixture installer")
        checksum = out / f"Checksum-{asset_base}-windows-x64.exe.sha256"
        checksum.write_text(f"{hashlib.sha256(installer.read_bytes()).hexdigest()}  {installer.name}\n")
        stage = workflow_script("Stage Setup and checksum on the Windows prerelease", WINDOWS_WORKFLOW)
        for state, expected in (("missing", ["view", "create", "view", "upload"]),
                                ("draft", ["view", "upload"]), ("public", ["view", "download", "verify"])):
            with self.subTest(state=state):
                result, outputs = self.run_script(
                    stage, STATE=state, SOURCE_SHA=self.current_commit, PREVIOUS_COMMIT=self.previous_commit,
                    RELEASE_TAG=tag, RELEASE_ASSET_BASE=asset_base, RELEASE_VERSION="0.5.26",
                    RELEASE_BUILD_NUMBER="1060", GITHUB_SERVER_URL="https://github.com", GITHUB_RUN_ID="61",
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                commands = [json.loads(line) for line in self.github_log.read_text().splitlines()]
                self.assertEqual([args[1] for args in commands], expected)
                self.assertEqual(outputs["draft"], "false" if state == "public" else "true")
                if state == "missing":
                    self.assertIn(self.current_commit, commands[1])
                    self.assertIn("--prerelease", commands[1])
                    self.assertIn("--latest=false", commands[1])
                    self.assertIn(f"/releases/download/{tag}/{installer.name}", (out / "notes.md").read_text())

        refused, outputs = self.run_script(
            stage, STATE="public", RELEASE_ASSET_BASE=asset_base, RELEASE_TAG=tag,
            SOURCE_SHA=self.current_commit, GITHUB_SERVER_URL="https://github.com", GITHUB_RUN_ID="62",
        )
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("not attested by this release run", refused.stderr)
        self.assertEqual(outputs, {})


if __name__ == "__main__":
    unittest.main()
