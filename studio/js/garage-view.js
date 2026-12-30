// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio, Garage Builder: what a parking adds to the 3D view (js/view3d.js, `extra`). Cars, equipment, gate and lift are
// simple shapes of our own at the right size: no model of the game, no brand. Axes of the page: X = x, Y = up, Z = -y.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./garage-plan.js'));
  else root.VCLGarageView = factory(root.VCLGaragePlan);
})(typeof self !== 'undefined' ? self : this, function (GP) {
  'use strict';
  // The colours of a look, near what the game builds: concrete, paint or stone. Its pillars, gate and lamps: GP.BUILT.
  const LOOK = {
    compact: { walls: '#b9b8b4', floor: '#77787b', ceiling: '#a5a5a3', light: '#fff4e4', trim: '#8f9295' },
    modern: { walls: '#d6d8da', floor: '#6a6e74', ceiling: '#c6c9cc', light: '#fff4e4', trim: '#4a4f57' },
    luxury: { walls: '#d8d0c3', floor: '#4b4744', ceiling: '#cfc8bc', light: '#ffe2be', trim: '#a08a66' },
    hotel: { walls: '#d9cfc0', floor: '#6b625a', ceiling: '#cdc4b6', light: '#ffe2be', trim: '#7d6a58' },
    industrial: { walls: '#8f918f', floor: '#5d5f60', ceiling: '#7c7e7d', light: '#fff4e4', trim: '#5b4636' },
    collector: { walls: '#c9ccd2', floor: '#35383d', ceiling: '#9ea2a9', light: '#ffeed6', trim: '#5a4632' },
  };
  // length, width, height ; then the side seen from the right: the body, and the glass over it. In parts of length and height.
  const CARS = {
    hatch: { l: 3.95, w: 1.72, h: 1.46, body: [[0, 0.2], [0, 0.55], [0.03, 0.66], [0.72, 0.64], [0.97, 0.52], [1, 0.42], [1, 0.2]], glass: [[0.04, 0.65], [0.1, 0.97], [0.45, 1], [0.6, 0.93], [0.76, 0.63]] },
    sedan: { l: 4.6, w: 1.82, h: 1.43, body: [[0, 0.2], [0, 0.55], [0.03, 0.66], [0.2, 0.68], [0.72, 0.64], [0.97, 0.52], [1, 0.4], [1, 0.2]], glass: [[0.17, 0.67], [0.3, 0.96], [0.42, 1], [0.55, 0.97], [0.72, 0.63]] },
    suv: { l: 4.85, w: 1.94, h: 1.76, body: [[0, 0.22], [0, 0.6], [0.02, 0.66], [0.73, 0.65], [0.97, 0.57], [1, 0.45], [1, 0.22]], glass: [[0.02, 0.65], [0.07, 0.96], [0.2, 1], [0.52, 0.98], [0.62, 0.92], [0.75, 0.64]] },
    sport: { l: 4.45, w: 1.9, h: 1.22, body: [[0, 0.2], [0, 0.6], [0.05, 0.72], [0.25, 0.72], [0.66, 0.64], [0.95, 0.46], [1, 0.36], [1, 0.2]], glass: [[0.16, 0.71], [0.36, 0.98], [0.46, 1], [0.54, 0.96], [0.7, 0.63]] },
  };
  const DOOR = { roller: ['#a8443a', '#93392f'], roller_white: ['#cfd0cc', '#b9bab5'], roller_dark: ['#565b62', '#484d54'] }, LAMP = { panel_light: [1.47, 0.72], bar_light: [2, 0.13], tunnel: [0.85, 1.13] };
  const PAINT = ['#b23a48', '#e8e6e1', '#2f5d8a', '#30343a', '#c98b2b', '#8d9499', '#3f7a5c', '#6b4a7f'];
  // The car of a place: always the same one, as large as the place allows.
  function carOf(b) {
    const list = b.t === 'compact' ? ['hatch'] : b.t === 'suv' ? ['suv', 'sport', 'sedan'] : b.t === 'workshop' ? ['sedan', 'sport'] : ['sedan', 'hatch', 'sport'];
    const fits = (k) => CARS[k].l <= b.l - 0.2 && CARS[k].w <= b.w - 0.2, k = list[b.n % list.length];
    return fits(k) ? k : fits('hatch') ? 'hatch' : null;
  }
  const PER_LIGHT = 6;                                       // lamps that really light: a view with more would be slow

  function build(THREE, plan, o) {
    let lights = 0;
    const group = new THREE.Group(), hits = [], stops = [], sides = [], look = LOOK[plan.look] || LOOK.compact, built = GP.BUILT[plan.look] || GP.BUILT.compact, chosen = o.chosen || new Set();
    const cache = new Map(), mat = (c, more) => { const k = c + JSON.stringify(more || 0); if (!cache.has(k)) cache.set(k, new THREE.MeshStandardMaterial(Object.assign({ color: new THREE.Color(c), roughness: 0.8 }, more))); return cache.get(k); };
    const flat = (c, more) => { const k = 'f' + c + JSON.stringify(more || 0); if (!cache.has(k)) cache.set(k, new THREE.MeshBasicMaterial(Object.assign({ color: new THREE.Color(c) }, more))); return cache.get(k); };
    const box = (w, h, d, m, x, y, z) => { const b = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); b.position.set(x || 0, y || 0, z || 0); b.castShadow = b.receiveShadow = true; return b; };
    const rod = (r, h, m, x, y, z, lying) => { const c = new THREE.Mesh(new THREE.CylinderGeometry(r, r, h, 20), m); c.position.set(x || 0, y || 0, z || 0); if (lying) c.rotation.z = Math.PI / 2; c.castShadow = true; return c; };
    // A holder at a point of the plan: inside it, x is to the right of the yaw and -z is where the yaw looks.
    const at = (p, key) => { const g = new THREE.Group(); g.position.set(p.x, 0, -p.y); g.rotation.y = GP.rad(p.yaw === undefined ? p.a || 0 : p.yaw); if (key) { g.userData.pick = { part: key }; hits.push(g); } group.add(g); return g; };
    const stop = (b, key) => stops.push({ x: b.x, y: b.y, hx: b.hx, hy: b.hy, a: GP.rad(b.a), part: key });
    const mark = (g, w, d, h) => { const e = new THREE.EdgesGeometry(new THREE.BoxGeometry(w, h, d)), l = new THREE.LineSegments(e, new THREE.LineBasicMaterial({ color: 0x46e1d7 })); l.position.y = h / 2; g.add(l); };

    // ---- places: their lines, the number, a wheel stop, a car ----------------------------------------------------------
    const white = flat('#f2efe6', { transparent: true, opacity: 0.85 }), line = (g, w, d, x, z) => { const p = new THREE.Mesh(new THREE.PlaneGeometry(w, d), white); p.rotation.x = -Math.PI / 2; p.position.set(x, 0.012, z); g.add(p); };
    plan.bays.forEach((b, i) => {
      const key = 'bay:' + i, g = at(b, key), W = b.w, L = b.l;
      line(g, 0.09, L, -W / 2, 0); line(g, 0.09, L, W / 2, 0); line(g, W, 0.09, 0, -L / 2 + 0.045);
      const pad = new THREE.Mesh(new THREE.PlaneGeometry(W, L), flat(chosen.has(key) ? '#46e1d7' : '#ffffff', { transparent: true, opacity: chosen.has(key) ? 0.2 : 0.03, depthWrite: false }));
      pad.rotation.x = -Math.PI / 2; pad.position.y = 0.008; g.add(pad);
      const text = number(THREE, b.n);
      if (text) { text.rotation.x = -Math.PI / 2; text.position.set(0, 0.014, L / 2 - 0.55); g.add(text); }
      if (built.kerb !== false) g.add(box(W, 0.1, 0.4, mat('#a9a8a4'), 0, 0.05, -L / 2 + 0.2));
      if (chosen.has(key)) mark(g, W, L, 0.05);
      const id = carOf(b), shown = id && (o.cars === 'all' || (o.cars !== 'none' && (b.n * 7 + 3) % 5 < 3));
      if (shown) { const c = car(THREE, id, PAINT[(b.n * 5) % PAINT.length], mat); c.position.z = 0.1; g.add(c); stop({ x: b.x, y: b.y, hx: CARS[id].w / 2, hy: CARS[id].l / 2, a: b.yaw }, key); }
    });

    // ---- walls, pillars ------------------------------------------------------------------------------------------------
    const high = o.outdoor ? 1.1 : plan.h;
    (plan.walls || []).forEach((w, i) => { const b = GP.wallBox(w), key = 'wall:' + i, g = at(b, key); g.add(box(b.hx * 2, high, b.hy * 2, mat(look.walls, chosen.has(key) ? { emissive: 0x1b6f6a } : null), 0, high / 2, 0)); stop(b, key); });
    (plan.pillars || []).forEach((p, i) => {
      const key = 'pillar:' + i, g = at(p, key), r = GP.PILLAR / 2, m = mat(look.walls, chosen.has(key) ? { emissive: 0x1b6f6a } : null);
      if (built.pillar === 'round') g.add(rod(r, high, m, 0, high / 2, 0));
      else g.add(box(0.47, high, 0.47, mat('#e4e4e0', chosen.has(key) ? { emissive: 0x1b6f6a } : null), 0, high / 2, 0));
      stop(GP.pillarBox(p), key);
    });

    // ---- gate, lift, arrival ---------------------------------------------------------------------------------------------
    if (plan.gate) {
      const e = plan.gate, g = at(e, 'gate'), on = chosen.has('gate') ? { emissive: 0x1b6f6a } : null, H = Math.min(3, plan.h - 0.1);
      if (e.kind === 'barrier') {
        g.add(box(0.3, 1.05, 0.3, mat('#e8e6e1', on), -e.w / 2 - 0.02, 0.52, -0.45));
        for (let i = 0; i < 6; i++) g.add(box(e.w / 6, 0.09, 0.06, mat(i % 2 ? '#e8e6e1' : '#c23a3a', on), -e.w / 2 + (i + 0.5) * e.w / 6, 0.95, -0.45));
        g.add(box(0.36, 1.2, 0.4, mat('#4a4f57'), e.w / 2 + 0.35, 0.6, -0.35));
      } else {
        const n = 14, [one, two] = DOOR[built.door] || DOOR.roller, m = mat(one, Object.assign({ metalness: 0.35, roughness: 0.55 }, on)), dark = mat(two, Object.assign({ metalness: 0.35, roughness: 0.55 }, on));
        for (let i = 0; i < n; i++) g.add(box(e.w, H / n - 0.012, 0.05, i % 2 ? m : dark, 0, (i + 0.5) * H / n, -0.03));
        for (const s of [-1, 1]) g.add(box(0.14, H + 0.1, 0.12, mat(look.trim), s * (e.w / 2 + 0.07), (H + 0.1) / 2, -0.06));
        g.add(box(e.w + 0.28, 0.16, 0.12, mat(look.trim), 0, H + 0.07, -0.06));
      }
    }
    if (plan.lift && plan.kind === 'private') {
      const g = at(plan.lift, 'lift'), on = chosen.has('lift') ? { emissive: 0x1b6f6a } : null;
      g.add(box(1.1, 2.2, 0.05, mat('#efece4', on), 0, 1.1, -0.03), box(0.06, 2.26, 0.1, mat(look.trim), -0.58, 1.13, -0.03), box(0.06, 2.26, 0.1, mat(look.trim), 0.58, 1.13, -0.03), box(1.22, 0.06, 0.1, mat(look.trim), 0, 2.23, -0.03));
      g.add(box(0.12, 0.03, 0.06, mat('#8a8f96'), -0.44, 1.05, -0.08));
    } else if (plan.lift) {
      const l = plan.lift, g = at(l, 'lift'), on = chosen.has('lift') ? { emissive: 0x1b6f6a } : null, steel = mat('#c3c9cf', Object.assign({ metalness: 0.5, roughness: 0.4 }, on)), cabin = GP.cabinBox(l), within = GP.inside(plan, cabin, 0.1);
      g.add(box(0.88, 2.2, 0.05, steel, -0.45, 1.1, -0.04), box(0.88, 2.2, 0.05, steel, 0.45, 1.1, -0.04), box(0.12, 2.36, 0.12, mat(look.trim), -0.97, 1.18, -0.06), box(0.12, 2.36, 0.12, mat(look.trim), 0.97, 1.18, -0.06), box(2.06, 0.14, 0.12, mat(look.trim), 0, 2.31, -0.06));
      g.add(box(0.12, 0.22, 0.03, mat('#30343a'), 1.22, 1.15, -0.03), box(0.05, 0.05, 0.02, flat('#46e1d7'), 1.22, 1.18, -0.05));
      if (within) { g.add(box(GP.CABIN.w, Math.min(2.6, plan.h), GP.CABIN.d, mat(look.walls), 0, Math.min(2.6, plan.h) / 2, GP.CABIN.d / 2 + 0.02)); stop(cabin, 'lift'); }
    }

    for (const k of ['gate', 'lift']) if (plan[k] && !o.outdoor && GP.edgeOf(plan, plan[k])) { const [fx, fy] = GP.fwd(plan[k].yaw); sides.push({ node: hits.find((h) => h.userData.pick.part === k), p: [plan[k].x, plan[k].y], out: [-fx, -fy] }); }

    // ---- the equipment: a bench and its tools, a spray stand, a lift with parts -------------------------------------------
    for (const k of Object.keys(plan.kit || {})) {
      const z = plan.kit[k];
      if (!z) continue;
      const key = 'kit:' + k, g = at(z, key), wood = mat('#8a6a48'), red = mat('#b23a48'), grey = mat('#5b626a'), pale = mat('#d9dde1');
      // the back of the station is at the wall: into the room is -z
      if (k === 'repair') { g.add(box(1.5, 0.08, 0.7, wood, -0.4, 0.9, -0.4), box(0.08, 0.86, 0.6, grey, -1.1, 0.43, -0.4), box(0.08, 0.86, 0.6, grey, 0.3, 0.43, -0.4), box(0.7, 0.95, 0.5, red, 0.8, 0.48, -0.35), box(1.5, 0.8, 0.04, grey, -0.4, 1.6, -0.05)); for (let i = 0; i < 4; i++) g.add(box(0.62, 0.02, 0.02, pale, 0.8, 0.22 + i * 0.2, -0.61)); for (let i = 0; i < 6; i++) g.add(box(0.05, 0.3 + (i % 3) * 0.08, 0.03, pale, -1 + i * 0.24, 1.6, -0.09)); }
      else if (k === 'paint') { g.add(rod(0.24, 0.75, mat('#2f5d8a'), -0.8, 0.45, -0.45), rod(0.03, 0.3, grey, -0.8, 0.95, -0.45), box(1.3, 1.7, 0.35, pale, 0.45, 0.85, -0.25)); ['#b23a48', '#c98b2b', '#3f7a5c', '#2f5d8a', '#6b4a7f', '#e8e6e1'].forEach((c, i) => g.add(rod(0.09, 0.2, mat(c), 0 + (i % 3) * 0.42, 0.75 + Math.floor(i / 3) * 0.55, -0.48))); }
      else { g.add(box(2.2, 0.05, 0.5, grey, 0, 0.5, -0.3), box(2.2, 0.05, 0.5, grey, 0, 1.3, -0.3), box(0.06, 2, 0.5, grey, -1.1, 1, -0.3), box(0.06, 2, 0.5, grey, 1.1, 1, -0.3)); for (let i = 0; i < 3; i++) { const t = rod(0.33, 0.22, mat('#24272b'), -0.7 + i * 0.7, 0.86, -0.32, false); t.rotation.x = Math.PI / 2; const r = rod(0.2, 0.23, pale, -0.7 + i * 0.7, 0.86, -0.32); r.rotation.x = Math.PI / 2; g.add(t, r); } g.add(box(1.4, 0.12, 0.35, mat('#b0344a'), -0.2, 1.4, -0.3)); }
      if (chosen.has(key)) { const m = new THREE.Group(); m.position.z = -GP.KITBOX.d / 2; mark(m, GP.KITBOX.w, GP.KITBOX.d, 2); g.add(m); }
      stop(GP.kitBox(z), key);
    }

    // ---- what dresses a workshop place once it is bought: tools, tires, compressor and jack, shelf, a mat, two bright lamps ----
    if (!o.outdoor) for (const c of GP.dressing(plan)) {
      const wood = mat('#8a6a48'), red = mat('#b23a48'), grey = mat('#5b626a'), black = mat('#24272b'), blue = mat('#2f5d8a');
      for (const u of c.units) {
        const g = at(u, null);
        if (u.key === 'tools') g.add(box(1.1, 0.9, 0.9, red, -0.1, 0.45, -0.5), box(0.25, 0.25, 0.3, grey, -0.45, 1.03, -0.35), box(1.4, 0.9, 0.05, wood, 0.05, 2.05, -0.05));
        else if (u.key === 'tyres') { for (const y of [0.35, 1.2, 2.05]) g.add(box(1.55, 0.05, 0.8, grey, 0, y, -0.45)); for (let i = 0; i < 6; i++) { const t = rod(0.33, 0.24, black, -0.5 + (i % 3) * 0.5, i < 3 ? 0.71 : 1.56, -0.45, true); g.add(t); } }
        else if (u.key === 'air') g.add(rod(0.22, 0.5, blue, -0.5, 0.35, -0.3, true), box(0.4, 0.2, 0.25, grey, -0.5, 0.68, -0.3), box(1.1, 0.14, 0.4, red, 0.35, 0.12, -0.28));
        else { for (const y of [0.3, 0.8, 1.3, 1.85]) g.add(box(0.98, 0.04, 0.46, grey, -0.2, y, -0.27)); g.add(rod(0.13, 0.3, blue, 0.52, 0.15, -0.2)); }
        stop(GP.beside(u, 0, u.d / 2, u.w, u.d), null);
      }
      at(c.bay, null).add(box(2.45, 0.01, 4.97, black, 0, 0.003, 0));
      for (const p of c.lamps) at(p, null).add(box(0.12, 0.05, 2, flat('#ffffff'), 0, plan.h - 0.06, 0));
    }

    // ---- lamps: every one is drawn, the first ones spread over the room really light ---------------------------------------
    if (o.lamps && !o.outdoor) {
      const list = GP.lamps(plan), every = Math.max(1, Math.ceil(list.length / PER_LIGHT)), glow = flat(look.light);
      const [lw, ld] = LAMP[built.lamp] || LAMP.panel_light;
      list.forEach((p, i) => {
        const g = at(p, plan.lamps ? 'lamp:' + i : null), k = plan.lamps && chosen.has('lamp:' + i) ? flat('#46e1d7') : glow;
        g.add(box(lw, 0.05, ld, k, 0, plan.h - 0.04, 0)); g.children[0].castShadow = false;
        if (i % every === 0) { lights++; const l = new THREE.PointLight(new THREE.Color(look.light), o.walk ? 0.85 : 0.55, Math.max(8, plan.h * 3.2), 1.5); l.position.set(0, plan.h - 0.3, 0); g.add(l); }
      });
    }
    // a walk starts beside the car that comes in, looking into the room
    const d = plan.drive || (plan.gate && GP.beside(plan.gate, 0, 2, 0, 0)), from = d ? { x: d.x, y: d.y, yaw: d.yaw === undefined ? plan.gate.yaw : d.yaw } : null;
    return { group, hits, stops, sides, lights, from };
  }

  // The number of a place, painted on the floor: drawn on a small canvas (nothing without one: Node, an old browser).
  function number(THREE, n) {
    const d = typeof document !== 'undefined' && document.createElement ? document.createElement('canvas') : null, c = d && d.getContext ? d.getContext('2d') : null;
    if (!c || !THREE.CanvasTexture) return null;
    d.width = 128; d.height = 64;
    c.font = 'bold 52px "Segoe UI", system-ui, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillStyle = '#f2efe6'; c.fillText(String(n).padStart(2, '0'), 64, 34);
    const t = new THREE.CanvasTexture(d);
    return new THREE.Mesh(new THREE.PlaneGeometry(1.2, 0.6), new THREE.MeshBasicMaterial({ map: t, transparent: true, opacity: 0.9, depthWrite: false }));
  }

  // A car, its middle at 0, its nose towards -z.
  function car(THREE, id, paint, mat) {
    const m = CARS[id], g = new THREE.Group();
    const side = (pts, wide, material) => {
      const s = new THREE.Shape();
      pts.forEach(([u, v], i) => { const x = (u - 0.5) * m.l, y = v * m.h; if (i) s.lineTo(x, y); else s.moveTo(x, y); });
      const e = new THREE.ExtrudeGeometry(s, { depth: wide, bevelEnabled: true, bevelThickness: 0.04, bevelSize: 0.03, bevelSegments: 2, steps: 1 });
      const n = new THREE.Mesh(e, material);
      n.rotation.y = Math.PI / 2; n.position.x = -wide / 2; n.castShadow = n.receiveShadow = true;
      return n;
    };
    g.add(side(m.body, m.w - 0.08, mat(paint, { metalness: 0.3, roughness: 0.4 })), side(m.glass, m.w - 0.34, mat('#1c232c', { metalness: 0.4, roughness: 0.2 })));
    const r = m.h * 0.23, tyre = mat('#1b1c1f'), rim = mat('#b9bec4', { metalness: 0.6, roughness: 0.35 });
    for (const x of [-1, 1]) for (const z of [-0.32, 0.31]) for (const [q, k, w] of [[tyre, r, 0.2], [rim, r * 0.62, 0.215]]) {
      const c = new THREE.Mesh(new THREE.CylinderGeometry(k, k, w, 20), q); c.rotation.z = Math.PI / 2; c.position.set(x * (m.w / 2 - 0.1), r, z * m.l); g.add(c);
    }
    const lamp = (c, z, y) => { for (const x of [-1, 1]) { const q = new THREE.Mesh(new THREE.BoxGeometry(0.34, 0.1, 0.05), mat(c, { emissive: new THREE.Color(c).getHex(), emissiveIntensity: 0.35 })); q.position.set(x * (m.w / 2 - 0.3), y * m.h, z * (m.l / 2 + 0.02)); g.add(q); } };
    lamp('#f4f1e4', -1, 0.44); lamp('#a62a30', 1, 0.52);
    return g;
  }
  return { LOOK, CARS, carOf, build, look: (id, open) => Object.assign({ open: !!open }, LOOK[id] || LOOK.compact) };
});
