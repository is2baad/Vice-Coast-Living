// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: a hand for who draws a villa from nothing. What is still missing in it, what the page can put right by itself with one
// click ("Fix it"), walls whose inside is inside, a hole that follows its stairs. The rules stay those of js/villa-rules.js: a
// correction is kept only when they find it good. No DOM: the browser (window.VCLVillaHelp) and Node.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./villa-plan.js'), require('./villa-rules.js'));
  else root.VCLVillaHelp = factory(root.VCLVillaPlan, root.VCLVillaRules);
})(typeof self !== 'undefined' ? self : this, function (VP, R) {
  'use strict';
  const { abs, min, max, hypot } = Math, { r2, T, RUN, PANEL, clone } = VP, HALF = R.STEP.wide / 2, same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  const inside = (q, x, y, m) => x > q[0] - (m || 0) && x < q[2] + (m || 0) && y > q[1] - (m || 0) && y < q[3] + (m || 0);

  // ---- the rooms of a storey, as rectangles between its walls: [x0, y0, x1, y1]. Only for walls that are square with the plot -----------
  function rooms(plan, k) {
    const walls = plan.walls.filter((w) => w[0] === k), lines = (i) => walls.flatMap((w) => [w[i], w[i + 2]]).sort((a, b) => a - b).filter((v, n, l) => n === 0 || v - l[n - 1] > 0.05);
    if (walls.length < 3 || walls.some((w) => min(abs(w[1] - w[3]), abs(w[2] - w[4])) > 0.05)) return [];
    const xs = lines(1), ys = lines(2);
    const merged = (us, vs, flip) => {
      const out = [];
      for (let j = 0; j + 1 < vs.length; j++) {
        let from = null;
        for (let i = 0; i < us.length; i++) {
          const u = (us[i] + us[i + 1]) / 2, v = (vs[j] + vs[j + 1]) / 2, room = i + 1 < us.length && VP.indoors(plan, k, flip ? v : u, flip ? u : v);
          if (room && from === null) from = us[i];
          if (room || from === null) continue;
          const over = out.find((q) => q[0] === from && q[2] === us[i] && q[3] === vs[j]);
          if (over) over[3] = vs[j + 1]; else out.push([from, vs[j], us[i], vs[j + 1]]);
          from = null;
        }
      }
      return flip ? out.map((q) => [q[1], q[0], q[3], q[2]]) : out;
    };
    const ways = [merged(xs, ys), merged(ys, xs, true)], poor = (l) => l.filter((q) => !VP.covered(q)).length;
    return poor(ways[1]) < poor(ways[0]) || (poor(ways[1]) === poor(ways[0]) && ways[1].length < ways[0].length) ? ways[1] : ways[0];
  }
  // The slabs that cover them, up to the outer face of the walls.
  const OUT = 0.17;
  function plates(plan, k) {
    const all = rooms(plan, k), free = (x, y) => !all.some((q) => inside(q, x, y));
    return all.filter(VP.covered).map((q) => { const [x0, y0, x1, y1] = q, x = (x0 + x1) / 2, y = (y0 + y1) / 2; return [free(x0 - 0.1, y) ? x0 - OUT : x0, free(x, y0 - 0.1) ? y0 - OUT : y0, free(x1 + 0.1, y) ? x1 + OUT : x1, free(x, y1 + 0.1) ? y1 + OUT : y1].map(r2); });
  }
  // Those of a storey with nothing at all on level `up`: under a hole for the stairs the rest is there.
  const bare = (plan, k, up, kind) => rooms(plan, k).filter((q) => VP.covered(q) && ![1, 3, 5].some((i) => [1, 3, 5].some((j) => VP.covers(plan, up, q[0] + (q[2] - q[0]) * i / 6, q[1] + (q[3] - q[1]) * j / 6, kind))));
  function lay(plan, k, up, kind) {
    const missing = bare(plan, k, up, kind), some = plates(plan, k).filter((q) => missing.some((m) => inside(q, (m[0] + m[2]) / 2, (m[1] + m[3]) / 2)));
    // a floor takes the place of the roof that was there
    if (kind === 'f') plan.slabs = plan.slabs.filter((s) => !(s[0] === up && s[5] === 'r' && some.some((q) => inside(q, (s[1] + s[3]) / 2, (s[2] + s[4]) / 2))));
    for (const q of some) plan.slabs.push([up, ...q, kind]);
    if (kind === 'f') for (const s of plan.stairs) if (s[0] === up - 1) VP.openAbove(plan, s);
    return some.length > 0;
  }

  // ---- the walls that go round the house: their inside is inside, whichever way they were drawn, and their corners are closed ----------
  // Turned over: a door and window change places with it.
  function over(w) {
    const len = R.line(w)[0], SWAP = { dw: 'dm', dm: 'dw' }, n = [w[0], w[3], w[4], w[1], w[2]];
    if (w[5]) {
      n[5] = w[5].map((q) => { const c = clone(q); c[0] = SWAP[q[0]] || q[0]; const [a, b] = VP.reach(c[0], c[2]); c[1] = r2(max(-T / 2 - a, min(len - T / 2 - b, len - q[1]))); return c; });
      if (VP.gaps(n).length && !VP.gaps(w).length) n[5] = VP.arrange(n) || n[5];
    }
    return n;
  }
  function orient(plan, k) {
    let n = 0;
    plan.walls.forEach((w, i) => {
      if (w[0] !== k || VP.paintOf(plan, i).length) return;
      const [len, dx, dy] = R.line(w), side = (s) => [1, 3, 5].filter((t) => VP.indoors(plan, k, w[1] + dx * len * t / 6 - dy * 0.4 * s, w[2] + dy * len * t / 6 + dx * 0.4 * s)).length;
      if (side(1) === 0 && side(-1) === 3) { plan.walls[i] = over(w); n++; }
    });
    return n;
  }

  // ---- the hole over a flight of stairs goes with it ---------------------------------------------------------------------------------------
  // The floor as it was before that hole was cut, with the guards that came with it. Only when cutting it again gives exactly what is there
  // now: a floor somebody arranged by hand is left alone. false: nothing was closed.
  function closeAbove(plan, s) {
    const k = s[0] + 1, b = VP.stairBox(s), [fx, fy] = VP.fwd(s[3]), xs = VP.corners(b).map((p) => p[0]), ys = VP.corners(b).map((p) => p[1]);
    const hole = [min(...xs), min(...ys), max(...xs), max(...ys)];
    // (the flight without its first two metres, js/villa-plan.js openAbove)
    if (fx > 0.5) hole[0] += 2; else if (fx < -0.5) hole[2] -= 2; else if (fy > 0) hole[1] += 2; else hole[3] -= 2;
    const near = plan.slabs.filter((q) => q[0] === k && q[5] === 'f' && q[1] < hole[2] + PANEL && q[3] > hole[0] - PANEL && q[2] < hole[3] + PANEL && q[4] > hole[1] - PANEL);
    if (!near.length || near.length > 6) return false;
    const sorted = (l) => l.map((q) => q.join()).sort(), rails = (p) => { const q = Object.assign({}, p, { rails: p.rails.filter((r) => !mineOf(p, r)) }); VP.guard(q, s); return q.rails.slice(p.rails.filter((r) => !mineOf(p, r)).length); };
    const [cx, cy] = [(hole[0] + hole[2]) / 2, (hole[1] + hole[3]) / 2], mineOf = (p, r) => r[0] === k && !r[5] && [[r[1], r[2]], [r[3], r[4]]].every(([x, y]) => abs(x - cx) < (hole[2] - hole[0]) / 2 + 1.8 && abs(y - cy) < (hole[3] - hole[1]) / 2 + 1.8);
    // a strip too narrow for a panel went with the hole: the slab went on to where the others end
    const edge = (i, v, way) => plan.slabs.reduce((far, q) => ((q[i] - v) * way > 0.02 && (q[i] - v) * way < PANEL && (q[i] - far) * way > 0 ? q[i] : far), v);
    for (let n = (2 << near.length) - 1; n > 1; n--) {
      const m = n >> 1, some = near.filter((q, i) => m >> i & 1), all = some.map((q) => q.slice(1, 5)).concat([hole]), box = [min(...all.map((q) => q[0])), min(...all.map((q) => q[1])), max(...all.map((q) => q[2])), max(...all.map((q) => q[3]))];
      const whole = [k, ...(n & 1 ? [edge(1, box[0], -1), edge(2, box[1], -1), edge(3, box[2], 1), edge(4, box[3], 1)] : box).map(r2), 'f'];
      const p = Object.assign({}, plan, { slabs: [whole], rails: [] });
      if (!VP.cut(p, k, ...hole, 'f') || !same(sorted(p.slabs), sorted(some))) continue;
      const own = rails(plan);
      plan.slabs = plan.slabs.filter((q) => !some.includes(q)).concat([whole]);
      plan.rails = plan.rails.filter((r) => !own.some((o) => o.every((v, i) => abs(v - r[i]) < 0.03)));
      return true;
    }
    return false;
  }
  // The side of a flight that takes the glass: the one without a wall. (The left one only when a wall is on the right.)
  function sideOf(plan, s) {
    const [fx, fy] = VP.fwd(s[3]), [rx, ry] = VP.right(s[3]);
    const wall = (e) => { const x = s[1] + fx * 1.6 + rx * e * (HALF + 0.3), y = s[2] + fy * 1.6 + ry * e * (HALF + 0.3); return plan.walls.some((w) => { if (w[0] !== s[0]) return false; const [l, dx, dy] = R.line(w), t = (x - w[1]) * dx + (y - w[2]) * dy; return t > -0.2 && t < l + 0.2 && abs((x - w[1]) * -dy + (y - w[2]) * dx) < 0.5; }); };
    return wall(1) && !wall(-1) ? -1 : 2;
  }
  // After a change: stairs that were moved, turned or taken away, and nothing else of the floors.
  function follow(plan, before) {
    if (same(plan.stairs, before.stairs) || !same(plan.slabs, before.slabs) || plan.stairs.length > before.stairs.length) return;
    const gone = before.stairs.filter((s, i) => (plan.stairs.length === before.stairs.length ? !same(s.slice(0, 4), plan.stairs[i].slice(0, 4)) : !plan.stairs.some((t) => same(s, t))));
    // the glass changes sides with the wall, unless somebody chose its side
    if (plan.stairs.length === before.stairs.length) plan.stairs.forEach((s, i) => { const b = before.stairs[i]; if (gone.includes(b) && b[4] === s[4] && b[4] === sideOf(before, b)) s[4] = sideOf(plan, s); });
    const back = gone.filter((s) => closeAbove(plan, s));
    if (plan.stairs.length < before.stairs.length || !back.length) return;
    before.stairs.forEach((s, i) => { if (back.includes(s)) VP.openAbove(plan, plan.stairs[i]); });
  }

  // ---- a place for stairs --------------------------------------------------------------------------------------------------------------------
  // Where a flight from storey k goes up without crossing anything: room before its first step and after its last one, a floor at its top.
  // near: [x, y, yaw], the nearest first ; else along the walls first.
  const BEFORE = 0.8, AFTER = 0.85;
  function spots(plan, k, near) {
    const zone = (x, y, yaw, a, b, h) => { const [fx, fy] = VP.fwd(yaw), [rx, ry] = VP.right(yaw), u = [x + fx * a - rx * h, y + fy * a - ry * h], v = [x + fx * b + rx * h, y + fy * b + ry * h]; return [min(u[0], v[0]), min(u[1], v[1]), max(u[0], v[0]), max(u[1], v[1])]; };
    const wallsOf = (n) => plan.walls.filter((w) => w[0] === n).map((w) => [min(w[1], w[3]) - T / 2, min(w[2], w[4]) - T / 2, max(w[1], w[3]) + T / 2, max(w[2], w[4]) + T / 2]);
    const boxOf = (b) => { const c = VP.corners(b), xs = c.map((p) => p[0]), ys = c.map((p) => p[1]); return [min(...xs), min(...ys), max(...xs), max(...ys)]; };
    const things = (n) => plan.items.filter((t) => t[4] === n && !(VP.sizeOf(t[0]).hi[2] < 0.05) && (t[5] || 0) < 1).map((t) => boxOf(VP.itemBox(t))).concat(plan.posts.filter((p) => p[0] === n).map((p) => [p[1] - 0.3, p[2] - 0.3, p[1] + 0.3, p[2] + 0.3]));
    // what one goes through stays free on both sides
    const doors = (n) => plan.walls.filter((w) => w[0] === n).flatMap((w) => R.openings(w).filter((q) => ['dw', 'dm', 'bay', 'gap'].includes(q.kind)).map((q) => { const [, dx, dy] = R.line(w), h = q.k.holes ? q.k.holes.find((z) => z[2] < 0.1) : null, a = h && q.kind !== 'bay' ? (q.k.mirror ? q.s - h[1] : q.s + h[0]) : q.a, b = h && q.kind !== 'bay' ? (q.k.mirror ? q.s - h[0] : q.s + h[1]) : q.b; return boxOf(VP.lineBox(w[1] + dx * a, w[2] + dy * a, w[1] + dx * b, w[2] + dy * b, 2.4)); }));
    const hit = (list, z) => list.some((q) => min(q[2], z[2]) - max(q[0], z[0]) > 0.02 && min(q[3], z[3]) - max(q[1], z[1]) > 0.02);
    const low = wallsOf(k), solid = low.concat(things(k), plan.stairs.filter((s) => s[0] === k).map((s) => boxOf(VP.stairBox(s)))), high = wallsOf(k + 1), upper = high.concat(things(k + 1)), ways = doors(k), found = [], all = rooms(plan, k);
    if (!all.length) return [];
    const reachX = [min(...all.map((q) => q[0])), max(...all.map((q) => q[2]))], reachY = [min(...all.map((q) => q[1])), max(...all.map((q) => q[3]))];
    // along every wall of the storey, and every half metre between
    const lines = (i, [from, to], d) => { const out = low.flatMap((q) => [q[i] - d, q[i + 2] + d]); for (let v = from + d; v < to; v += 0.5) out.push(v); return [...new Set(out.map(r2))].filter((v) => v > from && v < to); };
    for (const yaw of [0, 90, 180, 270]) {
      const [fx, fy] = VP.fwd(yaw), side = HALF + 0.03, along = abs(fx) > 0.5 ? 1 : -1;
      const us = lines(along > 0 ? 1 : 0, along > 0 ? reachY : reachX, side), vs = lines(along > 0 ? 0 : 1, along > 0 ? reachX : reachY, 0.95).concat(lines(along > 0 ? 0 : 1, along > 0 ? reachX : reachY, RUN + AFTER + 0.05));
      for (const u of us) for (const v of new Set(vs)) {
        const x = along > 0 ? v : u, y = along > 0 ? u : v, flight = zone(x, y, yaw, 0, RUN, HALF), way = zone(x, y, yaw, -BEFORE, RUN + AFTER, HALF - 0.4);
        if (!all.some((q) => inside(q, x, y)) || hit(solid, flight) || hit(low, zone(x, y, yaw, -BEFORE, 0.1, HALF - 0.4)) || hit(ways, flight) || hit(upper, zone(x, y, yaw, 2, RUN, HALF)) || hit(high, way)) continue;
        const end = [x + fx * (RUN + 0.4), y + fy * (RUN + 0.4)], beside = (e) => { const [rx, ry] = VP.right(yaw), z = [x + fx * RUN / 2 + rx * e * (HALF + 0.1), y + fy * RUN / 2 + ry * e * (HALF + 0.1)]; return low.some((q) => inside(q, z[0], z[1])); };
        if (!VP.covers(plan, k + 1, ...end, 'f')) continue;
        const r = beside(1), l = beside(-1);
        if (!r && !l) continue;                                                       // glass on one side only: one would fall from the other
        const turn = near ? abs(((yaw - near[2]) % 360 + 540) % 360 - 180) : 0;
        found.push({ s: [k, x, y, yaw, r ? (l ? 0 : -1) : 2], cost: near ? hypot(x - near[0], y - near[1]) + turn / 60 : hypot(x + fx * RUN / 2 - (reachX[0] + reachX[1]) / 2, y + fy * RUN / 2 - (reachY[0] + reachY[1]) / 2) / 100 });
      }
    }
    return found.sort((a, b) => a.cost - b.cost).map((q) => q.s);
  }
  // Whether there is one, once the flight number i and its hole are gone.
  function roomFor(plan, k, i) { const p = clone(plan); if (i !== undefined) closeAbove(p, p.stairs.splice(i, 1)[0]); return spots(p, k).length > 0; }
  // Puts a flight from storey k where one can really walk up it ; instead: the number of the one that is taken away. A new plan, or null.
  function climb(plan, k, instead) {
    const base = clone(plan), old = instead === undefined ? null : base.stairs[instead];
    if (old) { base.stairs.splice(instead, 1); closeAbove(base, old); }
    const most = R.check(plan).list.length, tried = [];
    for (const s of spots(base, k, old && [old[1], old[2], old[3]])) {
      if (tried.length >= 16) break;
      if (tried.some((t) => t[3] === s[3] && hypot(t[1] - s[1], t[2] - s[2]) < 0.6)) continue;
      tried.push(s);
      const p = clone(base), t = VP.stairsAt(p, s);
      p.stairs.splice(old ? instead : p.stairs.length, 0, t); VP.openAbove(p, t);
      const c = R.check(p), said = VP.advice(p, c);
      if (c.list.length <= most && !c.list.some((q) => q.code === 'fall') && !said.some((q) => /^stairs_/.test(q.code) && q.src === 'stair:' + (old ? instead : p.stairs.length - 1)) && !said.some((q) => q.code === 'no_way_up' && q.k === k + 1)) return p;
    }
    return null;
  }

  // ---- what is still missing, and what can be put right with one click --------------------------------------------------------------------
  // The parts of a storey with walls round them where one could stand and where the walk never came: [{ k, x, y, cells }], from about two
  // square metres on. any: whether the walk came anywhere between its walls.
  const CELL = R.BODY.cell, FEW = 32;
  function shut(plan, c, k) {
    const z = R.level(plan, k), slot = Math.floor(z / 0.15 + 0.5), free = new Set(), key = (a, b) => (a + 500) * 1000 + b + 500, out = [];
    let any = false;
    for (const q of rooms(plan, k)) for (let a = Math.ceil(q[0] / CELL); a * CELL < q[2]; a++) for (let b = Math.ceil(q[1] / CELL); b * CELL < q[3]; b++) {
      const been = c.been.get(key(a, b)), x = a * CELL, y = b * CELL;
      if (been && [slot - 1, slot, slot + 1].some((v) => been.has(v))) any = true;
      else if (VP.covers(plan, k, x, y, 'f') && abs(c.body.ground(x, y, z + 0.1) - z) < 0.16 && c.body.fits(x, y, z)) free.add(key(a, b));
    }
    while (free.size) {
      const cells = [free.values().next().value];
      free.delete(cells[0]);
      for (let i = 0; i < cells.length; i++) for (const d of [1, -1, 1000, -1000]) if (free.delete(cells[i] + d)) cells.push(cells[i] + d);
      if (cells.length < FEW) continue;
      const at = cells.map((v) => [(Math.floor(v / 1000) - 500) * CELL, (v % 1000 - 500) * CELL]), mx = at.reduce((t, p) => t + p[0], 0) / at.length, my = at.reduce((t, p) => t + p[1], 0) / at.length, mid = at.reduce((p, q) => (hypot(q[0] - mx, q[1] - my) < hypot(p[0] - mx, p[1] - my) ? q : p));
      out.push({ k, x: mid[0], y: mid[1], cells: new Set(cells) });
    }
    return { any, parts: out.sort((p, q) => q.cells.size - p.cells.size) };
  }
  // Without its furniture: a corner behind a bed is not closed off by walls.
  const emptied = (plan) => (plan.items.length ? Object.assign({}, plan, { items: [] }) : plan);
  // A way through one of the walls between a closed part and where one walks: an open way inside, a door in a wall that looks out. Kept
  // when the walk then comes in. The changed plan, or null.
  function way(plan, k, x, y) {
    const c = R.check(emptied(plan)), most = R.check(plan).list.length, part = shut(emptied(plan), c, k).parts.find((p) => p.cells.has((Math.floor(x / CELL + 0.5) + 500) * 1000 + Math.floor(y / CELL + 0.5) + 500));
    if (!part) return null;
    const mine = (px, py) => { for (const [u, v] of [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]]) if (part.cells.has((Math.floor(px / CELL + 0.5) + u + 500) * 1000 + Math.floor(py / CELL + 0.5) + v + 500)) return true; return false; };
    // (the last steps of a flight count too: a wall may stand right at their top)
    const slot = Math.floor(R.level(plan, k) / 0.15 + 0.5), came = (px, py) => { const been = c.been.get((Math.floor(px / CELL + 0.5) + 500) * 1000 + Math.floor(py / CELL + 0.5) + 500); return !!been && [1, 0, -1, -2, -3].some((v) => been.has(slot + v)); };
    const tries = [];
    plan.walls.forEach((w, i) => {
      if (w[0] !== k) return;
      const [len, dx, dy] = R.line(w), at = (s, n) => [w[1] + dx * s - dy * n, w[2] + dy * s + dx * n];
      for (let s = len / 2, n = 0; n * 0.5 < len / 2; n++) for (const v of n ? [s - n * 0.5, s + n * 0.5] : [s]) for (const e of [1, -1]) if (mine(...at(v, 0.6 * e)) && [0.9, 0.7, 0.5].some((far) => came(...at(v, -far * e)))) {
        const out = !VP.indoors(plan, k, ...at(v, -0.6 * e));
        if (out && k > 0) continue;                                               // a door on nothing
        for (const kind of out ? [e > 0 ? 'dw' : 'dm', 'bay', 'gap'] : ['gap']) { const to = VP.fit(w, kind, v); if (to !== null) { tries.push({ i, kind, to, off: abs(to - v) + (out ? w[2] + w[4] : 0) / 10 + n / 20 }); break; } }
      }
    });
    const size = part.cells.size, seen = new Set();
    for (const t of tries.sort((p, q) => p.off - q.off)) {
      const id = t.i + ':' + t.to;
      if (seen.has(id)) continue;
      if (seen.add(id).size > 8) break;
      const p = clone(plan), w = p.walls[t.i];
      (w[5] = w[5] || []).push([t.kind, t.to]);
      if (R.check(p).list.length <= most && !shut(emptied(p), R.check(emptied(p)), k).parts.some((q) => [...q.cells].filter((v) => part.cells.has(v)).length > size / 2)) return p;
    }
    return null;
  }

  // ---- furniture and stairs stand clear of the walls ---------------------------------------------------------------------------------------------------
  // As the game sees them: boxes square with the plot. The wall it goes into pushes it out, to the side its own point is on. [x, y], or null:
  // it is free already, or there is no room.
  const footprint = (b) => { const c = VP.corners(b), xs = c.map((p) => p[0]), ys = c.map((p) => p[1]); return [min(...xs), min(...ys), max(...xs), max(...ys)]; };
  function pushed(plan, it) {
    const m = R.MODELS[it[0]], k = max(0, it[4] === undefined ? -1 : it[4]);
    return !m || m.hung || m.flat || m.base || m.mid ? null : clear(plan, k, it, VP.itemBox);
  }
  // The same for stairs, that the game does not look at: the steps would come out on the other side of the wall. With
  // room to step on before them and off after them.
  const pushedStairs = (plan, s) => clear(plan, s[0], s, (t) => { const b = VP.stairBox(t), [fx, fy] = VP.fwd(t[3]), d = (AFTER - BEFORE) / 2; return Object.assign(b, { x: b.x + fx * d, y: b.y + fy * d, hy: b.hy + (BEFORE + AFTER) / 2 }); });
  function clear(plan, k, it, boxAt) {
    // (a wall goes from half its thickness before its first point to half of it before its last one)
    const strips = plan.walls.filter((w) => w[0] === k && min(abs(w[1] - w[3]), abs(w[2] - w[4])) < 0.05).map((w) => { const [, dx, dy] = R.line(w), h = T / 2, x = dx * h, y = dy * h, u = abs(dy) * h, v = abs(dx) * h; return [min(w[1], w[3]) - x - u, min(w[2], w[4]) - y - v, max(w[1], w[3]) - x + u, max(w[2], w[4]) - y + v]; });
    const at = it.slice(), into = (q, w) => min(q[2], w[2]) - max(q[0], w[0]) > 0.03 && min(q[3], w[3]) - max(q[1], w[1]) > 0.03;
    let moved = false;
    for (let n = 0; n < 8; n++) {
      const q = footprint(boxAt(at)), w = strips.find((s) => into(q, s));
      if (!w) return moved ? [at[1], at[2]] : null;
      // straight away from the wall, on its own side ; beside its end, past that end
      const flat = w[2] - w[0] > w[3] - w[1], i = (flat ? at[1] >= w[0] && at[1] <= w[2] : at[2] < w[1] || at[2] > w[3]) ? 1 : 0, mid = (w[i] + w[i + 2]) / 2, off = at[1 + i] - mid;
      // put on the wall itself: the side that is in the house, else the one the most of it is on
      const o = (q[1 - i] + q[3 - i]) / 2, indoors = (v) => VP.indoors(plan, k, ...(i ? [o, v] : [v, o])), a = indoors(mid - 0.6), b = indoors(mid + 0.6), low = abs(off) > T / 2 + 0.01 ? off < 0 : a !== b ? a : abs((q[i] + q[i + 2]) / 2 - mid) > 0.01 ? (q[i] + q[i + 2]) / 2 < mid : off <= 0;
      const by = low ? w[i] - q[i + 2] - 0.02 : w[i + 2] - q[i] + 0.02;
      if (abs(by) > 3.5) return null;
      at[1 + i] = r2(at[1 + i] + by); moved = true;
    }
    return null;
  }

  // js/villa-plan.js advice, with what a house drawn from nothing often lacks. fix: the name of the correction (mend below).
  function advice(plan, c) {
    const out = VP.advice(plan, c), n = VP.top(plan), stairs = (k) => (plan.stairs.some((s) => s[0] === k) ? plan.stairs.findIndex((s) => s[0] === k) : undefined);
    for (const q of out) {
      if (q.code === 'stairs_nowhere') { const i = Number(q.src.split(':')[1]), k = plan.stairs[i][0]; if (k === n && n < VP.TOP - 1 && !plan.slabs.some((s) => s[0] === k + 1 && s[5] === 'f')) q.fix = 'floor'; else if (roomFor(plan, k, i)) { q.fix = 'stairs'; q.at_ = [k, i]; } }
      if (q.code === 'no_floor' && plates(plan, q.k).length) q.fix = 'slab';
      if (q.code === 'no_way_up' && shut(plan, c, q.k - 1).any && !out.some((t) => t.src && t.fix && plan.stairs[t.src.split(':')[1]][0] === q.k - 1)) { const i = stairs(q.k - 1); if (roomFor(plan, q.k - 1, i)) { q.fix = 'stairs'; q.at_ = [q.k - 1, i]; } }
    }
    const told = (k) => out.some((q) => q.code === 'no_floor' && q.k === k);
    if (!told(0) && bare(plan, 0, 0, 'f').length) out.push({ code: 'no_floor', text: 'There is no floor to stand on for ' + VP.inWords(0) + '.', k: 0, fix: 'slab' });
    for (let k = 0; k <= n; k++) if (bare(plan, k, k + 1).length && (k === n || !told(k + 1))) out.push(k === n ? { code: 'no_roof', text: 'There is no roof over ' + VP.inWords(k) + ' yet.', k, fix: 'roof' } : { code: 'no_floor', text: 'A part of ' + VP.inWords(k) + ' has nothing over it.', k: k + 1, fix: 'over' });
    // closed off: a house without a door, the top of the stairs between four walls (the game says it only of the rooms that have a name)
    let bareCheck = null;
    for (let k = 0; k <= n; k++) {
      let s = shut(plan, c, k);
      if (s.parts.length && plan.items.length) s = shut(emptied(plan), bareCheck = bareCheck || R.check(emptied(plan)), k);
      if (!s.any && k > 0) continue;                                              // nobody comes up there at all: said already
      for (const p of s.parts.slice(0, 3)) if (!c.list.some((q) => q.code === 'unreachable' && /^room:/.test(q.src) && plan.rooms[q.src.split(':')[1]][0] === k)) out.push({ code: s.any ? 'closed_off' : 'no_door', text: s.any ? 'A part of ' + VP.inWords(k) + ' is closed off by walls: nobody can walk to it. It needs a door or an open way.' : 'There is no way into the house yet: it needs a door in one of its outside walls.', at: [k, p.x, p.y], fix: 'way' });
    }
    return out;
  }
  // The correction of something the game says, or undefined. (c: what R.check gave, tips: what advice gave)
  function fixOf(plan, q, tips) {
    if (q.code === 'wall_gap') return mended(plan, plan.walls[q.src.split(':')[1]]) ? { fix: 'wall' } : undefined;
    if (q.code === 'in_wall' && /^item:/.test(q.src)) return pushed(plan, plan.items[q.src.split(':')[1]]) ? { fix: 'item' } : undefined;
    if (q.code === 'slab_small') return { fix: 'slab_size' };
    if (q.code === 'fall' && q.at) {                                              // from the open side of stairs: they go beside a wall
      const i = plan.stairs.findIndex((s) => { const [fx, fy] = VP.fwd(s[3]), x = q.at[1] - s[1], y = q.at[2] - s[2], t = x * fx + y * fy; return s[0] === q.at[0] && t > -0.3 && t < RUN && abs(x * -fy + y * fx) < HALF + 0.6; });
      return i >= 0 && roomFor(plan, q.at[0], i) ? { fix: 'stairs', at_: [q.at[0], i] } : undefined;
    }
    if (q.code === 'no_way') { const t = tips.find((u) => u.code === 'no_way_up' && u.k === q.k && u.fix); if (t) return { fix: t.fix, at_: t.at_ }; const w = tips.find((u) => u.code === 'closed_off' && u.at[0] === q.k); return w && { fix: 'way', at: w.at }; }
    return undefined;
  }
  // The wall with its openings moved as little as can be ; one without any, made as long as a panel by its free end. null: it cannot.
  function mended(plan, w) {
    if ((w[5] || []).length) { const o = VP.arrange(w); return o && w.slice(0, 5).concat([o]); }
    const [len, dx, dy] = R.line(w), held = (x, y) => plan.walls.some((v) => { if (v === w || v[0] !== w[0]) return false; const [l, ex, ey] = R.line(v), t = (x - v[1]) * ex + (y - v[2]) * ey; return t > -0.25 && t < l + 0.25 && abs((x - v[1]) * -ey + (y - v[2]) * ex) < 0.25; });
    if (len < 0.5) return null;
    if (!held(w[3], w[4])) return [w[0], w[1], w[2], r2(w[1] + dx * PANEL), r2(w[2] + dy * PANEL)];
    return held(w[1], w[2]) ? null : [w[0], r2(w[3] - dx * PANEL), r2(w[4] - dy * PANEL), w[3], w[4]];
  }
  // Why there is none, for a wall: how long it has to be.
  function noWay(plan, q) {
    if (q.code !== 'wall_gap') return '';
    const w = plan.walls[q.src.split(':')[1]], n = (w[5] || []).length;
    return n ? 'Its openings leave no room for a panel: make this wall longer, or take one away.' : 'A wall is ' + PANEL.toFixed(2) + ' m long at least: make it longer, or take it away.';
  }
  const small = (s) => { const [w, d] = [s[3] - s[1], s[4] - s[2]], wide = w >= d, want = [max(w, wide ? 4.16 : PANEL), max(d, wide ? PANEL : 4.16)], x = (s[1] + s[3]) / 2, y = (s[2] + s[4]) / 2; return want[0] === w && want[1] === d ? s : [s[0], r2(x - want[0] / 2), r2(y - want[1] / 2), r2(x + want[0] / 2), r2(y + want[1] / 2), s[5]]; };
  // Puts it right. The changed plan, or null: nothing could be done. Whatever is wrong in the same way is put right with it.
  function mend(plan, q) {
    const p = clone(plan);
    let done = false;
    if (q.fix === 'wall') p.walls.forEach((w, i) => { if (VP.gaps(w).length && R.line(w)[0] >= 0.5) { const n = mended(p, w); if (n) { p.walls[i] = n; done = true; } } });
    else if (q.fix === 'slab_size') { p.slabs = p.slabs.map(small); done = !same(p.slabs, plan.slabs); }
    else if (q.fix === 'slab') done = lay(p, q.k, q.k, 'f');
    else if (q.fix === 'over') done = lay(p, q.k - 1, q.k, 'f');
    else if (q.fix === 'roof') done = lay(p, q.k, q.k + 1, 'r');
    else if (q.fix === 'open_above') done = VP.openAbove(p, VP.get(p, q.src));
    else if (q.fix === 'item') p.items.forEach((t) => { const to = pushed(p, t); if (to) { [t[1], t[2]] = to; done = true; } });
    else if (q.fix === 'way') {
      // one closed part may only be reached through another: that one first
      const e = emptied(p);
      return way(p, ...q.at) || shut(e, R.check(e), q.at[0]).parts.reduce((done_, t) => done_ || way(p, t.k, t.x, t.y), null);
    }
    else if (q.fix === 'stairs') return climb(p, ...q.at_);
    return done ? p : null;
  }
  return { rooms, plates, orient, over, closeAbove, follow, spots, climb, shut, way, pushed, pushedStairs, sideOf, advice, fixOf, noWay, mend };
});
