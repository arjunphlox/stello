import { test } from 'node:test';
import assert from 'node:assert/strict';
import { read, ruleTags, matchEntity, makeNet } from '../engine/index.js';

const noNet = makeNet({ fetchImpl: async () => { throw new Error('no network in tests'); } });

const page = `<html><head>
<meta property="og:title" content="Apercu by Colophon">
<meta property="og:description" content="A minimal sans from London">
<meta property="og:image" content="/og.png">
</head><body><p>Hello</p></body></html>`;

test('read turns a page into a folder-v2 header without fetching when html is given', async () => {
  const r = await read({ url: 'https://www.example.com/apercu', html: page, status: 200, collectionLabels: ['figma', 'vancouver'], net: noNet });
  assert.equal(r.title, 'Apercu by Colophon');
  assert.equal(r.site, 'example.com');
  assert.equal(r.kind, 'link');
  assert.equal(r.tags.format.website, 0.4);
  assert.equal(r.tags.style.minimalist, 0.65);
  assert.equal(r.tags.collection, undefined, 'collections are retired');
  assert.equal(r.tags.tool.figma, 0.6, 'an old collection label folds into a tag');
  assert.equal(r.tags.location, undefined, 'places are references, not tags');
  assert.equal(r.collections, undefined);
  assert.ok(r.places.some((p) => p.name === 'Vancouver' && p.kind === 'country'));
  assert.deepEqual(r.images, [{ url: 'https://www.example.com/og.png', source: 'og', is_primary: true }]);
  assert.equal(r.engine, 1);
});

test('ruleTags keeps the capture rules', () => {
  const tags = ruleTags({ title: 'Brutalist Figma kit', domain: 'figma.com', description: 'A minimal UI kit', url: 'https://figma.com/x' });
  assert.ok(tags.find((t) => t.tag === 'figma' && t.category === 'format'));
  assert.ok(tags.find((t) => t.tag === 'minimalist' && t.category === 'style'));
});

test('matchEntity matches names and aliases loosely', () => {
  const people = [{ id: 'c1', name: 'Colophon', aliases: ['Colophon Foundry'] }, { id: 'd1', name: 'Daniël van der Winden' }];
  assert.equal(matchEntity(people, 'colophon foundry').id, 'c1');
  assert.equal(matchEntity(people, 'Daniel van der Winden').id, 'd1');
  assert.equal(matchEntity(people, 'Someone else'), null);
});

