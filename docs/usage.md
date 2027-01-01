# Usage

[Shortcode](../README.md) · [Install](install.md) · **Usage** · [Settings](settings.md) · [Linux](../linux/README-linux.md) · [Development](development.md)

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

Shortcode knows the names that GitHub uses, such as `:+1:` and `:thumbsup:`. It looks for these, in this order:

1. The exact name, then names that start with what you typed
2. Names that contain it, and keywords: `:launch` finds 🚀
3. Words of the description
4. Similar names, if [fuzzy matching](settings.md#typing) is on: `:thmbup` finds 👍

What you use often moves up.

## The window

Choose **Open Shortcode…** in the menu bar, or press the [keyboard shortcut](settings.md#typing) if you turned one on. You can type a search at once.

| Tab | What it is for |
|---|---|
| Emoji | Search or browse all emoji; click one to copy it. A picture is copied as a file |
| Stats | How many emoji you inserted, and which ones most |
| Settings | [Everything you can change](settings.md) |
| Setup | The Accessibility permission, a place to practice, and details for a bug report |

<p align="center"><img src="assets/stats.png" alt="The Stats tab: 497 emoji inserted, with a bar for each of the most used" width="640" /></p>

## Menu bar

Shortcode has a keycap with a colon in the menu bar and no icon in the Dock while its window is closed.

| Item | What it does |
|---|---|
| Open Shortcode… | Opens the window, or brings it to the front |
| Settings… | Opens the window on the Settings tab |
| Pause / Resume | Stops or continues looking at what you type; the menu bar shows ⏸ |
| Accessibility Settings… | Opens that page of System Settings |
| Quit Shortcode | Stops Shortcode |

Closing or quitting the window does not stop Shortcode.

## Commands

You need no terminal to use Shortcode, but the app has a few commands. On macOS, its program is inside the app:

```sh
alias shortcode=/Applications/Shortcode.app/Contents/MacOS/shortcode
```

| Command | Purpose |
|---|---|
| `shortcode search <word>` | Print matching emoji |
| `shortcode stats` | Print your most used emoji |
| `shortcode browse` | Open the window |
| `shortcode config` | Print where the settings are |
| `shortcode doctor` | Check the permission |
| `shortcode version` | Print the version |
| `shortcode` | Start Shortcode itself |

## Privacy

Accessibility lets an app see what you type, so here is what Shortcode does with it:

- **Looks for emoji names.** It remembers the letters after a `:` until you insert an emoji or type something else. It does not store what you type.
- **Finds the text cursor**, to put the popup next to it.
- **Inserts the emoji** as if you typed it. For an image or GIF it uses the clipboard and <kbd>⌘V</kbd>, then puts back what you had copied.
- **Asks the browser for the address of the page**, only if you [pause on websites](settings.md#pause-on-websites), and only when you type a `:`. It uses the name of the website and stores nothing.
- **Takes the keyboard shortcut**, if you turned one on, to open its window.
- **Stays out of password fields.** While macOS protects a field, Shortcode ignores every key.

It keeps your settings, emoji packs and a count per shortcode in `~/Library/Application Support/Shortcode`. It has no code that uses the network.

## Known limits

- **Websites in some browsers:** not every browser tells which page is open, so [pausing on a website](settings.md#pause-on-websites) does not work in all of them.
- **Apps that hide the text cursor:** some apps, often built with Electron or Java, do not tell macOS where it is. The popup then opens at the mouse pointer.
- **Password managers:** some protect the keyboard for as long as they are unlocked. Shortcode does nothing anywhere until they lock again.
- **Apps that ignore simulated typing:** some games, remote desktops and virtual machines do not receive the emoji.
- **Images, GIFs and emoji packs** work only in apps that accept a pasted image.
