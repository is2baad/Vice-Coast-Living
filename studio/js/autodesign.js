// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Auto Design: whole homes proposed from a short request (size, bedrooms, bathrooms, kitchen, style, budget,
// density). Geometry and rules only: no artificial intelligence, no network, no Math.random. The same request with the
// same seed always gives the same homes.
//
//   generate(request)               -> { ok, problem, notes, proposals: [...], rejected: [{ title, reason }] }
//   regenerate(proposal, change)    -> the same, with another seed; change.lock: names of rooms kept as they are,
//                                      'layout' (partitions kept), 'finish' (materials kept)
//   compare(proposals)              -> area per room, objects, cost and longest walk side by side
//   check(project, request)         -> what is wrong with a home, by the Studio's own checks
//
// How a home is made: 1. every layout family (bedrooms at the back, on one side, in two wings, around a hall, studio) is
// tried over a grid of sizes and scored; 2. the best ones, as different as possible, are furnished: each room holds
// groups of furniture (the ready-made sets of P.Sets, or groups built from the real boxes of the catalogue) that are
// slid along the walls until everything fits with room to use it, then windows go where nothing tall stands and doors where
// they can turn; 3. the finished project goes through P.check,
// P.wallCheck, P.audit, P.walk, P.weight and the budget. What fails is repaired (extras are taken out) or dropped, with
// the reason in `rejected`. Offline rules: a proposal has not been seen in the game.
//
// Axes: x to the right, y forward from the entrance wall, the entrance at the origin. A piece at angle 0 has its back to +y.
// No DOM here: the same file runs in the browser (VCLStudio.autodesign, also VCLAutodesign) and under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'), root);
  else { root.VCLAutodesign = factory(root.VCLProject, root); root.VCLStudio = Object.assign(root.VCLStudio || {}, { autodesign: root.VCLAutodesign }); }
})(typeof self !== 'undefined' ? self : globalThis, function (P, root) {
  'use strict';

  const r2 = P.r2, EPS = 1e-6;
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const sum = (list, f) => list.reduce((t, v) => t + f(v), 0);

  // ---- the request ------------------------------------------------------------------------------------------
  const LIMITS = { min: 3, max: 25, step: 0.5, beds: 4, baths: 2, rate: 7300 };   // sizes and price per m2: core/vcl_remote.luau
  const DENSITY = { minimal: 0, standard: 1, detailed: 2 };
  // windows: how many openings the living room and each bedroom may have, and what is tried first in each
  const WINDOWS = { none: { living: 0, bedroom: 0 }, some: { living: 1, bedroom: 1, first: ['b', 'g1', 'w'], next: ['w'] }, many: { living: 3, bedroom: 2, first: ['g2', 'b', 'g1', 'w'], next: ['b', 'g1', 'w'] } };
  const HEIGHT = P.FINISHED.HEIGHT;
  const DOOR = 1.2, HALL = 1.4, KEEP = 0.95;          // doorway, hall, and the depth kept free on each side of a doorway
  const money = (v) => '$' + Math.round(v).toLocaleString('en-US');
  const sizeText = (w, d) => w + ' x ' + d + ' m';
  const roomPrice = (w, d) => Math.max(5000, Math.round(w * d * LIMITS.rate / 5000) * 5000);

  function hash(text) { let h = 2166136261; for (let i = 0; i < text.length; i++) { h ^= text.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
  function Random(seed) {                                   // mulberry32: small, and the same numbers everywhere
    let a = hash(String(seed));
    return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  }

  // The request with its defaults, or { problem } in plain English.
  function normalise(o) {
    const q = Object.assign({ bedrooms: 1, bathrooms: 1, kitchen: 'open', style: 'modern', density: 'standard', windows: 'some', seed: 1, count: 4 }, o), notes = [];
    const whole = (v, a, b) => Number.isInteger(v) && v >= a && v <= b;
    if (!whole(q.bedrooms, 0, LIMITS.beds)) return { problem: 'A home has 0 to ' + LIMITS.beds + ' bedrooms (0 is a studio).' };
    if (!whole(q.bathrooms, 1, LIMITS.baths)) return { problem: 'A home has 1 or ' + LIMITS.baths + ' bathrooms.' };
    if (q.kitchen !== 'open' && q.kitchen !== 'closed') return { problem: 'The kitchen is either "open" or "closed".' };
    if (!STYLES[q.style]) return { problem: 'Unknown style. Choose one of: ' + Object.keys(STYLES).join(', ') + '.' };
    if (DENSITY[q.density] === undefined) return { problem: 'The furniture density is minimal, standard or detailed.' };
    if (q.windows === undefined) q.windows = 'some';
    if (!WINDOWS[q.windows]) return { problem: 'The windows are none, some or many.' };
    for (const k of ['budget', 'furnitureBudget']) if (q[k] !== undefined && q[k] !== null && !(Number.isFinite(q[k]) && q[k] > 0)) return { problem: 'The budget must be a positive amount.' };
    q.count = clamp(Math.round(q.count) || 4, 1, 8);
    const given = (v) => v !== undefined && v !== null;
    let sizes;
    if (given(q.width) || given(q.depth)) {
      if (!(Number.isFinite(q.width) && Number.isFinite(q.depth))) return { problem: 'Give both the width and the depth, or a surface.' };
      if ([q.width, q.depth].some((v) => v < LIMITS.min || v > LIMITS.max)) return { problem: 'The game builds rooms of ' + LIMITS.min + ' to ' + LIMITS.max + ' m each way; ' + sizeText(q.width, q.depth) + ' is outside that.' };
      const down = (v) => Math.floor(v / LIMITS.step + EPS) * LIMITS.step, w = down(q.width), d = down(q.depth);
      if (w !== q.width || d !== q.depth) notes.push('The game builds rooms on the half metre: ' + sizeText(q.width, q.depth) + ' became ' + sizeText(w, d) + '.');
      sizes = [[w, d]];
    } else {
      if (!Number.isFinite(q.surface)) return { problem: 'Give the width and the depth, or a surface in square metres.' };
      if (q.surface < 9 || q.surface > 625) return { problem: 'The game builds homes of 9 to 625 m2 (3 x 3 to 25 x 25 m); ' + q.surface + ' m2 is outside that.' };
      sizes = shapes(q.surface);
    }
    return { q, sizes, notes };
  }
  // The rectangles on the half metre close to a surface, the best proportions first.
  function shapes(surface) {
    const out = [];
    for (let w = LIMITS.min; w <= LIMITS.max; w += LIMITS.step) {
      const d = Math.round(surface / w / LIMITS.step) * LIMITS.step;
      if (d < LIMITS.min || d > LIMITS.max || Math.abs(w * d - surface) > surface * 0.05) continue;
      const ratio = w / d;
      if (ratio < 0.6 || ratio > 2.2) continue;
      out.push([w, d, Math.abs(Math.log(ratio / 1.3))]);
    }
    return out.sort((a, b) => a[2] - b[2] || a[0] - b[0]).slice(0, 5).map((s) => [s[0], s[1]]);
  }

  // ---- layouts: rooms and partitions ---------------------------------------------------------------------------
  // A night band is a row of cells along one wall that faces the living side. Its own axes: t along that wall, s away from
  // it. Tokens: M main bedroom, B bedroom, S bathroom, E bathroom opening on the main bedroom, X bathroom in front with
  // the main bedroom's own behind it, D bathroom in front with a dressing room behind it, O office, K kitchen, W toilet.
  const CELLS = {
    M: { min: 3.35, ideal: 4.1, max: 5.4, dep: [3, 6] }, B: { min: 2.9, ideal: 3.3, max: 4.4, dep: [3, 5.4] },
    S: { min: 2, ideal: 2.2, max: 2.9, dep: [2.6, 5.4] }, E: { min: 2, ideal: 2.2, max: 2.8, dep: [2.7, 5.4] },
    X: { min: 2.2, ideal: 2.5, max: 3, dep: [4.5, 6] }, D: { min: 2.2, ideal: 2.4, max: 3, dep: [4, 5.8] },
    O: { min: 2.6, ideal: 2.9, max: 3.8, dep: [2.7, 5] }, K: { min: 2.5, ideal: 3, max: 4, dep: [2.5, 5.4] }, W: { min: 1.6, ideal: 1.7, max: 2, dep: [2, 3] },
  };
  // Areas (m2): [least, ideal, most] for the score.
  const AREAS = { main: [10.5, 15, 24], bedroom: [8.5, 11.5, 17], bathroom: [4.3, 5.8, 9], ensuite: [4.3, 5.8, 9], dressing: [2.8, 4, 8], office: [6.5, 9.5, 15], kitchen: [6, 9.5, 16], toilet: [2.4, 3, 5] };
  const NAMES = { main: 'Main bedroom', bathroom: 'Bathroom', ensuite: 'En-suite bathroom', dressing: 'Dressing room', office: 'Office', kitchen: 'Kitchen', toilet: 'Guest toilet' };

  // Sizes of the cells of a band of this length: the ideal ones, stretched or squeezed within their limits; null when they cannot fill it.
  function widths(tokens, len) {
    const c = tokens.map((k) => CELLS[k]), lo = sum(c, (v) => v.min), id = sum(c, (v) => v.ideal), hi = sum(c, (v) => v.max);
    if (len < lo - EPS || len > hi + EPS) return null;
    const k = len < id ? (len - lo) / (id - lo) : (len - id) / (hi - id || 1);
    const at = [0];
    c.forEach((v, i) => at.push(i === c.length - 1 ? len : Math.round((at[i] + (len < id ? v.min + (v.ideal - v.min) * k : v.ideal + (v.max - v.ideal) * k)) * 20) / 20));
    return at;
  }
  // Where the doorways of a wall go. slots: [{ from, to }] the stretch each doorway may use (ends of the wall: exact).
  // Every solid stretch must be 1.5 m or more (P.WALL.MIN_LENGTH), so all left / right / middle choices are tried.
  function doorways(len, slots, rng, dividers) {
    let best = null;
    const pick = [], walk = (i) => {
      if (i === slots.length) {
        const at = pick.slice().sort((a, b) => a - b);
        let end = 0, longest = 0;
        for (const a of at.concat(len)) {
          const run = a - end;
          if (run > 0.004 && run < P.WALL.MIN_LENGTH) return;
          longest = Math.max(longest, run); end = a + DOOR;
        }
        // more doorways than one partition may have: two partitions, meeting at a divider with no doorway close to it
        let cut = null;
        if (at.length > P.WALL.MAX_OPENINGS) {
          cut = dividers.find((d) => at.every((a) => a - d >= P.WALL.MIN_LENGTH || d - a - DOOR >= P.WALL.MIN_LENGTH));
          if (cut === undefined) return;
        }
        const score = longest + rng() * 0.8;
        if (!best || score > best.score) best = { score, at: pick.slice(), longest, cut };
        return;
      }
      const s = slots[i], room = s.to - s.from - DOOR;
      if (room < -EPS) return;
      for (const a of room > 1 ? [s.from, s.to - DOOR, s.from + room / 2] : [s.from, s.to - DOOR]) { pick.push(r2(a)); walk(i + 1); pick.pop(); }
    };
    if (slots.length > 7) return null;
    walk(0);
    return best;
  }

  // A band -> { rooms, walls } in the home's axes, or null. map(t, s) -> [x, y]; open: the stretches of t with the living side (or
  // a hall) in front, where a doorway can be. A room: { type, x0, y0, x1, y1, doors }.
  function band(tokens, len, dep, map, open, rng, entry) {
    const at = widths(tokens, len);
    if (!at) return null;
    for (const k of tokens) if (dep < CELLS[k].dep[0] - EPS || dep > CELLS[k].dep[1] + EPS) return null;
    const rooms = [], walls = [], slots = [], owner = [];
    const cell = (type, t0, s0, t1, s1) => {
      const [xa, ya] = map(t0, s0), [xb, yb] = map(t1, s1);
      rooms.push({ type, x0: r2(Math.min(xa, xb)), y0: r2(Math.min(ya, yb)), x1: r2(Math.max(xa, xb)), y1: r2(Math.max(ya, yb)) });
    };
    const wall = (t0, s0, t1, s1, openings, role) => { const [x1, y1] = map(t0, s0), [x2, y2] = map(t1, s1); walls.push({ x1: r2(x1), y1: r2(y1), x2: r2(x2), y2: r2(y2), openings: openings || [], role }); };
    const own = {};                                            // divider -> doorway in it
    const mi = tokens.indexOf('M');
    for (let i = 0; i < tokens.length; i++) {
      const k = tokens[i], a = at[i], b = at[i + 1];
      const left = i === 0 ? a : a + 0.12, right = i === tokens.length - 1 ? b : b - 0.12;
      if (k !== 'E') {                                           // a doorway towards the living side
        const fit = open.map(([p, q]) => [Math.max(left, p <= EPS ? 0 : p + 0.1), Math.min(right, q >= len - EPS ? len : q - 0.1)]).filter(([p, q]) => q - p >= DOOR - EPS).sort((p, q) => (q[1] - q[0]) - (p[1] - p[0]))[0];
        if (!fit) return null;
        slots.push({ from: fit[0], to: fit[1] }); owner.push(i);
      }
      if (k === 'E' || k === 'X' || k === 'D') {
        if (mi < 0 || Math.abs(mi - i) !== 1) return null;                  // it opens on the main bedroom next to it
        const divider = mi < i ? i : i + 1;
        if (dep - DOOR < P.WALL.MIN_LENGTH) return null;
        own[divider] = k === 'E' && rng() < 0.4 ? 0 : r2(dep - DOOR);   // against the outer wall, or against the living side
      }
      if (k === 'X' || k === 'D') {
        const cut = k === 'X' ? clamp(Math.round(dep * 5) / 10, 2.25, dep - 2.2) : clamp(Math.round((dep - 1.75) * 10) / 10, 2.25, 2.9);
        if (dep - cut < 1.6) return null;
        cell('bathroom', a, 0, b, cut); cell(k === 'X' ? 'ensuite' : 'dressing', a, cut, b, dep);
        wall(a, cut, b, cut, [], 'cross');
      } else cell({ M: 'main', B: 'bedroom', S: 'bathroom', E: 'ensuite', O: 'office', K: 'kitchen', W: 'toilet' }[k], a, 0, b, dep);
    }
    const doors = doorways(len, slots, rng, at.slice(1, -1));
    if (!doors) return null;
    const openings = doors.at.map((v) => ({ at: v, width: DOOR })).sort((p, q) => p.at - q.at);
    if (entry !== false) {
      const c = doors.cut === null ? len : doors.cut;
      wall(0, 0, c, 0, openings.filter((o) => o.at < c), 'band');
      if (c < len) wall(c, 0, len, 0, openings.filter((o) => o.at > c).map((o) => ({ at: r2(o.at - c), width: DOOR })), 'band');
    }
    for (let i = 1; i < tokens.length; i++) wall(at[i], 0, at[i], dep, own[i] === undefined ? [] : [{ at: own[i], width: DOOR }], 'divider');
    return { rooms, walls, longest: doors.longest };
  }

  // The orders of rooms worth trying for this program.
  function programs(beds, baths, closed) {
    const rest = 'B'.repeat(Math.max(0, beds - 1)), out = [];
    if (baths === 1) out.push('MS' + rest, 'MD' + rest, 'M' + rest + 'S', 'SM' + rest);
    else out.push('MX' + rest, 'EMS' + rest, 'ME' + 'S' + rest, 'EM' + rest + 'S', 'ME' + rest + 'S');
    if (beds > 2) out.push(...out.map((p) => { const i = p.lastIndexOf('B'); return 'B' + p.slice(0, i) + p.slice(i + 1); }));
    const all = out.concat(out.map((p) => p + 'O'), out.map((p) => p.replace(/B$|$/, (m) => 'O' + m)));
    if (closed) all.push(...all.map((p) => p + 'K'), ...all.map((p) => 'K' + p));       // the kitchen among the closed rooms, at one end
    const both = all.concat(all.map((p) => [...p].reverse().join('')));
    return both.filter((p, i) => both.indexOf(p) === i);
  }

  const grid = (a, b, step) => { const out = []; for (let v = a; v <= b + EPS; v += step) out.push(r2(v)); return out; };

  // Every layout of the request in a W x D home: { family, title, rooms, walls, living, boxes, halls, score }.
  function layouts(q, W, D, rng) {
    const out = [], half = W / 2, closed = q.kitchen === 'closed';
    const add = (family, title, parts, living, more) => {
      if (parts.some((p) => !p)) return;
      const l = Object.assign({ family, title, W, D, rooms: [].concat(...parts.map((p) => p.rooms)), walls: [].concat(...parts.map((p) => p.walls)), living, boxes: [], halls: [] }, more);
      if (living.x0 > -0.85 || living.x1 < 0.85) return;                // the entrance must open on the living side
      for (const b of l.boxes) if (b.y0 < 1.5 && b.x0 < 0.85 && b.x1 > -0.85) return;
      l.score = judge(l, q);
      if (l.score !== null) out.push(l);
    };
    // the living side cut by a closed kitchen: [{ living, kitchen (room), walls, open(range) }]
    const slices = (z, deep, done) => {
      if (!closed || done) return [{ living: z, rooms: [], walls: [] }];
      const list = [];
      if (deep) {                                                     // at the far end of a deep living side
        for (const k of [2.6, 3, 3.4]) {
          const w = z.x1 - z.x0, y = r2(z.y1 - k);
          if (y - z.y0 < 4 || w < 2.8 || w > 6) continue;
          for (const at of [0, r2(w - DOOR)]) list.push({ living: Object.assign({}, z, { y1: y }), rooms: [{ type: 'kitchen', x0: z.x0, y0: y, x1: z.x1, y1: z.y1 }], walls: [{ x1: z.x0, y1: y, x2: z.x1, y2: y, openings: [{ at, width: DOOR }], role: 'kitchen' }] });
        }
      } else {                                                       // at one end of a wide one
        const d = z.y1 - z.y0;
        if (d > 5.4 || d < 2.8) return list;
        for (const k of [2.7, 3.1, 3.5]) for (const right of [true, false]) {
          const x = r2(right ? z.x1 - k : z.x0 + k);
          if (right ? x < 1 : x > -1) continue;
          for (const at of [r2(d - DOOR), 0]) {
            if (at === 0 && Math.abs(x) < 1.6) continue;
            list.push({ living: Object.assign({}, z, right ? { x1: x } : { x0: x }), rooms: [{ type: 'kitchen', x0: right ? x : z.x0, y0: z.y0, x1: right ? z.x1 : x, y1: z.y1 }],
              walls: [{ x1: x, y1: z.y0, x2: x, y2: z.y1, openings: [{ at, width: DOOR }], role: 'kitchen' }] });
          }
        }
      }
      return list;
    };
    const rear = (F) => (t, s) => [t - half, F + s], leftOf = (x, y) => (t, s) => [x - s, y + t], rightOf = (x, y) => (t, s) => [x + s, y + t];

    if (q.bedrooms === 0) {
      const studio = { x0: -half, y0: 0, x1: half, y1: D };
      if (closed) {
        for (const p of q.bathrooms === 1 ? ['SK', 'KS', 'SKO', 'OKS', 'KSO', 'OSK'] : ['SKW', 'WKS', 'WSK', 'KSW', 'SKWO', 'OWKS']) for (const n of grid(2.6, 4, 0.2)) {
          if (D - n < 3.8) continue;
          add('rear', 'Studio, kitchen and bathroom at the back', [band([...p], W, n, rear(D - n), [[0, W]], rng)], Object.assign({}, studio, { y1: r2(D - n) }));
        }
        return out;
      }
      const corner = (type, back, right, w, d, side, end) => {            // a box in a corner: its doorway on the long wall
        const x0 = right ? half - w : -half, y0 = back ? D - d : 0, r = { type, x0: r2(x0), y0: r2(y0), x1: r2(x0 + w), y1: r2(y0 + d) };
        const ye = back ? r.y0 : r.y1, xe = right ? r.x0 : r.x1, across = side === 'across';
        const L = across ? w : d, at = L - DOOR < P.WALL.MIN_LENGTH - EPS ? null : end ? r2(L - DOOR) : 0;
        if (at === null) return null;
        return { rooms: [r], walls: [{ x1: r.x0, y1: ye, x2: r.x1, y2: ye, openings: across ? [{ at, width: DOOR }] : [], role: 'band' }, { x1: xe, y1: r.y0, x2: xe, y2: r.y1, openings: across ? [] : [{ at, width: DOOR }], role: 'divider' }] };
      };
      for (const back of [true, false]) for (const right of [true, false]) for (const side of ['across', 'along']) for (const end of [true, false]) for (const k of [2.75, 3.1]) for (const n of [2, 2.3]) {
        const [w, d] = side === 'across' ? [k, n] : [n, k];
        if (w > W - 2.6 || d > D - 2.4 || (!back && w > half - 0.9)) continue;
        const parts = [corner('bathroom', back, right, w, d, side, end)];
        if (q.bathrooms === 2) parts.push(corner('toilet', !back, right, 2.75, 1.6, 'across', !right));
        if (q.bathrooms === 2 && back && 2.75 > half - 0.9) continue;
        if (parts.some((p) => !p)) continue;
        add(back ? 'studio-back' : 'studio-front', back ? 'Studio, bathroom at the back' : 'Studio, bathroom beside the entrance', parts, studio, { boxes: parts.map((p) => p.rooms[0]) });
      }
      return out;
    }

    const orders = programs(q.bedrooms, q.bathrooms, closed);
    for (const p of orders) {
      const tokens = [...p], done = p.includes('K');
      // bedrooms at the back
      for (const n of grid(3, 5.8, 0.3)) {
        const F = r2(D - n);
        if (F < 3 || F > 10) continue;
        for (const s of slices({ x0: -half, y0: 0, x1: half, y1: F }, false, done)) {
          const open = [[r2(s.living.x0 + half), r2(s.living.x1 + half)]];
          add('rear', 'Bedrooms at the back', [band(tokens, W, n, rear(F), open, rng), s], s.living);
        }
      }
      // bedrooms on one side
      for (const n of grid(3, 5.4, 0.3)) for (const right of [false, true]) {
        const x = r2(half - n);
        if (x < 0.9 || W - n < 3.6) continue;
        const z = right ? { x0: -half, y0: 0, x1: x, y1: D } : { x0: -x, y0: 0, x1: half, y1: D };
        for (const s of slices(z, true, done)) add(right ? 'right' : 'left', 'Bedrooms on the ' + (right ? 'right' : 'left'), [band(tokens, D, n, right ? rightOf(x, 0) : leftOf(-x, 0), [[0, s.living.y1]], rng), s], s.living);
      }
      // two wings
      for (let i = 1; i < tokens.length; i++) for (const a of [3, 3.4, 3.8, 4.2]) for (const b of [3, 3.4, 3.8]) {
        if (W - a - b < 3.8 || half - a < 0.9 || half - b < 0.9) continue;
        const z = { x0: r2(a - half), y0: 0, x1: r2(half - b), y1: D };
        for (const s of slices(z, true, done)) {
          const open = [[0, s.living.y1]];
          add('wings', 'Living in the middle, a wing on each side', [band(tokens.slice(0, i), D, a, leftOf(z.x0, 0), open, rng), band(tokens.slice(i), D, b, rightOf(z.x1, 0), open, rng), s], s.living);
        }
      }
    }
    // around a hall: living in front, rooms on both sides of a hall, the main bedroom at its end (or not)
    const ends = q.bathrooms === 2 ? ['ME', 'EM', 'M'] : ['M', ''], rooms = q.bedrooms - 1;
    if (q.bedrooms >= 2) for (const end of ends) {
      const others = 'B'.repeat(end ? rooms : rooms + 1).replace(/^B/, end ? 'B' : 'M') + 'S' + (q.bathrooms === 2 && end === 'M' ? 'S' : '');
      const sides = new Set();
      for (const extra of closed ? ['', 'O', 'K', 'OK'] : ['', 'O']) {
        const all = [...(others + extra)], n = all.length;
        for (let m = 1; m < (1 << n) - 1; m++) {
          const l = all.filter((_, i) => m & (1 << i)), r = all.filter((_, i) => !(m & (1 << i)));
          for (const a of [l.join(''), [...l].reverse().join('')]) sides.add(a + '|' + r.join(''));
        }
      }
      for (const s of sides) {
        const [l, r] = s.split('|');
        if (l.length > 3 || r.length > 3) continue;
        for (const c of W >= 9 ? [0, -0.8, 0.8] : [0]) for (const n of end ? grid(3.2, 4.4, 0.4) : [0]) for (const len of grid(2.9, 8.5, 0.4)) {
          if (!widths([...l], len) || !widths([...r], len)) continue;
          const F = r2(D - n - len), E = r2(D - n), xl = r2(c - HALL / 2), xr = r2(c + HALL / 2);
          if (F < 3.4 || F > 7) continue;
          for (const cut of slices({ x0: -half, y0: 0, x1: half, y1: F }, false, s.includes('K'))) {
            if (cut.living.x0 > xl - 0.1 || cut.living.x1 < xr + 0.1) continue;
            const front = { rooms: [], walls: [{ x1: -half, y1: F, x2: xl, y2: F, openings: [], role: 'band' }, { x1: xr, y1: F, x2: half, y2: F, openings: [], role: 'band' }] };
            const parts = [band([...l], len, r2(xl + half), leftOf(xl, F), [[0, len]], rng), band([...r], len, r2(half - xr), rightOf(xr, F), [[0, len]], rng), front, cut];
            if (end) {
              const b = band([...end], W, n, rear(E), [[r2(xl + half), r2(xr + half)]], rng, false);
              if (!b) continue;
              const at = r2(c + half - DOOR / 2), m = b.rooms.find((v) => v.type === 'main');
              if (m.x0 > c - DOOR / 2 - 0.1 || m.x1 < c + DOOR / 2 + 0.1) continue;
              b.walls.push({ x1: -half, y1: E, x2: half, y2: E, openings: [{ at, width: DOOR }], role: 'band' });
              parts.push(b);
            }
            add('hall', end ? 'Bedrooms around a hall' : 'Bedrooms on both sides of a hall', parts, cut.living, { halls: [{ x0: xl, y0: F, x1: xr, y1: E }] });
          }
        }
      }
    }
    return out;
  }

  // How good a layout is on paper (higher is better), or null when a room is out of the question.
  function judge(l, q) {
    let score = 0, small = 0;
    const area = (r) => (r.x1 - r.x0) * (r.y1 - r.y0), ratio = (r) => Math.max((r.x1 - r.x0) / (r.y1 - r.y0), (r.y1 - r.y0) / (r.x1 - r.x0));
    for (const r of l.rooms) {
      const [lo, ideal, hi] = AREAS[r.type], a = area(r);
      if (a < lo || a > hi * 1.25) return null;
      const off = a < ideal ? (ideal - a) / (ideal - lo) : (a - ideal) / (hi - ideal);
      score -= off * off * (r.type === 'main' ? 1 : 0.7) + Math.max(0, ratio(r) - 1.6) * 1.2;
      if (r.type === 'main') small = a;
      if (r.type === 'main' || r.type === 'bedroom') {                      // a bed is 2.4 m long and one walks round its foot
        const w = r.x1 - r.x0, d = r.y1 - r.y0;
        if (Math.max(w, d) < 3.35 || Math.min(w, d) < (r.type === 'main' && l.rooms.some((o) => o.type === 'ensuite' || o.type === 'dressing') ? 3.4 : r.type === 'main' ? 3.1 : 2.95)) return null;
      }
    }
    for (const r of l.rooms) if (r.type === 'bedroom' && area(r) > small + 0.5) score -= 1;    // the main bedroom is the largest
    const total = l.W * l.D, day = area(l.living) - sum(l.boxes, area), open = !l.rooms.some((r) => r.type === 'kitchen');
    const need = q.bedrooms === 0 ? 14 : 13 + 2.2 * q.bedrooms + (open ? 5 : 0), w = l.living.x1 - l.living.x0, d = l.living.y1 - l.living.y0;
    if (day < need || Math.min(w, d) < 3) return null;
    const share = day / total, want = q.bedrooms === 0 ? 0.8 : [0, 0.55, 0.47, 0.42, 0.4][q.bedrooms];
    score -= Math.abs(share - want) * 9 + Math.max(0, ratio(l.living) - 2) * 1.2;
    if (day > 75) score -= (day - 75) / 25;
    for (const h of l.halls) score -= area(h) / total * 9;
    if (l.rooms.some((r) => r.type === 'office')) score -= total > 90 ? 0.1 : 1;
    return score;
  }

  // ---- styles ------------------------------------------------------------------------------------------------
  // finish: the materials to choose from; walls: the partitions, first choice first (a finish the partition cannot be built
  // with is passed over); the rest: which groups of furniture, best first.
  const STYLES = {
    modern: { name: 'Modern', factor: 1, finish: [{ walls: 'white_oak', floor: 'travertine', ceiling: 'white', light: 'modern' }, { walls: 'white', floor: 'oak', ceiling: 'white', light: 'neutral' }, { walls: 'white_stone', floor: 'oak', ceiling: 'white', light: 'warm' }],
      walls: { band: 'hk', divider: 'jhk', kitchen: 'l' }, seats: ['modern', 'signature', 'slim', 'compact'], screens: ['wall', 'stand'], dining: ['signature', 'round', 'coastal', 'pair'], beds: ['modern', 'signature', 'loft', 'slim', 'single'],
      kitchens: ['modern', 'compact'], bath: 'modern', storage: ['mint_wardrobe_wooden_01a', 'prop_am_wardrobe_01a'], desk: 'plain', art: ['mint_art_canvas_05a', 'mint_wall_art_l_01h', 'mint_canvas_artisan_01a'], vase: 'prop_am_art_vase_01a' },
    luxury: { name: 'Luxury', factor: 1.8, finish: [{ walls: 'white_stone', floor: 'marble', ceiling: 'white', light: 'luxury' }, { walls: 'white_granite', floor: 'marble', ceiling: 'white', light: 'luxury' }, { walls: 'white_stone', floor: 'travertine', ceiling: 'white', light: 'warm' }],
      walls: { band: 'ihk', divider: 'hki', kitchen: 'l' }, seats: ['signature', 'penthouse', 'modern', 'compact'], screens: ['wide', 'board', 'wall'], dining: ['penthouse', 'signature', 'round', 'pair'], beds: ['signature', 'king', 'modern', 'single'],
      kitchens: ['luxury', 'modern', 'compact'], bath: 'luxury', storage: ['mint_wardrobe_wooden_01a'], desk: 'executive', art: ['mint_art_canvas_05a', 'mint_wallart_waves_01a', 'mint_art_canvas_03a'], vase: 'prop_am_vase_06a' },
    minimalist: { name: 'Minimalist', factor: 0.8, finish: [{ walls: 'white', floor: 'marble', ceiling: 'white', light: 'neutral' }, { walls: 'white', floor: 'concrete', ceiling: 'white', light: 'modern' }, { walls: 'sage', floor: 'concrete', ceiling: 'white', light: 'neutral' }],
      walls: { band: 'hk', divider: 'hk', kitchen: 'l' }, seats: ['slim', 'modern', 'compact'], screens: ['stand', 'wall'], dining: ['family', 'round', 'pair'], beds: ['slim', 'modern', 'loft', 'single'],
      kitchens: ['modern', 'compact'], bath: 'modern', storage: ['mint_wardrobe_wooden_01a', 'prop_am_wardrobe_01a'], desk: 'plain', art: ['mint_canvas_artisan_01a', 'mint_wall_art_l_01h'], vase: 'prop_am_art_vase_01a' },
    coastal: { name: 'Coastal', factor: 0.9, finish: [{ walls: 'blue', floor: 'travertine', ceiling: 'white', light: 'neutral' }, { walls: 'sage', floor: 'travertine', ceiling: 'white', light: 'warm' }],
      walls: { band: 'hk', divider: 'khi', kitchen: 'k' }, seats: ['coastal', 'family', 'compact'], screens: ['wall', 'drawers'], dining: ['coastal', 'family', 'pair'], beds: ['coastal', 'king', 'ornate', 'single'],
      kitchens: ['coastal', 'compact'], bath: 'classic', storage: ['prop_am_wardrobe_01a'], desk: 'plain', art: ['mint_wallart_waves_01a', 'mint_wall_art_01a', 'mint_canvas_artisan_01a'], vase: 'prop_am_vase_06a' },
    classic: { name: 'Classic', factor: 1, finish: [{ walls: 'white', floor: 'oak', ceiling: 'white', light: 'warm' }, { walls: 'white_stone', floor: 'oak', ceiling: 'white', light: 'warm' }, { walls: 'sage', floor: 'oak', ceiling: 'white', light: 'warm' }],
      walls: { band: 'hi', divider: 'hik', kitchen: 'h' }, seats: ['family', 'club', 'coastal', 'compact'], screens: ['drawers', 'wall'], dining: ['family', 'coastal', 'pair'], beds: ['king', 'ornate', 'coastal', 'loft', 'single'],
      kitchens: ['coastal', 'compact'], bath: 'classic', storage: ['prop_am_wardrobe_01a'], desk: 'classic', art: ['mint_wall_art_01a', 'mint_wall_art_l_01h', 'mint_canvas_artisan_01a'], vase: 'prop_am_vase_06a' },
    industrial: { name: 'Industrial', factor: 0.9, finish: [{ walls: 'white_granite', floor: 'concrete', ceiling: 'white', light: 'neutral' }, { walls: 'white_oak', floor: 'concrete', ceiling: 'dark', light: 'evening' }, { walls: 'white_granite', floor: 'granite', ceiling: 'white', light: 'modern' }],
      walls: { band: 'jhk', divider: 'mjh', kitchen: 'l' }, seats: ['loft', 'modern', 'compact'], screens: ['stand', 'wall'], dining: ['loft', 'round', 'pair'], beds: ['loft', 'modern', 'single'],
      kitchens: ['loft', 'compact'], bath: 'modern', storage: ['mint_wardrobe_wooden_01a', 'prop_am_wardrobe_01a'], desk: 'trestle', art: ['mint_art_canvas_03a', 'mint_wall_art_l_01h', 'mint_canvas_artisan_01a'], vase: 'prop_am_art_vase_01a' },
  };

  // ---- the boxes of the catalogue --------------------------------------------------------------------------------
  let known = null, from = null;
  function defOf(model) {
    const data = root && root.VCL_CATALOG;
    if (!known || from !== data) { from = data; const c = P.Catalog(data || { categories: [] }); known = (m) => c.def(m); }
    return known(model);
  }

  // ---- groups of furniture ---------------------------------------------------------------------------------------
  // A group: { items: [{ model, x, y, z, a, level, on }], clear: [[x0, y0, x1, y1]] }, its back along y = 0, its front towards -y.
  // level: 0 always there, 1 from "standard", 2 only "detailed"; a piece of level 1 or 2 that does not fit is left out, with
  // what stands on it (`on`: the place of its support in the list). clear: floor nothing may stand on, to use the group.
  const RUG = /_rug|bathmat/, THIN = /curtain|coathooks|towel_rail/;
  const piece = (model, x, y, a, z, level, on) => ({ model, x, y, a: a || 0, z: z || 0, level: level || 0, on: on === undefined ? null : on });
  const back = (model) => -defOf(model).max[1] - 0.005;          // where the origin goes for the back to touch the wall
  const wide = (model) => { const d = defOf(model); return d.max[0] - d.min[0]; };

  // A part of a ready-made set, seen from one of its pieces: the relations that were looked at in the game.
  // rows: [pattern, level] ; a piece that matches none is left out.
  const setCache = new Map();
  function fromSet(room, name, anchor, rows) {
    const key = room + '|' + name + '|' + anchor;
    if (!setCache.has(key)) {
      const s = P.Sets.list(room).find((v) => v.name === name), items = P.Sets.make(s.index).items, o = items.find((i) => anchor.test(i.model));
      const a = -P.rad(o.angle), c = Math.round(Math.cos(a)), n = Math.round(Math.sin(a)), list = [];
      for (const i of items) {
        const row = rows.find((v) => v[0].test(i.model));
        if (!row) continue;
        const dx = i.x - o.x, dy = i.y - o.y;
        list.push(piece(i.model, dx * c - dy * n, dx * n + dy * c, P.angle360(i.angle - o.angle), i.z, row[1]));
      }
      list.sort((p, q) => p.level - q.level || p.z - q.z);
      supports(list);
      setCache.set(key, list);
    }
    return setCache.get(key).map((i) => Object.assign({}, i));
  }
  function supports(list) {
    list.forEach((i, k) => {
      if (i.z < 0.3 || i.on !== null || /art_canvas|wall_?art|canvas_|_tv_0[45]|coathooks|cabinet|hood/.test(i.model)) return;
      const on = list.findIndex((o, j) => { if (j === k || o.z > 0.05) return false; const b = local(o); return b[5] > 0.3 && i.x > b[0] && i.x < b[2] && i.y > b[1] && i.y < b[3]; });
      if (on >= 0) i.on = on;
    });
  }
  // The box of a piece in the axes of its group: [x0, y0, x1, y1, z0, z1].
  function local(i) { return around(P.footprint(defOf(i.model), { x: i.x, y: i.y, z: i.z, angle: i.a })); }
  function around(b) {
    const c = Math.abs(Math.cos(b.a)), s = Math.abs(Math.sin(b.a)), ex = b.hx * c + b.hy * s, ey = b.hx * s + b.hy * c;
    return [b.x - ex, b.y - ey, b.x + ex, b.y + ey, b.zmin, b.zmax];
  }
  const shift = (list, dy) => { for (const i of list) i.y += dy; return list; };

  const SEATS = {
    signature: () => fromSet('Living room', 'Signature', /sofa_38c/, [[/sofa_38c|coffee_27/, 0], [/chair_modern|rug/, 1], [/book|candles/, 2]]),
    penthouse: () => fromSet('Living room', 'Penthouse', /sofa_09a/, [[/sofa_09a|coffee/, 0], [/chair_modern|rug|torchiere/, 1], [/book|orn_modern/, 2]]),
    coastal: () => fromSet('Living room', 'Coastal', /sofa_20a_3s/, [[/sofa_20a_3s|coffee/, 0], [/sofa_20a_1s|chair_wicker|rug|palm_lamp|wall_art/, 1], [/side_small|table_urn|bowl/, 2]]),
    modern: () => fromSet('Living room', 'Modern', /sofa_11a_3s/, [[/sofa_11a|coffee/, 0], [/rug|floor_lamp|canvas/, 1], [/book|candles/, 2]]).concat(piece('prop_am_sofa_11a_1s', 1.95, -1.45, 270, 0, 1)),
    family: () => fromSet('Living room', 'Family', /sofa_11a_3s/, [[/sofa_11a_3s|coffee/, 0], [/rug|floor_lamp|canvas/, 1], [/bowl/, 2]]).concat(piece('prop_am_sofa_11a_1s', 2.05, -1.35, 270, 0, 1)),
    loft: () => fromSet('Living room', 'Loft', /sofa_modern/, [[/sofa_modern|coffee/, 0], [/rug|floor_lamp/, 1], [/book|candles/, 2]]).concat(piece('prop_am_chair_modern_19a', 2.2, -1.5, 270, 0, 1)),
    slim: () => [piece('prop_am_sofa_07a_3s', 0, 0), piece('prop_am_table_coffee_12a', 0, -1.35), piece('mint_rug_02a', 0, -1.4, 0, 0.01, 1), piece('prop_am_sofa_07a_1s', 1.85, -1.4, 270, 0, 1), piece('prop_am_light_floor_lamp_04a', 1.55, 0.1, 0, 0, 1), piece('mint_canvas_artisan_01a', 0, 0.37, 0, 1.7, 1), piece('prop_am_book_art_stack_01a', 0.15, -1.25, 15, 0.45, 2, 1)],
    club: () => [piece('prop_am_sofa_18a_2s', 0, 0), piece('prop_am_table_coffee_05a', 0, -1.15), piece('mint_rug_03a', 0, -1.1, 0, 0, 1), piece('prop_am_chair_arm_15a', 1.75, -1.6, 270, 0, 1), piece('prop_am_chair_arm_15a', 1.75, -0.65, 270, 0, 1), piece('prop_am_light_floor_lamp_01a', -1.35, 0.1, 0, 0, 1), piece('mint_wall_art_01a', 0, 0.41, 0, 1.75, 1), piece('prop_am_candles_05a', 0.1, -1.15, 0, 0.55, 2, 1)],
    compact: () => [piece('prop_am_sofa_20a_3s', 0, 0), piece('prop_am_table_coffee_27b', 0, -1.05), piece('mint_rug_18a', 0, -1.1, 0, 0, 1), piece('prop_am_light_floor_lamp_04a', 1.3, 0.12, 0, 0, 1), piece('mint_canvas_artisan_01a', 0, 0.42, 0, 1.7, 1), piece('prop_am_candles_05a', 0, -1.05, 0, 0.46, 2, 1)],
  };
  SEATS.snug = () => [piece('prop_am_sofa_18a_2s', 0, 0), piece('prop_am_table_side_small_14a', -1.22, 0.1, 0, 0, 1), piece('prop_am_light_table_cordless_drum_01a', -1.22, 0.1, 0, 0.45, 1, 1), piece('mint_canvas_artisan_01a', 0, 0.41, 0, 1.7, 1)];
  const SCREENS = {
    wall: () => [piece('prop_am_table_console_10a', 0, -0.33), piece('prop_am_tv_04b', 0, -0.01, 0, 1.25), piece('prop_am_art_vase_01a', -1.1, -0.33, 0, 0, 2)],
    stand: () => [piece('prop_am_table_console_10a', 0, -0.33), piece('prop_am_tv_10a', 0, -0.32, 0, 0.6, 0, 0)],
    wide: () => [piece('prop_am_table_console_10a', -0.8, -0.33), piece('prop_am_table_console_10a', 0.8, -0.33), piece('prop_am_tv_05a', 0, -0.01, 0, 1.38), piece('prop_am_vase_06a', -1.95, -0.33, 0, 0, 2)],
    board: () => [piece('mint_sideboard_wood_02a', 0, -0.03), piece('prop_am_tv_05a', 0, -0.01, 0, 1.62), piece('prop_am_vase_06a', 1.9, -0.33, 0, 0, 2)],
    drawers: () => [piece('prop_am_drawers_unit_01e', 0, -0.01), piece('prop_am_tv_04a', 0, -0.3, 0, 0.8, 0, 0)],
  };
  const DINING = {
    signature: () => fromSet('Dining', 'Signature', /table_09a/, [[/table_09a|chair/, 0], [/tray/, 1]]),
    coastal: () => fromSet('Dining', 'Coastal', /table_dining/, [[/table_dining|chair/, 0], [/vase/, 1]]),
    round: () => fromSet('Dining', 'Modern', /table_wood/, [[/table_wood|chair/, 0], [/tray/, 1]]).concat(piece('prop_am_chair_modern_12a', 0, -0.71, 180)),
    penthouse: () => fromSet('Dining', 'Penthouse', /table_marble/, [[/table_marble|chair/, 0], [/tray/, 1]]),
    family: () => fromSet('Dining', 'Family', /table_dining/, [[/table_dining|chair/, 0], [/candles/, 1]]),
    loft: () => fromSet('Dining', 'Loft', /table_river/, [[/table_river|chair/, 0], [/tray/, 1]]),
    pair: () => [piece('prop_am_table_wood_09a', 0, 0), piece('prop_am_chair_modern_12a', -0.71, 0, 90), piece('prop_am_chair_modern_12a', 0.71, 0, 270), piece('prop_am_vase_17a', 0, 0, 0, 0.75, 1, 0)],
  };
  const NIGHT = /^prop_am_(drawers_unit_01[ai]|table_side)|table_side_marble/, LAMP = /light_table/;
  const BEDS = {
    signature: () => fromSet('Bedroom', 'Signature', /_bed_/, [[/_bed_/, 0], [NIGHT, 1], [LAMP, 1], [/rug|stool_38a/, 1]]),
    modern: () => fromSet('Bedroom', 'Hotel', /_bed_/, [[/_bed_/, 0], [NIGHT, 1], [LAMP, 1], [/rug|waves/, 1]]),
    king: () => fromSet('Bedroom', 'Family', /_bed_/, [[/_bed_/, 0], [NIGHT, 1], [LAMP, 1], [/rug|wall_art/, 1]]),
    coastal: () => fromSet('Bedroom', 'Coastal', /_bed_/, [[/_bed_/, 0], [NIGHT, 1], [LAMP, 1], [/rug|waves/, 1]]),
    ornate: () => fromSet('Bedroom', 'Coastal, second', /_bed_/, [[/_bed_/, 0], [NIGHT, 1], [LAMP, 1], [/wall_art/, 1]]),
    loft: () => [piece('prop_am_bed_double_02a', 0, 0)].concat(...[-1, 1].map((s, k) => [piece('prop_am_table_side_small_14a', s * 1.18, -0.26, 0, 0, 1), piece('prop_am_light_table_cordless_drum_01a', s * 1.18, -0.26, 0, 0.45, 1, 1 + 2 * k)]), [piece('mint_wall_art_l_01h', 0, -0.01, 0, 1.1, 1), piece('mint_rug_fur_02a', 0, -1.9, 0, 0.01, 1)]),
    slim: () => [piece('prop_am_bed_queen_04a', 0, 0)].concat(...[-1, 1].map((s, k) => [piece('prop_am_table_side_small_10a', s * 1.12, -0.24, 0, 0, 1), piece('prop_am_light_table_cordless_drum_01a', s * 1.12, -0.24, 0, 0.45, 1, 1 + 2 * k)]), [piece('mint_canvas_artisan_01a', 0, -0.01, 0, 1.6, 1), piece('mint_rug_fur_02a', 0, -1.9, 0, 0.01, 1)]),
    single: () => [piece('prop_am_bed_twin_02a', 0, 0), piece('prop_am_table_side_small_10a', 0.92, -0.24, 0, 0, 1), piece('prop_am_light_table_cordless_drum_01a', 0.92, -0.24, 0, 0.45, 1, 1), piece('mint_canvas_artisan_01a', 0, -0.01, 0, 1.75, 1)],
  };
  // A row of kitchen units, each touching the next: [models], the hood over the cooker.
  const KITCHENS = {
    luxury: ['prop_am_fridge_nb15b_hot1b_01a', 'mint_kitchen_01a', 'prop_am_cooker_02a'], modern: ['prop_am_fridge_04a', 'mint_office_kitchen_05a', 'prop_am_cooker_02a'],
    loft: ['prop_am_fridge_04a', 'mint_office_kitchen_02a', 'prop_am_cooker_01b'], compact: ['prop_am_fridge_04a', 'mint_office_kitchen_03a', 'prop_am_cooker_01b'], coastal: null,
  };
  function kitchen(kind, flip, island) {
    const items = [];
    let w;
    if (kind === 'coastal') {                                             // one unit 3.2 m long with the places of its cooker and fridge
      w = 3.24;
      items.push(piece('mint_kitchen_low_01a', 0, -0.015, 0, 1.2), piece('prop_am_cooker_01b', 1.02, -0.005), piece('prop_am_fridge_04a', -1.21, -0.005));
    } else {
      const row = flip ? KITCHENS[kind].slice().reverse() : KITCHENS[kind];
      w = sum(row, (m) => wide(m) + 0.01);
      let at = -w / 2;
      for (const m of row) {
        const d = defOf(m), x = at - d.min[0];
        items.push(piece(m, x, back(m)));
        if (/cooker/.test(m)) items.push(piece('prop_am_cooker_hood_01a', at + wide(m) / 2, -0.005, 0, 1.75));
        if (/kitchen/.test(m) && kind !== 'compact') items.push(piece('prop_am_microwave_01a', x + (flip ? 1 : -1) * (wide(m) / 2 - 0.4), -0.1, 0, 0.9, 2, items.length - 1));
        at += wide(m) + 0.01;
      }
    }
    const deep = Math.max(...items.filter((i) => i.z < 0.1 || /low_01a/.test(i.model)).map((i) => -local(i)[1])), g = { kind: 'kitchen', items, clear: [[-w / 2, -deep - 0.95, w / 2, -deep]], w, deep };
    if (island) {
      const y = -deep - 1, at = 0;
      items.push(piece('mint_counter_conv_01b', at, y), ...[-0.6, 0, 0.6].map((x) => piece(island, at + x, y - 0.93, 180)), piece('prop_am_decor_bowl_shells_01a', at + 0.4, y - 0.3, 0, 0.9, 1, items.length));
      g.clear = [[-w / 2, y + 0.02, w / 2, -deep]];
      g.island = true;
    }
    return g;
  }
  // Seat and screen face to face, T metres between their backs. The sofa's back is at y = 0; the other way round when `float`.
  function lounge(seat, screen, T, float) {
    const a = SEATS[seat](), sofa = a[0], dy = -defOf(sofa.model).max[1] - 0.01;
    if (!/sofa/.test(sofa.model)) throw new Error('a seat starts with its sofa: ' + seat);
    shift(a, dy);
    const seats = a.filter((i) => !(float && /art|canvas/.test(i.model) && i.z > 1)), low = Math.min(...seats.filter((i) => i.level === 0).map((i) => local(i)[1]));
    const b = SCREENS[screen](), sofaBox = local(sofa), axis = /_l$/.test(sofa.model) ? (sofaBox[0] + sofaBox[2]) / 2 : 0;
    const turned = (list, x0) => list.map((i) => Object.assign({}, i, { x: x0 - i.x, y: -T - i.y, a: P.angle360(i.a + 180) }));
    const tall = -Math.min(...b.filter((i) => i.level === 0).map((i) => local(i)[1]));
    if (T < -low + 0.62 + tall) return null;
    const view = [Math.min(sofaBox[0], axis - 0.8), -T + tall, Math.max(sofaBox[2], axis + 0.8), low];
    let items, clear;
    if (float) {                                                       // the screen on the wall, the sofa's back to the room
      items = turned(seats, 0).concat(b.map((i) => Object.assign({}, i, { x: i.x - axis, on: i.on === null ? null : i.on + seats.length })));
      clear = [[-view[2], -T - view[3], -view[0], -T - view[1]], [-sofaBox[2], -T - 0.8, -sofaBox[0], -T]];
    } else { items = seats.concat(turned(b, axis).map((i) => Object.assign(i, { on: i.on === null ? null : i.on + seats.length }))); clear = [view]; }
    return { kind: 'lounge', items, clear, float: !!float, seat, T };
  }

  // ---- a room being furnished -------------------------------------------------------------------------------------
  // { x0, y0, x1, y1 } between the faces of its walls; faces: the walls furniture can stand against, { a (angle of a piece with its
  // back to it), at, from, to, outer }; keep: floor in front of the doorways; put: the boxes already there; glass: the boxes in
  // front of the windows wished for, where only low things may stand.
  const hit = (a, b, k) => a[0] < b[2] - k && b[0] < a[2] - k && a[1] < b[3] - k && b[1] < a[3] - k;
  const hit3 = (a, b, k) => hit(a, b, k) && a[4] < b[5] - k && b[4] < a[5] - k;
  function Room(r, boxes, keep) {
    const room = { type: r.type, name: r.name, x0: r.x0, y0: r.y0, x1: r.x1, y1: r.y1, boxes: boxes || [], keep, put: [], clear: [], items: [], faces: [], glass: [], groups: 1 };
    const cut = (a, at, from, to, outer) => {                              // a wall less the stretches hidden by a box
      let parts = [[from, to]];
      for (const b of room.boxes) {
        const flat = a % 180 === 0, near = flat ? (a === 0 ? b[3] >= at - 0.02 && b[1] < at : b[1] <= at + 0.02 && b[3] > at) : (a === 270 ? b[2] >= at - 0.02 && b[0] < at : b[0] <= at + 0.02 && b[2] > at);
        if (near) parts = [].concat(...parts.map(([p, q]) => { const lo = flat ? b[0] : b[1], hi = flat ? b[2] : b[3]; return [[p, Math.min(q, lo)], [Math.max(p, hi), q]].filter(([u, v]) => v - u > 0.3); }));
      }
      for (const [p, q] of parts) room.faces.push({ a, at, from: p, to: q, outer });
    };
    cut(0, r.y1, r.x0, r.x1, r.outer[0]); cut(90, r.x0, r.y0, r.y1, r.outer[1]); cut(180, r.y0, r.x0, r.x1, r.outer[2]); cut(270, r.x1, r.y0, r.y1, r.outer[3]);
    for (const b of room.boxes) {                                           // and the outside of the boxes
      if (b[1] > r.y0 + 0.5) room.faces.push({ a: 0, at: b[1], from: Math.max(b[0], r.x0), to: Math.min(b[2], r.x1), outer: false });
      if (b[3] < r.y1 - 0.5) room.faces.push({ a: 180, at: b[3], from: Math.max(b[0], r.x0), to: Math.min(b[2], r.x1), outer: false });
      if (b[2] < r.x1 - 0.5) room.faces.push({ a: 90, at: b[2], from: Math.max(b[1], r.y0), to: Math.min(b[3], r.y1), outer: false });
      if (b[0] > r.x0 + 0.5) room.faces.push({ a: 270, at: b[0], from: Math.max(b[1], r.y0), to: Math.min(b[3], r.y1), outer: false });
    }
    return room;
  }
  const mark = (room) => ({ put: room.put.length, clear: room.clear.length, items: room.items.length });
  const undo = (room, m) => { room.put.length = m.put; room.clear.length = m.clear; room.items.length = m.items; };

  // The group turned: its boxes and the floor it needs, around its origin.
  function turned(g, a) {
    g.turns = g.turns || {};
    if (g.turns[a]) return g.turns[a];
    const c = [1, 0, -1, 0][a / 90], s = [0, 1, 0, -1][a / 90];
    const items = g.items.map((i) => { const x = i.x * c - i.y * s, y = i.x * s + i.y * c, o = { model: i.model, x, y, z: i.z, a: P.angle360(i.a + a), level: i.level, on: i.on, rug: RUG.test(i.model), thin: THIN.test(i.model) }; o.box = local(o); return o; });
    const clear = (g.clear || []).map((b) => { const p = [b[0] * c - b[1] * s, b[0] * s + b[1] * c], q = [b[2] * c - b[3] * s, b[2] * s + b[3] * c]; return [Math.min(p[0], q[0]), Math.min(p[1], q[1]), Math.max(p[0], q[0]), Math.max(p[1], q[1])]; });
    const flat = a % 180 === 0, need = items.filter((i) => i.level === 0);
    return (g.turns[a] = { items, clear, lo: Math.min(...need.map((i) => i.box[flat ? 0 : 1])), hi: Math.max(...need.map((i) => i.box[flat ? 2 : 3])) });
  }
  const move = (b, x, y) => [b[0] + x, b[1] + y, b[2] + x, b[3] + y, b[4], b[5]];
  const within = (room, b) => b[0] >= room.x0 - 0.004 && b[1] >= room.y0 - 0.004 && b[2] <= room.x1 + 0.004 && b[3] <= room.y1 + 0.004 && !room.boxes.some((q) => hit(b, q, 0.004));
  function free(room, i, b) {
    if (!within(room, b)) return false;
    if (i.rug) return !room.put.some((p) => p.rug ? hit(b, p.box, 0.02) : p.box[5] > 1.5 && p.box[4] < 0.1 && hit(b, p.box, 0.02));
    if (room.keep.some((k) => hit(b, k, 0.01)) || room.glass.some((g) => hit3(b, g, 0.01))) return false;
    if (b[4] < 1.8 && !i.thin && room.clear.some((k) => hit(b, k, 0.02))) return false;
    if (i.thin && b[5] > 2) return !room.put.some((p) => !p.rug && (p.box[5] > 1.35 || p.thin) && hit(b, p.box, 0.02));        // a curtain hangs behind low pieces, never behind tall ones
    return !room.put.some((p) => (p.rug ? b[5] > 1.5 && b[4] < 0.1 && hit(b, p.box, 0.02) : hit3(b, p.box, 0.015)));
  }
  // Does the group stand at (x, y)? Returns the pieces that do, or null when one it cannot do without does not.
  function stand(room, t, x, y, level) {
    for (const c of t.clear) {
      const b = move(c, x, y);
      if (b[0] < room.x0 - 0.03 || b[1] < room.y0 - 0.03 || b[2] > room.x1 + 0.03 || b[3] > room.y1 + 0.03 || room.boxes.some((q) => hit(b, q, 0.03))) return null;
      if (room.put.some((p) => !p.rug && !p.thin && p.box[4] < 1.8 && hit(b, p.box, 0.02))) return null;
    }
    const out = [], ok = [];
    for (let k = 0; k < t.items.length; k++) {
      const i = t.items[k], b = move(i.box, x, y);
      ok[k] = i.level <= level && (i.on === null || ok[i.on]) && free(room, i, b);
      if (ok[k]) out.push({ model: i.model, x: x + i.x, y: y + i.y, z: i.z, a: i.a, box: b, rug: i.rug, thin: i.thin, level: i.level });
      else if (i.level === 0) return null;
    }
    return out;
  }
  function put(room, g, spot, tag) {
    const t = turned(g, spot.a), group = room.groups++;
    for (const i of spot.items) { room.put.push(i); room.items.push(Object.assign({ tag: tag || g.kind, group }, i)); }
    for (const c of t.clear) room.clear.push(move(c, spot.x, spot.y));
  }
  // The places of a group against the walls, best first. score(spot) -> number, or null to refuse; opts: { step, level, most, faces }.
  function along(room, g, level, score, opts) {
    const o = opts || {}, out = [];
    for (const f of room.faces) {
      if (o.faces && !o.faces(f)) continue;
      const t = turned(g, f.a), flat = f.a % 180 === 0, lo = f.from - t.lo, hi = f.to - t.hi;
      if (hi < lo - 0.004) continue;
      const list = [lo, hi, (lo + hi) / 2], step = o.step || 0.15;
      for (let v = lo + step; v < hi; v += step) list.push(v);
      for (const v of list) {
        const x = flat ? v : f.at, y = flat ? f.at : v, items = stand(room, t, x, y, level);
        if (!items) continue;
        const spot = { a: f.a, x, y, face: f, items, from: v + t.lo - f.from, to: f.to - v - t.hi };     // from, to: wall left on each side
        const s = score(spot);
        if (s !== null) { spot.score = s; out.push(spot); }
      }
    }
    return out.sort((p, q) => q.score - p.score).slice(0, o.most || 1);
  }
  // Tries the variants in order until one has a place.
  // (and leaves the way through the room as it was)
  function first(room, variants, level, score, opts) {
    const before = cutOff(room);
    for (const g of variants) {
      if (!g) continue;
      for (const s of apart(along(room, g, level, score, Object.assign({ most: 12 }, opts)), 3, 0.4)) {
        const m = mark(room);
        put(room, g, s);
        if (!s.items.some((i) => !i.rug && !i.thin && i.box[4] < 1.8) || cutOff(room) <= before) return s;
        undo(room, m);
      }
    }
    return null;
  }
  // The floor of a room a person cannot reach from its doorways, in cells of 10 cm (a doorway nobody can use counts 1000).
  function cutOff(room) {
    const cell = 0.1, grow = 0.32, nx = Math.max(1, Math.round((room.x1 - room.x0) / cell)), ny = Math.max(1, Math.round((room.y1 - room.y0) / cell)), g = new Uint8Array(nx * ny);
    const fill = (x0, y0, x1, y1) => { const a = Math.max(0, Math.ceil((x0 - room.x0) / cell - 0.5)), b = Math.min(nx - 1, Math.floor((x1 - room.x0) / cell - 0.5)); for (let j = Math.max(0, Math.ceil((y0 - room.y0) / cell - 0.5)); j <= Math.min(ny - 1, Math.floor((y1 - room.y0) / cell - 0.5)); j++) for (let i = a; i <= b; i++) g[j * nx + i] = 1; };
    fill(room.x0, room.y0, room.x0 + 0.27, room.y1); fill(room.x1 - 0.27, room.y0, room.x1, room.y1); fill(room.x0, room.y0, room.x1, room.y0 + 0.27); fill(room.x0, room.y1 - 0.27, room.x1, room.y1);
    for (const b of room.boxes) fill(b[0] - grow, b[1] - grow, b[2] + grow, b[3] + grow);
    for (const p of room.put) if (!p.rug && p.box[5] > P.WALK.LOW && p.box[4] < P.WALK.HIGH) fill(p.box[0] - grow, p.box[1] - grow, p.box[2] + grow, p.box[3] + grow);
    let bad = 0, start = -1;
    for (const d of room.doors) {
      const k = d.keep, x = d.side === 'x' ? (d.into > 0 ? Math.max(k[0], room.x0) + 0.4 : Math.min(k[2], room.x1) - 0.4) : (k[0] + k[2]) / 2, y = d.side === 'y' ? (d.into > 0 ? Math.max(k[1], room.y0) + 0.4 : Math.min(k[3], room.y1) - 0.4) : (k[1] + k[3]) / 2;
      const at = Math.min(ny - 1, Math.max(0, Math.floor((y - room.y0) / cell))) * nx + Math.min(nx - 1, Math.max(0, Math.floor((x - room.x0) / cell)));
      if (g[at] === 1) { bad += 1000; continue; }
      if (g[at] === 2) continue;
      if (start >= 0) bad += 1000;
      start = at;
      const stack = [at]; g[at] = 2;
      while (stack.length) { const c = stack.pop(), i = c % nx; if (i > 0 && !g[c - 1]) { g[c - 1] = 2; stack.push(c - 1); } if (i < nx - 1 && !g[c + 1]) { g[c + 1] = 2; stack.push(c + 1); } if (c >= nx && !g[c - nx]) { g[c - nx] = 2; stack.push(c - nx); } if (c + nx < g.length && !g[c + nx]) { g[c + nx] = 2; stack.push(c + nx); } }
    }
    let left = 0;
    for (let i = 0; i < g.length; i++) if (!g[i]) left++;
    return bad + (left > 25 ? left : 0);
  }
  // The best few that are not almost the same place.
  function apart(list, n, far) {
    const out = [];
    for (const s of list) { if (out.every((o) => o.a !== s.a || o.g !== s.g || Math.hypot(o.x - s.x, o.y - s.y) > far)) out.push(s); if (out.length >= n) break; }
    return out;
  }
  const corner = (s) => Math.min(s.from, s.to) < 0.05;
  const mid = (b) => [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2];
  const hull = (list) => [Math.min(...list.map((b) => b[0])), Math.min(...list.map((b) => b[1])), Math.max(...list.map((b) => b[2])), Math.max(...list.map((b) => b[3]))];
  const gap = (a, b) => Math.hypot(Math.max(0, a[0] - b[2], b[0] - a[2]), Math.max(0, a[1] - b[3], b[1] - a[3]));
  // The strip in front of the doorways, `far` metres into the room: a bed there is what one walks into.
  const strips = (room, far) => room.doors.map((d) => { const k = d.keep; return d.side === 'x' ? (d.into > 0 ? [k[0], k[1], k[0] + far, k[3]] : [k[2] - far, k[1], k[2], k[3]]) : (d.into > 0 ? [k[0], k[1], k[2], k[1] + far] : [k[0], k[3] - far, k[2], k[3]]); });

  // ---- bedrooms, bathrooms and the other closed rooms ----------------------------------------------------------------
  function furnishBedroom(room, c) {
    const S = c.style, main = room.type === 'main', order = (main ? S.beds.filter((b) => b !== 'single') : S.beds).slice();
    if (c.rng() < 0.4 && order.length > 2) order.unshift(order.splice(1, 1)[0]);
    const ahead = strips(room, 1.9);
    let best = null;
    for (const kind of order) {
      const g = bedGroup(kind);
      const list = apart(along(room, g, Math.max(1, c.level), (s) => {
        const bed = s.items[0].box, tables = s.items.filter((i) => NIGHT.test(i.model)).length;
        let v = tables * 0.6 - Math.abs(s.from - s.to) * 0.35 - (s.face.outer ? 0 : 0.5);
        if (ahead.some((k) => hit(bed, k, 0.02))) v -= 3;
        if (room.doors.some((d) => d.wall === s.a)) v -= 1.6;                         // the head on the wall of the doorway
        if (kind !== 'single' && Math.min(s.from, s.to) < 0.4) v -= 1.5;               // a double bed pushed into a corner
        return v;
      }, { most: 40 }), 5, 0.5);
      for (const s of list) {
        const m = mark(room);
        put(room, g, s, 'bed');
        const w = storage(room, S, main && (room.x1 - room.x0) * (room.y1 - room.y0) > 13 ? 2 : 1);
        const v = s.score + Math.min(w, 2) * 1.3 - (w ? 0 : 3) + c.rng() * 0.2 - order.indexOf(kind) * 0.35 - (cutOff(room) ? 8 : 0);
        if (!best || v > best.v) best = { v, items: room.items.slice(m.items), put: room.put.slice(m.put), clear: room.clear.slice(m.clear) };
        undo(room, m);
      }
      if (best && best.v > 1) break;
    }
    if (!best) return 'no wall of ' + room.name + ' takes a bed with room to walk round it';
    room.items.push(...best.items); room.put.push(...best.put); room.clear.push(...best.clear);
    if (!best.items.some((i) => i.tag === 'storage')) return 'no room for a wardrobe in ' + room.name;
    if (c.level >= 1) {
      if (!main || c.level === 2) first(room, [desk('prop_am_desk_office_14a', 'prop_am_chair_modern_05a', true), desk('prop_am_desk_cheap_01a', 'prop_am_chair_modern_05a')], c.level, (s) => (corner(s) ? 1 : 0) - (s.face.outer ? 0 : 0.2));
      if (main || c.level === 2) first(room, [{ kind: 'dresser', items: [piece('prop_am_drawers_unit_01e', 0, -0.005), piece('prop_am_light_table_02a', 0.25, -0.28, 0, 0.8, 1, 0)], clear: [[-0.55, -1.2, 0.55, -0.56]] }], c.level, (s) => (corner(s) ? 0.5 : 0) + (s.a === (best.items[0].a + 180) % 360 ? 1 : 0));
      dress(room, c, main ? 2 : 1, 1);
    }
    return null;
  }
  const bedCache = new Map();
  function bedGroup(kind) {
    if (!bedCache.has(kind)) {
      const items = BEDS[kind](), b = local(items[0]);
      shift(items, -0.01);
      const sides = kind === 'single' ? [[b[2], b[1] + 0.3, b[2] + 0.6, -0.55]] : [[b[0] - 0.5, b[1], b[0], -0.62], [b[2], b[1], b[2] + 0.5, -0.62]];
      bedCache.set(kind, { kind: 'bed', items, clear: sides.concat([[b[0], b[1] - 0.75, b[2], b[1]]]) });
    }
    return bedCache.get(kind);
  }
  function storage(room, S, n) {
    let done = 0;
    for (let k = 0; k < n; k++) {
      const list = (k ? S.storage : S.storage.concat('prop_am_shelf_unit_02a', 'prop_am_drawers_unit_01e')).map((m) => ({ kind: 'storage', items: [piece(m, 0, back(m))], clear: [[-wide(m) / 2, -1.35, wide(m) / 2, -(defOf(m).max[1] - defOf(m).min[1]) - 0.005]] }));
      const last = room.items.filter((i) => i.tag === 'storage').slice(-1)[0];
      const s = first(room, list, 0, (p) => (corner(p) ? 1 : 0) + (p.face.outer ? 0 : 0.3) + (last ? (gap(p.items[0].box, last.box) < 0.03 && last.a === p.a ? 2 : 0) : 0) - (Math.min(p.from, p.to) > 0.05 && Math.min(p.from, p.to) < 0.5 ? 0.5 : 0), { step: 0.1 });
      if (!s) break;
      done++;
    }
    return done;
  }
  function desk(model, chair, lamp) {
    const d = defOf(model), deep = d.max[1] - d.min[1], y = -deep - 0.12;
    return { kind: 'desk', items: [piece(model, 0, back(model)), piece(chair, 0, y - 0.15, 180), piece(lamp ? 'prop_am_light_table_02a' : 'prop_am_light_table_cordless_drum_01a', wide(model) / 2 - 0.27, -deep / 2, 0, 0.75, 1, 0), piece('prop_am_books_04a', -wide(model) / 2 + 0.3, -0.15, 0, 0.75, 2, 0), piece('mint_canvas_artisan_01a', 0, -0.01, 0, 1.75, 2)], clear: [[-0.35, y - 0.85, 0.35, -deep]] };
  }

  const BATHS = {
    luxury: { sinks: [['mint_sink_unit_08a', [-0.6, 0.6]], ['mint_sink_03a', [0]], ['mint_sink_unit_01a', [0]]], toilet: 'mint_toilet_05a', corner: true },
    modern: { sinks: [['mint_sink_03a', [0]], ['mint_sink_unit_01a', [0]]], toilet: 'mint_toilet_05a' },
    classic: { sinks: [['mint_sink_unit_03a', [-0.4, 0.4]], ['mint_sink_unit_01a', [0]]], toilet: 'mint_toilet_01b' },
  };
  function furnishBathroom(room, c) {
    const kit = BATHS[c.style.bath], full = room.type !== 'toilet', tub = 'mint_bath_01a', facing = strips(room, 9);
    const sinks = (full ? kit.sinks : kit.sinks.slice(-1)).map(([m, x]) => ({ kind: 'sink', items: [piece(m, 0, back(m))].concat(x.map((v) => piece('mint_bath_cabinet_02a', v, -0.005, 0, 1.6))), clear: [[-wide(m) / 2 + 0.05, -1.2, wide(m) / 2 - 0.05, -0.66]] }));
    const toilet = { kind: 'toilet', items: [piece(kit.toilet, 0, back(kit.toilet))], clear: [[-0.35, -1.2, 0.35, -0.66], [-0.35, -0.6, -0.2, -0.01], [0.2, -0.6, 0.35, -0.01]] };
    const baths = [{ kind: 'tub', items: [piece(tub, 0, back(tub))], clear: [[-0.5, -1.45, 0.5, -0.88]] }];
    let best = null;
    const tries = full ? apart(along(room, baths[0], 0, (s) => (corner(s) ? 1.5 : 0) + (Math.max(s.from, s.to) < 0.3 ? 2 : 0) + (s.face.outer ? 0.3 : 0) - (Math.min(s.from, s.to) > 0.05 ? 2 : 0), { most: 60 }), 6, 0.4) : [null];
    for (const b of tries) {
      const m0 = mark(room);
      if (b) put(room, baths[0], b);
      sinks.forEach((g, k) => {
        for (const s of apart(along(room, g, 0, (p) => (facing.some((q) => hit(p.items[0].box, q, 0.1)) ? 0.6 : 0) - Math.abs(p.from - p.to) * 0.1, { most: 40 }), 4, 0.5)) {
          const m = mark(room);
          put(room, g, s);
          const w = along(room, toilet, 0, (p) => (facing.some((q) => hit(p.items[0].box, q, 0.05)) ? -0.8 : 0) + (p.a === s.a ? 0.2 : 0))[0];
          if (w) { put(room, toilet, w); const v = (b ? b.score : 0) + s.score + w.score - k * 0.8 + c.rng() * 0.2 - (cutOff(room) ? 8 : 0); if (!best || v > best.v) best = { v, items: room.items.slice(m0.items), put: room.put.slice(m0.put), clear: room.clear.slice(m0.clear) }; }
          undo(room, m);
        }
      });
      undo(room, m0);
    }
    if (!best) return 'the fittings of ' + room.name + ' do not fit';
    room.items.push(...best.items); room.put.push(...best.put); room.clear.push(...best.clear);
    if (c.level >= 1) {
      const sink = room.items.find((i) => i.tag === 'sink' && /sink/.test(i.model)), bath = room.items.find((i) => i.tag === 'tub');
      if (bath) loose(room, 'mint_bathmat_01a', bath, 1.2);
      first(room, [{ kind: 'rail', items: [piece('mint_towel_rail_wall_03a', 0, -0.005)] }], 1, (s) => (bath ? -gap(s.items[0].box, bath.box) : 0) - (corner(s) ? 0.2 : 0));
      if (c.level === 2) {
        first(room, [{ kind: 'shelf', items: [piece('prop_am_shelf_bamboo_01a', 0, -0.005)], clear: [[-0.5, -0.9, 0.5, -0.35]] }], 2, (s) => (corner(s) ? 1 : 0));
        if (sink && wide(sink.model) > 1.2) on(room, 'prop_am_towel_pile_3h_01a', sink, 0.9, wide(sink.model) / 2 - 0.35);
      }
    }
    return null;
  }
  // A flat thing on the floor in front of a piece (a mat before the bath).
  function loose(room, model, i, far) {
    const a = P.rad(i.a), x = i.x + Math.sin(a) * far, y = i.y - Math.cos(a) * far, o = { model, x, y, z: 0.01, a: i.a, rug: true, level: 1 };
    o.box = local(o);
    if (free(room, o, o.box)) { room.put.push(o); room.items.push(Object.assign({ tag: 'mat' }, o)); }
  }
  // A small thing on a piece, `side` metres along it.
  function on(room, model, i, z, side) {
    const a = P.rad(i.a), b = i.box, m = mid(b), o = { model, x: m[0] + Math.cos(a) * side, y: m[1] + Math.sin(a) * side, z, a: i.a, level: 2 };
    o.box = local(o);
    if (!room.put.some((p) => p.model !== i.model && !p.rug && hit3(o.box, p.box, 0.01))) { room.put.push(o); room.items.push(Object.assign({ tag: 'decor' }, o)); }
  }

  function furnishOffice(room, c) {
    const kinds = { plain: ['prop_am_desk_office_14a', 'prop_am_chair_office_05a'], classic: ['prop_am_desk_office_14a', 'prop_am_chair_office_06a'], trestle: ['prop_am_desk_office_06a', 'prop_am_chair_office_05a'], executive: ['prop_am_desk_office_06a', 'prop_am_chair_office_11a'] };
    const k = kinds[c.style.desk];
    if (!first(room, [desk(k[0], k[1], true), desk('prop_am_desk_cheap_01a', k[1])], Math.max(1, c.level), (s) => (s.face.outer ? 0.5 : 0) - Math.abs(s.from - s.to) * 0.2 - (room.doors.some((d) => d.wall === s.a) ? 0.5 : 0))) return 'no room for a desk in ' + room.name;
    const shelf = (m) => ({ kind: 'shelf', items: [piece(m, 0, back(m))], clear: [[-wide(m) / 2, -1.2, wide(m) / 2, -0.62]] });
    first(room, [shelf('mint_shelving_unit_02a'), shelf('prop_am_shelf_unit_02a'), shelf('mint_shelving_unit_01a')], 0, (s) => (corner(s) ? 1 : 0));
    if (c.level >= 1) { reading(room, c); dress(room, c, 1, 1); }
    return null;
  }
  function reading(room, c) {
    const chair = { coastal: 'prop_am_chair_wicker_08a', classic: 'prop_am_chair_arm_15a', luxury: 'prop_am_chair_modern_19a' }[c.name] || 'prop_am_sofa_foam_01a_1s';
    return first(room, [{ kind: 'reading', items: [piece(chair, 0, back(chair) - 0.08), piece('prop_am_light_floor_lamp_04a', wide(chair) / 2 + 0.3, -0.3, 0, 0, 0), piece('prop_am_table_side_small_14a', -wide(chair) / 2 - 0.27, -0.35, 0, 0, 2)], clear: [[-0.4, -1.6, 0.4, -0.95]] }], c.level, (s) => (crowded(room, s) ? null : Math.min(s.from, s.to) < 0.3 ? 1 : 0));
  }
  // Too close to the sofas or the table to be a place of its own.
  const crowded = (room, s) => room.items.some((i) => (i.tag === 'lounge' || i.tag === 'dining') && !i.rug && i.z < 0.1 && s.items.some((o) => gap(o.box, i.box) < 0.6));
  function furnishDressing(room, c) {
    let n = storage(room, c.style, 4);
    if (!n) { const s = first(room, [{ kind: 'storage', items: [piece('prop_am_shelf_unit_02a', 0, -0.005)], clear: [[-0.82, -1, 0.82, -0.34]] }, { kind: 'storage', items: [piece('mint_shelving_unit_01a', 0, -0.005)], clear: [[-0.3, -1, 0.3, -0.41]] }], 0, (p) => (corner(p) ? 1 : 0)); n = s ? 1 : 0; }
    if (!n) return 'no wardrobe fits in ' + room.name;
    if (c.level >= 1) first(room, [{ kind: 'mirror', items: [piece('prop_am_bedroom_mirror_01a', 0, -0.27)], clear: [[-0.3, -1.1, 0.3, -0.54]] }], 1, (s) => (corner(s) ? 1 : 0));
    return null;
  }
  function furnishKitchen(room, c) {
    const variants = [];
    for (const k of c.style.kitchens.concat('compact')) for (const f of [false, true]) variants.push(kitchen(k, f));
    if (!first(room, variants, c.level, (s) => (corner(s) ? 1 : 0) + (s.face.outer ? 0.5 : 0) - (room.doors.some((d) => d.wall === s.a) ? 0.4 : 0))) return 'no wall of the kitchen takes its units';
    room.hasTable = !!dining(room, c, ['pair'], room.items[0].box);
    if (c.level >= 1) dress(room, c, 1, 0);
    return null;
  }

  // Curtains on the outer walls away from the entrance, pictures on the walls left bare, a vase in a corner.
  function dress(room, c, curtains, pictures) {
    for (let k = 0; k < curtains; k++) if (!first(room, [{ kind: 'curtain', items: [piece('mint_dd_curtain_01a', 0, -0.01)] }], 1, (s) => (s.a === 0 ? 1 : 0) - Math.abs(s.from - s.to) * (k ? 0 : 0.2), { faces: (f) => f.outer && f.a !== 180 })) break;
    for (let k = 0; k < pictures + (c.level === 2 ? 1 : 0); k++) {
      const used = room.items.filter((i) => /art_|canvas|wallart/.test(i.model)), arts = c.style.art.filter((m) => !used.some((u) => u.model === m));
      const low = (m) => (defOf(m).min[2] < -0.1 ? 1.65 : 1);
      const other = (s) => used.every((u) => u.a !== s.a || gap(u.box, s.items[0].box) > 1.2);                          // never two pictures side by side
      if (!first(room, arts.concat(c.style.art[0]).map((m) => ({ kind: 'picture', items: [piece(m, 0, -0.01, 0, low(m))] })), 1, (s) => (Math.min(s.from, s.to) < 0.25 || !other(s) ? null : -Math.abs(s.from - s.to) * 0.1))) break;
    }
    if (c.level === 2) first(room, [{ kind: 'vase', items: [piece(c.style.vase, 0, -0.32)] }], 2, (s) => (Math.min(s.from, s.to) < 0.12 ? 1 : null));
  }

  // ---- the living side: kitchen, lounge, table --------------------------------------------------------------------------
  // The free-standing table: its hull and 30 cm around it must be free. Best close to the kitchen, away from the entrance.
  function dining(room, c, kinds, near, taken) {
    const tried = [];
    for (const kind of kinds) {
      const g = tableGroup(kind);
      let best = null;
      for (const a of [0, 90]) {
        const t = turned(g, a), h = hull(t.items.filter((i) => i.level === 0).map((i) => i.box)), m = 0.3;
        const step = Math.max(0.2, (room.x1 - room.x0) / 50);
        for (let x = room.x0 - h[0] + m; x <= room.x1 - h[2] - m + EPS; x += step) for (let y = room.y0 - h[1] + m; y <= room.y1 - h[3] - m + EPS; y += step) {
          const b = [h[0] + x - m, h[1] + y - m, h[2] + x + m, h[3] + y + m];
          if (room.boxes.some((q) => hit(b, q, 0)) || room.keep.some((k) => hit(b, k, m)) || room.clear.some((k) => hit(b, k, m)) || room.put.some((p) => !p.rug && !p.thin && p.box[4] < 1.8 && hit(b, p.box, 0.01))) continue;
          let room2 = Math.min(b[0] - room.x0, room.x1 - b[2], 0.6) + Math.min(b[1] - room.y0, room.y1 - b[3], 0.6);
          for (const p of room.put) if (!p.rug && p.box[4] < 1.8) room2 = Math.min(room2, gap(b, p.box) * 1.5);
          const v = (room.put.some((p) => p.rug && hit(b, p.box, 0.3)) ? -0.8 : 0) -Math.abs(gap(b, near) - 0.7) * 0.9 + Math.min(room2, 1) * 1.2 - Math.max(0, 2.6 - Math.hypot(x, y)) * (taken ? 0 : 1.5);
          if (!best || v > best.score) best = { score: v, a, x, y };
        }
      }
      if (best) { best.items = stand(room, turned(g, best.a), best.x, best.y, Math.max(1, c.level)); if (best.items) { put(room, g, best); best.kind = kind; return best; } }
      tried.push(kind);
    }
    return null;
  }
  const tableCache = new Map();
  function tableGroup(kind) { if (!tableCache.has(kind)) tableCache.set(kind, { kind: 'dining', items: DINING[kind]() }); return tableCache.get(kind); }

  function furnishLiving(room, c, needs) {
    const S = c.style, w = room.x1 - room.x0, d = room.y1 - room.y0, area = w * d - sum(room.boxes, (b) => (b[2] - b[0]) * (b[3] - b[1])), entry = [0, 0];
    const far = (b) => Math.hypot(mid(b)[0] - entry[0], mid(b)[1] - entry[1]);
    if (needs.bed) {                                                     // a studio: the bed first, as far from the entrance as it goes
      const kinds = (area > 26 ? S.beds : S.beds.slice().reverse()).filter((b) => b !== 'king' || area > 40);
      let done = null;
      for (const k of kinds) {
        const ahead = strips(room, 1.8);
        const s = along(room, bedGroup(k), Math.max(1, c.level), (p) => { const b = p.items[0].box; return far(b) * 0.5 + (Math.min(p.from, p.to) < 0.75 ? 0.8 : 0) + p.items.filter((i) => NIGHT.test(i.model)).length * 0.3 - (ahead.some((q) => hit(b, q, 0.02)) ? 3 : 0) + c.rng() * 0.3; })[0];
        if (s) { put(room, bedGroup(k), s, 'bed'); done = s; break; }
      }
      if (!done) return 'no wall of the studio takes a bed';
      if (!storage(room, S, 1)) return 'no room for a wardrobe in the studio';
    }
    // the kitchen units: along a wall, from a corner, with an island when the room is large enough
    let kitchens = [null];
    if (needs.kitchen) {
      const list = [], stools = { industrial: 'prop_am_chair_stool_50a', coastal: 'prop_am_chair_stool_50a', classic: 'prop_am_chair_stool_50a' }[c.name] || 'prop_am_chair_stool_46a';
      const kinds = S.kitchens.filter((k) => !(k === 'luxury' && area < 26) && !(k !== 'compact' && area < 17));
      kinds.forEach((k, n) => {
        for (const f of k === 'coastal' ? [false] : [false, true]) for (const island of area > 34 && k !== 'compact' ? [stools, null] : [null]) {
          const g = kitchen(k, f, island);
          for (const s of along(room, g, c.level, (p) => { const b = hull(p.items.filter((i) => i.z < 0.1).map((i) => i.box)); return (corner(p) ? 2 : 0) + (p.face.outer ? 0.6 : 0) + (island ? 0.9 : 0) - n * 0.9 - Math.max(0, 1.8 - gap(b, [-0.5, 0, 0.5, 0.5])) * 1.2 + c.rng() * 0.8; }, { step: 0.4, most: 12 })) { s.g = g; list.push(s); }
        }
      });
      kitchens = apart(list.sort((p, q) => q.score - p.score), 7, 1);
      if (!kitchens.length) return 'no wall of the living side takes the kitchen units';
    }
    const plans = [], m0 = mark(room);
    for (const k of kitchens) {
      if (k) put(room, k.g, k, 'kitchen');
      const m1 = mark(room), units = k ? hull(k.items.filter((i) => i.z < 0.1 || /low_01a/.test(i.model)).map((i) => i.box)) : needs.near;
      const places = lounges(room, c, units, area, far);
      if (!places.length && needs.bed && area < 40) {                           // a very small studio: an armchair, and the screen on a wall
        const m = mark(room), tv = first(room, [{ kind: 'lounge', items: SCREENS[S.screens.slice(-1)[0]](), clear: [[-0.7, -1.3, 0.7, -0.66]] }], 0, (s) => (room.items.some((i) => i.tag === 'bed' && i.level === 0 && i.a === (s.a + 180) % 360) ? 1 : 0));
        const t = dining(room, c, ['pair'], units || [0, 0, 0, 0]), seat = tv && (reading(room, Object.assign({}, c, { level: 1 })) || t);
        if (seat) plans.push({ v: (k ? k.score : 0) + (t ? 2 : 0) + c.rng() * 0.4, items: room.items.slice(m0.items), put: room.put.slice(m0.put), clear: room.clear.slice(m0.clear), table: !!t, snug: true });
        undo(room, m);
      }
      for (const s of places) {
        put(room, s.g, s, 'lounge');
        const m2 = mark(room), size = (g) => ({ pair: 6, round: 9, family: 9, coastal: 11, loft: 11 }[g] || 15), kinds = S.dining.filter((g) => size(g) < area * 0.36);
        const island = !!(k && k.g.island), t = needs.table === false ? null : dining(room, c, kinds.length ? kinds : ['pair'], units);
        const v = (k ? k.score : 0) + s.score + (t ? 2.2 + t.score * 0.7 - (t.kind === 'pair' ? 0.6 : 0) : needs.table === false ? 0 : island ? 0.8 : -1.5) + c.rng() * 0.4;
        plans.push({ v, items: room.items.slice(m0.items), put: room.put.slice(m0.put), clear: room.clear.slice(m0.clear), table: !!t || island });
        undo(room, m2); undo(room, m1);
      }
      undo(room, m0);
    }
    if (!plans.length) return 'a sofa facing a screen does not fit beside the kitchen';
    // the best on paper that one can also walk through with ease: 80 cm passages to every doorway
    plans.sort((p, q) => q.v - p.v);
    let best = null;
    for (const p of plans.slice(0, 7)) {
      if (best && best.v >= p.v) break;                                      // the next ones cannot do better
      const ease = c.ease(room.items.slice(0, m0.items).concat(p.items)), v = p.v - (ease.ok ? 0 : 4) - ease.blocked * 3 - ease.tight * 1.5;
      if (ease.ok && (!best || v > best.v)) best = { v, p };
    }
    if (!best) return 'the furniture of the living side leaves no way through';
    room.items.push(...best.p.items); room.put.push(...best.p.put); room.clear.push(...best.p.clear);
    room.hasTable = best.p.table; room.noSofa = !!best.p.snug;
    if (c.level === 0) return null;
    // the entrance: hooks and a console or a bench within reach of the door
    const by = (s) => { const g = gap(s.items[0].box, [-0.6, 0, 0.6, 0.9]); return g > 2.4 ? null : -g; };
    first(room, [{ kind: 'entrance', items: [piece('prop_am_table_console_08a', 0, -0.005), piece('mint_coathooks_01a', 0, -0.005, 0, 1.7), piece(S.vase === 'prop_am_vase_06a' ? 'prop_am_vase_17a' : 'prop_am_orn_modern_05a', 0.35, -0.2, 0, 0.75, 2, 0)], clear: [[-0.5, -1, 0.5, -0.4]] },
      { kind: 'entrance', items: [piece('mint_coathooks_01a', 0, -0.005, 0, 1.7)] }], c.level, by);
    // a sideboard under a picture near the table, then a place to read, then books, while the room has space for them
    const board = { kind: 'sideboard', items: [piece('mint_sideboard_wood_01a', 0, -0.26), piece('prop_am_light_table_02a', -0.55, -0.26, 0, 0.9, 1, 0), piece('prop_am_orn_modern_05a', 0.5, -0.26, 0, 0.9, 2, 0), piece(S.art[S.art.length - 1], 0, -0.01, 0, 1.95, 1)], clear: [[-0.9, -1.35, 0.9, -0.52]] };
    const shelf = { kind: 'shelf', items: [piece(c.name === 'classic' || c.name === 'coastal' ? 'prop_am_shelves_wooden_04b' : 'prop_am_shelf_unit_02a', 0, -0.005)], clear: [[-0.8, -1.3, 0.8, -0.5]] };
    if (area > 24) first(room, [board], c.level, (s) => (Math.min(s.from, s.to) < 0.3 ? 0 : 0.5) - gap(s.items[0].box, [-0.6, 0, 0.6, 0.9]) * 0.05);
    if (area > 40 || (area > 30 && c.level === 2)) reading(room, c);
    if (area > 34 && c.level === 2) first(room, [shelf], 2, (s) => (corner(s) ? 1 : 0));
    if (area > 55) first(room, [desk('prop_am_desk_office_14a', 'prop_am_chair_office_05a', true)], c.level, (s) => (crowded(room, s) ? null : (corner(s) ? 1 : 0) - (s.face.outer ? 0 : 0.3)));
    dress(room, c, area > 40 ? 3 : 2, area > 30 ? 2 : 1);
    if (c.level === 2) { const t = room.items.find((i) => i.tag === 'dining'); if (t) { const m = mid(t.box), o = { model: 'prop_am_light_pendant_shade_19a', x: m[0], y: m[1], z: HEIGHT, a: 0, level: 2 }; o.box = local(o); room.put.push(o); room.items.push(Object.assign({ tag: 'pendant' }, o)); } }
    return null;
  }
  // The places of a sofa facing its screen: from wall to wall when the room is 3.2 to 5 m deep there, else the sofa stands free.
  const loungeCache = new Map();
  function loungeGroup(seat, screen, T, float) {
    const key = seat + screen + T.toFixed(2) + float;
    if (loungeCache.size > 4000) loungeCache.clear();
    if (!loungeCache.has(key)) loungeCache.set(key, lounge(seat, screen, T, float));
    return loungeCache.get(key);
  }
  function lounges(room, c, units, area, far) {
    const S = c.style, list = [], seats = S.seats.concat(area < 30 ? 'snug' : []).filter((s) => !(s === 'signature' && area < 22) && !(s === 'penthouse' && area < 32) && !(s === 'loft' && area < 20) && !(s !== 'compact' && s !== 'snug' && area < 15));
    const screen = S.screens[Math.floor(c.rng() * 1.6) % S.screens.length], small = S.screens[S.screens.length - 1];
    const score = (n) => (s) => {
      const h = hull(s.items.filter((i) => i.level === 0).map((i) => i.box)), extra = s.items.filter((i) => i.level === 1).length;
      const view = move(turned(s.group, s.a).clear[0].concat(0, 1), s.x, s.y);
      let v = Math.min(far(h), 5) * 0.35 + extra * 0.22 - n * 0.7 - Math.min(Math.abs(s.from - s.to), 3) * 0.08;
      for (const k of room.keep) if (hit(view, k, 0.05)) v -= 0.7;                             // people crossing in front of the screen
      if (units) v += Math.min(gap(h, units), 2.5) * 0.5;
      return v;
    };
    seats.forEach((seat, n) => {
      for (const f of room.faces) for (const o of room.faces) {
        if (o.a !== (f.a + 180) % 360) continue;
        const T = r2(Math.abs(f.at - o.at)), over = Math.min(f.to, o.to) - Math.max(f.from, o.from);
        if (over < 1.6 || T < 2.4 || (f.a === 0 || f.a === 270 ? f.at < o.at : f.at > o.at)) continue;
        for (const [screenKind, t, float] of T <= 5 ? [[screen, T, false], [small, T, false]] : [[screen, 0.2, true], [screen, 0.7, true]]) {
          let g;
          if (float) { for (let u = seat === 'snug' ? 2.4 : 3; u < 5 && !g; u += 0.1) g = loungeGroup(seat, screenKind, u + t, true); if (!g || T - g.T < 0.85) continue; } else g = loungeGroup(seat, screenKind, t, false);
          if (!g) continue;
          const faces = float ? (q) => q === f : (q) => q === f;
          const fn = score(n + (float ? 0.2 : 0));
          for (const s of along(room, g, Math.max(1, c.level), (p) => { p.group = g; return facing(room, p, g, o) ? fn(p) : null; }, { step: 0.3, most: 4, faces })) { s.g = g; list.push(s); }
        }
      }
    });
    return apart(list.sort((p, q) => q.score - p.score), 6, 0.6);
  }
  // From wall to wall, the screen must have its own wall behind it all along, not the end of a box.
  function facing(room, s, g, o) {
    if (g.float) return true;
    const tv = s.items.filter((i) => /_tv_|console_10a|sideboard_wood_02a|drawers_unit_01e/.test(i.model) && i.level === 0), flat = o.a % 180 === 0;
    return tv.every((i) => i.box[flat ? 0 : 1] >= o.from - 0.01 && i.box[flat ? 2 : 3] <= o.to + 0.01);
  }

  // ---- from a layout to a project ------------------------------------------------------------------------------------------
  // Money: the home at the game's own rate; the furniture at Studio estimates (the game does not sell it), by kind of piece.
  const PRICES = [[/_sofa_(?!.*1s)/, 1800], [/_bed_/, 1400], [/bathtub|_bath_01/, 1200], [/_tv_/, 1100], [/mint_kitchen|office_kitchen/, 3200], [/fridge/, 1500], [/cooker_hood/, 300], [/cooker/, 1100], [/counter_conv/, 1300], [/sink/, 600], [/toilet/, 350],
    [/wardrobe|shelving|shelf|shelves|sideboard/, 800], [/drawers|desk|dining|table_0|table_glass|table_river|table_wood|table_marble/, 650], [/coffee|console/, 380], [/sofa|chair_arm|chair_modern_(19|38)|wicker_08/, 620], [/chair|stool/, 190],
    [/rug/, 350], [/curtain/, 220], [/_light_/, 160], [/art|canvas/, 240], [/table_side/, 150], [/./, 70]];
  const priceOf = (model, factor) => Math.round(PRICES.find((p) => p[0].test(model))[1] * factor / 10) * 10;
  function costOf(project, style) {
    const f = (STYLES[style] || STYLES.modern).factor, z = project.zones[0], home = roomPrice(z.hx * 2, z.hy * 2);
    const furniture = sum(project.items, (i) => priceOf(project.models[i[0] - 1], f));
    return { home, furniture, total: home + furniture };
  }

  function wallsOf(l, style, light) {
    const room = { w: l.W, d: l.D };
    return l.walls.map((w) => {
      const base = { x1: w.x1, y1: w.y1, x2: w.x2, y2: w.y2, z: 0, openings: w.openings.map((o) => Object.assign({}, o)) }, wish = STYLES[style].walls[w.role === 'cross' ? 'divider' : w.role] || 'h';
      const letters = [...(light ? 'h' + wish : wish), 'h', 'k', 'i'];
      const letter = letters.find((s) => { const v = Object.assign({ style: s }, base); return !P.wallCheck(v) && P.wallBuilt(v, room).style === s; }) || 'i';
      return Object.assign(base, { style: letter });
    });
  }
  // The rooms as they will stand: inner faces, doorways and the floor in front of them.
  function shell(l, walls) {
    const size = { w: l.W, d: l.D }, built = walls.map((w) => P.wallBuilt(w, size)), M = 0.01;
    const all = l.rooms.concat(Object.assign({ type: 'living', name: l.livingName }, l.living));
    const flatWall = (w) => Math.abs(w.y1 - w.y2) < 0.01;
    const rooms = all.map((r) => {
      const side = (flat, at, from, to) => {
        let t = -1;
        walls.forEach((w, i) => { if (flatWall(w) !== flat || Math.abs((flat ? w.y1 : w.x1) - at) > 0.02) return; const a = Math.min(flat ? w.x1 : w.y1, flat ? w.x2 : w.y2), b = Math.max(flat ? w.x1 : w.y1, flat ? w.x2 : w.y2); if (Math.min(b, to) - Math.max(a, from) > 0.05) t = Math.max(t, built[i].thick / 2); });
        return t;
      };
      const s = [side(true, r.y1, r.x0, r.x1), side(false, r.x0, r.y0, r.y1), side(true, r.y0, r.x0, r.x1), side(false, r.x1, r.y0, r.y1)], g = s.map((t) => (t < 0 ? 0 : t) + M);
      return { type: r.type, name: r.name, x0: r.x0 + g[1], y0: r.y0 + g[2], x1: r.x1 - g[3], y1: r.y1 - g[0], outer: s.map((t) => t < 0), rect: r };
    });
    const doors = [];
    walls.forEach((w, i) => { const flat = flatWall(w), L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L; for (const o of built[i].openings) { const p = [w.x1 + ux * o.at, w.y1 + uy * o.at], q = [w.x1 + ux * (o.at + o.width), w.y1 + uy * (o.at + o.width)]; doors.push({ flat, at: flat ? w.y1 : w.x1, from: Math.min(flat ? p[0] : p[1], flat ? q[0] : q[1]), to: Math.max(flat ? p[0] : p[1], flat ? q[0] : q[1]) }); } });
    const boxes = l.boxes.map((b) => [b.x0 - 0.1, b.y0 - 0.1, b.x1 + 0.1, b.y1 + 0.1]);
    return rooms.map((r) => {
      const mine = [];
      for (const d of doors) {
        const lo = d.flat ? r.rect.x0 : r.rect.y0, hi = d.flat ? r.rect.x1 : r.rect.y1;
        if (Math.min(d.to, hi) - Math.max(d.from, lo) < 0.5) continue;
        for (const into of [1, -1]) {                                       // the wall is an edge of the room, or of a box inside it
          const edge = d.at + into * 0.4, inRoom = d.flat ? edge > r.rect.y0 && edge < r.rect.y1 : edge > r.rect.x0 && edge < r.rect.x1, m = (d.from + d.to) / 2;
          if (!inRoom || (r.type === 'living' && boxes.some((b) => hit(d.flat ? [m - 0.1, edge - 0.1, m + 0.1, edge + 0.1] : [edge - 0.1, m - 0.1, edge + 0.1, m + 0.1], b, 0)))) continue;
          const a = d.at, b = d.at + into * (/bathroom|ensuite|toilet|dressing/.test(r.type) ? 0.82 : KEEP), keep = d.flat ? [d.from, Math.min(a, b), d.to, Math.max(a, b)] : [Math.min(a, b), d.from, Math.max(a, b), d.to];
          mine.push({ keep, side: d.flat ? 'y' : 'x', into, wall: d.flat ? (into > 0 ? 180 : 0) : (into > 0 ? 90 : 270) });
        }
      }
      const keep = mine.map((d) => d.keep);
      if (r.type === 'living') {
        keep.push([-0.75, 0, 0.75, 1.3]);
        mine.push({ keep: [-0.75, 0, 0.75, 1.3], side: 'y', into: 1, wall: 180, entrance: true });
        for (const h of l.halls) keep.push([h.x0, h.y0 - KEEP, h.x1, h.y0]);
      }
      const room = Room(r, r.type === 'living' ? boxes : [], keep);
      room.doors = mine; room.rect = r.rect;
      return room;
    });
  }

  function document(l, walls, items, finish, name) {
    const doc = P.expand(P.blank('free', name, l.W, l.D, 2.8));
    walls.forEach((w, i) => doc.walls.push(Object.assign({ id: -1 - i }, w, { openings: w.openings.map((o) => Object.assign({}, o)) })));
    doc.wallsKnown = true;
    doc.finish = Object.assign({}, finish);
    items.forEach((i, k) => doc.items.push({ id: k + 1, model: i.model, x: r2(i.x), y: r2(i.y), z: r2(i.z), angle: P.angle360(i.a), flags: 0 }));
    return doc;
  }
  function nameRooms(l) {
    let n = 1;
    for (const r of l.rooms) r.name = r.type === 'bedroom' ? 'Bedroom ' + (++n) : NAMES[r.type];
    if (l.rooms.filter((r) => r.type === 'bathroom').length > 1) { let k = 0; for (const r of l.rooms) if (r.type === 'bathroom') r.name = 'Bathroom ' + (++k); }
    const studio = !l.rooms.some((r) => r.type === 'main'), open = !l.rooms.some((r) => r.type === 'kitchen');
    l.livingName = studio ? 'Studio' : open ? 'Living room and kitchen' : 'Living room';
  }

  const FURNISH = { main: furnishBedroom, bedroom: furnishBedroom, bathroom: furnishBathroom, ensuite: furnishBathroom, toilet: furnishBathroom, office: furnishOffice, dressing: furnishDressing, kitchen: furnishKitchen };

  // Furnishes a layout and checks the result. kept: { room name: [items] } of locked rooms. -> { proposal } or { reason }.
  // First with the windows and doors asked for; a home that only stands without them is still proposed, and says so.
  function build(l, q, seed, keep) {
    const r = furnish(l, q, seed, keep);
    if (r.proposal || (q.windows === 'none' && q.doors === false)) return r;
    const plain = furnish(l, Object.assign({}, q, { windows: 'none', doors: false }), seed, keep);
    if (!plain.proposal) return r;
    plain.proposal.request.windows = q.windows; plain.proposal.notes.push((q.windows === 'none' ? 'No inner doors' : 'No windows and no inner doors') + ': with them this home did not pass the checks.');
    return plain;
  }
  function furnish(l, q, seed, keep) {
    const rng = Random(seed), S = STYLES[q.style], k = keep || {};
    if (!l.livingName) nameRooms(l);
    const finish = k.finish || S.finish[Math.floor(rng() * S.finish.length)], limit = q.maxWeight || Math.min(P.WEIGHT_SEEN, P.HOME_MOST - P.UNSEEN), notes = [];
    let walls = k.walls || wallsOf(l, q.style, false);
    // a large home is already close to what the game was seen to hold: lighter partitions, and less furniture
    const bare = P.weight(document(l, walls, [], finish, 'x')), wanted = 14 + 9 * (q.bedrooms + 1) + 6 * q.bathrooms;
    if (!k.walls && bare + wanted > limit) walls = wallsOf(l, q.style, true);
    const rooms = shell(l, walls), made = {};
    const c = { style: S, name: q.style, level: DENSITY[q.density], rng, ease: (items) => {
      const doc = document(l, walls, items, finish, 'x'), w = walkable(doc);
      if (!w.ok || w.blocked.length) return { ok: false, blocked: w.blocked.length, tight: 0 };
      const e = walkable(doc, { radius: 0.4 });
      return { ok: true, blocked: 0, tight: e.blocked.length + e.islands.filter((i) => i.area > 2).length };
    } };
    const kitchen = l.rooms.find((r) => r.type === 'kitchen');
    // the windows are thought of before the furniture: what is tall goes elsewhere if the room can be furnished that way
    const locked = k.items ? [].concat(...Object.values(k.items)) : [], wished = windowsFor(l, locked, q.windows).map((o) => {
      const c = P.Windows.KINDS[o.kind], [a, b] = P.Windows.ends(o), D = 0.33, at = { f: [a, 0, b, D], b: [a, l.D - D, b, l.D], l: [-l.W / 2, a, D - l.W / 2, b], r: [l.W / 2 - D, a, l.W / 2, b] }[o.wall];
      return at.concat(c.sill + 0.001, c.head || HEIGHT);
    });
    for (let n = 0; n < rooms.length; n++) {
      let room = rooms[n];
      if (k.items && k.items[room.name]) { room.items = k.items[room.name].map((i) => Object.assign({ level: 0, tag: i.tag || 'kept' }, i)); made[room.name] = room; continue; }
      const needs = { bed: !l.rooms.some((r) => r.type === 'main'), kitchen: !kitchen, near: kitchen ? [kitchen.x0, kitchen.y0, kitchen.x1, kitchen.y1] : null };
      const work = (r) => (r.type === 'living' ? furnishLiving(r, c, needs) : FURNISH[r.type](r, c));
      room.glass = wished.filter((g) => hit(g, [room.x0, room.y0, room.x1, room.y1], 0.05));
      let why = work(room);
      if (room.glass.length && (why || room.noSofa)) {                  // furniture first after all
        const other = shell(l, walls)[n], no = work(other);
        if (!no && (why || !other.noSofa)) { why = null; room = rooms[n] = other; } else why = why && no;
      }
      if (why) return { reason: why[0].toUpperCase() + why.slice(1) + '.' };
      made[room.name] = room;
    }
    // what stands there, room by room: every piece knows its room and how much it matters
    let items = [].concat(...rooms.map((r) => r.items.map((i) => Object.assign({ room: r.name }, i))));
    // (a group goes whole when it loses a piece it cannot do without: never chairs without their table)
    const take = (n) => { const i = items[n]; items = i.level === 0 && i.group ? items.filter((o) => o.group !== i.group || o.room !== i.room) : items.filter((o) => o !== i); return i; };
    const drop = (test) => { for (let i = items.length - 1; i >= 0; i--) if (test(items[i])) return take(i); return null; };
    const spare = () => drop((i) => i.level === 2) || drop((i) => i.level === 1 && i.z > 0.3) || drop((i) => i.level === 1 && (i.rug || i.thin)) || drop((i) => /vase|picture|curtain|mirror|reading|rail|entrance|sideboard|shelf|dresser|pendant|decor/.test(i.tag)) || drop((i) => i.level === 1) || (q.bedrooms > 0 ? drop((i) => i.tag === 'desk') : null);
    // weight, then money: extras go first, the smallest things before the large ones
    let windows = windowsFor(l, items, q.windows), dropped = 0, lost = 0;
    if (q.doors !== false) walls = doorsFor(l, walls, items, q.style);
    const dressed = () => { const f = Object.assign({}, finish); delete f.windows; if (windows.length) f.windows = P.Windows.format(windows); return f; };
    let doc = document(l, walls, items, dressed(), 'x');
    const heavy = () => { doc = document(l, walls, items, dressed(), 'x'); return P.weight(doc) > limit; };
    // small extras go first, then the last windows: only then the furniture that counts
    while (heavy()) { if (drop((i) => i.level === 2)) dropped++; else if (windows.length > 1) { windows.pop(); lost++; } else break; }
    const shellWeight = P.weight(doc) - items.length;
    while (shellWeight + items.length > limit) { if (!spare()) return { reason: 'Too heavy for the game: the home and its basic furniture make about ' + (shellWeight + items.length) + ' objects, and homes of up to ' + limit + ' were seen working.' }; dropped++; }
    const spent = () => sum(items, (i) => priceOf(i.model, S.factor)), home = roomPrice(l.W, l.D);
    const purse = Math.min(q.budget ? q.budget - home : Infinity, q.furnitureBudget || Infinity);
    while (spent() > purse) {  if (!spare()) return { reason: 'Over budget: the basic furniture alone comes to ' + money(spent()) + ' and ' + money(Math.max(0, purse)) + ' is left for it.' }; dropped++; }
    if (dropped) { items = tidy(items); notes.push(dropped + ' extras were left out to stay within the ' + (purse < Infinity ? 'budget' : 'weight the game was seen to hold') + '.'); }
    if (lost) notes.push((windows.length ? 'Some windows were' : 'The windows were') + ' left out to stay within the weight the game was seen to hold.');
    else if (q.windows !== 'none' && !windows.length) notes.push('No window: something stands along every outer wall that could take one.');
    const title = l.title, name = 'Auto Design - ' + S.name + ', ' + sizeText(l.W, l.D);
    // the last word is to the Studio's own checks; an extra in the way is taken out, at most a few times
    let project, faults;
    for (let pass = 0; pass < 8; pass++) {
      doc = document(l, walls, items, dressed(), name);
      doc.names = rooms.map((r) => ({ x: r2((r.rect.x0 + r.rect.x1) / 2), y: r2((r.rect.y0 + r.rect.y1) / 2), z: 0, name: r.name }));
      const living = doc.names[doc.names.length - 1], box = l.boxes.find((b) => living.x > b.x0 - 0.2 && living.x < b.x1 + 0.2 && living.y > b.y0 - 0.2 && living.y < b.y1 + 0.2);
      if (box) { living.x = 0; living.y = 0.6; }
      doc.meta = { app: 'VCL Studio', note: 'Made by Auto Design (' + title + ', seed ' + q.seed + '). Checked offline, not seen in the game.' };
      project = P.pack(doc);
      faults = check(project, Object.assign({}, q, { expect: rooms }));
      if (!faults.length) break;
      const hole = faults.find((f) => f.window !== undefined), leaf = faults.find((f) => f.door);
      if (hole || leaf) { if (hole) windows.splice(hole.window, 1); else delete walls[leaf.door[0]].openings[leaf.door[1]].door; continue; }
      const near = faults.find((f) => f.at), id = faults.find((f) => f.item);
      const extra = (i) => i.level > 0 || !/bed|kitchen|sink|toilet|tub|lounge|storage|kept|dining/.test(i.tag);
      let index = -1;
      if (id && extra(items[id.item - 1])) index = id.item - 1;
      else if (near) { let far = 2.5; items.forEach((i, n) => { if (!extra(i) || i.rug || i.z > 1.5) return; const g = gap(i.box || local(i), [near.at[0], near.at[1], near.at[0], near.at[1]]); if (g < far) { far = g; index = n; } }); }
      if (index < 0) return { reason: faults[0].text };
      take(index); items = tidy(items);
    }
    if (faults.length) return { reason: faults[0].text };
    if (!rooms.some((r) => r.hasTable) && !k.items) notes.push('No room for a dining table.');
    if (rooms.some((r) => r.noSofa)) notes.push('No room for a sofa facing a screen: the screen hangs on a wall.');
    const cost = costOf(project, q.style), measure = survey(project, rooms.map((r) => r.rect));
    const proposal = {
      id: 'ad-' + hash(JSON.stringify([q.seed, l.family, project.items, project.walls])).toString(16), title, style: q.style, seed: q.seed, project,
      request: { width: l.W, depth: l.D, bedrooms: q.bedrooms, bathrooms: q.bathrooms, kitchen: q.kitchen, style: q.style, density: q.density, windows: q.windows, budget: q.budget || null, furnitureBudget: q.furnitureBudget || null, seed: q.seed, count: q.count },
      layout: { family: l.family, title, W: l.W, D: l.D, rooms: l.rooms, walls, living: l.living, livingName: l.livingName, boxes: l.boxes, halls: l.halls },
      rooms: rooms.map((r) => ({ name: r.name, type: r.type, area: measure.areas[r.name], x0: r.rect.x0, y0: r.rect.y0, x1: r.rect.x1, y1: r.rect.y1, items: items.map((i, n) => (i.room === r.name ? n : -1)).filter((n) => n >= 0) })),
      objects: project.items.length, weight: P.weight(P.expand(project)), cost, longestWalk: measure.longest, walks: measure.walks, notes,
    };
    return { proposal };
  }
  // A thing whose support was taken away goes too.
  function tidy(items) {
    return items.filter((i) => i.z < 0.3 || i.tag === 'kept' || /art|canvas|_tv_0[45]|coathooks|cabinet|hood|pendant|kitchen_low|wall/.test(i.model) || items.some((o) => o !== i && o.box && i.box && hit(o.box, i.box, 0.01) && Math.abs(o.box[5] - i.box[4]) < 0.25 && o.box[4] < 0.1));
  }

  // ---- windows and inner doors -----------------------------------------------------------------------------------------------
  const edgesOf = (l) => ({ x0: -l.W / 2, x1: l.W / 2, y0: 0, y1: l.D }), PRIVATE = /^(main|bedroom|bathroom|ensuite|toilet)$/;
  // The room of the layout a point is in; null in a box that is no room.
  function roomAt(l, x, y) {
    const within = (r) => x > r.x0 && x < r.x1 && y > r.y0 && y < r.y1, r = l.rooms.find(within);
    if (r) return r;
    return x < -l.W / 2 || x > l.W / 2 || y < 0 || y > l.D || l.boxes.some(within) ? null : LIVING;
  }
  const LIVING = { type: 'living' };
  // Openings for the living room and the bedrooms, on outer walls where nothing tall stands: entries of P.Windows. The
  // middle of the room's own stretch of wall is best, the entrance wall comes last, and a curtain that already hangs
  // there is dressed with its window.
  function windowsFor(l, items, wish) {
    const W = P.Windows, room = { w: l.W, d: l.D }, list = [], want = WINDOWS[wish], blocks = {}, hung = {};
    if (!want.living) return list;
    for (const wall of Object.keys(W.WALLS)) { blocks[wall] = []; hung[wall] = []; }
    for (const i of items) {
      const b = local(i), e = defOf(i.model), cloth = e && e.sub === 'curtains';
      if (RUG.test(i.model) || b[5] < 0.05) continue;
      for (const [wall, far, from, to] of [['f', b[1], b[0], b[2]], ['b', l.D - b[3], b[0], b[2]], ['l', b[0] + l.W / 2, b[1], b[3]], ['r', l.W / 2 - b[2], b[1], b[3]]]) if (far < 0.32) (cloth ? hung : blocks)[wall].push({ from, to, low: b[4], high: b[5] });
    }
    const point = (wall, s, deep) => (wall === 'f' ? [s, deep] : wall === 'b' ? [s, l.D - deep] : wall === 'l' ? [-l.W / 2 + deep, s] : [l.W / 2 - deep, s]);
    const best = (r, kinds) => {
      for (const kind of kinds) {
        const k = W.KINDS[kind], half = k.width / 2; let found = null;
        for (const wall of ['b', 'l', 'r', 'f']) {
          const [lo, hi] = W.span(wall, room), mine = [];
          for (let s = lo + 0.05; s < hi; s += 0.1) if (roomAt(l, ...point(wall, s, 0.3)) === r) mine.push(s);
          if (!mine.length) continue;
          for (let n = Math.ceil((lo + half) / 0.05); n * 0.05 <= hi - half + 1e-6; n++) {
            const at = r2(n * 0.05), a = at - half, b = at + half, o = { wall, at, kind, dress: 'n' };
            // (a partition ends 0.15 m or more away: the opening is all in one room)
            if (![a - 0.15, a + half * 0.5, at, at + half * 0.5, b + 0.15].every((s) => roomAt(l, ...point(wall, clamp(s, lo + 0.05, hi - 0.05), 0.3)) === r)) continue;
            if (blocks[wall].some((q) => q.to > a - 0.05 && q.from < b + 0.05 && q.high > k.sill && q.low < (k.head || HEIGHT))) continue;
            const cloth = hung[wall].filter((q) => q.to > a && q.from < b), over = cloth.some((q) => Math.abs((q.from + q.to) / 2 - at) < 0.35);
            if (cloth.length && !over) continue;
            // the middle of the free stretch this place is in
            let from = at, to = at; const free = (s) => mine.some((v) => Math.abs(v - s) < 0.06); while (free(from - 0.1)) from -= 0.1; while (free(to + 0.1)) to += 0.1;
            const cost = Math.abs((from + to) / 2 - at) + (wall === 'f' ? 6 : 0) - (over ? 3 : 0);
            if (found && cost >= found.cost - 1e-9) continue;
            if (W.problem(o, list, room) || W.piers(list.concat(o)).length > W.piers(list).length) continue;
            if (!cloth.length && (kind === 'w' || (kind === 'g1' && r.type !== 'living'))) o.dress = 'c';
            found = { o, cost };
          }
        }
        if (found) return found.o;
      }
      return null;
    };
    const rooms = [LIVING].concat(l.rooms.filter((r) => /^(main|bedroom)$/.test(r.type))), count = new Map();
    // one each first, then the others
    for (let turn = 0; turn < 3; turn++) for (const r of rooms) {
      if (list.length >= W.MAX || (count.get(r) || 0) !== turn || turn >= (r === LIVING ? want.living : want.bedroom)) continue;
      const o = best(r, r !== LIVING ? (wish === 'many' && turn === 0 ? ['b', 'w'] : ['w']) : turn ? want.next : want.first);
      if (o) { list.push(o); count.set(r, turn + 1); }
    }
    return list;
  }
  // Can the leaf of a door turn all the way: nothing it would hit, no outer wall, no other partition.
  function swings(w, built, door, items, blocks, l) {
    const d = P.Doors.place(w, built, door);
    if (d.code) return false;
    const close = (b) => Math.hypot(b.x - d.hinge[0], b.y - d.hinge[1]) < d.m.w + Math.hypot(b.hx, b.hy), near = items.filter(close), walls = blocks.filter((b) => b.wall !== w && close(b));
    for (const open of d.opened) for (let k = 1; k <= 30; k++) {               // every 3 degrees: 6 cm at the end of the leaf
      const a = d.closed + (open - d.closed) * k / 30, m = d.m.w / 2, leaf = { x: d.hinge[0] + Math.cos(a) * m, y: d.hinge[1] + Math.sin(a) * m, hx: m, hy: 0.03, a, zmin: 0.02, zmax: d.m.h };
      const tip = [d.hinge[0] + Math.cos(a) * d.m.w, d.hinge[1] + Math.sin(a) * d.m.w];
      if (tip[0] < -l.W / 2 || tip[0] > l.W / 2 || tip[1] < 0 || tip[1] > l.D || near.some((b) => P.overlap(b, leaf, 0.005)) || walls.some((b) => P.overlap(b, leaf, 0.01))) return false;
    }
    return true;
  }
  // The solid stretches of the partitions, as boxes that know their wall.
  function stretches(walls, size) {
    const out = [];
    for (const w of walls) {
      const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, b = P.wallBuilt(w, size);
      for (const [p, q] of b.runs) out.push({ wall: w, x: w.x1 + ux * (p + q) / 2, y: w.y1 + uy * (p + q) / 2, hx: (q - p) / 2, hy: b.thick / 2, a: Math.atan2(uy, ux), zmin: 0, zmax: HEIGHT });
    }
    return out;
  }
  const solidBoxes = (items) => items.filter((i) => !RUG.test(i.model)).map((i) => P.footprint(defOf(i.model), { x: i.x, y: i.y, z: i.z, angle: i.a === undefined ? i.angle : i.a })).filter((b) => b.zmax > 0.05);
  const LEAF = { modern: 'modern', luxury: 'dark', minimalist: 'white', coastal: 'white', classic: 'oak', industrial: 'dark' };
  // The same walls with a door in each opening of a bedroom or a bathroom, where the leaf can turn: into that room if it can.
  function doorsFor(l, walls, items, style) {
    const size = { w: l.W, d: l.D }, out = walls.map((w) => Object.assign({}, w, { openings: w.openings.map((o) => { const c = Object.assign({}, o); delete c.door; return c; }) })), solid = solidBoxes(items), blocks = stretches(out, size);
    for (const w of out) {
      const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, built = P.wallBuilt(w, size);
      w.openings.forEach((o, i) => {
        const b = built.openings[i], m = b.at + b.width / 2, side = (n) => roomAt(l, w.x1 + ux * m - uy * n, w.y1 + uy * m + ux * n), left = side(0.5), right = side(-0.5), rooms = [left, right].filter((r) => r && PRIVATE.test(r.type));
        if (!rooms.length || left === right) return;
        const wet = rooms.find((r) => /bath|ensuite|toilet/.test(r.type)), home = wet || rooms[0], into = home === left ? 'in' : 'out', models = (wet ? ['bath', 'white'] : [LEAF[style] || 'oak', 'oak', 'white']).concat('slim');
        for (const model of models) for (const swing of [into, into === 'in' ? 'out' : 'in']) for (const hinge of ['left', 'right']) { const door = { model, hinge, swing, open: false }; if (!o.door && swings(w, b, door, solid, blocks, l)) o.door = door; }
      });
    }
    return out;
  }

  // Circulation, with every partition as thick as a site panel: stricter than the home as it is drawn, so that it can still
  // be walked through once its partitions are given a thicker finish.
  function walkable(doc, opts) { return P.walk(Object.assign({}, doc, { walls: doc.walls.map((w) => Object.assign({}, w, { style: 'a' })) }), doc.floors[0], defOf, Object.assign({ min: 0.35 }, opts)); }

  // ---- checks ---------------------------------------------------------------------------------------------------------------
  // What is wrong with a home: [{ code, text, at, item }] (empty: nothing). q may hold budget, furnitureBudget, style, maxWeight.
  function check(project, q) {
    const o = q || {}, out = [], bad = (code, text, more) => out.push(Object.assign({ code, text }, more));
    const res = P.check(JSON.parse(JSON.stringify(project)));
    if (!res.ok) { bad('project', P.MESSAGES[res.code] || res.code); return out; }
    const doc = P.expand(project), size = P.roomOf(doc), floor = doc.floors[0];
    for (const w of doc.walls) {
      const code = P.wallCheck(w);
      if (code) bad('partition', P.WALL_MESSAGES[code] || code); else if (!P.wallInside(doc.zones, w)) bad('partition', 'A partition ends outside the home.');
    }
    if (out.length) return out;
    const label = (i) => { const d = defOf(i.model); return d ? d.name : i.model; };
    const boxes = doc.items.map((i) => P.footprint(defOf(i.model), i));
    doc.items.forEach((i, n) => {
      if (!defOf(i.model)) bad('model', i.model + ' is not in the catalogue.', { item: n + 1 });
      else if (!P.boxInside(doc.zones, boxes[n], 0.001)) bad('outside', label(i) + ' goes through an outer wall.', { item: n + 1 });
    });
    for (const t of P.twins(doc.items)) bad('twin', label(t.item) + ' stands on the spot of another one: the game would leave it out.', { item: doc.items.indexOf(t.item) + 1 });
    const a = P.audit(doc, defOf);
    doc.items.forEach((i, n) => {
      if (a.overlapping.has(i.id)) bad('overlap', label(i) + ' cuts into another piece.', { item: n + 1 });
      if (a.floating.has(i.id)) bad('floating', label(i) + ' is held by nothing.', { item: n + 1 });
    });
    for (const w of doc.walls) {
      const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, b = P.wallBuilt(w, size);
      for (const [p, r] of b.runs) {
        const m = (p + r) / 2, wall = { x: w.x1 + ux * m, y: w.y1 + uy * m, hx: (r - p) / 2, hy: b.thick / 2 - 0.01, a: Math.atan2(uy, ux), zmin: 0, zmax: 2.7 };
        doc.items.forEach((i, n) => { if (!RUG.test(i.model) && P.overlap(boxes[n], wall, 0.005)) bad('wall', label(i) + ' cuts into a partition.', { item: n + 1 }); });
      }
      for (const d of b.openings) {                                                  // a bed right in front of a doorway
        const m = d.at + d.width / 2, x = w.x1 + ux * m, y = w.y1 + uy * m, front = { x, y, hx: d.width / 2 - 0.02, hy: 0.85, a: Math.atan2(uy, ux), zmin: 0, zmax: 2 };
        doc.items.forEach((i, n) => { if (/_bed_/.test(i.model) && P.overlap(boxes[n], front, 0.01)) bad('door', 'A bed stands in front of a doorway.', { item: n + 1 }); });
      }
    }
    // windows the game would refuse or that something stands in front of, and doors that cannot turn
    const written = P.Windows.parse(doc.finish.windows).list, home = { W: size.w, D: size.d };
    for (const b of P.Windows.audit(written, size).bad) bad('window', 'A window is not possible there: ' + P.Windows.MESSAGES[b.why] + '.', { window: written.indexOf(b.entry) });
    for (const c of P.Windows.covered(written, doc.items, defOf, edgesOf(home), 0)) bad('window', label(doc.items.find((i) => i.id === c.id)) + ' stands in front of a window.', { window: c.index });
    for (const c of P.Windows.split(written, doc.walls, edgesOf(home))) bad('window', 'A partition ends in a window.', { window: c.index });
    const solid = solidBoxes(doc.items), blocks = stretches(doc.walls, size);
    doc.walls.forEach((w, n) => { const b = P.wallBuilt(w, size); w.openings.forEach((d, k) => { if (d.door && !swings(w, b.openings[k], d.door, solid, blocks, home)) bad('leaf', 'A door cannot open all the way.', { door: [n, k] }); }); });
    let w = walkable(doc);
    if (w.ok && !w.blocked.length) w = P.walk(doc, floor, defOf);                 // and as it is drawn
    if (w.entryBlocked) bad('walk', 'The entrance is blocked.', { at: [0, 0.5] });
    for (const i of w.islands) bad('walk', 'A part of the floor of ' + i.area + ' m2 cannot be reached from the entrance.', { at: [i.x, i.y] });
    for (const b of w.blocked || []) bad('walk', 'A doorway is obstructed.', { at: [b.x, b.y] });
    const weight = P.weight(doc), limit = o.maxWeight || P.WEIGHT_SEEN;
    if (weight > limit) bad('weight', weight + ' objects: more than the ' + limit + ' seen working in the game.');
    const cost = costOf(project, o.style);
    if (o.budget && cost.total > o.budget) bad('budget', 'It costs ' + money(cost.total) + ', over the budget of ' + money(o.budget) + '.');
    if (o.furnitureBudget && cost.furniture > o.furnitureBudget) bad('budget', 'The furniture costs ' + money(cost.furniture) + ', over its budget of ' + money(o.furnitureBudget) + '.');
    if (o.expect) {
      const seen = P.rooms(doc, floor);
      for (const r of o.expect) if (!seen.some((s) => s.name === r.name)) bad('rooms', r.name + ' is not a closed room of its own.');
    }
    return out;
  }

  // Areas of the named rooms (P.rooms), and how far each one is on foot from the entrance (the middle of its free floor).
  function survey(project, rects) {
    const doc = P.expand(project), areas = {}, walks = {}, cell = 0.1, z = doc.zones[0], nx = Math.round(z.hx * 2 / cell), ny = Math.round(z.hy * 2 / cell), x0 = z.x - z.hx, y0 = z.y - z.hy;
    for (const r of P.rooms(doc, doc.floors[0])) if (r.name) areas[r.name] = r.area;
    const wall = new Uint8Array(nx * ny), fill = (b) => { for (let j = Math.max(0, Math.floor((b[1] - y0) / cell)); j < Math.min(ny, Math.ceil((b[3] - y0) / cell)); j++) for (let i = Math.max(0, Math.floor((b[0] - x0) / cell)); i < Math.min(nx, Math.ceil((b[2] - x0) / cell)); i++) wall[j * nx + i] = 1; };
    const grow = 0.2;
    for (const i of doc.items) { const b = around(P.footprint(defOf(i.model), i)); if (b[5] > P.WALK.LOW && b[4] < P.WALK.HIGH) fill([b[0] - grow, b[1] - grow, b[2] + grow, b[3] + grow]); }
    for (const w of doc.walls) { const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L; for (const [a, b] of P.wallBuilt(w, P.roomOf(doc)).runs) { const p = [w.x1 + ux * a, w.y1 + uy * a, w.x1 + ux * b, w.y1 + uy * b]; fill([Math.min(p[0], p[2]) - grow, Math.min(p[1], p[3]) - grow, Math.max(p[0], p[2]) + grow, Math.max(p[1], p[3]) + grow]); } }
    // distances on the grid, diagonals counted 1.41: buckets of one cell, so the order of visit is by distance
    const dist = new Float32Array(nx * ny).fill(Infinity), start = Math.floor(0.5 / cell) * nx + Math.floor((0 - x0) / cell), buckets = [[start]];
    dist[start] = 0;
    for (let k = 0; k < buckets.length; k++) for (const at of buckets[k] || []) {
      if (Math.floor(dist[at]) < k) continue;
      const i = at % nx, j = (at - i) / nx;
      for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) {
        if ((!di && !dj) || i + di < 0 || j + dj < 0 || i + di >= nx || j + dj >= ny) continue;
        const to = at + dj * nx + di, v = dist[at] + (di && dj ? 1.4142 : 1);
        if (wall[to] || v >= dist[to] - 1e-3) continue;
        dist[to] = v; const b = Math.floor(v); (buckets[b] = buckets[b] || []).push(to);
      }
    }
    for (let k = 0; k < buckets.length; k++) if (!buckets[k]) buckets[k] = [];
    let longest = 0;
    const doors = doc.names;
    rects.forEach((r, n) => {
      const list = [];
      for (let j = Math.max(0, Math.ceil((r.y0 - y0) / cell)); j < Math.min(ny, (r.y1 - y0) / cell); j++) for (let i = Math.max(0, Math.ceil((r.x0 - x0) / cell)); i < Math.min(nx, (r.x1 - x0) / cell); i++) { const v = dist[j * nx + i]; if (v < Infinity) list.push(v); }
      list.sort((a, b) => a - b);
      const v = list.length ? Math.round(list[Math.floor(list.length / 2)] * cell * 10) / 10 : null;
      if (doors[n]) walks[doors[n].name] = v;
      if (v > longest) longest = v;
    });
    return { areas, walks, longest };
  }

  // ---- the public functions --------------------------------------------------------------------------------------------------
  // How much two homes differ, 0 to 1: the share of the floor that belongs to another kind of room.
  function difference(a, b) {
    const la = a.layout || a, lb = b.layout || b, at = (l, u, v) => {
      const x = -l.W / 2 + u * l.W, y = v * l.D, r = l.rooms.find((q) => x >= q.x0 && x < q.x1 && y >= q.y0 && y < q.y1);
      return r ? (r.type === 'main' ? 'bedroom' : r.type === 'ensuite' ? 'bathroom' : r.type) : 'living';
    };
    let n = 0;
    for (let i = 0; i < 20; i++) for (let j = 0; j < 20; j++) if (at(la, (i + 0.5) / 20, (j + 0.5) / 20) !== at(lb, (i + 0.5) / 20, (j + 0.5) / 20)) n++;
    return n / 400;
  }
  const DIFFERENT = 0.12;

  // The smallest home with the same proportions that takes the request: the way out offered with a refusal.
  function enough(q, w, d) {
    const ratio = clamp(w / d, 0.8, 1.6);
    for (let area = Math.max(12, w * d); area <= 625; area *= 1.06) {
      const h = Math.round(Math.sqrt(area / ratio) / LIMITS.step) * LIMITS.step, v = Math.round(area / h / LIMITS.step) * LIMITS.step;
      if (v > LIMITS.max || h > LIMITS.max) break;
      if (v * h > w * d && layouts(q, v, h, Random('size')).length >= 3) return [v, h];
    }
    return null;
  }

  // The largest home inside w x d that takes the program: for a volume larger than its rooms can fill.
  function smallerHome(q, w, d) {
    const list = [];
    for (let v = w; v >= Math.max(4, w - 8); v -= LIMITS.step) for (let h = d; h >= Math.max(4, d - 8); h -= LIMITS.step) if (v * h < w * d && v * h >= 35) list.push([v, h]);
    list.sort((a, b) => b[0] * b[1] - a[0] * a[1] || b[0] - a[0]);
    const step = Math.max(1, Math.floor(list.length / 45));
    for (let i = 0; i < list.length; i += step) if (layouts(q, list[i][0], list[i][1], Random('size')).length >= 3) return list[i];
    return null;
  }

  function generate(request) {
    const n = normalise(request || {}), rejected = [];
    const no = (problem) => ({ ok: false, problem, notes: n.notes || [], proposals: [], rejected });
    if (n.problem) return no(n.problem);
    const { q, sizes } = n, rng = Random('plan ' + q.seed);
    if (!defOf('prop_am_bed_queen_03a')) return no('The furniture catalogue is not loaded.');
    if (q.budget) {
      const least = Math.min(...sizes.map(([w, d]) => roomPrice(w, d)));
      if (least >= q.budget) return no('The home alone costs ' + money(least) + ' (' + money(LIMITS.rate) + ' per m2 in the game), over the budget of ' + money(q.budget) + '. That budget pays for about ' + Math.floor(q.budget / LIMITS.rate) + ' m2, unfurnished.');
    }
    const all = [];
    for (const [w, d] of sizes) all.push(...layouts(q, w, d, rng));
    const what = (q.bedrooms ? q.bedrooms + ' bedroom' + (q.bedrooms > 1 ? 's' : '') : 'a studio') + ', ' + q.bathrooms + ' bathroom' + (q.bathrooms > 1 ? 's' : '') + ' and ' + (q.kitchen === 'open' ? 'an open' : 'a closed') + ' kitchen';
    const [W, D] = sizes[0] || [0, 0];
    if (!all.length) {
      const none = 'No layout puts ' + what + ' in ' + sizeText(W, D) + ' (' + W * D + ' m2) with rooms of a decent size. ';
      const less = smallerHome(q, W, D), more = less ? null : enough(q, W, D);
      return no(none + (less ? 'The rooms would be too large or too long: ' + sizeText(less[0], less[1]) + ' takes them, or ask for more rooms.'
        : more ? 'The smallest home of about that shape that takes them is around ' + sizeText(more[0], more[1]) + ' (' + more[0] * more[1] + ' m2).' : 'Try more bedrooms, or a smaller or less elongated home.'));
    }
    for (const l of all) l.rank = l.score + rng() * 0.9;
    all.sort((a, b) => b.rank - a.rank);
    const proposals = [], tried = [];
    // the best on paper, then whatever is good and different enough: a family already shown has to be clearly better
    const kin = (f) => (f === 'right' ? 'left' : f), pool = new Set(all), floor = all[0].score - 5;
    while (pool.size && proposals.length < q.count && tried.length < 8 + q.count * 6) {
      let best = null, top = -Infinity;
      for (const l of pool) {
        if (l.score < floor || proposals.some((p) => difference(p, l) < DIFFERENT)) { pool.delete(l); continue; }
        const v = l.rank - 2.4 * proposals.filter((p) => kin(p.layout.family) === kin(l.family)).length - 0.5 * tried.filter((t) => t.failed && t.family === l.family).length;
        if (v > top) { top = v; best = l; }
      }
      if (!best) break;
      pool.delete(best); tried.push(best);
      const r = build(best, q, 'home ' + q.seed + ' ' + tried.length);
      if (r.proposal) proposals.push(r.proposal);
      else { best.failed = true; rejected.push({ title: best.title + ', ' + sizeText(best.W, best.D), reason: r.reason }); for (const l of pool) if (l.family === best.family && difference(l, best) < 0.03) pool.delete(l); }
    }
    if (!proposals.length) {
      const why = rejected.map((r) => r.reason), common = why.find((v) => /^Over budget/.test(v)) || why.slice().sort((a, b) => why.filter((v) => v === b).length - why.filter((v) => v === a).length)[0];
      return no('No home of ' + sizeText(W, D) + ' with ' + what + ' passed every check. The most frequent reason: ' + common);
    }
    if (proposals.length < q.count) n.notes.push('Only ' + proposals.length + ' really different ' + (proposals.length > 1 ? 'homes fit' : 'home fits') + ' this request.');
    return { ok: true, problem: null, notes: n.notes, proposals, rejected };
  }

  // Another version of a proposal. change: { seed, lock: [room names, 'layout', 'finish'], and any field of the request }.
  // project (optional): the home as the player has changed it since; the locked rooms keep the furniture found there.
  function regenerate(proposal, change, project) {
    const ch = Object.assign({}, change), lock = [].concat(ch.lock || []), names = proposal.rooms.map((r) => r.name);
    delete ch.lock;
    if (ch.seed === undefined) ch.seed = proposal.seed + 1;
    const unknown = lock.filter((n) => n !== 'layout' && n !== 'finish' && !names.includes(n));
    const request = Object.assign({}, proposal.request, ch);
    if (unknown.length) return { ok: false, problem: 'This home has no room called ' + unknown.join(', ') + '.', notes: [], proposals: [], rejected: [] };
    const rooms = lock.filter((n) => names.includes(n)), doc = P.expand(project || proposal.project), finish = lock.includes('finish') ? doc.finish : null;
    if (!rooms.length && !lock.includes('layout')) {
      const r = generate(request);
      // (the materials are kept; the windows belong to the new rooms)
      if (finish) for (const p of r.proposals) { const f = Object.assign({}, finish), w = (p.project.finish || {}).windows; delete f.windows; if (w) f.windows = w; p.project.finish = f; p.weight = P.weight(P.expand(p.project)); }
      return r;
    }
    // a locked room only makes sense between the same walls: the layout stays too
    const n = normalise(request);
    if (n.problem) return { ok: false, problem: n.problem, notes: [], proposals: [], rejected: [] };
    for (const k of ['width', 'depth', 'bedrooms', 'bathrooms', 'kitchen']) if (request[k] !== proposal.request[k]) return { ok: false, problem: 'The ' + k + ' cannot change while the layout or a room is locked.', notes: [], proposals: [], rejected: [] };
    const l = JSON.parse(JSON.stringify(proposal.layout)), items = {};
    for (const name of rooms) {
      const r = proposal.rooms.find((v) => v.name === name), holes = name === l.livingName ? l.rooms : [];
      const inside = (b, i) => i.x >= b.x0 && i.x <= b.x1 && i.y >= b.y0 && i.y <= b.y1;
      items[name] = doc.items.filter((i) => { const m = mid(around(P.footprint(defOf(i.model), i))), at = { x: m[0], y: m[1] }; return inside(r, at) && !holes.some((b) => inside(b, at)); })
        .map((i) => { const o = { model: i.model, x: i.x, y: i.y, z: i.z, a: i.angle }; o.box = local(o); return o; });
    }
    const out = [], rejected = [], seen = new Set([JSON.stringify(proposal.project.items)]);
    for (let k = 0; k < n.q.count * 2 && out.length < n.q.count; k++) {
      const r = build(l, n.q, 'again ' + n.q.seed + ' ' + k, { walls: l.walls, items, finish });
      if (!r.proposal) { rejected.push({ title: l.title, reason: r.reason }); continue; }
      const key = JSON.stringify(r.proposal.project.items);
      if (!seen.has(key)) { seen.add(key); out.push(r.proposal); }
    }
    return out.length ? { ok: true, problem: null, notes: [], proposals: out, rejected } : { ok: false, problem: 'Nothing else fits around what is locked' + (rejected[0] ? ': ' + rejected[0].reason : '.'), notes: [], proposals: [], rejected };
  }

  // Side by side: { titles, rooms: [{ name, areas: [m2 or null] }], objects, weight, furniture, total, longestWalk, best: { ... index } }.
  function compare(list) {
    const names = [];
    for (const p of list) for (const r of p.rooms) if (!names.includes(r.name)) names.push(r.name);
    const col = (f) => list.map(f), least = (v) => v.indexOf(Math.min(...v));
    const out = { titles: col((p) => p.title), rooms: names.map((name) => ({ name, areas: col((p) => { const r = p.rooms.find((q) => q.name === name); return r ? r.area : null; }) })),
      objects: col((p) => p.objects), weight: col((p) => p.weight), furniture: col((p) => p.cost.furniture), total: col((p) => p.cost.total), longestWalk: col((p) => p.longestWalk) };
    out.best = { cheapest: least(out.total), shortestWalk: least(out.longestWalk), lightest: least(out.weight) };
    return out;
  }

  return { LIMITS, STYLES: Object.keys(STYLES).map((id) => ({ id, name: STYLES[id].name })), DENSITIES: Object.keys(DENSITY), generate, regenerate, compare, check, difference, DIFFERENT, costOf, roomPrice,
    models: () => { const all = new Set(); for (const s of Object.values(STYLES)) for (const m of s.storage.concat(s.art, s.vase)) all.add(m); for (const g of [SEATS, SCREENS, DINING, BEDS]) for (const f of Object.values(g)) for (const i of f()) all.add(i.model); for (const k of Object.keys(KITCHENS)) for (const i of kitchen(k, false, 'prop_am_chair_stool_46a').items) all.add(i.model); return [...all]; } };
});
