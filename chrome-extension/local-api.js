/* Stello — the Chrome extension's stand-in for the server (no Worker, no account).
 *
 * The extension page loads this in place of auth-client.js. It gives app.js the same
 * `window.Stello` it gets on the website, but every /api/* call is answered here, in the
 * page: the folders are the whole library (folders.js reads and writes them), so the
 * calls only need to build or change an item and hand it back. app.js then writes the
 * item's file, as it does after a server reply.
 *
 *   capture (link, note), upload-image, capture-bulk + batch-status   new items
 *   item-update, item-delete, reenrich, item                          edits (Enrich = read the page again)
 *   me/profile                                                        kept on this browser
 *   item-slugs, sync/push, config                                     nothing to do without a server
 *
 * Links are read with the Stello engine (StelloEngine.read, the same readers the Apple
 * apps run), which fetches pages and pictures directly: the extension may read any site.
 * New pictures (a dropped photo, an added picture) are served at /local-media/<id> until
 * folders.js copies them into the folder's media/ folder.
 */
(function () {
  'use strict';

  window.STELLO_LOCAL = true;

  // ------------------------------------------------------------------ helpers

  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  const parse = (v, fallback) => {
    if (v == null) return fallback;
    if (typeof v === 'string') { try { return JSON.parse(v); } catch { return fallback; } }
    return v;
  };
  const app = () => window.StelloApp || null;
  const now = () => new Date().toISOString();

  /** Same as the Worker's normalizeUrl (src/lib/common.js), for the "already saved" check. */
  function sameUrlKey(url) {
    return String(url || '').replace(/\/+$/, '').replace(/\?.*$/, '').replace(/#.*$/, '')
      .replace('http://', 'https://').replace('www.', '').toLowerCase();
  }
  function domainOf(url) {
    try { return new URL(url).hostname.replace(/^www\./, ''); } catch { return null; }
  }
  /** Same shape as the Worker's generateSlug: words, then 6 random hex characters. */
  function makeSlug(title) {
    const base = String(title || 'untitled').toLowerCase()
      .replace(/[^a-z0-9\s-]/g, '').replace(/\s+/g, '-').replace(/-+/g, '-').slice(0, 50);
    const hex = [...crypto.getRandomValues(new Uint8Array(3))].map((b) => b.toString(16).padStart(2, '0')).join('');
    return `${base}-${hex}`;
  }
  /** Same as src/lib/markdown.js stripSections. */
  function stripSections(md, headings) {
    if (!md) return '';
    let out = md;
    for (const h of headings) {
      const re = new RegExp(`(^|\\n)##\\s+${h.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b[\\s\\S]*?(?=\\n##\\s|$)`, 'g');
      out = out.replace(re, '');
    }
    return out.replace(/\n{3,}/g, '\n\n').trim();
  }
  function libraryItems() {
    const a = app();
    try { return a ? a.items() : []; } catch { return []; }
  }

  // ------------------------------------------------------------------ new pictures

  // Pictures made in this page, until folders.js has copied them into the folder.
  const media = new Map();   // '/local-media/<id>.<ext>' → Blob
  const realFetch = window.fetch.bind(window);
  window.fetch = function (input, init) {
    try {
      const u = new URL(typeof input === 'string' ? input : input.url, location.href);
      if (u.origin === location.origin && u.pathname.startsWith('/local-media/')) {
        const blob = media.get(u.pathname);
        return Promise.resolve(blob ? new Response(blob, { headers: { 'Content-Type': blob.type } }) : new Response(null, { status: 404 }));
      }
    } catch { /* not a URL we answer */ }
    return realFetch(input, init);
  };

  /** A picture as WebP, at most 2400 px wide (the Worker's ensureWebp). Falls back to the original. */
  async function toWebp(blob, maxWidth = 2400) {
    try {
      const bmp = await createImageBitmap(blob);
      const scale = Math.min(1, maxWidth / bmp.width);
      const w = Math.max(1, Math.round(bmp.width * scale)), h = Math.max(1, Math.round(bmp.height * scale));
      const canvas = new OffscreenCanvas(w, h);
      canvas.getContext('2d').drawImage(bmp, 0, 0, w, h);
      bmp.close && bmp.close();
      const out = await canvas.convertToBlob({ type: 'image/webp', quality: 0.86 });
      return { blob: out, ext: 'webp', width: w, height: h };
    } catch {
      const ext = (String(blob.type).split('/')[1] || 'jpg').replace('jpeg', 'jpg').replace(/\+.*$/, '');
      return { blob, ext, width: null, height: null };
    }
  }
  async function keepPicture(blob, source, label) {
    const pic = await toWebp(blob);
    const path = `/local-media/${crypto.randomUUID()}.${pic.ext}`;
    media.set(path, pic.blob);
    return { path, label: label || null, source, is_primary: false, width: pic.width, height: pic.height };
  }

  // ------------------------------------------------------------------ reading a link

  /** Fallback when the engine bundle is missing: the page's title, description and picture. */
  async function readBasic(url) {
    const res = await realFetch(url, { redirect: 'follow' });
    const html = await res.text();
    const doc = new DOMParser().parseFromString(html, 'text/html');
    const meta = (k) => doc.querySelector(`meta[property="${k}"], meta[name="${k}"]`)?.getAttribute('content') || null;
    const img = meta('og:image');
    let imgUrl = null;
    try { imgUrl = img ? new URL(img, res.url || url).href : null; } catch { imgUrl = null; }
    return {
      url, kind: 'link', title: meta('og:title') || doc.title || null, site: domainOf(url),
      summary: meta('og:description') || meta('description'), status: res.status === 404 || res.status === 410 ? 'gone' : 'active',
      tags: {}, meta: null, images: imgUrl ? [{ url: imgUrl, source: 'og', is_primary: true }] : [],
    };
  }
  async function readLink(url) {
    const E = window.StelloEngine;
    if (E && typeof E.read === 'function') return E.read({ url });
    return readBasic(url);
  }
  /** Engine tags ({ category: { tag: weight } }) → the item's list form. */
  function tagList(grouped) {
    const out = [];
    for (const [category, tags] of Object.entries(grouped || {})) {
      for (const [tag, weight] of Object.entries(tags || {})) out.push({ tag, category, weight: Number(weight) || 0.5 });
    }
    return out;
  }
  /** A link's item fields from one read (same fields the Worker's capture + sort set). */
  function fieldsFromRead(r, url) {
    const title = String(r.title || domainOf(url) || 'Untitled').replace(/"/g, "'");
    const summary = String(r.summary || '');
    const images = (r.images || []).filter((i) => i && i.url).slice(0, 1)
      .map((i) => ({ path: String(i.url).replace(/&amp;/g, '&'), source: i.source || 'og', is_primary: true, width: null, height: null }));
    return {
      title,
      domain: r.site || domainOf(url),
      summary: summary.slice(0, 200),
      body_markdown: `## Summary\n${summary}`,
      kind: r.kind || 'link',
      metadata: r.kind && r.kind !== 'link' && r.meta ? r.meta : null,
      tags: tagList(r.tags),
      images,
      og_image_path: images[0] ? images[0].path : null,
      status: r.status === 'gone' ? 'gone' : 'active',
    };
  }

  // ------------------------------------------------------------------ new items

  function newItem(fields) {
    const t = now();
    const item = {
      id: crypto.randomUUID(),
      slug: makeSlug(fields.title),
      source_url: null, domain: null, author: null, summary: '', body_markdown: '',
      kind: 'link', metadata: null, images: [], snippets: [], tags: [], og_image_path: null,
      status: 'active', location: null, needs_review: true,
      added_at: t, updated_at: t, enrichment_status: 'candidates_done', enrichment_candidates: {},
      ...fields,
    };
    item.has_image = !!item.og_image_path;
    return item;
  }

  async function captureUrl(url) {
    const key = sameUrlKey(url);
    const dup = libraryItems().find((i) => i.source_url && sameUrlKey(i.source_url) === key);
    if (dup) return { status: 409, body: { error: 'Duplicate item', existing: { slug: dup.slug, title: dup.title, source_url: dup.source_url } } };
    let r;
    try { r = await readLink(url); } catch { r = { url, kind: 'link', title: null, site: domainOf(url), tags: {}, images: [] }; }
    const item = newItem({ ...fieldsFromRead(r, url), source_url: url });
    return { status: 201, body: item };
  }

  function captureText(content, fileTitle) {
    const words = content.trim().split(/\s+/);
    const given = typeof fileTitle === 'string' ? fileTitle.trim().slice(0, 120) : '';
    const title = given || words.slice(0, 5).join(' ');
    const summary = content.slice(0, 200);
    let tags = [];
    try { if (window.StelloEngine && window.StelloEngine.ruleTags) tags = window.StelloEngine.ruleTags({ title, description: content }); } catch { tags = []; }
    return newItem({ title, summary, body_markdown: given ? content : `## Summary\n${summary}`, tags });
  }

  /** A dropped or chosen photo, with the Worker's fields (src/routes/upload-image.js). */
  async function captureImage(blob, title) {
    const img = await keepPicture(blob, 'og');
    img.is_primary = true;
    const given = String(title || '').trim().slice(0, 120);
    const name = given || `Image upload \u2014 ${new Date().toLocaleDateString('en-US', { month: 'short', day: 'numeric' })}`;
    const origin = given ? 'Image dropped from a file' : 'Image pasted from clipboard';
    return newItem({
      title: name, summary: origin, body_markdown: `## Summary\n${origin}`,
      images: [img], og_image_path: img.path, tags: [{ tag: 'image-upload', category: 'format', weight: 0.4 }],
    });
  }

  // Bulk saves: the Worker's batch shape, worked through here a few at a time.
  const batches = new Map();
  function startBatch(urls) {
    const id = crypto.randomUUID();
    const b = { id, status: 'processing', total: urls.length, completed: 0, failed: 0, results: [] };
    batches.set(id, b);
    let next = 0;
    const seen = new Set();
    const worker = async () => {
      while (next < urls.length) {
        const index = next++;
        const url = urls[index];
        try {
          const key = sameUrlKey(url);
          const out = seen.has(key) ? { status: 409, body: {} } : await captureUrl(url);
          seen.add(key);
          if (out.status === 201) { b.completed++; b.results.push({ index, url, item: out.body }); }
          else b.results.push({ index, url, item: { is_duplicate: true } });
        } catch (err) {
          b.failed++;
          b.results.push({ index, url, error: String((err && err.message) || err) });
        }
      }
    };
    Promise.all([worker(), worker(), worker()]).then(() => { b.status = 'completed'; });
    return b;
  }

  // ------------------------------------------------------------------ edits

  /** The Worker's item-update (src/routes/item-update.js), on the app's copy of the item. */
  async function itemUpdate(body) {
    const item = app() && app().item(body.slug);
    if (!item) return json(404, { error: 'Item not found' });
    const slug = item.slug;

    if (body.record_open === true) {
      return json(200, { slug, open_count: (Number(item.open_count) || 0) + 1, last_opened_at: now() });
    }

    const candidates = parse(item.enrichment_candidates, {}) || {};
    let images = parse(item.images, []).slice();
    let snippets = parse(item.snippets, []).slice();
    let tags = parse(item.tags, []).slice();
    if (images.length === 0 && item.og_image_path) images.push({ path: item.og_image_path, source: 'og', is_primary: true });

    if (body.manual_image_upload && body.manual_image_upload.base64) {
      try {
        const m = body.manual_image_upload;
        const bytes = Uint8Array.from(atob(m.base64), (c) => c.charCodeAt(0));
        const img = await keepPicture(new Blob([bytes], { type: m.mime || 'image/jpeg' }), 'manual', m.label);
        img.is_primary = images.length === 0;
        images.push(img);
      } catch (err) { console.warn('[local] picture not added', err); }
    }
    if (Array.isArray(body.add_image_paths)) {
      const have = new Set(images.map((i) => i.path));
      for (const path of body.add_image_paths) {
        if (!path || have.has(path)) continue;
        const c = Array.isArray(candidates.images) ? candidates.images.find((x) => x.path === path || x.url === path) : null;
        images.push({ path, label: (c && c.label) || null, source: c ? (c.source || 'extracted') : 'extracted', is_primary: images.length === 0, width: (c && c.width) || null, height: (c && c.height) || null });
        have.add(path);
      }
    }
    if (Array.isArray(body.remove_image_paths) && body.remove_image_paths.length) {
      const drop = new Set(body.remove_image_paths);
      images = images.filter((i) => !drop.has(i.path));
      if (!images.some((i) => i.is_primary) && images.length) images[0].is_primary = true;
    }
    if (body.primary_image_path) {
      let found = false;
      images = images.map((i) => { const match = i.path === body.primary_image_path; if (match) found = true; return { ...i, is_primary: match }; });
      if (!found) {
        const c = Array.isArray(candidates.images) ? candidates.images.find((x) => x.path === body.primary_image_path || x.url === body.primary_image_path) : null;
        images.push({ path: body.primary_image_path, label: (c && c.label) || null, source: c ? (c.source || 'extracted') : 'extracted', is_primary: true, width: (c && c.width) || null, height: (c && c.height) || null });
      }
    }
    if (Array.isArray(body.removed_snippet_ids) && body.removed_snippet_ids.length) {
      const drop = new Set(body.removed_snippet_ids.map(Number));
      snippets = snippets.filter((_, i) => !drop.has(i));
    }
    if (Array.isArray(body.new_snippets)) {
      for (const text of body.new_snippets) {
        const clean = String(text || '').trim();
        if (!clean || snippets.some((s) => s.text === clean)) continue;
        const fromCandidate = Array.isArray(candidates.snippets) && candidates.snippets.includes(clean);
        snippets.push({ text: clean, source: fromCandidate ? 'extracted' : 'manual', added_at: now() });
      }
    }
    if (Array.isArray(body.why_saved)) {
      const had = new Set(tags.filter((t) => t.category === 'intent').map((t) => t.tag));
      tags = tags.filter((t) => t.category !== 'intent' || body.why_saved.includes(t.tag));
      for (const raw of body.why_saved) {
        const reason = String(raw || '').toLowerCase().trim().replace(/\s+/g, '-');
        if (!reason || had.has(reason)) continue;
        tags.push({ tag: reason, category: 'intent', weight: 0.9 });
        had.add(reason);
      }
    }
    let reasons = Array.isArray(candidates.reasons) ? candidates.reasons.slice() : null;
    const dropReason = (r) => { if (reasons) { const k = String(r || '').toLowerCase(); reasons = reasons.filter((x) => String(x).toLowerCase() !== k); } };
    if (Array.isArray(body.add_intents)) {
      for (const raw of body.add_intents) {
        const name = String(raw || '').trim();
        if (!name) continue;
        if (!tags.some((t) => String(t.tag).toLowerCase() === name.toLowerCase())) tags.push({ tag: name, category: 'intent', weight: 0.9, source: 'manual' });
        dropReason(name);
      }
    }
    if (Array.isArray(body.add_tags)) {
      for (const raw of body.add_tags) {
        const name = String((raw && raw.tag) || '').trim().slice(0, 80);
        const category = String((raw && raw.category) || 'subject').trim().toLowerCase() || 'subject';
        if (name && !tags.some((t) => String(t.tag).toLowerCase() === name.toLowerCase())) tags.push({ tag: name, category, weight: 0.9, source: 'manual' });
      }
    }
    if (Array.isArray(body.dismiss_reasons)) body.dismiss_reasons.forEach(dropReason);
    if (Array.isArray(body.removed_tags) && body.removed_tags.length) {
      const drop = new Set(body.removed_tags.map((t) => `${t && t.category}:${t && t.tag}`));
      tags = tags.filter((t) => !drop.has(`${t.category}:${t.tag}`));
    }

    const rewriteBody = Array.isArray(body.removed_snippet_ids) || Array.isArray(body.new_snippets) || typeof body.what_works === 'string';
    let bodyMarkdown = !rewriteBody ? (item.body_markdown || '') : stripSections(item.body_markdown || '',
      typeof body.what_works === 'string' ? ['Key Snippets', 'What Makes It Work'] : ['Key Snippets']);
    if (rewriteBody && snippets.length) bodyMarkdown = bodyMarkdown.replace(/\s+$/, '') + `\n\n## Key Snippets\n${snippets.map((s) => `> ${s.text}`).join('\n\n')}`;
    if (typeof body.what_works === 'string' && body.what_works.trim()) bodyMarkdown = bodyMarkdown.replace(/\s+$/, '') + `\n\n## What Makes It Work\n${body.what_works.trim()}`;

    const primary = images.find((i) => i.is_primary);
    const ogImagePath = primary ? primary.path : (images[0] ? images[0].path : null);

    let next = candidates;
    if (Array.isArray(candidates.images) && Array.isArray(body.add_image_paths) && body.add_image_paths.length) {
      const promoted = new Set(body.add_image_paths);
      next = { ...candidates, images: candidates.images.filter((c) => !promoted.has(c.path || c.url)) };
    }
    if (Array.isArray(candidates.snippets) && Array.isArray(body.new_snippets) && body.new_snippets.length) {
      const added = new Set(body.new_snippets.map((t) => String(t).trim()));
      next = { ...next, snippets: (next.snippets || candidates.snippets).filter((s) => !added.has(s)) };
    }
    if (reasons && (Array.isArray(body.add_intents) || Array.isArray(body.dismiss_reasons))) next = { ...next, reasons };
    if (body.resolve_candidates) next = {};

    let needsReview = item.needs_review;
    const lastDismissed = Array.isArray(body.dismiss_reasons) && reasons && reasons.length === 0;
    if (Array.isArray(body.why_saved) || body.mark_reviewed === true || lastDismissed) needsReview = false;

    return json(200, {
      slug, images, snippets, tags, og_image_path: ogImagePath, body_markdown: bodyMarkdown,
      enrichment_candidates: next, needs_review: needsReview, updated_at: now(),
    });
  }

  // Enrich: read the item's page again and fill in what the readers find. The app polls
  // /api/item while it runs; the new copy is handed over once, then the app's own copy rules.
  const fresh = new Map();   // slug → the re-read item, until the app has picked it up
  async function reenrich(slug) {
    const item = app() && app().item(slug);
    if (!item) return json(404, { error: 'Item not found' });
    if (!item.source_url) return json(400, { error: 'This item has no link to read' });
    (async () => {
      try {
        const f = fieldsFromRead(await readLink(item.source_url), item.source_url);
        const have = new Set(parse(item.tags, []).map((t) => `${t.category}:${String(t.tag).toLowerCase()}`));
        const tags = parse(item.tags, []).concat(f.tags.filter((t) => !have.has(`${t.category}:${String(t.tag).toLowerCase()}`)));
        const images = parse(item.images, []);
        const out = {
          ...item,
          kind: f.kind !== 'link' ? f.kind : item.kind,
          metadata: f.kind !== 'link' && f.metadata ? f.metadata : item.metadata,
          title: item.title || f.title,
          summary: item.summary || f.summary,
          domain: item.domain || f.domain,
          status: f.status,
          tags,
          images: images.length ? images : f.images,
          og_image_path: item.og_image_path || f.og_image_path,
          enrichment_status: 'candidates_done',
          updated_at: now(),
        };
        fresh.set(slug, out);
      } catch (err) {
        fresh.set(slug, { ...item, enrichment_status: 'error' });
        console.warn('[local] enrich failed', slug, err);
      }
    })();
    return json(202, { ok: true });
  }
  function getItem(slug) {
    if (fresh.has(slug)) { const out = fresh.get(slug); fresh.delete(slug); return json(200, { item: out }); }
    const item = app() && app().item(slug);
    if (!item) return json(404, { error: 'Item not found' });
    return json(200, { item: { ...item, enrichment_status: 'candidates_done' } });
  }
  // An Enrich still running keeps the poll going.
  function getItemWhileEnriching(slug) {
    if (pending.has(slug) && !fresh.has(slug)) {
      const item = app() && app().item(slug);
      return json(200, { item: { ...item, enrichment_status: 'processing' } });
    }
    pending.delete(slug);
    return getItem(slug);
  }
  const pending = new Set();

  // ------------------------------------------------------------------ profile

  const PROFILE_KEY = 'stello.profile';
  function loadProfile() {
    try { return { name: '', designation: '', avatar_path: null, ...(JSON.parse(localStorage.getItem(PROFILE_KEY)) || {}) }; } catch { return { name: '', designation: '', avatar_path: null }; }
  }
  function saveProfile(p) { try { localStorage.setItem(PROFILE_KEY, JSON.stringify(p)); } catch { /* full */ } return p; }
  /** A profile photo, kept on this browser as a small picture (256 px). */
  async function avatarUrl(blob) {
    const bmp = await createImageBitmap(blob);
    const side = Math.min(bmp.width, bmp.height);
    const canvas = new OffscreenCanvas(256, 256);
    canvas.getContext('2d').drawImage(bmp, (bmp.width - side) / 2, (bmp.height - side) / 2, side, side, 0, 0, 256, 256);
    const out = await canvas.convertToBlob({ type: 'image/webp', quality: 0.85 });
    return new Promise((resolve) => { const r = new FileReader(); r.onload = () => resolve(r.result); r.readAsDataURL(out); });
  }

  // ------------------------------------------------------------------ router

  async function readBody(opts) {
    const b = opts && opts.body;
    if (b == null) return null;
    if (typeof b === 'string') { try { return JSON.parse(b); } catch { return b; } }
    return b;
  }

  async function apiFetch(url, opts = {}) {
    const u = new URL(url, location.href);
    const method = String(opts.method || 'GET').toUpperCase();
    const p = u.pathname;
    try {
      switch (p) {
        case '/api/capture': {
          const { type, content, title } = (await readBody(opts)) || {};
          if (!type || !content) return json(400, { error: 'Missing type or content' });
          if (type === 'url') { const out = await captureUrl(content); return json(out.status, out.body); }
          if (type === 'text') return json(201, captureText(content, title));
          return json(400, { error: 'Unknown type: ' + type });
        }
        case '/api/upload-image': {
          const b = opts.body;
          const type = (opts.headers && (opts.headers['Content-Type'] || opts.headers['content-type'])) || 'image/jpeg';
          const blob = b instanceof Blob ? b : new Blob([b], { type });
          return json(201, await captureImage(blob, u.searchParams.get('title')));
        }
        case '/api/capture-bulk': {
          const { urls } = (await readBody(opts)) || {};
          if (!Array.isArray(urls) || !urls.length) return json(400, { error: 'No links' });
          const b = startBatch(urls);
          return json(200, { batchId: b.id, completed: 0, status: b.status });
        }
        case '/api/batch-status': {
          const b = batches.get(u.searchParams.get('id'));
          if (!b) return json(404, { error: 'Batch not found' });
          return json(200, { batchId: b.id, status: b.status, total: b.total, completed: b.completed, failed: b.failed, results: b.results.slice() });
        }
        case '/api/item-update': return itemUpdate((await readBody(opts)) || {});
        case '/api/item-delete': return json(200, { ok: true });   // app.js moves the files to .trash/
        case '/api/reenrich': {
          const { slug } = (await readBody(opts)) || {};
          const res = await reenrich(slug);
          if (res.ok) pending.add(slug);
          return res;
        }
        case '/api/item': return getItemWhileEnriching(u.searchParams.get('slug'));
        case '/api/me/profile': {
          if (method === 'GET') return json(200, loadProfile());
          if (method === 'PUT') { const patch = (await readBody(opts)) || {}; const p = loadProfile(); for (const k of ['name', 'designation']) if (typeof patch[k] === 'string') p[k] = patch[k].slice(0, 80); return json(200, saveProfile(p)); }
          if (method === 'POST') { const p = loadProfile(); p.avatar_path = await avatarUrl(opts.body); return json(200, saveProfile(p)); }
          if (method === 'DELETE') { const p = loadProfile(); p.avatar_path = null; return json(200, saveProfile(p)); }
          return json(405, { error: 'Method not allowed' });
        }
        case '/api/sync/push': return json(200, { ok: true, applied: 0 });   // nothing to send: the folder is the library
        case '/api/item-slugs': return json(404, { error: 'No server' });      // slugs stay as this browser has them
        case '/api/config': return json(200, { active_profile: null, profiles: {} });
        default: return json(404, { error: 'Not available in the Chrome extension' });
      }
    } catch (err) {
      console.warn('[local]', p, err);
      return json(500, { error: String((err && err.message) || err) });
    }
  }

  async function apiGet(url) {
    const res = await apiFetch(url);
    if (!res.ok) return null;
    return res.json().catch(() => null);
  }

  const session = { user: { id: 'local', email: null, display_name: null }, identities: [], has_password: false };
  window.Stello = {
    getSession: async () => session,
    getUserId: () => 'local',
    isSessionFromCache: () => false,
    getDisplayName: async () => loadProfile().name || null,
    requireAuth: async () => session,
    apiFetch,
    apiGet,
    getAuthConfig: async () => ({ apple: false }),
    signInWithApple: () => {},
    signOut: async () => {},
    checkForUpdate: async () => null,
    initAuthListener: () => {},
  };
})();
