/**
 * One page in, the readers' answer out: the checks and batching the old `/api/classify`
 * route did, without the route (the Worker was retired Dec 2026).
 *
 * The Apple apps run the same readers on the device (engine/portable.js →
 * senapso-engine.js, `PageSorter.swift`). `pageInput` is shared with that bundle, so
 * both check a page the same way, and `classifyPages` is the reference answer that
 * `test/engine-bundle.test.js` and `scripts/engine-parity.mjs` compare the bundle to.
 *
 * Page: `{ url, html?, status?, finalURL?, collectionLabels?, asKind?, kindOnly? }`, or
 * `{ pages: [...] }` up to `batchMax` (default 1). A page that fails comes back as
 * `{ url, error }`. `html: ""` means the page couldn't be read: the URL and labels decide.
 * `asKind` reads an already-typed item as that kind (Enrich), `kindOnly` skips the
 * readers (import).
 */
import { readPage, makeNet, MAX_HTML_BYTES, READ_AS_KINDS } from './pipeline.js';

export const MAX_LABELS = 50;

export function batchMax(env) {
  const n = parseInt(env?.CLASSIFY_BATCH_MAX ?? '1', 10);
  return Number.isFinite(n) && n >= 1 ? Math.min(n, 20) : 1;
}

/** Validates one page from the request body; returns readPage input or an error string. */
export function pageInput(p) {
  if (!p || typeof p !== 'object') return 'page must be an object';
  if (typeof p.url !== 'string' || !/^https?:\/\//i.test(p.url)) return 'url must be an http(s) link';
  if (p.html != null && typeof p.html !== 'string') return 'html must be a string';
  const labels = Array.isArray(p.collectionLabels) ? p.collectionLabels.filter((l) => typeof l === 'string').slice(0, MAX_LABELS) : [];
  return {
    url: p.url,
    html: p.html ? p.html.slice(0, MAX_HTML_BYTES) : null,
    status: Number.isInteger(p.status) ? p.status : null,
    finalURL: typeof p.finalURL === 'string' ? p.finalURL : null,
    collectionLabels: labels,
    // HTML (or "" for an unreadable page) from the app: never refetch the page from
    // Cloudflare's IP.
    fetchPage: p.html == null,
    asKind: READ_AS_KINDS.has(p.asKind) ? p.asKind : null,
    kindOnly: p.kindOnly === true,
  };
}

export async function classifyPages(body, env, { net = makeNet(), now = new Date() } = {}) {
  const many = Array.isArray(body?.pages);
  const pages = many ? body.pages : [body];
  if (!pages.length) return { status: 400, body: { error: 'No pages' } };
  const max = batchMax(env);
  if (pages.length > max) return { status: 413, body: { error: `At most ${max} page(s) per request`, max } };

  const results = [];
  for (const p of pages) {
    const input = pageInput(p);
    if (typeof input === 'string') { results.push({ url: p?.url ?? null, error: input }); continue; }
    try {
      results.push(await readPage({ ...input, net, now }));
    } catch (err) {
      results.push({ url: input.url, error: String(err?.message || err) });
    }
  }
  if (many) return { status: 200, body: { results } };
  const [one] = results;
  return { status: one.error ? 400 : 200, body: one };
}

