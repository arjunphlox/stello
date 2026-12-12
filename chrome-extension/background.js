/**
 * Save to Senapso: reads pages for the Senapso web app (folder web app, Dec 3 2026).
 *
 * A web page can't read another site's page (browsers block it), so the Senapso web app asks
 * this extension, through page-bridge.js, to read a link with the shared Senapso engine (the
 * same bundle the Apple apps and the toolbar button use) and fetch its picture. Only pages
 * on Senapso's own address can ask (page-bridge.js runs only there). Nothing is stored here.
 */
importScripts('senapso-engine.js');

const domainOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ''); } catch { return null; } };

/** A Blob → a data: URL (messages carry JSON only). */
function dataUrl(blob) {
  return new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(r.result);
    r.onerror = () => reject(r.error);
    r.readAsDataURL(blob);
  });
}

/** The page's first picture as a data: URL, or null when it can't be fetched (max 15 MB). */
async function picture(read) {
  const first = (read && read.images || []).find((i) => i && i.url);
  if (!first) return null;
  try {
    const res = await fetch(String(first.url).replace(/&amp;/g, '&'));
    if (!res.ok) return null;
    const blob = await res.blob();
    if (!/^image\//.test(blob.type) || blob.size > 15 * 1024 * 1024) return null;
    return { url: first.url, source: first.source || 'og', type: blob.type, data: await dataUrl(blob) };
  } catch { return null; }
}

async function readLink(url) {
  const E = globalThis.SenapsoEngine;
  let read = null;
  if (E && typeof E.read === 'function') {
    try { read = await E.read({ url }); } catch (err) { console.warn('[senapso] read failed', url, err); }
  }
  if (!read) return { read: null, picture: null, site: domainOf(url) };
  return { read, picture: await picture(read) };
}

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!msg || msg.type !== 'read' || !/^https?:\/\//i.test(String(msg.url || ''))) return false;
  readLink(String(msg.url)).then(reply, () => reply(null));
  return true;   // answers later
});
