#!/usr/bin/env node
/**
 * Real-page check that the one-file engine (what the Apple apps run in JavaScriptCore)
 * sorts links exactly like the Worker's /api/classify.
 *
 *   node scripts/engine-parity.mjs urls.txt [--limit 300] [--concurrency 8]
 *
 * Each page and every extra lookup (GitHub, Shopify .json, X, Open Library, music) is
 * fetched once and recorded; the Worker path runs on the live answers, then the bundle
 * runs in a bare JavaScript realm (no URL, TextEncoder, fetch or timers) on the same
 * recorded answers. Prints the kind spread and any page whose answers differ.
 */
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { classifyPages } from '../src/lib/readers/classify.js';
import { makeNet } from '../src/lib/readers/pipeline.js';
import { OUT } from './build-engine.mjs';

const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith('--'));
const opt = (name, d) => { const i = args.indexOf(`--${name}`); return i >= 0 ? Number(args[i + 1]) : d; };
const urls = readFileSync(file, 'utf8').split('\n').map((s) => s.trim()).filter(Boolean).slice(0, opt('limit', 300));
const NOW = new Date().toISOString();
const bundleText = readFileSync(OUT, 'utf8');

/** Fetch that records each answer (status, text, final URL) by URL. */
function recordingFetch(tape) {
  return async (url, init) => {
    const res = await fetch(url, init);
    const buf = new Uint8Array(await res.arrayBuffer());
    tape[String(url)] = { status: res.status, bytes: buf, finalURL: res.url || String(url) };
    return new Response(buf, { status: res.status });
  };
}

function decodeLikeMakeNet(bytes) {
  const cap = bytes.subarray(0, 2_000_000);
  try { return new TextDecoder('utf-8', { fatal: true }).decode(cap); } catch { /* fall through */ }
  for (let cut = 1; cut <= 3 && cut < cap.length; cut++) {
    try { return new TextDecoder('utf-8', { fatal: true }).decode(cap.subarray(0, cap.length - cut)); } catch { /* next */ }
  }
  return new TextDecoder('latin1').decode(cap);
}

async function one(url) {
  // The app fetches the page itself and sends the HTML; do the same.
  const pageTape = {};
  const pageNet = makeNet({ fetchImpl: recordingFetch(pageTape) });
  const page = await pageNet.get(url);
  const body = page ? { url, html: page.text, status: page.status, finalURL: page.finalURL } : { url, html: '' };

  const tape = {};
  const worker = (await classifyPages(body, {}, { net: makeNet({ fetchImpl: recordingFetch(tape) }), now: new Date(NOW) })).body;

  const ctx = vm.createContext({});
  vm.runInContext(bundleText, ctx);
  ctx.__senapsoNativeGet = (u, timeout, headersJSON, cb) => {
    const r = tape[u];
    Promise.resolve().then(() => (r ? cb(r.status, decodeLikeMakeNet(r.bytes), r.finalURL) : cb(null)));
  };
  const device = await new Promise((resolve) => ctx.SenapsoEngine.readJSON(JSON.stringify({ ...body, now: NOW }),
    (json, err) => resolve(json == null ? { error: err } : JSON.parse(json))));
  const w = JSON.parse(JSON.stringify(worker));
  const same = w.error ? device.error === w.error : JSON.stringify(device) === JSON.stringify(w);
  return { url, same, kind: w.kind ?? 'error', device, worker: w };
}

const results = [];
let next = 0;
await Promise.all(Array.from({ length: opt('concurrency', 8) }, async () => {
  while (next < urls.length) {
    const u = urls[next++];
    try { results.push(await one(u)); } catch (e) { results.push({ url: u, same: false, kind: 'crash', error: String(e) }); }
  }
}));

const spread = {};
for (const r of results) spread[r.kind] = (spread[r.kind] ?? 0) + 1;
const diffs = results.filter((r) => !r.same);
console.log(`pages: ${results.length}, same answer: ${results.length - diffs.length}, different: ${diffs.length}`);
console.log('kinds:', JSON.stringify(spread));
for (const d of diffs.slice(0, 20)) {
  console.log('\nDIFF', d.url, d.error ?? '');
  if (d.device) for (const k of new Set([...Object.keys(d.device), ...Object.keys(d.worker)])) {
    if (JSON.stringify(d.device[k]) !== JSON.stringify(d.worker[k])) console.log(`  ${k}: device=${JSON.stringify(d.device[k])?.slice(0, 200)} worker=${JSON.stringify(d.worker[k])?.slice(0, 200)}`);
  }
}
process.exit(diffs.length ? 1 : 0);
