/* Save to Senapso settings: pick the Senapso folder once. */
import { getFolder, setFolder, access } from './folder.js';

const $ = (id) => document.getElementById(id);
document.documentElement.dataset.theme = matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';

async function paint() {
  const folder = await getFolder();
  const state = await access(folder);
  $('name').hidden = !folder;
  $('name').textContent = folder ? folder.name : '';
  $('pick').textContent = folder ? 'Change folder' : 'Choose folder';
  $('allow').hidden = state !== 'prompt';
  $('status').textContent = state === 'prompt' ? 'Chrome needs your OK to save into this folder again.' : '';
}

$('pick').onclick = async () => {
  try {
    const handle = await window.showDirectoryPicker({ id: 'senapso-folder', mode: 'readwrite' });
    await setFolder(handle);
    await paint();
  } catch (e) {
    if (!e || e.name !== 'AbortError') $('status').textContent = 'Couldn’t use that folder.';
  }
};
$('allow').onclick = async () => { await access(await getFolder(), true); await paint(); };
paint();
