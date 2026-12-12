// Lets Senapso web in Safari read and write the folders added in the Senapso app
// (folder-bridge.js on the page):
// window.postMessage({ senapsoFolderRequest: id, route, cmd, folder, path, ... }, location.origin)
// and listen for { senapsoFolderReply: id, ...result }.
// The version below tells the page what it can ask: 0.2 adds folders, tree, readMany and writes.
window.addEventListener("message", (event) => {
  if (event.source !== window || !event.data || event.data.senapsoFolderRequest == null) return;
  const { senapsoFolderRequest: id, ...request } = event.data;
  browser.runtime.sendMessage({ senapsoFolder: true, ...request }).then(
    (result) => window.postMessage({ senapsoFolderReply: id, ...result }, location.origin),
    (e) => window.postMessage({ senapsoFolderReply: id, error: String(e && e.message || e) }, location.origin),
  );
});
document.documentElement.dataset.senapsoExtension = "0.2";
