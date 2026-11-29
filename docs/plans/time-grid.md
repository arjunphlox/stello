# Time grid: the calendar as Stello's main screen

Approved by Arjun on 2026-11-29. Source: the mapping doc "Time grid in Stello: what stays, what changes, what's open" (https://claude.ai/artifact/Xe3nSJVLWZsGktMeDEzR4i) and the option 2 prototype (https://claude.ai/artifact/8YtNQ36PJP15mShLqcsJAj, v23).

## What it is

One main screen on web, Mac, iPad and iPhone: a pannable, zoomable calendar of day columns, one row per week, one year at a time. The Stello card sits in last week's Thursday column, and the app opens with it filling the frame. A second view, Constellation, is the canvas for grouping saves by topic.

## Decisions (Arjun, 2026-11-29)

- One year at a time. Switch years from the jump menu in the top-left pill (not stacked year blocks).
- Each week row grows to fit its busiest day, so columns never overlap.
- Side-by-side compare is dropped. Older / newer in full view and Constellation cover comparing.
- A new save lands at the top of today's column with a "Saved · Show" toast. The view does not fly to it.
- Full view actions: right-click or long-press on the image opens the usual card menu, and a "…" pill in the bar opens the same menu.
- Bulk select: Shift-drag on desktop, press and hold on touch, and a Select button in the bar.
- Mac frame: top line at 30 (y 30.5), sides 24, frame to bar 24, bar 24 from the sides and the bottom. Window buttons start at x 24, centred on the top line. The 32pt pill sits 17 after the green button. Smooth 12 corners.
- Spacing tokens stay 24/16/12 (`--gutter` on web, `StelloLayout.gutter` on Apple).

The other open questions were built as recommended: Needs review and Available offline are the first two tag pills. Non-matches dim during a search. `detail.html` and `?panel=` open the full view, and the full view writes `?item=`. Canvases stay on D1 / CanvasStore until the folder engine moves them. A hidden list of the saves in view serves VoiceOver and keyboard Tab. Library canvas cards, marks and links stay attached to their saves.

## Chunks

1. Calendar core: layout, pan and zoom, the Stello card, frame, brackets, edge dots, context pill, jump menu. PR #127, fixes #128, #129.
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

## Still open

- Constellation does not yet show the Stello card at its centre, and it has no "Save as" for a changed canvas. It starts empty with an "Add this week's saves" button. It does not fill itself, because a canvas that is still loading from the server could look empty.
- The old grid's code is still in the tree behind the calendar switch. Remove it once the calendar has run for a while.
- The `view-split` CSS and the Apple `CanvasViewMode.split` case are kept only so old saved settings still read.
