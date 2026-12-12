/* Save to Senapso popup: saves the open page into the Senapso folder picked in settings. */
import { getFolder, access } from './folder.js';
import { saveLink } from './save.js';

const $ = (id) => document.getElementById(id);
const dark = matchMedia('(prefers-color-scheme: dark)');
document.documentElement.dataset.theme = dark.matches ? 'dark' : 'light';

const KINDS = { article: 'Article', product: 'Product', book: 'Book', music: 'Music', video: 'Video', tool: 'Tool', post: 'Post', course: 'Course', resource: 'Resource', place: 'Place', link: 'Link' };
const domainOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ''); } catch { return ''; } };
const openSettings = () => chrome.runtime.openOptionsPage();

async function main() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  const url = tab && tab.url;
  $('title').textContent = (tab && tab.title) || url || '';
  $('site').textContent = domainOf(url);
  const folder = await getFolder();
  const $save = $('save');
  const $status = $('status');

  if (!folder) {
    $save.textContent = 'Choose your Senapso folder';
    $save.onclick = openSettings;
    $('folder').textContent = 'Pick it once and every save goes there.';
    return;
  }
  $('folder').innerHTML = '';
  $('folder').append('Saves to ', Object.assign(document.createElement('a'), { href: '#', textContent: folder.name, onclick: (e) => { e.preventDefault(); openSettings(); } }));

  if (!/^https?:/i.test(url || '')) {
    $save.disabled = true;
    $status.textContent = 'Only web pages can be saved.';
    return;
  }
  const saved = (await chrome.storage.local.get('saved')).saved || {};
  if (saved[url]) $status.textContent = 'Already saved from this browser.';

  $save.onclick = async () => {
    $save.disabled = true;
    $status.classList.remove('is-error');
    try {
      // Chrome may ask once more after a restart; the click lets it ask.
      if ((await access(folder, true)) !== 'granted') throw new Error(`Senapso needs access to ${folder.name} again. Open settings to allow it.`);
      const out = await saveLink(folder, { url, title: tab.title }, (step) => {
        $status.textContent = step === 'reading' ? 'Reading the page…' : 'Saving…';
      });
      saved[url] = out.path;
      await chrome.storage.local.set({ saved });
      $save.textContent = 'Saved';
      $status.textContent = `Saved as ${KINDS[out.kind] || out.kind.charAt(0).toUpperCase() + out.kind.slice(1)}.`;
    } catch (err) {
      $save.disabled = false;
      $status.classList.add('is-error');
      $status.textContent = (err && err.message) || 'Couldn’t save this page.';
    }
  };
}
main();
