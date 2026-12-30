# Plasmoji on macOS

Plasmoji is a menu-bar agent (no Dock icon): a monochrome droplet in the
menu bar (a template image, so macOS tints it black on light menu bars,
white on dark, and inverted while the menu is open — no jarring red), a
`:shortcode:` autocomplete popup that follows your text caret, and the
Plasmoji window (`plasmoji-browse`) with Emoji, Stats, Settings, and
Setup tabs. All
product logic is Blood; `app/native/macos.m` is dumb OS glue
implementing `app/native/plasmoji_shell.h`.

## Build & install

```sh
scripts/build-macos.sh        # -> dist/Plasmoji.app and dist/Plasmoji.dmg
```

The script finds Blood via `$BLOOD`, `PATH`, or `~/.blood/bin/blood`
(the workspace pins toolchain 0.0.28), builds `plasmoji.main` and
`plasmoji_browse.main`, assembles the bundle, ad-hoc codesigns it, and
makes a DMG with `hdiutil` when available. Install like Rocket: open
the DMG (or use `dist/Plasmoji.app` directly) and drag **Plasmoji.app**
to **/Applications**, then launch it.

Because the app is ad-hoc signed rather than notarized, a copy that
arrives via download/AirDrop may be quarantined: right-click →
**Open** the first time, or clear quarantine with
`xattr -dr com.apple.quarantine /Applications/Plasmoji.app`. A locally
built copy is not quarantined.

## Permissions

**Accessibility** (System Settings → Privacy & Security →
Accessibility) is required, same as Rocket. Plasmoji uses it to:

- watch keystrokes globally (a `CGEventTap`) so it can spot `:query`
  typing in any app — keys pass through untouched except
  Return/Tab/Escape/↑/↓ while the popup is visible;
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

**Rebuilds and the grant:** ad-hoc signing means every rebuild has a
new code hash, and macOS ties the Accessibility grant to that hash.
After installing a rebuilt copy, if typing stops triggering the popup,
remove Plasmoji from the Accessibility list (− button) and add the new
copy back (+ button). This goes away if the app is ever signed with a
real Developer ID.

No other permissions are needed: no Input Monitoring (the event tap is
covered by Accessibility), no network, no Full Disk Access. Config
lives in `~/Library/Application Support/Plasmoji`.

## Menu bar

- **Open Plasmoji…** — opens the Plasmoji window (sibling binary in the
  bundle; `$PLASMOJI_BROWSE` overrides the path).
- **Settings…** — the same window, landing on the Settings tab. All
  configuration lives there; there is no config file to edit.
- **Pause / Resume** — while paused the droplet gains a ⏸ and keystrokes
  are neither watched nor reported.
- **Accessibility Settings…** — System Settings at the right pane.
- **Quit Plasmoji**.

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
- **macOS 14+**, Apple Silicon or Intel — whichever the Blood toolchain
  on the build Mac targets. Blood's macOS support is arm64-first;
  build on the machine you intend to run it on.
- The shell is intentionally dumb: no emoji data or search logic in
  Objective-C. Behavior bugs are almost certainly in the Blood core.
