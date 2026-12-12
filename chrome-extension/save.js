/**
 * Save to Senapso: one link → one item file in the Senapso folder, the same open file the
 * Senapso apps write (src/lib/folder-write.js). The page is read and sorted into its kind with
 * the Senapso engine (SenapsoEngine, the shared bundle the Apple apps run too); its picture is
 * copied into media/. People and places it names are matched to the folder's own files.
 * The Senapso apps pick the file up from the folder.
 */
import { itemFile } from './lib/folder-write.js';
import { normaliseUrl, itemPathV2 } from './lib/folder-v2.js';

const domainOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ''); } catch { return null; } };

/** Same shape as the Worker's slugs: words, then 6 random hex characters. */
function makeSlug(title) {
  const base = String(title || 'untitled').toLowerCase()
    .replace(/[^a-z0-9\s-]/g, '').replace(/\s+/g, '-').replace(/-+/g, '-').slice(0, 50);
  const hex = [...crypto.getRandomValues(new Uint8Array(3))].map((b) => b.toString(16).padStart(2, '0')).join('');
  return `${base}-${hex}`;
}

/** Engine tags ({ category: { tag: weight } }) → the item's list form. */
function tagList(grouped) {
  const out = [];
  for (const [category, tags] of Object.entries(grouped || {})) {
    for (const [tag, weight] of Object.entries(tags || {})) out.push({ tag, category, weight: Number(weight) || 0.5 });
  }
  return out;
}

async function readLink(url, title) {
  const E = globalThis.SenapsoEngine;
  if (E && typeof E.read === 'function') {
    try { return await E.read({ url }); } catch (err) { console.warn('[senapso] read failed', err); }
  }
  return { url, kind: 'link', title: title || null, site: domainOf(url), summary: null, tags: {}, images: [] };
}

// ------------------------------------------------------------------ folder helpers

async function dirAt(root, path, create) {
  let d = root;
  for (const seg of String(path || '').split('/').filter(Boolean)) d = await d.getDirectoryHandle(seg, { create });
  return d;
}
async function names(root, path) {
  const out = [];
  try { for await (const [name] of (await dirAt(root, path, false)).entries()) out.push(name); } catch { /* no such folder yet */ }
  return out;
}
async function exists(root, path) {
  const i = path.lastIndexOf('/');
  try { await (await dirAt(root, path.slice(0, i), false)).getFileHandle(path.slice(i + 1)); return true; } catch { return false; }
}
async function write(root, path, data) {
  const i = path.lastIndexOf('/');
  const fh = await (await dirAt(root, path.slice(0, i), true)).getFileHandle(path.slice(i + 1), { create: true });
  const w = await fh.createWritable();
  await w.write(data);
  await w.close();
}

/** id, name, kind and aliases from a people/ or places/ file's header. */
function entityFrom(text) {
  const head = String(text).split(/\r?\n---\r?\n/)[0];
  const val = (key) => {
    const m = new RegExp(`^${key}:[ \\t]*(.+?)[ \\t]*\\r?$`, 'm').exec(head);
    if (!m) return null;
    try { return JSON.parse(m[1]); } catch { return null; }
  };
  const id = val('id');
  if (!id) return null;
  const aliases = val('aliases');
  return { id, name: val('name') || id, kind: val('kind') || null, aliases: Array.isArray(aliases) ? aliases : [] };
}
/** The folder's people and places (so a save links to them, not to new copies) and used paths. */
async function folderContext(root, itemDir) {
  const entities = [];
  const paths = new Set();
  for (const [dir, type] of [['people', 'person'], ['places', 'place']]) {
    const files = (await names(root, dir)).filter((n) => n.endsWith('.md'));
    await Promise.all(files.map(async (n) => {
      const path = `${dir}/${n}`;
      paths.add(path.toLowerCase());
      try {
        const file = await (await (await dirAt(root, dir, false)).getFileHandle(n)).getFile();
        const e = entityFrom(await file.slice(0, 2048).text());
        if (e) entities.push({ ...e, type, path });
      } catch { /* unreadable: skip */ }
    }));
  }
  for (const n of await names(root, itemDir)) paths.add(`${itemDir}/${n}`.toLowerCase());
  return { entities, paths };
}

// ------------------------------------------------------------------ saving

/**
 * Saves one link into the folder. Returns { path, kind, title }.
 * `onStep` hears 'reading' and 'writing'.
 */
export async function saveLink(root, { url, title }, onStep = () => {}) {
  onStep('reading');
  const r = await readLink(url, title);
  const added = new Date().toISOString();
  const name = String(r.title || title || domainOf(url) || 'Untitled').replace(/"/g, "'");
  const summary = String(r.summary || '');
  const sorted = r.kind && r.kind !== 'link';
  const picture = (r.images || []).find((i) => i && i.url);
  const item = {
    id: crypto.randomUUID(),
    slug: makeSlug(name),
    title: name,
    source_url: r.url || url,
    domain: r.site || domainOf(url),
    summary: summary.slice(0, 200),
    body_markdown: `## Summary\n${summary}`,
    kind: sorted ? r.kind : 'link',
    metadata: sorted && r.meta ? r.meta : null,
    tags: tagList(r.tags),
    images: picture ? [{ path: String(picture.url).replace(/&amp;/g, '&'), source: picture.source || 'og', is_primary: true }] : [],
    snippets: [],
    status: r.status === 'gone' ? 'gone' : 'active',
    needs_review: true,
    added_at: added,
    updated_at: added,
  };

  // The picture first: one that can't be fetched is left out, so the file never points at a
  // picture the folder doesn't have.
  let pictureBlob = null;
  if (item.images.length) {
    try {
      const res = await fetch(item.images[0].path);
      if (res.ok) pictureBlob = await res.blob();
    } catch { /* left out below */ }
    if (!pictureBlob) item.images = [];
  }

  onStep('writing');
  const itemDir = itemPathV2(added, 'x').split('/').slice(0, -1).join('/');
  const out = itemFile(item, await folderContext(root, itemDir));
  for (const e of out.entities) if (!(await exists(root, e.path))) await write(root, e.path, e.text);
  for (const m of out.media) if (pictureBlob && m.index === 0) await write(root, m.file, pictureBlob);
  await write(root, out.path, out.text);
  return { path: out.path, kind: item.kind, title: item.title, key: normaliseUrl(item.source_url) };
}
