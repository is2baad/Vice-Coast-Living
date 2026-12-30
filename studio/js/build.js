// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-FileCopyrightText: 2026 rage.tools contributors
// SPDX-License-Identifier: GPL-3.0-or-later AND MIT
// VCL Studio: the pieces the game puts together for the empty room of a home, line for line as core/vcl_shell.luau and
// core/vcl_windows.luau: walls, solid slabs, floor, ceiling, windows, lamps, front door. The technical weight counts
// them and the 3D view draws from them. tests/studio/shell_vectors.py compares both sides on random homes.
//
//   plan(w, d, { finish, walls, items })  -> { list, height, plain, windows }     or null for a size the game refuses
//     open: the windows it keeps, plain: the parts it leaves bare in a room too large.   a piece: { m: model, x, y, z, yaw, pitch, roll (degrees), kind, hidden, side ('f' 'r' 'b' 'l'), lamp }  in the frame
//     of the home: x from the middle of the front wall, y into the room, z up. z is where the origin of the model ends up.
//     run (a board of the trim): the stretch of its wall it shows on, in metres as the game walks round the room.
//   faces(finish, windows) -> what each outer wall shows: { f, r, b, l: { paint } or { slab } }, or null for bare panels
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(root, () => require('./vcl-project.js'), () => require('./lighting.js'));
  else root.VCLBuild = factory(root, () => root.VCLProject, () => root.VCLLighting);
})(typeof self !== 'undefined' ? self : globalThis, function (root, project, lighting) {
  'use strict';
  const { floor, ceil, max, min } = Math, INF = Infinity;

  // The lists of js/finishes-data.js. Under Node (the tests) the file is read when the page has not loaded it.
  let read;
  function data() {
    if (root.VCL_FINISHES) return root.VCL_FINISHES;
    if (read === undefined) {
      read = null;
      if (typeof module === 'object' && module.exports) { try { const t = require('fs').readFileSync(require('path').join(__dirname, 'finishes-data.js'), 'utf8'); read = JSON.parse(t.slice(t.indexOf('{'), t.lastIndexOf('}') + 1)); } catch (e) { read = null; } }
    }
    return read;
  }
  // What the ids stand for (core/vcl_finishes.luau). An id that is not here is one the game does not know either.
  const WALLS = { white: { paint: 'white' }, sage: { paint: 'sage' }, blue: { paint: 'blue' }, terracotta: { paint: 'terracotta' }, sand: { paint: 'sand' }, white_stone: { paint: 'white', back: 'travertine' }, white_oak: { paint: 'white', back: 'oak' },
    white_granite: { paint: 'white', back: 'granite' }, stone: { slab: 'travertine' } };
  const FLOORS = { oak: 'oak', travertine: 'travertine', marble: 'marble', granite: 'granite', concrete: null }, CEILINGS = { white: 'white', dark: null };
  const BOARD = { m: 'prop_am_tilable_wood_02a', size: 3, high: 0.119 }, TRIMS = { wood: { foot: BOARD }, wood_cornice: { foot: BOARD, top: BOARD } };
  const own = (o, k) => typeof k === 'string' && Object.prototype.hasOwnProperty.call(o, k);
  const lightOf = (id) => { const D = data(), l = D && D.lamps && (D.lights || []).find((r) => r.id === id); return l && l.rgb ? l : null; };
  // The parts of a finish this version knows. { walls, floor, ceiling, trim: ids; light: its row }
  function clean(f) {
    const o = f || {};
    return { walls: own(WALLS, o.walls) ? o.walls : null, floor: own(FLOORS, o.floor) ? o.floor : null, ceiling: own(CEILINGS, o.ceiling) ? o.ceiling : null, trim: own(TRIMS, o.trim) ? o.trim : null, light: typeof o.light === 'string' ? lightOf(o.light) : null };
  }

  // ---- the painted skin (vcl_windows) -----------------------------------------------------------------------------
  const K = { models: { white: 'mint_ky35_hse1b_new_wall_peach_02', sage: 'mint_ky35_hse1b_new_wall_green_02', blue: 'mint_ky35_hse1b_new_wall_green_02', terracotta: 'mint_ky35_hse1b_new_wall_peach_02', sand: 'mint_ky35_hse1b_new_wall_peach_02' }, half: 2.325, tall: 1.491, y0: -0.468, y1: 1.121, z0: -0.44, z1: 0.722 };
  const LAYER = 0.0015, WIDE = 2 * K.half, TALL = 2 * K.tall, TOUCH = 0.02, UP_U = 1.341, LOW_U = 2.32, HIGH_U = 0.47, PITCH = { up: null, low: 90, high: -90 }, H0 = -K.y1, H1 = -K.y0;
  const BLOCK = { model: 'prop_am_code_block_5x5', size: 5, up: 1.2 }, PANELS = [{ model: 'prefab_am_wall_partition_02a', w: 3 }, { model: 'prefab_am_wall_partition_01b', w: 1.5 }], STONE = { model: 'prop_am_bk04_marble_11a_1m3x3m00', w: 1.25, t: 0.02 };
  const skin = (out, m, turn, s, u, n) => out.push({ m, s, n, u, yaw: 90, pitch: PITCH[turn], kind: 'wall' });
  function spread(a, b, size) {
    const n = max(1, ceil((b - a) / size - 1e-4)), t = [];
    for (let k = 0; k < n; k++) t.push(n > 1 ? a + k * (b - a - size) / (n - 1) : a);
    return t;
  }
  // Covers [a, b] of a wall with skins that never go out of [lo, hi]; false when they cannot.
  function cover(out, m, a, b, lo, hi, depth) {
    if (b - a < 0.002) return true;
    if (b - a >= WIDE || (b - a > TALL && hi - lo >= WIDE && (lo > -INF || hi < INF))) {
      const starts = b - a >= WIDE ? spread(a, b, WIDE) : [max(lo, min(hi - WIDE, lo > -INF ? b - WIDE : a))];
      starts.forEach((t, i) => {
        const s = t + K.half;
        skin(out, m, 'up', s, UP_U, -depth - (i % 2) * LAYER);
        const h0 = max(s + H0, a), h1 = min(s + H1, b);
        const shut = h1 <= h0 || starts.some((q, j) => { const o = q + K.half; return j !== i && ((h0 >= o - K.half && h1 <= o + H0) || (h0 >= o + H1 && h1 <= o + K.half)); });
        if (!shut) skin(out, m, 'high', max(max(lo, a - 1) + K.tall, min(min(hi, b + 1) - K.tall, (h0 + h1) / 2)), HIGH_U - 0.06, -depth - (2 + (i % 2)) * LAYER);
      });
      return true;
    }
    if (hi - lo < TALL) return false;
    const starts = b - a >= TALL ? spread(a, b, TALL) : [lo > -INF ? max(lo, min(a, hi - TALL)) : b - TALL];
    starts.forEach((t, i) => { skin(out, m, 'high', t + K.tall, HIGH_U, -depth - (i % 2) * LAYER); skin(out, m, 'low', t + K.tall, LOW_U, -depth - (2 + (i % 2)) * LAYER); });
    return true;
  }
  // Slabs that nobody walks through, over [a, b]. hidden: not drawn, still solid.
  function slabs(out, a, b, n, hidden) {
    (b - a > BLOCK.size ? spread(a, b, BLOCK.size) : [(a + b - BLOCK.size) / 2]).forEach((t, i) => out.push({ m: BLOCK.model, s: t + BLOCK.size / 2, n: n - (i % 2) * 0.004, u: BLOCK.up, yaw: 0, pitch: 90, kind: 'solid', hidden: !!hidden }));
  }
  // One wall, `len` long, with its openings [{ s, a, b, kind, dress }] in order. near0, near1: how far the opening nearest to
  // each corner is, on the walls beside (null: none).
  function wall(len, opens, model, near0, near1) {
    const out = [];
    if (!opens.length) {
      if (len >= TALL) cover(out, model, 0, len, 0, len, 0); else cover(out, model, 0, len, -INF, INF, 0);
      slabs(out, 0, len, -0.012);
      return out;
    }
    const seen0 = near0 !== null && near0 < 3, seen1 = near1 !== null && near1 < 3;
    const list = opens.map((o, i) => {
      if (o.kind !== 'w') return Object.assign({ left: o.a, right: o.b }, o);
      const s = o.s + 0.3265;
      skin(out, model, 'up', s, UP_U, -((i + 1) % 2) * LAYER);
      return Object.assign({ left: s - K.half, right: s + K.half }, o);
    });
    for (let i = 0; i <= list.length; i++) {
      const p = list[i - 1] || null, q = list[i] || null, lo = p ? p.b : -INF, hi = q ? q.a : INF, a = p ? p.right : 0, b = q ? q.left : len;
      const w0 = max(lo, 0), w1 = min(hi, len), wide = w1 - w0;
      if (!(wide > TOUCH)) continue;
      let l = lo, h = hi;
      if (!p && (seen0 || wide >= TALL)) l = wide >= TALL ? 0 : -0.95;
      if (!q && (seen1 || wide >= TALL)) h = wide >= TALL ? len : len + 0.95;
      if (!cover(out, model, max(a, w0), min(b, w1), l, h, 3 * LAYER)) {
        // a pier too narrow for the painted pieces: a stone one, on purpose
        (wide >= STONE.w ? spread(w0, w1, STONE.w) : [p ? w0 : w1 - STONE.w]).forEach((t, k) => out.push({ m: STONE.model, s: t + STONE.w, n: 0.004 - STONE.t + (k % 2) * 0.003, u: 0, yaw: 90, kind: 'cladding', from: w0, to: w1 }));
      }
      const g = PANELS.find((r) => wide >= r.w || (r.w === 1.5 && ((!p && !seen0) || (!q && !seen1))));
      if (g) (wide >= g.w ? spread(w0, w1, g.w) : [p ? w0 : w1 - g.w]).forEach((t, k) => out.push({ m: g.model, s: t + g.w / 2, n: -0.126 - (k % 2) * 0.03, u: 0, yaw: 180, kind: 'wall' }));
    }
    list.forEach((o, index) => {
      const put = (m, s, n, u, yaw, kind) => out.push({ m, s, n, u, yaw, kind, index });
      if (o.kind === 'w') {
        put('prop_am_window_tw2_01a', o.s - 0.8525, 0, 0.88, 0, 'window');
        put(PANELS[0].model, o.s, -0.19, 0.875 - 3.594, 180, 'wall'); put(PANELS[0].model, o.s, -0.19, 2.09, 180, 'wall');
      } else if (o.kind === 'b') {
        put('prop_am_door_res_sliding_03a_frame', o.s - 2.013, -0.06, 0, 0, 'window'); put('prop_am_door_res_sliding_03a_l', o.s - 1.06, -0.06, 0.03, 0, 'window'); put('prop_am_door_res_sliding_03a_r', o.s + 1.06, -0.06, 0.03, 0, 'window');
      } else for (let i = 1; i <= +o.kind[1]; i++) put('glass_frag_bk04_apt_3m_2m95', o.a + 3 * i - 1.5, -0.05, 0, 0, 'window');
      if (o.dress === 'c') put('mint_dd_curtain_01b', o.hang === undefined ? o.s : o.hang, 0.06, 0.02, 180, 'curtain');
      else if (o.dress === 'v') put('mint_blind_vertical_1m9_1m2_01a', o.s, 0.13, 2.16, 180, 'curtain');
      else if (o.dress === 'r') put('mint_ky35_hse1b_rollerblind_down_01a', o.s, 0.05, 1.7, 180, 'curtain');
    });
    slabs(out, 0, len, -0.29, true);
    return out;
  }
  // The openings of each wall as the game walks round the room: { f: [{ s, a, b, kind, dress }], r, b, l }, in order.
  function byEdge(list, w, d) {
    const W = project().Windows, out = { f: [], r: [], b: [], l: [] };
    for (const o of list) {
      const s = o.wall === 'f' ? o.at + w / 2 : o.wall === 'b' ? w / 2 - o.at : o.wall === 'l' ? d - o.at : o.at, half = W.KINDS[o.kind].width / 2;
      out[o.wall].push({ s, a: s - half, b: s + half, kind: o.kind, dress: o.dress, entry: o });
    }
    for (const k of Object.keys(out)) out[k].sort((p, q) => p.s - q.s);
    return out;
  }
  // The open curtains are wider than their window: beside a partition they move aside a little, or stay away (Windows.curtains).
  const CURTAIN = { half: 1.645, gap: 0.08, most: 0.35, near: 0.2 };
  function curtains(edges, w, d, walls) {
    const C = CURTAIN, need = C.half + C.gap;
    for (const p of walls || []) for (const [x, y, x2, y2] of [[p.x1, p.y1, p.x2, p.y2], [p.x2, p.y2, p.x1, p.y1]]) {
      const along = Math.abs(x2 - x) > Math.abs(y2 - y);
      const on = { f: !along && y < C.near ? x + w / 2 : null, b: !along && y > d - C.near ? w / 2 - x : null, l: along && x < C.near - w / 2 ? d - y : null, r: along && x > w / 2 - C.near ? y : null };
      for (const side of ORDER) if (on[side] !== null) for (const o of edges[side]) if (o.dress === 'c') {
        if (on[side] < o.s) o.from = max(o.from === undefined ? -INF : o.from, on[side] + need); else o.to = min(o.to === undefined ? INF : o.to, on[side] - need);
      }
    }
    for (const side of ORDER) for (const o of edges[side]) if (o.from !== undefined || o.to !== undefined) {
      const from = o.from === undefined ? -INF : o.from, to = o.to === undefined ? INF : o.to, s = max(from, min(to, o.s));
      if (from > to || Math.abs(s - o.s) > C.most) o.dress = 'n'; else o.hang = s;
    }
    return edges;
  }
  // A place in [from, to] for the middle of a thing `half` to each side, as far inside [lo, hi] as it can be, and how much
  // of it stays outside.
  function middle(from, to, lo, hi, half) {
    const c = max(from, min(to, lo + half <= hi - half ? max(lo + half, min(hi - half, (from + to) / 2)) : (lo + hi) / 2));
    return [c, max(0, lo - c + half) + max(0, c + half - hi)];
  }
  // A plain painted face laid flat over [lo, hi] x [0, d]: whole tiles, and one more skin over each hole that shows.
  function tiles(lo, hi, d, turned) {
    const [x0, x1, y0, y1] = turned ? [0, d, lo, hi] : [lo, hi, 0, d], starts = (a, b, size) => (b - a >= size ? spread(a, b, size) : [(a + b - size) / 2]), out = [], holes = [];
    starts(x0, x1, TALL).forEach((x, i) => starts(y0, y1, WIDE).forEach((y, j) => { const c = [x + K.tall, y + K.half]; out.push([c[0], c[1], ((i % 2) + 2 * (j % 2)) * LAYER]); holes.push(c); }));
    holes.forEach((h, index) => {
      const a0 = max(h[0] + K.z0, x0), a1 = min(h[0] + K.z1, x1), b0 = max(h[1] + K.y0, y0), b1 = min(h[1] + K.y1, y1);
      const shut = a1 <= a0 || b1 <= b0 || holes.some((q) => q !== h && a0 >= q[0] - K.tall && a1 <= q[0] + K.tall && b0 >= q[1] - K.half && b1 <= q[1] + K.half
        && (b1 <= q[1] + K.y0 || b0 >= q[1] + K.y1 || a1 <= q[0] + K.z0 || a0 >= q[0] + K.z1));
      if (shut) return;
      // a skin whose plain stretch lies over the hole, along the tile or across it, whichever hangs least outside the room
      let best = null, least = 0;
      for (const way of [[b0, b1, y0, y1, a0, a1, x0, x1], [a0, a1, x0, x1, b0, b1, y0, y1]]) {
        const [c, side] = middle(way[5] - K.tall, way[4] + K.tall, way[6], way[7], K.tall);
        for (const flip of [false, true]) {
          const [far, over] = flip ? middle(way[1] - K.half, way[0] + K.y0, way[2], way[3], K.half) : middle(way[1] - K.y0, way[0] + K.half, way[2], way[3], K.half);
          if (best && !(over + side < least - 1e-6)) continue;
          least = over + side; best = way[0] === b0 && way[2] === y0 ? [c, far, 0, flip, false] : [far, c, 0, flip, true];
        }
      }
      best[2] = (4 + (index + 1) % 4) * LAYER; out.push(best);
    });
    return out;
  }
  function ceiling(lo, hi, d) {
    const a = tiles(lo, hi, d, false), b = tiles(lo, hi, d, true);
    const yaw = (p) => (p[4] ? -90 : 0) + (p[3] ? 180 : 0);
    return b.length < a.length ? b.map((p) => ({ a: p[1], t: d - p[0], up: p[2], yaw: yaw(p) - 90 })) : a.map((p) => ({ a: p[0], t: p[1], up: p[2], yaw: yaw(p) }));
  }

  // ---- the room (vcl_shell) ------------------------------------------------------------------------------------------
  const PANEL = { name: 'prefab_am_wall_partition_02a', w: 3 }, SLAB = 5, SKIN = 0.106, DROP = 0.12, LAMP = { model: 'prop_am_light_panel_led_01a', drop: 0.07, across: 4, deep: 3.5, most: 24, lift: 0, space: 0.6 }, MIN = 3, MAX = 25, MOST = 200, BARE = 3.15, HEIGHT = 2.78;
  const ORDER = ['f', 'r', 'b', 'l'];
  function centres(lo, hi) {
    if (hi - lo <= SLAB) return [(lo + hi) / 2];
    const out = [];
    for (let c = lo + SLAB / 2; ; c += SLAB) { out.push(min(c, hi - SLAB / 2)); if (c >= hi - SLAB / 2) return out; }
  }
  const edges = (lo, hi, d) => ({ f: { x: lo, y: 0, dx: 1, dy: 0, yaw: 0, len: hi - lo }, r: { x: hi, y: 0, dx: 0, dy: 1, yaw: 90, len: d }, b: { x: hi, y: d, dx: -1, dy: 0, yaw: 180, len: hi - lo }, l: { x: lo, y: d, dx: 0, dy: -1, yaw: 270, len: d } });
  const on = (e, s, n) => [e.x + e.dx * s - e.dy * n, e.y + e.dy * s + e.dx * n];
  // The boards of the trim along one wall, as Windows pieces: { m, s, n, u, yaw, kind, run }. opens, near0, near1: as for
  // wall(); front: the wall of the door; side: 0 or 1, so that boards that meet in a corner share no face.
  const TRIM = { proud: 0.028, step: 0.0015, foot: -0.006, top: 0.012, door: 0.6, least: 0.05 };
  function trim(len, opens, style, near0, near1, front, height, side) {
    const out = [], K2 = project().Windows.KINDS;
    const stretch = (g, a, b, in0, in1, up) => {
      if (b - a < TRIM.least || (b - a < g.size - 1e-4 && in0 && in1)) return;
      const n = max(1, ceil((b - a) / g.size - 1e-4)), from = b - a < g.size - 1e-4 && in1 ? b - g.size : a;
      for (let k = 0; k < n; k++) {
        const s = from + (n > 1 ? k * (b - a - g.size) / (n - 1) : 0), off = (k % 2) * TRIM.step;
        out.push({ m: g.m, s: s + g.size / 2, n: TRIM.proud + off, u: up + off + side * 2 * TRIM.step, yaw: 90, kind: 'trim', run: [max(a, s), min(b, s + g.size)] });
      }
    };
    for (const at of ['foot', 'top']) {
      const g = style[at]; if (!g) continue;
      // a window has wall under it and over it; the others go from the floor to the ceiling
      const holes = opens.filter((o) => K2[o.kind].sill <= 0 || !K2[o.kind].head).map((o) => [o.a, o.b]);
      if (front && at === 'foot') holes.push([len / 2 - TRIM.door, len / 2 + TRIM.door]);
      holes.sort((p, q) => p[0] - q[0]);
      const up = at === 'foot' ? TRIM.foot : height + TRIM.top - g.high;
      let from = 0, shut = near0 !== null && near0 < 3;
      for (const h of holes) { stretch(g, from, h[0], shut, true, up); from = h[1]; shut = true; }
      stretch(g, from, len, shut, near1 !== null && near1 < 3, up);
    }
    return out;
  }
  // The even grid of cold panels of a room whose light was never chosen.
  function plainLamps(w, d) {
    let nx = max(1, floor(w / LAMP.across + 0.5)), ny = max(1, floor(d / LAMP.deep + 0.5));
    while (nx * ny > LAMP.most) { if (w / nx <= d / ny) ny--; else nx--; }
    const out = [];
    for (let i = 1; i <= nx; i++) for (let j = 1; j <= ny; j++) out.push([-w / 2 + (i - 0.5) * w / nx, (j - 0.5) * d / ny]);
    return out;
  }
  const slabOf = (id) => project().FINISHED.SLABS[id];
  const heightOf = (f, windows) => (f.walls || f.ceiling || windows ? HEIGHT : BARE);
  // The ceiling lights of a room: [{ x, y, z, part, use, lamp, glow }]. z: where the origin of the lamp is.
  function lamps(w, d, o) {
    const f = clean(o.finish), h = o.height || heightOf(f, project().Windows.parse((o.finish || {}).windows).list.length), L = lighting();
    if (f.light && L) return L.place(w, d, o.walls, f.light, data().lamps, L.things(o.items)).map((s) => Object.assign(s, { z: h - s.lamp.drop }));
    return plainLamps(w, d).map(([x, y]) => ({ x, y, z: h - LAMP.drop, part: 'plain', use: '', room: 0, lamp: LAMP, glow: null }));
  }
  function whole(w, d, f, o, fixed) {
    const list = [], lo = -w / 2, hi = w / 2, W = project().Windows, written = W.parse((o.finish || {}).windows).list, open = W.audit(written, { w, d }).good;
    // (as the game: a home whose windows are all refused is still a finished one, without the paint they bring)
    const h = fixed || heightOf(f, written.length), top = f.ceiling ? CEILINGS[f.ceiling] : null;
    const put = (m, x, y, z, yaw, kind, more) => { const p = Object.assign({ m, x, y, z, yaw, kind }, more); list.push(p); return p; };
    let n = 0;
    for (const c of centres(lo, hi)) for (const t of centres(0, d)) {
      n++;
      put(BLOCK.model, c, t, -DROP - (n % 2) * 0.005, 0, 'floor');
      if (!top) put(BLOCK.model, c, t, h + (n % 2) * 0.005, 0, 'ceiling'); else if (open.length) put(BLOCK.model, c, t, h + 0.03 + (n % 2) * 0.005, 0, 'ceiling');
    }
    if (f.floor && FLOORS[f.floor]) {
      const m = slabOf(FLOORS[f.floor]), y = m.along === 'y', long = m.hi[2] - m.lo[2], wide = y ? m.hi[1] - m.lo[1] : m.hi[0] - m.lo[0], pa = y ? long : wide, pt = y ? wide : long;
      const na = ceil((hi - lo) / pa - 1e-6), nt = ceil(d / pt - 1e-6), a0 = (lo + hi - na * pa) / 2, t0 = (d - nt * pt) / 2;
      for (let i = 0; i < na; i++) for (let j = 0; j < nt; j++) {
        if (y) put(m.model, a0 + i * pa + m.hi[2], t0 + j * pt - m.lo[1], 0.012 - m.hi[0], 0, 'tile', { roll: -90 }); else put(m.model, a0 + i * pa - m.lo[0], t0 + j * pt + m.hi[2], 0.012 - m.hi[1], 0, 'tile', { pitch: 90 });
      }
    }
    const walls = f.walls ? WALLS[f.walls] : open.length ? WALLS.white : null, E = edges(lo, hi, d);
    if (walls) {
      const holes = curtains(byEdge(open, w, d), w, d, o.walls);
      ORDER.forEach((side, i) => {
        const e = E[side], slab = !holes[side].length ? walls.slab || (side === 'b' ? walls.back : null) : null;
        const before = ORDER[(i + 3) % 4], after = ORDER[(i + 1) % 4], last = holes[before][holes[before].length - 1], first = holes[after][0], near0 = last ? E[before].len - last.b : null, near1 = first ? first.a : null;
        const face = (pieces) => { for (const p of pieces) { const [x, y] = on(e, p.s, p.n); put(p.m, x, y, p.u, e.yaw + p.yaw, p.kind, { pitch: p.pitch, hidden: p.hidden, side, from: p.from, to: p.to, run: p.run, at: p.run ? p.s : undefined, entry: p.index === undefined ? null : holes[side][p.index].entry }); } };
        if (slab) {
          const m = slabOf(slab), y = m.along === 'y', a0 = m.lo[y ? 1 : 0], a1 = m.hi[y ? 1 : 0], wide = a1 - a0, count = e.len > wide ? ceil(e.len / wide - 1e-6) : 1, from = (e.len - count * wide) / 2, solid = [];
          for (let k = 0; k < count; k++) { const s = from + k * wide, [px, py] = y ? on(e, s + wide + a0, -m.hi[0]) : on(e, s - a0, -m.hi[1]); put(m.model, px, py, -m.lo[2], e.yaw + (y ? 90 : 0), 'cladding', { side }); }
          slabs(solid, 0, e.len, -0.035); face(solid);
        } else {
          face(wall(e.len, holes[side], K.models[walls.paint || 'white'], near0, near1));
        }
        if (f.trim) face(trim(e.len, holes[side], TRIMS[f.trim], near0, near1, side === 'f', h, i % 2));
      });
      put('mint_door_26b_1m1_xx_b', -0.55, 0.03, 0.012, 0, 'door'); put('mint_doorframe_1m1_01a', 0, 0.035, 0.012, 0, 'door');
    } else {
      const run = (a, b, fixedAt, across, good, side) => {
        const dir = b > a ? 1 : -1, len = Math.abs(b - a), count = len <= PANEL.w + 1e-6 ? 1 : ceil((len + 0.05) / PANEL.w - 1e-6), yaw = (across ? 0 : 90) + ((across ? -1 : 1) !== good ? 180 : 0);
        for (let k = 0; k < count; k++) { const c = a + dir * (PANEL.w / 2 + (count > 1 ? k * (len - PANEL.w) / (count - 1) : 0)), back = fixedAt + (k % 2) * 0.04 * (fixedAt > 0 ? 1 : -1); put(PANEL.name, across ? c : back, across ? back : c, 0, yaw, 'wall', { side }); }
      };
      run(lo, hi, 0, true, 1, 'f'); run(0, d, lo - SKIN, false, 1, 'l'); run(0, d, hi + SKIN, false, -1, 'r'); run(hi + 0.2, lo - 0.2, d + SKIN, true, -1, 'b');
    }
    if (top) for (const p of ceiling(lo, hi, d)) put(K.models[top], p.a, p.t, h + p.up, p.yaw, 'ceiling', { roll: 90 });
    for (const s of lamps(w, d, Object.assign({}, o, { height: h }))) put(s.lamp.model, s.x, s.y, s.z, 0, 'lamp', { lamp: s });
    return { list, height: h, windows: open.length, open };
  }
  const cm = (v) => floor(v / 0.01 + 0.5) * 0.01;
  function plan(width, depth, options) {
    const o = options || {}, w = cm(width), d = cm(depth);
    if (!(w >= MIN && d >= MIN && w <= MAX && d <= MAX)) return null;
    const f = clean(o.finish);
    let r = whole(w, d, f, o), plain = [];
    const any = f.walls || f.floor || f.ceiling || f.light || r.windows || project().Windows.parse((o.finish || {}).windows).list.length, height = r.height;
    // over what a room may hold, the trim is left out, then the ceiling is kept plain, then the floor
    if (any) for (const part of ['trim', 'ceiling', 'floor']) if (r.list.length > MOST && f[part]) { const n = r.list.length; f[part] = null; r = whole(w, d, f, o, height); if (r.list.length < n) plain.push(part); }
    return { list: r.list, height: r.height, windows: r.windows, open: r.open, plain };
  }
  function faces(finish, windows) {
    const f = clean(finish), list = windows || [], walls = f.walls ? WALLS[f.walls] : list.length ? WALLS.white : null, out = {};
    if (!walls) return null;
    for (const side of ORDER) { const slab = !list.some((o) => o.wall === side) ? walls.slab || (side === 'b' ? walls.back : null) : null; out[side] = slab ? { slab } : { paint: walls.paint || 'white' }; }
    return out;
  }

  // The colour of a face, from the list of the finishes; null when it is not known.
  function tone(face) {
    const D = data() || {}, row = !face ? null : face.slab ? (D.floors || []).find((r) => r.id === face.slab) : (D.walls || []).find((r) => r.id === face.paint);
    return row ? row.color : null;
  }

  return { plan, lamps, cover, faces, tone, wall, byEdge, ceiling, WALLS, FLOORS, CEILINGS, TRIMS, LAMP, KINDS: ['floor', 'tile', 'wall', 'solid', 'cladding', 'trim', 'ceiling', 'window', 'curtain', 'lamp', 'door'], data };
});
