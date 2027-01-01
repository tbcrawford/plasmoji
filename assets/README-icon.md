# Shortcode icon

The app icon is a keycap with a colon, the key that starts a shortcode. The menu bar has the same keycap in black and transparent: a template image that macOS tints to match the menu bar.

The art is finished. Use it as it is:

| File | Used for |
|---|---|
| `AppIcon.appiconset/` | The app icon, 16 to 1024 pixels: the README and Linux use its pictures directly |
| `MenuBarIcon.imageset/` | The menu bar, 18 points at 1x, 2x and 3x |
| `MenuBarIcon-template.svg` | The shapes of the menu bar icon, which `brand_mark` in `browse/view.blood` draws inside the window |

These are made from it:

| File | Used for |
|---|---|
| `Shortcode.icns` | The macOS app and its disk image, with the pictures in `AppIcon.appiconset/` except `icon_16x16.png` and `icon_32x32.png`: with those, macOS puts the icon on a gray tile on screens that are not Retina |
| `icon-48.png` | Linux, which wants a size that the set does not have |

After a change to `AppIcon.appiconset/`, run `./tool gen brand` on a Mac and commit what it makes. After a change to the SVG, change `brand_mark` too.
