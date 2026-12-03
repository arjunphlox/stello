// Web edits and saves with no server (folder web app, step 1): src/lib/item-edit.js keeps the
// old Worker rules (src/routes/item-update.js, capture.js, upload-image.js).
const test = require('node:test');
const assert = require('node:assert');

const load = () => import('../src/lib/item-edit.js');
const NOW = '2026-12-03T10:00:00.000Z';
const item = () => ({
  id: 'a1b2c3d4-0000-4000-8000-000000000001', slug: 'kometa-abc123', title: 'Kometa',
  source_url: 'https://example.com/kometa', kind: 'link', summary: '', domain: null,
  body_markdown: '## Summary\nA typeface.',
  tags: [{ tag: 'serif', category: 'style', weight: 0.8 }, { tag: 'inspiration', category: 'intent', weight: 0.9 }],
  images: [{ path: 'u/kometa/og.webp', source: 'og', is_primary: true }],
  snippets: [{ text: 'First', source: 'manual' }],
  enrichment_candidates: { reasons: ['Reference'], snippets: ['From the page'], images: [{ path: 'u/kometa/c1.webp', label: 'Hero', width: 800, height: 600 }] },
  needs_review: true, open_count: 2,
});

test('record_open counts the open and touches nothing else', async () => {
  const E = await load();
  assert.deepStrictEqual(E.applyUpdate(item(), { record_open: true }, NOW), { open_count: 3, last_opened_at: NOW });
});

test('cover, candidate pictures and a new picture', async () => {
  const E = await load();
  let out = E.applyUpdate(item(), { primary_image_path: 'u/kometa/c1.webp' }, NOW);
  assert.deepStrictEqual(out.images.map((i) => [i.path, i.is_primary]), [['u/kometa/og.webp', false], ['u/kometa/c1.webp', true]]);
  assert.strictEqual(out.images[1].label, 'Hero');
  assert.strictEqual(out.og_image_path, 'u/kometa/c1.webp');
  out = E.applyUpdate(item(), { new_image: { path: 'local/x.png', width: 10, height: 20 } }, NOW);
  assert.deepStrictEqual(out.images[1], { path: 'local/x.png', label: null, source: 'manual', is_primary: false, width: 10, height: 20 });
  out = E.applyUpdate(item(), { remove_image_paths: ['u/kometa/og.webp'] }, NOW);
  assert.deepStrictEqual(out.images, []);
  assert.strictEqual(out.og_image_path, null);
});

test('snippets rewrite Key Snippets; other edits leave the body alone', async () => {
  const E = await load();
  let out = E.applyUpdate(item(), { new_snippets: ['From the page', 'First'] }, NOW);
  assert.deepStrictEqual(out.snippets.map((s) => [s.text, s.source]), [['First', 'manual'], ['From the page', 'extracted']]);
  assert.strictEqual(out.body_markdown, '## Summary\nA typeface.\n\n## Key Snippets\n> First\n\n> From the page');
  assert.deepStrictEqual(out.enrichment_candidates.snippets, []);
  out = E.applyUpdate(item(), { removed_snippet_ids: [0] }, NOW);
  assert.deepStrictEqual(out.snippets, []);
  assert.strictEqual(out.body_markdown, '## Summary\nA typeface.');
  out = E.applyUpdate(item(), { add_tags: [{ tag: 'Display', category: 'style' }] }, NOW);
  assert.strictEqual(out.body_markdown, '## Summary\nA typeface.');
});

test('tags, why-saved suggestions and review', async () => {
  const E = await load();
  let out = E.applyUpdate(item(), { add_intents: ['Reference'] }, NOW);
  assert.ok(out.tags.some((t) => t.tag === 'Reference' && t.category === 'intent' && t.source === 'manual'));
  assert.deepStrictEqual(out.enrichment_candidates.reasons, []);
  assert.strictEqual(out.needs_review, undefined);
  out = E.applyUpdate(item(), { dismiss_reasons: ['reference'] }, NOW);
  assert.strictEqual(out.needs_review, false, 'the last suggestion dismissed marks it reviewed');
  out = E.applyUpdate(item(), { removed_tags: [{ tag: 'serif', category: 'style' }] }, NOW);
  assert.deepStrictEqual(out.tags.map((t) => t.tag), ['inspiration']);
  out = E.applyUpdate(item(), { add_tags: [{ tag: 'SERIF', category: 'style' }] }, NOW);
  assert.strictEqual(out.tags.length, 2, 'a tag the item has is left alone');
  assert.strictEqual(E.applyUpdate(item(), { mark_reviewed: true }, NOW).needs_review, false);
});

test('new link items from an engine read, or from the address alone', async () => {
  const E = await load();
  const read = { url: 'https://kometa.xyz/', kind: 'resource', title: 'Kometa "Sans"', site: 'kometa.xyz', summary: 'Fonts.', tags: { style: { serif: 0.7 } }, meta: { a: 1 }, images: [] };
  const a = E.linkItem(read, { url: 'https://kometa.xyz', picture: { path: 'local/p.jpg', width: 4, height: 3 }, now: NOW });
  assert.match(a.id, /^[0-9a-f-]{36}$/);
  assert.match(a.slug, /^kometa-sans-[0-9a-f]{6}$/);
  assert.strictEqual(a.title, "Kometa 'Sans'");
  assert.strictEqual(a.kind, 'resource');
  assert.deepStrictEqual(a.metadata, { a: 1 });
  assert.deepStrictEqual(a.tags, [{ tag: 'serif', category: 'style', weight: 0.7 }]);
  assert.deepStrictEqual(a.images, [{ path: 'local/p.jpg', source: 'og', is_primary: true, width: 4, height: 3 }]);
  assert.strictEqual(a.body_markdown, '## Summary\nFonts.');
  const b = E.linkItem(null, { url: 'https://www.example.com/x', now: NOW });
  assert.strictEqual(b.title, 'example.com');
  assert.strictEqual(b.kind, 'link');
  assert.strictEqual(b.domain, 'example.com');
  assert.deepStrictEqual(b.images, []);
  assert.strictEqual(b.needs_review, true);
  assert.strictEqual(b.added_at, NOW);
});

test('notes and pictures keep the Worker shapes', async () => {
  const E = await load();
  const n = E.noteItem('  one two three four five six seven  ', { now: NOW });
  assert.strictEqual(n.title, 'one two three four five');
  assert.strictEqual(n.body_markdown, '## Summary\none two three four five six seven');
  const f = E.noteItem('# Ideas\nMore', { title: 'ideas.md', now: NOW });
  assert.strictEqual(f.title, 'ideas.md');
  assert.strictEqual(f.body_markdown, '# Ideas\nMore');
  const p = E.pictureItem({ path: 'local/q.png', width: 2, height: 1 }, { now: NOW });
  assert.strictEqual(p.title, 'Image upload — Dec 3');
  assert.strictEqual(p.og_image_path, 'local/q.png');
  assert.deepStrictEqual(p.tags, [{ tag: 'image-upload', category: 'format', weight: 0.4 }]);
});

test('Enrich fills in only what is missing', async () => {
  const E = await load();
  const read = { kind: 'resource', meta: { b: 2 }, summary: 'Fresh', site: 'example.com', tags: { style: { serif: 0.7, display: 0.6 } } };
  const out = E.applyRead({ ...item(), images: [] }, read, { picture: { path: 'local/r.jpg' }, now: NOW });
  assert.strictEqual(out.kind, 'resource');
  assert.deepStrictEqual(out.metadata, { b: 2 });
  assert.strictEqual(out.summary, 'Fresh');
  assert.strictEqual(out.body_markdown, undefined, 'the item has a body: kept');
  assert.strictEqual(out.domain, 'example.com');
  assert.deepStrictEqual(out.tags.map((t) => t.tag), ['serif', 'inspiration', 'display']);
  assert.strictEqual(out.og_image_path, 'local/r.jpg');
  const typed = E.applyRead({ ...item(), kind: 'book', summary: 'Mine', domain: 'x.com', tags: [] }, { kind: 'resource' }, { now: NOW });
  assert.strictEqual(typed, null, 'a typed item keeps its kind; nothing else to add');
});
