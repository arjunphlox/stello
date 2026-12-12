#!/usr/bin/env node
/**
 * Senapso — assemble the static-assets dir for Cloudflare Workers.
 *
 * The repo root doubles as a knowledge-base (dozens of topic .md files +
 * directories) and holds tooling (api/, scripts/, commands/, .claude/).
 * None of that should be served. This copies ONLY the frontend allowlist
 * into dist/, which wrangler.jsonc points `assets.directory` at.
 *
 * Allowlist over denylist on purpose: the content set at root grows, an
 * allowlist can't accidentally leak a new note file.
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const DIST = path.join(ROOT, 'dist');

// The sign-in, pairing and bookmarklet pages are not served since the server retired
// (folder web app step 4, Dec 3 2026); their files stay in the repo until it's deleted.
const FILES = [
  'index.html',
  'detail.html',
  'privacy.html',
  'app.js',
  'feel.js',
  'panel-layout.js',
  'folder-bridge.js',
  'folders.js',
  'style.css',
  'theme.css',
  'version.json',
  'offline.js',
  'canvas.js',
  'timegrid.js',
  'timegrid.css',
  'canvas-export.js',
  'sw.js',
  'manifest.webmanifest',
];
const DIRS = ['fonts', 'icons'];
// Pure folder-format modules the browser imports (folders.js → /lib/folder-write.js).
const LIB = ['item-edit.js', 'folder-write.js', 'folder-canvas.js', 'projects.js', 'folder-read.js', 'folder-show.js', 'folder-ingest.js', 'folder-v2.js', 'folder-format.js', 'collection-map.js', 'cosmos.js', 'look-alikes.js'];

fs.rmSync(DIST, { recursive: true, force: true });
fs.mkdirSync(DIST, { recursive: true });

let copied = 0;
for (const f of FILES) {
  const src = path.join(ROOT, f);
  if (fs.existsSync(src)) { fs.copyFileSync(src, path.join(DIST, f)); copied++; }
  else console.warn('[build-assets] missing (skipped):', f);
}
for (const d of DIRS) {
  const src = path.join(ROOT, d);
  if (fs.existsSync(src)) { fs.cpSync(src, path.join(DIST, d), { recursive: true }); copied++; }
}

fs.mkdirSync(path.join(DIST, 'lib'), { recursive: true });
for (const f of LIB) { fs.copyFileSync(path.join(ROOT, 'src', 'lib', f), path.join(DIST, 'lib', f)); copied++; }

console.log(`[build-assets] dist/ ready — ${copied} entries copied`);
