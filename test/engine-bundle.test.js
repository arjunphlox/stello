// The one-file engine the Apple apps (JavaScriptCore) and the extensions run.
// It must be up to date with the readers, run in an engine with none of the web
// globals (no URL, TextEncoder, fetch, timers), and answer exactly what the Worker's
// /api/classify answers.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { readFileSync } from 'node:fs';
import { bundle, OUT } from '../scripts/build-engine.mjs';
import { classifyPages } from '../src/lib/readers/classify.js';
import { makeNet } from '../src/lib/readers/pipeline.js';

const NOW = '2026-11-20T10:00:00.000Z';

test('the committed bundle matches the readers (run npm run build:engine)', async () => {
  assert.equal(readFileSync(OUT, 'utf8'), await bundle());
});

/** A bare JavaScript realm, like a JSContext: only the language built-ins. */
function bareEngine(routes, calls) {
  const ctx = vm.createContext({});
  for (const name of ['URL', 'URLSearchParams', 'TextEncoder', 'TextDecoder', 'fetch', 'setTimeout', 'structuredClone']) {
    assert.equal(vm.runInContext(`typeof ${name}`, ctx), 'undefined', `${name} should be missing`);
  }
  vm.runInContext(readFileSync(OUT, 'utf8'), ctx, { filename: 'senapso-engine.js' });
  ctx.__senapsoNativeGet = (url, timeout, headersJSON, cb) => {
    calls.push({ url, timeout, headers: JSON.parse(headersJSON) });
    const r = routes[url];
    const body = r == null ? 'not found' : (typeof r.body === 'string' ? r.body : JSON.stringify(r.body));
    Promise.resolve().then(() => cb(r?.status ?? (r ? 200 : 404), body, url));
  };
  return (page) => new Promise((resolve) => {
    ctx.SenapsoEngine.readJSON(JSON.stringify({ ...page, now: NOW }), (json, err) => resolve(json == null ? { error: err } : JSON.parse(json)));
  });
}

function workerFetch(routes, calls) {
  return async (url, init) => {
    calls.push({ url: String(url), headers: init?.headers });
    const r = routes[String(url)];
    const body = r == null ? 'not found' : (typeof r.body === 'string' ? r.body : JSON.stringify(r.body));
    return new Response(body, { status: r?.status ?? (r ? 200 : 404) });
  };
}

const ld = (o) => `<script type="application/ld+json">${JSON.stringify(o)}</script>`;
const head = (inner) => `<html><head>${inner}</head><body><p>Body text for the page.</p></body></html>`;

const CASES = [
  { name: 'GitHub repo → tool with API facts', kind: 'tool', page: { url: 'https://github.com/BurntSushi/ripgrep', html: head('<meta property="og:title" content="GitHub - BurntSushi/ripgrep"><meta property="og:image" content="https://opengraph.githubassets.com/x">'), status: 200 },
    routes: { 'https://api.github.com/repos/BurntSushi/ripgrep': { body: { name: 'ripgrep', full_name: 'BurntSushi/ripgrep', owner: { login: 'BurntSushi' }, html_url: 'https://github.com/BurntSushi/ripgrep', description: 'search', stargazers_count: 48211, language: 'Rust', license: { spdx_id: 'Unlicense', name: 'The Unlicense' }, pushed_at: '2026-09-30T14:02:11Z', topics: ['cli'] } } } },
  { name: 'Shopify product with .json gallery', kind: 'product', page: { url: 'https://stuffcool.com/products/mag-dock', html: head('<link rel="preconnect" href="https://cdn.shopify.com"><meta property="og:image" content="https://stuffcool.com/og.jpg">'), status: 200 },
    routes: { 'https://stuffcool.com/products/mag-dock.json': { body: { product: { title: 'Mag Dock', vendor: 'Stuffcool', product_type: 'Desk', variants: [{ price: '2699.00' }], images: [{ src: 'https://stuffcool.com/cdn/shop/files/1.jpg' }, { src: 'https://stuffcool.com/cdn/shop/files/2.jpg' }] } } } } },
  { name: 'Course JSON-LD', kind: 'course', page: { url: 'https://example.com/motion-basics', html: head(ld({ '@type': 'Course', name: 'Motion basics', provider: { '@type': 'Organization', name: 'Motion Lab' } })), status: 200 } },
  { name: 'Article with author and date', kind: 'article', page: { url: 'https://www.smashingmagazine.com/2026/03/design-tokens-guide/', html: head(`<meta property="og:type" content="article"><meta property="og:title" content="A Guide To Design Tokens — Smashing">${ld({ '@type': 'Article', headline: 'A Guide To Design Tokens', author: { '@type': 'Person', name: 'Ana Ruiz' }, datePublished: '2026-03-04T08:00:00Z' })}`) + '<p>' + 'word '.repeat(900) + '</p>', status: 200 } },
  { name: 'Book with ISBN and Open Library', kind: 'book', page: { url: 'https://www.amazon.com/dp/0262033844', html: head('<meta property="og:title" content="Introduction to Algorithms">'), status: 200 },
    routes: { 'https://openlibrary.org/api/books?bibkeys=ISBN:9780262033848&format=json&jscmd=data': { body: { 'ISBN:9780262033848': { title: 'Introduction to Algorithms', authors: [{ name: 'Thomas H. Cormen' }], number_of_pages: 1292 } } } } },
  { name: 'Tweet with syndication', kind: 'post', page: { url: 'https://x.com/rauchg/status/1790000000000000000', html: head('<meta property="og:title" content="Guillermo Rauch on X">'), status: 200 },
    routes: { 'https://cdn.syndication.twimg.com/tweet-result?id=1790000000000000000&lang=en&token=4': { body: { text: 'Ship it — the 日本語 test ✨', user: { name: 'Guillermo Rauch', screen_name: 'rauchg' }, created_at: '2026-05-01T10:00:00.000Z', mediaDetails: [{ media_url_https: 'https://pbs.twimg.com/media/x.jpg' }] } } } },
  { name: 'Unreadable page: URL decides, no fetch', kind: 'post', page: { url: 'https://www.instagram.com/p/C1abcDEF/', html: '' } },
  { name: 'Gone page', kind: 'link', page: { url: 'https://example.org/old', html: head('<title>Not found</title>'), status: 404 } },
  { name: 'kindOnly import read with labels', page: { url: 'https://fonts.google.com/specimen/Inter', html: head('<meta property="og:title" content="Inter - Google Fonts">'), status: 200, collectionLabels: ['Typeface', 'Tools'], kindOnly: true } },
  { name: 'Enrich asKind article', kind: 'article', page: { url: 'https://blog.example.com/notes/x', html: head('<meta property="og:title" content="Notes">'), status: 200, asKind: 'article' } },
  { name: 'Unicode and punycode host', page: { url: 'https://münchen.example/straße?q=ü#a', html: head('<meta property="og:title" content="Grüße &amp; Café"><meta property="og:image" content="/img/ä.png">'), status: 200, finalURL: 'https://xn--mnchen-3ya.example/stra%C3%9Fe' } },
  { name: 'YouTube music lookup', page: { url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ', html: head('<meta property="og:title" content="Rick Astley - Never Gonna Give You Up (Official Video)"><meta property="og:type" content="video.other"><meta itemprop="genre" content="Music">'), status: 200 } },
  { name: 'Bad url is refused', page: { url: 'ftp://nope', html: '' } },
];

for (const c of CASES) {
  test(`same answer as the Worker: ${c.name}`, async () => {
    const routes = c.routes ?? {};
    const deviceCalls = [], workerCalls = [];
    const device = await bareEngine(routes, deviceCalls)(c.page);
    const out = await classifyPages(c.page, {}, { net: makeNet({ fetchImpl: workerFetch(routes, workerCalls) }), now: new Date(NOW) });
    const worker = JSON.parse(JSON.stringify(out.body));
    // A refused page: the apps only need to know it failed (they keep their own fallback).
    if (worker.error) assert.equal(device.error, worker.error);
    else assert.deepEqual(device, worker);
    if (c.kind) assert.equal(device.kind, c.kind);
    assert.deepEqual(deviceCalls.map((x) => x.url), workerCalls.map((x) => x.url));
  });
}
