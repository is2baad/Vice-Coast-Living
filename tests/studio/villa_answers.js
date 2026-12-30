// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// What js/villa-rules.js answers for the villas of a file, for villa_vectors.py:  node villa_answers.js plans.json
'use strict';
const R = require('../../studio/js/villa-rules.js'), deg = (v) => (v || 0) * 180 / Math.PI;
const FRAME = { x: 120.5, y: -340.25, z: 12.5, heading: 0.7 };
const piece = (p) => [p.model, p.x, p.y, p.z, deg(p.heading), deg(p.pitch), deg(p.roll), p.kind, p.lift || 0, p.storey === undefined ? -1 : p.storey];
function answer(plan) {
  const c = R.check(plan), text = R.encode(plan), back = R.read(text), water = R.water(plan, () => true);
  return { ok: c.ok, count: c.count, list: c.list.map((q) => [q.code, q.text]), pieces: R.pieces(plan, FRAME).map(piece), wet: R.pieces(plan, FRAME, { garden: true }, water).map(piece),
    text, again: back.plan ? R.encode(back.plan) : back.why, facts: R.facts(plan), value: R.value(plan), works: R.works(R.value(plan), 1234567) };
}
module.exports = { answer, FRAME };
if (require.main === module) process.stdout.write(JSON.stringify(JSON.parse(require('node:fs').readFileSync(process.argv[2], 'utf8')).map(answer)));
