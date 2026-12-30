#!/bin/sh
# Update Plasmoji on this Mac in one command:
#
#   scripts/update-macos.sh
#
# Builds the app, stops the running copy, replaces
# /Applications/Plasmoji.app, and relaunches. No DMG, no dragging.
# Your settings and stats live in
# ~/Library/Application Support/Plasmoji and are never touched.
#
# Permissions: macOS ties the Accessibility grant to the app's code
# signature. Ad-hoc signing changes that signature every rebuild, so
# the grant breaks on every update. To keep it, this script creates a
# one-time self-signed code-signing certificate ("Plasmoji Local
# Signing") in your login keychain and signs every build with it; the
# signature identity then stays stable across updates and the grant
# survives. The first update that switches to it needs one last
# re-grant (remove Plasmoji from the Accessibility list, re-add it).
# If certificate creation fails for any reason, the update still
# completes with ad-hoc signing and says so.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

APP_DEST="/Applications/Plasmoji.app"
BUNDLE_ID="com.tyler.plasmoji"
IDENTITY="Plasmoji Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

fail() {
    echo "error: $*" >&2
    exit 1
}

[ "$(uname -s)" = "Darwin" ] || fail "this script updates the macOS app; run it on a Mac (got $(uname -s))"

# --- Stable signing identity (one-time) --------------------------------
# Sets SIGN_IDENTITY to the identity to sign with, or "-" for ad-hoc,
# and IDENTITY_IS_NEW=1 when the certificate was created by this run.
# (Globals, not stdout: command substitution would lose them.)
SIGN_IDENTITY="-"
IDENTITY_IS_NEW=0
ensure_identity() {
    if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
        SIGN_IDENTITY="$IDENTITY"
        return
    fi
    echo "Creating a one-time local signing certificate (\"$IDENTITY\")..." >&2
    echo "macOS may ask for your password to trust it; that's expected." >&2
    tmp=$(mktemp -d)
    # Self-signed code-signing cert via a config file (portable across
    # the LibreSSL that ships with macOS).
    cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $IDENTITY
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
    if ! openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
            -keyout "$tmp/key.pem" -out "$tmp/cert.pem" \
            -config "$tmp/cert.cnf" >/dev/null 2>&1; then
        rm -rf "$tmp"
        echo "warning: could not create signing certificate; falling back to ad-hoc signing" >&2
        return
    fi
    if ! openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
            -out "$tmp/identity.p12" -passout pass:plasmoji-local >/dev/null 2>&1; then
        rm -rf "$tmp"
        echo "warning: could not package signing certificate; falling back to ad-hoc signing" >&2
        return
    fi
    # -A lets codesign use the key without a prompt on every build.
    if ! security import "$tmp/identity.p12" -k "$KEYCHAIN" \
            -P plasmoji-local -A -T /usr/bin/codesign >/dev/null 2>&1; then
        rm -rf "$tmp"
        echo "warning: could not import signing certificate into your keychain; falling back to ad-hoc signing" >&2
        return
    fi
    # Trust it for code signing in the user domain. This is the step
    # that may show a password prompt.
    if ! security add-trusted-cert -r trustRoot -p codeSign \
            -k "$KEYCHAIN" "$tmp/cert.pem" >/dev/null 2>&1; then
        rm -rf "$tmp"
        echo "warning: could not trust the signing certificate; falling back to ad-hoc signing" >&2
        return
    fi
    rm -rf "$tmp"
    if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
        IDENTITY_IS_NEW=1
        SIGN_IDENTITY="$IDENTITY"
    else
        echo "warning: signing identity not usable after creation; falling back to ad-hoc signing" >&2
    fi
}

ensure_identity
if [ "$SIGN_IDENTITY" = "-" ]; then
    echo "Signing: ad-hoc (Accessibility may need re-granting after this update)"
else
    echo "Signing: $SIGN_IDENTITY (stable across updates)"
fi

# --- Build --------------------------------------------------------------
echo "Building Plasmoji.app..."
PLASMOJI_SKIP_DMG=1 PLASMOJI_SIGN_IDENTITY="$SIGN_IDENTITY" \
    "$ROOT/scripts/build-macos.sh" >/dev/null
[ -d "$ROOT/dist/Plasmoji.app" ] || fail "build did not produce dist/Plasmoji.app"
echo "Build OK."

# --- Stop the running app ------------------------------------------------
# Graceful quit first (menu-bar app, so ask by bundle id), then TERM,
# then KILL. The browse window is a separate process; stop it too so
# it doesn't keep showing the old build.
stop_process() {
    name=$1
    pgrep -x "$name" >/dev/null 2>&1 || return 0
    echo "Stopping $name..."
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
    i=0
    while pgrep -x "$name" >/dev/null 2>&1 && [ $i -lt 20 ]; do
        sleep 0.25
        i=$((i + 1))
    done
    if pgrep -x "$name" >/dev/null 2>&1; then
        pkill -TERM -x "$name" || true
        i=0
        while pgrep -x "$name" >/dev/null 2>&1 && [ $i -lt 20 ]; do
            sleep 0.25
            i=$((i + 1))
        done
    fi
    if pgrep -x "$name" >/dev/null 2>&1; then
        pkill -KILL -x "$name" || true
    fi
}
stop_process plasmoji-browse
stop_process plasmoji

# --- Replace -------------------------------------------------------------
echo "Installing to $APP_DEST..."
rm -rf "$APP_DEST"
ditto "$ROOT/dist/Plasmoji.app" "$APP_DEST"
# Locally built, but clear quarantine anyway so Gatekeeper never
# second-guesses a copy that arrived via a downloaded zip.
xattr -dr com.apple.quarantine "$APP_DEST" 2>/dev/null || true

# --- Relaunch -------------------------------------------------------------
echo "Launching Plasmoji..."
open "$APP_DEST"

echo
echo "Done. Plasmoji is updated and running (droplet in the menu bar)."
if [ "$IDENTITY_IS_NEW" = "1" ]; then
    cat <<EOF

One last permission step: this build is the first signed with the new
stable identity, so macOS treats it as a new app for Accessibility.
Open System Settings > Privacy & Security > Accessibility, remove
Plasmoji with the - button, re-add /Applications/Plasmoji.app with +,
and make sure it's enabled. Future updates keep the grant.
EOF
elif [ "$SIGN_IDENTITY" = "-" ]; then
    cat <<EOF

Note: this build was ad-hoc signed, so if typing :smile: stops
triggering the popup, remove Plasmoji from System Settings >
Privacy & Security > Accessibility and re-add it.
EOF
else
    echo "Your Accessibility grant should carry over; if :smile: doesn't"
    echo "trigger, remove and re-add Plasmoji in Accessibility settings once."
fi
