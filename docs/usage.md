# Usage

[Plasmoji](../README.md) · [Install](install.md) · **Usage** · [Settings](settings.md) · [Linux](../linux/README-linux.md) · [Development](development.md)

## Typing

Type `:` and the start of a name. The popup opens next to your text with up to eight matches.

| Key | What it does |
|---|---|
| <kbd>Return</kbd> or <kbd>Tab</kbd> | Inserts the chosen match |
| `:` | Inserts the chosen match, as in `:tada:` |
| <kbd>↓</kbd> and <kbd>↑</kbd> | Choose another match |
| <kbd>Esc</kbd> | Closes the popup and leaves your text |
| <kbd>Space</kbd> | Closes the popup and leaves your text |

You can also click a match. The `:` counts only at the start of a word, so `10:30` and `https://` do nothing. When nothing matches, every key goes to the app as usual.

Plasmoji knows the shortcodes that GitHub uses, such as `:+1:` and `:thumbsup:`. It looks for these, in this order:

1. The exact name, then names that start with what you typed
2. Names that contain it, and keywords: `:launch` finds 🚀
3. Words of the description
4. Similar names, if [fuzzy matching](settings.md#typing) is on: `:thmbup` finds 👍

What you use often moves up.

## The window

Choose **Open Plasmoji…** in the menu bar.

| Tab | What it is for |
|---|---|
| Emoji | Search or browse all emoji; click one to copy it |
| Stats | How many emoji you inserted, and which ones most |
| Settings | [Everything you can change](settings.md) |
| Setup | The Accessibility permission, a place to practice, and details for a bug report |

<p align="center"><img src="assets/stats.png" alt="The Stats tab: 497 emoji inserted, with a bar for each of the most used" width="640" /></p>

## Menu bar

Plasmoji has a droplet in the menu bar and no icon in the Dock while its window is closed.

| Item | What it does |
|---|---|
| Open Plasmoji… | Opens the window, or brings it to the front |
| Settings… | Opens the window on the Settings tab |
| Pause / Resume | Stops or continues looking for shortcodes; the droplet shows ⏸ |
| Accessibility Settings… | Opens that page of System Settings |
| Quit Plasmoji | Stops Plasmoji |

Closing or quitting the window does not stop Plasmoji.

## Commands

You need no terminal to use Plasmoji, but the app has a few commands. On macOS, its program is inside the app:

```sh
alias plasmoji=/Applications/Plasmoji.app/Contents/MacOS/plasmoji
```

| Command | Purpose |
|---|---|
| `plasmoji search <word>` | Print matching emoji |
| `plasmoji stats` | Print your most used emoji |
| `plasmoji browse` | Open the window |
| `plasmoji config` | Print where the settings are |
| `plasmoji doctor` | Check the permission |
| `plasmoji version` | Print the version |
| `plasmoji` | Start Plasmoji itself |

## Privacy

Accessibility lets an app see what you type, so here is what Plasmoji does with it:

- **Looks for shortcodes.** It remembers the letters after a `:` until you insert an emoji or type something else. It does not store what you type.
- **Finds the text cursor**, to put the popup next to it.
- **Inserts the emoji** as if you typed it. For an image or GIF it uses the clipboard and <kbd>⌘V</kbd>, then puts back what you had copied.
- **Stays out of password fields.** While macOS protects a field, Plasmoji ignores every key.

It keeps your settings and a count per shortcode in `~/Library/Application Support/Plasmoji`. It has no code that uses the network.

## Known limits

- **Apps that hide the text cursor:** some apps, often built with Electron or Java, do not tell macOS where it is. The popup then opens at the mouse pointer.
- **Password managers:** some protect the keyboard for as long as they are unlocked. Plasmoji does nothing anywhere until they lock again.
- **Apps that ignore simulated typing:** some games, remote desktops and virtual machines do not receive the emoji.
- **Images and GIFs** work only in apps that accept a pasted image.
