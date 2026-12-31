#!/bin/bash
# Types at the real daemon on a private, invisible X display, into an xterm
# whose shell is `cat`. Usage: e2e-x11.sh DAEMON DIR. Exits 77 when a program
# it needs is missing. `./tool e2e` runs it on Linux.
set -uo pipefail

daemon=$1 dir=$2 failed=0 passed=0 lines=0 pids=""

for program in Xvfb xterm xdotool; do
    if ! command -v "$program" >/dev/null; then
        echo "SKIPPED  $program is not installed"
        exit 77
    fi
done

stop() {
    # shellcheck disable=SC2086 # one word per pid
    [ -z "$pids" ] || kill $pids 2>/dev/null
}
trap stop EXIT

# until_true COMMAND...: retry for about 3 seconds.
until_true() {
    local tries=0
    until "$@" >/dev/null 2>&1; do
        tries=$((tries + 1))
        [ $tries -lt 60 ] || return 1
        sleep 0.05
    done
}

# expect ABOUT WANT: end the line, and compare what the app got.
expect() {
    local got
    xdotool key Return
    lines=$((lines + 1))
    until_true test_lines
    got=$(sed -n "${lines}p" "$dir/typed.txt")
    if [ "$got" = "$2" ]; then
        echo "pass  $1: gave $got"
        passed=$((passed + 1))
    else
        echo "FAIL  $1: gave '$got', not '$2'"
        failed=$((failed + 1))
    fi
}

test_lines() { [ "$(wc -l <"$dir/typed.txt")" -ge $lines ]; }
popup_shows() { [ -n "$(xdotool search --onlyvisible --name '^Shortcode$')" ]; }
popup_gone() { ! popup_shows; }
type_text() { xdotool type --delay 40 "$1"; }
# The daemon types a moment after the key that chose the emoji.
chosen() { until_true popup_gone && sleep 0.4; }
query() {
    type_text "$1"
    until_true popup_shows || { echo "FAIL  no popup for $1"; failed=$((failed + 1)); }
}

mkdir -p "$dir/config"
printf 'trigger = :\n' >"$dir/config/config.txt"
: >"$dir/config/onboarded"
: >"$dir/typed.txt"

mkfifo "$dir/display"
Xvfb -displayfd 3 -screen 0 800x600x24 3>"$dir/display" 2>"$dir/xvfb.log" &
pids="$!"
read -r -t 10 number <"$dir/display" || { echo "FAIL  Xvfb did not start"; exit 1; }
export DISPLAY=":$number"
unset WAYLAND_DISPLAY SHORTCODE_TARGET_PID

LC_ALL=C.UTF-8 TYPED="$dir/typed.txt" xterm -u8 -e sh -c 'exec cat >"$TYPED"' 2>"$dir/xterm.log" &
pids="$pids $!"
until_true xdotool search --onlyvisible --class xterm || { echo "FAIL  xterm did not start"; exit 1; }
# Without a window manager the focus follows the pointer.
xdotool mousemove 100 100

SHORTCODE_CONFIG_DIR="$dir/config" SHORTCODE_BROWSE=/bin/false "$daemon" >"$dir/daemon.log" 2>&1 &
watcher=$!
pids="$pids $watcher"
if ! until_true grep -q '^accessibility=granted$' "$dir/config/status.txt"; then
    echo "FAIL  the daemon did not start watching: $(cat "$dir/daemon.log")"
    exit 1
fi

query ':tad'
type_text 'a:'
chosen
expect "the closing trigger, :tada:" '🎉'

type_text 'hi '
query ':smi'
xdotool key Down
xdotool key Return
chosen
type_text ' you'
expect "Down, Enter: hi :smi↓↵ you" 'hi 😏 you'

query ':rocke'
xdotool key Tab
chosen
expect "Tab, :rocke⇥" '🚀'

query ':smi'
xdotool key Escape
until_true popup_gone
expect "after Escape, Enter is the app's: :smi⎋↵" ':smi'

type_text ':rockx'
xdotool key BackSpace
query 'e'
xdotool key Return
chosen
expect "backspace edits the query, :rockx⌫e↵" '🚀'

type_text '10:30:'
expect "a colon inside a word" '10:30:'

type_text 'plain'
expect "plain text" 'plain'

if kill -0 "$watcher" 2>/dev/null; then
    echo "pass  the daemon is still running"
    passed=$((passed + 1))
else
    echo "FAIL  the daemon stopped: $(cat "$dir/daemon.log")"
    failed=$((failed + 1))
fi
echo "$passed passed, $failed failed"
[ $failed = 0 ]
