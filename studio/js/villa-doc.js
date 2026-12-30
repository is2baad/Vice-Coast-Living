// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: a villa as a project like any other. No DOM: the browser (window.VCLVillaDoc) and Node for the tests.
//
// In a file, a project says `villa: "<the plan as text>"` (js/villa-rules.js, the text of core/vcl_villa_plan.luau) and
// `version: 4` ; its property.id is "villa". The text says everything, furniture included: `items` stays empty. The plot is written
// as an outdoor zone and the storeys as floors, so that the library, the undo and the versions need to know nothing of villas.
// In the editor, the document of a villa has `villa` (the plan). A project without it is untouched.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), require('./edit.js'), require('./villa-plan.js'));
  else root.VCLVillaDoc = factory(root.VCLProject, root.VCLEdit, root.VCLVillaPlan);
})(typeof self !== 'undefined' ? self : this, function (P, E, VP) {
  'use strict';
  const ID = 'villa', NAME = 60;

  // The plot and the floors of the document follow the plan.
  function sync(doc) {
    const p = doc.villa;
    doc.zones = [{ kind: 'exterior', x: 0, y: p.d / 2, hx: p.w / 2, hy: p.d / 2, angle: 0, zmin: 0, zmax: 0.4 }];
    doc.floors = VP.storeys(p).map((s) => ({ name: s.name, z: P.r2(s.z), height: P.r2(s.height) }));
    doc.entry = [p.entry[0], p.entry[1]];
    return doc;
  }
  // A name as the text of a plan can say it.
  const nameText = (v) => String(v || '').replace(/[^A-Za-z0-9 \-_.]/g, ' ').replace(/ +/g, ' ').trim().slice(0, 40);
  function make(plan, name) {
    const p = VP.whole(plan), out = P.blank(ID, name || p.name || 'Villa', p.w, p.d, 3);
    p.name = nameText(out.property.name) || 'Villa';
    const d = sync({ villa: p });
    return Object.assign(out, { version: P.WITH_VILLA, zones: d.zones, floors: d.floors, entry: d.entry, villa: VP.text(p) });
  }
  function docOf(plan, project) {
    const base = E.open(project || make(plan));
    base.villa = VP.whole(plan); base.items = []; base.walls = [];
    return sync(base);
  }
  // The project of a villa -> the document of the editor ; the text was read by P.check already. null: not a villa.
  function open(project) {
    const plan = project && project.villa !== undefined ? VP.decode(project.villa) : null;
    return plan ? docOf(plan, project) : null;
  }
  // The plan as it is written: with the name of the project.
  function plan(doc) { const p = VP.clone(doc.villa); p.name = nameText(doc.property.name) || 'Villa'; return p; }
  function pack(doc) {
    const out = E.pack(Object.assign({}, doc, { items: [], walls: [] }));
    out.villa = VP.text(plan(doc)); out.version = P.WITH_VILLA;
    return out;
  }

  // ---- the picture of a plan, for the cards and the paper: an SVG text, no script and no name inside ---------------------------
  const INK = { garden: '#58c98a', slab: '#d9d4c7', wall: '#fffaf4', glass: '#46e1d7', water: '#4aa8ff', item: '#c77dff', tree: '#3fae6d', stairs: '#ff9646', car: '#8fb4ff', gate: '#ff3e96' };
  const inkOf = (key) => (VP.isGreen(key) ? INK.tree : INK.item);
  // k: the storey shown, the ground floor when it is not given.
  function picture(project, o) {
    const p = VP.decode(project.villa);
    if (!p) return null;
    const k = o && o.k !== undefined ? o.k : 0, W = (o && o.width) || 320, H = (o && o.height) || 200, paper = !!(o && o.paper), s = Math.min((W - 24) / p.w, (H - 20) / p.d), n = (v) => String(Math.round(v * 10) / 10);
    const X = (x) => W / 2 + x * s, Y = (y) => H / 2 - (y - p.d / 2) * s, out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" width="' + W + '" height="' + H + '">'];
    const poly = (list, attrs) => out.push('<polygon points="' + list.map((q) => n(X(q[0])) + ',' + n(Y(q[1]))).join(' ') + '" ' + attrs + '/>'), at = (key, attrs) => { const b = VP.box(p, key); if (b) poly(VP.corners(b), attrs); };
    const dark = paper ? '#222222' : INK.wall;
    poly([[-p.w / 2, 0], [p.w / 2, 0], [p.w / 2, p.d], [-p.w / 2, p.d]], 'fill="' + INK.garden + '" fill-opacity="' + (paper ? '.10' : '.22') + '" stroke="' + INK.garden + '"');
    p.slabs.forEach((v, i) => { if (v[0] === k) at('slab:' + i, 'fill="' + (paper ? '#eeeeee' : '#4b3a70') + '"'); });
    if (p.pool && k <= 0) at('pool', 'fill="' + INK.water + '" fill-opacity=".7" stroke="' + dark + '"');
    p.fences.forEach((v, i) => { if (k <= 0) at('fence:' + i, 'fill="' + (/hedge/.test(v[0]) ? INK.tree : '#a98b62') + '"'); });
    p.items.forEach((v, i) => {
      const f = v[4] === undefined ? -1 : v[4];
      if (f !== k && !(k === 0 && f < 0)) return;
      const b = VP.box(p, 'item:' + i);
      if (VP.isTree(v[0])) out.push('<circle cx="' + n(X(v[1])) + '" cy="' + n(Y(v[2])) + '" r="' + n(Math.max(b.hx, b.hy) * s) + '" fill="' + INK.tree + '" fill-opacity=".55"/>');
      else poly(VP.corners(b), 'fill="' + inkOf(v[0]) + '" fill-opacity=".45"');
    });
    p.stairs.forEach((v, i) => { if (v[0] === k) at('stair:' + i, 'fill="' + INK.stairs + '" fill-opacity=".55"'); });
    if (p.garage && k === 0) p.garage.bays.forEach((b, i) => at('bay:' + i, 'fill="' + INK.car + '" fill-opacity=".25" stroke="' + INK.car + '"'));
    p.walls.forEach((w, i) => { if (w[0] !== k) return; at('wall:' + i, 'fill="' + dark + '"'); (w[5] || []).forEach((q, j) => at('open:' + i + ':' + j, 'fill="' + (q[0] === 'gate' ? INK.gate : q[0] === 'gap' ? '#4b3a70' : INK.glass) + '"')); });
    p.rails.forEach((v, i) => { if (v[0] === k) at('rail:' + i, 'fill="' + INK.glass + '"'); });
    out.push('</svg>');
    return out.join('');
  }
  // What can be saved of a damaged file: a villa from its plan alone, else null.
  function rescue(data) {
    const p = data && data.property && data.property.id === ID ? VP.decode(data.villa) : null;
    return p ? make(p, typeof data.property.name === 'string' && data.property.name.trim() ? data.property.name.slice(0, NAME) : p.name) : null;
  }
  const facts = (project) => { const p = VP.decode(project.villa); return p ? VP.facts(p) : []; };
  // What a card says of it: "2 levels, garage for 2 cars, ornamental pool".
  function words(project) {
    const p = VP.decode(project.villa);
    if (!p) return 'a villa';
    const n = VP.top(p) + 1, cars = p.garage ? p.garage.bays.length : 0;
    return [n + (n === 1 ? ' level' : ' levels'), cars ? 'garage for ' + cars + (cars === 1 ? ' car' : ' cars') : '', p.pool ? 'ornamental pool' : ''].filter(Boolean).join(', ');
  }

  // ---- where a new one starts ----------------------------------------------------------------------------------------------------
  const TEXT = { coastal: 'White concrete, glass and a terrace over the garden.', mansion: 'Three levels, a roof terrace and a garage for three cars.', suburban: 'A family house, its garden and its fence.' };
  const START = [{ id: 'plot', name: 'Empty plot', w: 28, d: 38, text: '28 x 38 m, as the land for sale at the Hamlet and in Belville. Your own villa, from the first wall.' }, { id: 'plot_small', name: 'Small empty plot', w: 22, d: 30, text: '22 x 30 m, as the land for sale in Capri.' }];
  function start(id) {
    const s = START.find((q) => q.id === id);
    if (!s) return null;
    return make({ v: 1, id: 'custom', name: 'My villa', w: s.w, d: s.d, raise: 0.1, entry: [0, 0.5] }, 'My villa');
  }
  const preset = (id) => { const p = VP.preset(id); return p ? make(p, p.name) : null; };
  return { ID, INK, TEXT, START, sync, make, docOf, open, plan, pack, picture, words, facts, rescue, start, preset, inkOf, nameText, isVilla: (p) => !!p && !!p.property && p.property.id === ID && typeof p.villa === 'string' };
});
