// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the plan on paper. One drawing in dark lines on white, with its dimensions, the names and areas of the rooms and
// of the larger pieces, and the list of the furniture. js/app.js puts it in the page for the printer only.
// No DOM here: the same file runs in the browser (window.VCLSheet) and under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), require('./edit.js'), require('./symbols.js'));
  else root.VCLSheet = factory(root.VCLProject, root.VCLEdit, root.VCLSymbols);
})(typeof self !== 'undefined' ? self : this, function (P, E, Symbols) {
  'use strict';

  const W = 1400, H = 900, SIDE = 92;                         // the drawing, and the room kept round the home for its dimensions
  const n = (v) => String(Math.round(v * 10) / 10);
  const safe = (t) => String(t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]).replace(/[\u0000-\u001F]/g, ' ');
  const colour = (c, d) => (/^#[0-9a-fA-F]{6}$/.test(c || '') ? c : d);

  // o: { floor, defOf, colourOf(entry), rooms: [{ x, y, area, name }] }. Returns the text of an SVG.
  function drawing(doc, o) {
    const f = o.floor, defOf = o.defOf, zones = doc.zones.filter((z) => f.z >= z.zmin - 0.5 && f.z < z.zmax), pts = [];
    for (const z of zones) pts.push(...P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) }));
    if (!pts.length) pts.push([-4, 0], [4, 6]);
    const xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]), x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
    const s = Math.min((W - SIDE * 2) / Math.max(x1 - x0, 1), (H - SIDE * 2) / Math.max(y1 - y0, 1)), X = (x) => W / 2 + (x - (x0 + x1) / 2) * s, Y = (y) => H / 2 - (y - (y0 + y1) / 2) * s;
    const at = (list) => list.map((p) => n(X(p[0])) + ',' + n(Y(p[1]))).join(' '), out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" font-family="Segoe UI, Arial, sans-serif">'];
    const poly = (list, attrs) => out.push('<polygon points="' + at(list) + '" ' + attrs + '/>');
    const text = (t, x, y, size, o2) => out.push('<text x="' + n(x) + '" y="' + n(y) + '" font-size="' + size + '" text-anchor="' + ((o2 && o2.anchor) || 'middle') + '" dominant-baseline="middle" fill="' + ((o2 && o2.fill) || '#1b1130') + '"' + (o2 && o2.halo ? ' stroke="#ffffff" stroke-width="3" paint-order="stroke" stroke-linejoin="round"' : '') + (o2 && o2.bold ? ' font-weight="700"' : '') + '>' + safe(t) + '</text>');
    for (const z of zones) poly(P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) }), z.kind === 'exterior' ? 'fill="none" stroke="#4d8a5e" stroke-width="2" stroke-dasharray="8 6"' : 'fill="#ffffff" stroke="#1b1130" stroke-width="5"');
    const here = (z) => z >= f.z - 0.05 && z < f.z + (f.height || 2.8) - 0.05, items = Symbols.order(doc.items.filter((i) => here(i.z)), defOf), names = [];
    for (const it of items) {
      const e = defOf(it.model), b = P.footprint(e, it), c = colour(o.colourOf ? o.colourOf(e) : null, '#8a84a0'), rug = !!e && e.sub === 'rugs';
      poly(P.corners(b), 'fill="' + c + '" fill-opacity="' + (rug ? '.07' : '.2') + '" stroke="#4a3f63" stroke-width="' + (rug ? '.6' : '1') + '"');
      for (const m of Symbols.marks(e, it)) out.push('<poly' + (m.close ? 'gon' : 'line') + ' points="' + at(m.pts) + '" fill="' + (m.fill ? '#4a3f63' : 'none') + '" fill-opacity=".12" stroke="#4a3f63" stroke-width=".7"/>');
      const wide = 2 * s * (Math.abs(Math.cos(b.a)) * b.hx + Math.abs(Math.sin(b.a)) * b.hy), name = e ? Symbols.short(e.name) : it.model;
      if (!rug && Math.min(b.hx, b.hy) * 2 * s > 22 && name.length * 6.2 < wide + 14) names.push({ name, x: X(b.x), y: Y(b.y), area: b.hx * b.hy, half: name.length * 3.1 + 2 });
    }
    for (const w of doc.walls) {
      const L = P.wallLength(w);
      if (!here(w.z || 0) || !(L > 0)) continue;
      const ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, t = P.WALL.THICK / 2;
      for (const [a, b] of P.wallRuns(w)) poly([[a, t], [b, t], [b, -t], [a, -t]].map(([k, v]) => [w.x1 + ux * k - uy * v, w.y1 + uy * k + ux * v]), 'fill="#1b1130"');
    }
    // the rooms first, then the largest pieces: never one name over another
    const used = [], write = (t, x, y, size, half, o2) => { if (used.some((u) => Math.abs(u.x - x) < u.half + half && Math.abs(u.y - y) < u.high + size * 0.62)) return; used.push({ x, y, half, high: size * 0.62 }); text(t, x, y, size, Object.assign({ halo: true }, o2)); };
    for (const r of o.rooms || []) { const t = (r.name ? r.name + ' · ' : '') + r.area.toFixed(1) + ' m²'; write(t, X(r.x), Y(r.y), 17, t.length * 4.8, { bold: true, fill: '#b3125f' }); }
    for (const q of names.sort((a, b) => b.area - a.area)) write(q.name, q.x, q.y, 11.5, q.half);
    // the dimensions: the free stretches along each side, then the whole width and depth
    const line = (a, b) => out.push('<line x1="' + n(a[0]) + '" y1="' + n(a[1]) + '" x2="' + n(b[0]) + '" y2="' + n(b[1]) + '" stroke="#1b1130" stroke-width="1"/>');
    const measure = (a, b, dir, off, t) => { const p = [X(a[0]) + dir[0] * off, Y(a[1]) - dir[1] * off], q = [X(b[0]) + dir[0] * off, Y(b[1]) - dir[1] * off]; line(p, q); for (const e of [p, q]) line([e[0] - dir[0] * 6, e[1] + dir[1] * 6], [e[0] + dir[0] * 6, e[1] - dir[1] * 6]); text(t, (p[0] + q[0]) / 2 + dir[0] * 24, (p[1] + q[1]) / 2 - dir[1] * 13, 14); };
    for (const m of E.dimensions(doc, f)) if (m.d * s > 30) measure(m.a, m.b, m.out, 20, m.d.toFixed(2));
    const z = zones.find((q) => q.kind !== 'exterior');
    if (z) { const a = P.rad(z.angle || 0), c = [Math.cos(a), Math.sin(a)], v = [-c[1], c[0]], p = (i, j) => [z.x + c[0] * z.hx * i + v[0] * z.hy * j, z.y + c[1] * z.hx * i + v[1] * z.hy * j]; measure(p(-1, 1), p(1, 1), v, 58, (z.hx * 2).toFixed(2) + ' m'); measure(p(-1, -1), p(-1, 1), [-c[0], -c[1]], 62, (z.hy * 2).toFixed(2) + ' m'); }
    const e0 = doc.entry || [0, 0]; out.push('<path d="M' + n(X(e0[0])) + ' ' + n(Y(e0[1]) - 4) + 'l-8 15h16z" fill="#b3125f"/>'); text('Entrance', X(e0[0]) + 14, Y(e0[1]) + 9, 12, { anchor: 'start', fill: '#b3125f', halo: true });
    // a scale of one metre
    line([30, H - 26], [30 + s, H - 26]); line([30, H - 32], [30, H - 20]); line([30 + s, H - 32], [30 + s, H - 20]); text('1 m', 30 + s / 2, H - 38, 12);
    out.push('</svg>');
    return out.join('');
  }
  // The furniture as a list: [{ name, size (cm), count, cat }], by category then by name.
  function list(doc, defOf) {
    const rows = new Map();
    for (const it of doc.items) {
      const e = defOf(it.model), name = e ? e.name : it.model, r = rows.get(name) || { name, cat: e ? e.catName || '' : '', size: e ? [0, 1, 2].map((k) => Math.round((e.max[k] - e.min[k]) * 100)).join(' × ') : '', count: 0 };
      r.count++; rows.set(name, r);
    }
    return [...rows.values()].sort((a, b) => a.cat.localeCompare(b.cat) || a.name.localeCompare(b.name));
  }
  return { drawing, list, W, H };
});
