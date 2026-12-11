import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizeDoc } from '../src/lib/projects.js';
import { search, related, pseudoItem, slimItem } from '../src/lib/library.js';

test('normalizeDoc keeps the canvas shape and drops junk', () => {
  const d = normalizeDoc({
    name: 'X', groupBy: 'kind', junk: 1,
    cards: [{ slug: 'a', x: 1.234, y: 2, state: 'use', extra: 1 }, { slug: 'a', x: 9 }, { x: 1 }],
    links: [{ a: 'a', b: 'b', kind: 'influence' }, { a: 'a', b: 'a' }, { a: 'a', b: 'c', kind: 'weird' }],
    notes: [{ kind: 'region', slug: 'a', rx: 2, ry: -1, text: 'here' }, { kind: 'region', text: 'no slug' },
      { kind: 'set', text: 'Part of', slugs: ['a', 'b', 'a'] }],
  });
  assert.deepEqual(d.cards, [{ slug: 'a', x: 1.23, y: 2, state: 'use' }]);
  assert.equal(d.links.length, 2);
  assert.equal(d.links[1].kind, 'manual');
  assert.equal(d.notes.length, 2);
  assert.deepEqual([d.notes[0].rx, d.notes[0].ry], [1, 0]);
  assert.deepEqual(d.notes[1].slugs, ['a', 'b']);
  assert.equal(d.junk, undefined);
});

test('library: search, related and selection match by Layer 1 rules', () => {
  const rows = [
    { slug: 'pane', title: 'Pane', kind: 'tool', tags: JSON.stringify([{ tag: 'cobalt blue', category: 'color', weight: 1 }, { tag: 'minimalist', category: 'style', weight: 0.8 }]) },
    { slug: 'excal', title: 'Excalidraw', kind: 'tool', tags: JSON.stringify([{ tag: 'blue', category: 'color', weight: 1 }, { tag: 'minimalist', category: 'style', weight: 0.8 }]) },
    { slug: 'ibm', title: 'IBM', kind: 'website', tags: JSON.stringify([{ tag: 'black', category: 'color', weight: 1 }, { tag: 'typography', category: 'subject', weight: 1 }]) },
  ].map((r) => slimItem(r, 'https://s'));
  assert.deepEqual(search(rows, { query: 'pane' }).map((i) => i.slug), ['pane']);
  assert.deepEqual(search(rows, { colour: 'cobalt blue' }).map((i) => i.slug).sort(), ['excal', 'pane']);
  const rel = related(rows, rows[0]);
  assert.equal(rel[0].item.slug, 'excal');
  assert.ok(rel[0].reasons.some((r) => r.type === 'same_style'));
  const sel = related(rows, pseudoItem({ text: 'Typography hero', colours: ['#111111'] }));
  assert.equal(sel[0].item.slug, 'ibm');
});

test('normalizeDoc keeps a group sum-up and drops a non-string one', () => {
  const doc = normalizeDoc({
    groups: [
      { id: 'g1', name: 'Labels', slugs: ['a', 'b'], summary: 'Old-pharmacy labels.' },
      { id: 'g2', name: 'Other', slugs: ['c', 'd'], summary: 42 },
    ],
  });
  assert.equal(doc.groups[0].summary, 'Old-pharmacy labels.');
  assert.equal('summary' in doc.groups[1], false);
});

test('normalizeDoc keeps a view sum-up and drops a non-string one', () => {
  assert.equal(normalizeDoc({ summary: 'Mostly websites.\nBlue and black.\nOdd one out: a bakery.' }).summary,
    'Mostly websites.\nBlue and black.\nOdd one out: a bakery.');
  assert.equal('summary' in normalizeDoc({ summary: 7 }), false);
});

