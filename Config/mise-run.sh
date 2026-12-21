#!/bin/sh
set -eu

for mise in "${CREST_MISE:-}" "$(command -v mise || true)" "$HOME/.local/bin/mise" \
  /opt/homebrew/bin/mise /usr/local/bin/mise ""; do
  [ -x "$mise" ] && break
done
if [ -z "$mise" ]; then
  echo "error: Building Crest needs mise (https://mise.jdx.dev). Install it, then run \`mise trust\` and \`mise install\` in ${SRCROOT:?}." >&2
  exit 1
fi
if ! "$mise" --cd "${SRCROOT:?}" which python >/dev/null 2>&1; then
  echo "error: mise has not installed Crest's tools. Run \`mise trust\` and \`mise install\` in $SRCROOT." >&2
  exit 1
fi
# mise puts its tools where its shims sit in PATH, and Xcode puts its own
# toolchain, Python 3.9 included, ahead of the PATH it inherits. Without the
# shims, mise puts the pinned tools first.
PATH="$(printf '%s\n' "$PATH" | tr ':' '\n' | grep -v '/mise/shims/*$' | paste -sd ':' -)"
export PATH
exec "$mise" --cd "$SRCROOT" run --quiet --skip-tools "$@"
