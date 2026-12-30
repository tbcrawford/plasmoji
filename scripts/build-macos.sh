#!/bin/sh
# Build Plasmoji.app (and Plasmoji.dmg) on macOS.
#
#   scripts/build-macos.sh            # build app + dmg into dist/
#   PLASMOJI_SKIP_DMG=1 scripts/build-macos.sh
#   BLOOD=/path/to/blood scripts/build-macos.sh
#   PLASMOJI_SIGN_IDENTITY="Plasmoji Local Signing" scripts/build-macos.sh
#
# For updating an installed copy, prefer scripts/update-macos.sh: it
# builds, stops the running app, replaces /Applications/Plasmoji.app,
# and relaunches, signing with a stable local identity so the
# Accessibility grant survives.
#
# Idempotent: dist/Plasmoji.app is rebuilt from scratch every run.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

fail() {
    echo "error: $*" >&2
    exit 1
}

[ "$(uname -s)" = "Darwin" ] || fail "this script builds the macOS app; run it on a Mac (got $(uname -s))"

# --- Find Blood -------------------------------------------------------
# Respect $BLOOD, then PATH, then the standard ~/.blood install.
if [ -n "${BLOOD:-}" ]; then
    [ -x "$BLOOD" ] || fail "BLOOD=$BLOOD is not executable"
elif command -v blood >/dev/null 2>&1; then
    BLOOD=$(command -v blood)
elif [ -x "$HOME/.blood/bin/blood" ]; then
    BLOOD="$HOME/.blood/bin/blood"
else
    fail "blood not found. Install it (https://github.com/anomalyco/blood), put it on PATH, or set BLOOD=/path/to/blood"
fi
echo "Using $BLOOD"
# Make sure the toolchain pinned in workspace.blood is installed
# (blood switches to it automatically inside this folder).
PIN=$(sed -n 's/.*toolchain:[[:space:]]*"\([0-9.]*\)".*/\1/p' workspace.blood)
[ -n "$PIN" ] || fail "no toolchain pin found in workspace.blood"
if "$BLOOD" toolchain list 2>/dev/null | grep -q "$PIN"; then
    echo "Blood toolchain $PIN is installed."
else
    echo "Installing pinned Blood toolchain $PIN..."
    "$BLOOD" toolchain install "$PIN" \
        || fail "could not install Blood $PIN; run 'blood update' first, then retry"
fi
echo "Blood version in this workspace: $("$BLOOD" --version 2>/dev/null || echo 'version unknown')"

command -v clang >/dev/null 2>&1 || fail "clang not found; install Xcode Command Line Tools: xcode-select --install"

# --- Build the two Blood binaries -------------------------------------
BUILD_DIR="$ROOT/dist/.build"
APP="$ROOT/dist/Plasmoji.app"
mkdir -p "$BUILD_DIR"

echo "Building plasmoji (menu-bar daemon)..."
"$BLOOD" build plasmoji.main -o "$BUILD_DIR/plasmoji" \
    || fail "blood build plasmoji.main failed"
echo "Building plasmoji-browse (emoji browser)..."
"$BLOOD" build plasmoji_browse.main -o "$BUILD_DIR/plasmoji-browse" \
    || fail "blood build plasmoji_browse.main failed"

[ -x "$BUILD_DIR/plasmoji" ] || fail "expected binary missing: $BUILD_DIR/plasmoji"
[ -x "$BUILD_DIR/plasmoji-browse" ] || fail "expected binary missing: $BUILD_DIR/plasmoji-browse"

# --- Assemble the .app bundle -----------------------------------------
echo "Assembling $APP ..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD_DIR/plasmoji" "$APP/Contents/MacOS/plasmoji"
cp "$BUILD_DIR/plasmoji-browse" "$APP/Contents/MacOS/plasmoji-browse"
chmod +x "$APP/Contents/MacOS/plasmoji" "$APP/Contents/MacOS/plasmoji-browse"
cp "$ROOT/macos/Info.plist" "$APP/Contents/Info.plist"

# Icon: assets/Plasmoji.icns preferred; any assets/*.icns as fallback.
ICON=""
if [ -f "$ROOT/assets/Plasmoji.icns" ]; then
    ICON="$ROOT/assets/Plasmoji.icns"
else
    for candidate in "$ROOT"/assets/*.icns; do
        if [ -f "$candidate" ]; then
            ICON="$candidate"
            break
        fi
    done
fi
if [ -n "$ICON" ]; then
    cp "$ICON" "$APP/Contents/Resources/Plasmoji.icns"
else
    echo "warning: no .icns found in assets/; building without an icon (generic app icon)" >&2
fi

# Menu bar droplet: a template image (shape in alpha) macOS tints to
# match the menu bar. The shell falls back to the emoji title without it.
for asset in menubar-drop.png "menubar-drop@2x.png"; do
    if [ -f "$ROOT/assets/$asset" ]; then
        cp "$ROOT/assets/$asset" "$APP/Contents/Resources/$asset"
    else
        echo "warning: assets/$asset missing; menu bar will use the emoji title" >&2
    fi
done

# --- Codesign ------------------------------------------------------------
# Sign the inner helper first, then the bundle. With
# PLASMOJI_SIGN_IDENTITY set to a keychain identity (update-macos.sh
# creates a self-signed one), the signature identity is stable across
# rebuilds and the Accessibility grant survives updates. Ad-hoc ("-",
# the default) changes the code hash every rebuild, so macOS may ask
# you to remove and re-add Plasmoji in Accessibility settings after
# updating. If identity signing fails, fall back to ad-hoc rather
# than failing the build.
SIGN_IDENTITY="${PLASMOJI_SIGN_IDENTITY:--}"
if command -v codesign >/dev/null 2>&1; then
    if [ "$SIGN_IDENTITY" != "-" ]; then
        echo "Codesigning with \"$SIGN_IDENTITY\"..."
        # --timestamp=none: a self-signed identity has no timestamp
        # authority to ask.
        if ! codesign --force --timestamp=none --sign "$SIGN_IDENTITY" \
                "$APP/Contents/MacOS/plasmoji-browse" 2>/dev/null \
            || ! codesign --force --timestamp=none --sign "$SIGN_IDENTITY" \
                "$APP" 2>/dev/null; then
            echo "warning: signing with \"$SIGN_IDENTITY\" failed; falling back to ad-hoc" >&2
            SIGN_IDENTITY="-"
        fi
    fi
    if [ "$SIGN_IDENTITY" = "-" ]; then
        echo "Ad-hoc codesigning..."
        codesign --force --sign - "$APP/Contents/MacOS/plasmoji-browse"
        codesign --force --sign - "$APP"
    fi
else
    echo "warning: codesign not found; app left unsigned" >&2
fi

echo "Built $APP"

# --- DMG ----------------------------------------------------------------
if [ "${PLASMOJI_SKIP_DMG:-0}" = "1" ]; then
    echo "Skipping DMG (PLASMOJI_SKIP_DMG=1)"
elif command -v hdiutil >/dev/null 2>&1; then
    DMG="$ROOT/dist/Plasmoji.dmg"
    STAGING="$ROOT/dist/.dmg-staging"
    echo "Creating $DMG ..."
    rm -rf "$STAGING"
    mkdir -p "$STAGING"
    cp -R "$APP" "$STAGING/Plasmoji.app"
    ln -s /Applications "$STAGING/Applications"
    rm -f "$DMG"
    hdiutil create -volname "Plasmoji" -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGING"
    echo "Built $DMG"
else
    echo "warning: hdiutil not found; skipping DMG" >&2
fi

cat <<EOF

Install (or just run scripts/update-macos.sh, which does all of this):
  1. Drag Plasmoji.app to /Applications (or open dist/Plasmoji.dmg and drag).
  2. Launch Plasmoji. It lives in the menu bar as 🩸 (no Dock icon).
  3. Grant Accessibility when prompted:
     System Settings > Privacy & Security > Accessibility > enable Plasmoji.
     Plasmoji needs it to watch for :shortcode: typing and insert emoji.
  4. Type :smile in any app and press Return.
EOF
