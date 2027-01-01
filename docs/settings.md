# Settings

[Shortcode](../README.md) · [Install](install.md) · [Usage](usage.md) · **Settings** · [Linux](../linux/README-linux.md) · [Development](development.md)

Choose **Settings…** in the menu bar. Changes are saved at once and work within a few seconds; there is no file to edit.

<p align="center"><img src="assets/settings.png" alt="The Settings tab" width="640" /></p>

## Typing

| Setting | Notes |
|---|---|
| Trigger | The character that starts a shortcode: `:`, `;`, `.`, `/`, or one of your own under **Other** |
| Skin tone | For every emoji that has one |
| Fuzzy matching | Finds an emoji in spite of a typo; on by default |
| Keyboard shortcut | Opens the window from any app: <kbd>⌃</kbd><kbd>⇧</kbd><kbd>Space</kbd>, <kbd>⌥</kbd><kbd>⇧</kbd><kbd>Space</kbd> or <kbd>⇧</kbd><kbd>⌘</kbd><kbd>Space</kbd>; off by default |

While a keyboard shortcut is on, no other app gets those keys. It works in paused apps too.

## Pause in apps

Shortcode does nothing in the apps on this list. It starts with Slack, which has this feature itself, and with Terminal and iTerm2, where `:` often means something else.

Click **Add app…** to choose from your installed apps, or **×** to remove one from the list. To pause Shortcode everywhere, use **Pause** in the menu bar.

## Pause on websites

Click **Add site…** and type a website, such as `example.com`, or paste an address. Shortcode then does nothing in the pages of that site and its subdomains, such as `docs.example.com`. The address bar still works.

Shortcode asks the browser which page you are typing in, through Accessibility, when you type a `:`. Safari, Chrome, Firefox and browsers built like them should tell it. Arc does not. When a browser does not answer, Shortcode works as usual, so for that one pause the whole app.

## Your shortcodes

Click **Add shortcode…**, choose what it inserts and give it a name:

| Kind | Inserts | Example |
|---|---|---|
| Text | Any text; `\n` starts a new line | `:shrug:` for `¯\_(ツ)_/¯` |
| Image / GIF | A PNG, JPEG, TIFF or GIF file, by its path | `:party:` for `/Users/sam/Pictures/party.gif` |

Yours wins when an emoji has the same name. Click one in the list to change it. An image is not copied, so leave the file where it is.

### Dates and times in a text

Shortcode fills these in when you insert the text:

| Write | Get, on Thursday 9 July 2026 at 18:05 |
|---|---|
| `{date}` | 2026-07-09 |
| `{time}` | 18:05 |
| `{date+7}` or `{date-1}` | 2026-07-16 or 2026-07-08: that many days later or earlier |
| `{date:EEEE, MMMM d}` | Thursday, July 9 |
| `{time:h:mm a}` | 6:05 PM |
| `{date+1:EEEE}` | Friday |

After the `:` you choose the format, with these letters:

| Letters | Meaning | Example |
|---|---|---|
| `yyyy`, `yy` | Year | 2026, 26 |
| `MMMM`, `MMM`, `MM`, `M` | Month | July, Jul, 07, 7 |
| `dd`, `d` | Day | 09, 9 |
| `EEEE`, `EEE` | Day of the week | Thursday, Thu |
| `HH`, `H`, `hh`, `h` | Hour, of 24 or of 12 | 18, 18, 06, 6 |
| `mm`, `ss`, `a` | Minute, second, AM or PM | 05, 00, PM |

Put other words in a format between single quotes: `{time:H 'hours'}`. Names of days and months are in English. Anything else between braces stays as you wrote it. Before this existed, `{date}` and `{time}` were plain text; a snippet that has them now gets the date or time.

## Emoji packs

Click **Import…** and choose a `.zip` or a folder of pictures. Each picture becomes a shortcode with the name of its file: `Blob Wave.gif` is `:blob_wave:`. They show up in the popup and in the **Packs** category of the window, and are inserted like your own images.

- Shortcode takes PNG, JPEG and GIF files of up to 2 MB, and up to 5,000 files or 200 MB in a pack. It does not take WebP. It says what it skipped.
- When two files have the same name, the second gets a number. When an emoji or a shortcode of yours has the same name, that one comes first.
- The pictures are copied to the settings folder, so you can delete the original. The trash can next to a pack deletes the copies.

## Where it is stored

Settings and stats are in `~/Library/Application Support/Shortcode`. To use the same settings on another Mac, copy `config.txt` and the `packs` folder from there.
