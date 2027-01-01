#!/bin/zsh
# Fetches the Intune App SDK for iOS that Fork/Sliccy/Intune/project.yml links,
# at the release and commit pinned here, into Fork/Sliccy/.vendor. The SDK's
# repository keeps every release's binaries in its history, several gigabytes
# that Swift Package Manager would clone whole, so this takes the one commit
# alone and the project names it as a local package.
set -euo pipefail

release=22.2.0
commit=a0960d009755489b0abef82590c08b71a7e79847
repository_root="${0:A:h:h:h:h}"
destination="$repository_root/Fork/Sliccy/.vendor/ms-intune-app-sdk-ios"

if [[ "$(git -C "$destination" rev-parse HEAD 2>/dev/null || true)" == "$commit" ]]; then
  exit 0
fi
rm -rf "$destination"
mkdir -p "${destination:h}"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$release" https://github.com/microsoftconnect/ms-intune-app-sdk-ios "$destination"
fetched="$(git -C "$destination" rev-parse HEAD)"
if [[ "$fetched" != "$commit" ]]; then
  print -u2 "Intune App SDK $release is $fetched, not the pinned $commit."
  rm -rf "$destination"
  exit 1
fi
print "Fetched the Intune App SDK $release."
