#!/bin/sh
# Build and install Plasmoji on Linux.
#
# Installs:
#   ~/.local/bin/plasmoji          (daemon: X11 type-anywhere)
#   ~/.local/bin/plasmoji-browse   (search/browse window; also the
#                                   Wayland hotkey target)
#   ~/.local/share/applications/plasmoji.desktop
#   ~/.local/share/icons/hicolor/256x256/apps/plasmoji.png (if present)
#
# With --autostart, also installs the desktop entry into
# ~/.config/autostart/ so the daemon starts at login.
#
# Dependencies:
#   - blood (https://github.com/anomalyco/blood) on PATH or in ~/.blood/bin
#   - Clang (Blood's C backend; pkg/ui on Linux wants Clang 19+)
#   - libX11 development files for linking:
#       Debian/Ubuntu: sudo apt install libx11-dev
#       Fedora:        sudo dnf install libX11-devel
#       Arch:          sudo pacman -S libx11
#   - libXtst at RUNTIME only (dlopen'ed as libXtst.so.6; no -dev package
#     or headers needed):
#       Debian/Ubuntu: sudo apt install libxtst6
#       Fedora:        sudo dnf install libXtst
#       Arch:          sudo pacman -S libxtst
#   - The browse window (pkg/ui) additionally needs a Vulkan driver,
#     wgpu-native v29, and the Wayland/XCB/xkbcommon/FreeType/HarfBuzz/
#     Fontconfig development packages. If the browse build fails with
#     missing headers, install those; the daemon itself does not need them.
#   - Optional at runtime: libXft (usually already installed) and the
#     Noto Color Emoji font, for emoji glyphs in the popup. Without them
#     the popup falls back to alias + description text.
set -eu

cd "$(dirname "$0")/.."
ROOT=$(pwd)

AUTOSTART=0
for arg in "$@"; do
    case "$arg" in
        --autostart) AUTOSTART=1 ;;
        *)
            echo "usage: $0 [--autostart]" >&2
            exit 2
            ;;
    esac
done

# --- find blood -------------------------------------------------------
if command -v blood >/dev/null 2>&1; then
    BLOOD=blood
elif [ -x "$HOME/.blood/bin/blood" ]; then
    BLOOD="$HOME/.blood/bin/blood"
else
    echo "error: blood not found on PATH or in ~/.blood/bin" >&2
    echo "       install it from https://github.com/anomalyco/blood" >&2
    exit 1
fi
echo "using $BLOOD ($("$BLOOD" --version 2>/dev/null || echo unknown))"

# --- check link dependencies ------------------------------------------
CC=${CC:-cc}
if ! echo 'int main(void){return 0;}' | "$CC" -x c - -o /dev/null -lX11 2>/dev/null; then
    echo "error: cannot link -lX11" >&2
    echo "       install the development package, e.g.:" >&2
    echo "         Debian/Ubuntu: sudo apt install libx11-dev" >&2
    echo "         Fedora:        sudo dnf install libX11-devel" >&2
    echo "         Arch:          sudo pacman -S libx11" >&2
    exit 1
fi
# libXtst is dlopen'ed at runtime; warn now if it is missing so the
# daemon does not just exit with guidance on first run.
if command -v ldconfig >/dev/null 2>&1 && ! ldconfig -p 2>/dev/null | grep -q 'libXtst\.so\.6'; then
    echo "warning: libXtst.so.6 not found; the daemon needs it at runtime" >&2
    echo "         Debian/Ubuntu: sudo apt install libxtst6" >&2
    echo "         Fedora:        sudo dnf install libXtst" >&2
    echo "         Arch:          sudo pacman -S libxtst" >&2
fi

# --- build -------------------------------------------------------------
mkdir -p build
echo "building plasmoji (daemon)..."
"$BLOOD" build plasmoji.main -o build/plasmoji
echo "building plasmoji-browse (window)..."
"$BLOOD" build plasmoji_browse.main -o build/plasmoji-browse

# --- install -----------------------------------------------------------
BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
mkdir -p "$BIN_DIR" "$APP_DIR"
install -m 0755 build/plasmoji "$BIN_DIR/plasmoji"
install -m 0755 build/plasmoji-browse "$BIN_DIR/plasmoji-browse"
echo "installed $BIN_DIR/plasmoji and $BIN_DIR/plasmoji-browse"

# Desktop entry with an absolute Exec path (~/.local/bin is not always
# on PATH for desktop sessions).
sed "s|^Exec=plasmoji$|Exec=$BIN_DIR/plasmoji|" linux/plasmoji.desktop \
    > "$APP_DIR/plasmoji.desktop"
chmod 0644 "$APP_DIR/plasmoji.desktop"
echo "installed $APP_DIR/plasmoji.desktop"

if [ -f assets/icon-256.png ]; then
    ICON_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
    mkdir -p "$ICON_DIR"
    install -m 0644 assets/icon-256.png "$ICON_DIR/plasmoji.png"
    echo "installed $ICON_DIR/plasmoji.png"
fi

if [ "$AUTOSTART" = 1 ]; then
    AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
    mkdir -p "$AUTOSTART_DIR"
    cp "$APP_DIR/plasmoji.desktop" "$AUTOSTART_DIR/plasmoji.desktop"
    echo "installed $AUTOSTART_DIR/plasmoji.desktop (starts at login)"
fi

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *)
        echo "note: $BIN_DIR is not on your PATH; add it to run 'plasmoji' directly"
        ;;
esac

echo
echo "done. Run 'plasmoji' in an X11 session for type-anywhere emoji."
echo "On Wayland, bind '$BIN_DIR/plasmoji-browse' to a compositor hotkey"
echo "(see linux/README-linux.md)."
