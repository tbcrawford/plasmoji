#!/usr/bin/env bash
# Tests homebrew-cask.sh and update-homebrew-tap.sh with a stand-in for gh, so nothing reaches GitHub.
set -euo pipefail
cd "$(dirname "$0")"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WORK=$work
sha=$(printf '%064d' 0)

mkdir "$work/bin"
cat >"$work/bin/gh" <<'GH'
#!/usr/bin/env bash
if [[ " $* " == *" --method PUT "* ]]; then
    printf '%s\n' "$@" >"$WORK/put"
elif [[ -e $WORK/tap.rb ]]; then
    jq -n --arg content "$(base64 <"$WORK/tap.rb")" '{sha: "abc123", content: $content}'
else
    cat "$WORK/refusal" >&2
    exit 1
fi
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

fail() {
    echo "FAIL  $*" >&2
    cat "$work/output" >&2
    exit 1
}

# update TAP VERSION: runs the script with the tap at version TAP, with no cask
# in it ("none"), out of reach ("down"), or with a cask it cannot read ("odd").
update() {
    rm -f "$work/put" "$work/tap.rb"
    echo "gh: Not Found (HTTP 404)" >"$work/refusal"
    case $1 in
        none) ;;
        down) echo "gh: Server Error (HTTP 502)" >"$work/refusal" ;;
        odd) echo "cask" >"$work/tap.rb" ;;
        *) ./homebrew-cask.sh "$1" "$sha" >"$work/tap.rb" ;;
    esac
    code=0
    ./update-homebrew-tap.sh "$2" "$sha" >"$work/output" 2>&1 || code=$?
}

skips() {
    [[ $code == 0 && ! -e $work/put ]] || fail "$1: should have skipped"
    grep -q "$2" "$work/output" || fail "$1: should have said '$2'"
}

writes() {
    [[ $code == 0 && -e $work/put ]] || fail "$1: should have written the cask"
    sed -n 's/^content=//p' "$work/put" | jq -Rj @base64d >"$work/written.rb"
    ./homebrew-cask.sh "$2" "$sha" | cmp -s - "$work/written.rb" ||
        fail "$1: should have written version $2"
}

refuses() {
    [[ $code != 0 && ! -e $work/put ]] || fail "$1: should have failed without writing"
}

: >"$work/output"
./homebrew-cask.sh 1.2.3 "$sha" >"$work/cask.rb"
! grep -q '@' "$work/cask.rb" || fail "the cask has an unfilled placeholder"
if command -v ruby >/dev/null; then
    ruby -c "$work/cask.rb" >"$work/output" 2>&1 || fail "the cask is not valid Ruby"
fi
! ./homebrew-cask.sh 1.2.3-rc.1 "$sha" >"$work/output" 2>&1 || fail "a cask was made for a prerelease"
! ./homebrew-cask.sh 1.2.3 abc >"$work/output" 2>&1 || fail "a cask was made with a bad checksum"

export GH_TOKEN=
update none 1.2.3 && skips "no token" "::warning.*HOMEBREW_TAP_TOKEN"
export GH_TOKEN=stand-in
update none 1.2.3-rc.1 && skips "prerelease" "is a prerelease"
update 1.2.3 1.2.3 && skips "same version" "already has"
update 0.10.0 0.9.0 && skips "older version" "newer than 0.9.0"
update none 1.2.3 && writes "first release" 1.2.3
! grep -q '^sha=' "$work/put" || fail "first release: there is no file to replace"
update 0.9.0 0.10.0 && writes "newer version" 0.10.0
grep -qx 'sha=abc123' "$work/put" || fail "newer version: should name the file it replaces"
update down 1.2.3 && refuses "GitHub is down"
update odd 1.2.3 && refuses "unreadable cask"
echo "ok    Homebrew scripts"
