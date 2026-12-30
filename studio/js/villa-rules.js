// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the rules of the game for a villa, function by function the same as core/vcl_villa_plan.luau: what it is made of
// (parts, pieces), what is wrong with it (check: same codes, same sentences) and its text (encode, decode). Not to be changed
// alone: tests/studio/villa_vectors.py compares both on random villas, villa_rules.test.js replays what the game answered.
// Every part also says which line of the plan it comes from (src: "wall:3"), for the page only.
// No DOM: the browser (window.VCLVillaRules) and Node.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./villa-data.js'), require('./build.js'));
  else root.VCLVillaRules = factory(root.VCL_VILLA, root.VCLBuild);
})(typeof self !== 'undefined' ? self : this, function (Data, Build) {
  'use strict';
  const { abs, sin, cos, min, max, floor, ceil, sqrt, PI, atan2, trunc } = Math;
  const M = Data.MODELS, KINDS = Data.KINDS, R = Data.RULES, H = R.H, T = R.THICK, STEP = R.STEP, P = R.POOL, B = R.BODY, TEXTS = R.TEXTS, LIMITS = R.LIMITS;
  const rad = (d) => d * (PI / 180), deg = (r) => r * (180 / PI), own = (o, k) => typeof k === 'string' && Object.prototype.hasOwnProperty.call(o, k), mod = (a, n) => a - n * floor(a / n);
  const level = (plan, k) => (k < 0 ? 0 : plan.raise + k * H);

  // ---- pieces: in the plan's own frame, angles in degrees ---------------------------------------------------------------------
  const MUST = { floor: 1, wall: 1, stairs: 1, rail: 1, roof: 1, window: 1 };
  let src = '';
  function put(o, m, x, y, z, yaw, kind, extra) {
    const it = Object.assign({ m, x, y, z, yaw, kind, src }, extra);
    if (MUST[kind]) it.must = true;
    o.push(it);
    return it;
  }
  // What lies on the ground and the drive: core/vcl_villa_ground.luau, as on flat ground (the game follows the real one, piece by piece).
  // A model with its top at x, y, top, turned by yaw, rising by a and d for a metre across and deep: its origin and its three angles.
  function lying(m, yaw, x, y, top, a, d) {
    const c = cos(rad(yaw)), s = sin(rad(yaw)), seen = m.seen;
    const Q = seen ? [[0, -s, -c], [0, c, -s], [1, 0, 0]] : [[c, -s, 0], [s, c, 0], [0, 0, 1]];
    const mid = seen ? [m.proud || m.hi[0], (seen[0] + seen[1]) / 2, (seen[2] + seen[3]) / 2] : [(m.lo[0] + m.hi[0]) / 2, (m.lo[1] + m.hi[1]) / 2, m.hi[2]];
    const l = sqrt(1 + a * a + d * d), nx = -a / l, ny = -d / l, nz = 1 / l, k = 1 / (1 + nz);
    const S = [[1 - nx * nx * k, -nx * ny * k, nx], [-nx * ny * k, 1 - ny * ny * k, ny], [-nx, -ny, nz]];
    const N = S.map((r) => [0, 1, 2].map((j) => r[0] * Q[0][j] + r[1] * Q[1][j] + r[2] * Q[2][j])), off = N.map((r) => r[0] * mid[0] + r[1] * mid[1] + r[2] * mid[2]);
    return { x: x - off[0], y: y - off[1], z: top - off[2], yaw: deg(atan2(-N[0][1], N[1][1])), pitch: deg(atan2(N[2][1], sqrt(N[0][1] * N[0][1] + N[1][1] * N[1][1]))), roll: deg(atan2(-N[2][0], N[2][2])) };
  }
  // Ramps before the garage doors, as wide as they are together, and a strip for each door to the street.
  function runs(plan) {
    const g = plan.garage, G = Data.GROUND, out = [], doors = (g.gates || []).map((a) => [g.x + a.x, (a.w || 5.01) / 2]).sort((p, q) => p[0] - q[0]);
    let run = null;
    for (const [x, half] of doors) {
      const a = x - half, b = x + half;
      if (run && a < run.to + 0.5) {
        if (b > run.to) { const w = b - run.to <= G.SMALL ? G.SMALL : G.WIDE; run.ramps.push({ x: run.to + w / 2, m: w === G.WIDE ? M.panel : M.square }); run.to += w; }
      } else { run = { from: a, to: a + G.WIDE, last: b, ramps: [{ x: a + G.WIDE / 2, m: M.panel }], strips: [] }; out.push(run); }
      run.last = max(run.last, b);
      run.strips.push(x);
    }
    if (out.length === 1) {
      const r = out[0], free = max(0, r.to - r.last), half = (g.w || 0) / 2;
      let by = (plan.entry ? plan.entry[0] : 0) > g.x ? min(0, max(-free, g.x + half - r.to)) : max(-free, min(0, g.x - half - r.from));
      by = max(-free, min(by, plan.w / 2 - r.to));
      by = max(by, min(0, -plan.w / 2 - r.from));
      for (const q of r.ramps) q.x += by;
    }
    return out;
  }
  function drive(o, plan) {
    const G = Data.GROUND, y = plan.garage.y - T / 2, lay_ = (m, q) => put(o, m, q.x, q.y, q.z, q.yaw, 'drive', { pitch: q.pitch, roll: q.roll });
    for (const r of runs(plan)) {
      r.ramps.forEach((q, i) => lay_(q.m, lying(q.m, 270, q.x, y - G.DEEP / 2, (plan.raise + G.TOP) / 2 - 0.003 - (i + 1) % 2 * 0.0015, 0, (plan.raise - G.TOP) / G.DEEP)));
      r.strips.forEach((x, i) => lay_(M.panel, lying(M.panel, 0, x, y - G.AHEAD + G.WIDE / 2, G.TOP - 0.006 - (i + 1) % 2 * 0.0015, 0, 0)));
    }
  }
  const EPS = 0.012;                                                              // a text holds whole centimetres: a panel may be that much too short
  // The fewest of `sizes` (longest first) that cover `need`, then the shortest together: { list, total }, or null.
  function choose(sizes, need, most) {
    let best = null, total = 0;
    const list = [];
    (function next(from, sum) {
      if (sum >= need - EPS) {
        if (list.length > 0 && (!best || list.length < best.length || (list.length === best.length && sum < total))) { best = list.slice(); total = sum; }
        return;
      }
      if (list.length >= 9 || (best && list.length >= best.length)) return;
      for (let i = from; i < sizes.length; i++) if (sizes[i] <= most + EPS) { list.push(i); next(i, sum + sizes[i]); list.pop(); }
    })(0, 0);
    return best ? { list: best, total } : null;
  }
  function starts(sizes, list, total, a, b, lo, hi) {
    const room = hi - lo, tight = total > room, less = tight && list.length > 1 ? (total - room) / (list.length - 1) : 0;
    let at = tight ? lo : max(lo, b - total);
    return list.map((n) => { const s = at; at = at + sizes[n] - less; return s; });
  }

  // slabs: width of the strip, length of a piece, model, deep
  const STRIPS = [[7.946, 3.979, 'panel', false], [4.156, 3.979, 'square', false], [4.156, 1.38, 'half', false], [3.979, 7.946, 'panel', true], [3.979, 4.156, 'square', true], [1.38, 4.156, 'half', true]];
  function strips(w, d) {
    let best = null, count = 0, spare = 0;
    const use = STRIPS.map((s) => (s[1] <= d + EPS && s[0] <= w + EPS ? max(1, ceil((d - EPS) / s[1])) : null)), list = [];
    (function next(from, sum, n) {
      if (best && (n > count || (n === count && sum >= spare && sum < w))) return;
      if (sum >= w - EPS) {
        if (list.length > 0 && (!best || n < count || sum < spare)) { best = list.slice(); count = n; spare = sum; }
        return;
      }
      if (list.length >= 6) return;
      for (let i = from; i < STRIPS.length; i++) if (use[i]) { list.push(i); next(i, sum + STRIPS[i][0], n + use[i]); list.pop(); }
    })(0, 0, 0);
    return best ? { list: best, use, total: spare } : null;
  }
  const WIDE = STRIPS.map((s) => s[0]);
  function lay(o, x0, y0, x1, y1, top, kind, lap) {
    const got = strips(x1 - x0, y1 - y0);
    if (!got) return false;
    const xs = starts(WIDE, got.list, got.total, x0, x1, x0, x1);
    got.list.forEach((n, i) => {
      const s = STRIPS[n], count = got.use[n], m = M[s[2]];
      for (let j = 0; j < count; j++) {
        const y = count > 1 ? y0 + j * (y1 - y0 - s[1]) / (count - 1) : (y0 + y1 - s[1]) / 2;
        lap[0]++;
        const z = top - m.proud - lap[0] % 5 * 0.0015;
        if (s[3]) put(o, m, xs[i] + m.seen[3], y - m.seen[0], z, 0, kind, { roll: -90 });
        else put(o, m, xs[i] + m.seen[1], y + m.seen[3], z, 90, kind, { roll: -90 });
      }
    });
    return true;
  }

  // ---- walls ------------------------------------------------------------------------------------------------------------------
  const PLAIN = [7.946, 4.156, 1.38], PLAINS = ['panel', 'square', 'half'];
  function openings(w) {
    const out = [];
    (w[5] || []).forEach((o, i) => {
      const k = own(KINDS, o[0]) ? KINDS[o[0]] : null;
      if (!k) return;
      const wide = o[2] || k.w, half = (wide || 0) / 2;
      out.push({ k, kind: o[0], s: o[1], i, w: wide, a: o[1] + (k.a || -half), b: o[1] + (k.b || half), l: k.l || 0, r: k.r || 0, hard: !k.model });
    });
    return out.sort((p, q) => p.s - q.s);
  }
  // [length, dx, dy] of a row { k, x1, y1, x2, y2 }
  function line(w) {
    const dx = w[3] - w[1], dy = w[4] - w[2], len = sqrt(dx * dx + dy * dy);
    return len < 1e-6 ? [0, 1, 0] : [len, dx / len, dy / len];
  }
  // The hooks on the panels would come through the floor above: a wall with that floor on both its sides stands a little lower.
  function indoors(plan, w, len, dx, dy) {
    for (const i of [1, 3, 5]) for (const side of [-0.4, 0.4]) {
      const x = w[1] + dx * len * i / 6 - dy * side, y = w[2] + dy * len * i / 6 + dx * side;
      if (!(plan.slabs || []).some((q) => q[0] === w[0] + 1 && q[5] !== 'r' && x > q[1] && x < q[3] && y > q[2] && y < q[4])) return false;
    }
    return true;
  }
  function wall(o, plan, w, faults) {
    const [len, dx, dy] = line(w);
    if (len < 0.5) return;
    const z = level(plan, w[0]) - (indoors(plan, w, len, dx, dy) ? R.SINK : 0), across = deg(atan2(dx, -dy)), along = deg(atan2(dy, dx));
    const at = (s, n) => [w[1] + dx * s - dy * (n || 0), w[2] + dy * s + dx * (n || 0)];
    let lap = 0;
    function plain(a, b, lo, hi) {
      if (b - a < 0.03) return;
      const got = choose(PLAIN, b - a, hi - lo);
      if (!got) { if (faults) faults.push({ w, a, b, src }); return; }
      starts(PLAIN, got.list, got.total, a, b, lo, hi).forEach((s, i) => {
        const m = M[PLAINS[got.list[i]]];
        lap++;
        const n = (lap % 2) * 0.003 + 0.001;
        if (got.list[i] === 2) { const [x, y] = at(s - m.seen[2], n); put(o, m, x, y, z + H - m.seen[1], across, 'wall', { pitch: 90 }); }        // the low panel, stood on its end
        else { const [x, y] = at(s + m.seen[1], n); put(o, m, x, y, z - m.seen[2], across, 'wall'); }
      });
    }
    const first = -T / 2, last = len - T / 2;
    let from = first, slack = 0, head = null;                                    // head: the glass that is still without its lintel
    function lintel() {
      if (!head) return;
      const m = M.half, size = m.seen[1] - m.seen[0];
      let [a, b] = head;
      head = null;
      const n = max(1, ceil((b - a - 0.01) / size));
      if (n === 1 || n * size > b - a) { const over = n * size - (b - a); a = max(first, min(a - over / 2, last - n * size)); b = a + n * size; }
      for (let i = 0; i < n; i++) { lap++; const [x, y] = at(a + i * size + m.seen[1], -(lap % 2) * 0.002); put(o, m, x, y, z + H - m.seen[3], across, 'wall'); }
    }
    const mine = src;
    for (const q of openings(w)) {
      plain(from, q.a, from - slack, q.a + q.l);
      const k = q.k, stand = (key, s, n, up, yaw, kind, extra) => { const [x, y] = at(s, n); put(o, M[key], x, y, up, yaw, kind, extra); };
      if (k.model) {
        lintel(); src = 'open' + mine.slice(4) + ':' + q.i;
        stand(k.model, q.s, 0, z - 0.013, k.mirror ? across + 180 : across, 'wall', { holes: k.holes, mirror: k.mirror });
        (k.glass || []).forEach((g, i) => stand(g[0], q.s + g[1], ((i + 1) % 2) * 0.015, z + g[2], along, 'window'));
        if (k.door) { stand('frame', q.s + k.door, 0, z, along, 'door'); stand('leaf', q.s + k.door + 0.55, 0.02, z + 0.01, along + 82, 'leaf'); }
      } else {
        if (q.kind !== 'gap' && q.kind !== 'gate') { if (head && abs(head[1] - q.a) < 0.05) head[1] = q.b; else { lintel(); head = [q.a, q.b]; } } else lintel();
        src = 'open' + mine.slice(4) + ':' + q.i;
        if (q.kind === 'bay') {
          stand('bay', q.s - 2.013, 0, z, along, 'window', { holes: k.holes });
          stand('bay_l', q.s - 1.99, 0.09, z + 0.03, along, 'leaf'); stand('bay_r', q.s + 1.99, 0.09, z + 0.03, along, 'leaf');
        } else if (q.kind === 'glass') {
          const n = max(1, ceil((q.w - 0.01) / 3));
          for (let i = 0; i < n; i++) stand('pane', n > 1 ? q.a + 1.5 + i * (q.w - 3) / (n - 1) : q.s, (i % 2) * 0.015, z, along, 'window');
        } else if (q.kind === 'gate') stand('roller', q.s, 0.1, z, along, 'gate', { gate: q.i + 1 });
      }
      src = mine;
      from = q.b; slack = q.r;
    }
    plain(from, last, from - slack, last);
    lintel();
  }

  // ---- stairs, rails, fences, pool ---------------------------------------------------------------------------------------------
  const ways = (yaw) => { const r = rad(yaw); return [-sin(r), cos(r), cos(r), sin(r)]; };
  function stone(o, s, yaw, t, up) {
    const [fx, fy, rx, ry] = ways(yaw), m = M.step, half = STEP.wide / 2;
    put(o, m, s[1] + rx * half + fx * t, s[2] + ry * half + fy * t, up - m.hi[0], yaw, 'stairs', { roll: -90 });
  }
  const RUN = (STEP.risers - 1) * STEP.tread;
  function stairs(o, plan, s) {
    const z = level(plan, s[0]);
    for (let i = 1; i <= STEP.risers - 1; i++) stone(o, s, s[3], (i - 1) * STEP.tread, z + i * H / STEP.risers);
    const side = s[4] || 0;
    if (side === 0) return;
    const [fx, fy, rx, ry] = ways(s[3]), off = (side < 0 ? -1 : 1) * (STEP.wide / 2 + 0.04);
    for (let i = 0; i <= (side === 2 ? 0 : 1); i++) { const t = 0.56 + 1.5 + i * (RUN - 0.56 - 3); put(o, M.pane, s[1] + fx * t + rx * off, s[2] + fy * t + ry * off, z, s[3] + 90, 'rail'); }
  }
  const GUARD = [[2, 'guard'], [1, 'guard_1'], [0.5, 'guard_05']], GUARDS = GUARD.map((g) => g[0]);
  function rail(o, plan, r) {
    const [len, dx, dy] = line(r), z = level(plan, r[0]) + 0.034, yaw = deg(atan2(dy, dx));
    if (r[5] && len >= 5.1) {
      const n = ceil((len - 0.02) / 5.11);
      for (let i = 0; i < n; i++) { const c = 2.555 + (n > 1 ? i * (len - 5.11) / (n - 1) : 0); put(o, M.long_rail, r[1] + dx * c, r[2] + dy * c, z + 0.37 + i % 2 * 0.003, yaw, 'rail'); }
      return;
    }
    const { list, total } = choose(GUARDS, len, len) || { list: [2], total: 0.5 };
    starts(GUARDS, list, total, 0, len, 0, max(len, 0.5)).forEach((s, i) => { const c = s + GUARDS[list[i]] / 2; put(o, M[GUARD[list[i]][1]], r[1] + dx * c, r[2] + dy * c, z, yaw, 'rail'); });
  }
  function fence(o, f) {
    const kind = own(Data.FENCES, f[0]) ? Data.FENCES[f[0]] : null;
    if (!kind) return;
    const [len, dx, dy] = line([0, f[1], f[2], f[3], f[4]]), m = M[kind[0]], n = max(1, ceil((len - 0.2) / kind[1]));
    if (kind[3] !== undefined) { const s = (len - kind[1]) / 2; put(o, m, f[1] + dx * s, f[2] + dy * s, 0, deg(atan2(dy, dx)), 'gate', { soil: true, slide: kind[3], swing: kind[4] }); return; }
    for (let i = 0; i < n; i++) { const s = (n > 1 ? i * (len - kind[1]) / (n - 1) : (len - kind[1]) / 2) - (kind[2] || 0); put(o, m, f[1] + dx * s, f[2] + dy * s, 0, deg(atan2(dy, dx)), 'fence', { soil: true }); }
  }
  // The paint of a wall: thin sheets, two for each 2.98 m, the hole of one behind the other.
  function face(o, plan, f) {
    if (f[5] === 'concrete') return;
    const K = Data.SKIN, [len, dx, dy] = line(f), wide = K.tall * 2, z = level(plan, f[0]), yaw = deg(atan2(dy, dx)) - 90, n = max(1, ceil(len / wide - 0.01));
    const sheet = (s, up, out, pitch) => { const off = T / 2 + 0.012 + f[0] * 0.006 + out * 0.0015, more = { tint: K.tints[f[5]] || 0, lift: K.tall, air: true, colour: f[5] }; if (pitch) more.pitch = pitch; put(o, M.paint, f[1] + dx * s + dy * off, f[2] + dy * s - dx * off, z + up, yaw, 'cladding', more); };
    for (let i = 0; i < n; i++) {
      const s = n > 1 ? wide / 2 + i * (len - wide) / (n - 1) : len / 2;
      sheet(s, 1.65, 2 + i % 2, 90);
      if (!f[6]) sheet(s, 0.65, i % 2, -90);
      else { const hole = s - 0.141, a = hole + 1.397, b = hole - 1.723; sheet(a + K.half <= len + 0.02 ? a : b, 1.977, i % 2, 0); }
    }
  }
  const EDGES = PLAIN.slice(0, 2);                                                 // the low panel does not lie: two sizes only
  function pool(o, p, water) {
    const w = water ? water[1] : p.w, d = water ? water[2] : p.d, x0 = p.x - w / 2, x1 = p.x + w / 2, y0 = p.y - d / 2, y1 = p.y + d / 2;
    let lap = 0;
    for (const e of [[x0, y0, x1, y0], [x1, y0, x1, y1], [x1, y1, x0, y1], [x0, y1, x0, y0]]) {
      const [len, dx, dy] = line([0].concat(e)), got = choose(EDGES, len, len) || { list: [1], total: EDGES[1] };        // whole panels: what is too tall is under the ground
      starts(EDGES, got.list, got.total, -T / 2, len - T / 2, -T / 2, len - T / 2).forEach((c, i) => { const n = M[PLAINS[got.list[i]]]; lap++; put(o, n, e[0] + dx * (c + n.seen[1]), e[1] + dy * (c + n.seen[1]), P.up - n.hi[2] - (lap % 2) * 0.002, deg(atan2(dx, -dy)), 'pool'); });
    }
    if (water) {
      lay(o, x0, y0, x1, y1, P.floor, 'pool', [0]);
      put(o, { model: water[0], lo: [-w / 2, -d / 2, -3], hi: [w / 2, d / 2, 0], name: 'the water of the pool' }, p.x, p.y, P.surface, 0, 'water', { lift: 0, air: true });
      return;
    }
    // Without it: a teal floor on the ground, and glass over it that stops nobody.
    for (const c of Build.ceiling(x0 + 0.1, x1 - 0.1, d - 0.2)) put(o, M.teal, c.a, y0 + 0.1 + c.t, P.floor + 0.012 + c.up, c.yaw, 'water', { roll: -90, tint: Data.SKIN.tints.blue, lift: Data.SKIN.tall });
    const g = M.pane, nx = ceil((w - 0.32) / g.hi[2]), ny = ceil((d - 0.32) / 3);
    for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) {
      const x = x0 + 0.16 + (nx > 1 ? i * (w - 0.32 - g.hi[2]) / (nx - 1) : 0), y = y0 + 0.16 + 1.5 + (ny > 1 ? j * (d - 0.32 - 3) / (ny - 1) : 0);
      put(o, g, x, y, P.surface + ((i + j) % 2) * 0.004, 90, 'water', { pitch: 90, air: true });
    }
  }
  function water(plan, valid) {
    const p = plan.pool;
    return (p && Data.WATERS.find((w) => w[1] <= p.w + 0.05 && w[2] <= p.d + 0.05 && valid(w[0]))) || null;
  }

  // How many of these parts must stand at one time: what always stands, and the garden or the storey with its lamps that has the most.
  // storey: the zone a part is seen from. -1 the low things of the garden and the terrace, 0 1 2 the furniture of a storey, 10 more for
  // its lamps ; none for the house, the fences, the pool and what is tall in the garden.
  const LAMPS = R.LAMPS, zoneOf = (s) => (s >= LAMPS ? s - LAMPS : s);
  function atOnce(parts) {
    const by = {};
    let n = 0, most = 0;
    for (const p of parts) if (p.storey === undefined) n++; else { const k = zoneOf(p.storey); most = max(most, by[k] = (by[k] || 0) + 1); }
    return n + most;
  }
  // Everything, in the plan's own frame. what: nothing for all, or { house, garden, items }.
  function parts(plan, what, faults, water_) {
    const o = [], on = (k) => !what || what[k], each = (list, name, fn) => (list || []).forEach((v, i) => { src = name + ':' + i; fn(v, i); });
    if (on('house')) {
      const laps = {};
      each(plan.slabs, 'slab', (s) => {
        const roof = s[5] === 'r', lap = laps[s[0]] || (laps[s[0]] = [0]);
        if (!lay(o, s[1], s[2], s[3], s[4], level(plan, s[0]) + (roof ? T : 0), roof ? 'roof' : 'floor', lap) && faults) faults.push({ slab: s, src });
      });
      each(plan.stairs, 'stair', (s) => stairs(o, plan, s));
      each(plan.walls, 'wall', (w) => wall(o, plan, w, faults));
      each(plan.rails, 'rail', (r) => rail(o, plan, r));
      each(plan.faces, 'face', (f) => face(o, plan, f));
      each(plan.posts, 'post', (p) => put(o, M.post, p[1], p[2], level(plan, p[0] + 1) - T - M.post.hi[2] + 0.01, 0, 'wall'));
    }
    if (on('garden')) {
      const g = plan.garage;
      if (g) {
        src = 'garage';
        drive(o, plan);
      }
      each(plan.fences, 'fence', (f) => fence(o, f));
      if (plan.pool) { src = 'pool'; pool(o, plan.pool, water_); }
    }
    let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
    for (const w of plan.walls || []) if (w[0] === 0) { x0 = min(x0, w[1], w[3]); y0 = min(y0, w[2], w[4]); x1 = max(x1, w[1], w[3]); y1 = max(y1, w[2], w[4]); }
    if (on('items')) each(plan.items, 'item', (it, i) => {
      const m = own(M, it[0]) ? M[it[0]] : null;
      if (!m) return;
      const k = it[4] === undefined || it[4] === null ? -1 : it[4], a = rad(it[3] || 0);
      let x = it[1], y = it[2];
      const kind = m.kind || (m.glow ? 'lamp' : 'item'), home = k > 0 || k === 0 && x > x0 && x < x1 && y > y0 && y < y1;
      let storey = kind === 'lamp' ? (k < 0 ? -1 : k + LAMPS) : kind === 'item' ? (home ? k : -1) : undefined;
      if (storey === -1 && (m.base || (m.hi[2] > R.TALL && !m.mid))) storey = undefined;
      if (m.mid) { x = x - m.mid[0] * cos(a) + m.mid[1] * sin(a); y = y - m.mid[0] * sin(a) - m.mid[1] * cos(a); }
      if (m.base) { x = x - m.base[0] * cos(a) + m.base[1] * sin(a); y = y - m.base[0] * sin(a) - m.base[1] * cos(a); }        // a tree stands where its trunk is
      [it[0]].concat(m.also || []).forEach((key, j) => {
        const n = M[key], more = { item: i + 1 };
        if (storey !== undefined) more.storey = storey;
        if (m.roll !== undefined) more.roll = m.roll;
        if (k < 0 && !it[6]) more.soil = true;
        if (m.glow) more.glow = m.glow;
        if (j > 0) more.crown = true;
        if (m.pitch !== undefined) { more.pitch = m.pitch; more.tint = m.tint; }
        put(o, n, x, y, level(plan, k) + (it[5] || 0) + (m.up || 0) - (m.sunk || 0) - (m.hung ? 0 : m.lo[2]), it[3] || 0, kind, more);
      });
    });
    src = '';
    return o;
  }
  // The pieces in the world, as the game makes them.
  function pieces(plan, frame, what, water_) {
    const c = cos(frame.heading), s = sin(frame.heading);
    return parts(plan, what, null, water_).map((p) => {
      const o = { model: p.m.model, x: frame.x + p.x * c - p.y * s, y: frame.y + p.x * s + p.y * c, z: frame.z + p.z, heading: frame.heading + rad(p.yaw), pitch: p.pitch ? rad(p.pitch) : 0, roll: p.roll ? rad(p.roll) : 0, lift: p.lift === undefined ? -p.m.lo[2] : p.lift, kind: p.kind, top: p.z };
      if (p.must) o.must = true;
      if (p.storey !== undefined) o.storey = p.storey;
      return o;
    });
  }

  // ---- what is wrong ------------------------------------------------------------------------------------------------------------
  // As the game's own string.format: what lies exactly between two goes to the even one.
  function one(v) { const t = v * 10, n = trunc(t); return abs(t - n) === 0.5 ? ((n % 2 ? n + Math.sign(t) : n) / 10).toFixed(1) : v.toFixed(1); }
  function format(text, ...a) { let i = 0; return text.replace(/%(\.1f|d|s)/g, (m, k) => { const v = a[i++]; return k === '.1f' ? one(v) : String(v); }); }
  const SKIP = { leaf: 1, gate: 1, door: 1, lamp: 1, water: 1 };
  // The boxes of one part, in the frame of its model: [x0, y0, z0, x1, y1, z1]. Those with openings come in several.
  function solids(p) {
    const m = p.m, { lo, hi } = m;
    let some = [[lo[0], lo[1], lo[2], hi[0], hi[1], hi[2]]];
    if (m.base) some[0] = [m.base[0] - 0.25, m.base[1] - 0.25, lo[2], m.base[0] + 0.25, m.base[1] + 0.25, lo[2] + 2];
    else if (m.seen) some[0] = [lo[0], m.seen[0], 0.013, hi[0], m.seen[1], m.seen[3]];
    if (p.holes) {
      const y = m.along === 'x', a = y ? lo[0] : m.seen[0], b = y ? hi[0] : m.seen[1], top = m.seen ? m.seen[3] : hi[2];
      some = [];
      let from = a;
      const add = (q0, q1, z0, z1) => { if (q1 - q0 > 0.01 && z1 - z0 > 0.01) some.push(y ? [q0, lo[1], z0, q1, hi[1], z1] : [lo[0], q0, z0, hi[0], q1, z1]); };
      for (const h of p.holes) { add(from, h[0], 0.013, top); add(h[0], h[1], 0.013, h[2]); add(h[0], h[1], h[3], top); from = h[1]; }
      add(from, b, 0.013, top);
    }
    return some;
  }
  // The solid boxes of a list of parts: [x0, y0, z0, x1, y1, z1, part].
  function boxes(list) {
    const out = [];
    for (const p of list) {
      if (p.air || p.crown || p.m.hung || SKIP[p.kind] || p.m.flat) continue;
      const some = solids(p);
      const q = (p.yaw || 0) / 90, quarter = abs(q - floor(q + 0.5)) < 0.02 ? mod(floor(q + 0.5), 4) : -1;
      const cp = cos(rad(p.pitch || 0)), sp = sin(rad(p.pitch || 0)), cr = cos(rad(p.roll || 0)), sr = sin(rad(p.roll || 0)), cy = cos(rad(p.yaw || 0)), sy = sin(rad(p.yaw || 0));
      for (const b of some) {
        let x0 = 1e9, y0 = 1e9, z0 = 1e9, x1 = -1e9, y1 = -1e9, z1 = -1e9;
        for (let i = 0; i < 8; i++) {
          let x = i % 2 === 0 ? b[0] : b[3], y = floor(i / 2) % 2 === 0 ? b[1] : b[4], z = i < 4 ? b[2] : b[5];
          [x, z] = [x * cr + z * sr, -x * sr + z * cr];
          [y, z] = [y * cp - z * sp, y * sp + z * cp];
          if (quarter === 1) [x, y] = [-y, x]; else if (quarter === 2) [x, y] = [-x, -y]; else if (quarter === 3) [x, y] = [y, -x]; else if (quarter < 0) [x, y] = [x * cy - y * sy, x * sy + y * cy];
          x0 = min(x0, x); y0 = min(y0, y); z0 = min(z0, z); x1 = max(x1, x); y1 = max(y1, y); z1 = max(z1, z);
        }
        out.push([p.x + x0, p.y + y0, p.z + z0, p.x + x1, p.y + y1, p.z + z1, p]);
      }
    }
    return out;
  }
  const GRID = 2, nameOf = (p) => p.m.name || p.kind;
  // Where a person stands and fits among those boxes: { ground(x, y, top), fits(x, y, z) }.
  function body(list) {
    const grid = new Map(), r = B.r;
    for (const b of list) for (let gx = floor((b[0] - r) / GRID); gx <= floor((b[3] + r) / GRID); gx++) for (let gy = floor((b[1] - r) / GRID); gy <= floor((b[4] + r) / GRID); gy++) {
      const key = gx * 1000 + gy, cell = grid.get(key);
      if (cell) cell.push(b); else grid.set(key, [b]);
    }
    const at = (x, y) => grid.get(floor(x / GRID) * 1000 + floor(y / GRID)) || [];
    return {
      ground(x, y, top) { let best = 0; for (const b of at(x, y)) if (b[5] <= top && b[5] > best && x >= b[0] - 0.06 && x <= b[3] + 0.06 && y >= b[1] - 0.06 && y <= b[4] + 0.06) best = b[5]; return best; },
      fits(x, y, z) { const z0 = z + B.step + 0.02, z1 = z + B.tall; for (const b of at(x, y)) if (b[2] < z1 && b[5] > z0 && x > b[0] - r && x < b[3] + r && y > b[1] - r && y < b[4] + r) return false; return true; },
    };
  }
  // The whole check. { ok, list: [{ code, text, src?, at? }], count, parts, boxes, body, been }: src and at say where, for the page.
  function check(plan) {
    const c = { ok: true, list: [], been: new Map() }, seen = new Set(), faults = [], C = B.cell;
    const say = (code, args, more) => { const text = format(TEXTS[code], ...args); if (seen.has(text) || c.list.length >= 24) return; seen.add(text); c.ok = false; c.list.push(Object.assign({ code, text }, more)); };
    c.parts = parts(plan, null, faults); c.count = atOnce(c.parts);
    for (const f of faults) if (f.w) say('wall_gap', [f.b - f.a, f.w[0]], { src: f.src }); else say('slab_small', [f.slab[0]], { src: f.src });
    if (c.count > R.MOST) say('many', [c.count, R.MOST]);
    c.boxes = boxes(c.parts);
    const walls = [];
    for (const b of c.boxes) {
      const p = b[6];
      if (p.kind !== 'drive' && (b[0] < -plan.w / 2 - 0.3 || b[3] > plan.w / 2 + 0.3 || b[1] < -0.3 || b[4] > plan.d + 0.3)) say('outside', [nameOf(p)], { src: p.src });
      if (p.kind === 'wall' || p.kind === 'window') walls.push(b);
    }
    for (const b of c.boxes) if (b[6].kind === 'item') for (const w of walls) {
      if (min(min(b[3], w[3]) - max(b[0], w[0]), min(b[4], w[4]) - max(b[1], w[1]), min(b[5], w[5]) - max(b[2], w[2])) > 0.04) { say('in_wall', [nameOf(b[6])], { src: b[6].src }); break; }
    }
    c.body = body(c.boxes);
    // It walks: from the street, everywhere a person can step.
    const e = plan.entry || [0, 0.5], queue = [[floor(e[0] / C + 0.5), floor(e[1] / C + 0.5), 0]], W = plan.w / 2, D = plan.d, asked = new Map();
    const to = (a, b, z) => {
      const x = a * C, y = b * C;
      if (!(x >= -W && x <= W && y >= 0 && y <= D)) return;
      // asked before from the same height: the answer is the same
      const key = (a + 500) * 1000 + b + 500, from = asked.get(key);
      if (from === undefined) asked.set(key, [z]); else if (from.includes(z)) return; else from.push(z);
      const g = c.body.ground(x, y, z + B.step), slot = floor(g / 0.15 + 0.5);
      let been = c.been.get(key);
      if (!been) c.been.set(key, been = new Set());
      if (g >= z - B.drop) { if (!been.has(slot) && c.body.fits(x, y, g)) { been.add(slot); queue.push([a, b, g]); } }
      else if (!been.has('fall') && c.body.fits(x, y, z)) { been.add('fall'); const k = floor((z - plan.raise) / H + 0.2); say('fall', [k, x, y], { at: [k, x, y] }); }        // nothing under the next step, and nothing in the way
    };
    // The walk has nowhere left to go: it goes on along the pavement, before the front edge of the plot and no other (nothing of a villa
    // stands further out than 0.3 m), and comes in wherever that edge is open. Only when the arrow is at the front, or the walk came there.
    let pave = null;
    const pavement = () => {
      if (pave === null) {
        let front = floor(e[1] / C + 0.5) <= 4;
        for (let a = floor(-W / C); a <= floor(W / C) + 1; a++) { const been = c.been.get((a + 500) * 1000 + 500); front = front || (!!been && been.has(0)); }
        pave = front ? floor(-W / C) : 1e9;
      }
      const a = pave;
      if (a * C > W) return true;
      pave = a + 1;
      if (c.body.fits(a * C, -2 * C, 0) && c.body.fits(a * C, -C, 0)) to(a, 0, 0);
      return false;
    };
    for (let head = 0; ;) {
      if (head >= queue.length) { if (pavement()) break; continue; }
      const [i, j, z] = queue[head++];
      to(i + 1, j, z); to(i - 1, j, z); to(i, j + 1, z); to(i, j - 1, z);
    }
    // Whether the walk came to a place: within half a metre of it, on that floor.
    c.reached = (k, x, y) => {
      const slot = floor(level(plan, k) / 0.15 + 0.5);
      for (let a = -2; a <= 2; a++) for (let b = -2; b <= 2; b++) { const been = c.been.get((floor(x / C + 0.5) + a + 500) * 1000 + floor(y / C + 0.5) + b + 500); if (been && (been.has(slot) || been.has(slot - 1) || been.has(slot + 1))) return true; }
      return false;
    };
    // The way in is open to the street: walled in, it would make every room of a closed house look reached.
    let street = false;
    for (let a = floor(-W / C); a <= floor(W / C) + 1; a++) for (let b = 0; b <= 4; b++) { const been = c.been.get((a + 500) * 1000 + b + 500); if (been && been.has(0)) street = true; }
    if (!street) say('unreachable', ['the street'], { src: 'entry' });
    const told = new Set();
    (plan.rooms || []).forEach((r, i) => { if (!c.reached(r[0], r[1], r[2])) { say('unreachable', [r[3]], { src: 'room:' + i }); told.add(r[0]); } });
    // The floors that must be reached on foot, named room or not: a storey that has walls ; a floor something stands on or stairs lead to.
    // One where nothing is, the top of a porch or of a garage, is left as it is: nobody is meant to walk there.
    const storeys = new Set((plan.walls || []).map((w) => w[0])), first = new Set();
    let want = [];
    (plan.slabs || []).forEach((s, i) => {
      const k = s[0], slot = floor(level(plan, k) / 0.15 + 0.5), at = 'slab:' + i;
      if (k < 0 || s[5] === 'r' || told.has(k)) return;
      if (storeys.has(k) && !first.has(k)) { first.add(k); want.push({ k, slot, src: at, b: [-1e9, -1e9, 1e9, 1e9] }); }
      if (used(plan, s)) want.push({ k, slot, src: at, b: [s[1] - 0.5, s[2] - 0.5, s[3] + 0.5, s[4] + 0.5] });
    });
    for (let i = 0; i < queue.length && want.length; i++) { const x = queue[i][0] * C, y = queue[i][1] * C, slot = floor(queue[i][2] / 0.15 + 0.5); want = want.filter((w) => !(abs(slot - w.slot) <= 1 && x > w.b[0] && x < w.b[2] && y > w.b[1] && y < w.b[3])); }
    for (const w of want) say('no_way', [w.k], { src: w.src, k: w.k });
    cars(plan, c, say);
    return c;
  }
  // Half of a place across and deep, as it is turned.
  function half(b) { const c = abs(cos(rad(b.yaw || 0))), s = abs(sin(rad(b.yaw || 0))); return [(b.w * c + b.l * s) / 2, (b.w * s + b.l * c) / 2]; }
  function cars(plan, c, say) {
    const g = plan.garage;
    if (!g) return;
    const free = (x0, x1, y0, y1) => !c.boxes.some((q) => q[3] > x0 && q[0] < x1 && q[4] > y0 && q[1] < y1 && q[5] > plan.raise + 0.12 && q[2] < plan.raise + 2);
    g.bays.forEach((b, i) => {
      let gate = null;
      for (const a of g.gates) if (abs(a.x - b.x) + 1.05 <= a.w / 2 && (!gate || abs(a.x - b.x) < abs(gate.x - b.x))) gate = a;
      const where = { src: 'bay:' + i }, x = g.x + b.x, y = g.y + b.y, [hx, hy] = half(b);
      if (!gate) say('way_blocked', [b.n], where);
      const over = x - hx < -plan.w / 2 - 0.3 || x + hx > plan.w / 2 + 0.3 || y - hy < -0.3 || y + hy > plan.d + 0.3
        || g.bays.slice(0, i).some((q) => { const [qx, qy] = half(q); return abs(q.x - b.x) < qx + hx - 0.3 && abs(q.y - b.y) < qy + hy - 0.3; });
      if (over || !free(x - hx + 0.05, x + hx - 0.05, y - hy, y + hy)) say('bay_blocked', [b.n], where);
      else if (gate && !free(x - 1.05, x + 1.05, 0, y - hy)) say('way_blocked', [b.n], where);
    });
  }

  // ---- text -----------------------------------------------------------------------------------------------------------------------
  const SECTIONS = ['size', 'walls', 'slabs', 'stairs', 'rails', 'posts', 'fences', 'pool', 'garage', 'items', 'rooms'], KITS = ['repair', 'paint', 'custom'], TYPES = { compact: 1, standard: 1, suv: 1, custom: 1, workshop: 1 };
  const cm = (v) => { const n = floor(v * 100 + 0.5); return n === 0 ? '0' : String(n); }, nums = (...a) => a.map(cm).join(','), rows = (list, f) => (list || []).map(f).join(';');
  function sum(text) { let a = 1, b = 0; for (let i = 0; i < text.length; i++) { a = (a + text.charCodeAt(i)) % 65521; b = (b + a) % 65521; } return String((b % 4096) * 65536 + a); }
  const WRITE = {
    size: (p) => nums(p.w, p.d, p.raise, p.entry ? p.entry[0] : 0, p.entry ? p.entry[1] : 0.5),
    walls: (p) => rows(p.walls, (w) => [String(w[0]), nums(w[1], w[2], w[3], w[4])].concat((w[5] || []).map((o) => o[0] + ':' + cm(o[1]) + (o[2] ? ':' + cm(o[2]) : ''))).join(',')),
    slabs: (p) => rows(p.slabs, (s) => s[0] + ',' + nums(s[1], s[2], s[3], s[4]) + ',' + (s[5] || 'f')),
    stairs: (p) => rows(p.stairs, (s) => s[0] + ',' + nums(s[1], s[2], s[3]) + ',' + (s[4] || 0)),
    rails: (p) => rows(p.rails, (s) => s[0] + ',' + nums(s[1], s[2], s[3], s[4]) + (s[5] ? ',1' : '')),
    posts: (p) => rows(p.posts, (s) => s[0] + ',' + nums(s[1], s[2])),
    fences: (p) => rows(p.fences, (s) => s[0] + ',' + nums(s[1], s[2], s[3], s[4])),
    pool: (p) => (p.pool ? nums(p.pool.x, p.pool.y, p.pool.w, p.pool.d) : ''),
    garage: (p) => {
      const g = p.garage;
      if (!g) return '';
      const t = ['g,' + nums(g.x, g.y, g.w, g.d), 'd,' + nums(g.drive.x, g.drive.y, g.drive.yaw), 'p,' + nums(g.door.x, g.door.y, g.door.yaw)];
      for (const b of g.bays) t.push('b,' + b.n + ',' + nums(b.x, b.y, b.yaw, b.w, b.l) + ',' + b.t);
      for (const a of g.gates) t.push('a,' + nums(a.x, a.w));
      for (const k of KITS) { const z = g.kit && g.kit[k]; if (z) t.push(k + ',' + nums(z.x, z.y, z.yaw)); }
      return t.join(';');
    },
    items: (p) => rows(p.items, (s) => s[0] + ',' + nums(s[1], s[2], s[3] || 0) + ',' + (s[4] === undefined || s[4] === null ? -1 : s[4]) + ',' + cm(s[5] || 0) + (s[6] ? ',1' : '')),
    faces: (p) => rows(p.faces, (s) => s[0] + ',' + nums(s[1], s[2], s[3], s[4]) + ',' + s[5] + (s[6] ? ',1' : '')),
    rooms: (p) => rows(p.rooms, (s) => s[0] + ',' + nums(s[1], s[2]) + ',' + String(s[3]).replace(/[^A-Za-z0-9 ]/g, '')),
  };
  const nameText = (s) => String(s || '').replace(/[^A-Za-z0-9 \-_.]/g, '').slice(0, 40);
  function encode(plan) {
    const base = preset(plan.id), out = ['VV1', plan.id, nameText(plan.name)];
    for (const k of SECTIONS) { const text = WRITE[k](plan); out.push(base && WRITE[k](base) === text ? '=' : text); }
    const faces = WRITE.faces(plan);                                              // a twelfth one, only when it is not the preset's own
    if (faces !== (base ? WRITE.faces(base) : '')) out.push(faces);
    const text = out.join('|');
    return text + '|' + sum(text);
  }
  // More than one villa can have: LIMITS.long metres of walls, guards, fences and paint, LIMITS.wide square metres of slabs.
  function huge(plan) {
    let long = 0, wide = 0;
    for (const k of ['walls', 'rails', 'fences', 'faces']) for (const w of plan[k] || []) { long += abs(w[3] - w[1]) + abs(w[4] - w[2]); if (k === 'walls') for (const o of w[5] || []) long += o[2] || 0; }
    for (const s of plan.slabs || []) wide += abs((s[3] - s[1]) * (s[4] - s[2]));
    return long > LIMITS.long || wide > LIMITS.wide;
  }
  // { plan }, or { why }: "unreadable", "version" (made by a newer VCL), "too_big".
  function read(text) {
    const no = (why) => ({ why });
    if (typeof text !== 'string') return no('unreadable');
    if (text.length > LIMITS.text) return no('too_big');
    if (/[^\x20-\x7e]/.test(text)) return no('unreadable');
    const version = /^VV([0-9]+)\|/.exec(text);
    if (!version) return no('unreadable');
    if (version[1] !== '1') return no('version');
    const whole = /^(.*)\|([0-9]+)$/.exec(text);
    if (!whole || sum(whole[1]) !== whole[2]) return no('unreadable');
    const f = whole[1].split('|');
    if ((f.length !== 3 + SECTIONS.length && f.length !== 4 + SECTIONS.length) || !/^[A-Za-z0-9_]+$/.test(f[1]) || f[1].length > 24) return no('unreadable');
    if (nameText(f[2]) !== f[2]) return no('unreadable');
    const base = preset(f[1]), plan = { v: 1, id: f[1], name: f[2] };
    let bad = false;
    const num = (s, all) => { if (typeof s !== 'string' || s.length > 7 || !/^-?[0-9]+$/.test(s)) { bad = true; return 0; } const v = Number(s) + 0; if (abs(v) > 36000) { bad = true; return 0; } return all ? v : v / 100; };
    const storey = (s) => { const v = num(s, true); if (v < -1 || v > 4) { bad = true; return 0; } return v; };
    const each = (s, get) => {
      if (s === '') return [];
      const list = s.split(';');
      if (list.length > LIMITS.rows) { bad = true; list.length = LIMITS.rows; }
      return list.map((p) => get(p.split(',')));
    };
    const READ = {
      size(s) { each(s, (r) => { Object.assign(plan, { w: num(r[0]), d: num(r[1]), raise: num(r[2]), entry: [num(r[3]), num(r[4])] }); if (plan.w < 8 || plan.w > 60 || plan.d < 8 || plan.d > 60 || plan.raise < 0 || plan.raise > 0.32) bad = true; }); if (!plan.w) bad = true; },
      walls(s) {
        plan.walls = each(s, (r) => {
          const w = [storey(r[0]), num(r[1]), num(r[2]), num(r[3]), num(r[4])];
          for (let i = 5; i < r.length; i++) {
            const m = /^([a-z]+):(-?[0-9]+):?([0-9]*)$/.exec(r[i]);
            if (!m || !own(KINDS, m[1])) { bad = true; continue; }
            if (m[3] !== '' && (Number(m[3]) <= 0 || Number(m[3]) > LIMITS.open * 100)) bad = true;
            (w[5] = w[5] || []).push(m[3] === '' ? [m[1], num(m[2])] : [m[1], num(m[2]), num(m[3])]);
          }
          return w;
        });
      },
      slabs(s) { plan.slabs = each(s, (r) => { if (r[5] !== 'f' && r[5] !== 'r') bad = true; return [storey(r[0]), num(r[1]), num(r[2]), num(r[3]), num(r[4]), r[5]]; }); },
      stairs(s) { plan.stairs = each(s, (r) => [storey(r[0]), num(r[1]), num(r[2]), num(r[3]), num(r[4], true)]); },
      rails(s) { plan.rails = each(s, (r) => [storey(r[0]), num(r[1]), num(r[2]), num(r[3]), num(r[4])].concat(r[5] === '1' ? [true] : [])); },
      posts(s) { plan.posts = each(s, (r) => [storey(r[0]), num(r[1]), num(r[2])]); },
      fences(s) { plan.fences = each(s, (r) => { if (!own(Data.FENCES, r[0])) bad = true; return [r[0], num(r[1]), num(r[2]), num(r[3]), num(r[4])]; }); },
      pool(s) { each(s, (r) => { plan.pool = { x: num(r[0]), y: num(r[1]), w: num(r[2]), d: num(r[3]) }; if (plan.pool.w < 2 || plan.pool.d < 2) bad = true; }); },
      garage(s) {
        if (s === '') return;
        const g = { bays: [], gates: [], kit: {} };
        each(s, (r) => {
          const k = r[0];
          if (k === 'g') Object.assign(g, { x: num(r[1]), y: num(r[2]), w: num(r[3]), d: num(r[4]) });
          else if (k === 'b') { if (!own(TYPES, r[7])) bad = true; g.bays.push({ n: num(r[1], true), x: num(r[2]), y: num(r[3]), yaw: num(r[4]), w: num(r[5]), l: num(r[6]), t: r[7] }); const b = g.bays[g.bays.length - 1]; if (b.n < 1 || b.n > 99 || g.bays.some((q) => q !== b && q.n === b.n) || b.w < 2 || b.w > 6 || b.l < 4 || b.l > 12) bad = true; }
          else if (k === 'a') g.gates.push({ x: num(r[1]), w: num(r[2]) });
          else if (k === 'd' || k === 'p' || KITS.includes(k)) { const z = { x: num(r[1]), y: num(r[2]), yaw: num(r[3]) }; if (k === 'd') g.drive = z; else if (k === 'p') g.door = z; else g.kit[k] = z; }
          else bad = true;
        });
        if (g.x === undefined || !g.drive || !g.door || !g.bays.length || !g.gates.length) bad = true;
        plan.garage = g;
      },
      items(s) { plan.items = each(s, (r) => { if (!own(M, r[0]) || own(R.BUILT, r[0])) bad = true; return [r[0], num(r[1]), num(r[2]), num(r[3]), storey(r[4]), num(r[5])].concat(r[6] === '1' ? [true] : []); }); },
      faces(s) { plan.faces = each(s, (r) => { if (!R.COLOURS.includes(r[5])) bad = true; return [storey(r[0]), num(r[1]), num(r[2]), num(r[3]), num(r[4]), r[5]].concat(r[6] === '1' ? [true] : []); }); },
      rooms(s) { plan.rooms = each(s, (r) => { if (/[^A-Za-z0-9 ]/.test(r[3] || '') || (r[3] || '').length > LIMITS.name) bad = true; return [storey(r[0]), num(r[1]), num(r[2]), r[3] || '']; }); },
    };
    for (let i = 0; i < SECTIONS.length; i++) {
      const k = SECTIONS[i], s = f[3 + i];
      if (s === '=') {
        if (!base) return no('unreadable');
        if (k === 'size') Object.assign(plan, { w: base.w, d: base.d, raise: base.raise, entry: base.entry }); else if (base[k] !== undefined) plan[k] = base[k];
      } else READ[k](s);
      if (bad) return no('unreadable');
    }
    if (f.length > 3 + SECTIONS.length) READ.faces(f[3 + SECTIONS.length]); else plan.faces = (base && base.faces) || [];
    return bad ? no('unreadable') : huge(plan) ? no('too_big') : { plan };
  }
  const decode = (text) => read(text).plan || null;

  // ---- what the building work costs in the game (core/vcl_villa_price.luau): shown here, counted there, never written in a file -------------
  const C$ = Data.PRICE, up = (v) => ceil(v / C$.STEP - 1e-6) * C$.STEP;
  // Does something stand on this slab, or lead to it? (Price.used) The top of the stairs, a wall well inside its edges, a thing of the plan. A
  // roof that is used so is paid as a floor ; a floor that is used so must be reached on foot.
  function used(plan, s) {
    const [k, x0, y0, x1, y1] = s, e = C$.EDGE, floors = s[5] === 'r' ? plan.slabs.filter((q) => q[0] === k && q[5] !== 'r') : [];
    const on = (x, y, m) => x > x0 + m && x < x1 - m && y > y0 + m && y < y1 - m && !floors.some((q) => x > q[1] && x < q[3] && y > q[2] && y < q[4]);
    return (plan.stairs || []).some((t) => t[0] + 1 === k && on(t[1] - sin(rad(t[3] || 0)) * C$.RUN, t[2] + cos(rad(t[3] || 0)) * C$.RUN, 0))
      || (plan.walls || []).some((w) => w[0] === k && [1, 2, 3].some((i) => on(w[1] + (w[3] - w[1]) * i / 4, w[2] + (w[4] - w[2]) * i / 4, e)))
      || (plan.items || []).some((it) => (it[4] === undefined || it[4] === null ? -1 : it[4]) === k && on(it[1], it[2], 0));
  }
  function value(plan) {
    const Q = C$.RATES, long = (a, b, c, d) => sqrt((c - a) ** 2 + (d - b) ** 2);
    let t = 0, x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
    for (const w of plan.walls || []) {
      if (w[0] === 0) { x0 = min(x0, w[1], w[3]); x1 = max(x1, w[1], w[3]); y0 = min(y0, w[2], w[4]); y1 = max(y1, w[2], w[4]); }
      t += Q.wall * long(w[1], w[2], w[3], w[4]);
      for (const o of w[5] || []) t += (Q.openings[o[0]] || 0) * (o[0] === 'glass' ? o[2] || 3 : 1);
    }
    for (const s of plan.slabs || []) {
      const area = max(0, s[3] - s[1]) * max(0, s[4] - s[2]), x = (s[1] + s[3]) / 2, y = (s[2] + s[4]) / 2;
      t += area * (s[5] === 'r' && !used(plan, s) ? Q.roof : s[0] === 0 && !(x > x0 && x < x1 && y > y0 && y < y1) ? Q.terrace : Q.floor * (1 + Q.storey * max(0, s[0])));
    }
    t += Q.stairs * (plan.stairs || []).length + Q.post * (plan.posts || []).length;
    for (const r of plan.rails || []) t += Q.rail * long(r[1], r[2], r[3], r[4]);
    for (const f of plan.fences || []) t += Q.fence * long(f[1], f[2], f[3], f[4]);
    for (const f of plan.faces || []) if (f[5] !== 'concrete') t += Q.paint * long(f[1], f[2], f[3], f[4]);
    if (plan.pool) t += Q.basin + Q.pool * plan.pool.w * plan.pool.d;
    if (plan.garage) { t += Q.place * plan.garage.bays.length; for (const k of KITS) if (plan.garage.kit && plan.garage.kit[k]) t += Q.station; }
    for (const it of plan.items || []) if (own(M, it[0])) { const m = M[it[0]]; t += m.base ? Q.tree : m.glow ? Q.lamp : Q.thing; }
    return up(t);
  }
  const works = (v, worth) => up(max(C$.FEE.least, v * C$.FEE.share) + max(0, v - (worth || 0)));

  const presets = () => Data.PRESETS.map((p) => p.id);
  const preset = (id) => Data.PRESETS.find((p) => p.id === id) || null;
  // A copy: the ready-made ones never change.
  const get = (id) => { const p = preset(id); return p ? JSON.parse(JSON.stringify(p)) : null; };
  function facts(plan) {
    let top = 0, area = 0;
    for (const s of plan.slabs) if (s[5] !== 'r') { top = max(top, s[0]); area += (s[3] - s[1]) * (s[4] - s[2]); }
    const out = [(top + 1) + ' level' + (top === 0 ? '' : 's') + ', about ' + floor(area / 10 + 0.5) * 10 + ' square metres'];
    if (plan.garage) out.push(plan.garage.bays.length === 1 ? 'Garage for one car' : 'Garage for ' + plan.garage.bays.length + ' cars');
    if (plan.pool) out.push(R.POOL_TEXT);
    return out;
  }

  return { H, T, RUN, STEP, BODY: B, MOST: R.MOST, LIMITS, TEXTS, POOL: P, POOL_TEXT: R.POOL_TEXT, MODELS: M, KINDS, FENCES: Data.FENCES, WATERS: Data.WATERS, COLOURS: R.COLOURS, SECTIONS, WRITE, level, line, openings, parts, atOnce, zoneOf, used, value, works, pieces, solids, boxes, body, check, encode, decode, read, water, presets, get, facts, nameText, own };
});
