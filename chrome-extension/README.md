# Save to Senapso (Chrome)

A light Chrome extension: a toolbar button that saves the page you're on into your Senapso
folder. No account, no server, and no library view (the Senapso apps show the folder).

- `options.html` / `options.js`: pick the Senapso folder once (kept on this browser).
- `popup.html` / `popup.js`: "Save to Senapso" for the open page.
- `save.js`: reads and sorts the page with the shared Senapso engine (`SenapsoEngine.read`),
  writes the item file with `src/lib/folder-write.js` (the same writer the apps use), copies
  its picture into `media/`, and links people and places to the folder's own files.
- `background.js` + `page-bridge.js`: the Senapso web app can't read other sites' pages itself, so on
  Senapso's own pages it asks the extension to read a link (engine) and fetch its picture. Nothing is
  stored; only Senapso's pages can ask.
- Build: `node scripts/build-chrome-extension.js` → `dist-chrome/` (not committed).
- Install: Chrome → `chrome://extensions` → Developer mode → Load unpacked → `dist-chrome/`.
