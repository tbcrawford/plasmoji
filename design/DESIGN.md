# Shortcode design system

One sizing specification for the whole window, so nothing is
randomly big or small. Tokens live as named constants at the top of
`browse/view.blood` (single source); tabs use tokens, never magic
numbers. If a size isn't in this table, it doesn't ship — add a
token here first, with a reason.

Base unit 4pt. Type follows macOS conventions (13pt body is the
system size; 11pt is the smallest legible caption).

## Type scale

| Token | Size | Weight | Used for |
|---|---|---|---|
| `TYPE_CAPTION` | 11 | regular | helper text, tile aliases, counts, version |
| `TYPE_LABEL` | 12 | medium | chips, section labels (semibold, uppercase) |
| `TYPE_BODY` | 13 | regular | row labels, field text, buttons |
| `TYPE_BODY` | 13 | semibold | selected segment, banner, nav active |
| `TYPE_HEADING` | 15 | semibold | card headings, grid heading |
| `TYPE_BRAND` | 16 | bold | sidebar brand |
| `TYPE_TITLE` | 20 | bold | page titles |
| `TYPE_STAT` | 24 | bold | stat card values |
| `TYPE_TILE_EMOJI` | 28 | regular | emoji grid glyphs |

Emoji glyphs inside controls (skin-tone segments) use
`TYPE_HEADING` so they sit on the same baseline rhythm as text.

## Colors

The palette is dark slate and cobalt. The functions are in
`browse/view.blood`. Never use `ui.Theme.dark()`: it is neutral grey, with a red
accent. Text on any of these backgrounds has a contrast of at least 4.5:1.

| Function | Color | Used for |
|---|---|---|
| `bg()` | `#0f121a` | the window; the sidebar mixes in 55% `surface()` |
| `surface()` | `#171c28` | cards, tiles, fields, chips, secondary buttons |
| `border()` | `#272f42` | borders, dividers, the switch when off, the empty part of a bar |
| `track()` | `#535f80` | behind the segments of a control; light, so that 👍🏿 is easy to see |
| `track_hover()` | `#5568a5` | a hovered segment: 30% `accent()` on `track()` |
| `track_chosen()` | `#5870c9` | the selected segment: 60% `accent()` on `track()` |
| `ink()` | `#f1f4fc` | text |
| `white()` | `#ffffff` | text on a selection or a primary button, the border of the selected segment, the switch's knob, the app's mark |
| `muted()` | `#9aa4bd` | secondary text and icons |
| `accent()` | `#5b7cfa` | selection border, the switch when on, bars, check icons |
| `accent_soft()` | `#20294b` | selected and hovered backgrounds, banners: `accent()` at 22% on `bg()` |
| `primary()` | `#344ec4` | primary button; 12% white when hovered |
| `good()` | `#34d399` | "Watching", permission granted |
| `warn()` | `#fbbf24` | "Needs permission", errors in a form |

A field sets no text color, because its hint would then have it too.

The popup on macOS (`shell/mac/popup.blood`) follows the system's appearance:

| Part | Light | Dark |
|---|---|---|
| Background | `#f8f9fc` | `#141824` |
| Border | `#d6dce8` | `#2b344a` |
| Shortcode, and symbols without a color | `#141824` | `#f1f4fc` |
| Name | `#535e78` | `#9aa4bd` |
| Chosen row | `#344ec4` | `#344ec4` |
| On the chosen row | `#ffffff`, the name at 75% | the same |

On Linux (`shell/linux/linux.c`) it is always dark: `#141824`, text `#f1f4fc`,
shortcodes `#dce5ff`, and `#2c42a3` for the chosen row and the border.

## Spacing scale

`SPACE_XS` 4 · `SPACE_SM` 8 · `SPACE_MD` 12 · `SPACE_LG` 16 ·
`SPACE_XL` 20 · `SPACE_XXL` 24. Gaps, padding, and section rhythm
come only from this scale. Content padding is `SPACE_XXL`
horizontal / `SPACE_XL` bottom; card padding `SPACE_MD`; sidebar
padding `SPACE_MD` (top 46 to clear the traffic lights — the one
justified exception, matching macOS window chrome).

## Radii

`RADIUS_CONTROL` 8 (segments, nav rows, list rows) ·
`RADIUS_CARD` 12 (cards, tiles, banners) · capsule for chips and
the switch. Border 1pt everywhere; selected segment 1.5pt white.

## Icon sizes

| Token | Size | Used for |
|---|---|---|
| `ICON_INLINE` | 14 | affordances inside rows/buttons (plus, x, check, chevron) |
| `ICON_NAV` | 16 | sidebar navigation |
| `ICON_APP` | 24 | real app icons in lists |
| `ICON_BRAND` | 18 | the app's mark in the sidebar |
| `ICON_EMPTY` | 32 | empty-state icon |
| `ICON_HERO` | 44 | the app's mark on the Setup tab |

UI iconography is **Lucide** (ISC license; SVG sources in
`browse/icons/src/`), inked to text color; selected/active states
use white or accent. Emoji are content, not iconography: category
chips and tiles keep them. The app's own mark, a keycap with a colon,
is `brand_mark`: the menu bar icon (`assets/MenuBarIcon-template.svg`) in white,
only next to the app's name. App icons are the apps' own bundle icons.

## Icon rendering (proven mechanisms — do not improvise)

pkg/ui has exactly four icon kinds, and only these render what
you expect (verified against the pkg/ui source and on macOS):

- **Chrome icons: canvas strokes.** `scripts/gen_icons.py`
  compiles each Lucide SVG's 24×24 stroke geometry into
  `browse/icons.blood`; `ui_icon` in view.blood draws it with
  `View.canvas_static` at the token size, stroke width 2 scaled
  with the box, round caps. Crisp at any size, both platforms,
  nothing to bundle or resolve at runtime.
- **App icons: `IconKind.File` with the `.app` bundle path** and
  `IconTint.Native`. The macOS host calls NSWorkspace
  `iconForFile:` — a bundle resolves to its real app icon.
- **`IconKind.File` on a loose file is a trap.** It shows the
  Finder icon *for* that file: a `.png` or `.icns` renders as a
  generic document, never its contents. On Linux it is a placeholder glyph.
  Never point it at image assets, and never at an `.icns` inside
  a bundle — the bundle path is the icon.
- `IconKind.Symbol` is SF Symbols on macOS with a small Unicode
  fallback map elsewhere. Not used: Lucide canvas strokes keep one
  icon set on both platforms. Linux app lists show monogram tiles (no
  host file-icon lookup exists there).

Pictures of packs and image shortcodes are content, not icons. They
are `View.image` with a texture that `browse/pictures.blood` uploads
just before a frame is drawn. That needs the window itself, which
`browse/main.blood` has because it runs the loop by hand. In a tile a
picture fits in `TILE_PICTURE` (32), in a box as high as an emoji
(`TILE_EMOJI_H`, 33); in the popup it fits in the emoji's place.

Layout corollary: `Box.w` defaults to **Fill**.
A helper row that should hug its content (icon actions, chips)
must say `w: .Hug`, or beside a `v.space()` the two Fill children
split the leftover width and the affordance floats mid-row,
shifting with label length.

## Controls

| Token | Value | Notes |
|---|---|---|
| `CONTROL_SEGMENTED_H` | 28 | segments flex to fill; never fixed-width |
| `CONTROL_FIELD_H` | 32 | search and form fields |
| `TOGGLE_W` × `TOGGLE_H` | 38 × 22 | macOS switch proportions, knob 18, inset 2 |

Buttons and chips have no height token: the padding of their style sets it.

## Layout

Window 720×640 default; sidebar `SIDEBAR_W` 160; content flexes.
Segmented controls, chips, tiles, and bars are always flex/fill —
fixed widths only for the label column (`LABEL_COL_W` 120), icon
boxes, and the toggle. Nothing may clip at 600pt window width:
controls shrink proportionally instead of overflowing.

## Settled choices

Decided over many rounds of review. Change them on purpose, not by
accident.

- Section labels sit outside the cards, and an Add action sits in its
  section's header row, never in a footer row of its own.
- Accent cobalt is only for selection, the switch, and the primary button.
- An error in a form is amber (`warn()`), not the accent.
- The user-facing word for excluded apps is "pause".
- The app picker is a page with one way out (Done). Bundle IDs stay
  behind "Add by bundle ID…".
- Stats rows show the alias and its share, not the formal emoji name.

## pkg/ui label traps

- A hug-sized styled button can lose its label on macOS. Build
  segments and kind chips as a container with a text child and
  `on_click`.
- `View.toggle_on` is only a button with a label. With an empty label
  it draws a black square, so the switch is built from rects.
- Judge the real rendered window, never an imitation of it: an HTML
  mock-up draws labels and icons that pkg/ui does not.
