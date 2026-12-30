// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the figures behind the editing tools. What a project holds that the Studio does not know, marks on
// pieces (locked, secondary), mirror, spacing, rows, what a piece can stand on, partitions that cross, dimensions,
// the technical weight of a home, and what hides or stops a person in the 3D views.
// No DOM and no three.js here: the same file runs in the browser (window.VCLEdit) and under Node for the tests.
// Axes and units are those of js/vcl-project.js: x right, y forward, z up, metres, degrees counter-clockwise.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), require('./gizmo.js'));
  else root.VCLEdit = factory(root.VCLProject, root.VCLGizmo);
})(typeof self !== 'undefined' ? self : this, function (P, G) {
  'use strict';

  const isMap = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
  const copy = (v) => JSON.parse(JSON.stringify(v));

  // ---- opening and packing a project without losing anything ----------------------------------------------------
  // js/vcl-project.js reads and writes the fields it knows. What else a file holds (written by a newer Studio, or by
  // hand) is carried beside the document, and written back as it was. A field that js/vcl-project.js learns to write
  // must be added to KNOWN: its own version then wins.
  const KNOWN = {
    top: ['format', 'version', 'property', 'frame', 'models', 'items', 'zones', 'floors', 'walls', 'natives', 'meta', 'finish', 'entry', 'lift', 'rooms', 'marks', 'doors', 'parking', 'below', 'villa'],
    property: ['id', 'name'], frame: ['x', 'y', 'z', 'heading'], finish: P.FINISH_KEYS.concat('windows'),
    zone: ['kind', 'x', 'y', 'hx', 'hy', 'angle', 'zmin', 'zmax'], floor: ['name', 'z', 'height'],
  };
  function rest(v, known) {
    if (!isMap(v)) return null;
    const out = {};
    for (const k of Object.keys(v)) if (!known.includes(k)) out[k] = copy(v[k]);
    return Object.keys(out).length ? out : null;
  }
  // marks: { locked: [n, ...], secondary: [n, ...], lighter: true }: places in "items", 1 = the first (as the game
  // counts). They change nothing in the pieces themselves, and are left out when there is none.
  function numbers(list, count) { return Array.isArray(list) ? [...new Set(list.filter((n) => Number.isInteger(n) && n >= 1 && n <= count))].sort((a, b) => a - b) : []; }
  function open(project) {
    const doc = P.expand(project), m = isMap(project.marks) ? project.marks : {};
    const more = {};
    for (const [k, v] of [['top', project], ['property', project.property], ['frame', project.frame], ['finish', project.finish]]) { const r = rest(v, KNOWN[k]); if (r) more[k] = r; }
    if (Object.keys(more).length) doc.more = more;
    (Array.isArray(project.zones) ? project.zones : []).forEach((z, i) => { const r = rest(z, KNOWN.zone); if (r && doc.zones[i]) doc.zones[i].more = r; });
    if (Array.isArray(project.floors) && project.floors.length === doc.floors.length) project.floors.forEach((f, i) => { const r = rest(f, KNOWN.floor); if (r) doc.floors[i].more = r; });
    project.items.forEach((row, i) => { if (row.length > 6) doc.items[i].more = copy(row.slice(6)); });
    for (const n of numbers(m.locked, doc.items.length)) doc.items[n - 1].locked = true;
    for (const n of numbers(m.secondary, doc.items.length)) doc.items[n - 1].second = true;
    doc.lighter = m.lighter === true;
    return doc;
  }
  function pack(doc) {
    const out = P.pack(doc), more = doc.more || {};
    doc.items.forEach((it, i) => { if (it.more) out.items[i] = out.items[i].concat(copy(it.more)); });
    doc.zones.forEach((z, i) => { if (z.more) Object.assign(out.zones[i], copy(z.more)); });
    doc.floors.forEach((f, i) => { if (f.more) Object.assign(out.floors[i], copy(f.more)); });
    for (const k of ['property', 'frame']) if (more[k]) Object.assign(out[k], copy(more[k]));
    if (more.finish) out.finish = Object.assign(copy(more.finish), out.finish);
    const marks = {}, places = (key) => doc.items.map((it, i) => (it[key] ? i + 1 : 0)).filter(Boolean);
    if (places('locked').length) marks.locked = places('locked');
    if (places('second').length) marks.secondary = places('second');
    if (doc.lighter) marks.lighter = true;
    if (Object.keys(marks).length) out.marks = marks;
    if (more.top) for (const k of Object.keys(more.top)) if (!(k in out)) out[k] = copy(more.top[k]);
    return out;
  }
  // An opening with another place or width: whatever else it holds (a door, a window) stays with it.
  const opening = (o, change) => { const n = Object.assign({}, o, change); n.at = P.r2(n.at); n.width = P.r2(n.width); return n; };

  // ---- a selection arranged ----------------------------------------------------------------------------------------
  const axesAt = (angle) => { const a = P.rad(angle || 0); return { u: [Math.cos(a), Math.sin(a)], v: [-Math.sin(a), Math.cos(a)] }; };
  const span = (box, dir) => { const k = P.corners(box).map((p) => p[0] * dir[0] + p[1] * dir[1]); return [Math.min(...k), Math.max(...k)]; };
  const around = (boxes, dir) => { const k = boxes.map((b) => span(b, dir)); return [Math.min(...k.map((s) => s[0])), Math.max(...k.map((s) => s[1]))]; };
  // Left and right (side 'x') or front and back (side 'y') exchanged, about the middle of the selection and along the
  // home (angle). The game cannot flip a model: each piece is turned, which is a true mirror for a symmetrical one.
  function mirror(items, defOf, side, angle) {
    const boxes = items.map((it) => P.footprint(defOf(it.model), it)), ax = axesAt(angle), dir = side === 'y' ? ax.v : ax.u, [lo, hi] = around(boxes, dir), mid = (lo + hi) / 2, out = {};
    items.forEach((it, i) => {
      const b = boxes[i], k = 2 * (mid - (b.x * dir[0] + b.y * dir[1])), turned = P.angle360(2 * (angle || 0) + (side === 'y' ? 180 : 0) - (it.angle || 0));
      const o = P.footprint(defOf(it.model), { x: 0, y: 0, z: 0, angle: turned });
      out[it.id] = { x: P.r2(b.x + dir[0] * k - o.x), y: P.r2(b.y + dir[1] * k - o.y), angle: turned };
    });
    return out;
  }
  // The same free space between neighbours, the two outermost pieces staying where they are: { changes, gap } or null.
  function spread(items, defOf, side, angle) {
    if (items.length < 3) return null;
    const ax = axesAt(angle), dir = side === 'y' ? ax.v : ax.u;
    const rows = items.map((it) => { const [a, b] = span(P.footprint(defOf(it.model), it), dir); return { it, a, b }; }).sort((p, q) => (p.a + p.b) - (q.a + q.b));
    const gap = (rows[rows.length - 1].b - rows[0].a - rows.reduce((t, r) => t + r.b - r.a, 0)) / (rows.length - 1), changes = {};
    let at = rows[0].a;
    for (const r of rows) { const d = at - r.a; changes[r.it.id] = { x: P.r2(r.it.x + dir[0] * d), y: P.r2(r.it.y + dir[1] * d) }; at += r.b - r.a + gap; }
    return { changes, gap: P.r2(gap) };
  }
  // Rows and columns of a selection: the copies to add, column after column (the selection itself is not in it).
  function array(items, defOf, o) {
    const ax = axesAt(o.angle), boxes = items.map((it) => P.footprint(defOf(it.model), it)), out = [];
    const [u0, u1] = around(boxes, ax.u), [v0, v1] = around(boxes, ax.v), pu = u1 - u0 + (o.gapX || 0), pv = v1 - v0 + (o.gapY || 0);
    for (let j = 0; j < Math.max(1, o.rows); j++) for (let i = 0; i < Math.max(1, o.columns); i++) {
      if (!i && !j) continue;
      out.push([ax.u[0] * pu * i + ax.v[0] * pv * j, ax.u[1] * pu * i + ax.v[1] * pv * j]);
    }
    return out;
  }
  // The move that puts a copy right beside the selection: way = [1, 0] right, [-1, 0] left, [0, 1] front, [0, -1] back.
  function beside(items, defOf, way, angle) {
    const ax = axesAt(angle), dir = way[0] ? ax.u : ax.v, [lo, hi] = around(items.map((it) => P.footprint(defOf(it.model), it)), dir), k = (hi - lo) * (way[0] || way[1]);
    return [P.r2(dir[0] * k), P.r2(dir[1] * k)];
  }
  // An angle as typed: "37.5" is the angle to have, "+10" and "-10" turn by that much. null when it is not a number.
  function angleTyped(text, now) {
    const t = String(text || '').trim().replace(',', '.').replace(/°$/, '').trim();
    if (!/^[+-]?(\d+\.?\d*|\.\d+)$/.test(t)) return null;
    const v = parseFloat(t);
    return P.angle360(/^[+-]/.test(t) ? (now || 0) + v : v);
  }

  // ---- standing on a surface, sticking to a partition --------------------------------------------------------------
  // The height of a real shape (js/meshes.js: millimetres, triangles) right above a point of its own axes, or null.
  function meshTop(mesh, u, v) {
    const V = mesh.v, I = mesh.i, x = u * 1000, y = v * 1000;
    let best = null;
    for (let k = 0; k + 2 < I.length; k += 3) {
      const a = I[k] * 3, b = I[k + 1] * 3, c = I[k + 2] * 3, ax = V[a], ay = V[a + 1], bx = V[b], by = V[b + 1], cx = V[c], cy = V[c + 1];
      if ((x < ax && x < bx && x < cx) || (x > ax && x > bx && x > cx) || (y < ay && y < by && y < cy) || (y > ay && y > by && y > cy)) continue;
      const det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy);
      if (Math.abs(det) < 1e-6) continue;
      const p = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / det, q = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / det, r = 1 - p - q;
      if (p < -1e-6 || q < -1e-6 || r < -1e-6) continue;
      const z = (p * V[a + 2] + q * V[b + 2] + r * V[c + 2]) / 1000;
      if (best === null || z > best) best = z;
    }
    return best;
  }
  // What stands under a point of a level: { top, id, exact } (exact: read from the real shape), or null. Pieces that
  // hang higher than 1.8 m are not something to stand on.
  function support(doc, defOf, meshOf, x, y, skip, floor) {
    let best = null;
    for (const it of doc.items) {
      if (skip && skip.has(it.id)) continue;
      const b = P.footprint(defOf(it.model), it);
      if (b.zmin < floor.z - 0.3 || b.zmin > floor.z + 1.8 || b.zmax > floor.z + (floor.height || 2.8)) continue;
      const c = Math.cos(b.a), s = Math.sin(b.a), dx = x - b.x, dy = y - b.y;
      if (Math.abs(dx * c + dy * s) > b.hx || Math.abs(-dx * s + dy * c) > b.hy) continue;
      const mesh = meshOf ? meshOf(it.model) : null, ox = x - it.x, oy = y - it.y, z = mesh ? meshTop(mesh, ox * c + oy * s, -ox * s + oy * c) : null;
      if (mesh && z === null) continue;                              // a hole of the real shape: nothing there
      const top = mesh ? it.z + z : b.zmax;
      if (!best || top > best.top) best = { top, id: it.id, exact: !!mesh };
    }
    return best;
  }
  // The piece moved so that it touches the partitions within `tol` and square with it (P.snap knows the sides of the
  // home and the other pieces, not the partitions). Returns { x, y, snapped }.
  function snapPartitions(doc, it, def, floor, tol) {
    let x = it.x, y = it.y, snapped = 0;
    for (const axis of [0, 1]) {
      let best = null;
      const pts = P.corners(P.footprint(def, { x, y, z: it.z, angle: it.angle }));
      for (const f of G.wallFaces(doc, floor)) {
        if (f.kind !== 'partition' || (Math.abs(f.n[0]) > Math.abs(f.n[1]) ? 0 : 1) !== axis) continue;
        const off = ((((it.angle || 0) - Math.atan2(f.t[1], f.t[0]) * 180 / Math.PI) % 90) + 90) % 90;
        if (Math.min(off, 90 - off) >= 1) continue;
        const k = pts.map((p) => (p[0] - f.a[0]) * f.t[0] + (p[1] - f.a[1]) * f.t[1]);
        if (Math.min(f.length, Math.max(...k)) - Math.max(0, Math.min(...k)) < 0.01) continue;
        const gap = Math.min(...pts.map((p) => (p[0] - f.a[0]) * f.n[0] + (p[1] - f.a[1]) * f.n[1]));
        if (Math.abs(gap) <= tol && (!best || Math.abs(gap) < Math.abs(best.gap))) best = { gap, n: f.n };
      }
      if (best) { x -= best.n[0] * best.gap; y -= best.n[1] * best.gap; snapped++; }
    }
    return { x: P.r2(x), y: P.r2(y), snapped };
  }

  // ---- partitions --------------------------------------------------------------------------------------------------
  const sameLevel = (a, b) => Math.abs((a.z || 0) - (b.z || 0)) < 0.3;
  // Partitions that go through each other, or lie one on the other: [{ a, b (ids), kind: 'cross' | 'overlap', x, y }].
  // One that ends against another, or two that share an end, are what a plan is made of: not listed.
  function crossings(walls) {
    const out = [], near = P.WALL.THICK;
    for (let i = 0; i < walls.length; i++) for (let j = i + 1; j < walls.length; j++) {
      const p = walls[i], q = walls[j];
      if (!sameLevel(p, q)) continue;
      const lp = P.wallLength(p), lq = P.wallLength(q);
      if (!(lp > 0.01) || !(lq > 0.01)) continue;
      const u = [(p.x2 - p.x1) / lp, (p.y2 - p.y1) / lp], w = [(q.x2 - q.x1) / lq, (q.y2 - q.y1) / lq], k = u[0] * w[1] - u[1] * w[0], dx = q.x1 - p.x1, dy = q.y1 - p.y1;
      if (Math.abs(k) > 0.02) {
        const s = (dx * w[1] - dy * w[0]) / k, t = (dx * u[1] - dy * u[0]) / k;
        if (s > near && s < lp - near && t > near && t < lq - near) out.push({ a: p.id, b: q.id, kind: 'cross', x: P.r2(p.x1 + u[0] * s), y: P.r2(p.y1 + u[1] * s) });
      } else if (Math.abs(-dx * u[1] + dy * u[0]) < near / 2) {
        const s0 = dx * u[0] + dy * u[1], s1 = (q.x2 - p.x1) * u[0] + (q.y2 - p.y1) * u[1], from = Math.max(0, Math.min(s0, s1)), to = Math.min(lp, Math.max(s0, s1));
        if (to - from > near) out.push({ a: p.id, b: q.id, kind: 'overlap', x: P.r2(p.x1 + u[0] * (from + to) / 2), y: P.r2(p.y1 + u[1] * (from + to) / 2) });
      }
    }
    return out;
  }
  const zoneAt = (doc, floor, x, y) => {
    const list = doc.zones.filter((z) => z.kind !== 'exterior' && floor.z >= z.zmin - 0.5 && floor.z < z.zmax);
    return list.find((z) => P.inside(z, x, y, Math.max(z.zmin, floor.z), 0.05)) || null;
  };
  const toZone = (z, x, y) => { const ax = axesAt(z.angle), dx = x - z.x, dy = y - z.y; return [dx * ax.u[0] + dy * ax.u[1], dx * ax.v[0] + dy * ax.v[1]]; };
  // Where a partition stands: for one square with the home, the free depth on each side of it, face to face.
  // { across: 'x' | 'y', before, after } (before: on the left, or on the entrance side), or null.
  function wallPlace(doc, floor, w, thick) {
    const z = zoneAt(doc, floor, (w.x1 + w.x2) / 2, (w.y1 + w.y2) / 2);
    if (!z) return null;
    const a = toZone(z, w.x1, w.y1), b = toZone(z, w.x2, w.y2), half = (thick || P.WALL.THICK) / 2;
    const across = Math.abs(a[0] - b[0]) < 0.02 ? 'x' : Math.abs(a[1] - b[1]) < 0.02 ? 'y' : null;
    if (!across) return null;
    const k = across === 'x' ? 0 : 1, h = across === 'x' ? z.hx : z.hy, at = (a[k] + b[k]) / 2;
    return { across, before: P.r2(at + h - half), after: P.r2(h - at - half), zone: z };
  }
  // The ends of the partition once its free depth `before` is `value`.
  function wallTo(doc, floor, w, value, thick) {
    const p = wallPlace(doc, floor, w, thick);
    if (!p || !Number.isFinite(value)) return null;
    const ax = axesAt(p.zone.angle), dir = p.across === 'x' ? ax.u : ax.v, d = value - p.before;
    return { x1: P.r2(w.x1 + dir[0] * d), y1: P.r2(w.y1 + dir[1] * d), x2: P.r2(w.x2 + dir[0] * d), y2: P.r2(w.y2 + dir[1] * d) };
  }
  // Another length, one point staying where it is: 'start', 'middle' or 'end'. The openings keep their place in the home.
  function stretch(w, length, keep) {
    const L = P.wallLength(w), u = [(w.x2 - w.x1) / L, (w.y2 - w.y1) / L], d = length - L, before = keep === 'end' ? d : keep === 'middle' ? d / 2 : 0, after = d - before;
    return { x1: P.r2(w.x1 - u[0] * before), y1: P.r2(w.y1 - u[1] * before), x2: P.r2(w.x2 + u[0] * after), y2: P.r2(w.y2 + u[1] * after),
      openings: (w.openings || []).map((o) => opening(o, { at: o.at + before })) };
  }
  // The dimensions of a level: along each side of the home where partitions end, the free width of each stretch
  // between them, face to face: [{ a, b (ends of the measure), d, out (away from the home) }].
  function dimensions(doc, floor) {
    const out = [];
    for (const z of doc.zones) {
      if (z.kind === 'exterior' || !(floor.z >= z.zmin - 0.5 && floor.z < z.zmax)) continue;
      const ax = axesAt(z.angle), at = (u, v) => [z.x + ax.u[0] * u + ax.v[0] * v, z.y + ax.u[1] * u + ax.v[1] * v];
      for (const [k, sign] of [[1, -1], [1, 1], [0, -1], [0, 1]]) {
        const half = k ? z.hx : z.hy, side = (k ? z.hy : z.hx) * sign, cuts = [];           // k 1: a side along the width
        for (const w of (doc.walls || [])) {
          if (!((w.z || 0) >= floor.z - 0.3 && (w.z || 0) < floor.z + (floor.height || 2.8) - 0.3)) continue;
          const p = toZone(z, w.x1, w.y1), q = toZone(z, w.x2, w.y2), L = P.wallLength(w);
          if (Math.abs(p[k] - q[k]) < L * 0.2) continue;                                      // it runs along this side
          const end = Math.abs(p[k] - side) < Math.abs(q[k] - side) ? p : q;
          if (Math.abs(end[k] - side) > 0.35 || Math.abs(end[1 - k]) > half) continue;
          const t = P.WALL.THICK / 2 / Math.max(0.2, Math.abs(p[k] - q[k]) / L);
          cuts.push([end[1 - k] - t, end[1 - k] + t]);
        }
        if (!cuts.length) continue;
        cuts.sort((a, b) => a[0] - b[0]);
        let from = -half;
        for (const [a, b] of cuts.concat([[half, half]])) {
          if (a - from > 0.05) out.push({ a: k ? at(from, side) : at(side, from), b: k ? at(a, side) : at(side, a), d: P.r2(a - from), out: k ? [ax.v[0] * sign, ax.v[1] * sign] : [ax.u[0] * sign, ax.u[1] * sign] });
          from = Math.max(from, b);
        }
      }
    }
    return out;
  }

  // ---- the technical weight ---------------------------------------------------------------------------------------
  // What the game has to make of a home. total: P.weight, every object it creates (P.weightParts says of what kind). triangles: of
  // the real shapes read so far (`shaped` pieces of `items`). after: the total without the pieces marked as secondary.
  function weigh(doc, defOf, meshOf) {
    const room = P.roomOf(doc), parts = P.weightParts(doc), { items, total, panels, cores, doors } = parts;
    const second = doc.items.filter((it) => it.second).length, models = new Map();
    let triangles = 0, shaped = 0;
    for (const it of doc.items) {
      const mesh = meshOf ? meshOf(it.model) : null, n = mesh ? Math.floor(mesh.i.length / 3) : 0;
      if (mesh) { shaped++; triangles += n; }
      const m = models.get(it.model) || { model: it.model, count: 0, triangles: 0 };
      m.count++; m.triangles += n; models.set(it.model, m);
    }
    for (const w of doc.walls || []) for (const p of P.wallPanels(w, room) || []) if (!models.has(p.model)) models.set(p.model, { model: p.model, count: 0, triangles: 0 });
    const level = (n) => (items > P.MAX_ITEMS ? 'refused' : n > P.WEIGHT_SEEN ? 'untested' : n > P.WEIGHT_SEEN * 0.85 ? 'near' : 'tried');
    return { total, items, panels, cores, doors, shell: parts.room, parts: parts.shell, plain: parts.plain, models: models.size, lights: doc.items.filter((it) => it.flags & P.FLAG.LIGHT).length, triangles, shaped, second, after: total - second,
      limit: P.WEIGHT_SEEN, risk: level(total), riskAfter: level(total - second), heaviest: [...models.values()].filter((m) => m.triangles).sort((a, b) => b.triangles - a.triangles).slice(0, 5) };
  }
  // Small things a home stays complete without: ornaments, books, tableware, food. Never a lamp that is on, a locked
  // piece, or something another piece stands on. A proposal: the player has the last word.
  const MINOR = /^(ornaments|clutter|vases|candles|books|sculptures|frames|utensils|food|drinks|cushions|linen|groceries|produce|jewellery)$/;
  function minor(doc, defOf) {
    const boxes = doc.items.map((it) => P.footprint(defOf(it.model), it));
    return doc.items.filter((it, i) => {
      const e = defOf(it.model), b = boxes[i];
      if (!e || !MINOR.test(e.sub) || it.locked || (it.flags & P.FLAG.LIGHT) || 8 * b.hx * b.hy * (b.zmax - b.zmin) / 2 > 0.25) return false;
      return !boxes.some((o, j) => j !== i && Math.abs(o.zmin - b.zmax) < 0.04 && Math.abs(o.x - b.x) < b.hx + b.hy && Math.abs(o.y - b.y) < b.hx + b.hy);
    }).map((it) => it.id);
  }

  // ---- the 3D views -----------------------------------------------------------------------------------------------
  // Is a side of the home seen from outside? p: a point of the side, out: its direction away from the home.
  const seenFromOutside = (eye, p, out) => (eye[0] - p[0]) * out[0] + (eye[1] - p[1]) * out[1] > 0.02;
  // The partitions that stand between the eye and the point looked at: a Set of ids. eye, target: [x, y, z].
  function between(eye, target, walls, height) {
    const out = new Set(), dx = target[0] - eye[0], dy = target[1] - eye[1], h = height || P.FINISHED.HEIGHT;
    for (const w of walls || []) {
      const ex = w.x2 - w.x1, ey = w.y2 - w.y1, k = dx * ey - dy * ex;
      if (Math.abs(k) < 1e-9) continue;
      const t = ((w.x1 - eye[0]) * ey - (w.y1 - eye[1]) * ex) / k, u = ((w.x1 - eye[0]) * dy - (w.y1 - eye[1]) * dx) / k;
      if (t <= 0 || t >= 0.999 || u < 0 || u > 1) continue;
      const z = eye[2] + (target[2] - eye[2]) * t;
      if (z < (w.z || 0) + h && z > (w.z || 0) - 0.5) out.add(w.id);
    }
    return out;
  }
  // What stops a person who walks on a level: the solid stretches of the partitions and the furniture between 0.25 and
  // 1.8 m that has its collision, as boxes seen from above: [{ x, y, hx, hy, a, item | wall }]. Computed here, not by the game.
  function solids(doc, defOf, z) {
    const out = [], room = P.roomOf(doc);
    for (const w of doc.walls || []) {
      if (Math.abs((w.z || 0) - z) > 0.5) continue;
      const L = P.wallLength(w), a = Math.atan2(w.y2 - w.y1, w.x2 - w.x1), built = P.wallBuilt(w, room);
      for (const [p, q] of built.runs) out.push({ x: w.x1 + (w.x2 - w.x1) * (p + q) / 2 / L, y: w.y1 + (w.y2 - w.y1) * (p + q) / 2 / L, hx: (q - p) / 2, hy: built.thick / 2, a, wall: w.id });
    }
    for (const it of doc.items) {
      if (it.flags & P.FLAG.GHOST) continue;
      const b = P.footprint(defOf(it.model), it);
      if (b.zmax > z + P.WALK.LOW && b.zmin < z + P.WALK.HIGH) out.push({ x: b.x, y: b.y, hx: b.hx, hy: b.hy, a: b.a, item: it.id });
    }
    return out;
  }
  // How far a person of radius r is inside something at (x, y): 0 when the way is free.
  function depthIn(list, x, y, r) {
    let most = 0;
    for (const b of list) {
      const c = Math.cos(b.a), s = Math.sin(b.a), dx = x - b.x, dy = y - b.y, u = Math.abs(dx * c + dy * s) - b.hx, v = Math.abs(-dx * s + dy * c) - b.hy;
      const d = r - (u > 0 && v > 0 ? Math.hypot(u, v) : Math.max(u, v));
      if (d > most) most = d;
    }
    return most;
  }
  // A step is refused when it goes into something; someone already in it (placed there, or a piece put on them) can leave.
  const canStep = (list, x0, y0, x1, y1, r) => { const now = depthIn(list, x1, y1, r); return now <= 1e-6 || now < depthIn(list, x0, y0, r) - 1e-9; };

  // Lines pieces up by their edges (or by their middle), along the walls of the home: the left sides on one line, and so on.
  // The pieces of a group move together, unless the whole selection is that group. Returns { id: { x, y } }.
  function align(items, how, defOf, angle, groups) {
    const out = {}, ax = axesAt(angle || 0), k = how === 'left' || how === 'right' || how === 'centre_x' ? ax.u : ax.v, units = [];
    const sets = (groups || []).map((g) => items.filter((i) => g.includes(i.id))).filter((g) => g.length > 1 && g.length < items.length), inSet = new Set([].concat(...sets));
    for (const list of sets.concat(items.filter((i) => !inSet.has(i)).map((i) => [i]))) {
      let lo = Infinity, hi = -Infinity;
      for (const it of list) for (const c of P.corners(P.footprint(defOf(it.model), it))) { const t = c[0] * k[0] + c[1] * k[1]; lo = Math.min(lo, t); hi = Math.max(hi, t); }
      units.push({ list, lo, hi });
    }
    if (units.length < 2) return out;
    const lo = Math.min(...units.map((q) => q.lo)), hi = Math.max(...units.map((q) => q.hi));
    for (const q of units) {
      const d = how === 'left' || how === 'bottom' ? lo - q.lo : how === 'right' || how === 'top' ? hi - q.hi : (lo + hi) / 2 - (q.lo + q.hi) / 2;
      for (const it of q.list) out[it.id] = { x: P.r2(it.x + k[0] * d), y: P.r2(it.y + k[1] * d) };
    }
    return out;
  }

  return { KNOWN, open, pack, opening, align, mirror, spread, array, beside, angleTyped, meshTop, support, snapPartitions, crossings, wallPlace, wallTo, stretch, dimensions,
    weigh, minor, seenFromOutside, between, solids, depthIn, canStep };
});
