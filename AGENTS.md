# Shortcode

Rocket-style emoji typer (`:smile:` becomes 😄) in Blood (version pinned in
`workspace.blood`).
macOS first, Linux second. Run `blood guide` for syntax/laws.

Shortcode, with a capital, is the app; a shortcode is what the user types or
adds. Where a sentence would need both, say "name" or "what you type" for the
second. The app was called Plasmoji before 0.2.0: that name stays only in the
code that moves its settings and removes the old app, and as an alias of 🩸.

## Architecture

Blood workspace, four packages and a program that draws the popup (`shots/`). Shells are
dumb OS glue, in Blood on macOS and in C on Linux; the window owns everything user-facing (no config-file
editing, no CLI-only data).

- `core/` (`shortcode_core`, pure, no caps): `entry` (dataset model,
  skin tones), `data_table` (generated from gemoji by
  `scripts/gen_data.py` — never hand-edit), `search` (ranking, popular
  set, categories), `trigger` (the `:query:` state machine), `config`
  (settings storage format: parse + serialize, round-trip tested),
  `stats` (usage counts), `placeholder` (`{date}` and `{time}` in
  snippets), `site` (which website an address is on), `pack` (emoji
  packs: names, limits, report).
- `app/` (`shortcode`): `main` (entry + dispatch), `daemon` (event loop,
  menu actions, popup/insert), `cli` (power-user commands that point
  back at the window), `paths` (shared files: settings storage, status
  heartbeat, tab requests, onboarded marker; moves Plasmoji's folder).
- `shell/` (`shortcode_shell`): `shell` (the `Shell` service and the event
  protocol), `linux/` (C behind `shortcode_shell.h`) and `mac/`: `cocoa`
  (every system call, nothing else), `state`, `keys` (event tap, typing),
  `popup` (the view), `panel` (its window and place), `menu`,
  `clipboard` (image pastes), `page` (the website being typed in), `window` (opening it), `shell` (the layer).
- `browse/` (`shortcode_browse`, pkg/ui): `main` (window entry),
  `state` (Tab/Permission/CustomKind enums, State, Msg, persistence),
  `menu` (the macOS About item; the rest of the menu bar is pkg/ui's),
  `packs` (importing and deleting emoji packs), `pictures` (textures for
  the grid), `update` (one exhaustive match), `view` (palette, styles,
  sidebar, shared widgets), `platform` (config dir, clipboard, Accessibility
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

In the macOS bundle the window is a nested app
(`Contents/Helpers/Shortcode.app`): macOS reads `LSUIElement`, the menu bar
name and the Dock icon from the bundle a program is in. The daemon opens it
through LaunchServices, which also brings an open one to the front.

Conventions: typed enums over stringly state; small single-purpose
functions; pure logic in core, effects at the edges (`needs` says
where); doc comments explain why; tests colocated with their logic.
Linux shell dlopens libXtst (never link it). From Linux, claim gates and
logic tests only for macOS, never visual verification. The Linux declarations of libXtst and libXft in
`linux.c` are copies: check them against the real headers when they change.

In `shell/mac/`:

- No compiler checks `cocoa.blood` against Apple's headers. A misspelt
  selector or a wrong type crashes when it runs, so run what you add.
- A call that can answer nil returns `Option`; without it nil ends the
  program. That includes the system fonts, on a busy Mac.
- Memory is by hand: `alloc`, `new`, `Create` and `Copy` give something to
  release, the rest lives until the operation's pool drains.
- State is one `std.hot` box. Do not hold it across a call that can run the
  event loop, or a callback finds it taken.
- Every `@c_fn` carries `@target(os: "macos")`, or the Linux build fails.
- Tests never post a key (`new_state(-1)` posts nowhere) and use a private
  pasteboard, never the user's.

The release number lives in
`core/version.blood`; no source string names the Blood version.

## Documentation

`README.md` is the front page: what the app is, how to get it, how it looks.
Details go in one place each: `docs/install.md`, `docs/usage.md`,
`docs/settings.md`, `docs/development.md` and `linux/README-linux.md`, which
the Linux archive ships. Plain words, checked against the code.

## Commands

`./tool` is the one entry point; `./tool help` lists everything. Build
output goes in `build/` (gitignored).

- `./tool verify` is the gate before every commit: `check` (typecheck,
  lint, test), `shots` and `e2e`, side by side. Then open
  `build/INDEX.md`: it lists every picture, description, lint finding and
  typing result. Exit 77 means a part was skipped, which is not a pass.
- `./tool shots [NAME...]` draws the window and the popup in every
  scenario without a visible window. A changed description fails and
  prints the picture before and after. Look at both; if the change is
  meant, run it with `--accept` and commit `browse/verify/expected/`.
- `./tool watch` while changing the window: each save renders the four
  tabs to `build/preview/*.png` with no visible window. Look at them.
- `./tool media` after a change that the pictures in `docs/assets/` show: it
  draws them and the README's animation again. Look at them. The animation is
  the key script in `shots/demo.blood`; the pictures are the `readme-*`
  scenarios, framed by `scripts/media.swift`. Sample data only.
- `./tool gen` after changing an SVG in `browse/icons/src/` or
  `scripts/gen_*.py`; `./tool gen brand` after changing the app icon's
  pictures in `assets/AppIcon.appiconset/`.
- `./tool install` only when the user asks: it replaces the app in
  /Applications.

How verification works:

- `browse/verify/`: `scenarios` (one scenario is one picture, reached by
  real input), `main` (drives the window's own `draw` and `on`), `describe`
  (the text: elements, accessibility roles, colors, lint). A new state or a
  fixed visual defect gets a scenario here.
- `browse/verify/pictures/` is the sample pack. File dialogs and file copies go
  to `ui.desktop.Host.Memory` there and in tests, never to the real ones.
- `expected/` records what is there today, known defects included. It is
  not a list of what is right.
- Positions come from real fonts, so a macOS update can change them all.
  Accept that in a commit of its own.
- `shots/` draws the real popup view (`shell/mac/popup.blood`).
  `app/verify/e2e.m` is an
  off-screen app that types at the real daemon, which it confines to
  itself. `KnownDefect` there fails once the defect is fixed; make it an
  `Expect` then.
- On Linux `e2e` is `app/verify/e2e-x11.sh`: it types into an xterm on a
  private Xvfb display. `shots` only draws there and exits 77, because
  `expected/` is from macOS. CI (`.github/workflows/ci.yml`) turns 77 into a
  warning, so read the warnings of a green run.
- The `websites` group puts its text view in a fake web page. Real browsers
  need a check by hand.
- The `fast` group posts all keys at once, with a pack of 5,000 pictures. It
  fails when a key overtakes a shortcode that is being replaced.
- On macOS `e2e` cannot cover image inserts, the menu bar menu, clicks on the
  popup or its place next to the caret. `blood test` covers their logic
  (`shell/mac/*_tests.blood`), and only an installed app the rest.

Rules for agents:

- Never start the daemon, or `shortcode doctor`, which opens the same
  key tap, without `SHORTCODE_TARGET_PID`. It inherits
  your terminal's Accessibility grant and would read everything the
  user types. `./tool run` refuses to when it has no terminal.
- Never run a built binary without `SHORTCODE_CONFIG_DIR`: it would use
  the user's real settings and stats. `shortcode-browse` opens a window
  for any argument it does not know, `--help` included; to render
  without one, pass `--headless-render FILE.png --frames 2`.
- Run `blood check` alone before starting other `blood` commands in
  parallel. Together, right after an edit, they can fail with "source
  was superseded by a newer owner".
