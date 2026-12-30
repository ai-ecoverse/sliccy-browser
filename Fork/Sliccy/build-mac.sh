#!/bin/zsh
# Builds Sliccy Browser for Mac for the Mac App Store's TestFlight.
#
#   Fork/Sliccy/build-mac.sh testflight         archive, package and upload to App Store Connect
#   Fork/Sliccy/build-mac.sh package <folder>   the same without the upload: leaves the package in <folder>
#
# Build settings after either go to xcodebuild, such as ARCHS=arm64 for a
# quicker package that isn't uploaded. The app is signed with the team's Apple
# Distribution identity and the profile Sliccy Browser Mac App Store, and the
# package with its Mac installer identity (see README.md). MAC_INSTALLER_KEYCHAIN
# names the keychain that holds the latter, already unlocked, when it isn't one
# in use.
# BUILD_NUMBER and the App Store Connect API key's ASC_KEY_ID, ASC_ISSUER_ID and
# ASC_KEY_PATH work as in build-ios.sh. The package's identity, build number,
# sandbox with its one exception, and signatures are checked before it is uploaded. SYMBOLS_FOLDER names
# a folder that gets the build's debug symbols, which crash reports need and
# App Store Connect never sees (README.md says how to use them). The build
# products are deleted afterwards. Never open the app it builds: it has the
# identity of the installed one and would open its data.
set -euo pipefail

repository_root="${0:A:h:h:h}"
cd "$repository_root"
usage="usage: $0 testflight | package <folder> [SETTING=value ...]"
command=${1:-}
case "$command" in
  testflight)
    : "${ASC_KEY_ID:?set ASC_KEY_ID and ASC_ISSUER_ID to the App Store Connect API key that uploads}"
    : "${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
    shift
    ;;
  package)
    [[ -d "${2:-}" ]] || { print -u2 "$usage"; exit 2; }
    folder="${2:A}"
    shift 2
    ;;
  *) print -u2 "$usage"; exit 2 ;;
esac

# Crest.xcodeproj is generated rather than tracked; `mise run bootstrap` writes it.
[[ -f Crest.xcodeproj/project.pbxproj ]] \
  || { print -u2 "Run \`mise run bootstrap\` first: it generates Crest.xcodeproj."; exit 1; }
python3 Fork/Sliccy/brand.py

fail() { print -u2 "$1"; exit 1; }
identifier=ai.sliccy.browser
team=S8LB56P782
work="$(mktemp -d "${TMPDIR:-/tmp}/sliccy-mac.XXXXXX")"
app="$work/Sliccy.xcarchive/Products/Applications/Sliccy Browser.app"
# macOS finds each app a build leaves, and would open links in it.
launch_services=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
finish() {
  [[ ! -d "$app" ]] || "$launch_services" -u "$app" 2>/dev/null || true
  rm -rf "$work"
}
trap finish EXIT
build_number="${BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}"

# The xcodebuild on PATH may be a wrapper that adds its own derived data path.
/usr/bin/xcodebuild -project Crest.xcodeproj -scheme Crest -xcconfig Fork/Sliccy/SliccyMac.xcconfig \
  -configuration Release -destination 'generic/platform=macOS' -derivedDataPath "$work/dd" \
  CURRENT_PROJECT_VERSION="$build_number" SLICCY_SIGNING=appstore "$@" \
  -archivePath "$work/Sliccy.xcarchive" archive

# The app must be the one App Store Connect expects, and nothing in it may
# fail App Review's first look: no debugging, no missing sandbox, no Sparkle.
[[ -d "$app" ]] || fail "The archive holds no Sliccy Browser."
codesign --verify --deep --strict "$app"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == "$identifier" ]] \
  || fail "The app is not $identifier."
[[ "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" == "$build_number" ]] \
  || fail "The app is not build $build_number."
[[ -f "$app/Contents/embedded.provisionprofile" ]] || fail "The app holds no provisioning profile."
codesign -d --entitlements - --xml "$app" > "$work/entitlements.plist" 2>/dev/null
entitlement() { /usr/libexec/PlistBuddy -c "Print :$1" "$work/entitlements.plist" 2>/dev/null; }
[[ "$(entitlement com.apple.application-identifier)" == "$team.$identifier" ]] \
  || fail "The app is not signed with the Mac App Store profile."
# Sliccy talks only to a browser whose signature names our team here, which is
# how it knows the builds TestFlight and the App Store sign themselves.
[[ "$(entitlement com.apple.developer.team-identifier)" == "$team" ]] \
  || fail "The app doesn't name its team, so Sliccy would refuse it."
[[ "$(entitlement com.apple.security.app-sandbox)" == true ]] || fail "The app is not sandboxed."
# App Review gets a reason for each exception from the sandbox, and this is the
# one the app asks for.
exceptions="$(plutil -convert json -o - "$work/entitlements.plist" \
  | jq -cS 'with_entries(select(.key | contains("temporary-exception")))')"
[[ "$exceptions" == '{"com.apple.security.temporary-exception.mach-lookup.global-name":["com.apple.Safari.SafeBrowsing.Service"]}' ]] \
  || fail "The app's exceptions from the sandbox are not the one for Safe Browsing: $exceptions"
[[ "$(entitlement com.apple.security.get-task-allow || true)" != true ]] || fail "The app lets debuggers in."
[[ "$(entitlement com.apple.developer.icloud-container-environment)" == Production ]] \
  || fail "The app doesn't use the production iCloud container."
[[ -z "$(print -r -- "$app"/Contents/{Frameworks/Sparkle.framework,Helpers,PlugIns}(N))" ]] \
  || fail "The app holds Sparkle, the agent helper or a plug-in."

# A crash report from the app holds only addresses. The symbols of the app and
# of the core, which .NET builds once for each architecture, are what turns them
# into names, and no other build has the same.
symbols="$work/symbols"
mkdir "$symbols"
ditto "$work/Sliccy.xcarchive/dSYMs/Sliccy Browser.app.dSYM" "$symbols/Sliccy Browser.app.dSYM"
for core in "$work"/dd/**/publish-osx-*/CrestCore.Native.dylib.dSYM(N/); do
  ditto "$core" "$symbols/${${core:h:t}#publish-}/${core:t}"
done
known="$(xcrun dwarfdump --uuid "$symbols"/**/*.dSYM(/))"
for binary in "$app"/Contents/{MacOS,Frameworks}/**/*(N.); do
  for uuid in ${(f)"$(xcrun dwarfdump --uuid "$binary" 2>/dev/null | awk '{ print $2 }')"}; do
    [[ "$known" == *"$uuid"* ]] || fail "The build made no debug symbols for ${binary:t} ($uuid)."
  done
done
if [[ -n "${SYMBOLS_FOLDER:-}" ]]; then
  mkdir -p "$SYMBOLS_FOLDER"
  ditto "$symbols" "$SYMBOLS_FOLDER"
fi

package="$work/Sliccy Browser.pkg"
keychain=()
[[ -z "${MAC_INSTALLER_KEYCHAIN:-}" ]] || keychain=(--keychain "$MAC_INSTALLER_KEYCHAIN")
productbuild --component "$app" /Applications --sign "3rd Party Mac Developer Installer" "${keychain[@]}" "$package"
pkgutil --check-signature "$package"

if [[ "$command" == package ]]; then
  mv "$package" "$folder/"
  print "Left build $build_number in $folder."
  exit
fi
key=(--apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID")
[[ -z "${ASC_KEY_PATH:-}" ]] || key+=(--p8-file-path "$ASC_KEY_PATH")
xcrun altool --upload-app --type macos --file "$package" "${key[@]}"
print "Uploaded macOS build $build_number to App Store Connect."
