# Plasmoji on Linux

Linux is the secondary platform (macOS is primary). The daemon gives you
Rocket-style type-anywhere emoji on **X11**; on **Wayland** you get the
browse window on a hotkey instead. That split is imposed by the
compositors, not by Plasmoji: Wayland deliberately prevents apps from
watching keystrokes typed into other apps.

## Install

```sh
scripts/build-linux.sh            # or: scripts/build-linux.sh --autostart
```

Installs `plasmoji` and `plasmoji-browse` to `~/.local/bin`, plus a
desktop entry (and, with `--autostart`, an autostart entry so the daemon
starts at login).

Dependencies:

- Blood and Clang (pkg/ui wants Clang 19+ on Linux)
- `libx11-dev` (Debian/Ubuntu name) for linking the daemon, and the
  libXtst runtime (`libxtst6`) at run time — it is dlopen'ed, so no
  `-dev` package is needed. Without it the daemon exits with guidance.
- For the browse window: a Vulkan driver, wgpu-native v29, and the
  Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig dev packages.
- Optional, for emoji glyphs in the popup: libXft (usually present) and
  the Noto Color Emoji font. Without them the popup shows
  `:alias:` + description text only.

## X11: type-anywhere

Run `plasmoji` (or log in with autostart enabled), then type `:smile:` in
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
`plasmoji-browse` instead: a window where you find the emoji and
click to copy it, then paste. Its Settings and Stats tabs work the
same as on macOS, and the Setup tab explains the session state. Bind it to a key in your compositor:

- **GNOME:** Settings → Keyboard → Keyboard Shortcuts → Custom Shortcuts →
  command `/home/you/.local/bin/plasmoji-browse`, e.g. Super+Period.
- **KDE Plasma:** System Settings → Shortcuts → Custom Shortcuts → add a
  command/URL shortcut for `plasmoji-browse`.
- **Sway:** `bindsym $mod+period exec ~/.local/bin/plasmoji-browse`
- **Hyprland:** `bind = SUPER, period, exec, ~/.local/bin/plasmoji-browse`

## Known limitations vs macOS

- Popup anchors to the mouse pointer, not the text caret.
- No tray/menu presence (no menu events on Linux); pause/quit by
  stopping the daemon. Configure in the Plasmoji window's Settings tab
  (`plasmoji browse`); the daemon applies changes live.
- If another app already holds a grab on Enter/Tab/Esc/↑/↓, Plasmoji
  falls back to observe-only for those keys: they still work in the
  popup but also reach the app underneath.
- Clipboard image paste is best-effort: a helper process owns the
  clipboard selection until the target app fetches it (INCR incremental
  transfers are not implemented, so very large GIFs may fail in some
  apps). Your previous clipboard text is restored afterwards.
- Secure-input fields are not specially detected; exclusion lists are
  handled in Blood config by app (`WM_CLASS`), same as macOS bundle IDs.
