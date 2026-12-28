// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: how furniture is drawn on a plan. The outline of a piece is the real box of its model; inside it, the usual
// signs of a floor plan (cushions and back of a sofa, pillows of a bed, bowl of a sink...) tell what it is and which way it
// faces. The signs come from the kind of the piece, not from its model: they are drawings of the Studio.
// No DOM here: the same file draws on the canvas, in the small pictures of the plans, and runs under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), () => require('./seats-data.js'));
  else root.VCLSymbols = factory(root.VCLProject, () => root.VCL_SEATS);
})(typeof self !== 'undefined' ? self : this, function (P, seatsData) {
  'use strict';

  const SIGN = { sofas: 'sofa', armchairs: 'sofa', seats: 'sofa', loungers: 'lounger', poufs: 'round', beds: 'bed', chairs: 'chair', stools: 'round', tables: 'table', coffee_tables: 'table', other_tables: 'table',
    office_furniture: 'front', floor_lamps: 'lamp', table_lamps: 'lamp', ceiling_lights: 'lamp', plants: 'plant', parasols: 'parasol', rugs: 'rug', televisions: 'screen', computers: 'none',
    bathtubs: 'tub', toilets: 'toilet', sinks: 'sink', showers: 'shower', wardrobes: 'wardrobe', shelves: 'front', drawers: 'front', tv_units: 'front', hallway: 'front', units: 'units', fridges: 'fridge',
    appliances: 'front', bath_storage: 'front', living_other: 'front', curtains: 'none', paintings: 'none', mirrors: 'none', frames: 'none', clocks: 'none' };
  const span = (e, k) => e.max[k] - e.min[k];

  // Quarter turns between the front of a seat (as measured on its shape, js/seats-data.js) and the usual side, -y.
  function quarter(model) {
    let all = null;
    try { all = seatsData(); } catch (e) { all = null; }
    const row = all && all[String(model || '').replace(/^prop_am_/, '')];
    return row && Number.isInteger(row[0]) ? ((row[0] % 4) + 4) % 4 : 0;
  }

  // The signs of one piece: [{ pts: [[u, v], ...], close, fill }], u from left to right and v from the front (0) to the back (1).
  function sign(e, model) {
    if (!e) return [];
    const q = quarter(model), w = q % 2 ? span(e, 1) : span(e, 0), d = q % 2 ? span(e, 0) : span(e, 1), out = [];
    const line = (...pts) => out.push({ pts, close: false, fill: false }), rect = (u0, v0, u1, v1, fill) => out.push({ pts: [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], close: true, fill: !!fill });
    const oval = (cu, cv, ru, rv, fill) => out.push({ pts: Array.from({ length: 20 }, (n, i) => [cu + Math.cos(i * Math.PI / 10) * ru, cv + Math.sin(i * Math.PI / 10) * rv]), close: true, fill: !!fill });
    const U = (m) => Math.min(0.45, m / Math.max(w, 0.01)), V = (m) => Math.min(0.45, m / Math.max(d, 0.01));         // metres -> fractions
    let kind = SIGN[e.sub] || 'none';
    if (kind === 'front' && (Math.min(w, d) < 0.15 || e.max[2] - e.min[2] < 0.3)) kind = 'none';
    if (kind === 'round' && Math.max(w, d) > Math.min(w, d) * 1.35) kind = 'bench';                      // a long stool is a bench, not an egg
    switch (kind) {
      case 'sofa': {
        const arm = U(Math.min(0.2, w * 0.16)), back = 1 - V(Math.min(0.25, d * 0.26)), n = Math.max(1, Math.round((w - 0.3) / 0.75));
        rect(0, back, 1, 1, true); rect(0, 0, arm, back, true); rect(1 - arm, 0, 1, back, true);
        for (let i = 1; i < n; i++) { const u = arm + (1 - 2 * arm) * i / n; line([u, 0], [u, back]); }
        break;
      }
      case 'chair': rect(0.04, 1 - V(Math.min(0.09, d * 0.18)), 0.96, 1, true); break;
      case 'lounger': rect(0, 0.72, 1, 1, true); break;
      case 'bed': {
        const turned = w > d * 1.05, n = (turned ? d : w) > 1.2 ? 2 : 1, put = (u0, v0, u1, v1, fill) => (turned ? rect(v0, u0, v1, u1, fill) : rect(u0, v0, u1, v1, fill));
        for (let i = 0; i < n; i++) put(0.07 + i / n * 0.93, 0.78, (i + 1) / n * 0.93, 0.95, true);
        if (turned) line([0.68, 0], [0.68, 1]); else line([0, 0.68], [1, 0.68]);
        break;
      }
      case 'table': if (Math.min(w, d) > 0.35) rect(U(0.05), V(0.05), 1 - U(0.05), 1 - V(0.05)); break;
      case 'round': oval(0.5, 0.5, 0.4, 0.4); break;
      case 'bench': rect(U(0.06), V(0.06), 1 - U(0.06), 1 - V(0.06)); break;
      case 'rug': rect(U(0.1), V(0.1), 1 - U(0.1), 1 - V(0.1)); break;
      case 'lamp': oval(0.5, 0.5, 0.46, 0.46); line([0.18, 0.18], [0.82, 0.82]); line([0.82, 0.18], [0.18, 0.82]); break;
      case 'plant': case 'parasol': oval(0.5, 0.5, 0.48, 0.48); for (let i = 0; i < (kind === 'plant' ? 4 : 3); i++) { const a = i * Math.PI / (kind === 'plant' ? 4 : 3) + 0.3, c = Math.cos(a) * 0.46, s = Math.sin(a) * 0.46; line([0.5 - c, 0.5 - s], [0.5 + c, 0.5 + s]); } break;
      case 'screen': rect(0.02, 0.35, 0.98, 0.65, true); break;
      case 'tub': oval(0.5, 0.5, 0.5 - U(0.09), 0.5 - V(0.09)); break;
      case 'toilet': rect(0.08, 1 - V(0.2), 0.92, 1, true); oval(0.5, (1 - V(0.2)) / 2, 0.4, (1 - V(0.2)) / 2 - 0.02); break;
      case 'sink': oval(0.5, 0.45, Math.min(0.38, 0.28 / Math.max(w, 0.01)), 0.3); line([0.5, 1 - V(0.1)], [0.5, 0.72]); break;
      case 'shower': line([0, 0], [1, 1]); line([1, 0], [0, 1]); oval(0.5, 0.5, U(0.07), V(0.07), true); break;
      case 'wardrobe': line([0, V(0.06)], [1, V(0.06)]); line([0.04, 0.55], [0.96, 0.55]); for (let i = 1, n = Math.max(3, Math.round(w / 0.16)); i < n; i++) line([i / n, 0.38], [i / n + U(0.03), 0.72]); break;
      case 'units': line([0, V(0.06)], [1, V(0.06)]); for (let i = 1, n = Math.round(w / 0.6); i < n; i++) line([i / n, 0], [i / n, V(0.06)]); break;
      case 'fridge': line([0, V(0.07)], [1, V(0.07)]); line([0, V(0.07)], [1, 1]); break;
      case 'front': line([0, V(0.06)], [1, V(0.06)]); if (w > 0.7) line([0.5, 0], [0.5, V(0.06)]); break;
      default:
    }
    if (!q) return out;
    // a front that is not on the usual side: the signs turn with it (counterclockwise, like the angles)
    const turn = [null, ([u, v]) => [1 - v, u], ([u, v]) => [1 - u, 1 - v], ([u, v]) => [v, 1 - u]][q];
    return out.map((s) => Object.assign(s, { pts: s.pts.map(turn) }));
  }
  // The same signs where the item stands, in the axes of the project.
  function marks(e, it) {
    const b = P.footprint(e, it), c = Math.cos(b.a), s = Math.sin(b.a);
    return sign(e, it.model).map((m) => ({ close: m.close, fill: m.fill, pts: m.pts.map(([u, v]) => { const x = (u - 0.5) * 2 * b.hx, y = (v - 0.5) * 2 * b.hy; return [b.x + x * c - y * s, b.y + x * s + y * c]; }) }));
  }

  // The name of a piece as written on the plan: what it is, without the number of its model ("Bathtub apt1b 01": "Bathtub").
  function short(name) {
    const words = String(name || '').split(' ');
    while (words.length > 1 && (/\d/.test(words[words.length - 1]) || words[words.length - 1].length < 2)) words.pop();
    return words.join(' ');
  }

  // From what lies under everything to what is on top: the rugs, then by the height of the underside, and at the same height the
  // largest first, so that what is small stays in sight and under the pointer.
  function order(items, defOf) {
    const key = new Map();
    for (const it of items) {
      const e = defOf(it.model), low = it.z + (e ? e.min[2] : 0), flat = !!e && (e.sub === 'rugs' || (span(e, 2) < 0.05 && span(e, 0) * span(e, 1) > 0.5));
      key.set(it, [Math.round(low / 0.12) * 2 + (flat ? -1 : 0), e ? -span(e, 0) * span(e, 1) : 0]);
    }
    return items.slice().sort((a, b) => { const p = key.get(a), q = key.get(b); return p[0] - q[0] || p[1] - q[1]; });
  }

  return { sign, marks, order, quarter, short, SIGN };
});
