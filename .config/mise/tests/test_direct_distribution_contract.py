#!/usr/bin/env python3
"""Regression coverage for Crest's direct macOS release signing path."""

from __future__ import annotations

from datetime import datetime, timezone
import hashlib
import pathlib
import importlib.util
import plistlib
import tempfile
import unittest

REPOSITORY_ROOT = pathlib.Path(__file__).resolve().parents[3]
RELEASE_WORKFLOW = REPOSITORY_ROOT / ".github" / "workflows" / "release-publish.yml"
PACKAGING_SPEC = importlib.util.spec_from_file_location(
    "package_chromium_host", REPOSITORY_ROOT / ".config/mise/tasks/package/chromium-host.py")
PACKAGING = importlib.util.module_from_spec(PACKAGING_SPEC)
PACKAGING_SPEC.loader.exec_module(PACKAGING)
ENTITLEMENTS_SPEC = importlib.util.spec_from_file_location(
    "resolve_release_entitlements", REPOSITORY_ROOT / ".config/mise/tasks/release/resolve-release-entitlements.py")
ENTITLEMENTS = importlib.util.module_from_spec(ENTITLEMENTS_SPEC)
ENTITLEMENTS_SPEC.loader.exec_module(ENTITLEMENTS)

class DirectDistributionContractTests(unittest.TestCase):

    def test_updates_require_the_newest_os_needed_by_the_engine_or_native_ui(self) -> None:
        for engine, native_ui, expected in (("13.0", "26.1", "26.1"), ("27.0", "26.1", "27.0"),
                                            ("10.9", "10.15.1", "10.15.1")):
            with self.subTest(engine=engine, native_ui=native_ui):
                self.assertEqual(PACKAGING.minimum_system_version(
                    {"LSMinimumSystemVersion": engine}, {"LSMinimumSystemVersion": native_ui}), expected)
        with self.assertRaises(KeyError):
            PACKAGING.minimum_system_version({"LSMinimumSystemVersion": "13.0"}, {})
        with self.assertRaises(ValueError):
            PACKAGING.minimum_system_version({"LSMinimumSystemVersion": "13.0"},
                                             {"LSMinimumSystemVersion": "$(MACOSX_DEPLOYMENT_TARGET)"})

    def test_every_renderer_and_gpu_helper_flavor_gets_jit_and_unknown_helpers_are_refused(self) -> None:
        for name, expected in (("Chromium Helper (Renderer).app", True), ("Chromium Helper (GPU).app", True),
                               ("Chromium Helper (Aperitif Renderer).app", True),
                               ("Chromium Helper (Aperitif GPU).app", True), ("Chromium Helper.app", False),
                               ("Chromium Helper (Aperitif).app", False), ("Updater.app", False)):
            with self.subTest(name=name):
                self.assertEqual(PACKAGING.needs_jit(pathlib.Path(name)), expected)
        self.assertEqual(PACKAGING.unknown_engine_helpers([
            pathlib.Path("Chromium Helper (Renderer).app"), pathlib.Path("Chromium Helper (Plugin).app"),
            pathlib.Path("Updater.app")]), ["Chromium Helper (Plugin).app"])

    def test_helpers_take_the_package_identity_so_local_network_access_is_never_shared(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            frameworks = pathlib.Path(temporary)
            helpers = frameworks / "Chromium Framework.framework/Versions/157.0.0.0/Helpers"
            built = {"Chromium Helper (Aperitif).app": "org.chromium.Chromium.helper",
                     "Chromium Helper (Aperitif Renderer).app": "org.chromium.Chromium.helper.renderer"}
            for name, identifier in built.items():
                (helpers / name / "Contents").mkdir(parents=True)
                (helpers / name / "Contents/Info.plist").write_bytes(
                    plistlib.dumps({"CFBundleIdentifier": identifier}))

            PACKAGING.identify_engine_helpers(frameworks, "org.chromium.Chromium", "com.pauldavis.crest")

            identifiers = {name: plistlib.loads((helpers / name / "Contents/Info.plist").read_bytes())
                           ["CFBundleIdentifier"] for name in built}
            self.assertEqual(identifiers, {"Chromium Helper (Aperitif).app": "com.pauldavis.crest.helper",
                                           "Chromium Helper (Aperitif Renderer).app":
                                               "com.pauldavis.crest.helper.renderer"})
            for name, identifier in {**built, "Chromium Helper (Aperitif).app": "org.example.helper"}.items():
                (helpers / name / "Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": identifier}))
            with self.assertRaisesRegex(SystemExit, "org.example.helper"):
                PACKAGING.identify_engine_helpers(frameworks, "org.chromium.Chromium", "com.pauldavis.crest")

    def test_release_workflow_preserves_production_entitlements(self) -> None:
        workflow = RELEASE_WORKFLOW.read_text()

        for required in (
            "DEVELOPER_ID_PROVISIONING_PROFILE_BASE64",
            "resolve-release-entitlements.py",
            "com.apple.application-identifier",
            "com.apple.developer.aps-environment",
            "com.apple.developer.icloud-container-identifiers:0",
            "keychain-access-groups:0",
            "diskutil image create from",
            '--volumeName "$volume"',
            "--format ULFO",
        ):
            with self.subTest(required=required):
                self.assertIn(required, workflow)

        self.assertIn('--distribution', workflow)
        self.assertIn('codesign --verify --deep --strict --verbose=2 "$chromium_app"', workflow)
        self.assertNotIn("hdiutil create", workflow)

    def test_release_entitlements_expand_build_settings_and_take_only_what_the_profile_grants(self) -> None:
        certificate = b"Developer ID Application certificate"
        identity = hashlib.sha1(certificate).hexdigest()
        profile = {
            "TeamIdentifier": ["TEAM123456"], "ApplicationIdentifierPrefix": ["TEAM123456"], "Platform": ["OSX"],
            "ExpirationDate": datetime(2044, 9, 9), "DeveloperCertificates": [certificate],
            "Entitlements": {
                "com.apple.application-identifier": "TEAM123456.com.pauldavis.crest",
                "com.apple.developer.team-identifier": "TEAM123456",
                "com.apple.developer.aps-environment": "production",
                "com.apple.developer.icloud-container-environment": ["Development", "Production"],
                "com.apple.developer.icloud-services": "*",
                "com.apple.developer.web-browser.public-key-credential": True,
                "keychain-access-groups": ["TEAM123456.*"],
            },
        }
        settings = {"CODE_SIGN_ENTITLEMENTS": "App.entitlements", "PRODUCT_BUNDLE_IDENTIFIER": "com.pauldavis.crest",
                    "APS_ENVIRONMENT": "production", "ICLOUD_CONTAINER_ENVIRONMENT": "Production"}
        requested = {
            "com.apple.developer.aps-environment": "$(APS_ENVIRONMENT)",
            "com.apple.developer.icloud-container-environment": "${ICLOUD_CONTAINER_ENVIRONMENT}",
            "com.apple.developer.icloud-services": ["CloudKit"],
            "com.apple.developer.web-browser.public-key-credential": True,
            "com.apple.security.device.camera": True,
            "keychain-access-groups": ["$(AppIdentifierPrefix)com.pauldavis.crest"],
        }
        now = datetime(2026, 12, 3, tzinfo=timezone.utc)
        with tempfile.TemporaryDirectory() as temporary:
            repository = pathlib.Path(temporary)

            def resolve(entitlements=requested, settings=settings, profile=profile, identity=identity):
                (repository / "App.entitlements").write_bytes(plistlib.dumps(entitlements))
                return ENTITLEMENTS.resolve(settings, profile, identity, repository, now)

            self.assertEqual(resolve(), {
                "com.apple.application-identifier": "TEAM123456.com.pauldavis.crest",
                "com.apple.developer.team-identifier": "TEAM123456",
                "com.apple.developer.aps-environment": "production",
                "com.apple.developer.icloud-container-environment": "Production",
                "com.apple.developer.icloud-services": ["CloudKit"],
                "com.apple.developer.web-browser.public-key-credential": True,
                "com.apple.security.device.camera": True,
                "keychain-access-groups": ["TEAM123456.com.pauldavis.crest"],
            })
            grants = profile["Entitlements"]
            for refusal, arguments in (
                ("grants com.apple.developer.aps-environment", {"settings": settings | {"APS_ENVIRONMENT": "development"}}),
                ("grants com.apple.application-identifier",
                 {"settings": settings | {"PRODUCT_BUNDLE_IDENTIFIER": "com.pauldavis.other"}}),
                ("grants keychain-access-groups",
                 {"profile": profile | {"Entitlements": grants | {"keychain-access-groups": ["OTHER12345.*"]}}}),
                ("does not grant com.apple.developer.associated-domains",
                 {"entitlements": requested | {"com.apple.developer.associated-domains": ["webcredentials:example.com"]}}),
                ("No build setting ICLOUD_CONTAINER_ENVIRONMENT",
                 {"settings": {key: value for key, value in settings.items() if key != "ICLOUD_CONTAINER_ENVIRONMENT"}}),
                ("signing certificate", {"identity": hashlib.sha1(b"another certificate").hexdigest()}),
                ("expired", {"profile": profile | {"ExpirationDate": datetime(2026, 12, 1)}}),
                ("not for macOS", {"profile": profile | {"Platform": ["iOS"]}}),
            ):
                with self.subTest(refusal=refusal), self.assertRaisesRegex(ValueError, refusal):
                    resolve(**arguments)

if __name__ == "__main__":
    unittest.main()
