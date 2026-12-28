// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The .vcl share file, without a browser:  node tests/studio/share.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const STUDIO = path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
const P = require(path.join(STUDIO, 'vcl-project.js'));
const S = require(path.join(STUDIO, 'vcl-share.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
function sample(n) {
  const doc = P.expand(P.blank('free.test', 'Test home', 8, 6, 2.8));
  for (let i = 0; i < (n || 3); i++) doc.items.push({ id: 1000 + i, model: 'prop_chair_0' + (i % 3), x: i * 0.5, y: 1, z: 0, angle: 90, flags: 0 });
  return P.pack(doc);
}

test('a project goes into a share file and comes back the same', () => {
  const project = sample(5);
  const made = S.wrap(project, { meta: { name: 'My loft', description: 'Two rooms.\nBright.', author: 'someone', tags: ['Loft', 'loft', 'T2'] }, method: 'physical', groups: [[1, 2], [3, 4, 5]] });
  assert.ok(made.ok);
  const text = JSON.stringify(made.share);
  const back = S.parse(text);
  assert.ok(back.ok, back.message);
  assert.deepEqual(back.share.project, JSON.parse(JSON.stringify(project)));
  assert.equal(back.share.meta.name, 'My loft');
  assert.deepEqual(back.share.meta.tags, ['loft', 't2']);
  assert.equal(back.share.method, 'physical');
  assert.deepEqual(back.share.studio.groups, [[1, 2], [3, 4, 5]]);
  assert.equal(P.check(back.share.project).ok, true);
  assert.equal(S.fileName(back.share), 'my-loft.vcl');
});

test('what is not a share file is refused with a plain reason', () => {
  assert.equal(S.parse('{').code, 'not_json');
  assert.equal(S.parse('[]').code, 'not_vcl');
  assert.equal(S.parse(JSON.stringify(sample())).code, 'not_vcl');
  assert.equal(S.parse(JSON.stringify({ format: 'vcl', version: 99, project: sample() })).code, 'newer');
  assert.equal(S.parse(JSON.stringify({ format: 'vcl', version: 1 })).code, 'no_project');
  assert.equal(S.parse(JSON.stringify({ format: 'vcl', version: 1.5, project: sample() })).code, 'not_vcl');
  assert.equal(S.parse('x'.repeat(S.MAX_BYTES + 1)).code, 'too_large');
  for (const r of [S.parse('{'), S.parse('[]')]) assert.ok(typeof r.message === 'string' && r.message.length > 10);
});

test('a damaged or hostile project inside is refused whole', () => {
  const bad = sample();
  bad.models[0] = '../../evil';
  const r = S.parse(JSON.stringify({ format: 'vcl', version: 1, project: bad }));
  assert.equal(r.ok, false);
  assert.equal(r.code, 'bad_project');
  assert.equal(r.detail, 'bad_model');
  const many = sample();
  for (let i = 0; i < 500; i++) many.items.push([1, 0, 0, 0, 0, 0]);
  assert.equal(S.parse(JSON.stringify({ format: 'vcl', version: 1, project: many })).detail, 'limit');
  const nan = sample();
  nan.items[0][1] = '1; drop';
  assert.equal(S.parse(JSON.stringify({ format: 'vcl', version: 1, project: nan })).detail, 'damaged');
});

test('unknown keys, long texts, scripts and bad pictures do not get through', () => {
  const project = sample();
  project.onload = 'alert(1)';
  const raw = { format: 'vcl', version: 1, project, run: 'rm', meta: { name: 'x'.repeat(500), description: 'a\u0000b<script>', author: 7, created: 'yesterday', modified: '2026-12-26T03:00:00Z', tags: ['a'.repeat(99), 3, 'ok'], extra: 1 },
    method: 'teleport', studio: { groups: [[1, 1, 2], [99, 3], 'x', [2, 3]], other: 1 }, thumbnail: 'javascript:alert(1)' };
  raw.__proto__ = { polluted: true };
  const r = S.parse(JSON.stringify(raw));
  assert.ok(r.ok, r.message);
  assert.deepEqual(Object.keys(r.share).sort(), ['format', 'meta', 'method', 'project', 'studio', 'version']);
  assert.equal(r.share.project.onload, undefined);
  assert.equal(r.share.meta.name.length, S.LIMITS.name);
  assert.equal(r.share.meta.description, 'a b<script>');       // kept as text: the page never writes it as HTML
  assert.equal(r.share.meta.author, '');
  assert.equal(r.share.meta.created, '');
  assert.equal(r.share.meta.modified, '2026-12-26T03:00:00Z');
  assert.deepEqual(r.share.meta.tags, ['a'.repeat(S.LIMITS.tag), 'ok']);
  assert.equal(r.share.method, 'free');
  assert.deepEqual(r.share.studio.groups, [[1, 2]]);           // each item in one group at most; a group needs two
  assert.equal(({}).polluted, undefined);
});

test('a small picture is kept, a large or foreign one is dropped', () => {
  const pic = 'data:image/png;base64,' + 'A'.repeat(400);
  assert.equal(S.wrap(sample(), { thumbnail: pic }).share.thumbnail, pic);
  assert.equal(S.wrap(sample(), { thumbnail: 'data:image/svg+xml;base64,AAAA' }).share.thumbnail, undefined);
  assert.equal(S.wrap(sample(), { thumbnail: 'data:image/png;base64,' + 'A'.repeat(400 * 1024) }).share.thumbnail, undefined);
});

test('wrap refuses a project the game would refuse', () => {
  const bad = sample();
  delete bad.property;
  const r = S.wrap(bad, {});
  assert.equal(r.ok, false);
  assert.equal(r.detail, 'no_property');
});

test('the largest project the game takes stays far under the size limit and are read fast', () => {
  const doc = P.expand(P.blank('free.big', 'Big', 30, 30, 3));
  for (let i = 0; i < P.MAX_ITEMS; i++) doc.items.push({ id: 5000 + i, model: 'prop_m_' + (i % 200), x: (i % 20) * 0.7, y: Math.floor(i / 20) * 0.7, z: 0, angle: (i * 7) % 360, flags: 0 });
  const made = S.wrap(P.pack(doc), { meta: { name: 'Big' } });
  const text = JSON.stringify(made.share);
  assert.ok(text.length < S.MAX_BYTES / 10, 'size ' + text.length);
  const t0 = process.hrtime.bigint();
  const back = S.parse(text);
  const ms = Number(process.hrtime.bigint() - t0) / 1e6;
  assert.ok(back.ok);
  assert.equal(back.share.project.items.length, P.MAX_ITEMS);
  assert.ok(ms < 200, 'read in ' + ms + ' ms');
});

console.log(passed + ' passed' + (process.exitCode ? ', some failed' : ', 0 failed') + ' (share file)');
