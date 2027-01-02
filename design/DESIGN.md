# Shortcode design system

The sizes and colors of the window are named constants and functions at the
top of `browse/view.blood`. Use those, and build controls from the widgets in
that file. `./tool check` refuses other font sizes and colors. A new token
needs a reason.

Base unit 4pt. Type follows macOS conventions: 13pt body is the system size,
and 11pt is the smallest legible caption.

The popup has its own colors: on macOS (`PopupView.swift` in `shell/mac`) it
follows the system's appearance, and on Linux (`shell/linux/linux.c`) it is
always dark.

Text has a contrast of at least 4.5:1 on its background. White on
`accent()` has less: use `primary()`.

## Icons

- UI icons are **Lucide** (ISC), inked to the text color, or white or
  accent when selected. `ui_icon` draws them as canvas strokes, which are
  crisp at any size on both platforms.
- Emoji are content, never chrome iconography: category chips and tiles keep
  them. Pictures of packs and image shortcodes are content too.
- The app's own mark is `brand_mark`, only next to the app's name.
- An app's icon is `IconKind.File` with the path of its `.app`.
  **On any other file that is a trap**: it shows the Finder icon *for* the
  file, so a `.png` or an `.icns`, also one inside a bundle, is a generic
  document. On Linux it is a placeholder glyph, so app lists show monogram
  tiles there.
- `IconKind.Symbol` is SF Symbols on macOS and a few Unicode characters
  elsewhere, so we do not use it.

## Layout

Controls, chips, tiles and bars fill the width. Nothing may clip in a window
600pt wide, which the `*-narrow` scenarios draw: controls shrink instead.

`Box.w` defaults to **Fill**. A row that should hug its content (icon actions,
chips) must say `w: .Hug`. Otherwise it shares the leftover width with a
`v.space()` beside it and floats mid-row.

Judge the real rendered window, never an imitation of it: an HTML mock-up
draws labels and icons that pkg/ui does not.

## Settled choices

Decided over many rounds of review. Change them on purpose, not by
accident.

- Section labels sit outside the cards, and an Add action sits in its
  section's header row, never in a footer row of its own.
- Accent cobalt is only for selection, the switch, bars, banners, check
  marks and the primary button.
- An error in a form is amber (`warn()`), not the accent.
- The user-facing word for excluded apps is "pause".
- The app picker is a page with one way out (Done). Bundle IDs stay
  behind "Add by bundle ID…".
- Stats rows show the alias and its share, not the formal emoji name.
