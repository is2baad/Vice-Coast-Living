// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the library of projects kept in this browser. What a card shows, the picture of a plan, how the
// list is searched and sorted, names, and the work put aside when a plan is replaced without being saved.
// No DOM and no storage here: the same file runs in the browser (window.VCLLibrary) and under Node for the tests.
//
// The projects stay where they always were ('vcl-studio/projects': { name: { saved, project, groups, versions } }):
// nothing in them changes. What only the library needs (favourites, when each was opened, the order chosen) is
// kept apart ('vcl-studio/library'), and losing it loses no project.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'));
  else root.VCLLibrary = factory(root.VCLProject);
})(typeof self !== 'undefined' ? self : this, function (P) {
  'use strict';

  const MAX_ASIDE = 8;                         // pieces of unsaved work kept
  const NAME = 60;                             // characters of a name
  const SORTS = { recent: 'Most recent', name: 'Name', area: 'Largest' };
  const plain = (t) => String(t || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  // "__proto__" as a key of an ordinary object is not stored: the project would be said kept, and lost.
  const cleanName = (t) => String(t || '').replace(/[\u0000-\u001F\u007F]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, NAME).trim().replace(/^__proto__$/, 'proto');
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  const own = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});

  // ---- the picture of a plan -------------------------------------------------------------------------------
  // Drawn from the project itself: the limits of the home, the furniture as the boxes of its models, the
  // partitions with their openings. An SVG text (no script, no name inside), used as the source of an image.
  // o: { defOf(model), colourOf(entry), floor, wallOf(style), symbols (js/symbols.js), width, height }.
  // A composition as a project without a home, for its picture.
  function ofComposition(c) {
    const models = [...new Set(c.items.map((i) => i.model))];
    return { format: P.FORMAT, version: P.VERSION, property: { id: 'set', name: String(c.name || 'Set') }, floors: [{ name: 'Set', z: 0, height: 8 }], models, items: c.items.map((i) => [models.indexOf(i.model) + 1, i.x, i.y, i.z, i.angle, 0]) };
  }
  // What is left of a damaged project: a project that opens, without the pieces, partitions or settings that cannot be read.
  // { project, items: [kept, lost], walls: [kept, lost], other: [what was put back to its default] }, or null when nothing can be opened.
  function repair(data) {
    let p;
    try { p = JSON.parse(JSON.stringify(data)); } catch (e) { return null; }
    if (!p || typeof p !== 'object' || p.format !== P.FORMAT || (typeof p.version === 'number' && p.version > P.VERSION)) return null;
    const list = (v) => (Array.isArray(v) ? v : []), other = [], bare = () => P.blank('free', 'Repaired plan');
    if (!Number.isInteger(p.version) || p.version < 1) p.version = P.VERSION;
    if (!p.property || typeof p.property !== 'object' || typeof p.property.id !== 'string' || !p.property.id || p.property.id.length > 200) p.property = bare().property;
    const good = (extra) => P.check(Object.assign(bare(), { version: p.version, property: p.property }, JSON.parse(JSON.stringify(extra)))).ok;
    if (!good({})) p.property = bare().property;
    // the pieces and the partitions one by one; the models are numbered again, for those that are left
    const names = list(p.models), models = [], items = [], walls = [], was = [list(p.items).length, list(p.walls).length];
    for (const it of list(p.items)) {
      const name = Array.isArray(it) ? names[it[0] - 1] : null;
      if (typeof name !== 'string' || items.length >= P.MAX_ITEMS || !good({ models: [name], items: [[1].concat(it.slice(1))] })) continue;
      if (!models.includes(name)) models.push(name);
      items.push([models.indexOf(name) + 1].concat(it.slice(1)));
    }
    for (const w of list(p.walls)) if (walls.length < P.WALL.MAX_WALLS && good({ walls: [w] })) walls.push(w);
    const out = Object.assign({}, p, { models, items });
    if (p.walls !== undefined) out.walls = walls;
    if (!good({ zones: p.zones === undefined ? null : p.zones, floors: [] }) || !list(p.zones).length) { if (p.zones !== undefined) other.push('the limits of the home'); Object.assign(out, { zones: bare().zones, floors: bare().floors }); }
    // the rest: each part that keeps the project from opening goes back to its default
    for (const [key, name] of [['meta', 'the notes'], ['frame', 'the place in the game'], ['natives', 'the objects of the game'], ['floors', 'the levels'], ['finish', 'the finishes'], ['entry', 'the entrance'], ['rooms', 'the names of the rooms'], ['doors', 'the inner doors']]) {
      if (out[key] === undefined || P.check(JSON.parse(JSON.stringify(out))).ok) continue;
      const kept = out[key];
      delete out[key];
      if (!good({ [key]: kept }) || P.check(JSON.parse(JSON.stringify(out))).ok) other.push(name); else out[key] = kept;
    }
    if (!P.check(out).ok) return null;
    try { P.expand(JSON.parse(JSON.stringify(out))); } catch (e) { return null; }
    return { project: out, items: [items.length, was[0] - items.length], walls: [walls.length, was[1] - walls.length], other };
  }

  function picture(project, o) {
    const opt = o || {}, W = opt.width || 320, H = opt.height || 200;
    let doc;
    try { doc = P.expand(JSON.parse(JSON.stringify(project))); } catch (e) { return null; }
    const f = doc.floors[0], zones = doc.zones, pts = [];
    for (const z of zones) pts.push(...P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) }));
    if (!pts.length) for (const it of doc.items) pts.push(...P.corners(P.footprint(opt.defOf ? opt.defOf(it.model) : null, it)));
    if (!pts.length) pts.push([-4, 0], [4, 6]);
    const xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]), x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
    const s = Math.min((W - 28) / Math.max(x1 - x0, 0.5), (H - 28) / Math.max(y1 - y0, 0.5));
    const n = (v) => String(Math.round(v * 10) / 10);
    const X = (x) => W / 2 + (x - (x0 + x1) / 2) * s, Y = (y) => H / 2 - (y - (y0 + y1) / 2) * s;
    const poly = (list, attrs) => '<polygon points="' + list.map((p) => n(X(p[0])) + ',' + n(Y(p[1]))).join(' ') + '" ' + attrs + '/>';
    const safe = (c, d) => (/^#[0-9a-fA-F]{6}$/.test(c || '') ? c : d);
    const out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" width="' + W + '" height="' + H + '">'];
    for (const z of zones) {
      const box = P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) });
      out.push(z.kind === 'exterior' ? poly(box, 'fill="#58c98a" fill-opacity=".12" stroke="#58c98a" stroke-dasharray="5 4"') : poly(box, 'fill="' + safe(opt.floor, '#3a2760') + '" fill-opacity="' + (opt.floor ? '.4' : '1') + '" stroke="#46e1d7" stroke-width="2"'));
    }
    const here = (z) => z >= f.z - 0.3 && z < f.z + (f.height || 2.8) - 0.05;
    const defOf = opt.defOf || (() => null), rows = opt.symbols ? opt.symbols.order(doc.items, defOf) : doc.items.slice().sort((a, b) => a.z - b.z);
    for (const it of rows) {
      if (!here(it.z)) continue;
      const e = defOf(it.model), c = safe(opt.colourOf ? opt.colourOf(e) : null, '#a0a8c0'), box = P.footprint(e, it), rug = !!e && e.sub === 'rugs';
      out.push(poly(P.corners(box), 'fill="' + c + '" fill-opacity="' + (rug ? '.14' : '.38') + '" stroke="' + c + '" stroke-opacity="' + (rug ? '.5' : '1') + '" stroke-width=".8"'));
      // the signs of the pieces one can make out at this size
      if (opt.symbols && !rug && Math.max(box.hx, box.hy) * 2 * s > 9) for (const m of opt.symbols.marks(e, it)) {
        out.push('<poly' + (m.close ? 'gon' : 'line') + ' points="' + m.pts.map((p) => n(X(p[0])) + ',' + n(Y(p[1]))).join(' ') + '" fill="' + (m.fill ? c : 'none') + '" fill-opacity=".45" stroke="' + c + '" stroke-width=".6"/>');
      }
    }
    const t = Math.max(P.WALL.THICK, 2.5 / s) / 2;
    for (const w of doc.walls) {
      const L = P.wallLength(w);
      if (!here(w.z || 0) || !(L > 0)) continue;
      const ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, c = safe(opt.wallOf ? opt.wallOf(w.style) : null, '#d9d4c7');
      for (const [a, b] of P.wallRuns(w)) out.push(poly([[a, t], [b, t], [b, -t], [a, -t]].map(([k, v]) => [w.x1 + ux * k - uy * v, w.y1 + uy * k + ux * v]), 'fill="' + c + '"'));
    }
    const at = doc.entry || [0, 0];
    if (zones.length) out.push('<circle cx="' + n(X(at[0])) + '" cy="' + n(Y(at[1])) + '" r="4" fill="#ff3e96"/>');
    out.push('</svg>');
    return out.join('');
  }
  const imageUrl = (svg) => (svg ? 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg) : '');

  // ---- what a card says ------------------------------------------------------------------------------------
  // The floor area of the lowest level of a project (its limits, as in the status bar), in square metres.
  function area(p) {
    const f = (p.floors || [])[0], z0 = f && typeof f.z === 'number' ? f.z : null;
    return P.r1((p.zones || []).filter((z) => z.kind !== 'exterior' && (z0 === null || (z0 >= z.zmin - 0.5 && z0 < z.zmax))).reduce((a, z) => a + 4 * z.hx * z.hy, 0));
  }
  function cards(all, extra) {
    const x = own(extra), fav = own(x.fav), opened = own(x.opened), out = [];
    for (const name of Object.keys(own(all))) {
      const e = all[name];
      if (!e || typeof e !== 'object' || !e.project) continue;
      const p = e.project, ok = P.check(JSON.parse(JSON.stringify(p))).ok, saved = String(e.saved || ''), last = String(opened[name] || '');
      out.push({ name, entry: e, ok, fav: !!fav[name], saved, last: last > saved ? last : saved, home: ok ? p.property.name || p.property.id : '',
        area: ok ? area(p) : 0, items: ok ? p.items.length : 0, walls: ok ? (p.walls || []).length : 0, versions: Array.isArray(e.versions) ? e.versions : [] });
    }
    return out;
  }
  // o: { query, sort: 'recent' | 'name' | 'area', fav }. Favourites do not jump the queue: the order is the one chosen.
  function list(all, extra, o) {
    const opt = o || {}, words = plain(opt.query).split(/\s+/).filter(Boolean);
    const by = { recent: (a, b) => b.last.localeCompare(a.last), name: () => 0, area: (a, b) => b.area - a.area }[opt.sort] || ((a, b) => b.last.localeCompare(a.last));
    return cards(all, extra).filter((c) => (!opt.fav || c.fav) && words.every((w) => plain(c.name + ' ' + c.home).includes(w)))
      .sort((a, b) => by(a, b) || plain(a.name).localeCompare(plain(b.name)) || a.name.localeCompare(b.name));
  }

  // ---- changes: each returns new objects, the ones given are left alone ---------------------------------------
  // A name nobody has yet: "Loft", "Loft 2", "Loft 3"...
  function freeName(all, wanted) {
    const base = cleanName(wanted) || 'Untitled';
    if (!has(own(all), base)) return base;
    for (let i = 2; ; i++) { const n = base.slice(0, NAME - 5).trim() + ' ' + i; if (!has(all, n)) return n; }
  }
  const copyOf = (v) => JSON.parse(JSON.stringify(v));
  function duplicate(all, name, now) {
    if (!has(own(all), name)) return null;
    const base = name.replace(/ copy( \d+)?$/, '').slice(0, NAME - 10).trim() + ' copy', to = freeName(all, base), next = Object.assign({}, all);
    next[to] = { saved: now, project: copyOf(all[name].project), groups: copyOf(all[name].groups || []), versions: [] };
    return { all: next, name: to };
  }
  // { ok, all, extra, name } or { ok: false, code: 'empty' | 'taken' | 'missing' }. The versions follow the project.
  function rename(all, extra, from, to) {
    const name = cleanName(to);
    if (!has(own(all), from)) return { ok: false, code: 'missing' };
    if (!name) return { ok: false, code: 'empty' };
    if (name !== from && has(all, name)) return { ok: false, code: 'taken' };
    const next = {};
    for (const k of Object.keys(all)) next[k === from ? name : k] = all[k];
    const x = Object.assign({}, own(extra));
    for (const part of ['fav', 'opened']) { const m = Object.assign({}, own(x[part])); if (has(m, from)) { const v = m[from]; delete m[from]; m[name] = v; } x[part] = m; }
    return { ok: true, all: next, extra: x, name };
  }
  function remove(all, extra, name) {
    const next = Object.assign({}, own(all)), x = Object.assign({}, own(extra));
    delete next[name];
    for (const part of ['fav', 'opened']) { const m = Object.assign({}, own(x[part])); delete m[name]; x[part] = m; }
    return { all: next, extra: x };
  }

  // ---- work put aside --------------------------------------------------------------------------------------
  // A plan that was replaced, or deleted, before it was saved: [{ at, name, why, project, groups }], newest first.
  // The same content is kept once, an empty plan is not kept at all.
  function putAside(aside, entry) {
    const p = entry && entry.project, rows = Array.isArray(aside) ? aside.filter((a) => a && a.project) : [];
    if (!p || !((p.items || []).length + (p.walls || []).length)) return rows;
    const key = (q) => JSON.stringify([q.property, q.items, q.walls || [], q.models, q.zones]);
    return [entry].concat(rows.filter((a) => key(a.project) !== key(p))).slice(0, MAX_ASIDE);
  }

  return { SORTS, NAME, MAX_ASIDE, picture, imageUrl, area, cards, list, cleanName, freeName, duplicate, rename, remove, putAside, repair, ofComposition };
});
