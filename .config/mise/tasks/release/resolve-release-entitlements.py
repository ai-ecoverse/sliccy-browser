#!/usr/bin/env python3
#MISE description="CI: resolve the entitlements the Mac app is signed with for Developer ID distribution"
#MISE hide=true
#MISE raw_args=true
"""Resolve the entitlements Crest's Mac app is signed with for Developer ID
distribution, as Xcode's archive and export resolve them: the entitlements
file of Crest's own target with its build settings expanded, the identity
the provisioning profile names, and nothing the profile does not grant.

    python3 .config/mise/tasks/release/resolve-release-entitlements.py \\
        --build-settings <xcodebuild -showBuildSettings -json of the Crest target> \\
        --provisioning-profile <profile> --signing-identity <certificate SHA-1> \\
        --output <entitlements.plist>
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess

REPOSITORY = Path(__file__).resolve().parents[4]
BUILD_SETTING = re.compile(r"\$\((\w+)\)|\$\{(\w+)\}")
# Hardened-runtime, device and privacy entitlements need no profile.
UNPROVISIONED_PREFIX = "com.apple.security."


def target_settings(path: Path) -> dict:
    """The build settings of the one target `xcodebuild -showBuildSettings -json` describes."""
    targets = json.loads(path.read_text())
    if len(targets) != 1:
        raise ValueError(f"Expected the build settings of one target, found {len(targets)}")
    return targets[0]["buildSettings"]


def profile_contents(path: Path) -> dict:
    return plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", str(path)]))


def expand(value, settings: dict):
    """`value` with every build-setting reference replaced, as Xcode does."""
    if isinstance(value, str):
        def setting(match):
            name = match.group(1) or match.group(2)
            if name not in settings:
                raise ValueError(f"No build setting {name} for the entitlements")
            return settings[name]
        return BUILD_SETTING.sub(setting, value)
    if isinstance(value, list):
        return [expand(item, settings) for item in value]
    if isinstance(value, dict):
        return {key: expand(item, settings) for key, item in value.items()}
    return value


def granted(requested, grant) -> bool:
    """Whether a profile grant allows the requested value: an exact value,
    a trailing-* prefix, any of a list, or everything for "*"."""
    if grant == "*":
        return True
    if isinstance(requested, list):
        return all(granted(item, grant) for item in requested)
    if isinstance(grant, list):
        return any(granted(requested, item) for item in grant)
    if isinstance(requested, str) and isinstance(grant, str) and grant.endswith("*"):
        return requested.startswith(grant[:-1])
    return requested == grant


def resolve(settings: dict, profile: dict, signing_identity: str, repository: Path = REPOSITORY,
            now: datetime | None = None) -> dict:
    """The entitlements to sign with, refusing a profile Xcode would refuse."""
    team, = profile["TeamIdentifier"]
    prefix, = profile["ApplicationIdentifierPrefix"]
    if "OSX" not in profile.get("Platform", []):
        raise ValueError("The provisioning profile is not for macOS")
    if profile["ExpirationDate"].replace(tzinfo=timezone.utc) <= (now or datetime.now(timezone.utc)):
        raise ValueError("The provisioning profile has expired")
    certificates = {hashlib.sha1(certificate).hexdigest().upper() for certificate in profile["DeveloperCertificates"]}
    if signing_identity.upper() not in certificates:
        raise ValueError("The provisioning profile does not include the signing certificate")

    with (repository / settings["CODE_SIGN_ENTITLEMENTS"]).open("rb") as stream:
        requested = plistlib.load(stream)
    # The profile decides the identity prefixes, as it does when Xcode signs.
    entitlements = expand(requested, settings | {"AppIdentifierPrefix": f"{prefix}.",
                                                 "TeamIdentifierPrefix": f"{team}."})
    entitlements["com.apple.application-identifier"] = f"{prefix}.{settings['PRODUCT_BUNDLE_IDENTIFIER']}"
    entitlements["com.apple.developer.team-identifier"] = team

    grants = profile["Entitlements"]
    for key, value in entitlements.items():
        if key in grants:
            if not granted(value, grants[key]):
                raise ValueError(f"The provisioning profile grants {key} {grants[key]!r}, not {value!r}")
        elif not key.startswith(UNPROVISIONED_PREFIX):
            raise ValueError(f"The provisioning profile does not grant {key}")
    return entitlements


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--build-settings", type=Path, required=True,
                        help="xcodebuild -showBuildSettings -json output for Crest's Release target")
    parser.add_argument("--provisioning-profile", type=Path, required=True)
    parser.add_argument("--signing-identity", required=True, help="SHA-1 of the Developer ID Application certificate")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        entitlements = resolve(target_settings(args.build_settings), profile_contents(args.provisioning_profile),
                               args.signing_identity)
    except (KeyError, ValueError) as error:
        parser.exit(1, f"error: {error}\n")
    args.output.write_bytes(plistlib.dumps(entitlements))


if __name__ == "__main__":
    main()
