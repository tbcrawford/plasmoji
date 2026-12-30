#!/bin/sh
# Update Plasmoji to the latest Blood release (or a given version).
#
#   scripts/update-blood.sh            # latest
#   scripts/update-blood.sh 0.0.29     # specific version
#
# Does the whole dance: install compiler, re-lock packages, run the
# migration rewrites, bump the workspace pin, then check/lint/test.
# If a gate fails, the pin has still moved; fix the refusals (the
# release's UPGRADE.md is in ~/.blood/toolchains/v<ver>/share/migrations/)
# or revert workspace.blood + package.lock to go back.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

fail() { echo "error: $*" >&2; exit 1; }

command -v blood >/dev/null 2>&1 || export PATH="$HOME/.blood/bin:$PATH"
command -v blood >/dev/null 2>&1 || fail "blood not found on PATH or in ~/.blood/bin"

FROM=$(sed -n 's/.*toolchain:[[:space:]]*"\([0-9.]*\)".*/\1/p' workspace.blood)
[ -n "$FROM" ] || fail "no toolchain pin found in workspace.blood"

if [ $# -ge 1 ]; then
    TO=$1
    blood toolchain install "$TO"
else
    blood update
    TO=$(blood toolchain list | sed -n 's/^\*[[:space:]]*\([0-9.]*\).*/\1/p')
    [ -n "$TO" ] || fail "could not determine latest Blood version"
fi

if [ "$FROM" = "$TO" ]; then
    echo "Already on Blood $TO; nothing to do."
    exit 0
fi

echo "Updating Plasmoji: Blood $FROM -> $TO"
export BLOOD_TOOLCHAIN=$TO
blood pkg update
blood rewrite --to "$TO" --from "$FROM" --apply --allow-dirty
blood pkg update
blood pkg fetch
blood check
blood lint
blood test
echo "Done: Plasmoji now pins Blood $TO and all gates pass."
echo "Remember to bump any version strings in README.md / TESTING.md / app/main.blood."
