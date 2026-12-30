# Testing Plasmoji on your Mac

Plasmoji was built on a Linux VM: the Blood core, daemon logic, browse
window, and Linux shell are compiled and tested there. The macOS shell
(`app/native/macos.m`) is written against AppKit/Accessibility but has
**never been compiled** — your Mac is its first build. Here's the exact
path, with what each step proves.

## 1. Update Blood (your Mac was on 0.0.19)

```sh
blood update          # or: blood toolchain install 0.0.28
blood --version       # expect 0.0.28
```

The workspace pins 0.0.28, so commands inside the folder use it even if
your default differs. (Hemalanche pins 0.0.26 in its own folder; the two
don't interfere.)

## 2. Unzip and run the logic tests

```sh
unzip plasmoji.zip && cd plasmoji
blood pkg fetch       # one-time: fuzzy + ui packages
blood test            # expect: 20 passed, 0 refused
blood check && blood lint
```

This proves the dataset, search ranking, trigger state machine, config,
stats, and daemon key handling. It does not prove the macOS shell compiles
or that typing works in other apps.

## 3. Build, install, launch — one command

```sh
./scripts/update-macos.sh
```

It builds the app, stops any running copy, replaces
`/Applications/Plasmoji.app`, clears quarantine, and relaunches. First
run also creates a self-signed "Plasmoji Local Signing" certificate in
your login keychain (macOS may ask for your password to trust it) and
signs with it, so the Accessibility grant survives future updates; that
first switch needs one remove-and-re-add in the Accessibility list, and
the script says so. If certificate creation fails it falls back to
ad-hoc signing and still completes. Settings and stats in
`~/Library/Application Support/Plasmoji` are never touched.

This is also the first real compile of `macos.m` on a fresh machine — if
clang complains, the errors will be in that one file; send them back and
I'll fix. (First suspect if flags are rejected: `-std=c23` for
Objective-C in `app/package.blood`.) Prefer manual? `./scripts/build-macos.sh`
makes `dist/Plasmoji.app` + a DMG to drag from, like Rocket.

## 4. First launch A monochrome droplet
appears in the menu bar (tinted to match it, with a small ! while it's
waiting for Accessibility permission) and the Plasmoji window opens on the
Setup tab. Click **Open Accessibility Settings**, turn on Plasmoji, and
come back: the Setup tab notices within a second, the ! clears, and
**Get started** takes you to the Emoji tab. No relaunch needed. (Already onboarded? Delete `onboarded` in
`~/Library/Application Support/Plasmoji` to see first-run again.)

If anything's off: `Plasmoji.app/Contents/MacOS/plasmoji doctor`

## 5. The actual test

In TextEdit or Notes, type:

- `:smile` → popup at caret → **Enter** → 😄 (the `:smile` text is replaced)
- `:thumbsup:` (closing colon) → 👍 immediately
- `:smi` → **↓ ↓ Enter** → third result
- `:zzz` → **Escape** → popup gone, text untouched
- In Terminal: typing `:smile` does nothing (excluded by default)
- Menu bar droplet → Open Plasmoji… → Emoji tab: search "launch", click
  the 🚀 tile, paste somewhere; category chips filter the grid
- Settings tab: Pause Plasmoji in → ＋ Add app… lists your installed apps by name; pick one, confirm it shows by name, remove it. Add a `shrug` text shortcode (¯\_(ツ)_/¯), then type
  `:shrug` in TextEdit → the shrug; change skin tone and watch 👍 change
  in the grid; remove Terminal from exclusions and `:smile` works there
- Stats tab: totals and the leaderboard reflect what you inserted
- Setup tab: status shows Watching; diagnostics list version and counts

Settings changes apply within ~2 seconds, no restart, no files to edit.
