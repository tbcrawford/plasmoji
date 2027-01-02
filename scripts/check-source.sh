#!/usr/bin/env bash
# Rules of this code that the Blood compiler and its linter do not know.
# Prints every line that breaks one. `./tool check` runs it.
set -euo pipefail
cd "$(dirname "$0")/.."

failed=0

# refuse WHY LINES: LINES are the FILE:LINE: TEXT that break a rule, or "".
refuse() {
    [ -n "$2" ] || return 0
    printf '%s\n' "$2" | sed 's/^/FAIL  /'
    printf '      %s\n' "$1"
    failed=1
}

# search PATTERN PATH...: like git grep, but finding nothing is no error, and
# an error breaks the rule.
search() {
    local pattern=$1 code=0
    shift
    git grep --untracked -nE -e "$pattern" -- "$@" || code=$?
    [ $code -le 1 ] || echo "git grep failed: $pattern"
}

refuse "a font size is a TYPE_ token from browse/view.blood" \
    "$(awk '
        FNR == 1 { open = 0 }
        open { open = 0; if ($0 !~ /^ *TYPE_/) print FILENAME ":" FNR ": " $0 }
        /Font\.(sized|aligned)\($/ { open = 1; next }
        /Font\.(sized|aligned)\(/ && !/Font\.(sized|aligned)\(TYPE_/ { print FILENAME ":" FNR ": " $0 }
    ' browse/*.blood browse/tabs/*.blood)"

refuse "the window's colors are the functions in browse/view.blood" \
    "$(search 'from_rgb|0x[0-9a-fA-F]{6}' 'browse/*.blood' ':!browse/view.blood' ':!browse/verify')"

refuse "ui.Theme.dark() is neutral grey with a red accent; use the colors in browse/view.blood" \
    "$(search '^[^/]*Theme\.dark' 'browse/*.blood')"

refuse "only app_icon in browse/tabs/settings.blood uses IconKind, for a .app; see design/DESIGN.md" \
    "$(search '^[^/]*IconKind' '*.blood' ':!browse/tabs/settings.blood')"

refuse "needs @target(os: \"macos\") on the line before, or the Linux build fails" \
    "$(awk '/^@c_fn/ && before != "@target(os: \"macos\")" { print FILENAME ":" FNR ": " $0 } { before = $0 }' shell/mac/*.blood)"

refuse "libXtst and libXft are opened with dlopen: the program must load without them" \
    "$(search 'libs:.*"(Xtst|Xft)"' '*package.blood')"

pin=$(sed -n 's/.*toolchain: *"\([0-9.]*\)".*/\1/p' workspace.blood)
refuse "only workspace.blood names the Blood version" \
    "$(search "\"[^\"]*${pin//./\\.}[^\"]*\"" '*.blood' tool ':!workspace.blood')"

icons=$(mktemp)
trap 'rm -f "$icons"' EXIT
python3 scripts/gen_icons.py "$icons" >/dev/null
cmp -s "$icons" browse/icons.blood ||
    refuse "run ./tool gen icons: it is made from browse/icons/src, never by hand" "browse/icons.blood: out of date"

exit $failed
