/**
 * Item changes made in the web app, with no server (folder web app, step 1, Dec 3 2026).
 *
 * Pure functions only (no I/O), loaded by the web as /lib/item-edit.js and by the tests.
 * The web used to send these to the Worker (/api/item-update, /api/capture,
 * /api/upload-image, /api/reenrich); now it changes the item here and writes its file
 * (folders.js). Rules match the old Worker routes, minus the parts that needed a server
 * (R2 uploads, AI calls).
 *
 *   applyUpdate(item, body, now)   a panel or grid edit → the item's next fields
 *   linkItem(read, opts)           a link read by the Stello engine → a new item
 *   noteItem(text, opts)           pasted text → a new note item
 *   pictureItem(picture, opts)     a pasted or dropped picture → a new item
 *   applyRead(item, read, now)     Enrich: a fresh engine read → the fields it fills in
 *   makeSlug(title)                words + 6 random hex characters (the Worker's shape)
 *   stripSections(md, headings)    drops `## Heading` sections from Markdown
 */

const parseList = (v) => {
  if (Array.isArray(v)) return v;
  if (typeof v === 'string') { try { const a = JSON.parse(v); return Array.isArray(a) ? a : []; } catch { return []; } }
  return [];
};
const parseObj = (v) => {
  if (v && typeof v === 'object' && !Array.isArray(v)) return v;
  if (typeof v === 'string') { try { const o = JSON.parse(v); return o && typeof o === 'object' ? o : {}; } catch { return {}; } }
  return {};
};
const domainOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ''); } catch { return null; } };
const randomHex = () => {
  const c = globalThis.crypto;
  const bytes = c && c.getRandomValues ? c.getRandomValues(new Uint8Array(3)) : [0, 0, 0].map(() => Math.floor(Math.random() * 256));
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
};
const newId = () => (globalThis.crypto && globalThis.crypto.randomUUID ? globalThis.crypto.randomUUID() : null);

/** Same shape as the Worker's slugs (and the Chrome extension's): words, then 6 hex characters. */
export function makeSlug(title) {
  const base = String(title || 'untitled').toLowerCase()
    .replace(/[^a-z0-9\s-]/g, '').trim().replace(/\s+/g, '-').replace(/-+/g, '-').slice(0, 50)
    .replace(/^-+|-+$/g, '');
  return `${base || 'untitled'}-${randomHex()}`;
}

/** Removes `## Heading` sections (up to the next `## `), as src/lib/markdown.js does. */
export function stripSections(md, headings) {
  if (!md) return '';
  let out = md;
  for (const h of headings) {
    const re = new RegExp(`(^|\\n)##\\s+${h.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b[\\s\\S]*?(?=\\n##\\s|$)`, 'g');
    out = out.replace(re, '');
  }
  return out.replace(/\n{3,}/g, '\n\n').trim();
}

/** Engine tags ({ category: { tag: weight } }) → the item's list form. */
export function tagList(grouped) {
  const out = [];
  for (const [category, tags] of Object.entries(grouped || {})) {
    for (const [tag, weight] of Object.entries(tags || {})) out.push({ tag, category, weight: Number(weight) || 0.5 });
  }
  return out;
}

/**
 * A panel or grid edit → the item's next fields (only the ones that change).
 * `body` takes the old /api/item-update fields: record_open, add_image_paths,
 * remove_image_paths, primary_image_path, new_image ({ path, width, height, label }: a
 * picture whose bytes the caller writes into the folder), removed_snippet_ids,
 * new_snippets, why_saved, add_intents, add_tags, dismiss_reasons, removed_tags,
 * what_works, resolve_candidates, mark_reviewed.
 */
export function applyUpdate(item, body = {}, now = new Date().toISOString()) {
  if (body.record_open === true) {
    return { open_count: (Number(item.open_count) || 0) + 1, last_opened_at: now };
  }
  const candidates = parseObj(item.enrichment_candidates);
  let images = parseList(item.images).slice();
  let snippets = parseList(item.snippets).slice();
  let tags = parseList(item.tags).slice();
  const ogPath = item.og_image_path || item.image_path || null;
  if (images.length === 0 && ogPath) images.push({ path: ogPath, source: 'og', is_primary: true });

  const candidateFor = (path) => (Array.isArray(candidates.images)
    ? candidates.images.find((c) => c.path === path || c.url === path) : null);
  const fromCandidate = (path, primary) => {
    const c = candidateFor(path);
    return {
      path, label: (c && c.label) || null, source: c ? (c.source || 'extracted') : 'extracted',
      is_primary: primary, width: (c && c.width) || null, height: (c && c.height) || null,
    };
  };

  if (body.new_image && body.new_image.path) {
    const n = body.new_image;
    images.push({
      path: n.path, label: n.label || null, source: 'manual', is_primary: images.length === 0,
      width: n.width || null, height: n.height || null,
    });
  }
  if (Array.isArray(body.add_image_paths)) {
    const have = new Set(images.map((i) => i.path));
    for (const path of body.add_image_paths) {
      if (!path || have.has(path)) continue;
      images.push(fromCandidate(path, images.length === 0));
      have.add(path);
    }
  }
  if (Array.isArray(body.remove_image_paths) && body.remove_image_paths.length) {
    const drop = new Set(body.remove_image_paths);
    images = images.filter((i) => !drop.has(i.path));
    if (images.length && !images.some((i) => i.is_primary)) images[0] = { ...images[0], is_primary: true };
  }
  if (body.primary_image_path) {
    const want = body.primary_image_path;
    if (images.some((i) => i.path === want)) images = images.map((i) => ({ ...i, is_primary: i.path === want }));
    else images = [...images.map((i) => ({ ...i, is_primary: false })), fromCandidate(want, true)];
  }

  if (Array.isArray(body.removed_snippet_ids) && body.removed_snippet_ids.length) {
    const drop = new Set(body.removed_snippet_ids.map(Number));
    snippets = snippets.filter((_, i) => !drop.has(i));
  }
  if (Array.isArray(body.new_snippets)) {
    for (const text of body.new_snippets) {
      const clean = String(text || '').trim();
      if (!clean || snippets.some((s) => s.text === clean)) continue;
      const picked = Array.isArray(candidates.snippets) && candidates.snippets.includes(clean);
      snippets.push({ text: clean, source: picked ? 'extracted' : 'manual', added_at: now });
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
  const dropReason = (r) => {
    if (!reasons) return;
    const key = String(r || '').toLowerCase();
    reasons = reasons.filter((x) => String(x).toLowerCase() !== key);
  };
  const hasTag = (name) => tags.some((t) => String(t.tag).toLowerCase() === name.toLowerCase());
  if (Array.isArray(body.add_intents)) {
    for (const raw of body.add_intents) {
      const name = String(raw || '').trim();
      if (!name) continue;
      if (!hasTag(name)) tags.push({ tag: name, category: 'intent', weight: 0.9, source: 'manual' });
      dropReason(name);
    }
  }
  if (Array.isArray(body.add_tags)) {
    for (const raw of body.add_tags) {
      const name = String((raw && raw.tag) || '').trim().slice(0, 80);
      const category = String((raw && raw.category) || 'subject').trim().toLowerCase() || 'subject';
      if (name && !hasTag(name)) tags.push({ tag: name, category, weight: 0.9, source: 'manual' });
    }
  }
  if (Array.isArray(body.dismiss_reasons)) body.dismiss_reasons.forEach(dropReason);
  if (Array.isArray(body.removed_tags) && body.removed_tags.length) {
    const drop = new Set(body.removed_tags.map((t) => `${t && t.category}:${t && t.tag}`));
    tags = tags.filter((t) => !drop.has(`${t.category}:${t.tag}`));
  }

  // Key Snippets and What Makes It Work are rewritten only when they change.
  const whatWorks = typeof body.what_works === 'string';
  const rewrite = Array.isArray(body.removed_snippet_ids) || Array.isArray(body.new_snippets) || whatWorks;
  let md = item.body_markdown || '';
  if (rewrite) {
    md = stripSections(md, whatWorks ? ['Key Snippets', 'What Makes It Work'] : ['Key Snippets']);
    if (snippets.length) md = md.replace(/\s+$/, '') + `\n\n## Key Snippets\n${snippets.map((s) => `> ${s.text}`).join('\n\n')}`;
    if (whatWorks && body.what_works.trim()) md = md.replace(/\s+$/, '') + `\n\n## What Makes It Work\n${body.what_works.trim()}`;
  }

  let next = candidates;
  if (Array.isArray(candidates.images) && Array.isArray(body.add_image_paths) && body.add_image_paths.length) {
    const promoted = new Set(body.add_image_paths);
    next = { ...next, images: candidates.images.filter((c) => !promoted.has(c.path || c.url)) };
  }
  if (Array.isArray(candidates.snippets) && Array.isArray(body.new_snippets) && body.new_snippets.length) {
    const added = new Set(body.new_snippets.map((t) => String(t).trim()));
    next = { ...next, snippets: (next.snippets || candidates.snippets).filter((s) => !added.has(s)) };
  }
  if (reasons && (Array.isArray(body.add_intents) || Array.isArray(body.dismiss_reasons))) next = { ...next, reasons };
  if (body.resolve_candidates) next = {};

  const primary = images.find((i) => i.is_primary);
  const out = {
    images, snippets, tags, body_markdown: md,
    og_image_path: primary ? primary.path : ((images[0] && images[0].path) || null),
    enrichment_candidates: next,
    updated_at: now,
  };
  const lastDismissed = Array.isArray(body.dismiss_reasons) && reasons && reasons.length === 0;
  if (Array.isArray(body.why_saved) || body.mark_reviewed === true || lastDismissed) out.needs_review = false;
  return out;
}

/** The fields every new item starts with. */
function base(fields, now) {
  return {
    id: newId(), slug: makeSlug(fields.title), source_url: null, domain: null, summary: '',
    body_markdown: '', kind: 'link', metadata: null, tags: [], images: [], snippets: [],
    status: 'active', needs_review: true, added_at: now, updated_at: now, ...fields,
  };
}

/**
 * A link read by the Stello engine (`StelloEngine.read`: a folder-v2 header) → a new item,
 * the same shape the Chrome extension saves. `read` may be null (the page couldn't be read):
 * the item keeps its address and the title given. `picture` = the stored path of a picture
 * whose bytes the caller has (or null: the item is saved without one).
 */
export function linkItem(read, { url, title, picture = null, now = new Date().toISOString() } = {}) {
  const r = read || {};
  const name = String(r.title || title || domainOf(url) || 'Untitled').replace(/"/g, "'");
  const summary = String(r.summary || '');
  const sorted = !!(r.kind && r.kind !== 'link');
  return base({
    title: name,
    source_url: r.url || url,
    domain: r.site || domainOf(r.url || url),
    summary: summary.slice(0, 200),
    body_markdown: summary ? `## Summary\n${summary}` : '',
    kind: sorted ? r.kind : 'link',
    metadata: sorted && r.meta ? r.meta : null,
    tags: tagList(r.tags),
    images: picture ? [{ path: picture.path, source: picture.source || 'og', is_primary: true, width: picture.width || null, height: picture.height || null }] : [],
    status: r.status === 'gone' ? 'gone' : 'active',
  }, now);
}

/**
 * Pasted or dropped text → a note item, as the Worker made it: title = the dropped file's
 * name, else the first five words. A dropped file keeps its text whole as the body; a pasted
 * note keeps it under ## Summary (whole: the Worker cut it at 200 characters).
 */
export function noteItem(text, { title, now = new Date().toISOString() } = {}) {
  const content = String(text || '').trim();
  const given = String(title || '').trim().slice(0, 120);
  const name = given || content.split(/\s+/).slice(0, 5).join(' ') || 'Note';
  return base({
    title: name, summary: content.slice(0, 200),
    body_markdown: given ? content : `## Summary\n${content}`,
    kind: null,
  }, now);
}

/** A pasted or dropped picture → an item whose cover it is, as the Worker made it. */
export function pictureItem(picture, { title, now = new Date().toISOString() } = {}) {
  const given = String(title || '').trim().slice(0, 120);
  const day = new Date(now).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
  const origin = given ? 'Image dropped from a file' : 'Image pasted from clipboard';
  return base({
    title: given || `Image upload — ${day}`,
    summary: origin,
    body_markdown: `## Summary\n${origin}`,
    kind: null,
    tags: [{ tag: 'image-upload', category: 'format', weight: 0.4 }],
    images: [{ path: picture.path, source: 'og', is_primary: true, width: picture.width || null, height: picture.height || null }],
    og_image_path: picture.path,
  }, now);
}

/**
 * Enrich: a fresh engine read → the fields it fills in, as the Worker's Enrich did (minus the
 * AI steps). Titles, tags and summaries the item has stay; a plain link takes the read's kind
 * and details; a missing summary, site or cover is filled; tags the read adds are appended.
 * `picture` as in linkItem. Returns null when the read adds nothing.
 */
export function applyRead(item, read, { picture = null, now = new Date().toISOString() } = {}) {
  if (!read) return null;
  const out = {};
  const sorted = read.kind && read.kind !== 'link';
  if (sorted && (!item.kind || item.kind === 'link' || item.kind === read.kind)) {
    if (item.kind !== read.kind) out.kind = read.kind;
    if (read.meta) out.metadata = { ...parseObj(item.metadata), ...read.meta };
  }
  if (!item.summary && read.summary) {
    out.summary = String(read.summary).slice(0, 200);
    if (!item.body_markdown) out.body_markdown = `## Summary\n${read.summary}`;
  }
  if (!item.domain && read.site) out.domain = read.site;
  const tags = parseList(item.tags);
  const have = new Set(tags.map((t) => `${t.category}:${String(t.tag).toLowerCase()}`));
  const added = tagList(read.tags).filter((t) => !have.has(`${t.category}:${String(t.tag).toLowerCase()}`));
  if (added.length) out.tags = [...tags, ...added];
  const images = parseList(item.images);
  if (picture && !images.length && !item.og_image_path && !item.image_path) {
    out.images = [{ path: picture.path, source: picture.source || 'og', is_primary: true, width: picture.width || null, height: picture.height || null }];
    out.og_image_path = picture.path;
  }
  if (!Object.keys(out).length) return null;
  out.analyzed_at = now;
  out.updated_at = now;
  return out;
}
