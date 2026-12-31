# Settings

[Plasmoji](../README.md) · [Install](install.md) · [Usage](usage.md) · **Settings** · [Linux](../linux/README-linux.md) · [Development](development.md)

Choose **Settings…** in the menu bar. Changes are saved at once and work within a few seconds; there is no file to edit.

<p align="center"><img src="assets/settings.png" alt="The Settings tab" width="640" /></p>

## Typing

| Setting | Notes |
|---|---|
| Trigger | The character that starts a shortcode: `:`, `;`, `.`, `/`, or one of your own under **Other** |
| Skin tone | For every emoji that has one |
| Fuzzy matching | Finds an emoji in spite of a typo; on by default |

## Pause in apps

Plasmoji does nothing in the apps on this list. It starts with Slack, which has shortcodes itself, and with Terminal and iTerm2, where `:` often means something else.

Click **Add app…** to choose from your installed apps, or **×** to remove one from the list. To pause Plasmoji everywhere, use **Pause** in the menu bar.

## Your shortcodes

Click **Add shortcode…**, choose what it inserts and give it a name:

| Kind | Inserts | Example |
|---|---|---|
| Text | Any text; `\n` starts a new line | `:shrug:` for `¯\_(ツ)_/¯` |
| Image / GIF | A PNG, JPEG, TIFF or GIF file, by its path | `:party:` for `/Users/sam/Pictures/party.gif` |

Yours wins when an emoji has the same name. Click a shortcode in the list to change it. Plasmoji does not copy an image, so leave the file where it is.

## Where it is stored

Settings and stats are in `~/Library/Application Support/Plasmoji`. To use the same settings on another Mac, copy `config.txt` from there.
