"""Sparkle upgrades remain ordered when users move between release feeds."""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import tempfile
import unittest


BUILD_NUMBER = pathlib.Path(__file__).resolve().parents[1] / "tasks/release/build-number.py"
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "lib"))
from release_appcasts import MAC_FEEDS, Version, plan_publication, read_items, validate_generation  # noqa: E402


def entry(channel: str, build: int, version: str, tag: str, *, url: str | None = None) -> str:
    channel_element = f"<sparkle:channel>{channel}</sparkle:channel>" if channel != "stable" else ""
    url = url or download_url(tag, f"Installer-Crest-{version}.dmg")
    return (f"<item>{channel_element}<sparkle:version>{build}</sparkle:version>"
            f"<sparkle:shortVersionString>{version}</sparkle:shortVersionString>"
            f'<enclosure url="{url}"/></item>')


def download_url(tag: str, installer: str) -> str:
    return f"https://github.com/crest-browser/Crest/releases/download/{tag}/{installer}"


def feed(*entries: str) -> bytes:
    return ('<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
            f'<channel>{"".join(entries)}</channel></rss>').encode()


class ReleaseBuildOrderingTests(unittest.TestCase):
    def test_development_outranks_final_experimental_and_both_products(self) -> None:
        script = BUILD_NUMBER
        with tempfile.TemporaryDirectory() as directory:
            repository = pathlib.Path(directory)
            subprocess.run(["git", "init", "--quiet", directory], check=True)
            for filename, build in (("appcast.xml", 1070), ("appcast-development.xml", 1080),
                                    ("appcast-experimental.xml", 1100), ("appcast-experimental-webkit.xml", 1101)):
                (repository / filename).write_text(
                    '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
                    f'<channel><item><sparkle:version>{build}</sparkle:version></item></channel></rss>')
            subprocess.run(["git", "-C", directory, "add", "."], check=True)
            subprocess.run(["git", "-C", directory, "-c", "user.name=Crest Test",
                            "-c", "user.email=test@example.invalid", "commit", "--quiet", "-m", "Feeds"], check=True)
            result = subprocess.run([sys.executable, str(script), "--git-ref", "HEAD", "--minimum", "1090"],
                                    cwd=directory, check=True, capture_output=True, text=True)
            self.assertEqual(result.stdout.strip(), "1102")
            result = subprocess.run([sys.executable, str(script), "--git-ref", "HEAD", "--minimum", "1200"],
                                    cwd=directory, check=True, capture_output=True, text=True)
            self.assertEqual(result.stdout.strip(), "1200")

    def test_legacy_public_stable_build_is_reserved_before_another_channel_allocates(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            remote = root / "origin.git"
            checkout = root / "checkout"
            subprocess.run(["git", "init", "--quiet", "--bare", str(remote)], check=True)
            subprocess.run(["git", "init", "--quiet", str(checkout)], check=True)

            def git(*args: str) -> None:
                subprocess.run(["git", "-c", "user.name=Crest Test", "-c", "user.email=test@example.invalid",
                                *args], cwd=checkout, check=True, capture_output=True)

            git("remote", "add", "origin", str(remote))
            filepath = checkout / "appcast.xml"
            filepath.write_bytes(feed(entry("stable", 1070, "0.5.25", "v0.5.25")))
            git("add", filepath.name)
            git("commit", "-m", "Previous Stable")
            # A legacy Stable shipped its DMG without writing the feed. The
            # old Stable item was meanwhile removed from the current feed.
            filepath.write_bytes(feed(entry("nightly", 1080, "0.5.27", "nightly-build")))
            git("commit", "-am", "Current Nightly")
            git("push", "origin", "HEAD:updates")
            releases = root / "releases.json"
            releases.write_text(json.dumps([[
                {"tag_name": tag, "draft": False, "prerelease": False,
                 "assets": [{"name": f"Installer-Crest-{tag[1:]}.dmg"}]}
                for tag in ("v0.5.25", "v0.5.26")
            ]]))

            def reserve(tag: str, *args: str, revision: str = "FETCH_HEAD") -> subprocess.CompletedProcess[str]:
                git("fetch", "origin", "updates")
                return subprocess.run([sys.executable, str(BUILD_NUMBER),
                                       "--git-ref", revision, "--minimum", "1", "--reserve-for", tag,
                                       "--releases", str(releases), *args],
                                      cwd=checkout, text=True, capture_output=True)

            nightly = "nightly-0.5.27-2026-09-03-{build}-r80.1"
            blocked = reserve(nightly)
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn("recovering v0.5.26 first", blocked.stderr)
            self.assertEqual(reserve("v0.5.26").stdout.strip(), "0")
            conflict = reserve("v0.5.26", "--adopt", "1080")
            self.assertNotEqual(conflict.returncode, 0)
            self.assertIn("Cannot reserve recovered Sparkle build 1080", conflict.stderr)
            for tag, arguments, build in (("v0.5.26", ("--adopt", "1081"), "1081"),
                                          (nightly, (), "1082"), ("v0.5.26", (), "1081")):
                result = reserve(tag, *arguments)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.strip(), build)

            stale_reservation = reserve("nightly-0.5.28-2026-09-04-{build}-r81.1", revision="FETCH_HEAD^")
            self.assertNotEqual(stale_reservation.returncode, 0)
            self.assertEqual(stale_reservation.stdout, "")
            self.assertIn("non-fast-forward", stale_reservation.stderr)

            git("fetch", "origin", "updates")
            git("checkout", "--detach", "FETCH_HEAD")
            filepath.write_bytes(feed())
            git("commit", "-am", "Roll back feed contents")
            git("push", "origin", "HEAD:updates")
            after_rollback = reserve("nightly-0.5.28-2026-09-04-{build}-r81.1")
            self.assertEqual(after_rollback.returncode, 0, after_rollback.stderr)
            self.assertEqual(after_rollback.stdout.strip(), "1083")


class ReleaseAppcastTests(unittest.TestCase):
    def test_experimental_retries_check_both_feeds_for_freshness(self) -> None:
        primary, webkit = MAC_FEEDS["experimental"]
        tag = "experimental-0.5.26-preview-2026-09-03-1081-r81.1"
        version = Version.parse("0.5.26")
        url = download_url(tag, "Installer-Crest-0.5.26-experimental-2026-09-03-abcd123.dmg")
        exact = entry("experimental", 1081, "0.5.26", tag, url=url)
        newer = entry("experimental", 1082, "0.5.24", "experimental-0.5.24-other-2026-09-03-1082-r82.1")
        rollback = entry("experimental", 1080, "0.5.27", "experimental-0.5.27-preview-2026-09-03-1080-r80.1")
        another_branch = entry("experimental", 1080, "0.5.27", "experimental-0.5.27-other-2026-09-03-1080-r80.1")
        for left, right, expected in (((), (), [primary, webkit]), ((exact,), (), [webkit]),
                                       ((), (exact,), [primary]), ((exact,), (exact,), []),
                                       ((newer,), (), []), ((exact,), (newer,), []),
                                       ((), (rollback,), []), ((another_branch,), (), [primary, webkit])):
            with self.subTest(left=left, right=right):
                feeds = {primary: read_items(feed(*left)), webkit: read_items(feed(*right))}
                self.assertEqual(plan_publication(feeds, "experimental", 1081, url, version, "abcd123"), expected)

    def test_shared_feed_rejects_collision_and_validates_generated_items(self) -> None:
        stable = entry("stable", 1081, "0.5.26", "v0.5.26")
        nightly = entry("nightly", 1082, "0.5.27", "nightly-build")
        url = download_url("v0.5.26", "Installer-Crest-0.5.26.dmg")
        version = Version.parse("0.5.26")
        primary, webkit = MAC_FEEDS["stable"]
        collision = {primary: read_items(feed()), webkit: read_items(feed(nightly.replace("1082", "1081")))}
        with self.assertRaisesRegex(ValueError, "conflicts with an existing item"):
            plan_publication(collision, "stable", 1081, url, version, "abcd123")

        original = read_items(feed(nightly))
        validate_generation(original, read_items(feed(nightly, stable)), "stable", 1081, url, version)
        for wrong in ((nightly, stable.replace("1081", "1080")),
                      (nightly, stable.replace(".dmg", "-other.dmg")),
                      (nightly, stable.replace("<item>", "<item><sparkle:channel>nightly</sparkle:channel>")),
                      (nightly, stable, stable), (stable,), (nightly.replace("0.5.27", "0.5.30"), stable)):
            with self.subTest(wrong=wrong), self.assertRaises(ValueError):
                validate_generation(original, read_items(feed(*wrong)), "stable", 1081, url, version)
