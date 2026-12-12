# Senapso web app that opens your folder

Folded in from the Claude Doc plan (https://claude.ai/artifact/2SyKBxXDvxHagrKwTFzXDD) when step 4 merged, Dec 3 2026. Status: **all four steps done**.

## In short

Senapso web stays as a page that opens your Senapso Library folder and nothing else. It has no sign-in, no Senapso server and no second copy of your data. Arjun asked for this on Dec 3 2026 so that Windows users aren't left out: they get the folder through iCloud for Windows and open it in Chrome or Edge. Someone with no Apple devices can pick any folder (OneDrive, Dropbox or a local one).

## Browsers

| Browser | Opens the folder? | What the person sees |
|---|---|---|
| Chrome, Edge, Brave, Arc, Opera (Windows, Mac, Linux) | Yes, directly | Picks the folder once |
| Safari on Mac, iPad and iPhone | Through the Senapso Safari extension | Works when the Senapso app is installed and has the folder |
| Chrome on Android | In principle (Chrome 132 and later), untested | Same as desktop Chrome |
| Chrome or Edge on iPhone and iPad | No | A note: use Safari with the Senapso app, or a computer |
| Firefox | No | A note: open the page in Chrome or Edge |

Source: MDN browser-compat-data for `showDirectoryPicker`, read Dec 3 2026.

## Steps

1. **Cut the web's server calls** (PR #213). Saving, editing, deleting, Enrich and pictures happen in the page (`src/lib/item-edit.js`) and are written to the folder. When the Save to Senapso Chrome extension is installed, it reads link pages.
2. **Open without sign-in** (PR #214). Removed the sign-in gate. Browsers that can't open folders show a plain note.
3. **Move the last shared parts into the folder** (PR #215). Item slugs go in the item file's `slug:` line, written only when the slug differs from the file name. Name, designation and photo go in `senapso.json` under `profile`. Web and Apple read and write both in the same way.
4. **Make the site plain files** (Dec 3 2026). `wrangler.jsonc` serves only `dist/`, with no Worker code and no bindings. The sign-in, pairing and save pages aren't served any more. `/privacy` still works for App Store Connect. The Apple apps' server sync (`SyncBridge`, `ProfileSync`, the old canvas copy) is switched off. Hosting stays free: Cloudflare doesn't charge for static assets.

## Keeping step with the Apple apps

- The folder is the contract. Any new file rule gets a shared fixture before either app uses it. The fixture files are `test/fixtures/folder-*.json` and the matching Swift tests.
- Link sorting runs from the same engine (`senapso-engine.js`).
- Shared screens keep the same look on web and Apple. Apple-only features stay Apple-only.
- Senapso never syncs anything itself: iCloud Drive (or another sync app) carries the folder between devices.

## Still to decide or do

- The old Worker code, the Figma plugin and the Senapso MCP were removed from the repo in Dec 2026 (last commit with them: `0b5e7b0`). The D1 database, the R2 bucket and the secrets still exist, unbound and unused; deleting each needs Arjun's separate yes ([plan](https://claude.ai/artifact/CLg7R1FnN7g7geBfUTu6Rr)).
- Not yet tried on Windows: how fast the first open is with iCloud for Windows (turning on "Always keep on this device" may help), and Chrome's "Allow on every visit" folder permission.
