# Plasmoji

Rocket-style `:shortcode:` emoji typer in Blood (version pinned in
`workspace.blood`).
macOS first, Linux second. Run `blood guide` for syntax/laws.

## Architecture

Blood workspace, three packages. Product logic is Blood; native shells
are dumb OS glue; the window owns everything user-facing (no config-file
editing, no CLI-only data).

- `core/` (`plasmoji_core`, pure, no caps): `entry` (dataset model,
  skin tones), `data_table` (generated from gemoji by
  `scripts/gen_data.py` — never hand-edit), `search` (ranking, popular
  set, categories), `trigger` (the `:query:` state machine), `config`
  (settings storage format: parse + serialize, round-trip tested),
  `stats` (usage counts).
- `app/` (`plasmoji`): `main` (entry + dispatch), `daemon` (event loop,
  menu actions, popup/insert), `cli` (power-user commands that point
  back at the window), `paths` (shared files: settings storage, status
  heartbeat, tab requests, onboarded marker), `shell` (FFI surface),
  `native/` (macOS ObjC + Linux C behind `plasmoji_shell.h`).
- `browse/` (`plasmoji_browse`, pkg/ui): `main` (window entry),
  `state` (Tab/Permission/CustomKind enums, State, Msg, persistence),
  `update` (one exhaustive match), `view` (palette, styles, sidebar,
  shared widgets), `platform` (config dir, clipboard, Accessibility
  pane), `apps` (installed-app discovery for the excluded-apps
  picker: .app/Info.plist on macOS, .desktop on Linux, parsing
  tested), `tabs/` (one file per tab: emoji, stats, settings, setup).
  `design/DESIGN.md` is the sizing specification and the record of
  settled UI choices (tokens in browse/view.blood).
  UI icons are Lucide (ISC): SVGs in `browse/icons/src/`,
  compiled to canvas strokes in `browse/icons.blood` by
  scripts/gen_icons.py (never IconKind.File on a loose image —
  that renders a generic document; see design/DESIGN.md).
  Emoji are content, never chrome iconography.

Daemon ↔ window coordination is small files in the config directory
(see `app/paths.blood`): the daemon hot-reloads settings storage the
Settings tab writes, writes a status heartbeat the Setup tab polls,
drops tab requests for menu items, and opens Setup on first run.

Conventions: typed enums over stringly state; small single-purpose
functions; pure logic in core, effects at the edges (`needs` says
where); doc comments explain why; tests colocated with their logic.
Linux shell dlopens libXtst (never link it). The macOS shell only
compiles on a Mac: from Linux, claim gates and logic tests only, never
visual verification. The release number lives in
`core/version.blood`; no source string names the Blood version.

## Commands

`./tool` is the one entry point; `./tool help` lists everything. Build
output goes in `build/` (gitignored).

- `./tool verify` is the gate before every commit: `check` (typecheck,
  lint, test), `shots` and `e2e`, side by side, in 10 to 25 s. Then open
  `build/INDEX.md`: it lists every picture, description, lint finding and
  typing result. Exit 77 means a part was skipped, which is not a pass.
- `./tool shots [NAME...]` draws the window and the popup in every
  scenario without a visible window. A changed description fails and
  prints the picture before and after. Look at both; if the change is
  meant, run it with `--accept` and commit `browse/verify/expected/`.
- `./tool watch` while changing the window: each save renders the four
  tabs to `build/preview/*.png` with no visible window. Look at them.
- `./tool gen` after changing an SVG in `browse/icons/src/` or
  `scripts/gen_*.py`.
- `./tool install` only when the user asks: it replaces the app in
  /Applications.

How verification works:

- `browse/verify/`: `scenarios` (one scenario is one picture, reached by
  real input), `main` (drives the window's own `draw` and `on`), `describe`
  (the text: elements, accessibility roles, colors, lint). A new state or a
  fixed visual defect gets a scenario here.
- `expected/` records what is there today, known defects included. It is
  not a list of what is right.
- Positions come from real fonts, so a macOS update can change them all.
  Accept that in a commit of its own.
- `app/verify/popup.m` draws the real popup view. `app/verify/e2e.m` is an
  off-screen app that types at the real daemon, which it confines to
  itself. `KnownDefect` there fails once the defect is fixed; make it an
  `Expect` then.
- `e2e` cannot cover image inserts (they use the clipboard), the menu bar
  menu, clicks on the popup, or its place next to the caret.

Rules for agents:

- Never start the daemon, or `plasmoji doctor`, which opens the same
  key tap, without `PLASMOJI_TARGET_PID`. It inherits
  your terminal's Accessibility grant and would read everything the
  user types. `./tool run` refuses to when it has no terminal.
- Never run a built binary without `PLASMOJI_CONFIG_DIR`: it would use
  the user's real settings and stats. `plasmoji-browse` opens a window
  for any argument it does not know, `--help` included; to render
  without one, pass `--headless-render FILE.png --frames 2`.
- Run `blood check` alone before starting other `blood` commands in
  parallel. Together, right after an edit, they can fail with "source
  was superseded by a newer owner".
