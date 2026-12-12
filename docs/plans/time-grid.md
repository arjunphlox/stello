# Time grid: the calendar as Senapso's main screen

Approved by Arjun on 2026-11-29. Source: the mapping doc "Time grid in Senapso: what stays, what changes, what's open" (https://claude.ai/artifact/Xe3nSJVLWZsGktMeDEzR4i) and the option 2 prototype (https://claude.ai/artifact/8YtNQ36PJP15mShLqcsJAj, v23).

## What it is

One main screen on web, Mac, iPad and iPhone: a pannable, zoomable calendar of day columns, one row per week, one year at a time. The Senapso card sits in last week's Thursday column, and the app opens with it filling the frame. Since Dec 1 2026 it is one Canvas: Constellation folded in as the Free arrangement (see One Canvas below).

## Decisions (Arjun, 2026-11-29)

- One year at a time. Switch years from the jump menu in the top-left pill (not stacked year blocks).
- Each week row grows to fit its busiest day, so columns never overlap.
- Side-by-side compare is dropped. Older / newer in full view and Constellation cover comparing.
- A new save lands at the top of today's column with a "Saved · Show" toast. The view does not fly to it.
- Full view actions: right-click or long-press on the image opens the usual card menu, and a "…" pill in the bar opens the same menu.
- Bulk select: Shift-drag on desktop, press and hold on touch, and a Select button in the bar.
- Mac frame: top line at 30 (y 30.5), sides 24, frame to bar 24, bar 24 from the sides and the bottom. Window buttons start at x 24, centred on the top line. The 32pt pill sits 17 after the green button. Smooth 12 corners.
- Margins: 20 on every side and screen size (Arjun, Dec 1 2026; was 24/16/12): `--gutter` on web, `SenapsoLayout.gutter` and the calendar frame/bar constants on Apple. Safe areas still win where bigger (max, never added). Card gaps unchanged.

The other open questions were built as recommended: Needs review and Available offline are the first two tag pills. Non-matches dim during a search. `detail.html` and `?panel=` open the full view, and the full view writes `?item=`. Canvases stay on D1 / CanvasStore until the folder engine moves them. A hidden list of the saves in view serves VoiceOver and keyboard Tab. Library canvas cards, marks and links stay attached to their saves.

## Chunks

1. Calendar core: layout, pan and zoom, the Senapso card, frame, brackets, edge dots, context pill, jump menu. PR #127, fixes #128, #129.
2. Full view: fill the frame, details panel, older / newer, same-day menu, action pills, `?item=` links. PR #130.
3. Search, add, account: tag pills above the search bar, chips top-left, filter button hidden, account and add as popovers. PR #130.
4. Constellation: Calendar / Constellation switch, Split removed (a saved Split opens Constellation), an empty canvas offers "Add this week's saves", animated switch. PR #130.
5. Polish: VoiceOver / Tab list of saves in view, the 10k test, installs, this doc.

## Canvases

No existing canvas may be lost, including the ones made from imported folders. Web canvases live on D1 (`/api/projects`) with `local-*` copies in localStorage. Apple canvases are CanvasStore JSON files. The integration never moves, renames or deletes them, and nothing is added to a canvas without a click.

## Speed gate

Every chunk must pass both tests before it merges:

- the web harness, `node scripts/perf-calendar.mjs --n 10000 --export <library json>`
- the Apple 10k scale check, `-scaleCheck -screenshotCleanStore -screenshotCalendar`, with App Nap held off by ScaleCheck itself

Budgets: launch to first view under 1 s, no stall over 50 ms while panning on web, under 100 ms on the Mac check, memory under 500 MB.

## Done after the chunks (PRs #132–#135, 2026-11-30)

- Constellation lives on the calendar's own stage (prototype): frame, pill (names the canvas; Save, your canvases, This week, Delete), the Senapso card at the centre, this week laid out loosely, saves glide between views, Recent dot only, drag to move, lines to related saves, drop to group, group pills (+ Maybe), faint search matches, Near it on this canvas, On canvas. Canvases stay on D1 / CanvasStore (274-wide units, scaled to the calendar's 200). The old canvas screen no longer shows.
- Full view: a thumbnail strip between the picture and the bar (tap, Set as cover, Add); Details no longer repeats the picture; iPhone Details sit under the picture in a rounded box; short pictures sit mid-frame; a black pill behind the Mac window buttons.
- Old grid and Split removed (web and Apple). `CanvasViewMode.split` stays only to read old settings.
- HTML entities decode on load and import (web, Worker, folder reader, Apple + a one-time repair).
- Calendar: right-click works on web cards; Mac edge dots show their label; hover titles are light in both themes and hide on small cards; zoomed out, each week and month sits in a rounded box.

## Toolbar and detail view (2026-11-30)

- No outline and no edge dots (calendar and Constellation); the jump menu's Recent / This week replace the Recent dot.
- The top toolbar is liquid glass at the bottom bar's height (44 web and iPhone, 40 Mac and iPad), one gutter from the top; the Mac window buttons centre on it.
- "Detail view" (was full view): the picture starts one gutter below the toolbar and ends one gutter above the bar; older / newer sit at the top right on the toolbar's line.
- The pictures (thumbnails, Add, Set as cover) are the first section of Details (web panel, Mac panel, iPhone inline box); the strip under the picture is gone.
- An empty day's dot is as wide as its 24 slot, so dots sit 16 apart like saves and columns (at least 3 px on screen).

## Detail view polish and no empty days (2026-11-30)

- The Senapso card's fill uses the detail view's box (below the toolbar), all four corners round; no backing behind the Mac window buttons.
- Detail view: after 4 s with no pointer movement, touch, key or scroll, the toolbar (Mac window buttons too) and the bottom bar fade out; any of those brings them back. Touch devices: a tap.
- Senapso title in card units across the card's longer side, so a tall iPhone card keeps the wide card's proportions; the tagline shows once the title is 30.
- Jump menu: each year is a sub-menu of its months; every count on its label's line.
- Only days with saves get a column: no empty-day dots, and empty weeks and rows take no room.

## One Canvas (Arjun, 2026-12-01; web #147, #149; Apple #146)

- One canvas, not separate ones. The top-left pill holds **Show** (All, or a saved view) and **Arrange** (Time, Kind, Free), plus Jump to.
- Saved views (the old canvases, e.g. Aampe) are view settings over the same cards: hand-added saves now, an optional filter later. Free keeps each view's hand layout, groups and lines (the old Constellation tools).
- Time: one row per year (single row, easy to pan). Kind: kinds side by side, newest first inside each, month boxes per kind.
- A **Folders** button replaces the Calendar / Constellation switch. It manages folders only (add, replace, remove; an orange dot when a folder can't be reached). The Folders section left the account panel.
- Old settings migrate: a saved Constellation opens as Free.
- Margins 20 on every side (above).

## Still open

- Apple canvas count before and after (count the Show list in the pill).
- Saved-view filters, "Add to view" in the right-click menu, lines to related saves on hover in Time and Kind.
- The Constellation's old extras (Similarity / Intent layers, notes, links, marks, export) don't show; their data stays in the canvas files.
