// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the plan of a garage or of a parking level. What the game says of it (check, text, pieces) is in
// js/garage-rules.js ; here is what the editor adds: boxes, walls to stand in, the room left for the doors and the lane.
// No DOM: the same file runs in the browser (window.VCLGaragePlan) and under Node.
//
// A plan: { v, id, name, kind, level, w, d, h, look, bays: [{ n, x, y, yaw, w, l, t }], walls: [[x1, y1, x2, y2]],
//   pillars: [{ x, y }], lamps: [{ x, y }] or null (the game hangs them), gate: { x, y, yaw, w, kind }, drive: { x, y, yaw },
//   lift: { x, y, yaw }, kit: { repair, paint, custom: { x, y, yaw } }, items: [[model, x, y, z, yaw]] }
// x: across, 0 in the middle, right positive ; y: deep, 0 at the front wall ; metres ; angles in degrees, 0 = towards +y, turning left.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./garage-rules.js'));
  else root.VCLGaragePlan = factory(root.VCLGarageRules);
})(typeof self !== 'undefined' ? self : this, function (Rules) {
  'use strict';
  const { abs, sin, cos, min, max, floor, ceil, hypot, PI } = Math;
  const rad = (d) => d * PI / 180, r2 = (v) => floor(v * 100 + 0.5) / 100;
  const turn = (a) => a - 360 * floor((a + 180) / 360), full = (a) => { const v = r2(((a % 360) + 360) % 360); return v >= 360 ? 0 : v; };
  const fwd = (yaw) => [-sin(rad(yaw)), cos(rad(yaw))], right = (yaw) => [cos(rad(yaw)), sin(rad(yaw))];
  const clone = (v) => JSON.parse(JSON.stringify(v));

  const { HEIGHT, SIZES, check, encode, decode, presets, get, keyOf, modelOf, rise, dressing } = Rules, BUILT = Rules.LOOKS, DOOR = 0.7, LANE = 6, MOST = Rules.most;
  const TYPES = { compact: 'Compact', standard: 'Standard', suv: 'SUV', workshop: 'Workshop bay', custom: 'Custom' };
  const KINDS = { private: 'Private garage', residential: 'Residential parking', hotel: 'Hotel parking', workshop: 'Workshop', collector: 'Collector garage', industrial: 'Industrial garage' };
  const LOOKS = { compact: 'Compact', modern: 'Modern', luxury: 'Luxury', hotel: 'Hotel', industrial: 'Industrial', collector: 'Collector' };
  const KIT = { repair: 'Repair station', paint: 'Paint station', custom: 'Customization station' };
  // Decoration the game can put in a parking, by the names of its list. The catalogue does not hold them all: their size is known here.
  const DECOR = { turntable: 'Turntable', bench: 'Bench', bollard: 'Bollard', shelf: 'Shelf', tyres: 'Tyre rack', chest: 'Tool chest', jack: 'Car jack', compressor: 'Compressor', extinguisher: 'Extinguisher', mirror: 'Round mirror', camera: 'Camera', pegboard: 'Tool board', bucket: 'Bucket', jerrycan: 'Fuel can', oilcan: 'Oil can' };
  // Equipment: drawn here, bought in the game (which alone knows the price), and in the level from then on.
  const GEAR = Rules.GEAR, nameOf = (k) => DECOR[k] || (GEAR[k] && GEAR[k].name) || 'Part of a parking';
  function piece(model) {
    const k = keyOf(model), m = k && Rules.MODELS[k];
    return m ? { cat: 'garage', sub: 'parking', name: nameOf(k), min: m.lo, max: m.hi, models: [model], hung: !!m.hung } : null;
  }
  const CABIN = Rules.CABIN, KITBOX = { w: 2.4, d: 1 }, PILLAR = 0.6;

  // ---- boxes: { x, y, hx, hy, a (degrees) } -------------------------------------------------------------------------
  const corners = (b) => { const [rx, ry] = right(b.a), [fx, fy] = fwd(b.a); return [[1, 1], [-1, 1], [-1, -1], [1, -1]].map(([u, v]) => [b.x + u * b.hx * rx + v * b.hy * fx, b.y + u * b.hx * ry + v * b.hy * fy]); };
  function apart(p, q, slack) {
    const a = corners(p), b = corners(q);
    for (const yaw of [p.a, p.a + 90, q.a, q.a + 90]) {
      const [x, y] = right(yaw), s = (c) => c.map((k) => k[0] * x + k[1] * y), u = s(a), v = s(b);
      if (max(...u) <= min(...v) + slack || max(...v) <= min(...u) + slack) return true;
    }
    return false;
  }
  const overlap = (p, q, slack) => !apart(p, q, slack === undefined ? 0.02 : slack);
  // A box on the ground beside another one: `side` metres to its right, `ahead` in front of it.
  const beside = (b, side, ahead, w, l) => { const [rx, ry] = right(b.yaw), [fx, fy] = fwd(b.yaw); return { x: b.x + rx * side + fx * ahead, y: b.y + ry * side + fy * ahead, hx: w / 2, hy: l / 2, a: b.yaw }; };
  const bayBox = (b) => ({ x: b.x, y: b.y, hx: b.w / 2, hy: b.l / 2, a: b.yaw });
  const wallBox = (w) => ({ x: (w[0] + w[2]) / 2, y: (w[1] + w[3]) / 2, hx: hypot(w[2] - w[0], w[3] - w[1]) / 2, hy: 0.157, a: Math.atan2(w[3] - w[1], w[2] - w[0]) * 180 / PI });
  const pillarBox = (p) => ({ x: p.x, y: p.y, hx: PILLAR / 2, hy: PILLAR / 2, a: 0 });
  const kitBox = (k) => beside(k, 0, KITBOX.d / 2, KITBOX.w, KITBOX.d);
  const cabinBox = (l) => beside(l, 0, -CABIN.d / 2, CABIN.w, CABIN.d);
  const inside = (plan, b, slack) => corners(b).every(([x, y]) => abs(x) <= plan.w / 2 + slack && y >= -slack && y <= plan.d + slack);

  // The four walls: a doorway in one looks into the room with the yaw of that wall. s: from its middle, along it.
  const EDGES = { front: 0, right: 90, back: 180, left: 270 };
  function onEdge(plan, name, s) {
    const h = plan.w / 2;
    return name === 'front' ? { x: s, y: 0, yaw: 0 } : name === 'back' ? { x: s, y: plan.d, yaw: 180 } : name === 'right' ? { x: h, y: s, yaw: 90 } : { x: -h, y: s, yaw: 270 };
  }
  function edgeOf(plan, p) {
    if (!p) return null;
    const far = { front: abs(p.y), back: abs(p.y - plan.d), right: abs(p.x - plan.w / 2), left: abs(p.x + plan.w / 2) };
    return Object.keys(EDGES).find((k) => far[k] <= 0.3 && abs(turn((p.yaw || 0) - EDGES[k])) < 1) || null;
  }
  // The nearest place of a wall for something `wide` metres wide, from any point of the plan.
  function toEdge(plan, x, y, wide) {
    const far = { front: abs(y), back: abs(y - plan.d), left: abs(x + plan.w / 2), right: abs(x - plan.w / 2) };
    const name = Object.keys(far).sort((a, b) => far[a] - far[b])[0], along = name === 'front' || name === 'back', h = wide / 2;
    const lo = along ? -plan.w / 2 + h : h, hi = along ? plan.w / 2 - h : plan.d - h;
    return Object.assign(onEdge(plan, name, r2(lo > hi ? (lo + hi) / 2 : min(hi, max(lo, along ? x : y)))), { edge: name, dist: far[name] });
  }

  // The free place along a wall nearest to a point, for something wide x deep metres: { x, y, yaw } on the wall, looking into the room.
  // No wall is free: the nearest free place of the floor ({ x, y, yaw, floor }: its middle). Nothing at all: null.
  // Clear of the places, the pillars, the walls, the stations, the corner of the workshop bay, the way of the gate and of the lift, where the
  // cars arrive, and of `more` (boxes).
  function alongWall(plan, x, y, wide, deep, more) {
    const taken = solids(plan).map((s) => s.box).concat(more || []), front = (p, w, l) => p && taken.push(beside(p, 0, l / 2, w, l));
    for (const c of dressing(plan)) for (const u of c.units) taken.push(beside(u, 0, u.d / 2, u.w, u.d));
    front(plan.gate, (plan.gate && plan.gate.w || 5) + 0.2, 6); front(plan.lift, 1.8, 1.6);
    if (plan.drive) taken.push({ x: plan.drive.x, y: plan.drive.y, hx: 1.1, hy: 2.6, a: plan.drive.yaw || 0 });
    let best = null;
    for (const name of Object.keys(EDGES)) {
      const flat = name === 'front' || name === 'back', h = wide / 2 + 0.05, lo = flat ? -plan.w / 2 + h : h, hi = flat ? plan.w / 2 - h : plan.d - h;
      for (let s = lo; s <= hi + 1e-9; s += 0.1) {
        const e = onEdge(plan, name, r2(s)), far = hypot(e.x - x, e.y - y);
        if (best && far >= best.far) continue;
        const box = beside(e, 0, deep / 2 + 0.02, wide, deep);
        if (!taken.some((b) => overlap(box, b))) best = { far, x: e.x, y: e.y, yaw: e.yaw };
      }
    }
    if (best) return { x: best.x, y: best.y, yaw: best.yaw };
    for (let u = -plan.w / 2 + 0.1; u <= plan.w / 2; u += 0.2) for (let v = 0.1; v <= plan.d; v += 0.2) for (const a of [0, 90]) {
      const far = hypot(u - x, v - y), box = { x: r2(u), y: r2(v), hx: wide / 2, hy: deep / 2, a };
      if ((!best || far < best.far) && inside(plan, box, -0.02) && !taken.some((b) => overlap(box, b))) best = { far, x: box.x, y: box.y, yaw: a };
    }
    return best && { x: best.x, y: best.y, yaw: best.yaw, floor: true };
  }

  // ---- what a place leaves round the car -------------------------------------------------------------------------------
  const CAR = { compact: 1.7, standard: 1.8, suv: 1.95, workshop: 1.85, custom: 1.8 };              // width of the usual car, mirrors folded
  const carWide = (b) => min(CAR[b.t] || CAR.custom, max(1.2, b.w - 0.3));
  // An ordinary saloon of the game is 5.46 m long and 2.22 m wide, and may stand 0.30 m out of its place: what is smaller only takes
  // small cars. Said, never refused.
  const SALOON = { w: 2.22, l: 5.46, out: 0.3 }, small = (b) => b.l + SALOON.out < SALOON.l - 1e-9 || b.w < SALOON.w - 1e-9;
  // Everything that stops a car, except the place itself. { box, bay (the other place), what }
  function solids(plan, but) {
    const out = [];
    for (const b of plan.bays || []) if (b !== but) out.push({ box: bayBox(b), bay: b, what: 'place ' + b.n });
    for (const w of plan.walls || []) out.push({ box: wallBox(w), what: 'a wall' });
    for (const p of plan.pillars || []) out.push({ box: pillarBox(p), what: 'a pillar' });
    for (const k of Object.keys(plan.kit || {})) if (plan.kit[k]) out.push({ box: kitBox(plan.kit[k]), what: 'the ' + KIT[k].toLowerCase() });
    if (plan.lift && inside(plan, cabinBox(plan.lift), 0.1)) out.push({ box: cabinBox(plan.lift), what: 'the lift' });
    return out;
  }
  // The free width on the left and on the right of the car parked there, up to 1.5 m: to a wall, a pillar, or the car beside.
  function doors(plan, b) {
    const list = solids(plan, b), half = carWide(b) / 2;
    return [-1, 1].map((side) => {
      for (let g = 0.05; g <= 1.5; g += 0.05) {
        const box = beside(b, side * (half + g / 2), 0, g, b.l * 0.5);          // the doors: the middle half of the car
        if (!inside(plan, box, 0.001)) return r2(g - 0.05);
        const hit = list.find((s) => overlap(box, s.bay ? Object.assign({}, s.box, { hx: carWide(s.bay) / 2 }) : s.box, 0.001));
        if (hit) return r2(g - 0.05);
      }
      return 1.5;
    });
  }
  // How far a car can drive straight out of its place, by the end that has the most room. { end: 'nose' or 'tail', free, gate }
  function lane(plan, b) {
    const list = solids(plan, b), wide = min(b.w, carWide(b) + 0.2), g = plan.gate;
    const out = [['tail', -1], ['nose', 1]].map(([end, way]) => {
      let free = 0, gate = false;
      for (let k = 0.25; k <= 9; k += 0.25) {
        const box = beside(b, 0, way * (b.l / 2 + k / 2), wide, k);
        if (!inside(plan, box, 0.02)) {
          const tip = beside(b, 0, way * (b.l / 2 + k), 0, 0);
          gate = !!g && hypot(tip.x - g.x, tip.y - g.y) < (g.w || 5) / 2;
          break;
        }
        if (list.some((s) => overlap(box, s.box))) break;
        free = k;
      }
      return { end, free, gate };
    });
    return out.sort((p, q) => (q.gate - p.gate) || q.free - p.free)[0];
  }
  // A lane as wide as the angle of the place asks: 6 m square on, less when the car leaves at an angle.
  const laneNeed = (b, along) => { const a = abs(turn((b.yaw || 0) - (along || 0))) % 180, k = min(a, 180 - a); return k > 80 || k < 10 ? LANE : k >= 55 ? 5 : 4; };

  const lamps = (plan) => Rules.lamps(plan).map(([x, y]) => ({ x: r2(x), y: r2(y) }));
  // The objects the game has to hold, every station bought: { total, most, parts: [[name, how many]] }.
  const PARTS = [['Floor and ceiling', /^(floor|ceiling)$/], ['Walls and pillars', /^(wall|cladding|pillar|trim)$/], ['Gate and its ramp', /^(gate|lobby)$/], ['Lift or door', /^(lift|frame|cabin|door)/], ['Lamps', /^lamp$/], ['Lines and kerbs', /^(line|kerb)$/], ['Stations', /^kit$/], ['Decoration', /^decor$/]];
  function count(plan) {
    const list = Rules.pieces(plan, { x: 0, y: 0, z: 0, heading: 0 }, { kit: { repair: true, paint: true, custom: true } }), left = PARTS.map(([name]) => [name, 0]).concat([['Other', 0]]);
    for (const p of list) { const i = PARTS.findIndex(([, re]) => re.test(p.kind)); left[i < 0 ? PARTS.length : i][1]++; }
    return { total: list.length, most: MOST((plan.bays || []).length), parts: left.filter((p) => p[1]) };
  }

  return { v: 1, HEIGHT, DOOR, LANE, SIZES, TYPES, KINDS, LOOKS, KIT, CABIN, KITBOX, PILLAR, rad, r2, turn, full, fwd, right, clone, corners, overlap, beside, alongWall, bayBox, wallBox, pillarBox, kitBox, cabinBox, inside, EDGES, onEdge, edgeOf, toEdge, small, carWide, solids, doors, lane, laneNeed, check, encode, decode, lamps, dressing, count, presets, get, keyOf, modelOf, rise, BUILT, DECOR, GEAR, piece, LIMITS: Rules.LIMITS };
});
