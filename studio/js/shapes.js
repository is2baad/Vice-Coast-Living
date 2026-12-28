// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: original simplified 3D shapes, one family per kind of furniture, built from the model's real
// bounding box. These are NOT the game's models (the Studio is published without them): only their sizes are real.
// The colour says the kind of room (PALETTE), or is the main colour of the model when it is known (js/colours-data.js).
// Which side of a model is its front is known for the seats only (js/seats-data.js): elsewhere the back is taken to be
// the +y side, as everywhere in the Studio. A piece whose shape does not tell its front has a bright line along it.
(function (root) {
  'use strict';

  const PALETTE = {
    living: 0x46e1d7, bedroom: 0x8b5cf6, kitchen: 0xff9646, bathroom: 0x4aa8ff, office: 0x5bd67a, deco: 0xff3e96,
    lighting: 0xffd84a, outdoor: 0x9ad62e, leisure: 0xff6b5a, storage: 0xc9a27a, bar: 0xc77dff, garage: 0x7f9cc0, construction: 0x8f97ad, other: 0xa0a8c0,
  };
  const CSS = {};
  for (const k of Object.keys(PALETTE)) CSS[k] = '#' + PALETTE[k].toString(16).padStart(6, '0');

  const KIND = {
    sofas: 'sofa', armchairs: 'sofa', seats: 'sofa', poufs: 'pouf', loungers: 'lounger', cushions: 'pouf',
    beds: 'bed',
    tables: 'table', coffee_tables: 'table', other_tables: 'table', service: 'table', games: 'table',
    chairs: 'chair', stools: 'stool',
    floor_lamps: 'lamp', table_lamps: 'lamp', ceiling_lights: 'ceiling', wall_lights: 'panel',
    plants: 'plant', rugs: 'rug', paintings: 'picture', mirrors: 'mirror', frames: 'picture', televisions: 'screen', curtains: 'curtain', clocks: 'clock',
    shelves: 'shelves', units: 'units', fridges: 'fridge', appliances: 'appliance', drawers: 'drawers', wardrobes: 'cabinet',
    bathtubs: 'tub', toilets: 'toilet', sinks: 'sink', showers: 'shower', vases: 'vase', candles: 'vase', office_furniture: 'desk',
    parasols: 'parasol', panels: 'wall', glass_panels: 'glass', windows: 'glass',
  };
  function kindOf(entry, size) {
    if (!entry) return 'box';
    const s = size || [0, 1, 2].map((k) => entry.max[k] - entry.min[k]), k = KIND[entry.sub], low = Math.min(s[0], s[1]);
    // a kind is drawn only when the box allows it: a "shelf" 3 cm thick is a board, a "desk" 2 m high is a cupboard
    if (k === 'desk') return s[2] < 0.5 || s[2] > 1.25 || low < 0.4 ? 'cabinet' : 'desk';
    if (k === 'shelves') return s[2] > 0.5 && low > 0.15 ? 'shelves' : 'cabinet';
    if (k === 'units') return s[2] > 0.6 && low > 0.35 ? 'units' : 'cabinet';
    if (k === 'toilet') return s[2] > 0.3 && low > 0.25 ? 'toilet' : 'cabinet';
    if (k === 'sofa') return s[2] > 0.3 && s[2] < 1.6 && low > 0.4 ? 'sofa' : 'cabinet';
    if (k === 'sink') return low > 0.2 ? 'sink' : 'cabinet';
    if (k) return k;
    if (s[2] < 0.06) return 'flat';
    if (low < 0.12 && s[2] > 0.3) return 'panel';
    if (s[2] < 0.45 && Math.max(s[0], s[1]) < 0.45) return s[2] > low * 0.7 && Math.max(s[0], s[1]) < low * 1.3 ? 'vase' : 'box';
    if (s[2] < 0.3) return 'box';                              // too low for a plinth and doors
    return 'cabinet';
  }
  // The kinds that look the same from every side: they have no front to show.
  const ROUND = new Set(['pouf', 'stool', 'lamp', 'ceiling', 'plant', 'parasol', 'rug', 'flat', 'vase', 'table', 'glass', 'wall']);
  const across = (e) => Math.max(e.max[0] - e.min[0], e.max[1] - e.min[1]), long = (W, D) => Math.max(W, D) > Math.min(W, D) * 1.35;
  const hasFront = (entry) => !!entry && !ROUND.has(kindOf(entry)) && !(kindOf(entry) === 'box' && across(entry) < 0.5);

  // Whether small things can be put on a piece: a table, a desk, a unit, a shelf... not a bed, a seat, a lamp or a picture.
  const HOLDS = new Set(['table', 'desk', 'cabinet', 'shelves', 'units', 'fridge', 'appliance', 'drawers', 'sink']);
  const holds = (entry) => !!entry && (HOLDS.has(kindOf(entry)) || (kindOf(entry) === 'box' && across(entry) >= 0.4));

  // Half a turn for the seats measured the other way round.
  const turned = (model) => { const row = (root.VCL_SEATS || {})[String(model || '').replace(/^prop_am_/, '')]; return !!row && row[0] === 2; };
  const HEX = /^#[0-9a-f]{6}$/i;

  // The pieces of a shape, before they are put together: { solid: [{ geometry, colour }], extra: [Mesh] }.
  function pieces(THREE, entry, lightRgb, opt) {
    const min = entry ? entry.min : [-0.25, -0.25, 0], max = entry ? entry.max : [0.25, 0.25, 0.5];
    const size = [max[0] - min[0], max[1] - min[1], Math.max(max[2] - min[2], 0.02)], [W, D, H] = size;
    // matt, a little away from the pure colour of the category, so that a whole home stays restful
    const own = HEX.test(opt.tint || ''), base = own ? new THREE.Color(opt.tint) : new THREE.Color(PALETTE[entry ? entry.cat : 'other'] || PALETTE.other).lerp(new THREE.Color(0xc9bdd4), 0.34);
    const pure = new THREE.Color(PALETTE[entry ? entry.cat : 'other'] || PALETTE.other);
    const solid = [], extra = [], half = turned(opt.model), kind = kindOf(entry, size);
    const tone = (f) => base.clone().multiplyScalar(f), light = (k) => base.clone().lerp(new THREE.Color(0xffffff), k);
    const DARK = new THREE.Color(0x2c2438), WHITE = new THREE.Color(0xf1eef6), CREAM = new THREE.Color(0xe4dfec);
    const at = (u, v, w) => [min[0] + (half ? 1 - u : u) * W, min[2] + w * H, -(min[1] + (half ? 1 - v : v) * D)];
    const put = (geometry, u, v, w, colour) => { geometry.translate(...at(u, v, w)); solid.push({ geometry, colour }); return geometry; };
    const mesh = (geometry, u, v, w, o) => { const m = new THREE.Mesh(geometry, new THREE.MeshStandardMaterial(Object.assign({ roughness: 0.75, metalness: 0.05 }, o))); m.position.set(...at(u, v, w)); extra.push(m); return m; };
    const box = (u, v, w) => new THREE.BoxGeometry(Math.max((u[1] - u[0]) * W, 0.004), Math.max((w[1] - w[0]) * H, 0.004), Math.max((v[1] - v[0]) * D, 0.004));
    const mid = (a) => (a[0] + a[1]) / 2;
    // a box given by fractions of the bounding box: u (left to right), v (front to back), w (up), each [from, to] in 0..1
    // (never out of the real box by more than the thickness of a handle, whatever its proportions)
    const within = (a, slack) => { const lo = Math.max(-slack, Math.min(1, Math.min(a[0], a[1]))), hi = Math.min(1 + slack, Math.max(0, Math.max(a[0], a[1]))); return [lo, Math.max(lo, hi)]; };
    const part = (u, v, w, colour) => { const a = within(u, 0.02 / W), b = within(v, 0.02 / D), c = within(w, 0); return put(box(a, b, c), mid(a), mid(b), mid(c), typeof colour === 'number' ? tone(colour) : colour); };
    const X = (m) => Math.min(0.48, m / Math.max(W, 0.01)), Y = (m) => Math.min(0.48, m / Math.max(D, 0.01)), Z = (m) => Math.min(0.96, m / Math.max(H, 0.01));       // metres -> fractions
    const legs = (top, inset, colour) => { const a = X(0.045), b = Y(0.045), i = X(inset || 0.02), j = Y(inset || 0.02); for (const u of [[i, i + a], [1 - i - a, 1 - i]]) for (const v of [[j, j + b], [1 - j - b, 1 - j]]) part(u, v, [0, top], colour || 0.42); };
    // doors along the front, with their handles; and the bright line that says "front"
    const doors = (w0, w1, wide, colour, v0) => {
      const n = Math.max(1, Math.round(W / wide)), gap = X(0.006), f = v0 || 0;
      for (let i = 0; i < n; i++) {
        part([i / n + gap, (i + 1) / n - gap], [f, f + Y(0.02)], [w0 + Z(0.006), w1 - Z(0.006)], colour || 1.08);
        const left = n > 1 ? i % 2 === 0 : false, u = left ? (i + 1) / n - X(0.05) : i / n + X(0.05), mw = w1 - w0 > 0.5 ? (w0 + w1) / 2 : w1 - Z(0.1);
        part([u - X(0.008), u + X(0.008)], [f - Y(0.012), f + Y(0.004)], [Math.max(w0, mw - Z(0.07)), Math.min(w1, mw + Z(0.07))], 0.4);
      }
    };
    const frontLine = () => part([0.03, 0.97], [0, Y(0.012)], [Z(0.02), Z(0.045)], pure.clone().lerp(WHITE, 0.25));
    const cylinder = (r1, r2, h, n) => new THREE.CylinderGeometry(r1, r2, h, n || 18);
    const lit = lightRgb ? new THREE.Color(lightRgb[0] / 255, lightRgb[1] / 255, lightRgb[2] / 255) : null;

    switch (kind) {
      case 'sofa': {
        const arm = X(Math.min(0.2, W * 0.15)), back = 1 - Y(Math.min(0.24, D * 0.27)), n = Math.max(1, Math.round((W - 0.3) / 0.75)), seat = Math.min(0.62, 0.42 / H), foot = Z(0.05);
        part([0.01, 0.99], [Y(0.03), 1], [foot, seat * 0.62], 0.72);
        legs(foot, 0.06);
        for (let i = 0; i < n; i++) {
          const u = [arm + (1 - 2 * arm) * i / n + X(0.006), arm + (1 - 2 * arm) * (i + 1) / n - X(0.006)];
          part(u, [0, back], [seat * 0.62, seat], light(0.14));
          part(u, [back - Y(0.1), back + Y(0.02)], [seat, 0.93], light(0.08));
        }
        part([0, 1], [back, 1], [foot, 1], 0.86);
        for (const u of [[0, arm], [1 - arm, 1]]) part(u, [Y(0.02), back], [foot, Math.min(0.96, seat + Z(0.2))], 0.8);
        break;
      }
      case 'lounger': part([0, 1], [0, 0.7], [0.25, 0.42], 1); part([0, 1], [0.66, 1], [0.42, 1], 0.9); legs(0.25); break;
      case 'pouf': if (long(W, D)) { part([0, 1], [0, 1], [Z(0.03), 0.86], 0.9); part([0.01, 0.99], [0.02, 0.98], [0.86, 1], light(0.14)); break; } put(cylinder(1, 0.94, H, 24).scale(W / 2, 1, D / 2), 0.5, 0.5, 0.5, tone(0.95)); break;
      case 'bed': {
        const along = D * 1.05 >= W, w = along ? W : D, n = w > 1.2 ? 2 : 1, top = Math.min(0.72, 0.55 / H), p = (u, v, z, c) => (along ? part(u, v, z, c) : part(v, u, z, c));
        p([0, 1], [0, 1], [Z(0.04), top * 0.52], 0.55);
        p([0.02, 0.98], [0.01, 0.94], [top * 0.52, top * 0.94], WHITE);
        p([0.005, 0.995], [0, 0.66], [top * 0.5, top], light(0.18));                            // the cover, folded under the pillows
        p([0.005, 0.995], [0.6, 0.68], [top, top + Z(0.02)], light(0.5));
        p([0, 1], [0.955, 1], [0, 1], 0.78);
        for (let i = 0; i < n; i++) p([0.06 + i / n * 0.94, (i + 1) / n * 0.94], [0.75, 0.93], [top * 0.94, top * 0.94 + Z(0.13)], CREAM);
        break;
      }
      case 'table': {
        if (H < 0.12) { part([0, 1], [0, 1], [0, 1], 1); break; }
        const t = Z(Math.min(0.05, H * 0.14));
        part([0, 1], [0, 1], [1 - t, 1], light(0.1)); part([0.05, 0.95], [0.06, 0.94], [1 - t - Z(0.05), 1 - t], 0.6); legs(1 - t);
        break;
      }
      case 'desk': part([0, 1], [0, 1], [0.96, 1], light(0.1)); part([0, X(0.04)], [0.02, 1], [0, 0.96], 0.72); part([1 - X(0.04), 1], [0.02, 1], [0, 0.96], 0.72); part([0, 1], [0.93, 0.97], [0.35, 0.96], 0.6); part([1 - X(0.45), 1 - X(0.04)], [0.06, 0.9], [0.7, 0.95], 0.85); break;
      case 'chair': {
        const seat = Math.min(0.7, 0.46 / H), tall = seat < 0.66;
        part([0.02, 0.98], [0, 0.94], [seat - Z(0.05), seat], light(0.1)); legs(seat - Z(0.05), 0.03);
        if (tall) part([0.04, 0.96], [1 - Y(0.05), 1], [seat + Z(0.06), 1], 0.9);
        for (const u of [[0.04, 0.04 + X(0.035)], [0.96 - X(0.035), 0.96]]) part(u, [1 - Y(0.045), 1 - Y(0.01)], [seat, 1], 0.5);
        break;
      }
      case 'stool': if (long(W, D)) { part([0, 1], [0, 1], [1 - Z(0.07), 1], light(0.1)); part([0.06, 0.94], [0.12, 0.88], [1 - Z(0.12), 1 - Z(0.07)], 0.6); legs(1 - Z(0.07), 0.04); break; } put(cylinder(0.5, 0.48, Math.min(0.06, H * 0.2), 24).scale(W, 1, D), 0.5, 0.5, 1 - Z(0.03), light(0.1)); legs(1 - Z(0.05), Math.min(W, D) * 0.16); break;
      case 'lamp': {
        const r = Math.min(W, D) / 2, tall = H > 0.9;
        put(cylinder(Math.max(r * 0.06, 0.01), Math.max(r * 0.06, 0.01), H * 0.72, 10), 0.5, 0.5, 0.37, DARK);
        put(cylinder(r * (tall ? 0.55 : 0.5), r * 0.6, Math.max(H * 0.03, 0.01), 20), 0.5, 0.5, 0.015, DARK);
        mesh(new THREE.CylinderGeometry(r * 0.68, r, H * 0.3, 24, 1, true), 0.5, 0.5, 0.85, { color: lit || light(0.35), emissive: lit || new THREE.Color(0x000000), emissiveIntensity: lit ? 0.9 : 0, side: THREE.DoubleSide, roughness: 0.9 });
        break;
      }
      case 'ceiling': {
        const r = Math.min(W, D) / 2, deep = H > 0.35;
        if (deep) { put(cylinder(0.008, 0.008, H * 0.6, 8), 0.5, 0.5, 0.7, DARK); put(cylinder(Math.min(0.06, r), Math.min(0.06, r), 0.02, 16), 0.5, 0.5, 0.99, DARK); }
        mesh(new THREE.CylinderGeometry(deep ? 0.36 : 0.5, 0.5, H * (deep ? 0.42 : 1), 24).scale(W, 1, D), 0.5, 0.5, deep ? 0.21 : 0.5, { color: lit || light(0.4), emissive: lit || new THREE.Color(0x000000), emissiveIntensity: lit ? 0.8 : 0 });
        break;
      }
      case 'plant': {
        const r = Math.min(W, D) / 2;
        put(cylinder(Math.min(r * 0.5, 0.22), Math.min(r * 0.38, 0.17), H * 0.26, 18), 0.5, 0.5, 0.13, new THREE.Color(0xa3705a));
        for (const [du, dv, w, k] of [[0, 0, 0.72, 0.62], [0.2, 0.1, 0.55, 0.42], [-0.2, 0.14, 0.58, 0.44], [0.02, -0.22, 0.52, 0.42]]) put(new THREE.SphereGeometry(1, 12, 9).scale(r * k, H * 0.27, r * k), 0.5 + du, 0.5 + dv, w, new THREE.Color(k > 0.5 ? 0x4fa873 : 0x3f9364));
        break;
      }
      case 'parasol': put(cylinder(0.025, 0.025, H, 8), 0.5, 0.5, 0.5, DARK); put(new THREE.ConeGeometry(0.5, H * 0.18, 16).scale(W, 1, D), 0.5, 0.5, 0.91, tone(1.05)); break;
      case 'rug': { const t = Math.min(1, Z(0.015)); part([0, 1], [0, 1], [0, t], 0.62); part([X(0.08), 1 - X(0.08)], [Y(0.08), 1 - Y(0.08)], [0, t + Z(0.004)], own ? 1 : 0.8); break; }
      case 'flat': part([0, 1], [0, 1], [0, 1], 1.0); break;
      case 'picture': case 'mirror': {
        const wide = W >= D, f = (u, v, w, c) => (wide ? part(u, v, w, c) : part(v, u, w, c)), a = Math.min(0.12, 0.03 / Math.max(W, D)), b = Math.min(0.12, 0.03 / H);
        f([0, 1], [0.25, 1], [0, 1], kind === 'mirror' ? 0.55 : 0.5);
        f([a, 1 - a], [0, 0.4], [b, 1 - b], kind === 'mirror' ? new THREE.Color(0xc4dcec) : light(0.22));
        if (kind === 'picture') f([a + 0.16, 1 - a - 0.3], [-0.04, 0.4], [0.24, 0.62], own ? 0.7 : 0.8);
        break;
      }
      case 'screen': {
        const thin = Math.min(0.5, Math.max(0.12, 0.05 / Math.max(D, 0.05))), foot = D > 0.15 && H > 0.3 ? Z(0.07) : 0;
        part([0, 1], [0.5 - thin / 2, 0.5 + thin / 2], [foot, 1], DARK);
        part([0.015, 0.985], [0.5 - thin / 2 - 0.02, 0.5], [foot + 0.03, 0.97], new THREE.Color(0x4a5a86));
        if (foot) { part([0.4, 0.6], [0.44, 0.56], [0, foot], DARK); part([0.28, 0.72], [0.1, 0.9], [0, Z(0.015)], DARK); }
        break;
      }
      case 'clock': put(new THREE.CylinderGeometry(0.5, 0.5, Math.min(D, W) * 0.9, 28).rotateX(Math.PI / 2).scale(W, H, 1), 0.5, 0.5, 0.5, tone(0.6)); put(new THREE.CylinderGeometry(0.42, 0.42, 0.01, 28).rotateX(Math.PI / 2).scale(W, H, 1), 0.5, 0.02, 0.5, WHITE); break;
      case 'curtain': {
        const wide = W >= D, long = Math.max(W, D), n = Math.max(3, Math.min(40, Math.round(long / 0.13)));
        for (let i = 0; i < n; i++) { const u = [i / n, (i + 1) / n], v = i % 2 ? [0.1, 0.7] : [0.3, 0.9]; if (wide) part(u, v, [0, 0.985], i % 2 ? 1 : 0.86); else part(v, u, [0, 0.985], i % 2 ? 1 : 0.86); }
        if (wide) part([0, 1], [0.35, 0.65], [0.985, 1], DARK); else part([0.35, 0.65], [0, 1], [0.985, 1], DARK);
        break;
      }
      case 'shelves': {
        const t = X(0.025), n = Math.max(2, Math.min(8, Math.round(H / 0.38)));
        part([0, 1], [1 - Y(0.015), 1], [0, 1], 0.62); part([0, t], [0, 1], [0, 1], 0.85); part([1 - t, 1], [0, 1], [0, 1], 0.85);
        for (let i = 0; i <= n; i++) { const w = i / n * (1 - Z(0.025)); part([t, 1 - t], [Y(0.01), 1 - Y(0.015)], [w, w + Z(0.025)], light(0.08)); }
        frontLine();
        break;
      }
      case 'units': {
        const top = Math.min(1, 0.9 / H), deep = Y(Math.min(D, 0.62)), v0 = H > 1.3 ? 1 - Math.max(deep, 0.48) : 0;
        part([0, 1], [v0 + Y(0.05), 1], [0, Z(0.08)], DARK); part([0, 1], [v0 + Y(0.02), 1], [Z(0.08), top - Z(0.04)], 0.8); doors(Z(0.08), top - Z(0.04), 0.6, 1.05, v0);
        part([0, 1], [v0, 1], [top - Z(0.04), top], CREAM);
        if (H > 1.3) { part([0, 1], [1 - Y(0.015), 1], [top, 1], 0.66); const w0 = Math.min(0.94, Math.max(top + 0.08, 1.45 / H)); if (1 - w0 > 0.08) { part([0, 1], [1 - Y(0.35), 1], [w0, 1], 0.8); doors(w0, 1, 0.6, 1.05, 1 - Y(0.35) - Y(0.02)); } }
        break;
      }
      case 'fridge': part([0, 1], [Y(0.03), 1], [0, 1], light(0.3)); part([0.01, 0.99], [0, Y(0.03)], [0.02, 0.36], light(0.42)); part([0.01, 0.99], [0, Y(0.03)], [0.37, 0.99], light(0.42)); for (const w of [[0.2, 0.33], [0.42, 0.62]]) part([X(0.05), X(0.075)], [-Y(0.025), Y(0.005)], w, DARK); break;
      case 'appliance': part([0, 1], [Y(0.02), 1], [0, 1], light(0.22)); if (H > 0.25) { part([0.1, 0.9], [0, Y(0.025)], [0.14, 0.7], DARK); part([0.12, 0.88], [-Y(0.015), Y(0.01)], [0.75, 0.75 + Z(0.02)], 0.5); part([0.04, 0.96], [Y(0.005), Y(0.025)], [0.86, 0.96], light(0.5)); } else frontLine(); break;
      case 'drawers': { const n = Math.max(1, Math.min(6, Math.round(H / 0.24))); part([0, 1], [Y(0.02), 1], [0, 1], 0.8); for (let i = 0; i < n; i++) { part([X(0.012), 1 - X(0.012)], [0, Y(0.022)], [i / n + Z(0.006), (i + 1) / n - Z(0.006)], 1.08); part([0.4, 0.6], [-Y(0.012), Y(0.004)], [(i + 0.55) / n, (i + 0.55) / n + Z(0.014)], 0.4); } break; }
      case 'tub': { const u = X(0.07), v = Y(0.07); part([0, 1], [0, 1], [0, 0.35], WHITE); for (const s of [[[0, u], [0, 1]], [[1 - u, 1], [0, 1]], [[u, 1 - u], [0, v]], [[u, 1 - u], [1 - v, 1]]]) part(s[0], s[1], [0.35, 1], WHITE); part([u, 1 - u], [v, 1 - v], [0.35, 0.66], light(0.45)); break; }
      case 'toilet': part([0.06, 0.94], [1 - Y(0.18), 1], [0.35, 1], WHITE); put(cylinder(0.5, 0.36, H * 0.5, 22).scale(W * 0.86, 1, D * 0.74), 0.5, 0.4, 0.27, WHITE); put(cylinder(0.5, 0.5, 0.03, 22).scale(W * 0.9, 1, D * 0.76), 0.5, 0.4, 0.54, light(0.35)); break;
      case 'sink': {
        const cab = H > 0.55, top = cab ? Math.min(1, 0.86 / H) : 1, low = cab ? top - Z(0.12) : 0;
        if (cab) { part([0.01, 0.99], [Y(0.02), 1], [Z(0.06), low], 0.85); doors(Z(0.06), low, 0.5); }
        part([0, 1], [0, 1], [low, top], WHITE); part([0.5 - X(0.22), 0.5 + X(0.22)], [0.14, 0.72], [top - Z(0.004), top + Z(0.004)], light(0.4));
        if (H * (1 - top) > 0.05) { const w = Math.min(1, top + Z(0.14)); part([0.5 - X(0.012), 0.5 + X(0.012)], [0.8, 0.8 + Y(0.03)], [top, w], DARK); part([0.5 - X(0.012), 0.5 + X(0.012)], [0.55, 0.8], [w - Z(0.015), w], DARK); }
        break;
      }
      case 'shower': {
        part([0, 1], [0, 1], [0, Z(0.06)], WHITE); part([0, 1], [1 - Y(0.02), 1], [0, 1], light(0.3)); part([0.48, 0.52], [1 - Y(0.12), 1], [0.86, 0.88], DARK);
        for (const [u, v] of [[[0, X(0.012)], [0, 1]], [[1 - X(0.012), 1], [0, 1]], [[0, 0.5], [0, Y(0.012)]]]) mesh(box(u, v, [Z(0.06), 1]), mid(u), mid(v), mid([Z(0.06), 1]), { color: 0x9fd8ff, transparent: true, opacity: 0.28, roughness: 0.2 });
        break;
      }
      case 'vase': put(cylinder(0.32, 0.26, H * 0.25, 20).scale(W, 1, D), 0.5, 0.5, 0.125, tone(0.8)); put(cylinder(0.46, 0.34, H * 0.35, 20).scale(W, 1, D), 0.5, 0.5, 0.42, tone(0.95)); put(cylinder(0.24, 0.46, H * 0.25, 20).scale(W, 1, D), 0.5, 0.5, 0.72, tone(1)); put(cylinder(0.28, 0.24, H * 0.16, 20).scale(W, 1, D), 0.5, 0.5, 0.92, light(0.15)); break;
      case 'panel': part([0, 1], [0, 1], [0, 1], 0.85); break;
      case 'wall': part([0, 1], [0, 1], [0, 1], own ? 1 : new THREE.Color(0xd9dce6)); break;
      case 'glass': mesh(box([0, 1], [0, 1], [0, 1]), 0.5, 0.5, 0.5, { color: 0x9fd8ff, transparent: true, opacity: 0.35 }); break;
      case 'box': if (Math.max(W, D) >= 0.5) { part([0, 1], [Y(0.006), 1], [0, 1], 0.95); frontLine(); } else part([0, 1], [0, 1], [0, 1], 0.95); break;
      default:
        // a piece of furniture nothing more is known of: a body, its plinth, its doors, and the line along its front
        part([0, 1], [Y(0.02), 1], [Z(0.05), 1], 0.84); part([0.02, 0.98], [Y(0.05), 0.99], [0, Z(0.05)], DARK);
        if (W > 0.25 && H > 0.4 && Math.min(W, D) > 0.2) doors(Z(0.05), 1 - Z(0.02), 0.55); else frontLine();
        part([0, 1], [0, 1], [1 - Z(0.02), 1], light(0.12));
    }
    return { solid, extra, kind };
  }

  // One geometry with a colour per vertex: a piece of furniture is drawn in one go, whatever it is made of.
  function join(THREE, solid) {
    let n = 0, m = 0;
    for (const p of solid) { n += p.geometry.attributes.position.count; m += p.geometry.index ? p.geometry.index.count : p.geometry.attributes.position.count; }
    const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), col = new Float32Array(n * 3), idx = n > 65535 ? new Uint32Array(m) : new Uint16Array(m);
    let a = 0, b = 0;
    for (const p of solid) {
      const g = p.geometry, c = g.attributes.position.count;
      pos.set(g.attributes.position.array, a * 3); nor.set(g.attributes.normal.array, a * 3);
      for (let i = 0; i < c; i++) { col[(a + i) * 3] = p.colour.r; col[(a + i) * 3 + 1] = p.colour.g; col[(a + i) * 3 + 2] = p.colour.b; }
      if (g.index) for (let i = 0; i < g.index.count; i++) idx[b++] = g.index.array[i] + a; else for (let i = 0; i < c; i++) idx[b++] = i + a;
      a += c; g.dispose();
    }
    const out = new THREE.BufferGeometry();
    out.setAttribute('position', new THREE.BufferAttribute(pos, 3)); out.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); out.setAttribute('color', new THREE.BufferAttribute(col, 3));
    out.setIndex(new THREE.BufferAttribute(idx, 1));
    return out;
  }
  // The same model stands many times in a home, and the view is rebuilt at every change: its geometry is kept.
  const kept = new Map(), KEEP = 300;

  // Builds a THREE.Group whose origin is the model's origin. Project axes (x right, y forward, z up) are
  // mapped to three.js as X = x, Y = z, Z = -y. o: { model, tint: its main colour '#rrggbb' when it is known }.
  function build(THREE, entry, lightRgb, o) {
    const opt = o || {}, g = new THREE.Group(), key = JSON.stringify([entry ? [entry.min, entry.max, entry.cat, entry.sub] : null, opt.tint || '', turned(opt.model), lightRgb || 0]);
    let got = kept.get(key);
    if (!got) {
      const p = pieces(THREE, entry, lightRgb, opt);
      got = { kind: p.kind, geometry: p.solid.length ? join(THREE, p.solid) : null, extra: p.extra };
      for (const x of [got.geometry, ...got.extra.map((m) => m.geometry)]) if (x) x.userData.shared = true;             // the views must not dispose it
      if (kept.size >= KEEP) { const old = kept.values().next().value; kept.delete(kept.keys().next().value); for (const x of [old.geometry, ...old.extra.map((m) => m.geometry)]) if (x) x.dispose(); }
    } else kept.delete(key);
    kept.set(key, got);                                        // used last: kept longest
    if (got.geometry) { const m = new THREE.Mesh(got.geometry, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.78, metalness: 0.03 })); m.castShadow = true; m.receiveShadow = true; g.add(m); }
    for (const x of got.extra) { const m = new THREE.Mesh(x.geometry, x.material.clone()); m.position.copy(x.position); m.castShadow = !x.material.transparent; m.receiveShadow = true; g.add(m); }
    g.userData.kind = got.kind;
    return g;
  }
  // Where the front of a piece is, to be marked on the floor: { x, y, size, up } from the origin of the model, `up` = 1 when it
  // looks towards +y. null for what has no front.
  function front(entry, model) {
    if (!hasFront(entry)) return null;
    const half = turned(model), size = Math.max(0.1, Math.min(0.3, (entry.max[0] - entry.min[0]) * 0.3));
    return { x: (entry.min[0] + entry.max[0]) / 2, y: half ? entry.max[1] + 0.08 : entry.min[1] - 0.08, size, up: half ? 1 : -1 };
  }

  root.VCLShapes = { build, kindOf, hasFront, holds, front, PALETTE, CSS };
})(typeof self !== 'undefined' ? self : this);
