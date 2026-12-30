// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: a villa in the 3D view (js/view3d.js, `extra`): every piece the game builds, where the game puts it, as a plain shape of
// our own at the right size. No model of the game. Axes of the page: X = x, Y = up, Z = -y.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./villa-rules.js'), require('./villa-plan.js'));
  else root.VCLVillaView = factory(root.VCLVillaRules, root.VCLVillaPlan);
})(typeof self !== 'undefined' ? self : this, function (R, VP) {
  'use strict';
  const { rad, outer } = VP, CHOSEN = 0x1b6f6a, FAINT = 0.13;
  const COLOUR = { wall: '#dedbd3', floor: '#c4bfb4', roof: '#cfcbc1', stairs: '#e9e4da', drive: '#c3c2bd', pool: '#d9d6cd', gate: '#565b62', leaf: '#7a5a3c', door: '#f1efe9', fence: '#a98b62', item: '#b9a58a', rail: '#5b626a' };
  const LOOK = { walls: '#dedbd3', light: '#fff4e4', open: true };
  const FENCE = { fence: '#a5764a', picket: '#f1efe9', bamboo: '#c9a860', rail_fence: '#4a4f57', car_gate: '#3d434b', car_gate_low: '#3d434b', foot_gate: '#a5764a' }, LIT = 6;
  // What the pages of the catalogue would draw as a plain box, or not at all.
  const OWN = { pergola: '#a5764a', slats: '#a5764a', bench: '#a5764a', hot_tub: '#8a6a48', hot_tub_square: '#8a6a48', paving: '#c3c2bd', path: '#a9aba9' };

  // o: { k: the storey edited, above: 'clear' | 'hide' | 'show', chosen, walk, lamps, all (every wall stays), shape(model) -> a node or null, from }
  // Kept from one drawing to the next: the paints (the graphics card prepares each kind once) and one cube, stretched for every box.
  const kept = new WeakMap();
  function keeps(THREE) {
    let q = kept.get(THREE);
    if (!q) { q = { paints: new Map(), cube: new THREE.BoxGeometry(1, 1, 1) }; q.cube.userData.shared = true; kept.set(THREE, q); }
    for (const m of q.paints.values()) m.clippingPlanes = null;
    if (q.paints.size > 400) { for (const m of q.paints.values()) m.dispose(); q.paints.clear(); }
    return q;
  }
  function build(THREE, plan, o) {
    const group = new THREE.Group(), hits = [], sides = [], chosen = o.chosen || new Set(), made = new Map(), { paints: cache, cube } = keeps(THREE), pads = new Map(), top = VP.top(plan) + 1, k0 = o.walk ? 99 : o.k;
    let lights = 0;
    const mat = (c, more) => { const id = c + JSON.stringify(more || 0); if (!cache.has(id)) cache.set(id, new THREE.MeshStandardMaterial(Object.assign({ color: new THREE.Color(c), roughness: 0.85, userData: { shared: true } }, more))); return cache.get(id); };
    const glow = () => { if (!cache.has('glow')) cache.set('glow', new THREE.MeshBasicMaterial({ color: new THREE.Color(LOOK.light), userData: { shared: true } })); return cache.get('glow'); };
    const box = (b, m) => { const n = new THREE.Mesh(cube, m); n.scale.set(Math.max(0.01, b[3] - b[0]), Math.max(0.01, b[5] - b[2]), Math.max(0.01, b[4] - b[1])); n.position.set((b[0] + b[3]) / 2, (b[2] + b[5]) / 2, -(b[1] + b[4]) / 2); n.castShadow = n.receiveShadow = !m.transparent; return n; };
    // One group for each line of the plan: it is chosen, hidden and seen through as a whole.
    function holder(key) {
      let h = made.get(key);
      if (h) return h;
      const k = VP.storeyOf(plan, key), slab = VP.kindOf(key) === 'slab' ? VP.get(plan, key) : null, over = k > k0;
      h = { node: new THREE.Group(), clear: over && o.above !== 'show', key, k, on: chosen.has(key) };
      if (over && o.above === 'hide') h.off = true;
      // the roof is over the storey that is looked at, whatever the others do
      if (slab && slab[5] === 'r' && k0 < top && !o.walk && k > k0) { h.clear = o.above !== 'show'; h.off = o.above === 'hide'; }
      made.set(key, h);
      // the floors over it would only cloud the room
      if (h.clear && slab) h.off = true;
      if (h.off) return h;
      group.add(h.node);
      if (!h.clear) { h.node.userData.pick = { part: key }; hits.push(h.node); }
      return h;
    }
    const paint = (h, c, more) => { const q = Object.assign({}, more); if (h.on) q.emissive = CHOSEN; if (h.clear) Object.assign(q, { transparent: true, opacity: Math.min(FAINT, q.opacity || 1), depthWrite: false }); return mat(c, q); };
    const glass = (h) => paint(h, '#a9dfe6', { transparent: true, opacity: 0.28, roughness: 0.15, depthWrite: false });
    const leaf = (g, h, c, x, y, z, sx, sy, sz) => { const n = new THREE.Mesh(new THREE.SphereGeometry(1, 10, 7), paint(h, c, { roughness: 0.95 })); n.scale.set(sx, sz, sy); n.position.set(x, z, -y); n.castShadow = !h.clear; g.add(n); return n; };
    for (const p of R.parts(plan)) {
      // paint is part of its wall: chosen, hidden and clicked with it
      const coat = p.src.startsWith('face:') ? VP.under(plan, plan.faces[p.src.slice(5)]) : null, h = holder(coat ? 'wall:' + coat.i : p.src);
      if (h.off || p.crown || (p.kind === 'door' && h.clear)) continue;
      const g = new THREE.Group(), key = p.item ? plan.items[p.item - 1][0] : '', name = Object.keys(R.MODELS).find((q) => R.MODELS[q] === p.m) || '';
      g.position.set(p.x, p.z, -p.y);
      g.rotation.set(rad(p.pitch || 0), rad(p.yaw || 0), -rad(p.roll || 0), 'YXZ');
      if (p.kind === 'cladding' && !p.item) g.add(box([-0.004, p.m.lo[1], p.m.lo[2], 0.004, p.m.hi[1], p.m.hi[2]], paint(h, { white: '#f1ede4', sand: '#d9bd8b', terracotta: '#c46e4e' }[p.colour] || '#f1ede4')));
      else if (p.item) furnish(g, h, key, p);
      else if (p.kind === 'water') { const deep = name === 'teal'; for (const b of R.solids(p)) g.add(box(b, deep ? paint(h, '#2fa9b8') : paint(h, '#7fd8e6', { transparent: true, opacity: 0.35, roughness: 0.1, depthWrite: false }))); }
      else if (name === 'pane' || name.startsWith('guard')) { for (const b of R.solids(p)) g.add(box(b, glass(h))); if (name !== 'pane') g.add(box([p.m.lo[0], -0.03, p.m.hi[2] - 0.05, p.m.hi[0], 0.03, p.m.hi[2]], paint(h, COLOUR.rail))); }
      else if (name === 'long_rail') rungs(g, p.m, paint(h, COLOUR.rail));
      else if (p.kind === 'fence' && name.startsWith('hedge')) g.add(box([p.m.lo[0], p.m.lo[1] * 0.8, Math.max(0, p.m.lo[2]), p.m.hi[0], p.m.hi[1] * 0.8, p.m.hi[2]], paint(h, '#4f8f4a', { roughness: 0.95 })));
      else if (p.kind === 'fence' || name.endsWith('_gate') || name === 'car_gate_low') planks(g, h, name, p.m);
      else if (name === 'bay_l' || name === 'bay_r') g.add(box([p.m.lo[0], p.m.lo[1], p.m.lo[2], p.m.hi[0], p.m.hi[1], p.m.hi[2]], glass(h)));
      else if (name === 'frame') { const { lo, hi } = p.m, m = paint(h, COLOUR.door); g.add(box([lo[0], lo[1], lo[2], lo[0] + 0.07, hi[1], hi[2]], m), box([hi[0] - 0.07, lo[1], lo[2], hi[0], hi[1], hi[2]], m), box([lo[0], lo[1], hi[2] - 0.07, hi[0], hi[1], hi[2]], m)); }
      else if (name === 'roller') { const { lo, hi } = p.m, n = 12, step = (hi[2] - lo[2]) / n; for (let i = 0; i < n; i++) g.add(box([lo[0], -0.03, lo[2] + i * step + 0.006, hi[0], 0.03, lo[2] + (i + 1) * step - 0.006], paint(h, i % 2 ? '#565b62' : '#484d54', { metalness: 0.35, roughness: 0.55 }))); }
      else for (const b of R.solids(p)) g.add(box(b, paint(h, name === 'bay' ? '#4a4f57' : COLOUR[p.kind] || COLOUR.item)));
      h.node.add(g);
    }
    function rungs(g, m, paint_) { const { lo, hi } = m; g.add(box([lo[0], -0.03, hi[2] - 0.05, hi[0], 0.03, hi[2]], paint_), box([lo[0], -0.02, lo[2] + 0.1, hi[0], 0.02, lo[2] + 0.14], paint_)); for (let i = 0; i <= 10; i++) { const x = lo[0] + 0.02 + i * (hi[0] - lo[0] - 0.04) / 10; g.add(box([x - 0.012, -0.012, lo[2], x + 0.012, 0.012, hi[2]], paint_)); } }
    function planks(g, h, name, m) {
      const { lo, hi } = m, wide = name === 'fence' ? 0.16 : name === 'bamboo' ? 0.09 : 0.1, gap = name === 'picket' ? 0.1 : name === 'rail_fence' || name.startsWith('car_') ? 0.16 : 0.012, c = paint(h, FENCE[name] || COLOUR.fence), n = Math.max(1, Math.round((hi[0] - lo[0]) / (wide + gap)));
      const thin = name === 'rail_fence' || name.startsWith('car_') ? 0.03 : wide;
      for (let i = 0; i < n; i++) { const x = lo[0] + (i + 0.5) * (hi[0] - lo[0]) / n; g.add(box([x - thin / 2, -0.015, Math.max(0, lo[2]), x + thin / 2, 0.015, hi[2] - (name === 'picket' && i % 2 ? 0.05 : 0)], c)); }
      for (const z of [0.25, 0.8]) g.add(box([lo[0], 0.015, hi[2] * z - 0.03, hi[0], 0.05, hi[2] * z + 0.03], c));
    }
    function furnish(g, h, key, p) {
      if (key.startsWith('palm')) return palm(g, h, key);
      if (VP.isTree(key)) return tree(g, h, key);
      if (VP.isGreen(key) && key !== 'planter') return bush(g, h, key);
      if (p.kind === 'lamp') {
        const { lo, hi } = p.m;
        const shape = key === 'floor_lamp' && !h.clear && o.shape ? o.shape(p.m.model) : null;
        if (shape) g.add(shape); else g.add(box([lo[0], lo[1], lo[2], hi[0], hi[1], hi[2]], o.lamps && !h.clear ? glow() : paint(h, '#f4efe2')));
        if (o.lamps && !h.clear && h.k === (o.walk ? o.k : k0) && lights < LIT) { lights++; const l = new THREE.PointLight(new THREE.Color(LOOK.light), 0.5, 9, 1.5); l.position.set(0, key === 'lamp' ? lo[2] - 0.2 : hi[2] + 0.1, 0); g.add(l); }
        return;
      }
      if (p.kind === 'cladding') { const { lo, hi } = p.m; g.add(box([lo[0] - 0.004, lo[1], lo[2], hi[0] + 0.004, hi[1], hi[2]], paint(h, '#efebe2'))); return; }
      const c = OWN[key], { lo, hi } = p.m;
      if (key === 'pergola') { for (const x of [lo[0] + 0.1, hi[0] - 0.1]) for (const y of [lo[1] + 0.1, hi[1] - 0.1]) g.add(box([x - 0.07, y - 0.07, lo[2], x + 0.07, y + 0.07, hi[2]], paint(h, c))); for (let i = 0; i < 9; i++) { const x = lo[0] + 0.1 + i * (hi[0] - lo[0] - 0.2) / 8; g.add(box([x - 0.03, lo[1], hi[2] - 0.12, x + 0.03, hi[1], hi[2]], paint(h, c))); } return; }
      if (key.startsWith('hot_tub')) { g.add(box([lo[0], lo[1], lo[2], hi[0], hi[1], hi[2] - 0.08], paint(h, c)), box([lo[0] + 0.2, lo[1] + 0.2, hi[2] - 0.08, hi[0] - 0.2, hi[1] - 0.2, hi[2] - 0.03], paint(h, '#46c4d6'))); return; }
      const shape = !c && !h.clear && o.shape ? o.shape(p.m.model) : null;
      if (shape) { if (h.on) shape.traverse((n) => { if (n.material && n.material.emissive) { n.material = n.material.clone(); n.material.emissive.setHex(CHOSEN); } }); g.add(shape); } else for (const b of [[lo[0], lo[1], lo[2], hi[0], hi[1], hi[2]]]) g.add(box(b, paint(h, c || COLOUR.item)));
    }
    // Its trunk and its branches, as wide and as high as the tree of the game.
    function tree(g, h, key) {
      const s = VP.sizeOf(key), m = s.base || [0, 0], high = s.hi[2] - s.lo[2], r = Math.min(s.hi[0] - s.lo[0], s.hi[1] - s.lo[1]) / 2, trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.17, high * 0.6, 10), paint(h, '#7a5a3c'));
      trunk.position.set(m[0], s.lo[2] + high * 0.3, -m[1]); trunk.castShadow = !h.clear; g.add(trunk);
      const cx = (s.lo[0] + s.hi[0]) / 2, cy = (s.lo[1] + s.hi[1]) / 2;
      for (const [u, v, w, q] of [[0, 0, 0.72, 0.62], [0.42, 0.2, 0.58, 0.46], [-0.4, 0.28, 0.6, 0.45], [0.05, -0.44, 0.55, 0.45]]) {
        const n = new THREE.Mesh(new THREE.SphereGeometry(1, 12, 9), paint(h, q > 0.5 ? '#4f8f4a' : '#5f9f52', { roughness: 0.95 }));
        n.scale.set(r * q * 1.15, high * 0.24, r * q * 1.15); n.position.set(cx + u * r, s.lo[2] + high * w, -(cy + v * r)); n.castShadow = !h.clear; g.add(n);
      }
    }
    function palm(g, h, key) {
      const s = VP.sizeOf(key), high = s.hi[2], r = Math.min(s.hi[0] - s.lo[0], s.hi[1] - s.lo[1]) / 2, trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.2, high * 0.8, 10), paint(h, '#94846a'));
      trunk.position.set(0, high * 0.4, 0); trunk.castShadow = !h.clear; g.add(trunk);
      for (let i = 0; i < 9; i++) { const a = i * Math.PI * 2 / 9, n = leaf(g, h, i % 2 ? '#4f8f4a' : '#5f9f52', Math.cos(a) * r * 0.5, Math.sin(a) * r * 0.5, high * 0.84, r * 0.52, 0.2, 0.07); n.rotation.set(0, a, -0.35, 'YXZ'); }
    }
    function bush(g, h, key) {
      const s = VP.sizeOf(key), pot = key.startsWith('pot_') ? 0.45 : 0, rx = (s.hi[0] - s.lo[0]) / 2, ry = (s.hi[1] - s.lo[1]) / 2, cx = (s.hi[0] + s.lo[0]) / 2, cy = (s.hi[1] + s.lo[1]) / 2, tall = s.hi[2] - pot;
      if (pot) g.add(box([-0.24, -0.24, 0, 0.24, 0.24, pot], paint(h, '#c9c2b4')));
      for (const [u, v, w] of [[0, 0, 0.6], [0.4, 0.15, 0.4], [-0.35, 0.3, 0.45], [0, -0.4, 0.35]]) leaf(g, h, key === 'bougain' && w < 0.42 ? '#c0508f' : w > 0.5 ? '#4f8f4a' : '#5f9f52', cx + u * rx, cy + v * ry, pot + tall * w, rx * 0.55, ry * 0.55, tall * 0.38);
    }
    // Seen from outside, the walls of the storey that is edited step aside, as those of an apartment do.
    if (!o.walk && !o.all && k0 >= 0 && k0 < top) plan.walls.forEach((w, i) => {
      if (w[0] !== k0 || chosen.has('wall:' + i) || !outer(plan, w)) return;
      const [, dx, dy] = R.line(w), mid = [(w[1] + w[3]) / 2, (w[2] + w[4]) / 2];
      for (const [key, h] of made) if (key === 'wall:' + i || key.startsWith('open:' + i + ':')) if (!h.on) sides.push({ node: h.node, p: mid, out: [dy, -dx] });
    });
    if (!o.walk && plan.garage && k0 <= 0) plan.garage.bays.forEach((b, i) => pad('bay:' + i, 0x8fb4ff));
    for (const key of chosen) if (['pool', 'garage', 'drive', 'door', 'entry', 'room', 'kit'].includes(VP.kindOf(key)) && VP.get(plan, key)) pad(key, 0x46e1d7);
    function pad(key, colour) {
      const b = VP.box(plan, key), m = new THREE.Mesh(new THREE.PlaneGeometry(b.hx * 2, b.hy * 2), new THREE.MeshBasicMaterial({ color: chosen.has(key) ? 0x46e1d7 : colour, transparent: true, opacity: chosen.has(key) ? 0.35 : 0.14, depthWrite: false })), g = new THREE.Group();
      m.rotation.x = -Math.PI / 2; g.add(m); g.position.set(b.x, R.level(plan, Math.max(VP.storeyOf(plan, key), key === 'pool' ? -1 : -1)) + (key === 'pool' ? 0.36 : 0.03), -b.y); g.rotation.y = rad(b.a); const q = new THREE.Group(); q.add(g); group.add(q); pads.set(key, q);
      if (VP.kindOf(key) === 'bay') { g.userData.pick = { part: key }; hits.push(g); }
    }
    return { group, hits, stops: [], sides, lights, from: o.from || null, made, pads };
  }
  return { LOOK, build, outer };
});
