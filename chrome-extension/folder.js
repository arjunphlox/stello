/* Save to Senapso: the Senapso folder, picked once on the settings page and kept on this browser. */
const DB = 'senapso-save';

function db() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB, 1);
    req.onupgradeneeded = () => req.result.createObjectStore('kv');
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function kv(mode, fn) {
  const d = await db();
  return new Promise((resolve, reject) => {
    const t = d.transaction('kv', mode);
    const out = fn(t.objectStore('kv'));
    t.oncomplete = () => resolve(out && 'result' in out ? out.result : undefined);
    t.onerror = () => reject(t.error);
  });
}

/** The saved folder handle, or null. */
export const getFolder = () => kv('readonly', (s) => s.get('folder')).then((h) => h || null);
export const setFolder = (handle) => kv('readwrite', (s) => s.put(handle, 'folder'));

/** 'granted', 'prompt' (needs a click to allow again) or 'none' (no folder picked). */
export async function access(handle, ask = false) {
  if (!handle) return 'none';
  const opts = { mode: 'readwrite' };
  let state = await handle.queryPermission(opts);
  if (state !== 'granted' && ask) state = await handle.requestPermission(opts);
  return state === 'granted' ? 'granted' : 'prompt';
}
