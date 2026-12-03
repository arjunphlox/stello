#!/usr/bin/env node
/**
 * Stello for Chrome: builds the extension into dist-chrome/ (load it unpacked in Chrome).
 *
 * The extension page is the web app itself, with three swaps in index.html:
 *   auth-client.js → local-api.js   (no account; /api/* answered in the page)
 *   GSAP from the CDN → vendor/gsap.min.js   (extensions can't load code from the web)
 *   no offline.js, manifest or Apple icons   (the folder is on this computer already)
 * Every swap must match, or the build stops: a changed index.html needs this file updated.
 *
 * Saving links runs the Stello engine in the page (window.StelloEngine). It comes from the
 * shared bundle apple/Stello/Stello/Capture/stello-engine.js when that exists, otherwise it
 * is bundled from engine/index.js with esbuild if esbuild is installed. Without either,
 * saves still work but stay plain links (title, description and picture only).
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'dist-chrome');
const EXT = path.join(ROOT, 'chrome-extension');

const FILES = [
  'boot.js', 'app.js', 'feel.js', 'panel-layout.js', 'folder-bridge.js', 'folders.js',
  'style.css', 'theme.css', 'canvas.js', 'timegrid.js', 'timegrid.css', 'canvas-export.js',
];
const DIRS = ['fonts', 'icons'];
// Pure folder-format modules folders.js imports at lib/<name> (same list as build-assets.js).
const LIB = ['folder-write.js', 'folder-canvas.js', 'projects.js', 'folder-read.js', 'folder-show.js', 'folder-ingest.js', 'folder-v2.js', 'folder-format.js', 'collection-map.js', 'cosmos.js'];

fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(path.join(OUT, 'lib'), { recursive: true });
fs.mkdirSync(path.join(OUT, 'vendor'), { recursive: true });

for (const f of FILES) fs.copyFileSync(path.join(ROOT, f), path.join(OUT, f));
for (const d of DIRS) fs.cpSync(path.join(ROOT, d), path.join(OUT, d), { recursive: true });
for (const f of LIB) fs.copyFileSync(path.join(ROOT, 'src', 'lib', f), path.join(OUT, 'lib', f));
for (const f of ['manifest.json', 'background.js', 'local-api.js']) fs.copyFileSync(path.join(EXT, f), path.join(OUT, f));
fs.copyFileSync(path.join(EXT, 'vendor', 'gsap.min.js'), path.join(OUT, 'vendor', 'gsap.min.js'));

// index.html with the swaps.
let html = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8');
function swap(re, to, what) {
  if (!re.test(html)) throw new Error(`[build-chrome] index.html changed: can't find ${what}`);
  html = html.replace(re, to);
}
swap(/<script src="auth-client\.js[^"]*"><\/script>/, '<script src="local-api.js"></script>\n<script src="vendor/stello-engine.js"></script>', 'auth-client.js');
swap(/<script src="https:\/\/cdn\.jsdelivr\.net\/npm\/gsap@[^"]*"><\/script>/, '<script src="vendor/gsap.min.js"></script>', 'the GSAP script');
swap(/<script src="offline\.js[^"]*"><\/script>\n/, '', 'offline.js');
swap(/ *<link rel="manifest"[^>]*>\n/, '', 'the web manifest link');
swap(/ *<link rel="apple-touch-icon"[^>]*>\n/, '', 'the Apple icon link');
swap(/ *<meta name="apple-mobile-web-app-[^>]*>\n/g, '', 'the Apple web-app tags');
html = html.replace(/href="\/icons\//g, 'href="icons/');
if (/<script>(?!<\/script>)/.test(html) || /\son[a-z]+="/.test(html)) throw new Error('[build-chrome] index.html has inline code, which Chrome extensions refuse');
fs.writeFileSync(path.join(OUT, 'index.html'), html);

// The engine.
const shared = path.join(ROOT, 'apple', 'Stello', 'Stello', 'Capture', 'stello-engine.js');
const engineOut = path.join(OUT, 'vendor', 'stello-engine.js');
let engine = 'none';
if (fs.existsSync(shared)) {
  fs.copyFileSync(shared, engineOut);
  engine = 'shared bundle';
} else {
  try {
    require('esbuild').buildSync({
      entryPoints: [path.join(ROOT, 'engine', 'index.js')], bundle: true, format: 'iife',
      globalName: 'StelloEngine', platform: 'browser', outfile: engineOut, logLevel: 'error',
    });
    engine = 'bundled from engine/';
  } catch (err) {
    fs.writeFileSync(engineOut, '/* No Stello engine in this build: saves stay plain links. */\n');
    console.warn('[build-chrome] no engine bundle (', err.code || err.message, '): saves stay plain links');
  }
}

const version = require(path.join(EXT, 'manifest.json')).version;
console.log(`[build-chrome] dist-chrome/ ready (Stello ${version}, engine: ${engine}). Load it unpacked at chrome://extensions.`);
