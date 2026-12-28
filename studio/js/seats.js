// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: is there room for the feet in front of every sofa and armchair? Seen in the game on 26 Dec 2026: with a
// table against the knees the character stays on his feet, and the game says "There is no room to sit here".
// The measures of the seats come from js/seats-data.js. Nothing here changes a project.
(function (root) {
  'use strict';
  const P = root.VCLProject || (typeof require === 'function' ? require('./vcl-project.js') : null);
  const SEATS = () => root.VCL_SEATS || {};
  const FEET = 0.35, ROOM = 0.3;      // metres: the feet, in front of the seat; the free floor they need around them
  const LOW = 0.08, HIGH = 0.6;       // what is flatter (a rug) or higher (a lamp) is in nobody's way

  const boxGap = (b, x, y) => {
    const c = Math.cos(b.a), s = Math.sin(b.a), dx = x - b.x, dy = y - b.y;
    return Math.hypot(Math.max(0, Math.abs(dx * c + dy * s) - b.hx), Math.max(0, Math.abs(-dx * s + dy * c) - b.hy));
  };
  // Where the feet of each person stand: [[x, y], ...] in the plan.
  function feet(it) {
    const seat = SEATS()[String(it.model).replace(/^prop_am_/, '')];
    if (!seat) return [];
    const a = P.rad(it.angle || 0), c = Math.cos(a), s = Math.sin(a);
    return seat[1].map((f) => {
      const x = (f[0] + f[1]) / 200, y = f[2] / 100 - FEET, [u, v] = [[x, y], [-y, x], [-x, -y], [y, -x]][seat[0]];
      return [it.x + u * c - v * s, it.y + u * s + v * c];
    });
  }
  // The seats nobody can use: every place of theirs is short of room. [{ item, by (the piece in the way), gap }]
  function tight(doc, defOf) {
    const out = [], boxes = doc.items.filter((i) => defOf(i.model)).map((i) => ({ item: i, box: P.footprint(defOf(i.model), i) }));
    for (const it of doc.items) {
      const places = feet(it);
      if (!places.length) continue;
      let best = null;
      for (const [x, y] of places) {
        let near = { gap: Infinity, by: null };
        for (const o of boxes) {
          if (o.item === it || o.box.zmax < it.z + LOW || o.box.zmin > it.z + HIGH) continue;
          const g = boxGap(o.box, x, y);
          if (g < near.gap) near = { gap: g, by: o.item };
        }
        if (!best || near.gap > best.gap) best = near;
      }
      if (best.gap < ROOM - 1e-6) out.push({ item: it, by: best.by, gap: best.gap });
    }
    return out;
  }
  const api = { feet, tight, FEET, ROOM };
  root.VCLSeats = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof self !== 'undefined' ? self : globalThis);
