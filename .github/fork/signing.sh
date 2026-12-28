#!/usr/bin/env bash
# Lends a GitHub Actions runner the signing Fork/Sliccy/build-ios.sh testflight
# or, with macos, Fork/Sliccy/build-mac.sh testflight needs, and takes it back
# afterwards:
#
#   .github/fork/signing.sh install [macos]   import the identities and profiles
#   .github/fork/signing.sh remove            delete the keychain and the profiles again
#
# install imports the team's Apple Distribution identity from
# SLICCY_DISTRIBUTION_P12_BASE64 (a .p12, protected by
# SLICCY_DISTRIBUTION_P12_PASSWORD) into a keychain of its own, and installs
# the App Store profiles Sliccy.xcconfig names, from
# SLICCY_APP_STORE_PROFILE_BASE64 and SLICCY_SHARE_APP_STORE_PROFILE_BASE64,
# after checking each is the App Store profile for its bundle. For the Mac app
# it installs the Mac App Store profile SliccyMac.xcconfig names instead, from
# SLICCY_MAC_APP_STORE_PROFILE_BASE64, and also imports the identity that signs
# its installer package from SLICCY_MAC_INSTALLER_P12_BASE64, protected by
# SLICCY_MAC_INSTALLER_P12_PASSWORD. remove deletes
# that keychain and those profiles, and restores the keychain search list.
set -euo pipefail

team=S8LB56P782
state="${RUNNER_TEMP:?run on a GitHub Actions runner}/sliccy-signing"
keychain="$state/sliccy-signing.keychain-db"
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"

# Warns 30 days before a certificate or profile expires, and fails once it has.
check_expiry() {
  local label="$1" expiry="$2" now
  now="$(date -u +%s)"
  if (( expiry <= now )); then
    echo "$label expired. Renew it and replace its secret." >&2
    return 1
  elif (( expiry - now < 30 * 86400 )); then
    echo "::warning::$label expires on $(date -u -r "$expiry" +%Y-%m-%d). Renew it and replace its secret."
  fi
}

# Installs one App Store profile after checking its name, App ID and kind. A
# Mac profile names the App ID under another key and says nothing of TestFlight.
install_profile() {
  local encoded="$1" name="$2" bundle="$3" extension="${4:-mobileprovision}"
  local profile="$state/$bundle.$extension" plist="$state/$bundle.plist" identifier=application-identifier
  [[ "$extension" == mobileprovision ]] || identifier=com.apple.application-identifier
  printf '%s' "$encoded" | base64 --decode > "$profile"
  security cms -D -i "$profile" > "$plist"
  if [[ "$(plutil -extract Name raw "$plist")" != "$name" ]]; then
    echo "The profile for $bundle is not named $name." >&2
    return 1
  fi
  if [[ "$(/usr/libexec/PlistBuddy -c "Print :Entitlements:$identifier" "$plist" 2>/dev/null)" != "$team.$bundle" ]]; then
    echo "$name is not the profile of $team.$bundle." >&2
    return 1
  fi
  if [[ "$extension" == mobileprovision \
        && "$(plutil -extract Entitlements.beta-reports-active raw "$plist" 2>/dev/null)" != true ]] \
      || /usr/libexec/PlistBuddy -c 'Print :ProvisionedDevices' "$plist" >/dev/null 2>&1 \
      || /usr/libexec/PlistBuddy -c 'Print :ProvisionsAllDevices' "$plist" >/dev/null 2>&1; then
    echo "$name is not an App Store profile." >&2
    return 1
  fi
  check_expiry "The $name profile" \
    "$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$(plutil -extract ExpirationDate raw "$plist")" +%s)"
  local installed
  installed="$profiles/$(plutil -extract UUID raw "$plist").$extension"
  cp "$profile" "$installed"
  echo "$installed" >> "$state/installed-profiles"
}

# Imports the identity `encoded` holds as a .p12 into the keychain, for the
# tools named after its password.
import_identity() {
  local encoded="$1" password="$2" p12="$state/identity.p12" tool trusted=()
  shift 2
  for tool in "$@"; do trusted+=(-T "$tool"); done
  (umask 077 && printf '%s' "$encoded" | base64 --decode > "$p12")
  security import "$p12" -k "$keychain" -P "$password" "${trusted[@]}"
  rm -f "$p12"
}

# Checks the keychain holds a certificate named `name`, and when it expires.
check_certificate() {
  local name="$1" end
  end="$(security find-certificate -c "$name" -p "$keychain" | openssl x509 -noout -enddate | cut -d= -f2)"
  check_expiry "The $name certificate" "$(date -j -u -f '%b %d %T %Y %Z' "$end" +%s)"
}

install() {
  local platform="${1:-ios}" name missing=()
  local needed=(SLICCY_DISTRIBUTION_P12_BASE64 SLICCY_DISTRIBUTION_P12_PASSWORD)
  if [[ "$platform" == macos ]]; then
    needed+=(SLICCY_MAC_INSTALLER_P12_BASE64 SLICCY_MAC_INSTALLER_P12_PASSWORD SLICCY_MAC_APP_STORE_PROFILE_BASE64)
  else
    needed+=(SLICCY_APP_STORE_PROFILE_BASE64 SLICCY_SHARE_APP_STORE_PROFILE_BASE64)
  fi
  for name in "${needed[@]}"; do
    [[ -n "${!name:-}" ]] || missing+=("$name")
  done
  if (( ${#missing[@]} )); then
    echo "Set ${missing[*]} in the testflight environment." >&2
    exit 1
  fi

  mkdir -p "$state" "$profiles"
  chmod 700 "$state"
  # The search list as it was, which remove restores.
  security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"$//' > "$state/search-list"

  if [[ "$platform" == macos ]]; then
    install_profile "$SLICCY_MAC_APP_STORE_PROFILE_BASE64" "Sliccy Browser Mac App Store" ai.sliccy.browser \
      provisionprofile
  else
    install_profile "$SLICCY_APP_STORE_PROFILE_BASE64" "Sliccy Browser App Store" ai.sliccy.browser
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.web-browser' \
        "$state/ai.sliccy.browser.plist" 2>/dev/null)" != true ]]; then
      echo "Sliccy Browser App Store lacks the Default Web Browser entitlement." >&2
      exit 1
    fi
    install_profile "$SLICCY_SHARE_APP_STORE_PROFILE_BASE64" "Sliccy Browser Share App Store" ai.sliccy.browser.share
  fi

  local password
  password="$(openssl rand -hex 24)"
  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 21600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  import_identity "$SLICCY_DISTRIBUTION_P12_BASE64" "$SLICCY_DISTRIBUTION_P12_PASSWORD" \
    /usr/bin/codesign /usr/bin/security
  if [[ "$platform" == macos ]]; then
    import_identity "$SLICCY_MAC_INSTALLER_P12_BASE64" "$SLICCY_MAC_INSTALLER_P12_PASSWORD" \
      /usr/bin/productbuild /usr/bin/security
  fi
  # Lets codesign and productbuild use the keys without asking.
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
  local search_list=()
  while IFS= read -r name; do search_list+=("$name"); done < "$state/search-list"
  security list-keychains -d user -s "$keychain" "${search_list[@]}"

  if [[ "$(security find-identity -v -p codesigning "$keychain")" != *"Apple Distribution: "*"($team)"* ]]; then
    echo "SLICCY_DISTRIBUTION_P12_BASE64 holds no Apple Distribution identity of team $team." >&2
    exit 1
  fi
  check_certificate "Apple Distribution"
  if [[ "$platform" == macos ]]; then
    if [[ "$(security find-identity -v "$keychain")" != *"3rd Party Mac Developer Installer: "*"($team)"* ]]; then
      echo "SLICCY_MAC_INSTALLER_P12_BASE64 holds no Mac installer identity of team $team." >&2
      exit 1
    fi
    check_certificate "3rd Party Mac Developer Installer"
  fi
  echo "Installed the signing identities and App Store profiles for $platform."
}

remove() {
  if [[ -f "$state/search-list" ]]; then
    local search_list=() name
    while IFS= read -r name; do search_list+=("$name"); done < "$state/search-list"
    security list-keychains -d user -s "${search_list[@]}" || true
  fi
  security delete-keychain "$keychain" 2>/dev/null || true
  if [[ -f "$state/installed-profiles" ]]; then
    while IFS= read -r name; do rm -f "$name"; done < "$state/installed-profiles"
  fi
  rm -rf "$state"
  echo "Removed the signing keychain and profiles."
}

case "${1:-}" in
  install) install "${2:-ios}" ;;
  remove) remove ;;
  *)
    echo "usage: $0 install [ios|visionos|macos] | remove" >&2
    exit 2
    ;;
esac
