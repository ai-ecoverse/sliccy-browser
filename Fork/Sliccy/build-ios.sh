#!/bin/zsh
# Builds Sliccy Browser, ai-ecoverse's iPhone, iPad and Apple Vision Pro build
# of this fork.
#
#   Fork/Sliccy/build-ios.sh device <udid>          build and install on a device
#   Fork/Sliccy/build-ios.sh testflight [visionos]  archive and upload to App Store Connect
#
# testflight uploads the iPhone and iPad app, or with visionos the Vision Pro
# app, which App Store Connect takes as a build of its own.
# Signing uses the team's named profiles (see README.md), installed in
# ~/Library/Developer/Xcode/UserData/Provisioning Profiles. The upload uses
# the App Store Connect API key ASC_KEY_ID of issuer ASC_ISSUER_ID, read from
# ASC_KEY_PATH, by default ~/.appstoreconnect/private_keys/AuthKey_<id>.p8.
# BUILD_NUMBER sets CFBundleVersion (default:
# the UTC time, so each upload is newer than the last). SLICCY_WEB_BROWSER=1
# keeps the Default Web Browser entitlement, once Apple has granted it.
# testflight checks the exported package's identity, build number and
# entitlements before it uploads it.
# CONFIGURATION=Debug builds a device build whose pages Web Inspector can
# attach to (default: Release). The build products are deleted afterwards.
#
# With an Entra client ID, from SLICCY_INTUNE_CLIENT_ID or
# Fork/Sliccy/Intune/client-id, the iPhone and iPad build links Microsoft
# Intune: it generates SliccyIntune.xcodeproj from Fork/Sliccy/Intune/project.yml
# and builds that instead of Crest.xcodeproj. The Vision Pro app never does,
# since the SDK has no visionOS build.
set -euo pipefail

repository_root="${0:A:h:h:h}"
cd "$repository_root"
command=${1:-}
usage="usage: $0 device <udid> | testflight [visionos]"
[[ -n "$command" ]] || { print -u2 "$usage"; exit 2; }

# Crest.xcodeproj is generated rather than tracked; `mise run bootstrap` writes it.
[[ -f Crest.xcodeproj/project.pbxproj ]] \
  || { print -u2 "Run \`mise run bootstrap\` first: it generates Crest.xcodeproj."; exit 1; }
intune_client_id="${SLICCY_INTUNE_CLIENT_ID:-$(cat Fork/Sliccy/Intune/client-id 2>/dev/null || true)}"
if [[ "$command" == testflight && "${2:-ios}" == visionos ]]; then intune_client_id=""; fi
if [[ "$command" == device && -n "$intune_client_id" ]] \
  && xcrun devicectl device info details --device "${2:?$usage}" | grep -qi 'platform: visionOS'; then
  intune_client_id=""
fi
branding=(${SLICCY_WEB_BROWSER:+--web-browser})
project=Crest.xcodeproj
if [[ -n "$intune_client_id" ]]; then
  branding+=(--intune-client-id "$intune_client_id")
  Fork/Sliccy/Intune/fetch-sdk.sh
  xcodegen generate --spec Fork/Sliccy/Intune/project.yml --project . --project-root .
  project=SliccyIntune.xcodeproj
fi
python3 Fork/Sliccy/brand.py "${branding[@]}"

work="$(mktemp -d "${TMPDIR:-/tmp}/sliccy-build.XXXXXX")"
trap 'rm -rf "$work"' EXIT
configuration="${CONFIGURATION:-Release}"
build_number="${BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}"
# The xcodebuild on PATH may be a wrapper that adds its own derived data path.
xcodebuild=/usr/bin/xcodebuild
common=(-project "$project" -scheme CrestMobile
  -xcconfig Fork/Sliccy/Sliccy.xcconfig
  CURRENT_PROJECT_VERSION="$build_number")

case "$command" in
  device)
    udid=${2:?usage: $0 device <udid>}
    "$xcodebuild" "${common[@]}" -configuration "$configuration" -destination "id=$udid" -derivedDataPath "$work/dd" \
      SLICCY_SIGNING=development build
    # <configuration>-iphoneos, or <configuration>-xros for a Vision Pro.
    xcrun devicectl device install app --device "$udid" \
      "$(print -r -- "$work"/dd/Build/Products/$configuration-*/Crest.app(N[1]))"
    ;;
  testflight)
    : "${ASC_KEY_ID:?set ASC_KEY_ID and ASC_ISSUER_ID to the App Store Connect API key that uploads}"
    : "${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
    case "${2:-ios}" in
      ios) platform=iOS upload_type=ios ;;
      visionos) platform=visionOS upload_type=visionos ;;
      *) print -u2 "$usage"; exit 2 ;;
    esac
    "$xcodebuild" "${common[@]}" -configuration Release -destination "generic/platform=$platform" -derivedDataPath "$work/dd" \
      SLICCY_SIGNING=appstore \
      -archivePath "$work/Sliccy.xcarchive" archive
    "$xcodebuild" -exportArchive -archivePath "$work/Sliccy.xcarchive" \
      -exportOptionsPlist Fork/Sliccy/ExportOptions.plist -exportPath "$work/export"
    package="$(print -r -- "$work"/export/*.ipa(N[1]))"
    [[ -n "$package" ]] || { print -u2 "The export made no package."; exit 1; }
    # The package must be the one App Store Connect expects: the app's
    # identity and build number, signed for distribution, and with the Default
    # Web Browser entitlement when it was asked for.
    unzip -q "$package" -d "$work/package"
    app="$(print -r -- "$work"/package/Payload/*.app(N[1]))"
    codesign --verify --deep --strict "$app"
    for bundle in "$app" "$app"/PlugIns/*.appex(N); do
      [[ "$(plutil -extract CFBundleVersion raw "$bundle/Info.plist")" == "$build_number" ]] \
        || { print -u2 "${bundle:t} is not build $build_number."; exit 1; }
    done
    [[ "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" == ai.sliccy.browser ]] \
      || { print -u2 "The package is not ai.sliccy.browser."; exit 1; }
    codesign -d --entitlements :- "$app" > "$work/entitlements.plist" 2>/dev/null
    entitlement() { /usr/libexec/PlistBuddy -c "Print :$1" "$work/entitlements.plist" 2>/dev/null; }
    [[ "$(entitlement beta-reports-active)" == true && "$(entitlement get-task-allow)" == false ]] \
      || { print -u2 "The package is not signed for App Store distribution."; exit 1; }
    if [[ -n "${SLICCY_WEB_BROWSER:-}" && "$(entitlement com.apple.developer.web-browser)" != true ]]; then
      print -u2 "The package lacks the Default Web Browser entitlement."
      exit 1
    fi
    key=(--apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID")
    [[ -z "${ASC_KEY_PATH:-}" ]] || key+=(--p8-file-path "$ASC_KEY_PATH")
    xcrun altool --upload-app --type "$upload_type" --file "$package" "${key[@]}"
    print "Uploaded $platform build $build_number to App Store Connect."
    ;;
  *)
    print -u2 "$usage"
    exit 2
    ;;
esac
