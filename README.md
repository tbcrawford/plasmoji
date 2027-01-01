<p align="center"><img src="assets/AppIcon.appiconset/icon_256x256.png" alt="The Shortcode icon: a light gray keycap with a colon" width="128" /></p>

<h1 align="center">Shortcode</h1>

<p align="center"><strong>Slack-style <code>:tada:</code> emoji in every Mac app, written in <a href="https://github.com/anomalyco/blood">Blood</a></strong></p>

<p align="center">
  <a href="https://github.com/tbcrawford/shortcode/releases/latest"><img src="https://img.shields.io/github/v/release/tbcrawford/shortcode?label=release&color=344ec4" alt="Latest release" /></a>
  <a href="https://github.com/tbcrawford/shortcode/actions/workflows/ci.yml"><img src="https://github.com/tbcrawford/shortcode/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status" /></a>
  <a href="docs/install.md#requirements"><img src="https://img.shields.io/badge/macOS_15+-Apple_silicon-black?logo=apple" alt="macOS 15 or later on Apple silicon" /></a>
</p>

<p align="center">
  <a href="docs/install.md">Install</a> ·
  <a href="docs/usage.md">Usage</a> ·
  <a href="docs/settings.md">Settings</a> ·
  <a href="linux/README-linux.md">Linux</a> ·
  <a href="docs/development.md">Development</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/demo-dark.gif" />
    <img src="docs/assets/demo-light.gif" alt="Typing :smi in a text window opens a list of matches next to the text; the arrow keys and Return insert 😃. Typing :tada: becomes 🎉. Typing :bye inserts a saved sign-off." width="720" />
  </picture>
</p>

Type `:` and the start of a name in any text field, and Shortcode shows the matches right where you are typing. Pick one, and what you typed turns into the emoji. It is a small, free and open-source app that lives in your menu bar.

## Install

You need a Mac with Apple silicon and macOS 15 or later.

```sh
brew install --cask tbcrawford/tap/shortcode
```

Or download the `.dmg` from the [latest release](https://github.com/tbcrawford/shortcode/releases/latest) and drag Shortcode to Applications.

Then open Shortcode. The first time, macOS asks for two things:

1. **Allow the app.** Shortcode is not notarized by Apple, so macOS blocks it once. Dismiss the warning, then click **Open Anyway** in System Settings > Privacy & Security.
2. **Turn on Accessibility.** Shortcode needs it to see what you type and to insert emoji in other apps. Its Setup tab opens the right settings page and tells you when it works.

Did you use Plasmoji? That was this app's earlier name. [Your settings come along](docs/install.md#from-plasmoji).

> [!NOTE]
> An app with this permission can see what you type. Shortcode looks only for emoji names after a `:`, ignores password fields and never uses the network. Read [what it does with your typing](docs/usage.md#privacy).

## Use it

| Type | Get |
|---|---|
| `:tada:` | 🎉 as soon as you type the second `:` |
| `:smi` then <kbd>Return</kbd> or <kbd>Tab</kbd> | 😄, the first match |
| `:smi` then <kbd>↓</kbd> <kbd>↓</kbd> <kbd>Return</kbd> | 😃, the third match |
| `:thmbup:` | 👍, even with a typo |
| <kbd>Esc</kbd> | The list closes and your text stays |

The matches you use most move up the list. To start with, Shortcode is paused in Slack, Terminal and iTerm2; [change that in Settings](docs/settings.md#pause-in-apps).

## More than a popup

Choose **Open Shortcode…** from the keycap in the menu bar to browse all 1,870 emoji, or search by name or keyword. You can also turn on a [keyboard shortcut](docs/settings.md#typing) that opens it from any app. Click one to copy it.

<p align="center"><img src="docs/assets/emoji.png" alt="The Emoji tab: a search field, categories, and the emoji you use most" width="680" /></p>

Add your own shortcodes for text snippets, images and GIFs, import a [pack of pictures](docs/settings.md#emoji-packs), and choose a skin tone or another trigger than `:`. The [Stats tab](docs/usage.md#the-window) shows which emoji you use most.

<p align="center"><img src="docs/assets/settings.png" alt="The Settings tab: trigger, skin tone, fuzzy matching, keyboard shortcut, paused apps and websites, your shortcodes and emoji packs" width="680" /></p>

## Compared with Rocket

[Rocket](https://matthewpalmer.net/rocket/) is the Mac app that inspired this one. The difference is mostly what is free:

| | Shortcode | Rocket |
|---|:-:|:-:|
| Shortcodes in any app, skin tones | Free | Free |
| Window to search and browse | Free | Pro |
| Your own shortcodes, snippets, images and GIFs | Free | Pro |
| Import a pack of pictures from a .zip or a folder | [Free](docs/settings.md#emoji-packs) | Not stated |
| Usage stats | Free | Pro |
| Pause on certain websites | [Free](docs/settings.md#pause-on-websites) | Yes |
| Dates and times in snippets | [Free](docs/settings.md#dates-and-times-in-a-text) | Pro |
| Automatic updates | No, use `brew upgrade` | Yes |
| Open source | Yes, [MIT](LICENSE) | Not stated |
| Notarized by Apple | No, [allow it once](docs/install.md#open-anyway) | Not stated |

Rocket Pro costs $10. This is from Rocket's website in December 2026; "Not stated" means that the website does not say.

## Documentation

- [Install](docs/install.md): first launch, updates, source and removal
- [Usage](docs/usage.md): typing, the menu bar, commands, privacy and limits
- [Settings](docs/settings.md): trigger, paused apps, snippets and images
- [Linux](linux/README-linux.md): shortcodes on X11, and a picker window on Wayland
- [Development](docs/development.md): design, tests and releases

## License

[MIT](LICENSE). Shortcode is written in [Blood](https://github.com/anomalyco/blood). Emoji names come from GitHub's [gemoji](https://github.com/github/gemoji) ([MIT](core/LICENSE-gemoji.txt)) and the icons in the window from [Lucide](https://lucide.dev) ([ISC](browse/icons/LICENSE-lucide.txt)).
