// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the plan of a villa. What the game says of it (check, text, pieces) is in js/villa-rules.js ; here is what the editor
// adds: the parts by a key, their boxes, the floors, openings that stay in their wall, holes in slabs, a floor more or less, advice.
// No DOM: the same file runs in the browser (window.VCLVillaPlan) and under Node.
//
// A plan holds rows, as in the game (core/vcl_villa_plan.luau). k: the floor, 0 the ground floor, -1 the garden. Metres, degrees.
//   walls [k, x1, y1, x2, y2, [[kind, s, width], ...]]   slabs [k, x0, y0, x1, y1, "f" or "r"]   stairs [k, x, y, yaw, side]
//   rails [k, x1, y1, x2, y2, long]   posts [k, x, y]   fences [kind, x1, y1, x2, y2]   items [key, x, y, yaw, k, up]
//   rooms [k, x, y, name]   pool { x, y, w, d }   garage { x, y, w, d, bays, gates, drive, kit, door }   entry [x, y]
// A key: "wall:3", "open:3:0" (the first opening of wall 3), "slab:1", "bay:0", "kit:repair", "drive", "door", "pool", "garage", "entry".
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./villa-rules.js'));
  else root.VCLVillaPlan = factory(root.VCLVillaRules);
})(typeof self !== 'undefined' ? self : this, function (R) {
  'use strict';
  const { abs, sin, cos, min, max, floor, hypot, PI } = Math, { H, T, RUN, STEP, MODELS: M, KINDS } = R;
  const rad = (d) => d * PI / 180, r2 = (v) => floor(v * 100 + 0.5) / 100, full = (a) => { const v = r2(((a % 360) + 360) % 360); return v >= 360 ? 0 : v; };
  const right = (yaw) => [cos(rad(yaw)), sin(rad(yaw))], fwd = (yaw) => [-sin(rad(yaw)), cos(rad(yaw))], clone = (v) => JSON.parse(JSON.stringify(v));
  const LISTS = { wall: 'walls', slab: 'slabs', stair: 'stairs', rail: 'rails', post: 'posts', fence: 'fences', item: 'items', room: 'rooms' };
  const KITS = ['repair', 'paint', 'custom'], KIT = { repair: 'Repair station', paint: 'Paint station', custom: 'Customization station' }, TOP = 4;

  // ---- names -------------------------------------------------------------------------------------------------------------------
  const OPENINGS = { dw: 'Door and window', dm: 'Window and door', ww: 'Two windows', sl: 'Tall windows', bay: 'Sliding doors', glass: 'Glass wall', gap: 'Open way', gate: 'Garage door' };
  const FENCES = { wood: 'Wooden fence', picket: 'Picket fence', bamboo: 'Bamboo screen', rail: 'Metal fence', hedge: 'Hedge', tall_hedge: 'Tall hedge', car_gate: 'Gate for cars', car_gate_low: 'Low gate for cars', foot_gate: 'Garden gate' };
  // A gate is one piece of its own length, in a row of the fences: { long, opens }, or null.
  const gateOf = (kind) => { const f = R.own(R.FENCES, kind) ? R.FENCES[kind] : null; return f && f[3] !== undefined ? { long: f[1], opens: f[4] ? 'swings' : 'slides' } : null; };
  // What can be put down, in the order of the panel. Only what the game builds: every key is one of its list.
  const GROUPS = [
    ['garden', 'Trees and plants', { tree: 'Big tree', mango: 'Small tree', palm: 'Royal palm', palm_bend: 'Coconut palm', palm_low: 'Low palm', bougain: 'Bougainvillea', agave: 'Agave', bird: 'Bird of paradise', pot_palm: 'Palm in a pot', pot_bird: 'Plant in a pot', planter: 'Planter' }],
    ['garden', 'Paths and ornaments', { path: 'Path stone', paving: 'Paved square', fountain: 'Fountain', birdbath: 'Bird bath', flamingo: 'Flamingo', gazebo: 'Gazebo', garden_swing: 'Garden seat', hoop: 'Basketball hoop' }],
    ['garden', 'Garden furniture', { lounger: 'Lounger', daybed: 'Daybed', parasol: 'Parasol', big_parasol: 'Large parasol', patio_table: 'Garden table', patio_chair: 'Garden armchair', patio_sofa: 'Garden sofa', patio_low: 'Low garden table', bench: 'Bench', bbq: 'Barbecue', firepit: 'Fire pit', pergola: 'Pergola', hot_tub: 'Hot tub', hot_tub_square: 'Square hot tub', mailbox: 'Mailbox', path_light: 'Path light', wall_light: 'Wall lamp', slats: 'Wooden cladding' }],
    ['house', 'Living room', { sofa: 'Sofa', corner_sofa: 'Corner sofa', armchair: 'Armchair', table_low: 'Coffee table', rug: 'Rug', rug_long: 'Long rug', rug_small: 'Small rug', console: 'Console', sideboard: 'Sideboard', shelves: 'Shelves', tv: 'Television', floor_lamp: 'Floor lamp', art: 'Picture', wide_art: 'Wide picture', lamp: 'Ceiling lamp' }],
    ['house', 'Kitchen and dining', { kitchen: 'Kitchen', cooker: 'Cooker', fridge: 'Fridge', table: 'Dining table', long_table: 'Long table', chair: 'Chair' }],
    ['house', 'Office', { desk: 'Desk', desk_chair: 'Office chair' }],
    ['house', 'Bedroom and bathroom', { bed: 'Double bed', bed_king: 'King-size bed', night: 'Bedside drawers', drawers: 'Chest of drawers', wardrobe: 'Wardrobe', bath: 'Bath', sink: 'Sink unit', toilet: 'Toilet' }],
  ].map(([where, name, list]) => ({ where, name, items: Object.keys(list).filter((k) => R.own(M, k)).map((k) => [k, list[k]]) }));
  const ITEMS = Object.assign({}, ...GROUPS.map((g) => Object.fromEntries(g.items)));
  // What a villa of the game may hold and the panel does not offer: named as the game names it.
  for (const k of Object.keys(M)) if (!ITEMS[k] && M[k].hung) ITEMS[k] = M[k].name.replace(/^(an?|the) /, '').replace(/^./, (c) => c.toUpperCase());
  // How high above its floor a new piece hangs, where the villas of the game hang theirs.
  const UP = { tv: 0.8, art: 1.6, wide_art: 1.9, lamp: 3.61, wall_light: 1.9, path_light: 0.1, slats: 1.5 };
  const ORDINAL = ['Ground', 'First', 'Second', 'Third', 'Fourth'];
  const floorName = (k) => (k < 0 ? 'Garden' : (ORDINAL[k] || 'Level ' + k) + ' floor'), inWords = (k) => (k < 0 ? 'the garden' : 'the ' + floorName(k).toLowerCase());

  // ---- floors ------------------------------------------------------------------------------------------------------------------
  // The highest floor one lives on ; the roof is laid on its walls, one above.
  const top = (plan) => max(0, ...plan.slabs.filter((s) => s[5] !== 'r').map((s) => s[0]), ...plan.walls.map((w) => w[0]));
  function storeys(plan) {
    const n = top(plan), out = [{ k: -1, name: 'Garden', z: 0, height: max(0.1, plan.raise) }];
    for (let k = 0; k <= n; k++) out.push({ k, name: floorName(k), z: R.level(plan, k), height: H });
    return out.concat({ k: n + 1, name: 'Roof', z: R.level(plan, n + 1), height: H, roof: true });
  }

  // ---- parts -------------------------------------------------------------------------------------------------------------------
  const split = (key) => key.split(':'), kindOf = (key) => split(key)[0];
  function get(plan, key) {
    const [k, i, j] = split(key), g = plan.garage;
    if (LISTS[k]) return (plan[LISTS[k]] || [])[i] || null;
    if (k === 'open') { const w = (plan.walls || [])[i]; return (w && w[5] && w[5][j]) || null; }
    if (k === 'bay') return (g && g.bays[i]) || null;
    if (k === 'kit') return (g && g.kit[i]) || null;
    if (k === 'drive' || k === 'door') return (g && g[k]) || null;
    return plan[k] || null;                                                      // pool, garage, entry
  }
  function put(plan, key, v) {
    const [k, i, j] = split(key);
    if (LISTS[k]) plan[LISTS[k]][i] = v; else if (k === 'open') plan.walls[i][5][j] = v; else if (k === 'bay') plan.garage.bays[i] = v;
    else if (k === 'kit') plan.garage.kit[i] = v; else if (k === 'drive' || k === 'door') plan.garage[k] = v; else plan[k] = v;
  }
  function storeyOf(plan, key) {
    const [k, i] = split(key), t = get(plan, key);
    if (k === 'open') return plan.walls[i][0];
    if (k === 'item') return t[4] === undefined ? -1 : t[4];
    if (k === 'fence' || k === 'pool' || k === 'entry') return -1;
    return LISTS[k] ? t[0] : 0;                                                  // the garage is on the ground floor
  }
  function keys(plan) {
    const out = [], g = plan.garage;
    for (const k of Object.keys(LISTS)) (plan[LISTS[k]] || []).forEach((v, i) => { out.push(k + ':' + i); if (k === 'wall') (v[5] || []).forEach((o, j) => out.push('open:' + i + ':' + j)); });
    if (plan.pool) out.push('pool');
    if (g) { out.push('garage'); g.bays.forEach((b, i) => out.push('bay:' + i)); for (const k of KITS) if (g.kit[k]) out.push('kit:' + k); out.push('drive', 'door'); }
    return out.concat('entry');
  }
  function nameOf(plan, key) {
    const [k, i] = split(key), t = get(plan, key);
    return k === 'item' ? ITEMS[t[0]] || t[0] : k === 'open' ? OPENINGS[t[0]] : k === 'fence' ? FENCES[t[0]] : k === 'slab' ? (t[5] === 'r' ? 'Roof slab' : 'Floor slab') : k === 'bay' ? 'Place ' + t.n : k === 'kit' ? KIT[i] : k === 'room' ? t[3] || 'Room'
      : { wall: 'Wall', stair: 'Stairs', rail: t[5] ? 'Metal railing' : 'Glass guard', post: 'Pillar', pool: 'Pool', garage: 'Garage', drive: 'Arrival', door: 'Door to the house', entry: 'Entrance from the street' }[k];
  }

  // ---- boxes: { x, y, hx, hy, a (degrees) } ----------------------------------------------------------------------------------------
  const corners = (b) => { const [rx, ry] = right(b.a), [fx, fy] = fwd(b.a); return [[1, 1], [-1, 1], [-1, -1], [1, -1]].map(([u, v]) => [b.x + u * b.hx * rx + v * b.hy * fx, b.y + u * b.hx * ry + v * b.hy * fy]); };
  const lineBox = (x1, y1, x2, y2, thick) => ({ x: (x1 + x2) / 2, y: (y1 + y2) / 2, hx: hypot(x2 - x1, y2 - y1) / 2, hy: thick / 2, a: Math.atan2(y2 - y1, x2 - x1) * 180 / PI });
  const model = (key) => (R.own(M, key) ? M[key] : null);
  // The size of a piece on the ground ; a tree counts with its branches.
  function sizeOf(key) {
    const m = model(key), all = [m].concat((m.also || []).map((k) => M[k]));
    if (m.bed) { const s = m.seen, hx = (s ? s[3] - s[2] : m.hi[0] - m.lo[0]) / 2, hy = (s ? s[1] - s[0] : m.hi[1] - m.lo[1]) / 2; return { lo: [-hx, -hy, 0], hi: [hx, hy, 0.04], base: null }; }        // it lies in the ground, its top seen
    if (m.pitch) return { lo: [m.lo[0], m.lo[2], m.lo[1]], hi: [m.hi[0], m.hi[2], m.hi[1]], base: null };        // laid on its side
    return { lo: [0, 1, 2].map((i) => min(...all.map((q) => q.lo[i]))), hi: [0, 1, 2].map((i) => max(...all.map((q) => q.hi[i]))), base: m.base || null };
  }
  function itemBox(it) {
    const s = sizeOf(it[0]), [rx, ry] = right(it[3] || 0), [fx, fy] = fwd(it[3] || 0), b = s.base || [0, 0], u = (s.lo[0] + s.hi[0]) / 2 - b[0], v = (s.lo[1] + s.hi[1]) / 2 - b[1];
    return { x: it[1] + rx * u + fx * v, y: it[2] + ry * u + fy * v, hx: max(0.05, (s.hi[0] - s.lo[0]) / 2), hy: max(0.05, (s.hi[1] - s.lo[1]) / 2), a: it[3] || 0 };
  }
  const isTree = (key) => /^(tree|mango|palm)/.test(key), isGreen = (key) => isTree(key) || /^(bougain|agave|bird|pot_|planter)/.test(key);
  // A flight of stairs on the plan: from its foot to the edge of the floor above.
  const stairBox = (s) => { const [fx, fy] = fwd(s[3]); return { x: s[1] + fx * RUN / 2, y: s[2] + fy * RUN / 2, hx: STEP.wide / 2, hy: RUN / 2, a: s[3] }; };
  function openingBox(w, o) {
    const [, dx, dy] = R.line(w), q = R.openings([0, 0, 0, 1, 0, [o]])[0], s = (q.a + q.b) / 2;
    return { x: w[1] + dx * s, y: w[2] + dy * s, hx: (q.b - q.a) / 2, hy: T / 2, a: Math.atan2(dy, dx) * 180 / PI };
  }
  const inGarage = (g, p) => ({ x: g.x + p.x, y: g.y + p.y });
  function box(plan, key) {
    const [k, i] = split(key), t = get(plan, key), g = plan.garage;
    if (!t) return null;
    if (k === 'wall') return lineBox(t[1], t[2], t[3], t[4], T);
    if (k === 'rail' || k === 'fence') return lineBox(t[1], t[2], t[3], t[4], 0.12);
    if (k === 'open') return openingBox(plan.walls[i], t);
    if (k === 'slab') return { x: (t[1] + t[3]) / 2, y: (t[2] + t[4]) / 2, hx: abs(t[3] - t[1]) / 2, hy: abs(t[4] - t[2]) / 2, a: 0 };
    if (k === 'stair') return stairBox(t);
    if (k === 'post') return { x: t[1], y: t[2], hx: 0.3, hy: 0.3, a: 0 };
    if (k === 'item') return itemBox(t);
    if (k === 'room') return { x: t[1], y: t[2], hx: 0.6, hy: 0.25, a: 0 };
    if (k === 'pool') return { x: t.x, y: t.y, hx: t.w / 2 + T / 2, hy: t.d / 2 + T / 2, a: 0 };
    if (k === 'garage') return { x: t.x, y: t.y + t.d / 2, hx: t.w / 2, hy: t.d / 2, a: 0 };
    if (k === 'entry') return { x: t[0], y: t[1], hx: 0.4, hy: 0.4, a: 0 };
    const p = inGarage(g, t);
    if (k === 'bay') return Object.assign(p, { hx: t.w / 2, hy: t.l / 2, a: t.yaw || 0 });
    if (k === 'drive') return Object.assign(p, { hx: 0.9, hy: 2.25, a: t.yaw || 0 });
    if (k === 'door') return Object.assign(p, { hx: 0.55, hy: 0.2, a: t.yaw || 0 });
    const [fx, fy] = fwd(t.yaw || 0);
    return { x: p.x + fx * 0.5, y: p.y + fy * 0.5, hx: 1.2, hy: 0.5, a: t.yaw || 0 };
  }

  // ---- openings in a wall ----------------------------------------------------------------------------------------------------------
  // The room an opening takes along its wall, from its middle: [before, after].
  const reach = (kind, wide) => { const k = KINDS[kind], h = (wide || k.w || 0) / 2; return [k.a || -h, k.b || h]; };
  const widthOf = (kind, wide) => { const [a, b] = reach(kind, wide); return r2(b - a); };
  // Beside an opening the game builds nothing, or plain wall: its smallest panel is 1.38 m, and it may go behind the plain ends of the
  // panels on both sides (r: of the opening before, l: of the one after). The same limits as in js/villa-rules.js (wall, plain).
  const PANEL = 1.38, SEAM = 0.03, SLACK = 0.012, OVER = -0.0125;
  const builds = (long, r, l) => long >= OVER && (long < SEAM || long + r + l >= PANEL - SLACK), least = (r, l) => max(0, PANEL - 0.006 - r - l);
  // The openings of a wall between its two ends, in their order. but: one that is left out.
  const spans = (w, but) => { const hi = R.line(w)[0] - T / 2; return [{ a: -T / 2, b: -T / 2, l: 0, r: 0 }].concat(R.openings(w).filter((q) => q.i !== but).sort((p, q) => p.a - q.a), { a: hi, b: hi, l: 0, r: 0 }); };
  // The stretches the game cannot build: [{ a, b }] along the wall.
  function gaps(w) {
    const q = spans(w), out = [];
    for (let i = 1; i < q.length; i++) if (!builds(q[i].a - q[i - 1].b, q[i - 1].r, q[i].l)) out.push({ a: q[i - 1].b, b: q[i].a });
    return out;
  }
  // The nearest place to `s` where it fits: whole in the wall, beside the others (but: the one that moves), and with nothing left on
  // either side that is too short for a panel. way: 1 or -1, only further that way than where `but` is. null: no place.
  function fit(w, kind, s, wide, but, way) {
    const [a, b] = reach(kind, wide), { l = 0, r = 0 } = KINDS[kind], here = way && w[5][but][1], can = [], flush = [];
    const q = spans(w, but);
    for (let i = 1, p = q[0]; i < q.length; i++) {
      const n = q[i], low = p.b - a, high = n.a - b, from = low + least(p.r, l), to = high - least(r, n.l);
      const add = (list, v) => { const at = r2(v); if (builds(at + a - p.b, p.r, l) && builds(n.a - at - b, r, n.l) && (!way || (at - here) * way > 0.004)) list.push(at); };
      if (low > high) add(flush, (low + high) / 2); else { add(flush, low); add(flush, high); add(can, from); add(can, to); if (from <= to) add(can, min(to, max(from, s))); }
      if (n.b > p.b) p = n;
    }
    const nearest = (list, to) => list.reduce((best, v) => (best === null || abs(v - to) < abs(best - to) ? v : best), null), best = nearest(flush.concat(can), s);
    // a sliver of wall beside it is no use: flush with the end, or with its neighbour
    const snug = best === null ? null : nearest(flush, best);
    return snug !== null && abs(snug - best) < 0.25 ? snug : best;
  }
  // How long the wall would have to be for it, the others staying where they are: { exact, from } (exactly this, or this and more).
  function wanted(w, kind, wide, but) {
    const [a, b] = reach(kind, wide), { l = 0, r = 0 } = KINDS[kind], last = spans(w, but).slice(0, -1).reduce((p, q) => (q.b > p.b ? q : p)), up = (v) => Math.ceil(v * 100 - 0.4) / 100, exact = last.b + b - a + T / 2;
    return { exact: up(exact), from: up(exact + min(least(last.r, l), least(r, 0))) };
  }
  // All the openings of a wall at places where it can be built, in the same order, moved as little as can be. null: there are none.
  function arrange(w) {
    const list = R.openings(w).sort((p, q) => p.a - q.a), end = R.line(w)[0] - T / 2, n = Math.ceil(end * 100) + 900, OFF = 450, sure = (v, r, l) => builds(v, r, l) && (v < 0.02 || v > SEAM);       // whole centimetres, from -4.50 m ; clear of the limit
    if (!list.length) return builds(end + T / 2, 0, 0) || end + T / 2 < 0.5 ? [] : null;
    let was = null;
    const back = [];
    list.forEach((q, i) => {
      const before = i ? list[i - 1] : { b: 0, s: 0, r: 0 }, a = q.a - q.s, b = i ? before.b - before.s : -T / 2, need = least(before.r, q.l), cost = new Float64Array(n).fill(Infinity), come = new Int32Array(n).fill(-1);
      let best = -1, seen = 0;                                                    // the best place of the one before, far enough
      for (let x = 0; x < n; x++) {
        const at = (x - OFF) / 100 + a - b;                                       // the one before: at most here
        if (!i) { if (sure(at, 0, q.l)) cost[x] = abs((x - OFF) / 100 - q.s); continue; }
        while (seen < n && (seen - OFF) / 100 <= at - need + 1e-9) { if (was[seen] < Infinity && (best < 0 || was[seen] < was[best])) best = seen; seen++; }
        let from = best;
        for (let y = floor(at * 100) + OFF - 3; y <= Math.ceil(at * 100) + OFF + 2; y++) if (y >= 0 && y < n && was[y] < Infinity && sure(at - (y - OFF) / 100, before.r, q.l) && (from < 0 || was[y] < was[from])) from = y;
        if (from >= 0) { cost[x] = was[from] + abs((x - OFF) / 100 - q.s); come[x] = from; }
      }
      was = cost; back.push(come);
    });
    const q = list[list.length - 1];
    let x = -1;
    for (let k = 0; k < n; k++) if (was[k] < Infinity && sure(end - (k - OFF) / 100 - (q.b - q.s), q.r, 0) && (x < 0 || was[k] < was[x])) x = k;
    if (x < 0) return null;
    const out = clone(w[5]);
    for (let i = list.length - 1; i >= 0; i--) { out[list[i].i][1] = r2((x - OFF) / 100); x = back[i][x]; }
    return out;
  }
  // The same wall between two other points: its openings stay where they are in the house, or go to the nearest places where it can be
  // built. null: it would be too short, alone or for them.
  function reshape(w, x1, y1, x2, y2) {
    const n = [w[0], x1, y1, x2, y2], [, ox, oy] = R.line(w), [len, dx, dy] = R.line(n);
    if (len < PANEL - SLACK) return null;
    if (!(w[5] || []).length) return n;
    n[5] = w[5].map((q) => { const c = clone(q); c[1] = r2((w[1] + ox * q[1] - x1) * dx + (w[2] + oy * q[1] - y1) * dy); return c; });
    if (gaps(n).length) n[5] = arrange(n);
    return n[5] && n;
  }

  // ---- slabs -------------------------------------------------------------------------------------------------------------------------
  // Takes a rectangle out of the slabs of a floor: each one it touches becomes up to four around it, cut the way that keeps the
  // most floor. What no panel covers goes: under 1.38 m wide, or under 4.16 m long.
  const covered = (q) => { const a = q[2] - q[0], b = q[3] - q[1]; return min(a, b) >= 1.37 && max(a, b) >= 4.145; };
  function cut(plan, k, x0, y0, x1, y1, kind) {
    const out = [];
    let hit = false;
    for (const s of plan.slabs) {
      const [f, a, b, c, d, t] = s, X0 = max(a, x0), X1 = min(c, x1), Y0 = max(b, y0), Y1 = min(d, y1);
      if (f !== k || (kind && t !== kind) || X1 - X0 < 0.06 || Y1 - Y0 < 0.06) { out.push(s); continue; }
      hit = true;
      const ways = [[[a, b, X0, d], [X1, b, c, d], [X0, b, X1, Y0], [X0, Y1, X1, d]], [[a, b, c, Y0], [a, Y1, c, d], [a, Y0, X0, Y1], [X1, Y0, c, Y1]]].map((w) => w.filter(covered)), area = (w) => w.reduce((n, q) => n + (q[2] - q[0]) * (q[3] - q[1]), 0);
      for (const q of area(ways[1]) > area(ways[0]) + 0.01 ? ways[1] : ways[0]) out.push([f, ...q.map(r2), t]);
    }
    if (hit) plan.slabs = out;
    return hit;
  }
  // The hole a flight needs in the floor above it: from where one's head would touch that floor to the last step.
  const HEAD = 2;
  function openAbove(plan, s) { const b = stairBox(s), [fx, fy] = fwd(s[3]), c = corners(Object.assign(b, { x: b.x + fx * HEAD / 2, y: b.y + fy * HEAD / 2, hy: b.hy - HEAD / 2 })), xs = c.map((p) => p[0]), ys = c.map((p) => p[1]); return cut(plan, s[0] + 1, min(...xs), min(...ys), max(...xs), max(...ys), 'f') && (guard(plan, s), true); }
  // The guards round that hole, on the sides where neither a wall nor a guard already stands: before the first step, and beside it.
  function guard(plan, s) {
    const k = s[0] + 1, [fx, fy] = fwd(s[3]), [rx, ry] = right(s[3]), half = STEP.wide / 2, at = (t, u) => [s[1] + fx * t + rx * u, s[2] + fy * t + ry * u];
    const near = (list, t, u, far) => list.some((w) => { const [x, y] = at(t, u), [a, b, c, d] = w.slice(1, 5), l = hypot(c - a, d - b) || 1, q = min(1, max(0, ((x - a) * (c - a) + (y - b) * (d - b)) / (l * l))); return w[0] === k && hypot(x - a - q * (c - a), y - b - q * (d - b)) < far; });
    let front = null;
    for (let t = HEAD + 0.3; t > HEAD - 2 && front === null; t -= 0.02) if (covers(plan, k, ...at(t, 0), 'f')) front = t;
    const sides = [-1, 1].map((e) => { for (let u = half - 0.1; u < half + 1.6; u += 0.02) { if (near(plan.walls, (HEAD + RUN) / 2, e * u, 0.12)) return { u: u - 0.02, wall: true }; if (covers(plan, k, ...at((HEAD + RUN) / 2, e * u), 'f')) return { u: u + 0.08 }; } return null; });
    const rail = (a, b) => { const m = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]; if (!near(plan.rails, m[0], m[1], 0.5) && plan.rails.length < R.LIMITS.rows) plan.rails.push([k, ...at(...a).map(r2), ...at(...b).map(r2)]); };
    if (front !== null) rail([front - 0.08, -(sides[0] ? sides[0].u : half)], [front - 0.08, sides[1] ? sides[1].u : half]);
    sides.forEach((q, i) => { if (q && !q.wall) rail([(front === null ? HEAD : front) - 0.08, (i ? 1 : -1) * q.u], [RUN - 0.05, (i ? 1 : -1) * q.u]); });
    // a hole wider than the flight: along the edge one arrives at too, beside the last step
    sides.forEach((q, i) => { const e = i ? 1 : -1; if (q && q.u - half > 0.6 && covers(plan, k, ...at(RUN + 0.08, e * (half + q.u) / 2), 'f') && !near(plan.rails, RUN + 0.08, e * (half + q.u) / 2, 0.15) && plan.rails.length < R.LIMITS.rows) plan.rails.push([k, ...at(RUN + 0.08, e * half).map(r2), ...at(RUN + 0.08, e * q.u).map(r2)]); });
  }
  const covers = (plan, k, x, y, kind) => plan.slabs.some((s) => s[0] === k && (!kind || s[5] === kind) && x >= s[1] - 0.01 && x <= s[3] + 0.01 && y >= s[2] - 0.01 && y <= s[4] + 0.01);
  // Where a flight arrives, one step past its last one.
  const landing = (s) => { const [fx, fy] = fwd(s[3]); return [s[1] + fx * (RUN + 0.4), s[2] + fy * (RUN + 0.4)]; };
  // The same flight, a little back or forth when the floor left at its top would be too narrow for any panel.
  function stairsAt(plan, s) {
    if (!covers(plan, s[0] + 1, ...landing(s), 'f')) return s;
    const [fx, fy] = fwd(s[3]);
    for (let i = 0; i <= 20; i++) for (const d of i ? [-i / 20, i / 20] : [0]) {
      const t = [s[0], r2(s[1] + fx * d), r2(s[2] + fy * d), s[3], ...s.slice(4)], p = { ...plan, slabs: plan.slabs.slice(), rails: plan.rails.slice() };
      openAbove(p, t);
      if (covers(p, t[0] + 1, ...landing(t), 'f')) return t;
    }
    return s;
  }
  const closed = (plan, s) => { const [fx, fy] = fwd(s[3]); return [0.45, 0.6, 0.8, 0.95].some((t) => covers(plan, s[0] + 1, s[1] + fx * RUN * t, s[2] + fy * RUN * t, 'f')); };

  // One floor more: a copy of floor n (the top one when it is not said) over it: walls, slabs, guards, and what stands on it when
  // `furnished`. What is higher goes up, `flights` lead from the new floor to the next, or to the new one when it is on top.
  function addFloor(plan, flights, from, furnished) {
    const last = top(plan), n = from === undefined ? last : from, up = n + 1;
    if (last + 1 > TOP - 1 || n < 0 || n > last) return false;
    if (n < last) for (const k of ['walls', 'rails', 'rooms', 'posts', 'faces', 'stairs', 'slabs', 'items']) for (const r of plan[k] || []) { const i = k === 'items' ? 4 : 0; if (r[i] > n) r[i]++; }
    const copy = (list) => list.filter((r) => r[0] === n).map((r) => { const c = clone(r); c[0] = up; return c; }), roofs = plan.slabs.filter((s) => s[5] === 'r' && s[0] === up);
    const below = copy(plan.slabs.filter((s) => s[5] !== 'r'));
    // over a ground floor alone: the new floor is as wide as the roof was, not as the terrace
    const floor_ = n === 0 && n === last && roofs.length ? roofs.map((s) => { const c = clone(s); c[5] = 'f'; return c; }) : below;
    if (n === last) for (const s of plan.slabs) if (s[5] === 'r' && s[0] >= up) s[0]++;
    plan.slabs = plan.slabs.concat(floor_);
    plan.walls = plan.walls.concat(copy(plan.walls).map((w) => { if (w[5]) { w[5] = w[5].filter((o) => o[0] !== 'gate'); if (!w[5].length) w.length = 5; } return w; }));
    // a door that would open on nothing becomes a window, where one fits
    for (let i = 0; i < plan.walls.length; i++) {
      const w = plan.walls[i];
      if (w[0] !== up || !w[5]) continue;
      const [, dx, dy] = R.line(w);
      for (let j = w[5].length - 1; j >= 0; j--) {
        const o = w[5][j];
        if (!['dw', 'dm', 'bay', 'gap'].includes(o[0])) continue;
        const b = openingBox(w, o), out = [1, -1].some((s) => !covers(plan, up, b.x - dy * 0.9 * s, b.y + dx * 0.9 * s, 'f'));
        if (!out) continue;
        const at = fit(w, 'ww', o[1], undefined, j);
        if (at === null) w[5].splice(j, 1); else w[5][j] = ['ww', at];
      }
      if (!w[5].length) w.length = 5;
    }
    plan.rails = plan.rails.concat(copy(plan.rails)); plan.faces = (plan.faces || []).concat(copy(plan.faces || []));
    if (furnished) { plan.items = plan.items.concat(plan.items.filter((i) => i[4] === n).map((i) => { const c = clone(i); c[4] = up; return c; })); plan.posts = plan.posts.concat(copy(plan.posts)); }
    for (const f of flights || []) { const s = clone(f); s[0] = n === last ? n : up; plan.stairs.push(s); openAbove(plan, s); }
    // the stairs that already led up arrive on the new floor now: it opens for them
    plan.stairs.forEach((s, i) => { if (s[0] === n && !(flights || []).some((f) => f[1] === s[1] && f[2] === s[2])) { if (n === last) plan.stairs[i] = s = stairsAt(plan, s); openAbove(plan, s); } });
    return true;
  }
  // The same with the stairs that work: over those of the floor below, or beside them, whichever one can really walk up. A new plan.
  function stacked(plan, from, furnished) {
    const n = from === undefined ? top(plan) : from, mid = n < top(plan), under = !mid && plan.stairs.some((s) => s[0] === n) ? [] : plan.stairs.filter((s) => s[0] === (mid ? n : n - 1)), tries = [[]];
    for (const s of under) for (const k of [0, 3.1, -3.1]) for (const back of [0, 1]) { const [rx, ry] = right(s[3]), [fx, fy] = fwd(s[3]), l = back ? RUN + 0.3 : 0; tries.push([[n, r2(s[1] + rx * k + fx * l), r2(s[2] + ry * k + fy * l), back ? full(s[3] + 180) : s[3], s[4] || 0]]); }
    let best = null, least = 0;
    for (const flights of tries) {
      const p = clone(plan);
      if (!addFloor(p, flights, n, furnished)) return null;
      const c = R.check(p);
      if (!flights.length) { best = p; least = c.list.length; continue; }                       // no stairs, rather than some that lead nowhere
      if (c.list.length <= least && !advice(p, c).length) return p;
    }
    return best;
  }
  // The top floor goes, with everything on it and the stairs that led there ; the roof comes down on the one below.
  // Another one than the top: what is over it comes down a floor, and opens for the stairs that arrive there now.
  function removeFloor(plan, which) {
    const n = top(plan);
    if (n < 1 || which === 0) return false;
    if (which !== undefined && which < n) {
      for (const k of ['walls', 'rails', 'rooms', 'posts', 'faces', 'stairs', 'slabs', 'items']) { const i = k === 'items' ? 4 : 0; plan[k] = (plan[k] || []).filter((r) => r[i] !== which); for (const r of plan[k]) if (r[i] > which) r[i]--; }
      for (const s of plan.stairs) if (s[0] === which - 1) openAbove(plan, s);
      return true;
    }
    for (const k of ['walls', 'rails', 'rooms', 'posts', 'faces']) plan[k] = (plan[k] || []).filter((r) => r[0] < n);
    // the stairs that led up there went over an open well: a guard at its edge
    for (const s of plan.stairs) if (s[0] === n - 1) {
      const [fx, fy] = fwd(s[3]), [rx, ry] = right(s[3]), on = (t) => covers(plan, n - 1, s[1] + fx * t, s[2] + fy * t, 'f');
      let t = 0;
      while (t < RUN && on(t)) t += 0.05;
      if (t > 0 && t < RUN) { const x = s[1] + fx * (t - 0.1), y = s[2] + fy * (t - 0.1), h = STEP.wide / 2; plan.rails.push([n - 1, r2(x - rx * h), r2(y - ry * h), r2(x + rx * h), r2(y + ry * h)]); }
    }
    plan.items = plan.items.filter((i) => i[4] < n); plan.stairs = plan.stairs.filter((s) => s[0] < n - 1); plan.posts = plan.posts.filter((p) => p[0] < n - 1);
    const roof = plan.slabs.filter((s) => s[5] === 'r' && s[0] === n + 1).map((s) => { const c = clone(s); c[0] = n; return c; });
    plan.slabs = plan.slabs.filter((s) => s[0] < n || (s[0] === n && s[5] === 'r')).concat(roof);
    return true;
  }

  // ---- paint: `faces`, each one along a stretch of wall without a door or a window. In the page it belongs to that wall -----------------
  const PAINT = { white: 'White', sand: 'Sand', terracotta: 'Terracotta' };
  // The wall a painted stretch lies on, and where on it, from its start: { i, a, b, back }, or null.
  function under(plan, f) {
    let best = null, most = 0.5;
    plan.walls.forEach((w, i) => {
      if (w[0] !== f[0]) return;
      const [len, dx, dy] = R.line(w), at = (x, y) => [(x - w[1]) * dx + (y - w[2]) * dy, (y - w[2]) * dx - (x - w[1]) * dy], [s, n] = at(f[1], f[2]), [t, m] = at(f[3], f[4]);
      if (abs(n) > 0.05 || abs(m) > 0.05) return;
      const long = min(max(s, t), len + T) - max(min(s, t), -T), share = long / max(0.01, abs(t - s));
      if (share > most) { most = share; best = { i, a: s, b: t, back: t < s }; }
    });
    return best;
  }
  // What is really open: a panel with a door or windows has plain concrete at its two ends.
  const holes = (w) => R.openings(w).map((q) => [q.a + q.l, q.b - q.r]).sort((p, q) => p[0] - q[0]);
  const closedAt = (w, a, b) => holes(w).some((q) => min(b, q[1]) - max(a, q[0]) > 0.05);
  // Alone: nothing painted right under it, so it stops at its own floor.
  const alone = (plan, f) => f[0] > 0 && !plan.faces.some((q) => q !== f && q[0] === f[0] - 1 && q[5] !== 'concrete' && hypot(q[1] - f[1], q[2] - f[2]) < 0.6 && hypot(q[3] - f[3], q[4] - f[4]) < 0.6);
  // Paint goes with its wall: moved or stretched as it was, gone with it, or when a door or a window takes its place.
  function repaint(plan, before) {
    if (!(plan.faces || []).length || JSON.stringify(plan.walls) === JSON.stringify(before.walls)) return;
    const same = plan.walls.length === before.walls.length;
    plan.faces = plan.faces.filter((f) => {
      const was = same && under(before, f), w = was && plan.walls[was.i];
      if (w && JSON.stringify(w.slice(0, 5)) !== JSON.stringify(before.walls[was.i].slice(0, 5))) {
        const old = R.line(before.walls[was.i])[0], [len, dx, dy] = R.line(w), to = (s) => (abs(s - old) < 0.4 ? len + s - old : s), at = (s) => [r2(w[1] + dx * s), r2(w[2] + dy * s)];
        [f[1], f[2]] = at(to(was.a)); [f[3], f[4]] = at(to(was.b)); f[0] = w[0];
      }
      const now = under(plan, f);
      return !!now && !closedAt(plan.walls[now.i], min(now.a, now.b), max(now.a, now.b));
    });
  }
  const paintOf = (plan, i) => (plan.faces || []).filter((f) => { const u = under(plan, f); return u && u.i === i && f[5] !== 'concrete'; });
  // Paints the outside of a wall wherever a sheet fits whole. colour '': bare concrete. false: no stretch is long enough.
  function paint(plan, i, colour) {
    const w = plan.walls[i], [len, dx, dy] = R.line(w), own_ = new Set(paintOf(plan, i)), rest = (plan.faces || []).filter((f) => !own_.has(f)), out = [], at = (s) => [r2(w[1] + dx * s), r2(w[2] + dy * s)];
    if (colour) {
      // up to the corner, over the end of the wall that starts there
      const corner = plan.walls.some((q, j) => j !== i && q[0] === w[0] && [[q[1], q[2]], [q[3], q[4]]].some(([x, y]) => hypot(x - w[3], y - w[4]) < 0.25));
      let from = -T / 2;
      for (const [a, b] of holes(w).map(([p, q]) => [p - 0.15, q + 0.15]).concat([[corner ? len + T / 2 : len - T / 2, 0]])) { if (a - from >= 2.95) out.push([w[0], ...at(from), ...at(a), colour]); from = max(from, b); }
      if (!out.length) return false;
    }
    plan.faces = rest.concat(out);
    for (const f of out) if (alone(plan, f)) f.push(true);
    for (const f of rest) if (f[0] === w[0] + 1) { f.length = 6; if (alone(plan, f)) f.push(true); }
    return true;
  }

  // The wall looks outside when nothing of its floor stands before its right side.
  function outer(plan, w) {
    const [len, dx, dy] = R.line(w), x = (w[1] + w[3]) / 2 + dy * 0.3, y = (w[2] + w[4]) / 2 - dx * 0.3;
    return !plan.walls.some((v) => {
      if (v === w || v[0] !== w[0]) return false;
      const ex = v[3] - v[1], ey = v[4] - v[2], k = dy * ey + dx * ex;                         // the ray goes along (dy, -dx)
      if (abs(k) < 1e-9) return false;
      const t = ((v[1] - x) * ey - (v[2] - y) * ex) / k, u = ((v[1] - x) * -dx - (v[2] - y) * dy) / k;
      return t > 0 && u >= 0 && u <= 1;
    }) && len > 0;
  }
  // Every outside wall at once. The number of walls that could be painted.
  function paintAll(plan, colour) { let n = 0; plan.walls.forEach((w, i) => { if (outer(plan, w) && paint(plan, i, colour)) n++; }); return n; }
  // As many windows of one kind as a wall holds between what one goes through (doors, open ways, garage doors), evenly. The number.
  function windows(plan, i, kind) {
    const w = plan.walls[i], keep = (w[5] || []).filter((q) => ['dw', 'dm', 'bay', 'gap', 'gate'].includes(q[0])), wide = widthOf(kind), [a] = reach(kind), len = R.line(w)[0], next = w.slice(0, 5).concat([keep.map((q) => q.slice())]);
    const taken = R.openings(next).map((q) => [q.a, q.b]).concat([[len - T / 2, 99]]);
    // evenly ; where that leaves a stretch no panel is short enough for, moved a little, or one less
    for (let less = 0; ; less++) {
      let from = -T / 2, n = 0;
      next[5] = keep.map((q) => q.slice());
      for (const [p, q] of taken) { const k = max(0, floor((p - from + 0.006) / wide) - less), gap = (p - from - k * wide) / (k + 1); for (let j = 0; j < k; j++) { next[5].push([kind, r2(from + gap + j * (wide + gap) - a)]); n++; } from = max(from, q); }
      if (!n) return 0;
      const put_ = gaps(next).length ? arrange(next) : next[5];
      if (!put_) continue;
      next[5] = put_; plan.walls[i] = next;
      return n;
    }
  }

  // ---- a terrace or a balcony: its slab, a guard on every open side, pillars under its free corners --------------------------------------
  function terrace(plan, k, x0, y0, x1, y1) {
    plan.slabs.push([k, x0, y0, x1, y1, 'f']);
    if (k < 1) return;                                                          // so low that nobody falls
    const house = (x, y) => plan.slabs.some((s, i) => i < plan.slabs.length - 1 && s[0] === k && s[5] === 'f' && x > s[1] - 0.05 && x < s[3] + 0.05 && y > s[2] - 0.05 && y < s[4] + 0.05);
    const wall = (x, y) => plan.walls.some((w) => { if (w[0] !== k) return false; const [len, dx, dy] = R.line(w), t = (x - w[1]) * dx + (y - w[2]) * dy, n = (x - w[1]) * -dy + (y - w[2]) * dx; return t > -0.2 && t < len + 0.2 && abs(n) < 0.4; });
    const In = 0.08;
    for (const [ax, ay, bx, by, nx, ny] of [[x0, y0, x1, y0, 0, -1], [x1, y0, x1, y1, 1, 0], [x1, y1, x0, y1, 0, 1], [x0, y1, x0, y0, -1, 0]]) {
      const len = hypot(bx - ax, by - ay), dx = (bx - ax) / len, dy = (by - ay) / len, at = (s, out) => [ax + dx * s + nx * out, ay + dy * s + ny * out];
      let from = null;
      for (let s = 0.05; s < len + 0.15; s += 0.1) {
        const open_ = s < len && !house(...at(s, 0.15)) && !wall(...at(s, 0));
        if (open_ && from === null) from = s <= 0.06 ? In : s;
        if (!open_ && from !== null) { const to = s >= len ? len - In : s - 0.1; if (to - from >= 0.45 && plan.rails.length < R.LIMITS.rows) plan.rails.push([k, ...at(from, -In).map(r2), ...at(to, -In).map(r2)]); from = null; }
      }
    }
    // a pillar where the corner hangs over the garden or the terrace below, not over a room
    for (const [x, y] of [[x0 + 0.35, y0 + 0.35], [x1 - 0.35, y0 + 0.35], [x1 - 0.35, y1 - 0.35], [x0 + 0.35, y1 - 0.35]]) {
      const near = plan.walls.some((w) => { if (w[0] !== k - 1) return false; const b = lineBox(w[1], w[2], w[3], w[4], T), [rx, ry] = right(b.a); return abs((x - b.x) * rx + (y - b.y) * ry) < b.hx + 1.2 && abs((x - b.x) * -ry + (y - b.y) * rx) < 1.2; }), roomed = indoors(plan, k - 1, x, y);
      if (!near && !roomed && (k === 1 || covers(plan, k - 1, x, y, 'f'))) plan.posts.push([k - 1, r2(x), r2(y)]);
    }
  }
  // Between walls on its four sides?
  const indoors = (plan, k, x, y) => [[1, 0], [-1, 0], [0, 1], [0, -1]].every(([dx, dy]) => plan.walls.some((w) => { if (w[0] !== k) return false; const ex = w[3] - w[1], ey = w[4] - w[2], q = dx * ey - dy * ex; if (abs(q) < 1e-9) return false; const t = ((w[1] - x) * ey - (w[2] - y) * ex) / q, u = ((w[1] - x) * dy - (w[2] - y) * dx) / q; return t > 0 && u >= -0.02 && u <= 1.02; }));

  // ---- a gate: in the fence that is clicked, which is cut for it ; else alone in the garden ------------------------------------------------
  function putGate(plan, kind, x, y, yaw) {
    const g = gateOf(kind), long = g.long, i = plan.fences.findIndex((f) => { if (gateOf(f[0])) return false; const [len, dx, dy] = R.line([0].concat(f.slice(1))), s = (x - f[1]) * dx + (y - f[2]) * dy, n = (x - f[1]) * -dy + (y - f[2]) * dx; return s > 0 && s < len && abs(n) < 0.8; });
    if (i < 0) { const [dx, dy] = right(yaw || 0); plan.fences.push([kind, r2(x - dx * long / 2), r2(y - dy * long / 2), r2(x + dx * long / 2), r2(y + dy * long / 2)]); return plan.fences.length - 1; }
    const f = plan.fences[i], [len, dx, dy] = R.line([0].concat(f.slice(1))), at = (s) => [r2(f[1] + dx * s), r2(f[2] + dy * s)];
    if (len < long) return null;
    let a = max(0, min(len - long, (x - f[1]) * dx + (y - f[2]) * dy - long / 2));
    if (a < 1) a = 0; else if (len - long - a < 1) a = len - long;                                    // no stub of a fence beside it
    plan.fences.splice(i, 1, ...(a > 0 ? [[f[0], f[1], f[2], ...at(a)]] : []), ...(len - long - a > 0.05 ? [[f[0], ...at(a + long), f[3], f[4]]] : []));
    plan.fences.push([kind, ...at(a), ...at(a + long)]);
    return plan.fences.length - 1;
  }

  // ---- a garage: for one, two or three cars, its walls, doors, floor and roof ------------------------------------------------------------------
  const GARAGES = {
    1: { wide: 6.403, doors: [2.348], bays: [[-0.7, 2.6]], x: 3.044, w: 6.4 },
    2: { wide: 7.796, doors: [3.73], bays: [[-1.3, 2.6], [1.3, 2.6]], x: 3.741, w: 7.79 },
    3: { wide: 11.413, doors: [2.348, 8.751], bays: [[-3, 2.6], [1.9, 2.6], [4.5, 2.4]], x: 5.55, w: 11.41 },
  }, DEEP = 7.946;
  // x, y: the middle of its front. Attached or not: a wall of the house already there is not built twice.
  function garage(plan, cars, x, y) {
    const g = GARAGES[cars], x0 = r2(x - g.wide / 2), x1 = r2(x0 + g.wide), y0 = r2(y), y1 = r2(y0 + DEEP), stands = (a, b, c, d) => plan.walls.some((w) => { if (w[0] !== 0) return false; const q = lineBox(w[1], w[2], w[3], w[4], T), [rx, ry] = right(q.a); return [[a, b], [c, d]].every(([px, py]) => abs((px - q.x) * rx + (py - q.y) * ry) < q.hx + 0.25 && abs((px - q.x) * -ry + (py - q.y) * rx) < 0.2); });
    plan.walls.push([0, x0, y0, x1, y0, g.doors.map((s) => ['gate', s])]);
    for (const [a, b, c, d] of [[x1, y0, x1, y1], [x1, y1, x0, y1], [x0, y1, x0, y0]]) if (!stands(a, b, c, d)) plan.walls.push([0, a, b, c, d]);
    plan.slabs.push([0, r2(x0 - 0.15), r2(y0 - 0.18), r2(x1 + 0.15), r2(y1 + 0.17), 'f']);
    if (!covers(plan, 1, x, y0 + 4)) plan.slabs.push([1, r2(x0 - 0.15), r2(y0 - 0.18), r2(x1 + 0.15), r2(y1 + 0.17), 'r']);
    const gx = r2(x0 + g.x);
    plan.garage = { x: gx, y: r2(y0 + T / 2), w: g.w, d: 7.63, bays: g.bays.map(([bx, w], i) => ({ n: i + 1, x: bx, y: 4.4, yaw: 0, w, l: 5.2, t: 'standard' })), gates: g.doors.map((s) => ({ x: r2(x0 + s - gx), w: 5.01 })), drive: { x: g.bays[0][0], y: 2.6, yaw: 0 }, door: { x: r2(-g.w / 2), y: 5.35, yaw: 270 }, kit: {} };
  }

  // ---- fewer objects for the same house: slabs that make one rectangle, walls, guards and fences that go on in a line -----------------------
  // Each step is kept only when the game needs no more pieces than before and finds nothing new to say. The number of pieces spared.
  function tidy(plan) {
    const first = R.check(plan), said = first.list.length, total = () => R.parts(plan).length;
    let now = total(), spared = 0;
    const trial = (list, i, j, row) => {
      const was = plan[list];
      plan[list] = was.filter((q, n) => n !== j).map((q) => (q === was[i] ? row : q));
      const n = total();
      if (n <= now && R.check(plan).list.length <= said) { spared += now - n; now = n; return true; }
      plan[list] = was;
      return false;
    };
    const same = (a, b) => abs(a - b) < 0.02, NAMES = { slabs: 1, walls: 1, rails: 1, fences: 1 };
    for (const list of Object.keys(NAMES)) for (let again = true; again;) {
      again = false;
      const rows = plan[list];
      for (let i = 0; i < rows.length && !again; i++) for (let j = 0; j < rows.length && !again; j++) {
        const a = rows[i], b = rows[j];
        if (i === j || a[0] !== b[0]) continue;
        if (list === 'slabs') {
          if (a[5] !== b[5]) continue;
          if ((same(a[1], b[1]) && same(a[3], b[3]) && b[2] <= a[4] + 0.02 && b[2] >= a[2]) || (same(a[2], b[2]) && same(a[4], b[4]) && b[1] <= a[3] + 0.02 && b[1] >= a[1])) again = trial(list, i, j, [a[0], min(a[1], b[1]), min(a[2], b[2]), max(a[3], b[3]), max(a[4], b[4]), a[5]]);
        } else {
          const A = list === 'fences' ? [0].concat(a.slice(1)) : a, B_ = list === 'fences' ? [0].concat(b.slice(1)) : b, [la, dx, dy] = R.line(A), [, ex, ey] = R.line(B_);
          if (!same(a[3], b[1]) || !same(a[4], b[2]) || abs(dx - ex) > 0.002 || abs(dy - ey) > 0.002 || (list === 'fences' && gateOf(a[0])) || (list === 'rails' && !!a[5] !== !!b[5])) continue;
          const row = [a[0], a[1], a[2], b[3], b[4]];
          if (list === 'walls') { const o = (a[5] || []).concat((b[5] || []).map((q) => [q[0], r2(q[1] + la)].concat(q.slice(2)))); if (o.length) row.push(o); } else if (a[5]) row.push(a[5]);
          again = trial(list, i, j, row);
        }
      }
    }
    return spared;
  }

  // ---- after a change ----------------------------------------------------------------------------------------------------------------
  // The doors of the garage are those of the walls on its front: when one moves, the way in moves with it.
  function follow(plan, before) {
    if (before) repaint(plan, before);
    const g = plan.garage;
    if (!g) return;
    const gates = [];
    for (const w of plan.walls) for (const q of R.openings(w)) {
      if (q.kind !== 'gate' || w[0] !== 0) continue;
      const [, dx, dy] = R.line(w), x = w[1] + dx * q.s, y = w[2] + dy * q.s;
      if (abs(dy) < 0.02 && abs(y + T / 2 - g.y) < 0.4 && abs(x - g.x) < g.w / 2 + 0.5) gates.push({ x: r2(x - g.x), w: q.w });
    }
    if (gates.length) g.gates = gates.sort((a, b) => a.x - b.x);
  }
  // The text of a plan. A ready-made villa nobody changed keeps its short text ; any other says everything itself, so that a later
  // version of the ready-made one never changes it.
  function text(plan) {
    const same = R.presets().find((id) => { const p = R.get(id); return R.SECTIONS.every((k) => R.WRITE[k](p) === R.WRITE[k](plan)); });
    return R.encode(Object.assign({}, plan, { id: same || 'custom', garage: plan.garage }));
  }
  // The plan as its text gives it back (whole centimetres), or null: more than a text can say.
  function settled(plan) { const p = R.decode(text(plan)); return p ? whole(p) : null; }
  function whole(p) { const q = clone(p); for (const k of Object.values(LISTS).concat('faces')) q[k] = q[k] || []; q.entry = q.entry || [0, 0.5]; if (q.garage) q.garage.kit = q.garage.kit || {}; return q; }
  const decode = (t) => { const p = R.decode(t); return p ? whole(p) : null; };

  // ---- advice: what the game would build, and a player would regret ----------------------------------------------------------------------
  // c: what R.check(plan) gave. { code, text, src?, fix? } ; fix: what the page can do about it.
  function advice(plan, c) {
    const out = [], n = top(plan), say = (code, text_, more) => out.push(Object.assign({ code, text: text_ }, more));
    plan.stairs.forEach((s, i) => {
      const [x, y] = landing(s), src = 'stair:' + i;
      if (!covers(plan, s[0] + 1, x, y, 'f')) say('stairs_nowhere', 'The stairs on ' + inWords(s[0]) + ' lead nowhere: there is no floor at their top.', { src });
      else if (closed(plan, s)) say('stairs_closed', 'The floor above closes the stairs of ' + inWords(s[0]) + '.', { src, fix: 'open_above' });
    });
    for (let k = 1; k <= n; k++) {
      if (!plan.slabs.some((s) => s[0] === k && s[5] === 'f')) { say('no_floor', 'There is no floor to stand on for ' + inWords(k) + '.', { k }); continue; }
      const slot = floor(R.level(plan, k) / 0.15 + 0.5);
      let there = false;
      for (const been of c.been.values()) if (been.has(slot) || been.has(slot - 1) || been.has(slot + 1)) { there = true; break; }
      if (!there) say('no_way_up', plan.stairs.some((s) => s[0] === k - 1) ? 'Nobody can walk up to ' + inWords(k) + '.' : 'There is no way up to ' + inWords(k) + ': it needs stairs.', { k });
    }
    return out;
  }
  const PARTS = [['Floors and roof', /^(floor|roof)$/], ['Walls, doors and glass', /^(wall|window|door|leaf)$/], ['Stairs', /^stairs$/], ['Guards', /^rail$/], ['Fences, gates and drive', /^(fence|drive|gate)$/], ['Pool', /^(pool|water)$/], ['Trees and tall things', /^(item|lamp|cladding)$/]];
  // What is seen from one place only stands while the player is there: the garden, or the fullest storey with its lamps, counts.
  function count(parts) {
    const always = parts.filter((p) => p.storey === undefined), by = [];
    for (const p of parts) if (p.storey !== undefined) { const k = R.zoneOf(p.storey) + 1; by[k] = (by[k] || 0) + 1; }
    return { total: R.atOnce(parts), most: R.MOST, parts: PARTS.map(([name, re]) => [name, always.filter((p) => re.test(p.kind)).length]).concat(by.map((n, k) => [k ? 'Furniture, ' + floorName(k - 1).toLowerCase() : 'Garden, low things', n]).filter(Boolean)).filter((p) => p[1]) };
  }

  return { preset: R.get, facts: R.facts, H, T, RUN, gateOf, putGate, outer, paintAll, windows, terrace, garage, GARAGES, DEEP, tidy, LISTS, KITS, KIT, OPENINGS, FENCES, GROUPS, ITEMS, UP, TOP, rad, r2, full, right, fwd, clone, top, storeys, floorName, inWords, kindOf, split, get, put, storeyOf, keys, nameOf, corners, lineBox, sizeOf, itemBox, isTree, isGreen, stairBox, openingBox, box,
    reach, widthOf, PANEL, fit, gaps, wanted, arrange, reshape, indoors, covered, guard, cut, openAbove, stairsAt, covers, landing, closed, addFloor, stacked, removeFloor, follow, repaint, under, paint, paintOf, PAINT, text, settled, decode, whole, advice, count, level: R.level, check: R.check, MOST: R.MOST, LIMITS: R.LIMITS, POOL_TEXT: R.POOL_TEXT };
});
