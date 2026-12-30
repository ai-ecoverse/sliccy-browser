#!/usr/bin/env python
#MISE description="CI: run an app's tests from the build a job just made"
#MISE hide=true
#MISE raw_args=true
"""Run CrestTests or CrestMobileTests from built products and report each failure."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


@dataclass(frozen=True)
class App:
    title: str
    scheme: str
    target: str

    def destination(self) -> str:
        return "platform=macOS,arch=arm64"


@dataclass(frozen=True)
class SimulatorApp(App):
    device: str = "iPhone 17 Pro"

    def destination(self) -> str:
        """A new simulator, since a fresh runner may list none for some seconds."""
        deadline = time.monotonic() + 180
        while not (runtime := self.newest_runtime()):
            if time.monotonic() > deadline:
                raise SystemExit(f"error: no iOS Simulator runtime here supports {self.device}")
            time.sleep(10)
        created = subprocess.run(
            ["xcrun", "simctl", "create", "Crest tests", self.device, runtime],
            check=True, stdout=subprocess.PIPE, text=True,
        )
        return f"platform=iOS Simulator,id={created.stdout.strip()}"

    def newest_runtime(self) -> str | None:
        """The newest one for this device: Apple also ships runtimes for a single new model."""
        listed = subprocess.run(
            ["xcrun", "simctl", "list", "runtimes", "-j"], check=True, stdout=subprocess.PIPE, text=True
        )
        runtimes = [
            runtime for runtime in json.loads(listed.stdout)["runtimes"]
            if runtime["isAvailable"] and runtime["platform"] == "iOS"
            and any(device["name"] == self.device for device in runtime["supportedDeviceTypes"])
        ]
        newest = max(runtimes, key=lambda item: tuple(map(int, item["version"].split("."))), default=None)
        return newest and newest["identifier"]


APPS = {
    "mac": App("Mac", "Crest", "CrestTests"),
    "ios": SimulatorApp("iPhone", "CrestMobile", "CrestMobileTests"),
}


def report(app: App, summary: dict | None, seconds: float) -> str:
    """The run as Markdown for the job's summary page."""
    if not summary or not summary.get("totalTestCount"):
        return f"### {app.title} app tests did not run\n"
    failures = summary.get("testFailures", [])
    title = "passed" if summary.get("result") == "Passed" else "failed"
    lines = [
        f"### {app.title} app tests {title}", "",
        f"{summary['passedTests']} passed, {summary['failedTests']} failed, "
        f"{summary['skippedTests']} skipped in {seconds:.0f} seconds.", "",
    ]
    for failure in failures:
        reason = " ".join(failure["failureText"].split())
        lines.append(f"- `{failure['testIdentifierString']}`: {reason}")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", choices=APPS)
    parser.add_argument("derived_data", type=Path, help="where build-for-testing left its products")
    options = parser.parse_args()
    app = APPS[options.app]

    destination = app.destination()
    with tempfile.TemporaryDirectory() as folder:
        results = Path(folder) / "tests.xcresult"
        started = time.monotonic()
        run = subprocess.run([
            "xcodebuild", "test-without-building", "-project", "Crest.xcodeproj", "-scheme", app.scheme,
            "-configuration", "Release", "-destination", destination,
            "-derivedDataPath", str(options.derived_data), "-resultBundlePath", str(results),
            f"-only-testing:{app.target}", "-test-timeouts-enabled", "YES",
            "-default-test-execution-time-allowance", "60", "-maximum-test-execution-time-allowance", "60",
            "CODE_SIGNING_ALLOWED=NO", "ENABLE_TESTABILITY=YES",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) CREST_TEST_FIXTURES",
        ])
        seconds = time.monotonic() - started
        read = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(results)],
            capture_output=True, text=True,
        )
        summary = json.loads(read.stdout) if read.returncode == 0 else None

    text = report(app, summary, seconds)
    print(text)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a", encoding="utf-8") as page:
            page.write(text)
    passed = run.returncode == 0 and bool(summary) and summary.get("result") == "Passed"
    if not passed:
        print(f"::warning title={app.title} app tests::{app.title} app tests did not pass; "
              "the job's summary lists the failures.")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
