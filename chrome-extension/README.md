# Stello for Chrome

The whole Stello web app as a Chrome extension page, with no server: it reads and writes the
Stello Library folder you add (File System Access), saves links with the Stello engine (the
same readers the Apple apps run), and keeps settings and the profile on this browser.

- `manifest.json`, `background.js`: the extension (the toolbar button opens Stello in a tab).
- `local-api.js`: loaded in place of `auth-client.js`; answers the app's `/api/*` calls in the
  page (save, edit, delete, Enrich = read the page again, profile).
- Build: `node scripts/build-chrome-extension.js` → `dist-chrome/` (not committed). It copies
  the web app, moves nothing else: `index.html` gets `local-api.js` instead of `auth-client.js`,
  a local GSAP instead of the CDN, and no offline/PWA parts.
- Install: Chrome → `chrome://extensions` → Developer mode → Load unpacked → `dist-chrome/`.
  After a rebuild, press the reload arrow on the Stello card there.
