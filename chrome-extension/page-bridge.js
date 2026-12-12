/**
 * Save to Senapso: lets the Senapso web app ask this extension to read a link (background.js).
 * Runs only on Senapso's own pages (manifest content_scripts). The page sees
 * `data-senapso-chrome` on <html> and posts { senapsoRead: id, url }; the answer comes back as
 * { senapsoReadReply: id, result }.
 */
document.documentElement.dataset.senapsoChrome = chrome.runtime.getManifest().version;

window.addEventListener('message', (e) => {
  if (e.source !== window || !e.data || typeof e.data.senapsoRead !== 'string') return;
  const id = e.data.senapsoRead;
  const answer = (result) => window.postMessage({ senapsoReadReply: id, result: result || null }, location.origin);
  try {
    chrome.runtime.sendMessage({ type: 'read', url: e.data.url }, (result) => {
      if (chrome.runtime.lastError) answer(null); else answer(result);
    });
  } catch { answer(null); }   // the extension was reloaded: this page needs a reload too
});
