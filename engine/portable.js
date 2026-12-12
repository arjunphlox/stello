/**
 * The engine as one file that runs anywhere: the Apple apps (JavaScriptCore, on the
 * Mac, iPad and iPhone and in the share and Safari extensions), the Chrome extension
 * and any browser. Built into `apple/Senapso/Senapso/Capture/senapso-engine.js` by
 * `npm run build:engine`; it sets `globalThis.SenapsoEngine`.
 *
 *   readPage(input)  kind + typed metadata, the same answer /api/classify gives
 *   read(input)      engine read(): a folder-v2 item header (web saves)
 *   readJSON(json, done)  the Apple bridge: input as JSON, done(answerJSON) or done(null, error)
 *
 * Same source and same rules as the Worker, so a link sorts the same everywhere. Rules
 * only, no AI. Network extras (GitHub, Shopify .json, X syndication, Open Library,
 * music lookups) go through `fetch` in a browser, or through the app's own
 * `__senapsoNativeGet(url, timeoutMs, headersJSON, callback(status, text, finalURL))`
 * when the host provides it (JavaScriptCore has no fetch).
 */
import './polyfills.js';
import { readPage as pipelineReadPage, makeNet, BROWSER_UA, READ_AS_KINDS } from '../src/lib/readers/pipeline.js';
import { pageInput } from '../src/lib/readers/classify.js';
import { read as engineRead, ENGINE_VERSION } from './index.js';

/** The same budget and answers as makeNet, over the app's native fetch. */
export function nativeNet({ budget = 40 } = {}) {
  let used = 0;
  async function get(url, { timeout = 15000, headers = {} } = {}) {
    if (!url || used >= budget) return null;
    used += 1;
    const all = { 'User-Agent': BROWSER_UA, ...headers };
    return new Promise((resolve) => {
      try {
        globalThis.__senapsoNativeGet(String(url), timeout, JSON.stringify(all), (status, text, finalURL) => {
          resolve(status == null ? null : { status, text: text ?? '', finalURL: finalURL || String(url) });
        });
      } catch {
        resolve(null);
      }
    });
  }
  return {
    get,
    get used() { return used; },
    async json(url, opts = {}) {
      const r = await get(url, { ...opts, headers: { Accept: 'application/json', ...(opts.headers || {}) } });
      if (!r) return null;
      if (opts.okOnly && r.status !== 200) return null;
      try { return JSON.parse(r.text); } catch { return null; }
    },
  };
}

function defaultNet() {
  return typeof globalThis.__senapsoNativeGet === 'function' ? nativeNet() : makeNet();
}

const withNow = (input) => (input && typeof input.now === 'string' ? { ...input, now: new Date(input.now) } : input);

export function readPage(input = {}) {
  const i = withNow(input);
  return pipelineReadPage({ ...i, net: i.net ?? defaultNet() });
}

export function read(input = {}) {
  const i = withNow(input);
  return engineRead({ ...i, net: i.net ?? defaultNet() });
}

/**
 * The Apple apps' entry: one page in the /api/classify body shape
 * `{ url, html?, status?, finalURL?, collectionLabels?, asKind?, kindOnly?, now? }`,
 * checked the same way the Worker checks it. `done(answerJSON)` on success,
 * `done(null, message)` when the page can't be read.
 */
export function readJSON(json, done) {
  let body;
  try { body = JSON.parse(json); } catch { done(null, 'Body must be JSON'); return; }
  const input = pageInput(body);
  if (typeof input === 'string') { done(null, input); return; }
  readPage({ ...input, now: body.now })
    .then((answer) => done(JSON.stringify(answer)))
    .catch((err) => done(null, String(err?.message || err)));
}

export { READ_AS_KINDS, ENGINE_VERSION };
