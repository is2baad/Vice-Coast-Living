// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Villas drawn and changed with the real page of the Studio, as the project files it writes, for tests/villa_text.py:
//   node tests/studio/villa_edits.js  ->  [{ "name", "text" (project.villa), "count", "ok", "list" }]
'use strict';
const path = require('node:path'), { openPage, STUDIO } = require('./page.js');
const js = (n) => require(path.join(STUDIO, 'js', n)), D = js('villa-doc.js'), R = js('villa-rules.js');

// A small house from an empty plot: two storeys, stairs, a garage, a garden, a pool. draw(V): the calls the tools make.
function house(G) {
  G.go(0);
  G.drawn('slab', '', [-9, 8], [1, 16]);
  for (const [a, b] of [[[-9, 8], [1, 8]], [[1, 8], [1, 16]], [[1, 16], [-9, 16]], [[-9, 16], [-9, 8]]]) G.drawn('wall', '', a, b);
  G.put('open', 'dw', -5, 8, {}); G.put('open', 'bay', -4, 16, {});
  G.go(1); G.drawn('roof', '', [-9.3, 7.7], [1.3, 16.3]);
  G.addFloor();                                                              // the roof goes up, the walls are copied, the doors that would open on nothing become windows
  G.go(0); G.put('stair', '', -7.3, 8.9, {});
}
const EDITS = [
  ['drawn from an empty plot', () => D.start('plot'), (G) => house(G)],
  ['with a garage', () => D.start('plot'), (G) => { house(G); G.go(0); G.put('garage', '', 5, 8, {}); G.put('kit', 'repair', 7.5, 11, {}); }],
  ['a pool, trees and a fence', () => D.preset('suburban'), (G) => { G.drawn('pool', '', [-8, 21], [-2, 26]); G.go(-1); G.put('item', 'palm_low', 8, 26, {}); G.drawn('fence', 'picket', [-10, 1], [-4, 1]); }],
  ['moved, turned, renamed', () => D.preset('coastal'), (G) => { G.pick(['item:0']); G.rotate(33); G.change((p) => { p.items[1][1] += 0.37; p.rooms[0][3] = 'Music room'; p.raise = 0.12; }, true); G.pick(['wall:0']); G.flip('wall:0'); }],
  ['painted', () => D.preset('suburban'), (G) => { G.change((p) => { const VP = js('villa-plan.js'); VP.paint(p, 0, 'terracotta'); VP.paint(p, 3, 'sand'); return true; }); }],
  ['a floor less', () => D.preset('mansion'), (G) => { G.change((p) => js('villa-plan.js').removeFloor(p)); }],
  ['a floor more', () => D.preset('suburban'), (G) => { G.addFloor(); }],
  ['gates, paths, a garage alone, a balcony', () => D.start('plot'), (G) => { house(G); G.go(1); G.drawn('terrace', '', [1.1, 9], [4.1, 14]); G.go(0); G.put('garage', '2', 7.5, 22, {}); G.drawn('fence', 'picket', [-13.5, 0.3], [13.5, 0.3]); G.put('fgate', 'car_gate', 7.5, 0.3, {}); G.put('fgate', 'foot_gate', -5, 0.3, {}); G.go(-1); for (let i = 0; i < 6; i++) G.put('item', 'path', -5, 1.5 + i, {}); for (const [k, x, y] of [['paving', -8, 21], ['fountain', -8, 21], ['gazebo', -10, 28], ['hoop', 0, 35]]) G.put('item', k, x, y, {}); }],
  ['joined, painted, its windows', () => D.preset('coastal'), (G) => { G.change((p) => { const VP = js('villa-plan.js'); VP.paintAll(p, 'sand'); return true; }); G.tidy(); }],
];
function make([name, project, edit]) {
  const page = openPage(), { V, S } = page;
  V.load(project()); S.grid = false; S.magnet = false;
  edit(V.garage, page);
  const p = D.pack(S.doc), c = R.check(R.decode(p.villa));
  return { name, text: p.villa, count: c.count, ok: c.ok, list: c.list.map((q) => q.text), project: p };
}
module.exports = { EDITS, make, house };
if (require.main === module) process.stdout.write(JSON.stringify(EDITS.map(make).map(({ project, ...r }) => r)));
