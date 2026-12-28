// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: how far the doors of a home can turn, and what stops them. The rules are those of the game's own module,
// line for line (core/vcl_inner_doors.luau: wall_boxes, around, meets, sweep, measure, D.choices, D.ways); there is no
// second set of rules here. tests/studio/door_vectors.py compares both sides on random homes.
//
//   measure(doc, wall, index, defOf)  the door of one opening: where it stands and how far it opens each way
//   all(doc, defOf)                   the same for every inner door: [{ wall, index, d }]
//   front(doc, defOf)                 the front door of a room of our own: its arc, the arrival spot, what stands there
//   choices(wall, index, room)        the leaves this opening can take, the one that leaves the least open first
//   ways(doc, wall, index, model, defOf)  the hinges and sides that work there, the widest first
//   turner(...)                       a leaf that turns, for the 3D view
//   picture(model, hinge)             a drawing of a leaf, as an SVG text
// Lengths in metres, angles in radians, in the frame of the home. Nothing here changes a project.
// A door that slides (d.slides) goes along the face of its wall: its "angles" are the metres it has gone, d.wide the metres
// to go, d.least those under which the game leaves it out; it has one side, the face it slides on.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(() => require('./vcl-project.js'));
  else root.VCLDoors = factory(() => root.VCLProject);
})(typeof self !== 'undefined' ? self : globalThis, function (project) {
  'use strict';
  const { abs, cos, sin, max, min, PI } = Math, rad = (d) => d * PI / 180, deg = (a) => Math.round(a * 180 / PI);
  // D.TIME, D.WIDE, D.LEAST, D.STEP, D.LIFT, D.LARGEST, D.NEAR, D.TIP, D.FRAME of the game's module
  const RULES = { TIME: 0.8, WIDE: PI / 2, LEAST: rad(60), STEP: rad(4), LIFT: 0.012, LARGEST: 5, NEAR: 0.3, TIP: 0.04, FRAME: 1.22 };
  const WALL_TOP = 2.6;                             // how high a wall counts (wall_boxes)
  const SIGN = { in: 1, out: -1 };
  // The handle of every leaf of the list, read from their shapes: this far from the free edge, this high.
  const HANDLE = { edge: 0.07, up: 1 };
  // The front door of a room of our own (core/vcl_shell.luau): Shell.DOOR hangs at across = -0.55 m, 3 cm in front of
  // the wall, and turns into the room by 78 degrees, the last angle of E.SWING (core/vcl_entry.luau), on the side
  // drawn here when the street door has its handle on the right, on the other side when it is on the left; Shell.arrival is 1.2 m inside. zone: the floor kept clear, as wide as the
  // door, from the threshold to the far side of who arrives (0.3 m around the spot, as for "Circulation": P.WALK.RADIUS).
  const FRONT = { id: 'front', name: 'Front door', w: 1.1, h: 2.2, half: 0.027, across: -0.55, deep: 0.03, wide: rad(78), arrival: 1.2, zone: { half: 0.55, deep: 1.5 } };

  // ---- what stands in the way -------------------------------------------------------------------------------------
  // A box: { x, y, hx, hy, a, zmin, zmax } and what it is: item (its id), wall (the id of a partition) or side ('f' 'r'
  // 'b' 'l', an outer wall). own: the place of the partition in the list, -1 for an outer wall.
  function wallBoxes(doc) {
    const P = project(), out = [], room = P.roomOf(doc), levels = new Set();
    const add = (what, x1, y1, x2, y2, a, b, thick, z) => {
      const L = Math.sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2), ux = (x2 - x1) / L, uy = (y2 - y1) / L, mid = (a + b) / 2;
      out.push(Object.assign({ x: x1 + ux * mid, y: y1 + uy * mid, hx: (b - a) / 2, hy: thick, a: Math.atan2(uy, ux), zmin: z, zmax: z + WALL_TOP }, what));
    };
    (doc.walls || []).forEach((w, i) => {
      if (!(P.wallLength(w) > 0)) return;
      const z = w.z || 0, thick = P.FINISHED.PARTITIONS.some((q) => q.letter === w.style) ? 0.08 : P.WALL.THICK / 2;
      const paint = P.FINISHED.PARTITIONS.some((q) => q.letter === w.style && q.paint);
      for (const [a, b] of paint ? P.wallRuns(w) : P.wallStretches(w, thick === 0.08)) add({ own: i, wall: w.id }, w.x1, w.y1, w.x2, w.y2, a, b, thick, z);
      if (!room || levels.has(z)) return;
      levels.add(z);
      const l = -room.w / 2, r = room.w / 2, d = room.d;
      for (const [side, x1, y1, x2, y2, n] of [['f', l, -0.1, r, -0.1, room.w], ['b', l, d + 0.1, r, d + 0.1, room.w], ['l', l - 0.1, 0, l - 0.1, d, d], ['r', r + 0.1, 0, r + 0.1, d, d]]) add({ own: -1, side }, x1, y1, x2, y2, 0, n, 0.1, z);
    });
    return out;
  }
  // The pieces around a point; one whose collision is off, or that the catalogue does not know, stops nothing.
  function itemBoxes(items, defOf, x, y) {
    const P = project(), out = [];
    for (const it of items || []) {
      if (((it.flags | 0) & P.FLAG.GHOST) || !(abs(it.x - x) < RULES.LARGEST && abs(it.y - y) < RULES.LARGEST)) continue;
      const def = defOf(it.model);
      if (def) out.push(Object.assign(P.footprint(def, it), { item: it.id }));
    }
    return out;
  }
  // A leaf: { m: { w, h, half }, x, y, z (its hinge), base (its heading when closed), turn: 1 or -1, own }; one that slides
  // goes towards base, by wide at most.
  function around(r, boxes, out) {
    for (const b of boxes) {
      const dx = b.x - r.x, dy = b.y - r.y, reach = r.m.w + (r.slides ? r.wide : 0) + b.hx + b.hy;
      if (b.own !== r.own && dx * dx + dy * dy <= reach * reach && b.zmax > r.z + 0.03 && b.zmin < r.z + r.m.h) out.push({ x: dx, y: dy, hx: b.hx, hy: b.hy, c: cos(b.a), s: sin(b.a), of: b });
    }
    return out;
  }
  // The boxes the leaf meets at this angle (1 cm of overlap is let through).
  function meets(r, a, boxes) {
    const h = r.slides ? r.base : r.base + r.turn * a, mid = r.slides ? a + r.m.w / 2 : (RULES.NEAR + r.m.w - RULES.TIP) / 2, lx = r.slides ? r.m.w / 2 - 0.01 : (r.m.w - RULES.TIP - RULES.NEAR) / 2 - 0.01, ly = r.m.half - 0.01, c = cos(h), s = sin(h), mx = c * mid, my = s * mid;
    return boxes.filter((b) => {
      const dx = b.x - mx, dy = b.y - my, cc = abs(c * b.c + s * b.s), ss = abs(s * b.c - c * b.s);
      return abs(dx * c + dy * s) < lx + b.hx * cc + b.hy * ss && abs(dy * c - dx * s) < ly + b.hx * ss + b.hy * cc
        && abs(dx * b.c + dy * b.s) < b.hx + lx * cc + ly * ss && abs(dy * b.c - dx * b.s) < b.hy + lx * ss + ly * cc;
    });
  }
  // How far the leaf goes from `from` towards `to` before it meets something: { angle, by: [what it meets there] }.
  function sweep(r, from, to, boxes) {
    const way = to >= from ? 1 : -1;
    let a = from, last = from;
    if (r.slides && from === 0) { const by = meets(r, 0, boxes); if (by.length) return { angle: 0, by: by.map((b) => b.of) }; }      // it cannot even hang there
    while ((to - a) * way > 1e-6) {
      a += way * (r.slides ? project().CLOSING.SLIDE.step : RULES.STEP);
      if ((a - to) * way > 0) a = to;
      const by = boxes.length ? meets(r, a, boxes) : [];
      if (by.length) return { angle: last, by: by.map((b) => b.of) };
      last = a;
    }
    return { angle: to, by: [] };
  }

  // ---- the inner doors --------------------------------------------------------------------------------------------
  const sidesOf = (door, slides) => (door.swing === 'both' ? (slides ? ['in'] : ['in', 'out']) : [door.swing]);
  const leafAt = (at, door, w, own) => at.slides ? { m: at.m, x: at.hinge[0], y: at.hinge[1], z: (w.z || 0) + RULES.LIFT, base: at.closed, turn: 1, own, slides: true, wide: at.wide } : ({ m: at.m, x: at.hinge[0], y: at.hinge[1], z: (w.z || 0) + RULES.LIFT, base: at.closed, turn: door.hinge === 'left' ? 1 : -1, own });
  // One opening. null without a door; { code, m } when the game puts none ('unknown', 'too_large'); else
  //   m, door, hinge, middle, along, closed    as P.Doors.place gives them ; base, turn, z: how the leaf turns
  //   sides    what is asked: 'in', 'out' or both ; free, by: for each of them, how far it opens and what stops it
  //   usable   the game shows this door (it opens by 60 degrees at least on one side) ; way: the side it opens to
  //   handle   where the handle is on the closed leaf
  function measure(doc, w, index, defOf, walls) {
    const P = project(), o = (w.openings || [])[index], door = o && P.Doors.clean(o.door);
    if (!door || P.wallCheck(w)) return null;
    const at = P.Doors.place(w, P.wallBuilt(w, P.roomOf(doc)).openings[index], door);
    if (at.code) return { code: at.code, m: at.m || null, door };
    const r = leafAt(at, door, w, (doc.walls || []).indexOf(w)), near = around(r, itemBoxes(doc.items, defOf, r.x, r.y), around(r, walls || wallBoxes(doc), []));
    const out = Object.assign({}, at, { door, base: r.base, turn: r.turn, z: r.z, sides: sidesOf(door, at.slides), free: {}, by: {}, wide: at.slides ? at.wide : RULES.WIDE, least: at.slides ? at.least : RULES.LEAST });
    for (const side of out.sides) { const s = sweep(r, 0, at.slides ? at.wide : SIGN[side] * RULES.WIDE, near); out.free[side] = abs(s.angle); out.by[side] = s.by; }
    out.way = out.sides.find((side) => out.free[side] >= out.least) || null;
    out.usable = !!out.way;
    if (at.slides) out.short = at.wide < at.full - 1e-6;             // the wall, or another opening, is too near
    out.handle = pointAt(out, 0, handleAt(out));
    return out;
  }
  // A place on the leaf, `far` metres from its hinge, when it is open by `angle` (+: "in").
  function pointAt(d, angle, far) { const h = headingAt(d, angle), v = far + (d.slides ? angle : 0); return [d.hinge[0] + cos(h) * v, d.hinge[1] + sin(h) * v]; }
  const headingAt = (d, angle) => (d.slides ? d.base : d.base + d.turn * angle);
  const handleAt = (d) => (d.slides ? HANDLE.edge : d.m.w - HANDLE.edge);          // from its first edge
  // How it stands when it is open: the side it can open to, else away from `from` ([x, y], who opens it) when both work.
  function openAngle(d, from) {
    if (!d.usable) return 0;
    let side = d.way;
    if (d.slides) return d.free[side];
    if (from && d.sides.length === 2) {
      const h = headingAt(d, d.wide), on = (from[0] - d.hinge[0]) * cos(h) + (from[1] - d.hinge[1]) * sin(h);
      side = d.sides.find((q) => d.free[q] >= RULES.LEAST && on * SIGN[q] < 0) || side;
    }
    return SIGN[side] * d.free[side];
  }
  function all(doc, defOf) {
    const out = [];
    let walls = null;
    for (const w of doc.walls || []) (w.openings || []).forEach((o, index) => {
      if (!o.door) return;
      const d = measure(doc, w, index, defOf, walls || (walls = wallBoxes(doc)));
      if (d) out.push({ wall: w, index, d });
    });
    return out;
  }
  // The leaves an opening can take, the one that leaves the least open first: [{ m, gap, over }].
  function choices(w, index, room) {
    const P = project(), hole = P.wallCheck(w) ? null : (P.wallBuilt(w, room).openings[index] || {}).hole;
    if (!hole) return [];
    const tall = (r) => r.m.h >= P.CLOSING.TALL, more = (r) => (hole.height === null ? (hole.part && !tall(r) ? 0.06 : !hole.part && tall(r) ? 0.2 : 0) : 0);
    const rank = (r) => (r.m.slides ? 1000 : Math.floor((r.gap + max(0, (r.over || 0) - 0.05) + more(r)) * 100 + 0.5));
    return P.Doors.MODELS.map((m, order) => { const f = P.Doors.fit(m, hole); return f ? { m, order, gap: f.gap, over: f.over } : null; }).filter(Boolean).sort((a, b) => rank(a) - rank(b) || a.order - b.order);
  }
  // The hinges and sides that work with this leaf, the widest first: [{ hinge, swing, angle }].
  function ways(doc, w, index, model, defOf) {
    const P = project(), out = [], walls = wallBoxes(doc), slides = (P.Doors.model(model) || {}).slides;
    for (const hinge of P.Doors.HINGES) for (const both of slides ? ['in', 'out'] : ['both']) {
      const twin = Object.assign({}, w, { openings: w.openings.map((o, i) => (i === index ? { at: o.at, width: o.width, door: { model, hinge, swing: both } } : o)) });
      const list = (doc.walls || []).map((q) => (q === w ? twin : q)), d = measure(Object.assign({}, doc, { walls: list }), twin, index, defOf, walls);
      if (d && !d.code) for (const swing of d.sides) if (d.free[swing] >= d.least) out.push({ hinge, swing, angle: d.free[swing], order: out.length });
    }
    return out.sort((a, b) => b.angle - a.angle || a.order - b.order);
  }

  // ---- the front door ---------------------------------------------------------------------------------------------
  // null for a home that is not one rectangular room of its own: its way in is a door of the game.
  //   hinge, base, turn, m, sides, free, by, way, usable    as an inner door ; limited: it cannot open all the way
  //   threshold: [[x, y], [x, y]] ; arrival: [x, y] ; zone: the floor kept clear, as a box ; inZone: what stands in it
  function front(doc, defOf) {
    const P = project(), room = P.roomOf(doc);
    if (!room) return null;
    const z = doc.floors[0].z, r = { m: FRONT, x: FRONT.across, y: FRONT.deep, z: z + RULES.LIFT, base: 0, turn: 1, own: -1 }, walls = wallBoxes(doc), items = itemBoxes(doc.items, defOf, 0, 0);
    const s = sweep(r, 0, FRONT.wide, around(r, items, around(r, walls, []))), Z = FRONT.zone;
    const zone = { x: 0, y: Z.deep / 2, hx: Z.half, hy: Z.deep / 2, a: 0, zmin: z + P.WALK.LOW, zmax: z + P.WALK.HIGH };      // the heights that stop who walks, as for "Circulation"
    const d = { m: FRONT, door: { swing: 'in', open: false }, hinge: [r.x, r.y], base: 0, closed: 0, turn: 1, z: r.z, sides: ['in'], wide: FRONT.wide, free: { in: s.angle }, by: { in: s.by }, limited: s.angle < FRONT.wide - 1e-6,
      threshold: [[-FRONT.w / 2, 0], [FRONT.w / 2, 0]], arrival: [0, FRONT.arrival], zone, inZone: walls.filter((b) => b.own !== -1).concat(items).filter((b) => P.overlap(b, zone, 0.02)) };
    d.usable = s.angle >= RULES.LEAST; d.way = d.usable ? 'in' : null;
    d.handle = pointAt(d, 0, FRONT.w - HANDLE.edge);
    d.ok = !d.limited && !d.inZone.length;
    return d;
  }

  // ---- in words ---------------------------------------------------------------------------------------------------
  // What stands in the way, by name: each thing once.
  const SIDES = { f: 'the front wall', b: 'the back wall', l: 'the left wall', r: 'the right wall' };
  function names(list, doc, defOf) {
    const out = [];
    for (const b of list || []) {
      let name = b.side ? SIDES[b.side] : 'another partition';
      if (b.item !== undefined) { const it = doc.items.find((i) => i.id === b.item), e = it && defOf(it.model); name = e ? e.name : it ? it.model : 'a piece'; }
      if (!out.includes(name)) out.push(name);
    }
    return out;
  }
  // One line for a door, for a tooltip and the panel.
  function say(d, doc, defOf) {
    if (!d) return '';
    const name = d.m ? d.m.name : d.door.model;
    if (d.code) return name + ': ' + (d.code === 'unknown' ? 'not known here.' : 'too large for this opening, the game leaves it free.');
    if (d.slides) {
      const side = d.sides[0], by = names(d.by[side], doc, defOf), cm = (v) => (Math.round(v * 100) / 100).toFixed(2) + ' m';
      return name + ': slides by ' + cm(d.free[side]) + (d.free[side] < d.wide - 1e-6 ? ' of ' + cm(d.wide) + ', stopped by ' + by.join(' and ') : '') + '.' + (d.usable ? '' : ' The game leaves this door out: it has to go ' + cm(d.least) + ' for a person to pass.');
    }
    const part = (side) => { const by = names(d.by[side], doc, defOf); return deg(d.free[side]) + '°' + (by.length ? ' of ' + deg(d.wide) + '°, stopped by ' + by.join(' and ') : ''); };
    const turns = d.sides.length === 2 ? part('in') + ' to the left; ' + part('out') + ' to the right' : part(d.sides[0]);
    return name + ': opens ' + turns + '.' + (d.usable || d.m.id === 'front' ? '' : ' The game leaves this door out: it needs ' + deg(RULES.LEAST) + '°.');
  }
  // The door under a point of the plan: on its leaf, or in the part of the floor it sweeps. list: [{ d, ... }] ; pad: metres.
  function under(list, x, y, pad) {
    const k = pad || 0;
    let best = null, near = Infinity;
    for (const e of list) {
      const d = e.d;
      if (!d || d.code) continue;
      const dx = x - d.hinge[0], dy = y - d.hinge[1], far = Math.hypot(dx, dy);
      if (d.slides) {
        const v = dx * cos(d.base) + dy * sin(d.base), off = abs(dy * cos(d.base) - dx * sin(d.base));
        if (v >= -k && v <= d.m.w + d.free[d.sides[0]] + k && off <= d.m.half + k && off < near) { best = e; near = off; }
        continue;
      }
      if (far > d.m.w + k || far >= near) continue;
      let a = (Math.atan2(dy, dx) - d.base) * d.turn;
      a = Math.atan2(sin(a), cos(a));
      const slack = Math.asin(min(1, (k + d.m.half) / max(far, 1e-6)));
      if (d.sides.some((side) => { const t = a * SIGN[side]; return t >= -slack && t <= d.wide + slack; })) { best = e; near = far; }
    }
    return best;
  }

  // ---- a leaf that turns (the 3D view) ----------------------------------------------------------------------------
  // The same movement as the game: slow at both ends, 0.8 s for a quarter turn, less for less. still: at once. slides:
  // metres instead of radians.
  function turner(angle, slides) {
    const t = { angle: angle || 0, to: angle || 0, from: angle || 0, time: 0, at: 0, moving: false };
    return {
      get angle() { return t.angle; }, get to() { return t.to; }, get moving() { return t.moving; },
      set(a) { Object.assign(t, { angle: a, to: a, from: a, moving: false }); },
      go(to, still) {
        if (still || abs(to - t.angle) < 1e-6) { this.set(to); return; }
        Object.assign(t, { from: t.angle, to, at: 0, time: max(0.15, slides ? project().CLOSING.SLIDE.time * abs(to - t.angle) : RULES.TIME * abs(to - t.angle) / RULES.WIDE), moving: true });
      },
      step(dt) {
        if (!t.moving) return false;
        t.at = min(t.time, t.at + dt);
        const k = t.at / t.time;
        t.angle = k >= 1 ? t.to : t.from + (t.to - t.from) * k * k * (3 - 2 * k);
        t.moving = k < 1;
        return true;
      },
    };
  }

  // ---- a drawing of a leaf ----------------------------------------------------------------------------------------
  // What each leaf shows, where its shape was not read on this computer: panes and panels as [x, y, w, h] in shares of
  // the slab, from its hinge and from its top. glass: the panes are glass.
  const grid = (cols, rows, x, y, w, h, gap) => [].concat(...Array.from({ length: rows }, (_, j) => Array.from({ length: cols }, (__, i) => [x + i * (w + gap) / cols, y + j * (h + gap) / rows, (w + gap) / cols - gap, (h + gap) / rows - gap])));
  const LOOK = {
    oak: { colour: '#c79a62', parts: [] }, white: { colour: '#efebe4', parts: grid(2, 3, 0.14, 0.07, 0.72, 0.86, 0.08) }, modern: { colour: '#efebe4', parts: [] }, wide: { colour: '#efebe4', parts: [] },
    wide_panes: { colour: '#efebe4', parts: grid(3, 5, 0.12, 0.06, 0.76, 0.88, 0.04), glass: true }, dark: { colour: '#4a3226', parts: [] }, dark_tall: { colour: '#4a3226', parts: [] }, dark_narrow: { colour: '#4a3226', parts: [] }, dark_medium: { colour: '#4a3226', parts: [] }, slide: { colour: '#4a3226', parts: [] },
    glass: { colour: '#efebe4', parts: [[0.1, 0.05, 0.8, 0.9]], glass: true }, bath: { colour: '#efebe4', parts: [] }, slim: { colour: '#efebe4', parts: grid(1, 3, 0.16, 0.07, 0.68, 0.86, 0.06) }, front: { colour: '#efebe4', parts: grid(2, 3, 0.14, 0.07, 0.72, 0.86, 0.08) },
  };
  function picture(m, hinge) {
    const look = LOOK[m.id] || { colour: '#a0a8c0', parts: [] }, k = 118 / 2.94, w = m.w * k, h = m.h * k, W = 64, H = 126, x0 = (W - w) / 2, y0 = H - 4 - h, right = hinge === 'right', n = (v) => v.toFixed(1), dark = /^(dark|slide)/.test(m.id);
    const across = (x, width) => x0 + (right ? w - x - width : x), line = dark ? '#8a6a55' : '#75629a';
    const box = (x, y, bw, bh, fill) => '<rect x="' + n(across(x, bw)) + '" y="' + n(y0 + y) + '" width="' + n(bw) + '" height="' + n(bh) + '" fill="' + fill + '" stroke="' + line + '" stroke-width="0.8"/>';
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" width="' + W + '" height="' + H + '">' + box(0, 0, w, h, look.colour)
      + look.parts.map(([x, y, pw, ph]) => box(x * w, y * h, pw * w, ph * h, look.glass ? '#9fdcff' : 'none')).join('')
      + '<circle cx="' + n(across(m.slides ? HANDLE.edge * k : w - HANDLE.edge * k, 0)) + '" cy="' + n(y0 + h - HANDLE.up * k) + '" r="2" fill="#ff9646"/></svg>';
  }

  return { RULES, FRONT, HANDLE, SIGN, wallBoxes, itemBoxes, measure, all, choices, ways, front, names, say, under, pointAt, headingAt, openAngle, turner, picture, LOOK, deg };
});
