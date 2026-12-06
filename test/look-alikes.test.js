// Look-alikes and copies (Dec 6 2026): src/lib/look-alikes.js. The Mac's LookAlikesTests
// checks the same copy rule and link form.
const test = require('node:test');
const assert = require('node:assert');

const load = () => import('../src/lib/look-alikes.js');

const fp = (f) => 'v2:' + Buffer.from(Int8Array.from({ length: 768 }, (_, k) => Math.round(f(k))).buffer).toString('base64');

test('fingerprints decode; other revisions and sizes do not', async () => {
  const L = await load();
  assert.strictEqual(L.decode(fp((k) => k % 100)).length, 768);
  assert.strictEqual(L.decode('v1:' + fp(() => 1).slice(3)), null);
  assert.strictEqual(L.decode('v2:AAAA'), null);
  assert.strictEqual(L.decode(null), null);
});

test('links compare without scheme, www, query or trailing slash', async () => {
  const L = await load();
  assert.strictEqual(L.link('https://www.Example.com/a/?x=1#top'), 'example.com/a');
  assert.strictEqual(L.link(null), '');
});

test('look-alikes come most alike first, the item itself left out', async () => {
  const L = await load();
  const base = (k) => 70 * Math.sin(k);
  const items = [
    { id: 'A', slug: 'a', look: fp(base) },
    { id: 'B', slug: 'b', look: fp((k) => base(k) + (k % 7 === 0 ? 20 : 0)) },
    { id: 'C', slug: 'c', look: fp((k) => base(k) + 30 * Math.cos(k * 3)) },
    { id: 'D', slug: 'd', look: fp((k) => 100 * Math.cos(k * 5)) },
    { id: 'E', slug: 'e' },
  ];
  const ix = L.index(items);
  assert.strictEqual(ix.n, 4);
  const out = L.similar(ix, 'a', 10, 0.5);
  assert.deepStrictEqual(out.map((x) => x.slug), ['b', 'c']);
  assert.ok(out[0].likeness > out[1].likeness);
});

test('copy rule: same link, or one without a link, but never a stock picture', async () => {
  const L = await load();
  // 0–1 same link; 2 bare + 3 linked; 4..8 one stock picture over five links, 9 bare.
  const links = ['a.com', 'a.com', '', 'b.com/post', 'fonts/1', 'fonts/2', 'fonts/3', 'fonts/4', 'fonts/5', ''];
  const pairs = [[0, 1], [2, 3]];
  const stock = [4, 5, 6, 7, 8, 9];
  for (let i = 0; i < stock.length; i++) for (let j = i + 1; j < stock.length; j++) pairs.push([stock[i], stock[j]]);
  assert.deepStrictEqual(L.groupCopies(links, pairs), [[0, 1], [2, 3]]);
});

test('copies are found among many pictures', async () => {
  const L = await load();
  const items = [];
  for (let i = 0; i < 300; i++) items.push({ id: `x${i}`, slug: `x${i}`, source_url: `https://s/${i}`, look: fp((k) => 100 * Math.sin(k * (i + 1) * 0.37 + i)) });
  items.push({ id: 'pic', slug: 'pic', source_url: null, look: fp((k) => 100 * Math.sin(k * 6 * 0.37 + 5) + (k % 11 === 0 ? 4 : 0)) });
  const groups = L.copyGroups(L.index(items));
  assert.deepStrictEqual(groups, [['x5', 'pic']]);
});

test('the better copy: bigger picture, then a link, then more details, then older', async () => {
  const L = await load();
  assert.ok(L.better({ image_width: 1200, image_height: 800 }, { image_width: 600, image_height: 400 }));
  assert.ok(L.better({ source_url: 'x' }, {}));
  assert.ok(L.better({ tags: [1, 2] }, { tags: [1] }));
  assert.ok(L.better({ added_at: '2025-01-01' }, { added_at: '2026-01-01' }));
});
