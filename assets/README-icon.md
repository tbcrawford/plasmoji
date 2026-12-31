# Shortcode icon

The app icon is `:)`: the colon that starts a shortcode, and a smile in emoji gold, on a dark key. The menu bar has the same mark in black and transparent, a template image that macOS tints to match the menu bar.

| File | Used for |
|---|---|
| `icon.svg`, `menubar.svg` | The sources; change these |
| `Shortcode.icns` | The macOS app, 16 to 1024 pixels |
| `icon-1024.png` | Anywhere that wants one large picture |
| `icon-256.png` | The README and Linux |
| `menubar.png`, `menubar@2x.png` | The menu bar, 18 points |

After a change, run `./tool gen brand` on a Mac and commit what it draws. `brand_mark` in `browse/view.blood` draws the mark inside the window, with the shapes of `menubar.svg`.
