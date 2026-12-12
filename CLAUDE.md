# Senapso

Personal knowledge base — a rich item analysis and discovery tool with weighted tags, masonry grid UI, and content organization.

## AI Coding Workflow

**Claude Code is the primary harness** (since 2026-09-23). Work runs in Claude project threads, one thread per task, done inline in that thread: **no sub-agents** (since 2026-10-27; each one reloads all standing context). Medium effort by default; higher only for layout, multi-file or risky work. **Grok 4.7 in Cursor** takes closed-scope literal edits through a paste-ready brief, to free Claude usage (routing and Grok brief rules: [execution-model-routing](https://github.com/huegrid-studio/huegrid-site/blob/main/docs/workflow/execution-model-routing.md)). Branch prefixes (app-based, so parallel work doesn't collide): `claude/*`, `cursor/*`, `feature/*` / `fix/*` (user-driven or mixed). Full spec: arjun-ai-gems [`knowledge/workflows/ai-workflow-orchestration.md`](https://github.com/arjunphlox/arjun-ai-gems/blob/main/knowledge/workflows/ai-workflow-orchestration.md).

**BACKLOG schema:** `| Task | Tool | Platform | Model | Status |` — every task gets tool / platform / reasoning-tier classified at capture time. Use `/to-do` to add tasks; it auto-classifies.

## Memory (two layers)

- **Project-scoped, committed:** [`docs/memory/MEMORY.md`](docs/memory/MEMORY.md) — the portable, version-controlled contract any agent (Claude Code or Cursor) reads at session start and appends to. Project-scoped lessons only (`type: project`).
- **Account-level, not committed:** `~/.claude/projects/-Users-arjunphlox-Documents-Personal-Projects-Senapso/memory/` — cross-project / personal / workflow prefs (`type: feedback | user | reference`). Auto-loaded by Claude Code; stays out of the repo. Backfill project-scoped entries with `arjun-ai-gems/scripts/sync-project-memory.sh`.

## Dev Commands

- `npm run dev` — builds `dist/` (asset allowlist) then runs `wrangler dev` (plain files only since 2026-12-03).
- Deploys are automatic: Cloudflare Workers Builds deploys every push to `main` (build `npm run build`, deploy `npx wrangler deploy`) to `senapso.com` (custom domain added in the Cloudflare dashboard, Dec 2026; `senapso.app` and `www` forward there by a Cloudflare redirect rule) and `senapso.arjunphlox.workers.dev`. `npm run deploy` deploys by hand.
- `python3 -m http.server 8080` — static preview only, no auth or API (for CSS tweaks)

## Architecture

Vanilla HTML/CSS/JS frontend served as plain files on Cloudflare (no Worker since 2026-12-03, [`docs/plans/folder-web-app.md`](docs/plans/folder-web-app.md)): the web app reads and writes the person's Senapso Library folder in the browser. The Apple apps keep SwiftData + CloudKit and write the same folder. `src/lib/` holds the shared engine and folder code (no server code). Retiring the D1 database and R2 bucket: [plan](https://claude.ai/artifact/CLg7R1FnN7g7geBfUTu6Rr). Minimal build step (asset allowlist copy only, no framework).

Layer detail and the key-files table: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md). Read it before touching an unfamiliar file; add new files there.

## Tag System

Items have weighted tags across categories: `intent` (why saved), `format`, `domain`, `style`, `subject`, `tool`, `location`, `mood`, `color`. There are no collections (retired 2026-11-27; see `src/lib/collection-map.js`). The app builds a `relatedIndex` mapping each item to related items by shared tags.

## Content Structure

Items live in the person's Senapso Library folder as Markdown files (`docs/plans/folder-engine.md`, format in `src/lib/folder-v2.js`); the Apple apps also keep SwiftData + CloudKit (scripts and flags: `docs/ARCHITECTURE.md`). The old `cosmos/` topic notes moved out of the repo into iCloud Drive/Senapso on 2026-11-27.

## Active Work
- [~] **Time grid main screen** — one Canvas on web + Apple (`timegrid.js`, `Views/TimeGridView.swift`): Show × Arrange (Time / Kind / Free), Folders button. Plan: [`docs/plans/time-grid.md`](docs/plans/time-grid.md). Next: view filters, Add to view, hover lines.
- [~] **Native Apple app** (`apple/Senapso`) — foundations shipped (Sprints 0-2 + refinement): local-first SwiftData+CloudKit, on-device Foundation Models enrichment, capture + Share Extension, masonry/weeks/search/filters/detail/themes, web-faithful macOS chrome. Refinement ongoing; data migration (Sprint 3) + real-device AI verification pending.
- [x] **Native quick-wins sprint** — SHIPPED (PR #30, 2026-07-06): revisit tracking, why-saved→intent facet, awaiting-review strip, search-over-everything, deterministic PageClassifier at capture. Built by Cursor/Composer, review-fixed by Claude Code — 8/9 review findings closed, 1 acceptable partial; residual minors in BACKLOG. Next: kind-dispatched AI enrichment + typed Highlights (BACKLOG, gated on real-device AFM verification).

## Decisions Log

Dated decisions live in [`docs/decisions-log.md`](docs/decisions-log.md) (newest first). Add new lines there, not here.
