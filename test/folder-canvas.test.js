// Canvases and saved views as files in the folder (folder-only plan step 6):
// src/lib/folder-canvas.js against the shared cases (Apple CanvasFileTests reads the same ones).
const test = require('node:test');
const assert = require('node:assert');
const fixtures = require('./fixtures/folder-canvas.json');

const load = () => import('../src/lib/folder-canvas.js');

test('file names match the shared cases', async () => {
  const C = await load();
  for (const c of fixtures.names) assert.strictEqual(C.fileName(c.name, c.id, new Set(c.taken)), c.expect, c.name);
});

test('reading files matches the shared cases', async () => {
  const C = await load();
  for (const c of fixtures.reads) {
    const items = new Set(c.items || ['blue-site', 'red-font']);
    const slugForPath = (p) => { const s = p.split('/').pop().replace(/\.md$/, ''); return items.has(s) ? s : null; };
    const got = C.fromFileText(c.text, c.file, slugForPath);
    if (c.expect === null) { assert.strictEqual(got, null, c.name); continue; }
    assert.deepStrictEqual(
      { id: got.id, name: got.name, rev: got.rev, cards: got.doc.cards.map((x) => [x.slug, x.x, x.y]) },
      c.expect, c.name);
  }
});

test('a written file reads back the same canvas, with file nodes for item files', async () => {
  const C = await load();
  const doc = {
    v: 2, name: 'Scapia', groupBy: 'kind',
    cards: [{ slug: 'blue-site', x: 10, y: 20, note: 'why', state: 'use' }, { slug: 'no-file', x: 300, y: 0 }],
    links: [{ id: 'l1', a: 'blue-site', b: 'no-file', kind: 'influence', source: 'web' }],
    groups: [{ id: 'g1', name: 'Blues', slugs: ['blue-site', 'no-file'], summary: 'All blue' }],
    notes: [{ id: 'n1', kind: 'note', text: 'Look again', x: 5, y: 6 }],
    dismissed: ['old'],
  };
  const text = C.toFileText({ id: 'abc123', name: 'Scapia', rev: 7, updated_at: '2026-12-03T00:00:00.000Z', doc },
    (slug) => (slug === 'blue-site' ? 'items/2026/11/blue-site.md' : null));
  const json = JSON.parse(text);
  assert.ok(json.nodes.some((n) => n.type === 'file' && n.file === 'items/2026/11/blue-site.md'));
  assert.ok(json.nodes.some((n) => n.type === 'group' && n.label === 'Blues'));
  assert.strictEqual(json.edges.length, 1);
  const back = C.fromFileText(text, 'projects/Scapia.canvas');
  assert.strictEqual(back.id, 'abc123');
  assert.strictEqual(back.rev, 7);
  assert.deepStrictEqual(back.doc, { ...doc, name: 'Scapia' });
});

test('the newer copy wins: higher rev, then later save', async () => {
  const C = await load();
  const a = { rev: 2, updated_at: '2026-12-01' }, b = { rev: 3, updated_at: '2026-11-01' }, c = { rev: 3, updated_at: '2026-12-02' };
  assert.strictEqual(C.newer(a, b), b);
  assert.strictEqual(C.newer(b, c), c);
  assert.strictEqual(C.newer(null, a), a);
});
