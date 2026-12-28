// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio, homes on several levels: the data model and its checks. A design tool only: the game side of VCL builds
// one level, so toRemote() refuses a home of two levels or more with a clear message.
//
//   home = { format, version, id, name, ground, slab, levels: [...], stairs: [...] }      plain JSON
//     level = { id, name, z, height, project }     z: its floor above the ground level's floor (m); height: floor to ceiling;
//                                                  project: an ordinary plan of the Studio, independent, with its own floor at 0
//     stair = { id, model, from, to, x, y, angle } x, y: middle of the foot of the stair; at angle 0 it climbs towards +y
//   All plans share the same x and y, so a point of one level is right above the same point of the level below.
//   The floor opening, the landings and the railing are worked out from the stair (opening, landing, railing): never stored.
//
//   create, addLevel, duplicateLevel, removeLevel, setHeights, setPlan, addStair, moveStair, removeStair, suggestStair
//   check(home, defOf)  -> [{ code, text, level?, stair? }]        areas(home) -> surfaces
//   route(home, defOf)  -> can every level be walked to from the front door? P.walk on each level, plus the stairs
//   toRemote(home, ...) -> what the game can take: one level, else a refusal
// Every function that changes a home returns a new one; the one given is left alone. No DOM: runs under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'));
  else { root.VCLLevels = factory(root.VCLProject); root.VCLStudio = Object.assign(root.VCLStudio || {}, { levels: root.VCLLevels }); }
})(typeof self !== 'undefined' ? self : globalThis, function (P) {
  'use strict';

  const FORMAT = 'vcl-levels', VERSION = 1, r2 = P.r2;
  const LIMITS = { levels: 5, stairs: 8, minHeight: 2.2, maxHeight: 6, slab: 0.2, minSlab: 0.1,
    headroom: 2.05,      // kept above the treads
    landing: 0.9,        // free floor at the foot and at the head of a stair
    fit: 0.08,           // how far the rise of a stair may be from the height between two floors
    railing: 1.03, gap: 0.05 };
  const REFUSED = 'This home has several levels. The game builds one level only for now, so it cannot be sent to a door. Send one level by itself instead, or keep the home as a design.';

  // ---- stairs of the game ----
  // Boxes from the game's object list, steps measured on the meshes (treads: the flat faces). None was placed in the game
  // yet: neither the look nor the collision is proven (seen: false). box: in the frame of the stair, [x0, y0, x1, y1],
  // foot at the origin, climbing towards +y; at: where the model's own origin falls in that frame, turn: its angle there.
  const STAIRS = [
    { model: 'prefab_am_bridge_int_stairs_02a', name: 'Closed steps, open side on the left', rise: 3.21, run: 3.38, steps: 17, width: 1.56, box: [-1.04, -0.16, 0.8, 3.65], well: 0.56, at: [0, 0, 0], turn: 0,
      note: 'Solid steps, handrails and a finished rim round the opening: the best looking one. Steep (44 degrees).' },
    { model: 'prefab_am_bridge_int_stairs_02b', name: 'Closed steps, open side on the right', rise: 3.21, run: 3.38, steps: 17, width: 1.56, box: [-0.8, -0.16, 1.04, 3.65], well: 0.56, at: [0, 0, 0], turn: 0,
      note: 'The mirror of the one above.' },
    { model: 'prefab_am_cargo_ship_s_stair_set_01', name: 'Open metal steps, low', rise: 2.77, run: 3.87, steps: 15, width: 1.2, box: [-0.72, -0.19, 0.72, 3.87], at: [0, 0, 0], turn: 0,
      note: 'The gentlest (36 degrees). A ship stair: suits an industrial home.' },
    { model: 'prefab_am_cargo_ship_s_stair_set_02', name: 'Open metal steps, high', rise: 3.31, run: 4.63, steps: 18, width: 1.2, box: [-0.72, -0.19, 0.72, 4.63], at: [0, 0, 0], turn: 0,
      note: 'The same, for a higher storey.' },
    { model: 'prefab_am_int_stairs_01', name: 'Narrow stair with side panels, low', rise: 2.82, run: 2.87, steps: 14, width: 0.96, box: [-0.56, -0.1, 0.56, 2.88], at: [0, 2.8, 2.82], turn: 90,
      note: 'The smallest on the floor. Narrow and steep (45 degrees). The origin of the model is at the top.' },
    { model: 'prefab_am_int_stairs_02', name: 'Narrow stair with side panels, high', rise: 3.31, run: 3.27, steps: 16, width: 0.96, box: [-0.56, -0.1, 0.56, 3.28], at: [0, 3.2, 3.31], turn: 90,
      note: 'The same, for a higher storey.' },
  ].map((s) => Object.assign(s, { slope: Math.round(Math.atan2(s.rise / s.steps, s.run / s.steps) * 180 / Math.PI), seen: false }));
  // Looked at and left out: prefab_am_bridge_int_stairs_01 / 01b (pieces of a second flight float beside them),
  // prop_am_trailer_stairs_* (aircraft steps on wheels), mint_nm16_stair_spindle_rail_01a (a railing without its stair).
  const RAILINGS = [{ model: 'prefab_am_int_handrail_bulk_dbl_01', length: 5.39 }, { model: 'prefab_am_int_handrail_bulk_01', length: 2.67 }];
  const stairOf = (model) => STAIRS.find((s) => s.model === model) || null;

  // ---- small tools ----
  const copy = (v) => JSON.parse(JSON.stringify(v));
  const num = (v) => typeof v === 'number' && Number.isFinite(v);
  const fail = (text, code) => { throw Object.assign(new Error(text), { code: code || 'bad_request' }); };
  const levelOf = (home, id) => home.levels.find((l) => l.id === id) || null;
  const need = (home, id) => levelOf(home, id) || fail('There is no level ' + id + ' in this home.', 'no_level');
  const freeId = (list, letter) => { let n = 1; while (list.some((v) => v.id === letter + n)) n++; return letter + n; };
  const sorted = (home) => { home.levels.sort((a, b) => a.z - b.z); return home; };
  const freePlan = (id) => (/^free(\.|$)/.test(id) ? id : 'free.' + id);      // the Studio offers a door only to plans called free.*
  const label = (n) => (n === 0 ? 'Ground floor' : n < 0 ? 'Basement' + (n < -1 ? ' ' + -n : '') : 'Floor ' + n);
  // a rectangle of the stair's frame, on the plan: { x, y, hx, hy, a, zmin, zmax }
  function place(stair, x0, y0, x1, y1, zmin, zmax) {
    return P.footprint({ min: [x0, y0, zmin], max: [x1, y1, zmax] }, { x: stair.x, y: stair.y, z: 0, angle: stair.angle || 0 });
  }
  const point = (stair, x, y) => { const b = place(stair, x, y, x, y, 0, 0); return [r2(b.x), r2(b.y)]; };
  const plan = (level) => P.expand(level.project);
  const footprints = (doc, defOf) => doc.items.filter((i) => !((i.flags | 0) & P.FLAG.GHOST)).map((i) => ({ item: i, box: P.footprint(defOf(i.model), i) }));
  const wallBoxes = (doc) => { const room = P.roomOf(doc), out = [];
    for (const w of doc.walls) { const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, built = P.wallBuilt(w, room);
      for (const [s, e] of built.runs) out.push({ x: w.x1 + ux * (s + e) / 2, y: w.y1 + uy * (s + e) / 2, hx: (e - s) / 2, hy: built.thick / 2, a: Math.atan2(uy, ux), zmin: 0, zmax: 2.7 }); }
    return out; };

  // ---- making and changing a home ----
  // options: { id, name, width, depth, height (floor to ceiling) } or { project } to start from an ordinary plan.
  function create(options) {
    const o = options || {}, project = o.project ? copy(o.project) : P.blank(freePlan(o.id || 'levels'), o.name || 'Home on several levels', o.width, o.depth, o.height);
    const res = P.check(project);
    if (!res.ok) fail(P.MESSAGES[res.code] || res.code, res.code);
    if (plan({ project }).floors.length !== 1) fail('Start from a plan of one level.', 'not_simple');
    return { format: FORMAT, version: VERSION, id: o.id || project.property.id, name: o.name || project.property.name || 'Home on several levels',
      ground: 'L1', slab: LIMITS.slab, levels: [{ id: 'L1', name: label(0), z: 0, height: r2(o.height || plan({ project }).floors[0].height), project }], stairs: [] };
  }
  // options: { below, name, project, width, depth, height, storey }  storey: from this floor to the next one (default: height + slab)
  function addLevel(home, options) {
    const o = options || {}, next = sorted(copy(home));
    if (next.levels.length >= LIMITS.levels) fail('A home has at most ' + LIMITS.levels + ' levels.', 'too_many');
    const edge = o.below ? next.levels[0] : next.levels[next.levels.length - 1], height = o.height || edge.height;
    const z = r2(o.below ? edge.z - (o.storey || height + next.slab) : edge.z + (o.storey || edge.height + next.slab));
    const at = next.levels.indexOf(levelOf(next, next.ground)), id = freeId(next.levels, 'L'), name = o.name || label(o.below ? -1 - at : next.levels.length - at);
    const size = P.roomOf(plan(edge)) || { w: 8, d: 6 };
    const project = o.project ? copy(o.project) : P.blank(freePlan(next.id + '-' + id.toLowerCase()), next.name + ', ' + name, o.width || size.w, o.depth || size.d, height);
    next.levels.push({ id, name, z, height: r2(height), project });
    return sorted(next);
  }
  // The same plan once more, on top of the home (or under it): partitions, furniture and finishes; not the stairs.
  function duplicateLevel(home, id, options) {
    const from = need(home, id), o = options || {};
    const next = addLevel(home, { below: o.below, name: o.name, storey: o.storey, height: from.height, project: from.project });
    const made = next.levels.find((l) => !levelOf(home, l.id));
    made.project.property = Object.assign({}, made.project.property, { id: freePlan(next.id + '-' + made.id.toLowerCase()), name: next.name + ', ' + made.name });
    return next;
  }
  // The levels above come down by the storey removed; the stairs that touched it go.
  function removeLevel(home, id) {
    const next = sorted(copy(home)), at = next.levels.indexOf(need(next, id));
    if (next.levels.length === 1) fail('A home keeps at least one level.', 'last_level');
    if (next.ground === id) fail('The front door is on this level: choose another ground level first.', 'ground');
    const ground = next.levels.indexOf(levelOf(next, next.ground));
    if (at > ground && next.levels[at + 1]) { const drop = next.levels[at + 1].z - next.levels[at].z; for (const l of next.levels.slice(at + 1)) l.z = r2(l.z - drop); }
    if (at < ground && at > 0) { const lift = next.levels[at].z - next.levels[at - 1].z; for (const l of next.levels.slice(0, at)) l.z = r2(l.z + lift); }
    next.levels.splice(at, 1);
    next.stairs = next.stairs.filter((s) => s.from !== id && s.to !== id);
    return next;
  }
  // change: { height } floor to ceiling, { storey } from this floor to the next one (the levels above follow)
  function setHeights(home, id, change) {
    const next = sorted(copy(home)), level = need(next, id), at = next.levels.indexOf(level);
    if (num(change.height)) level.height = r2(change.height);
    if (num(change.storey)) {
      if (!next.levels[at + 1]) fail('There is no level above this one.', 'no_level');
      const move = r2(level.z + change.storey - next.levels[at + 1].z), g = levelOf(next, next.ground);
      for (const l of next.levels.slice(at + 1)) l.z = r2(l.z + move);
      const zero = g.z; for (const l of next.levels) l.z = r2(l.z - zero);        // the ground floor stays at 0
    }
    return next;
  }
  function setPlan(home, id, project) { const next = copy(home); need(next, id).project = copy(project); return next; }
  function addStair(home, stair) {
    const next = copy(home), lower = need(next, stair.from), upper = need(next, stair.to);
    if (!stairOf(stair.model)) fail('Unknown stair model.', 'no_model');
    if (next.stairs.length >= LIMITS.stairs) fail('A home has at most ' + LIMITS.stairs + ' stairs.', 'too_many');
    const up = upper.z > lower.z;                                                // always stored from the lower level to the upper one
    next.stairs.push({ id: freeId(next.stairs, 'S'), model: stair.model, from: up ? stair.from : stair.to, to: up ? stair.to : stair.from, x: r2(stair.x), y: r2(stair.y), angle: P.angle360(stair.angle || 0) });
    return next;
  }
  function moveStair(home, id, to) { const next = copy(home), s = next.stairs.find((v) => v.id === id) || fail('There is no stair ' + id + '.', 'no_stair');
    for (const k of ['x', 'y']) if (num(to[k])) s[k] = r2(to[k]); if (num(to.angle)) s.angle = P.angle360(to.angle); return next; }
  function removeStair(home, id) { const next = copy(home); next.stairs = next.stairs.filter((s) => s.id !== id); return next; }

  // ---- what follows from a stair ----
  const thickness = (home, stair) => Math.max(LIMITS.minSlab, r2(levelOf(home, stair.to).z - levelOf(home, stair.from).z - levelOf(home, stair.from).height));
  // The hole in the floor above: from the step where the ceiling would come under the headroom, to the end of the stair.
  function opening(home, stair) {
    const m = stairOf(stair.model), low = m.rise - thickness(home, stair) - LIMITS.headroom;
    const y0 = r2(Math.max(m.box[1], Math.min(m.well === undefined ? Infinity : m.well, low / m.rise * m.run)));
    return Object.assign(place(stair, m.box[0], y0, m.box[2], m.box[3], 0, 1.1), { length: r2(m.box[3] - y0), width: r2(m.box[2] - m.box[0]), area: r2((m.box[3] - y0) * (m.box[2] - m.box[0])), y0 });
  }
  // The floor kept free where one steps on (level `from`) and off (level `to`), and the middle of each.
  function landing(stair) {
    const m = stairOf(stair.model), w = m.width / 2, d = LIMITS.landing;
    return { foot: place(stair, -w, m.box[1] - d, w, m.box[1], 0, 2), head: place(stair, -w, m.box[3], w, m.box[3] + d, 0, 2),
      footAt: point(stair, 0, m.box[1] - d / 2), headAt: point(stair, 0, m.box[3] + d / 2) };
  }
  // The railing of the opening on the upper level: its three sides, not the one where one steps off. pieces: rails of the game.
  function railing(home, stair) {
    const m = stairOf(stair.model), o = opening(home, stair), [x0, , x1, y1] = m.box;
    const side = (a, b) => { const p = point(stair, a[0], a[1]), q = point(stair, b[0], b[1]), length = r2(Math.hypot(b[0] - a[0], b[1] - a[1]));
      const rail = RAILINGS[length > RAILINGS[1].length + 0.3 ? 0 : 1];
      return { x1: p[0], y1: p[1], x2: q[0], y2: q[1], length, height: LIMITS.railing, model: rail.model, spare: r2(rail.length - length) }; };
    return [side([x0, o.y0], [x0, y1]), side([x1, o.y0], [x1, y1]), side([x0, o.y0], [x1, o.y0])];
  }
  // Where the model itself goes, on the plan of the lower level (z: above that floor).
  function modelAt(stair) {
    const m = stairOf(stair.model), p = point(stair, m.at[0], m.at[1]);
    return { model: m.model, x: p[0], y: p[1], z: m.at[2], angle: P.angle360((stair.angle || 0) + m.turn) };
  }
  // The space the stair takes on the level it starts from (the space under it counts as taken).
  const body = (stair) => { const m = stairOf(stair.model); return place(stair, m.box[0], m.box[1], m.box[2], m.box[3], 0, 2.2); };

  // ---- the checks ----
  function shape(home) {
    if (!home || home.format !== FORMAT || home.version !== VERSION || !Array.isArray(home.levels) || !Array.isArray(home.stairs) || !home.levels.length) return 'This is not a home on several levels.';
    if (home.levels.length > LIMITS.levels || home.stairs.length > LIMITS.stairs) return 'Too many levels or stairs.';
    if (!num(home.slab)) return 'The home is damaged: no floor thickness.';
    const ids = new Set();
    for (const l of home.levels) {
      if (!l || typeof l.id !== 'string' || ids.has(l.id) || !num(l.z) || !num(l.height)) return 'The home is damaged: a level cannot be read.';
      ids.add(l.id);
      const res = P.check(l.project);
      if (!res.ok) return (l.name || l.id) + ': ' + (P.MESSAGES[res.code] || res.code);
      if (plan(l).floors.length !== 1 || Math.abs(plan(l).floors[0].z) > 0.05) return (l.name || l.id) + ': the plan of a level has one floor, at 0.';
    }
    if (!ids.has(home.ground) || Math.abs(levelOf(home, home.ground).z) > 0.001) return 'The ground level is missing, or not at height 0.';
    for (const s of home.stairs) if (!s || !num(s.x) || !num(s.y) || !num(s.angle) || !stairOf(s.model) || !levelOf(home, s.from) || !levelOf(home, s.to)) return 'The home is damaged: a stair cannot be read.';
    return null;
  }
  // One stair: does it fit in height, inside both levels, clear of partitions, furniture and other stairs?
  function checkStair(home, stair, defOf, docs) {
    const out = [], m = stairOf(stair.model), a = levelOf(home, stair.from), b = levelOf(home, stair.to), say = (code, text, level) => out.push({ code, text, level: level && level.id, stair: stair.id });
    const doc = (l) => (docs && docs.get(l.id)) || plan(l), up = r2(b.z - a.z);
    const between = home.levels.some((l) => l.z > a.z && l.z < b.z);
    if (up <= 0 || between) say('order', 'A stair links a level to the one right above it.');
    if (Math.abs(up - m.rise) > LIMITS.fit) say('rise', 'The stair climbs ' + m.rise + ' m but there are ' + up + ' m between ' + a.name + ' and ' + b.name + '. Set the storey to ' + m.rise + ' m or choose another stair.');
    if (up <= 0) return out;
    const land = landing(stair), hole = opening(home, stair), lower = doc(a), upper = doc(b);
    const kin = home.stairs.filter((s) => s.id !== stair.id);
    const test = (d, level, box, what, others) => {
      if (!P.boxInside(d.zones, box, 0.011)) { say('outside', what + ' goes out of ' + level.name + '.', level); return; }
      if (wallBoxes(d).some((w) => P.overlap(w, box))) say('wall', what + ' runs into a partition of ' + level.name + '.', level);
      const hit = footprints(d, defOf).filter((f) => f.box.zmin < 2 && P.overlap(f.box, box) && !(/rug|bathmat/.test(f.item.model) && !/opening|Stair/.test(what)));
      if (hit.length) say('furniture', what + ' runs into ' + hit.length + (hit.length > 1 ? ' pieces' : ' piece') + ' of furniture on ' + level.name + ' (' + hit[0].item.model + ').', level);
      if (others.some((o) => P.overlap(o, box))) say('stairs', what + ' runs into another stair on ' + level.name + '.', level);
    };
    // what the other stairs take on a level: their body where they start, their hole where they arrive
    const taken = (level) => kin.filter((s) => s.from === level.id).map(body).concat(kin.filter((s) => s.to === level.id).map((s) => opening(home, s)));
    test(lower, a, body(stair), 'The Stair', taken(a));
    test(lower, a, land.foot, 'The space at the foot of the stair', taken(a));
    test(upper, b, hole, 'The floor opening', taken(b));
    test(upper, b, land.head, 'The landing', taken(b));
    return out;
  }
  function check(home, defOf) {
    const bad = shape(home);
    if (bad) return [{ code: 'format', text: bad }];
    const out = [], docs = new Map(home.levels.map((l) => [l.id, plan(l)])), list = home.levels.slice().sort((a, b) => a.z - b.z);
    list.forEach((l, i) => {
      const say = (code, text) => out.push({ code, text, level: l.id }), above = list[i + 1];
      if (l.height < LIMITS.minHeight || l.height > LIMITS.maxHeight) say('height', l.name + ' is ' + l.height + ' m high: between ' + LIMITS.minHeight + ' and ' + LIMITS.maxHeight + ' m.');
      if (above && above.z - l.z < l.height + LIMITS.minSlab - 0.001) say('storey', 'Between ' + l.name + ' and ' + above.name + ' there are ' + r2(above.z - l.z) + ' m: at least ' + r2(l.height + LIMITS.minSlab) + ' m are needed for a ceiling at ' + l.height + ' m and a floor.');
      const a = P.audit(docs.get(l.id), defOf);
      if (a.outside.size) say('outside', l.name + ': ' + a.outside.size + ' piece(s) of furniture outside the plan.');
      if (a.overlapping.size) say('overlap', l.name + ': ' + a.overlapping.size + ' pieces of furniture cut into each other.');
      for (const w of docs.get(l.id).walls) { const c = P.wallCheck(w); if (c) { say('wall', l.name + ': ' + (P.WALL_MESSAGES[c] || c)); break; } }
    });
    for (const s of home.stairs) out.push(...checkStair(home, s, defOf, docs));
    const r = route(home, defOf);
    if (r.entryBlocked) out.push({ code: 'entry', text: 'The front door is blocked.', level: home.ground });
    for (const l of r.levels) {
      if (!l.reached) out.push({ code: 'unreachable', text: l.name + ' cannot be walked to from the front door.', level: l.id });
      else if (l.islands.length) out.push({ code: 'walk', text: l.name + ': ' + r2(l.islands.reduce((t, i) => t + i.area, 0)) + ' m² of floor cannot be reached.', level: l.id });
    }
    return out;
  }

  // ---- walking through the home ----
  // Each level is walked with P.walk, its stairs (the ones that start there) and its openings (the ones that arrive) in the way.
  // Two places of a level belong together when the walk from each finds the same floor out of reach.
  function route(home, defOf) {
    const levels = home.levels.map((l) => {
      const doc = plan(l), extra = {}, block = (key, box) => { extra[key] = { min: [-box.hx, -box.hy, 0], max: [box.hx, box.hy, 1.1] }; doc.items.push({ id: key, model: key, x: box.x, y: box.y, z: 0, angle: box.a * 180 / Math.PI, flags: 0 }); };
      const starts = [];
      for (const s of home.stairs) {
        if (s.from === l.id) { block('#body ' + s.id, body(s)); starts.push({ stair: s.id, end: 'foot', to: s.to, at: landing(s).footAt }); }
        if (s.to === l.id) { block('#hole ' + s.id, opening(home, s)); starts.push({ stair: s.id, end: 'head', to: s.from, at: landing(s).headAt }); }
      }
      if (l.id === home.ground) starts.unshift({ door: true, at: doc.entry || [0, 0] });
      // partitions as thick as site panels: P.walk can miss one thinner than its 10 cm cells
      doc.walls = doc.walls.map((w) => Object.assign({}, w, { style: 'a' }));
      const def = (m) => extra[m] || defOf(m);
      for (const s of starts) { s.walk = P.walk(doc, doc.floors[0], def, { entry: s.at }); s.ok = !s.walk.entryBlocked; s.key = s.ok ? JSON.stringify([s.walk.reached, s.walk.islands.map((i) => [i.area, i.x, i.y])]) : null; }
      return { level: l, starts };
    });
    const at = (id) => levels.find((l) => l.level.id === id), seen = new Map(), queue = [], first = at(home.ground).starts[0];
    // a visit: standing at one start of a level; `way` is how one got there from the front door
    const visit = (id, start, way) => { if (!start.ok || seen.has(id + start.key)) return; seen.set(id + start.key, { id, start, way }); queue.push({ id, start, way }); };
    visit(home.ground, first, [home.ground]);
    while (queue.length) {
      const v = queue.shift();
      for (const s of at(v.id).starts) if (s.stair && s.ok && s.key === v.start.key) visit(s.to, at(s.to).starts.find((o) => o.stair === s.stair), v.way.concat(s.stair, s.to));
    }
    const out = levels.map(({ level, starts }) => {
      const got = [...seen.values()].filter((v) => v.id === level.id), one = got[0];
      const same = (a, b) => Math.abs(a.x - b.x) < 0.06 && Math.abs(a.y - b.y) < 0.06;
      const islands = one ? one.start.walk.islands.filter((i) => got.every((v) => v.start.walk.islands.some((j) => same(i, j)))) : [];
      return { id: level.id, name: level.name, reached: !!one, way: one ? one.way : null, islands, blocked: starts.length ? starts[0].walk.blocked : [] };
    });
    // the flights climbed or descended on the way to a level, in metres along the slope
    for (const l of out) l.stairs = l.way ? r2(l.way.reduce((t, k) => { const s = home.stairs.find((v) => v.id === k); return s ? t + Math.hypot(stairOf(s.model).rise, stairOf(s.model).run) : t; }, 0)) : null;
    return { ok: out.every((l) => l.reached && !l.islands.length), entryBlocked: !first.ok, levels: out };
  }

  // Surfaces in m2: gross (inside the outer walls), openings, net (gross less the openings), and the rooms of each level.
  function areas(home) {
    const levels = home.levels.map((l) => {
      const doc = plan(l), gross = r2(doc.zones.filter((z) => z.kind !== 'exterior').reduce((t, z) => t + 4 * z.hx * z.hy, 0));
      const open = r2(home.stairs.filter((s) => s.to === l.id).reduce((t, s) => t + opening(home, s).area, 0));
      return { id: l.id, name: l.name, gross, openings: open, net: r2(gross - open), rooms: P.rooms(doc, doc.floors[0]).map((r) => ({ name: r.name || '', area: r.area })) };
    });
    const sum = (k) => r2(levels.reduce((t, l) => t + l[k], 0));
    return { levels, gross: sum('gross'), openings: sum('openings'), net: sum('net') };
  }

  // A place where a stair passes every check of checkStair without cutting a level in two: along the walls first, then
  // every half metre. model: one of STAIRS, or none for those that fit the storey. -> { model, from, to, x, y, angle } or null
  function suggestStair(home, from, to, defOf, model) {
    let a = need(home, from), b = need(home, to);
    if (a.z > b.z) [a, b] = [b, a];
    const docs = new Map([[a.id, plan(a)], [b.id, plan(b)]]), size = P.roomOf(docs.get(a.id));
    if (!size) return null;
    const before = new Set(route(home, defOf).levels.filter((l) => l.reached && l.islands.length).map((l) => l.id));
    for (const m of STAIRS) {
      if ((model && m.model !== model) || Math.abs(b.z - a.z - m.rise) > LIMITS.fit) continue;
      const list = [], g = LIMITS.gap, [x0, y0, x1, y1] = m.box;
      for (const angle of [0, 90, 180, 270]) {
        const e = P.footprint({ min: [x0, y0, 0], max: [x1, y1, 1] }, { x: 0, y: 0, z: 0, angle }), t = (angle / 90) % 2, hx = t ? e.hy : e.hx, hy = t ? e.hx : e.hy;
        const cx = [-size.w / 2 + hx + g, size.w / 2 - hx - g], cy = [hy + g, size.d - hy - g];
        if (cx[0] > cx[1] || cy[0] > cy[1]) continue;
        for (let x = cx[0]; ; x = Math.min(x + 0.5, cx[1])) {
          for (let y = cy[0]; ; y = Math.min(y + 0.5, cy[1])) {
            const edge = Math.min(x - cx[0], cx[1] - x), end = Math.min(y - cy[0], cy[1] - y);
            list.push({ stair: { id: '?', model: m.model, from: a.id, to: b.id, x: r2(x - e.x), y: r2(y - e.y), angle }, cost: (t ? end : edge) * 2 + (t ? edge : end) * 0.3 });
            if (y >= cy[1] - 1e-9) break;
          }
          if (x >= cx[1] - 1e-9) break;
        }
      }
      list.sort((p, q) => p.cost - q.cost || p.stair.angle - q.stair.angle || p.stair.x - q.stair.x || p.stair.y - q.stair.y);
      let walks = 0;
      for (const { stair } of list) {
        if (checkStair(home, stair, defOf, docs).length) continue;
        if (++walks > 12) break;
        const next = addStair(home, stair), r = route(next, defOf), was = route(home, defOf).levels.find((l) => l.id === a.id).reached;
        const good = r.levels.every((l) => !(l.id === a.id || l.id === b.id) || before.has(l.id) || !was || (l.reached && !l.islands.length));
        if (good && !r.entryBlocked) { const { id, ...rest } = stair; return rest; }
      }
    }
    return null;
  }

  // ---- out of the Studio ----
  // One level by itself, as an ordinary plan (to edit it, or to send it to a door).
  function levelProject(home, id) { return copy(need(home, id).project); }
  // The game takes one level. The answer has the shape of P.toRemote, with the text to show.
  function toRemote(home, target, name) {
    const bad = shape(home);
    if (bad) return { ok: false, code: 'format', text: bad };
    if (home.levels.length > 1 || home.stairs.length) return { ok: false, code: 'several_levels', text: REFUSED };
    return P.toRemote(home.levels[0].project, target, name || home.name);
  }

  return { FORMAT, VERSION, LIMITS, STAIRS, RAILINGS, REFUSED, stairOf, create, addLevel, duplicateLevel, removeLevel, setHeights, setPlan, addStair, moveStair, removeStair, suggestStair,
    opening, landing, railing, modelAt, body, shape, checkStair, check, route, areas, levelProject, toRemote };
});
