// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-FileCopyrightText: 2026 rage.tools contributors
// SPDX-License-Identifier: GPL-3.0-or-later AND MIT
// VCL Studio core: the shared project format, geometry, catalogue and history.
// No DOM here: the same file runs in the browser (window.VCLProject) and under Node for the tests.
// The format and its rounding mirror core/vcl_project.luau exactly; tests/studio_roundtrip.py checks both ways.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(null);
  else root.VCLProject = factory(root);
})(typeof self !== 'undefined' ? self : this, function (root) {
  'use strict';

  const FORMAT = 'vcl-project';
  const VERSION = 2;          // 2 = 1 plus the player's partitions (walls); a project without walls is still written as 1
  const WITH_VILLA = 4;       // a project that holds a villa of several storeys (js/villa-doc.js): never sent to the game as a home
  const WITH_PARKING = 3;     // a project that holds a garage or a parking level (js/garage-doc.js): never sent to the game as a home
  const MAX_ITEMS = 400, MAX_FLOORS = 16, MAX_TEXT = 200, MAX_HALF = 500;      // the last: metres, half a side of a zone
  const MAX_MODELS = 400;
  const MAX_ZONES = 16;
  // flags, as in the game: bit 0 no collision, bit 1 light on, bits 2-4 light colour, bit 5 strong light
  const FLAG = { GHOST: 1, LIGHT: 2, COLOUR_SHIFT: 2, COLOUR_MASK: 28, STRONG: 32 };
  const LIGHT_COLOURS = [
    { name: 'Warm', rgb: [255, 190, 120] }, { name: 'Neutral', rgb: [255, 240, 220] },
    { name: 'Cool', rgb: [190, 220, 255] }, { name: 'Turquoise', rgb: [0, 220, 200] },
    { name: 'Pink', rgb: [255, 60, 160] }, { name: 'Violet', rgb: [150, 80, 255] },
    { name: 'Amber', rgb: [255, 150, 40] }, { name: 'Green', rgb: [90, 255, 140] },
  ];

  const r2 = (v) => Math.floor(v * 100 + 0.5) / 100;
  const r1 = (v) => Math.floor(v * 10 + 0.5) / 10;
  const num = (v) => typeof v === 'number' && Number.isFinite(v) && v > -1e7 && v < 1e7;
  const rad = (d) => d * Math.PI / 180;
  const mod = (a, n) => ((a % n) + n) % n;
  const luaMod = (a, n) => { const m = a % n; return m < 0 ? m + n : m; };      // the game's %, to the last digit
  const angle360 = (d) => { const a = r1(mod(d, 360)); return a >= 360 ? 0 : a; };

  // ---- partitions: constants (rules further down) -------------------------------------------------------
  const WALL = { FAMILIES: [{ length: 3.0, model: 'prefab_am_wall_partition_02', letters: 'abcdefg', seen: true },
    { length: 1.5, model: 'prefab_am_wall_partition_01', letters: 'bcdefg', seen: false }],
    BARE: 'abcdefg', STYLES: 'abcdefghijklm', HEIGHT: 3.6, THICK: 0.22, MIN_LENGTH: 1.5, MAX_LENGTH: 40, MIN_OPENING: 0.6, MAX_OPENINGS: 4, MAX_WALLS: 60, STAGGER: 0.02, TOUCH: 0.3 };
  // The finished partitions "h" to "m" and the height of a finished room: the measures of core/vcl_finishes.luau. The
  // tests compare this table with the one the game's code gives (tests/studio/layout-vectors.json).
  const FINISHED = {
    HEIGHT: 2.78,
    PAINT: { from: -1.778, plain: -0.18, open: 1.157, to: 1.617, over: 1.778, half: 0.081, low: -1.949, top: 0.877, head: 0.281,
      models: { white: 'mint_ky35_hse1b_new_wall_peach', sage: 'mint_ky35_hse1b_new_wall_green', blue: 'mint_ky35_hse1b_new_wall_blue' } },
    SLABS: {
      travertine: { model: 'prop_am_bk04_marble_11a_1m3x3m00', along: 'y', lo: [0, 0, 0], hi: [0.02, 1.25, 2.95] },
      marble: { model: 'prop_am_bk04_marble_05a_1m517x3', along: 'y', lo: [0, 0, 0], hi: [0.021, 1.517, 2.95] },
      granite: { model: 'prop_am_bk04_stonepanel_02a_1_3x3_2m', along: 'x', lo: [-0.625, -0.02, -1.575], hi: [0.625, 0.002, 1.575] },
      oak: { model: 'prop_am_bk04_wood_01a', along: 'x', lo: [-1.25, -0.006, 0], hi: [0, 0.02, 2.95] },
    },
    PARTITIONS: [
      { letter: 'h', paint: 'white' },
      { letter: 'i', leaves: [{ w: 1.25, slab: 'travertine' }] },
      { letter: 'j', leaves: [{ w: 1.25, slab: 'oak' }] },
      { letter: 'k', leaves: [{ w: 2.6, slab: { model: 'mint_wall_slats_01l', along: 'x', lo: [-1.3, -0.023, -1.5], hi: [1.3, 0.004, 1.5] } },
        { w: 2.002, slab: { model: 'mint_wall_slats_01b', along: 'x', lo: [-1.001, -0.028, -1.436], hi: [1.001, 0.004, 1.436] } }] },
      { letter: 'l', both: true, leaves: [{ w: 3, slab: { model: 'glass_frag_bk04_apt_3m_2m95', along: 'x', lo: [-1.5, -0.05, 0], hi: [1.5, 0.05, 2.95] } },
        { w: 1.55, slab: { model: 'glass_frag_bk04_apt_1m55_2m95', along: 'x', lo: [-0.775, -0.05, 0], hi: [0.775, 0.05, 2.95] } },
        { w: 1, slab: { model: 'glass_frag_bk04_apt_1m_2m95', along: 'x', lo: [-0.5, -0.05, 0], hi: [0.5, 0.05, 2.95] } }] },
      { letter: 'm', leaves: [{ w: 1.25, slab: 'granite' }] },
    ],
    FRAMES: [{ from: 1.05, to: 1.35, model: 'mint_bk04_penthouse_doorframe_01a', y: 0.083 }, { from: 1.55, to: 1.9, model: 'mint_bk04_penthouse_doorframe_03a', y: 0 }],
  };
  Object.assign(FINISHED.PAINT, { span: FINISHED.PAINT.over - FINISHED.PAINT.from, solid: FINISHED.PAINT.plain - FINISHED.PAINT.from,
    doorway: FINISHED.PAINT.open - FINISHED.PAINT.plain, height: FINISHED.PAINT.top - FINISHED.PAINT.low });
  // What closes the wall round an inner door (core/vcl_finishes.luau: FRAMES wide, LINTELS, TRANSOMS, SHEET, JAMB ;
  // core/vcl_architect.luau: LEAVES, EDGE, FRAMED ; core/vcl_inner_doors.luau: OUTER, HEAD, LIFT, SLIDE).
  const CLOSING = {
    WIDE: [1.234, 1.742], EDGE: 0.004, FRAMED: 1.21, FRAME: 1.22, OUTER: 0.38, HEAD: 0.003, LIFT: 0.012, TALL: 2.9,
    LINTELS: {
      i: { laid: true, n: -0.009, ups: [0, 0.2], slab: { model: 'prop_am_bk04_marble_09a_0m53x3m', along: 'y', lo: [0, 0, 0], hi: [0.02, 0.53, 2.95] } },
      j: { laid: true, n: -0.003, ups: [0], slab: { model: 'prop_am_bk04_wood_02a', along: 'x', lo: [-0.728, -0.006, 0], hi: [0, 0.02, 2.95] } },
      k: { n: 0.012, ups: [0, 0.125], slab: { model: 'mint_wall_slats_01f', along: 'x', lo: [-1.001, -0.028, -0.25], hi: [1.001, 0.004, 0.25] } },
      m: { laid: true, n: 0.0115, ups: [0], slab: { model: 'prop_am_bk04_stonepanel_07a_0699x3m', along: 'x', lo: [-0.35, -0.02, -1.475], hi: [0.35, 0.005, 1.475] } },
    },
    TRANSOMS: [{ w: 1.1, h: 0.6, model: 'glass_frag_bk04_apt_1m1_m6' }, { w: 1.25, h: 0.65, model: 'glass_frag_bk04_apt_1m25_m65' }, { w: 1.45, h: 0.65, model: 'glass_frag_bk04_apt_1m45_m65' }, { w: 1.55, h: 0.65, model: 'glass_frag_bk04_apt_1m55_m65' }],
    SHEET: { model: 'prop_am_drywall_sheet_01a', lo: [-0.611, -1.22, 0], hi: [0.611, 1.22, 0.018] },
    SLIDE: { over: 0.03, off: 0.006, least: 0.7, time: 0.75, step: 0.025 },
  };
  CLOSING.JAMB = CLOSING.LINTELS.i.slab;
  const WALL_MESSAGES = {
    too_short: 'A partition is at least 1.5 m long (the shortest panel of the game).',
    too_long: 'A partition is at most 40 m long.',
    bad_style: 'Unknown finish.',
    bad_opening: 'This opening does not fit in the partition (at least 0.6 m wide, inside the wall, no overlap).',
    short_run: 'At least 1.5 m of wall is needed on each side of an opening.',
    damaged: 'This partition is damaged.',
    limit: 'A home holds at most 60 partitions.',
  };
  const wallLength = (w) => { const dx = w.x2 - w.x1, dy = w.y2 - w.y1; return Math.sqrt(dx * dx + dy * dy); };      // as the game: not hypot, whose last digit differs

  // ---- optional fields of the Studio: a project that uses none of them is written exactly as before ----------
  //   finish: { walls, floor, ceiling, light, trim }   ids of js/finishes-data.js; a missing key is the default look
  //   entry:  [x, y]                             where one comes in; missing: the origin of the home
  //   lift:   "b-2.00"                           where a private lift opens; missing: the home is reached by the lobby
  //   rooms:  [[x, y, z, name], ...]             the name of the room around a point, on the level at height z
  const FINISH_KEYS = ['walls', 'floor', 'ceiling', 'light', 'trim'], FINISH_ID = /^[a-z0-9_]{1,24}$/;
  const ROOM_NAME = 40, MAX_ROOMS = 60;
  const isMap = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
  const isEmptyMap = (v) => isMap(v) && Object.keys(v).length === 0;        // how the game's Lua writes an empty table
  // ---- the private lift of a home (the same rules as core/vcl_private_lift.luau) ----------------------------
  // "<wall><middle of its doorway along it>", as a window is written. room: { w, d }; walls and boxes in the frame of the room.
  const Lift = (() => {
    const PRICE = 1500000;             // paid in the game, and only shown here: a test compares it with the game file
    const HALF = 1.15, CLEAR = 1.2, END = 0.1, BESIDE = 0.3, LOW = 0.1, HIGH = 2.35, ROW = /^([frbl])(-?\d{1,2}\.\d{2})$/;
    const MESSAGES = { unreadable: 'its place cannot be read', end: 'it is too close to a corner', door: 'it is too close to the entrance door', window: 'a window is in the way',
      partition: 'a partition is in the way (1.2 m stay free in front of it)', furniture: 'furniture is in the way (1.2 m stay free in front of it)' };
    const parse = (t) => { const m = typeof t === 'string' ? ROW.exec(t) : null; return m ? { wall: m[1], at: Number(m[2]) || 0 } : null; };
    const format = (p) => p.wall + (r2(p.at) || 0).toFixed(2);
    const clean = (t) => { const p = parse(t); return p ? format(p) : null; };
    const seen = (p, room, [x, y]) => (p.wall === 'f' ? [x, y] : p.wall === 'b' ? [x, room.d - y] : p.wall === 'l' ? [y, x + room.w / 2] : [y, room.w / 2 - x]);
    // Do these points (a convex shape, in order) and the free place before the doorway cover each other?
    function meets(p, room, points) {
      const q = points.map((c) => seen(p, room, c)), rect = [[p.at - HALF, 0], [p.at + HALF, 0], [p.at + HALF, CLEAR], [p.at - HALF, CLEAR]];
      const apart = (nx, ny) => { const on = (l) => l.map((c) => c[0] * nx + c[1] * ny), a = on(q), b = on(rect); return Math.max(...a) <= Math.min(...b) + 0.02 || Math.max(...b) <= Math.min(...a) + 0.02; };
      if (apart(1, 0) || apart(0, 1)) return false;
      return !q.some((c, i) => { const n = q[(i + 1) % q.length], ex = n[0] - c[0], ey = n[1] - c[1], len = Math.hypot(ex, ey); return len > 1e-6 && apart(-ey / len, ex / len); });
    }
    // Why it cannot be there, or null. walls: [{ x1, y1, x2, y2 }]; boxes: [{ points, low, high }], metres over the floor.
    function problem(p, room, windows, walls, boxes) {
      if (!p) return 'unreadable';
      const a = p.at - HALF, b = p.at + HALF, [lo, hi] = Windows.span(p.wall, room), tol = 0.0005;
      if (a < lo + END - tol || b > hi - END + tol) return 'end';
      if (meets(p, room, [[-0.6, 0], [0.6, 0], [0.6, 1.2], [-0.6, 1.2]])) return 'door';
      for (const o of Windows.audit(Windows.parse(windows).list, room).good) { const [c, d] = Windows.ends(o); if (o.wall === p.wall && c < b + BESIDE - tol && d > a - BESIDE + tol) return 'window'; }
      for (const q of walls || []) {
        const dx = q.x2 - q.x1, dy = q.y2 - q.y1, len = Math.hypot(dx, dy);
        if (len <= 0.01) continue;
        const nx = -dy / len * 0.05, ny = dx / len * 0.05;
        if (meets(p, room, [[q.x1 + nx, q.y1 + ny], [q.x2 + nx, q.y2 + ny], [q.x2 - nx, q.y2 - ny], [q.x1 - nx, q.y1 - ny]])) return 'partition';
      }
      return inWay(p, room, boxes).length ? 'furniture' : null;
    }
    // The furniture that stands in the free place before the doorway.
    function inWay(p, room, boxes) { return (boxes || []).filter((q) => q.high > LOW && q.low < HIGH && meets(p, room, q.points)); }
    // The nearest place along its wall where it can be, or null.
    function nearest(p, room, windows, walls, boxes) {
      const [lo, hi] = Windows.span(p.wall, room);
      for (let i = 0; i * 0.05 <= hi - lo; i++) for (const s of [1, -1]) { const at = r2(p.at + s * i * 0.05); if (!problem({ wall: p.wall, at }, room, windows, walls, boxes)) return at; }
      return null;
    }
    // The furniture of a document, for the two above. y0: where its front wall is.
    const boxes = (doc, defOf, y0) => doc.items.filter((i) => defOf(i.model)).map((i) => { const b = footprint(defOf(i.model), i), z = doc.floors[0].z; return { id: i.id, points: corners(b).map(([x, y]) => [x, y - (y0 || 0)]), low: b.zmin - z, high: b.zmax - z }; });
    return { PRICE, HALF, CLEAR, MESSAGES, parse, format, clean, problem, nearest, inWay, boxes, meets };
  })();

  // ---- windows in the outer walls of a room of our own (the same rules as core/vcl_windows.luau) ------------
  // finish.windows: entries joined by ";", each <wall><centre><kind><dress>, such as "b-2.00wc;b2.60bn;l3.50g2n".
  // wall: f (front, y = 0), r (right), b (back), l (left); centre: x for f and b, y for r and l, in the home's frame.
  const Windows = (() => {
    const MAX = 8, ROW = /^([frbl])(-?\d{1,2}\.\d{2})(w|b|g[1-4])([ncvr])$/, SMALL = 0.9;
    const END = 0.3, DOOR = 1.2, BETWEEN = 1.25, BESIDE = 1.9, TOUCH = 0.02;
    const WALLS = { f: 'Front wall', r: 'Right wall', b: 'Back wall', l: 'Left wall' };
    const glass = (n) => ({ name: 'Glass wall, ' + n + ' m', width: n, sill: 0, head: null, dress: n === 3 ? ['n', 'c'] : ['n'], glass: true });
    const KINDS = { w: { name: 'Window', width: 1.59, sill: 0.9, head: 2.06, dress: ['n', 'c', 'v', 'r'] }, b: { name: 'Sliding bay', width: 4.03, sill: 0, head: null, dress: ['n'] }, g1: glass(3), g2: glass(6), g3: glass(9), g4: glass(12) };
    const DRESS = { n: 'Nothing', c: 'Open curtains', v: 'Vertical blind', r: 'Bamboo roller blind' };
    const MESSAGES = { unreadable: 'it cannot be read', dress: 'this kind cannot have that dressing', end: 'it is too close to the end of the wall', door: 'it is too close to the entrance door (1.2 m)', near: 'it is too close to another opening (1.90 m beside a window, 1.25 m between the others, or glass against glass)', many: 'a home holds at most ' + MAX };
    // text -> { list: [{ wall, at, kind, dress }], dropped: [the entries that cannot be read] }
    function parse(text) {
      const list = [], dropped = [];
      if (text !== undefined && text !== null && typeof text !== 'string') return { list, dropped: ['?'] };
      for (const row of String(text || '').split(';')) {
        if (!row) continue;
        const m = ROW.exec(row);
        if (!m || !KINDS[m[3]].dress.includes(m[4]) || list.length >= MAX) dropped.push(row.slice(0, 40)); else list.push({ wall: m[1], at: Number(m[2]) || 0, kind: m[3], dress: m[4] });
      }
      return { list, dropped };
    }
    const format = (list) => list.map((o) => o.wall + (r2(o.at) || 0).toFixed(2) + o.kind + o.dress).join(';');
    // Where a wall begins and ends along its own direction: x for f and b, y for r and l. room: { w, d }.
    const span = (wall, room) => (wall === 'f' || wall === 'b' ? [-room.w / 2, room.w / 2] : [0, room.d]);
    const ends = (o) => [o.at - KINDS[o.kind].width / 2, o.at + KINDS[o.kind].width / 2];
    // Why the game would refuse `o` beside `others`, or null.
    function problem(o, others, room) {
      const k = KINDS[o.kind], [a, b] = ends(o), [lo, hi] = span(o.wall, room), keep = k.glass ? 0 : END, tol = 0.0005;
      if (!k.dress.includes(o.dress)) return 'dress';
      if (a < lo + keep - tol || b > hi - keep + tol) return 'end';
      if (o.wall === 'f' && a < DOOR - tol && b > -DOOR + tol) return 'door';
      for (const q of others) {
        if (q.wall !== o.wall) continue;
        const [c, d] = ends(q), gap = Math.max(c - b, a - d);
        if (gap >= (o.kind === 'w' || q.kind === 'w' ? BESIDE : BETWEEN) - tol || (k.glass && KINDS[q.kind].glass && Math.abs(gap) < TOUCH)) continue;
        return 'near';
      }
      return null;
    }
    // Each entry against those before it: { good, bad: [{ entry, why }] }.
    function audit(list, room) {
      const good = [], bad = [];
      for (const o of list) { const why = good.length >= MAX ? 'many' : problem(o, good, room); if (why) bad.push({ entry: o, why }); else good.push(o); }
      return { good, bad };
    }
    // The nearest place along its wall where `o` can be, or null. Glass is drawn to the glass beside it.
    function nearest(o, others, room) {
      const k = KINDS[o.kind], ok = (at) => !problem(Object.assign({}, o, { at }), others, room);
      if (k.glass) for (const q of others) if (q.wall === o.wall && KINDS[q.kind].glass) for (const s of [-1, 1]) { const at = r2(q.at + s * (KINDS[q.kind].width + k.width) / 2); if (Math.abs(at - o.at) < 0.4 && ok(at)) return at; }
      const [lo, hi] = span(o.wall, room);
      for (let i = 0; i * 0.01 <= hi - lo; i++) for (const s of [1, -1]) { const at = r2(o.at + s * i * 0.01); if (ok(at)) return at; }
      return null;
    }
    // Ready-made windows for a room: [{ id, name, windows }], only those that fit. The same ones as the game's menus.
    function presets(room) {
      const { w, d } = room, out = [{ id: 'none', name: 'No window', windows: '' }], o = (wall, at, kind, dress) => ({ wall, at: r2(at), kind, dress: dress || 'n' });
      const add = (id, name, list) => { if (!audit(list, room).bad.length) out.push({ id, name, windows: format(list) }); };
      const pair = [o('b', -w / 4, 'w', 'c'), o('b', w / 4, 'w', 'c')], n = Math.min(4, Math.floor((w + 0.001) / 3)), m = Math.min(4, Math.floor((d + 0.001) / 3));
      add('one', 'One window', [o('b', 0, 'w', 'c')]); add('two', 'Two windows', pair);
      add('sides', 'Windows on three sides', pair.concat([o('l', d / 2, 'w', 'v'), o('r', d / 2, 'w', 'v')]));
      add('bay', 'Sliding bay', [o('b', 0, 'b')]); add('bays', 'Two sliding bays', [o('b', -w / 4, 'b'), o('b', w / 4, 'b')]);
      if (n >= 1) add('glass', 'Glass wall', [o('b', 0, 'g' + n)]);
      if (n >= 1 && m >= 1) add('corner', 'Glass corner', [o('b', -w / 2 + n * 1.5, 'g' + n), o('l', d - m * 1.5, 'g' + m)]);
      return out;
    }
    // The finishes that cover a wall with something else than paint, and which walls. The game paints a wall that has openings.
    const FEATURES = { white_stone: 'b', white_oak: 'b', white_granite: 'b', stone: 'frbl' };
    const repainted = (walls, list) => [...new Set(list.map((o) => o.wall))].filter((w) => (Object.prototype.hasOwnProperty.call(FEATURES, walls) ? FEATURES[walls] : '').includes(w));
    // Between two openings the painted pieces of the game (2.982 m wide) may not fit: it puts travertine there. The piece
    // around a plain window paints 1.8565 m on one side of it and 1.2035 m on the other. [{ wall, from, to }]
    const TALL = 2.982, AFTER = 1.8565, BEFORE = 1.2035;
    function piers(list) {
      const out = [];
      for (const wall of Object.keys(WALLS)) {
        const turned = wall === 'b' || wall === 'l', row = list.filter((o) => o.wall === wall).sort((a, b) => (turned ? b.at - a.at : a.at - b.at));   // as the game walks round the room
        for (let i = 1; i < row.length; i++) {
          const p = row[i - 1], q = row[i], a = ends(p)[turned ? 0 : 1], b = ends(q)[turned ? 1 : 0], gap = Math.abs(b - a);
          if (gap > TOUCH && gap < TALL && gap - (p.kind === 'w' ? AFTER : 0) - (q.kind === 'w' ? BEFORE : 0) >= 0.002) out.push({ wall, from: r2(Math.min(a, b)), to: r2(Math.max(a, b)) });
        }
      }
      return out;
    }
    // Furniture that stands in front of an opening: [{ id, index }]. Rugs and curtains do not count. edges: the outer
    // walls as { x0, x1, y0, y1 }; floorZ: the height of the floor.
    function covered(list, items, defOf, edges, floorZ) {
      const out = [];
      for (const it of items) {
        const e = defOf(it.model), b = footprint(e, it);
        if ((e && /^(rugs|curtains)$/.test(e.sub || '')) || b.zmax < floorZ + 0.05) continue;
        const pts = corners(b), xs = pts.map((q) => q[0]), ys = pts.map((q) => q[1]), box = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
        list.forEach((o, index) => {
          const k = KINDS[o.kind], along = o.wall === 'f' || o.wall === 'b', [a, c] = ends(o);
          const from = o.wall === 'f' ? box[2] - edges.y0 : o.wall === 'b' ? edges.y1 - box[3] : o.wall === 'l' ? box[0] - edges.x0 : edges.x1 - box[1];
          const over = Math.min(c, along ? box[1] : box[3]) - Math.max(a, along ? box[0] : box[2]);
          if (from < 0.3 && over > 0.05 && b.zmax > floorZ + k.sill && b.zmin < floorZ + (k.head || 2.6)) out.push({ id: it.id, index });
        });
      }
      return out;
    }
    // Partitions that end inside an opening: [{ id, index }].
    function split(list, walls, edges) {
      const out = [];
      for (const w of walls) for (const [x, y] of [[w.x1, w.y1], [w.x2, w.y2]]) list.forEach((o, index) => {
        const far = o.wall === 'f' ? y - edges.y0 : o.wall === 'b' ? edges.y1 - y : o.wall === 'l' ? x - edges.x0 : edges.x1 - x, at = o.wall === 'f' || o.wall === 'b' ? x : y, [a, b] = ends(o);
        if (Math.abs(far) < 0.15 && at > a + 0.02 && at < b - 0.02) out.push({ id: w.id, index });
      });
      return out;
    }
    return { presets, repainted, piers, FEATURES, MAX, SMALL, WALLS, KINDS, DRESS, MESSAGES, parse, format, span, ends, problem, audit, nearest, covered, split };
  })();

  // ---- inner doors, in the openings of the partitions (core/vcl_inner_doors.luau) ---------------------------
  // Beside the walls, the optional field doors: [[wall, opening, model, hinge, swing, open], ...]; wall and opening count
  // from 1, in the order the walls and their openings are written. In a document a door is openings[i].door =
  // { model, hinge: 'left' | 'right', swing: 'in' | 'out' | 'both', open }. hinge left: at the end nearer the first point of the
  // wall; swing in: towards the left of the wall, walked from its first point to its second.
  const Doors = (() => {
    // leaf: the model of the slab; frame: the one put round it where the wall has none; half: half its thickness, in
    // metres (core/vcl_inner_doors.luau). How far a leaf can turn is worked out in js/doors.js.
    const LIGHT = 'mint_doorframe_1m1_02a', PALE = 'mint_doorframe_1m1_01a', FRAME_HOLE = 1.1;
    const row = (id, name, w, h, leaf, frame, half, more) => Object.assign({ id, name, w, h, seen: !more, leaf, frame, half }, more);
    const MODELS = [row('oak', 'Light oak', 1.1, 2.2, 'mint_door_37a_1m1_xx_b', LIGHT, 0.025), row('white', 'Six panels', 1.1, 2.2, 'mint_door_26a_1m1_xx_b', PALE, 0.027), row('modern', 'Plain, modern', 1.1, 2.2, 'mint_door_36a_1m1_xx_b', PALE, 0.027),
      row('wide', 'Plain, wide', 1.3, 2.2, 'mint_door_36a_1m3_xx_b', null, 0.027), row('wide_panes', 'Small panes, wide', 1.3, 2.2, 'mint_door_20a_1m3_xx_b', null, 0.025), row('dark', 'Dark wood', 1.1, 2.2, 'mint_bk04_penthouse_door_02a', LIGHT, 0.03),
      row('dark_tall', 'Dark wood, full height', 1.1, 2.94, 'mint_bk04_penthouse_door_01a', null, 0.03), row('glass', 'Glass', 1.1, 2.2, 'mint_door_18a_1m1_xx_b', PALE, 0.028), row('bath', 'Bathroom', 1.1, 2.2, 'mint_door_36a_1m1_xx_b', PALE, 0.027), row('slim', 'Three panels, narrow', 0.825, 2.2, 'mint_door_16a_m825_xx_b', null, 0.027),
      row('dark_narrow', 'Dark wood, full height, narrow', 0.9, 2.94, 'mint_bk04_penthouse_sliding_door_03', null, 0.02, {}), row('dark_medium', 'Dark wood, full height, medium', 0.973, 2.94, 'mint_bk04_penthouse_sliding_door_02', null, 0.02, {}),
      // Slides along the face of the wall. hinge: the end of the opening it goes to; swing: the face ('both' counts as
      // 'in'). It is given the first leaf that covers the opening; back: the shape goes from its origin along -x.
      row('slide', 'Dark wood, sliding', 1.251, 2.94, 'mint_bk04_penthouse_sliding_door_01', null, 0.02, { slides: true, leaves: [{ leaf: 'mint_bk04_penthouse_sliding_door_03', w: 0.9 }, { leaf: 'mint_bk04_penthouse_sliding_door_02', w: 0.973 },
        { leaf: 'mint_bk04_penthouse_sliding_door_01', w: 1.251, back: true }, { leaf: 'mint_bk04_penthouse_sliding_door_04', w: 1.601, back: true }] })];
    const HINGES = ['left', 'right'], SWINGS = ['in', 'out', 'both'];
    const model = (id) => MODELS.find((m) => m.id === id) || null;
    // a model this version does not know keeps its name (a later game may have it); anything else unreadable is no door
    function clean(d) {
      if (!isMap(d) || typeof d.model !== 'string' || !/^[a-z0-9_]{1,24}$/.test(d.model)) return null;
      const hinge = d.hinge === undefined ? 'left' : d.hinge, swing = d.swing === undefined ? 'in' : d.swing;
      return HINGES.includes(hinge) && SWINGS.includes(swing) ? { model: d.model, hinge, swing, open: d.open === true || d.open === 1 } : null;
    }
    const inOrder = (w) => (w.openings || []).slice().sort((a, b) => a.at - b.at);
    // Puts the doors of a project on the openings of `walls`; returns how many could not be put.
    function read(rows, walls) {
      let lost = 0;
      if (rows === undefined || rows === null || isEmptyMap(rows)) return 0;
      if (!Array.isArray(rows)) return 1;
      for (const r of rows) {
        const d = Array.isArray(r) ? clean({ model: r[2], hinge: r[3], swing: r[4], open: r[5] }) : null, w = d && walls[r[0] - 1], o = w && inOrder(w)[r[1] - 1];
        if (o && !o.door) o.door = d; else lost++;
      }
      return lost;
    }
    function write(walls) {
      const out = [];
      (walls || []).forEach((w, i) => inOrder(w).forEach((o, k) => { const d = clean(o.door); if (d) out.push([i + 1, k + 1, d.model, d.hinge, d.swing, d.open ? 1 : 0]); }));
      return out;
    }
    // How a leaf suits a hole (D.fit): { gap: metres the wall closes beside it, over, frame, leaf: of one that slides }, or null.
    function fit(m, hole) {
      if (m.slides) { const leaf = m.leaves.find((l) => l.w >= hole.to - hole.from + CLOSING.SLIDE.over - 1e-6); return leaf ? { gap: 0, over: null, frame: null, leaf } : null; }
      if (m.w > hole.width + 0.012 || (hole.height && m.h > hole.height + 0.012)) return null;
      const frame = m.frame && hole.width >= FRAME_HOLE ? m.frame : null;
      return { gap: Math.max(0, hole.width - (frame ? CLOSING.FRAME : m.w)), over: hole.height ? hole.height - m.h : null, frame, leaf: null };
    }
    const holeOf = (built) => built.hole || { c: built.at + built.width / 2, width: built.width, height: built.head, n: 0, framed: false, from: built.at, to: built.at + built.width, part: null, painted: false, at: built.at, asked: built.width };
    // Half the thickness of the wall as it is built.
    function thick(hole) {
      if (hole.painted) return FINISHED.PAINT.half;
      const part = hole.part && FINISHED.PARTITIONS.find((p) => p.letter === hole.part);
      if (!part) return WALL.THICK / 2 + WALL.STAGGER;
      return Math.max(...part.leaves.map((l) => { const m = typeof l.slab === 'string' ? FINISHED.SLABS[l.slab] : l.slab; return part.both ? m.hi[1] + 0.003 : m.along === 'y' ? m.hi[0] : m.hi[1] - m.lo[1]; }));
    }
    // One that slides: hinge: its first edge when closed; closed: the way it goes; wide: how far, metres; least: under
    // them the game leaves it out; skip: the metres before the opening begins to show.
    function sliding(w, hole, door, m, leaf) {
      const K = CLOSING.SLIDE, L = wallLength(w), along = Math.atan2(w.y2 - w.y1, w.x2 - w.x1), c = (w.x2 - w.x1) / L, s = (w.y2 - w.y1) / L;
      const lo = Math.max(0, Math.min(L - leaf.w, (hole.from + hole.to - leaf.w) / 2)), ahead = door.hinge === 'right';
      let stop = ahead ? L : 0;
      for (const o of w.openings || []) {
        const wider = hole.painted ? (FINISHED.PAINT.doorway - o.width) / 2 : 0;
        if (ahead && o.at > hole.at + 1e-9) stop = Math.min(stop, o.at - wider); else if (!ahead && o.at < hole.at - 1e-9) stop = Math.max(stop, o.at + o.width + wider);
      }
      const full = ahead ? hole.to - lo : lo + leaf.w - hole.from, skip = ahead ? hole.from - lo : lo + leaf.w - hole.to, n = (door.swing === 'out' ? -1 : 1) * (thick(hole) + K.off + m.half);
      const at = (v, q) => [w.x1 + c * v - s * q, w.y1 + s * v + c * q], closed = ahead ? along : along + Math.PI;
      return { m: { id: m.id, name: m.name, seen: m.seen, leaf: leaf.leaf, frame: null, w: leaf.w, h: m.h, half: m.half, slides: true }, slides: true, hinge: at(ahead ? lo : lo + leaf.w, n), middle: at(hole.c, 0), along, frame: null, closed, opened: [closed], gap: 0,
        spin: leaf.back ? Math.PI : 0, wide: Math.max(0, Math.min(full, ahead ? stop - lo - leaf.w : lo - stop)), least: skip + Math.min(K.least, hole.to - hole.from - 0.02), skip, full, hole, c: hole.c };
    }
    // Where the leaf stands in its opening, along the wall and beside it, as the game puts it: { m, hinge: [x, y],
    // closed, opened: [angles, in radians] }, or { code } ('unknown', 'too_large'). built: this opening in wallBuilt.
    // The wall comes up to the leaf, or to its frame (doorway): the leaf hangs in the middle of what is left.
    function place(w, built, door) {
      const m = model(door.model);
      if (!m) return { code: 'unknown' };
      const hole = holeOf(built), good = fit(m, hole);
      if (!good) return { code: 'too_large', m };
      if (m.slides) return sliding(w, hole, door, m, good.leaf);
      let c = hole.c, n = 0;
      if (!hole.painted) {
        const o = { at: hole.at, width: hole.asked, door }, [from, to] = doorway(w, o, !!hole.part), dark = frameOf(o, !!hole.part);
        c = (from + to) / 2;
        if (dark) { c += dark === FINISHED.FRAMES[1] ? 0.261 : 0; n = dark.y; }
      }
      const L = wallLength(w), u = [(w.x2 - w.x1) / L, (w.y2 - w.y1) / L], left = door.hinge === 'left', s = c + (left ? -m.w / 2 : m.w / 2), at = (v) => [w.x1 + u[0] * v - u[1] * n, w.y1 + u[1] * v + u[0] * n];
      const along = Math.atan2(u[1], u[0]), closed = left ? along : along + Math.PI, turn = (left ? 1 : -1) * Math.PI / 2;
      return { m, hinge: at(s), middle: at(c), along, frame: good.frame, closed, opened: door.swing === 'both' ? [closed + turn, closed - turn] : [closed + (door.swing === 'in' ? turn : -turn)], gap: r2(Math.max(0, hole.width - m.w)), hole, c };
    }

    // ---- what closes the wall round a door (D.trim) ----
    // How far a hidden piece may go past the ends of the wall: into the outer wall, or the partition it ends against.
    function past(w, room, walls) {
      const L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
      const beyond = (x, y, dx, dy) => {
        let out = 0;
        if (room) {
          const near = dx < -0.98 ? x + room.w / 2 : dx > 0.98 ? room.w / 2 - x : dy < -0.98 ? y : dy > 0.98 ? room.d - y : Infinity;
          if (near < 0.02 && near > -0.3) out = CLOSING.OUTER + near;
        }
        for (const o of walls || []) {
          const l = wallLength(o), vx = (o.x2 - o.x1) / l, vy = (o.y2 - o.y1) / l;
          if (o === w || !(Math.abs((o.z || 0) - (w.z || 0)) < 0.5) || !(Math.abs(vx * dx + vy * dy) < 0.05)) continue;
          const far = (o.x1 - x) * dx + (o.y1 - y) * dy, s = (x - o.x1) * vx + (y - o.y1) * vy, thin = FINISHED.PARTITIONS.find((p) => p.letter === o.style), half = thin ? (thin.paint ? 0.075 : 0.015) : 0.1;
          if (far > -half - 0.02 && far < half + 0.02) for (const [a, b] of wallRuns(o)) if (s > a + 0.02 && s < b - 0.02) out = Math.max(out, far + half);
        }
        return Math.max(0, out);
      };
      return [beyond(w.x1, w.y1, -ux, -uy), beyond(w.x2, w.y2, ux, uy)];
    }
    // The pieces, in the frame of the home: [{ model, x, y, z, angle (radians), pitch, roll (degrees) }]. at: place().
    function trim(w, at, room, walls) {
      const out = [], K = CLOSING;
      if (!at || at.code || at.slides) return out;
      const hole = at.hole, m = at.m, L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, D2 = FINISHED.PAINT.doorway / 2;
      const put = (name, s, n, up, yaw, pitch, roll) => out.push({ model: name, x: w.x1 + ux * s - uy * n, y: w.y1 + uy * s + ux * n, z: (w.z || 0) + up, angle: at.along + rad(yaw), pitch: pitch || 0, roll: roll || 0 });
      const [a, b] = past(w, room, walls);
      let lo = -a, hi = L + b, from = hole.from, to = hole.to;
      for (const o of w.openings || []) {
        const c = o.at + o.width / 2, [f, t] = hole.painted ? [c - D2, c + D2] : doorway(w, o, !!hole.part);
        if (o.at < hole.at - 1e-9) lo = Math.max(lo, t); else if (o.at > hole.at + 1e-9) hi = Math.min(hi, f); else [from, to] = [f, t];
      }
      const start = (len, slack) => { const k = slack || 0; return hi - lo + k < len ? null : Math.max(lo - k / 2, Math.min(hi + k / 2 - len, (from + to - len) / 2)); };
      const top = K.LIFT + m.h + K.HEAD, slats = K.LINTELS.k, slat = slats.slab.hi[0] - slats.slab.lo[0];
      if (hole.painted) {
        const e = at.frame ? K.FRAME / 2 - 0.005 : m.w / 2 + K.EDGE, J = K.JAMB, deep = J.hi[0] / 2;
        if (to - at.c > e + 0.002) {
          if (at.c - e - J.hi[1] >= lo) put(J.model, at.c - e, -deep, 0, 90);
          if (at.c + e + J.hi[1] <= hi) put(J.model, at.c + e, deep, 0, -90);
        }
        const s = at.frame ? null : start(slat);
        if (s !== null) put(slats.slab.model, s - slats.slab.lo[0], slats.n, top - slats.slab.lo[2], 0);
        return out;
      }
      if (m.h >= K.TALL) return out;
      if (!hole.part) {
        const S = K.SHEET, s = start(S.hi[1] - S.lo[1], 0.1);
        if (s !== null) put(S.model, s - S.lo[1], -S.hi[2] / 2, top - S.lo[0], -90, 0, -90);
        return out;
      }
      if (hole.part === 'l') {
        for (const t of K.TRANSOMS) if (t.w >= to - from + 0.02) { const s = start(t.w); if (s !== null) { put(t.model, s + t.w / 2, -0.0015, top, 0); break; } }
        return out;
      }
      const T = K.LINTELS[hole.part], S = T.slab, s = T.laid ? start(S.hi[2] - S.lo[2]) : null;
      if (s !== null) {
        T.ups.forEach((up, k) => {
          const n = T.n - k * 0.003;
          if (S.along === 'y') { put(S.model, s - S.lo[2], n, top + up - S.lo[1], 90, 90); put(S.model, s + S.hi[2], -n, top + up - S.lo[1], -90, 90); }
          else { put(S.model, s + S.hi[2], n, top + up - S.lo[0], 0, 0, -90); put(S.model, s - S.lo[2], -n, top + up - S.lo[0], 180, 0, -90); }
        });
        return out;
      }
      const q = start(slat);
      if (q !== null) slats.ups.forEach((up, k) => put(slats.slab.model, q - slats.slab.lo[0], slats.n + (k ? -0.0004 : 0.0004), top + up - slats.slab.lo[2], 0));
      return out;
    }
    return { MODELS, HINGES, SWINGS, model, clean, read, write, fit, place, trim };
  })();

  function checkOptions(p) {
    if (p.finish !== undefined) {
      if (!isMap(p.finish)) return 'bad_finish';
      for (const k of FINISH_KEYS) if (p.finish[k] !== undefined && !(typeof p.finish[k] === 'string' && FINISH_ID.test(p.finish[k]))) return 'bad_finish';
    }
    if (p.entry !== undefined && !(Array.isArray(p.entry) && p.entry.length === 2 && p.entry.every((v) => num(v) && Math.abs(v) <= 1000))) return 'damaged';
    if (p.rooms !== undefined && !isEmptyMap(p.rooms)) {
      if (!Array.isArray(p.rooms) || p.rooms.length > MAX_ROOMS) return 'damaged';
      for (const r of p.rooms) if (!Array.isArray(r) || !num(r[0]) || !num(r[1]) || !num(r[2]) || !roomName(r[3])) return 'damaged';
    }
    return null;
  }
  const roomName = (v) => (typeof v === 'string' ? v.replace(/[\u0000-\u001F\u007F]/g, ' ').trim().slice(0, ROOM_NAME).trim() : '');
  // The windows are kept as text, without the entries that cannot be read: a bad one never stops a project from opening.
  function finishOf(v) { const out = {}; for (const k of FINISH_KEYS) if (v && v[k]) out[k] = v[k]; const w = Windows.format(Windows.parse(v && v.windows).list); if (w) out.windows = w; return out; }
  // The optional fields of a document, as they are written (only those that say something).
  function options(doc) {
    const finish = finishOf(doc.finish), out = {};
    if (Object.keys(finish).length) out.finish = finish;
    if (doc.entry) out.entry = [r2(doc.entry[0]), r2(doc.entry[1])];
    if (Lift.clean(doc.lift)) out.lift = Lift.clean(doc.lift);
    if (doc.names && doc.names.length) out.rooms = doc.names.map((n) => [r2(n.x), r2(n.y), r2(n.z), n.name]);
    return out;
  }

  // The plan of a garage is read by js/garage-plan.js, which knows nothing of projects.
  const villas = () => (typeof module === 'object' && module.exports ? require('./villa-rules.js') : root && root.VCLVillaRules) || null;
  const garages = () => (typeof module === 'object' && module.exports ? require('./garage-plan.js') : root && root.VCLGaragePlan) || null;

  // ---- format -----------------------------------------------------------------------------------------
  function check(p) {
    const no = (code) => ({ ok: false, code });
    if (!p || typeof p !== 'object' || p.format !== FORMAT) return no('not_a_project');
    if (typeof p.version !== 'number' || p.version < 1) return no('not_a_project');
    if (p.version > (p.villa !== undefined ? WITH_VILLA : p.parking === undefined ? VERSION : WITH_PARKING)) return no('newer');
    if (p.parking !== undefined && !(typeof p.parking === 'string' && (!garages() || garages().decode(p.parking)))) return no('bad_parking');
    if (p.villa !== undefined && !(p.parking === undefined && typeof p.villa === 'string' && (!villas() || villas().decode(p.villa)))) return no('bad_villa');
    // the decoration of the parking under a home, with the rules of any decoration
    if (p.below !== undefined && !(p.parking !== undefined && p.below && check({ format: FORMAT, version: 1, property: { id: 'garage' }, models: p.below.models, items: p.below.items, marks: p.below.marks }).ok)) return no('bad_parking');
    if (!p.property || typeof p.property.id !== 'string' || p.property.id === '') return no('no_property');
    // The game writes an empty Lua table as {} : an empty project has "items": {} and "models": {}.
    for (const key of ['models', 'items', 'zones', 'floors', 'walls']) {
      const v = p[key];
      if (v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length === 0) p[key] = [];
    }
    if (!Array.isArray(p.models) || !Array.isArray(p.items)) return no('damaged');
    if (p.items.length > MAX_ITEMS || p.models.length > MAX_MODELS) return no('limit');
    for (const m of p.models) {
      if (typeof m !== 'string' || m.length === 0 || m.length > 80 || /[^A-Za-z0-9_]/.test(m) || m in Object.prototype) return no('bad_model');   // no piece is called "constructor", and tables are read by name
    }
    for (const it of p.items) {
      if (!Array.isArray(it)) return no('damaged');
      const mi = it[0];
      if (!Number.isInteger(mi) || mi < 1 || mi > p.models.length) return no('damaged');
      for (let k = 1; k <= 4; k++) if (!num(it[k])) return no('damaged');
      if (it[5] !== undefined && it[5] !== null && (!Number.isInteger(it[5]) || it[5] < 0 || it[5] > 63)) return no('damaged');
    }
    if (p.walls !== undefined) {
      if (!Array.isArray(p.walls)) return no('damaged');
      if (p.walls.length > WALL.MAX_WALLS) return no('limit');
      for (const row of p.walls) { const w = wallFromRow(row); if (!w || wallCheck(w)) return no('bad_wall'); }
    }
    const bad = checkOptions(p);
    if (bad) return no(bad);
    if (p.zones !== undefined) {
      if (!Array.isArray(p.zones) || p.zones.length > MAX_ZONES) return no('damaged');
      for (const z of p.zones) {
        if (!z || !(num(z.x) && num(z.y) && num(z.hx) && num(z.hy) && num(z.zmin) && num(z.zmax))) return no('damaged');
        if (!(z.hx > 0 && z.hx <= MAX_HALF && z.hy > 0 && z.hy <= MAX_HALF && z.zmax > z.zmin)) return no('damaged');
      }
    }
    if (p.floors && !Array.isArray(p.floors)) return no('damaged');
    // What only describes the home is bounded too: a file is refused rather than kept with a megabyte in it.
    if (Array.isArray(p.floors) && (p.floors.length > MAX_FLOORS || p.floors.some((f) => f && String(f.name || '').length > MAX_TEXT))) return no('damaged');
    if (p.property.id.length > MAX_TEXT || String(p.property.name || '').length > MAX_TEXT) return no('damaged');
    if (Array.isArray(p.natives) && (p.natives.length > 400 || p.natives.some((n) => Array.isArray(n) && (String(n[0]).length > MAX_TEXT || String(n[5] || '').length > MAX_TEXT)))) return no('damaged');
    if (p.frame && !['x', 'y', 'z', 'heading'].every((k) => p.frame[k] === undefined || num(p.frame[k]))) return no('damaged');
    if (p.meta !== undefined && JSON.stringify(p.meta).length > 2000) return no('damaged');
    return { ok: true };
  }

  const MESSAGES = {
    not_a_project: 'This file is not a VCL project. The Studio opens the .vcl files made with "Share", and the .json files made with "Export".',
    newer: 'This project comes from a newer version of VCL Studio.',
    bad_parking: 'This project is damaged: its garage cannot be read. Nothing was loaded.',
    bad_villa: 'This project is damaged: its villa cannot be read. Nothing was loaded.',
    bad_wall: 'This project is damaged: one of its partitions cannot be built. Nothing was loaded.',
    no_property: 'This project does not say which home it belongs to.',
    damaged: 'This project is damaged: nothing was loaded.',
    bad_finish: 'This project is damaged: one of its finishes cannot be read. Nothing was loaded.',
    limit: 'This project has more than 400 items.',
    bad_model: 'This project is damaged: the name of a piece of furniture cannot be read. Nothing was loaded.',
  };

  // A new empty project for a simple rectangular home (free plan), origin at the middle of the entrance wall.
  function blank(id, name, width, depth, height) {
    const w = width || 8, d = depth || 6, h = height || 2.8;
    return {
      format: FORMAT, version: VERSION, property: { id: id || 'free', name: name || 'Free plan' },
      frame: { x: 0, y: 0, z: 0, heading: 0 },
      zones: [{ kind: 'interior', x: 0, y: r2(d / 2), hx: r2(w / 2), hy: r2(d / 2), angle: 0, zmin: 0, zmax: h }],
      floors: [{ name: 'Level 1', z: 0, height: h }],
      models: [], items: [], meta: { app: 'VCL Studio' },
    };
  }

  // A project as the game writes it in its own file, its long lists as texts (core/vcl_pack.luau, tools/studio_bridge.py),
  // back to an ordinary one. Anything else is given back as it is: check() judges it.
  function unpack(q) {
    if (!q || typeof q !== 'object' || q.packed !== 1) return q;
    const p = Object.assign({}, q), rows = (text, raw) => text.split(';').filter(Boolean).map((line) => line.split(',').filter(Boolean).map((c, i) => (i === raw || !Number.isFinite(Number(c)) ? c : Number(c))));
    delete p.packed;
    for (const k of ['items', 'walls', 'natives', 'doors']) if (typeof q[k] === 'string') p[k] = rows(q[k], k === 'natives' ? 0 : -1);
    if (typeof q.models === 'string') p.models = q.models.split(',').filter(Boolean);
    if (typeof q.zones === 'string') p.zones = rows(q.zones).map((a) => ({ kind: a[0], x: a[1], y: a[2], hx: a[3], hy: a[4], angle: a[5], zmin: a[6], zmax: a[7] }));
    if (typeof q.floors === 'string') p.floors = rows(q.floors, 2).map((a) => ({ name: a[2], z: a[0], height: a[1] }));
    return p;
  }

  // Project -> the document the editor works on (one object per item, with an editor-only id).
  let nextId = 1;
  function expand(p) {
    const res = check(p);
    if (!res.ok) throw Object.assign(new Error(MESSAGES[res.code] || res.code), { code: res.code });
    const doc = {
      property: { id: p.property.id, name: p.property.name || p.property.id },
      frame: Object.assign({ x: 0, y: 0, z: 0, heading: 0 }, p.frame || {}),
      zones: (p.zones || []).map((z) => ({ kind: z.kind === 'exterior' ? 'exterior' : 'interior', x: z.x, y: z.y, hx: z.hx, hy: z.hy, angle: z.angle || 0, zmin: z.zmin, zmax: z.zmax })),
      floors: (p.floors || []).filter((f) => f && num(f.z)).map((f, i) => ({ name: String(f.name || ('Level ' + (i + 1))), z: f.z, height: num(f.height) ? f.height : 2.8 })),
      items: p.items.map((it) => ({ id: nextId++, model: p.models[it[0] - 1], x: it[1], y: it[2], z: it[3], angle: angle360(it[4]), flags: it[5] || 0 })),
      meta: Object.assign({}, p.meta || {}),
      // the player's partitions; wallsKnown: the project said something about walls (even "none")
      walls: (p.walls || []).map((row) => Object.assign(wallFromRow(row), { id: nextId++ })),
      wallsKnown: Array.isArray(p.walls),
      finish: finishOf(p.finish),
      entry: p.entry ? p.entry.slice() : null,
      lift: Lift.clean(p.lift),                                      // one that cannot be read never stops a project from opening
      names: (Array.isArray(p.rooms) ? p.rooms : []).map((r) => ({ x: r[0], y: r[1], z: r[2], name: roomName(r[3]) })),
      // objects of the game itself seen in the home (display only, never editable): hash, place, angle
      natives: (Array.isArray(p.natives) ? p.natives : []).filter((n) => Array.isArray(n) && num(n[1]) && num(n[2]) && num(n[3])).slice(0, 200)
        .map((n) => ({ model: String(n[0]), x: n[1], y: n[2], z: n[3], angle: angle360(num(n[4]) ? n[4] : 0),
          name: typeof n[5] === 'string' ? n[5] : '', box: Array.isArray(n[6]) && n[6].length === 6 && n[6].every(num) ? n[6].slice() : null })),
    };
    Doors.read(p.doors, doc.walls);
    if (doc.floors.length === 0) {
      const zs = [...new Set(doc.zones.filter((z) => z.kind === 'interior').map((z) => z.zmin))].sort((a, b) => a - b);
      (zs.length ? zs : [0]).forEach((z, i) => doc.floors.push({ name: 'Level ' + (i + 1), z, height: 2.8 }));
    }
    return doc;
  }

  // Document -> project, rounded as the game's save rounds (centimetres, tenths of a degree).
  function pack(doc) {
    const models = [], index = new Map();
    const items = doc.items.map((it) => {
      let mi = index.get(it.model);
      if (!mi) { models.push(it.model); mi = models.length; index.set(it.model, mi); }
      return [mi, r2(it.x), r2(it.y), r2(it.z), angle360(it.angle), (it.flags | 0) & 63];
    });
    const natives = (doc.natives || []).map((n) => [n.model, r2(n.x), r2(n.y), r2(n.z), angle360(n.angle)].concat(n.name ? [n.name] : [], n.name && n.box ? [n.box] : []));
    // Walls are written when the project knows about them; a project that never had any says nothing, so the
    // game leaves the walls of the home alone.
    const walls = (doc.walls || []).map(wallRow), doors = Doors.write(doc.walls);
    return Object.assign(natives.length ? { natives } : {}, (doc.wallsKnown || walls.length) ? { walls } : {}, doors.length ? { doors } : {}, {
      format: FORMAT, version: walls.length ? 2 : 1,
      property: { id: doc.property.id, name: doc.property.name },
      frame: { x: doc.frame.x, y: doc.frame.y, z: doc.frame.z, heading: doc.frame.heading },
      zones: doc.zones.map((z) => ({ kind: z.kind, x: r2(z.x), y: r2(z.y), hx: r2(z.hx), hy: r2(z.hy), angle: r1(z.angle || 0), zmin: r2(z.zmin), zmax: r2(z.zmax) })),
      floors: doc.floors.map((f) => ({ name: f.name, z: r2(f.z), height: r2(f.height) })),
      models, items,
      meta: Object.assign({}, doc.meta, { app: 'VCL Studio' }),
    }, options(doc));
  }

  // ---- geometry (same conventions as core/vcl_geometry.luau; x right, y forward, angles counter-clockwise) ----
  function inside(zone, x, y, z, margin) {
    const m = margin || 0;
    if (z < zone.zmin - m || z > zone.zmax + m) return false;
    const a = rad(zone.angle || 0), c = Math.cos(a), s = Math.sin(a);
    const dx = x - zone.x, dy = y - zone.y;
    return Math.abs(dx * c + dy * s) <= zone.hx + m && Math.abs(-dx * s + dy * c) <= zone.hy + m;
  }

  // The box an item covers: { x, y, hx, hy, a (radians), zmin, zmax }. def.min / def.max are the model's
  // bounding box in metres; a model the catalogue does not know gets a 50 cm cube.
  const UNKNOWN = { min: [-0.25, -0.25, 0], max: [0.25, 0.25, 0.5] };
  function footprint(def, it) {
    const d = def || UNKNOWN;
    const a = rad(it.angle || 0), c = Math.cos(a), s = Math.sin(a);
    const cx = (d.min[0] + d.max[0]) / 2, cy = (d.min[1] + d.max[1]) / 2;
    return { x: it.x + cx * c - cy * s, y: it.y + cx * s + cy * c, hx: (d.max[0] - d.min[0]) / 2, hy: (d.max[1] - d.min[1]) / 2,
      a, zmin: it.z + d.min[2], zmax: it.z + d.max[2] };
  }
  function corners(b) {
    const c = Math.cos(b.a), s = Math.sin(b.a);
    return [[1, 1], [-1, 1], [-1, -1], [1, -1]].map(([u, v]) => [b.x + u * b.hx * c - v * b.hy * s, b.y + u * b.hx * s + v * b.hy * c]);
  }
  function separated(pa, pb, ax, ay, slack) {
    let amin = Infinity, amax = -Infinity, bmin = Infinity, bmax = -Infinity;
    for (const [x, y] of pa) { const d = x * ax + y * ay; amin = Math.min(amin, d); amax = Math.max(amax, d); }
    for (const [x, y] of pb) { const d = x * ax + y * ay; bmin = Math.min(bmin, d); bmax = Math.max(bmax, d); }
    return amax <= bmin + slack || bmax <= amin + slack;
  }
  // Do two boxes cut into each other? `slack` (metres) lets furniture touch without being called an overlap.
  function overlap(a, b, slack) {
    const k = slack === undefined ? 0.02 : slack;
    if (a.zmax <= b.zmin + k || b.zmax <= a.zmin + k) return false;
    const pa = corners(a), pb = corners(b);
    for (const box of [a, b]) {
      const c = Math.cos(box.a), s = Math.sin(box.a);
      if (separated(pa, pb, c, s, k) || separated(pa, pb, -s, c, k)) return false;
    }
    return true;
  }
  // Is the whole box inside one zone of the given kind list (all four corners and its height)?
  function boxInside(zones, box, margin) {
    const mid = (box.zmin + box.zmax) / 2;
    return zones.some((z) => corners(box).every(([x, y]) => inside(z, x, y, mid, margin === undefined ? 0.03 : margin)));
  }
  function centreInside(zones, it, def) {
    const b = footprint(def, it);
    return zones.some((z) => inside(z, it.x, it.y, (b.zmin + b.zmax) / 2, 0.05));
  }

  // Magnetism. Moves the item so that its box touches a wall of its zone or the side of another piece of
  // furniture when it is within `tol` and square to it. Returns { x, y, snapped: [labels] }.
  function squareTo(a, b) { const d = mod(a - b, 90); return Math.min(d, 90 - d) < 1; }
  function snap(doc, it, def, others, defOf, tol) {
    const t = tol === undefined ? 0.15 : tol;
    let x = it.x, y = it.y;
    const hits = [];
    const mine = footprint(def, it);
    const mid = (mine.zmin + mine.zmax) / 2;
    // Each candidate frame: angle (degrees), then intervals along its two axes to touch.
    const tryFrame = (angleDeg, edgesU, edgesV, label) => {
      if (!squareTo(it.angle || 0, angleDeg)) return;
      const a = rad(angleDeg), c = Math.cos(a), s = Math.sin(a);
      const box = footprint(def, { x, y, z: it.z, angle: it.angle });
      const quarter = Math.round(mod((it.angle || 0) - angleDeg, 360) / 90) % 2;
      const hu = quarter ? box.hy : box.hx, hv = quarter ? box.hx : box.hy;
      let u = box.x * c + box.y * s, v = -box.x * s + box.y * c;
      let du = 0, dv = 0, bu = t, bv = t;
      for (const e of edgesU) for (const mineEdge of [u - hu, u + hu]) { const d = e - mineEdge; if (Math.abs(d) < bu) { bu = Math.abs(d); du = d; } }
      for (const e of edgesV) for (const mineEdge of [v - hv, v + hv]) { const d = e - mineEdge; if (Math.abs(d) < bv) { bv = Math.abs(d); dv = d; } }
      if (du !== 0 || dv !== 0) {
        x += du * c - dv * s; y += du * s + dv * c;
        hits.push(label);
      }
    };
    for (const z of doc.zones) {
      if (!inside(z, it.x, it.y, mid, t + 0.5)) continue;
      const a = rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a);
      const zu = z.x * c + z.y * s, zv = -z.x * s + z.y * c;
      tryFrame(z.angle || 0, [zu - z.hx, zu + z.hx], [zv - z.hy, zv + z.hy], 'wall');
    }
    for (const o of others || []) {
      const ob = footprint(defOf(o.model), o);
      if (ob.zmax <= mine.zmin || ob.zmin >= mine.zmax) continue;
      if (Math.hypot(ob.x - mine.x, ob.y - mine.y) > mine.hx + mine.hy + ob.hx + ob.hy + t) continue;
      const a = ob.a, c = Math.cos(a), s = Math.sin(a);
      const ou = ob.x * c + ob.y * s, ov = -ob.x * s + ob.y * c;
      tryFrame(o.angle || 0, [ou - ob.hx, ou + ob.hx], [ov - ob.hy, ov + ob.hy], 'item');
    }
    return { x: r2(x), y: r2(y), snapped: hits };
  }

  // Group tools. Each takes a list of items and returns { id: {x, y, angle?} } changes.
  function centroid(items) {
    const n = items.length || 1;
    return [items.reduce((s, i) => s + i.x, 0) / n, items.reduce((s, i) => s + i.y, 0) / n];
  }
  function rotateGroup(items, degrees) {
    const [cx, cy] = centroid(items), a = rad(degrees), c = Math.cos(a), s = Math.sin(a);
    const out = {};
    for (const it of items) {
      const dx = it.x - cx, dy = it.y - cy;
      out[it.id] = { x: r2(cx + dx * c - dy * s), y: r2(cy + dx * s + dy * c), angle: angle360((it.angle || 0) + degrees) };
    }
    return out;
  }
  function align(items, how) {
    const out = {};
    if (items.length < 2) return out;
    const xs = items.map((i) => i.x), ys = items.map((i) => i.y);
    const target = { left: Math.min(...xs), right: Math.max(...xs), bottom: Math.min(...ys), top: Math.max(...ys),
      centre_x: (Math.min(...xs) + Math.max(...xs)) / 2, centre_y: (Math.min(...ys) + Math.max(...ys)) / 2 }[how];
    const axis = (how === 'left' || how === 'right' || how === 'centre_x') ? 'x' : 'y';
    for (const it of items) out[it.id] = axis === 'x' ? { x: r2(target), y: it.y } : { x: it.x, y: r2(target) };
    return out;
  }
  // Even spacing between the two outermost items, along x or y.
  function distribute(items, axis) {
    const out = {};
    if (items.length < 3) return out;
    const sorted = items.slice().sort((a, b) => a[axis] - b[axis]);
    const first = sorted[0][axis], step = (sorted[sorted.length - 1][axis] - first) / (sorted.length - 1);
    sorted.forEach((it, i) => { out[it.id] = axis === 'x' ? { x: r2(first + step * i), y: it.y } : { x: it.x, y: r2(first + step * i) }; });
    return out;
  }
  // A row of `count` copies of one item, `gap` metres apart, along the item's own width.
  function series(it, def, count, gap) {
    const d = def || UNKNOWN, a = rad(it.angle || 0);
    const pitch = (d.max[0] - d.min[0]) + (gap || 0);
    const out = [];
    for (let i = 1; i <= count; i++) out.push({ model: it.model, x: r2(it.x + Math.cos(a) * pitch * i), y: r2(it.y + Math.sin(a) * pitch * i), z: it.z, angle: it.angle, flags: it.flags });
    return out;
  }

  // ---- catalogue (the same rows as core/vcl_furniture_data.luau) --------------------------------------------
  function parseRow(row) {
    const p = row.split('|');
    if (p.length !== 6) return null;
    const nums = (t) => { const m = /^(-?\d+),(-?\d+),(-?\d+)$/.exec(t); return m ? [m[1] / 100, m[2] / 100, m[3] / 100] : null; };
    const min = nums(p[3]), max = nums(p[4]);
    if (!min || !max) return null;
    const models = (p[1] === '' || !p[0].includes('*')) ? [p[0].replace(/\*/g, '')] : [...p[1]].map((l) => p[0].replace(/\*/g, l));
    return { pattern: p[0], name: p[2], min, max, confirmed: p[5] === 'g', models };
  }
  function Catalog(data) {
    const byModel = new Map(), entries = [];
    const cats = (data && data.categories || []).map((c) => ({
      id: c.id, name: c.name,
      subs: c.subs.map((s) => {
        const list = [];
        for (const row of s.items) {
          const e = parseRow(row);
          if (!e) continue;
          e.cat = c.id; e.sub = s.id; e.catName = c.name; e.subName = s.name;
          e.words = (e.name + ' ' + e.pattern + ' ' + c.name + ' ' + s.name).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
          list.push(e); entries.push(e);
          for (const m of e.models) if (!byModel.has(m)) byModel.set(m, e);
        }
        return { id: s.id, name: s.name, entries: list };
      }),
    }));
    const plain = (t) => t.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim();
    return {
      categories: cats, entries,
      def(model) { return byModel.get(model) || null; },
      label(model) { const e = byModel.get(model); return e ? e.name : model; },
      // Every word must match; "a|b" matches either. At most `cap` results.
      search(text, cap) {
        const groups = plain(text || '').split(/\s+/).filter(Boolean).map((w) => w.split('|').filter(Boolean));
        if (groups.length === 0) return [];
        const out = [];
        for (const e of entries) {
          if (groups.every((alts) => alts.some((w) => e.words.includes(w)))) { out.push(e); if (out.length >= (cap || 200)) break; }
        }
        return out;
      },
    };
  }

  // ---- history: snapshots of the items, cheap at this size (400 items at most) ---------------------------
  function History(limit) {
    const undo = [], redo = [], max = limit || 100;
    return {
      push(items) { undo.push(JSON.stringify(items)); if (undo.length > max) undo.shift(); redo.length = 0; },
      undo(current) { if (!undo.length) return null; redo.push(JSON.stringify(current)); return JSON.parse(undo.pop()); },
      redo(current) { if (!redo.length) return null; undo.push(JSON.stringify(current)); return JSON.parse(redo.pop()); },
      canUndo() { return undo.length > 0; }, canRedo() { return redo.length > 0; },
      clear() { undo.length = 0; redo.length = 0; },
    };
  }

  // ---- compositions: a group of items around its own origin, reusable in any home ------------------------
  function makeComposition(name, items) {
    const [cx, cy] = centroid(items);
    const z0 = Math.min(...items.map((i) => i.z));
    return { format: 'vcl-composition', version: 1, name: String(name || 'Composition'),
      items: items.map((i) => ({ model: i.model, x: r2(i.x - cx), y: r2(i.y - cy), z: r2(i.z - z0), angle: angle360(i.angle || 0), flags: (i.flags | 0) & 63 })) };
  }
  function checkComposition(c) {
    return !!c && c.format === 'vcl-composition' && c.version === 1 && Array.isArray(c.items) && c.items.length > 0 && c.items.length <= MAX_ITEMS
      && c.items.every((i) => i && typeof i.model === 'string' && /^[A-Za-z0-9_]{1,80}$/.test(i.model) && num(i.x) && num(i.y) && num(i.z) && num(i.angle));
  }
  // The items a composition gives when put at (x, y, z) and turned by `degrees`.
  function placeComposition(c, x, y, z, degrees) {
    const a = rad(degrees || 0), co = Math.cos(a), si = Math.sin(a);
    return c.items.map((i) => ({ model: i.model, x: r2(x + i.x * co - i.y * si), y: r2(y + i.x * si + i.y * co), z: r2(z + i.z),
      angle: angle360(i.angle + (degrees || 0)), flags: i.flags || 0 }));
  }

  // Ready-made sets: one room of a furnished plan (see Plans), as a composition to put in any home. They are the very
  // rooms that were built and looked at in the game on 26 Dec 2026: [room, name, plan, places of its items in the plan].
  // SPDX-SnippetBegin
  // SPDX-SnippetCopyrightText: 2026 is2baad
  // SPDX-License-Identifier: CC0-1.0
  const SETS = [
    ['Living room', 'Signature', 'signature', [28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43]],
    ['Living room', 'Coastal', 'two_bed', [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]],
    ['Living room', 'Modern', 'one_bed', [13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23]],
    ['Living room', 'Penthouse', 'penthouse', [19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30]],
    ['Living room', 'Student', 'studio', [5, 6, 7, 8]],
    ['Living room', 'Family', 'family', [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]],
    ['Living room', 'Loft', 'loft', [18, 19, 20, 21, 22, 23, 24, 25, 26, 27]],
    ['Dining', 'Signature', 'signature', [17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27]],
    ['Dining', 'Coastal', 'two_bed', [20, 21, 22, 23, 24, 25]],
    ['Dining', 'Modern', 'one_bed', [8, 9, 10, 11, 12]],
    ['Dining', 'Penthouse', 'penthouse', [2, 3, 4, 5, 6, 7, 8, 9]],
    ['Dining', 'Family', 'family', [12, 13, 14, 15, 16, 17]],
    ['Dining', 'Loft', 'loft', [28, 29, 30, 31, 32, 33, 34]],
    ['Kitchen', 'Signature', 'signature', [7, 8, 9, 10, 11, 12, 13, 14, 15, 16]],
    ['Kitchen', 'Coastal', 'two_bed', [17, 18, 19]],
    ['Kitchen', 'Modern', 'one_bed', [4, 5, 6, 7]],
    ['Kitchen', 'Penthouse', 'penthouse', [10, 11, 12, 13, 14, 15, 16, 17, 18]],
    ['Kitchen', 'Student', 'studio', [14, 15, 16]],
    ['Kitchen', 'Family', 'family', [18, 19, 20, 21]],
    ['Kitchen', 'Loft', 'loft', [0, 1, 2, 3, 4, 5, 6, 7]],
    ['Bedroom', 'Signature', 'signature', [44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54]],
    ['Bedroom', 'Coastal', 'two_bed', [26, 27, 28, 29, 30, 31, 32, 33, 34]],
    ['Bedroom', 'Coastal, second', 'two_bed', [35, 36, 37, 38, 39, 40, 41, 42]],
    ['Bedroom', 'Modern', 'one_bed', [24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34]],
    ['Bedroom', 'Penthouse', 'penthouse', [31, 32, 33, 34, 35, 36, 37, 38]],
    ['Bedroom', 'Student', 'studio', [0, 1, 2, 3, 4]],
    ['Bedroom', 'Hotel', 'hotel', [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]],
    ['Bedroom', 'Family', 'family', [22, 23, 24, 25, 26, 27, 28, 29, 30]],
    ['Bedroom', 'Family, children', 'family', [31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41]],
    ['Bedroom', 'Family, single', 'family', [48, 49, 50, 51, 52, 53, 54, 55]],
    ['Bedroom', 'Loft', 'loft', [35, 36, 37, 38, 39]],
    ['Bathroom', 'Signature', 'signature', [55, 56, 57, 58, 59, 60, 61, 62, 63]],
    ['Bathroom', 'Coastal', 'two_bed', [43, 44, 45, 46, 47, 48]],
    ['Bathroom', 'Modern', 'one_bed', [35, 36, 37, 38, 39, 40, 41]],
    ['Bathroom', 'Penthouse', 'penthouse', [39, 40, 41, 42, 43]],
    ['Bathroom', 'Student', 'studio', [17, 18, 19, 20, 21, 22, 23]],
    ['Bathroom', 'Hotel', 'hotel', [17, 18, 19, 20, 21, 22]],
    ['Bathroom', 'Family', 'family', [42, 43, 44, 45, 46, 47]],
    ['Bathroom', 'Loft', 'loft', [40, 41, 42, 43, 44, 45]],
    ['Office', 'Signature', 'signature', [64, 65, 66, 67, 68, 69, 70]],
    ['Office', 'Penthouse', 'penthouse', [46, 47, 48, 49, 50]],
    ['Office', 'Student', 'studio', [9, 10, 11, 12, 13]],
    ['Office', 'Hotel', 'hotel', [2, 3, 4, 5]],
    ['Office', 'Loft', 'loft', [12, 13, 14, 15, 16, 17]],
  ];
  // SPDX-SnippetEnd
  const Sets = {
    rooms() { return SETS.map((q) => q[0]).filter((r, i, all) => all.indexOf(r) === i); },
    list(room) { return SETS.map((q, i) => ({ index: i, room: q[0], name: q[1], count: q[3].length })).filter((q) => !room || q.room === room); },
    make(index) {
      const q = SETS[index];
      if (!q) return null;
      const items = expand(Plans.make(q[2], '', true, 'detailed')).items;
      return makeComposition(q[0] + ', ' + q[1], q[3].map((i) => items[i]));
    }
  };

  // Everything that would be wrong in the game: outside the home, cutting into another piece, over the limit.
  // ---- circulation: can a person walk from the entrance to every part of the floor? ------------------------
  // The floor is cut into cells; a cell is blocked by a partition run or by furniture standing between 0.25 and
  // 1.8 m above the floor (a rug or a ceiling lamp blocks nothing). A person is a disc: a cell can be stood on
  // when everything within that radius is free and inside the home. From the entrance the reachable cells are
  // filled; what is left over is listed as islands. Offline geometry only: it says nothing of the game's own
  // collision.
  // opts: { entry: [x, y] (default: the entrance of the project, else the home's origin), radius 0.3, cell 0.1, min 0.5 m2 }
  const WALK = { RADIUS: 0.3, CELL: 0.1, LOW: 0.25, HIGH: 1.8, MIN_AREA: 0.5, MAX_CELLS: 600000 };
  function walk(doc, floor, defOf, opts) {
    const o = opts || {};
    const f = floor || doc.floors[0] || { z: 0, height: 2.8 };
    const zones = doc.zones.filter((z) => z.kind !== 'exterior' && f.z >= z.zmin - 0.5 && f.z < z.zmax);
    const none = { ok: true, cell: 0, area: 0, reached: 0, share: 1, islands: [], entry: null, entryBlocked: false };
    if (!zones.length) return none;
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const z of zones) {
      const r = Math.hypot(z.hx, z.hy);
      x0 = Math.min(x0, z.x - r); x1 = Math.max(x1, z.x + r); y0 = Math.min(y0, z.y - r); y1 = Math.max(y1, z.y + r);
    }
    let cell = o.cell || WALK.CELL;
    while (((x1 - x0) / cell) * ((y1 - y0) / cell) > WALK.MAX_CELLS) cell *= 2;
    const nx = Math.max(1, Math.ceil((x1 - x0) / cell)), ny = Math.max(1, Math.ceil((y1 - y0) / cell));
    const free = new Uint8Array(nx * ny);
    const mid = f.z + 0.5;
    for (let j = 0; j < ny; j++) {
      const y = y0 + (j + 0.5) * cell;
      for (let i = 0; i < nx; i++) {
        const x = x0 + (i + 0.5) * cell;
        for (const z of zones) { if (inside(z, x, y, mid, 0)) { free[j * nx + i] = 1; break; } }
      }
    }
    // a turned rectangle (centre, half sizes, angle) blocks the cells whose centre it covers
    const block = (cx, cy, hx, hy, a) => {
      const c = Math.cos(a), s = Math.sin(a), r = Math.hypot(hx, hy);
      const i0 = Math.max(0, Math.floor((cx - r - x0) / cell)), i1 = Math.min(nx - 1, Math.ceil((cx + r - x0) / cell));
      const j0 = Math.max(0, Math.floor((cy - r - y0) / cell)), j1 = Math.min(ny - 1, Math.ceil((cy + r - y0) / cell));
      for (let j = j0; j <= j1; j++) {
        const dy = y0 + (j + 0.5) * cell - cy;
        for (let i = i0; i <= i1; i++) {
          const dx = x0 + (i + 0.5) * cell - cx;
          if (Math.abs(dx * c + dy * s) <= hx && Math.abs(-dx * s + dy * c) <= hy) free[j * nx + i] = 0;
        }
      }
    };
    for (const it of doc.items) {
      if ((it.flags | 0) & FLAG.GHOST) continue;
      const b = footprint(defOf ? defOf(it.model) : null, it);
      if (b.zmax <= f.z + WALK.LOW || b.zmin >= f.z + WALK.HIGH) continue;
      block(b.x, b.y, b.hx, b.hy, b.a);
    }
    const room = roomOf(doc);
    for (const w of (doc.walls || [])) {
      if (!((w.z || 0) >= f.z - 0.3 && (w.z || 0) < f.z + (f.height || 2.8) - 0.3)) continue;
      const L = wallLength(w);
      if (!(L > 0)) continue;
      const ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, a = Math.atan2(uy, ux), built = wallBuilt(w, room);
      for (const run of built.runs) {                              // what the game builds, not only what was asked
        const m = (run[0] + run[1]) / 2;
        // a thin partition may fall between two rows of cells: it takes at least one, or a closed room would look open
        block(w.x1 + ux * m, w.y1 + uy * m, (run[1] - run[0]) / 2, Math.max(built.thick / 2, cell * 0.51), a);
      }
    }
    // where a disc of the walker's radius fits
    const rad0 = o.radius === undefined ? WALK.RADIUS : o.radius, k = Math.ceil(rad0 / cell);
    const offs = [];
    for (let dj = -k; dj <= k; dj++) for (let di = -k; di <= k; di++) if (Math.hypot(di, dj) * cell <= rad0 + 1e-9) offs.push([di, dj]);
    const can = new Uint8Array(nx * ny);
    let area = 0;
    for (let j = 0; j < ny; j++) {
      for (let i = 0; i < nx; i++) {
        if (!free[j * nx + i]) continue;
        let ok = 1;
        for (const d of offs) {
          const a = i + d[0], b = j + d[1];
          if (a < 0 || b < 0 || a >= nx || b >= ny || !free[b * nx + a]) { ok = 0; break; }
        }
        if (ok) { can[j * nx + i] = 1; area++; }
      }
    }
    const fill = (start, mark) => {
      const stack = [start];
      let n = 0, sx = 0, sy = 0;
      can[start] = mark;
      while (stack.length) {
        const at = stack.pop(), i = at % nx, j = (at - i) / nx;
        n++; sx += i; sy += j;
        if (i > 0 && can[at - 1] === 1) { can[at - 1] = mark; stack.push(at - 1); }
        if (i < nx - 1 && can[at + 1] === 1) { can[at + 1] = mark; stack.push(at + 1); }
        if (j > 0 && can[at - nx] === 1) { can[at - nx] = mark; stack.push(at - nx); }
        if (j < ny - 1 && can[at + nx] === 1) { can[at + nx] = mark; stack.push(at + nx); }
      }
      return { n, x: x0 + (sx / n + 0.5) * cell, y: y0 + (sy / n + 0.5) * cell };
    };
    // the entrance: the nearest place to stand within 1.2 m of it, else it is blocked
    const entry = Array.isArray(o.entry) ? o.entry : doc.entry || [0, 0];
    let start = -1, best = 1.2 * 1.2;
    const ei = (entry[0] - x0) / cell - 0.5, ej = (entry[1] - y0) / cell - 0.5, span = Math.ceil(1.2 / cell);
    for (let j = Math.max(0, Math.floor(ej) - span); j <= Math.min(ny - 1, Math.ceil(ej) + span); j++) {
      for (let i = Math.max(0, Math.floor(ei) - span); i <= Math.min(nx - 1, Math.ceil(ei) + span); i++) {
        if (!can[j * nx + i]) continue;
        const d = ((i - ei) * cell) ** 2 + ((j - ej) * cell) ** 2;
        if (d < best) { best = d; start = j * nx + i; }
      }
    }
    const m2 = cell * cell;
    const min = o.min === undefined ? WALK.MIN_AREA : o.min;
    const reached = start >= 0 ? fill(start, 2).n : 0;
    // an opening of a partition nobody can stand in (furniture in it, or too narrow)
    const blocked = [];
    if (start >= 0) {
      (doc.walls || []).forEach((w, wi) => {
        if (!((w.z || 0) >= f.z - 0.3 && (w.z || 0) < f.z + (f.height || 2.8) - 0.3)) return;
        const L = wallLength(w);
        if (!(L > 0)) return;
        for (const op of (w.openings || [])) {
          const m = op.at + op.width / 2, x = w.x1 + (w.x2 - w.x1) / L * m, y = w.y1 + (w.y2 - w.y1) / L * m;
          const i = Math.floor((x - x0) / cell), j = Math.floor((y - y0) / cell);
          let through = false;
          for (let b = j - 1; b <= j + 1 && !through; b++) for (let a = i - 1; a <= i + 1; a++) {
            if (a >= 0 && b >= 0 && a < nx && b < ny && can[b * nx + a] === 2) { through = true; break; }
          }
          if (!through) blocked.push({ wall: wi, x: r2(x), y: r2(y) });
        }
      });
    }
    const islands = [];
    for (let at = 0; at < can.length; at++) {
      if (can[at] !== 1) continue;
      const g = fill(at, 3);
      if (g.n * m2 >= min) islands.push({ area: r2(g.n * m2), x: r2(g.x), y: r2(g.y) });
    }
    islands.sort((a, b) => b.area - a.area);
    const entryBlocked = start < 0 && area > 0;
    // cut off for a person, yet joined for a thinner disc: it is a passage that is too narrow, not a closed room
    let narrow = false;
    if (islands.length && !entryBlocked && !o.thin && rad0 > 0.15) {
      narrow = walk(doc, f, defOf, Object.assign({}, o, { radius: 0.12, thin: true })).islands.length < islands.length;
    }
    return { ok: !entryBlocked && islands.length === 0, cell, area: r2(area * m2), reached: r2(reached * m2),
      share: area ? reached / area : 1, islands, entry: [entry[0], entry[1]], entryBlocked, blocked, narrow };
  }

  // ---- a free plan as a home at a door (the game's "remote" method, core/vcl_remote.luau) --------------------
  // The game builds such a home as one rectangular room, 3 to 25 m each way on the half metre, 3.15 m high (2.78 m finished); its
  // frame stands at the middle of the front wall, one metre above the floor. A free plan has the same axes with
  // its floor at 0: the room is the plan's rectangle rounded up, and every height goes down by one metre.
  // Returns { ok, project (for the property `target`), w, d, size ("<w cm>x<d cm>") } or { ok: false, code }.
  const REMOTE = { MIN: 3, MAX: 25, STEP: 0.5, STAND: 1, HEIGHT: 3.15, SKIN: 0.1, MARGIN: 0.3 };
  function toRemote(project, target, name) {
    const res = check(project);
    if (!res.ok) return res;
    const doc = expand(project);
    const zs = doc.zones.filter((z) => z.kind !== 'exterior');
    if (zs.length !== 1 || doc.floors.length !== 1) return { ok: false, code: 'not_simple' };
    const z = zs[0];
    if (Math.abs(z.angle || 0) > 0.01 || Math.abs(z.x) > 0.011 || Math.abs(z.y - z.hy) > 0.011) return { ok: false, code: 'not_simple' };
    const up = (v) => Math.ceil(v / REMOTE.STEP - 1e-6) * REMOTE.STEP;
    const w = up(z.hx * 2), d = up(z.hy * 2);
    if (w < REMOTE.MIN || d < REMOTE.MIN) return { ok: false, code: 'too_small' };
    if (w > REMOTE.MAX || d > REMOTE.MAX) return { ok: false, code: 'too_large' };
    const down = (doc.floors[0].z || 0) + REMOTE.STAND;
    const height = roomHeight(doc.finish, REMOTE.HEIGHT);
    const out = expand(blank(target, name || doc.property.name, w, d, height));
    out.zones = [{ kind: 'interior', x: 0, y: r2(d / 2), hx: r2(w / 2 + REMOTE.SKIN), hy: r2(d / 2 + REMOTE.SKIN), angle: 0,
      zmin: r2(-REMOTE.STAND - REMOTE.MARGIN), zmax: r2(-REMOTE.STAND + height + REMOTE.MARGIN) }];
    out.floors = [{ name: 'Level 1', z: -REMOTE.STAND, height }];
    out.items = doc.items.map((it) => Object.assign({}, it, { z: r2(it.z - down) }));
    out.walls = (doc.walls || []).map((wl) => Object.assign({}, wl, { z: r2((wl.z || 0) - down), openings: (wl.openings || []).map((o) => Object.assign({}, o)) }));
    out.wallsKnown = true;
    out.finish = finishOf(doc.finish);                              // the entrance is the door of the game: not kept
    out.names = (doc.names || []).map((n) => Object.assign({}, n, { z: r2(n.z - down) }));
    return { ok: true, project: pack(out), w, d, size: Math.round(w * 100) + 'x' + Math.round(d * 100) };
  }

  // How high a room is, as vcl_finishes counts it: finished walls or a finished ceiling bring it down to 2.78 m.
  function roomHeight(finish, bare) { return finish && (finish.walls || finish.ceiling || finish.windows) ? FINISHED.HEIGHT : bare; }
  // The room of our own a document stands for, { w, d } as the game's vcl_shell measures it (x from -w/2 to w/2, y from
  // 0 to d), or null when it is another kind of home. A free plan counts at the size the game would build (toRemote).
  // Only there does the game give a finish to the room, and let finished partitions end inside the outer walls.
  function roomOf(doc) {
    if (doc.parking || doc.villa) return null;                             // a garage is not a room of a home: no finish, no front door
    const zs = doc.zones.filter((z) => z.kind !== 'exterior'), z = zs[0];
    if (zs.length !== 1 || doc.floors.length !== 1 || Math.abs(z.angle || 0) > 0.01 || Math.abs(z.x) > 0.011) return null;
    if (Math.abs(z.hy - z.y - REMOTE.SKIN) <= 0.011 && Math.abs(doc.floors[0].z + REMOTE.STAND) <= 0.011) return { w: r2(2 * (z.hx - REMOTE.SKIN)), d: r2(2 * (z.hy - REMOTE.SKIN)) };
    if (Math.abs(z.y - z.hy) > 0.011) return null;
    const up = (v) => Math.ceil(v / REMOTE.STEP - 1e-6) * REMOTE.STEP;
    return { w: up(z.hx * 2), d: up(z.hy * 2) };
  }

  // ---- ready-made plans: free plans with their partitions, to start from and change at will ----------------
  // Sizes in metres; the entrance is at the origin, in the middle of the front wall. One level only: a plan
  // with storeys or stairs cannot be made real yet, so none is offered. Walls: [x1, y1, x2, y2, openings...];
  // styles: the finish of each partition; finish: that of the home, its windows included; doors: [wall, opening, model,
  // hinge, swing, open], as in a project.
  // SPDX-SnippetBegin
  // SPDX-SnippetCopyrightText: 2026 is2baad
  // SPDX-License-Identifier: CC0-1.0
  const PLANS = [
    { id: 'signature', name: 'VCL Signature Apartment', w: 11.5, d: 8.5, styles: 'hjijjih', doors: [[2,1,'dark_tall','left','in',0],[3,1,'dark_tall','left','in',0],[4,1,'dark_tall','left','in',0]],
      finish: { walls: 'white', floor: 'travertine', ceiling: 'white', light: 'warm' }, walls: [[-0.7, 0, -0.7, 3.28], [-3.3, 3.3, -0.62, 3.3, 0, 1.1], [-3.3, 0, -3.3, 4.53, 3.33, 1.2], [-5.75, 4.55, -1.53, 4.55, 3, 1.22], [-1.55, 4.53, -1.55, 8.5], [0.75, 1.54, 2.76, 1.54], [2.67, 0, 2.67, 1.52]] },
    { id: 'studio', name: 'Student studio', w: 5, d: 6, styles: 'h', doors: [[1,1,'wide','right','out',0]],
      finish: { walls: 'sage', floor: 'concrete', ceiling: 'white', light: 'neutral', windows: 'l1.60wc' }, walls: [[-2.5, 4.17, 2.5, 4.17, 2.45, 1]] },
    { id: 'hotel', name: 'Hotel room', w: 4.5, d: 7, styles: 'i', doors: [[1,1,'dark_tall','left','both',0]],
      finish: { walls: 'white_stone', floor: 'travertine', ceiling: 'white', light: 'warm' }, walls: [[-2.25, 5.23, 2.25, 5.23, 3.38, 1.12]] },
    { id: 'one_bed', name: 'One-bedroom apartment', w: 8, d: 7, styles: 'hiji', doors: [[2,1,'dark_tall','right','both',0],[3,1,'slim','left','both',0]],
      finish: { walls: 'white_stone', floor: 'oak', ceiling: 'white', light: 'warm', windows: 'b1.98wn' }, walls: [[-4, 2.5, 0, 2.5], [0, 2.58, 0, 7, 0, 1.2], [-1, 0, -1, 2.42, 1.5, 0.92], [-4, 1.77, -2.5, 1.77]] },
    { id: 'two_bed', name: 'Two-bedroom apartment', w: 10, d: 8, styles: 'hkkii', doors: [[1,1,'wide','right','both',0],[2,1,'dark_tall','right','in',0],[3,1,'dark_tall','right','out',0],[4,1,'dark_tall','right','out',0]],
      finish: { walls: 'blue', floor: 'travertine', ceiling: 'white', light: 'neutral' }, walls: [[-5, 3.8, 5, 3.8, 4.33, 1.34], [-1.3, 3.8, -1.3, 8, 0, 1.2], [1.3, 3.8, 1.3, 8, 0, 1.2], [-1.3, 5.06, 1.3, 5.06, 1.5, 1.1], [0.5, 6.5, 0.5, 8]] },
    { id: 'family', name: 'Family apartment', w: 12, d: 9, styles: 'ihhh', doors: [[1,1,'dark_tall','left','both',0],[1,2,'dark_tall','right','both',0],[1,3,'dark_tall','right','both',0],[1,4,'dark_tall','right','both',0]],
      finish: { walls: 'white', floor: 'marble', ceiling: 'white', light: 'miami', windows: 'l1.95wc;l6.98wn;r1.70wn' }, walls: [[-6, 3.5, 6, 3.5, 1.7, 1.2, 4.4, 1.2, 8.1, 1.1, 10.8, 1.2], [-2, 3.52, -2, 9], [2, 3.52, 2, 9], [3.93, 3.52, 3.93, 9]] },
    { id: 'loft', name: 'Industrial loft', w: 12, d: 8, styles: 'jjmm', doors: [[3,1,'dark_tall','right','in',0]],
      finish: { walls: 'white_granite', floor: 'concrete', ceiling: 'white', light: 'neutral', windows: 'b0.75bn;b-4.30wc;r4.70wc' }, walls: [[3, 4.5, 4.5, 4.5], [3, 4.48, 3, 8], [4.2, 0, 4.2, 3.2, 2.1, 1.1], [4.18, 3.22, 6, 3.22]] },
    { id: 'penthouse', name: 'Penthouse', w: 14, d: 10, styles: 'ihhmll', doors: [[1,1,'dark_tall','left','in',0],[1,2,'dark_tall','right','out',0],[2,1,'wide','right','out',0],[5,1,'dark_tall','right','out',0]],
      finish: { walls: 'white_granite', floor: 'marble', ceiling: 'white', light: 'luxury' }, walls: [[-7, 5, 1, 5, 1.7, 1.2, 5.3, 1.2], [-3, 5.02, -3, 10, 1.76, 1], [-3, 6.45, 1, 6.45], [1, 4.98, 1, 10], [-2.9, 0, -2.9, 3.5, 2.3, 1.2], [-7, 3.5, -2.85, 3.5]] },
    // The homes with windows and inner doors.
    { id: 'signature2', name: 'VCL Signature II, Peacock Bay', w: 11.5, d: 8.5, styles: 'lhijjhh', doors: [[4,1,'dark_tall','right','in',0],[3,1,'dark_tall','left','out',0]],
      finish: { walls: 'white', floor: 'marble', ceiling: 'white', light: 'luxury', windows: 'b2.75g2n;r7.00g1n;l6.50wc;l1.60wr' }, walls: [[-0.7, 0, -0.7, 3.28], [-3.3, 3.3, -0.62, 3.3, 0, 1], [-3.3, 0, -3.3, 4.53, 3.33, 1.2], [-5.75, 4.55, -1.53, 4.55, 3, 1.22], [-1.55, 4.53, -1.55, 8.5], [0.75, 1.54, 2.76, 1.54], [2.67, 0, 2.67, 1.52]] },
    { id: 'coral', name: 'Coral Penthouse', w: 13, d: 9, styles: 'hmhk', doors: [[1,1,'modern','right','in',0],[3,1,'bath','left','out',0]],
      finish: { walls: 'white', floor: 'marble', ceiling: 'white', light: 'miami', windows: 'b3.50g2n;r7.50g1n;l6.90wv;l1.60wr' }, walls: [[-6.5, 4.6, -1.5, 4.6, 3.8, 1.2], [-1.5, 4.58, -1.5, 9], [-3.3, 0, -3.3, 4.6, 3.4, 1.2], [1.1, 0, 1.1, 2.7]] },
    { id: 'ocean', name: 'Ocean Drive Loft', w: 10, d: 8, styles: 'iilk', doors: [[2,1,'glass','left','out',0],[3,1,'dark_tall','left','out',0]],
      finish: { walls: 'sage', floor: 'concrete', ceiling: 'white', light: 'cozy', windows: 'b-1.80bn;b3.30wc;l1.55wr;l5.20wv' }, walls: [[-5, 3.2, -1.55, 3.2], [-1.55, 0, -1.55, 3.22, 2.02, 1.2], [1.6, 4.3, 5, 4.3, 0, 1.2], [1.6, 4.28, 1.6, 8]] },
    { id: 'havana', name: 'Little Havana Apartment', w: 9, d: 7.5, styles: 'jih', doors: [[1,1,'white','right','out',0],[3,1,'white','left','out',0]],
      finish: { walls: 'blue', floor: 'oak', ceiling: 'white', light: 'warm', windows: 'b2.18bn;l1.40wr;l5.40wc' }, walls: [[0, 2.88, 0, 7.5, 0, 1.2], [-4.5, 2.9, 0, 2.9], [-1.2, 0, -1.2, 2.9, 1.7, 1.2]] },
    { id: 'minimal', name: 'Minimal Studio', w: 6.5, d: 6, styles: 'ih', doors: [[2,1,'modern','left','out',0]],
      finish: { walls: 'white', floor: 'concrete', ceiling: 'white', light: 'minimal', windows: 'b0.00g2n;l1.20wr' }, walls: [[-3.25, 2.7, -0.9, 2.7], [-0.9, 0, -0.9, 2.72, 1.52, 1.2]] },
    { id: 'ocean_penthouse', name: 'Ocean Drive Penthouse', w: 13, d: 10, styles: 'khhk', doors: [[2,1,'dark_tall','left','in',0],[2,2,'dark_tall','left','in',0],[2,3,'dark_tall','left','in',0],[4,1,'dark_tall','left','out',0]],
      finish: { walls: 'white', floor: 'marble', ceiling: 'white', light: 'minimal', windows: 'b2.25g2n;r3.60g1n;l1.65wc;l7.95wc' }, walls: [[-4.3, 3.35, -4.3, 5.85], [-2, 0, -2, 10, 0, 1.2, 3.47, 1.2, 8.8, 1.2], [-2, 3.35, -6.5, 3.35], [-2, 5.85, -6.5, 5.85, 3.3, 1.2]] },
    { id: 'coral_villa', name: 'Coral Bay Villa', w: 12, d: 9.5, styles: 'khk', doors: [[1,1,'dark_tall','left','in',0],[1,2,'dark_tall','left','in',0],[1,3,'dark_tall','left','in',0]],
      finish: { walls: 'white_oak', floor: 'marble', ceiling: 'white', light: 'miami', windows: 'l2.70bn;f-3.40bn;b-4.40wc;r7.60wc' }, walls: [[-6, 5.5, 6, 5.5, 0, 1.2, 4.1, 1.2, 6.8, 1.2], [-2, 5.5, -2, 9.5], [0.3, 5.5, 0.3, 9.5]] },
    { id: 'downtown_loft', name: 'Downtown Loft', w: 12, d: 9, styles: 'mjmm', doors: [[2,1,'dark_tall','left','in',0],[2,2,'bath','right','out',0],[2,3,'dark_tall','left','out',0],[4,1,'dark_tall','left','in',0]],
      finish: { walls: 'white_granite', floor: 'concrete', ceiling: 'white', light: 'cozy', windows: 'b-2.40g2n;r7.10wc;l4.50g1n;b4.40wc;f-2.70g1n' }, walls: [[4.1, 2.8, 4.1, 5.15], [1.2, 0, 1.2, 9, 0, 1.2, 2.92, 1.2, 7.8, 1.2], [1.2, 2.8, 6, 2.8], [1.2, 5.15, 6, 5.15, 3.6, 1.2]] },
    { id: 'starter', name: 'Starter Home', w: 6, d: 6, styles: 'ih', doors: [[2,1,'bath','left','in',0]],
      finish: { walls: 'white', floor: 'concrete', ceiling: 'white', light: 'warm', windows: 'l3.00wc;r4.20wc' }, walls: [[1, 3.1, 3, 3.1], [1, 0, 1, 3.12, 1.92, 1.2]] },
    { id: 'sunset', name: 'Sunset Residence', w: 13, d: 10.5, styles: 'hhhhh', doors: [[2,1,'dark_tall','left','out',0],[2,2,'dark_tall','left','in',0],[2,3,'dark_tall','left','in',0],[2,4,'dark_tall','left','in',0],[5,1,'dark_tall','left','in',0]],
      finish: { walls: 'sand', floor: 'concrete', ceiling: 'white', light: 'miami', windows: 'l3.00bn;f-4.70wc;r4.00wc;b-5.00wc;b-1.45wc;b4.10wc' }, walls: [[0, 8.3, 2.45, 8.3], [-6.5, 6, 6.5, 6, 0, 1.2, 3.37, 1.2, 6.62, 1.2, 11.8, 1.2], [-3.25, 6, -3.25, 10.5], [0, 6, 0, 10.5], [2.45, 6, 2.45, 10.5, 3.3, 1.2]] },
    // End of the homes with windows and inner doors.
  ];
  // Furniture of the furnished versions: [model, x, y, angle, height, level], on the floor without a height; level 1 or
  // 2: a small object of the standard or the detailed version only. Chosen among the
  // pieces seen in the game and placed by their real shapes; the tests check them with the real catalogue: nothing
  // outside, nothing cutting a wall or another piece, every part of the floor still reached from the entrance.
  const FURNITURE = {
    signature: [['prop_am_wardrobe_01a',1.72,0.01,180],['mint_coathooks_01a',1.35,1.51,0,1.65],['mint_coathooks_01a',2,1.51,0,1.65],['prop_am_bench_int_01a',-0.38,2.64,90],
      ['mint_wall_art_l_01h',-0.62,2.6,90,1.05],['mint_rug_runner_01a',0.18,2.2,90,0.01],['prop_am_vase_06a',-0.37,1.8,0],['prop_am_fridge_nb15b_hot1b_01a',5.75,0.47,270],
      ['prop_am_cooker_02a',5.75,1.47,270],['mint_kitchen_01a',5.75,3.3,270],['prop_am_cooker_hood_01a',5.75,1.36,270,1.75],['mint_counter_conv_01b',4.09,2.95,270],
      ['prop_am_chair_stool_46a',3.15,2.4,90],['prop_am_chair_stool_46a',3.15,2.97,90],['prop_am_chair_stool_46a',3.15,3.54,90],['prop_am_microwave_01a',5.61,2.3,270,0.9],
      ['prop_am_decor_bowl_shells_01a',3.77,3.45,0,0.9],['prop_am_table_09a',3.59,6.29,90],['prop_am_chair_modern_12a',2.89,5.52,90],['prop_am_chair_modern_12a',4.27,5.52,270],
      ['prop_am_chair_modern_12a',2.89,6.29,90],['prop_am_chair_modern_12a',4.27,6.29,270],['prop_am_chair_modern_12a',2.89,7.07,90],['prop_am_chair_modern_12a',4.27,7.07,270],
      ['prop_am_orn_tray_01a',3.58,6.29,0,0.75],['mint_art_canvas_05a',5.74,6.4,270,1.6],['mint_canvas_artisan_01a',4.47,8.49,0,1.65],['mint_canvas_artisan_01a',2.7,8.49,0,1.65],
      ['prop_am_sofa_38c_l',1.1,6.97,270],['mint_rug_03a',0.46,6.2,90],['prop_am_table_coffee_27b',0.13,6.1,0],['prop_am_table_coffee_27b',0.13,5.4,0],
      ['prop_am_table_console_10a',-1.19,5.71,90],['prop_am_table_console_10a',-1.19,7.3,90],['prop_am_tv_05a',-1.52,6.5,90,1.38],['prop_am_chair_modern_38a',0.3,4.42,180],
      ['prop_am_chair_modern_38a',1.25,4.42,180],['mint_sideboard_wood_01a',1.72,1.82,180],['mint_wallart_waves_01a',1.95,1.57,180,1.97],['prop_am_light_table_02a',1.09,1.84,0,0.9],
      ['prop_am_orn_modern_05a',2.2,1.84,0,0.9],['prop_am_book_art_stack_01a',0.13,6.1,20,0.46],['prop_am_candles_05a',0.13,5.4,0,0.46],['prop_am_art_vase_01a',-1.1,8.25,0],
      ['prop_am_bed_queen_03a',-3.38,8.5,0],['mint_dd_curtain_01b',-3.37,8.5,0],['mint_table_side_marble_01a',-4.61,8.09,0],['mint_table_side_marble_01a',-2.13,8.09,0],
      ['prop_am_light_table_club_shade_02a',-4.61,8.1,0,0.6],['prop_am_light_table_club_shade_02a',-2.13,8.1,0,0.6],['mint_wardrobe_wooden_01a',-5.44,5.45,90],['mint_wardrobe_wooden_01a',-5.44,7.11,90],
      ['prop_am_chair_stool_38a',-3.37,5.83,0],['mint_rug_fur_02a',-3.39,6.36,0,0.01],['mint_wall_art_01a',-3.55,4.58,180,1.55],['prop_am_bathtub_nm16_apt1b_01a',-4.76,1.01,180],
      ['mint_sink_unit_08a',-5.75,3.27,90],['mint_toilet_05a',-3.32,2.65,270],['mint_towel_rail_wall_03a',-3.32,1.55,270],['mint_bath_cabinet_02a',-5.75,2.75,90,1.6],
      ['mint_bath_cabinet_02a',-5.75,3.95,90,1.6],['mint_bathmat_01a',-3.85,2.25,45,0.01],['prop_am_towel_pile_3h_01a',-5.39,4.2,90,0.9],['prop_am_candles_05a',-5.45,3.71,0,0.9],
      ['mint_shelving_unit_02a',-2.05,0.01,180],['prop_am_desk_office_06a',-1.2,2.36,90],['prop_am_chair_office_06a',-1.76,2.36,90],['prop_am_light_table_task_swing_05a',-1,3.08,0,0.75],
      ['prop_am_book_art_stack_01a',-1,1.75,0,0.75],['mint_canvas_artisan_01a',-0.79,2.36,270,1.65],['mint_rug_18a',-2.1,2.1,0]],
    studio: [['prop_am_bed_twin_03a',-2.49,3.51,90],['prop_am_table_side_small_10a',-2.27,2.72,0],['prop_am_light_table_cordless_drum_01a',-2.24,2.72,0,0.45],['mint_wall_art_l_01h',-2.5,3.38,90,1.3],
      ['prop_am_wardrobe_01a',-1.74,0.01,180],['mint_rug_18a',-0.75,1.98,0],['prop_am_sofa_foam_01a_1s',-1.32,1.94,90],['prop_am_drawers_unit_01e',2.49,2.12,270],
      ['prop_am_tv_04a',2.19,2.12,270,0.8],['prop_am_desk_cheap_01a',2.49,3.4,270],['prop_am_chair_modern_05a',1.73,3.42,90],['prop_am_books_04a',2.3,3.76,270,0.75],
      ['prop_am_light_table_task_swing_05a',2.32,2.98,270,0.75],['mint_canvas_artisan_01a',2.5,3.4,270,1.75],['mint_office_kitchen_03a',1.19,0.01,180],['prop_am_fridge_04a',2.11,0.01,180],
      ['mint_coathooks_01a',-0.8,0,180,1.7],['mint_bath_01a',-2.485,5.13,90],['mint_sink_unit_01a',-0.35,6,0],['mint_bath_cabinet_02a',-0.35,6,0,1.6],
      ['mint_toilet_01b',0.55,6,0],['prop_am_shelf_bamboo_01a',2.49,5.1,270],['mint_towel_rail_wall_03a',1.35,6,0],['mint_bathmat_01a',-1.3,5.1,90,0.01]],
    hotel: [['prop_am_wardrobe_01a',-1.47,0.01,180],['prop_am_bedroom_mirror_01a',1.96,0.36,270],['prop_am_desk_office_14a',1.96,1.52,270],['prop_am_chair_modern_12a',1.38,1.52,90],
      ['prop_am_light_table_02a',1.97,2,0,0.75],['mint_canvas_artisan_01a',2.25,1.52,270,1.8],['mint_dd_curtain_01b',-2.25,3.42,90],['prop_am_bed_queen_nb13b_01a',-2.24,3.43,90],
      ['mint_wallart_waves_01a',-2.25,3.42,90,1.75],['mint_table_side_marble_01a',-1.84,2.25,0],['mint_table_side_marble_01a',-1.84,4.59,0],['prop_am_light_table_club_shade_02a',-1.84,2.25,0,0.6],
      ['prop_am_light_table_club_shade_02a',-1.84,4.59,0,0.6],['mint_rug_fur_02a',-0.86,3.4,90,0.01],['mint_sideboard_wood_01a',1.98,3.42,270],['prop_am_tv_04b',2.25,3.42,270,1.45],
      ['prop_am_vase_17a',2,2.72,0,0.9],['mint_bath_01a',-2.24,6.13,90],['mint_sink_03a',-0.35,7,0],['mint_bath_cabinet_02a',-0.35,7,0,1.6],
      ['mint_toilet_05a',0.95,7,0],['mint_towel_rail_wall_03a',-0.3,5.26,180],['mint_bathmat_01a',-1.05,6,90,0.01]],
    one_bed: [['prop_am_table_console_08a',-0.97,0.66,90],['prop_am_light_table_urn_07a',-0.78,0.42,0,0.75],['prop_am_vase_17a',-0.77,1,0,0.75],['mint_coathooks_01a',-0.98,0.9,90,1.75],
      ['mint_office_kitchen_05a',2.13,0.01,180],['prop_am_cooker_02a',3.69,0.01,180],['prop_am_cooker_hood_01a',3.58,0,180,1.7],['prop_am_fridge_04a',4,2.09,270],
      ['prop_am_table_wood_09a',1.66,2.42,0],['prop_am_chair_modern_12a',0.95,2.42,90],['prop_am_chair_modern_12a',2.37,2.42,270],['prop_am_chair_modern_12a',1.66,3.13,0],
      ['prop_am_orn_tray_01a',1.66,2.42,0,0.75],['prop_am_sofa_11a_3s',3.53,5.45,270],['mint_rug_02a',2.01,5.43,90,0.01],['prop_am_table_coffee_12a',1.87,5.45,0],
      ['prop_am_book_art_stack_01a',1.95,5.6,15,0.45],['prop_am_candles_05a',1.75,5.21,0,0.45],['prop_am_table_console_10a',0.35,5.45,90],['prop_am_tv_04b',0.03,5.45,90,1.2],
      ['prop_am_light_floor_lamp_04a',3.68,3.85,0],['mint_art_canvas_05a',3.99,5.45,270,1.7],['mint_dd_curtain_01a',1.98,7,0],['prop_am_art_vase_01a',0.35,6.55,0],
      ['mint_dd_curtain_01a',-4,4.4,90],['prop_am_bed_queen_nb13b_01a',-3.84,4.43,90],['mint_table_side_marble_01a',-3.58,3.24,0],['mint_table_side_marble_01a',-3.58,5.6,0],
      ['prop_am_light_table_club_shade_02a',-3.58,3.24,0,0.6],['prop_am_light_table_club_shade_02a',-3.58,5.6,0,0.6],['mint_wardrobe_wooden_01a',-0.86,6.69,0],['mint_wardrobe_wooden_01a',-2.52,6.69,0],
      ['mint_sideboard_wood_01a',-0.28,4.62,270],['prop_am_tv_04a',-0.29,4.62,270,0.9],['mint_rug_fur_02a',-2.36,4.4,90,0.01],['mint_bath_01a',-3.99,0.88,90],
      ['mint_sink_03a',-2.23,0,180],['mint_bath_cabinet_02a',-2.24,0,180,1.6],['mint_toilet_05a',-2.2,2.41,0],['mint_shelving_unit_01a',-3.99,2.11,90],
      ['mint_bathmat_01a',-2.72,1.15,90,0.01],['mint_towel_rail_wall_03a',-1.03,0.85,270]],
    two_bed: [['prop_am_sofa_20a_3s',-2.9,0.47,180],['mint_rug_02a',-2.87,1.59,0,0.01],['prop_am_chair_wicker_08a',-1.4,2,270],['prop_am_table_coffee_25a',-2.78,2,0],
      ['prop_am_sofa_20a_1s',-4.36,1.95,90],['prop_am_table_console_10a',-2.9,3.39,0],['prop_am_tv_04b',-2.9,3.71,0,1.25],['prop_am_light_floor_palm_lamp_01a',-4.47,0.41,0],
      ['prop_am_table_side_small_10a',-1.6,0.42,0],['prop_am_light_table_cordless_drum_01a',-1.6,0.42,0,0.45],['mint_wall_art_01a',-2.9,0,180,1.75],['mint_canvas_artisan_01a',-4.99,1.93,90,1.65],
      ['prop_am_decor_bowl_shells_01a',-2.86,2.02,0,0.45],['prop_am_table_console_08a',1.32,0.01,180],['prop_am_boat_decoration_01a',1.32,0.2,0,0.75],['mint_coathooks_01a',1.32,0,180,1.85],
      ['mint_canvas_artisan_01a',-0.55,5.03,0,1.6],['mint_kitchen_low_01a',4.99,1.88,270,1.2],['prop_am_cooker_01b',4.99,0.86,270],['prop_am_fridge_04a',4.99,3.09,270],
      ['prop_am_table_dining_26a',2.35,2,90],['prop_am_chair_wicker_02a',1.75,1.55,90],['prop_am_chair_wicker_02a',2.95,1.55,270],['prop_am_chair_wicker_02a',1.75,2.45,90],
      ['prop_am_chair_wicker_02a',2.95,2.45,270],['prop_am_vase_17a',2.35,2,0,0.75],['prop_am_bed_queen_02a',-3.1,8,0],['prop_am_drawers_unit_01a',-4.44,7.99,0],
      ['prop_am_drawers_unit_01a',-1.8,7.99,0],['prop_am_light_table_urn_07a',-4.44,7.73,0,0.6],['prop_am_light_table_urn_07a',-1.8,7.73,0,0.6],['mint_wallart_waves_01a',-3.12,8,0,1.95],
      ['prop_am_wardrobe_01a',-4.24,3.9,180],['mint_wall_art_01a',-4.99,6.18,90,1.65],['mint_rug_fur_02a',-3.14,5.91,0,0.01],['prop_am_bed_double_ornate_01c',3.13,8,0],
      ['prop_am_drawers_unit_01i',1.9,7.99,0],['prop_am_drawers_unit_01i',4.34,7.99,0],['prop_am_light_table_club_shade_02a',1.91,7.73,0,0.7],['prop_am_light_table_club_shade_02a',4.33,7.73,0,0.7],
      ['mint_wall_art_l_01h',3.12,8,0,1.3],['prop_am_wardrobe_01a',4.24,3.9,180],['mint_art_canvas_03a',4.99,6.22,270,1.7],['mint_bath_01a',-0.4,7.99,0],
      ['mint_toilet_05a',0.9,8,0],['mint_sink_03a',-1.27,5.89,90],['mint_bath_cabinet_02a',-1.27,5.88,90,1.6],['mint_bathmat_01a',-0.35,6.8,0,0.01],
      ['mint_towel_rail_wall_03a',1.27,6,270]],
    family: [['prop_am_sofa_11a_3s',-2.62,0.46,180],['mint_rug_03a',-2.75,1.54,0],['prop_am_table_coffee_05a',-2.62,1.9,0],['prop_am_decor_bowl_shells_01a',-2.62,1.9,0,0.55,2],
      ['prop_am_sofa_11a_1s',-5.15,1.95,90],['prop_am_shelves_wooden_04b',-5.22,0.01,180,0,2],['prop_am_light_floor_lamp_01a',-4.18,0.36,0],['prop_am_drawers_unit_01e',-2.35,3.47,0],
      ['prop_am_tv_04b',-2.35,3.47,0,1.3],['mint_art_canvas_05a',-2.62,0.01,180,1.7,2],['mint_coathooks_01a',-0.9,0,180,1.65,2],['prop_am_books_04a',-5.19,0.2,180,0.9,2],
      ['prop_am_table_dining_10b',1.75,1.65,90],['prop_am_chair_wood_15a',1.28,1.28,90],['prop_am_chair_wood_15a',2.22,1.28,270],['prop_am_chair_wood_15a',1.28,2.02,90],
      ['prop_am_chair_wood_15a',2.22,2.02,270],['prop_am_candles_05a',1.75,1.65,0,0.75,2],['mint_office_kitchen_05a',3.37,0.01,180],['prop_am_cooker_01b',4.72,0.01,180],
      ['prop_am_cooker_hood_01a',4.71,0,180,1.75],['prop_am_fridge_04a',5.52,0,180],['prop_am_bed_king_02a',-3.96,9,0],['prop_am_drawers_unit_01a',-5.65,8.99,0],
      ['prop_am_drawers_unit_01a',-2.41,8.99,0],['prop_am_light_table_urn_07a',-5.66,8.73,0,0.6],['prop_am_light_table_urn_07a',-2.4,8.73,0,0.6],['mint_wall_art_01a',-4,9,0,1.9,1],
      ['prop_am_wardrobe_01a',-5.99,4.75,90],['mint_rug_fur_02a',-4.02,6.91,0,0.01],['mint_dd_curtain_01a',-6,6.98,90],
      ['prop_am_bed_twin_02a',-1.23,9,0],['prop_am_bed_twin_02a',1.26,9,0],['prop_am_drawers_unit_01i',0,8.99,0],['prop_am_light_table_cordless_drum_01a',0,8.73,0,0.7],
      ['mint_wall_art_l_01h',1.89,6.9,270,1.2,2],['mint_rug_18a',0,6,0],['prop_am_wardrobe_01a',-1.91,5.3,90],['prop_am_desk_office_14a',1.63,4.75,270],
      ['prop_am_chair_modern_05a',1.14,4.75,90],['prop_am_books_04a',1.75,5.26,270,0.75,2],['mint_canvas_artisan_01a',1.91,4.75,270,1.75,2],['mint_bath_01a',2.97,8.99,0],
      ['mint_sink_unit_03a',3.85,5.95,270],['mint_bath_cabinet_02a',3.84,5.55,270,1.6],['mint_bath_cabinet_02a',3.84,6.35,270,1.6,2],['mint_toilet_01b',3.84,7.35,270],
      ['mint_bathmat_01a',2.75,7.8,0,0.01,2],['prop_am_bed_twin_03a',5.43,9,0],['prop_am_table_side_small_10a',4.62,8.75,0],
      ['prop_am_light_table_cordless_drum_01a',4.62,8.75,0,0.45],['prop_am_desk_cheap_01a',5.99,6.1,270],['prop_am_chair_modern_05a',5.21,6.1,90],['prop_am_light_table_task_swing_05a',5.82,5.65,270,0.75,2],
      ['mint_wardrobe_wooden_01a',4.32,4.43,90],['mint_wall_art_l_01h',6,7.8,270,1.2,2],
      ['prop_am_towel_pile_1h_01a',3.54,5.93,0,0.9,2],['prop_am_soap_bottle_01a',3.67,6.67,0,0.9,2],
      ['prop_am_tv_remote_01a',-2.85,1.95,20,0.558,2],['prop_am_cup_mug_01a',-2.25,1.8,30,0.55,2],['prop_am_kettle_01a',2.75,0.3,180,0.9,2],
      ['prop_am_laptop_02a',1.62,4.7,270,0.75,2],],
    loft: [['prop_am_fridge_04a',1.09,0.01,180],['prop_am_cooker_01b',1.82,0.01,180],['mint_office_kitchen_02a',3.17,0.02,180],['prop_am_cooker_hood_01a',1.81,0,180,1.75],
      ['mint_counter_conv_01b',2.2,1.73,180],['prop_am_chair_stool_50a',1.6,2.64,0],['prop_am_chair_stool_50a',2.2,2.64,0],['prop_am_chair_stool_50a',2.8,2.64,0],
      ['prop_am_table_console_06a',-1.45,0.27,180],['mint_coathooks_01a',-1.1,0,180,1.65],['mint_coathooks_01a',-1.8,0,180,1.65],['prop_am_orn_modern_05a',-1.85,0.27,0,0.8],
      ['prop_am_desk_office_06a',-4.3,0.42,180],['prop_am_chair_office_05a',-4.3,1.07,0],['prop_am_light_table_task_swing_05a',-5,0.3,90,0.75],['prop_am_books_04a',-3.69,0.2,180,0.75],
      ['mint_art_canvas_03a',-4.3,0,180,1.85],['prop_am_shelf_unit_02a',-5.98,2.3,90],['prop_am_table_console_10a',-5.66,5.2,90],['prop_am_tv_10a',-5.65,5.2,90,0.6],
      ['mint_rug_07a',-3.45,5.2,0,0.02],['prop_am_sofa_modern_01a',-1.91,5.2,270],['prop_am_table_coffee_13a',-3.7,5.2,0],['prop_am_book_art_stack_01a',-3.5,5,20,0.45],
      ['prop_am_candles_05a',-3.95,5.41,0,0.45],['prop_am_chair_arm_04b',-3.59,7.51,0],['prop_am_light_floor_lamp_01a',-1.85,7.45,0],['mint_dd_curtain_01b',0.75,8,0],
      ['prop_am_table_river_01a',0.75,5.75,90],['prop_am_chair_metal_02b',0.11,5.35,90],['prop_am_chair_metal_02b',1.39,5.35,270],['prop_am_chair_metal_02b',0.11,6.15,90],
      ['prop_am_chair_metal_02b',1.39,6.15,270],['prop_am_orn_tray_01a',0.75,5.75,0,0.75],['prop_am_shelf_unit_02a',2.95,6.6,270],['prop_am_bed_double_02a',6,7.09,270],
      ['prop_am_table_side_small_14a',5.74,5.91,0],['prop_am_light_table_cordless_drum_01a',5.74,5.91,0,0.45],['prop_am_wardrobe_01a',3.77,4.54,180],['mint_wall_art_l_01h',6,7.1,270,1.1],
      ['mint_bath_01a',5.11,0.01,180],['mint_toilet_05a',6,1.2,270],['mint_sink_03a',6,2.38,270],['mint_bath_cabinet_02a',6,2.38,270,1.6],
      ['mint_bathmat_01a',4.75,1.2,0,0.01],['mint_towel_rail_wall_03a',4.23,1.5,90]],
    penthouse: [['prop_am_art_sculpture_01a',-2.23,0.5,0],['prop_am_bench_int_01a',-2.59,1.5,90],['mint_table_marble_01a',0.7,3.05,0],
      ['prop_am_chair_bk04_01a',0.7,4.17,0],['prop_am_chair_bk04_01a',-0.27,3.61,60],['prop_am_chair_bk04_01a',-0.27,2.49,120],['prop_am_chair_bk04_01a',0.7,1.93,180],
      ['prop_am_chair_bk04_01a',1.67,2.49,240],['prop_am_chair_bk04_01a',1.67,3.61,300],['prop_am_orn_tray_01a',0.7,3.05,0,0.75],['prop_am_fridge_nb15b_hot1b_01a',6.53,0,180],
      ['prop_am_cooker_02a',5.77,0,180],['prop_am_cooker_hood_01a',5.66,0,180,1.75],['mint_kitchen_01a',3.72,0,180],['mint_counter_conv_01b',4.9,1.96,180],
      ['prop_am_chair_stool_46a',4.3,2.91,0],['prop_am_chair_stool_46a',4.9,2.91,0],['prop_am_chair_stool_46a',5.5,2.91,0],
      ['mint_art_canvas_05a',6.99,3.3,270,1.6],['mint_sideboard_wood_02a',1.05,7.4,90],['prop_am_tv_05a',1.03,7.4,90,1.62],
      ['mint_rug_03a',3.71,7.4,90],['prop_am_sofa_09a_l',4.7,7.53,270],['prop_am_table_coffee_35a',3.42,6.85,0],
      ['prop_am_chair_modern_19a',3.1,4.96,180],['prop_am_chair_modern_19a',4.2,4.96,180],['prop_am_light_floor_torchiere_01a',5.25,5.3,0],
      ['prop_am_table_console_06a',6.13,7.4,90],['prop_am_light_table_box_02a',6.12,6.95,90,0.81],['prop_am_light_table_box_02a',6.12,7.85,90,0.81],
      ['prop_am_vase_06a',1.45,9.55,0],['prop_am_bed_king_02a',-7,8.255,90],['mint_table_side_marble_01a',-6.73,6.69,0],
      ['mint_table_side_marble_01a',-6.73,9.74,0],['prop_am_light_table_club_shade_02a',-6.73,6.69,0,0.6],['prop_am_light_table_club_shade_02a',-6.73,9.74,0,0.6],['mint_wardrobe_wooden_01a',-6.16,5.33,180],
      ['mint_rug_fur_02a',-5.22,8.22,90,0.01],['prop_am_drawers_unit_01e',-3.67,9.99,0],
      ['prop_am_bathtub_nm16_apt1b_01a',-0.01,8.99,0],['mint_sink_unit_08a',-0.28,6.54,180],['mint_bath_cabinet_02a',-0.85,6.54,180,1.6],
      ['mint_toilet_05a',-1.9,10,0],['mint_towel_rail_wall_03a',-2.91,8.9,90],
      ['mint_sink_unit_01a',-2.91,5.72,90],['mint_toilet_05a',0.97,5.72,270],
      ['mint_shelving_unit_02a',-6.99,1.12,90],['mint_shelving_unit_01a',-6.99,2.51,90],['prop_am_desk_office_05a',-4.39,1.63,90],['prop_am_chair_office_11a',-4.91,1.45,90],
      ['mint_rug_07a',-4.95,1.75,90,0.02]],
    // The homes with windows and inner doors.
    signature2: [['prop_am_wardrobe_01a',1.72,0.01,180],['prop_am_bench_int_01a',-0.36,2.2,90],['mint_rug_runner_01a',0.18,2.2,90,0.01],['mint_coathooks_01a',1.35,1.51,0,1.65],['prop_am_vase_06a',-0.36,3.05,0],
      ['prop_am_fridge_nb15b_hot1b_01a',5.75,0.47,270],['prop_am_cooker_02a',5.75,1.47,270],['prop_am_cooker_hood_01a',5.75,1.36,270,1.75],['prop_am_chair_stool_46a',3.15,2.4,90],
      ['prop_am_chair_stool_46a',3.15,2.97,90],['prop_am_chair_stool_46a',3.15,3.54,90],['prop_am_chair_modern_12a',3.35,5.75,90],['prop_am_chair_modern_12a',4.75,5.75,270],
      ['prop_am_chair_modern_12a',3.35,6.65,90],['prop_am_chair_modern_12a',4.75,6.65,270],['prop_am_sofa_38c_l',1.55,6.95,270],['mint_rug_03a',0.6,6.2,90],['prop_am_tv_05a',-1.52,6.2,90,1.55],
      ['prop_am_table_console_06a',-1.27,6.2,90],['prop_am_vase_08a',-1.27,5.65,0,0.8,2],['prop_am_books_03a',-1.19,6.65,90,0.8,2],['prop_am_art_vase_01a',-1.1,8,0],['prop_am_chair_modern_38a',0.6,4.3,180],
      ['prop_am_light_floor_tower_02a',-1.2,4.95,0],['prop_am_bed_queen_03a',-3.38,8.5,0],['mint_dd_curtain_01b',-3.37,8.5,0],['mint_wardrobe_wooden_01a',-4.6,4.88,180],['mint_rug_fur_02a',-3.39,6.4,0,0.01],
      ['prop_am_bathtub_nm16_apt1b_01a',-4.76,1.01,180],['mint_toilet_05a',-3.32,2.3,270],['mint_towel_rail_wall_03a',-3.32,1.2,270],['mint_bath_cabinet_02a',-5.75,3,90,1.6],
      ['mint_bath_cabinet_02a',-5.75,3.7,90,1.6,2],['mint_shelving_unit_02a',-2.05,0.01,180],['mint_rug_18a',-2.1,2,0],['mint_kitchen_01a',5.75,3.3,270,0.003],['prop_am_coffee_filter_03a',5.5,2.02,270,0.9,2],
      ['prop_am_breadbin_01a',5.53,3.55,270,0.902],['prop_am_bowl_fruit_01a',5.45,3.08,270,0.893,2],['prop_am_bottle_soap_dishes_01a',5.63,3.82,0,0.9,2],
      ['mint_counter_conv_01b',4.09,2.95,270,-0.001],['prop_am_kettle_01a',3.89,3.6,270,0.902],['prop_am_toaster_01b',3.91,3.2,270,0.902],['prop_am_knife_block_01a',3.84,2.25,270,0.902,2],
      
      ['prop_am_table_dining_26a',4.05,6.2,90],['prop_am_plate_02a',4.38,5.75,90,0.75],['prop_am_plate_02a',4.38,6.65,90,0.75],['prop_am_plate_02a',3.72,5.75,270,0.75],
      ['prop_am_plate_02a',3.72,6.65,270,0.75],['prop_am_bowl_02a',4.05,6.2,90,0.751],['prop_am_glass_wine_01a',4.19,5.93,90,0.75,2],['prop_am_glass_wine_01a',4.19,6.83,90,0.75,2],
      ['prop_am_glass_wine_01a',3.91,6.47,90,0.75,2],['prop_am_glass_wine_01a',3.91,5.57,90,0.75,2],['prop_am_table_coffee_13a',0.26,5.9,0],['prop_am_book_design_01a',-0.02,6.15,10,0.451],
      ['prop_am_candle_06a',-0.02,6.15,0,0.494,2],['prop_am_orn_bowl_safehouse_01a',0.56,6.18,0,0.45,2],
      ['prop_am_tv_remote_01a',0.3,5.82,25,0.458,2],['mint_sideboard_wood_01a',1.72,1.82,180],['prop_am_drinks_tray_01b',2.24,1.84,180,0.9],
      ['prop_am_wine_chateau_bottle_01a',2.29,1.79,180,0.906],['prop_am_shaker_cocktail_01a',2.18,1.86,180,0.906,2],
      ['prop_am_light_table_cylinder_02a',0.98,1.78,180,0.9,1],['prop_am_table_side_14a',-4.75,8.1,0],['prop_am_light_table_urn_08a',-4.91,8.12,0,0.6],
      ['prop_am_book_fashion_stack_01a',-4.56,8.08,5,0.6],
      ['prop_am_table_side_14a',-2.02,8.1,0],['prop_am_light_table_urn_08a',-2.18,8.12,0,0.6],
      ['prop_am_book_fashion_stack_01a',-1.83,8.08,5,0.6],
      ['mint_sink_unit_03a',-5.75,3.35,90],['prop_am_towel_pile_1h_01a',-5.44,3.37,180,0.901],
      ['prop_am_soap_bottle_01a',-5.57,2.63,180,0.901,2],
      ['mint_bathmat_01a',-4.83,3.35,90,-0.001,1],['prop_am_desk_office_14a',-2.88,1.95,90],['prop_am_laptop_02a',-2.9,1.95,90,0.75],['prop_am_chair_office_06a',-2.1,1.95,270],
      ['prop_am_light_table_task_01a',-3.02,1.33,90,0.75],['prop_am_notebook_01a',-2.84,2.33,82,0.75,2],['prop_am_pen_holder_01a',-3.02,2.55,90,0.75,2],['prop_am_cup_mug_01a',-2.76,1.67,240,0.75,2],
      ],
    coral: [['prop_am_art_sculpture_01a',0.75,2.3,90],['prop_am_wardrobe_01a',-1.75,0.01,180],['mint_rug_runner_01a',-1.9,3,90,0.01],['mint_wall_art_l_01h',-3.2,1.6,90,1],
      ['prop_am_fridge_nb15b_hot1b_01a',6.5,0.47,270],['prop_am_cooker_02a',6.5,1.47,270],['prop_am_cooker_hood_01a',6.5,1.36,270,1.75],['prop_am_chair_stool_05a',3.9,2.4,90],
      ['prop_am_chair_stool_05a',3.9,2.97,90],['prop_am_chair_stool_05a',3.9,3.54,90],['mint_table_marble_01a',4.9,7,0],['prop_am_chair_bk04_01a',4.9,8.1,0],['prop_am_chair_bk04_01a',3.95,7.55,60],
      ['prop_am_chair_bk04_01a',3.95,6.45,120],['prop_am_chair_bk04_01a',4.9,5.9,180],['prop_am_chair_bk04_01a',5.85,6.45,240],['prop_am_chair_bk04_01a',5.85,7.55,300],['prop_am_vase_17a',4.9,7,0,0.75],
      ['prop_am_sofa_13a_2s',2.35,6.3,270],['mint_rug_03a',0.75,6.3,90],['prop_am_tv_05a',-1.46,6.3,90,1.62],['mint_sideboard_wood_02a',-1.46,6.3,90],['prop_am_chair_modern_19a',0.1,3.95,180],
      ['prop_am_chair_modern_19a',1.2,3.95,180],['prop_am_vase_06a',-1.05,8.55,0],['prop_am_orn_modern_05a',-1.2,7.62,0,0.9],['prop_am_book_art_stack_01a',-1.2,5.2,90,0.9],['prop_am_bed_king_02a',-4.1,9,0],
      ['mint_dd_curtain_01b',-4.1,9,0],['mint_wardrobe_wooden_01a',-5.4,4.98,180],['mint_rug_fur_02a',-4.1,6.9,0,0.01],['prop_am_chair_stool_38a',-4.15,6.3,0],['prop_am_drawers_unit_01e',-1.6,6.2,270],
      ['prop_am_light_table_02a',-1.85,6,270,0.8],['prop_am_bathtub_nm16_apt1b_01a',-5.45,1.05,180],['mint_toilet_05a',-3.4,0.32,270],['mint_towel_rail_wall_03a',-3.4,1.2,270],
      ['mint_bath_cabinet_02a',-6.5,3.05,90,1.6],['mint_bath_cabinet_02a',-6.5,3.75,90,1.6],['mint_kitchen_01a',6.5,3.3,270,0.003],['prop_am_coffee_filter_03a',6.25,2.02,270,0.9],
      ['prop_am_breadbin_01a',6.28,3.55,270,0.902],['prop_am_bowl_fruit_01a',6.2,3.08,270,0.893,1],['prop_am_bottle_soap_dishes_01a',6.38,3.82,0,0.9,1],['prop_am_cleaner_sponge_01a',6.2,4.66,0,0.9,1],
      
      ['mint_counter_conv_01b',4.84,2.95,270,-0.001],['prop_am_kettle_01a',4.64,3.6,270,0.902],['prop_am_toaster_01b',4.66,3.2,270,0.902],
      ['prop_am_knife_block_01a',4.59,2.25,270,0.902],['prop_am_jar_food_01a',4.72,2.9,270,0.899,1],['prop_am_jar_food_03a',4.72,2.73,270,0.902,1],['prop_am_chopping_board_02a',4.42,2.67,270,0.902,1],
      ['prop_am_utensils_holder_01a',4.7,2.47,270,0.902,1],['prop_am_kitchen_roll_01a',4.32,2.19,270,0.899,2],
      ['prop_am_table_coffee_13a',0.5,6.3,0],
      ['prop_am_book_design_01a',0.22,6.55,10,0.451],['prop_am_candle_06a',0.22,6.55,0,0.494],['prop_am_orn_bowl_safehouse_01a',0.8,6.58,0,0.45],['prop_am_table_side_14a',-5.85,8.6,0],
      ['prop_am_light_table_urn_08a',-6.01,8.62,0,0.6],['prop_am_book_fashion_stack_01a',-5.66,8.58,5,0.6],['prop_am_cs_perfume_bottle_01a',-5.75,8.78,0,0.6,1],
      ['prop_am_orn_glasspot_01a',-5.66,8.58,0,0.669,1],['prop_am_table_side_14a',-2.35,8.6,0],
      ['prop_am_light_table_urn_08a',-2.51,8.62,0,0.6],['prop_am_book_fashion_stack_01a',-2.16,8.58,5,0.6],['prop_am_cs_perfume_bottle_01a',-2.25,8.78,0,0.6,1],
      ['prop_am_orn_glasspot_01a',-2.16,8.58,0,0.669,1],['mint_sink_unit_03a',-6.5,3.4,90],
      ['prop_am_towel_pile_1h_01a',-6.19,3.42,180,0.901],['prop_am_soap_bottle_01a',-6.32,2.68,180,0.901],['prop_am_toothbrush_holder_02a',-6.32,4.12,90,0.901,1],
      ['prop_am_bk04_apt1_cream_parable_02a',-6.41,2.95,90,0.901,1],['mint_bathmat_01a',-5.58,3.4,90,-0.001,1],['prop_am_bk04_apt1_cream_parable_01a',-6.4,3.85,90,0.901,2],
      ['prop_am_cs_perfume_bottle_01a',-6.08,2.68,180,0.901,2],['prop_am_cottonbuds_01a',-6.08,4.12,90,0.901,2],['prop_am_bk04_apt1_shampoo_chichi_01a',-6.4,3.98,90,0.901,2]],
    ocean: [['mint_coathooks_01a',-1.05,0,180,1.65],['prop_am_bench_int_01a',-1.24,1.05,90],['mint_office_kitchen_05a',2.35,0.01,180],['prop_am_cooker_01b',3.7,0.01,180],
      ['prop_am_cooker_hood_01a',3.69,0,180,1.75],['prop_am_fridge_04a',4.52,0,180],['prop_am_sofa_modern_01a',-4.4,5.3,90],['mint_rug_07a',-2.6,5.3,0,0.02],['prop_am_tv_10a',1.18,5.9,270,0.6],
      ['prop_am_table_console_10a',1.18,5.9,270],['prop_am_chair_arm_04b',-1.9,3.72,180],['prop_am_light_floor_lamp_01a',-4.6,7.45,0],['prop_am_shelf_unit_02a',-4.1,3.29,180],['prop_am_vase_06a',1.2,7.3,0],
      ['prop_am_bed_queen_04a',5,6.1,270],['mint_rug_18a',2.9,6.1,0],['prop_am_wardrobe_01a',4.2,4.42,180],['prop_am_light_table_cordless_drum_01a',4.75,4.95,0,0.45],['mint_bath_01a',-4.1,0.01,180],
      ['mint_toilet_01b',-5,1.55,90],['mint_bath_cabinet_02a',-3,3.1,0,1.6],['mint_towel_rail_wall_03a',-2.4,0.01,180],['prop_am_table_wood_09a',2.9,2.6,90],['prop_am_chair_bk04_01a',3.88,2.6,270],
      ['prop_am_chair_bk04_01a',1.92,2.6,90],['prop_am_plate_01a',3.3,2.6,90,0.75],['prop_am_plate_01a',2.5,2.6,90,0.75],['prop_am_vase_joh_02a',2.9,2.6,90,0.75],
      ['prop_am_cutlery_set_01a',3.3,2.8,90,0.75,1],['prop_am_cutlery_set_01a',2.5,2.4,270,0.75,1],['prop_am_glass_wine_01a',3.08,2.78,90,0.75,1],['prop_am_glass_wine_01a',2.72,2.42,90,0.75,1],
      ['prop_am_napkin_cloth_01a',3.3,2.38,90,0.75,2],['prop_am_napkin_cloth_01a',2.5,2.82,270,0.75,2],['prop_am_candle_04b',2.9,2.45,90,0.75,2],['prop_am_seasoning_grinder_01a',2.9,2.75,90,0.75,2],
      ['prop_am_table_coffee_13a',-2.45,5.5,90],['prop_am_book_design_01a',-2.7,5.22,100,0.451],['prop_am_candle_06a',-2.7,5.22,90,0.494],['prop_am_orn_bowl_safehouse_01a',-2.73,5.8,90,0.45],
      ['prop_am_coaster_bar_02a',-2.2,5.82,90,0.45,1],['prop_am_cup_mug_01b',-2.2,5.81,130,0.453,1],['prop_am_tv_remote_01a',-2.37,5.54,115,0.458,1],['prop_am_magazine_fashion_01b',-2.17,5.18,82,0.45,1],
      ['prop_am_game_controller_01a',-2.45,5.95,290,0.45,2],['prop_am_book_fiction_01a',-2.59,5.54,70,0.45,2],['prop_am_glass_02a',-2.03,5.58,90,0.45,2],['prop_am_orn_modern_04b',-2.9,5.5,90,0.45,2],
      ['mint_sink_unit_01a',-3,3.1,0],['prop_am_soap_bottle_02a',-2.73,3,0,0.9],['prop_am_toothbrush_holder_02a',-3.27,3,0,0.9],['prop_am_bk04_apt1_cream_parable_01a',-2.72,2.72,0,0.9,1],
      ['prop_am_bk04_apt1_soap_01a',-3.28,2.74,90,0.9,1],['prop_am_toilet_brush_01a',-2.52,2.98,0,0,1],['prop_am_laundrybasket_01a',-3.7,2.82,0,0,2],['mint_bathmat_01a',-3,2.3,0,-0.001,2]],
    havana: [['mint_coathooks_01a',-0.5,2.875,0,1.65],['mint_kitchen_low_01a',2.45,0.01,180,1.2],['prop_am_cooker_01b',3.42,0.01,180],['prop_am_cooker_hood_01a',3.41,0,180,1.75],['prop_am_fridge_04a',4.5,1.6,270],
      ['prop_am_sofa_18a_2s',4.05,5.35,270],['prop_am_chair_wicker_08a',2.55,6.75,0],['mint_rug_02a',2.45,5.35,90,0.01],['prop_am_light_floor_palm_lamp_01a',-0.4,6.55,0],
      ['prop_am_table_coffee_05a',2.45,5.35,90],['prop_am_magazine_fashion_01b',2.45,5.6,20,0.55],['prop_am_plate_fruit_01a',2.45,5.1,0,0.55],['prop_am_tv_04b',0.09,5.35,90,1.25],
      ['prop_am_table_console_10a',0.43,5.35,90],['prop_am_boat_decoration_01a',0.42,5.9,90,0.6],['mint_canvas_artisan_01a',4.49,5.35,270,1.6],['prop_am_bed_queen_02a',-2.6,7.5,0],
      ['mint_rug_fur_02a',-2.6,5.4,0,0.01],['prop_am_wardrobe_01a',-3.6,2.94,180],['prop_am_drawers_unit_01e',-0.1,5.4,270],['mint_wall_art_l_01h',-0.1,5.4,270,1.2],['mint_bath_01a',-4.49,0.92,90],
      ['mint_toilet_01b',-1.29,0.6,270],['mint_bath_cabinet_02a',-2.9,2.855,0,1.6],['mint_towel_rail_wall_03a',-2.4,0.01,180],['prop_am_shelf_unit_02a',4.49,3.1,270],['prop_am_books_03a',4.33,3.65,270,0.916],
      ['prop_am_vase_18b',4.33,2.65,270,0.916],['prop_am_orn_horse_01b',4.33,3.1,270,1.275],['prop_am_book_old_row_01a',4.33,2.56,270,1.275,1],['prop_am_box_trinket_01a',4.33,3.75,270,1.275,1],
      ['prop_am_candles_03a',4.33,3.24,270,0.916,1],['prop_am_orn_elephant_01a',4.33,3.01,270,0.916,2],['prop_am_orn_cat_01a',4.33,3.49,270,1.275,2],['prop_am_table_wood_09a',2.35,2.75,90],
      ['prop_am_chair_bk04_01a',3.33,2.75,270],['prop_am_chair_bk04_01a',1.37,2.75,90],['prop_am_plate_01a',2.75,2.75,90,0.75],['prop_am_plate_01a',1.95,2.75,90,0.75],
      ['prop_am_vase_joh_02a',2.35,2.75,90,0.75],['prop_am_cutlery_set_01a',2.75,2.95,90,0.75,1],['prop_am_cutlery_set_01a',1.95,2.55,270,0.75,1],['prop_am_glass_wine_01a',2.53,2.93,90,0.75,1],
      ['prop_am_glass_wine_01a',2.17,2.57,90,0.75,1],['prop_am_napkin_cloth_01a',2.75,2.53,90,0.75,2],['prop_am_napkin_cloth_01a',1.95,2.97,270,0.75,2],['prop_am_candle_04b',2.35,2.6,90,0.75,2],
      ['prop_am_seasoning_grinder_01a',2.35,2.9,90,0.75,2],['prop_am_drawers_unit_01a',-4.05,7.49,0],['prop_am_light_table_club_shade_05a',-4.21,7.35,0,0.6],['prop_am_book_fiction_01a',-3.91,7.18,12,0.6],
      ['prop_am_radio_alarm_01a',-3.91,7.4,0,0.6,1],['prop_am_glass_02a',-4.25,7.12,0,0.6,1],['prop_am_tablet_02a',-4.09,7.16,0,0.6,2],['prop_am_candle_07b',-3.79,7.29,0,0.6,2],
      ['prop_am_drawers_unit_01a',-1.2,7.49,0],['prop_am_light_table_club_shade_05a',-1.36,7.35,0,0.6],['prop_am_book_fiction_01a',-1.06,7.18,12,0.6],['prop_am_radio_alarm_01a',-1.06,7.4,0,0.6,1],
      ['prop_am_glass_02a',-1.4,7.12,0,0.6,1],['prop_am_tablet_02a',-1.24,7.16,0,0.6,2],['prop_am_candle_07b',-0.94,7.29,0,0.6,2],['mint_sink_unit_01a',-2.9,2.855,0],
      ['prop_am_soap_bottle_02a',-2.63,2.755,0,0.9],['prop_am_toothbrush_holder_02a',-3.17,2.755,0,0.9],['prop_am_bk04_apt1_cream_parable_01a',-2.62,2.475,0,0.9,1],
      ['prop_am_bk04_apt1_soap_01a',-3.18,2.495,90,0.9,1],['prop_am_toilet_brush_01a',-2.42,2.68,0,0,1],['prop_am_laundrybasket_01a',-3.6,2.52,0,0,2],['mint_bathmat_01a',-2.9,2,0,-0.001,2]],
    minimal: [['mint_office_kitchen_03a',1.65,0.01,180],['prop_am_fridge_04a',2.6,0.01,180],['prop_am_wardrobe_01a',3.25,1.75,270],['prop_am_bed_queen_04a',-3.24,4.4,90],['prop_am_table_side_small_10a',-3,5.45,0],
      ['prop_am_light_table_cordless_drum_01a',-3,5.45,0,0.45],['mint_rug_18a',-0.2,4.1,0],['prop_am_sofa_07a_1s',0.45,5.2,0],['prop_am_table_side_small_14a',1.2,5.2,0],
      ['mint_art_canvas_03a',-3.24,4.4,90,1.95],['prop_am_vase_08a',1.2,5.2,0,0.45],['mint_bath_01a',-2.3,0.01,180],['mint_toilet_05a',-1.6,2.675,0],['mint_bath_cabinet_02a',-2.6,2.675,0,1.6],
      ['prop_am_desk_office_14a',2.95,3.9,270],['prop_am_laptop_02a',2.97,3.9,270,0.75],['prop_am_chair_office_06a',2.17,3.9,90],['prop_am_light_table_task_01a',3.09,4.52,270,0.75],
      ['prop_am_notebook_01a',2.91,3.52,262,0.75,1],['prop_am_pen_holder_01a',3.09,3.3,270,0.75,1],['prop_am_cup_mug_01a',2.83,4.18,60,0.75,1],['prop_am_phone_stand_01a',3.14,3.54,255,0.751,2],
      ['prop_am_modem_01a',2.87,3.22,270,0.75,2],['prop_am_book_design_01b',2.79,4.48,0,0.75,2],['mint_sink_unit_01a',-2.6,2.675,0],['prop_am_soap_bottle_02a',-2.33,2.575,0,0.9],
      ['prop_am_toothbrush_holder_02a',-2.87,2.575,0,0.9]],
    ocean_penthouse: [['prop_am_bed_queen_03a',-4.93,3.25,0],['mint_table_side_marble_01a',-6.16,2.84,0],['mint_table_side_marble_01a',-3.68,2.84,0],['prop_am_chair_stool_38a',-4.92,0.58,0,0,2],
      ['prop_am_light_table_club_shade_02a',-6.16,2.85,0,0.6],['prop_am_light_table_club_shade_02a',-3.68,2.85,0,0.6],['mint_wardrobe_wooden_01a',-2.33,2.44,270],['prop_am_vase_06a',-6.17,0.24,90,0,2],
      ['mint_bath_01a',-2.9,5.8,0],['mint_bath_cabinet_02a',-4.25,4.63,90,1.6],['mint_toilet_05a',-4.25,3.78,90],['mint_bathmat_01a',-2.9,4.6,0,0.01,2],['mint_towel_rail_wall_03a',-4.25,5.4,90,0,2],
      ['mint_bath_01a',-5.21,3.46,180],['mint_bath_cabinet_02a',-6.48,4.68,90,1.6],['mint_toilet_05a',-5.1,5.81,0],['mint_towel_rail_wall_03a',-4.35,4.63,270,0,2],
      ['prop_am_bed_king_02a',-4.06,5.9,180],['prop_am_drawers_unit_01a',-2.37,5.91,180],['mint_rug_fur_02a',-4,7.99,180,0.01],['prop_am_light_table_urn_07a',-2.36,6.17,180,0.6],
      ['mint_wall_art_01a',-4.02,5.9,180,1.9,2],['prop_am_drawers_unit_01e',-5.94,9.99,0],['prop_am_drawers_unit_01e',-4.26,9.99,0,0,2],['mint_art_canvas_05a',-2.04,7.51,270,1.65,2],
      ['prop_am_sofa_38c_l',0.65,6.93,270],['prop_am_table_coffee_27a',-0.5,6.06,0],['mint_rug_03a',0,6.16,90],['prop_am_table_coffee_27b',-0.5,5.23,0,0,2],['prop_am_chair_modern_38a',-0.39,4.38,180],
      ['prop_am_chair_modern_38a',0.57,4.38,180,0,2],['prop_am_table_console_10a',-1.64,5.66,90],['prop_am_table_console_10a',-1.64,7.26,90],['prop_am_tv_05a',-1.96,6.46,90,1.38],
      ['mint_table_marble_01a',3.82,5.26,0],['prop_am_chair_bk04_01a',3.82,6.38,0],['prop_am_chair_bk04_01a',2.85,5.82,60],['prop_am_chair_bk04_01a',2.85,4.7,120],
      ['prop_am_chair_bk04_01a',3.82,4.14,180],['prop_am_chair_bk04_01a',4.79,4.7,240],['prop_am_chair_bk04_01a',4.79,5.82,300],['prop_am_orn_tray_01a',3.82,5.26,0,0.75,1],
      ['prop_am_table_console_08a',-1.96,1.79,90],['mint_coathooks_01a',-1.96,1.79,90,1.7,2],['mint_wallart_waves_01a',-1.96,2.91,90,1.65,2],['mint_sink_unit_01a',-4.25,4.63,90],
      ['prop_am_soap_bottle_02a',-4.15,4.9,90,0.9,2],['mint_sink_unit_01a',-6.48,4.68,90],['prop_am_soap_bottle_02a',-6.38,4.95,90,0.9,2],
      ['mint_kitchen_01a',6.5,8.45,270],['prop_am_breadbin_01a',6.28,8.7,270,0.9,2],
      
      
      ['prop_am_cooker_02a',6.5,6.62,270],['prop_am_cooker_hood_01a',6.5,6.52,270,1.75],['prop_am_fridge_nb15b_hot1b_01a',6.5,5.58,270],
      ['mint_sideboard_wood_01a',6.23,1.05,270,0,2],['prop_am_light_table_02a',6.23,1.5,270,0.9,2],['mint_canvas_artisan_01a',6.48,0.95,270,2,2],['prop_am_light_floor_torchiere_01a',-1.7,8.44,0],
      ['prop_am_light_floor_lamp_04a',1.05,8.4,0,0,2],['prop_am_book_design_01a',-0.57,6.2,20,0.46,2],
      ],
    coral_villa: [['prop_am_bed_queen_02a',-2.12,8.1,270],['prop_am_drawers_unit_01a',-2.12,6.75,270],['prop_am_light_table_club_shade_05a',-2.26,6.91,270,0.6],['prop_am_book_fiction_01a',-2.43,6.61,282,0.6,2],
      ['mint_rug_fur_02a',-3.9,8,0,0.01],['prop_am_wardrobe_01a',-2.9,5.58,180],['prop_am_drawers_unit_01e',-5.99,7.6,90],['prop_am_decor_bowl_shells_01a',-5.72,7.6,0,0.8,2],
      ['mint_wall_art_01a',-2.12,8.1,270,1.9],['mint_bath_01a',-0.85,9.48,0],['mint_sink_unit_03a',0.2,7.55,270],['prop_am_towel_pile_1h_01a',-0.11,7.53,0,0.9,2],
      ['prop_am_soap_bottle_01a',0.02,8.27,0,0.9,2],
      ['mint_bath_cabinet_02a',0.2,7.2,270,1.6],['mint_bath_cabinet_02a',0.2,7.9,270,1.6,2],['mint_toilet_01b',-1.88,7.4,90],['mint_towel_rail_wall_03a',-1.88,8.2,90,0,2],['prop_am_bed_twin_02a',2,9.49,0],
      ['prop_am_bed_twin_02a',4.25,9.49,0],['prop_am_drawers_unit_01a',3.12,9.49,0],['prop_am_light_table_urn_07a',3.24,9.28,0,0.6],['prop_am_wardrobe_01a',4.6,5.58,180],['mint_rug_18a',3.12,7,0,0.01],
      ['mint_wallart_waves_01a',0.4,8.2,90,1.7,2],['mint_kitchen_low_01a',3.6,0.03,180,1.2],['prop_am_cooker_01b',2.58,0.02,180],['prop_am_fridge_04a',4.81,0.02,180],
      ['mint_counter_conv_01b',3.6,1.72,180],['prop_am_kettle_01a',4.25,1.92,180,0.9,2],
      ['prop_am_chair_stool_50a',3,2.65,0],['prop_am_chair_stool_50a',3.6,2.65,0],['prop_am_chair_stool_50a',4.2,2.65,0],['prop_am_sofa_20a_3s',-3.4,2.12,180],['prop_am_table_coffee_25a',-3.35,3.72,0],
      ['prop_am_book_design_01a',-3.63,3.97,10,0.45,2],['prop_am_candle_06a',-3.63,3.97,0,0.49,2],['prop_am_orn_bowl_safehouse_01a',-3.05,4,0,0.45,2],['prop_am_chair_wicker_08a',-1.95,3.65,270],
      ['mint_rug_02a',-3.4,3.4,0,0.01],['prop_am_drawers_unit_01e',-3.4,5.4,0],['prop_am_tv_04a',-3.4,5.1,0,0.8],['prop_am_light_floor_palm_lamp_01a',-4.9,2.1,0],
      ['prop_am_table_dining_26a',0.6,3.5,90],['prop_am_chair_wicker_02a',-0.02,3,90],['prop_am_chair_wicker_02a',1.22,3,270],
      ['prop_am_chair_wicker_02a',-0.02,4,90],['prop_am_chair_wicker_02a',1.22,4,270],
      ['prop_am_bowl_fruit_01a',0.6,3.5,0,0.75,2],['prop_am_table_console_08a',1.38,0.02,180],['mint_coathooks_01a',1.38,0.02,180,1.7,2],['prop_am_boat_decoration_01a',1.38,0.2,180,0.75,2],
      ['mint_wall_art_l_01h',3.4,5.38,0,1.1,1],['prop_am_vase_17a',4.4,5.2,0,0,1],['prop_am_tv_remote_01a',-3.2,3.82,20,0.458,2],
      ],
    downtown_loft: [['prop_am_desk_office_06a',3.61,0.42,180],['prop_am_chair_office_05a',3.61,1.08,0],['mint_canvas_artisan_01a',3.61,0.02,180,1.75],['mint_shelving_unit_02a',5.99,1.07,270],
      ['mint_art_canvas_03a',3.61,2.76,0,1.65],['prop_am_art_vase_01a',1.42,2.45,0],['mint_bath_01a',2.11,5.1,0],['mint_toilet_05a',3.38,5.11,0],['mint_bathmat_01a',2.11,3.9,0,0.01],
      ['mint_towel_rail_wall_03a',4.06,3.98,270],['mint_wardrobe_wooden_01a',4.44,3.65,90],['prop_am_bedroom_mirror_01a',4.4,4.8,90],['prop_am_bed_double_02a',3.33,5.19,180],
      ['prop_am_table_side_small_14a',4.51,5.45,180],['prop_am_light_table_cordless_drum_01a',4.51,5.45,180,0.45],['prop_am_table_side_small_14a',2.15,5.45,180],
      ['prop_am_light_table_cordless_drum_01a',2.15,5.45,180,0.45],['mint_wall_art_l_01h',3.33,5.2,180,1.1],['mint_rug_fur_02a',3.33,7.09,180,0.01],['prop_am_drawers_unit_01e',5.44,8.99,0],
      ['prop_am_drawers_unit_01e',3.61,8.99,0],['mint_canvas_artisan_01a',1.25,7.09,90,1.65],['prop_am_art_vase_01a',1.56,5.36,90],['prop_am_fridge_04a',-5.98,0.4,90],
      ['mint_office_kitchen_03a',-5.97,1.31,90],['prop_am_cooker_01b',-5.98,2.15,90],['prop_am_cooker_hood_01a',-5.98,2.15,90,1.75],['prop_am_sofa_11a_3s',-2.28,5.45,90],
      ['prop_am_table_coffee_12a',-0.62,5.45,180],['prop_am_light_floor_lamp_04a',-2.43,7.05,180],['mint_rug_02a',-0.76,5.47,270,0.01],['prop_am_book_art_stack_01a',-0.7,5.3,195,0.45],
      ['prop_am_candles_05a',-0.5,5.69,180,0.45],['prop_am_sofa_11a_1s',-0.83,7.4,0],['prop_am_table_console_10a',0.83,5.45,270],['prop_am_tv_04b',1.15,5.45,270,1.25],
      ['prop_am_art_vase_01a',0.83,6.55,270],['prop_am_table_river_01a',-3.39,1.86,0],['prop_am_chair_metal_02b',-3.79,2.5,0],['prop_am_chair_metal_02b',-3.79,1.22,180],
      ['prop_am_chair_metal_02b',-2.99,2.5,0],['prop_am_chair_metal_02b',-2.99,1.22,180],['prop_am_orn_tray_01a',-3.39,1.86,270,0.75],['prop_am_table_console_08a',1.16,1.79,270],
      ['mint_coathooks_01a',1.16,1.79,270,1.7],['prop_am_orn_modern_05a',0.96,1.44,270,0.75],['mint_sideboard_wood_01a',-5.73,7.51,90],['prop_am_light_table_02a',-5.73,6.96,90,0.9],
      ['prop_am_orn_modern_05a',-5.73,8.01,90,0.9],['mint_canvas_artisan_01a',-5.98,7.51,90,1.95],['prop_am_art_vase_01a',-5.81,8.67,0],['prop_am_light_pendant_shade_19a',-3.39,1.86,0,2.78],
      ['prop_am_laptop_02a',3.61,0.4,180,0.75],['prop_am_light_table_task_01a',4.23,0.28,180,0.75],['prop_am_notebook_01a',3.23,0.46,172,0.75,2],['prop_am_pen_holder_01a',3.01,0.28,180,0.75,2],
      ['prop_am_cup_mug_01a',3.89,0.54,330,0.75,1],
      ['mint_sink_unit_01a',2.92,2.84,180],['prop_am_soap_bottle_02a',2.65,2.94,180,0.9],['prop_am_toothbrush_holder_02a',3.19,2.94,180,0.9],
      ['mint_bath_cabinet_02a',2.92,2.84,180,1.6],['prop_am_plate_01a',-3.79,2.18,0,0.75],['prop_am_cutlery_set_01a',-3.58,2.18,0,0.75,2],
      ['prop_am_glass_wine_01a',-3.99,2.32,0,0.75,2],['prop_am_plate_01a',-3.79,1.54,180,0.75],['prop_am_cutlery_set_01a',-4,1.54,180,0.75,2],['prop_am_glass_wine_01a',-3.59,1.4,180,0.75,2],
      ['prop_am_plate_01a',-2.99,2.18,0,0.75],['prop_am_cutlery_set_01a',-2.78,2.18,0,0.75,2],['prop_am_glass_wine_01a',-3.19,2.32,0,0.75,2],['prop_am_plate_01a',-2.99,1.54,180,0.75],
      ['prop_am_cutlery_set_01a',-3.2,1.54,180,0.75,2],['prop_am_glass_wine_01a',-2.79,1.4,180,0.75,2],['prop_am_kettle_01a',-5.7,1.6,90,0.9],['prop_am_coffee_tin_01a',-5.78,1.02,90,0.9,2],
      ['prop_am_tv_remote_01a',-0.45,5.2,30,0.458,1],['prop_am_shaker_cocktail_01a',-5.7,7.3,90,0.9,2],
      ['prop_am_wine_chateau_bottle_01a',-5.8,7.6,90,0.9,1],['prop_am_book_fiction_01a',4.42,5.65,10,0.45,2],['prop_am_books_04a',5.44,8.8,0,0.8,2],],
    starter: [['mint_bath_01a',1.9,0.03,180],['mint_toilet_01b',1.03,1.7,90],['prop_am_bed_double_ornate_01c',-1.33,5.98,0],['prop_am_drawers_unit_01i',-2.56,5.97,0],['prop_am_drawers_unit_01i',-0.12,5.97,0],
      ['prop_am_light_table_urn_07a',-2.55,5.71,0,0.7],['mint_wall_art_l_01h',-1.34,5.98,0,1.3],['prop_am_wardrobe_01a',1.63,3.15,180],['prop_am_fridge_04a',0.91,5.99,0],
      ['mint_office_kitchen_03a',1.82,5.98,0],['prop_am_cooker_01b',2.66,5.99,0],['prop_am_cooker_hood_01a',2.66,5.99,0,1.75],['prop_am_sofa_18a_2s',-2.02,2.18,0],
      ['prop_am_drawers_unit_01e',-2.02,0.02,180],['prop_am_tv_04a',-2.02,0.31,180,0.8],['mint_sink_unit_01a',3,1.71,270],['prop_am_soap_bottle_02a',2.9,1.44,270,0.9],
      ['prop_am_toothbrush_holder_02a',2.9,1.98,270,0.9],['prop_am_bk04_apt1_cream_parable_01a',2.62,1.43,270,0.9,1],['prop_am_bk04_apt1_soap_01a',2.64,1.99,0,0.9,1],
      ['mint_bath_cabinet_02a',2.99,1.71,270,1.6],['prop_am_kettle_01a',2,5.75,0,0.9],['prop_am_cup_mug_01a',1.62,5.65,30,0.9,1],['prop_am_book_fiction_01a',-0.13,5.7,10,0.7,1],
      ['prop_am_coffee_tin_01a',1.45,5.75,0,0.9,2],['prop_am_glass_02a',-0.05,5.85,0,0.7,2],['prop_am_chopping_board_02a',2.07,5.45,0,0.9,2]],
    sunset: [['prop_am_bed_double_02a',-3.35,8.87,270],['prop_am_table_side_small_14a',-3.61,7.69,270],['prop_am_wardrobe_01a',-4.07,6.04,180],['mint_canvas_artisan_01a',-6.48,7.53,90,1.65,2],
      ['prop_am_bed_double_02a',-0.1,8.87,270],['prop_am_table_side_small_14a',-0.36,7.69,270],['prop_am_wardrobe_01a',-0.82,6.04,180],['mint_wall_art_01a',-3.15,8.26,90,1.65,2],
      ['mint_bath_01a',0.96,8.26,0],['mint_bath_cabinet_02a',2.42,7.12,270,1.6],['mint_toilet_01b',2.42,6.37,270],['mint_towel_rail_wall_03a',2.42,7.84,270,0,2],['mint_bath_01a',0.11,9.62,90],
      ['mint_bath_cabinet_02a',1.33,8.34,180,1.6],['mint_toilet_01b',2.08,8.34,180],['mint_towel_rail_wall_03a',1.3,10.49,0,0,2],['prop_am_bed_double_ornate_01c',2.49,7.69,90],
      ['prop_am_drawers_unit_01i',2.5,6.46,90],['prop_am_drawers_unit_01i',2.5,8.9,90,0,2],['prop_am_drawers_unit_01e',5.94,10.49,0],['prop_am_drawers_unit_01e',6.49,8.26,270,0,2],
      ['mint_wall_art_01a',4.49,6.04,180,1.65,2],['mint_kitchen_low_01a',4.88,0.03,180,1.2],['prop_am_cooker_01b',3.86,0.02,180],['prop_am_fridge_04a',6.09,0.02,180],
      ['mint_counter_conv_01b',4.88,1.72,180],['prop_am_chair_stool_50a',5.48,2.65,0],['prop_am_chair_stool_50a',4.88,2.65,0],['prop_am_chair_stool_50a',4.28,2.65,0,0,2],
      ['prop_am_light_floor_lamp_01a',-2.97,3.1,180],['prop_am_table_console_10a',-4.32,5.64,0],['prop_am_tv_04b',-4.32,5.96,0,1.25],['prop_am_table_console_08a',1.44,0.02,180],
      ['mint_coathooks_01a',1.44,0.02,180,1.7,2],['mint_sideboard_wood_01a',-0.94,5.71,0,0,2],['prop_am_chair_arm_15a',3.21,5.44,0],['prop_am_light_floor_lamp_04a',3.91,5.67,0,0,2],
      ['prop_am_table_09a',1.57,4.2,0],['prop_am_chair_wood_15a',0.77,4.95,0],['prop_am_chair_wood_15a',0.77,3.45,180],
      ['prop_am_chair_wood_15a',1.57,4.95,0],['prop_am_chair_wood_15a',1.57,3.45,180],
      
      ['prop_am_chair_wood_15a',2.37,4.95,0],['prop_am_chair_wood_15a',2.37,3.45,180],
      ['prop_am_bowl_fruit_01a',1.57,4.2,0,0.75,2],['mint_sink_unit_01a',2.42,7.12,270],['prop_am_soap_bottle_02a',2.32,6.85,270,0.9,2],
      ['mint_sink_unit_01a',1.33,8.34,180],['prop_am_soap_bottle_02a',1.06,8.44,180,0.9,2],['mint_rug_03a',-4.27,4.1,0,0.01,1],
      ['prop_am_sofa_18a_2s',-4.32,2.95,180],['prop_am_table_coffee_25a',-4.32,4.5,0],['prop_am_light_table_cordless_drum_01a',-3.61,7.69,0,0.45],
      ['prop_am_light_table_cordless_drum_01a',-0.36,7.69,0,0.45],['prop_am_light_table_urn_07a',2.76,6.46,0,0.7],['prop_am_light_table_urn_07a',2.76,8.9,0,0.7,2],
      ['prop_am_tv_remote_01a',-4.1,4.6,20,0.458,2],['prop_am_books_03a',-1.3,5.7,0,0.9,2],
      ['prop_am_orn_modern_05a',-0.5,5.7,0,0.9,2],
      ['prop_am_shelf_unit_02a',-2.3,0.01,180,0,2],['prop_am_vase_18b',-2.75,0.17,180,0.92,2],],
    // End of the homes with windows and inner doors.
  };
  // SPDX-SnippetEnd
  const DENSITY = { minimal: 0, standard: 1, detailed: 2 };
  const rowsOf = (id, density) => (FURNITURE[id] || []).filter((f) => (f[5] || 0) <= (Object.prototype.hasOwnProperty.call(DENSITY, density) ? DENSITY[density] : 1));
  const Plans = {
    list: () => PLANS.map((p) => ({ id: p.id, name: p.name, width: p.w, depth: p.d, height: p.h || 2.8, area: r2(p.w * p.d),
      walls: p.walls.length, items: rowsOf(p.id).length, levels: (FURNITURE[p.id] || []).some((f) => f[5]) })),
    // The project of a plan, or null. name: the name it is given (default: the plan's own); furnished: with its furniture;
    // density: how many small objects, minimal, standard (the default) or detailed, for the plans that have levels.
    make(id, name, furnished, density) {
      const p = PLANS.find((x) => x.id === id);
      if (!p) return null;
      const doc = expand(blank('free', name || p.name, p.w, p.d, p.h || 2.8));
      p.walls.forEach((row, i) => {
        const w = wallFromRow([row[0], row[1], row[2], row[3], 0, p.styles ? p.styles[i] : 'a'].concat(row.slice(4)));
        doc.walls.push(Object.assign(w, { id: nextId++ }));
      });
      if (p.finish) doc.finish = Object.assign({}, p.finish);
      if (p.doors) Doors.read(p.doors, doc.walls);
      doc.wallsKnown = true;
      if (furnished) for (const f of rowsOf(p.id, density)) doc.items.push({ id: nextId++, model: f[0], x: f[1], y: f[2], z: f[4] || 0, angle: f[3], flags: 0 });
      return pack(doc);
    },
  };

  // Boxes are larger than shapes. Two pieces whose boxes cross without the pieces touching, as furniture is used: a
  // seat pushed under a table, a low table in the angle of a corner sofa, a cooker or a fridge in the gap a row of kitchen units has for it, a curtain or a hook against anything, and
  // what stands on (or in) another piece.
  const SEAT = /chair|stool/, TABLE = /table|desk|counter/, THIN = /curtain|coathooks|towel_rail|_rug|bathmat/, CORNER = /sofa_\w+_l$|sofa_corner/, LOW = /table_coffee/, UNITS = /kitchen_low/, BUILT_IN = /cooker|fridge|oven|dishwasher/;
  function nested(p, q, a, b) {
    const m = p.model, n = q.model;
    if (THIN.test(m) || THIN.test(n)) return true;
    if ((SEAT.test(m) && TABLE.test(n)) || (SEAT.test(n) && TABLE.test(m))) return true;
    if ((CORNER.test(m) && LOW.test(n)) || (CORNER.test(n) && LOW.test(m))) return true;
    if ((UNITS.test(m) && BUILT_IN.test(n)) || (UNITS.test(n) && BUILT_IN.test(m))) return true;
    const on = (up, down) => up.zmin > down.zmin + 0.25 && up.zmin < down.zmax + 0.05 && up.zmax - up.zmin < 0.9 && up.hx * up.hy < down.hx * down.hy;
    return on(a, b) || on(b, a);
  }
  // Does something hold this box: a floor, a piece under it (or around it), a wall it hangs on, the ceiling?
  const HOLD = { gap: 0.06, wall: 0.15, ceiling: 0.2 };
  function held(doc, box, others) {
    if (doc.floors.some((f) => Math.abs(box.zmin - f.z) <= HOLD.gap)) return true;
    const at = corners(box);
    const over = (b) => {
      const pb = corners(b);
      return ![box, b].some((q) => { const c = Math.cos(q.a), s = Math.sin(q.a); return separated(at, pb, c, s, 0) || separated(at, pb, -s, c, 0); });
    };
    if (others.some((b) => b !== box && box.zmin <= b.zmax + HOLD.gap && box.zmin >= b.zmin - HOLD.gap && over(b))) return true;
    const mid = (box.zmin + box.zmax) / 2;
    for (const z of doc.zones) {
      if (!inside(z, box.x, box.y, mid, 0.1)) continue;
      if (box.zmax >= z.zmax - HOLD.ceiling) return true;
      const a = rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a);
      if (at.some(([x, y]) => { const dx = x - z.x, dy = y - z.y; return Math.abs(dx * c + dy * s) >= z.hx - HOLD.wall || Math.abs(-dx * s + dy * c) >= z.hy - HOLD.wall; })) return true;
    }
    for (const f of doc.floors) if (box.zmin > f.z && box.zmin < f.z + f.height && box.zmax >= f.z + f.height - HOLD.ceiling) return true;
    return (doc.walls || []).some((w) => at.some(([x, y]) => {
      const L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, along = (x - w.x1) * ux + (y - w.y1) * uy;
      return along >= -0.1 && along <= L + 0.1 && Math.abs(-(x - w.x1) * uy + (y - w.y1) * ux) <= WALL.THICK / 2 + HOLD.wall;
    }));
  }

  function audit(doc, defOf) {
    const boxes = doc.items.map((it) => footprint(defOf(it.model), it));
    const outside = new Set(), overlapping = new Set(), floating = new Set();
    doc.items.forEach((it, i) => { if (!centreInside(doc.zones, it, defOf(it.model))) outside.add(it.id); });
    for (let i = 0; i < boxes.length; i++) {
      for (let j = i + 1; j < boxes.length; j++) {
        const a = boxes[i], b = boxes[j];
        if (Math.abs(a.x - b.x) > a.hx + a.hy + b.hx + b.hy) continue;
        if (overlap(a, b, 0.03) && !nested(doc.items[i], doc.items[j], a, b)) { overlapping.add(doc.items[i].id); overlapping.add(doc.items[j].id); }
      }
    }
    boxes.forEach((b, i) => { if (!outside.has(doc.items[i].id) && !held(doc, b, boxes)) floating.add(doc.items[i].id); });
    return { outside, overlapping, floating, over: doc.items.length > MAX_ITEMS };
  }

  // The game leaves out a piece when one of the same model already stands within SAME_SPOT of it on every axis
  // (Interiors.SAME_SPOT in core/vcl_interiors.luau; measured in the game on 26 Dec 2026). The order of the list decides
  // which one stays.
  const SAME_SPOT = 0.12, ASIDE = 0.13;
  const sameSpot = (a, b) => a.model === b.model && ['x', 'y', 'z'].every((k) => Math.abs(a[k] - b[k]) < SAME_SPOT);
  // -> the pieces left out: [{ item, by }]
  function twins(items) {
    const kept = {}, out = [];
    for (const it of items) { const l = kept[it.model] || (kept[it.model] = []), by = l.find((o) => sameSpot(o, it)); if (by) out.push({ item: it, by }); else l.push(it); }
    return out;
  }
  // Where to put them so that every piece is built: { id: { x, y } }, ASIDE metres to one side (further only when no
  // such side is free of another twin and inside the home), over the fewest other pieces. A locked piece stays, the other one moves.
  function apart(doc, defOf) {
    const items = doc.items.map((i) => Object.assign({}, i)), moves = {};
    for (let turn = 0; turn < items.length; turn++) {
      const pair = twins(items).find((t) => !moves[t.item.id] && !(t.item.locked && t.by.locked));
      if (!pair) break;
      const it = pair.item.locked ? pair.by : pair.item, others = items.filter((o) => o !== it), def = defOf(it.model), boxes = others.map((o) => footprint(defOf(o.model), o));
      let best = null;
      for (let n = 1; n <= 4; n++) {
        for (const [sx, sy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          const to = Object.assign({}, it, { x: r2(it.x + sx * n * ASIDE), y: r2(it.y + sy * n * ASIDE) }), box = footprint(def, to);
          if (others.some((o) => sameSpot(o, to))) continue;
          const cost = 100 * n + (boxInside(doc.zones, box, 0.001) ? 0 : 1000) + boxes.filter((b) => overlap(b, box, 0.03)).length;
          if (!best || cost < best.cost) best = { cost, x: to.x, y: to.y };
        }
      }
      if (!best) break;
      it.x = best.x; it.y = best.y; moves[it.id] = { x: best.x, y: best.y };
    }
    return moves;
  }

  // How many objects the home is once it stands in the game: its furniture, its partitions with the panels inside them
  // that are not drawn, its inner doors (leaf and frame) and, for a room of our own, everything js/build.js puts together.
  // The game holds a fixed number of objects: homes of up to WEIGHT_SEEN were seen working there (26 Dec 2026).
  // -> { total, items, panels, cores, doors, shell: { floor, wall, ... by kind }, room, plain: parts left plain }
  const WEIGHT_SEEN = 253;        // VCL Signature II, complete, also after a restart of the game
  const builder = () => (typeof globalThis !== 'undefined' && globalThis.VCLBuild) || (typeof module === 'object' && module.exports ? require('./build.js') : null);
  function weightParts(doc) {
    const room = roomOf(doc), out = { items: doc.items.length, panels: 0, cores: 0, doors: 0, shell: {}, room: 0, plain: [] }, B = room && builder();
    for (const w of doc.walls || []) {
      out.panels += (wallPanels(w, room) || []).length; out.cores += wallCores(w, room).length;
      if ((w.openings || []).some((o) => o.door)) wallBuilt(w, room).openings.forEach((b, i) => { const d = w.openings[i].door ? Doors.place(w, b, w.openings[i].door) : null; if (d && !d.code) out.doors += (d.frame ? 2 : 1) + Doors.trim(w, d, room, doc.walls).length; });
    }
    const made = B ? B.plan(room.w, room.d, { finish: doc.finish, walls: doc.walls, items: doc.items }) : null;
    if (made) { for (const q of made.list) { const k = q.hidden ? 'hidden' : q.kind; out.shell[k] = (out.shell[k] || 0) + 1; } out.room = made.list.length; out.plain = made.plain; }
    out.total = out.items + out.panels + out.cores + out.doors + out.room;
    return out;
  }
  const weight = (doc) => weightParts(doc).total;
  // How many pieces of furniture a home holds, as the game counts (core/vcl_home_full.luau): a home stands with HOME_MOST objects at most.
  // The game tells with each home (meta.extra) how many of its objects are not counted here: the hall behind the door, the doors of the
  // Private Lift, switches, blinds, a whole villa. A home it has not told about yet: UNSEEN, the most of the homes sold (tests/luau/tests/vcl_listings_room.test.luau).
  const HOME_MOST = 266, UNSEEN = 32;
  function roomFor(doc) {
    const told = doc.meta && doc.meta.extra, room = roomOf(doc), extra = num(told) && told >= 0 && told <= HOME_MOST ? told : room ? UNSEEN : 0, parts = weightParts(doc);
    return Math.min(MAX_ITEMS, Math.max(0, HOME_MOST - extra - (parts.total - parts.items)));
  }
  const fullText = (n) => 'This home is full: ' + n + (n === 1 ? ' piece' : ' pieces') + '. Remove something first.';
  const keptText = (n) => n + (n === 1 ? ' piece is' : ' pieces are') + ' kept but not shown: this home is full.';

  // ---- partitions (VCL Architect): the same rules as core/vcl_architect.luau -----------------------------
  // A wall: { x1, y1, x2, y2, z, style 'a'..'m', openings [{ at, width }] } in the home's frame. The game cannot
  // resize an object: a wall is an assembly of fixed panels (3.6 m high, 0.22 m thick), spread along each solid
  // run and overlapping where the run is not a multiple of their length. An opening is a full-height gap. The styles
  // 'h' to 'm' are the finished ones (FINISHED), made for finished rooms: paint with its own doorway, stone, wood, glass.
  function wallRuns(w) {
    const L = wallLength(w), out = [];
    let at = 0;
    for (const o of (w.openings || [])) { if (o.at > at + 1e-6) out.push([at, o.at]); at = o.at + o.width; }
    if (L > at + 1e-6) out.push([at, L]);
    return out;
  }
  // null when the wall can be built, else a code (see WALL_MESSAGES).
  function wallCheck(w) {
    const near = (v) => num(v) && v > -1e5 && v < 1e5;
    if (!w || !(near(w.x1) && near(w.y1) && near(w.x2) && near(w.y2) && near(w.z || 0))) return 'damaged';
    const L = wallLength(w);
    if (L < WALL.MIN_LENGTH - 0.005) return 'too_short';
    if (L > WALL.MAX_LENGTH) return 'too_long';
    if (typeof w.style !== 'string' || w.style.length !== 1 || !WALL.STYLES.includes(w.style)) return 'bad_style';
    const list = w.openings || [];
    if (!Array.isArray(list) || list.length > WALL.MAX_OPENINGS) return 'bad_opening';
    let at = 0;
    for (const o of list) {
      if (!o || !(near(o.at) && near(o.width))) return 'damaged';
      if (o.width < WALL.MIN_OPENING - 0.005 || o.at < at - 0.005 || o.at + o.width > L + 0.005) return 'bad_opening';
      at = o.at + o.width;
    }
    for (const [a, b] of wallRuns(w)) if (b - a < WALL.MIN_LENGTH - 0.005) return 'short_run';
    return null;
  }
  function wallModel(family, style) { return family.model + (family.letters.includes(style) ? style : family.letters[0]); }
  // Finished walls, line for line as core/vcl_architect.luau. put(s, n, yaw, model, up, box): a piece at s metres along
  // the wall and n beside it, turned by yaw degrees from it; box (the Studio's own): the model's box, { lo, hi }.
  function anchored(w, room) {
    if (!room || !room.w || !room.d) return [false, false];
    const L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
    const out = (x, y, dx, dy) => (x <= -room.w / 2 + WALL.TOUCH && dx < -0.5) || (x >= room.w / 2 - WALL.TOUCH && dx > 0.5)
      || (y <= WALL.TOUCH && dy < -0.5) || (y >= room.d - WALL.TOUCH && dy > 0.5);
    return [out(w.x1, w.y1, -ux, -uy), out(w.x2, w.y2, ux, uy)];
  }
  // Covers [a, b] with painted pieces that never go out of [lo, hi]: [{ at, flip }], or null when they cannot.
  function paintRun(a, b, lo, hi) {
    const K = FINISHED.PAINT, out = [];
    let t = a, guard = 0;
    while (t < b - 0.004) {
      if (++guard > 60) return null;
      let best = null, reach = t;
      const s = Math.min(t, hi - K.span), e = Math.min(t + K.solid, hi);
      if (s >= lo - 1e-6 && s + K.solid > reach + 1e-6 && s <= t + 1e-6) { best = { at: s - K.from, flip: false }; reach = s + K.solid; }
      if (e - K.span >= lo - 1e-6 && e > reach + 1e-6) { best = { at: e + K.from, flip: true }; reach = e; }
      if (!best || reach < t + 0.01) return null;
      out.push(best);
      t = reach;
    }
    return out;
  }
  // A painted wall: every opening becomes the doorway of one piece. Returns the doorways, or null when some stretch is
  // too short for these pieces (another finish is then used).
  function painted(w, room, model, put) {
    const K = FINISHED.PAINT, L = wallLength(w), [first, last] = anchored(w, room);
    const start = first ? -Infinity : 0, stop = last ? Infinity : L, mid = (K.plain + K.open) / 2, doors = [], pieces = [];
    for (const o of (w.openings || [])) {
      if (o.width > 1.5) return null;
      const c = o.at + o.width / 2;
      doors.push({ from: c - K.doorway / 2, to: c + K.doorway / 2, c });
    }
    let lo = start, a = 0;
    for (let i = 0; i <= doors.length; i++) {
      const d = doors[i], hi = d ? d.from : stop;
      let b = d ? d.from : L, after = null;
      if (d) {
        const limit = doors[i + 1] ? doors[i + 1].from : stop;
        const n0 = d.c - mid + K.from, n1 = d.c - mid + K.over, f0 = d.c + mid - K.over, f1 = d.c + mid - K.from;
        if (n0 >= lo - 0.02 && n1 <= limit + 0.02) { pieces.push({ at: d.c - mid, flip: false }); b = Math.min(b, n0); after = d.c - mid + K.to; }
        else if (f0 >= lo - 0.02 && f1 <= limit + 0.02) { pieces.push({ at: d.c + mid, flip: true }); b = Math.min(b, d.c + mid - K.to); after = f1; }
        else return null;
      }
      if (b > a + 0.004) {
        const fill = paintRun(a, b, lo, hi);
        if (!fill) return null;
        pieces.push(...fill);
      }
      if (d) { lo = d.to; a = after; }
    }
    const box = { lo: [K.from, -K.half, K.low], hi: [K.over, K.half, K.top] };
    for (const p of pieces) put(p.at, 0, p.flip ? 180 : 0, model, -K.low, box);
    return doors;
  }
  // ---- what a wall leaves open for an opening (core/vcl_architect.luau: A.leaf, A.frame, A.doorway, A.stretches) ----
  const darkFrame = (width) => FINISHED.FRAMES.find((f) => width >= f.from && width <= f.to) || null;
  // The leaf the opening really gets, or null: no door, one that is not known here, or too large.
  function leafOf(o, finished) {
    const m = o.door ? Doors.model(o.door.model) : null;
    return !m || (!m.slides && m.w > (finished && darkFrame(o.width) ? 1.1 : o.width) + 0.012) ? null : m;
  }
  const isDeep = (m) => m.id === 'dark_tall';           // made for the dark frame of the finished partitions
  function frameOf(o, finished) {
    if (!finished) return null;
    const m = leafOf(o, finished);
    return !m ? darkFrame(o.width) : isDeep(m) ? darkFrame(o.width) || FINISHED.FRAMES[0] : null;
  }
  // [from, to] along the wall: the opening as it is drawn or, with a door, what the wall leaves for the leaf or its frame.
  function doorway(w, o, finished) {
    const from = o.at, to = o.at + o.width, m = leafOf(o, finished);
    if (!m || m.slides) return [from, to];
    const frame = frameOf(o, finished), want = frame ? CLOSING.WIDE[FINISHED.FRAMES.indexOf(frame)] - 0.01 : m.frame && o.width >= 1.05 ? CLOSING.FRAMED : m.w + 2 * CLOSING.EDGE;
    if (want >= o.width && m.w <= o.width + 0.012) return [from, to];
    const first = from < 0.005, last = to > wallLength(w) - 0.005;
    if (first && !last) return [from, from + want];
    if (last && !first) return [to - want, to];
    const c = (from + to) / 2;
    return [c - want / 2, c + want / 2];
  }
  // The solid stretches of a wall as it is built, up to its doors.
  function wallStretches(w, finished) {
    if (!(w.openings || []).some((o) => o.door)) return wallRuns(w);
    const L = wallLength(w), out = [];
    let at = 0;
    for (const o of w.openings) { const [from, to] = doorway(w, o, finished); if (from > at + 1e-6) out.push([at, from]); at = to; }
    if (L > at + 1e-6) out.push([at, L]);
    return out;
  }
  // Panels stand on whole centimetres, and to the millimetre in a wall that comes up to a door.
  const nearest = (w, finished) => ((w.openings || []).some((o) => { const [a, b] = o.door ? doorway(w, o, finished) : [0, o.width]; return Math.abs(b - a - o.width) > 1e-6; }) ? r3 : r2);

  // Panels standing back to back along every solid run, and a frame round the openings it fits.
  function leaved(w, part, put) {
    for (const [a, b] of wallStretches(w, true)) {
      const len = b - a, leaf = part.leaves.find((l) => len >= l.w - 0.005) || part.leaves[part.leaves.length - 1];
      const m = typeof leaf.slab === 'string' ? FINISHED.SLABS[leaf.slab] : leaf.slab, n = Math.max(1, Math.ceil(len / leaf.w - 0.004));
      for (let k = 0; k < n; k++) {
        const from = a + (n > 1 ? k * (len - leaf.w) / (n - 1) : (len - leaf.w) / 2);
        const step = n * leaf.w > len + 0.01 ? (k % 2) * 0.003 : 0;      // two faces that overlap never flicker
        if (part.both) put(from - m.lo[0], step, 0, m.model, -m.lo[2], m);
        else if (m.along === 'y') {
          const t = m.hi[0] - Math.min(m.lo[0], 0);
          put(from + m.hi[1], t - step - m.hi[0], 90, m.model, -m.lo[2], m);
          put(from - m.lo[1], -(t - step - m.hi[0]), -90, m.model, -m.lo[2], m);
        } else {
          const t = m.hi[1] - m.lo[1];
          put(from - m.lo[0], t - step - m.hi[1], 0, m.model, -m.lo[2], m);
          put(from + m.hi[0], -(t - step - m.hi[1]), 180, m.model, -m.lo[2], m);
        }
      }
    }
    for (const o of (w.openings || [])) { const f = frameOf(o, true), [a, b] = doorway(w, o, true); if (f) put(a === o.at && b === o.at + o.width ? o.at + o.width / 2 : (a + b) / 2, f.y, 0, f.model, 0, null); }
  }
  // What stops a person in a wall whose own pieces do not: panels that are not drawn, along every solid stretch, never in
  // a doorway. real: the doorways are those of painted pieces.
  const CORES = [{ w: 3, model: 'prefab_am_wall_partition_02a' }, { w: 1.5, model: 'prefab_am_wall_partition_01b' }, { w: 1, model: 'glass_frag_bk04_apt_1m_2m95' }];
  const CORED = /[ijm]/;      // the partitions made of leaves that have them; the painted one always does
  function cored(w, room, real, put) {
    const L = wallLength(w), [first, last] = anchored(w, room), runs = [];
    let at = 0;
    for (const o of (w.openings || [])) { const c = o.at + o.width / 2, half = (real ? FINISHED.PAINT.doorway : o.width) / 2; let [from, to] = doorway(w, o, true); if (real || (from === o.at && to === o.at + o.width)) [from, to] = [c - half, c + half]; runs.push([at, from]); at = to; }
    runs.push([at, L]);
    runs.forEach((run, i) => {
      const len = run[1] - run[0], core = CORES.find((c) => len >= c.w - 0.005) || CORES[CORES.length - 1];
      if (!(len > 0.05)) return;
      const n = Math.max(1, Math.ceil(len / core.w - 0.004));
      for (let k = 0; k < n; k++) {
        let from = run[0] + (n > 1 ? k * (len - core.w) / (n - 1) : 0);
        // longer than the stretch: what is too long goes away from the doorway
        if (len < core.w) from = i === 0 && runs.length > 1 ? run[1] - core.w : i === runs.length - 1 ? run[0] : run[0] + (len - core.w) / 2;
        if (runs.length === 1 && len < core.w) from = run[0] + (last ? 0 : first ? len - core.w : (len - core.w) / 2);
        put(from + core.w / 2, (k % 2) * 0.01, 0, core.model, 0);
      }
    });
  }
  // A finished wall: { panels, part (the partition really built), doors (of a painted wall), spans: [[a, b]] along the
  // wall, half (its half thickness) }, or null for the site panels.
  function finishedWall(w, room) {
    let part = FINISHED.PARTITIONS.find((p) => p.letter === w.style), doors = null;
    if (!part) return null;
    const L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, angle = Math.atan2(uy, ux) * 180 / Math.PI;
    const panels = [], spans = [];
    let half = 0, near = part.paint ? r2 : nearest(w, true);
    const put = (s, n, yaw, model, up, box) => {
      panels.push({ model, x: near(w.x1 + ux * s - uy * n), y: near(w.y1 + uy * s + ux * n), z: (w.z || 0) + up,
        angle: luaMod(Math.floor((angle + yaw) * 10 + 0.5) / 10, 360), seen: true, style: part.letter, box: box ? { lo: box.lo, hi: box.hi } : null });
      if (!box) return;
      // the box along the wall and beside it, once turned
      const { lo, hi } = box, along = yaw === 0 ? [lo[0], hi[0]] : yaw === 180 ? [-hi[0], -lo[0]] : yaw === 90 ? [-hi[1], -lo[1]] : [lo[1], hi[1]];
      const side = yaw === 0 ? [lo[1], hi[1]] : yaw === 180 ? [-hi[1], -lo[1]] : yaw === 90 ? [lo[0], hi[0]] : [-hi[0], -lo[0]];
      spans.push([s + along[0], s + along[1]]);
      half = Math.max(half, Math.abs(n + side[0]), Math.abs(n + side[1]));
    };
    if (part.paint) {
      doors = painted(w, room, FINISHED.PAINT.models[part.paint], put);
      if (!doors) {
        // Too short for the painted pieces: white slats where they fit, else pale stone.
        const short = wallRuns(w).some(([a, b]) => b - a < 1.99);
        part = FINISHED.PARTITIONS.find((p) => p.letter === (short ? 'i' : 'k'));
        near = nearest(w, true);
      }
    }
    if (!doors) {
      // Panels longer than a stretch would stand out into the openings: pale stone, whose panels are the shortest.
      const least = part.leaves[part.leaves.length - 1].w;
      if (wallRuns(w).some(([a, b]) => b - a < least - 0.02)) part = FINISHED.PARTITIONS.find((p) => p.letter === 'i');
      leaved(w, part, put);
    }
    const cores = [];
    if (doors || CORED.test(part.letter)) cored(w, room, !!doors, (s, n, yaw, model, up) => cores.push({ model, x: near(w.x1 + ux * s - uy * n), y: near(w.y1 + uy * s + ux * n), z: (w.z || 0) + up, angle: luaMod(Math.floor((angle + yaw) * 10 + 0.5) / 10, 360), hidden: true }));
    return { panels, part, doors, spans, half, cores };
  }
  // Wall -> its panels in the home's frame: [{ model, x, y, z, angle, seen }], and for the views: `style` (the finish
  // really used), and `length` (site panels) or `box` ({ lo, hi } of the model; null for the frame of an opening).
  // room (optional, see roomOf): finished walls may then end inside the outer walls.
  // The panels of a finished wall that are not drawn, only solid: counted in the weight, never shown.
  function wallCores(w, room) { const done = finishedWall(w, room); return done ? done.cores : []; }
  // The hole of an opening as an inner door finds it once the wall is built (core/vcl_inner_doors.luau, D.hole); the door it
  // may already have does not count. at, asked: the opening as it is drawn; from, to: without any frame.
  function doorHole(w, o, done) {
    const c = o.at + o.width / 2, K = FINISHED.PAINT, more = { part: done ? done.part.letter : null, painted: !!(done && done.doors), at: o.at, asked: o.width, from: o.at, to: o.at + o.width };
    if (more.painted) return Object.assign(more, { c, width: K.doorway, height: K.head - K.low, n: 0, framed: false, from: c - K.doorway / 2, to: c + K.doorway / 2 });
    const f = done ? darkFrame(o.width) : null;
    if (f) return Object.assign(more, { c: c + (f === FINISHED.FRAMES[0] ? 0 : 0.261), width: 1.1, height: 2.94, n: f.y, framed: true });
    return Object.assign(more, { c, width: o.width, height: null, n: 0, framed: false });
  }
  function wallPanels(w, room) {
    const done = finishedWall(w, room);
    if (done) return done.panels;
    const L = wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, out = [];
    const angle = luaMod(Math.floor(normAngle(Math.atan2(uy, ux)) * 180 / Math.PI * 10 + 0.5) / 10, 360);
    const near = nearest(w, false);
    for (const [a, b] of wallStretches(w, false)) {
      const len = b - a;
      const family = WALL.FAMILIES.find((f) => len >= f.length - 0.005) || WALL.FAMILIES[WALL.FAMILIES.length - 1];
      const n = Math.max(1, Math.ceil(len / family.length - 1e-6));
      for (let k = 0; k < n; k++) {
        const c = a + family.length / 2 + (n > 1 ? k * (len - family.length) / (n - 1) : 0), side = (k % 2) * WALL.STAGGER;
        out.push({ model: wallModel(family, w.style), x: near(w.x1 + ux * c - uy * side), y: near(w.y1 + uy * c + ux * side), z: r2(w.z || 0),
          angle, length: family.length, seen: family.seen, style: w.style });
      }
    }
    return out;
  }
  // What will really stand there, for the plan and the measures: { style (the finish really built), finished, thick,
  // height (of the pieces, metres), runs: [[a, b]] solid from floor to ceiling, openings: [{ at, width, head, asked }] }
  // in metres along the wall; head: how high the doorway is, null for a gap up to the ceiling; asked: the width drawn.
  function wallBuilt(w, room) {
    const out = builtOf(w, room), done = finishedWall(w, room);
    out.openings.forEach((o, i) => { o.hole = doorHole(w, (w.openings || [])[i], done); });
    return out;
  }
  function builtOf(w, room) {
    const asked = w.openings || [], done = finishedWall(w, room);
    if (!done) return { style: w.style, finished: false, thick: WALL.THICK, height: WALL.HEIGHT, runs: wallStretches(w, false), openings: asked.map((o) => { const [a, b] = doorway(w, o, false); return { at: a, width: b - a, head: null, asked: o.width }; }) };
    const L = wallLength(w), K = FINISHED.PAINT, out = { style: done.part.letter, finished: true, thick: 2 * done.half, runs: [], openings: [], height: 0 };
    if (done.doors) {
      // painted: whole from end to end but for its doorways (what goes past an end is inside an outer wall)
      let at = 0;
      done.doors.forEach((d, i) => {
        const from = Math.max(d.from, at), to = Math.min(d.to, L);
        if (from > at + 1e-6) out.runs.push([at, from]);
        out.openings.push({ at: from, width: Math.max(0, to - from), head: K.head - K.low, asked: asked[i].width });
        at = Math.max(at, to);
      });
      if (L > at + 1e-6) out.runs.push([at, L]);
      out.height = K.height;
      return out;
    }
    // panels: the smallest one can be longer than its stretch, and then stands out at both ends
    for (const [a, b] of done.spans.slice().sort((p, q) => p[0] - q[0])) {
      const last = out.runs[out.runs.length - 1];
      if (last && a <= last[1] + 0.005) last[1] = Math.max(last[1], b); else out.runs.push([a, b]);
    }
    for (const o of asked) {
      const [f0, t0] = doorway(w, o, true);
      let from = f0, to = t0;
      for (const [a, b] of out.runs) { if (a <= f0 + 1e-6) from = Math.max(from, b); if (b >= t0 - 1e-6) to = Math.min(to, a); }
      out.openings.push({ at: from, width: Math.max(0, to - from), head: null, asked: o.width });
    }
    out.height = Math.max(...done.panels.filter((p) => p.box).map((p) => p.box.hi[2] - p.box.lo[2]));
    return out;
  }
  function wallRow(w) {
    const row = [r2(w.x1), r2(w.y1), r2(w.x2), r2(w.y2), r2(w.z || 0), w.style];
    for (const o of (w.openings || []).slice().sort((a, b) => a.at - b.at)) row.push(r2(o.at), r2(o.width));
    return row;
  }
  function wallFromRow(row) {
    if (!Array.isArray(row) || row.length < 6 || (row.length - 6) % 2 !== 0) return null;
    const w = { x1: row[0], y1: row[1], x2: row[2], y2: row[3], z: row[4], style: row[5], openings: [] };
    for (let i = 6; i < row.length; i += 2) w.openings.push({ at: row[i], width: row[i + 1] });
    return w;
  }
  // Is a wall's end inside the home? (the game ignores a wall with an end outside)
  function wallInside(zones, w) {
    const ok = (x, y) => zones.some((z) => inside(z, x, y, (w.z || 0) + 0.5, 0.05));
    return ok(w.x1, w.y1) && ok(w.x2, w.y2);
  }
  // The rooms the partitions cut the home into, on one level: [{ area (m2), x, y }], largest first. Measured on
  // a 10 cm grid (openings count as closed, the thickness of the walls is not floor), so areas are rounded
  // figures, good to a few tenths of a square metre: an estimate, not a survey.
  function rooms(doc, floor) {
    const cell = 0.1, out = [];
    const walls = (doc.walls || []).filter((w) => (w.z || 0) >= floor.z - 0.3 && (w.z || 0) < floor.z + (floor.height || 2.8) - 0.3);
    for (const z of doc.zones) {
      if (z.kind === 'exterior' || !(floor.z >= z.zmin - 0.5 && floor.z < z.zmax)) continue;
      const nx = Math.max(1, Math.round(z.hx * 2 / cell)), ny = Math.max(1, Math.round(z.hy * 2 / cell));
      if (nx * ny > 400000) continue;
      const a = rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a);
      const grid = new Int32Array(nx * ny);                    // 0 free, -1 wall, > 0 room number
      // walls in the zone's own axes
      const segs = walls.map((w) => {
        const t = (x, y) => { const dx = x - z.x, dy = y - z.y; return [dx * c + dy * s + z.hx, -dx * s + dy * c + z.hy]; };
        return [t(w.x1, w.y1), t(w.x2, w.y2)];
      });
      const half = WALL.THICK / 2 + cell * 0.5;
      for (const [[ax, ay], [bx, by]] of segs) {
        const L2 = (bx - ax) ** 2 + (by - ay) ** 2;
        const i0 = Math.max(0, Math.floor((Math.min(ax, bx) - half) / cell)), i1 = Math.min(nx - 1, Math.floor((Math.max(ax, bx) + half) / cell));
        const j0 = Math.max(0, Math.floor((Math.min(ay, by) - half) / cell)), j1 = Math.min(ny - 1, Math.floor((Math.max(ay, by) + half) / cell));
        for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
          const px = (i + 0.5) * cell, py = (j + 0.5) * cell;
          const t = Math.max(0, Math.min(1, ((px - ax) * (bx - ax) + (py - ay) * (by - ay)) / L2));
          if (Math.hypot(px - ax - t * (bx - ax), py - ay - t * (by - ay)) <= half) grid[j * nx + i] = -1;
        }
      }
      let next = 0;
      const stack = [];
      for (let start = 0; start < grid.length; start++) {
        if (grid[start] !== 0) continue;
        next++;
        let count = 0, sumx = 0, sumy = 0;
        stack.push(start); grid[start] = next;
        while (stack.length) {
          const k = stack.pop(), i = k % nx, j = (k - i) / nx;
          count++; sumx += i; sumy += j;
          if (i > 0 && grid[k - 1] === 0) { grid[k - 1] = next; stack.push(k - 1); }
          if (i < nx - 1 && grid[k + 1] === 0) { grid[k + 1] = next; stack.push(k + 1); }
          if (j > 0 && grid[k - nx] === 0) { grid[k - nx] = next; stack.push(k - nx); }
          if (j < ny - 1 && grid[k + nx] === 0) { grid[k + nx] = next; stack.push(k + nx); }
        }
        const area = count * cell * cell;
        if (area < 0.5) continue;
        const lx = (sumx / count + 0.5) * cell - z.hx, ly = (sumy / count + 0.5) * cell - z.hy;
        const room = { area: Math.round(area * 10) / 10, x: z.x + lx * c - ly * s, y: z.y + lx * s + ly * c };
        const cellAt = (x, y) => { const dx = x - z.x, dy = y - z.y, i = Math.floor((dx * c + dy * s + z.hx) / cell), j = Math.floor((-dx * s + dy * c + z.hy) / cell); return i >= 0 && j >= 0 && i < nx && j < ny ? grid[j * nx + i] : 0; };
        const within = (x, y) => cellAt(x, y) === next;
        // the name given to this room, and a point surely in it (the middle of an L-shaped room may be outside)
        const named = (doc.names || []).find((n) => Math.abs(n.z - floor.z) < 0.5 && within(n.x, n.y));
        if (named) room.name = named.name;
        if (!within(room.x, room.y)) { const i = (start % nx + 0.5) * cell - z.hx, j = (Math.floor(start / nx) + 0.5) * cell - z.hy; room.at = [z.x + i * c - j * s, z.y + i * s + j * c]; }
        out.push(room);
      }
    }
    return out.sort((p, q) => q.area - p.area);
  }


  // ---- groups: sets of items that are selected and moved together -----------------------------------------
  // A Studio-only notion: the project format has no place for it, so groups are kept in the Studio's own
  // storage as lists of item positions (the order of the items survives pack and expand). In memory a group
  // is a list of editor ids; an item belongs to one group at most, and a group has at least two items.
  const Groups = {
    of(groups, id) { return groups.findIndex((g) => g.includes(id)); },
    // The ids given plus every member of the groups they touch.
    grow(groups, ids) {
      const out = new Set(ids);
      for (const g of groups) if (g.some((id) => out.has(id))) for (const id of g) out.add(id);
      return out;
    },
    // One new group made of `ids` (taken out of the groups they were in). Fewer than two ids: nothing changes.
    make(groups, ids) {
      const set = new Set(ids);
      if (set.size < 2) return groups.map((g) => g.slice());
      return groups.map((g) => g.filter((id) => !set.has(id))).filter((g) => g.length > 1).concat([[...set]]);
    },
    // Dissolves every group touched by `ids`.
    split(groups, ids) { const set = new Set(ids); return groups.filter((g) => !g.some((id) => set.has(id))).map((g) => g.slice()); },
    // Forgets the items that no longer exist.
    prune(groups, items) { const live = new Set(items.map((i) => i.id)); return groups.map((g) => g.filter((id) => live.has(id))).filter((g) => g.length > 1); },
    toIndexes(groups, items) {
      const at = new Map(items.map((it, i) => [it.id, i]));
      return groups.map((g) => g.filter((id) => at.has(id)).map((id) => at.get(id)).sort((a, b) => a - b)).filter((g) => g.length > 1);
    },
    // Stored positions -> ids; anything that does not fit the items (damaged, another project) is dropped.
    fromIndexes(list, items) {
      const out = [], used = new Set();
      for (const g of (Array.isArray(list) ? list : [])) {
        if (!Array.isArray(g)) continue;
        const ids = [];
        for (const i of g) if (Number.isInteger(i) && i >= 0 && i < items.length && !used.has(i)) { used.add(i); ids.push(items[i].id); }
        if (ids.length > 1) out.push(ids);
      }
      return out;
    },
  };

  // ---- measures --------------------------------------------------------------------------------------------
  // The free distance between a box and the four sides of a zone, along the zone's own axes:
  // [{ d (metres, negative when the box passes the side), a: [x, y] on the box, b: [x, y] on the side }].
  function clearances(zone, box) {
    const a = rad(zone.angle || 0), c = Math.cos(a), s = Math.sin(a);
    const uv = corners(box).map(([x, y]) => { const dx = x - zone.x, dy = y - zone.y; return [dx * c + dy * s, -dx * s + dy * c]; });
    const us = uv.map((p) => p[0]), vs = uv.map((p) => p[1]);
    const u0 = Math.min(...us), u1 = Math.max(...us), v0 = Math.min(...vs), v1 = Math.max(...vs), um = (u0 + u1) / 2, vm = (v0 + v1) / 2;
    const w = (u, v) => [zone.x + u * c - v * s, zone.y + u * s + v * c];
    return [
      { d: r2(u0 + zone.hx), a: w(u0, vm), b: w(-zone.hx, vm) }, { d: r2(zone.hx - u1), a: w(u1, vm), b: w(zone.hx, vm) },
      { d: r2(v0 + zone.hy), a: w(um, v0), b: w(um, -zone.hy) }, { d: r2(zone.hy - v1), a: w(um, v1), b: w(um, zone.hy) },
    ];
  }
  // The width and depth covered by several boxes, along the axes of `angle` (degrees): { w, d }.
  function extent(boxes, angle) {
    const a = rad(angle || 0), c = Math.cos(a), s = Math.sin(a);
    let u0 = Infinity, u1 = -Infinity, v0 = Infinity, v1 = -Infinity;
    for (const b of boxes) for (const [x, y] of corners(b)) {
      const u = x * c + y * s, v = -x * s + y * c;
      u0 = Math.min(u0, u); u1 = Math.max(u1, u); v0 = Math.min(v0, v); v1 = Math.max(v1, v);
    }
    return boxes.length ? { w: r2(u1 - u0), d: r2(v1 - v0) } : { w: 0, d: 0 };
  }

  // ---- changes between two projects (what "Send to the game" would do) ------------------------------------
  // base: the home as the game last exported it; next: the project about to be sent. Both are checked projects.
  // Items carry no identity in the format, so the count is made on their rows: a row found as it is on both
  // sides is unchanged; of what is left, pieces of the same model on both sides count as modified (moved,
  // turned or relit), the rest as added or removed. Partitions: the same, without the model.
  // walls.untouched: `next` says nothing about partitions, so the game keeps the ones it has.
  function diff(base, next) {
    const rows = (p) => (p.items || []).map((it) => [p.models[it[0] - 1], [r2(it[1]), r2(it[2]), r2(it[3]), angle360(it[4]), it[5] || 0].join(',')]);
    const tally = (list) => { const m = new Map(); for (const k of list) m.set(k, (m.get(k) || 0) + 1); return m; };
    // multiset difference: what of `a` has no twin in `b`, and how many twins there were
    const pair = (a, b) => {
      const left = tally(b), rest = [];
      let same = 0;
      for (const k of a) { const n = left.get(k) || 0; if (n > 0) { left.set(k, n - 1); same++; } else rest.push(k); }
      const other = [];
      for (const [k, n] of left) for (let i = 0; i < n; i++) other.push(k);
      return { same, rest, other };
    };
    const a = rows(next), b = rows(base);
    const exact = pair(a.map((r) => r.join('|')), b.map((r) => r.join('|')));
    const model = (k) => k.slice(0, k.indexOf('|'));
    const byModel = pair(exact.rest.map(model), exact.other.map(model));
    const items = { added: byModel.rest.length, modified: byModel.same, removed: byModel.other.length, unchanged: exact.same };
    let walls;
    if (!Array.isArray(next.walls)) walls = { untouched: true, added: 0, modified: 0, removed: 0, unchanged: 0 };
    else {
      // a partition with another door is another partition
      const keys = (q) => { const l = Array.isArray(q.walls) ? q.walls : [], d = Array.isArray(q.doors) ? q.doors : []; return l.map((row, i) => row.join(',') + d.filter((r) => r[0] === i + 1).map((r) => '|' + r.slice(1).join(',')).join('')); };
      const w = pair(keys(next), keys(base));
      const modified = Math.min(w.rest.length, w.other.length);
      walls = { untouched: false, added: w.rest.length - modified, modified, removed: w.other.length - modified, unchanged: w.same };
    }
    const finish = JSON.stringify(finishOf(base.finish)) !== JSON.stringify(finishOf(next.finish));      // the materials differ
    return { items, walls, finish, same: !finish && items.added + items.modified + items.removed + walls.added + walls.modified + walls.removed === 0 };
  }


  // ---- buildings: one volume shared between apartments (the same rules as core/vcl_buildings.luau) ---------
  // A building comes with its geometry and, when it was measured in game, with ready-made layouts, each with one
  // empty project per apartment (studio/js/buildings-data.js, generated from the game's own code). Any other
  // layout is composed here with the game's own computation (Layouts, below). Here: which layout is chosen,
  // which homes that gives, and what a change of room does to a project already furnished.
  // A unit is "<door>:<ready-made room>" or "<door>:c<left>_<right>_<depth>" (a custom room, in centimetres).
  const LAYOUT_UNIT = '\\d+:(?:\\d+|c-?\\d+_-?\\d+_\\d+)';
  const LAYOUT_TEXT = new RegExp('^1/' + LAYOUT_UNIT + '(?:,' + LAYOUT_UNIT + ')*/(-?\\d+(,-?\\d+)*)?$');
  const close = (a, b, tol) => Math.abs((a || 0) - (b || 0)) <= tol;
  // Do two projects describe the same room (limits, levels and origin)?
  function sameRoom(p, q) {
    const za = p.zones || [], zb = q.zones || [], fa = p.floors || [], fb = q.floors || [], oa = p.frame || {}, ob = q.frame || {};
    return za.length === zb.length && fa.length === fb.length
      && za.every((z, i) => (z.kind || 'interior') === (zb[i].kind || 'interior') && ['x', 'y', 'hx', 'hy', 'zmin', 'zmax'].every((k) => close(z[k], zb[i][k], 0.005)) && close(z.angle, zb[i].angle, 0.05))
      && fa.every((f, i) => close(f.z, fb[i].z, 0.005) && close(f.height, fb[i].height, 0.005))
      && ['x', 'y', 'z'].every((k) => close(oa[k], ob[k], 0.005)) && close(oa.heading, ob.heading, 0.00005);
  }
  // A project moved into another room of the same home: the room (limits, levels, origin, name) comes from
  // `template`, everything the player made (furniture, partitions) is kept where it is, even outside the room.
  function refit(p, template) {
    const copy = JSON.parse(JSON.stringify(p)), t = JSON.parse(JSON.stringify(template));
    copy.zones = t.zones || []; copy.floors = t.floors || []; copy.frame = t.frame;
    copy.property = { id: p.property.id, name: t.property.name || p.property.name };
    delete copy.entry; delete copy.lift;                            // they were places in the other room
    if (copy.meta && copy.meta.extra !== undefined) { copy.meta = Object.assign({}, copy.meta); delete copy.meta.extra; }      // told of the other home
    // the note of a project describes its room (measured in game, or computed): it follows the room
    const note = t.meta && typeof t.meta.note === 'string' ? t.meta.note : null;
    if (note) copy.meta = Object.assign({}, copy.meta, { note }); else if (copy.meta) delete copy.meta.note;
    return copy;
  }
  // What the game would leave out of a document: { items, walls } (pieces whose centre is outside the home,
  // partitions with an end outside). The same checks as the "Check" panel.
  function outside(doc, defOf) {
    return { items: audit(doc, defOf).outside.size, walls: (doc.walls || []).filter((w) => !wallInside(doc.zones, w)).length };
  }
  // ---- layouts: the game's own computation (core/vcl_buildings.luau), ported line for line ----------------------
  // A building row (js/buildings-data.js) carries what the computation needs: geo (axis, floor, depth, hall,
  // door, height), rules (the room builder's margins), doors (x, y, lo, hi from that door, unit) and kits (the
  // ready-made rooms: w, kd). Same operations in the same order as the Luau, so both find the same numbers;
  // tests/studio/layout-vectors.json (written by the game's code) is the reference. The game has the last word.
  const r3 = (v) => Math.floor(v * 1000 + 0.5) / 1000;
  const TAU = Math.PI * 2;
  const normAngle = (a) => { a = a % TAU; if (a < 0) a += TAU; return a >= TAU ? 0 : a; };
  const doorOf = (b, n) => (Number.isInteger(n) && n >= 1 ? b.doors[n - 1] : undefined);
  const kitOf = (b, n) => (Number.isInteger(n) && n >= 1 ? b.kits[n - 1] : undefined);
  const isCustom = (u) => !!u && (u.kit === undefined || u.kit === null);
  // The smallest custom room the game accepts (the row's own numbers; rows from before custom rooms: 3 x 3 m).
  const minWidth = (b) => (num(b.rules.min_width) ? b.rules.min_width : 3);
  const minDepth = (b) => (num(b.rules.min_depth) ? b.rules.min_depth : 3);
  const cmUp = (v) => Math.ceil(v * 100 - 1e-6) / 100, cmDown = (v) => Math.floor(v * 100 + 1e-6) / 100;
  const cm = (v) => Math.round(v * 100) / 100;
  const Layouts = {
    VERSION: '1',
    // Why a layout is refused, in plain words, by the game's code.
    REASONS: {
      newer: 'This layout was written for a newer version of the game files.',
      damaged: 'This layout cannot be read.',
      no_unit: 'Choose a room behind at least one door.',
      bad_door: 'This building has no such door.',
      bad_kit: 'This room is not one of the ready-made rooms.',
      no_depth: 'This room is deeper than the space behind the wall.',
      twice: 'A door can lead to one apartment only.',
      parties: 'There must be exactly one party line between two neighbouring apartments.',
      party_order: 'A party line must stand between the two doors it separates.',
      no_fit: 'These rooms do not fit side by side behind these doors.',
      mixed: 'A layout is made of ready-made rooms or of custom rooms, not both.',
      too_small: 'A custom room must be at least 3 m wide and 3 m deep.',
      no_door: 'A custom room must have its own door in its front wall: it must reach at least 0.55 m on each side of the middle of the door.',
      overlap: 'Two custom rooms stand on the same stretch of wall (they need 0.27 m between them).',
    },
    // The same codes, said for custom rooms where the sentence differs.
    CUSTOM_REASONS: {
      no_depth: 'A custom room is deeper than the space behind the wall.',
      no_fit: 'A custom room goes past the end of the empty volume (it must stop 0.13 m before it).',
      parties: 'A layout of custom rooms has no party line: each room says where it stands.',
    },
    // `text`: the layout text the code is about, when known (a custom layout has its own wording).
    reason(code, text) {
      const custom = typeof text === 'string' && text.indexOf(':c') >= 0;
      return (custom && Layouts.CUSTOM_REASONS[code]) || Layouts.REASONS[code] || ('Refused (' + code + ').');
    },
    isCustom,
    // Position of a door along the wall (0 at the first door).
    at(b, n) {
      const d = doorOf(b, n), o = b.doors[0];
      if (!d) return null;
      const rx = b.geo.uy, ry = -b.geo.ux;
      return r3((d.x - o.x) * rx + (d.y - o.y) * ry);
    },
    // Text -> { plan: { units: [{ door, kit } or { door, left, right, depth } (a custom room, metres)], parties: [s] } },
    // or { code }.
    decode(text) {
      if (typeof text !== 'string' || text.length > 120) return { code: 'damaged' };
      const m = /^(\d+)\/([\d:,c_-]*)\/([-\d,]*)$/.exec(text);
      if (!m) return { code: 'damaged' };
      if (m[1] !== Layouts.VERSION) return { code: 'newer' };
      const plan = { units: [], parties: [] };
      for (const part of m[2].split(',')) {
        const u = /^(\d+):(\d+)$/.exec(part);
        if (u) { plan.units.push({ door: Number(u[1]), kit: Number(u[2]) }); continue; }
        const c = /^(\d+):c(-?\d+)_(-?\d+)_(\d+)$/.exec(part);
        if (!c) return { code: 'damaged' };
        plan.units.push({ door: Number(c[1]), left: Number(c[2]) / 100, right: Number(c[3]) / 100, depth: Number(c[4]) / 100 });
      }
      if (m[3] !== '') {
        for (const part of m[3].split(',')) {
          if (!/^-?\d+$/.test(part)) return { code: 'damaged' };
          plan.parties.push(Number(part) / 100);
        }
      }
      return { plan };
    },
    encode(plan) {
      const n = (v) => String(Math.floor(v * 100 + 0.5) + 0);          // + 0: never "-0"
      return Layouts.VERSION + '/' + plan.units.map((u) => u.door + ':' + (isCustom(u) ? 'c' + n(u.left) + '_' + n(u.right) + '_' + n(u.depth) : u.kit)).join(',')
        + '/' + (plan.parties || []).map((p) => String(Math.floor(p * 100 + 0.5))).join(',');
    },
    // Where a room of this kit may stand behind a door whose span is lo..hi (from that door): [lowest, highest]
    // position of its centre, or null when it does not fit.
    fit(b, kit, lo, hi) {
      const k = kitOf(b, kit);
      if (!k) return null;
      const R = b.rules, half = b.geo.door / 2 - R.slack;
      const cmin = Math.max(lo + R.side + k.w / 2, half - k.w / 2);
      const cmax = Math.min(hi - R.side - k.w / 2, k.w / 2 - half);
      if (cmin > cmax + 1e-6 || k.kd + R.front > b.geo.depth) return null;
      return [cmin, Math.max(cmin, cmax)];
    },
    // Is this ready-made room too deep for the building (the game's "no_depth")?
    tooDeep(b, kit) { const k = kitOf(b, kit); return !!k && k.kd + b.rules.front > b.geo.depth + 0.005; },
    // Where the party line between two neighbouring doors may be, for these two rooms: [lowest, highest] or null.
    partyRange(b, left, leftKit, right, rightKit) {
      const sl = Layouts.at(b, left), sr = Layouts.at(b, right), kl = kitOf(b, leftKit), kr = kitOf(b, rightKit);
      if (sl === null || sr === null || !kl || !kr || sl >= sr) return null;
      const R = b.rules, half = b.geo.door / 2 - R.slack;
      let lowest = sl + half + R.side, highest = sr - half - R.side;
      const fr = Layouts.fit(b, rightKit, doorOf(b, right).lo, doorOf(b, right).hi);
      if (!fr) return null;
      highest = Math.min(highest, sr + fr[1] - kr.w / 2 - R.side);
      const fl = Layouts.fit(b, leftKit, doorOf(b, left).lo, doorOf(b, left).hi);
      if (!fl) return null;
      lowest = Math.max(lowest, sl + fl[0] + kl.w / 2 + R.side);
      if (lowest > highest + 1e-6) return null;
      return [r2(lowest + 0.004), r2(highest - 0.004)];
    },
    // Checks a layout and places every room: { units: [{ door, kit, unit, at, lo, hi, shift }] } from the first
    // door on, or { code }.
    // A custom room adds: custom: true, width, depth, left, right (its edges from its own door), and no kit.
    // Its codes: "mixed", "too_small", "no_door", "no_fit" (it leaves the volume), "overlap".
    solve(b, plan) {
      if (!plan || !Array.isArray(plan.units) || plan.units.length === 0) return { code: 'no_unit' };
      if (plan.units.some((u) => u && typeof u === 'object' && isCustom(u))) return Layouts.solveCustom(b, plan);
      const seen = new Set(), list = [];
      for (const u of plan.units) {
        if (!u || !doorOf(b, u.door)) return { code: 'bad_door' };
        if (!kitOf(b, u.kit)) return { code: 'bad_kit' };
        if (kitOf(b, u.kit).kd + b.rules.front > b.geo.depth + 0.005) return { code: 'no_depth' };
        if (seen.has(u.door)) return { code: 'twice' };
        seen.add(u.door);
        list.push({ door: u.door, kit: u.kit, unit: doorOf(b, u.door).unit, at: Layouts.at(b, u.door) });
      }
      list.sort((x, y) => x.at - y.at);
      const parties = (plan.parties || []).slice().sort((x, y) => x - y);
      if (parties.length !== list.length - 1) return { code: 'parties' };
      for (let i = 0; i < list.length; i++) {
        const u = list[i], own = doorOf(b, u.door);
        const left = i > 0 ? parties[i - 1] : u.at + own.lo, right = i < list.length - 1 ? parties[i] : u.at + own.hi;
        if (left >= u.at || right <= u.at) return { code: 'party_order' };
        u.lo = r2(left - u.at); u.hi = r2(right - u.at);
        const c = Layouts.fit(b, u.kit, u.lo, u.hi);
        if (!c) return { code: 'no_fit' };
        u.shift = r2(Math.max(c[0], Math.min(c[1], (u.lo + u.hi) / 2)));
      }
      list.sort((x, y) => x.door - y.door);
      return { units: list };
    },
    // One custom room as the game places it, unchecked: the span given to the room builder is the room plus the
    // space the builder keeps on each side; the builder puts a room in the middle of its span.
    customUnit(b, u) {
      const R = b.rules;
      return { door: u.door, unit: doorOf(b, u.door).unit, at: Layouts.at(b, u.door), custom: true, width: r2(u.right - u.left), depth: r2(u.depth),
        lo: r3(u.left - R.side), hi: r3(u.right + R.side), shift: r3((u.left + u.right) / 2), left: u.left, right: u.right };
    },
    // The game's solve_custom, line for line.
    solveCustom(b, plan) {
      const seen = new Set(), list = [], R = b.rules, half = b.geo.door / 2 - R.slack;
      for (const u of plan.units) {
        if (!u || typeof u !== 'object' || !doorOf(b, u.door)) return { code: 'bad_door' };
        if (!isCustom(u) || typeof u.left !== 'number' || typeof u.right !== 'number' || typeof u.depth !== 'number') return { code: 'mixed' };
        if (seen.has(u.door)) return { code: 'twice' };
        seen.add(u.door);
        const own = doorOf(b, u.door), width = u.right - u.left;
        if (width < minWidth(b) - 1e-6 || u.depth < minDepth(b) - 1e-6) return { code: 'too_small' };
        if (u.depth > b.geo.depth + 0.005) return { code: 'no_depth' };
        if (u.left > -half + 1e-6 || u.right < half - 1e-6) return { code: 'no_door' };
        // half a centimetre of grace: edges are written in whole centimetres, the volume is measured in millimetres
        if (u.left - R.side < own.lo - 0.005 || u.right + R.side > own.hi + 0.005) return { code: 'no_fit' };
        list.push(Layouts.customUnit(b, u));
      }
      if ((plan.parties || []).length !== 0) return { code: 'parties' };
      list.sort((x, y) => x.at - y.at);
      for (let i = 1; i < list.length; i++) if (list[i - 1].at + list[i - 1].hi > list[i].at + list[i].lo + 1e-6) return { code: 'overlap' };
      list.sort((x, y) => x.door - y.door);
      return { units: list };
    },
    // ---- custom rooms: what the composer needs (not in the game: the game only checks) ------------------------
    // How far the edges of the custom room behind `door` can go while the other rooms of `units` stay where they
    // are, in whole centimetres measured from that door: { lo, hi (the furthest left and right edges), doorLeft,
    // doorRight (the room must reach these to hold its door), depth: [min, max], minWidth, and, when the door has
    // a room in `units`, left: [min, max] and right: [min, max] for its own edges, the other edge staying }.
    // Every limit is one the game's check accepts (tried against its own inequalities).
    limits(b, units, door) {
      const R = b.rules, own = doorOf(b, door), at = Layouts.at(b, door), half = b.geo.door / 2 - R.slack, mw = minWidth(b);
      const others = (units || []).filter((o) => o && o.door !== door && isCustom(o) && doorOf(b, o.door)).map((o) => ({ at: Layouts.at(b, o.door), left: o.left, right: o.right }));
      const leftOk = (v) => !(v - R.side < own.lo - 0.005) && others.every((o) => o.at > at || !(o.at + r3(o.right + R.side) > at + r3(v - R.side) + 1e-6));
      const rightOk = (v) => !(v + R.side > own.hi + 0.005) && others.every((o) => o.at < at || !(at + r3(v + R.side) > o.at + r3(o.left - R.side) + 1e-6));
      let lo = own.lo + R.side - 0.005, hi = own.hi - R.side + 0.005;
      for (const o of others) { if (o.at < at) lo = Math.max(lo, o.at + o.right + 2 * R.side - at); else hi = Math.min(hi, o.at + o.left - 2 * R.side - at); }
      lo = cmUp(lo); hi = cmDown(hi);
      for (let k = 0; k < 3 && !leftOk(lo); k++) lo = cm(lo + 0.01);
      for (let k = 0; k < 3 && !rightOk(hi); k++) hi = cm(hi - 0.01);
      const out = { lo, hi, doorLeft: cmDown(-half), doorRight: cmUp(half), depth: [cmUp(minDepth(b)), cmDown(b.geo.depth + 0.005)], minWidth: mw };
      const me = (units || []).find((o) => o && o.door === door && isCustom(o));
      if (me) { out.left = [lo, Math.min(out.doorLeft, cmDown(me.right - mw))]; out.right = [Math.max(out.doorRight, cmUp(me.left + mw)), hi]; }
      return out;
    },
    // A custom room of about w x d metres behind `door`, centred on `centre` (from the door) as far as the volume,
    // the door and the other rooms allow: { left, right, depth } in whole centimetres, or null when no room of the
    // smallest size can stand there.
    place(b, units, door, w, d, centre) {
      if (!doorOf(b, door)) return null;
      const lim = Layouts.limits(b, (units || []).filter((o) => o.door !== door), door);
      if (lim.hi - lim.lo < lim.minWidth - 1e-9 || lim.lo > lim.doorLeft || lim.hi < lim.doorRight || lim.depth[1] < lim.depth[0]) return null;
      w = cm(Math.min(Math.max(w, lim.minWidth), lim.hi - lim.lo));
      const low = Math.max(lim.lo, lim.doorRight - w), high = Math.min(lim.doorLeft, lim.hi - w);
      const left = cm(Math.min(high, Math.max(low, cm((centre || 0) - w / 2))));
      return { left, right: cm(left + w), depth: cm(Math.min(lim.depth[1], Math.max(lim.depth[0], d))) };
    },
    // The rooms of a custom plan as they would be drawn, even when the game would refuse the plan: one unit per
    // room whose door exists, with its name and price.
    draftUnits(b, plan) {
      return ((plan && plan.units) || []).filter((u) => u && isCustom(u) && doorOf(b, u.door) && [u.left, u.right, u.depth].every(num))
        .map((u) => { const s = Layouts.customUnit(b, u), h = Layouts.home(b, s); return Object.assign(s, { name: h.name, price: h.price, measured: false }); })
        .sort((x, y) => x.door - y.door);
    },
    // The property definition of one solved unit (the part the Studio uses: no description, no shell).
    // `known`: the catalog entry this apartment already has ({ entry, frame, ... }): its frame is kept to the digit.
    definition(b, u, known) {
      const g = b.geo, R = b.rules, d = doorOf(b, u.door);
      const k = u.custom ? { name: 'Custom room ' + u.width.toFixed(1) + ' x ' + u.depth.toFixed(1) + ' m', w: u.width, kd: u.depth - R.front } : kitOf(b, u.kit);
      let entry = { x: r2(d.x - g.ux * g.hall), y: r2(d.y - g.uy * g.hall), z: g.floor + 1 };
      let heading = r3(Math.atan2(-g.ux, g.uy));
      let frame = { x: r2(entry.x + g.ux * R.back), y: r2(entry.y + g.uy * R.back), z: entry.z, heading, n: 1 };
      if (known && known.frame) {
        const f = known.frame, e = known.entry || entry;
        entry = { x: e.x, y: e.y, z: e.z };
        frame = { x: f.x, y: f.y, z: f.z, heading: f.heading, n: f.n || 1 };
        heading = f.heading;
      }
      const world = (x, y) => [r2(frame.x + x * g.uy + y * g.ux), r2(frame.y + x * -g.ux + y * g.uy)];
      const front = g.hall - R.back, depth = k.kd + R.front;
      const y1 = front + R.wall, y2 = front + depth;
      const c = world(u.shift, (y1 + y2) / 2), h = world(0, (y1 - R.back) / 2);
      const zmin = r2(g.floor - 0.3), zmax = r2(g.floor + 4.1), area = k.w * depth;
      const m = b.measured;
      const measured = !u.custom && !!m && m.door === u.door && m.kit === u.kit && Math.abs(u.lo - d.lo) < 0.005 && Math.abs(u.hi - d.hi) < 0.005;
      return {
        id: u.unit, name: b.name + ' - Apartment ' + u.door, building: b.id,
        price: Math.max(5000, Math.floor(area * R.rate / 5000 + 0.5) * 5000),
        entry, frame,
        interior: [
          { x: c[0], y: c[1], hx: r2(k.w / 2 + R.margin), hy: r2((y2 - y1) / 2 + R.margin), heading, zmin, zmax },
          { x: h[0], y: h[1], hx: 0.75, hy: r2((y1 + R.back) / 2), heading, zmin, zmax },
        ],
        levels: [{ z: -1.0, height: g.height }],
        measured, custom: u.custom === true, size: { width: k.w, depth: r2(depth), height: g.height },
      };
    },
    // The home the game's catalog has for a solved unit: the apartment that is exactly the one measured in game
    // keeps its hand-written entry; any other is computed (and keeps a name set by hand).
    home(b, u) {
      const keep = (b.known || {})[u.unit] || null, def = Layouts.definition(b, u, keep);
      if (keep && def.measured) {
        return { id: u.unit, name: keep.name, building: b.id, price: keep.price !== undefined ? keep.price : def.price, entry: keep.entry || def.entry,
          frame: keep.frame, interior: keep.interior || def.interior, levels: keep.levels || def.levels, measured: true, kept: keep };
      }
      if (keep && keep.name) def.name = keep.name;
      return def;
    },
    // The empty project of a home, as core/vcl_project.luau builds it (zones from the world into the frame).
    project(home) {
      const note = home.measured ? 'Measured in the game.' : 'Computed room: not yet seen in the game.';
      if (home.kept && home.kept.project) {
        const p = JSON.parse(JSON.stringify(home.kept.project));
        p.meta = { app: 'VCL Studio', note };
        return p;
      }
      const f = home.frame, cos = Math.cos(f.heading || 0), sin = Math.sin(f.heading || 0);
      return {
        format: FORMAT, version: 1, property: { id: home.id, name: home.name || home.id },
        frame: { x: r2(f.x), y: r2(f.y), z: r2(f.z), heading: Math.floor(f.heading * 10000 + 0.5) / 10000 },
        zones: home.interior.map((z) => {
          const dx = z.x - f.x, dy = z.y - f.y, lh = normAngle((z.heading || 0) - (f.heading || 0));
          return { kind: 'interior', x: r2(dx * cos + dy * sin), y: r2(-dx * sin + dy * cos), hx: r2(z.hx), hy: r2(z.hy),
            angle: r1(normAngle(lh) * 180 / Math.PI), zmin: r2(z.zmin - f.z), zmax: r2(z.zmax - f.z) };
        }),
        floors: home.levels.map((l, i) => ({ name: 'Level ' + (i + 1), z: r2(l.z), height: r2(l.height) })),
        models: [], items: [], meta: { app: 'VCL Studio', note },
      };
    },
    // A name for a layout, in the words of the ready-made list.
    label(b, units, parties) {
      // a custom room: its size and where it stands from its own door ("3.20 m left to 2.75 m right")
      const name = (u) => (isCustom(u) ? 'Custom room ' + r2(u.right - u.left).toFixed(2) + ' × ' + u.depth.toFixed(2) + ' m' : kitOf(b, u.kit).name);
      const where = (u) => (isCustom(u) ? ', ' + (-u.left).toFixed(2) + ' m left to ' + u.right.toFixed(2) + ' m right' : '');
      if (units.length === 1) return '1 apartment: ' + name(units[0]) + (isCustom(units[0]) ? ' (door ' + units[0].door + where(units[0]) + ')' : (b.doors.length > 1 && (b.verified === false || units[0].door !== 1) ? ' (door ' + units[0].door + ')' : ''));
      return units.length + ' apartments: ' + units.map((u) => name(u) + ' (door ' + u.door + where(u) + ')').join(' + ')
        + ((parties || []).length ? ', separated at ' + parties.map((p) => p.toFixed(2) + ' m').join(' and ') : '');
    },
    // A layout text -> { ok: true, text, label, units: [{ door, kit, unit, at, lo, hi, shift, name, price,
    // measured, project }], parties } as the game would build it, or { ok: false, code, text }.
    compose(b, text) {
      const d = Layouts.decode(text);
      if (!d.plan) return { ok: false, code: d.code, text };
      const s = Layouts.solve(b, d.plan);
      if (!s.units) return { ok: false, code: s.code, text };
      const parties = d.plan.parties.slice().sort((x, y) => x - y);
      const units = s.units.map((u) => { const h = Layouts.home(b, u); return Object.assign({}, u, { name: h.name, price: h.price, measured: h.measured, project: Layouts.project(h) }); });
      return { ok: true, composed: true, text, label: Layouts.label(b, units, parties), units, parties };
    },
    // ---- composing: which rooms behind which doors, and where the party lines may stand --------------------
    // picks: [{ door, kit }] in any order. Each unit, left to right along the wall, with the smallest right limit
    // it needs for a given left limit, and the largest left limit for a given right limit.
    chain(b, picks) {
      const R = b.rules, half = b.geo.door / 2 - R.slack;
      return picks.map((p) => ({ door: p.door, kit: p.kit, at: Layouts.at(b, p.door), d: doorOf(b, p.door), k: kitOf(b, p.kit) }))
        .sort((x, y) => x.at - y.at)
        .map((u) => Object.assign(u, {
          rmin: (L) => u.at + Math.max(L - u.at + R.side + u.k.w / 2, half - u.k.w / 2) + u.k.w / 2 + R.side,
          lmax: (Rt) => u.at + Math.min(Rt - u.at - R.side - u.k.w / 2, u.k.w / 2 - half) - u.k.w / 2 - R.side,
        }));
    },
    // The widest range each party line can have when the others give way: [[lowest, highest], ...] (one per
    // pair of neighbours, left to right), or null when the rooms cannot stand side by side. For two apartments
    // this is the game's own party range.
    ranges(b, picks) {
      if (!picks.length || picks.some((p) => !doorOf(b, p.door) || !kitOf(b, p.kit))) return null;
      const c = Layouts.chain(b, picks), n = c.length, low = [], high = [];
      if (c.some((u) => !Layouts.fit(b, u.kit, u.d.lo, u.d.hi))) return null;
      for (let i = 0; i < n - 1; i++) low[i] = c[i].rmin(i ? low[i - 1] : c[0].at + c[0].d.lo);
      for (let i = n - 2; i >= 0; i--) high[i] = c[i + 1].lmax(i < n - 2 ? high[i + 1] : c[n - 1].at + c[n - 1].d.hi);
      for (let i = 0; i < n - 1; i++) if (low[i] > high[i] + 1e-6) return null;
      return low.map((v, i) => [r2(v + 0.004), r2(high[i] - 0.004)]);
    },
    // The plan a choice of rooms starts with: every party line in the middle of its range (the rule of the
    // game's ready-made list). { plan, text } or { code }.
    start(b, picks) {
      const units = picks.slice().sort((x, y) => x.door - y.door).map((p) => ({ door: p.door, kit: p.kit }));
      if (!units.length) return { code: 'no_unit' };
      const first = Layouts.solve(b, { units, parties: new Array(Math.max(0, units.length - 1)).fill(0) });
      if (first.code && first.code !== 'party_order' && first.code !== 'no_fit') return { code: first.code };
      const ranges = Layouts.ranges(b, units);
      if (!ranges) return { code: 'no_fit' };
      const parties = ranges.map((r) => r2((r[0] + r[1]) / 2));
      if (parties.length > 1) {
        // three apartments or more: the middles can miss each other by the rounding to the centimetre when the
        // rooms have no play; each line is then pushed just far enough for its room (never for two apartments,
        // where the rule is exactly the game's)
        const c = Layouts.chain(b, units), n = c.length;
        for (let i = 1; i < n - 1; i++) parties[i] = Math.max(parties[i], Math.ceil((c[i].rmin(parties[i - 1]) - 1e-6) * 100) / 100);
        for (let i = n - 3; i >= 0; i--) parties[i] = Math.min(parties[i], Math.floor((c[i + 1].lmax(parties[i + 1]) + 1e-6) * 100) / 100);
      }
      const plan = { units, parties: parties.map(r2) };
      if (!Layouts.solve(b, plan).units) return { code: Layouts.solve(b, plan).code };
      return { plan, text: Layouts.encode(plan) };
    },
    // How far party line `i` (left to right) can move while the other lines stay where they are: [lowest,
    // highest] in whole centimetres, both accepted by the computation, or null.
    rangeAt(b, plan, i) {
      const c = Layouts.chain(b, plan.units), parties = plan.parties.slice().sort((x, y) => x - y), n = c.length;
      if (i < 0 || i > n - 2) return null;
      const ok = (v) => { const q = parties.slice(); q[i] = v; return !!Layouts.solve(b, { units: plan.units, parties: q }).units; };
      let lo = Math.ceil((c[i].rmin(i ? parties[i - 1] : c[0].at + c[0].d.lo) - 1e-6) * 100) / 100;
      let hi = Math.floor((c[i + 1].lmax(i < n - 2 ? parties[i + 1] : c[n - 1].at + c[n - 1].d.hi) + 1e-6) * 100) / 100;
      for (let k = 0; k < 4 && lo <= hi && !ok(lo); k++) lo = r2(lo + 0.01);
      for (let k = 0; k < 4 && lo <= hi && !ok(hi); k++) hi = r2(hi - 0.01);
      return lo <= hi && ok(lo) && ok(hi) ? [r2(lo), r2(hi)] : null;
    },
    // What the game's catalog writes by hand for the homes of a building: the map `known` ({ unit id: { name,
    // price, entry, frame, interior, levels } }, a frame never moves) and `measured` ({ door, kit }: the apartment
    // really measured in the game). The building row carries both; they are used as they are. Only a row from
    // before these fields is completed from the fixed list of the game and from its ready-made layouts.
    knownOf(b, fixed) {
      const given = !!b.known && typeof b.known === 'object';
      const known = given && !Array.isArray(b.known) ? Object.assign({}, b.known) : {};
      let measured = b.measured && Number.isInteger(b.measured.door) && Number.isInteger(b.measured.kit) ? { door: b.measured.door, kit: b.measured.kit } : null;
      if (given && (measured || b.measured !== undefined)) return { known, measured };
      if (!given) {
        for (const d of b.doors) {
          const p = (fixed || []).find((q) => q && q.property && q.property.id === d.unit);
          if (p) known[d.unit] = { name: p.property.name, frame: Object.assign({ n: 1 }, p.frame), project: p };
        }
      }
      for (const l of b.layouts || []) for (const u of l.units) {
        if (u.measured !== true) continue;
        if (!measured) measured = { door: u.door, kit: u.kit };
        if (!given && known[u.unit] && known[u.unit].price === undefined) known[u.unit].price = u.price;
      }
      return { known, measured };
    },
  };

  const IDS = new WeakMap();                  // building -> its home ids (asked for every home, with many buildings)
  const NO_LAYOUT = Object.freeze({ text: null, label: 'No apartment', units: Object.freeze([]), none: true });
  const Buildings = {
    NONE: NO_LAYOUT,
    valid(text) { return typeof text === 'string' && text.length <= 120 && LAYOUT_TEXT.test(text); },
    // Only well-formed buildings are kept; a layout whose apartments are not valid projects is dropped.
    // A building needs its geometry (to compose layouts) or ready-made layouts; a surveyed site has no layout
    // and no default: it has no apartment until one is composed. `fixed`: the fixed homes of the game, whose
    // frames the apartments of a building keep.
    list(data, fixed) {
      const whole = (b) => b && typeof b.id === 'string' && typeof b.name === 'string' && b.wall && num(b.wall.lo) && num(b.wall.hi) && Array.isArray(b.doors) && b.doors.length > 0 && Array.isArray(b.kits);
      const canCompose = (b) => !!b.geo && !!b.rules && ['ux', 'uy', 'floor', 'depth', 'hall', 'door', 'height'].every((k) => num(b.geo[k]))
        && ['side', 'front', 'slack', 'back', 'wall', 'margin', 'rate'].every((k) => num(b.rules[k])) && String(b.rules.version) === Layouts.VERSION
        && b.doors.every((d, i) => d && d.n === i + 1 && typeof d.unit === 'string' && ['x', 'y', 'lo', 'hi', 'at'].every((k) => num(d[k])))
        && b.kits.length > 0 && b.kits.every((k, i) => k && k.n === i + 1 && typeof k.name === 'string' && num(k.w) && num(k.kd));
      const seen = new Set();
      return (Array.isArray(data) ? data : []).filter(whole)
        .map((b) => Object.assign({}, b, { layouts: (Array.isArray(b.layouts) ? b.layouts : []).filter((l) => l && Buildings.valid(l.text) && Array.isArray(l.units) && l.units.length > 0
          && l.units.every((u) => u && typeof u.unit === 'string' && check(u.project).ok && u.project.property.id === u.unit)),
          verified: b.verified !== false, default: typeof b.default === 'string' ? b.default : null, compose: canCompose(b) }))
        .filter((b) => (b.layouts.length > 0 || b.compose) && !seen.has(b.id) && seen.add(b.id))
        .map((b) => Object.assign(b, b.compose ? Layouts.knownOf(b, fixed) : {}));
    },
    // A layout text exactly as asked: the ready-made one, else the one composed from the building's geometry;
    // null when the text is refused. null or undefined text: no apartment.
    exact(b, text) {
      if (text === null || text === undefined) return NO_LAYOUT;
      const ready = b.layouts.find((l) => l.text === text);
      if (ready) return ready;
      const made = b.compose && Buildings.valid(text) ? Layouts.compose(b, text) : null;
      return made && made.ok ? made : null;
    },
    // The layout a building has for a chosen text: that one when it can be built, else the building's default,
    // else none (a surveyed site nobody laid out yet).
    resolve(b, text) {
      return (typeof text === 'string' && Buildings.exact(b, text)) || b.layouts.find((l) => l.text === b.default) || (b.default === null || !b.layouts.length ? NO_LAYOUT : b.layouts[0]);
    },
    // The layout of a building for a chosen text: that one when the building has it, else its default, else its first.
    layout(b, text) { return b.layouts.find((l) => l.text === text) || b.layouts.find((l) => l.text === b.default) || b.layouts[0]; },
    // The stretch of wall a building's doors can use, in metres along the wall: [lowest, highest]. The row's own
    // wall, widened to what each door says it can reach (a survey may give the wall as seen from the first door).
    extent(b) {
      return [Math.min(b.wall.lo, ...b.doors.map((d) => r2(d.at + d.lo))), Math.max(b.wall.hi, ...b.doors.map((d) => r2(d.at + d.hi)))];
    },
    width(b) { const e = Buildings.extent(b); return r2(e[1] - e[0]); },
    // Every home id a building can give, whatever the layout.
    ids(b) {
      let out = IDS.get(b);
      if (!out) { out = new Set(b.doors.map((d) => d.unit)); for (const l of b.layouts) for (const u of l.units) out.add(u.unit); IDS.set(b, out); }
      return out;
    },
    // { building, unit } for a home id: unit is the apartment in the chosen layout, or null when that layout
    // does not have it. null when the id belongs to no building.
    find(buildings, chosen, id) {
      for (const b of buildings) if (Buildings.ids(b).has(id)) return { building: b, unit: Buildings.resolve(b, (chosen || {})[b.id]).units.find((u) => u.unit === id) || null };
      return null;
    },
    // The homes that exist: the apartments of each building's chosen layout take the place of the fixed homes
    // of that building; the other fixed homes are unchanged. Each is an empty project.
    homes(fixed, buildings, chosen) {
      const out = [], done = new Set();
      const emit = (b) => { if (done.has(b.id)) return; done.add(b.id); for (const u of Buildings.resolve(b, (chosen || {})[b.id]).units) out.push(u.project); };
      for (const p of fixed || []) {
        const b = buildings.find((q) => Buildings.ids(q).has(p.property.id));
        if (b) emit(b); else out.push(p);
      }
      for (const b of buildings) emit(b);
      return out;
    },
    // A plan of the volume for one layout, in metres: x along the wall (as in the data), y from the corridor
    // wall into the building. The entrance hall of each door is wall.hall deep; the volume starts behind it.
    sketch(b, layout) {
      const w = b.wall, kit = (n) => b.kits.find((k) => k.n === n) || { name: 'Room', w: 0, d: 0 }, ext = Buildings.extent(b);
      return { x0: ext[0], x1: ext[1], y1: r2(w.hall + w.depth), hall: w.hall,
        doors: b.doors.map((d) => ({ n: d.n, at: d.at, width: w.door, used: layout.units.some((u) => u.door === d.n) })),
        rooms: layout.units.map((u) => { const k = u.custom ? { name: 'Custom room', w: u.width, d: u.depth } : kit(u.kit); return { unit: u.unit, door: u.door, name: u.name, kit: k.name, w: k.w, d: k.d, area: r1(k.w * k.d), price: u.price, measured: u.measured === true,
          custom: u.custom === true,
          x0: r2(u.at + u.shift - k.w / 2), x1: r2(u.at + u.shift + k.w / 2), y0: w.hall, y1: r2(w.hall + k.d), span: [r2(u.at + u.lo), r2(u.at + u.hi)] }; }),
        // the party lines, left to right: where one apartment's share ends and its neighbour's starts
        // (custom rooms have none: each room says where it stands)
        parties: layout.units.some((u) => u.custom) ? [] : layout.units.slice().sort((p, q) => p.at - q.at).slice(0, -1).map((u) => r2(u.at + u.hi)) };
    },
  };

  return { Windows, Lift, Doors, FINISH_KEYS, FINISH_ID, ROOM_NAME, roomName, FORMAT, VERSION, WITH_PARKING, WITH_VILLA, MAX_ITEMS, WEIGHT_SEEN, weight, weightParts, HOME_MOST, UNSEEN, roomFor, fullText, keptText, FLAG, LIGHT_COLOURS, MESSAGES, r1, r2, angle360, rad,
    WALL, FINISHED, roomHeight, roomOf, WALL_MESSAGES, wallLength, wallRuns, wallStretches, CLOSING, wallCheck, wallPanels, wallCores, wallBuilt, wallRow, wallFromRow, wallInside, rooms,
    check, blank, expand, pack, unpack, inside, footprint, corners, overlap, boxInside, centreInside, snap,
    centroid, rotateGroup, align, distribute, series, parseRow, Catalog, History,
    makeComposition, checkComposition, placeComposition, Sets, audit, SAME_SPOT, ASIDE, twins, apart, WALK, walk, Plans, REMOTE, toRemote,
    Groups, clearances, extent, diff, sameRoom, refit, outside, Buildings, Layouts };
});
