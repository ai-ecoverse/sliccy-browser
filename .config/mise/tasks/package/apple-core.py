#!/usr/bin/env python3
#MISE description="Package a published NativeAOT iOS core as an embeddable framework"
#MISE hide=true
#MISE raw_args=true
"""Package an already published NativeAOT iOS library as an embeddable framework.

.NET has no visionOS runtime. The iOS library calls nothing visionOS lacks,
so for visionOS this marks it as built for visionOS, which the linker and
the App Store require of every binary in a visionOS app."""

import argparse
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys

# Each platform's bundle name, and the build version of a library for
# visionOS: its Mach-O platform and minimum OS, which matches project.yml.
PLATFORMS = {
    "iphoneos": ("iPhoneOS", None),
    "iphonesimulator": ("iPhoneSimulator", None),
    "xros": ("XROS", ("visionos", "26.1")),
    "xrsimulator": ("XRSimulator", ("visionossim", "26.1")),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--library", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--platform", choices=list(PLATFORMS), required=True)
    args = parser.parse_args()
    if not args.library.is_file() or not args.output.is_absolute() or args.output.exists():
        parser.error("Provide a published library and a new absolute output framework path")
    if args.output.name != "CrestCoreABI.framework":
        parser.error("The output must be named CrestCoreABI.framework")
    args.output.mkdir(parents=True)
    binary = args.output / "CrestCoreABI"
    shutil.copy2(args.library, binary)
    subprocess.run(["xcrun", "install_name_tool", "-id", "@rpath/CrestCoreABI.framework/CrestCoreABI", str(binary)], check=True)
    bundle_platform, build_version = PLATFORMS[args.platform]
    if build_version:
        sdk = subprocess.check_output(["xcrun", "--sdk", args.platform, "--show-sdk-version"], text=True).strip()
        subprocess.run(["xcrun", "vtool", "-set-build-version", *build_version, sdk, "-replace",
                        "-output", str(binary), str(binary)], check=True)
    info = {
        "CFBundleExecutable": "CrestCoreABI", "CFBundleName": "CrestCoreABI",
        "CFBundleIdentifier": "com.pauldavis.crest.control-plane.core",
        "CFBundlePackageType": "FMWK", "CFBundleVersion": "1",
        "CFBundleShortVersionString": "1.0", "MinimumOSVersion": build_version[1] if build_version else "26.1",
        "CFBundleSupportedPlatforms": [bundle_platform],
    }
    (args.output / "Info.plist").write_bytes(plistlib.dumps(info))


if __name__ == "__main__":
    if sys.platform != "darwin":
        raise SystemExit("package:apple-core needs macOS and Xcode.")
    main()
