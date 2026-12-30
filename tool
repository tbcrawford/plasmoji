#!/bin/bash
# Build, run and install Plasmoji. Runs on the bash 3.2 that macOS ships.
# Everything it makes goes in build/ (gitignored).
set -euo pipefail

usage() {
    cat <<'EOF'
usage: ./tool <command>

  verify                   the gate before every commit: check, shots and e2e.
                           Leaves everything to look at in build/INDEX.md
  check                    typecheck, then lint and test
  shots [--accept] [NAME...]
                           draw the window and the popup in every scenario, with
                           no visible window, and compare the descriptions with
                           browse/verify/expected (--accept replaces those)
  e2e                      macOS: type at the real daemon, confined to a private
                           process. Exits 77 when this Mac does not allow it now
  watch [--window] [TAB]   on save: check, rebuild the window, render every tab
                           to build/preview/ (or relaunch the window on TAB)
  run [TAB]                build and start the dev app, isolated from the
                           installed one: own bundle id, own settings, trigger ;
  install [--no-launch]    macOS: release build, sign, swap into /Applications
                           and relaunch (PLASMOJI_INSTALL_DIR overrides the folder)
  install [--autostart]    Linux: release build into ~/.local
  dmg                      macOS: release build as build/Plasmoji.dmg
  blood [VERSION]          move the pinned Blood compiler (default: latest)
  gen [data|icons|menubar] regenerate checked-in files (default: data and icons)

NAME is a scenario, such as settings-narrow; build/INDEX.md lists them.
TAB is emoji, stats, settings or setup.
Set BLOOD to use a specific compiler.
EOF
}

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$ROOT"

BUILD="$ROOT/build"
DEV_CONFIG="$BUILD/dev-config"
APP_ID="com.tyler.plasmoji"
OS=$(uname -s)

fail() {
    echo "error: $*" >&2
    exit 1
}

need_macos() {
    [ "$OS" = Darwin ] || fail "'$1' needs macOS (this is $OS)"
}

check_tab() {
    case "$1" in
        emoji | stats | settings | setup) ;;
        *) fail "unknown tab '$1': use emoji, stats, settings or setup" ;;
    esac
}

# step LABEL COMMAND...: one line with the time when it works, the whole
# output when it fails or warns.
step() {
    local label=$1 log seconds TIMEFORMAT=%1R
    shift
    log=$(mktemp "${TMPDIR:-/tmp}/plasmoji-tool.XXXXXX")
    if seconds=$({ time "$@" >"$log" 2>&1; } 2>&1); then
        printf 'ok    %-28s %6ss\n' "$label" "$seconds"
        if grep -qi 'warning' "$log"; then
            cat "$log"
        fi
        rm -f "$log"
    else
        printf 'FAIL  %-28s %6ss\n' "$label" "$seconds" >&2
        cat "$log" >&2
        rm -f "$log"
        return 1
    fi
}

# wait_all PID...: fail if any of them failed, after all have finished.
wait_all() {
    local pid failed=0
    for pid in "$@"; do
        wait "$pid" || failed=1
    done
    return "$failed"
}

# --- Blood -------------------------------------------------------------

pinned_blood() {
    sed -n 's/.*toolchain:[[:space:]]*"\([0-9.]*\)".*/\1/p' workspace.blood
}

find_blood() {
    if [ -z "${BLOOD:-}" ]; then
        BLOOD=$(command -v blood || true)
        [ -n "$BLOOD" ] || BLOOD="$HOME/.blood/bin/blood"
    fi
    [ -x "$BLOOD" ] || fail "blood not found: install it (https://github.com/anomalyco/blood), put it on PATH, or set BLOOD"
    local pin
    pin=$(pinned_blood)
    [ -n "$pin" ] || fail "no toolchain pin found in workspace.blood"
    if [[ "$("$BLOOD" toolchain list)" != *"$pin"* ]]; then
        step "install blood $pin" "$BLOOD" toolchain install "$pin"
    fi
}

app_version() {
    sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' core/version.blood
}

# blood wants a literal version in each manifest, so check they agree.
versions_agree() {
    local version file
    version=$(app_version)
    for file in app core browse; do
        grep -qF "version: \"$version\"" "$file/package.blood" || {
            echo "$file/package.blood does not say $version, as core/version.blood does"
            return 1
        }
    done
}

# Typecheck alone first: two blood commands started together right after
# an edit can fail with "source was superseded by a newer owner".
typecheck() {
    step "check" "$BLOOD" check
}

# build_binaries --dev|--release: both programs into build/dev or build/release.
build_binaries() {
    local out="$BUILD/${1#--}" pids
    mkdir -p "$out"
    step "build daemon (${1#--})" "$BLOOD" build "$1" plasmoji.main -o "$out/plasmoji" &
    pids=$!
    step "build window (${1#--})" "$BLOOD" build "$1" plasmoji_browse.main -o "$out/plasmoji-browse" &
    wait_all "$pids" $!
}

# --- App bundle --------------------------------------------------------

# Ad-hoc signatures normally identify an app by its code hash, which
# changes on every build and takes the Accessibility grant with it. An
# explicit requirement on the identifier stays true across builds and
# needs no certificate.
sign_app() {
    local app=$1 id=$2
    codesign --force --sign - --identifier "$id.browse" \
        -r="designated => identifier \"$id.browse\"" \
        "$app/Contents/MacOS/plasmoji-browse" &&
        codesign --force --sign - --identifier "$id" \
            -r="designated => identifier \"$id\"" "$app" &&
        verify_app "$app" "$id"
}

verify_app() {
    codesign --verify --strict --deep -R="identifier \"$2\"" "$1"
}

assemble_app() {
    local bin=$1 app=$2 id=$3 name=$4 plist="$2/Contents/Info.plist"
    rm -rf "$app" &&
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" &&
        cp "$bin/plasmoji" "$bin/plasmoji-browse" "$app/Contents/MacOS/" &&
        cp assets/Plasmoji.icns assets/menubar-drop.png "assets/menubar-drop@2x.png" \
            "$app/Contents/Resources/" &&
        cp macos/Info.plist "$plist" &&
        plutil -replace CFBundleIdentifier -string "$id" "$plist" &&
        plutil -replace CFBundleName -string "$name" "$plist" &&
        plutil -replace CFBundleDisplayName -string "$name" "$plist" &&
        plutil -replace CFBundleShortVersionString -string "$(app_version)" "$plist" &&
        sign_app "$app" "$id"
}

build_release_app() {
    find_blood
    typecheck
    build_binaries --release
    step "assemble and sign" assemble_app "$BUILD/release" "$BUILD/Plasmoji.app" "$APP_ID" "Plasmoji"
}

# --- Processes ---------------------------------------------------------

# Only processes started from this folder: a plasmoji running from
# anywhere else is not ours to stop.
pids_from() {
    ps -axo pid=,args= | while read -r pid args; do
        case "$args" in
            "$1"/*) echo "$pid" ;;
        esac
    done
}

stop_from() {
    local pids tries=0
    pids=$(pids_from "$1")
    [ -n "$pids" ] || return 0
    # shellcheck disable=SC2086 # one word per pid
    kill -TERM $pids 2>/dev/null || true
    while [ $tries -lt 20 ]; do
        pids=$(pids_from "$1")
        [ -n "$pids" ] || return 0
        sleep 0.1
        tries=$((tries + 1))
    done
    # shellcheck disable=SC2086
    kill -KILL $pids 2>/dev/null || true
}

# --- Dev settings ------------------------------------------------------

# ; as the trigger, so the dev app and the installed one never both answer.
seed_dev_config() {
    mkdir -p "$1"
    [ -e "$1/config.txt" ] || echo "trigger = ;" >"$1/config.txt"
    [ -e "$1/onboarded" ] || : >"$1/onboarded"
}

open_on_tab() {
    echo "$1" >"$DEV_CONFIG/tab-request.txt"
}

# --- Commands ----------------------------------------------------------

# Records how a layer went, for build/INDEX.md.
report() {
    mkdir -p "$BUILD/results"
    echo "$2" >"$BUILD/results/$1"
    [ "$2" = "did not finish" ] || write_index
}

cmd_check() {
    report check "did not finish"
    find_blood
    step "versions agree" versions_agree
    typecheck
    local lint
    step "lint" "$BLOOD" lint --dead &
    lint=$!
    step "test" "$BLOOD" test &
    if ! wait_all "$lint" $!; then
        report check FAILED
        return 1
    fi
    report check ok
}

# --- Verification ------------------------------------------------------

EXPECTED="browse/verify/expected"
SKIPPED=77

build_native() {
    "${CC:-clang}" -std=c23 -fobjc-arc -Wall -Wextra -Werror -framework AppKit \
        -framework ApplicationServices -framework Carbon "app/verify/$1.m" -o "$BUILD/dev/plasmoji-$1"
}

# Every scenario as NAME<tab>ABOUT, the window's first.
list_shots() {
    "$BUILD/dev/plasmoji-verify" list
    [ "$OS" != Darwin ] || "$BUILD/dev/plasmoji-popup" list
}

# render_shots NAME...: PNG and description of each, in four processes.
# The state folder is relative because the Setup tab shows its path. The
# stubs come first on PATH, so no click reaches the user's clipboard or
# System Settings.
render_shots() {
    local shots="$BUILD/shots" name shard pids="" i=0
    local window=("" "" "" "") popup=()
    for name in "$@"; do
        case "$name" in
            popup*) popup+=("$name") ;;
            *)
                window[i % 4]+=" $name"
                i=$((i + 1))
                ;;
        esac
    done
    rm -rf "$shots/work/state"
    mkdir -p "$shots/work/state" "$shots/work/stubs"
    # shellcheck disable=SC2016 # the stub expands it
    for name in pbcopy open wl-copy xclip xsel; do
        printf '#!/bin/sh\n[ "${0##*/}" = open ] || cat >/dev/null\n' >"$shots/work/stubs/$name"
        chmod +x "$shots/work/stubs/$name"
    done
    for shard in "${window[@]}"; do
        [ -n "$shard" ] || continue
        # shellcheck disable=SC2086 # one word per scenario
        PLASMOJI_CONFIG_DIR="$shots/work/state" PLASMOJI_SHOTS=build/shots \
            PLASMOJI_STUBS="$shots/work/stubs" PATH="$shots/work/stubs:$PATH" \
            "$BUILD/dev/plasmoji-verify" $shard &
        pids="$pids $!"
    done
    if [ ${#popup[@]} -gt 0 ]; then
        PLASMOJI_SHOTS="$shots" "$BUILD/dev/plasmoji-popup" "${popup[@]}" &
        pids="$pids $!"
    fi
    # shellcheck disable=SC2086
    wait_all $pids
}

# compare_shot ACCEPT NAME: prints ok, changed, new or pixels. Keeps the
# last accepted picture, so a change comes with a before and an after.
compare_shot() {
    local shots="$BUILD/shots" result=ok
    local last="$shots/work/accepted/$2.png"
    if [ ! -e "$EXPECTED/$2.txt" ]; then
        result=new
    elif ! cmp -s "$EXPECTED/$2.txt" "$shots/$2.txt"; then
        result=changed
    elif [ -e "$last" ] && ! cmp -s "$last" "$shots/$2.png"; then
        result=pixels
    fi
    if [ $result != ok ] && [ -e "$last" ]; then
        cp "$last" "$shots/before/$2.png"
    fi
    if [ "$1" = 1 ]; then
        cp "$shots/$2.txt" "$EXPECTED/$2.txt"
    fi
    if [ "$1" = 1 ] || [ $result = ok ] || [ $result = pixels ]; then
        cp "$shots/$2.png" "$last"
    fi
    echo $result
}

show_difference() {
    local shots="$BUILD/shots"
    echo "      before: $([ -e "$shots/before/$2.png" ] && echo "$shots/before/$2.png" || echo "no earlier picture in build/")"
    echo "      after:  $shots/$2.png"
    if [ "$1" = changed ]; then
        diff -U0 "$EXPECTED/$2.txt" "$shots/$2.txt" | sed -n '3,14s/^/      /p' || true
    fi
}

cmd_shots() {
    local accept=0 shots="$BUILD/shots" all names name result status=0
    if [ "${1:-}" = --accept ]; then
        accept=1
        shift
    fi
    report shots "did not finish"
    find_blood
    typecheck
    mkdir -p "$BUILD/dev" "$EXPECTED"
    step "build shots" "$BLOOD" build --dev plasmoji_browse.verify.main -o "$BUILD/dev/plasmoji-verify" &
    local pids=$!
    if [ "$OS" = Darwin ]; then
        step "build popup shots" build_native popup &
        pids="$pids $!"
    fi
    # shellcheck disable=SC2086 # one word per pid
    wait_all $pids

    all=$(list_shots | cut -f1)
    if [ $# -gt 0 ]; then
        for name in "$@"; do
            grep -qx -- "$name" <<<"$all" || fail "no scenario '$name'; there are: $(tr '\n' ' ' <<<"$all")"
        done
        names="$*"
    else
        names=$all
        for name in "$EXPECTED"/*.txt; do
            [ -e "$name" ] || continue
            name=$(basename "$name" .txt)
            if ! grep -qx -- "$name" <<<"$all"; then
                [ $accept = 1 ] && rm "$EXPECTED/$name.txt" && continue
                echo "FAIL  $EXPECTED/$name.txt has no scenario any more (--accept removes it)" >&2
                status=1
            fi
        done
        rm -f "$shots"/*.png "$shots"/*.txt
    fi
    rm -rf "$shots/before"
    mkdir -p "$shots/before" "$shots/work/accepted"
    # shellcheck disable=SC2086 # one word per scenario
    step "draw $(wc -w <<<"$names" | tr -d ' ') scenarios" render_shots $names

    for name in $names; do
        result=$(compare_shot $accept "$name")
        echo "$result" >"$shots/work/$name.result"
        case "$result" in
            ok) ;;
            pixels)
                echo "note  $name has the same description but looks different"
                show_difference pixels "$name"
                ;;
            *)
                if [ $accept = 1 ]; then
                    echo "ok    $name accepted ($result)"
                else
                    echo "FAIL  $name: $result" >&2
                    status=1
                fi
                show_difference "$result" "$name"
                ;;
        esac
        if grep -q '^wrapped_label:' "$shots/$name.txt" 2>/dev/null; then
            echo "FAIL  $name: one-line label wrapped (see $shots/$name.txt)" >&2
            grep '^wrapped_label:' "$shots/$name.txt" | sed 's/^/      /' >&2
            status=1
        fi
    done
    if [ $status = 0 ]; then
        report shots ok
        echo "ok    every description matches $EXPECTED"
    else
        report shots FAILED
        echo "If a change is meant, run ./tool shots --accept [NAME...] and commit $EXPECTED." >&2
    fi
    return $status
}

E2E_GROUPS="typing inserting settings refusal"

cmd_e2e() {
    need_macos e2e
    report e2e "did not finish"
    find_blood
    typecheck
    mkdir -p "$BUILD/dev"
    step "build daemon (dev)" "$BLOOD" build --dev plasmoji.main -o "$BUILD/dev/plasmoji" &
    local daemon=$! group pids="" pid status=0 code
    step "build e2e" build_native e2e &
    wait_all "$daemon" $!

    # Its own copy, so that every process of this run can be recognised.
    local dir="$BUILD/e2e"
    stop_from "$dir"
    rm -rf "$dir"
    mkdir -p "$dir"
    cp "$BUILD/dev/plasmoji" "$BUILD/dev/plasmoji-e2e" "$dir/"
    trap 'stop_from "$BUILD/e2e"' EXIT
    trap 'exit 130' INT TERM
    for group in $E2E_GROUPS; do
        mkdir -p "$dir/$group"
        "$dir/plasmoji-e2e" "$dir/plasmoji" "$dir/$group" "$group" >"$dir/$group.txt" 2>&1 &
        pids="$pids $!"
    done
    for pid in $pids; do
        code=0
        wait "$pid" || code=$?
        if [ $code = $SKIPPED ]; then
            [ $status != 0 ] || status=$SKIPPED
        elif [ $code != 0 ]; then
            status=1
        fi
    done
    for group in $E2E_GROUPS; do
        sed "s/^/      /" "$dir/$group.txt"
    done
    if [ -n "$(pids_from "$dir")" ]; then
        echo "FAIL  processes were left running: $(pids_from "$dir" | tr '\n' ' ')" >&2
        status=1
    fi
    case $status in
        0) report e2e ok ;;
        "$SKIPPED")
            report e2e "SKIPPED: $(sed -n 's/^SKIPPED  //p' "$dir"/*.txt | head -1)"
            echo "SKIPPED  e2e did not run in full, so this is not a pass" >&2
            ;;
        *) report e2e FAILED ;;
    esac
    return $status
}

# Runs the layers at the same time, and all of them even when one fails:
# the pictures help to see why.
cmd_verify() {
    local status=0 code layer pid pids="" started=$SECONDS logs="$BUILD/results/logs"
    local layers="check shots"
    [ "$OS" != Darwin ] || layers="$layers e2e"
    find_blood
    typecheck # first and alone, see there
    rm -rf "$BUILD/results"
    mkdir -p "$logs"
    for layer in $layers; do
        "$ROOT/tool" "$layer" >"$logs/$layer.txt" 2>&1 &
        pids="$pids $!"
    done
    for layer in $layers; do
        pids="${pids# }"
        pid=${pids%% *}
        pids=${pids#"$pid"}
        code=0
        wait "$pid" || code=$?
        echo
        echo "$layer"
        cat "$logs/$layer.txt"
        if [ $code = $SKIPPED ]; then
            [ $status != 0 ] || status=$SKIPPED
        elif [ $code != 0 ]; then
            status=1
        fi
    done
    write_index
    echo
    case $status in
        0) echo "ok    verified in $((SECONDS - started)) s" ;;
        "$SKIPPED") echo "SKIPPED  part of the gate did not run" ;;
        *) echo "FAIL  not verified" ;;
    esac
    echo "      look at $BUILD/INDEX.md"
    return $status
}

# Every lint finding once, with its scenarios. Position and size are left
# out of the comparison: the same button moves with the window.
write_findings() {
    awk '
        FNR == 1 { name = FILENAME; sub(/.*\//, "", name); sub(/\.txt$/, "", name); lint = 0 }
        lint && $0 != "" && $0 != "nothing found" {
            key = $0
            gsub(/ -?[0-9.]+,-?[0-9.]+ [0-9.]+x[0-9.]+/, "", key)
            sub(/ \([^()]*limit[^()]*\)$/, "", key)
            if (!(key in where)) { order[++n] = key; where[key] = name }
            else if (last[key] != name) where[key] = where[key] ", " name
            last[key] = name
        }
        $0 == "lint" { lint = 1 }
        END { for (i = 1; i <= n; i++) print order[i] "\n    in " where[order[i]] }
    ' "$BUILD"/shots/*.txt >"$BUILD/findings.txt.$$"
    mv "$BUILD/findings.txt.$$" "$BUILD/findings.txt"
}

write_index() {
    local shots="$BUILD/shots" layer file
    {
        echo "# What \`./tool verify\` left here"
        echo
        echo "Commit $(git rev-parse --short HEAD)$([ -z "$(git status --porcelain)" ] || echo " with uncommitted changes")."
        echo
        for layer in check shots e2e; do
            [ ! -e "$BUILD/results/$layer" ] ||
                echo "- \`./tool $layer\`: $(cat "$BUILD/results/$layer") ($(date -r "$BUILD/results/$layer" '+%Y-%m-%d %H:%M'))"
        done
        if ls "$shots"/*.txt >/dev/null 2>&1; then
            write_findings
            cat <<'EOF'

- [findings.txt](findings.txt): every lint finding, once, with the scenarios it is in
- `shots/NAME.png`: the picture, at twice the size in points
- `shots/NAME.txt`: its accessibility tree with positions, fonts and colors, then its lint findings.
  Parentheses mark what is drawn but not in the accessibility tree
- `shots/before/NAME.png`: the picture before the change, for scenarios that changed

## Scenarios

| Picture | Description | Shows | Findings | Compared |
|---|---|---|---|---|
EOF
            awk -v results="$shots/work" '
                function row() {
                    if (name == "") return
                    result = "not yet"
                    getline result <(results "/" name ".result")
                    printf "| [%s.png](shots/%s.png) | [text](shots/%s.txt) | %s | %d | %s |\n", name, name, name, about, found, result
                }
                FNR == 1 {
                    row()
                    name = about = $0
                    sub(/: .*/, "", name)
                    sub(/^[^:]*: /, "", about)
                    found = lint = 0
                }
                lint && /: / { found++ }
                $0 == "lint" { lint = 1 }
                END { row() }
            ' "$shots"/*.txt
        fi
        if ls "$BUILD/e2e"/*.txt >/dev/null 2>&1; then
            echo
            echo "## Typing at the real daemon"
            for file in "$BUILD/e2e"/*.txt; do
                echo
                echo "\`e2e/$(basename "$file")\`"
                echo
                echo '```'
                cat "$file"
                echo '```'
            done
        fi
    } >"$BUILD/INDEX.md.$$"
    mv "$BUILD/INDEX.md.$$" "$BUILD/INDEX.md" # `verify` runs layers side by side
}

render_tab() {
    local tab=$1 dir="$BUILD/preview" config="$BUILD/preview/config-$1"
    seed_dev_config "$config"
    echo "$tab" >"$config/tab-request.txt"
    # Without --frames it never exits.
    PLASMOJI_CONFIG_DIR="$config" "$BUILD/dev/plasmoji-browse" \
        --headless-render "$dir/$tab.new.png" --frames 2 &&
        [ -s "$dir/$tab.new.png" ]
}

render_tabs() {
    local tab pids="" dir="$BUILD/preview"
    for tab in emoji stats settings setup; do
        render_tab "$tab" &
        pids="$pids $!"
    done
    # shellcheck disable=SC2086 # one word per pid
    wait_all $pids || return 1
    for tab in emoji stats settings setup; do
        cmp -s "$dir/$tab.new.png" "$dir/$tab.png" || echo "$dir/$tab.png" >>"$dir/changed"
        mv "$dir/$tab.new.png" "$dir/$tab.png"
    done
}

# One turn of `watch`, run by watchexec: on_save render | on_save window TAB
on_save() {
    find_blood
    echo
    typecheck
    mkdir -p "$BUILD/dev" "$BUILD/preview"
    step "build window (dev)" "$BLOOD" build --dev plasmoji_browse.main -o "$BUILD/dev/plasmoji-browse"
    if [ "$1" = window ]; then
        seed_dev_config "$DEV_CONFIG"
        open_on_tab "$2"
        stop_from "$BUILD/watch"
        mkdir -p "$BUILD/watch"
        rm -f "$BUILD/watch/plasmoji-browse"
        cp "$BUILD/dev/plasmoji-browse" "$BUILD/watch/plasmoji-browse"
        PLASMOJI_CONFIG_DIR="$DEV_CONFIG" nohup "$BUILD/watch/plasmoji-browse" \
            >"$BUILD/watch/log" 2>&1 </dev/null &
        echo "window relaunched"
    else
        rm -f "$BUILD/preview/changed"
        step "render tabs" render_tabs
        if [ -e "$BUILD/preview/changed" ]; then
            sed 's/^/changed: /' "$BUILD/preview/changed"
        else
            echo "no tab changed"
        fi
    fi
}

cmd_watch() {
    local mode=render tab=emoji
    if [ "${1:-}" = --window ]; then
        mode=window
        shift
        tab=${1:-emoji}
    elif [ $# -gt 0 ]; then
        fail "a tab needs --window; without it, watch renders every tab"
    fi
    check_tab "$tab"
    command -v watchexec >/dev/null || fail "watchexec not found: mise use -g watchexec, or brew install watchexec"
    trap 'stop_from "$BUILD/watch"' EXIT
    trap 'exit 130' INT TERM
    # No wrapping: the relaunched window must outlive the turn that started it.
    watchexec --quiet --shell=none --wrap-process=none --on-busy-update=queue \
        -w app -w browse -w core -e blood,m,c,h \
        -- "$ROOT/tool" _on_save "$mode" "$tab" &
    WATCH_PID=$!
    trap 'kill "$WATCH_PID" 2>/dev/null || true; stop_from "$BUILD/watch"' EXIT
    wait "$WATCH_PID"
}

cmd_run() {
    local tab=${1:-emoji} bin="$BUILD/dev" status=0
    check_tab "$tab"
    # The daemon inherits this terminal's Accessibility grant, so an
    # unattended one would read everything the user types.
    if [ ! -t 0 ] && [ -z "${PLASMOJI_TARGET_PID+set}" ]; then
        fail "run watches the whole keyboard, so it needs a person at a terminal; set PLASMOJI_TARGET_PID to confine it to one process"
    fi
    find_blood
    typecheck
    build_binaries --dev
    if [ "$OS" = Darwin ]; then
        local app="$BUILD/Plasmoji Dev.app"
        bin="$app/Contents/MacOS"
        stop_from "$app"
        step "assemble and sign" assemble_app "$BUILD/dev" "$app" "$APP_ID.dev" "Plasmoji Dev"
    fi
    seed_dev_config "$DEV_CONFIG"
    open_on_tab "$tab"
    RUN_BIN=$bin
    trap 'stop_from "$RUN_BIN"; rm -f "$DEV_CONFIG/status.txt"' EXIT
    trap 'exit 130' INT TERM
    export PLASMOJI_CONFIG_DIR="$DEV_CONFIG"
    "$bin/plasmoji" &
    local daemon=$!
    "$bin/plasmoji-browse" &
    echo "Plasmoji Dev is running. Its settings are in $DEV_CONFIG. Ctrl-C stops it."
    wait "$daemon" || status=$?
    return "$status"
}

cmd_install() {
    if [ "$OS" = Darwin ]; then
        install_macos "$@"
    else
        install_linux "$@"
    fi
}

install_macos() {
    local launch=1
    case "${1:-}" in
        "") ;;
        --no-launch) launch=0 ;;
        *) fail "unknown option '$1'" ;;
    esac
    local dir=${PLASMOJI_INSTALL_DIR:-/Applications}
    [ -d "$dir" ] || fail "$dir is not a folder"
    dir=$(cd "$dir" && pwd)
    local app="$dir/Plasmoji.app" new="$dir/.Plasmoji.app.new" old="$dir/.Plasmoji.app.old"
    [ ! -e "$old" ] || fail "$old is left from an interrupted install; move it back to $app or delete it"

    build_release_app
    rm -rf "$new"
    if ! step "copy to $dir" ditto "$BUILD/Plasmoji.app" "$new" ||
        ! step "verify the copy" verify_app "$new" "$APP_ID"; then
        rm -rf "$new"
        fail "nothing was replaced"
    fi

    stop_from "$app"
    trap '' INT TERM # the app is missing between the two renames
    if [ -e "$app" ] && ! mv "$app" "$old"; then
        rm -rf "$new"
        [ $launch = 0 ] || open "$app"
        fail "could not move the old app aside; nothing was replaced"
    fi
    if ! mv "$new" "$app"; then
        [ ! -e "$old" ] || mv "$old" "$app"
        rm -rf "$new"
        [ $launch = 0 ] || [ ! -e "$app" ] || open "$app"
        fail "could not move the new app into place; the old one was put back"
    fi
    trap - INT TERM
    echo "ok    installed $app"
    if [ -e "$old" ]; then
        rm -rf "$BUILD/previous.app"
        mv "$old" "$BUILD/previous.app"
        echo "      the old app is in $BUILD/previous.app"
    fi
    [ $launch = 0 ] || launch_installed "$app"
}

# The daemon writes status.txt when it starts and every 2 seconds after.
launch_installed() {
    local status="$HOME/Library/Application Support/Plasmoji/status.txt" launched tries=0
    launched=$(mktemp "${TMPDIR:-/tmp}/plasmoji-tool.XXXXXX")
    open "$1"
    while [ $tries -lt 50 ]; do
        if [ "$status" -nt "$launched" ]; then
            break
        fi
        sleep 0.2
        tries=$((tries + 1))
    done
    rm -f "$launched"
    [ $tries -lt 50 ] || fail "Plasmoji was installed but did not report in within 10 s"
    if grep -q '^accessibility=granted$' "$status"; then
        echo "ok    running, watching for shortcodes"
        return
    fi
    cat <<EOF
ok    running, but waiting for Accessibility permission

In System Settings > Privacy & Security > Accessibility, select Plasmoji,
click -, then click +, choose $1 and turn it on.
Later installs keep the same signing requirement.
EOF
}

# Not built or tested on Linux since it was ported from build-linux.sh.
install_linux() {
    local autostart=0
    case "${1:-}" in
        "") ;;
        --autostart) autostart=1 ;;
        *) fail "unknown option '$1'" ;;
    esac
    echo 'int main(void){return 0;}' | "${CC:-cc}" -x c - -o /dev/null -lX11 ||
        fail "cannot link -lX11: install libx11-dev (Debian, Ubuntu), libX11-devel (Fedora) or libx11 (Arch)"
    if command -v ldconfig >/dev/null && [[ "$(ldconfig -p)" != *libXtst.so.6* ]]; then
        echo "warning: libXtst.so.6 not found, and the daemon needs it: install libxtst6 (Debian, Ubuntu), libXtst (Fedora) or libxtst (Arch)" >&2
    fi
    find_blood
    typecheck
    build_binaries --release

    local bin="$HOME/.local/bin" share="$HOME/.local/share"
    local entry="$share/applications/plasmoji.desktop" icons="$share/icons/hicolor/256x256/apps"
    mkdir -p "$bin" "$share/applications" "$icons"
    install -m 0755 "$BUILD/release/plasmoji" "$BUILD/release/plasmoji-browse" "$bin/"
    install -m 0644 assets/icon-256.png "$icons/plasmoji.png"
    # Desktop sessions do not always have ~/.local/bin on PATH.
    sed "s|^Exec=plasmoji$|Exec=$bin/plasmoji|" linux/plasmoji.desktop >"$entry"
    chmod 0644 "$entry"
    echo "ok    installed plasmoji and plasmoji-browse in $bin"
    if [ $autostart = 1 ]; then
        local autostart_dir="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
        mkdir -p "$autostart_dir"
        cp "$entry" "$autostart_dir/"
        echo "ok    starts at login"
    fi
    case ":$PATH:" in
        *":$bin:"*) ;;
        *) echo "note: $bin is not on your PATH" ;;
    esac
    echo "X11: run 'plasmoji'. Wayland: bind '$bin/plasmoji-browse' to a hotkey (linux/README-linux.md)."
}

make_dmg() {
    local staging="$BUILD/dmg"
    rm -rf "$staging" &&
        mkdir -p "$staging" &&
        ditto "$BUILD/Plasmoji.app" "$staging/Plasmoji.app" &&
        ln -s /Applications "$staging/Applications" &&
        hdiutil create -volname Plasmoji -srcfolder "$staging" -ov -format UDZO "$BUILD/Plasmoji.dmg" &&
        rm -rf "$staging"
}

cmd_dmg() {
    need_macos dmg
    build_release_app
    step "disk image" make_dmg
    echo "      $BUILD/Plasmoji.dmg"
}

cmd_blood() {
    find_blood
    local from to
    from=$(pinned_blood)
    if [ $# -gt 0 ]; then
        to=$1
        step "install blood $to" "$BLOOD" toolchain install "$to"
    else
        step "install the latest blood" "$BLOOD" update
        to=$("$BLOOD" toolchain list | sed -n 's/^\*[[:space:]]*\([0-9.]*\).*/\1/p')
        [ -n "$to" ] || fail "could not tell which Blood version is the latest"
    fi
    if [ "$from" = "$to" ]; then
        echo "already on Blood $to"
        return
    fi
    export BLOOD_TOOLCHAIN=$to
    step "update packages" "$BLOOD" pkg update
    step "rewrite $from to $to" "$BLOOD" rewrite --to "$to" --from "$from" --apply --allow-dirty
    step "lock packages" "$BLOOD" pkg update
    step "fetch packages" "$BLOOD" pkg fetch
    cat <<EOF
The pin has moved. If the checks fail, see $HOME/.blood/toolchains/v$to/share/migrations,
or revert workspace.blood and package.lock.
EOF
    cmd_check
}

cmd_gen() {
    case "${1:-}" in
        "")
            python3 scripts/gen_data.py
            python3 scripts/gen_icons.py
            ;;
        data | icons) python3 "scripts/gen_$1.py" ;;
        menubar) python3 scripts/gen_menubar_icon.py ;; # needs Pillow
        *) fail "gen takes data, icons or menubar" ;;
    esac
}

command=${1:-help}
[ $# -eq 0 ] || shift
case "$command" in
    verify | check | shots | e2e | watch | run | install | dmg | blood | gen) "cmd_$command" "$@" ;;
    _on_save) on_save "$@" ;;
    help | -h | --help) usage ;;
    *)
        usage >&2
        exit 2
        ;;
esac
