/* Stello calendar (time grid, chunk 1)
   ----------------------------------------------------------------------------
   The library as one pannable, zoomable calendar: 7 rows of ISO weeks, one
   column per day, newest save at the top of its day. The Stello card sits in
   last week's Thursday column. One year at a time; the jump menu switches.
   Design: "Time grid – option 2" v23 (docs/plans/time-grid.md once merged).

   Speed: layout is plain arithmetic over the year's items (no DOM). Only the
   cards in view get DOM nodes (spatial hash, pooled); when columns get small
   or too many cards are in view, days paint as colour blocks on one canvas.
   Screen-space text (labels, pills, the Stello title) sits on its own layer so
   it stays crisp at any zoom.

   Reads the library through window.StelloApp (app.js). Opening an item still
   uses the side panel; the full view comes in chunk 2. */
(function () {
  'use strict';

  const OLD = new URLSearchParams(location.search).get('grid') === 'old' || localStorage.getItem('stello.oldGrid') === '1';
  if (OLD) return;

  const DAY = 864e5, COL = 200, GAP = 16, ROWGAP = 240, PHH = 150, CELL = 800, DOT_W = 24, WEEK_GAP = 48;
  const PAINT_COL = 36;        // a column narrower than this on screen: paint colour blocks
  const DOM_CAP = 450;         // more cards than this in view: paint
  const RM = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const MON3 = MONTHS.map(m => m.slice(0, 3)), DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const TAGS = ['Explore', 'Stellate', 'Connect the dots', 'Think in constellations', 'See the pattern, not the pile', 'Collect to connect', 'Saved, not forgotten'];
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const A = () => window.StelloApp || {};

  let App = null;
  const html = document.documentElement;

  // ---------- dates ----------
  function isoWeekYear(d) {
    const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())), n = t.getUTCDay() || 7;
    t.setUTCDate(t.getUTCDate() + 4 - n);
    const y = t.getUTCFullYear(), y0 = new Date(Date.UTC(y, 0, 1));
    return [y, Math.ceil(((t - y0) / DAY + 1) / 7)];
  }
  function mondayOf(y, w) { const j4 = new Date(y, 0, 4), dow = j4.getDay() || 7; const m = new Date(y, 0, 4 - dow + 1); m.setDate(m.getDate() + (w - 1) * 7); return m; }
  const weeksIn = y => isoWeekYear(new Date(y, 11, 28))[1];
  const dayKey = d => d.getFullYear() * 10000 + d.getMonth() * 100 + d.getDate();
  const today = () => new Date();
  const homeWeek = () => { const d = today(); d.setDate(d.getDate() - 7); return isoWeekYear(d); };   // last week: [year, week]
  const part = d => d.getDate() <= 10 ? 'early' : d.getDate() <= 20 ? 'mid' : 'late';

  // ---------- state ----------
  let sugg = null;
  let root, stage, world, ov, ink, ictx, frameSvg, fp, topEl, label, ph, menu, edgeEls, nowEl;
  let active = false, YEAR = null, VW = 0, VH = 0, VX = 0, VY = 0;
  let L = null;                 // what the stage shows: the year's calendar, or the Constellation canvas
  let Lcal = null;              // the year's calendar layout (kept while Constellation shows)
  let VIEW = 'cal';             // 'cal' | 'con'
  let CON = null;               // the canvas Constellation shows: { id, name, pos: Map slug → [x, y], groups, edited, off }
  let GHOSTS = new Map();       // Constellation while searching: matches not on the canvas, slug → [x, y]
  const cam = { x: 0, y: 0, s: 1 };
  let zoomed = null;            // what fills the frame: { i: -1 } = Stello, { i, slug, cx, yTop, yMax } = a save (full view)
  let matchSet = null;          // slugs that pass search + filters, null = everything
  let hovered = null, tagI = 0;

  // ---------- layout ----------
  function hOf(it) {
    const w = it.image_width, h = it.image_height;
    const r = w && h ? h / w : it.has_image ? 630 / 1200 : 1;
    return Math.round(COL * Math.max(.55, Math.min(1.5, r)));
  }
  // Frame spacing (Arjun, Nov 29 2026, same as the Mac): the line sits one gutter
  // (24 / 16 / 12) from the sides and above the bottom bar; on desktop its top line
  // drops 30 so the pill balances the other sides. measure() refreshes these.
  let INSET = 24, TOP = 30;
  function frameGaps() {
    const g = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--gutter')) || 24;
    INSET = g; TOP = g >= 24 ? 30 : Math.max(g, 20);
  }
  function botGap() {
    const bar = document.querySelector('.bottom-bar');
    if (!bar) return 64;
    const r = bar.getBoundingClientRect();
    return Math.max(INSET, VY + VH - r.top + INSET);
  }
  function rowsFor(y) {
    const n = weeksIn(y);
    return [[46, n], [38, 45], [31, 37], [23, 30], [16, 22], [8, 15], [1, 7]];
  }
  function itemsOfYear(y) {
    const out = [];
    for (const it of App.items()) {
      if (!it.added_at) continue;
      const d = new Date(it.added_at);
      if (isNaN(d)) continue;
      if (isoWeekYear(d)[0] !== y) continue;
      out.push({ it, d });
    }
    return out;
  }
  function yearsWithItems() {   // calendar months, newest first; each remembers its newest save
    const m = new Map();
    for (const it of App.items()) {
      if (!it.added_at) continue; const d = new Date(it.added_at); if (isNaN(d)) continue;
      const k = d.getFullYear() * 100 + d.getMonth();
      const g = m.get(k); if (g) { g.n++; if (d > g.d) { g.d = d; g.slug = it.slug; } } else m.set(k, { y: d.getFullYear(), m: d.getMonth(), n: 1, d, slug: it.slug });
    }
    return [...m.values()].sort((a, b) => (b.y * 100 + b.m) - (a.y * 100 + a.m));
  }
  function layout() {
    const [hy, pw] = homeWeek(), isHome = YEAR === hy, now = today();
    const fw = VW - 2 * INSET, fh = VH - TOP - botGap();
    const HW = COL, HH = Math.round(HW * Math.max(.3, fh / Math.max(1, fw)));
    const byDay = new Map();
    for (const e of itemsOfYear(YEAR)) { const k = dayKey(e.d); let l = byDay.get(k); if (!l) byDay.set(k, l = []); l.push(e); }
    for (const l of byDay.values()) l.sort((a, b) => b.d - a.d);
    const stackH = list => list.reduce((s, e) => s + hOf(e.it), 0) + GAP * (list.length - 1);
    const ROWS = rowsFor(YEAR);
    const rc = isHome ? Math.max(0, ROWS.findIndex(([a, b]) => pw >= a && pw <= b)) : 3;
    const rows = ROWS.map(([a, b]) => {
      const cols = [], weeks = []; let x = 0;
      for (let w = a; w <= b; w++) {
        const mon = mondayOf(YEAR, w), x0 = x;
        for (let d = 0; d < 7; d++) {
          const day = new Date(mon); day.setDate(mon.getDate() + d);
          if (d > 0 && day.getDate() === 1) x += WEEK_GAP - GAP;   // a new month mid-week: room for both months' boxes
          const list = byDay.get(dayKey(day)) || null;
          // A day with no saves is only its dot: no column, no label (Arjun, Nov 30). The Stello day keeps its column.
          const cw = list || (isHome && w === pw && d === 3) ? COL : DOT_W;
          cols.push({ x, w: cw, day, list, n: list ? list.length : 0, h: list ? stackH(list) : DOT_W });
          x += cw + (d < 6 ? GAP : 0);
        }
        const sun = new Date(mon); sun.setDate(mon.getDate() + 6);
        weeks.push({ w, mon, sun, x0, x1: x, c0: cols.length - 7 }); x += WEEK_GAP;   // room for each week's box
      }
      return { cols, weeks, width: x - WEEK_GAP };
    });
    let sc = null;
    if (isHome) { const R = rows[rc], wk = R.weeks.find(w => w.w === pw); if (wk) { sc = R.cols[wk.c0 + 3]; sc.stello = true; } }
    rows.forEach((row, r) => { const dx = r === rc && sc ? -(sc.x + sc.w / 2) : -row.width / 2; row.cols.forEach(c => c.x += dx); row.weeks.forEach(w => { w.x0 += dx; w.x1 += dx; }); });
    // vertical: each column centred on its row's line; a row is as tall as its busiest day
    rows.forEach(row => {
      row.up = 0; row.down = 0;
      row.cols.forEach(c => {
        if (c.stello) {
          const half = c.list ? Math.ceil(c.list.length / 2) : 0;
          c.above = c.list ? c.list.slice(0, half) : []; c.below = c.list ? c.list.slice(half) : [];
          c.ha = c.above.length ? stackH(c.above) + GAP : 0; c.hb = c.below.length ? stackH(c.below) + GAP : 0;
          c.up = HH / 2 + c.ha; c.down = HH / 2 + c.hb;
        } else { c.up = c.h / 2; c.down = c.h / 2; }
        row.up = Math.max(row.up, c.up); row.down = Math.max(row.down, c.down);
      });
    });
    rows[rc].y = 0;
    for (let r = rc - 1; r >= 0; r--) rows[r].y = rows[r + 1].y - rows[r + 1].up - ROWGAP - rows[r].down;
    for (let r = rc + 1; r < rows.length; r++) rows[r].y = rows[r - 1].y + rows[r - 1].down + ROWGAP + rows[r].up;

    const cards = [], empties = [], groups = [];
    let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
    const put = (list, x, y) => { for (const e of list) { const h = hOf(e.it); cards.push({ it: e.it, d: e.d, x, y, w: COL, h }); y += h + GAP; } };
    rows.forEach(row => {
      row.cols.forEach(c => {
        c.top = row.y - c.up; c.bot = row.y + c.down;
        if (c.stello) { put(c.above, c.x, c.top); put(c.below, c.x, row.y + HH / 2 + GAP); }
        else if (c.list) put(c.list, c.x, c.top);
        else empties.push({ x: c.x, y: c.top, w: c.w, h: c.h, fut: c.day > now, t: `${DAYS[c.day.getDay()]} ${c.day.getDate()} ${MONTHS[c.day.getMonth()]}` });
        if (c.list || c.stello) groups.push({ k: 'day', x: c.x, w: c.w, top: c.top, bot: c.bot, t: `${DAYS[c.day.getDay()]} ${c.day.getDate()}` + (c.list ? ` · ${c.n}` : '') });
        minX = Math.min(minX, c.x); maxX = Math.max(maxX, c.x + c.w); minY = Math.min(minY, c.top); maxY = Math.max(maxY, c.bot);
      });
      const [, tw] = isoWeekYear(now);
      row.weeks.forEach(wk => {
        const cs = row.cols.slice(wk.c0, wk.c0 + 7), top = Math.min(...cs.map(c => c.top)), bot = Math.max(...cs.map(c => c.bot));
        if (!cs.some(c => c.list || c.stello)) return;   // a week with no saves: only its dots, no label or box
        const m0 = MON3[wk.mon.getMonth()], m1 = MON3[wk.sun.getMonth()];
        const range = m0 === m1 ? `${m0} ${wk.mon.getDate()}–${wk.sun.getDate()}` : `${m0} ${wk.mon.getDate()} – ${m1} ${wk.sun.getDate()}`;
        groups.push({ k: 'wk', x: wk.x0, w: wk.x1 - wk.x0, top, bot, t: `${range} • Week ${wk.w}` + (isoWeekYear(now)[0] === YEAR && wk.w === tw ? ' • this week' : '') });
      });
      let run = null;
      const close = () => { if (run && run.any) groups.push({ k: 'mo', x: run.x0, w: run.x1 - run.x0, top: run.top, bot: run.bot, t: MONTHS[run.m] }); run = null; };
      row.cols.forEach(c => {
        const m = c.day.getMonth();
        if (!run || run.m !== m) { close(); run = { m, x0: c.x, x1: c.x + c.w, top: c.top, bot: c.bot, any: !!(c.list || c.stello) }; }
        else { run.x1 = c.x + c.w; run.top = Math.min(run.top, c.top); run.bot = Math.max(run.bot, c.bot); run.any = run.any || !!(c.list || c.stello); }
      });
      close();
    });
    // spatial hash over cards + empty days
    const hash = spatial(cards);
    const ehash = new Map();
    empties.forEach((e, i) => { const k = Math.floor(e.x / CELL) + ',' + Math.floor(e.y / CELL); let a = ehash.get(k); if (!a) ehash.set(k, a = []); a.push(i); });
    const bySlug = new Map(cards.map((c, i) => [c.it.slug, i]));
    const hdr = world.querySelector('.tg-hdr');
    hdr.style.cssText = sc ? `left:${-HW / 2}px;top:${-HH / 2}px;width:${HW}px;height:${HH}px` : 'display:none';
    hdr.setAttribute('aria-label', `Stello, ${App.items().length} saves`);
    L = { HW, HH, stello: !!sc, cards, empties, groups, hash, ehash, bySlug, bounds: { minX, maxX, minY, maxY }, count: App.items().length };
    Lcal = L;
    if (VIEW === 'con') L = conLayout();
  }
  function spatial(cards) {
    const hash = new Map();
    cards.forEach((o, i) => {
      for (let gx = Math.floor(o.x / CELL); gx <= Math.floor((o.x + o.w) / CELL); gx++)
        for (let gy = Math.floor(o.y / CELL); gy <= Math.floor((o.y + o.h) / CELL); gy++) {
          const k = gx + ',' + gy; let a = hash.get(k); if (!a) hash.set(k, a = []); a.push(i);
        }
    });
    return hash;
  }
  function query(r) {
    const out = new Set();
    for (let gx = Math.floor(r.x0 / CELL); gx <= Math.floor(r.x1 / CELL); gx++)
      for (let gy = Math.floor(r.y0 / CELL); gy <= Math.floor(r.y1 / CELL); gy++) {
        const a = L.hash.get(gx + ',' + gy); if (!a) continue;
        for (const i of a) { const c = L.cards[i]; if (c.x < r.x1 && c.x + c.w > r.x0 && c.y < r.y1 && c.y + c.h > r.y0) out.add(i); }
      }
    return out;
  }
  function queryEmpty(r) {
    const out = [];
    for (let gx = Math.floor((r.x0 - COL) / CELL); gx <= Math.floor(r.x1 / CELL); gx++)
      for (let gy = Math.floor((r.y0 - 4000) / CELL); gy <= Math.floor(r.y1 / CELL); gy++) {
        const a = L.ehash.get(gx + ',' + gy); if (!a) continue;
        for (const i of a) { const e = L.empties[i]; if (e.x < r.x1 && e.x + e.w > r.x0 && e.y < r.y1 && e.y + e.h > r.y0) out.push(i); }
      }
    return out;
  }
  const viewRect = (m = 0) => ({ x0: cam.x - (VW / 2 + m) / cam.s, x1: cam.x + (VW / 2 + m) / cam.s, y0: cam.y - (VH / 2 + m) / cam.s, y1: cam.y + (VH / 2 + m) / cam.s });
  const toScreen = (x, y) => [VW / 2 + (x - cam.x) * cam.s, VH / 2 + (y - cam.y) * cam.s];
  const hdrRect = () => ({ x: -L.HW / 2, y: -L.HH / 2, w: L.HW, h: L.HH });

  // ---------- DOM ----------
  function build() {
    root = document.createElement('div');
    root.id = 'tg';
    root.innerHTML = `
      <div id="tg-stage" aria-label="Your saves as a calendar: one column per day, weeks in rows" tabindex="-1"><div id="tg-world"><div class="tg-hdr" data-hdr="1" role="button" tabindex="0" aria-label="Stello"></div></div></div>
      <canvas id="tg-ink" aria-hidden="true"></canvas><canvas id="tg-lines" aria-hidden="true"></canvas>
      <div id="tg-ov"><div class="tg-oh">Stello<sup></sup></div><div class="tg-otg">${TAGS[0]}</div><div class="tg-ot"></div><div class="tg-groups"></div><div class="tg-pills"></div><div class="tg-cgs"></div></div>
      <svg id="tg-frame" aria-hidden="true"><path id="tg-fp"/></svg>
      <div id="tg-top"><button id="tg-back" class="tg-tb" type="button" aria-label="Back to all saves" title="Back (Esc)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg></button><button id="tg-label" type="button" aria-haspopup="menu" aria-expanded="false" title="Go to a time"><span class="ph"></span><svg viewBox="0 0 10 10" aria-hidden="true"><path d="M2 3.5l3 3 3-3" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg></button><button id="tg-prev" class="tg-tb" type="button" aria-label="Older save" title="Older (←)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14.5 6l-6 6 6 6"/></svg></button><button id="tg-next" class="tg-tb" type="button" aria-label="Newer save" title="Newer (→)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9.5 6l6 6-6 6"/></svg></button></div>
      <div id="tg-edges" aria-hidden="true">${['l', 'r', 't', 'b'].map(k => `<div class="tg-em ${k}" data-k="${k}"><b></b><i></i><span></span></div>`).join('')}<div class="tg-em now"><b></b><i></i><span>Recent · back to Stello</span></div></div>
      <div id="tg-menu" role="menu" aria-label="Go to a time"></div>
      <div id="tg-a11y" class="sr-only" aria-live="polite"></div>
      <nav id="tg-list" class="sr-only" aria-label="Saves in view, oldest first"><ul></ul></nav>`;
    const mc = document.querySelector('.main-content');
    mc.prepend(root);
    // full view: the search bar's place in the bottom bar holds what you can do with the save
    const bar = document.querySelector('.bottom-bar');
    if (bar && !bar.querySelector('#tg-acts')) {
      const ic = d => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
      const acts = document.createElement('div');
      acts.id = 'tg-acts'; acts.setAttribute('role', 'group'); acts.setAttribute('aria-label', 'This save');
      acts.innerHTML =
        `<a id="tg-aopen" href="#" target="_blank" rel="noopener">${ic("<path d='M14 5h5v5M19 5l-8 8M17 14v4a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1h4'/>")}<span>Open link</span></a>` +
        `<button id="tg-adet" type="button" aria-pressed="false">${ic("<circle cx='12' cy='12' r='8'/><path d='M12 11v5'/><circle cx='12' cy='8' r='.6' fill='currentColor'/>")}<span>Details</span></button>` +
        `<button id="tg-acan" type="button" aria-pressed="false">${ic("<circle cx='6' cy='17' r='2'/><circle cx='12' cy='6' r='2'/><circle cx='18' cy='16' r='2'/><path d='M7 15.2l4-7.4M13 7.8l4 6.4M8 17h8' stroke-dasharray='2 2.2'/>")}<span>Add to canvas</span></button>` +
        `<button id="tg-ashare" type="button">${ic("<path d='M12 4v11M8 8l4-4 4 4M6 13v5a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1v-5'/>")}<span>Share</span></button>` +
        `<button id="tg-amore" type="button" aria-label="More actions" aria-haspopup="menu">${ic("<circle cx='6' cy='12' r='1.2' fill='currentColor'/><circle cx='12' cy='12' r='1.2' fill='currentColor'/><circle cx='18' cy='12' r='1.2' fill='currentColor'/>")}</button>`;
      const srch = bar.querySelector('.bar-search');
      if (srch) srch.after(acts); else bar.appendChild(acts);
    }
    // tag pills just above the search bar while it is focused (replaces the filter panel)
    sugg = document.createElement('div');
    sugg.id = 'tg-sugg'; sugg.setAttribute('role', 'listbox'); sugg.setAttribute('aria-label', 'Filter by tag');
    document.body.appendChild(sugg);
    stage = root.querySelector('#tg-stage'); world = root.querySelector('#tg-world'); ov = root.querySelector('#tg-ov');
    ink = root.querySelector('#tg-ink'); ictx = ink.getContext('2d');
    frameSvg = root.querySelector('#tg-frame'); fp = root.querySelector('#tg-fp');
    topEl = root.querySelector('#tg-top'); label = root.querySelector('#tg-label'); ph = label.querySelector('.ph'); menu = root.querySelector('#tg-menu');
    edgeEls = [...root.querySelectorAll('.tg-em:not(.now)')]; nowEl = root.querySelector('.tg-em.now');
    bindInput();
  }

  // ---------- render ----------
  const rendered = new Map();   // card index -> { el, pill }
  let groupEls = [], groupMode = '', painting = false;
  function renderGroups() {
    const box = ov.querySelector('.tg-groups');
    box.innerHTML = L.groups.map(g => `<div class="tg-og ${g.k}"><span>${esc(g.t)}</span>${g.k === 'day' ? '' : `<span class="lb">${esc(g.t)}</span>`}</div>`).join('');
    groupEls = [...box.children];
  }
  function clearCards() { rendered.forEach(r => { r.el.remove(); r.pill.remove(); }); rendered.clear(); }
  // Imageless cards: the grid card's neutral tile with its kind glyph
  const glyph = it => (A().glyphTileHTML ? A().glyphTileHTML(it) : `<span class="nm">${esc(it.title || it.domain || '')}</span>`);
  function cardEl(c, i) {
    const el = document.createElement('div');
    el.className = 'tg-card' + (c.ghost ? ' ghost' : ''); el.dataset.i = i; el.tabIndex = -1;
    el.style.cssText = `left:${c.x}px;top:${c.y}px;width:${c.w}px;height:${c.h}px`;
    if (zoomed && zoomed.i === i) { el.classList.add('zoomed'); el.style.height = trueH(c) + 'px'; }
    el.setAttribute('aria-label', c.it.title || c.it.domain || 'Save');
    if (c.it.has_image && c.it.image_path) {
      const img = document.createElement('img');
      img.alt = ''; img.decoding = 'async'; img.draggable = false;
      img.src = zoomed && zoomed.i === i && shownImg.get(c.it.slug) ? shownImg.get(c.it.slug).path : c.it.image_path;
      img.onload = () => { const k = c.it.slug; if (bitmaps.has(k) || loading.has(k) || !window.createImageBitmap) return; loading.add(k); createImageBitmap(img, { resizeWidth: BM_W, resizeQuality: 'low' }).then(bm => keepBitmap(k, bm)).catch(() => {}).finally(() => loading.delete(k)); };
      img.onerror = () => { img.remove(); el.insertAdjacentHTML('beforeend', glyph(c.it)); };
      el.appendChild(img);
    } else el.innerHTML = glyph(c.it);
    // The grid card's URL pill, review badge and post badges, at screen size (drawOverlay)
    const pill = document.createElement('div');
    pill.className = 'tg-op'; pill.dataset.i = i; pill.innerHTML = A().cardChromeHTML ? A().cardChromeHTML(c.it) : '';
    ov.querySelector('.tg-pills').appendChild(pill);
    return { el, pill };
  }
  let emptyEls = new Map();
  function render() {
    if (!L) return;
    const vr = viewRect(200), want = query(vr);
    painting = !(zoomed && zoomed.i >= 0) && (COL * cam.s < PAINT_COL || want.size > DOM_CAP);
    root.classList.toggle('painting', painting);
    // empty days are cheap DOM boxes (a year has at most 371)
    const ew = new Set(queryEmpty(vr));
    emptyEls.forEach((el, i) => { if (!ew.has(i) || painting) { el.remove(); emptyEls.delete(i); } });
    if (!painting) ew.forEach(i => {
      if (emptyEls.has(i)) return; const e = L.empties[i], el = document.createElement('div');
      // A day with no saves: one dot (the outline dots' size at any zoom), its date on hover
      el.className = 'tg-ef' + (e.fut ? ' fut' : ''); el.style.cssText = `left:${e.x + e.w / 2}px;top:${e.y + e.h / 2}px`; el.dataset.d = e.t;
      world.appendChild(el); emptyEls.set(i, el);
    });
    if (painting) { clearCards(); paint(want); }
    else {
      ictx.clearRect(0, 0, ink.width, ink.height);
      rendered.forEach((r, i) => { if (!want.has(i)) { r.el.remove(); r.pill.remove(); rendered.delete(i); } });
      const frag = document.createDocumentFragment();
      want.forEach(i => { if (rendered.has(i)) return; const r = cardEl(L.cards[i], i); rendered.set(i, r); frag.appendChild(r.el); });
      world.appendChild(frag);
      rendered.forEach((r, i) => r.el.classList.toggle('miss', !!matchSet && !matchSet.has(L.cards[i].it.slug)));
    }
  }
  // Far out: each save paints as a tiny bitmap of its image (colour block until it loads)
  const bitmaps = new Map(), loading = new Set(), BM_CAP = 2500, BM_W = 96;
  let loadQ = [], inflight = 0, paintSoon = null;
  function wantBitmap(it) {
    if (!it.has_image || !it.image_path || bitmaps.has(it.slug) || loading.has(it.slug) || !window.createImageBitmap) return;
    loading.add(it.slug); loadQ.push(it); pump();
  }
  function keepBitmap(k, bm) {
    bitmaps.set(k, bm);
    if (bitmaps.size > BM_CAP) { const o = bitmaps.keys().next().value, b = bitmaps.get(o); bitmaps.delete(o); if (b && b.close) b.close(); }
    if (painting && !paintSoon) paintSoon = setTimeout(() => { paintSoon = null; if (painting) render(); }, 120);
  }
  function pump() {
    while (inflight < 10 && loadQ.length) {
      const it = loadQ.pop(); inflight++;
      fetch(it.image_path).then(r => r.ok ? r.blob() : Promise.reject(r.status))
        .then(b => createImageBitmap(b, { resizeWidth: BM_W, resizeQuality: 'low' }))
        .then(bm => keepBitmap(it.slug, bm))
        .catch(() => { bitmaps.set(it.slug, null); })
        .finally(() => { inflight--; loading.delete(it.slug); pump(); });
    }
  }
  function paint(want) {
    const dpr = devicePixelRatio || 1;
    ictx.setTransform(dpr, 0, 0, dpr, 0, 0); ictx.clearRect(0, 0, VW, VH);
    const css = getComputedStyle(root), card = css.getPropertyValue('--tg-card').trim() || '#222', empty = css.getPropertyValue('--tg-dot').trim() || 'rgba(128,128,128,.4)';
    ictx.fillStyle = empty;
    for (const i of queryEmpty(viewRect(0))) { const e = L.empties[i], [x, y] = toScreen(e.x + e.w / 2, e.y + e.h / 2); ictx.beginPath(); ictx.arc(x, y, 4, 0, 7); ictx.fill(); }
    loadQ.forEach(it => loading.delete(it.slug)); loadQ = [];   // only what is in view now
    for (const i of want) {
      const c = L.cards[i], [x, y] = toScreen(c.x, c.y), w = Math.max(1, c.w * cam.s), h = Math.max(1, c.h * cam.s - .5);
      if (x > VW || y > VH || x + w < 0 || y + h < 0) continue;
      ictx.globalAlpha = matchSet && !matchSet.has(c.it.slug) ? .12 : 1;
      const bm = bitmaps.get(c.it.slug);
      if (bm) {   // cover-crop the bitmap into the card
        const r = Math.max(w / bm.width, h / bm.height), sw = w / r, sh = h / r;
        ictx.drawImage(bm, (bm.width - sw) / 2, (bm.height - sh) / 2, sw, sh, x, y, w, h);
      } else {
        ictx.fillStyle = card; ictx.fillRect(x, y, w, h);
        if (bm === undefined) wantBitmap(c.it);
      }
    }
    ictx.globalAlpha = 1;
  }

  let rafId = null, movingT;
  function apply() {
    world.style.transform = `translate(${VW / 2 - cam.x * cam.s}px,${VH / 2 - cam.y * cam.s}px) scale(${cam.s})`;
    world.style.setProperty('--tg-inv', 1 / cam.s);   // the glyph on imageless cards keeps its grid size
    world.classList.add('moving'); clearTimeout(movingT); movingT = setTimeout(() => world.classList.remove('moving'), 180);
    if (!rafId) rafId = requestAnimationFrame(() => { rafId = null; render(); drawOverlay(); scheduleLabel(); });
  }
  function drawOverlay() {
    drawGroups();
    // Stello title + tagline, at screen size
    const oh = ov.querySelector('.tg-oh'), otg = ov.querySelector('.tg-otg');
    if (L.stello) {
      const [hx, hy] = toScreen(-L.HW / 2, -L.HH / 2), hs = cam.s;
      const onH = hx < VW && hx + L.HW * hs > 0 && hy < VH && hy + L.HH * hs > 0;
      oh.style.display = onH ? '' : 'none';
      if (onH) {
        // Stello card text in world units (the card is 200 wide): title 11, count 3, padding 4
        oh.style.fontSize = (11 * hs) + 'px';
        const sup = oh.firstElementChild; sup.textContent = L.count; sup.style.fontSize = (3 * hs) + 'px'; sup.style.top = (-1 * hs) + 'px'; sup.style.paddingLeft = (0.75 * hs) + 'px';
        oh.style.transform = `translate(${hx + 4 * hs}px,${hy + (L.HH - 4) * hs}px) translateY(-100%)`;
      }
      const tgOn = onH && 3 * hs >= 9;
      otg.style.display = tgOn ? '' : 'none';
      if (tgOn) { otg.style.fontSize = (3 * hs) + 'px'; otg.style.transform = `translate(${hx + (L.HW - 4) * hs}px,${hy + (L.HH - 4) * hs}px) translate(-100%,-100%)`; }
    } else { oh.style.display = 'none'; otg.style.display = 'none'; }
    // domain pills on cards wide enough to hold one
    const zi = zoomed && zoomed.i >= 0 ? zoomed.i : null, FB = zi != null && frameBox();
    rendered.forEach((r, i) => {
      const c = L.cards[i], isZ = i === zi;
      let [x0, y0] = toScreen(c.x, c.y), w = c.w * cam.s, h = (isZ ? trueH(c) : c.h) * cam.s;
      const vis = !painting && (zi == null || isZ) && w >= 120 && x0 < VW && x0 + w > 0 && y0 < VH && y0 + h > 0 && r.pill.firstChild;
      if (!vis) { if (r.pill.style.display !== 'none') r.pill.style.display = 'none'; return; }
      if (isZ) {   // a filled save: its pill and badges sit in the visible part, inside the frame
        const x1 = Math.min(x0 + w, FB.r), y1 = Math.min(y0 + h, FB.b); x0 = Math.max(x0, FB.l); y0 = Math.max(y0, FB.t); w = x1 - x0; h = y1 - y0;
      }
      r.pill.style.display = '';
      r.pill.classList.toggle('filled', isZ);
      r.pill.style.transform = `translate(${x0}px,${y0}px)`; r.pill.style.width = w + 'px'; r.pill.style.height = h + 'px';
      r.pill.classList.toggle('hov', i === hovered);
    });
    const ot = ov.querySelector('.tg-ot');
    if (hovered != null && rendered.has(hovered) && !drag && !painting && !zoomed) {
      const c = L.cards[hovered], [x0, y0] = toScreen(c.x, c.y), w = c.w * cam.s, h = c.h * cam.s;
      const kl = A().kindLine ? A().kindLine(c.it) : '';
      ot.innerHTML = esc(c.it.title || '') + (kl ? `<span class="card-kind-line">${esc(kl)}</span>` : ''); ot.style.width = Math.max(0, w - 24) + 'px'; ot.style.maxHeight = Math.max(0, h - 52) + 'px';
      ot.style.transform = `translate(${x0 + 12}px,${y0 + 12}px)`; ot.classList.toggle('on', w >= 140 && h - 52 >= 36);   // too small: only the URL pill
    } else ot.classList.remove('on');
    drawNow();
    drawCon();
  }
  const STRIP = 64;   // the full view's thumbnail strip, between the picture and the bar
  function frameBox() { return { l: INSET, t: TOP, r: VW - INSET, b: VH - botGap() - (zoomed && zoomed.i >= 0 && stripOn ? STRIP : 0) }; }
  function drawGroups() {
    const weeks = VW / ((7 * COL + 7 * GAP) * cam.s);
    const mode = weeks <= 1.15 ? 'day' : weeks <= 4.6 ? 'wk' : 'mo';
    if (mode !== groupMode) { groupMode = mode; root.dataset.labels = mode; }
    const F = frameBox();
    for (let i = 0; i < L.groups.length; i++) {
      const g = L.groups[i], el = groupEls[i];
      const on = !zoomed && (g.k === mode || (mode === 'day' && g.k === 'wk'));
      let vis = false, x, y0, y1, w;
      if (on) {
        [x, y0] = toScreen(g.x, g.top); y1 = toScreen(g.x, g.bot)[1]; w = g.w * cam.s;
        // the day's label line sits 8 above its first save
        if (g.k === 'day') { y0 -= 8; y1 = y0; } else { const px = Math.max(1, Math.min(8, WEEK_GAP * cam.s / 2 - 1)); y0 -= mode === 'day' ? 26 : 10; y1 += 10; x -= px; w += 2 * px; }   // clear of its saves (8, less only when the gap to the next group is smaller), never over its neighbour
        vis = x < VW && x + w > 0 && y0 - 20 < VH && y1 > 0;
      }
      if (!vis) { if (el.style.display !== 'none') el.style.display = 'none'; continue; }
      el.style.display = ''; el.style.width = w + 'px'; el.style.height = (y1 - y0) + 'px'; el.style.transform = `translate(${x}px,${y0}px)`;
      // a week or month shows its label and rounded box only while at least half of it is inside the frame (each way)
      if (g.k !== 'day') {
        const fx = (Math.min(x + w, F.r) - Math.max(x, F.l)) / w, fy = (Math.min(y1, F.b) - Math.max(y0, F.t)) / Math.max(1, y1 - y0);
        if (fx < .5 || fy < .5) { el.style.display = 'none'; continue; }
        el.classList.add('boxed');
      }
      const lv = w >= 44 ? '' : 'hidden', st = el.children[0], sb = el.children[1];
      if (!sb) { st.style.visibility = lv; continue; }
      const topIn = y0 - 18 >= F.t && y0 <= F.b, botIn = y1 >= F.t && y1 + 18 <= F.b;
      st.style.visibility = lv || (topIn ? '' : 'hidden'); sb.style.visibility = lv || (!topIn && botIn ? '' : 'hidden');
    }
    drawEdges(mode);
  }
  function drawEdges(mode) {
    const F = frameBox(), kind = mode === 'mo' ? 'mo' : 'wk', on = !zoomed && VIEW === 'cal';   // Constellation: only Recent
    const list = on ? L.groups.filter(g => g.k === kind) : [];
    const short = g => kind === 'mo' ? g.t : g.t.split(' • ')[0];
    const probe = { l: [F.l - 8, (F.t + F.b) / 2], r: [F.r + 8, (F.t + F.b) / 2], t: [(F.l + F.r) / 2, F.t - 8], b: [(F.l + F.r) / 2, F.b + 8] };
    edgeEls.forEach(el => {
      const k = el.dataset.k; let best = null, bs = Infinity;
      const [px, py] = probe[k], wx = cam.x + (px - VW / 2) / cam.s, wy = cam.y + (py - VH / 2) / cam.s;
      for (const g of list) {
        const [x0, y0] = toScreen(g.x, g.top), x1 = x0 + g.w * cam.s, y1 = toScreen(g.x, g.bot)[1];
        if ((k === 'l' && x0 >= F.l) || (k === 'r' && x1 <= F.r) || (k === 't' && y0 >= F.t) || (k === 'b' && y1 <= F.b)) continue;
        const dx = Math.max(0, g.x - wx, wx - (g.x + g.w)), dy = Math.max(0, g.top - wy, wy - g.bot);
        const sc = k === 'l' || k === 'r' ? dx + dy * 3 : dy + dx * 3;
        if (sc < bs) { bs = sc; best = { g, x0, x1, y0, y1 }; }
      }
      el.classList.toggle('on', !!best); el._g = best && best.g;
      if (!best) return;
      const txt = short(best.g);
      if (el._t !== txt) { el._t = txt; el.lastElementChild.textContent = k === 'l' ? '← ' + txt : k === 'r' ? txt + ' →' : k === 't' ? '↑ ' + txt : '↓ ' + txt; }
      const cy = Math.max(F.t + 40, Math.min(F.b - 40, (Math.max(best.y0, F.t) + Math.min(best.y1, F.b)) / 2));
      const cx = Math.max(F.l + 80, Math.min(F.r - 80, (Math.max(best.x0, F.l) + Math.min(best.x1, F.r)) / 2));
      el.style.transform = k === 'l' ? `translate(${F.l}px,${cy}px)` : k === 'r' ? `translate(${F.r}px,${cy}px)` : k === 't' ? `translate(${cx}px,${F.t}px)` : `translate(${cx}px,${F.b}px)`;
    });
  }
  function drawNow() {
    const [hy] = homeWeek(), F = frameBox();
    let visible = false, sx = 0, sy = 0;
    if ((YEAR === hy || VIEW === 'con') && L.stello) {
      [sx, sy] = toScreen(0, 0); const hw = L.HW * cam.s / 2, hh = L.HH * cam.s / 2;
      visible = sx + hw > 0 && sx - hw < VW && sy + hh > 0 && sy - hh < VH;
    } else { sx = VW / 2; sy = -1e6; }   // another year: Recent sits on the top edge
    nowEl.classList.toggle('on', !(visible || zoomed));
    if (visible || zoomed) return;
    const cx = (F.l + F.r) / 2, cy = (F.t + F.b) / 2, dx = sx - cx, dy = sy - cy;
    const kx = ((F.r - F.l) / 2) / Math.abs(dx || 1e-6), ky = ((F.b - F.t) / 2) / Math.abs(dy || 1e-6), k = Math.min(kx, ky);
    const side = kx < ky ? (dx < 0 ? 'l' : 'r') : (dy < 0 ? 't' : 'b');
    ['l', 'r', 't', 'b'].forEach(c => nowEl.classList.toggle(c, c === side));
    let x = cx + dx * k, y = cy + dy * k;
    if (side === 't' || side === 'b') x = Math.max(F.l + 24, Math.min(F.r - 24, x)); else y = Math.max(F.t + 24, Math.min(F.b - 24, y));
    if (side === 't') x = Math.max(x, topEl.getBoundingClientRect().right - VX + 24);
    nowEl.style.transform = `translate(${x}px,${y}px)`;
  }

  // ---------- frame + pill ----------
  const R = 12; let LX = 46;
  let gapW = 0, gapTarget = 0, gapAnim = null;
  function framePath() {
    const F = frameBox(), l = F.l + .5, t = F.t + .5, r = F.r - .5, b = F.b - .5, g0 = LX - 6, g1 = LX - 6 + gapW;
    return `M${g1},${t} H${r - R} A${R},${R} 0 0 1 ${r},${t + R} V${b - R} A${R},${R} 0 0 1 ${r - R},${b} H${l + R} A${R},${R} 0 0 1 ${l},${b - R} V${t + R} A${R},${R} 0 0 1 ${l + R},${t} H${g0}`;
  }
  function placeFrame() {
    const dpr = devicePixelRatio || 1;
    ink.width = VW * dpr; ink.height = VH * dpr; ink.style.width = VW + 'px'; ink.style.height = VH + 'px';
    frameSvg.setAttribute('viewBox', `0 0 ${VW} ${VH}`); frameSvg.setAttribute('width', VW); frameSvg.setAttribute('height', VH);
    LX = INSET + R + 10;
    topEl.style.left = LX + 'px'; topEl.style.top = (TOP + .5 - 16) + 'px';   // pill centred on the top line
    menu.style.left = LX + 'px'; menu.style.top = (TOP + 22) + 'px';
    fp.setAttribute('d', framePath());
  }
  function gapNow() { setGap(topEl.offsetWidth + 12); }
  function setGap(w) {
    gapTarget = w; if (gapAnim) return;
    const step = () => { gapW += (gapTarget - gapW) * (RM ? 1 : .22); if (Math.abs(gapTarget - gapW) < .5) gapW = gapTarget; fp.setAttribute('d', framePath()); gapAnim = gapW === gapTarget ? null : requestAnimationFrame(step); };
    gapAnim = requestAnimationFrame(step);
  }
  let liveT, isLive = false, weekT;
  function live() {
    root.classList.add('live'); isLive = true;
    clearTimeout(liveT); liveT = setTimeout(() => root.classList.remove('live'), 2000);
    clearTimeout(weekT); weekT = setTimeout(() => { isLive = false; scheduleLabel(); }, 260);
  }

  // fuzzy words from what fills the middle 60% of the screen
  function phrase(coarse) {
    const vx0 = VW * .2, vx1 = VW * .8, vy0 = VH * .2, vy1 = VH * .8, now = today(), thisYear = now.getFullYear();
    const area = (x, y, w, h) => { const [a, b] = toScreen(x, y), [c, d] = toScreen(x + w, y + h); return Math.max(0, Math.min(c, vx1) - Math.max(a, vx0)) * Math.max(0, Math.min(d, vy1) - Math.max(b, vy0)); };
    const total = (vx1 - vx0) * (vy1 - vy0), h = hdrRect(), hdrA = L.stello ? area(h.x, h.y, h.w, h.h) : 0;
    const r = { x0: cam.x - VW * .3 / cam.s, x1: cam.x + VW * .3 / cam.s, y0: cam.y - VH * .3 / cam.s, y1: cam.y + VH * .3 / cam.s };
    const ws = []; let sum = 0;
    for (const i of query(r)) { const c = L.cards[i], a = area(c.x, c.y, c.w, c.h); if (a > 0) { ws.push([(now - c.d) / DAY, a, c.d]); sum += a; } }
    if (hdrA > total * .3 || (!sum && hdrA)) return { main: 'recent', week: '' };
    if (!sum) return null;
    ws.sort((a, b) => a[0] - b[0]);
    const pct = p => { let acc = 0; for (const w of ws) { acc += w[1]; if (acc >= sum * p) return w; } return ws[ws.length - 1]; };
    const lo = pct(.2), hi = pct(.8), md = pct(.5), newest = lo[2], oldest = hi[2], med = md[2], span = hi[0] - lo[0];
    const yr = d => d.getFullYear() !== thisYear, fmtM = (d, y) => MONTHS[d.getMonth()] + (y ? ' ' + d.getFullYear() : '');
    let main, week = '';
    if (!coarse && lo[0] < 3 && hi[0] <= 14) {
      const n = [3, 5, 7, 10, 14].find(v => v >= hi[0]);
      main = hi[0] < 1.5 ? 'today' : n === 7 && hi[0] <= now.getDay() + 1 ? 'this week' : 'last ' + n + ' days';
    } else if (!coarse && span <= 12) {
      main = oldest.getMonth() === newest.getMonth() ? part(med) + ' ' + fmtM(med, yr(med)) : 'late ' + MON3[oldest.getMonth()] + ' – early ' + MON3[newest.getMonth()] + (yr(newest) ? ' ' + newest.getFullYear() : '');
      week = 'W' + isoWeekYear(med)[1];
    } else if (span <= 40 && oldest.getMonth() === newest.getMonth() && oldest.getFullYear() === newest.getFullYear()) main = fmtM(med, yr(med));
    else if (span <= 130) {
      const sameY = oldest.getFullYear() === newest.getFullYear();
      main = sameY ? MONTHS[oldest.getMonth()] + ' – ' + fmtM(newest, yr(newest)) : fmtM(oldest, true) + ' – ' + fmtM(newest, true);
    } else {
      const ya = oldest.getFullYear(), yb = newest.getFullYear();
      main = ya === yb ? (ya === thisYear ? 'earlier this year' : String(ya)) : (yb - ya === 1 ? 'late ' + ya + ' – early ' + yb : ya + ' – ' + yb);
    }
    return { main, week };
  }
  let shown = '', pending = null, pendT = 0, labelRAF = null;
  function scheduleLabel() { if (labelRAF || zoomed) return; labelRAF = requestAnimationFrame(() => { labelRAF = null; updateLabel(); }); }
  function updateLabel(force) {
    if (zoomed || !L) return;
    if (VIEW === 'con') {   // Constellation: the pill names the canvas
      const n = CON.pos.size, sub = `${n} save${n === 1 ? '' : 's'}` + (CON.edited && !CON.id ? ' · not saved' : '');
      const key = 'con|' + CON.name + sub; if (key !== shown) swapLabel(CON.name, sub, key); return;
    }
    const fast = glideId && Math.hypot(vel.x, vel.y) > 1400;
    let n = 0; const vr = viewRect(0);
    for (const i of query(vr)) { if (matchSet && !matchSet.has(L.cards[i].it.slug)) continue; n++; }
    const f = phrase(fast), nar = !!matchSet;
    const p = n ? { main: nar ? `${n} match${n === 1 ? '' : 'es'}` : `${n} save${n === 1 ? '' : 's'}`, week: f ? f.main : '' } : { main: nar ? 'No matches here' : 'Nothing saved here', week: '' };
    const [hy] = homeWeek(); if (YEAR !== hy && p.week && !/\d{4}/.test(p.week)) p.week += ' ' + YEAR;
    const key = p.main + p.week;
    if (key === shown) { pending = null; return; }
    if (!force && shown) {
      if (pending !== key) { pending = key; pendT = performance.now(); setTimeout(scheduleLabel, 260); return; }
      if (performance.now() - pendT < 250) { setTimeout(scheduleLabel, 60); return; }
    }
    pending = null; swapLabel(p.main, p.week, key);
  }
  function swapLabel(main, week, key) {
    shown = key || main;
    const h = esc(main) + (week ? ' <span class="w">· ' + esc(week) + '</span>' : '');
    if (RM || !ph.innerHTML) { ph.innerHTML = h; gapNow(); return; }
    ph.classList.add('out');
    setTimeout(() => { ph.innerHTML = h; ph.classList.remove('out'); ph.classList.add('in'); void ph.offsetWidth; ph.classList.remove('in'); gapNow(); }, 140);
  }

  // ---------- camera ----------
  const zoomS = () => VW / COL;
  const outS = r => (VW < 600 ? .3 * VW / r.w : .3 * VH / r.h);
  const minS = () => { const b = L.bounds; return Math.max(5 / COL, Math.min((VW < 600 ? 56 : 80) / COL, VW * .94 / (b.maxX - b.minX))); };
  const maxS = () => zoomS() * 1.05;
  let anim = null;
  function flyTo(x, y, s, ms = 520, done) {
    stopGlide(); cancelAnimationFrame(anim);
    if (RM) ms = 1;
    const a = { ...cam }, t0 = performance.now(), ease = t => t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    const step = now => {
      const t = Math.min(1, (now - t0) / ms), k = ease(t);
      cam.s = Math.exp(Math.log(a.s) + (Math.log(s) - Math.log(a.s)) * k);
      cam.x = (a.x * a.s + (x * s - a.x * a.s) * k) / cam.s; cam.y = (a.y * a.s + (y * s - a.y * a.s) * k) / cam.s; apply();
      if (t < 1) anim = requestAnimationFrame(step); else { anim = null; cam.x = x; cam.y = y; cam.s = s; apply(); done && done(); settle(); }
    };
    anim = requestAnimationFrame(step);
  }
  let clipBox = null;   // the visible part of the full view (a short image sits mid-frame)
  function clipTo(B) { clipBox = B; stage.style.clipPath = B ? `inset(${B.t}px ${VW - B.r}px ${VH - B.b}px ${B.l}px round ${R}px)` : ''; }
  // The Stello card fills the inside of the frame
  function fillStello(instant) {
    if (!L.stello) return;
    const F = frameBox(), cw = F.r - F.l, r = hdrRect(), s = cw / r.w;
    zoomed = { i: -1 };
    root.classList.add('filled'); clipTo(F);
    const x = r.x + (VW / 2 - F.l) / s, y = r.y + (VH / 2 - F.t) / s;
    if (instant) { stopGlide(); cam.x = x; cam.y = y; cam.s = s; apply(); } else flyTo(x, y, s, 640);
  }
  function unfill() { if (!zoomed) return; if (zoomed.i >= 0) { leaveItem(); return; } zoomed = null; root.classList.remove('filled'); clipTo(null); shown = ''; requestAnimationFrame(gapNow); }
  function zoomOutStello() { const r = hdrRect(); unfill(); flyTo(r.x + r.w / 2, r.y + r.h / 2, outS(r), 640); }

  // ---------- full view: a save fills the inside of the frame ----------
  // Its width fills the frame (an open details panel narrows the frame); a long image
  // scrolls, a short one sits in the middle of the frame.
  const shownImg = new Map();   // slug → the picture the full view shows { path, width, height }
  const trueH = c => { const p = shownImg.get(c.it.slug); const w = p && p.width || c.it.image_width, h = p && p.height || c.it.image_height; return c.it.has_image && w && h ? Math.round(c.w * h / w) : c.h; };
  function fillTarget(i) {
    const c = L.cards[i], B = frameBox(), cw = B.r - B.l, h = trueH(c), s = cw / c.w;
    const pad = Math.max(0, Math.round((B.b - B.t - h * s) / 2));
    const vb = { ...B, t: B.t + pad, b: Math.min(B.b, Math.round(B.t + pad + h * s)) };
    return { x: c.x + (VW / 2 - B.l) / s, y: c.y + (VH / 2 - vb.t) / s, s, yMax: c.y + h - (vb.b - VH / 2) / s, B: vb };
  }
  function setZoomEl(i, on) {
    const r = rendered.get(i); if (!r) return; const c = L.cards[i];
    r.el.classList.toggle('zoomed', on); r.el.style.height = (on ? trueH(c) : c.h) + 'px';
    const img = r.el.querySelector('img'), p = shownImg.get(c.it.slug);
    if (img) img.src = on && p ? p.path : c.it.image_path;
  }
  function fillItem(i, instant) {
    const c = L && L.cards[i]; if (!c) return;
    const wasFullFlag = zoomed && zoomed.i >= 0;
    if (zoomed && zoomed.i >= 0 && zoomed.i !== i) setZoomEl(zoomed.i, false);
    closeMenu(); hovered = null;
    if (!zoomed || zoomed.i !== i) shownImg.delete(c.it.slug);
    stripOn = pictures(c.it).length > 0;
    zoomed = { i, slug: c.it.slug };   // so the frame leaves room for the strip
    const t = fillTarget(i), wasFull = !!wasFullFlag;
    zoomed = { i, slug: c.it.slug, cx: t.x, yTop: t.y, yMax: Math.max(t.y, t.yMax) };
    renderStrip();
    root.classList.add('filled', 'fc'); html.classList.add('tg-fc'); clipTo(t.B);
    setZoomEl(i, true); itemTop(); writeURL(c.it.slug, !wasFull);
    if (App.openSlug && App.openSlug() && App.openSlug() !== c.it.slug) App.openItem(c.it.slug);   // the details panel follows
    syncActs();
    if (instant) { stopGlide(); cam.x = t.x; cam.y = t.y; cam.s = t.s; apply(); } else flyTo(t.x, t.y, t.s, 640);
  }
  function refit(ms = 0) {   // the frame changed size (window, details panel): keep the same part of the image at the top
    if (!zoomed || zoomed.i < 0) return;
    const t = fillTarget(zoomed.i), B = clipBox || frameBox(), topWorld = cam.y - (VH / 2 - B.t) / cam.s;
    zoomed.cx = t.x; zoomed.yTop = t.y; zoomed.yMax = Math.max(t.y, t.yMax); clipTo(t.B); renderStrip();
    const y = Math.min(zoomed.yMax, Math.max(t.y, topWorld + (VH / 2 - t.B.t) / t.s));
    if (ms) flyTo(t.x, y, t.s, ms); else { cam.x = t.x; cam.y = y; cam.s = t.s; apply(); }
  }
  function leaveItem() {   // back to the calendar, the camera where it is
    if (!zoomed || zoomed.i < 0) return;
    setZoomEl(zoomed.i, false);
    zoomed = null; root.classList.remove('filled', 'fc'); html.classList.remove('tg-fc'); clipTo(null); shown = '';
    renderStrip();
    if (App.openSlug && App.openSlug()) App.closeItem();
    writeURL(null);
    requestAnimationFrame(gapNow);
  }
  function zoomOutItem() {
    if (!zoomed || zoomed.i < 0) return;
    const c = L.cards[zoomed.i]; leaveItem();
    flyTo(c.x + c.w / 2, c.y + c.h / 2, outS(c), 640, () => glow(c));
  }
  // ?item=<slug> while a save is open, so a link or Back returns to it (old ?panel= links too)
  let pendingURL = false;   // the linked save hasn't streamed in yet
  function writeURL(slug, push) {
    const p = new URLSearchParams(location.search), cur = p.get('item');
    if ((cur || null) === (slug || null)) return;
    if (slug) p.set('item', slug); else p.delete('item');
    const q = p.toString(), url = location.pathname + (q ? '?' + q : '') + location.hash;
    history[push ? 'pushState' : 'replaceState'](Object.assign({}, history.state, { item: slug || null }), '', url);
  }
  function openFromURL(instant) {
    const p = new URLSearchParams(location.search), slug = p.get('item') || p.get('panel');
    if (!slug) { if (zoomed && zoomed.i >= 0) leaveItem(); return false; }
    const it = App.item(slug); if (!it || !it.added_at) { pendingURL = true; return false; }
    pendingURL = false;
    const y = isoWeekYear(new Date(it.added_at))[0]; if (y !== YEAR) setYear(y);
    const i = L.bySlug.get(slug); if (i == null) return false;
    if (!zoomed || zoomed.i !== i) fillItem(i, instant);
    return true;
  }
  const shortTitle = t => { t = String(t || '').split(/\s[|•·–—]\s/)[0].trim(); return t.length > 44 ? t.slice(0, 42).replace(/\s+\S*$/, '') + '…' : t; };
  const fmtD = d => d.getDate() + ' ' + MONTHS[d.getMonth()] + (d.getFullYear() !== today().getFullYear() ? ' ' + d.getFullYear() : '');
  function itemTop() {
    const c = L.cards[zoomed.i];
    swapLabel(shortTitle(c.it.title || c.it.domain || 'Save'), fmtD(c.d), 'z' + zoomed.i);
  }
  function syncActs() {
    if (!zoomed || zoomed.i < 0) return;
    const it = L.cards[zoomed.i].it, a = document.getElementById('tg-aopen');
    if (!a) return;
    a.href = it.source_url || '#'; a.style.display = it.source_url ? '' : 'none';
    const onC = VIEW === 'con' ? CON.pos.has(it.slug) : !!(window.StelloCanvas && window.StelloCanvas.has && window.StelloCanvas.has(it.slug));
    const ac = document.getElementById('tg-acan'); ac.querySelector('span').textContent = onC ? 'On canvas' : 'Add to canvas'; ac.setAttribute('aria-pressed', onC);
    document.getElementById('tg-adet').setAttribute('aria-pressed', !!(App.openSlug && App.openSlug() === it.slug));
    document.getElementById('tg-ashare').style.display = it.source_url ? '' : 'none';
  }
  // newest first, only saves that pass search + filters
  const itemOrder = () => L.cards.map((c, i) => i).filter(i => !matchSet || matchSet.has(L.cards[i].it.slug)).sort((a, b) => L.cards[b].d - L.cards[a].d);
  function stepItem(d) {   // +1 newer, -1 older
    if (!zoomed || zoomed.i < 0) return;
    const ord = itemOrder(), k = ord.indexOf(zoomed.i), j = ord[k - d];
    if (j == null) { App.toast && App.toast(d > 0 ? 'This is the newest save' : 'This is the oldest save this year'); return; }
    fillItem(j);
  }
  function openItemMenu() {   // same-day saves (Constellation: the saves nearest it on the canvas)
    const c = L.cards[zoomed.i], k = dayKey(c.d), tm = d => String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
    const con = VIEW === 'con';
    const list = con ? [zoomed.i, ...L.cards.map((o, j) => j).filter(j => j !== zoomed.i && !L.cards[j].ghost).sort((a, b) => Math.hypot(L.cards[a].x - c.x, L.cards[a].y - c.y) - Math.hypot(L.cards[b].x - c.x, L.cards[b].y - c.y)).slice(0, 10)]
      : itemOrder().filter(j => dayKey(L.cards[j].d) === k);
    menu.innerHTML = `<div class="yr">${con ? 'Near it on this canvas' : 'Saved the same day'}</div>` + list.map(j => `<button type="button" role="menuitem" data-z="${j}"${j === zoomed.i ? ' aria-current="true"' : ''}>${esc(shortTitle(L.cards[j].it.title || L.cards[j].it.domain || 'Save'))}<span>${j === zoomed.i ? 'open' : con ? esc(L.cards[j].it.domain || '') : tm(L.cards[j].d)}</span></button>`).join('');
    menu.classList.add('open'); label.setAttribute('aria-expanded', 'true');
    const b = menu.querySelector('[aria-current]') || menu.querySelector('button'); if (b) b.focus({ preventScroll: true });
  }
  function bindActs() {
    root.querySelector('#tg-back').addEventListener('click', zoomOutItem);
    root.querySelector('#tg-prev').addEventListener('click', () => stepItem(-1));
    root.querySelector('#tg-next').addEventListener('click', () => stepItem(1));
    const cur = () => zoomed && zoomed.i >= 0 ? L.cards[zoomed.i].it : null;
    const on = (id, f) => { const el = document.getElementById(id); if (el) el.addEventListener('click', f); };
    on('tg-adet', () => { const it = cur(); if (!it) return; if (App.openSlug() === it.slug) App.closeItem(); else App.openItem(it.slug); setTimeout(syncActs, 0); });
    on('tg-acan', () => { const it = cur(); if (!it) return; if (VIEW === 'con') { toggleOnCon(it); setTimeout(syncActs, 0); return; } if (!window.StelloCanvas) return; if (!window.StelloCanvas.has(it.slug)) { window.StelloCanvas.addAuto(it.slug); App.toast && App.toast('Added to the canvas'); } setTimeout(syncActs, 0); });
    on('tg-ashare', async () => {
      const it = cur(); if (!it || !it.source_url) return;
      try { if (navigator.share) { await navigator.share({ title: it.title || '', url: it.source_url }); return; } } catch (e) { if (e && e.name === 'AbortError') return; }
      try { await navigator.clipboard.writeText(it.source_url); App.toast && App.toast('Link copied'); } catch { App.toast && App.toast(it.source_url); }
    });
    on('tg-amore', e => { const it = cur(); if (!it) return; const r = e.currentTarget.getBoundingClientRect(); App.openCardMenu(it.slug, r.left + r.width / 2, r.top, true); });
  }
  function zoomAt(sx, sy, ns) {
    unfill();
    ns = Math.max(minS(), Math.min(maxS(), ns));
    const wx = cam.x + (sx - VW / 2) / cam.s, wy = cam.y + (sy - VH / 2) / cam.s;
    cam.s = ns; cam.x = wx - (sx - VW / 2) / ns; cam.y = wy - (sy - VH / 2) / ns; clampCam(); apply();
  }
  function clampCam() { if (zoomed && zoomed.i >= 0) { cam.x = zoomed.cx; cam.y = Math.max(zoomed.yTop, Math.min(zoomed.yMax, cam.y)); return; } const b = L.bounds; cam.x = Math.max(b.minX, Math.min(b.maxX, cam.x)); cam.y = Math.max(b.minY, Math.min(b.maxY, cam.y)); }
  let snapT;
  function snapFill(delay = 0) {   // the Stello card snaps to fill when it covers 85% of the width
    clearTimeout(snapT);
    snapT = setTimeout(() => {
      if (zoomed || anim || glideId || ptrs.size) return;
      if (L.stello && L.HW * cam.s / VW >= .85 && Math.hypot(cam.x, cam.y) < L.HW) { fillStello(); return; }
      if (COL * cam.s / VW < .85) return;   // a save covering 85% of the width snaps to its full view
      let bi = null, bd = Infinity; for (const i of query(viewRect(0))) { const c = L.cards[i], d = Math.hypot(c.x + c.w / 2 - cam.x, c.y + c.h / 2 - cam.y); if (d < bd) { bd = d; bi = i; } }
      if (bi != null) fillItem(bi);
    }, delay);
  }
  function settle() { scheduleLabel(); clearTimeout(settle.t); settle.t = setTimeout(() => { noteResume(); listInView(); }, 600); }
  // Screen readers and keyboard Tab: a hidden list of the saves in view, in date order.
  // Rebuilt only once the camera rests, so panning does no extra work.
  let listSig = '';
  function listInView() {
    const ul = root && root.querySelector('#tg-list ul'); if (!ul || !L) return;
    const ids = [...query(viewRect(0))].sort((a, b) => (L.cards[a].it.added_at || '').localeCompare(L.cards[b].it.added_at || '')).slice(0, 60);
    const sig = ids.join(','); if (sig === listSig) return; listSig = sig;
    ul.innerHTML = ids.map(i => { const it = L.cards[i].it; return `<li><button type="button" data-i="${i}">${App.esc(shortTitle(it.title || it.domain || 'Untitled'))}, ${App.esc(fmtD(new Date(it.added_at)))}</button></li>`; }).join('');
  }

  // ---------- input ----------
  const ptrs = new Map(); let drag = null, vel = { x: 0, y: 0 }, glideId = null, samples = [], pressT = null;
  function stopGlide() { cancelAnimationFrame(glideId); glideId = null; }
  const local = e => [e.clientX - VX, e.clientY - VY];
  function glide() {
    if (RM) { settle(); return; }
    let last = performance.now();
    const step = now => {
      const dt = Math.min(48, now - last) / 1000; last = now;
      const f = Math.exp(-4.2 * dt); vel.x *= f; vel.y *= f;
      cam.x -= vel.x * dt / cam.s; cam.y -= vel.y * dt / cam.s; clampCam(); apply(); live();
      if (Math.hypot(vel.x, vel.y) > 12) glideId = requestAnimationFrame(step); else { glideId = null; settle(); }
    };
    glideId = requestAnimationFrame(step);
  }
  let lastTap = { t: 0, x: 0, y: 0, el: null };
  function tap(e, target) {
    const el = target.closest('.tg-card, .tg-hdr'), now = performance.now();
    const dbl = el && lastTap.el === el && now - lastTap.t < 340 && Math.hypot(e.clientX - lastTap.x, e.clientY - lastTap.y) < 24;
    lastTap = dbl ? { t: 0, el: null } : { t: now, x: e.clientX, y: e.clientY, el };
    if (!dbl) return;
    if (el.dataset.hdr) { if (zoomed) zoomOutStello(); else fillStello(); return; }
    const i = +el.dataset.i;
    if (zoomed && zoomed.i === i) zoomOutItem(); else if (L.cards[i]) fillItem(i);
  }
  function bindInput() {
    stage.addEventListener('pointerdown', e => {
      if (e.button === 2) return;
      closeMenu();
      stage.setPointerCapture(e.pointerId); ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY });
      stopGlide(); if (anim) { cancelAnimationFrame(anim); anim = null; }
      clearTimeout(pressT);
      if (ptrs.size === 1) {
        drag = { sx: e.clientX, sy: e.clientY, lx: e.clientX, ly: e.clientY, moved: false, t: e.target }; samples = [];
        // Constellation: a save moves with the pointer (a tap still opens it)
        const cc = VIEW === 'con' && !zoomed && e.target.closest('.tg-card');
        if (cc) { const i = +cc.dataset.i, c = L.cards[i]; drag.card = { i, x0: c.x, y0: c.y }; }
        if (e.pointerType !== 'mouse') {   // press and hold: the card menu
          const t = e.target, x = e.clientX, y = e.clientY;
          pressT = setTimeout(() => { if (drag && !drag.moved) { const c = t.closest('.tg-card'); if (c) { drag = null; ptrs.clear(); App.openCardMenu(L.cards[+c.dataset.i].it.slug, x, y); } } }, 520);
        }
      } else if (ptrs.size === 2) { const [p, q] = [...ptrs.values()]; drag = { pinch: Math.hypot(p.x - q.x, p.y - q.y), s: cam.s, moved: true, mx: (p.x + q.x) / 2 - VX, my: (p.y + q.y) / 2 - VY }; }
    });
    stage.addEventListener('pointermove', e => {
      if (!ptrs.has(e.pointerId) || !drag) return;
      ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (drag.pinch) {
        const [p, q] = [...ptrs.values()]; if (!q) return;
        const mx = (p.x + q.x) / 2 - VX, my = (p.y + q.y) / 2 - VY;
        unfill(); cam.x -= (mx - drag.mx) / cam.s; cam.y -= (my - drag.my) / cam.s; drag.mx = mx; drag.my = my;
        zoomAt(mx, my, drag.s * Math.hypot(p.x - q.x, p.y - q.y) / drag.pinch); live(); return;
      }
      if (!drag.moved && Math.hypot(e.clientX - drag.sx, e.clientY - drag.sy) < 5) return;
      if (!drag.moved) { clearTimeout(pressT); if (!(zoomed && zoomed.i >= 0 && Math.abs(e.clientY - drag.sy) > Math.abs(e.clientX - drag.sx) && zoomed.yMax > zoomed.yTop)) unfill(); }
      drag.moved = true; stage.classList.add('dragging');
      if (drag.card) { cardDragMove(drag, e); return; }
      cam.x -= (e.clientX - drag.lx) / cam.s; cam.y -= (e.clientY - drag.ly) / cam.s; clampCam();
      drag.lx = e.clientX; drag.ly = e.clientY;
      samples.push({ x: e.clientX, y: e.clientY, t: performance.now() }); if (samples.length > 6) samples.shift();
      apply(); live();
    });
    const endPtr = e => {
      clearTimeout(pressT);
      if (!ptrs.has(e.pointerId)) return;
      ptrs.delete(e.pointerId); stage.classList.remove('dragging');
      if (!drag) return;
      if (drag.pinch) { drag = null; if (ptrs.size === 0) { settle(); snapFill(60); } return; }
      if (!drag.moved) { const t = drag.t; drag = null; tap(e, t); return; }
      if (drag.card) { const d = drag; drag = null; cardDrop(d); return; }
      const now = performance.now(), s = samples.filter(p => now - p.t < 90);
      drag = null;
      if (s.length > 1) {
        const a = s[0], b = s[s.length - 1], dt = Math.max(16, b.t - a.t);
        vel = { x: (b.x - a.x) / dt * 1000, y: (b.y - a.y) / dt * 1000 };
        const sp = Math.hypot(vel.x, vel.y), cap = 3200; if (sp > cap) { vel.x *= cap / sp; vel.y *= cap / sp; }
        glide();
      } else settle();
    };
    stage.addEventListener('pointerup', endPtr); stage.addEventListener('pointercancel', endPtr);
    let wheelT;
    stage.addEventListener('wheel', e => {
      e.preventDefault(); e.stopPropagation(); stopGlide(); closeMenu();   // the old grid's pinch zoom on .main-content stays out of it
      const [lx, ly] = local(e);
      if ((e.ctrlKey || e.metaKey) && gest) return;   // Safari sends the pinch as gesture events too
      if (e.ctrlKey || e.metaKey) {
        // lines (Firefox) and pages as pixels; a mouse wheel notch zooms one even step
        const dy = e.deltaY * (e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? VH : 1);
        zoomAt(lx, ly, cam.s * Math.exp(-Math.max(-50, Math.min(50, dy)) * .01));
      }
      else if (zoomed && zoomed.i >= 0 && Math.abs(e.deltaY) >= Math.abs(e.deltaX) && zoomed.yMax > zoomed.yTop) { cam.y += e.deltaY / cam.s; clampCam(); apply(); return; }
      else { unfill(); let dx = e.deltaX, dy = e.deltaY; if (e.shiftKey && !dx) { dx = dy; dy = 0; } cam.x += dx / cam.s; cam.y += dy / cam.s; clampCam(); apply(); }
      live(); clearTimeout(wheelT); wheelT = setTimeout(() => { settle(); snapFill(); }, 180);
    }, { passive: false });
    // Safari: a trackpad pinch comes as gesture events, not ctrl-wheel, so zoom from their scale
    // (and keep the page itself from zooming). On iPad and iPhone the two pointers already pinch.
    let gest = null;
    stage.addEventListener('gesturestart', e => {
      e.preventDefault(); e.stopPropagation();
      if (ptrs.size >= 2) return;
      stopGlide(); closeMenu(); if (anim) { cancelAnimationFrame(anim); anim = null; }
      gest = { s: cam.s };
    }, { passive: false });
    stage.addEventListener('gesturechange', e => {
      e.preventDefault(); e.stopPropagation();
      if (!gest || ptrs.size >= 2 || !(e.scale > 0)) return;
      const [lx, ly] = e.clientX != null ? local(e) : [VW / 2, VH / 2];
      zoomAt(lx, ly, gest.s * e.scale); live();
    }, { passive: false });
    stage.addEventListener('gestureend', e => {
      e.preventDefault(); e.stopPropagation();
      if (!gest) return; gest = null; settle(); snapFill(60);
    }, { passive: false });
    // the old grid's touch pinch on .main-content stays out of the calendar
    ['touchstart', 'touchmove'].forEach(n => stage.addEventListener(n, e => e.stopPropagation(), { passive: true }));
    stage.addEventListener('contextmenu', e => {
      const c = e.target.closest('.tg-card'); if (!c) return;
      e.preventDefault(); App.openCardMenu(L.cards[+c.dataset.i].it.slug, e.clientX, e.clientY);
    });
    world.addEventListener('mouseover', e => { const c = e.target.closest('.tg-card'); hovered = c ? +c.dataset.i : null; drawOverlay(); });
    world.addEventListener('mouseleave', e => { if (e.relatedTarget && e.relatedTarget.closest && e.relatedTarget.closest('.tg-op')) return; hovered = null; drawOverlay(); });
    // the pill layer sits over the cards: pointing at a pill keeps its card hovered
    const pl = ov.querySelector('.tg-pills');
    pl.addEventListener('mouseover', e => { const p = e.target.closest('.tg-op'); if (p) { hovered = +p.dataset.i; drawOverlay(); } });
    pl.addEventListener('mouseout', e => { if (!e.relatedTarget || !e.relatedTarget.closest || !e.relatedTarget.closest('.tg-op, .tg-card')) { hovered = null; drawOverlay(); } });
    root.querySelector('#tg-edges').addEventListener('click', e => {
      const em = e.target.closest('.tg-em'); if (!em) return;
      if (em.classList.contains('now')) { goRecent(); return; }
      const g = em._g; if (g) flyTo(g.x + g.w / 2, (g.top + g.bot) / 2, cam.s, 700);
    });
    bindSearch();
    label.addEventListener('click', e => { e.stopPropagation(); if (menu.classList.contains('open')) closeMenu(); else if (zoomed && zoomed.i >= 0) openItemMenu(); else if (VIEW === 'con') openConMenu(); else openMenu(); });
    bindActs();
    bindConGroups();
    root.querySelector('#tg-list').addEventListener('click', e => { const b = e.target.closest('[data-i]'); if (b) fillItem(+b.dataset.i); });
    menu.addEventListener('click', onMenu);
    document.addEventListener('pointerdown', e => { if (!e.target.closest('#tg-menu, #tg-label')) closeMenu(); });
    addEventListener('keydown', onKey);
  }
  function onKey(e) {
    if (!active) return;
    const a = document.activeElement;
    if (a && (a.tagName === 'INPUT' || a.tagName === 'TEXTAREA' || a.isContentEditable)) return;
    const k = e.key, step = 240 / cam.s;
    // the details panel keeps its keys, except the full view's arrows and Esc
    if (a && a.closest && a.closest('.card-menu')) return;
    if (a && a.closest && a.closest('.panels-container') && !(zoomed && zoomed.i >= 0 && (k === 'ArrowLeft' || k === 'ArrowRight'))) return;
    if (k === 'Escape') { if (menu.classList.contains('open')) closeMenu(); else if (zoomed && zoomed.i >= 0) zoomOutItem(); else if (zoomed) zoomOutStello(); else return; }
    else if (menu.classList.contains('open')) return;
    else if (zoomed && zoomed.i >= 0 && (k === 'ArrowLeft' || k === 'ArrowRight')) stepItem(k === 'ArrowLeft' ? -1 : 1);
    else if (zoomed && zoomed.i >= 0 && (k === 'Enter' || k === ' ')) { const it = L.cards[zoomed.i].it; if (App.openSlug() === it.slug) App.closeItem(); else App.openItem(it.slug); setTimeout(syncActs, 0); }
    else if (k === 'ArrowUp' || k === 'ArrowDown') { const y0 = cam.y; cam.y += k === 'ArrowUp' ? -step : step; clampCam(); const y = cam.y; cam.y = y0; unfill(); flyTo(cam.x, y, cam.s, 240); }
    else if ((k === 'ArrowLeft' || k === 'ArrowRight') && !zoomed) flyTo(cam.x + (k === 'ArrowLeft' ? -step : step), cam.y, cam.s, 240);
    else if (k === 'h' || k === 'H' || k === 'Home') goRecent(true);
    else if (k === '=' || k === '+') { zoomAt(VW / 2, VH / 2, cam.s * 1.25); snapFill(200); }
    else if (k === '-') zoomAt(VW / 2, VH / 2, cam.s / 1.25);
    else return;
    e.preventDefault();
  }

  // ---------- jump menu ----------
  const RES_KEY = 'stello.calendar.resume';
  function noteResume() {
    if (zoomed || anim || !L || VIEW === 'con') return;
    if (L.stello && Math.hypot(cam.x, cam.y) < L.HW) return;   // looking at Stello is not a place to resume
    let best = null, bd = Infinity;
    L.groups.forEach(g => { if (g.k !== 'wk') return; const d = Math.max(0, g.x - cam.x, cam.x - g.x - g.w) + Math.max(0, g.top - cam.y, cam.y - g.bot); if (d < bd) { bd = d; best = g; } });
    if (!best || bd > 2000) return;
    localStorage.setItem(RES_KEY, JSON.stringify({ y: YEAR, x: cam.x, cy: cam.y, s: cam.s, t: best.t.split(' • ')[0] + (YEAR !== homeWeek()[0] ? ' ' + YEAR : '') }));
  }
  function buildMenu() {
    let res = null; try { res = JSON.parse(localStorage.getItem(RES_KEY)); } catch { /* none */ }
    const thisYear = today().getFullYear();
    let h = (res ? `<button type="button" role="menuitem" data-resume="1">Resume<span>${esc(res.t)}</span></button>` : '') + `<button type="button" role="menuitem" data-recent="1">Recent<span>${App.items().length} saves</span></button>`, lastY = null;
    for (const g of yearsWithItems()) {
      if (g.y !== lastY) { h += `<div class="yr">${g.y === thisYear ? 'This year' : g.y}</div>`; lastY = g.y; }
      h += `<button type="button" role="menuitem" data-slug="${esc(g.slug)}">${MONTHS[g.m]}<span>${g.n}</span></button>`;
    }
    menu.innerHTML = h;
  }
  function openMenu() { buildMenu(); menu.classList.add('open'); label.setAttribute('aria-expanded', 'true'); const b = menu.querySelector('button'); if (b) b.focus({ preventScroll: true }); }
  function closeMenu() { if (!menu || !menu.classList.contains('open')) return; menu.classList.remove('open'); label.setAttribute('aria-expanded', 'false'); }
  function onMenu(e) {
    const b = e.target.closest('button'); if (!b || b.closest('form')) return;
    if (b.dataset.con) { closeMenu(); conMenuAct(b); return; }
    closeMenu();
    if (b.dataset.z != null) { const j = +b.dataset.z; if (!zoomed || j !== zoomed.i) fillItem(j); return; }
    if (b.dataset.recent) { goRecent(); return; }
    if (b.dataset.resume) { const r = JSON.parse(localStorage.getItem(RES_KEY)); if (r.y !== YEAR) setYear(r.y); unfill(); flyTo(r.x, r.cy, r.s, 800); return; }
    const it = App.item(b.dataset.slug); if (!it) return;
    const y = isoWeekYear(new Date(it.added_at))[0];
    if (y !== YEAR) setYear(y);
    unfill();
    const i = L.bySlug.get(it.slug), c = i == null ? null : L.cards[i];
    if (c) flyTo(c.x + c.w / 2, c.y + c.h / 2, outS(c), 800, () => glow(c));
  }
  function glow(c) { const i = L.bySlug.get(c.it.slug), r = rendered.get(i); if (r) { r.el.classList.add('glow'); setTimeout(() => r.el.classList.remove('glow'), 900); } }
  function goRecent(fill) {
    if (VIEW === 'con') { unfill(); if (fill) fillStello(); else flyTo(0, 0, Math.min(cam.s, outS(hdrRect())) || outS(hdrRect()), 700); return; }
    const [hy] = homeWeek();
    if (YEAR !== hy) setYear(hy);
    if (!L.stello) return;
    unfill();
    if (fill) { fillStello(); return; }
    const r = hdrRect(); flyTo(0, 0, Math.min(cam.s, outS(r)) || outS(r), 700);
  }
  function setYear(y) {
    YEAR = y; clearCards(); emptyEls.forEach(el => el.remove()); emptyEls.clear();
    layout(); renderGroups();
    const [hy] = homeWeek();
    if (y !== hy) { cam.x = 0; cam.y = 0; cam.s = Math.max(minS(), cam.s); }
    shown = ''; apply();
  }

  // ---------- search: grouped tag pills above the bar ----------
  const CATS = [['subject', 'Subject'], ['style', 'Style'], ['format', 'Format'], ['domain', 'Field'], ['tool', 'Tool'], ['location', 'Place'], ['mood', 'Mood'], ['color', 'Colour']];
  let tagIndex = null, tagSig = '';
  function tagsIndex() {   // tag -> { cat, n }, rebuilt only when the library changes
    const all = App.items(), sig = all.length + ':' + (all[0] && all[0].slug);
    if (tagIndex && sig === tagSig) return tagIndex;
    const m = new Map();
    for (const it of all) for (const t of it.tags || []) {
      if (!t || !t.tag || t.category === 'intent' || (t.weight != null && t.weight < .5)) continue;
      const e = m.get(t.tag); if (e) e.n++; else m.set(t.tag, { cat: t.category, n: 1 });
    }
    tagIndex = m; tagSig = sig; return m;
  }
  function renderSugg() {
    const inp = document.getElementById('search-input');
    if (!sugg || !inp) return;
    const q = inp.value.trim().toLowerCase(), picked = new Set(App.activeTags ? App.activeTags() : []);
    const by = new Map();
    for (const [tag, e] of tagsIndex()) {
      if (picked.has(tag) || (q && !tag.toLowerCase().includes(q))) continue;
      let l = by.get(e.cat); if (!l) by.set(e.cat, l = []); l.push([tag, e.n]);
    }
    let h = '';
    const fixed = [];
    if (App.needsReview) fixed.push(`<button type="button" data-fx="review" aria-pressed="${App.needsReview()}">Needs review</button>`);
    if (App.offlineOnly && window.StelloOffline) fixed.push(`<button type="button" data-fx="offline" aria-pressed="${App.offlineOnly()}">Available offline</button>`);
    if (fixed.length && !q) h += `<div class="sg">${fixed.join('')}</div>`;
    for (const [cat, name] of CATS) {
      const l = by.get(cat); if (!l || !l.length) continue;
      l.sort((a, b) => b[1] - a[1]);
      h += `<div class="sg"><span class="gt">${name}</span>` + l.slice(0, q ? 8 : 5).map(([t, n]) => `<button type="button" data-tag="${esc(t)}">${esc(t)}<span>${n}</span></button>`).join('') + '</div>';
    }
    if (!h) h = q ? '<div class="none">No tags match. Search still looks through titles, notes and links.</div>' : '';
    sugg.innerHTML = h;
    placeSugg();
  }
  function placeSugg() {
    const bar = document.querySelector('.bottom-bar'); if (!bar || !sugg) return;
    const r = bar.getBoundingClientRect();
    sugg.style.left = r.left + 'px'; sugg.style.width = r.width + 'px'; sugg.style.bottom = (innerHeight - r.top + 10) + 'px';
  }
  function showSugg(on) {
    if (!sugg) return;
    if (on && active && !(zoomed && zoomed.i >= 0)) { renderSugg(); sugg.classList.add('open'); } else sugg.classList.remove('open');
  }
  function bindSearch() {
    const inp = document.getElementById('search-input'); if (!inp) return;
    inp.addEventListener('focus', () => showSugg(true));
    inp.addEventListener('input', () => { if (sugg.classList.contains('open')) renderSugg(); else showSugg(true); });
    inp.addEventListener('blur', () => setTimeout(() => { if (!sugg.contains(document.activeElement)) showSugg(false); }, 120));
    inp.addEventListener('keydown', e => {   // Backspace in an empty search takes off the last picked tag
      if (e.key === 'Backspace' && !inp.value && App.activeTags && App.activeTags().length) { App.toggleTag(App.activeTags().pop()); renderSugg(); }
    });
    sugg.addEventListener('pointerdown', e => e.preventDefault());   // keep focus in the search
    sugg.addEventListener('click', e => {
      const b = e.target.closest('button'); if (!b) return;
      if (b.dataset.fx === 'review') App.setNeedsReview(!App.needsReview());
      else if (b.dataset.fx === 'offline') App.setOfflineOnly(!App.offlineOnly());
      else if (b.dataset.tag) {
        App.toggleTag(b.dataset.tag);
        if (inp.value) { inp.value = ''; inp.dispatchEvent(new Event('input')); }
      }
      renderSugg();
    });
    // account and add open as popovers above their buttons: a click elsewhere closes them
    document.addEventListener('pointerdown', e => {
      if (!active || !App.toolOpen || !App.toolOpen()) return;
      if (e.target.closest('.panel-tool, #settings-btn, #import-btn, .card-menu, .toast')) return;
      App.closeTool();
    });
    addEventListener('resize', placeSugg);
  }

  // ---------- life cycle ----------
  function measure() {
    const mc = document.querySelector('.main-content'), r = mc.getBoundingClientRect();
    VX = r.left; VY = 0; VW = r.width; VH = innerHeight; frameGaps();
    root.style.left = VX + 'px'; root.style.width = VW + 'px'; root.style.height = VH + 'px';
  }
  function updateMatch() {
    const all = App.items(), f = App.filtered();
    matchSet = f && f.length !== all.length ? new Set(f.map(i => i.slug)) : null;
  }
  let relayT = null, lastSig = '', afHome = null;
  // What the layout depends on: the count, the newest save, and every saved date
  // (a hash, under 1 ms for 10k saves), so a card moves when its date changes.
  function itemsSig() {
    const all = App.items(); let h = 2166136261;
    for (let i = 0; i < all.length; i++) { const d = all[i].added_at || ''; for (let j = 0; j < d.length; j++) { h ^= d.charCodeAt(j); h = Math.imul(h, 16777619); } }
    return all.length + ':' + (all[0] && all[0].slug) + ':' + (h >>> 0);
  }
  function relayout(keepCam) {
    if (!active) return;
    const sig = itemsSig();
    updateMatch();
    if (pendingURL && !(zoomed && zoomed.i >= 0)) { lastSig = ''; }
    if (VIEW === 'con' && sig !== lastSig) noteNewSave();
    if (VIEW === 'con' && sig === lastSig && keepCam && !(zoomed && zoomed.i >= 0)) { clearCards(); L = conLayout(); render(); drawOverlay(); return; }   // search: ghosts come and go
    if (sig === lastSig && keepCam) { rendered.forEach((r, i) => r.el.classList.toggle('miss', !!matchSet && !matchSet.has(L.cards[i].it.slug))); render(); shown = ''; scheduleLabel(); return; }
    lastSig = sig;
    // a filled save stays filled when more saves stream in (or a new one lands)
    const keep = zoomed && zoomed.i >= 0 ? zoomed.slug : null;
    if (keep) { zoomed = null; root.classList.remove('filled', 'fc'); html.classList.remove('tg-fc'); clipTo(null); }
    clearCards(); emptyEls.forEach(el => el.remove()); emptyEls.clear();
    layout(); renderGroups();
    if (pendingURL && !keep) { lastSig = sig; if (openFromURL(true)) return; }
    const ki = keep != null ? L.bySlug.get(keep) : null;
    if (ki != null) fillItem(ki, true); else { if (keep) leaveItem(); apply(); }
  }
  // ---------- Full view: the thumbnail strip ----------
  // Between the picture and the bar: the save's pictures (the cover marked), a tap
  // shows one in the full view, "Set as cover" for another one, and Add.
  let stripOn = false;
  function pictures(it) {
    const imgs = (it.images || []).filter(x => x && x.path);
    return imgs.length ? imgs : it.image_path ? [{ path: it.image_path, is_primary: true, width: it.image_width, height: it.image_height }] : [];
  }
  function renderStrip() {
    let el = root.querySelector('#tg-strip');
    if (!el) {
      el = document.createElement('div'); el.id = 'tg-strip'; el.setAttribute('role', 'group'); el.setAttribute('aria-label', 'Pictures');
      root.appendChild(el);
      el.addEventListener('click', async e => {
        const c = zoomed && zoomed.i >= 0 && L.cards[zoomed.i]; if (!c) return;
        const b = e.target.closest('[data-path]');
        if (b && b.dataset.cover) { const u = await App.setCover(c.it.slug, b.dataset.path); if (u) { App.toast && App.toast('Cover set'); renderStrip(); } return; }
        if (b) { const pic = pictures(c.it).find(x => x.path === b.dataset.path); if (pic) showPicture(c, pic); }
      });
      el.addEventListener('change', async e => {
        const f = e.target.files && e.target.files[0]; e.target.value = ''; if (!f) return;
        const c = zoomed && zoomed.i >= 0 && L.cards[zoomed.i]; if (!c) return;
        const u = await App.addImage(c.it.slug, f);
        if (u) { const fresh = App.item(c.it.slug) || u; c.it = fresh; const n = [...(fresh.images || [])].reverse().find(i => i.source === 'manual'); if (n) showPicture(c, n); else renderStrip(); }
      });
    }
    const c = zoomed && zoomed.i >= 0 && L.cards[zoomed.i];
    if (!c || !stripOn) { el.classList.remove('on'); return; }
    const pics = pictures(c.it), cur = shownImg.get(c.it.slug) || pics.find(p => p.is_primary) || pics[0], cover = pics.find(p => p.is_primary) || pics[0];
    el.innerHTML = pics.map(p => `<button type="button" class="tg-th${p.path === cur.path ? ' on' : ''}" data-path="${esc(p.path)}" aria-label="${p === cover ? 'Cover picture' : 'Picture'}"><img src="${esc(p.path)}" alt="">${p === cover ? '<i></i>' : ''}</button>`).join('') +
      `<label class="tg-th add" aria-label="Add a picture">+<input type="file" accept="image/*" hidden></label>` +
      (cur && cover && cur.path !== cover.path ? `<button type="button" class="tg-setcover" data-path="${esc(cur.path)}" data-cover="1">Set as cover</button>` : '');
    const F = frameBox(); el.style.top = (F.b + 8) + 'px'; el.style.left = F.l + 'px'; el.style.width = (F.r - F.l) + 'px';
    el.classList.add('on');
  }
  function showPicture(c, pic) {
    shownImg.set(c.it.slug, pic);
    const i = zoomed.i;
    setZoomEl(i, true);
    const t = fillTarget(i); zoomed.cx = t.x; zoomed.yTop = t.y; zoomed.yMax = Math.max(t.y, t.yMax); clipTo(t.B);
    stopGlide(); cam.x = t.x; cam.y = t.y; cam.s = t.s; apply();
    renderStrip(); drawOverlay();
  }

  // ---------- Constellation ----------
  // The calendar's own stage shows a canvas: the same frame, pill, Stello card and
  // edge dot. Switching views moves each save from its calendar spot to its canvas
  // spot. Canvases are stored by canvas.js (D1 /api/projects + local copies) in
  // its units (cards 274 wide); here they are scaled to the calendar's (200).
  const store = () => window.StelloCanvas && window.StelloCanvas.store;
  const K = () => COL / ((store() && store().W) || 274);
  function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
  const hdrBox = () => { const b = Lcal || L; return { x: -b.HW / 2 - 40, y: -b.HH / 2 - 40, w: b.HW + 80, h: b.HH + 80 }; };
  // Loose: on a stretched spiral around Stello, newest closest, uneven gaps so it doesn't read as a grid (prototype).
  function loosePlace(list, avoid, seed, r0 = 140) {
    const rand = rng(seed), placed = avoid.slice(), out = new Map();
    const asp = Math.max(.6, Math.min(1.6, VW / Math.max(1, VH - botGap())));
    list.forEach(it => {
      const w = COL, h = hOf(it), a0 = rand() * 6.28;
      for (let t = 0; t < 4000; t++) {
        const a = a0 + t * .41 + rand() * .25, r = r0 + t * 5;
        const x = Math.round(Math.cos(a) * r * asp - w / 2), y = Math.round(Math.sin(a) * r - h / 2), pad = 28 + rand() * 70;
        if (!placed.some(p => x - pad < p.x + p.w && x + w + pad > p.x && y - pad < p.y + p.h && y + h + pad > p.y)) { placed.push({ x, y, w, h }); out.set(it.slug, [x, y]); break; }
      }
    });
    return out;
  }
  function thisWeek() {
    const all = App.items(), [ty, tw] = isoWeekYear(today());
    let list = all.filter(it => { const [y, w] = isoWeekYear(new Date(it.added_at)); return y === ty && w === tw; });
    if (list.length < 6) { const since = Date.now() - 7 * DAY; list = all.filter(it => Date.parse(it.added_at) >= since); }
    return list.slice(0, 60).sort((a, b) => Date.parse(b.added_at) - Date.parse(a.added_at));
  }
  function freshCon() { return { id: null, name: 'This week', pos: loosePlace(thisWeek(), [hdrBox()], 45), groups: [], edited: false, off: { x: 0, y: 0 } }; }
  // The open canvas, or "This week" laid out loosely when it has nothing on it yet.
  function loadCon() {
    const S = store(); if (!S) return freshCon();
    const cs = S.cards(); if (!cs.length) return freshCon();
    const k = K(), pos = new Map(cs.map(c => [c.slug, [c.x * k, c.y * k]]));
    // Saved canvases keep their own layout; when it covers the centre, it shows below Stello.
    const hb = hdrBox(); let x0 = Infinity, x1 = -Infinity, y0 = Infinity, covered = false;
    pos.forEach(([x, y], slug) => { const it = App.item(slug), h = it ? hOf(it) : COL; x0 = Math.min(x0, x); x1 = Math.max(x1, x + COL); y0 = Math.min(y0, y); if (x < hb.x + hb.w && x + COL > hb.x && y < hb.y + hb.h && y + h > hb.y) covered = true; });
    const off = covered ? { x: Math.round(-(x0 + x1) / 2), y: Math.round(hb.y + hb.h + 80 - y0) } : { x: 0, y: 0 };
    pos.forEach((p, slug) => pos.set(slug, [p[0] + off.x, p[1] + off.y]));
    return { id: S.id(), name: S.name(), pos, groups: S.groups(), edited: true, off };
  }
  function conLayout() {
    const base = Lcal, HW = base.HW, HH = base.HH;
    if (!CON) CON = loadCon();
    const cards = [];
    CON.pos.forEach(([x, y], slug) => { const it = App.item(slug); if (it) cards.push({ it, d: new Date(it.added_at), x, y, w: COL, h: hOf(it) }); });
    let minX = -HW / 2, maxX = HW / 2, minY = -HH / 2, maxY = HH / 2;
    cards.forEach(c => { minX = Math.min(minX, c.x); maxX = Math.max(maxX, c.x + c.w); minY = Math.min(minY, c.y); maxY = Math.max(maxY, c.y + c.h); });
    // Searching: matching saves that aren't on the canvas show faintly around it; drag one in to keep it.
    if (matchSet) {
      const list = []; for (const slug of matchSet) { if (!CON.pos.has(slug)) { const it = App.item(slug); if (it) list.push(it); if (list.length >= 24) break; } }
      const keep = new Map(), add = [];
      list.forEach(it => { const p = GHOSTS.get(it.slug); if (p) keep.set(it.slug, p); else add.push(it); });
      const avoid = [hdrBox(), ...cards.map(c => ({ x: c.x, y: c.y, w: c.w, h: c.h })), ...[...keep].map(([slug, p]) => ({ x: p[0], y: p[1], w: COL, h: hOf(App.item(slug)) }))];
      const r0 = Math.max(Math.abs(minY), Math.abs(maxY)) + 160;
      loosePlace(add, avoid, 7, r0).forEach((p, slug) => keep.set(slug, p));
      GHOSTS = keep;
      keep.forEach(([x, y], slug) => { const it = App.item(slug); cards.push({ it, d: new Date(it.added_at), x, y, w: COL, h: hOf(it), ghost: true }); });
    } else GHOSTS = new Map();
    cards.forEach(c => { minX = Math.min(minX, c.x); maxX = Math.max(maxX, c.x + c.w); minY = Math.min(minY, c.y); maxY = Math.max(maxY, c.y + c.h); });
    const hdr = world.querySelector('.tg-hdr');
    hdr.style.cssText = `left:${-HW / 2}px;top:${-HH / 2}px;width:${HW}px;height:${HH}px`;
    return { HW, HH, stello: true, cards, empties: [], groups: [], hash: spatial(cards), ehash: new Map(), bySlug: new Map(cards.map((c, i) => [c.it.slug, i])),
      bounds: { minX: minX - 1200, maxX: maxX + 1200, minY: minY - 1200, maxY: maxY + 1200 }, members: { minX, maxX, minY, maxY }, count: base.count, con: true };
  }
  function fitCon(instant, ms = 700) {
    const b = L.members, s = Math.max(minS(), Math.min(maxS(), VW * .8 / (b.maxX - b.minX), (VH - botGap() - 60) * .85 / (b.maxY - b.minY)));
    const x = (b.minX + b.maxX) / 2, y = (b.minY + b.maxY) / 2;
    if (instant) { stopGlide(); cam.x = x; cam.y = y; cam.s = s; apply(); } else flyTo(x, y, s, ms);
  }
  // Each save glides from where it was to where it is in the other view.
  function morphTo(build) {
    const from = new Map(); rendered.forEach((r, i) => from.set(L.cards[i].it.slug, { x: L.cards[i].x, y: L.cards[i].y, r }));
    rendered.clear();
    build();
    emptyEls.forEach(el => el.remove()); emptyEls.clear();
    renderGroups(); render();
    const moving = [];
    rendered.forEach((r, i) => {
      const c = L.cards[i], f = from.get(c.it.slug);
      if (f) { f.r.el.remove(); f.r.pill.remove(); from.delete(c.it.slug); r.el.style.left = f.x + 'px'; r.el.style.top = f.y + 'px'; }
      else r.el.style.opacity = '0';
      moving.push([r.el, c]);
    });
    if (RM) { moving.forEach(([el, c]) => { el.style.left = c.x + 'px'; el.style.top = c.y + 'px'; el.style.opacity = ''; }); from.forEach(f => { f.r.el.remove(); f.r.pill.remove(); }); return; }
    from.forEach(f => { f.r.pill.remove(); f.r.el.classList.add('leaving'); });   // not in the other view: they fade where they are
    void world.offsetWidth;
    world.classList.add('morph');
    moving.forEach(([el, c]) => { el.style.left = c.x + 'px'; el.style.top = c.y + 'px'; el.style.opacity = ''; });
    from.forEach(f => { f.r.el.style.opacity = '0'; });
    clearTimeout(morphTo.t); morphTo.t = setTimeout(() => { world.classList.remove('morph'); from.forEach(f => f.r.el.remove()); drawOverlay(); }, 760);
  }
  function setView(v) {
    if (v === VIEW || !L) return;
    if (zoomed && zoomed.i >= 0) leaveItem(); else if (zoomed) unfill();
    closeMenu(); hovered = null;
    if (v === 'con') newestSeen = App.items()[0] && App.items()[0].slug;
    morphTo(() => {
      VIEW = v; root.classList.toggle('con', v === 'con');
      if (v === 'con') { if (!CON || !CON.edited || (store() && CON.id !== store().id())) CON = loadCon(); L = conLayout(); }
      else { layout(); }
    });
    shown = ''; scheduleLabel();
    if (v === 'con') fitCon(false);
    else { cam.s = Math.max(minS(), Math.min(maxS(), cam.s)); flyTo(0, 0, Math.min(cam.s, outS(hdrRect())), 700); }
    requestAnimationFrame(gapNow);
  }
  // The stored canvas changed (another device, Add to Canvas, a switch): show it as it is now.
  let conSig = '';
  function reloadCon() {
    const S = store(); if (!S || !CON) return;
    if (!CON.id && !S.cards().length) return;   // still the unsaved "This week" canvas
    const sig = S.id() + '|' + S.name() + '|' + S.cards().map(c => c.slug + c.x + ',' + c.y).join(';');
    if (sig === conSig) return; conSig = sig;
    const switched = CON.id !== S.id();
    if (switched) { morphTo(() => { CON = loadCon(); L = conLayout(); }); fitCon(false, 600); }
    else { CON = loadCon(); clearCards(); L = conLayout(); render(); }
    shown = ''; scheduleLabel();
  }
  function toStore(slug) { const p = CON.pos.get(slug), k = K(); return { slug, x: (p[0] - CON.off.x) / k, y: (p[1] - CON.off.y) / k }; }
  function cardDragMove(d, e) {
    const c = L.cards[d.card.i], r = rendered.get(d.card.i);
    c.x = Math.round(d.card.x0 + (e.clientX - d.sx) / cam.s); c.y = Math.round(d.card.y0 + (e.clientY - d.sy) / cam.s);
    if (r) { r.el.style.left = c.x + 'px'; r.el.style.top = c.y + 'px'; r.el.classList.add('lifted'); }
    hovered = null; near = nearOf(c); suggest = suggestOf(c); focusC = c; drawOverlay();
  }
  function cardDrop(d) {
    const c = L.cards[d.card.i], r = rendered.get(d.card.i);
    if (r) r.el.classList.remove('lifted');
    const slug = c.it.slug, sg = suggest;
    near = []; suggest = null; focusC = null;
    if (c.ghost) { c.ghost = false; GHOSTS.delete(slug); if (r) r.el.classList.remove('ghost'); }
    CON.pos.set(slug, [c.x, c.y]); CON.edited = true;
    // Dropped next to a save: they group. Dropped clear of its group: it leaves the group.
    const cur = CON.groups.find(g => g.slugs.includes(slug));
    if (sg) {
      if (cur && cur !== sg.join) cur.slugs = cur.slugs.filter(x => x !== slug);
      if (sg.join) { if (!sg.join.slugs.includes(slug)) sg.join.slugs.push(slug); }
      else { const other = CON.groups.find(g => g.slugs.includes(sg.with)); if (other) other.slugs = other.slugs.filter(x => x !== sg.with); CON.groups.push({ id: Math.random().toString(36).slice(2, 9), name: sg.name, slugs: [sg.with, slug] }); }
    } else if (cur) {
      const b = groupBox({ slugs: cur.slugs.filter(x => x !== slug) }), cx = c.x + c.w / 2, cy = c.y + c.h / 2;
      if (!b || cx < b.x - 60 || cx > b.x + b.w + 60 || cy < b.y - 60 || cy > b.y + b.h + 60) cur.slugs = cur.slugs.filter(x => x !== slug);
    }
    CON.groups = CON.groups.filter(g => g.slugs.length >= 2);
    L.hash = spatial(L.cards); renderConGroups();
    if (CON.id && store()) { conSig = ''; store().setMany([toStore(slug)]); store().setGroups(CON.groups); }
    shown = ''; scheduleLabel(); drawOverlay();
  }

  // What saves share (Layer 1 rules, the prototype's kinds): colour, style, looks (colour + style), kind, place, idea.
  const SIM = {
    place: { color: '#e8590c', w: 3.0 }, colour: { color: '#3b5bdb', w: 1.4 }, looks: { color: null, dash: [6, 5], w: 1.6 },
    kind: { color: '#7048e8', w: 0.8 }, idea: { color: '#2b8a3e', w: 1.5 }, style: { color: '#1098ad', w: 1.0 },
  };
  const SKIP = new Set(['website', 'design', 'web', 'page', 'site', 'home', 'app', 'online', 'free', 'new', 'best']);
  const nice = t => (t.charAt(0).toUpperCase() + t.slice(1)).replace(/-/g, ' ');
  const featCache = new Map();
  function feats(it) {
    let fs = featCache.get(it.slug); if (fs) return fs;
    const tags = (it.tags || []).slice().sort((a, b) => (b.weight || 0) - (a.weight || 0));
    const by = (cat, w) => tags.filter(t => t.category === cat && (t.weight || 0) >= w).map(t => String(t.tag).toLowerCase());
    fs = [];
    const cols = by('color', .3).slice(0, 2), sty = by('style', .5).slice(0, 3);
    cols.forEach(t => fs.push({ f: 'c:' + t, type: 'colour', tag: t }));
    sty.forEach(t => fs.push({ f: 's:' + t, type: 'style', tag: t }));
    if (cols[0] && sty[0]) fs.push({ f: 'l:' + cols[0] + '|' + sty[0], type: 'looks', tag: cols[0] + ', ' + sty[0] });
    const fm = by('format', .4)[0]; if (fm && fm !== 'website') fs.push({ f: 'k:' + fm, type: 'kind', tag: fm });
    by('location', .3).slice(0, 1).forEach(t => fs.push({ f: 'p:' + t, type: 'place', tag: t }));
    const dom = String(it.domain || '').split('.')[0];
    by('subject', .6).filter(t => !SKIP.has(t) && t !== dom).slice(0, 4).forEach(t => fs.push({ f: 'i:' + t, type: 'idea', tag: t }));
    featCache.set(it.slug, fs); return fs;
  }
  let INV = null, invN = 0;
  function inv() { const all = App.items(); if (INV && invN === all.length) return INV; INV = new Map(); invN = all.length; all.forEach(it => feats(it).forEach(x => INV.set(x.f, (INV.get(x.f) || 0) + 1))); return INV; }
  // how strongly two saves are related, and the strongest thing they share
  function rel(a, b) {
    const I = inv(), fb = new Set(feats(b).map(x => x.f)), N = invN, cap = N * .5;
    let sc = 0, best = null, bw = 0;
    feats(a).forEach(x => { if (!fb.has(x.f)) return; const n = I.get(x.f) || 1; if (n > cap) return; const w = SIM[x.type].w * Math.log(1 + N / n); sc += w; if (w > bw) { bw = w; best = x; } });
    return { s: sc, best };
  }
  let near = [], suggest = null, focusC = null;
  const NEAR = 640, SNAP = 56;
  function nearOf(c) {
    const out = [];
    L.cards.forEach(b => {
      if (b === c || b.ghost) return;
      const d = Math.hypot(b.x + b.w / 2 - c.x - c.w / 2, b.y + b.h / 2 - c.y - c.h / 2); if (d > NEAR) return;
      const r = rel(c.it, b.it); if (r.s >= 1.8 && r.best) out.push({ b, d, r });
    });
    return out.sort((p, q) => p.d - q.d).slice(0, 8);
  }
  function suggestOf(c) {
    let best = null;
    L.cards.forEach(m => {
      if (m === c || m.ghost) return;
      const gx = Math.max(0, m.x - (c.x + c.w), c.x - (m.x + m.w)), gy = Math.max(0, m.y - (c.y + c.h), c.y - (m.y + m.h)), g = Math.hypot(gx, gy);
      if (g <= SNAP && (!best || g < best.g)) best = { m, g };
    });
    if (!best) return null;
    const slug = c.it.slug, mine = CON.groups.find(g => g.slugs.includes(slug)), theirs = CON.groups.find(g => g.slugs.includes(best.m.it.slug));
    if (theirs && theirs === mine) return null;
    const slugs = theirs ? theirs.slugs.filter(x => x !== slug).concat(slug) : [best.m.it.slug, slug];
    let name = theirs ? theirs.name : null;
    if (!name) { const r = rel(c.it, best.m.it); name = r.best ? nice(r.best.tag) : 'New group'; }
    return { slugs, name, join: theirs || null, with: best.m.it.slug };
  }
  function groupBox(g) {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    g.slugs.forEach(slug => { const i = L.bySlug.get(slug); if (i == null) return; const c = L.cards[i]; x0 = Math.min(x0, c.x); y0 = Math.min(y0, c.y); x1 = Math.max(x1, c.x + c.w); y1 = Math.max(y1, c.y + c.h); });
    return x0 === Infinity ? null : { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
  }
  // A group's pills: its name, at most two things every member shares, and one maybe-related save.
  const metaCache = new Map();
  function groupMeta(g) {
    const sig = g.slugs.join(',') + '|' + g.name + '|' + (g.no || []).join(',');
    const hit = metaCache.get(g.id); if (hit && hit.sig === sig) return hit.m;
    let common = null;
    g.slugs.forEach(slug => { const it = App.item(slug); if (!it) return; const m = new Map(feats(it).map(x => [x.f, x])); if (!common) common = m; else common.forEach((v, k) => { if (!m.has(k)) common.delete(k); }); });
    const traits = [...(common ? common.values() : [])].sort((a, b) => SIM[b.type].w - SIM[a.type].w).filter(x => x.tag.toLowerCase() !== g.name.toLowerCase()).slice(0, 2);
    const want = new Map(); g.slugs.forEach(slug => { const it = App.item(slug); if (it) feats(it).forEach(x => want.set(x.f, (want.get(x.f) || 0) + SIM[x.type].w)); });
    let best = null;
    for (const it of App.items()) {
      if (CON.pos.has(it.slug) || (g.no || []).includes(it.slug)) continue;
      let sc = 0, n = 0; for (const x of feats(it)) { const w = want.get(x.f); if (w) { sc += w; n++; } }
      if (n >= 2 && (!best || sc > best.s)) best = { it, s: sc };
    }
    const m = { traits, maybe: best && best.s >= Math.max(3, g.slugs.length * .35) ? best.it : null };
    metaCache.set(g.id, { sig, m }); return m;
  }
  const shortT = t => { t = String(t || '').split(/\s[|•·–—-]\s/)[0].trim(); if (t.length <= 24) return t; const c = t.slice(0, 24), sp = c.lastIndexOf(' '); return (sp > 10 ? c.slice(0, sp) : c) + '…'; };
  let cgEls = [];
  function renderConGroups() {
    const box = ov.querySelector('.tg-cgs'); box.innerHTML = ''; cgEls = [];
    if (VIEW !== 'con' || !CON) return;
    box.innerHTML = CON.groups.map((g, i) => {
      const m = groupMeta(g);
      return `<div class="tg-cg" data-g="${i}"><button type="button" class="tg-cp nm" data-act="grab" title="Drag to move the group, click to rename">${esc(g.name)}</button>` +
        m.traits.map(x => `<span class="tg-cp tr"><i style="background:${SIM[x.type].color || 'var(--text-secondary)'}"></i>${esc(nice(x.tag))}</span>`).join('') +
        (m.maybe ? `<button type="button" class="tg-cp mb" data-act="maybe" title="Shares a few things with this group. Click to add it.">+ Maybe: ${esc(shortT(m.maybe.title || m.maybe.domain))}</button><button type="button" class="tg-cp mx" data-act="nomaybe" aria-label="Not related">×</button>` : '') + '</div>';
    }).join('');
    cgEls = [...box.children];
  }
  function persistCon(slugs) { if (CON.id && store()) { conSig = ''; if (slugs && slugs.length) store().setMany(slugs.map(toStore)); store().setGroups(CON.groups); } }
  function bindConGroups() {
    const box = ov.querySelector('.tg-cgs');
    box.addEventListener('click', e => {
      const b = e.target.closest('[data-act]'), row = e.target.closest('.tg-cg'); if (!b || !row) return;
      const g = CON.groups[+row.dataset.g], m = groupMeta(g);
      if (b.dataset.act === 'maybe' && m.maybe) {
        const bx = groupBox(g), it = m.maybe, h = hOf(it);
        let p = [Math.round(bx.x + bx.w + 24), Math.round(bx.y)];
        const hit = L.cards.some(c => !c.ghost && p[0] < c.x + c.w && p[0] + COL > c.x && p[1] < c.y + c.h && p[1] + h > c.y);
        if (hit) p = loosePlace([it], [hdrBox(), ...L.cards.map(c => ({ x: c.x, y: c.y, w: c.w, h: c.h }))], 3, 0).get(it.slug) || p;
        CON.pos.set(it.slug, p); g.slugs.push(it.slug); CON.edited = true;
        clearCards(); L = conLayout(); render(); renderConGroups(); persistCon([it.slug]); shown = ''; scheduleLabel();
        const i = L.bySlug.get(it.slug); if (i != null) glow(L.cards[i]);
      } else if (b.dataset.act === 'nomaybe' && m.maybe) { (g.no = g.no || []).push(m.maybe.slug); renderConGroups(); drawOverlay(); }
    });
    // drag a group by its name; a click on the name renames it
    box.addEventListener('pointerdown', e => {
      const b = e.target.closest('[data-act=grab]'), row = e.target.closest('.tg-cg'); if (!b || !row || b.isContentEditable) return;
      e.stopPropagation(); e.preventDefault();
      const g = CON.groups[+row.dataset.g], sx = e.clientX, sy = e.clientY, from = g.slugs.map(slug => [slug, ...CON.pos.get(slug)]);
      let moved = false; b.setPointerCapture(e.pointerId);
      b.onpointermove = ev => {
        if (!moved && Math.hypot(ev.clientX - sx, ev.clientY - sy) < 4) return; moved = true;
        const dx = (ev.clientX - sx) / cam.s, dy = (ev.clientY - sy) / cam.s;
        from.forEach(([slug, x, y]) => { const p = [Math.round(x + dx), Math.round(y + dy)]; CON.pos.set(slug, p); const i = L.bySlug.get(slug); if (i == null) return; const c = L.cards[i]; c.x = p[0]; c.y = p[1]; const r = rendered.get(i); if (r) { r.el.style.left = c.x + 'px'; r.el.style.top = c.y + 'px'; } });
        drawOverlay();
      };
      b.onpointerup = () => {
        b.onpointermove = b.onpointerup = null;
        if (moved) { CON.edited = true; L.hash = spatial(L.cards); persistCon(g.slugs); shown = ''; scheduleLabel(); return; }
        b.contentEditable = 'plaintext-only'; b.focus(); document.getSelection().selectAllChildren(b);
        const done = ok => { b.onblur = b.onkeydown = null; b.contentEditable = 'false'; const t = b.textContent.trim(); if (ok && t && t !== g.name) { g.name = t; CON.edited = true; persistCon(); } renderConGroups(); drawOverlay(); };
        b.onkeydown = ev => { ev.stopPropagation(); if (ev.key === 'Enter') { ev.preventDefault(); done(true); } if (ev.key === 'Escape') done(false); };
        b.onblur = () => done(true);
      };
    });
  }
  // Lines, group tints and the dotted "drop to group" box, in screen space so they stay thin at any zoom.
  let lctx = null;
  let cgFor = null;
  function drawCon() {
    const cv = root.querySelector('#tg-lines'); if (!cv) return;
    if (VIEW === 'con' && CON && cgFor !== L) { cgFor = L; renderConGroups(); }
    if (VIEW !== 'con' && cgEls.length) { cgFor = null; renderConGroups(); }
    if (!lctx) lctx = cv.getContext('2d');
    const dpr = devicePixelRatio || 1;
    if (cv.width !== Math.round(VW * dpr) || cv.height !== Math.round(VH * dpr)) { cv.width = Math.round(VW * dpr); cv.height = Math.round(VH * dpr); cv.style.width = VW + 'px'; cv.style.height = VH + 'px'; }
    lctx.setTransform(dpr, 0, 0, dpr, 0, 0); lctx.clearRect(0, 0, VW, VH);
    const on = VIEW === 'con' && !zoomed && CON;
    cgEls.forEach(el => { el.style.display = 'none'; });
    if (!on) return;
    const css = getComputedStyle(root), accent = css.getPropertyValue('--accent').trim() || '#ffc53d', ink = css.getPropertyValue('--text').trim() || '#eee', F = frameBox();
    const R = (x, y, w, h) => { const [a, b] = toScreen(x, y); return [a, b, w * cam.s, h * cam.s]; };
    CON.groups.forEach((g, i) => {
      const b = groupBox(g); if (!b) return;
      const [x, y, w, h] = R(b.x - 16, b.y - 16, b.w + 32, b.h + 32);
      if (x > VW || y > VH || x + w < 0 || y + h < 0) return;
      lctx.fillStyle = accent; lctx.globalAlpha = .07; lctx.beginPath(); lctx.roundRect(x, y, w, h, 14); lctx.fill(); lctx.globalAlpha = 1;
      const el = cgEls[i]; if (!el) return;
      el.style.display = ''; el.style.transform = `translate(${Math.max(x, F.l + 12)}px,${Math.max(y - 32, F.t + 12)}px)`;
    });
    if (suggest) {
      const b = groupBox({ slugs: suggest.slugs }); if (b) {
        const [x, y, w, h] = R(b.x - 16, b.y - 16, b.w + 32, b.h + 32);
        lctx.strokeStyle = accent; lctx.lineWidth = 2; lctx.setLineDash([6, 5]); lctx.beginPath(); lctx.roundRect(x, y, w, h, 14); lctx.stroke(); lctx.setLineDash([]);
        lctx.globalAlpha = .06; lctx.fillStyle = accent; lctx.fill(); lctx.globalAlpha = 1;
        tag(x + w / 2, y - 14, (suggest.join ? 'Drop to add to ' : 'Drop to group · ') + suggest.name, accent, css.getPropertyValue('--accent-contrast').trim() || '#4f3422');
      }
    }
    // lines: while dragging, to nearby saves that share something; otherwise for the save under the pointer
    let lines = [];
    if (drag && drag.card && drag.moved) lines = near.map(n => ({ a: L.cards[drag.card.i], b: n.b, r: n.r, al: Math.max(.3, 1 - n.d / NEAR), lab: n.d < NEAR * .65 }));
    else if (hovered != null && L.cards[hovered] && !L.cards[hovered].ghost) {
      const a = L.cards[hovered];
      lines = L.cards.filter(b => b !== a && !b.ghost).map(b => ({ a, b, r: rel(a.it, b.it) })).filter(l => l.r.s >= 1.8 && l.r.best).sort((p, q) => q.r.s - p.r.s).slice(0, 6).map(l => ({ ...l, al: .95, lab: true }));
    }
    lines.forEach(l => {
      const d = SIM[l.r.best.type], col = d.color || ink;
      const [ax, ay] = edge(l.a, l.b), [bx, by] = edge(l.b, l.a);
      lctx.globalAlpha = l.al; lctx.strokeStyle = col; lctx.fillStyle = col; lctx.lineWidth = 1.6; lctx.setLineDash(d.dash || []);
      lctx.beginPath(); lctx.moveTo(ax, ay); lctx.lineTo(bx, by); lctx.stroke(); lctx.setLineDash([]);
      [[ax, ay], [bx, by]].forEach(([x, y]) => { lctx.beginPath(); lctx.arc(x, y, 3, 0, 7); lctx.fill(); });
      lctx.globalAlpha = 1;
      if (l.lab && Math.hypot(bx - ax, by - ay) > 90) tag((ax + bx) / 2, (ay + by) / 2, nice(l.r.best.tag), col, '#fff');
    });
    function edge(a, b) {   // where the line from a's centre towards b's centre leaves a
      const [x, y, w, h] = R(a.x, a.y, a.w, a.h), [bx, by, bw, bh] = R(b.x, b.y, b.w, b.h);
      const cx = x + w / 2, cy = y + h / 2, dx = bx + bw / 2 - cx, dy = by + bh / 2 - cy;
      const k = Math.min(Math.abs((w / 2) / (dx || 1e-6)), Math.abs((h / 2) / (dy || 1e-6)), 1);
      return [cx + dx * k, cy + dy * k];
    }
    function tag(x, y, text, bg, fg) {
      lctx.font = '500 11px Karst, system-ui, sans-serif';
      const tw = lctx.measureText(text).width + 16;
      lctx.fillStyle = bg; lctx.beginPath(); lctx.roundRect(x - tw / 2, y - 10, tw, 20, 10); lctx.fill();
      lctx.fillStyle = fg; lctx.textAlign = 'center'; lctx.textBaseline = 'middle'; lctx.fillText(text, x, y + .5);
    }
  }
  // Full view's "Add to canvas": on or off the canvas Constellation shows.
  function toggleOnCon(it) {
    if (CON.pos.has(it.slug)) {
      CON.pos.delete(it.slug); CON.groups.forEach(g => { g.slugs = g.slugs.filter(x => x !== it.slug); }); CON.groups = CON.groups.filter(g => g.slugs.length >= 2); CON.edited = true;
      if (CON.id && store()) { conSig = ''; store().remove(it.slug); }
      App.toast && App.toast(`Taken off “${CON.name}”`);
    } else {
      const p = loosePlace([it], [hdrBox(), ...L.cards.filter(c => !c.ghost).map(c => ({ x: c.x, y: c.y, w: c.w, h: c.h }))], 11).get(it.slug) || [0, (Lcal || L).HH];
      CON.pos.set(it.slug, p); CON.edited = true; persistCon([it.slug]);
      App.toast && App.toast(`Added to “${CON.name}”`);
    }
    shown = ''; renderConGroups();
  }
  // A new save while Constellation shows: it lands in the middle of the view.
  let newestSeen = null;
  function noteNewSave() {
    const it = App.items()[0]; if (!it) return;
    const fresh = newestSeen && it.slug !== newestSeen && Date.now() - Date.parse(it.added_at) < 120000;
    newestSeen = it.slug;
    if (!fresh || CON.pos.has(it.slug)) return;
    CON.pos.set(it.slug, [Math.round(cam.x - COL / 2), Math.round(cam.y - hOf(it) / 2)]); CON.edited = true; persistCon([it.slug]);
  }
  function openConMenu() {
    const S = store(), unsaved = !CON.id, list = S ? S.known() : [];
    let h = unsaved
      ? `<form class="tg-save"><input type="text" maxlength="80" placeholder="${CON.edited ? 'Name this canvas' : 'Change something, then name it'}" aria-label="Canvas name"${CON.edited ? '' : ' disabled'}><button type="submit"${CON.edited ? '' : ' disabled'}>Save</button></form>`
      : `<div class="yr">Saved as you go</div>`;
    if (list.length) h += `<div class="yr">Your canvases</div>` + list.map(c => `<button type="button" role="menuitem" data-con="open" data-id="${esc(c.id)}">${esc(c.id === CON.id ? CON.name : c.name)}<span>${c.id === CON.id ? 'open' : ''}</span></button>`).join('');
    h += `<div class="yr">Start</div><button type="button" role="menuitem" data-con="fresh">This week, laid out loosely<span>${thisWeek().length}</span></button>`;
    if (CON.id && CON.id !== 'library') h += `<button type="button" role="menuitem" data-con="del">Delete “${esc(CON.name)}”<span></span></button>`;
    menu.innerHTML = h;
    const f = menu.querySelector('form.tg-save');
    if (f) f.addEventListener('submit', async ev => {
      ev.preventDefault(); const name = f.querySelector('input').value.trim(); if (!name || !S) return;
      closeMenu();
      const cards = [...CON.pos.keys()].map(toStore);
      const id = await S.saveAs(name, cards, CON.groups);
      CON = loadCon(); conSig = ''; CON.id = id; clearCards(); L = conLayout(); render();
      shown = ''; scheduleLabel(); App.toast && App.toast(`Saved as “${name}”`);
    });
    menu.classList.add('open'); label.setAttribute('aria-expanded', 'true');
    const first = menu.querySelector('input:not([disabled]), button:not([disabled])'); if (first) first.focus({ preventScroll: true });
    // the list from the server, once it answers
    if (S) S.list().then(l => { if (!menu.classList.contains('open') || VIEW !== 'con') return; const known = S.known(); if (known.length !== list.length) openConMenu(); }).catch(() => {});
  }
  async function conMenuAct(b) {
    const S = store(), a = b.dataset.con;
    if (a === 'fresh') { morphTo(() => { CON = freshCon(); L = conLayout(); }); fitCon(false, 600); shown = ''; scheduleLabel(); return; }
    if (!S) return;
    if (a === 'open') { if (b.dataset.id === CON.id) return; conSig = ''; await S.open(b.dataset.id); return; }
    if (a === 'del') { if (!confirm(`Delete “${CON.name}”? The saves stay in your library.`)) return; conSig = ''; await S.remove_(); }
  }

  function setActive(on) {
    if (on === active) return;
    active = on;
    html.classList.toggle('view-calendar', on);
    const af = document.getElementById('active-filters');
    if (!on) { closeMenu(); leaveItem(); showSugg(false); if (af && afHome) afHome.after(af); return; }
    if (!root) build();
    // applied filters sit beside the pill, top-left: they explain what is in view
    if (af) { if (!afHome) afHome = document.querySelector('.content-inner > .header'); topEl.appendChild(af); }
    measure(); placeFrame();
    if (YEAR == null) {
      YEAR = homeWeek()[0];
      layout(); renderGroups(); lastSig = itemsSig();
      updateMatch();
      if (wantView() === 'con') { VIEW = 'con'; root.classList.add('con'); layout(); renderGroups(); fitCon(true); }
      else if (L.stello) fillStello(true); else { cam.s = minS(); apply(); }
      const restored = App.openSlug && App.openSlug();
      if (!openFromURL(true) && restored) { const i = L.bySlug.get(restored); if (i != null) fillItem(i, true); }
      addEventListener('popstate', () => { if (active) openFromURL(false); });
    } else {
      relayout(false);
      // Animated switch back from Constellation.
      if (!RM && root.animate) root.animate([{ opacity: 0, transform: 'scale(.97)' }, { opacity: 1, transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.2,.8,.2,1)' });
    }
    requestAnimationFrame(gapNow);
  }
  function wantActive() { return true; }
  const wantView = () => html.classList.contains('view-con') ? 'con' : 'cal';
  function init() {
    App = window.StelloApp; if (!App) return;
    setActive(wantActive());
    new MutationObserver(() => { setActive(wantActive()); if (active && YEAR != null && wantView() !== VIEW) setView(wantView()); }).observe(html, { attributes: true, attributeFilter: ['class'] });
    document.addEventListener('stello:canvas', () => { if (active && VIEW === 'con' && !(drag && drag.card)) reloadCon(); });
    document.addEventListener('stello:canvas-focus', e => { const slug = e.detail && e.detail.slug; if (!slug) return; const go = () => { const i = L.bySlug.get(slug); if (i != null) { const c = L.cards[i]; unfill(); flyTo(c.x + c.w / 2, c.y + c.h / 2, outS(c), 700, () => glow(c)); } }; if (VIEW !== 'con') { html.classList.add('view-con'); setTimeout(go, 760); } else go(); });
    document.addEventListener('stello:results', () => { if (active) requestAnimationFrame(gapNow); clearTimeout(relayT); relayT = setTimeout(() => relayout(true), 120); });
    document.addEventListener('stello:themechange', () => { if (active && painting) render(); });
    let rz;
    const onResize = () => { clearTimeout(rz); rz = setTimeout(() => { if (!active) return; const z = zoomed; measure(); placeFrame(); if (z && z.i >= 0) { refit(); syncActs(); gapNow(); return; } clearCards(); layout(); renderGroups(); if (z) fillStello(true); else { clampCam(); apply(); } gapNow(); }, 120); };
    addEventListener('resize', onResize);
    const pc = document.getElementById('panels-container');
    if (pc && window.ResizeObserver) new ResizeObserver(onResize).observe(pc);
    setInterval(() => {   // taglines in the Stello card, one every 4 s
      if (!active) return;
      const otg = ov.querySelector('.tg-otg'); if (otg.style.display === 'none') return;
      const next = () => { tagI = (tagI + 1) % TAGS.length; otg.textContent = TAGS[tagI]; };
      if (RM) { next(); return; }
      otg.classList.add('out'); setTimeout(() => { next(); otg.classList.remove('out'); }, 400);
    }, 4000);
    window.StelloCalendar = { _debug: () => ({ L, cam, rendered: rendered.size, painting }), openItem: slug => { const i = L && L.bySlug.get(slug); if (i == null) return false; fillItem(i); return true; }, flyToItem: slug => { const i = L && L.bySlug.get(slug); if (i == null) return false; const c = L.cards[i]; unfill(); flyTo(c.x + c.w / 2, c.y + c.h / 2, outS(c), 700, () => glow(c)); return true; }, active: () => active };
  }
  if (window.StelloApp) init();
  else document.addEventListener('stello:ready', init, { once: true });
})();
