#!/usr/bin/env bash
#MISE description="macOS: build, sign and install a local Release copy of Crest"
#MISE confirm="Replace /Applications/Crest.app with a local Release build?"
set -euo pipefail

# ADR 0001: stays compatible with the bash 3.2 macOS ships

[[ $OSTYPE == darwin* ]] || { echo "install:local-release needs macOS and Xcode." >&2; exit 1; }

repository_root="$(cd "$(dirname "$0")/../../../.." && pwd)"
application_path="/Applications/Crest.app"
repository="crest-browser/Crest"
# Crest signs as the team project.yml builds with.
team_id="$(sed -n 's/^    DEVELOPMENT_TEAM: //p' "$repository_root/project.yml")"
[[ -n "$team_id" ]] || { echo "project.yml names no DEVELOPMENT_TEAM." >&2; exit 1; }
signing_identity="Developer ID Application"
provisioning_profile="Crest Developer ID"
development_appcast_url="https://updates.crestbrowser.com/appcast-development.xml"
derived_data_path="${CREST_LOCAL_RELEASE_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/Crest-LocalRelease}"
engine_cache_root="${CREST_ENGINE_CACHE:-$HOME/Library/Caches/Crest-local-release}"
lsregister="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"
# ADR 0001: bash matches a quoted =~ pattern literally
whole_number='^[0-9]+$'
build_number_pattern='^[0-9]+([.][0-9]+)*$'

cd "$repository_root"

signing_identity_hash="$(
  security find-identity -v -p codesigning \
    | awk "/${signing_identity}: .*\\(${team_id}\\)/ { print \$2; exit }"
)"
if [[ -z "$signing_identity_hash" ]]; then
  echo "Crest's Developer ID Application identity is not installed." >&2
  exit 1
fi

profile_directory="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
profile_found=false
if [[ -d "$profile_directory" ]]; then
  for profile_path in "$profile_directory"/*; do
    [[ -f "$profile_path" ]] || continue
    profile_name="$({
      security cms -D -i "$profile_path" 2>/dev/null \
        | plutil -extract Name raw - 2>/dev/null
    } || true)"
    if [[ "$profile_name" == "$provisioning_profile" ]]; then
      profile_found=true
    fi
    [[ "$profile_found" == true ]] && break
  done
fi
if [[ "$profile_found" != true ]]; then
  echo "The $provisioning_profile provisioning profile is not installed." >&2
  exit 1
fi

command -v dotnet >/dev/null || { echo "Install the SDK global.json pins: run \`mise install\`." >&2; exit 1; }

build_number="${CREST_LOCAL_BUILD_NUMBER:-}"
if [[ -z "$build_number" && -d "$application_path" ]]; then
  build_number="$({
    defaults read "$application_path/Contents/Info" CFBundleVersion
  } 2>/dev/null || true)"
fi
build_number="${build_number:-1}"
if [[ -z "${CREST_LOCAL_BUILD_NUMBER:-}" && "$build_number" =~ $whole_number ]]; then
  published_build_number="$({
    curl --fail --silent --show-error --location \
      --connect-timeout 3 \
      --max-time 5 \
      "$development_appcast_url" \
      | sed -n \
        's|.*<sparkle:version>\([0-9][0-9]*\)</sparkle:version>.*|\1|p' \
      | sed -n '1p'
  } || true)"
  if [[ "$published_build_number" =~ $whole_number ]] \
    && (( published_build_number > build_number )); then
    build_number="$published_build_number"
  fi
fi
if [[ ! "$build_number" =~ $build_number_pattern ]]; then
  echo "Invalid local build number: $build_number" >&2
  exit 1
fi

release_root="$(mktemp -d "${TMPDIR%/}/crest-local-release.XXXXXX")"
built_application_path="$release_root/product/Crest.app"
previous_application_path="$release_root/Crest.previous.app"
installation_staging_path="/Applications/.Crest-local-install-$$.app"
installation_complete=false

cleanup() {
  if [[ -e "$installation_staging_path" ]]; then
    find "$installation_staging_path" -depth -delete 2>/dev/null || true
  fi
  if [[ "$installation_complete" != true \
    && ! -e "$application_path" \
    && -e "$previous_application_path" ]]; then
    mv "$previous_application_path" "$application_path" 2>/dev/null || true
  fi
  # Unregister the intermediate apps so LaunchServices only resolves Crest to
  # the installed app.
  for intermediate in "$built_application_path" "$previous_application_path"; do
    if [[ -e "$intermediate" ]]; then
      "$lsregister" -u "$intermediate" >/dev/null 2>&1 || true
    fi
  done
  find "$release_root" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# --- Chromium engine: resolved first, so a missing engine stops the install
# before the builds. The published engine is cached by its tag. ---
if [[ -n "${CREST_CHROMIUM_APP:-}" ]]; then
  engine_path="$(cd "$CREST_CHROMIUM_APP" 2>/dev/null && pwd -P || echo "$CREST_CHROMIUM_APP")"
  engine_label="local engine at $engine_path"
else
  engine_tag="$(mise run --quiet engine:key tag)"
  engine_asset="$(mise run --quiet engine:key asset)"
  engine_path="$engine_cache_root/$engine_tag/Chromium.app"
  engine_label="$engine_tag"
  if [[ ! -d "$engine_path" ]]; then
    if ! command -v gh >/dev/null; then
      echo "Install the GitHub CLI to download $engine_tag, or set CREST_CHROMIUM_APP." >&2
      exit 1
    fi
    echo "Downloading Chromium engine $engine_tag..."
    download_path="$release_root/engine-download"
    mkdir -p "$download_path"
    if ! gh release download "$engine_tag" \
      --repo "$repository" \
      --pattern "$engine_asset" \
      --pattern "${engine_asset}.sha256" \
      --dir "$download_path"; then
      echo "No Chromium engine is published for this checkout's engine inputs ($engine_tag)." >&2
      echo "Build and publish it as described in CrestEngines/Chromium/README.md, or set CREST_CHROMIUM_APP." >&2
      exit 1
    fi
    (cd "$download_path" && shasum -a 256 -c "${engine_asset}.sha256")
    ditto -x -k "$download_path/$engine_asset" "$download_path/extracted"
    [[ -d "$download_path/extracted/Chromium.app" ]]
    # Keep only the engine this checkout needs.
    mkdir -p "$engine_cache_root"
    find "$engine_cache_root" -mindepth 1 -maxdepth 1 -name 'chromium-engine-*' \
      -exec rm -rf {} + 2>/dev/null || true
    mv "$download_path/extracted" "$engine_cache_root/$engine_tag"
  fi
fi
if [[ ! -f "$engine_path/Contents/Info.plist" ]]; then
  echo "No Chromium.app at $engine_path." >&2
  exit 1
fi

echo "Building Crest Release ($build_number) with production services and $engine_label..."

# --- Entitlements: Crest's own target's entitlements, resolved as Xcode
# resolves them for a Developer ID export, against the profile and
# certificate that sign the app, as in the release. Resolved before the
# builds, so a profile that cannot sign Crest stops the install early. ---
build_settings="$release_root/crest-build-settings.json"
xcodebuild -showBuildSettings \
  -project Crest.xcodeproj \
  -target Crest \
  -configuration Release \
  -json > "$build_settings"
product_entitlements="$release_root/product-entitlements.plist"
mise run --quiet release:resolve-release-entitlements \
  --build-settings "$build_settings" \
  --provisioning-profile "$profile_path" \
  --signing-identity "$signing_identity_hash" \
  --output "$product_entitlements"
entitlement() { /usr/libexec/PlistBuddy -c "Print :$1" "$product_entitlements"; }
[[ "$(entitlement com.apple.application-identifier)" == "$team_id.com.pauldavis.crest" ]]
[[ "$(entitlement com.apple.developer.aps-environment)" == "production" ]]
[[ "$(entitlement com.apple.developer.icloud-container-environment)" == "Production" ]]
[[ "$(entitlement com.apple.developer.icloud-container-identifiers:0)" == "iCloud.com.pauldavis.crest" ]]
[[ "$(entitlement keychain-access-groups:0)" == "$team_id.com.pauldavis.crest" ]]
if entitlement com.apple.security.app-sandbox >/dev/null 2>&1; then
  echo "The product entitlements must not enable the app sandbox; it would strand installed data." >&2
  exit 1
fi

# --- Crest: the native core and interface framework, packaged with the
# engine. The framework links against the core that ships beside it instead
# of building its own. ---
mise run --quiet package:mac-core >/dev/null
core_library="$PWD/CrestCore/artifacts/mac-core/CrestCore.Native.dylib"
for arch in arm64 x86_64; do lipo "$core_library" -verify_arch "$arch"; done

xcodebuild build \
  -quiet \
  -project Crest.xcodeproj \
  -scheme CrestChromiumUIProduct \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$derived_data_path" \
  CURRENT_PROJECT_VERSION="$build_number" \
  CREST_CORE_LIBRARY_DIR="$(dirname "$core_library")" \
  CODE_SIGNING_ALLOWED=NO
ui_framework="$derived_data_path/Build/Products/Release/CrestChromiumUIProduct.framework"
[[ -d "$ui_framework" ]]
# The engine and launcher resolve these by name; a Release build that drops
# them from the export table builds cleanly and then cannot start.
for entry in crest_chromium_ui_start crest_native_host_run; do
  if ! nm -gU "$ui_framework/CrestChromiumUIProduct" | grep -q "_${entry}\$"; then
    echo "CrestChromiumUIProduct does not export $entry." >&2
    exit 1
  fi
done

mkdir -p "$(dirname "$built_application_path")"
CREST_DEFAULT_UPDATE_CHANNEL=development mise run package:chromium-host \
  --browser "$engine_path" \
  --product \
  --distribution \
  --ui "$ui_framework" \
  --core "$core_library" \
  --entitlements "$product_entitlements" \
  --provisioning-profile "$profile_path" \
  --signing-identity "$signing_identity_hash" \
  --output "$built_application_path"

codesign --verify --deep --strict --verbose=2 "$built_application_path"
[[ "$(defaults read "$built_application_path/Contents/Info" CFBundleIdentifier)" \
  == "com.pauldavis.crest" ]]
[[ "$(defaults read "$built_application_path/Contents/Info" CFBundleVersion)" == "$build_number" ]]

# Match only the installed app's own main executable, whatever it is named:
# simulators host processes that are also named Crest, and engine helpers run
# from Contents/Frameworks; neither must block a desktop install.
installed_crest_pattern="^${application_path}/Contents/MacOS/"
if pgrep -f "$installed_crest_pattern" >/dev/null 2>&1; then
  osascript -e 'tell application "Crest" to quit'
  for _ in {1..100}; do
    pgrep -f "$installed_crest_pattern" >/dev/null 2>&1 || break
    sleep 0.1
  done
fi
if pgrep -f "$installed_crest_pattern" >/dev/null 2>&1; then
  echo "Crest did not quit; the existing application was not replaced." >&2
  exit 1
fi

ditto "$built_application_path" "$installation_staging_path"
codesign --verify --deep --strict --verbose=2 "$installation_staging_path"
if [[ -e "$application_path" ]]; then
  mv "$application_path" "$previous_application_path"
fi
mv "$installation_staging_path" "$application_path"
installation_complete=true

codesign --verify --deep --strict --verbose=2 "$application_path"
"$lsregister" -f "$application_path" >/dev/null 2>&1 || true
open "$application_path"
echo "Installed and launched local Crest Release ($build_number) with $engine_label."
