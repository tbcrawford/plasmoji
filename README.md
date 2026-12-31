# 🩸 Plasmoji

Slack-style `:shortcode:` emoji in every app — a [Rocket](https://matthewpalmer.net/rocket/)
clone written in [Blood](https://github.com/anomalyco/blood), for macOS first
and Linux second. Everything Rocket charges $10 Pro for is included free:
browse/search window, custom shortcuts, text snippets, your own images/GIFs,
and usage stats.

Type `:smile` anywhere and a popup follows your caret. **Enter**, **Tab**, or
the closing `:` inserts 😄. Arrow keys choose, Escape cancels, mouse works too.

![Plasmoji icon](assets/icon-256.png)

## Download

The [releases](https://github.com/tbcrawford/plasmoji/releases) have a
`.dmg` for macOS 15+ on Apple silicon and a `.tar.gz` for x86-64 Linux,
each with a `.sha256`. Two things to know:

- **macOS** blocks the app the first time, because it is not notarized. Open
  it once, then click **Open Anyway** in System Settings > Privacy &
  Security. More in [macos/README-macos.md](macos/README-macos.md).
- **Linux** needs a few libraries, listed in
  [linux/README-linux.md](linux/README-linux.md).

## Install with Homebrew (macOS)

```sh
brew install --cask tbcrawford/tap/plasmoji
```

macOS blocks the app the first time, as with the `.dmg` above. If Plasmoji is
already in /Applications from a `.dmg` or `./tool install`, quit it and move it
to the Trash first, because Homebrew does not replace an app it did not
install. Your settings stay.

`brew upgrade --cask plasmoji` quits the running app to replace it.
`brew uninstall --cask plasmoji` keeps your settings; add `--zap` to move them
to the Trash too.

## Install from source (macOS)

You need Blood (the version is pinned in `workspace.blood`)
and Xcode Command Line Tools. Then:

```sh
./tool install
```

That builds the app, signs it, swaps it into /Applications and relaunches
it, for the first install and every update after. The previous app is kept
in `build/previous.app`, and a failed copy leaves the installed one alone.
(Prefer the Rocket ritual? `./tool dmg` makes a DMG you can drag from.)

Launch Plasmoji from Applications. It lives in the menu bar as a monochrome
droplet that tints itself to match your menu bar (no Dock icon), and the
Plasmoji window opens on a short **Setup** walkthrough: macOS needs
**Accessibility** permission before Plasmoji can see you type `:smile:` in
other apps and insert the emoji, same as Rocket. The Setup tab explains why,
opens System Settings at the right pane, and notices the moment you flip the
switch — no relaunch. Until then the menu bar droplet wears a small `!`.

Note on permissions: there's no Developer ID, so the app is signed ad-hoc
with an explicit requirement, `identifier "com.tbcrawford.plasmoji"`. Unlike a
plain ad-hoc signature, that stays the same from build to build, so the
Accessibility grant should survive updates. If it does not, remove Plasmoji
from the Accessibility list and add it again; `./tool install` tells you when.

## Install (Linux)

```sh
./tool install             # installs to ~/.local/bin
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

It's Blood, except for the Linux glue in C. What the OS does for the daemon
is behind one small service ([shell/shell.blood](shell/shell.blood)), which
decides nothing. The workspace has four packages, and a small program that
draws the popup for the tests:

- `core/` (`plasmoji_core`, pure, no capabilities) — the 1,870-emoji
  dataset (Slack aliases from [gemoji](https://github.com/github/gemoji),
  MIT), ranked search (exact > prefix > keyword > fuzzy via Blood's `fuzzy`
  package, boosted by your usage), skin tones, the `:trigger:` state
  machine, settings storage format, and usage stats.
- `app/` (`plasmoji`) — the daemon and CLI.
- `shell/` (`plasmoji_shell`) — what the OS does for the daemon:
  `mac/` (event tap, caret popup, menu bar) calls AppKit from Blood, and
  `linux/linux.c` is XRecord and an X11 popup.
- `browse/` (`plasmoji_browse`) — the window in Blood's `pkg/ui`: state,
  update, shared view kit, and one file per tab under `browse/tabs/`.

The daemon and window coordinate through small files in the config
directory: settings storage the daemon hot-reloads, a status heartbeat for
the Setup tab, tab requests from the menu, and the onboarded marker.

## Development

```sh
./tool verify           # the gate: check, shots and e2e; read build/INDEX.md after
./tool check            # typecheck, lint, test
./tool shots            # draw every scenario and compare with browse/verify/expected
./tool e2e              # type at the real daemon in a private process
./tool watch            # on save: rebuild, render every tab to build/preview/
./tool watch --window   # on save: rebuild and relaunch the window
./tool run settings     # the whole app, isolated from the installed one
```

`./tool run` builds `build/Plasmoji Dev.app` with its own bundle id, its
own settings (`build/dev-config`) and `;` as the trigger, so it can run
next to the installed app. It is never installed, and it uses the
Accessibility grant of the terminal you start it from. `watch` needs
[watchexec](https://github.com/watchexec/watchexec).

Two variables do the isolating, and work with any build:
`PLASMOJI_CONFIG_DIR` moves the settings folder, and (macOS)
`PLASMOJI_TARGET_PID` confines the daemon to one process: it watches and
types into that process only, and refuses to start if the PID is invalid.

## Continuous integration and releases

`.github/workflows/ci.yml` runs on pull requests and on `main`. On Linux it
runs `check` and `e2e`, and draws the scenarios. On macOS it runs `verify`.
When a layer cannot run there, the run says so in a warning: a green run with
that warning is not a full pass, so run `./tool verify` on a Mac.

To release, set the version in `core/version.blood` and the five
`package.blood` files, merge that, and push the tag:

```sh
git tag "v$(./tool version)" && git push origin "v$(./tool version)"
```

`release.yml` refuses a tag that is not that version. It runs
`./tool package` on macOS and Linux and attaches both files to a GitHub
release. On a pull request that touches the packaging it builds them too, as
artifacts of the run, and publishes nothing.

### Homebrew

After publishing, a second job writes `Casks/plasmoji.rb` to
[tbcrawford/homebrew-tap](https://github.com/tbcrawford/homebrew-tap).
[scripts/homebrew-cask.sh](scripts/homebrew-cask.sh) is the cask's only
source, so change it there and not in the tap. The job skips prereleases and
versions older than the tap's. If it fails, the release stays; fix the cause
and run the job again.

It needs the repository secret `HOMEBREW_TAP_TOKEN`: a fine-grained personal
access token for `tbcrawford/homebrew-tap` only, with **Contents: Read and
write**. Without the secret, the job warns and skips the tap. If you add it
after a release, run that release's Homebrew job again.

## Updating Blood

Plasmoji pins its Blood version in `workspace.blood`; `blood update`
alone does not move the project. One command does the whole bump
(install compiler, re-lock packages, migration rewrites, pin, checks):

```sh
./tool blood            # latest release
./tool blood 0.0.29     # or a specific version
```

## Honest limitations

- Caret positioning falls back to the mouse pointer in apps that don't
  expose it via Accessibility (some Electron/Java apps) — same as Rocket.
- No GIF *library* like Rocket Pro's 150 prefabs; bring your own in
  Settings → your shortcuts, snippets & images.
- Password fields / secure input are never watched on macOS. Linux does not
  detect them.

## Credits

MIT (see [LICENSE](LICENSE)). Emoji data © GitHub, Inc. (gemoji, MIT; see
[core/LICENSE-gemoji.txt](core/LICENSE-gemoji.txt)). UI icons from
[Lucide](https://lucide.dev) (ISC; see
[browse/icons/LICENSE-lucide.txt](browse/icons/LICENSE-lucide.txt)).
