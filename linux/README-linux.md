# Shortcode on Linux

Linux is the secondary platform (macOS is primary). The daemon gives you
Rocket-style type-anywhere emoji on **X11**; on **Wayland** you get the
browse window on a hotkey instead. That split is imposed by the
compositors, not by Shortcode: Wayland deliberately prevents apps from
watching keystrokes typed into other apps.

## Install a release

```sh
tar -xzf shortcode-*-linux-x86_64.tar.gz -C ~/.local --strip-components=1
```

That puts `shortcode` and `shortcode-browse` in `~/.local/bin`, which must be
on your `PATH`, and a desktop entry in `~/.local/share`. It needs:

- an x86-64 processor with AVX2 (Intel from 2013, AMD from 2017) and
  glibc 2.38 (Ubuntu 24.04, Debian 13, Fedora 39, or newer);
- a Vulkan driver, for the window;
- on Debian and Ubuntu: `libx11-6 libxtst6 libxcb1 libxcb-randr0
  libwayland-client0 libxkbcommon0 libharfbuzz0b libfontconfig1
  libfreetype6`. Without `libxtst6` the daemon exits with guidance;
- optional, for emoji in the popup: `libxft2` and `fonts-noto-color-emoji`.
  Without them the popup shows `:alias:` and the description only.

### From Plasmoji

Shortcode was called Plasmoji before version 0.2.0. The first time it
starts, it renames `~/.config/plasmoji` to `~/.config/shortcode`, unless
that is there already. Stop the old daemon with `pkill -x plasmoji`, and
change a hotkey that opens `plasmoji-browse`. `./tool install` removes the
old files; after an install from the archive, remove them yourself:

```sh
cd ~/.local && rm -rf bin/plasmoji bin/plasmoji-browse share/doc/plasmoji \
  share/applications/plasmoji.desktop share/icons/hicolor/256x256/apps/plasmoji.png
```

## Build it

```sh
./tool install            # or: ./tool install --autostart
```

Builds and installs the same files, and with `--autostart` an autostart
entry, so the daemon starts at login. It needs Blood, curl, unzip and the
packages in [`.github/actions/setup`](../.github/actions/setup/action.yml):
Clang 19+ and the `-dev` packages. `./tool` fetches wgpu-native itself.

## X11: type-anywhere

Run `shortcode` (or log in with autostart enabled), then type `:smile:` in
any app. A popup appears near the mouse pointer — X11 has no cross-app
text-caret API, so the pointer is the anchor, unlike macOS where the
popup follows the caret. Enter/Tab insert, ↑/↓ move, Esc dismisses,
clicking a row inserts it. While the popup is open those navigation keys
are grabbed so they don't also reach your app; everything else,
including the `:query` you typed, passes through normally.

Insertion uses synthetic key events, temporarily remapping spare
keycodes for emoji that aren't on your keymap (xdotool-style), so it
works in terminals too. GIF/image insertion and the clipboard-paste
fallback use Ctrl+V, which most terminals don't accept as paste
(they use Ctrl+Shift+V) — image paste into terminals generally doesn't
work anyway.

Under XWayland (Wayland session with `DISPLAY` set) the daemon runs, but
it can only see keystrokes in XWayland apps, not native Wayland apps.

## Wayland: browse window on a hotkey

In a native Wayland session the daemon detects `WAYLAND_DISPLAY` without
`DISPLAY` and exits with guidance instead of pretending to work. Use
`shortcode-browse` instead: a window where you find the emoji and
click to copy it, then paste. Its Settings and Stats tabs work the
same as on macOS, and the Setup tab explains the session state. Bind it to a key in your compositor:

- **GNOME:** Settings → Keyboard → Keyboard Shortcuts → Custom Shortcuts →
  command `/home/you/.local/bin/shortcode-browse`, e.g. Super+Period.
- **KDE Plasma:** System Settings → Shortcuts → Custom Shortcuts → add a
  command/URL shortcut for `shortcode-browse`.
- **Sway:** `bindsym $mod+period exec ~/.local/bin/shortcode-browse`
- **Hyprland:** `bind = SUPER, period, exec, ~/.local/bin/shortcode-browse`

## Known limitations vs macOS

- No import of emoji packs: there is no file dialog. Pictures of image
  shortcodes show as 🖼️ in the popup, and the window cannot copy them.
- No pause on websites: nothing on X11 says which page a browser shows.
- No keyboard shortcut of its own to open the window: bind `shortcode-browse`
  to a key as above, on X11 too.
- The window draws text in one color: pkg/ui has no color fonts on Linux.
  Emoji that your outline fonts (such as DejaVu Sans) do not have show as
  empty boxes in the window. They copy correctly, and the popup shows them
  in color.
- Popup anchors to the mouse pointer, not the text caret.
- No tray/menu presence (no menu events on Linux); pause/quit by
  stopping the daemon. Configure in the Shortcode window's Settings tab
  (`shortcode browse`); the daemon applies changes live.
- If another app already holds a grab on Enter/Tab/Esc/↑/↓, Shortcode
  falls back to observe-only for those keys: they still work in the
  popup but also reach the app underneath.
- Clipboard image paste is best-effort: a helper process owns the
  clipboard selection until the target app fetches it (INCR incremental
  transfers are not implemented, so very large GIFs may fail in some
  apps). Your previous clipboard text is restored afterwards.
- Secure-input fields are not specially detected. To keep Shortcode out of an
  app, add it in the Settings tab (matched by `WM_CLASS`).
