// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Compares js/doors.js with what the game's own code answered for the homes of a file: node door_angles.js cases.json
// (written by tests/studio/door_vectors.py; tests/studio/doors.test.js reads door-vectors.json the same way)
'use strict';
const path = require('node:path'), js = path.join(__dirname, '..', '..', 'studio', 'js'), P = require(path.join(js, 'vcl-project.js')), D = require(path.join(js, 'doors.js'));
const same = (a, b) => Math.abs(a - b) < 1e-6, turn = (a, b) => Math.abs(Math.atan2(Math.sin(a - b), Math.cos(a - b))) < 1e-6;
// cases -> { doors, limited, refused, wrong: [text] }
function compare(cases) {
  const out = { doors: 0, slides: 0, pieces: 0, limited: 0, refused: 0, wrong: [] };
  cases.forEach((c, n) => {
    const doc = P.expand(P.blank('free', 'T', c.w, c.d, 2.8)), room = { w: c.w, d: c.d };
    doc.walls = c.walls.map((w, i) => Object.assign({ id: 1000 + i }, w));
    doc.items = c.items.map((it, i) => ({ id: i + 1, model: it.model, x: it.x, y: it.y, z: it.z, angle: it.angle, flags: it.ghost ? P.FLAG.GHOST : 0 }));
    const defOf = (m) => c.defs[m] || null;
    for (const g of c.game) {
      const w = doc.walls[g.wall - 1], tag = 'home ' + (n + 1) + ' wall ' + g.wall + ' opening ' + g.index + ': ', bad = (t) => out.wrong.push(tag + t), d = D.measure(doc, w, g.index - 1, defOf);
      const fits = D.choices(w, g.index - 1, room).map((q) => q.m.id).join(' ');
      if (fits !== g.fits.join(' ')) bad('leaves ' + fits + ' here, ' + g.fits.join(' ') + ' in the game');
      if (!d || !g.place) { if (!d || d.code !== g.why) bad((d && d.code) + ' here, ' + g.why + ' in the game'); else out.refused++; continue; }
      out.doors++;
      if (d.code) { bad(d.code + ' here, it hangs in the game'); continue; }
      const [x, y, z, h, way] = g.place;
      if (!same(d.hinge[0], x) || !same(d.hinge[1], y) || !same(d.z, z) || !turn(d.base, h) || d.turn !== way) bad('hangs at ' + [d.hinge, d.z, d.base, d.turn] + ' here, ' + g.place + ' in the game');
      if (d.m.leaf !== g.leaf) bad('leaf ' + d.m.leaf + ' here, ' + g.leaf + ' in the game');
      if (d.slides && !same(d.wide, g.wide)) bad('goes ' + d.wide + ' m here, ' + g.wide + ' in the game');
      const trim = P.Doors.trim(w, d, room, doc.walls), told = (t) => t.map((q) => (typeof q === 'number' ? q.toFixed(3) : q)).join(' ');
      if (trim.length !== g.trim.length) bad(trim.length + ' pieces round it here, ' + g.trim.length + ' in the game');
      else trim.forEach((t, i) => { const q = g.trim[i]; out.pieces++; if (t.model !== q[0] || !same(t.x, q[1]) || !same(t.y, q[2]) || !same(t.z, q[3]) || !turn(t.angle, q[4]) || !same(t.pitch, q[5]) || !same(t.roll, q[6])) bad('piece ' + told([t.model, t.x, t.y, t.z, t.angle, t.pitch, t.roll]) + ' here, ' + told(q) + ' in the game'); });
      if (d.slides) out.slides++;
      for (const side of d.sides) { if (!same(d.free[side], g.ways[side])) bad(side + ' ' + d.free[side] + ' here, ' + g.ways[side] + ' in the game'); else if (d.free[side] < d.wide - 1e-9) { out.limited++; if (!d.by[side].length) bad(side + ' is stopped by nothing'); } }
    }
  });
  return out;
}
module.exports = compare;
if (require.main === module) {
  const cases = JSON.parse(require('node:fs').readFileSync(process.argv[2], 'utf8')), r = compare(cases);
  console.log(r.wrong.slice(0, 6).join('\n')); console.log(cases.length + ' homes, ' + r.doors + ' doors (' + r.slides + ' slide), ' + r.pieces + ' pieces round them, ' + r.limited + ' turns cut short, ' + r.refused + ' too large: ' + r.wrong.length + ' differ');
  process.exitCode = r.wrong.length ? 1 : 0;
}
