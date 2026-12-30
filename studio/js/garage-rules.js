// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the rules of the game for a parking level, function by function the same as core/vcl_parking_plan.luau: what it is
// made of (pieces), what is wrong with it (check: same codes, same sentences) and its text (encode, decode). Not to be changed
// alone: tests/studio/parking_vectors.py compares both on random plans, garage_rules.test.js replays what the game answered.
// No DOM: the browser (window.VCLGarageRules) and Node.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./garage-data.js'), require('./build.js'));
  else root.VCLGarageRules = factory(root.VCL_GARAGE, root.VCLBuild);
})(typeof self !== 'undefined' ? self : this, function (Data, Build) {
  'use strict';
  const { abs, sin, cos, min, max, floor, ceil, sqrt, PI, atan2 } = Math;
  const M = Data.MODELS, R = Data.RULES, C = R.CHECK, HEIGHT = R.HEIGHT, CLEAR = R.CLEAR, CABIN = R.CABIN, KERB = R.KERB, LIMITS = R.LIMITS, TEXTS = R.TEXTS;
  const rad = (d) => d * (PI / 180), own = (o, k) => Object.prototype.hasOwnProperty.call(o, k), mod = (a, n) => a - n * floor(a / n);
  const px = (p) => (p.x === undefined ? p[0] : p.x), py = (p) => (p.y === undefined ? p[1] : p.y);

  // ---- frames ------------------------------------------------------------------------------------------------------------
  const axes = (f) => ({ ox: f.x, oy: f.y, oz: f.z, ux: -sin(f.heading), uy: cos(f.heading), angle: f.heading });
  const world = (ax, a, t, up) => [ax.ox + a * ax.uy + t * ax.ux, ax.oy - a * ax.ux + t * ax.uy, ax.oz + (up || 0)];
  const fwd = (yaw) => { const r = rad(yaw); return [-sin(r), cos(r)]; }, right = (yaw) => { const r = rad(yaw); return [cos(r), sin(r)]; };

  // ---- pieces ------------------------------------------------------------------------------------------------------------
  const MUST = { floor: 1, ceiling: 1, wall: 1, pillar: 1, gate: 1 };
  function put(o, m, a, t, up, yaw, kind, flat) {
    const [x, y, z] = world(o.ax, a, t, up), it = { model: m.model, x, y, z, heading: o.ax.angle + rad(yaw), kind, lift: -m.lo[2] };
    if (flat) it.roll = -PI / 2;
    if (MUST[kind]) it.must = true;
    o.list.push(it);
    return it;
  }
  const stand = (o, m, a, t, up, yaw, kind) => put(o, m, a, t, (up || 0) - m.lo[2], yaw, kind);
  function laid(o, m, a0, a1, t0, t1, top, bottom, kind) {
    const s = m.seen, long = s[1] - s[0], wide = s[3] - s[2], w = a1 - a0, d = t1 - t0, n = (len, size) => max(1, ceil(len / size - 1e-3));
    const deep = n(w, wide) * n(d, long) <= n(w, long) * n(d, wide), pa = deep ? wide : long, pt = deep ? long : wide, na = n(w, pa), nt = n(d, pt);
    for (let i = 0; i < na; i++) for (let j = 0; j < nt; j++) {
      const a = na > 1 ? a0 + i * (w - pa) / (na - 1) : (a0 + a1 - pa) / 2, t = nt > 1 ? t0 + j * (d - pt) / (nt - 1) : (t0 + t1 - pt) / 2;
      const step = (i % 2 * 2 + j % 2) * 0.0015, up = top !== null ? top - m.proud - step : bottom + m.proud + step;
      if (deep) put(o, m, a + s[3], t - s[0], up, 0, kind, true); else put(o, m, a + s[1], t + s[3], up, 90, kind, true);
    }
  }
  const edges = (w, d) => ({ front: { x: -w / 2, y: 0, yaw: 0, len: w }, right: { x: w / 2, y: 0, yaw: 90, len: d }, back: { x: w / 2, y: d, yaw: 180, len: w }, left: { x: -w / 2, y: d, yaw: 270, len: d } });
  const ORDER = ['front', 'right', 'back', 'left'];
  const on = (e, s, n) => { const [rx, ry] = right(e.yaw), [fx, fy] = fwd(e.yaw); return [e.x + rx * s + fx * n, e.y + ry * s + fy * n]; };
  const turn = (a) => a - 360 * floor((a + 180) / 360);
  // [name, how far along, the edge], or null.
  function edgeOf(plan, p) {
    if (!p) return null;
    const E = edges(plan.w, plan.d);
    for (const name of ORDER) {
      const e = E[name], [rx, ry] = right(e.yaw), [fx, fy] = fwd(e.yaw), dx = p.x - e.x, dy = p.y - e.y;
      if (abs(dx * fx + dy * fy) <= 0.3 && abs(turn((p.yaw || 0) - e.yaw)) < 1) return [name, dx * rx + dy * ry, e];
    }
    return null;
  }
  function run(o, e, a, b, hard0, hard1, n, kind) {
    let L = b - a, pick = null;
    if (L < 0.02) return;
    for (const m of [M.square, M.panel]) {
      const size = m.seen[1] - m.seen[0];
      if (L <= size + 1e-3) { if (!(hard0 && hard1) || L > m.hi[1] - m.lo[1] - 0.02) { pick = m; break; } }
      else if (!pick || ceil(L / size - 1e-3) < ceil(L / (pick.seen[1] - pick.seen[0]) - 1e-3)) pick = m;
    }
    if (pick) {
      const s = pick.seen, size = s[1] - s[0];
      if (hard0) a += s[0] - pick.lo[1];                                          // beside a doorway its joint counts too
      if (hard1) b += s[1] - pick.hi[1];
      L = b - a;
      const k = max(1, ceil(L / size - 1e-3));
      for (let i = 0; i < k; i++) {
        const from = k > 1 ? a + i * (L - size) / (k - 1) : hard0 ? a : hard1 ? b - size : (a + b - size) / 2, [x, y] = on(e, from - s[0], n - pick.proud - i % 2 * 0.012);
        put(o, pick, x, y, -0.03, e.yaw - 90, kind);
      }
      return;
    }
    const m = M.half, size = m.seen[3] - m.seen[2];
    if (L >= size) {
      const k = ceil(L / size - 1e-3);
      for (let i = 0; i < k; i++) {
        const from = a + (k > 1 ? i * (L - size) / (k - 1) : 0), [x, y] = on(e, from - m.seen[2], n - m.proud - i % 2 * 0.012);
        put(o, m, x, y, -0.03 - m.lo[1], e.yaw + 90, kind).pitch = PI / 2;
      }
      return;
    }
    const p = M.post, wide = p.hi[0] - p.lo[0], k = max(1, ceil(L / wide - 1e-3));
    for (let i = 0; i < k; i++) { const [x, y] = on(e, a + wide / 2 + (k > 1 ? i * (L - wide) / (k - 1) : (L - wide) / 2), n - p.hi[1] - i % 2 * 0.008); put(o, p, x, y, 0, e.yaw, kind); }
  }
  // A private garage has an ordinary door where the others have a lift.
  const byDoor = (plan) => plan.kind === 'private';
  function openings(plan) {
    const out = { front: [], right: [], back: [], left: [] };
    const hole = (p, wide, door) => { const at = edgeOf(plan, p); if (at) out[at[0]].push({ a: at[1] - wide / 2, b: at[1] + wide / 2, door }); };
    if (plan.gate) hole(plan.gate, plan.gate.w || 5);
    if (plan.lift) hole(plan.lift, byDoor(plan) ? R.DOOR.hole : R.DOORWAY.w, byDoor(plan));
    for (const name of ORDER) out[name].sort((p, q) => p.a - q.a);
    return out;
  }
  // Places side by side against each other, as rows.
  function rows(plan) {
    const out = [], used = [], bays = plan.bays || [];
    const beside = (p, q) => {
      if (abs(turn(p.yaw - q.yaw)) > 1) return false;
      const [rx, ry] = right(p.yaw), [fx, fy] = fwd(p.yaw), dx = q.x - p.x, dy = q.y - p.y;
      return abs(dx * fx + dy * fy + (q.l - p.l) / 2) < 0.1 && abs(abs(dx * rx + dy * ry) - (p.w + q.w) / 2) < 0.12;
    };
    bays.forEach((b, i) => {
      if (used[i]) return;
      const row = [b];
      used[i] = true;
      for (let more = true; more;) {
        more = false;
        bays.forEach((q, j) => { if (!used[j] && row.some((p) => beside(p, q))) { row.push(q); used[j] = more = true; } });
      }
      const [rx, ry] = right(b.yaw);
      row.sort((p, q) => (p.x * rx + p.y * ry) - (q.x * rx + q.y * ry));
      out.push(row);
    });
    return out;
  }
  function noseWall(plan, b) { const [fx, fy] = fwd(b.yaw), x = b.x + fx * (b.l / 2 + 0.15), y = b.y + fy * (b.l / 2 + 0.15); return x < -plan.w / 2 || x > plan.w / 2 || y < 0 || y > plan.d; }
  function walls(o, plan, holes) {
    const E = edges(plan.w, plan.d);
    for (const name of ORDER) {
      const e = E[name];
      let from = 0, hard = false;
      for (const h of holes[name]) if (!h.door) { run(o, e, from, h.a, hard, true, 0, 'wall'); from = h.b; hard = true; }
      run(o, e, from, e.len, hard, false, 0, 'wall');
    }
    for (const [x1, y1, x2, y2] of plan.walls || []) {
      const len = sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2);
      if (len > 0.05) run(o, { x: x1, y: y1, yaw: atan2(y2 - y1, x2 - x1) * (180 / PI), len }, 0, len, true, true, M.panel.proud, 'wall');
    }
  }
  function gate(o, plan, look) {
    const g = plan.gate, at = g && edgeOf(plan, g);
    if (!at) return;
    const s = at[1], e = at[2], wide = g.w || 5;
    if (g.kind === 'barrier') {
      let [x, y] = on(e, s - wide / 2 - 0.02, 0.45);
      stand(o, M.barrier, x, y, 0, e.yaw, 'gate');
      [x, y] = on(e, s + wide / 2 + 0.35, 0.35);
      stand(o, M.ticket, x, y, 0, e.yaw + 180, 'decor');
    } else { const [x, y] = on(e, s, -0.16); put(o, M[look.door], x, y, 0, e.yaw, 'gate'); }
    if (o.opts.lobby === false) return;
    const half = wide / 2, deep = R.LOBBY;
    const box = (a0, a1, n0, n1, top, bottom, kind) => { const [ox, oy] = on(e, s, 0), [wx, wy, wz] = world(o.ax, ox, oy, 0); laid({ ax: axes({ x: wx, y: wy, z: wz, heading: o.ax.angle + rad(e.yaw) }), list: o.list, opts: o.opts }, M.panel, a0, a1, n0, n1, top, bottom, kind); };
    box(-half - 0.3, half + 0.3, -deep, -0.2, -0.006, null, 'lobby');
    box(-half - 0.3, half + 0.3, -deep, -0.2, null, (plan.h || HEIGHT) - 0.02, 'lobby');
    for (const side of [-1, 1]) { const m = M.square, [x, y] = on(e, s + side * (half + 0.02 + m.proud), -0.31 - m.seen[1]); put(o, m, x, y, -0.03, e.yaw, 'lobby'); }
    const m = M.panel, [x, y] = on(e, s - (m.seen[0] + m.seen[1]) / 2, -deep);
    put(o, m, x, y, -0.03, e.yaw - 90, 'lobby');
  }
  function lift(o, plan, look) {
    const p = plan.lift;
    if (!p) return;
    const e = { x: p.x, y: p.y, yaw: p.yaw || 0 }, head = M.half;
    if (byDoor(plan)) {
      const [hx, hy] = on(e, R.DOOR.w / 2, 0.03), [fx, fy] = on(e, 0, 0.035);
      put(o, M.house_door, hx, hy, 0.012, e.yaw + 180, 'door'); put(o, M.house_frame, fx, fy, 0.012, e.yaw, 'door');
      return;
    }
    if (o.opts.cabin === false) { const [x, y] = on(e, 0, -0.01); put(o, M.frame, x, y, 0, e.yaw + 180, 'frame'); }
    else { const [x, y] = on(e, 0, -0.05); put(o, M[look.lift], x, y, 0, e.yaw + 180, 'lift_door'); }
    const [x, y] = on(e, -(head.seen[0] + head.seen[1]) / 2, -head.proud - 0.02);
    put(o, head, x, y, R.DOORWAY.head, e.yaw - 90, 'wall');
    if (o.opts.cabin !== false) o.list.push(...cabin(plan, o.frame, o.opts));
  }
  function cabin(plan, frame, opts) {
    const o = { ax: axes(frame), frame, list: [], opts: opts || {} }, p = plan.lift;
    if (!p) return o.list;
    const e = { x: p.x, y: p.y, yaw: p.yaw || 0 }, back = -0.32, B = M.block, W = M.square, L = M.panel_light;
    let [x, y] = on(e, 0, back - B.hi[1] + 0.16);
    put(o, B, x, y, -B.hi[2] - 0.004, e.yaw, 'floor');
    put(o, B, x, y, CABIN.h, e.yaw, 'ceiling');
    for (const [s, n, a, from] of [[0, CABIN.d / 2, 180, -(W.seen[0] + W.seen[1]) / 2], [CABIN.w / 2, 0, 90, CABIN.d / 2 - W.seen[1]], [-CABIN.w / 2, 0, 270, -CABIN.d / 2 - W.seen[0]]]) {
      const [cx, cy] = on(e, s, back - CABIN.d / 2 - n), f = { x: cx, y: cy, yaw: e.yaw + a };
      [x, y] = on(f, from, -W.proud);
      put(o, W, x, y, -0.03, f.yaw - 90, 'cabin');
    }
    [x, y] = on(e, 0, back - CABIN.d / 2);
    put(o, L, x, y, CABIN.h - L.drop, e.yaw, 'lamp');
    for (const q of o.list) q.lift_part = true;
    return o.list;
  }
  const LINES = {
    tape: (o, m, b, x, y, fx, fy, wall) => { const t = wall ? -b.l / 2 + m.hi[1] : 0; put(o, m, x + fx * t, y + fy * t, 0.004, b.yaw, 'line'); },
    strip: (o, m, b, x, y) => { put(o, m, x, y, 0.004 + m.lo[2], b.yaw + 90, 'line').roll = PI; },
  };
  function marks(o, plan, look) {
    const K = M.half, draw = LINES[look.line];
    for (const row of rows(plan)) {
      const first = row[0], last = row[row.length - 1], [rx, ry] = right(first.yaw), [fx, fy] = fwd(first.yaw), wall = noseWall(plan, first);
      if (draw) for (let i = 0; i <= row.length; i++) { const b = row[max(i, 1) - 1], side = i === 0 ? -b.w / 2 : b.w / 2; draw(o, M[look.line], b, b.x + rx * side, b.y + ry * side, fx, fy, wall); }
      if (look.kerb === false || !wall || abs(mod(turn(first.yaw), 90)) >= 1) continue;
      const x0 = first.x - rx * first.w / 2, y0 = first.y - ry * first.w / 2, wide = (last.x + rx * last.w / 2 - x0) * rx + (last.y + ry * last.w / 2 - y0) * ry, s = K.seen, size = s[1] - s[0], n = max(1, ceil(wide / size - 1e-3));
      for (let k = 0; k < n; k++) {
        const c = n > 1 ? size / 2 + k * (wide - size) / (n - 1) : wide / 2, a = c - (s[0] + s[1]) / 2, t = first.l / 2 - KERB.out - s[2];
        put(o, K, x0 + rx * a + fx * t, y0 + ry * a + fy * t, KERB.up - K.proud - k % 2 * 0.0015, first.yaw - 90, 'kerb', true);
      }
    }
  }
  // Paint and stone on the walls: those the places stand against have their own.
  function bayWalls(plan) {
    const out = {};
    for (const b of plan.bays || []) {
      const [fx, fy] = fwd(b.yaw);
      for (const side of [-1, 1]) {
        const x = b.x + fx * (b.l / 2 + 0.5) * side, y = b.y + fy * (b.l / 2 + 0.5) * side;
        if (y > plan.d) out.back = true; else if (y < 0) out.front = true;
        if (x > plan.w / 2) out.right = true; else if (x < -plan.w / 2) out.left = true;
      }
    }
    return out;
  }
  function painted(o, e, a, b, hard0, hard1, colour) {
    const skins = [];
    if (!Build.cover(skins, Data.SKIN.models[colour], a, b, hard0 ? a : -Infinity, hard1 ? b : Infinity, 0)) return;
    for (const p of skins) {
      const [x, y] = on(e, p.s, 0.012 + p.n), turned = p.pitch === null ? 'up' : p.pitch > 0 ? 'low' : 'high', [ox, oy, oz] = world(o.ax, x, y, p.u + Data.PAINT_UP[turned]);
      const it = { model: p.m, x: ox, y: oy, z: oz, heading: o.ax.angle + rad(e.yaw + p.yaw), kind: 'cladding', lift: Data.SKIN.tall, tint: Data.SKIN.tints[colour] };
      if (p.pitch !== null) it.pitch = rad(p.pitch);
      o.list.push(it);
    }
  }
  function stone(o, e, a, b, m) {
    const y = m.along === 'y', a0 = m.lo[y ? 1 : 0], w = m.hi[y ? 1 : 0] - a0, n = max(1, ceil((b - a) / w - 1e-3));
    if (b - a < w) return;
    for (let k = 0; k < n; k++) {
      const s = a + (n > 1 ? k * (b - a - w) / (n - 1) : 0), proud = 0.03 - k % 2 * 0.002, [px_, py_] = y ? on(e, s + w + a0, proud - m.hi[0]) : on(e, s - a0, proud - m.hi[1]);
      put(o, m, px_, py_, -m.lo[2], e.yaw + (y ? 90 : 0), 'cladding');
    }
  }
  function clad(o, plan, look, holes) {
    const E = edges(plan.w, plan.d), busy = bayWalls(plan);
    for (const name of ORDER) {
      const what = busy[name] ? look.bays : look.rest;
      if (!what) continue;
      const e = E[name], stretch = (a, b, h0, h1) => { if (b - a < 0.6) return; if (own(M, what)) stone(o, e, a, b, M[what]); else painted(o, e, a, b, h0, h1, what); };
      let from = 0, hard = false;
      for (const h of holes[name]) { stretch(from, h.a, hard, true); from = h.b; hard = true; }
      stretch(from, e.len, hard, false);
    }
  }
  function hang(o, e, m, s, up) { const [x, y] = on(e, s, 0.034 + m.hi[1]); put(o, m, x, y, up, e.yaw + 180, 'decor'); }
  const FACING = { front: 'back', back: 'front', left: 'right', right: 'left' };
  function dress(o, plan, look, holes) {
    const E = edges(plan.w, plan.d), H = plan.h || HEIGHT;
    const clear = (name, a, b) => {
      if (a < 0.1 || b > E[name].len - 0.1 || holes[name].some((h) => b > h.a - 0.35 && a < h.b + 0.35)) return false;
      return !KITS.some((k) => { const at = edgeOf(plan, plan.kit && plan.kit[k]); return at && at[0] === name && b > at[1] - 1.25 && a < at[1] + 1.25; });
    };
    const up = edgeOf(plan, plan.lift);
    if (up) {
      const [wall, at, e] = up;
      if (!byDoor(plan)) hang(o, e, M.exit, at, 2.76);
      for (const side of [1, -1]) { const s = at + side * 1.65; if (clear(wall, s - 0.25, s + 0.25)) { hang(o, e, M.extinguisher, s, 0.1); break; } }
      if (look.bench && !(plan.bays || []).some((b) => b.t === 'workshop')) for (const side of [1, -1]) {
        const s = at + side * 3.1;
        if (!clear(wall, s - 1, s + 1)) continue;
        const [x, y] = on(e, s, 0.36), bench = box(x, y, e.yaw, 2, 0.7);
        const placed = (it) => {                               // what he placed there himself comes first
          const m = own(M, it[0]) ? M[it[0]] : M[Data.KEY[it[0]]];
          if (!m || m.hung) return false;
          const [fx, fy] = dir(it[4] || 0), mx = (m.lo[0] + m.hi[0]) / 2, my = (m.lo[1] + m.hi[1]) / 2;
          return meet(bench, box(it[1] + mx * fy + my * fx, it[2] - mx * fx + my * fy, it[4] || 0, m.hi[0] - m.lo[0], m.hi[1] - m.lo[1]));
        };
        if (!(plan.bays || []).some((b) => meet(bench, box(b.x, b.y, b.yaw, b.w, b.l))) && !(plan.items || []).some(placed)) { put(o, M.bench, x, y, 0, e.yaw + 180, 'decor'); break; }
      }
    }
    const g = edgeOf(plan, plan.gate), facing = g && FACING[g[0]];
    if (facing) {
      const e = E[facing];
      if (clear(facing, 0.4, 1.4)) hang(o, e, M.mirror, 0.9, 2.45);
      if (clear(facing, e.len - 1, e.len - 0.4)) hang(o, e, M.camera, e.len - 0.7, H - 0.35);
    }
    if (look.beams) {
      const m = M.beam, long = m.hi[1] - m.lo[1], lines = max(1, floor(plan.d / 4.6)), n = max(1, ceil(plan.w / long - 1e-3));
      for (let j = 1; j <= lines; j++) for (let i = 0; i < n; i++) put(o, m, n > 1 ? -plan.w / 2 + long / 2 + i * (plan.w - long) / (n - 1) : 0, j * plan.d / (lines + 1), H - m.hi[2] + 0.01 - i % 2 * 0.003, 90, 'decor');
    }
    if (look.duct) { const e = E.back, n = floor(e.len / 4); for (let i = 0; i < n; i++) { const [x, y] = on(e, (e.len - n * 4) / 2 + i * 4, 0.62); put(o, M.duct, x, y, H - 0.04, e.yaw + 90, 'decor'); } }
    if (look.accent) for (const b of plan.bays || []) put(o, M[look.accent], b.x, b.y, H - M[look.accent].drop, b.yaw + 90, 'lamp');
  }
  // The equipment bought, inside its corner. Rows of Data.KIT: [model, along, up, turn].
  function station(o, z, list, name, bay) {
    const e = { x: z.x, y: z.y, yaw: z.yaw || 0 };
    for (const r of list) {
      const m = M[r[0]], quarter = mod((r[3] || 0) / 90, 4);
      let [lx, hx, ly, hy] = [-m.hi[0], -m.lo[0], -m.hi[1], -m.lo[1]];
      for (let i = 1; i <= quarter; i++) [lx, hx, ly, hy] = [-hy, -ly, lx, hx];
      const [x, y] = on(e, r[1] - (lx + hx) / 2, 0.04 - ly);
      Object.assign(put(o, m, x, y, r[2] - (m.hung ? 0 : m.lo[2]), e.yaw + 180 + (r[3] || 0), 'kit'), { station: name, bay });
    }
  }
  // The dressing of a workshop bay that was bought: see vcl_workshop_corner in the game.
  function corner(o, plan) {
    if (!(o.opts.kit && o.opts.kit.workshop) || plan.bare === 'all') return;
    const K = Data.CORNER, look = Data.LOOKS[plan.look] || Data.LOOKS.compact, all = dressing(plan), one = all.find((c) => c.n === o.opts.bay) || all[0];
    if (!one) return;
    if (!plan.bare) for (const u of one.units) station(o, u, K.kinds.find((k) => k.key === u.key).rows, 'workshop', one.n);
    const m = M[K.lamp], g = look.glow;
    for (const p of one.lamps) Object.assign(put(o, m, p.x, p.y, (plan.h || HEIGHT) - m.drop, p.yaw + 90, 'lamp'), { glow: [K.glow, g[1], g[2], g[3]], station: 'workshop', bay: one.n });
    Object.assign(put(o, M[K.mat], one.bay.x, one.bay.y, 0, one.bay.yaw + 90, 'kit'), { station: 'workshop', bay: one.n, flat: true });
  }
  // Lamps: those of the plan, or an even grid. [[x, y]]
  function lamps(plan) {
    if (plan.lamps) return plan.lamps.map((p) => [px(p), py(p)]);
    const g = (own(Data.LOOKS, plan.look) ? Data.LOOKS[plan.look] : Data.LOOKS.compact).grid;
    let nx = max(1, floor(plan.w / g[0] + 0.5)), ny = max(1, floor(plan.d / g[1] + 0.5));
    while (nx * ny > g[2]) { if (plan.w / nx <= plan.d / ny) nx--; else ny--; }
    const out = [];
    for (let j = 1; j <= ny; j++) for (let i = 1; i <= nx; i++) out.push([-plan.w / 2 + (i - 0.5) * plan.w / nx, (j - 0.5) * plan.d / ny]);
    return out;
  }
  const KITS = ['repair', 'paint', 'custom'];
  function pieces(plan, frame, options) {
    const opts = options || {}, look = Data.LOOKS[plan.look] || Data.LOOKS.compact, o = { ax: axes(frame), frame, list: [], opts }, hw = plan.w / 2, over = 0.25, h = plan.h || HEIGHT, holes = openings(plan);
    laid(o, M.panel, -hw - over, hw + over, -over, plan.d + over, 0, null, 'floor');
    laid(o, M.panel, -hw - over, hw + over, -over, plan.d + over, null, h, 'ceiling');
    walls(o, plan, holes);
    const post = M[look.pillar];
    for (const p of plan.pillars || []) put(o, post, px(p), py(p), -post.lo[2] - (post.sunk || 0), 0, 'pillar');
    gate(o, plan, look);
    lift(o, plan, look);
    const lamp = M[look.lamp];
    for (const p of lamps(plan)) put(o, lamp, p[0], p[1], h - lamp.drop, look.across ? 90 : 0, 'lamp');
    marks(o, plan, look);
    clad(o, plan, look, holes);
    for (const name of KITS) if (plan.kit && plan.kit[name] && opts.kit && opts.kit[name]) station(o, plan.kit[name], Data.KIT[name], name);
    corner(o, plan);
    if (opts.dress !== false) dress(o, plan, look, holes);
    // (what is bought in the game is there when opts.gear says so ; without it, everything: the count and the check)
    for (const it of plan.items || []) { const k = own(M, it[0]) ? it[0] : Data.KEY[it[0]], m = M[k]; if (m && !(own(Data.GEAR, k) && opts.gear && !opts.gear[k])) put(o, m, it[1], it[2], (it[3] || 0) - (m.hung ? 0 : m.lo[2]), it[4] || 0, 'decor'); }
    return o.list;
  }

  // ---- check ---------------------------------------------------------------------------------------------------------------
  const most = (places, dressed) => { const list = dressed ? R.DRESSED : R.MOST; return (list.find((r) => places <= r[0]) || list[list.length - 1])[1]; };
  const r6 = (v) => floor(v * 1e6 + 0.5) / 1e6, dir = (deg) => [r6(-sin(rad(deg))), r6(cos(rad(deg)))];
  const box = (x, y, yaw, w, l) => { const [fx, fy] = dir(yaw); return { x, y, fx, fy, a: l / 2, b: w / 2 }; };
  const corners = (q) => [[1, 1], [1, -1], [-1, -1], [-1, 1]].map((s) => [q.x + q.fx * q.a * s[0] + q.fy * q.b * s[1], q.y + q.fy * q.a * s[0] - q.fx * q.b * s[1]]);
  function meet(p, q) {
    const dx = q.x - p.x, dy = q.y - p.y;
    for (const [ux, uy] of [[p.fx, p.fy], [p.fy, -p.fx], [q.fx, q.fy], [q.fy, -q.fx]]) {
      const reach = p.a * abs(p.fx * ux + p.fy * uy) + p.b * abs(p.fy * ux - p.fx * uy) + q.a * abs(q.fx * ux + q.fy * uy) + q.b * abs(q.fy * ux - q.fx * uy);
      if (abs(dx * ux + dy * uy) >= reach - 1e-9) return false;
    }
    return true;
  }
  function away(q, x, y) {
    const dx = x - q.x, dy = y - q.y;
    let a = abs(dx * q.fx + dy * q.fy) - q.a, b = abs(dx * q.fy - dy * q.fx) - q.b;
    if (a < 0) a = 0;
    if (b < 0) b = 0;
    return sqrt(a * a + b * b);
  }
  function wallBox(w) {
    const [x1, y1, x2, y2] = w, len = sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2), q = { x: (x1 + x2) / 2, y: (y1 + y2) / 2, a: len / 2, b: C.wall, fx: 0, fy: 1 };
    if (len > 0.01) { q.fx = r6((x2 - x1) / len); q.fy = r6((y2 - y1) / len); }
    return q;
  }
  const kitBox = (z, w, d) => { const [fx, fy] = dir(z.yaw); return box(z.x + fx * d / 2, z.y + fy * d / 2, z.yaw, w, d); };
  // ---- the corner of a workshop bay: core/vcl_workshop_corner.luau and Plan.corners ---------------------------------------------
  const SIDE = 0.25, TAIL = 0.5, GAP = 0.05, END = 0.1, FAR = 9, ASIDE = [1.25, 1.0, 1.45, 0.75, 1.7], BAR = { w: 0.25, l: 2.1 };
  const around = (x, y, fx, fy, w, l) => { const hx = (abs(fy) * w + abs(fx) * l) / 2, hy = (abs(fx) * w + abs(fy) * l) / 2; return [x - hx, y - hy, x + hx, y + hy]; };
  // Such a box as a wall sees it: along it from, to, and out of it from, to ; and a point of that wall.
  const SEEN = {
    front: (p, q) => [q[0] + p.w / 2, q[2] + p.w / 2, q[1], q[3]], right: (p, q) => [q[1], q[3], p.w / 2 - q[2], p.w / 2 - q[0]],
    back: (p, q) => [p.w / 2 - q[2], p.w / 2 - q[0], p.d - q[3], p.d - q[1]], left: (p, q) => [p.d - q[3], p.d - q[1], q[0] + p.w / 2, q[2] + p.w / 2] };
  const POINT = { front: (p, s) => [s - p.w / 2, 0, 0], right: (p, s) => [p.w / 2, s, 90], back: (p, s) => [p.w / 2 - s, p.d, 180], left: (p, s) => [-p.w / 2, p.d - s, 270] };
  function nearest(plan, taken, bay, w, d) {
    let at = null, cost = FAR * FAR;
    for (const wall of ['front', 'right', 'back', 'left']) {
      const long = wall === 'front' || wall === 'back' ? plan.w : plan.d, shut = [];
      for (const q of taken) { const [a, b, near, far] = SEEN[wall](plan, q); if (near < d + 0.04 + GAP && far > 0) shut.push([a - GAP, b + GAP]); }
      shut.sort((p, q) => p[0] - q[0]);
      shut.push([long - END, long]);
      const want = SEEN[wall](plan, [bay.x, bay.y, bay.x, bay.y])[0];
      let from = END;
      for (const q of shut) {
        if (q[0] - from >= w) {
          const [x, y, yaw] = POINT[wall](plan, min(max(want, from + w / 2), q[0] - w / 2)), far = (x - bay.x) ** 2 + (y - bay.y) ** 2;
          if (far < cost - 1e-6) { at = { x, y, yaw }; cost = far; }
        }
        from = max(from, q[1]);
      }
    }
    return at;
  }
  function dressing(plan) {
    const bays = plan.bays || [], out = [];
    if (!bays.some((b) => b.t === 'workshop')) return out;
    const taken = [], high = [], H = plan.h || HEIGHT, add = (q) => taken.push(around(q.x, q.y, q.fx, q.fy, 2 * q.b, 2 * q.a));
    for (const w of plan.walls || []) add(wallBox(w));
    for (const p of plan.pillars || []) add(box(px(p), py(p), 0, 2 * C.pillar, 2 * C.pillar));
    for (const name of KITS) if (plan.kit && plan.kit[name]) add(kitBox(plan.kit[name], C.kit.w, C.kit.d));
    if (plan.gate) add(kitBox(plan.gate, (plan.gate.w || 5) + 0.7, 3));
    if (plan.drive) add(box(plan.drive.x, plan.drive.y, plan.drive.yaw, C.car.w, C.car.l));
    if (plan.lift) {
      add(kitBox(plan.lift, C.gap + 0.7, 1.5));
      if (!edgeOf(plan, plan.lift)) add(kitBox({ x: plan.lift.x, y: plan.lift.y, yaw: plan.lift.yaw + 180 }, CABIN.w + 0.2, CABIN.d + 0.2));
    }
    const look = Data.LOOKS[plan.look] || Data.LOOKS.compact, o = { ax: axes({ x: 0, y: 0, z: 0, heading: 0 }), list: [], opts: {} };
    dress(o, plan, look, openings(plan));
    for (const it of plan.items || []) { const m = own(M, it[0]) ? M[it[0]] : M[Data.KEY[it[0]]]; if (m) put(o, m, it[1], it[2], (it[3] || 0) - (m.hung ? 0 : m.lo[2]), it[4] || 0, 'decor'); }
    for (const p of lamps(plan)) put(o, M[look.lamp], p[0], p[1], H - M[look.lamp].drop, look.across ? 90 : 0, 'lamp');
    for (const it of o.list) {
      const m = M[Data.KEY[it.model]], [fx, fy] = dir(it.heading * 180 / PI), mx = (m.lo[0] + m.hi[0]) / 2, my = (m.lo[1] + m.hi[1]) / 2;
      const q = around(it.x + mx * fy + my * fx, it.y - mx * fx + my * fy, fx, fy, m.hi[0] - m.lo[0], m.hi[1] - m.lo[1]);
      if (it.z + m.hi[2] > 0.05 && it.z + m.lo[2] < 2.3) taken.push(q);
      if (it.z + m.hi[2] > H - 0.65) high.push(q);
    }
    for (const b of bays) { const [fx, fy] = dir(b.yaw); taken.push(around(b.x, b.y, fx, fy, b.w + 2 * SIDE, b.l + 2 * TAIL)); }
    for (const b of bays) {
      if (b.t !== 'workshop' || out.length >= 2) continue;
      const [fx, fy] = dir(b.yaw), one = { n: b.n, bay: b, units: [], lamps: [] };
      for (const k of Data.CORNER.kinds) {
        const at = nearest(plan, taken, b, k.w, k.d);
        if (!at) continue;
        one.units.push(Object.assign(at, { key: k.key, w: k.w, d: k.d }));
        const [ux, uy] = dir(at.yaw), deep = k.d + 0.04;
        taken.push(around(at.x + ux * deep / 2, at.y + uy * deep / 2, ux, uy, k.w, deep));
      }
      for (const side of [-1, 1]) for (const off of ASIDE) {
        const x = b.x + fy * off * side, y = b.y - fx * off * side, q = around(x, y, fx, fy, BAR.w, BAR.l);
        if (q[0] < -plan.w / 2 || q[2] > plan.w / 2 || q[1] < 0 || q[3] > plan.d || high.some((h) => q[0] < h[2] && q[2] > h[0] && q[1] < h[3] && q[3] > h[1])) continue;
        one.lamps.push({ x, y, yaw: b.yaw });
        break;
      }
      out.push(one);
    }
    return out;
  }
  // bare: without the dressing of the workshop bays.
  function obstacles(plan, bare) {
    const out = [];
    if (!bare) for (const c of dressing(plan)) for (const u of c.units) out.push(kitBox(u, u.w, u.d));
    for (const w of plan.walls || []) out.push(wallBox(w));
    for (const p of plan.pillars || []) out.push(box(px(p), py(p), 0, 2 * C.pillar, 2 * C.pillar));
    for (const name of KITS) { const z = plan.kit && plan.kit[name]; if (z) out.push(kitBox(z, C.kit.w, C.kit.d)); }
    for (const b of plan.bays || []) { const q = box(b.x, b.y, b.yaw, min(b.w, C.car.w), min(b.l, C.car.l)); q.bay = b.n; out.push(q); }
    return out;
  }
  // The search of a way for a car, from the gate then from each place: see the game's file.
  const MOVES = [];
  for (const way of [1, -1]) { const a = 360 / C.bends; MOVES.push({ way, turn: 0, len: 1 }, { way, turn: a * way, side: 1 }, { way, turn: -a * way, side: -1 }); }
  const cell = (s, x, y, h) => (floor(x + s.w / 2) * 64 + floor(y)) * C.bends + mod(floor(h / (360 / C.bends) + 0.5), C.bends);
  function free(s, x, y, h, open) {
    const [fx, fy] = dir(h), { r, edge } = C.car;
    for (const k of C.car.discs) {
      const qx = x + fx * k, qy = y + fy * k;
      if (qx < -s.w / 2 + edge || qx > s.w / 2 - edge || qy < edge || qy > s.d - edge) return false;
      const c = floor(qx + s.w / 2) * 64 + floor(qy);
      let near = s.near.get(c);
      if (!near) { const cx = floor(qx + s.w / 2) - s.w / 2 + 0.5, cy = floor(qy) + 0.5; near = s.solid.filter((q) => away(q, cx, cy) < r + 0.71); s.near.set(c, near); }
      for (const q of near) if ((q.bay === undefined ? null : q.bay) !== (open === null ? NaN : open) && away(q, qx, qy) < r) return false;
    }
    return true;
  }
  function moved(s, x, y, h, m, open) {
    const [fx, fy] = dir(h);
    if (m.turn === 0) { const nx = x + fx * m.len * m.way, ny = y + fy * m.len * m.way; return free(s, nx, ny, h, open) ? [nx, ny, h] : null; }
    const T = C.turn * m.side, cx = x - fy * T, cy = y + fx * T, mid = h + m.turn / 2, last = h + m.turn;
    let [gx, gy] = dir(mid);
    if (!free(s, cx + gy * T, cy - gx * T, mid, open)) return null;
    [gx, gy] = dir(last);
    const nx = cx + gy * T, ny = cy - gx * T;
    return free(s, nx, ny, last, open) ? [nx, ny, last] : null;
  }
  // The numbers of the places no car can reach.
  function search(plan, bare) {
    const s = { w: plan.w, d: plan.d, near: new Map(), solid: obstacles(plan, bare) }, seen = new Set(), bad = [], p = plan.drive;
    const queue = [];
    let goal = null;
    if (p) { const [fx, fy] = dir(p.yaw), x = p.x - fx * C.axle, y = p.y - fy * C.axle; goal = [x, y, p.yaw]; if (free(s, x, y, p.yaw, null)) { queue.push([x, y, p.yaw]); seen.add(cell(s, x, y, p.yaw)); } }
    for (let head = 0; head < queue.length; head++) for (const m of MOVES) { const q = moved(s, queue[head][0], queue[head][1], queue[head][2], m, null); if (q) { const k = cell(s, q[0], q[1], q[2]); if (!seen.has(k)) { seen.add(k); queue.push(q); } } }
    const arrived = (q, open) => !!goal && abs(q[0] - goal[0]) <= 0.8 && abs(q[1] - goal[1]) <= 0.8 && abs(turn(q[2] - goal[2])) <= 23 && free(s, goal[0], goal[1], goal[2], open);
    for (const b of plan.bays || []) {
      const [fx, fy] = dir(b.yaw), x = b.x - fx * C.axle, y = b.y - fy * C.axle, list = free(s, x, y, b.yaw, b.n) ? [[x, y, b.yaw]] : [], mine = new Set();
      let out = false;
      for (let head = 0; !out && head < list.length && head < C.most; head++) for (const m of MOVES) {
        const q = moved(s, list[head][0], list[head][1], list[head][2], m, b.n);
        if (!q) continue;
        const k = cell(s, q[0], q[1], q[2]);
        if (seen.has(k) || arrived(q, b.n)) { out = true; break; }
        if (!mine.has(k)) { mine.add(k); list.push(q); }
      }
      if (!out) bad.push(b.n);
    }
    return bad;
  }
  // On foot from the lift to the gate, between parked cars.
  function walk(plan, solid) {
    const p = plan.lift, g = plan.gate, r = C.person;
    if (!p || !g) return false;
    const [fx, fy] = dir(p.yaw), [gx, gy] = dir(g.yaw), nx = ceil(plan.w * 2), ny = ceil(plan.d * 2);
    const ok = (i, j) => { if (i < 0 || j < 0 || i >= nx || j >= ny) return false; const x = (i + 0.5) / 2 - plan.w / 2, y = (j + 0.5) / 2; return solid.every((q) => away(q, x, y) >= r); };
    const i = floor((p.x + fx * 0.75 + plan.w / 2) * 2), j = floor((p.y + fy * 0.75) * 2);
    if (!ok(i, j)) return false;
    const seen = new Set([i * 256 + j]), queue = [[i, j]];
    for (let head = 0; head < queue.length; head++) {
      const q = queue[head], dx = (q[0] + 0.5) / 2 - plan.w / 2 - g.x, dy = (q[1] + 0.5) / 2 - g.y;
      if (dx * gx + dy * gy <= 1 && abs(dx * gy - dy * gx) <= (g.w || 5) / 2 - 0.3) return true;
      for (const s of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const a = q[0] + s[0], b = q[1] + s[1]; if (!seen.has(a * 256 + b)) { seen.add(a * 256 + b); if (ok(a, b)) queue.push([a, b]); } }
    }
    return false;
  }
  // { ok, list: [{ code, text, n }], pieces }
  function check(plan) {
    const list = [], add = (code, n, ...words) => { let i = 0; const q = { code, text: TEXTS[code].replace(/%[ds]/g, () => String(words[i++])) }; if (n !== null) q.n = n; list.push(q); };
    const hw = plan.w / 2, d = plan.d, eps = 0.02, inside = (q) => corners(q).every((c) => !(c[0] < -hw - eps || c[0] > hw + eps || c[1] < -eps || c[1] > d + eps));
    const bays = plan.bays || [], full = bays.map((b) => box(b.x, b.y, b.yaw, b.w, b.l)), tight = bays.map((b) => box(b.x, b.y, b.yaw, b.w - 2 * C.skin, b.l - 2 * C.skin));
    bays.forEach((b, i) => { if (!inside(full[i])) add('outside', b.n, 'Place ' + b.n); });
    (plan.pillars || []).forEach((p, i) => { if (!inside(box(px(p), py(p), 0, 0.02, 0.02))) add('outside', null, 'Pillar ' + (i + 1)); });
    if (plan.drive && !inside(box(plan.drive.x, plan.drive.y, plan.drive.yaw, C.car.w, C.car.l))) add('outside', null, 'The arrival of the cars');
    bays.forEach((b, i) => { if (tight.slice(0, i).some((q) => meet(tight[i], q))) add('bays_overlap', b.n, b.n); });
    bays.forEach((b, i) => {
      if ((plan.walls || []).some((w) => meet(tight[i], wallBox(w)))) add('bay_through_wall', b.n, b.n);
      if ((plan.pillars || []).some((p) => away(tight[i], px(p), py(p)) < C.pillar)) add('pillar_in_bay', b.n, b.n);
    });
    if ((plan.h || HEIGHT) < CLEAR - 1e-9) add('low', null);

    const g = plan.gate, at = edgeOf(plan, g), dressed = dressing(plan).length > 0;
    let bare = null;
    if (!at) add('no_gate', null); else if ((g.w || 5) < C.narrow) add('gate_narrow', null);
    const l = edgeOf(plan, plan.lift), clash = l && at && l[0] === at[0] && abs(l[1] - at[1]) < (g.w || 5) / 2 + C.gap / 2;
    let there = !clash && walk(plan, obstacles(plan));
    if (!there && !clash && dressed) { bare = 'floor'; there = walk(plan, obstacles(plan, true)); }
    if (!there) add(byDoor(plan) ? 'door_unreachable' : 'lift_unreachable', null);

    const kept = full.slice();
    if (at) kept.push(kitBox(g, g.w || 5, 2));
    if (plan.lift) kept.push(kitBox(plan.lift, C.gap + 0.2, 1.2));
    for (const p of plan.pillars || []) kept.push(box(px(p), py(p), 0, 2 * C.pillar, 2 * C.pillar));
    for (const w of plan.walls || []) kept.push(wallBox(w));
    for (const name of KITS) {
      const z = plan.kit && plan.kit[name];
      if (!z) continue;
      const e = edgeOf(plan, z), q = kitBox(z, C.kit.w - 0.04, C.kit.d - 0.04);
      if (!e || e[1] < C.kit.w / 2 - 0.02 || e[1] > e[2].len - C.kit.w / 2 + 0.02 || kept.some((k) => meet(q, k))) add('kit_blocks', null, name);
      kept.push(q);
    }
    const n = pieces(plan, { x: 0, y: 0, z: 0, heading: 0 }, { kit: { repair: true, paint: true, custom: true } }).length, limit = most(bays.length);
    if (n > limit) add('too_many_objects', null, n, limit);
    // Its workshop bay is dressed as far as the level bears it: that is never a fault of the plan.
    const over = n <= limit && pieces(plan, { x: 0, y: 0, z: 0, heading: 0 }, { kit: { repair: true, paint: true, custom: true, workshop: true } }).length > most(bays.length, true);
    let bad = search(plan, bare !== null);
    if (bad.length && dressed && bare === null) { bare = 'floor'; bad = search(plan, true); }
    if (over) bare = 'all';
    for (const b of bad) add('no_drive_way', b, b);
    return { ok: !list.length, list, pieces: n, bare };
  }

  // ---- text ------------------------------------------------------------------------------------------------------------------
  const MARK = { compact: 'c', standard: 's', suv: 'u', custom: 'k', workshop: 'w' }, TYPE = Object.create(null);
  for (const k of Object.keys(MARK)) TYPE[MARK[k]] = k;
  const whole = (v) => String(v === 0 ? 0 : v), cm = (v) => whole(floor(v * 100 + 0.5)), deg = (v) => whole(mod(floor((v || 0) * 10 + 0.5), 3600));
  function sum(text) { let h = 7; for (let i = 0; i < text.length; i++) h = (h * 31 + text.charCodeAt(i)) % 1000000007; return String(h); }
  const pose = (p) => (p ? cm(p.x) + ',' + cm(p.y) + ',' + deg(p.yaw) : ''), each = (list, f) => (list || []).map(f).join(';');
  function encode(plan) {
    const point = (p) => cm(px(p)) + ',' + cm(py(p));
    const text = ['VP1', plan.id || '', String(plan.name || '').replace(/[^A-Za-z0-9 \-_.]/g, '').slice(0, 40), plan.kind || 'residential', whole(plan.level || 1),
      cm(plan.w) + ',' + cm(plan.d) + ',' + cm(plan.h || HEIGHT), plan.look || 'compact',
      each(plan.bays, (b) => [whole(b.n), cm(b.x), cm(b.y), deg(b.yaw), cm(b.w), cm(b.l), own(MARK, b.t) ? MARK[b.t] : 's'].join(',')), each(plan.walls, (w) => w.map(cm).join(',')), each(plan.pillars, point),
      plan.lamps ? each(plan.lamps, point) : '-', plan.gate ? pose(plan.gate) + ',' + cm(plan.gate.w || 5) + ',' + (plan.gate.kind === 'barrier' ? 'b' : 'r') : '', pose(plan.drive), pose(plan.lift),
      KITS.map((k) => pose(plan.kit && plan.kit[k])).join(';'), each(plan.items, (i) => [i[0], cm(i[1]), cm(i[2]), cm(i[3] || 0), deg(i[4])].join(','))].join('|');
    return text + '|' + sum(text);
  }
  // { plan } or { why: 'unreadable' | 'version' | 'too_big' }.
  function read(text) {
    const no = (why) => ({ why });
    if (typeof text !== 'string') return no('unreadable');
    if (text.length > LIMITS.text) return no('too_big');
    if (/[^\x20-\x7e]/.test(text)) return no('unreadable');
    const version = /^VP(\d+)\|/.exec(text);
    if (!version) return no('unreadable');
    if (version[1] !== '1') return no('version');
    const cut = /^(.*)\|(\d+)$/.exec(text);
    if (!cut || sum(cut[1]) !== cut[2]) return no('unreadable');
    const f = cut[1].split('|');
    if (f.length !== 16) return no('unreadable');
    let bad = false, big = false;
    const row = (s, n) => { const out = s.split(','); if (out.length !== n) bad = true; return out; };
    const num = (s, by, limit) => { const v = typeof s === 'string' && /^-?\d+$/.test(s) && s.length <= 7 ? Number(s) : null; if (v === null || abs(v) > (limit || 10000)) { bad = true; return 0; } return v === 0 ? 0 : v / by; };
    const list = (s, limit, get) => { if (s === '') return []; const all = s.split(';'); if (all.length > limit) big = true; return all.slice(0, limit).map(get); };
    const spot = (s) => { if (s === '') return null; const r = row(s, 3); return { x: num(r[0], 100), y: num(r[1], 100), yaw: num(r[2], 10) }; };
    const point = (s) => { const r = row(s, 2); return { x: num(r[0], 100), y: num(r[1], 100) }; };
    const size = row(f[5], 3), numbers = new Set();
    const plan = { v: 1, id: f[1], name: f[2], kind: f[3], level: num(f[4], 1, 9), w: num(size[0], 100), d: num(size[1], 100), h: num(size[2], 100), look: f[6] };
    plan.bays = list(f[7], LIMITS.bays, (s) => {
      const r = row(s, 7), b = { n: num(r[0], 1, 999), x: num(r[1], 100), y: num(r[2], 100), yaw: num(r[3], 10), w: num(r[4], 100), l: num(r[5], 100), t: TYPE[r[6] || ''] };
      if (!b.t || b.n < 1 || numbers.has(b.n) || b.w < 2 || b.w > 6 || b.l < 3 || b.l > 12) bad = true;
      numbers.add(b.n);
      return b;
    });
    plan.walls = list(f[8], LIMITS.walls, (s) => { const r = row(s, 4); return [0, 1, 2, 3].map((i) => num(r[i], 100)); });
    plan.pillars = list(f[9], LIMITS.pillars, point);
    if (f[10] !== '-') plan.lamps = list(f[10], LIMITS.lamps, point);
    if (f[11] !== '') { const r = row(f[11], 5); plan.gate = { x: num(r[0], 100), y: num(r[1], 100), yaw: num(r[2], 10), w: num(r[3], 100), kind: r[4] === 'b' ? 'barrier' : 'roller' }; if (r[4] !== 'b' && r[4] !== 'r') bad = true; }
    const drive = spot(f[12]), up = spot(f[13]), kit = f[14].split(';');
    if (drive) plan.drive = drive;
    if (up) plan.lift = up;
    plan.kit = {};
    kit.forEach((s, i) => { const p = spot(s); if (i >= KITS.length) bad = true; else if (p) plan.kit[KITS[i]] = p; });
    if (kit.length !== KITS.length) bad = true;
    plan.items = list(f[15], LIMITS.items, (s) => { const r = row(s, 5); if (!own(M, r[0] || '')) bad = true; return [r[0], num(r[1], 100), num(r[2], 100), num(r[3], 100), num(r[4], 10)]; });
    if (big) return no('too_big');
    if (bad || !/^[A-Za-z0-9_\-.]*$/.test(plan.id) || plan.id.length > 40 || plan.name.length > 40 || !R.KINDS.includes(plan.kind) || !own(Data.LOOKS, plan.look)
      || plan.level < 1 || plan.w < 5 || plan.w > LIMITS.size || plan.d < 5 || plan.d > LIMITS.size || plan.h < 2 || plan.h > 6) return no('unreadable');
    return { plan };
  }
  const decode = (text) => read(text).plan || null;
  const presets = () => Data.PRESETS.map((p) => p.id), get = (id) => { const p = Data.PRESETS.find((q) => q.id === id); return p ? JSON.parse(JSON.stringify(p)) : null; };

  // The key of a model in the texts of the game, or null: a parking is made of the pieces of its list, and of no other.
  const keyOf = (model) => (own(Data.KEY, model) ? Data.KEY[model] : null), modelOf = (key) => (own(M, key) ? M[key].model : null);
  // How high the origin of a piece is above what a plan says of it: its foot, or the origin itself for what hangs.
  const rise = (key) => (own(M, key) && !M[key].hung ? -M[key].lo[2] : 0);
  return { HEIGHT, CLEAR, LIMITS, TEXTS, SIZES: R.SIZES, CHECK: C, CABIN, KITS, edgeOf, rows, lamps, dressing, pieces, most, check, encode, read, decode, presets, get, keyOf, modelOf, rise, MODELS: M, LOOKS: Data.LOOKS, KINDS: R.KINDS, GEAR: Data.GEAR };
});
