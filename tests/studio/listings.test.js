// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The furnished homes sold in the game are the ready-made plans of VCL Studio, word for word.
'use strict';
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..', '..'), B = require(path.join(root, 'tools', 'build_listings.js')), P = globalThis.VCLProject || require(path.join(root, 'studio', 'js', 'vcl-project.js'));

const table = fs.readFileSync(path.join(root, 'core', 'vcl_listings.luau'), 'utf8').match(/L\.TEXT = \[\[\r?\n([\s\S]*?)\]\]/)[1].trim().split(/\r?\n/).map((l) => l.split('|'));

test('every home sold has its file, and the file says what the plan says (else: node tools/build_listings.js)', () => {
  for (const id of Object.keys(B.HOMES)) assert.equal(fs.readFileSync(B.where(id), 'utf8').replace(/\r\n/g, '\n'), B.file(id), id);
  assert.deepEqual(table.map((r) => r[0]).sort(), Object.keys(B.HOMES).sort());
  const files = fs.readdirSync(path.join(root, 'core')).filter((f) => /^vcl_listing_/.test(f)).map((f) => f.slice(12, -5));
  assert.deepEqual(files.sort(), Object.keys(B.HOMES).sort());
});

test('the plans the game tests open every door of are the plans of the Studio (else: node tools/build_door_plans.js)', () => {
  const D = require(path.join(root, 'tools', 'build_door_plans.js'));
  assert.equal(fs.readFileSync(D.where, 'utf8').replace(/\r\n/g, '\n'), D.file());
});

test('its size and its number of pieces are those of the list the player reads', () => {
  for (const r of table) {
    const [plan, density] = B.HOMES[r[0]], sent = P.toRemote(P.Plans.make(plan, '', true, density), 'remote.0', 'x');
    assert.deepEqual([+r[6], +r[7], +r[8]], [sent.w, sent.d, sent.project.items.length], r[0]);
  }
});

test('a file cannot end its own text early, and stays small', () => {
  for (const id of Object.keys(B.HOMES)) {
    assert.ok(!B.text(id).includes(']]') && /^[\x20-\x7e\n]*$/.test(B.text(id)), id);
    assert.ok(B.text(id).length < 5000, id);
  }
});

test('what is said to be included is in the plan: beds, bathrooms, a kitchen, a desk', () => {
  for (const r of table) {
    const [plan, density] = B.HOMES[r[0]], p = P.toRemote(P.Plans.make(plan, '', true, density), 'remote.0', 'x').project;
    const count = (re) => p.items.filter((i) => re.test(p.models[i[0] - 1])).length, said = (re) => { const m = r[11].match(re); return m ? +(m[1] || 1) : 0; };
    assert.equal(count(/toilet_0/), said(/(\d*) ?bathrooms?/i), r[0] + ': bathrooms');
    const beds = said(/(\d*) ?bedrooms?/i);
    assert.ok(count(/_bed_(king|queen|double|twin|single)/) >= Math.max(1, beds), r[0] + ': beds');
    if (/kitchen/i.test(r[11])) assert.ok(count(/fridge/) > 0, r[0] + ': kitchen');
    if (/desk|workspace|office/i.test(r[11])) assert.ok(count(/_desk_/) > 0, r[0] + ': desk');
    if (/glass|window/.test(r[12])) assert.ok(p.finish.windows, r[0] + ': windows');
  }
});
