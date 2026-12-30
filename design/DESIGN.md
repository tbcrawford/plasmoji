# Plasmoji design system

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
| `TYPE_BODY_STRONG` | 13 | semibold | selected segment, banner, nav active |
| `TYPE_HEADING` | 15 | semibold | card headings, grid heading |
| `TYPE_BRAND` | 16 | bold | sidebar brand |
| `TYPE_TITLE` | 20 | bold | page titles |
| `TYPE_STAT` | 24 | bold | stat card values |
| `TYPE_TILE_EMOJI` | 28 | regular | emoji grid glyphs |
| `TYPE_HERO_EMOJI` | 44 | regular | Setup hero droplet, empty states |

Emoji glyphs inside controls (skin-tone segments) use
`TYPE_HEADING` so they sit on the same baseline rhythm as text.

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
the switch. Border 1pt everywhere; selected segment 1.5pt accent.

## Icon sizes

| Token | Size | Used for |
|---|---|---|
| `ICON_INLINE` | 14 | affordances inside rows/buttons (plus, x, check, chevron) |
| `ICON_NAV` | 16 | sidebar navigation |
| `ICON_APP` | 24 | real app icons in lists |
| `ICON_EMPTY` | 32 | empty-state icon |

UI iconography is **Lucide** (ISC license; SVG sources in
`browse/icons/src/`), inked to text color; selected/active states
use white or accent. Emoji are content, not iconography: category
chips, tiles, and the brand droplet keep them. App icons are the
apps' own bundle icons.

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
  fallback map elsewhere; `View.image` needs an uploaded RGBA
  texture the `ui.app.run` runner does not expose. Neither is
  used: Lucide canvas strokes keep one icon set on both
  platforms. Linux app lists show monogram tiles (no host
  file-icon lookup exists there).

Layout corollary: `Box.w` defaults to **Fill**.
A helper row that should hug its content (icon actions, chips)
must say `w: .Hug`, or beside a `v.space()` the two Fill children
split the leftover width and the affordance floats mid-row,
shifting with label length.

## Controls

| Token | Value | Notes |
|---|---|---|
| `CONTROL_SEGMENTED_H` | 28 | segments flex to fill; never fixed-width |
| `CONTROL_BUTTON_H` | 28 | primary/ghost/danger via padding |
| `CONTROL_FIELD_H` | 32 | search and form fields |
| `CONTROL_CHIP_H` | 28 | category + kind chips |
| `TOGGLE_W` × `TOGGLE_H` | 38 × 22 | macOS switch proportions, knob 18, inset 2 |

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
- Accent pink is only for selection, the switch and the primary button.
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
