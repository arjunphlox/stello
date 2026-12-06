/**
 * Look-alikes and copies from the picture fingerprints the Apple apps keep in each item's
 * file (`look`, Dec 6 2026). Twin of the Mac's `Store/LookAlikes.swift`: the same likeness,
 * thresholds and copy rule. Pure functions, no I/O; app.js loads this as /lib/look-alikes.js.
 *
 *   index(items)                every item with a fingerprint, as one matrix
 *   similar(ix, id, limit)      the look-alikes of one item, most alike first
 *   copyGroups(ix)              groups of copies (same picture saved more than once)
 *
 * A fingerprint is `v2:` + base64 of 768 signed bytes (Apple Vision's feature print,
 * revision 2). Likeness is the cosine of two fingerprints: 1 is the same picture.
 */

export const PREFIX = 'v2:';
export const DIM = 768;
/** A look-alike is at least this alike. */
export const FLOOR = 0.6;
/** Two saves of the same picture are at least this alike. */
export const COPY = 0.95;
/** A picture shared with this many saves of other links is a site's stock picture, not a copy. */
export const STOCK_LINKS = 3;

function base64Bytes(s) {
  if (typeof atob === 'function') {
    const bin = atob(s);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  return new Uint8Array(Buffer.from(s, 'base64'));
}

/** A fingerprint → its signed bytes, or null when it isn't a current one. */
export function decode(text) {
  if (typeof text !== 'string' || !text.startsWith(PREFIX)) return null;
  let bytes;
  try { bytes = base64Bytes(text.slice(PREFIX.length)); } catch { return null; }
  if (bytes.length !== DIM) return null;
  return new Int8Array(bytes.buffer, bytes.byteOffset, DIM);
}

/** A link to compare: no scheme, no www, no query or fragment, no trailing slash. */
export function link(url) {
  let s = String(url || '').trim().toLowerCase();
  if (!s) return '';
  s = s.replace(/^https?:\/\//, '').replace(/^www\./, '');
  s = s.split('#')[0].split('?')[0];
  return s.replace(/\/+$/, '');
}

/**
 * Items (with `id`, `slug`, `source_url`, `look`) → { ids, slugs, links, vecs, norms, row }.
 * `vecs` holds n × 768 signed bytes; `row` maps an id to its row.
 */
export function index(items) {
  const kept = [];
  for (const it of items || []) {
    const v = it && decode(it.look);
    if (v) kept.push([it, v]);
  }
  const n = kept.length;
  const vecs = new Int8Array(n * DIM);
  const norms = new Float32Array(n);
  const ids = new Array(n), slugs = new Array(n), links = new Array(n);
  const row = new Map();
  kept.forEach(([it, v], i) => {
    vecs.set(v, i * DIM);
    let s = 0;
    for (let k = 0; k < DIM; k++) s += v[k] * v[k];
    norms[i] = Math.sqrt(s) || 1;
    ids[i] = String(it.id).toLowerCase();
    slugs[i] = it.slug;
    links[i] = link(it.source_url);
    row.set(ids[i], i);
  });
  return { n, ids, slugs, links, vecs, norms, row };
}

/** Likeness of rows i and j. */
export function likeness(ix, i, j) {
  const a = i * DIM, b = j * DIM, v = ix.vecs;
  let s = 0;
  for (let k = 0; k < DIM; k++) s += v[a + k] * v[b + k];
  return s / (ix.norms[i] * ix.norms[j]);
}

/** The look-alikes of `id`: [{ id, slug, likeness }], most alike first, the item left out. */
export function similar(ix, id, limit = 24, floor = FLOOR) {
  const i = ix.row.get(String(id).toLowerCase());
  if (i === undefined) return [];
  const out = [];
  for (let j = 0; j < ix.n; j++) {
    if (j === i) continue;
    const s = likeness(ix, i, j);
    if (s >= floor) out.push({ id: ix.ids[j], slug: ix.slugs[j], likeness: s });
  }
  out.sort((x, y) => y.likeness - x.likeness);
  return out.slice(0, limit);
}

// Pairs at least COPY alike. Comparing every pair is too slow in a browser (8,000 saves are
// 32 million pairs, 13 s), so pictures are first sorted into buckets by which side of 8 fixed
// random planes they fall, in 12 separate ways; only pairs that share a bucket are compared.
// Each plane looks at 64 of the 768 numbers, so sorting is quick. On Arjun's library (4,424
// pictures) this finds every one of the 1,501 pairs that comparing all of them finds.
const TABLES = 12, BITS = 8, TAPS = 64;
let planes = null;
function seededPlanes() {
  if (planes) return planes;
  let x = 0x9e3779b9;
  const rnd = () => { x ^= x << 13; x ^= x >>> 17; x ^= x << 5; return (x >>> 0) / 4294967296; };
  const at = new Uint16Array(TABLES * BITS * TAPS), sign = new Int8Array(TABLES * BITS * TAPS);
  for (let i = 0; i < at.length; i++) { at[i] = Math.floor(rnd() * DIM); sign[i] = rnd() < 0.5 ? -1 : 1; }
  planes = { at, sign };
  return planes;
}

export function copyPairs(ix, threshold = COPY) {
  const { at, sign } = seededPlanes();
  const keys = new Uint8Array(ix.n * TABLES);
  const v = ix.vecs;
  for (let i = 0; i < ix.n; i++) {
    const a = i * DIM;
    for (let t = 0; t < TABLES; t++) {
      let key = 0;
      for (let b = 0; b < BITS; b++) {
        const p = (t * BITS + b) * TAPS;
        let s = 0;
        for (let k = 0; k < TAPS; k++) s += v[a + at[p + k]] * sign[p + k];
        if (s > 0) key |= 1 << b;
      }
      keys[i * TABLES + t] = key;
    }
  }
  const seen = new Set();
  const pairs = [];
  for (let t = 0; t < TABLES; t++) {
    const buckets = new Map();
    for (let i = 0; i < ix.n; i++) {
      const k = keys[i * TABLES + t];
      let list = buckets.get(k);
      if (!list) buckets.set(k, (list = []));
      list.push(i);
    }
    for (const list of buckets.values()) {
      for (let x = 0; x < list.length; x++) {
        for (let y = x + 1; y < list.length; y++) {
          const i = list[x], j = list[y];
          const key = i * ix.n + j;
          if (seen.has(key)) continue;
          seen.add(key);
          if (likeness(ix, i, j) >= threshold) pairs.push([i, j]);
        }
      }
    }
  }
  return pairs.sort((p, q) => p[0] - q[0] || p[1] - q[1]);
}

/**
 * Groups of copies (each 2 or more rows), from the pairs at least COPY alike. Two saves are
 * copies when they have the same link, or one has none, unless their picture is a stock
 * picture shared across STOCK_LINKS other links (Google Fonts shows one image for every font).
 */
export function groupCopies(links, pairs) {
  const n = links.length;
  const others = Array.from({ length: n }, () => new Set());
  for (const [i, j] of pairs) {
    if (links[j]) others[i].add(links[j]);
    if (links[i]) others[j].add(links[i]);
  }
  const otherCount = (i) => { let c = others[i].size; if (links[i] && others[i].has(links[i])) c--; return c; };
  const parent = Array.from({ length: n }, (_, i) => i);
  const root = (x) => { while (parent[x] !== x) { parent[x] = parent[parent[x]]; x = parent[x]; } return x; };
  for (const [i, j] of pairs) {
    const a = links[i], b = links[j];
    const sameLink = !!a && a === b;
    const oneBare = !a || !b;
    const stock = otherCount(i) >= STOCK_LINKS || otherCount(j) >= STOCK_LINKS;
    if (sameLink || (oneBare && !stock)) parent[root(i)] = root(j);
  }
  const groups = new Map();
  for (let i = 0; i < n; i++) {
    const r = root(i);
    if (!groups.has(r)) groups.set(r, []);
    groups.get(r).push(i);
  }
  return [...groups.values()].filter((g) => g.length > 1).sort((x, y) => x[0] - y[0]);
}

/** Groups of copies as ids. */
export function copyGroups(ix) {
  return groupCopies(ix.links, copyPairs(ix)).map((g) => g.map((i) => ix.ids[i]));
}

/** True when item `a` is the better copy to keep: bigger picture, has a link, more details, older. */
export function better(a, b) {
  const px = (it) => (it.image_width || 0) * (it.image_height || 0);
  if (px(a) !== px(b)) return px(a) > px(b);
  const la = !!a.source_url, lb = !!b.source_url;
  if (la !== lb) return la;
  const details = (it) => (it.tags || []).length + (it.snippets || []).length + (it.body_markdown ? 3 : 0);
  if (details(a) !== details(b)) return details(a) > details(b);
  return String(a.added_at || '') < String(b.added_at || '');
}
