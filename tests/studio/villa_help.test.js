// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// A villa drawn from nothing by a new player:  node tests/studio/villa_help.test.js
// The page finds the place where the wall can be built, says what is missing and puts it right with one click (js/villa-help.js), and
// a whole house of two storeys is drawn with the pointer, badly on purpose.
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const { openPage, walk, textOf, click, button, change, having, STUDIO, noop } = require('./page.js');
const js = (n) => require(path.join(STUDIO, 'js', n)), VP = js('villa-plan.js'), D = js('villa-doc.js'), R = js('villa-rules.js'), Help = js('villa-help.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0101), (what || '') + ' ' + a + ' is not ' + b), again = (v) => JSON.parse(JSON.stringify(v));

const page = openPage(), { V, S, byId, key } = page, G = V.garage, plan = () => S.doc.villa;
// as a new player has it: the magnet and the grid on
const open = (project) => { V.setMode('2d'); V.load(project || D.start('plot')); S.magnet = true; S.grid = true; S.gsel.clear(); S.tool = 'select'; G.go(0); };
const at = (x, y, more) => Object.assign({ button: 0, buttons: 1, pointerId: 1, clientX: 450 + (x - S.view.cx) * S.view.s, clientY: 300 - (y - S.view.cy) * S.view.s, preventDefault: noop, shiftKey: false, altKey: false }, more || {});
const L = () => byId.plan.listeners, tap = (x, y, more) => { L().pointermove(at(x, y, Object.assign({ buttons: 0 }, more))); L().pointerdown(at(x, y, more)); L().pointerup(at(x, y, more)); };
const drag = (a, b, more) => { L().pointerdown(at(...a, more)); for (let i = 1; i <= 4; i++) L().pointermove(at(a[0] + (b[0] - a[0]) * i / 4, a[1] + (b[1] - a[1]) * i / 4, more)); L().pointerup(at(...b, more)); };
const chip = (name) => { for (const d of walk(byId['villa-parts']).filter((n) => n.tagName === 'DETAILS')) { const b = walk(d).find((n) => n.tagName === 'BUTTON' && n.textContent === name); if (b) return click(b); } assert.fail('no part ' + name); return null; };
const row = (label) => walk(byId.inspector).find((n) => n.className === 'row' && textOf(n).startsWith(label)), field = (label) => row(label).children[1];
const codes = () => again(G.tips().concat(G.found().list).map((q) => q.code)), said = () => String(byId.toast ? byId.toast.textContent : ''), quiet = () => { if (byId.toast) byId.toast.textContent = ''; };
const fix = (code) => { const line = having(byId.audit, 'audit-line').find((n) => n.attrs['data-code'] === code), b = line && button(line, 'Fix it'); assert.ok(b, 'no "Fix it" for ' + code + ' in: ' + textOf(byId.audit)); click(b); };
const gaps = () => R.check(plan()).list.filter((q) => q.code === 'wall_gap');
const level = (name) => click(G.levels().find((b) => b.textContent === name));
const box = (x0, y0, x1, y1) => { G.drawn('wall', '', [x0, y0], [x1, y0]); G.drawn('wall', '', [x1, y0], [x1, y1]); G.drawn('wall', '', [x1, y1], [x0, y1]); G.drawn('wall', '', [x0, y1], [x0, y0]); };
// numbers drawn from a seed: the same at each run
const seeded = (seed) => () => { seed = seed * 16807 % 2147483647; return seed / 2147483647; };
const KINDS = Object.keys(VP.OPENINGS);

// ---- openings ------------------------------------------------------------------------------------------------------------------
test('the stretches the page finds too short are those the game refuses, in 4000 walls', () => {
  const rnd = seeded(7), faults = (w) => { const f = []; R.parts({ raise: 0.1, slabs: [], walls: [w] }, { house: true }, f); return f.length; };
  let short = 0;
  for (let i = 0; i < 4000; i++) {
    const len = VP.r2(1 + rnd() * 26), w = [0, 0, 8, len, 8, []];
    for (let n = 0, from = -VP.T / 2; n < 3; n++) { const k = KINDS[Math.floor(rnd() * KINDS.length)], [a, b] = VP.reach(k), s = VP.r2(from + rnd() * 2.5 - a + 0.005); if (s + b > len - VP.T / 2) break; w[5].push([k, s]); from = s + b; }
    assert.equal(VP.gaps(w).length > 0, faults(w) > 0, JSON.stringify(w)); if (faults(w)) short++;
  }
  assert.ok(short > 500 && short < 3500, String(short));
});
test('an opening goes to the nearest place where the wall can be built ; where there is none, the length that is told is enough', () => {
  const rnd = seeded(11); let none = 0, kept = 0;
  for (let i = 0; i < 1500; i++) {
    const w = [0, 0, 8, VP.r2(1.4 + rnd() * 24), 8];
    for (let n = 0; n < 3; n++) {
      const kind = KINDS[Math.floor(rnd() * KINDS.length)], want = rnd() * w[3], s = VP.fit(w, kind, want);
      if (s === null) {
        none++; const q = VP.wanted(w, kind);
        for (const long of [q.exact, q.from, q.from + 0.4]) if (long > w[3] - 0.02) assert.notEqual(VP.fit([0, 0, 8, long, 8].concat(w[5] ? [w[5]] : []), kind, want), null, JSON.stringify([w, kind, q]));
        continue;
      }
      // no place that is nearer would do, but for the quarter of a metre that brings it flush
      for (let d = 0; d < Math.abs(s - want) - 0.27; d += 0.05) for (const v of [want - d, want + d]) { const t = again(w), at_ = VP.r2(v); (t[5] = t[5] || []).push([kind, at_]); const [a, b] = VP.reach(kind); if (at_ + a < -VP.T / 2 - 0.01 || at_ + b > w[3] - VP.T / 2 + 0.01) continue; assert.ok(VP.gaps(t).length, 'nearer: ' + v + ' than ' + s + ' to ' + want + ' ' + JSON.stringify(w) + kind); }
      (w[5] = w[5] || []).push([kind, s]); assert.equal(VP.gaps(w).length, 0); kept++;
    }
  }
  assert.ok(none > 200 && kept > 1000, none + ' ' + kept);
});
test('wherever one clicks on a wall, drags, types or changes the kind, no wall is left that the game refuses', () => {
  const rnd = seeded(5), some = (l) => l[Math.floor(rnd() * l.length)]; let put = 0, no = 0;
  for (let i = 0; i < 14; i++) {
    open(); const x0 = -3 - rnd() * 6, x1 = 2 + rnd() * 6, y1 = 12 + rnd() * 6; box(VP.r2(x0), 8, VP.r2(x1), VP.r2(y1)); assert.equal(plan().walls.length, 4);
    for (let n = 0; n < 6; n++) {
      const t = rnd(), [x, y] = some([[x0 + (x1 - x0) * t, 8], [x1, 8 + (y1 - 8) * t], [x0 + (x1 - x0) * t, y1], [x0, 8 + (y1 - 8) * t]]), before = VP.text(plan());
      quiet(); chip(VP.OPENINGS[some(KINDS)]); tap(x, y); key('v');
      if (VP.text(plan()) === before) { no++; assert.match(said(), /Click on a wall of this floor|There is no room for it in this wall of [\d.]+ m: it takes [\d.]+ m, .* needs .*[\d.]+ m/); } else put++;
      assert.deepEqual(again(gaps()), [], 'put ' + JSON.stringify(plan().walls));
      const opens = VP.keys(plan()).filter((k) => VP.kindOf(k) === 'open'); if (!opens.length) continue;
      const k = some(opens), b = VP.box(plan(), k); G.pick([k]); drag([b.x, b.y], [b.x + rnd() * 6 - 3, b.y + rnd() * 6 - 3]); assert.deepEqual(again(gaps()), [], 'dragged');
      if (G.pick([k]), S.gsel.size) { change(field('Along the wall'), String(VP.r2(rnd() * 12))); assert.deepEqual(again(gaps()), [], 'typed'); G.pick([k]); field('Kind').listeners.change({ target: { value: some(KINDS) } }); assert.deepEqual(again(gaps()), [], 'another kind'); }
      G.pick([k]); key(some(['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'])); assert.deepEqual(again(gaps()), [], 'pushed');
      const wi = Math.floor(rnd() * 4), w = plan().walls[wi]; G.pick(['wall:' + wi]); drag([w[3], w[4]], [w[3] + rnd() * 4 - 2, w[4] + rnd() * 4 - 2]); assert.deepEqual(again(gaps()), [], 'stretched ' + JSON.stringify([w, plan().walls[wi]]));
      for (let u = 0; u < plan().walls.length; u++) { const q = R.openings(plan().walls[u]).sort((a, c) => a.a - c.a); for (let m = 1; m < q.length; m++) assert.ok(q[m].a >= q[m - 1].b - 0.02, 'one over another'); }
    }
  }
  assert.ok(put > 35 && no > 5, put + ' ' + no);
});
test('a wall with no place for it: the length it needs, and with that length it goes in', () => {
  open(); G.drawn('wall', '', [0, 10], [5, 10]); chip('Sliding doors'); tap(2.5, 10); assert.ok(!plan().walls[0][5]);
  assert.equal(said(), 'There is no room for it in this wall of 5.00 m: it takes 4.03 m, and a piece of wall left beside it is 1.38 m at least. The wall needs exactly 4.03 m, or 5.40 m and more.');
  key('v'); G.pick(['wall:0']); change(field('To X'), '5.4'); chip('Sliding doors'); tap(2.5, 10); assert.equal(plan().walls[0][5].length, 1); assert.deepEqual(again(gaps()), []);
});
test('the arrow keys and a typed step go on to the next place instead of coming back to the same one', () => {
  open(); G.drawn('wall', '', [0, 10], [12, 10]); G.put('open', 'bay', 0, 10, {}); const s = () => plan().walls[0][5][0][1], first = s(); near(first - 2.013, -VP.T / 2);
  G.pick(['open:0:0']); key('ArrowRight'); const next = s(); assert.ok(next > first + 1.3 && next < first + 1.4, String(next)); key('ArrowRight'); near(s(), next + 0.05); key('ArrowLeft'); key('ArrowLeft'); near(s(), first);
  G.pick(['open:0:0']); change(field('Along the wall'), String(first + 0.05)); near(s(), next); assert.match(said(), /nearest place where the wall beside it can be built/);
});
test('two openings that are dragged together keep out of each other', () => {
  open(); G.drawn('wall', '', [0, 10], [14, 10]); G.put('open', 'bay', 0, 10, {}); G.put('open', 'bay', 6, 10, {}); S.gsel = new Set(['open:0:0', 'open:0:1']); drag([6, 10], [9, 10]);
  const q = R.openings(plan().walls[0]); assert.ok(q[0].s > 2 && q[1].a >= q[0].b - 0.02, JSON.stringify(plan().walls[0])); assert.deepEqual(again(gaps()), []);
});
test('a wall filled with windows can always be built ; a wall shorter than a panel is drawn on to its length', () => {
  for (let len = 2; len < 24; len += 0.13) for (const kind of ['ww', 'sl', 'glass']) for (const door of [null, 'bay', 'dw']) {
    const p = { raise: 0.1, slabs: [], walls: [[0, 0, 8, VP.r2(len), 8]] }; if (door) { const s = VP.fit(p.walls[0], door, len / 2); if (s === null) continue; p.walls[0].push([[door, s]]); }
    const n = VP.windows(p, 0, kind); assert.equal(VP.gaps(p.walls[0]).length, 0, len + kind + door); if (!door && len > VP.widthOf(kind) + 1.4) assert.ok(n > 0, len + kind);
  }
  open(); chip('Wall'); drag([0, 10], [0.8, 10]); assert.deepEqual(again(plan().walls[0]), [0, 0, 10, 1.38, 10]); assert.match(said(), /1\.38 m long at least/); assert.deepEqual(again(gaps()), []);
});
test('"Fix it" moves the openings of walls that came so from a file, as little as can be, in one step of undo', () => {
  const bad = (p) => { p.walls = [[0, 0, 10, 12, 10, [['bay', 2.5]]], [0, 0, 20, 12, 20, [['bay', 2.5], ['gate', 9]]], [0, -5, 10, -4, 10], [0, -8, 10, -8, 15, [['bay', 2.4]]]]; };
  open(); G.change((p) => { bad(p); }); assert.ok(gaps().length >= 2); const before = VP.text(plan()); fix('wall_gap');
  assert.deepEqual([...new Set(gaps().map((q) => q.src))], ['wall:3'], 'the last one has no place'); near(plan().walls[0][5][0][1], 1.86); near(plan().walls[2][3], -3.62); assert.ok(textOf(byId.audit).includes('make this wall longer')); assert.ok(!having(byId.audit, 'bad').some((n) => button(n, 'Fix it')));
  key('z', { ctrlKey: true }); assert.equal(VP.text(plan()), before);
});

// ---- the parts on the left, the hint, the messages --------------------------------------------------------------------------------
test('the part that is chosen changes nothing that has a size: the ones beside and under it do not move', () => {
  const css = fs.readFileSync(path.join(STUDIO, 'studio.css'), 'utf8'), rules = [...css.matchAll(/([^{}]*\.chips[^{}]*button\.on[^{}]*)\{([^}]*)\}/g)]; assert.ok(rules.length >= 2);
  for (const [, name, body] of rules) for (const p of body.split(';').map((q) => q.split(':')[0].trim()).filter(Boolean)) assert.ok(['background', 'color', 'border-color', '-webkit-text-stroke', 'box-shadow'].includes(p), name.trim() + ' ' + p);
  assert.match(css, /body\[data-project="villa"\] #audit \.audit-line a \{ white-space: normal;/);
});
test('the tool stays in hand, a click on its part keeps it, the hint says how to put it down, and Esc and V do', () => {
  open(); G.drawn('wall', '', [-9, 10], [9, 10]);
  for (const k of ['Escape', 'v']) {
    chip('Open way'); tap(-5, 10); assert.equal(S.tool, 'v:open:gap'); assert.equal(S.gsel.size, 1); assert.match(G.hint(), /Click on a wall.*Esc or V: back to Select$/); chip('Open way'); assert.equal(S.tool, 'v:open:gap', 'kept'); tap(3, 10);
    assert.equal(plan().walls[0][5].length, 2); key(k); assert.equal(S.tool, 'select'); assert.doesNotMatch(G.hint(), /Esc or V/); G.change((p) => { p.walls[0].length = 5; });
  }
  for (const name of ['Wall', 'Floor slab', 'Stairs', 'Sofa', 'Pillar', 'Hole', 'Hedge', 'Big tree', 'Garden gate', 'Garage for 1 car', 'Balcony or terrace']) { chip(name); assert.match(G.hint(), /Esc or V: back to Select$/, name); key('v'); }
  // from a field too: what was typed there is forgotten
  chip('Open way'); tap(-5, 10); const f = field('Along the wall'), s = f.value; f.value = '7'; f.listeners.keydown({ key: 'Escape', stopPropagation: noop }); assert.equal(f.value, s); assert.equal(S.tool, 'select');
});
test('one level is said as one', () => {
  open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); assert.match(R.facts(plan())[0], /^1 level, about 100 square metres$/); key('Escape'); assert.ok(textOf(byId.inspector).includes('1 level, about')); assert.match(R.facts(VP.preset('coastal'))[0], /^2 levels, /);
});
test('the places one can fall from are one line for each floor', () => {
  open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); G.put('open', 'dw', 0, 8, {}); G.put('stair', '', -4, 10, {}); const falls = G.found().list.filter((q) => q.code === 'fall').length; assert.ok(falls > 10);
  const lines = having(byId.audit, 'audit-line').filter((n) => n.attrs['data-code'] === 'fall'); assert.equal(lines.length, 2); assert.match(textOf(lines[1]), /And \d+ more places there\.$/);
});

// ---- the house ----------------------------------------------------------------------------------------------------------------------
test('walls drawn either way round make the same house: the inside is inside and the corners are closed', () => {
  open(); box(-6, 8, 5, 17); const right = again(plan().walls); open(); const c = [[-6, 8], [-6, 17], [5, 17], [5, 8]];
  G.drawn('wall', '', c[0], c[1]); G.put('open', 'dw', -6, 12, {}); G.drawn('wall', '', c[1], c[2]); G.drawn('wall', '', c[2], c[3]); G.drawn('wall', '', c[0], c[3]);
  const sorted = (l) => l.map((w) => w.slice(0, 5).join()).sort(); assert.deepEqual(again(sorted(plan().walls)), again(sorted(right))); assert.equal(plan().walls[0][5][0][0], 'dm', 'the door stays where it was'); assert.deepEqual(again(gaps()), []);
  assert.equal(Help.orient(VP.preset('coastal'), 0), 0, 'the villas of the game are right already');
});
test('what is missing is said, and "Fix it" lays the floor and the roof, puts the door, the floor above and the stairs', () => {
  open(); box(-6, 8, 5, 17); assert.deepEqual(codes(), ['no_floor', 'no_roof']); fix('no_floor'); assert.deepEqual(again(plan().slabs), [[0, -6.17, 7.83, 5.17, 17.17, 'f']]); fix('no_roof'); assert.equal(plan().slabs[1][5], 'r');
  assert.deepEqual(codes(), ['no_door']); fix('no_door'); assert.equal(plan().walls[0][5].length, 1); assert.deepEqual(codes(), []); assert.ok(textOf(byId.audit).includes('Nothing wrong for the game'));
  G.addFloor(); if (codes().length) fix(codes().includes('no_way') ? 'no_way' : 'no_way_up'); assert.deepEqual(codes(), []); assert.equal(plan().stairs.length, 1); assert.equal(VP.top(plan()), 1);
  for (const id of R.presets()) { const p = VP.whole(VP.preset(id)); assert.deepEqual(Help.advice(p, R.check(p)), [], id); }
});
test('a house in L and one of several rooms get their floor and roof too, only between their walls', () => {
  open(); for (const [a, b] of [[[-7, 8], [7, 8]], [[7, 8], [7, 24]], [[7, 24], [1, 24]], [[1, 24], [1, 16]], [[1, 16], [-7, 16]], [[-7, 16], [-7, 8]], [[1, 8], [1, 16]]]) G.drawn('wall', '', a, b);
  fix('no_floor'); assert.ok(VP.covers(plan(), 0, -3, 12, 'f') && VP.covers(plan(), 0, 4, 20, 'f') && !VP.covers(plan(), 0, -3, 20, 'f')); fix('no_roof'); assert.ok(VP.covers(plan(), 1, -3, 12, 'r') && VP.covers(plan(), 1, 4, 20, 'r')); assert.ok(!codes().includes('slab_small'));
});
test('stairs put before the floor above: the floor opens for them ; moved, turned and deleted, their hole goes with them', () => {
  open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); G.put('open', 'dw', 0, 8, {}); G.put('stair', '', -4, 9.7, {}); const line = codes(); assert.ok(line.includes('stairs_nowhere')); fix('stairs_nowhere'); assert.equal(VP.top(plan()), 1); assert.deepEqual(codes(), ['no_roof']); assert.equal(plan().stairs.length, 1);
  G.go(0); const holes = () => [plan().slabs.filter((s) => s[0] === 1).reduce((t, s) => t + (s[3] - s[1]) * (s[4] - s[2]), 0), plan().rails.length], one = holes(); G.pick(['stair:0']); drag([-4, 12], [3.4, 12.02]);
  near(plan().stairs[0][1], 3.4, 0.1); assert.equal(plan().stairs[0][4], -1, 'the glass is on the side without a wall'); assert.ok(!codes().some((c) => /stairs|way|fall/.test(c)), codes().join()); near(holes()[0], one[0], 2); assert.ok(holes()[1] <= one[1] + 1); assert.ok(VP.covers(plan(), 1, -4, 14, 'f'), 'closed behind them');
  // in the middle of the room one falls from their other side: said once, and they go back beside a wall
  G.pick(['stair:0']); drag([3.4, 12], [0, 12]); assert.ok(codes().includes('fall')); fix('fall'); assert.deepEqual(codes(), ['no_roof']); assert.equal(plan().stairs.length, 1);
  G.pick(['stair:0']); key('Delete'); near(holes()[0], 99, 0.1); assert.equal(plan().rails.length, 0); key('z', { ctrlKey: true }); assert.equal(plan().stairs.length, 1);
  // a hole somebody made by hand stays as it is
  const p = VP.preset('coastal'), q = VP.clone(p); q.stairs = []; Help.follow(q, p); if (!Help.closeAbove(VP.clone(p), p.stairs[0])) assert.deepEqual(q.slabs, p.slabs);
});
test('stairs with no room are put where there is some', () => {
  open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); G.put('open', 'dw', 0, 8, {}); G.addFloor(); level('Roof'); G.drawn('roof', '', [-6, 8], [5, 17]); G.change((p) => { p.stairs = []; p.slabs = p.slabs.filter((s) => s[0] !== 1).concat([[1, -6, 8, 5, 17, 'f']]); p.rails = []; }); G.go(0);
  // clicked in the wall itself, they stand beside it
  G.put('stair', '', -5.5, 8.2, {}); assert.ok(plan().stairs[0][1] - R.STEP.wide / 2 >= -6 + VP.T / 2 - 0.01 && plan().stairs[0][2] >= 8 + VP.T / 2 - 0.01, JSON.stringify(plan().stairs[0])); assert.deepEqual(codes(), []); G.pick(['stair:0']); key('Delete'); assert.ok(codes().includes('no_way_up'));
  G.put('stair', '', 0, 14, {}); assert.ok(codes().includes('stairs_nowhere')); fix('stairs_nowhere'); assert.deepEqual(codes(), []); assert.equal(plan().stairs.length, 1); assert.ok(Math.hypot(plan().stairs[0][1], plan().stairs[0][2] - 14) < 7);
});
test('the top of the stairs between walls without a way out is said, and a way is opened', () => {
  open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); G.put('open', 'dw', 0, 8, {}); G.put('stair', '', -5.4, 8.5, {}); G.addFloor(); fix('no_roof'); assert.deepEqual(codes(), []);
  G.drawn('wall', '', [-2, 8], [-2, 17]); assert.deepEqual(again(G.found().list), [], 'the game itself has no word for it'); assert.deepEqual(codes(), ['closed_off']); assert.match(textOf(byId.audit), /A part of the first floor is closed off by walls/);
  fix('closed_off'); assert.deepEqual(codes(), []); assert.equal(plan().walls[plan().walls.length - 1][5][0][0], 'gap');
  // right at their last step
  const end = plan().stairs[0][2] + VP.RUN + 0.6; G.change((p) => { p.walls[p.walls.length - 1] = [1, -6, end, 5, end]; }); assert.ok(codes().includes('closed_off')); for (let i = 0; i < 2 && codes().length; i++) fix('closed_off'); assert.deepEqual(codes(), []);
});
test('slabs stay as large as their panels ; one that came smaller from a file is made larger', () => {
  open(); G.drawn('slab', '', [0, 10], [5, 12]); G.pick(['slab:0']); drag([5, 12], [3, 11.5]); assert.ok(!codes().includes('slab_small')); G.pick(['slab:0']); change(field('Right'), '2'); assert.ok(!codes().includes('slab_small'));
  G.change((p) => { p.slabs = [[0, 0, 10, 2, 12, 'f']]; }); assert.ok(codes().includes('slab_small')); fix('slab_small'); assert.ok(!codes().includes('slab_small'));
});

// ---- furniture -----------------------------------------------------------------------------------------------------------------------
test('furniture clicked at a wall or in a corner stands with its back to it and never in a wall', () => {
  const rnd = seeded(3); open(); box(-6, 8, 5, 17); G.drawn('slab', '', [-6, 8], [5, 17]); G.drawn('wall', '', [0, 8], [0, 14]);
  for (const [name, id] of [['Double bed', 'bed'], ['Television', 'tv'], ['Kitchen', 'kitchen'], ['Wardrobe', 'wardrobe'], ['Sofa', 'sofa'], ['Bath', 'bath'], ['Fridge', 'fridge'], ['Dining table', 'table'], ['Chair', 'chair'], ['Desk', 'desk'], ['King-size bed', 'bed_king'], ['Shelves', 'shelves']]) {
    chip(name);
    for (let i = 0; i < 14; i++) { const side = Math.floor(rnd() * 4), t = rnd(), off = rnd() * 1.1; tap(...[[-5.9 + 10.8 * t, 8 + off], [-5.9 + 10.8 * t, 17 - off], [-6 + off, 8.1 + 8.8 * t], [5 - off, 8.1 + 8.8 * t]][side]); const c = R.check(plan()).list.filter((q) => q.code === 'in_wall'); assert.deepEqual(again(c), [], name + ' ' + JSON.stringify(plan().items[0])); assert.equal(plan().items[0][0], id); G.change((p) => { p.items = []; }); }
    key('v');
  }
  chip('Double bed'); tap(3, 15.9); near(plan().items[0][2], 17 - VP.T / 2 - 0.02, 0.02); assert.equal(plan().items[0][3], 0); tap(4, 17.05); assert.equal(plan().items[1][3], 0, 'on the wall itself: in the house'); assert.ok(plan().items[1][2] < 17); tap(4.6, 11); assert.equal(plan().items[2][3], 270);
  key('v'); G.pick(['item:0']); drag([3, 16], [3, 9.2]); assert.equal(plan().items[0][3], 180); assert.ok(!R.check(plan()).list.some((q) => q.code === 'in_wall'));
  // Alt: where one wants it ; then one click takes it out
  G.change((p) => { p.items = [['sofa', 4.9, 11, 0, 0, 0]]; }); assert.ok(codes().includes('in_wall')); fix('in_wall'); assert.ok(!codes().includes('in_wall')); near(plan().items[0][2], 11);
});

// ---- the way in from the street --------------------------------------------------------------------------------------------------------
test('one walks along the street to a gate that is not in front of the arrow ; without a gate the garden stays closed', () => {
  const p = VP.whole(VP.preset('suburban')); p.id = 'custom'; p.fences = [['picket', -10.9, 0.8, -6.6, 0.8], ['foot_gate', -6.6, 0.8, -5.4, 0.8], ['picket', -5.4, 0.8, 10.9, 0.8], ['wood', -10.9, 0.8, -10.9, 29], ['wood', 10.9, 0.8, 10.9, 29]]; p.entry = [0, 0.5]; p.items = p.items.filter((q) => q[4] >= 0);
  // (the garage gives on the street through its own opening: the fence crosses its drive, nothing more is asked of it here)
  const street = (q) => R.check(q).list.filter((c) => c.code === 'unreachable' || c.code === 'no_way').map((c) => c.text);
  assert.deepEqual(street(p), []); const hedge = VP.clone(p); hedge.fences[2] = ['hedge', -5.4, 0.8, 10.9, 0.8]; hedge.entry = [3, 0.5]; assert.deepEqual(street(hedge), [], 'the arrow in the hedge itself');
  const none = VP.clone(p); none.fences.splice(1, 1); none.fences[0][3] = -5.4; assert.ok(street(none).length > 3); const behind = VP.clone(p); behind.entry = [0, 20]; assert.deepEqual(street(behind), []);
});

// ---- all of it ------------------------------------------------------------------------------------------------------------------------
test('a new player draws a house of two floors with the pointer: garage, furniture, garden ; the game has nothing to say', () => {
  open(); chip('Wall'); drag([-6, 8], [-6.1, 17]); drag([-6, 17], [5, 17.1]); drag([5, 8], [5.1, 17]); drag([-6, 8], [5, 8.1]);            // the wrong way round
  chip('Floor slab'); drag([-6, 8], [5, 17]); chip('Door and window'); tap(4.2, 8); chip('Sliding doors'); tap(-4, 17); chip('Two windows'); tap(5, 9); chip('Tall windows'); tap(-6, 16.5);
  chip('Wall'); drag([0.5, 8], [0.5, 17]); chip('Open way'); tap(0.5, 16.4); chip('Stairs'); tap(-4, 10); assert.deepEqual(again(gaps()), []);
  level('+ floor'); level('Roof'); chip('Roof slab'); drag([-6, 8], [5, 17]); G.go(0); chip('Garage for 1 car'); tap(8.7, 8); assert.deepEqual(codes(), []);
  chip('Kitchen'); tap(4.4, 16.4); chip('Sofa'); tap(4.5, 13); G.go(1); chip('Double bed'); tap(3, 16); chip('Television'); tap(4.6, 11); chip('Toilet'); tap(-5.4, 8.4); chip('Room name'); tap(3, 12.5); assert.deepEqual(codes(), []);
  chip('Balcony or terrace'); drag([-4, 17], [1, 20]); G.go(-1); chip('Big tree'); tap(-10, 28); chip('Hedge'); drag([-13, 0.8], [5, 0.8]); chip('Garden gate'); tap(-6, 0.8); chip('Ornamental pool'); drag([-6, 23], [2, 28]); chip('Bench'); tap(6, 24); key('v');
  assert.deepEqual(codes(), []); assert.equal(G.check().ok, true); assert.equal(VP.top(plan()), 1); assert.ok(textOf(byId.audit).includes('Nothing wrong for the game'));
  const t = VP.text(D.plan(S.doc)); assert.equal(R.encode(R.decode(t)), t); assert.deepEqual(R.check(R.decode(t)).list, []);
});
console.log('villa_help: ' + passed + ' tests passed');
