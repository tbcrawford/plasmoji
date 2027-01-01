# Shortcode icon

The app icon is what Shortcode does: `:s`, the start of a shortcode, in a dark field, and the emoji it becomes, as a sticker on cobalt. The menu bar has only the `:s`, in black and transparent: a template image that macOS tints to match the menu bar.

| File | Used for |
|---|---|
| `icon.svg`, `menubar.svg` | The sources; change these |
| `Shortcode.icns` | The macOS app, 16 to 1024 pixels |
| `icon-1024.png` | Anywhere that wants one large picture |
| `icon-256.png` | The README and Linux |
| `menubar.png`, `menubar@2x.png` | The menu bar, 18 points |

After a change, run `./tool gen brand` on a Mac and commit what it draws. `brand_mark` in `browse/view.blood` draws the mark inside the window, with the shapes of `menubar.svg`.
