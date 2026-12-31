# Plasmoji on macOS

Plasmoji is a menu-bar agent (no Dock icon): a monochrome droplet in the
menu bar (a template image, so macOS tints it black on light menu bars,
white on dark, and inverted while the menu is open — no jarring red), a
`:shortcode:` autocomplete popup that follows your text caret, and the
Plasmoji window (`plasmoji-browse`) with Emoji, Stats, Settings, and
Setup tabs. While it is open the window is a normal app, with a Dock icon
and Plasmoji in the menu bar: it is a bundle of its own at
`Contents/Helpers/Plasmoji.app`, without the daemon's `LSUIElement`. All
of it is Blood: `shell/mac/` calls AppKit, Core Graphics and Accessibility
directly, and `shell/shell.blood` says what it must do.

## Build & install

```sh
./tool install   # build, sign, swap into /Applications, relaunch
./tool dmg       # build/Plasmoji.app and build/Plasmoji.dmg
```

`install` copies the new app next to the old one, checks its signature,
and only then stops the old app and swaps the two by rename. The old app
moves to `build/previous.app`. `PLASMOJI_INSTALL_DIR` installs into
another folder; `--no-launch` skips the relaunch.

The app is ad-hoc signed, not notarized: there is no Apple Developer ID.
So macOS blocks a copy that was downloaded or came by AirDrop. Drag it to
Applications, open it once and dismiss the warning, then click **Open
Anyway** in System Settings → Privacy & Security. Or clear the quarantine:
`xattr -dr com.apple.quarantine /Applications/Plasmoji.app`. A copy you
build yourself is not blocked. Homebrew downloads the same `.dmg`, so its copy is
blocked too.

## Permissions

**Accessibility** (System Settings → Privacy & Security →
Accessibility) is required, same as Rocket. Plasmoji uses it to:

- watch keystrokes globally (a `CGEventTap`) so it can spot `:query`
  typing in any app — keys pass through untouched except
  Return/Tab/Escape/↑/↓ while the popup is visible. Keys typed right after
  a shortcode wait the few milliseconds it takes to replace it;
- find the text caret so the popup appears next to what you're typing
  (falls back to the mouse pointer when an app doesn't expose it);
- insert the chosen emoji with synthetic keystrokes, and paste
  GIFs/images with a synthetic Cmd+V (your clipboard is restored
  afterwards).

On first launch the Plasmoji window opens on the Setup tab, which walks
through the grant and opens System Settings at the right pane. Until it's
granted, the menu bar droplet wears a small ! and the daemon retries every
couple of seconds; the Setup tab notices the grant live and the ! clears
on its own.

**Rebuilds and the grant:** macOS ties the grant to the app's signing
requirement. A plain ad-hoc signature makes that the code hash, which
changes on every build. `./tool` signs with the explicit requirement
`identifier "com.tbcrawford.plasmoji"` instead, which every build satisfies,
with no certificate. The trade-off: another program on this Mac could
sign itself with the same identifier. If typing stops triggering the
popup after an update, remove Plasmoji from the Accessibility list (−)
and add it back (+).

No other permissions are needed: no Input Monitoring (the event tap is
covered by Accessibility), no network, no Full Disk Access. Config
lives in `~/Library/Application Support/Plasmoji`.

## Menu bar

- **Open Plasmoji…** — opens the Plasmoji window, or brings it to the front
  (`$PLASMOJI_BROWSE` runs another program instead).
- **Settings…** — the same window, landing on the Settings tab. All
  configuration lives there; there is no config file to edit.
- **Pause / Resume** — while paused the droplet gains a ⏸ and keystrokes
  are neither watched nor reported.
- **Accessibility Settings…** — System Settings at the right pane.
- **Quit Plasmoji**. In the window's own menu this closes the window only;
  the daemon keeps running.

## Known limits

- **Secure input:** in password fields and other secure-input contexts
  macOS blocks event taps; Plasmoji passes everything through and
  reports nothing there. Some password managers enable secure input
  globally while unlocked, which disables Plasmoji everywhere until
  they relock (Rocket has the same behavior).
- **Caret position** depends on the frontmost app exposing it via
  Accessibility. Native Cocoa apps generally do; some Electron/Chromium
  and Java apps don't, and the popup falls back to the mouse pointer.
- **Insertion** is synthetic typing, so apps that ignore synthetic
  events (some games, remote-desktop and VM windows) won't receive the
  emoji. GIF/image insertion goes through the clipboard + Cmd+V, so it
  needs an app that accepts pasted images.
- **macOS 15+ on Apple Silicon**: that is what Blood builds for.
- `shell/mac/` has no emoji data or search logic. Which emoji is offered or
  inserted is decided in `core/` and `app/daemon.blood`.
