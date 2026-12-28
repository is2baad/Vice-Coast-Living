// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Writes tests/luau/lib/vcl_door_plans.luau: the ready-made plans of VCL Studio that are not sold as homes
// (tools/build_listings.js), for the test that opens and shuts every inner door (vcl_inner_doors_walk.test.luau).
// Run after a change of these plans:  node tools/build_door_plans.js
//   --check   writes nothing; ends with an error when the file is not what the plans say (tests/studio/listings.test.js)
'use strict';
const fs = require('fs'), path = require('path'), root = path.dirname(__dirname);
globalThis.window = globalThis;
const P = require(path.join(root, 'studio', 'js', 'vcl-project.js'));
const { HOMES } = require('./build_listings.js');

const rows = (list) => list.map((r) => r.join(',')).join(';');
function file() {
  const sold = new Set(Object.values(HOMES).map(([plan, density]) => plan + ' ' + density));
  const out = ['-- SPDX-FileCopyrightText: 2026 is2baad', '-- SPDX-License-Identifier: GPL-3.0-or-later',
    '-- Written by tools/build_door_plans.js from the ready-made plans of VCL Studio; do not edit.', 'return {'];
  for (const plan of P.Plans.list()) {
    // A plan without levels is the same whatever is asked.
    if (sold.has(plan.id + ' detailed') || (!plan.levels && sold.has(plan.id + ' standard'))) continue;
    const p = P.toRemote(P.Plans.make(plan.id, '', true, 'detailed'), 'remote.0', 'x').project;
    out.push('{ id = "' + plan.id + '", w = ' + plan.width + ', d = ' + plan.depth + ', text = [[', 'items=' + rows(p.items), 'models=' + p.models.join(','),
      'walls=' + rows(p.walls || []), 'doors=' + rows(p.doors || []), ']] },');
  }
  return out.concat(['}', '']).join('\n');
}
const where = path.join(root, 'tests', 'luau', 'lib', 'vcl_door_plans.luau');
module.exports = { file, where };

if (require.main === module) {
  const want = file(), have = fs.existsSync(where) ? fs.readFileSync(where, 'utf8').replace(/\r\n/g, '\n') : null;
  if (!process.argv.includes('--check')) fs.writeFileSync(where, want);
  else if (have !== want) { console.log(path.basename(where) + ' is not up to date'); process.exitCode = 1; }
}
