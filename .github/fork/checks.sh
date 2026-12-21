#!/usr/bin/env bash
# The checks ai-ecoverse's shared pipeline runs for this fork on Linux:
# `checks.sh lint` and `checks.sh test`, through npm run lint and npm test.
# The .NET lint, the generated-contract check and the script contracts run
# through Crest's mise tasks, which the org's cloud-run-job image lacks, so
# they run in the fork workflow's macOS jobs instead, beside the Apple builds.
set -euo pipefail
cd "$(dirname "$0")/../.."

dotnet_root="${CREST_DOTNET_INSTALL_DIR:-$HOME/.dotnet}"
sdk_version=$(python3 -c 'import json; print(json.load(open("global.json"))["sdk"]["version"])')
if ! grep -q "^$sdk_version " <<<"$("$dotnet_root/dotnet" --list-sdks 2>/dev/null)"; then
  curl -fsSL --retry 3 https://dot.net/v1/dotnet-install.sh \
    | bash -s -- --jsonfile global.json --install-dir "$dotnet_root" --no-path
fi
export PATH="$dotnet_root:$PATH" DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1

case "${1:-}" in
  lint)
    python3 .config/mise/tasks/lint/public-source.py
    python3 .config/mise/tasks/audit/licenses.py
    python3 .config/mise/tasks/lint/architecture.py
    python3 .config/mise/tasks/notes/_default.py
    if [ -n "${GITHUB_BASE_REF:-}" ]; then
      git fetch -q --no-tags --depth=2 origin "$GITHUB_SHA"
      python3 .config/mise/tasks/notes/_default.py --pull-request HEAD^1
    fi
    ;;
  test)
    dotnet test CrestCore/tests/CrestCore.Tests/CrestCore.Tests.csproj --nologo
    ;;
  *)
    echo "usage: $0 lint|test" >&2
    exit 2
    ;;
esac
