# Harmony launcher

Run `harmony-ipc panel launcher toggle` (typically bound to Super+Space).
Use `harmony-ipc panel launcher toggleMode emoji` or `toggleMode clipboard`
to open directly in a picker mode. Type to search, move
with Up/Down, Tab/Shift+Tab or Page Up/Page Down, and press Enter to activate.
Escape or a click outside closes it. Clicking a row activates it. Typing keeps
focus in the query; a stationary pointer does not change keyboard selection.

Type `:` to see modes. Prefix a query with `:apps`, `:files`, `:calc`,
`:clipboard`, `:emoji` or `:auto` and a space. For example, `:files invoice`
searches only files. In Emoji, Enter copies the emoji and Shift+Enter opens
skin-tone variants when available.

## Search

- **Applications** match names, keywords and desktop IDs, not descriptions.
  `:apps` sorts matching names alphabetically. Auto ranks matches by relevance,
  using launch frequency only to break ties.
  The launcher hands desktop IDs to GTK/GIO rather than interpreting `Exec`.
- **Files** use the running LocalSearch index, never a filesystem crawl.
  Auto and Files search filenames with at least two characters after 75 ms,
  and indexed document text after 600 ms. App results stay first, filenames
  precede content matches, and a late result does not steal selection.
  “Searching files…” appears while there are no results to show.
  Enter opens the original file with its desktop handler.
- File results are limited to `~/Documents`, `~/Downloads`, `~/Desktop`,
  `~/Pictures` and `~/Developer/memory` (`SEARCH_ROOTS` in `file_search.py`).
  Harmony does not start LocalSearch, change index coverage, or extract text
  itself. If search is unavailable, app results remain usable.
- **Calculator** uses Numbat for math-like queries in Auto or explicit `:calc`.
  Try `200 * 15%` or `10 km to mi`. Enter copies a valid result without pasting
  or executing it. The bundled profile does not load your init files or fetch
  currency rates.

Query text is not logged. Check [dependencies](../docs/DEPENDENCIES.md) for
optional providers and fonts.

## Appearance

Joined is the only launcher style. Legacy `launcher.style` entries are
ignored; no settings migration is required. All modes share a 441 px frame
and up to 378 px of results, clamped to the screen. Overflowing app and file
lists end about two-thirds through a result row. The search header is
normally 50 px high and result rows are at least 48 px high. The query and result names
use `appearance.fontFamily`; paths, calculator results, and technical hints
use `appearance.monospaceFontFamily`, shared with the panel. Font changes
take effect the next time the launcher opens.
The main launcher query uses medium weight. The selected row’s
Return hint fades the text behind it without changing the row’s layout.

The frame starts at a 25 px radius and eases to 20 px over the full results
opening animation. The selection uses 65% of the frame radius (13 px when
expanded). The dark launcher paints its fill and 1 px outline together without
changing selection translucency.

The launcher owns its sizing; callers should remove `--width`, `--minheight`,
and `--maxheight`. The search field sits about a third down the screen. Results
expand below it without moving the search field. Direct modes start expanded. The launcher follows the
desktop's reduced-motion preference. Use
`harmony-ipc panel launcher setSelectionMotion slide` or `snap` to change
keyboard selection motion until restart.

The launcher uses a built-in palette and reads its icon theme at startup.
Changes to the icon theme take effect the next time the shell starts.
The [Hyprland integration](../docs/INTEGRATIONS.md#hyprland)
supplies the `harmony-launcher` layer rule.

## Resident and troubleshooting

`harmony-shell.service` preloads and supervises the launcher. The panel
acknowledges admission; the coordinator waits for the launcher's IPC, then
dispatches the toggle once. It never retries a dispatched toggle. App and file
handoffs and search providers use the launcher's private helpers.

```sh
journalctl --user -u harmony-shell.service
journalctl --user -t harmony-launcher
```

The coordinator addresses the launcher by its supervised process, not by a
client-supplied config path. Staging materializes the standalone component
snapshot and its shared file links under `dmenu/`; the launcher does not import
the installed panel's singleton.

Run `make check` and an isolated install for source changes. Verify native
focus, motion, screen-reader announcements and application handoff on the
desktop; the static checks do not exercise those.
