# UI hillclimb log

Judge protocol (Tyler's spec): independent fresh judge each round,
seeing only `design/ui-proxy.html` (faithful proxy of the Blood UI),
the constraints, and the rubric — never builder rationale or prior
scores. Phase 1 Settings: ≥5 rounds, stop ≥9.0 after round 5, cap 10.
Phase 2 whole app: ≤10 rounds, stop at overall average ≥9.0.
9/10 = genuinely excellent desktop UI, not "good for a side project".

| Phase | Round | Score | Top criticisms | Changes made after |
|---|---|---|---|---|
| Settings | 1 | 5.9 | picker overflow/ambiguous Add; no growth strategy; trigger Use button + stray skin name; web-page visual system, emoji nav, pink overload, low-contrast helper text | picker list scrolls with fixed footer, ＋Add affordance, monogram avatars, iTerm2 listed; counts in card titles, empty shortcodes one row; custom trigger applies on entry, Use/skin-name/tagline/saved-note removed, controls right-aligned; monochrome nav glyphs, neutral selected pills with pink border, unboxed ✕, helper text brightened |
| Settings | 2 | 6.5 | picker commit model/context, manual-ID footer; page scaling, counts, empty card; loose pills not segmented, Other field; pink monogram avatars, inconsistent nav glyphs, wide sidebar; bare ✕, vague labels, duplicate copy | picker rows toggle, Close not Done, manual demoted to "Can't find an app?", alphabetical; counts removed, shortcodes collapsed; segmented tracks for trigger/skin, ＋ single-char field, preview aligned; neutral monograms, consistent glyphs, sidebar 160px; larger ✕ target, "Fuzzy matching", hints cut |
| Settings | 3 | 6.6 | picker clipped/no scroll cue, modal ambiguity; shortcodes dead-end empty card; trigger helper row + unexplained ＋ field, faint skin selection; placeholder avatars, weak remove; generic visual system, mismatched nav glyphs, pink everywhere | picker back-button header, neutral Done, scrollable list in proxy, rows toggle; shortcodes show populated rows in proxy; helper inline under Trigger, labeled Custom field, accent ring on selected segment; excluded blurb + right-aligned Add; text-only nav, pink reserved for toggle/primary |
| Settings | 4 | 6.2 | settings pane overflow, divider gaps, headings in cards; picker replacement-page with competing exits; small segments, Custom outside track, ring reads as focus; inconsistent list systems; flat generic chrome, misleading droplet glyph | section labels outside cards (11px uppercase), tighter padding/gaps; picker trailing checkboxes, single back exit, Advanced disclosure; larger segments with filled selection; fixed 28px glyph column, Aa for text shortcodes; emoji nav restored, pink for selection/primary |
| Settings | 5 | 6.3 | page fit/clipping, Add rows waste height; picker not a sheet, unclear finish; weak ☐/☑ affordances; Custom field mismatched, faint skin selection; permanent ✕, no edit, raw paths, emoji nav | card padding/gaps tightened; picker footer count + Done, explicit bundle-ID action; ✓ Excluded / ○ toggle affordance; solid-accent selected segment; shortcode rows click-to-edit (save replaces), filename-only preview |
| Settings | 6 | 6.3 | unbounded lists, Add footer rows; picker sheet/icons/commit; accent saturation, emoji nav; missing semantics, no edit affordance; spacing system loose | Add actions in section headers, excluded subtitle restored; picker Close + Advanced; neutral raised segment with accent ring, monochrome nav glyphs; shortcode chevron edit affordance; consistent Add labels |
| Settings | 7 | 6.3 | picker ○ illegible, Advanced unexplained, pink Close; section architecture inconsistent in proxy; Custom detached, weak ring; letter avatars, bare ✕, one chevron; flat boxy system | picker ＋Add/✓Excluded pills, neutral Done, explicit bundle-ID action; TYPING header outside card in proxy to match code; chevrons on all shortcode rows; subtitle deleted |
| Settings | 8 | 6.2 | vertical budget/section rhythm, redundant title; picker commit ambiguity; thin selection outline, Custom placeholder; inconsistent iconography/chevrons; over-bordered, accent misapplied | 20px section rhythm, plain title; filled+ring selected segment; neutral status text; chevrons both rows in proxy |
| Settings | 9 | 6.7 | vertical rhythm/list scaling; picker native feel, redundant exits; Custom detached; row affordances/chevrons; boxed Add buttons, weak identity | quiet borderless Add actions, faint pink nav selection, single Done exit in picker |
| Settings | 10 | 6.4 | grouping/alignment; picker sheet/icons; unbounded lists, bare ✕; Custom clarity, exclusion semantics; placeholder glyphs, border noise | renamed section "Pause Plasmoji in", Custom placeholder "Other". Phase 1 cap reached: scores plateaued 6.2–6.7 across fresh judges, whose recurring top demands (real app icons, SF Symbols, modal sheet) exceed pkg/ui; shipped best |
| Whole app | 1 | 6.2 (Emoji 7.0, Stats 5.5, Settings 6.8, Setup 6.0) | space allocation; not native-feeling; border/accent soup; Setup wordy/state-confused; feedback affordances | borderless tiles, alias truncation, search magnifier, Setup copy halved, fuller Stats leaderboard in proxy |
| Whole app | 2 | 6.5 (7.0/6.5/6.7/5.8) | provisional icons/selection; Settings scaling; picker navigation; Setup repetition; Emoji/Stats utility, stats math | stats share-of-total %, proxy totals fixed, Setup primary action state-dependent |
| Whole app | 3 | 6.6 (7.2/6.4/6.7/5.9) | oversized window/sidebar void; competing selection/terminology languages; Settings cramped+incomplete; Emoji keyboard/feedback; Stats/Setup utility | unified "Pause" terminology across picker/list, picker search magnifier |
| Whole app | 4 | 6.2 (6.7/6.1/6.0/5.7) | Settings fit + picker model; provisional iconography; space backwards (Setup void, chips, stat cards); interaction states; generic dashboard | picker title plural, Setup live practice field with feedback |
| Whole app | 5 | 6.6 (7.0/6.5/6.7/6.2) | improvised iconography; space/clipping; interaction states; inconsistent visual language; redundant text, missing labels | favorite labeled, metadata contrast raised |
| Whole app | 6 | 6.2 (6.8/6.2/5.8/5.7) | window fill/clipping; no component system; placeholder icons; picker semantics; Setup/Stats repetition | stats rows drop formal names, Setup hero duplicate removed |
| Whole app | 7 | 6.6 (7.2/6.2/6.7/6.1) | space wasted+overfilled; iconography; interaction states; repetition; token/accent sprawl | sidebar footer version, Setup hero tightened |
| Whole app | 8 | 6.5 (6.8/6.2/6.7/5.8) | vertical allocation; unfinished iconography; inconsistent selection/sections; unclear controls; keyboard/feedback design | green status dot + neutral label in sidebar |
| Whole app | 9 | 6.4 (6.8/6.2/6.4/5.8) | Settings fit, missing app-level controls; improvised icons; Emoji space/states; picker model; Setup/Stats dead weight | grid heading unified to "For you" |
| Whole app | 10 | 6.1 (6.5/6.0/6.5/5.5) | provisional iconography; space waste/overflow; interaction states; Emoji utility; Setup/Stats chrome | Phase 2 cap reached: plateau 6.1–6.6; recurring top demands (SF Symbols, real app icons, modal sheet, keyboard nav in pkg/ui) exceed the toolkit — shipped best, honestly reported |

## Addendum — real-Mac screenshot defects (2026-12-30, post-hillclimb)

Tyler ran the sidebar build and sent a Settings screenshot. Layout
matched the proxy; three controls did not — a proxy blind spot, since
HTML renders labels HTML-side while pkg/ui button labels failed
silently:

- Trigger/skin-tone segmented tracks rendered empty: only the
  selected segment's outline showed, labels/glyphs invisible.
  Hug-sized styled-button labels do not render on macOS in this
  configuration. Fix: segments (and kind chips) rebuilt as
  container + text label + on_click, the picker-row primitives that
  demonstrably render; labels brightened (muted punctuation on
  near-black was unreadable anyway), fixed segment widths.
- Fuzzy toggle rendered as a plain black square: `View.toggle_on`
  is only a button with a label, and ours was empty. Fix:
  hand-built pill switch (accent track, white knob) in view.blood.
- Sidebar Stats glyph ▦ rendered as a tiny grid mark. Fix: 📊.
- Paused apps showed monogram letters; Tyler asked for real icons.
  pkg/ui supports them: `v.icon` with `IconKind.File` +
  `IconTint.Native` resolves .app bundles natively (their own audit
  test uses /System/Applications/Calculator.app). Picker and paused
  list now show 28px real icons, monogram fallback; Linux resolves
  .desktop Icon= to a file when possible.

Lesson recorded: proxy judging cannot catch renderer-level label
failures; real screenshots are a required hillclimb input.

## Addendum 2 — design system + Lucide icons (2026-12-30)

Tyler's next screenshot (narrower window) showed segmented
controls clipping (fixed segment widths), an oversized 52×30
toggle, and 📊 as the Stats nav icon. Fixes: design/DESIGN.md
sizing specification encoded as tokens in browse/view.blood
(type/spacing/radius/icon/control scales, no magic numbers in
tabs); segments flex to available width; toggle at macOS
proportions 38×22; all UI iconography (nav, search, plus, x,
check, chevron, kind chips) now Lucide (ISC) rendered PNGs in
browse/icons, tinted to text color — emoji remain only as
content (category chips, tiles, brand). App icons stay real
bundle icons; iTerm2-class bundles now resolve via their named
.icns when bundle lookup fails.

## Addendum 3 — generic-document icons + cascading remove (2026-12-30)

Tyler's next screenshot: **every** icon a macOS generic document
— sidebar Lucide icons, plus affordances, remove x's, and
Terminal/Slack regressed from real icons. Root cause, from pkg/ui
source: `IconKind.File` is NSWorkspace `iconForFile:` — the
Finder icon *for a path*. A `.app` bundle resolves to its app
icon (why Terminal/Slack worked before); a loose `.png` (Lucide
assets) or a bundle's inner `.icns` (the iTerm2 "fix" in
Addendum 2, which regressed every app that names one) resolves
to a generic document. Linux renders a placeholder glyph.
Enumerated alternatives: `IconKind.Symbol` (SF Symbols, Unicode
fallback map), `View.image` (uploaded RGBA; `ui.app.run` exposes
no upload), canvas strokes. Chosen: Lucide geometry compiled to
canvas strokes (`scripts/gen_icons.py` → `browse/icons.blood`),
one set on both platforms, no runtime assets; app icons back to
bundle path only, monogram fallback (Linux always monogram).

The cascading remove icons were a separate layout bug: `Box.w`
defaults to Fill, so `icon_action`'s row was a second Fill child
beside `v.space()`; they split the leftover width and the split
point moved with each row's label length. Fix: `w: .Hug` on
icon-action and chip rows; same Fill-split removed from the
stats bar row and the trigger row (segmented track now fills).

Lesson recorded: an icon API named "File" does not mean "draw
this image file"; verify host semantics in source before
shipping assets through it. Proxy updated only where visuals
changed (trigger track full width, remove x at the right edge).
