# 🩸 Plasmoji

Slack-style `:shortcode:` emoji in every app — a [Rocket](https://matthewpalmer.net/rocket/)
clone written in [Blood](https://github.com/anomalyco/blood), for macOS first
and Linux second. Everything Rocket charges $10 Pro for is included free:
browse/search window, custom shortcuts, text snippets, your own images/GIFs,
and usage stats.

Type `:smile` anywhere and a popup follows your caret. **Enter**, **Tab**, or
the closing `:` inserts 😄. Arrow keys choose, Escape cancels, mouse works too.

![Plasmoji icon](assets/icon-256.png)

## Install (macOS)

You need Blood 0.0.28 (the workspace pins it; `blood update` gets you there)
and Xcode Command Line Tools. Then:

```sh
./scripts/update-macos.sh
```

That one command builds the app, stops any running copy, installs it to
/Applications, and relaunches it — for first install and every update
after. (Prefer the Rocket ritual? `./scripts/build-macos.sh` still makes
a DMG you can drag from.)

Launch Plasmoji from Applications. It lives in the menu bar as a monochrome
droplet that tints itself to match your menu bar (no Dock icon), and the
Plasmoji window opens on a short **Setup** walkthrough: macOS needs
**Accessibility** permission before Plasmoji can see you type `:smile:` in
other apps and insert the emoji, same as Rocket. The Setup tab explains why,
opens System Settings at the right pane, and notices the moment you flip the
switch — no relaunch. Until then the menu bar droplet wears a small `!`.

Note on permissions: there's no Developer ID, so `update-macos.sh`
creates a one-time self-signed "Plasmoji Local Signing" certificate in
your login keychain and signs every build with it. That keeps the app's
signing identity stable, so your Accessibility grant survives updates.
The first update that switches to it needs one last remove-and-re-add in
the Accessibility list; the script tells you when. If certificate
creation fails, it falls back to ad-hoc signing and completes anyway.

## Install (Linux)

```sh
./scripts/build-linux.sh   # installs to ~/.local/bin
plasmoji                   # daemon (X11: full type-anywhere)
plasmoji browse            # the Plasmoji window; bind this to a hotkey on Wayland
```

X11 sessions get the full Rocket experience. Wayland compositors
deliberately block apps from watching keystrokes in other apps, so there
Plasmoji is a hotkey-summoned picker: bind `plasmoji browse` in your
compositor settings, search, click to copy, paste. See
[linux/README-linux.md](linux/README-linux.md).

## The window

Everything user-facing lives in the Plasmoji window (menu bar droplet →
**Open Plasmoji…**), with sidebar navigation:

- **😄 Emoji** — search all 1,870 emoji, browse by category, or start from
  your frequently used. Click a tile to copy it.
- **📊 Stats** — how many emoji you've inserted, your favorites, and a
  leaderboard with bars.
- **⚙️ Settings** — trigger character, default skin tone, forgiving search,
  apps to stay out of (picked by name from your installed apps — no bundle
  IDs to look up), and your own shortcuts, snippets, and images/GIFs.
  Changes save instantly and apply live; there is no config file to edit.
- **🩸 Setup** — first-run Accessibility onboarding, then live status and
  diagnostics.

## CLI (for scripts and the terminal-inclined)

```
plasmoji              run the daemon (menu bar)
plasmoji browse       open the Plasmoji window
plasmoji search WORD  print matching emoji
plasmoji stats        your most-used emoji (also in the Stats tab)
plasmoji config       print the settings storage path (edit in Settings)
plasmoji doctor       check permissions (also live in the Setup tab)
```

## How it's built

All product logic is Blood; the native shells are dumb OS glue behind one
small C ABI ([app/native/plasmoji_shell.h](app/native/plasmoji_shell.h)).
It's a Blood workspace of three packages:

- `core/` (`plasmoji_core`, pure, no capabilities) — the 1,870-emoji
  dataset (Slack aliases from [gemoji](https://github.com/github/gemoji),
  MIT), ranked search (exact > prefix > keyword > fuzzy via Blood's `fuzzy`
  package, boosted by your usage), skin tones, the `:trigger:` state
  machine, settings storage format, and usage stats.
- `app/` (`plasmoji`) — the daemon and CLI in Blood, plus
  `native/macos.m` (event tap, caret popup, menu bar) and
  `native/linux.c` (XRecord, X11 popup).
- `browse/` (`plasmoji_browse`) — the window in Blood's `pkg/ui`: state,
  update, shared view kit, and one file per tab under `browse/tabs/`.

The daemon and window coordinate through small files in the config
directory: settings storage the daemon hot-reloads, a status heartbeat for
the Setup tab, tab requests from the menu, and the onboarded marker.

```sh
blood test    # core + daemon logic
blood check
blood lint
```

## Updating Blood

Plasmoji pins its Blood version in `workspace.blood`; `blood update`
alone does not move the project. One command does the whole bump
(install compiler, re-lock packages, migration rewrites, pin, gates):

```sh
scripts/update-blood.sh            # latest release
scripts/update-blood.sh 0.0.29     # or a specific version
```

## Honest limitations

- Built and tested on Linux; the macOS shell and window are verified by
  compilation and logic tests there, and by running on a Mac (see
  TESTING.md) — pixel-level UI polish is judged on the Mac.
- Caret positioning falls back to the mouse pointer in apps that don't
  expose it via Accessibility (some Electron/Java apps) — same as Rocket.
- No GIF *library* like Rocket Pro's 150 prefabs; bring your own in
  Settings → your shortcuts, snippets & images.
- Password fields / secure input are never watched.

## Credits

MIT. Emoji data © GitHub, Inc. (gemoji, MIT). UI icons from
[Lucide](https://lucide.dev) (ISC; see
[browse/icons/LICENSE-lucide.txt](browse/icons/LICENSE-lucide.txt)).
