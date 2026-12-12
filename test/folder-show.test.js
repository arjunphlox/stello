// The one rule for what Senapso shows (folder-only plan step 1): src/lib/folder-show.js against
// the shared cases (the Apple FolderShowTests reads the same ones), plus the web scanner's use.
const test = require('node:test');
const assert = require('node:assert');
const fixtures = require('./fixtures/folder-show.json');

const load = () => import('../src/lib/folder-show.js');

test('what each file is matches the shared cases', async () => {
  const S = await load();
  for (const c of fixtures.kinds) assert.deepStrictEqual(S.fileKind(c.path, c.head, c.state || undefined), c.expect, c.name);
});

test('the cards and the count match the shared cases', async () => {
  const S = await load();
  for (const c of fixtures.sets) assert.deepStrictEqual(S.shown(c.folders, c.indexes, c.have), c.expect, c.name);
});

test('the count is always the cards shown', async () => {
  const S = await load();
  for (const c of fixtures.sets) {
    const out = S.shown(c.folders, c.indexes, c.have);
    assert.strictEqual(out.count, out.items.length + out.broken.length, c.name);
  }
});

test('every reason has a note, and the plain card takes the file name', async () => {
  const S = await load();
  for (const c of fixtures.kinds) if (c.expect && c.expect.broken) assert.ok(S.NOTES[c.expect.broken], c.name);
  assert.strictEqual(S.plainTitle('items/2026/11/My note.md'), 'My note');
  assert.strictEqual(S.plainTitle(''), 'Untitled');
});
