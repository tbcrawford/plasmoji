#!/usr/bin/env bash
# Tests how `./tool install` replaces Plasmoji, the earlier name, in temporary
# folders. The build and the signature are stand-ins; nothing real is touched.
set -euo pipefail

work=$(cd "$(mktemp -d)" && pwd -P)
# shellcheck source=tool
source "$(dirname "$0")/../tool"
BUILD="$work/build"
export HOME="$work/home"
unset XDG_CONFIG_HOME
trap 'stop_from "$work/apps"; rm -rf "$work"' EXIT

problem() {
    echo "FAIL  $*" >&2
    cat "$work/output" >&2
    exit 1
}

find_blood() { :; }
typecheck() { :; }
build_binaries() { :; }

test_macos() {
    local apps="$work/apps" old_pid
    verified=0
    build_release_app() {
        mkdir -p "$BUILD/Shortcode.app"
        echo new >"$BUILD/Shortcode.app/mark"
    }
    verify_app() { return "$verified"; }
    install_into() {
        (SHORTCODE_INSTALL_DIR="$apps" install_macos --no-launch) >"$work/output" 2>&1
    }
    # Its daemon, as a program that only sleeps.
    mkdir -p "$apps/Plasmoji.app/Contents/MacOS"
    echo old >"$apps/Plasmoji.app/mark"
    printf '#include <unistd.h>\nint main(void) { sleep(60); return 0; }\n' |
        "${CC:-clang}" -x c - -o "$apps/Plasmoji.app/Contents/MacOS/plasmoji"
    "$apps/Plasmoji.app/Contents/MacOS/plasmoji" &
    old_pid=$!
    disown

    verified=1
    ! install_into || problem "an app that fails verification was installed"
    [ -e "$apps/Plasmoji.app/mark" ] || problem "Plasmoji was moved for an app that failed verification"
    [ ! -e "$apps/Shortcode.app" ] || problem "an unverified app was left behind"
    kill -0 "$old_pid" 2>/dev/null || problem "Plasmoji was stopped for an app that failed verification"

    verified=0
    install_into || problem "install failed"
    [ "$(cat "$apps/Shortcode.app/mark")" = new ] || problem "Shortcode is not installed"
    [ ! -e "$apps/Plasmoji.app" ] || problem "Plasmoji is still there"
    [ "$(cat "$BUILD/previous-plasmoji.app/mark")" = old ] || problem "Plasmoji was not kept in build/"
    [ -z "$(pids_from "$apps/Plasmoji.app")" ] || problem "Plasmoji still runs"

    install_into || problem "the second install failed"
    [ -e "$BUILD/previous.app/mark" ] || problem "the replaced Shortcode was not kept"
    [ "$(cat "$BUILD/previous-plasmoji.app/mark")" = old ] || problem "the second install lost Plasmoji"
}

test_linux() {
    local prefix="$HOME/.local" autostart="$HOME/.config/autostart"
    mkdir -p "$BUILD/release" "$prefix/bin" "$prefix/share/applications" "$autostart" "$HOME/.config/plasmoji" \
        "$prefix/share/icons/hicolor/256x256/apps" "$prefix/share/doc/plasmoji"
    echo new | tee "$BUILD/release/shortcode" >"$BUILD/release/shortcode-browse"
    touch "$prefix/bin/plasmoji" "$prefix/bin/plasmoji-browse" "$prefix/bin/other" \
        "$prefix/share/applications/plasmoji.desktop" "$autostart/plasmoji.desktop" \
        "$prefix/share/icons/hicolor/256x256/apps/plasmoji.png" "$prefix/share/doc/plasmoji/README-linux.md" \
        "$HOME/.config/plasmoji/config.txt"
    CC=true install_linux >"$work/output" 2>&1 || problem "the Linux install failed"
    [ -x "$prefix/bin/shortcode" ] && [ -x "$prefix/bin/shortcode-browse" ] || problem "the programs are not installed"
    grep -qx "Exec=$prefix/bin/shortcode" "$prefix/share/applications/shortcode.desktop" ||
        problem "the desktop entry does not start the program"
    [ -e "$autostart/shortcode.desktop" ] || problem "it no longer starts at login"
    [ "$(find "$HOME" -name '*plasmoji*')" = "$HOME/.config/plasmoji" ] || problem "parts of Plasmoji are left, or its settings are gone"
    [ -e "$HOME/.config/plasmoji/config.txt" ] && [ -e "$prefix/bin/other" ] || problem "too much was removed"

    rm "$autostart/shortcode.desktop"
    CC=true install_linux >"$work/output" 2>&1 || problem "the second Linux install failed"
    [ ! -e "$autostart/shortcode.desktop" ] || problem "it starts at login without being asked to"
}

: >"$work/output"
[ "$OS" != Darwin ] || test_macos
test_linux
echo "ok    install"
