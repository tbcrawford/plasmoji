# Install

[Shortcode](../README.md) · **Install** · [Usage](usage.md) · [Settings](settings.md) · [Linux](../linux/README-linux.md) · [Development](development.md)

## Requirements

- macOS 15 or later on Apple silicon
- The Accessibility permission, which [Setup](#accessibility) helps you turn on

For Linux, see [its own page](../linux/README-linux.md).

## With Homebrew

```sh
brew install --cask tbcrawford/tap/shortcode
```

If Shortcode is already in Applications from a download or a build, quit it and move it to the Trash first. Homebrew does not replace an app it did not install. Your settings stay.

## From a release

Download the `.dmg` from the [latest release](https://github.com/tbcrawford/shortcode/releases/latest), open it and drag Shortcode to Applications. To check the download, get the `.sha256` file too and run this in the same folder:

```sh
shasum -a 256 -c Shortcode-*.dmg.sha256
```

## From source

Building needs [Blood](https://github.com/anomalyco/blood), a pre-alpha language, and Swift 6.3 or newer, which comes with Apple's Command Line Tools 26.4. The build installs the Blood version that [`workspace.blood`](../workspace.blood) names if you have another one.

```sh
git clone https://github.com/tbcrawford/shortcode.git && cd shortcode
./tool install
```

This builds the app, puts it in `/Applications` and opens it. Run it again to update; the app it replaces is kept in `build/previous.app`.

## First launch

### Open Anyway

Shortcode is not notarized, because it has no Apple Developer ID. macOS therefore blocks a copy that was downloaded, also by Homebrew:

1. Open Shortcode and dismiss the warning.
2. Open System Settings > Privacy & Security and click **Open Anyway**.

Or remove the mark that macOS puts on downloads:

```sh
xattr -dr com.apple.quarantine /Applications/Shortcode.app
```

A copy that you build yourself is not blocked.

### Accessibility

Shortcode opens on its **Setup** tab:

1. Click **Open Accessibility Settings**.
2. Turn on the switch next to Shortcode.
3. Go back to Shortcode. It notices the change by itself.

Until then, the keycap in the menu bar has a `!` next to it. Shortcode needs no other permission. [Privacy](usage.md#privacy) explains what it uses this one for.

### Open at login

Shortcode does not add itself to your login items. To do that, open System Settings > General > Login Items and add Shortcode under **Open at Login**.

## Update

| Installed with | Update with |
|---|---|
| Homebrew | `brew upgrade --cask shortcode`, which quits Shortcode; open it again afterwards |
| A release | Quit Shortcode and replace it with the app in the new `.dmg` |
| Source | `git pull && ./tool install` |

Shortcode does not look for updates itself. An update keeps your settings.

> [!NOTE]
> Releases, 0.3.0 included, are still signed without an Apple Developer ID. After an update macOS may therefore ask you to allow Accessibility again, or the popup may no longer appear although the switch is on. Open System Settings > Privacy & Security > Accessibility, remove Shortcode with **−** and add it again with **+**.

## From Plasmoji

Shortcode was called Plasmoji before version 0.2.0. It has a new identifier, so macOS sees a new app:

1. Quit Plasmoji from its menu, and replace it. `brew upgrade` does that for the Homebrew cask, and `./tool install` for a build from source. If you used the `.dmg`, move Plasmoji to the Trash yourself.
2. Open Shortcode and [allow it](#first-launch) once more. In Accessibility, you can remove Plasmoji from the list.
3. If Plasmoji opened at login, [add Shortcode](#open-at-login) instead.

Your settings, shortcodes and stats come along: the first time it starts, Shortcode renames `~/Library/Application Support/Plasmoji` to `Shortcode`, unless there is a folder with that name already. Do not run both apps at the same time, or both will insert the emoji.

## Uninstall

```sh
brew uninstall --cask shortcode         # keeps your settings
brew uninstall --cask --zap shortcode   # moves them to the Trash too
```

Without Homebrew, quit Shortcode and move it to the Trash. Your settings and stats are in `~/Library/Application Support/Shortcode`.
