# Shortcode

Rocket-style emoji typer (`:smile:` becomes 😄) in Blood. macOS first, Linux
second. Run `blood guide` for syntax/laws.

Shortcode, with a capital, is the app; a shortcode is what the user types or
adds. Where a sentence would need both, say "name" or "what you type" for the
second. The app was called Plasmoji before 0.2.0: that name stays only in the
code that moves its settings and removes the old app, and as an alias of 🩸.

## Safety

- Never start the daemon, or `shortcode doctor`, which opens the same
  key tap, without `SHORTCODE_TARGET_PID`. It inherits
  your terminal's Accessibility grant and would read everything the
  user types.
- Never run a built binary without `SHORTCODE_CONFIG_DIR`: it would use
  the user's real settings and stats. `shortcode-browse` opens a window
  for any argument it does not know, `--help` included; to render
  without one, pass `--headless-render FILE.png --frames 2`.
- `./tool install` only when the user asks: it replaces the app in
  /Applications.
- Tests never post a key (`new_state(-1)` posts nowhere), and use a private
  pasteboard and `ui.desktop.Host.Memory`, never the user's clipboard, file
  dialogs or files.

## Code

`docs/development.md` describes the packages and how the daemon and the window
work together; the comment at the top of a file says what it is for.

- The shells are dumb OS glue: `app/` decides, and pure logic goes in `core/`.
- The window owns everything user-facing: no config-file editing, no CLI-only
  data.
- Typed enums over stringly state. Doc comments explain why. Tests sit with
  their logic.
- Before you change how the window looks, read `design/DESIGN.md`.
- Before you change `shell/mac/`, read the top of `cocoa.blood` (calls that
  crash, memory by hand) and of `state.blood` (the one box). Run what you add:
  no compiler checks it.
- The declarations of libXtst and libXft in `linux.c` are copies: check them
  against the real headers when they change.
- From Linux, claim gates and logic tests only for macOS, never visual
  verification.

User docs: `README.md` is the front page, and each detail is in one place under
`docs/` or in `linux/README-linux.md`. Plain words, checked against the code.

## Verify

`./tool help` lists the commands. `./tool verify` is the gate before every
commit; then open `build/INDEX.md` and look at the pictures. Exit 77, or a
warning on a green CI run, means that a part was skipped: not a pass.

- A changed description fails `shots`. Look at the picture before and after,
  and accept it only if the change is meant. A macOS update can move
  everything: accept that in a commit of its own.
- `browse/verify/expected/` records what is there today, known defects
  included. It is not a list of what is right.
- A new state or a fixed visual defect gets a scenario in
  `browse/verify/scenarios.blood`.
- While you change the window, run `./tool watch` and look at
  `build/preview/*.png`.
- After a change that `docs/assets/` shows, run `./tool media` and look at the
  result. Sample data only.
- `e2e` does not cover image inserts, the menu bar menu, clicks on the popup,
  its place next to the caret, or real browsers. `blood test` covers the logic;
  say that the rest needs a check by hand in the installed app.
- Run `blood check` alone before starting other `blood` commands in
  parallel. Together, right after an edit, they can fail with "source
  was superseded by a newer owner".
