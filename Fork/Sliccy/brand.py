#!/usr/bin/env python3
"""Brand a build of this fork as Sliccy Browser.

Run without a command before each build (build-ios.sh and build-mac.sh do): it checks that
the upstream files Fork/Sliccy/Sources stands in for are the ones its copies
were made from, then copies the iOS app's, its share extension's and the Mac
app's Info.plist and entitlements into Fork/Sliccy/.generated with the fork's
name, iCloud container and capabilities, so each build follows upstream's
current keys. Sliccy.xcconfig and SliccyMac.xcconfig name the copies. Pass
--web-browser once Apple has granted the team the
Default Web Browser entitlement for ai.sliccy.browser on iOS, and
--intune-client-id with the app's Entra client ID for the iPhone and iPad build
that links Microsoft Intune, which adds the settings, URL schemes and keychain
groups the Intune App SDK and MSAL read.

`brand.py strings <resources folder> <target build folder>` is the build
phase that renames the app in a built bundle's string tables. Sliccy.xcconfig
turns it on; every other build skips it.
"""

import argparse
import hashlib
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

NAME = "Sliccy Browser"
BUNDLE = "ai.sliccy.browser"
# The label under the icon on the Home Screen and in the share sheet, which
# truncates "Sliccy Browser". Everywhere else the app keeps its full name.
SHORT_NAME = "Sliccy"
CONTAINER = "iCloud.ai.sliccy.browser"
# MSAL's broker schemes, and the schemes the Intune App SDK asks iOS about:
# its own for the web, Edge and Outlook, and the mobile threat defense apps an
# organization may require.
INTUNE_QUERIED_SCHEMES = (
    "msauthv2", "msauthv3", "http-intunemam", "https-intunemam", "microsoft-edge-http-intunemam",
    "microsoft-edge-https-intunemam", "ms-outlook-intunemam", "smart-ns", "zips", "lacoonsecurity", "wandera",
    "lookoutwork-ase", "skycure", "betteractiveshield", "smsec", "mvisionmobile", "scmx", "intunemam-mtd",
)
INTUNE_KEYCHAIN_GROUPS = ("com.microsoft.intune.mam", "com.microsoft.adalcache")
ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
OUT = HERE / ".generated"
CATALOG = ROOT / "CrestShared/Resources/Localizable.xcstrings"

# Usage descriptions and other strings people read, which name the app.
READABLE_KEYS = ("CFBundleDisplayName", "CFBundleName")

# Crest the app, as a word, and "Crest Browser", its full name.
PRODUCT = re.compile(r"\bCrest(?: Browser)?\b")

# Strings where Crest is a Space's emblem, the heraldic crest Crest Studio
# draws, rather than the app. They keep the word. The word alone is also the
# name of the Crest template, palette and emblem, which keep Crest's look.
# So do its tinctures, its browser-data file format, and strings that name
# upstream's own website and releases.
KEPT_KEYS = frozenset({
    "Choose Crest under Emblem to color the crest",
    "Crest",
    "Crest Browser Data",
    "Crest Ink",
    "Crest preview",
    "Crest Sky",
    "Crest Studio",
    "Crest Studio step",
    "Edit Crest…",
    "This Crest browser-data version (%lld) is not supported.",
    "This file does not contain valid Crest browser data.",
    "This is not a Crest browser-data file.",
    "This release is available from the Crest website.",
    "The update isn't signed by Crest's releases, so Crest didn't install it.",
    "What's New in Crest %@",
})

# Strings that name Chromium, which Sliccy Browser doesn't have, and what they
# say instead. The catalog doesn't translate them.
REWORDED = {
    "The first matching route wins. Internal routing covers the palette and Chromium link clicks.":
        "The first matching route wins. Internal routing covers the palette.",
}

# The app group Sliccy Browser for Mac and Sliccy, the launcher, share for the
# DevTools link. A group named after the team needs no registration.
LAUNCHER_GROUP = "S8LB56P782.ai.sliccy"

# What the sandbox lets the Mac app do, beside the camera, microphone and
# location Crest's own entitlements name: load pages, answer SLICC's page on the
# loopback DevTools port, save downloads, open and keep the files and folders
# the person chooses, and print. The last is an exception from the sandbox, and
# App Review asks the reason for each: WebKit asks this service whether a page is
# fraudulent, and shows no warning when the sandbox refuses it. build-mac.sh
# uploads no app with any other exception.
MAC_SANDBOX = {
    "com.apple.security.app-sandbox": True,
    "com.apple.security.network.client": True,
    "com.apple.security.network.server": True,
    "com.apple.security.files.downloads.read-write": True,
    "com.apple.security.files.user-selected.read-write": True,
    "com.apple.security.files.bookmarks.app-scope": True,
    "com.apple.security.print": True,
    "com.apple.security.temporary-exception.mach-lookup.global-name": ["com.apple.Safari.SafeBrowsing.Service"],
}

# What the Mac app's Info.plist drops: Sparkle's feed and settings, since the
# App Store updates the app, and the Dock tile plug-in, which only draws
# Crest's alternate icons.
MAC_DROPPED_KEYS = ("CrestDefaultUpdateChannel", "NSDockTilePlugIn")

# The upstream files Fork/Sliccy/Sources stands in for, which Sliccy.xcconfig
# or SliccyMac.xcconfig leaves out of the build, with the SHA-256 of the upstream file each copy
# was made from. When upstream changes one, bring the change into the copy,
# then record the new hash here.
REPLACED = {
    "CrestShared/DesignSystem/Tokens/CrestColor/CrestBrandPalette.swift":
        "8144393a258e1a789448cd2982484e6f4180c94ffcfda68168bd089b5ce107e0",
    "CrestShared/DesignSystem/Tokens/CrestBrandTheme.swift":
        "71dba8d9a5b24c9bf5ac51e178e3738005c6919141c498ddbe0e498fbe15ac1c",
    "CrestShared/DesignSystem/Tokens/CrestDisplayFace/CrestDisplayFace.swift":
        "397697fd490f293845e2a854ccb400d4e1d844776e2e9333ab6ca37b8e795c8a",
    "CrestShared/Features/Tabs/TabFaviconView/Components/CrestStartPageMark/CrestStartPageMark.swift":
        "910e156983e4e7517d41597cb600faf77c54573e92ce8b8316664a965d89f303",
    "CrestMobile/Features/Settings/Components/BrowserPlatformAppIcon.swift":
        "7f0f87e9baecc1559219fbf23c94eea89177d7cd2101408d63dca2e3dcec3094",
    "CrestMobile/Features/Settings/BrowserPlatformAppIconSettingsSection.swift":
        "d4862cf7ad784fea45497cc71ef49c32ebff0d4bb096febd8c0587cb977b6cd4",
    "CrestShared/Application/ProductIdentity.swift":
        "a43c812be3c974a4959527b45a80bf2fbe43fb018f0526c5c8291c2e6710f5ad",
    "CrestMobile/Features/Onboarding/MobileSetupView/Components/MobileSetupBringPage.swift":
        "927cb05db6f6183ece5f268370ae7fbfacd59ed049409c491896000712b7d55f",
    "CrestMac/Features/Settings/BrowserPlatformAppIconSettingsSection.swift":
        "0eba387dc333b4f0ea7bbc356dd7e0e9ec0975f3544aad2b1d9a9b91af1c6715",
    "CrestMac/Features/SoftwareUpdates/Services/BrowserSoftwareUpdateService.swift":
        "5bae2cf8344c69f5687d32877b8422a4fdc6cc8c5e47a3298e883d8e412c39a5",
    "CrestMac/Features/Settings/Components/BrowserSoftwareUpdateSettingsSection.swift":
        "eaf31796109d65ec887e5bca307ac370143e3f8e99ace135d141725c096deaed",
    "CrestMac/Features/SoftwareUpdates/Models/BrowserPlatformReleaseChannel.swift":
        "990ccd536a643be82f6ce9adc5f8373f23f7b0e09ab7942c762f6f0726c537cf",
    "CrestMac/Infrastructure/Pages/PictureInPicture/BrowserPictureInPicturePresenter.swift":
        "c726bbfde55444aa4ee71f77109193fc9fdcfa79147fd999134bf5a09b0bf127",
    "CrestMobile/Infrastructure/BrowserReleases/BrowserPlatformReleaseChannel.swift":
        "445cf676ecbcc3147f6f1efd623d03432cd8d08c21f325f78a4f2e5ebed028fb",
}


def renamed(value):
    if isinstance(value, str):
        return PRODUCT.sub(NAME, value)
    if isinstance(value, list):
        return [renamed(item) for item in value]
    if isinstance(value, dict):
        return {key: renamed(item) if key != "CFBundleURLSchemes" else item for key, item in value.items()}
    return value


# MARK: - Info.plist and entitlements

def app_info():
    info = plistlib.loads((ROOT / "CrestMobile/Configuration/CrestMobile-Info.plist").read_bytes())
    for key, value in list(info.items()):
        if key in READABLE_KEYS or key.endswith("UsageDescription"):
            info[key] = renamed(value)
    info["CFBundleDisplayName"] = SHORT_NAME
    info["CFBundleURLTypes"] = renamed(info["CFBundleURLTypes"])
    info["CrestCloudKitContainerIdentifier"] = CONTAINER
    return info


def with_intune(info, client_id):
    """The app's Info.plist as the Intune App SDK needs it: multi-identity,
    signing in through MSAL with the app's own Entra registration, each URL
    scheme with the -intunemam twin the SDK opens it under, and a scene
    configuration the SDK can protect."""
    redirect = f"msauth.{BUNDLE}"
    info["IntuneMAMSettings"] = {
        "ADALClientId": client_id,
        "ADALRedirectUri": f"{redirect}://auth",
        "MultiIdentity": True,
        # The core saves Spaces while the device is locked, so the SDK may
        # protect their files no further than until the first unlock.
        "MaxFileProtectionLevel": "NSFileProtectionCompleteUntilFirstUserAuthentication",
        # The browser's web views open web links themselves.
        "WebViewHandledURLSchemes": ["http", "https"],
    }
    types = info["CFBundleURLTypes"] + [{
        "CFBundleTypeRole": "Editor", "CFBundleURLName": f"{NAME} Microsoft sign-in", "CFBundleURLSchemes": [redirect],
    }]
    for url_type in types:
        schemes = url_type["CFBundleURLSchemes"]
        url_type["CFBundleURLSchemes"] = schemes + [f"{scheme}-intunemam" for scheme in schemes
                                                    if not scheme.endswith("-intunemam")]
    info["CFBundleURLTypes"] = types
    queried = info.get("LSApplicationQueriesSchemes", [])
    queried = queried + [f"{scheme}-intunemam" for scheme in queried] + list(INTUNE_QUERIED_SCHEMES)
    info["LSApplicationQueriesSchemes"] = list(dict.fromkeys(queried))
    manifest = info.setdefault("UIApplicationSceneManifest", {})
    if not manifest.get("UISceneConfigurations"):
        manifest["UISceneConfigurations"] = {
            "UIWindowSceneSessionRoleApplication": [{"UISceneConfigurationName": "Default Configuration"}],
        }
    return info


def with_intune_keychain(entitlements):
    groups = entitlements.get("keychain-access-groups", [])
    entitlements["keychain-access-groups"] = groups + [f"$(AppIdentifierPrefix){group}" for group in INTUNE_KEYCHAIN_GROUPS
                                                       if f"$(AppIdentifierPrefix){group}" not in groups]
    return entitlements


def extension_info():
    info = plistlib.loads((ROOT / "CrestShareExtension/Info.plist").read_bytes())
    info["CFBundleDisplayName"] = SHORT_NAME
    return info


def app_entitlements(web_browser):
    entitlements = plistlib.loads((ROOT / "CrestMobile/Configuration/CrestMobile.entitlements").read_bytes())
    entitlements["com.apple.developer.icloud-container-identifiers"] = [CONTAINER]
    if web_browser:
        entitlements["com.apple.developer.web-browser"] = True
    else:
        entitlements.pop("com.apple.developer.web-browser", None)
    return entitlements


def mac_info():
    info = plistlib.loads((ROOT / "CrestMac/Configuration/Crest-Info.plist").read_bytes())
    for key in [key for key in info if key.startswith("SU") or key in MAC_DROPPED_KEYS]:
        del info[key]
    for key, value in list(info.items()):
        if key in READABLE_KEYS or key.endswith("UsageDescription"):
            info[key] = renamed(value)
    info["CFBundleURLTypes"] = renamed(info["CFBundleURLTypes"])
    info["CrestCloudKitContainerIdentifier"] = CONTAINER
    # As the iPhone and iPad app declares: only encryption exempt from export rules.
    info["ITSAppUsesNonExemptEncryption"] = False
    return info


def mac_entitlements():
    """The entitlements of Sliccy Browser for Mac, which the App Store's
    sandbox confines to what they name."""
    entitlements = plistlib.loads((ROOT / "CrestMac/Configuration/Crest.entitlements").read_bytes())
    entitlements["com.apple.developer.icloud-container-identifiers"] = [CONTAINER]
    # The iPhone and iPad app's group, which is still named after Crest because
    # its people's passwords and vault keys are in it. A new item goes to the
    # first group, and iCloud Keychain keeps each password in the group it was
    # saved in, so with any other first group neither app would find the
    # other's passwords.
    entitlements["keychain-access-groups"] = app_entitlements(web_browser=False)["keychain-access-groups"]
    # Apple grants it by request, and hasn't been asked for this app.
    entitlements.pop("com.apple.developer.web-browser.public-key-credential", None)
    entitlements["com.apple.security.application-groups"] = [LAUNCHER_GROUP]
    entitlements.update(MAC_SANDBOX)
    return entitlements


def check_replaced():
    """Fails when upstream has changed a file Fork/Sliccy/Sources replaces."""
    changed = [path for path, digest in REPLACED.items()
               if hashlib.sha256((ROOT / path).read_bytes()).hexdigest() != digest]
    if changed:
        sys.exit("Upstream changed files Fork/Sliccy/Sources stands in for. Bring each change into its "
                 "Sliccy copy, then update its hash in Fork/Sliccy/brand.py:\n  " + "\n  ".join(changed))


def write_configuration(web_browser, intune_client_id):
    check_replaced()
    OUT.mkdir(exist_ok=True)
    info, entitlements = app_info(), app_entitlements(web_browser)
    if intune_client_id:
        info, entitlements = with_intune(info, intune_client_id), with_intune_keychain(entitlements)
    files = {
        "Crest-Info.plist": info,
        "Crest.entitlements": entitlements,
        "CrestShareExtension-Info.plist": extension_info(),
        "CrestShareExtension.entitlements": {},
        "CrestMac-Info.plist": mac_info(),
        "CrestMac.entitlements": mac_entitlements(),
    }
    for name, contents in files.items():
        (OUT / name).write_bytes(plistlib.dumps(contents))
    print(f"Wrote {', '.join(files)} to {OUT.relative_to(ROOT)}")


# MARK: - String tables

def product_keys(intermediates):
    """The strings that name the app, from the catalog and those the compiler found."""
    strings = set(json.loads(CATALOG.read_text())["strings"])
    found = [json.loads(path.read_text())["tables"] for path in Path(intermediates).rglob("*.stringsdata")]
    if not found:
        sys.exit(f"The compiler listed no strings under {intermediates}")
    strings.update(entry["key"] for tables in found for entry in tables.get("Localizable", []))
    return [key for key in strings if key not in KEPT_KEYS and PRODUCT.search(key)]


def read_table(path):
    # Xcode writes binary property lists; plutil also reads the text format.
    converted = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", str(path)],
                               check=True, capture_output=True).stdout
    return plistlib.loads(converted)


def brand_strings(resources, intermediates):
    """Renames the app in every table of a built bundle's resources.

    The source language's table holds only the strings whose English differs
    from their key; the rest show their key. So each table gains every
    string that names the app, its translation or its key renamed. Plural
    and other variable strings live in the .stringsdict beside it.
    """
    keys = product_keys(intermediates)
    tables = sorted(Path(resources).glob("*.lproj/Localizable.strings"))
    if not tables:
        sys.exit(f"No Localizable.strings under {resources}")
    for table in tables:
        variable = table.with_suffix(".stringsdict")
        rules = read_table(variable) if variable.exists() else {}
        for key in [key for key in rules if key not in KEPT_KEYS]:
            rules[key] = renamed(rules[key])
        strings = read_table(table)
        for key in keys:
            if key not in rules:
                strings[key] = renamed(strings.get(key, key))
        strings.update(REWORDED)
        table.write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))
        if rules:
            variable.write_bytes(plistlib.dumps(rules, fmt=plistlib.FMT_BINARY))
    print(f"Named the app {NAME} in {len(keys)} strings of {len(tables)} tables")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--web-browser", action="store_true",
                        help="keep iOS's Default Web Browser entitlement, once Apple has granted it")
    parser.add_argument("--intune-client-id", metavar="ID",
                        help="configure the iPhone and iPad build that links Microsoft Intune with this Entra client ID")
    commands = parser.add_subparsers(dest="command")
    strings = commands.add_parser("strings", help="rename the app in a built bundle's string tables")
    strings.add_argument("resources", help="the bundle's resources folder")
    strings.add_argument("intermediates", help="the target's build folder, where the compiler lists its strings")
    arguments = parser.parse_args()
    if arguments.command == "strings":
        brand_strings(arguments.resources, arguments.intermediates)
    else:
        write_configuration(arguments.web_browser, arguments.intune_client_id)


if __name__ == "__main__":
    main()
