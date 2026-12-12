#!/usr/bin/env node
/**
 * Save to Senapso for Chrome: builds the extension into dist-chrome/ (load it unpacked in Chrome).
 *
 * The extension is light: a toolbar button that saves the open page into the Senapso folder
 * (chrome-extension/). It reuses, unchanged:
 *   - src/lib/ folder-format modules (the same file writer the web and Apple apps use)
 *   - the shared Senapso engine bundle (apple/Senapso/Senapso/Capture/senapso-engine.js) that
 *     reads and sorts the page, so a save gets its kind like an Apple save does
 *   - theme.css and the Karst fonts
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(ROOT, 'dist-chrome');
const EXT = path.join(ROOT, 'chrome-extension');
// What folder-write.js imports, and what that imports.
const LIB = ['folder-write.js', 'folder-v2.js', 'folder-format.js', 'collection-map.js', 'cosmos.js'];
const FONTS = ['karst-regular.woff2', 'karst-medium.woff2'];

fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(path.join(OUT, 'lib'), { recursive: true });
fs.mkdirSync(path.join(OUT, 'fonts'), { recursive: true });

for (const f of fs.readdirSync(EXT)) if (!f.endsWith('.md')) fs.copyFileSync(path.join(EXT, f), path.join(OUT, f));
for (const f of LIB) fs.copyFileSync(path.join(ROOT, 'src', 'lib', f), path.join(OUT, 'lib', f));
for (const f of FONTS) fs.copyFileSync(path.join(ROOT, 'fonts', f), path.join(OUT, 'fonts', f));
fs.copyFileSync(path.join(ROOT, 'theme.css'), path.join(OUT, 'theme.css'));
fs.copyFileSync(path.join(ROOT, 'icons', 'app', 'icon-192.png'), path.join(OUT, 'icon-192.png'));

const engine = path.join(ROOT, 'apple', 'Senapso', 'Senapso', 'Capture', 'senapso-engine.js');
if (fs.existsSync(engine)) {
  fs.copyFileSync(engine, path.join(OUT, 'senapso-engine.js'));
} else {
  fs.writeFileSync(path.join(OUT, 'senapso-engine.js'), '/* No Senapso engine yet: saves stay plain links. */\n');
  console.warn('[build-chrome] no shared engine bundle (npm run build:engine): saves stay plain links');
}

// Every file folder-write.js imports must be in lib/.
for (const f of LIB) {
  const src = fs.readFileSync(path.join(OUT, 'lib', f), 'utf8');
  for (const m of src.matchAll(/from\s+'\.\/([^']+)'/g)) {
    if (!LIB.includes(m[1])) throw new Error(`[build-chrome] lib/${f} imports ${m[1]}, which isn't copied: add it to LIB`);
  }
}

const version = require(path.join(EXT, 'manifest.json')).version;
console.log(`[build-chrome] dist-chrome/ ready (Save to Senapso ${version}). Load it unpacked at chrome://extensions.`);
