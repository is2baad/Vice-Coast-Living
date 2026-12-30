// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// One villa changed with the real page of VCL Studio, for tests/villa_roundtrip.py:  node villa_trip.js <edit>  (the text of a plan, or
// nothing for a new one, comes on the standard input)  ->  { "text", "ok", "count", "list", "value" }
'use strict';
const path = require('node:path'), { openPage, STUDIO } = require('./page.js'), { house } = require('./villa_edits.js');
const js = (n) => require(path.join(STUDIO, 'js', n)), D = js('villa-doc.js'), R = js('villa-rules.js'), VP = js('villa-plan.js');
const EDITS = {
  // a balcony, a gate, a pool moved, a garden, all of it painted
  dress(G, S) {
    G.go(-1); G.put('item', 'fountain', -9, 32, {}); for (let i = 0; i < 3; i++) G.put('item', 'path', 0, 1.5 + i, {});
    G.change((p) => VP.paintAll(p, 'sand') > 0); S.doc.property.name = 'Dressed';
  },
  // the stairs somewhere else, and the floor they arrive on opened for them
  stairs(G, S) { G.go(0); G.pick(['stair:0']); G.change((p) => { const s = p.stairs[0]; s[1] = Math.round((s[1] + 0.35) * 100) / 100; VP.openAbove(p, s); }); S.doc.property.name = 'Stairs moved'; },
  // the storey upstairs is taken out
  low(G, S) { G.change((p) => VP.removeFloor(p)); S.doc.property.name = 'Low house'; },
  no_garage(G, S) { G.change((p) => { delete p.garage; }); S.doc.property.name = 'No garage'; },
  wrong(G, S) { G.change((p) => { p.walls[0].length = 5; for (const w of p.walls) if (w[0] === 0) w.length = 5; }, true); S.doc.property.name = 'No door'; },
  // from an empty plot: two storeys, stairs, a balcony, a garage for two cars, a fence with its gates, a garden
  drawn(G, S) {
    house(G); G.go(1); G.drawn('terrace', '', [1.1, 9], [4.1, 14]); G.put('open', 'bay', 1, 12, {}); G.go(0); G.put('garage', '2', 8.5, 20, {}); G.drawn('fence', 'picket', [-13.5, 0.3], [13.5, 0.3]);
    G.put('fgate', 'car_gate', 8.5, 0.3, {}); G.put('fgate', 'foot_gate', -5, 0.3, {}); G.go(-1); G.put('item', 'tree', -8, 28, {}); G.put('item', 'gazebo', -1, 30, {}); G.drawn('pool', '', [-11, 19], [-5, 24]);
    G.go(0); G.put('room', '', -4, 14, {}); G.go(1); G.put('room', '', -4, 9.5, {}); G.put('item', 'bed', -3, 15, {}); G.go(0); G.put('item', 'sofa', -2, 12, {}); S.doc.property.name = 'Drawn by hand';
  },
};
function edit(name, text) {
  const page = openPage(), { V, S } = page;
  V.load(text ? D.make(VP.decode(text), VP.decode(text).name) : D.start('plot')); S.grid = false; S.magnet = false;
  EDITS[name](V.garage, S);
  const file = JSON.parse(JSON.stringify(D.pack(S.doc)));                         // as it is saved, and opened again
  V.load(file);
  const p = D.plan(S.doc), c = R.check(p);
  return { text: VP.text(p), ok: c.ok, count: c.count, list: c.list.map((q) => q.text), value: R.value(p) };
}
let sent = '';
process.stdin.on('data', (d) => { sent += d; }).on('end', () => process.stdout.write(JSON.stringify(edit(process.argv[2], sent))));
