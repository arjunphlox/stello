/**
 * Save to Stello: lets the Stello web app ask this extension to read a link (background.js).
 * Runs only on Stello's own pages (manifest content_scripts). The page sees
 * `data-stello-chrome` on <html> and posts { stelloRead: id, url }; the answer comes back as
 * { stelloReadReply: id, result }.
 */
document.documentElement.dataset.stelloChrome = chrome.runtime.getManifest().version;

window.addEventListener('message', (e) => {
  if (e.source !== window || !e.data || typeof e.data.stelloRead !== 'string') return;
  const id = e.data.stelloRead;
  const answer = (result) => window.postMessage({ stelloReadReply: id, result: result || null }, location.origin);
  try {
    chrome.runtime.sendMessage({ type: 'read', url: e.data.url }, (result) => {
      if (chrome.runtime.lastError) answer(null); else answer(result);
    });
  } catch { answer(null); }   // the extension was reloaded: this page needs a reload too
});
