/**
 * Canvases and saved views as files in the Senapso folder (folder-only plan, step 6).
 *
 * Every canvas (the library canvas and each saved view) is one JSON Canvas file:
 *
 *   projects/<name>.canvas
 *
 * JSON Canvas (jsoncanvas.org) is the open format Obsidian and other tools read:
 * cards are `file` nodes pointing at the item files, notes are `text` nodes, groups
 * are `group` nodes, links are edges. The full Senapso doc (src/lib/projects.js shape)
 * rides along under `senapso`, with the canvas id and a save counter (`rev`):
 *
 *   { nodes, edges, senapso: { id, name, rev, updated_at, doc } }
 *
 * The id, not the file name, says which canvas a file is, so renaming the file in
 * Finder keeps it the same canvas. A card moved in another tool (its node's x/y)
 * wins over the position in `senapso.doc`. A plain JSON Canvas with no `senapso` block
 * still opens: its file nodes that point at item files become the cards.
 *
 * Shared with the Apple apps (Canvas/CanvasFile.swift); same cases in
 * test/fixtures/folder-canvas.json.
 */
import { normalizeDoc } from './projects.js';
import { canvasToJsonCanvas, safeName } from './folder-format.js';

export const DIR = 'projects';
export const EXT = '.canvas';
export const LIBRARY_ID = 'library';
export const LIBRARY_NAME = 'Library canvas';

const idOk = (s) => typeof s === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(s);

/** Card node id for an item slug (the same one canvasToJsonCanvas writes). */
export const cardNodeId = (slug) => `card-${safeName(slug)}`;

/**
 * A canvas name as a file name: spaces and letters kept, characters no file system
 * allows (/ \\ : * ? " < > | and control characters) become spaces, runs of spaces
 * become one, no leading or trailing dots or spaces, at most 100 characters.
 */
export function cleanName(name) {
  return String(name || '').normalize('NFC')
    .replace(/[\/\\:*?"<>|\u0000-\u001f\u007f]+/g, ' ')
    .replace(/\s+/g, ' ')
    .replace(/^[\s.]+|[\s.]+$/g, '')
    .slice(0, 100)
    .replace(/[\s.]+$/, '');
}

/**
 * The file name for a canvas: its name made safe for every file system. Another canvas
 * already using that name (`taken`: lower-cased names in use by other ids) adds the id.
 */
export function fileName(name, id, taken = new Set()) {
  const base = cleanName(name) || (id === LIBRARY_ID ? LIBRARY_NAME : 'Untitled canvas');
  const plain = base + EXT;
  if (!taken.has(plain.toLowerCase())) return plain;
  return `${base}-${safeName(id, 'canvas')}${EXT}`;
}

/** An id for a canvas file that has none (a JSON Canvas made in another tool). */
export function idFromFileName(file) {
  const stem = String(file || '').split('/').pop().replace(/\.canvas$/i, '');
  return ('file-' + safeName(stem, 'canvas')).slice(0, 64);
}

/**
 * Senapso canvas → file text. `project` = { id, name, rev, updated_at, doc };
 * `pathFor(slug)` → the item's file path from the folder root, or null.
 */
export function toFileText(project, pathFor = () => null) {
  const doc = normalizeDoc(project.doc || {});
  const name = String(project.name || doc.name || (project.id === LIBRARY_ID ? LIBRARY_NAME : '')).slice(0, 200);
  doc.name = name;
  const canvas = canvasToJsonCanvas({ id: project.id, name, rev: project.rev, doc }, pathFor);
  canvas.senapso = {
    id: project.id,
    name,
    rev: Number.isInteger(project.rev) && project.rev > 0 ? project.rev : 1,
    updated_at: project.updated_at || new Date().toISOString(),
    doc,
  };
  return JSON.stringify(canvas, null, 2) + '\n';
}

/**
 * File text → { id, name, rev, updated_at, doc }, or null when it isn't a JSON Canvas.
 * `file` = its path (for the id and name when the file has no `senapso` block);
 * `slugForPath(path)` → the item slug a file node points at, or null.
 */
export function fromFileText(text, file, slugForPath = () => null) {
  let json;
  try { json = JSON.parse(String(text || '')); } catch { return null; }
  if (!json || typeof json !== 'object' || Array.isArray(json)) return null;
  const nodes = Array.isArray(json.nodes) ? json.nodes.filter((n) => n && typeof n === 'object') : [];
  const st = json.senapso && typeof json.senapso === 'object' ? json.senapso : null;
  const stem = String(file || '').split('/').pop().replace(/\.canvas$/i, '');
  if (!st && !Array.isArray(json.nodes)) return null;

  if (st) {
    const doc = normalizeDoc({ ...(st.doc || {}), name: st.name || (st.doc && st.doc.name) || stem });
    // Positions changed in another tool win.
    const byId = new Map(nodes.filter((n) => n.type === 'file' || n.type === 'text').map((n) => [n.id, n]));
    for (const c of doc.cards) {
      const n = byId.get(cardNodeId(c.slug));
      if (n && Number.isFinite(n.x) && Number.isFinite(n.y)) { c.x = Math.round(n.x); c.y = Math.round(n.y); }
    }
    return {
      id: idOk(st.id) ? st.id : idFromFileName(file),
      name: doc.name,
      rev: Number.isInteger(st.rev) && st.rev > 0 ? st.rev : 1,
      updated_at: typeof st.updated_at === 'string' ? st.updated_at : null,
      doc,
    };
  }

  // A plain JSON Canvas: its item file nodes are the cards.
  const cards = [];
  for (const n of nodes) {
    if (n.type !== 'file' || typeof n.file !== 'string') continue;
    const slug = slugForPath(n.file);
    if (slug) cards.push({ slug, x: n.x, y: n.y });
  }
  const doc = normalizeDoc({ v: 2, name: stem, cards });
  return { id: idFromFileName(file), name: doc.name, rev: 1, updated_at: null, doc };
}

/**
 * Which copy to keep when two folders (or a sync conflict) hold the same canvas id:
 * the higher rev, then the later save.
 */
export function newer(a, b) {
  if (!a) return b;
  if (!b) return a;
  if (a.rev !== b.rev) return a.rev > b.rev ? a : b;
  return String(a.updated_at || '') >= String(b.updated_at || '') ? a : b;
}
