#!/usr/bin/env node
// Calendar perf check at library scale (time grid): loads index.html in headless
// Chromium with a mocked API serving N synthetic items, then measures launch,
// panning, zooming out to the whole year and memory with the calendar on screen.
//
//   node scripts/perf-calendar.mjs [--n 10000] [--export path/to/senapso-library.json] [--shots dir]
//
// Budgets (senapso-performance-rules): launch-to-grid < 1 s, no main-thread
// stall > 50 ms while scrolling, memory < 500 MB.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = Object.fromEntries(process.argv.slice(2).reduce((a, v, i, all) => {
  if (v.startsWith('--')) a.push([v.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : true]);
  return a;
}, []));
const N = parseInt(args.n || '10000', 10);

// ---- Synthetic library ----
function seedItems() {
  if (args.export && fs.existsSync(args.export)) {
    const d = JSON.parse(fs.readFileSync(args.export, 'utf8'));
    return d.items || d;
  }
  const kinds = ['link', 'product', 'tool', 'post', 'article', 'resource', 'website'];
  const cats = ['format', 'domain', 'style', 'subject', 'tool', 'mood', 'color'];
  return Array.from({ length: 500 }, (_, i) => ({
    title: `Sample item ${i} with a reasonably long title`,
    source_url: `https://example${i % 50}.com/page/${i}`,
    domain: `example${i % 50}.com`,
    summary: 'A summary sentence about the item. '.repeat(4),
    body_markdown: 'Body text. '.repeat(40),
    kind: kinds[i % kinds.length],
    tags: Array.from({ length: 14 }, (_, t) => ({ tag: `tag${(i * 7 + t) % 300}`, category: cats[t % cats.length], weight: 0.3 + (t % 7) / 10 })),
    images: i % 5 ? [{ path: `img/x/${i}.webp`, is_primary: true, width: 1200, height: 600 + (i % 7) * 100 }] : [],
    snippets: [],
    enrichment_status: 'vision_done',
  }));
}
// --demo: the 522 real saves from the time grid prototype, with their thumbnails (bundles of base64 images)
let DEMO = null;
if (args.demo) {
  const raw = JSON.parse(fs.readFileSync(String(args.demo), 'utf8'));
  const P = v => typeof v === 'string' ? JSON.parse(v.replace(/'/g, '"')) : v;
  const bundles = {};
  const img = (n, j) => { const b = bundles[n] || (bundles[n] = JSON.parse(fs.readFileSync(path.join(String(args.bundles), 't' + n + '.json'), 'utf8'))); return Buffer.from(b[j], 'base64'); };
  DEMO = { img, items: raw.map((r, i) => { const bt = P(r.bt), tc = P(r.tc) || []; return {
    id: 'demo-' + i, slug: 'demo-' + i, user_id: 'perf-user', title: r.t, source_url: r.u, domain: r.d, summary: r.s, kind: 'website',
    added_at: new Date(r.a).toISOString(), deleted_at: null, enrichment_status: 'vision_done',
    tags: tc.map(([tag, c, w]) => ({ tag, category: { y: 'style', c: 'color', f: 'format', i: 'subject' }[c] || 'subject', weight: w })),
    images: bt ? [{ path: `img/demo/${bt[0]}/${bt[1]}`, is_primary: true, width: +r.w, height: +r.h }] : [], snippets: [] }; }) };
}
const seed = seedItems();
const t0 = Date.parse('2026-11-27T00:00:00Z');
const ITEMS = DEMO ? DEMO.items : Array.from({ length: N }, (_, i) => {
  const s = seed[i % seed.length];
  return {
    ...s,
    id: `perf-${i}`,
    slug: `perf-${i}`,
    user_id: 'perf-user',
    added_at: new Date(t0 - i * 3 * 3600 * 1000).toISOString(),
    deleted_at: null,
    enrichment_status: 'vision_done',
  };
});

const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.json': 'application/json', '.woff2': 'font/woff2', '.webmanifest': 'application/manifest+json' };


async function main() {
  const browser = await chromium.launch({ args: ['--enable-precise-memory-info', '--js-flags=--expose-gc'] });
  const ctx = await browser.newContext({ viewport: args.phone ? { width: 390, height: 844 } : { width: 1440, height: 900 }, hasTouch: !!args.phone, serviceWorkers: 'block' });
  await ctx.route('**/*', async (route) => {
    const url = new URL(route.request().url());
    if (url.hostname !== 'senapso.test') {
      if (url.hostname.includes('jsdelivr')) return route.continue().catch(() => route.fulfill({ body: '' }));
      return route.fulfill({ contentType: 'image/png', body: PNG });
    }
    const p = url.pathname;
    if (p === '/api/auth/me') return route.fulfill({ json: { user: { id: 'perf-user', email: 'perf@example.com' } } });
    if (p === '/api/items') {
      const off = +url.searchParams.get('offset') || 0, lim = +url.searchParams.get('limit') || 1000;
      return route.fulfill({ contentType: 'application/json', body: JSON.stringify({ items: ITEMS.slice(off, off + lim) }) });
    }
    if (p.startsWith('/api/')) return route.fulfill({ json: {} });
    if (DEMO && p.startsWith('/img/demo/')) { const [, , , n, j] = p.split('/'); const b = DEMO.img(n, +j); return route.fulfill({ contentType: b[0] === 0xff ? 'image/jpeg' : b[0] === 0x89 ? 'image/png' : 'image/webp', body: b }); }
    if (p.startsWith('/img/')) return route.fulfill({ contentType: 'image/png', body: PNG });
    const file = path.join(ROOT, p === '/' ? 'index.html' : p);
    if (!file.startsWith(ROOT) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) return route.fulfill({ status: 404, body: '' });
    return route.fulfill({ contentType: MIME[path.extname(file)] || 'application/octet-stream', body: fs.readFileSync(file) });
  });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(String(e)));
  if (args.debug) { page.on('console', m => console.error('LOG', m.text())); await page.addInitScript(() => { window.__dbg = 1; }); }
  await page.addInitScript(() => {
    window.__perf = { longTasks: [], first: 0 };
    new PerformanceObserver((l) => l.getEntries().forEach(e => window.__perf.longTasks.push({ start: e.startTime, dur: e.duration }))).observe({ type: 'longtask', buffered: true });
    const mo = new MutationObserver(() => { if (!window.__perf.first && document.querySelector('#tg .tg-hdr')) { window.__perf.first = performance.now(); mo.disconnect(); } });
    document.addEventListener('DOMContentLoaded', () => mo.observe(document.body, { childList: true, subtree: true }));
  });
  await page.goto('http://senapso.test/index.html' + (args.query ? '?' + args.query : ''));
  await page.waitForFunction(() => window.__perf.first > 0, null, { timeout: 60000 });
  await page.waitForTimeout(6000);
  const shots = args.shots && String(args.shots);
  if (shots) fs.mkdirSync(shots, { recursive: true });
  const shot = async n => { if (shots) await page.screenshot({ path: path.join(shots, n + '.png') }); };
  const heap = async () => { await page.evaluate(() => window.gc && window.gc()); return page.evaluate(() => Math.round(performance.memory.usedJSHeapSize / 1048576)); };
  const count = () => page.evaluate(() => ({ cards: document.querySelectorAll('#tg-world .tg-card').length, nodes: document.getElementsByTagName('*').length, label: document.querySelector('#tg-label').textContent }));
  const launch = { first: Math.round(await page.evaluate(() => window.__perf.first)), items: await page.evaluate(() => window.SenapsoApp.items().length), ...(await count()), longTasks: await page.evaluate(() => window.__perf.longTasks.map(t => Math.round(t.dur)).sort((a, b) => b - a).slice(0, 6)), heapMB: await heap() };
  await shot('1-senapso-filled');
  const frames = async fn => {
    await page.evaluate(() => { window.__perf.longTasks = []; window.__perf.frames = []; window.__perf.stopFrames = false; let last = performance.now(); const tick = t => { window.__perf.frames.push(t - last); last = t; if (!window.__perf.stopFrames) requestAnimationFrame(tick); }; requestAnimationFrame(tick); });
    await fn();
    await page.evaluate(() => { window.__perf.stopFrames = true; });
    await page.waitForTimeout(800);
    return page.evaluate(() => ({ over50: window.__perf.longTasks.filter(t => t.dur > 50).length, longTasks: window.__perf.longTasks.map(t => Math.round(t.dur)).sort((a, b) => b - a).slice(0, 6), frames: window.__perf.frames.length, slowFrames: window.__perf.frames.filter(f => f > 50).length, p95FrameMs: Math.round([...window.__perf.frames].sort((a, b) => a - b)[Math.floor(window.__perf.frames.length * 0.95)]) }));
  };
  // zoom out of the Senapso card (double click), then a few weeks in view
  const vw = args.phone ? 390 : 1440, vh = args.phone ? 844 : 900;
  await page.mouse.dblclick(vw / 2, vh * .45); await page.waitForTimeout(900);
  await shot('2-around-senapso');
  await page.keyboard.down('Control');
  for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, 60); await page.waitForTimeout(40); }
  await page.keyboard.up('Control'); await page.waitForTimeout(shots ? 2500 : 600);
  await shot('3-weeks');
  const pan = await frames(async () => {
    for (let r = 0; r < 4; r++) {
      await page.mouse.move(vw * .75, vh / 2); await page.mouse.down();
      for (let i = 0; i < 40; i++) { await page.mouse.move(vw * .75 - i * vw / 80, vh / 2 - i * 6); await page.waitForTimeout(16); }
      await page.mouse.up(); await page.waitForTimeout(900);
    }
    for (let i = 0; i < 80; i++) { await page.mouse.wheel(0, 600); await page.waitForTimeout(50); }
  });
  pan.after = await count(); pan.heapMB = await heap();
  await shot('4-after-pan');
  const zoom = await frames(async () => {
    await page.keyboard.down('Control');
    for (let i = 0; i < 30; i++) { await page.mouse.wheel(0, 80); await page.waitForTimeout(30); }
    await page.keyboard.up('Control'); await page.waitForTimeout(700);
  });
  if (shots) await page.waitForTimeout(2500);
  zoom.after = await count(); zoom.heapMB = await heap();
  // Regression guard: a card too small for two lines of title shows no title on hover (only its pill)
  zoom.smallTitle = await page.evaluate(() => { const c = [...document.querySelectorAll('#tg-world .tg-card')].map(e => [e, e.getBoundingClientRect()]).find(([, r]) => r.width > 4 && r.width < 140 && r.left > 0 && r.top > 0 && r.right < innerWidth && r.bottom < innerHeight); if (!c) return 'none in view'; c[0].dispatchEvent(new MouseEvent('mouseover', { bubbles: true })); return document.querySelector('#tg-ov .tg-ot').classList.contains('on') ? 'SHOWN (regression)' : 'hidden'; });
  await shot('5-whole-year');
  // open the jump menu
  await page.click('#tg-label'); await page.waitForTimeout(300); await shot('6-menu');
  await page.keyboard.press('Escape'); await page.click('#tg-yr'); await page.waitForTimeout(300); await shot('6a-year-menu');
  const yr = await page.$('#tg-menu [data-yr]'); if (yr) { await yr.click(); await page.waitForTimeout(200); }
  const oct = await page.$('#tg-sub button:nth-of-type(2)');
  if (oct) { await oct.click(); await page.waitForTimeout(shots ? 3000 : 1600); await shot('6b-jumped'); await page.keyboard.press('-'); await page.keyboard.press('-'); await page.waitForTimeout(1200); await shot('6c-weeks'); }
  await page.keyboard.press('Escape'); await page.waitForTimeout(200);
  // back home, open a save with a double click (side panel in this chunk), search
  await page.keyboard.press('h'); await page.waitForTimeout(1200);
  await page.mouse.dblclick(vw / 2, vh * .45); await page.waitForTimeout(1200);
  await page.keyboard.press('-'); await page.keyboard.press('-'); await page.waitForTimeout(500);
  const box = await page.evaluate(() => { const c = [...document.querySelectorAll('#tg-world .tg-card')].map(e => e.getBoundingClientRect()).find(r => r.top > 60 && r.left > 30 && r.right < innerWidth - 30 && r.bottom < innerHeight - 120); return c && { x: c.left + c.width / 2, y: c.top + c.height / 2 }; });
  if (box) { await page.mouse.dblclick(box.x, box.y); await page.waitForTimeout(1200); }
  await shot('7-open-save');
  // full view: the save fills the frame; Details opens the panel beside it; arrows step; Esc goes back
  const full = await page.evaluate(() => ({ filled: document.getElementById('tg').classList.contains('fc'), acts: getComputedStyle(document.getElementById('tg-acts')).display, label: document.querySelector('#tg-label').textContent }));
  await page.click('#tg-adet').catch(() => {}); await page.waitForTimeout(900);
  const panel = await page.evaluate(() => !!document.querySelector('.panels-container .panel'));
  await shot('7b-details');
  await page.keyboard.press('ArrowRight'); await page.waitForTimeout(900);
  await shot('7c-next');
  await page.click('#tg-label').catch(() => {}); await page.waitForTimeout(400);
  await shot('7d-same-day');
  await page.keyboard.press('Escape'); await page.waitForTimeout(300);
  await page.keyboard.press('Escape'); await page.waitForTimeout(900);
  full.backOut = await page.evaluate(() => !document.getElementById('tg').classList.contains('fc') && !document.querySelector('.panels-container .panel'));
  const s = await page.$('#search-input'); if (s) { await s.type('sample item 4', { delay: 30 }); await page.waitForTimeout(1200); }
  await shot('8-search');
  // search: tag pills above the bar; account and add popovers
  if (s) { await s.fill(''); await page.waitForTimeout(400); }
  await shot('9-tag-pills');
  const sugg = await page.evaluate(() => { const el = document.getElementById('tg-sugg'); return el ? { open: el.classList.contains('open'), groups: el.querySelectorAll('.sg').length } : null; });
  const tagBtn = await page.$('#tg-sugg button[data-tag]'); if (tagBtn) { await tagBtn.click(); await page.waitForTimeout(800); }
  await shot('9b-tag-picked');
  const chips = await page.evaluate(() => document.querySelectorAll('#tg-top .active-filter-pill').length);
  await page.click('#settings-btn').catch(() => {}); await page.waitForTimeout(700); await shot('10-account');
  await page.mouse.click(vw / 2, vh / 3); await page.waitForTimeout(500);
  await page.click('#import-btn').catch(() => {}); await page.waitForTimeout(700); await shot('11-add');
  const pop = await page.evaluate(() => { const p = document.querySelector('.panel-tool'); return p && { tool: p.dataset.tool, r: p.getBoundingClientRect().toJSON() }; });
  full.search = { sugg, chips, pop };
  // Constellation: the switch, an empty canvas's "this week" start, and back.
  await page.mouse.click(vw / 2, vh / 3); await page.waitForTimeout(400);
  full.a11yList = await page.evaluate(() => document.querySelectorAll('#tg-list li').length);
  await page.click('#tg-top .active-filter-pill').catch(() => {}); await page.waitForTimeout(600);
  // One Canvas: the pill's Arrange (Time / Kind / Free) and Show (All / a view); switches must not stall
  const pick = async sel => { await page.click('#tg-label').catch(() => {}); await page.waitForTimeout(300); await page.click('#tg-menu ' + sel).catch(() => {}); await page.waitForTimeout(1400); };
  await page.click('#tg-label').catch(() => {}); await page.waitForTimeout(300); await shot('12a-menu'); await page.keyboard.press('Escape');
  const kindSw = await frames(async () => { await pick('[data-arr="kind"]'); });
  await shot('12b-kind');
  if (args.debug) console.error('kind transform', await page.evaluate(() => document.getElementById('tg-world').style.transform));
  const kind = await page.evaluate(() => ({ on: document.getElementById('tg').classList.contains('kind'), label: document.querySelector('#tg-label').textContent.trim(), cards: document.querySelectorAll('#tg-world .tg-card').length }));
  await pick('[data-show="library"]'); await shot('12c-view-kind');
  const con = await frames(async () => { await pick('[data-arr="free"]'); });
  await shot('12d-free');
  await pick('[data-con="fresh"]'); await shot('12e-free-week');
  const week = await page.evaluate(() => document.querySelector('#tg-label').textContent.trim());
  const onCanvas = await page.evaluate(() => document.querySelectorAll('#tg-world .tg-card').length);
  await pick('[data-show="all"]'); await shot('13-back-to-time');
  const back = await page.evaluate(() => !document.getElementById('tg').classList.contains('con') && !document.getElementById('tg').classList.contains('kind'));
  await page.click('#folders-btn').catch(() => {}); await page.waitForTimeout(700); await shot('14-folders');
  // Cover (Dec 2 2026): from Kind, the view pill's Cover goes home to the filled Senapso card
  await page.click('#folders-btn').catch(() => {}); await page.waitForTimeout(500);
  await pick('[data-arr="kind"]');
  await pick('[data-cover]'); await page.waitForTimeout(800); await shot('15-cover');
  full.cover = await page.evaluate(() => ({ cover: document.getElementById('tg').classList.contains('cover'), label: document.querySelector('#tg-label').textContent.trim(), yearPill: getComputedStyle(document.getElementById('tg-yr')).display, exportBtn: getComputedStyle(document.getElementById('tg-tr')).display }));
  const folders = await page.evaluate(() => { const p = document.querySelector('.panel-tool'); return { btn: document.getElementById('folders-btn').textContent, tool: p && p.dataset.tool, inSettings: !!document.querySelector('#tpl-settings').content.querySelector('.settings-folders') }; });
  full.conSwitch = { over50: con.over50, longTasks: con.longTasks, slowFrames: con.slowFrames };
  full.kindSwitch = { over50: kindSw.over50, longTasks: kindSw.longTasks, slowFrames: kindSw.slowFrames };
  full.constellation = { kind, week, onCanvas, back, folders };
  console.log(JSON.stringify({ N, full, panelOpened: panel, launch, pan, zoom, errors: errors.slice(0, 5) }, null, 2));
  await browser.close();
}
main().catch(e => { console.error(e); process.exit(1); });
