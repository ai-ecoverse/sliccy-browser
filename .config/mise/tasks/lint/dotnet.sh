#!/usr/bin/env bash
#MISE description="Check the core's analyzers, style and whitespace, and that the generated contracts are current"
#MISE depends=["generate --check"]
#MISE sources=["global.json", ".editorconfig", "CrestCore/**/*.cs", "CrestCore/**/*.csproj", "CrestCore/**/*.props", "CrestCore/**/*.targets", "CrestCore/**/.editorconfig", "!@gitignore"]
set -euo pipefail
cd CrestCore

projects=(
  src/CrestCore/CrestCore.csproj
  src/CrestCore.Native/CrestCore.Native.csproj
  tools/CrestCore.Generator/CrestCore.Generator.csproj
  tests/CrestCore.Tests/CrestCore.Tests.csproj
)

dotnet restore tests/CrestCore.Tests/CrestCore.Tests.csproj --nologo
dotnet restore tools/CrestCore.Generator/CrestCore.Generator.csproj --nologo
# The projects are only read here, so each is checked beside the others.
checks=()
for project in "${projects[@]}"; do
  (
    for check in analyzers style whitespace; do
      dotnet format "$check" "$project" --verify-no-changes --no-restore --verbosity quiet
    done
  ) &
  checks+=($!)
done
failed=0
for check in "${checks[@]}"; do wait "$check" || failed=1; done
exit "$failed"
