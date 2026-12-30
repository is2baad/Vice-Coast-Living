// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: a garage as a project like any other. No DOM: the browser (window.VCLGarageDoc) and Node for the tests.
//
// In a file, a project says `parking: "<the plan as text>"` (js/garage-plan.js) and `version: 3`:
//   - a garage or a parking alone: property.id is "garage"; the room and the free decoration are written as in any project too,
//     so that the library, the undo, the versions and the catalogue need to know nothing of garages;
//   - a home with a parking level under it: the project of the home, plus that text, and `below: { models, items, marks }`, the
//     decoration of that level.
// The text only names the pieces the game can put in a parking (GP.keyOf); the others stay in the project.
// In the editor, the document of a garage has `parking` (the plan without its decoration, which is in `items`). A home and
// its parking are two documents that know each other: home.below and garage.above. A project without `parking` is untouched.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), require('./edit.js'), require('./garage-plan.js'));
  else root.VCLGarageDoc = factory(root.VCLProject, root.VCLEdit, root.VCLGaragePlan);
})(typeof self !== 'undefined' ? self : this, function (P, E, GP) {
  'use strict';
  const ID = 'garage';

  // The room of the document follows the plan.
  function sync(doc) {
    const p = doc.parking;
    doc.zones = [{ kind: 'interior', x: 0, y: p.d / 2, hx: p.w / 2, hy: p.d / 2, angle: 0, zmin: 0, zmax: p.h }];
    doc.floors = [{ name: 'Parking', z: 0, height: p.h }];
    return doc;
  }
  const pieces = (plan) => { const models = [...new Set(plan.items.map((i) => GP.modelOf(i[0])))]; return { models, items: plan.items.map((i) => [models.indexOf(GP.modelOf(i[0])) + 1, i[1], i[2], P.r2((i[3] || 0) + GP.rise(i[0])), i[4] || 0, 0]) }; };
  // The project of a plan, as a file holds it. meta: { outdoor: true } for a parking drawn without walls.
  function make(plan, name, meta) {
    const p = GP.clone(plan), out = P.blank(ID, name || p.name || 'Garage', p.w, p.d, p.h);
    p.name = out.property.name;
    Object.assign(out, pieces(Object.assign({ items: [] }, p)), { version: P.WITH_PARKING, parking: GP.encode(p) });
    if (meta) Object.assign(out.meta, meta);
    return out;
  }
  // The document of a garage from its plan. rows: the same decoration as pieces of a project (they may carry lights and marks).
  function docOf(plan, project) {
    const p = GP.clone(plan), base = E.open(project && (project.items.length || !p.items.length) ? project : make(p, p.name));
    delete p.items;
    base.parking = p;
    return sync(base);
  }
  // Any project -> the document of the editor. The text was read by P.check already: here it can be read.
  function open(project) {
    const plan = project && project.parking !== undefined ? GP.decode(project.parking) : null;
    if (!plan) return E.open(project);
    if (project.property.id === ID) return docOf(plan, project);
    const home = E.open(project);
    return join(home, docOf(plan, project.below ? Object.assign(make(plan, plan.name), GP.clone(project.below)) : null));
  }
  function join(home, garage) {
    home.below = garage; garage.above = home; garage.property = home.property;
    return home;
  }
  const split = (home) => { if (home.below) delete home.below.above; delete home.below; return home; };

  // The whole plan of a garage document, its decoration included: what is written and what the game gets.
  function plan(doc) {
    const out = GP.clone(doc.parking);
    if (!doc.above) out.name = doc.property.name;
    out.items = doc.items.filter((i) => GP.keyOf(i.model)).map((i) => { const k = GP.keyOf(i.model); return [k, P.r2(i.x), P.r2(i.y), P.r2(i.z - GP.rise(k)), P.angle360(i.angle)]; }).slice(0, GP.LIMITS.items);
    while (out.items.length && GP.encode(out).length > GP.LIMITS.text) out.items.pop();
    return out;
  }
  // The decoration that only the Studio shows: not in the list of the game, or more than a plan can say.
  const left = (doc) => doc.items.length - plan(doc).items.length;
  // The project of a document, whichever of its two levels is given.
  function pack(doc) {
    const top = doc.above || doc, under = top.below || (top.parking ? top : null), out = E.pack(top);
    if (under) { out.parking = GP.encode(plan(under)); out.version = P.WITH_PARKING; delete out.below; }
    if (under && under !== top && under.items.length) { const p = E.pack(under); out.below = Object.assign({ models: p.models, items: p.items }, p.marks ? { marks: p.marks } : null); }
    return out;
  }

  // ---- the picture of a plan, for the cards: an SVG text, no script and no name inside --------------------------------------
  const INK = { compact: '#46e1d7', standard: '#8fb4ff', suv: '#ffc04d', workshop: '#ff9646', custom: '#c77dff' };
  const KITS = { repair: '#ff9646', paint: '#ff3e96', custom: '#c77dff' };
  function picture(project, o) {
    const p = GP.decode(project.parking);
    if (!p) return null;
    const W = (o && o.width) || 320, H = (o && o.height) || 200, ends = [[-p.w / 2, 0], [p.w / 2, p.d]].concat(p.lift ? GP.corners(GP.cabinBox(p.lift)) : []), lo = [0, 1].map((k) => Math.min(...ends.map((q) => q[k]))), hi = [0, 1].map((k) => Math.max(...ends.map((q) => q[k])));
    const s = Math.min((W - 32) / (hi[0] - lo[0]), (H - 28) / (hi[1] - lo[1])), n = (v) => String(Math.round(v * 10) / 10);
    const X = (x) => W / 2 + (x - (lo[0] + hi[0]) / 2) * s, Y = (y) => H / 2 - (y - (lo[1] + hi[1]) / 2) * s, open_ = project.meta && project.meta.outdoor === true;
    const poly = (list, attrs, line) => '<poly' + (line ? 'line' : 'gon') + ' points="' + list.map((q) => n(X(q[0])) + ',' + n(Y(q[1]))).join(' ') + '" ' + attrs + '/>';
    const out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" width="' + W + '" height="' + H + '">'];
    const h = p.w / 2;
    out.push(poly([[-h, 0], [h, 0], [h, p.d], [-h, p.d]], open_ ? 'fill="#58c98a" fill-opacity=".12" stroke="#58c98a" stroke-dasharray="5 4"' : (o && o.paper ? 'fill="#ffffff" stroke="#222222" stroke-width="2"' : 'fill="#3a2760" stroke="#46e1d7" stroke-width="2"')));
    for (const b of p.bays) {
      const c = INK[b.t] || INK.custom, at = (u, v) => { const q = GP.beside(b, u, v, 0, 0); return [q.x, q.y]; }, w = b.w / 2, l = b.l / 2;
      out.push(poly(GP.corners(GP.bayBox(b)), 'fill="' + c + '" fill-opacity=".10"'), poly([at(-w, -l), at(-w, l), at(w, l), at(w, -l)], 'fill="none" stroke="' + c + '" stroke-width="1.2"', true));
      const cw = GP.carWide(b) / 2, cl = b.l * 0.44;                                                  // the car: a body and its glass
      out.push(poly([[-cw, -cl], [-cw, cl * 0.8], [-cw * 0.7, cl], [cw * 0.7, cl], [cw, cl * 0.8], [cw, -cl]].map(([u, v]) => at(u, v)), 'fill="' + c + '" fill-opacity=".34"'),
        poly([[-cw * 0.75, -cl * 0.55], [-cw * 0.75, cl * 0.35], [cw * 0.75, cl * 0.35], [cw * 0.75, -cl * 0.55]].map(([u, v]) => at(u, v)), 'fill="#180c2c" fill-opacity=".45"'));
    }
    for (const w of p.walls) out.push(poly(GP.corners(GP.wallBox(w)), 'fill="#d9d4c7"'));
    for (const q of p.pillars) out.push('<circle cx="' + n(X(q.x)) + '" cy="' + n(Y(q.y)) + '" r="' + n(Math.max(1.6, 0.32 * s)) + '" fill="#d9d4c7"/>');
    for (const k of Object.keys(p.kit || {})) if (p.kit[k]) out.push(poly(GP.corners(GP.kitBox(p.kit[k])), 'fill="' + KITS[k] + '" fill-opacity=".7"'));
    if (p.lift) out.push(poly(GP.corners(GP.cabinBox(p.lift)), 'fill="#4aa8ff" fill-opacity=".45" stroke="#4aa8ff"'));
    if (p.gate) { const [rx, ry] = GP.right(p.gate.yaw), g = p.gate.w / 2; out.push(poly([[p.gate.x - rx * g, p.gate.y - ry * g], [p.gate.x + rx * g, p.gate.y + ry * g]], 'fill="none" stroke="#ff3e96" stroke-width="4"', true)); }
    out.push('</svg>');
    return out.join('');
  }
  // What can be saved of a damaged file: a garage from its plan alone, else null.
  function rescue(data) {
    const p = data && data.property && data.property.id === ID ? GP.decode(data.parking) : null;
    return p ? make(p, typeof data.property.name === 'string' && data.property.name.trim() ? data.property.name.slice(0, 60) : p.name) : null;
  }
  // What a card says of it: "8 spaces", "2 spaces, 3 stations".
  function words(project) {
    const p = GP.decode(project.parking);
    if (!p) return 'a garage';
    const kits = Object.keys(p.kit || {}).filter((k) => p.kit[k]).length;
    return p.bays.length + ' place' + (p.bays.length === 1 ? '' : 's') + (kits ? ', ' + kits + ' station' + (kits === 1 ? '' : 's') : '');
  }

  // ---- where a new one starts --------------------------------------------------------------------------------------------
  // A row of `n` places side by side: its first place has the middle (x, y), the next ones go to the right of their nose.
  function row(n, first, from) {
    const out = [], [rx, ry] = GP.right(first.yaw);
    for (let i = 0; i < n; i++) out.push(Object.assign({}, first, { n: from + i, x: P.r2(first.x + rx * first.w * i), y: P.r2(first.y + ry * first.w * i) }));
    return out;
  }
  const START = [
    { id: 'private', name: 'Private Garage', text: 'Your own cars, behind your own door.', from: 'double2' },
    { id: 'residential', name: 'Residential Parking', text: 'A small shared level under a building.', from: 'compact4' },
    { id: 'underground', name: 'Underground Parking', text: 'More places, pillars, a gate and a lift.', from: 'modern8' },
    { id: 'outdoor', name: 'Outdoor Parking', text: 'Open air: places on both sides of a lane.', outdoor: true },
    { id: 'workshop', name: 'Workshop', text: 'Room to repair, paint and customize.', from: 'workshop2' },
  ];
  function start(id) {
    const s = START.find((q) => q.id === id);
    if (!s) return null;
    if (!s.outdoor) { const p = GP.get(s.from); return p ? make(Object.assign(p, { id: 'custom', name: s.name }), s.name) : null; }
    const [w, l] = GP.SIZES.standard, at = { w, l, t: 'standard' }, W = 2 * l + 7, D = 5 * w + 2;
    const plan_ = { v: 1, id: 'custom', name: s.name, kind: 'residential', level: 1, w: P.r2(W), d: P.r2(D), h: GP.HEIGHT, look: 'compact',
      bays: row(5, Object.assign({ x: -W / 2 + l / 2, y: 1 + w / 2, yaw: 90 }, at), 1).concat(row(5, Object.assign({ x: W / 2 - l / 2, y: D - 1 - w / 2, yaw: 270 }, at), 6)),
      walls: [], pillars: [], gate: { x: 0, y: 0, yaw: 0, w: 5, kind: 'barrier' }, drive: { x: 0, y: 4, yaw: 0 }, lift: { x: 0, y: P.r2(D), yaw: 180 }, kit: {}, items: [] };
    return make(plan_, s.name, { outdoor: true });
  }
  // The name a ready-made plan has on its card, where the short one of the game says less.
  const TITLES = { single1: 'Small Home Garage', double2: 'Double Garage', triple3: 'Luxury Villa Garage', modern8: 'Underground Residential Parking', workshop2: 'Modern Workshop' };
  const title = (id) => TITLES[id] || GP.get(id).name;
  const preset = (id) => { const p = GP.get(id); return p ? make(p, title(id)) : null; };

  return { ID, INK, KITS, START, sync, make, docOf, open, join, split, plan, left, pack, picture, words, rescue, row, start, preset, title, isGarage: (p) => !!p && !!p.property && p.property.id === ID && typeof p.parking === 'string' };
});
