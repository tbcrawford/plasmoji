# Plasmoji

Rocket-style `:shortcode:` emoji typer in Blood 0.0.28 (workspace pin).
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
  `design/` holds DESIGN.md (sizing specification; tokens in
  browse/view.blood), the UI proxy, and the hillclimb log.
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
Linux shell dlopens libXtst (never link it). The macOS shell/window
compile and run on Tyler's Mac — from Linux, claim gates and logic
tests only, never visual verification.

## Gates

```sh
blood test && blood check && blood lint
blood build plasmoji.main -o /tmp/plasmoji
blood build plasmoji_browse.main -o /tmp/plasmoji-browse
```
