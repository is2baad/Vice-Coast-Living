// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// What js/garage-rules.js answers for the plans of a file, for parking_vectors.py:  node parking_answers.js plans.json
'use strict';
const R = require('../../studio/js/garage-rules.js'), deg = (v) => (v || 0) * 180 / Math.PI;
const FRAME = { x: 120.5, y: -340.25, z: 12.5, heading: 0.7 };
const piece = (p) => [p.model, p.x, p.y, p.z, deg(p.heading), deg(p.pitch), deg(p.roll), p.kind, p.lift || 0];
function answer(plan) {
  const c = R.check(plan), text = R.encode(plan), back = R.read(text);
  return { ok: c.ok, bare: c.bare || '', list: c.list.map((q) => [q.code, q.n || 0, q.text]), pieces: R.pieces(plan, FRAME, { kit: { repair: true, paint: true, custom: true, workshop: true } }).map(piece),
    lean: R.pieces(plan, FRAME, { cabin: false, lobby: false, dress: false, gear: { wash: true } }).length, text, again: back.plan ? R.encode(back.plan) : back.why };
}
module.exports = { answer, FRAME };
if (require.main === module) process.stdout.write(JSON.stringify(JSON.parse(require('node:fs').readFileSync(process.argv[2], 'utf8')).map(answer)));
