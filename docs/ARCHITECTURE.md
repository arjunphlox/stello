# Stello architecture and key files

Moved out of `CLAUDE.md` on 2026-12-02 so it loads only when needed. The one-paragraph architecture summary stays in `CLAUDE.md`.

## Layers

- **Frontend**: `index.html` (masonry grid), `detail.html` (item detail view), `app.js` (client logic), `style.css`, `auth-client.js` (auth + session helpers).
- **Worker (retired 2026-12-03, not deployed)**: `wrangler.jsonc` now serves only `dist/` as plain files; the code below stays until deleting it is approved. Was: one Hono Worker (`src/index.js`) serves the static frontend (`dist/`) + all `/api/*` routes (`src/routes/*`) + `/img/*` R2 image serving + a daily Cron Trigger. Endpoints ported from the old Vercel fns via `src/lib/adapter.js`. Image bytes live in R2 (`src/lib/storage.js`), served back at `/img/<key>` (zero egress); WebP conversion via the CF Images binding (`src/lib/images.js`). All auth-gated via `src/lib/common.js` → `src/lib/auth.js`.
- **Data**: Items in D1 `items` table (`env.DB`), per-user; `src/lib/db.js` scopes every query to the signed-in user, soft-deletes, and bumps the sync counters. Schema in `migrations/0001_init.sql`, applied by the Worker itself. Accounts: `src/lib/auth.js` (email + password, Sign in with Apple, cookie sessions, device tokens). Backups: D1 Time Travel (30 days) plus the daily R2 snapshots from the sync code.
- **Config**: Per-user Anthropic keys in `user_settings`. `config.json` is legacy and gitignored.

## Key files

| File | Purpose |
|---|---|
| `index.html` | Main grid view with search, tag filtering, import modal |
| `detail.html` | Item detail page |
| `app.js` | All frontend logic — filtering, masonry layout, tag system, related items index |
| `timegrid.js` + `timegrid.css` | The calendar (time grid): main screen, full view, tag pills, popovers. Apple twin: `Views/TimeGridView.swift` + `TimeGridLayout.swift` |
| `panel-layout.js` | Item detail panel layout: web port of the Mac `CardSubcards.swift` + `PanelDedupe.swift` (all kinds); `app.js` renders its cards. Keep in step with the Mac panel |
| `style.css` | All styles |
| `auth-client.js` | Client-side auth + session helpers (`window.Stello`) |
| `src/index.js` | Hono Worker entry — `/api/*` routes, `/img/*` R2 serving, daily cron |
| `src/routes/*.js` | Ported endpoint handlers (capture, enrich, upload-image, …) |
| `src/lib/*.js` | Shared: `common` (auth gate + OG/tag helpers), `db` (D1 query builder), `auth` (accounts, sessions, Apple), `schema` (self-applied D1 schema), `images` (CF Images→WebP), `storage` (R2), `adapter` (req/res shim) |
| `wrangler.jsonc` | Cloudflare config — plain files from `dist/` only (no Worker code or bindings since 2026-12-03) |
| `migrations/0001_init.sql` | D1 schema (applied by the Worker on first request) |
| `config.json` | Legacy API key config (gitignored) — per-user keys now live in `user_settings` |
| `figma-plugin/` | Stello for Figma + FigJam (dev plugin, no build): library panel, context cards, related saves, Save to Stello, FigJam Board sync. See its README |
| `src/lib/projects.js` + `src/routes/projects.js` | The canvas doc shape (`normalizeDoc`, shared with the folder files) and the old D1 copy (`projects` table): the web and Apple apps no longer read it (Dec 3 2026); still used by the Figma plugin and MCP until they move to the folder |
| `src/lib/folder-canvas.js` + `apple/.../Canvas/CanvasFile.swift` | Canvases and saved views as files: `projects/<name>.canvas` (JSON Canvas, the full canvas doc under `stello` with its id and a save counter `rev`). Web reads and writes them through `folders.js` (`readCanvasFiles`, `writeCanvasFile`), Apple through `Store/FolderSourcesCanvas.swift`. Shared cases: `test/fixtures/folder-canvas.json` |
| `apple/.../Canvas/SetSumUp.swift` | Sum up a folder or view (Apple only): rules count kinds, subjects, colours and the odd one out over every save in the set; the on-device model (`EnrichmentRunner.sumUpSet`) words three lines, else the rules' own lines show. View pill › "Sum up this view" (a saved view keeps it as `summary` in its canvas file), Settings › Folders › ⋯ › Sum up. Runs only when asked. |
| `apple/.../Store/FolderMoveIn.swift` | Mac, once: writes every Cloudflare canvas and saved view, and every item with no file (except ones deleted into a folder's `.trash/`), into the folder. Deletes nothing |
| `src/lib/library.js` + `src/routes/library.js` | Slim library reads, search and Layer 1 "related" rules (same colour/style/idea/place/kind/source) for the plugin and MCP |
| `src/routes/mcp.js` | Stello MCP server at `POST /api/mcp` (bearer device token): search, related, projects, add/link/note |
| `folder-bridge.js` + `apple/Stello/StelloSafari/` (`SafariBridgeFiles.swift`, `content.js`) | Safari web reads and writes the folders added in the Stello app through the Stello Safari extension. `folder-bridge.js` gives each one a stand-in folder handle, so `folders.js` treats it like a Chrome-picked folder (one listing per read, batched reads, never waits on iCloud downloads) |
| `chrome-extension/` + `scripts/build-chrome-extension.js` | Save to Stello for Chrome (light, no library view): toolbar button saves the open page into the Stello folder picked once in its settings. Sorted with the shared engine bundle, written with `src/lib/folder-write.js`. Also reads links for the web app: `page-bridge.js` runs only on Stello's pages and passes `{ stelloRead }` messages to `background.js`, which reads the page with the engine and fetches its picture. Build → `dist-chrome/`, load unpacked |
| `src/lib/item-edit.js` | Web saves and edits with no server: panel and grid edits (`applyUpdate`, the old `/api/item-update` rules), new link / note / picture items, Enrich from a fresh engine read. `app.js` loads it as `/lib/item-edit.js` and writes the result through `folders.js` (new pictures held with `putPicture` until the file is written) |
| `src/lib/folder-show.js` + `apple/.../Store/FolderShow.swift` | The one rule for what shows: which folder files are items, which are Stello files that can't be read (plain cards), and the count. Same cases for both: `test/fixtures/folder-show.json` (`node scripts/make-folder-show-fixtures.mjs`) |
| `engine/index.js` + `src/routes/read.js` | The engine with no storage: `read()` a link into a folder-v2 item header, rule tags, related, dedupe, folder formats. Worker: stateless `POST /api/read`, `GET /api/fetch-image` |
| `engine/portable.js` → `apple/Stello/Stello/Capture/stello-engine.js` | The engine as one file for JavaScriptCore and browsers (`npm run build:engine`, committed; sets `globalThis.StelloEngine` with `readPage`, `read`, `readJSON`). Adds URL/TextEncoder/TextDecoder only where missing. Apple runs it through `Capture/PageSorter.swift` (no account, no Worker); `test/engine-bundle.test.js` checks it is fresh and answers like `/api/classify`; `scripts/engine-parity.mjs urls.txt` compares real pages |
| `src/routes/pair.js` + `pair.html` | Pair a plugin or MCP client: code → approve in Stello → device token |
| `apple/Stello/StelloWidgets/` + `Stello/Widgets/` | Apple Home Screen / Mac desktop widget "Pictures" (one picture at a time from All or a canvas, timing in Edit widget). The app writes an open JSON cache + thumbnails to the App Group (`WidgetCacheWriter`, format `WidgetSnapshot`); `stello://item/<slug>` links open the detail view (`WidgetLinks`). Shared extension for all widgets and controls |
| `apple/Stello/Stello/Capture/SaveToStelloIntent.swift` | Apple saves from outside the window: "Save to Stello" (Shortcuts, Siri, Spotlight); runs in the app, write the folder file at once (`QuickSave`) |
| `apple/Stello/Stello/Views/FileItemViewer.swift` | Apple detail view for PDF and video items: the item's own file (`meta.file`) opened from the folder, PDFKit pages or AVKit player. Web twin: `showFileView` in `timegrid.js` |
| `apple/.../Store/SaveFinders.swift` + `Views/SaveFindersViews.swift` | Finding saves Finder can't (Dec 6 2026), Apple side: colour search (`ColourMatch`, a cover colour within ΔE 20, also a `#hex` search), Used in (`WhereUsed`: canvases, saved views, notes linking the save), New in your folders (`FolderNews`, fed by `FolderSourcesRead`; "New · N" in the search tag row, `TimeGridTagPills`), side by side (`CompareView`, from the selection menu). Web twins in `app.js` (`holdsColour`, `usedIn`, `Compare`), `timegrid.js` (`newsIds`, the "New" pill in `#tg-sugg`) and `folders.js` (`news`, `palette` read into each item) |
| `apple/Stello/Stello/Views/LiveTextOverlay.swift` | Apple detail view: Live Text and subject lift-out (VisionKit) over the shown picture; misses pass through. "Save Cutout" uses `ImageInsights.cutout` |
| `src/lib/look-alikes.js` + `apple/.../Store/LookAlikes.swift` | Look-alikes and copies: picture fingerprints (file key `look`, `v2:` + base64 of 768 bytes from Vision's feature print, made once per picture by `Capture/LookAlikePass.swift` + `Capture/LookPrint.swift` on Mac, iPad and iPhone; the web only reads them). Likeness floor 0.6, copy 0.95 with the same link or no link, stock pictures (shared by 3+ other links) never copies. UI: "More like this" (grid menu, filter chip), the detail's "Looks like" card (`Views/LookAlikeCard.swift`, `LookAlike` in `app.js`), and a Copies pill in the search tag row (shown when copies exist), a canvas filter with a "Copies · N" chip (`LookAlikeFilter.toggleCopies`, `LookAlike.showCopies`); the detail card marks the better copy and offers "Delete this copy…". Tests: `test/look-alikes.test.js`, `StelloTests/LookAlikesTests.swift` |
| `apple/Stello/Stello/Store/ExtensionFolderWrites.swift` + `FolderItemWire.swift` | The iPhone/iPad share sheet writes the item file into the new-saves folder itself (coordinated, so iCloud uploads it); the app adopts those writes. `FolderItemWire` is the item-to-file wire shared by app and extension |
| `apple/Stello/Stello/Capture/MenuBarDropZone.swift` | Mac menu bar icon: drop a link, text or picture on it to save (`QuickSave`); its menu has Save what I copied, Import from iPhone (Continuity Camera, answered through the app delegate) and Open at login (on by default; opened at login, Stello stays hidden) |
| `apple/Stello/StelloShareMac/` | "Stello" in the Mac Share menu: leaves a request in the App Group inbox (`SafariSaveInbox`, with `text` and `picture` entries) and tells the app, which saves and writes the folder file. The extension never opens the folders itself |
| `apple/Stello/StelloWidgets/OpenStelloLockWidget.swift` | Lock Screen "Stello" widget (a tap opens the app), in the shared StelloWidgets bundle |
| `apple/Stello/Stello/AppIdentity.swift` + `apple/Stello/Dev/` | Two app identities. **Release** builds are the real Stello (`com.arjunphlox.Stello`, App Group `group.com.arjunphlox.Stello`, iCloud). **Debug** builds are **Stello Dev** (`com.arjunphlox.Stello.dev`, extensions under it, App Group `group.com.arjunphlox.Stello.dev`, `stello-dev://` links, amber icon, no iCloud and no web sync) with their own settings and folder list. Debug-only build settings point at the `Dev/` entitlements and icon. Install on devices only from Release; Debug is for compile checks, tests, simulator and test copies |
| `apple/Stello/*/PrivacyInfo.xcprivacy` | Apple privacy manifests, one per target (app, StelloShare, StelloShareMac, StelloSafari, StelloWidgets): no tracking, no collected data; declares UserDefaults (CA92.1, 1C8F.1) and file dates (C617.1, 3B52.1). Update when code starts using another required-reason API. `ITSAppUsesNonExemptEncryption` = NO lives in `Stello/Info.plist` |

## Maintenance Scripts

- `node scripts/export-folder.mjs --out <folder>` — read-only export of the library into the folder format v2 (pairs through /pair.html; a v1 folder must be converted first)
- `scripts/testflight.sh <ios|macos> <archive|upload>` — Release archive with the released Xcode (/Applications/Xcode.app, refuses a beta) in a /tmp scratch folder; `archive` stops at a local export check, `upload` sends the build to App Store Connect. Never installs or launches.
- `node scripts/convert-folder-v2.mjs --dir <folder> [--apply]` — one-time v1 → v2 folder conversion (trial by default; `--apply` keeps v1 in `.stello-v1/`)

## Ideas

- `docs/ideas.md` — the one list of feature ideas (insights, sharing and export, voice, sensors and camera, plus ideas Arjun parked for later). Mirrors the "Stello ideas" Claude Doc (https://claude.ai/artifact/EraEMgCsyxfVCvwSiUaLwP); update both together.
