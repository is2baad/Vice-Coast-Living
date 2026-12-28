// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: which ceiling light hangs where in a home, line for line as core/vcl_room_lamps.luau and
// core/vcl_lighting.luau (tests/studio/shell_vectors.py compares them on random homes). Pure: no page, no data of its
// own; the rows of the lights and of the lamps come from js/finishes-data.js, written from the game's list.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.VCLLighting = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';
  const { floor, ceil, max, min, sqrt } = Math;

  // ---- the rooms of a home, cut in cells (vcl_room_lamps) ----------------------------------------------------------
  const CELLS = 900, CELL = 0.3, LEAST = 1.0;
  // walls: [{ x1, y1, x2, y2 }], x from the middle of the front wall, y into the room.
  function rooms(w, d, walls) {
    const cell = max(CELL, sqrt(w * d / CELLS)), nx = max(1, floor(w / cell)), ny = max(1, floor(d / cell)), cx = w / nx, cy = d / ny;
    const free = new Array(nx * ny).fill(-1), queue = [], edge = [];      // free: steps to the nearest wall, 0 = a wall
    let head = 0, e = 0;
    for (const p of walls || []) {
      const dx = p.x2 - p.x1, dy = p.y2 - p.y1, steps = max(1, ceil(sqrt(dx * dx + dy * dy) / (min(cx, cy) * 0.5)));
      for (let s = 0; s <= steps; s++) {
        const i = floor((p.x1 + dx * s / steps + w / 2) / cx), j = floor((p.y1 + dy * s / steps) / cy);
        if (i >= 0 && i < nx && j >= 0 && j < ny && free[j * nx + i] < 0) { free[j * nx + i] = 0; queue.push(j * nx + i); }
      }
    }
    for (let i = 0; i < nx; i++) edge.push(i, (ny - 1) * nx + i);
    for (let j = 0; j < ny; j++) edge.push(j * nx, j * nx + nx - 1);
    while (head < queue.length || e < edge.length) {
      if (e < edge.length && (head >= queue.length || free[queue[head]] >= 1)) {
        if (free[edge[e]] < 0) { free[edge[e]] = 1; queue.push(edge[e]); }
        e++;
      } else {
        const k = queue[head++], i = k % nx, f = free[k] + 1, go = (q) => { if (free[q] < 0) { free[q] = f; queue.push(q); } };
        if (i > 0) go(k - 1);
        if (i < nx - 1) go(k + 1);
        if (k >= nx) go(k - nx);
        if (k < nx * (ny - 1)) go(k + nx);
      }
    }
    const list = [], of = new Array(nx * ny).fill(0);                     // of: the number of the room of a cell, from 1
    for (let start = 0; start < nx * ny; start++) {
      if (free[start] === 0 || of[start]) continue;
      const n = list.length + 1, cells = [start], r = { id: start, cells, x0: nx, x1: 0, y0: ny, y1: 0 };
      of[start] = n;
      for (let at = 0; at < cells.length; at++) {
        const k = cells[at], i = k % nx, j = (k - i) / nx, go = (q) => { if (!of[q] && free[q] !== 0) { of[q] = n; cells.push(q); } };
        r.x0 = min(r.x0, i); r.x1 = max(r.x1, i); r.y0 = min(r.y0, j); r.y1 = max(r.y1, j);
        if (i > 0) go(k - 1);
        if (i < nx - 1) go(k + 1);
        if (k >= nx) go(k - nx);
        if (k < nx * (ny - 1)) go(k + nx);
      }
      r.area = cells.length * cx * cy;
      list.push(r);
    }
    return { rooms: list, grid: { nx, ny, cx, cy, w, d, free, of, step: min(cx, cy) } };
  }
  // The place of a room nearest to (px, py), both from the corner of the grid, with `space` around it if it can be:
  // [x, y, around] in the frame of the home.
  function near(room, g, px, py, space) {
    const { nx, ny, cx, cy, free, of, step } = g, n = of[room.id], need = space + step * 0.5;
    let best = 0, cost = null;
    const attempt = (i, j) => {
      if (i < 0 || i >= nx || j < 0 || j >= ny) return;
      const k = j * nx + i;
      if (of[k] !== n) return;
      const ex = (i + 0.5) * cx - px, ey = (j + 0.5) * cy - py, lack = need - free[k] * step, c = ex * ex + ey * ey + (lack > 0 ? lack * lack * 40 : 0);
      if (cost === null || c < cost - 1e-9 || (c <= cost + 1e-9 && k < best)) { best = k; cost = c; }
    };
    const i0 = max(0, min(nx - 1, floor(px / cx))), j0 = max(0, min(ny - 1, floor(py / cy)));
    attempt(i0, j0);
    for (let r = 1; r <= max(nx, ny); r++) {
      if (cost !== null && ((r - 1) * step) * ((r - 1) * step) > cost) break;
      for (let q = -r; q <= r; q++) {
        attempt(i0 + q, j0 - r); attempt(i0 + q, j0 + r);
        if (q > -r && q < r) { attempt(i0 - r, j0 + q); attempt(i0 + r, j0 + q); }
      }
    }
    const i = best % nx;
    return [(i + 0.5) * cx - g.w / 2, ((best - i) / nx + 0.5) * cy, (free[best] - 0.5) * step];
  }
  // An even grid of n points over the box of a room, from the corner of the grid.
  function even(room, g, n) {
    const bw = (room.x1 - room.x0 + 1) * g.cx, bh = (room.y1 - room.y0 + 1) * g.cy;
    const across = min(n, max(1, floor(sqrt(n * bw / bh) + 0.5))), deep = max(1, floor(n / across + 0.5)), out = [];
    for (let a = 1; a <= across; a++) for (let b = 1; b <= deep; b++) out.push([room.x0 * g.cx + (a - 0.5) * bw / across, room.y0 * g.cy + (b - 0.5) * bh / deep]);
    return out;
  }

  // ---- what hangs there (vcl_lighting) ---------------------------------------------------------------------------
  const MOST = 24, NARROW = 6, BEDROOM = 18, LARGE = 20, OPEN = 26, EACH = 24, SPOT = 8, APART = 1.7, BESIDE = 1.0, AHEAD = 0.4;
  // What a piece of furniture tells of the room it stands in; null: nothing. The first word found decides.
  const KINDS = [['toilet', 'bath'], ['bathtub', 'bath'], ['_shower', 'bath'], ['bath_', 'bath'], ['bedpillow', null], ['bedroom', null], ['dog_bed', null], ['_bed_', 'bed'],
    ['sofa', 'seats'], ['couch', 'seats'], ['table_dining', 'table'], ['dining_table', 'table'], ['kitchen', 'kitchen'], ['stove', 'kitchen'], ['fridge', 'kitchen'], ['refrigerator', 'kitchen']];
  function kind(model) { const k = typeof model === 'string' ? KINDS.find((q) => model.includes(q[0])) : null; return k ? k[1] : null; }
  const things = (items) => (items || []).map((it) => [it.x, it.y, kind(it.model), it.angle || 0]).filter((t) => t[2]);

  // light: a row of the lights ({ main, room, spot, small: [lamp, intensity], rgb }), lamps: { name: { model, drop, lift,
  // space } }, seen: things(items). -> [{ x, y, room, use, part, lamp, glow: [intensity, r, g, b] }]
  function place(w, d, walls, light, lamps, seen) {
    const { rooms: list, grid: g } = rooms(w, d, walls), has = {}, out = [];
    for (const [x, y, k, angle] of seen || []) {
      const a = angle === undefined ? null : angle * Math.PI / 180, ax = x + (a === null ? 0 : Math.sin(a) * AHEAD), ay = y - (a === null ? 0 : Math.cos(a) * AHEAD);
      const i = max(0, min(g.nx - 1, floor((ax + w / 2) / g.cx))), j = max(0, min(g.ny - 1, floor(ay / g.cy))), n = g.of[j * g.nx + i];
      if (!n) continue;
      const r = has[n] || (has[n] = {}), t = r[k] || (r[k] = [0, 0, 0]);
      t[0]++; t[1] += x; t[2] += y;
    }
    const put = (room, use, part, px, py, apart) => {
      const role = light[part] || light.room, row = role ? lamps[role[0]] : null;
      if (!row || out.length >= MOST) return false;
      const [x, y, around] = near(room, g, px, py, row.space);
      if (around < row.space * 0.8 && part !== 'small' && part !== 'spot') return put(room, use, 'small', px, py, apart);
      if (out.some((o) => o.room === room.id && (o.x - x) * (o.x - x) + (o.y - y) * (o.y - y) < apart * apart)) return false;
      out.push({ x, y, room: room.id, use, part, lamp: row, glow: [role[1], light.rgb[0], light.rgb[1], light.rgb[2]] });
      return true;
    };
    list.forEach((room, index) => {
      if (room.area < LEAST) return;
      const h = has[index + 1] || {};
      const open = room.area > OPEN && (h.seats || h.table || h.kitchen);
      const use = h.bath ? 'bath' : h.bed && !open ? 'bedroom' : open || h.seats || h.table ? 'living' : h.kitchen ? 'kitchen' : room.area < NARROW ? 'narrow' : room.area <= BEDROOM ? 'room' : 'living';
      if (use === 'bath' || use === 'narrow' || room.area < NARROW) {
        for (const p of even(room, g, max(1, floor(room.area / 9 + 0.5)))) put(room, use, 'small', p[0], p[1], APART);
      } else if (use === 'bedroom' || use === 'room' || (room.area <= BEDROOM && use !== 'kitchen')) {
        for (const p of even(room, g, room.area > OPEN ? 2 : 1)) put(room, use, 'room', p[0], p[1], APART);
        if (room.area > LARGE && light.spot) for (const p of even(room, g, 2)) put(room, use, 'spot', p[0], p[1], BESIDE);
      } else {
        // the lights to look at: over the seats, over the table, then evenly
        if (light.main && use !== 'kitchen') {
          const want = max(1, floor(room.area / EACH + 0.5));
          let got = 0;
          for (const k of ['seats', 'table']) { const t = h[k]; if (t && got < want && put(room, use, 'main', t[1] / t[0] + w / 2, t[2] / t[0], 3.2)) got++; }
          if (got === 0) for (const p of even(room, g, want)) if (got < want && put(room, use, 'main', p[0], p[1], 3.2)) got++;
        }
        if (light.spot) for (const p of even(room, g, max(2, floor(room.area / SPOT + 0.5)))) put(room, use, 'spot', p[0], p[1], APART);
      }
    });
    return out;
  }

  return { MOST, rooms, near, even, kind, things, place };
});
