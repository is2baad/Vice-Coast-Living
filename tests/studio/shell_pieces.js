// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// What the Studio makes of homes written in a file, one JSON answer: node tests/studio/shell_pieces.js cases.json
// (used by tests/studio/shell_vectors.py, which asks the game's own code the same thing)
'use strict';
const path = require('node:path'), js = path.join(__dirname, '..', '..', 'studio', 'js'), P = require(path.join(js, 'vcl-project.js')), B = require(path.join(js, 'build.js'));
function answer(c) {
  const room = { w: c.w, d: c.d }, r = B.plan(c.w, c.d, { finish: c.finish, walls: c.walls, items: c.items }); let doors = 0;
  const walls = c.walls.map((w) => { const b = P.wallBuilt(w, room); w.openings.forEach((o, i) => { const d = o.door ? P.Doors.place(w, b.openings[i], o.door) : null; if (d && !d.code) doors += (d.frame ? 2 : 1) + P.Doors.trim(w, d, room, c.walls).length; }); return P.wallPanels(w, room).length + P.wallCores(w, room).length; });
  return { list: r.list.map((p) => [p.m, p.x, p.y, p.z, p.yaw, p.pitch || 0, p.roll || 0, p.kind, p.hidden ? 1 : 0, p.lamp && p.lamp.glow ? p.lamp.glow : 0]), height: r.height, plain: r.plain.join(' and '), walls, doors };
}
module.exports = answer;
if (require.main === module) process.stdout.write(JSON.stringify(JSON.parse(require('node:fs').readFileSync(process.argv[2], 'utf8')).map(answer)));
