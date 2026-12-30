// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Writes core/vcl_listing_<id>.luau, one per furnished home sold in the game (core/vcl_listings.luau), from the ready-made
// plans of VCL Studio. Each file is ONE text, read only when the home is bought or previewed: the game keeps a text of
// a few KiB, never a table. Run after a change of these plans:  node tools/build_listings.js
//   --check   writes nothing; ends with an error when a file is not what the plans say (tests/studio/listings.test.js)
'use strict';
const fs = require('fs'), path = require('path'), root = path.dirname(__dirname);
globalThis.window = globalThis;
const P = require(path.join(root, 'studio', 'js', 'vcl-project.js'));

// The home sold -> the plan it is made from, with how many small objects.
const HOMES = {
  starter: ['starter', 'detailed'], motel: ['hotel', 'standard'], minimal: ['minimal', 'detailed'], havana: ['havana', 'detailed'],
  suburban: ['two_bed', 'standard'], family: ['family', 'standard'], ocean: ['ocean', 'detailed'], loft: ['downtown_loft', 'standard'],
  tower: ['signature2', 'standard'], sunset: ['sunset', 'standard'], villa: ['coral_villa', 'standard'], penthouse: ['ocean_penthouse', 'standard'],
};
const rows = (list) => list.map((r) => r.join(',')).join(';');
// The lists of a project as vcl_pack.luau writes them, one "key=value" a line; what stands in every plan is left to the game.
function text(id) {
  const [plan, density] = HOMES[id], sent = P.toRemote(P.Plans.make(plan, '', true, density), 'remote.0', 'x');
  if (!sent.ok) throw new Error(id + ': ' + sent.code);
  const p = sent.project, f = p.finish, out = ['items=' + rows(p.items), 'models=' + p.models.join(',')];
  if (p.walls && p.walls.length) out.push('walls=' + rows(p.walls));
  if (p.doors && p.doors.length) out.push('doors=' + rows(p.doors));
  out.push('finish=' + Object.keys(f).map((k) => k + ':' + f[k]).join(','));
  return out.join('\n');
}
function file(id) {
  return ['-- SPDX-FileCopyrightText: 2026 is2baad', '-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception',
    '-- Additional permission for the game: see LICENSE-EXCEPTION.txt',
    '-- A furnished home sold in the game (vcl_listings.luau). Written by tools/build_listings.js from the plan "' + HOMES[id][0] + '"; do not edit.',
    'return [[', text(id), ']]', ''].join('\n');
}
const where = (id) => path.join(root, 'core', 'vcl_listing_' + id + '.luau');
module.exports = { HOMES, text, file, where };

if (require.main === module) {
  const check = process.argv.includes('--check'); let bad = 0;
  for (const id of Object.keys(HOMES)) {
    const want = file(id), have = fs.existsSync(where(id)) ? fs.readFileSync(where(id), 'utf8').replace(/\r\n/g, '\n') : null;
    if (check) { if (have !== want) { bad++; console.log(path.basename(where(id)) + ' is not up to date'); } } else if (have !== want) fs.writeFileSync(where(id), want);
    console.log(id + ': ' + text(id).length + ' bytes');
  }
  if (bad) process.exitCode = 1;
}
