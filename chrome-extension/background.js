/* Stello for Chrome: the toolbar button opens Stello in its own tab (or brings that tab forward). */
const PAGE = chrome.runtime.getURL('index.html');

async function openStello() {
  const [tab] = await chrome.tabs.query({ url: `${PAGE}*` });
  if (tab) {
    await chrome.tabs.update(tab.id, { active: true });
    await chrome.windows.update(tab.windowId, { focused: true });
  } else {
    await chrome.tabs.create({ url: PAGE });
  }
}

chrome.action.onClicked.addListener(openStello);
