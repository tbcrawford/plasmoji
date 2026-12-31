#!/usr/bin/env bash
# Puts a release's cask in the Homebrew tap: scripts/update-homebrew-tap.sh <version> <sha256>
# GH_TOKEN needs write access to the tap's contents. gh reads it from the environment, so it is in no URL or argument.
set -euo pipefail

TAP=tbcrawford/homebrew-tap
CASK=Casks/shortcode.rb
version=${1:?usage: $0 <version> <sha256>}
sha256=${2:?usage: $0 <version> <sha256>}

if [[ -z ${GH_TOKEN:-} ]]; then
    echo "::warning title=Homebrew tap not updated::The secret HOMEBREW_TAP_TOKEN is not set, so $TAP does not have Shortcode $version. See docs/development.md."
    exit 0
fi
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "::notice title=Homebrew tap not updated::$version is a prerelease."
    exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$(dirname "$0")/homebrew-cask.sh" "$version" "$sha256" >"$work/new.rb"

endpoint="repos/$TAP/contents/$CASK"
fields=()
if gh api "$endpoint" >"$work/current.json" 2>"$work/error"; then
    jq -r '.content | gsub("\n"; "") | @base64d' "$work/current.json" >"$work/current.rb"
    if [[ "$(<"$work/current.rb")" == "$(<"$work/new.rb")" ]]; then
        echo "$TAP already has this cask for Shortcode $version."
        exit 0
    fi
    current=$(sed -n 's/^ *version "\([0-9.]*\)"$/\1/p' "$work/current.rb")
    if [[ -z $current ]]; then
        echo "::error title=Homebrew tap not updated::Could not read the version in $TAP's $CASK."
        exit 1
    fi
    if [[ $current != "$version" && "$(printf '%s\n' "$current" "$version" | sort -V | tail -n 1)" == "$current" ]]; then
        echo "::notice title=Homebrew tap not updated::$TAP has Shortcode $current, which is newer than $version."
        exit 0
    fi
    # GitHub refuses the write if the file has changed since it was read.
    fields+=(-f "sha=$(jq -r .sha "$work/current.json")")
elif ! grep -q 'HTTP 404' "$work/error"; then
    cat "$work/error" >&2
    exit 1
fi

name="github-actions[bot]"
email="41898282+github-actions[bot]@users.noreply.github.com"
gh api --method PUT "$endpoint" --jq .commit.html_url \
    -f "message=chore(shortcode): update the cask to $version" \
    -f "content=$(base64 <"$work/new.rb" | tr -d '\n')" \
    -f "author[name]=$name" -f "author[email]=$email" \
    -f "committer[name]=$name" -f "committer[email]=$email" \
    ${fields[@]+"${fields[@]}"}
