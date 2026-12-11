/**
 * The canvas doc shape: canvases and saved views, as `folder-canvas.js` writes them
 * into `projects/<name>.canvas` (web and Apple). Its D1 copy retired with the Worker.
 *
 * Doc shape (unknown keys are dropped, sizes are capped):
 *   {
 *     name:      string,
 *     groupBy:   string | null          — 'topic' | 'kind' | 'source' | 'colour' | 'time' | custom
 *     cards:     [{ slug, x, y, note?, state? }]        state: 'use' | 'rejected'
 *     links:     [{ id, a, b, kind, label?, source? }]  Layer 2 only; Layer 1 similarity is computed
 *                 kind:   'manual' | 'influence' | 'contrast' | 'part_of' | 'question' | 'maybe'
 *                 source: 'web' | 'mac' | 'figjam' | 'mcp'
 *     groups:    [{ id, name, slugs: [slug], summary? }]
 *     notes:     [{ id, kind, text, x?, y?, near?, slug?, rx?, ry?, slugs? }]
 *                 kind: 'note' | 'question' | 'region' | 'set'
 *                 region: { slug, rx, ry } = a point on that item's image, as 0–1 fractions
 *                 set:    a "part of" hub; `slugs` are its members
 *     dismissed: [slug]                 — ghost suggestions the user waved away
 *     summary?:  string                 — Apple apps: the view's three-line sum-up
 *   }
 */

export const LIBRARY_ID = 'library';
export const LINK_KINDS = ['manual', 'influence', 'contrast', 'part_of', 'question', 'maybe'];
export const NOTE_KINDS = ['note', 'question', 'region', 'set'];
export const CARD_STATES = ['use', 'rejected'];
export const SOURCES = ['web', 'mac', 'figjam', 'mcp'];
export const LIMITS = { cards: 5000, links: 10000, groups: 500, notes: 2000, dismissed: 5000, text: 2000, name: 200 };
const MAX_DOC_BYTES = 900 * 1024; // under D1's 1 MB row limit

const str = (v, max) => (typeof v === 'string' ? v.slice(0, max) : '');
const num = (v) => (Number.isFinite(+v) ? Math.round(+v * 100) / 100 : 0);
const frac = (v) => Math.min(1, Math.max(0, Number.isFinite(+v) ? +v : 0));
const slugOk = (s) => typeof s === 'string' && s.length > 0 && s.length <= 300;
const idOk = (s) => typeof s === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(s);
const pick = (v, list, dflt) => (list.includes(v) ? v : dflt);

export function newId() {
  return crypto.randomUUID().replace(/-/g, '').slice(0, 16);
}

/** Clean a doc from any client. Returns a new object; never throws. */
export function normalizeDoc(input) {
  const d = input && typeof input === 'object' ? input : {};
  const arr = (v, max) => (Array.isArray(v) ? v.slice(0, max) : []);
  const seen = new Set();
  const cards = [];
  for (const c of arr(d.cards, LIMITS.cards)) {
    if (!c || !slugOk(c.slug) || seen.has(c.slug)) continue;
    seen.add(c.slug);
    const out = { slug: c.slug, x: num(c.x), y: num(c.y) };
    const note = str(c.note, LIMITS.text);
    if (note) out.note = note;
    if (CARD_STATES.includes(c.state)) out.state = c.state;
    cards.push(out);
  }
  const links = [];
  const linkIds = new Set();
  for (const l of arr(d.links, LIMITS.links)) {
    if (!l || !slugOk(l.a) || !slugOk(l.b) || l.a === l.b) continue;
    const id = idOk(l.id) && !linkIds.has(l.id) ? l.id : newId();
    linkIds.add(id);
    const out = { id, a: l.a, b: l.b, kind: pick(l.kind, LINK_KINDS, 'manual') };
    const label = str(l.label, 200);
    if (label) out.label = label;
    if (SOURCES.includes(l.source)) out.source = l.source;
    links.push(out);
  }
  const groups = [];
  for (const g of arr(d.groups, LIMITS.groups)) {
    if (!g) continue;
    const slugs = arr(g.slugs, LIMITS.cards).filter(slugOk);
    const group = { id: idOk(g.id) ? g.id : newId(), name: str(g.name, LIMITS.name), slugs: [...new Set(slugs)] };
    // Apple apps: what ties the group together, written on request by the on-device model.
    const summary = str(g.summary, 400);
    if (summary) group.summary = summary;
    groups.push(group);
  }
  const notes = [];
  for (const n of arr(d.notes, LIMITS.notes)) {
    if (!n) continue;
    const kind = pick(n.kind, NOTE_KINDS, 'note');
    const out = { id: idOk(n.id) ? n.id : newId(), kind, text: str(n.text, LIMITS.text) };
    if (n.x != null) out.x = num(n.x);
    if (n.y != null) out.y = num(n.y);
    if (slugOk(n.near)) out.near = n.near;
    if (kind === 'region') {
      if (!slugOk(n.slug)) continue;
      out.slug = n.slug; out.rx = frac(n.rx); out.ry = frac(n.ry);
    }
    if (kind === 'set') out.slugs = [...new Set(arr(n.slugs, LIMITS.cards).filter(slugOk))];
    notes.push(out);
  }
  const out = {
    name: str(d.name, LIMITS.name),
    groupBy: typeof d.groupBy === 'string' ? d.groupBy.slice(0, 40) : null,
    cards, links, groups, notes,
    dismissed: [...new Set(arr(d.dismissed, LIMITS.dismissed).filter(slugOk))],
  };
  // Apple apps: the view's three-line sum-up (on-device model), kept so the web never drops it.
  const summary = str(d.summary, 600);
  if (summary) out.summary = summary;
  // Doc format version (web canvas: 2 = starts empty, items only by drag-in).
  if (Number.isInteger(d.v) && d.v > 0 && d.v < 1000) out.v = d.v;
  return out;
}
