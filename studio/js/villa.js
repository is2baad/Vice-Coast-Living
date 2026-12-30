// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: what the page does when the open project is a villa of several storeys. As js/garage.js does for garages: the page stays
// the one of the apartments (js/app.js), this file adds the parts of a villa (walls, doors, stairs, slabs, guards, garden, pool,
// garage, rooms), its floors, its checks, its start page and how it is sent. js/app.js calls it through the same names as js/garage.js.
(function (root) {
  'use strict';
  const HINTS = {
    wall: 'Press and drag to draw a wall. Round a house its inside is found by itself; elsewhere it is on the left of the way you draw', rail: 'Press and drag along the edge to guard', fence: 'Press and drag along the plot',
    slab: 'Press and drag a rectangle', hole: 'Press and drag the rectangle to take out of the floor', open: 'Click on a wall: it goes to the nearest place where the wall can be built',
    stair: 'Click where the first step goes; R turns it. The floor above is opened for it', pool: 'Press and drag the pool in the garden', garage: 'Click where the middle of its front goes, against the house or alone in the garden: walls, doors, floor and roof come with it',
    fgate: 'Click on a fence: it is cut for the gate. Elsewhere the gate stands alone, R turns it', terrace: 'Press and drag its rectangle: the slab, the guards on its open sides and the pillars come with it',
    other: 'Click on the plan to put it there; R turns it',
  }, BACK = '. Esc or V: back to Select';
  const ABOVE = [['clear', 'See-through'], ['hide', 'Hidden'], ['show', 'Shown']];
  const TURNS = ['item', 'stair', 'bay', 'kit', 'drive', 'door'], TWO = ['wall', 'rail', 'fence'], HANG = ['art', 'tv', 'wall_light', 'slats'];
  const LOOSE = ['table', 'long_table', 'chair', 'rug', 'lamp', 'floor_lamp', 'table_low', 'armchair'];         // what stands in the room, not against a wall
  const DRAWN = { wall: 'wall', rail: 'rail', long: 'rail', fence: 'fence' }, FRAMED = ['slab', 'roof', 'hole', 'pool', 'terrace'];
  const dollars = (n) => '$' + String(Math.round(n)).replace(/\B(?=(\d{3})+$)/g, ',');

  function start(o) {
    const { S, P, el, fill, $, C, ctx, toast, dialog, close, fr, plural } = o, VP = root.VCLVillaPlan, R = root.VCLVillaRules, D = root.VCLVillaDoc, Help = root.VCLVillaHelp, View = root.VCLVillaView, doc = root.document;
    const { r2 } = VP, on = () => !!(S.doc && S.doc.villa), plan = () => S.doc.villa, get = (key) => VP.get(plan(), key), kindOf = VP.kindOf, T = VP.T;
    let found = null, tips = [], ghost = null, above = 'clear', turn = 0, spot = null, open_ = 'Walls and doors';
    const nowhere = () => ({ ok: true, list: [], count: 0, parts: [], body: null, been: new Map() });

    // ---- floors: the buttons are the garden, the storeys and the roof ----------------------------------------------------------------
    const rows = () => VP.storeys(plan()), storey = () => rows()[Math.min(S.floor, rows().length - 1)], here = () => storey().k;
    const storeyIn = (k) => (k < 0 ? 'in ' : 'on ') + VP.inWords(k);
    function go(k) {
      const i = rows().findIndex((s) => s.k === k);
      if (i < 0 || i === S.floor) return;
      S.floor = i; S.gsel = new Set([...S.gsel].filter((q) => VP.storeyOf(plan(), q) === k)); ghost = null;
      o.floors(); o.inspect(); parts(); o.draw(); o.reshow();
    }
    // A new part goes where it can stand: trees in the garden, walls on a storey.
    function placeFor(kind, sub) {
      const k = here();
      if (kind === 'fence' || kind === 'fgate' || kind === 'pool' || (kind === 'item' && VP.isTree(sub))) return go(-1);
      if (kind === 'garage' || kind === 'bay' || kind === 'kit') return go(0);
      if (kind === 'roof') return storey().roof ? null : go(VP.top(plan()) + 1);
      if (k < 0 && !(kind === 'item' && VP.GROUPS.some((g) => g.where === 'garden' && g.items.some((q) => q[0] === sub))) && kind !== 'room') return go(0);
      if (storey().roof && kind !== 'slab' && kind !== 'hole' && kind !== 'item' && kind !== 'rail' && kind !== 'long' && kind !== 'room' && kind !== 'terrace') go(k - 1);
    }

    // ---- what changes the plan ------------------------------------------------------------------------------------------------------------
    // Every change goes through here: a copy is changed, written as text and read again (whole centimetres, as in the game). What a text
    // cannot say is not done: a file is never written that cannot be read.
    function change(fn, keep) {
      const next = VP.clone(plan());
      if (fn(next) === false) return false;
      VP.follow(next, plan()); Help.follow(next, plan());
      const done = VP.settled(next);
      if (!done) { toast('That is more than one villa can hold.', true); return false; }
      o.remember(); S.doc.villa = done; D.sync(S.doc);
      if (!keep) S.gsel = new Set([...S.gsel].filter((k) => get(k)));
      o.changed();
      return true;
    }
    function set(key, v) { const next = VP.clone(plan()); VP.put(next, key, v); S.doc.villa = next; }
    function clear() { S.gsel.clear(); }
    function pick(list) { S.sel.clear(); S.wsel = null; S.win = null; S.gsel = new Set(list.filter(get)); const k = [...S.gsel][0]; if (k && VP.storeyOf(plan(), k) !== here()) { const keep = S.gsel; go(VP.storeyOf(plan(), k)); S.gsel = keep; } o.inspect(); o.draw(); o.refresh(); }

    // ---- the tool in hand: "wall", "open:dw", "item:sofa"... ------------------------------------------------------------------------------
    const tool = () => (typeof S.tool !== 'string' ? null : S.tool === 'build' ? ['wall', ''] : S.tool.startsWith('v:') ? S.tool.slice(2).split(':').concat('').slice(0, 2) : null);
    const is = (kind, sub) => { const t = tool(); return !!t && t[0] === kind && (sub === undefined || t[1] === sub); };
    // (chosen again it stays in hand: Esc, V or the Select button put it down)
    function arm(kind, sub) { return () => { o.setMode2d(); placeFor(kind, sub); clear(); ghost = null; if (kind === 'item') turn = 0; o.setTool(kind === 'wall' ? 'build' : 'v:' + kind + (sub ? ':' + sub : '')); }; }

    // ---- sticking: the ends of the walls of this storey and of the one below, then square with the other end, then the grid --------------------
    function point(x, y, e, from, skip) {
      const free = e && e.altKey, tol = Math.max(0.12, 10 / S.view.s), k = here();
      let px = o.gridSnap(x, e), py = o.gridSnap(y, e);
      if (from && !free) { const dx = px - from[0], dy = py - from[1]; if ((e && e.shiftKey) || Math.min(Math.abs(dx), Math.abs(dy)) < 0.14 * Math.max(Math.abs(dx), Math.abs(dy))) { if (Math.abs(dx) > Math.abs(dy)) py = from[1]; else px = from[0]; } }
      if (!S.magnet || free) return [r2(px), r2(py)];
      let best = tol, hit = null;
      const p = plan(), near = (qx, qy) => { const d = Math.hypot(qx - x, qy - y); if (d < best) { best = d; hit = [qx, qy]; } };
      p.walls.forEach((w, i) => { if (w[0] === k || w[0] === k - 1) if (skip !== 'wall:' + i) { near(w[1], w[2]); near(w[3], w[4]); } });
      p.slabs.forEach((s, i) => { if (s[0] === k && skip !== 'slab:' + i) for (const qx of [s[1], s[3]]) for (const qy of [s[2], s[4]]) near(qx, qy); });
      p.rails.forEach((s, i) => { if (s[0] === k && skip !== 'rail:' + i) { near(s[1], s[2]); near(s[3], s[4]); } });
      if (k < 0) { for (const qx of [-p.w / 2, p.w / 2]) for (const qy of [0, p.d]) near(qx, qy); p.fences.forEach((s, i) => { if (skip !== 'fence:' + i) { near(s[1], s[2]); near(s[3], s[4]); } }); }
      if (hit) return hit;
      // on the line of a wall: its own axis only
      for (const w of p.walls) if ((w[0] === k || w[0] === k - 1) && !(skip && p.walls[skip.split(':')[1]] === w)) { if (Math.abs(w[1] - w[3]) < 0.01 && Math.abs(x - w[1]) < tol) px = w[1]; if (Math.abs(w[2] - w[4]) < 0.01 && Math.abs(y - w[2]) < tol) py = w[2]; }
      return [r2(px), r2(py)];
    }
    // The nearest wall of the storey: { i, s: how far along it, d: on which side }.
    function nearWall(x, y, most) {
      let best = null;
      plan().walls.forEach((w, i) => { if (w[0] !== Math.max(0, here())) return; const [len, dx, dy] = R.line(w), s = (x - w[1]) * dx + (y - w[2]) * dy, d = (x - w[1]) * -dy + (y - w[2]) * dx; if (s > -0.3 && s < len + 0.3 && Math.abs(d) < (most || 0.9) && (!best || Math.abs(d) < Math.abs(best.d))) best = { i, s, d, dx, dy, w }; });
      return best;
    }
    // Its back against the wall beside it, as the villas of the game stand their furniture ; the deeper it is, the further from there.
    function against(key, x, y, e) {
      const m = VP.sizeOf(key), hang = HANG.includes(key), at = (S.magnet && !(e && e.altKey) && !LOOSE.includes(key)) || hang ? nearWall(x, y, hang ? 3 : Math.max(m.hi[1] + 0.7, Math.min(1.5, (m.hi[1] - m.lo[1]) / 2 + 0.4))) : null;
      if (!at) return null;
      // on the wall itself: the side that is in the house
      const room = (n) => VP.indoors(plan(), Math.max(0, here()), at.w[1] + at.dx * at.s - at.dy * n, at.w[2] + at.dy * at.s + at.dx * n), out_ = here() >= 0 && !hang && Math.abs(at.d) < 0.3 && room(0.5) !== room(-0.5);
      const side = out_ ? (room(0.5) ? 1 : -1) : at.d < 0 ? -1 : 1, nx = -at.dy * side, ny = at.dx * side, out = T / 2 + m.hi[1] + 0.02;
      return { x: r2(at.w[1] + at.dx * at.s + nx * out), y: r2(at.w[2] + at.dy * at.s + ny * out), yaw: VP.full(Math.atan2(ny, nx) * 180 / Math.PI + 90) };
    }

    // Out of the walls it would stand in, at the end of a room or in a corner. Alt: left where it is.
    function clear_(it, e, stairs) { const to = e && e.altKey ? null : stairs ? Help.pushedStairs(plan(), it) : Help.pushed(plan(), it); if (to) { it[1] = to[0]; it[2] = to[1]; } return it; }

    // ---- putting a new part ------------------------------------------------------------------------------------------------------------------
    function at(kind, sub, x, y, e) {
      const gx = r2(o.gridSnap(x, e)), gy = r2(o.gridSnap(y, e)), k = here();
      if (kind === 'open') { const w = nearWall(x, y); if (!w) return null; const s = VP.fit(w.w, sub, w.s, undefined, undefined); return { wall: w.i, s, w: w.w }; }
      if (kind === 'item') { const q = VP.isTree(sub) || k < 0 ? null : against(sub, gx, gy, e), up = VP.UP[sub] || 0; return clear_([sub, q ? q.x : gx, q ? q.y : gy, q ? q.yaw : turn, k, up], e); }
      if (kind === 'stair') { const p = point(x, y, e); return clear_([Math.max(0, k), p[0], p[1], turn, 2], e, true); }
      if (kind === 'garage') return point(x, y, e);
      if (kind === 'fgate') return [x, y];
      return [gx, gy];
    }
    // Why a wall has no place for an opening, with the length it needs.
    function noRoom(w, kind, wide, but) {
      const q = VP.wanted(w, kind, wide, but), m = (v) => fr(v) + ' m', more = (w[5] || []).length > (but === undefined ? 0 : 1) ? 'With what is already in it, the wall' : 'The wall';
      return toast('There is no room for it in this wall of ' + m(R.line(w)[0]) + ': it takes ' + m(VP.widthOf(kind, wide)) + ', and a piece of wall left beside it is ' + m(VP.PANEL) + ' at least. ' + more + ' needs ' + (q.exact === q.from ? m(q.from) + '.' : 'exactly ' + m(q.exact) + ', or ' + m(q.from) + ' and more.'), true);
    }
    function put(kind, sub, x, y, e) {
      const v = at(kind, sub, x, y, e), k = here(), p = plan();
      let key = null;
      if (kind === 'open') {
        if (!v) return toast('Click on a wall of this floor.', true);
        if (v.s === null) return noRoom(v.w, sub);
        key = 'open:' + v.wall + ':' + (p.walls[v.wall][5] || []).length;
        change((q) => { const w = q.walls[v.wall]; (w[5] = w[5] || []).push([sub, v.s]); }, true);
      } else if (kind === 'item') { key = 'item:' + p.items.length; change((q) => { q.items.push(v); }, true); }
      else if (kind === 'stair') {
        key = 'stair:' + p.stairs.length;
        change((q) => { const s = VP.stairsAt(q, v); s[4] = Help.sideOf(q, s); q.stairs.push(s); VP.openAbove(q, s); }, true);
        o.setTool('select');
      } else if (kind === 'post') { key = 'post:' + p.posts.length; change((q) => { q.posts.push([Math.max(0, k), v[0], v[1]]); }, true); }
      else if (kind === 'room') { key = 'room:' + p.rooms.length; change((q) => { q.rooms.push([k, v[0], v[1], 'Room ' + (q.rooms.length + 1)]); }, true); o.setTool('select'); }
      else if (kind === 'garage') { newGarage(v, Number(sub) || 1); key = 'garage'; o.setTool('select'); }
      else if (kind === 'fgate') {
        let i = null;
        if (!change((q) => { i = VP.putGate(q, sub, v[0], v[1], turn); return i !== null; }, true)) return toast('This fence is too short for the gate: it needs ' + fr(VP.gateOf(sub).long) + ' m.', true);
        key = 'fence:' + i; o.setTool('select');
      }
      else if (kind === 'bay' || kind === 'kit') {
        const g = p.garage;
        if (!g) return toast('Put a garage first.', true);
        const at_ = { x: r2(v[0] - g.x), y: r2(v[1] - g.y), yaw: 0 };
        if (kind === 'kit') { key = 'kit:' + sub; const c = [[g.w / 2 - at_.x, g.w / 2, at_.y, 90], [at_.x + g.w / 2, -g.w / 2, at_.y, 270], [g.d - at_.y, at_.x, g.d, 180]].sort((a, b) => a[0] - b[0])[0]; change((q) => { q.garage.kit[sub] = { x: r2(c[1]), y: r2(c[2]), yaw: c[3] }; }, true); }
        else { let n = 1; while (g.bays.some((b) => b.n === n)) n++; key = 'bay:' + g.bays.length; change((q) => { q.garage.bays.push(Object.assign(at_, { n, w: 2.6, l: 5.2, t: 'standard' })); }, true); }
        o.setTool('select');
      }
      S.gsel = new Set(key && get(key) ? [key] : []);
      o.inspect(); o.draw();
    }
    // A garage: its floor, its walls and its doors, and a roof unless a floor of the house is over it.
    function newGarage(v, cars) {
      change((q) => {
        if (q.garage) return toast('There is one garage in a villa: this one is already there.', true), false;
        VP.garage(q, cars, v[0], v[1]);
        return true;
      });
    }
    // What was drawn from one point to another.
    function drawn(kind, sub, a, b) {
      const p = plan(), k = here(), long = Math.hypot(b[0] - a[0], b[1] - a[1]), x0 = Math.min(a[0], b[0]), x1 = Math.max(a[0], b[0]), y0 = Math.min(a[1], b[1]), y1 = Math.max(a[1], b[1]);
      let key = null;
      if (DRAWN[kind]) {
        if (long < 0.5) return;
        const row = [a[0], a[1], b[0], b[1]];
        if (kind === 'wall') {
          // no panel is shorter: it is drawn on to that length
          if (long < VP.PANEL) { const c = VP.PANEL / long; row[2] = r2(a[0] + (b[0] - a[0]) * c); row[3] = r2(a[1] + (b[1] - a[1]) * c); toast('A wall is ' + fr(VP.PANEL) + ' m long at least: it was made that long.'); }
          key = 'wall:' + p.walls.length; change((q) => { q.walls.push([k, ...row]); Help.orient(q, k); }, true);
        }
        else if (kind === 'fence') { key = 'fence:' + p.fences.length; change((q) => { q.fences.push([sub, ...row]); }, true); }
        else { if (kind === 'long' && long < 5.1) return toast('The metal railing comes in lengths of 5.10 m: draw it longer, or take the glass guard.', true); key = 'rail:' + p.rails.length; change((q) => { q.rails.push([k, ...row].concat(kind === 'long' ? [true] : [])); }, true); }
      } else if (kind === 'pool') {
        if (x1 - x0 < 2 || y1 - y0 < 2) return toast('A pool is at least 2 m wide.', true);
        key = 'pool'; const had = !!p.pool; change((q) => { q.pool = { x: r2((x0 + x1) / 2), y: r2((y0 + y1) / 2), w: r2(x1 - x0), d: r2(y1 - y0) }; }, true); o.setTool('select'); toast((had ? 'The pool is moved there. ' : '') + VP.POOL_TEXT + '.');
      } else if (kind === 'hole') {
        if (!change((q) => VP.cut(q, k, x0, y0, x1, y1), false)) toast('There is no slab there on this floor.', true);
        return;
      } else {
        if (x1 - x0 < 1.38 || y1 - y0 < 1.38 || Math.max(x1 - x0, y1 - y0) < 4.15) return toast('A slab is at least 4.16 m long and 1.38 m wide: the panels are not smaller.', true);
        key = 'slab:' + p.slabs.length; change((q) => { if (kind === 'terrace') VP.terrace(q, Math.max(0, k), x0, y0, x1, y1); else q.slabs.push([k, x0, y0, x1, y1, kind === 'roof' ? 'r' : 'f']); }, true);
        if (kind === 'terrace') { o.setTool('select'); if (k > 0) toast('The ' + (k > 0 ? 'balcony' : 'terrace') + ' has its guards. A door or sliding doors in the wall lead to it.'); }
      }
      S.gsel = new Set(key && get(key) ? [key] : []); o.inspect(); o.draw();
    }

    // ---- the pointer on the plan. true: it was for a part of the villa ------------------------------------------------------------------------------
    const within = (b, x, y, pad) => { const [rx, ry] = VP.right(b.a), [fx, fy] = VP.fwd(b.a), dx = x - b.x, dy = y - b.y; return Math.abs(dx * rx + dy * ry) <= b.hx + pad && Math.abs(dx * fx + dy * fy) <= b.hy + pad; };
    const ORDER = ['open', 'room', 'item', 'post', 'rail', 'kit', 'door', 'wall', 'fence', 'entry', 'stair', 'bay', 'drive', 'pool', 'garage', 'slab'];
    const mine = (k) => VP.storeyOf(plan(), k) === here();
    // slabs: the floor itself is chosen by a click, never dragged by accident.
    function hit(x, y, floors) {
      const p = plan(), pad = 4 / S.view.s, area = (k) => { const b = VP.box(p, k); return b.hx * b.hy; };
      const list = VP.keys(p).filter((k) => mine(k) && (kindOf(k) !== 'slab') !== !!floors && kindOf(k) !== 'garage' && within(VP.box(p, k), x, y, ['open', 'wall', 'rail', 'fence'].includes(kindOf(k)) ? pad : 0));
      return list.sort((a, b) => ORDER.indexOf(kindOf(a)) - ORDER.indexOf(kindOf(b)) || area(a) - area(b))[0] || null;
    }
    const handleOf = (b) => { const [fx, fy] = VP.fwd(b.a), k = b.hy + 24 / S.view.s; return [b.x + fx * k, b.y + fy * k]; };
    const turns = (key) => TURNS.includes(kindOf(key));
    const ends = (key) => { const t = get(key); return TWO.includes(kindOf(key)) ? [[1, t[1], t[2]], [3, t[3], t[4]]] : kindOf(key) === 'slab' ? [[1, 2], [3, 2], [3, 4], [1, 4]].map(([i, j]) => [[i, j], t[i], t[j]]) : key === 'pool' ? [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([u, v]) => [[u, v], t.x + u * t.w / 2, t.y + v * t.d / 2]) : []; };
    function down(x, y, e, px, py) {
      const t = tool();
      if (t) {
        if (DRAWN[t[0]] || FRAMED.includes(t[0])) { clear(); const a = point(x, y, e); S.drag = { kind: 'g-draw', what: t[0], sub: t[1], a, b: null }; o.inspect(); } else put(t[0], t[1], x, y, e);
        return true;
      }
      if (S.tool !== 'select') return false;
      if (S.gsel.size === 1) {
        const key = [...S.gsel][0], b = VP.box(plan(), key);
        if (b && turns(key)) { const h = handleOf(b); if (Math.hypot(o.sx(h[0]) - px, o.sy(h[1]) - py) < 9) { S.drag = { kind: 'g-turn', key }; return true; } }
        for (const [i, ex, ey] of ends(key)) if (Math.hypot(o.sx(ex) - px, o.sy(ey) - py) < 9) { S.drag = { kind: 'g-end', key, i, t: VP.clone(get(key)) }; return true; }
      }
      let key = hit(x, y);
      if (!key) { const f = hit(x, y, true); if (f && S.gsel.has(f)) key = f; }
      if (!key) { if (!e.shiftKey && S.gsel.size) { clear(); o.inspect(); } return false; }                       // js/app.js draws its box ; without a drag: up() chooses the floor
      if (e.shiftKey) { if (S.gsel.has(key)) S.gsel.delete(key); else S.gsel.add(key); } else if (!S.gsel.has(key)) S.gsel = new Set([key]);
      S.drag = S.gsel.has(key) ? { kind: 'g-move', lead: key, x0: x, y0: y, start: moving().map((k) => ({ k, t: VP.clone(get(k)) })) } : null;
      o.inspect(); o.draw();
      return true;
    }
    // An opening whose wall moves too goes with it.
    const moving = () => [...S.gsel].filter((k) => !(kindOf(k) === 'open' && S.gsel.has('wall:' + k.split(':')[1])));
    // p: the plan it is in. step: a push of the arrow keys, that goes on to the next place where the wall can be built.
    function shifted(key, t, dx, dy, p, step) {
      const k = kindOf(key), lim = (v) => Math.max(-90, Math.min(90, r2(v)));
      if (k === 'open') { const w = (p || plan()).walls[key.split(':')[1]], [, ux, uy] = R.line(w), by = dx * ux + dy * uy, s = Math.abs(by) < 0.001 ? null : VP.fit(w, t[0], t[1] + by, t[2], Number(key.split(':')[2]), step ? Math.sign(by) : 0); return s === null ? t : [t[0], s].concat(t.slice(2)); }
      const c = VP.clone(t);
      if (Array.isArray(c)) {
        if (k === 'entry') { c[0] = lim(c[0] + dx); c[1] = lim(c[1] + dy); return c; }
        c[1] = lim(c[1] + dx); c[2] = lim(c[2] + dy);
        if (TWO.includes(k) || k === 'slab') { c[3] = lim(c[3] + dx); c[4] = lim(c[4] + dy); }
      } else { c.x = lim(c.x + dx); c.y = lim(c.y + dy); }
      return c;
    }
    // Those that go first: of the openings of one wall, the one in front.
    const ahead = (list, p, dx, dy) => { const far = (k) => { if (kindOf(k) !== 'open') return 0; const [, ux, uy] = R.line(p.walls[k.split(':')[1]]); return VP.get(p, k)[1] * (dx * ux + dy * uy); }; return list.slice().sort((a, b) => far(b) - far(a)); };
    // A wall with another end: js/villa-plan.js reshape.
    const stretched = (w, i, q) => (i === 1 ? VP.reshape(w, q[0], q[1], w[3], w[4]) : VP.reshape(w, w[1], w[2], q[0], q[1]));
    // A slab the panels can cover.
    const wideEnough = (s) => VP.covered([s[1], s[2], s[3], s[4]]);
    function move(d, x, y, e) {
      if (d.kind === 'g-draw') { d.b = point(x, y, e, DRAWN[d.what] ? d.a : null); o.draw(); return; }
      if (d.kind === 'g-move' && !d.pushed && Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3) return;
      if (!d.pushed) { o.remember(); d.pushed = true; d.before = plan(); }
      if (d.kind === 'g-end') {
        const k = kindOf(d.key), t = d.t;
        if (TWO.includes(k)) {
          const other = d.i === 1 ? [t[3], t[4]] : [t[1], t[2]], q = point(x, y, e, other, d.key);
          if (Math.hypot(q[0] - other[0], q[1] - other[1]) < 0.5) return;
          const n = k === 'wall' ? stretched(t, d.i, q) : Object.assign(VP.clone(t), { [d.i]: q[0], [d.i + 1]: q[1] });
          if (n) set(d.key, n);
        } else if (k === 'slab') { const q = point(x, y, e, null, d.key), n = VP.clone(t); n[d.i[0]] = q[0]; n[d.i[1]] = q[1]; if (wideEnough(n)) set(d.key, n); }
        else { const q = point(x, y, e), ox = t.x - d.i[0] * t.w / 2, oy = t.y - d.i[1] * t.d / 2, w = Math.abs(q[0] - ox), dp = Math.abs(q[1] - oy); if (w >= 2 && dp >= 2) set(d.key, { x: r2((q[0] + ox) / 2), y: r2((q[1] + oy) / 2), w: r2(w), d: r2(dp) }); }
      } else if (d.kind === 'g-turn') {
        const b = VP.box(plan(), d.key), t = VP.clone(get(d.key)), step = e.shiftKey ? 1 : kindOf(d.key) === 'stair' ? 90 : 15;
        turned(t, VP.full(Math.round((Math.atan2(y - b.y, x - b.x) * 180 / Math.PI - 90) / step) * step)); set(d.key, t);
      } else {
        const lead = d.start.find((s) => s.k === d.lead) || d.start[0], k = kindOf(lead.k), f = Array.isArray(lead.t) ? (k === 'entry' ? lead.t : [lead.t[1], lead.t[2]]) : [lead.t.x, lead.t.y];
        let dx, dy;
        if (k === 'open') { dx = x - d.x0; dy = y - d.y0; } else if (TWO.includes(k) || k === 'slab') { const q = point(f[0] + x - d.x0, f[1] + y - d.y0, e, null, lead.k); dx = q[0] - f[0]; dy = q[1] - f[1]; } else { dx = o.gridSnap(f[0] + x - d.x0, e) - f[0]; dy = o.gridSnap(f[1] + y - d.y0, e) - f[1]; }
        const next = VP.clone(d.before);
        S.doc.villa = d.before;
        const of = Object.fromEntries(d.start.map((s) => [s.k, s.t]));
        for (const s of ahead(d.start.map((q) => q.k), d.before, dx, dy)) VP.put(next, s, shifted(s, of[s], dx, dy, next));
        if (d.start.length === 1 && k === 'item' && here() >= 0 && !VP.isTree(lead.t[0])) { const b = VP.box(d.before, lead.k), q = against(lead.t[0], f[0] + dx, f[1] + dy, e) || against(lead.t[0], b.x + dx, b.y + dy, e); if (q) { const t = VP.get(next, lead.k); t[1] = q.x; t[2] = q.y; t[3] = q.yaw; } }
        if (d.start.length === 1 && (k === 'item' || k === 'stair')) clear_(VP.get(next, lead.k), e, k === 'stair');
        S.doc.villa = next;
      }
      o.inspect(); o.draw();
    }
    // The end of a drag. true: it was one of ours.
    function up(d) {
      if (d.kind === 'marquee' && on() && Math.hypot(d.x1 - d.x0, d.y1 - d.y0) * S.view.s <= 3) { const f = hit(d.x0, d.y0, true); if (f) { if (d.add) S.gsel.add(f); else S.gsel = new Set([f]); } o.inspect(); o.draw(); return true; }
      if (!on() || !d.kind.startsWith('g-')) return false;
      if (d.kind === 'g-draw') { if (d.b) drawn(d.what, d.sub, d.a, d.b); o.draw(); return true; }
      if (!d.pushed) return true;
      const next = VP.clone(plan());
      VP.follow(next, d.before); Help.follow(next, d.before);
      const done = VP.settled(next);
      if (!done) toast('That is more than one villa can hold.', true);
      S.doc.villa = done || d.before; D.sync(S.doc); o.changed();
      return true;
    }
    function boxed(x0, y0, x1, y1, add) {
      const p = plan(), take = VP.keys(p).filter((k) => mine(k) && !(storey().roof ? ['open', 'garage', 'entry'] : ['slab', 'open', 'garage', 'entry']).includes(kindOf(k))).filter((k) => { const b = VP.box(p, k); return b.x >= x0 && b.x <= x1 && b.y >= y0 && b.y <= y1; });
      if (!add) clear();
      for (const k of take) S.gsel.add(k);
      o.inspect(); o.draw();
    }
    function hover(x, y, e) { const t = tool(); if (!t || DRAWN[t[0]] || FRAMED.includes(t[0])) { if (ghost) { ghost = null; o.draw(); } return; } ghost = { kind: t[0], sub: t[1], v: at(t[0], t[1], x, y, e) }; o.draw(); }

    // ---- what is done to the selection -----------------------------------------------------------------------------------------------------------------
    function remove() {
      const gone = new Set([...S.gsel].filter((k) => k !== 'entry'));
      if (!gone.size) return;
      const g = plan().garage, left = g ? g.bays.filter((b, i) => !gone.has('bay:' + i)).length : 1;
      if (!left && !gone.has('garage')) return toast('A garage keeps at least one place. "Remove the garage" takes it all.', true);
      S.gsel = new Set();
      change((p) => {
        p.walls.forEach((w, i) => { if (w[5]) { w[5] = w[5].filter((q, j) => !gone.has('open:' + i + ':' + j)); if (!w[5].length) w.length = 5; } });
        for (const [k, list] of Object.entries(VP.LISTS)) p[list] = p[list].filter((v, i) => !gone.has(k + ':' + i));
        if (gone.has('pool')) delete p.pool;
        if (gone.has('garage')) { delete p.garage; return; }
        if (p.garage) { p.garage.bays = p.garage.bays.filter((b, i) => !gone.has('bay:' + i)); for (const k of VP.KITS) if (gone.has('kit:' + k)) delete p.garage.kit[k]; }
      });
    }
    function turned(t, yaw) { if (Array.isArray(t)) t[3] = yaw; else t.yaw = yaw; return t; }
    const yawOf = (t) => (Array.isArray(t) ? t[3] : t.yaw) || 0;
    // The selection turns about its middle ; a wall and a slab turn by quarters.
    function rotate(by) {
      const t0 = tool();
      if (t0 && !S.gsel.size) { turn = VP.full(turn + by); if (ghost && Array.isArray(ghost.v) && (ghost.kind === 'item' || ghost.kind === 'stair')) ghost.v[3] = turn; o.inspect(); o.draw(); return; }
      const list = moving().filter((k) => turns(k) || TWO.includes(kindOf(k)) || kindOf(k) === 'slab' || k === 'pool');
      if (!list.length) return;
      change((p) => spun(p, list, square(list) ? Math.sign(by) * 90 : by), true);
    }
    const square = (list) => list.some((k) => kindOf(k) === 'slab' || k === 'pool' || kindOf(k) === 'stair');
    const middle = (list) => { const body = list.map((k) => VP.box(plan(), k)); return [body.reduce((t, b) => t + b.x, 0) / body.length, body.reduce((t, b) => t + b.y, 0) / body.length]; };
    function spun(p, list, quarter) {
      const [cx, cy] = middle(list), [c, s] = VP.right(quarter);
      const spin = (x, y) => [r2(cx + (x - cx) * c - (y - cy) * s), r2(cy + (x - cx) * s + (y - cy) * c)];
      for (const k of list) {
        const t = VP.get(p, k), kind = kindOf(k);
        if (TWO.includes(kind)) { [t[1], t[2]] = spin(t[1], t[2]); [t[3], t[4]] = spin(t[3], t[4]); }
        else if (kind === 'slab') { const [a, b] = [spin(t[1], t[2]), spin(t[3], t[4])]; t[1] = Math.min(a[0], b[0]); t[3] = Math.max(a[0], b[0]); t[2] = Math.min(a[1], b[1]); t[4] = Math.max(a[1], b[1]); }
        else if (k === 'pool') { [t.x, t.y] = spin(t.x, t.y); if (Math.round(quarter / 90) % 2) [t.w, t.d] = [t.d, t.w]; }
        else { if (list.length > 1 || kind === 'stair') { if (Array.isArray(t)) [t[1], t[2]] = spin(t[1], t[2]); else { const g = p.garage, q = spin(g.x + t.x, g.y + t.y); t.x = r2(q[0] - g.x); t.y = r2(q[1] - g.y); } } turned(t, VP.full(yawOf(t) + quarter)); }
      }
    }
    // The other side: a wall drawn the other way has its inside out ; a door and window swap their places.
    function flip(key) {
      change((p) => {
        const t = VP.get(p, key);
        if (kindOf(key) === 'open') { t[0] = t[0] === 'dw' ? 'dm' : t[0] === 'dm' ? 'dw' : t[0]; const w = p.walls[key.split(':')[1]], s = VP.fit(w, t[0], t[1], t[2], Number(key.split(':')[2])); if (s === null) return false; t[1] = s; return true; }
        if (kindOf(key) === 'wall') { VP.put(p, key, Help.over(t)); return true; }
        [t[1], t[2], t[3], t[4]] = [t[3], t[4], t[1], t[2]];
        return true;
      }, true);
    }
    function duplicate() {
      const list = moving().filter((k) => VP.LISTS[kindOf(k)] || kindOf(k) === 'bay'), made = [];
      if (!list.length) return;
      if (list.some((k) => kindOf(k) === 'bay')) { const g = plan().garage, b = get(list[0]); let n = 1; while (g.bays.some((q) => q.n === n)) n++; change((p) => { p.garage.bays.push(Object.assign(VP.clone(b), { n, x: r2(b.x + b.w) })); }, true); return pick(['bay:' + (plan().garage.bays.length - 1)]); }
      change((p) => { for (const k of list) { const l = p[VP.LISTS[kindOf(k)]]; l.push(shifted(k, get(k), 0.5, 0.5)); made.push(kindOf(k) + ':' + (l.length - 1)); } }, true);
      pick(made);
    }
    function nudge(dx, dy) { const list = moving(); if (list.length) change((p) => { for (const k of ahead(list, p, dx, dy)) VP.put(p, k, shifted(k, VP.get(p, k), dx, dy, p, true)); }, true); }
    function addFloor() { copyFloor(VP.top(plan()), false); }
    // A copy of any floor, over it ; what is higher goes up. With what stands on it, or only its walls, slabs and guards.
    function copyFloor(n, furnished) {
      if (VP.top(plan()) >= VP.TOP - 1) return toast('A villa has ' + VP.TOP + ' floors at most.', true);
      const got = VP.stacked(plan(), n, furnished), next = got && VP.settled(got);
      if (!next) return toast('That is more than one villa can hold: its text would be too long. ' + (furnished ? 'Copy the floor without its furniture.' : 'Take some parts away first.'), true);
      change((p) => { for (const k of Object.keys(next)) p[k] = next[k]; });
      go(n + 1);
      toast('The new floor is a copy of the one below: its walls, its slabs' + (furnished ? ', its guards and its furniture.' : ' and its guards.') + (tips.some((q) => q.code === 'no_way_up') ? ' It has no way up yet: put stairs.' : ''));
    }
    function removeFloor(which) {
      const n = VP.top(plan()), k = typeof which === 'number' ? which : n;
      if (n < 1 || k < 1) return toast('The ground floor stays.', true);
      o.ask('Remove ' + VP.inWords(k) + ' and everything on it? ' + (k < n ? 'The floors above come down.' : 'The roof comes down on the floor below.') + ' You can undo it.', 'Remove', () => { change((p) => VP.removeFloor(p, k)); go(Math.min(here(), n - 1)); });
    }
    function tidy() {
      let n = 0;
      change((p) => { n = VP.tidy(p); return n > 0; });
      toast(n ? plural(n, 'object') + ' spared: parts that went on in a line are one now.' : 'Nothing to join: every part is needed.');
    }

    // ---- keyboard. true: done here ----------------------------------------------------------------------------------------------------------------------------
    const WAY = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] };
    function key(e, ctrl, k) {
      const some = S.gsel.size > 0, done = () => { e.preventDefault(); return true; };
      if (e.key === 'PageUp' || e.key === 'PageDown') { go(here() + (e.key === 'PageUp' ? 1 : -1)); return done(); }
      if (!ctrl && k === 'n') { arm('open', 'ww')(); return done(); }
      if (!ctrl && k === 'p') return done();
      if (e.key === 'Escape' && tool()) { o.setTool('select'); return done(); }
      if (!some && tool() && k === 'r' && !ctrl) { rotate(e.shiftKey ? 15 : 90); return done(); }
      if (ctrl && k === 'a') { boxed(-99, -99, 99, 99); return done(); }
      if (!some) return !ctrl && 'khaxwtlgc'.includes(k) && k.length === 1 && S.mode !== 'walk';
      if (e.key === 'Escape') { clear(); o.inspect(); o.draw(); return done(); }
      if (e.key === 'Delete' || e.key === 'Backspace') { remove(); return done(); }
      if (k === 'r' && !ctrl) { rotate(e.shiftKey ? 15 : 90); return done(); }
      if (ctrl && k === 'd') { duplicate(); return done(); }
      if (WAY[e.key] && S.mode !== 'walk') { const [x, y] = WAY[e.key], step = S.step * (e.shiftKey ? 10 : 1); nudge(x * step, y * step); return done(); }
      return !ctrl && 'khaxwtlgc'.includes(k) && k.length === 1 && S.mode !== 'walk';                              // shortcuts of the furniture: nothing to do here
    }

    // ---- the drawing of the plan ----------------------------------------------------------------------------------------------------------------------------------
    const path = (list, colour, width, dash) => { ctx.strokeStyle = colour; ctx.lineWidth = width || 1; ctx.setLineDash(dash || []); ctx.beginPath(); list.forEach((q, i) => { if (i) ctx.lineTo(o.sx(q[0]), o.sy(q[1])); else ctx.moveTo(o.sx(q[0]), o.sy(q[1])); }); ctx.stroke(); ctx.setLineDash([]); };
    const dot = (x, y, r, fillC, line) => { ctx.beginPath(); ctx.arc(o.sx(x), o.sy(y), r, 0, Math.PI * 2); if (fillC) { ctx.fillStyle = fillC; ctx.fill(); } if (line) { ctx.strokeStyle = line; ctx.lineWidth = 1.2; ctx.stroke(); } };
    const beside = (b, u, v) => { const [rx, ry] = VP.right(b.a), [fx, fy] = VP.fwd(b.a); return [b.x + rx * u + fx * v, b.y + ry * u + fy * v]; };
    const badKeys = () => new Set(((found || nowhere()).list).map((q) => q.src).filter(Boolean));
    function drawStorey(k, live, bad) {
      const p = plan(), s = S.view.s, sel = (key) => live && S.gsel.has(key), each = (list, name, fn) => (list || []).forEach((v, i) => fn(v, name + ':' + i, i));
      each(p.slabs, 'slab', (v, key) => { if (v[0] !== k) return; const pts = VP.corners(VP.box(p, key)), roof = v[5] === 'r'; o.poly(pts, roof ? 'rgba(217,212,199,.30)' : 'rgba(150,132,190,.30)', sel(key) ? C.cream : bad.has(key) ? C.bad : 'rgba(200,190,225,.45)', sel(key) ? 2.2 : 1, bad.has(key) ? [4, 3] : null); });
      if (k <= -1 && p.pool) drawPool(p.pool, sel('pool'));
      if (k === 0 && p.garage) drawGarage(p.garage, live, bad);
      each(p.stairs, 'stair', (v, key) => { if (v[0] === k) drawStairs(v, sel(key), false); else if (live && v[0] === k - 1) drawStairs(v, false, true); });
      each(p.fences, 'fence', (v, key) => { if (k <= -1) path([[v[1], v[2]], [v[3], v[4]]], sel(key) ? C.cream : bad.has(key) ? C.bad : { picket: '#fffaf4', bamboo: '#c9a860', rail: '#8d95a0', hedge: '#4f9a5c', tall_hedge: '#4f9a5c', car_gate: C.pink, car_gate_low: C.pink, foot_gate: C.pink }[v[0]] || '#b8875a', sel(key) ? 5 : 3); });
      each(p.items, 'item', (v, key) => { if ((v[4] === undefined ? -1 : v[4]) === k) drawItem(v, key, sel(key), bad.has(key), live); });
      each(p.walls, 'wall', (v, key, i) => { if (v[0] === k) drawWall(v, key, i, sel, bad); });
      if (!S.drag || !String(S.drag.kind).startsWith('g-')) for (const f of p.faces || []) if (f[0] === k && f[5] !== 'concrete') { const [, dx, dy] = R.line(f), n = T / 2 + 0.06; path([[f[1] + dy * n, f[2] - dx * n], [f[3] + dy * n, f[4] - dx * n]], { white: '#ffffff', sand: '#e2c48f', terracotta: '#cf7350' }[f[5]], 2.6); }
      each(p.posts, 'post', (v, key) => { if (v[0] === k) o.poly(VP.corners(VP.box(p, key)), sel(key) ? C.cream : '#a99fbd', C.wallLine, 1); });
      each(p.rails, 'rail', (v, key) => { if (v[0] === k) { path([[v[1], v[2]], [v[3], v[4]]], sel(key) ? C.cream : bad.has(key) ? C.bad : v[5] ? '#aeb6c2' : C.teal, sel(key) ? 4 : 2.4); if (s > 22) for (const [x, y] of [[v[1], v[2]], [v[3], v[4]]]) dot(x, y, 2.4, v[5] ? '#aeb6c2' : C.teal); } });
      if (live) each(p.rooms, 'room', (v, key) => { if (v[0] === k && s > 9) { dot(v[1], v[2], sel(key) ? 4 : 2, bad.has(key) ? C.bad : sel(key) ? C.teal : C.muted); o.label(v[3] || 'Room', o.sx(v[1]), o.sy(v[2]) - 10, bad.has(key) ? C.bad : C.cream, 11, 'center', true); } });
      if (k === -1 && p.entry) { const [x, y] = p.entry, c = sel('entry') ? C.cream : C.orange; path([[x, y - 1.1], [x, y + 0.2]], c, 2); path([[x - 0.35, y - 0.2], [x, y + 0.25], [x + 0.35, y - 0.2]], c, 2); if (live && s > 12) o.label('from the street', o.sx(x), o.sy(y - 1.1) + 12, c, 10.5, 'center', true); }
    }
    function drawWall(w, key, i, sel, bad) {
      const p = plan(), [len, dx, dy] = R.line(w), at_ = (s, n) => [w[1] + dx * s - dy * n, w[2] + dy * s + dx * n], h = T / 2, strip = (a, b, fillC, line, wide) => o.poly([at_(a, -h), at_(b, -h), at_(b, h), at_(a, h)], fillC, line, wide || 1);
      strip(-h, len - h, sel(key) ? '#fffaf4' : bad.has(key) ? '#ff9aac' : '#cfc7e0', bad.has(key) ? C.bad : C.wallLine);
      R.openings(w).forEach((q) => {
        const k = 'open:' + i + ':' + q.i, on_ = sel(k), c = on_ ? C.cream : C.teal, holes = q.k.holes ? q.k.holes.map((z) => (q.kind === 'bay' ? [q.a + z[0], q.a + z[1], z[2]] : q.k.mirror ? [q.s - z[1], q.s - z[0], z[2]] : [q.s + z[0], q.s + z[1], z[2]])) : [[q.a, q.b, 0]];
        if (on_) strip(q.a, q.b, 'rgba(70,225,215,.35)', C.teal, 1.5);
        for (const [a, b, low] of holes) {
          strip(a, b, '#2a1748', null);
          if (q.kind === 'gap') { path([at_(a, h), at_(b, h)], c, 1, [4, 3]); path([at_(a, -h), at_(b, -h)], c, 1, [4, 3]); }
          else if (q.kind === 'gate') path([at_(a, 0), at_(b, 0)], on_ ? C.cream : C.pink, 5);
          else if (low < 0.1 && q.kind !== 'bay' && q.kind !== 'glass') { const l = b - a, pts = []; for (let n = 0; n <= 8; n++) { const t = n / 8 * Math.PI / 2; pts.push(at_(b - l * Math.cos(t), l * Math.sin(t))); } path(pts, c, 1); path([at_(b, 0), at_(b, l)], c, 1.8); }
          else { path([at_(a, 0.05), at_(b, 0.05)], c, 1.4); path([at_(a, -0.05), at_(b, -0.05)], c, 1.4); }
        }
      });
      // which side is the inside: small marks, when the wall is chosen
      if (sel(key)) { const m = len / 2; path([at_(m, h), at_(m, h + 0.55)], C.teal, 1.5); path([at_(m - 0.16, h + 0.36), at_(m, h + 0.55), at_(m + 0.16, h + 0.36)], C.teal, 1.5); if (S.view.s > 16) { const q = at_(m, h + 0.95); o.label('inside', o.sx(q[0]), o.sy(q[1]), C.teal, 10, 'center', true); } }
      if (sel(key)) { const b = VP.box(p, key), q = at_(len / 2, -0.55); o.label(fr(len) + ' m', o.sx(q[0]), o.sy(q[1]), C.cream, 11, 'center', true); void b; }
    }
    function drawStairs(v, on_, from) {
      const b = VP.stairBox(v), c = on_ ? C.cream : C.orange, n = R.STEP.risers;
      const faint = ctx.globalAlpha; ctx.globalAlpha = faint * (from ? 0.5 : 1);
      if (!from) o.poly(VP.corners(b), 'rgba(255,150,70,.16)', c, on_ ? 2.2 : 1.2); else o.poly(VP.corners(b), null, c, 1.2, [5, 4]);
      for (let i = 1; i < n; i++) { const t = -b.hy + i * 2 * b.hy / n; path([beside(b, -b.hx, t), beside(b, b.hx, t)], c, 0.6); }
      path([beside(b, 0, -b.hy + 0.3), beside(b, 0, b.hy - 0.3)], c, 1.5); path([beside(b, -0.3, b.hy - 0.75), beside(b, 0, b.hy - 0.3), beside(b, 0.3, b.hy - 0.75)], c, 1.5);
      if (v[4] && !from) { const sd = v[4] < 0 ? -1 : 1, half = v[4] === 2 ? 0 : b.hy; path([beside(b, sd * b.hx, -b.hy), beside(b, sd * b.hx, half)], C.teal, 2.5); }
      if (S.view.s > 16) { const q = beside(b, 0, from ? b.hy + 0.35 : -b.hy + 0.45); o.label(from ? 'from below' : 'up', o.sx(q[0]), o.sy(q[1]), c, 10.5, 'center', true); }
      ctx.globalAlpha = faint;
    }
    function drawPool(v, on_) { const b = VP.box(plan(), 'pool'); o.poly(VP.corners(b), '#d9d4c7', on_ ? C.cream : C.wallLine, on_ ? 2.2 : 1); o.poly(VP.corners(Object.assign({}, b, { hx: b.hx - T, hy: b.hy - T })), '#3fa7c9'); if (S.view.s > 10) { o.label('Ornamental pool', o.sx(v.x), o.sy(v.y) - (S.view.s > 16 ? 6 : 0), C.cream, 11, 'center', true); if (S.view.s > 16) o.label('no swimming', o.sx(v.x), o.sy(v.y) + 9, C.cream, 10, 'center', true); } }
    function drawGarage(g, live, bad) {
      const p = plan(), sel = (k) => live && S.gsel.has(k);
      o.poly(VP.corners(VP.box(p, 'garage')), 'rgba(143,180,255,.08)', sel('garage') ? C.cream : 'rgba(143,180,255,.5)', sel('garage') ? 2 : 1, [6, 5]);
      g.bays.forEach((v, i) => { const k = 'bay:' + i, b = VP.box(p, k), c = sel(k) ? C.cream : bad.has(k) ? C.bad : '#8fb4ff'; o.poly(VP.corners(b), 'rgba(143,180,255,.14)', c, sel(k) ? 2.2 : 1.3); const w = 0.86, l = v.l * 0.42; o.poly([[-w, -l], [-w, l * 0.8], [-w * 0.7, l], [w * 0.7, l], [w, l * 0.8], [w, -l]].map(([u, t]) => beside(b, u, t)), 'rgba(143,180,255,.25)', c, 0.8); if (S.view.s > 9) o.label(String(v.n), o.sx(b.x), o.sy(b.y), C.cream, 12, 'center', true); });
      for (const k of VP.KITS) if (g.kit[k]) { const key_ = 'kit:' + k, b = VP.box(p, key_); o.poly(VP.corners(b), 'rgba(199,125,255,.35)', sel(key_) ? C.cream : '#c77dff', sel(key_) ? 2 : 1); if (S.view.s > 24) o.label(VP.KIT[k].replace(' station', ''), o.sx(b.x), o.sy(b.y), C.cream, 10, 'center', true); }
      if (live) for (const k of ['drive', 'door']) { const b = VP.box(p, k), c = sel(k) ? C.cream : C.orange; o.poly(VP.corners(b), null, c, sel(k) ? 1.8 : 0.9, [5, 5]); if (sel(k)) o.label(VP.nameOf(p, k), o.sx(b.x), o.sy(b.y), c, 10, 'center', true); }
    }
    function drawItem(v, key, on_, bad, live) {
      const b = VP.itemBox(v), c = on_ ? C.cream : bad ? C.bad : D.inkOf(v[0]), s = S.view.s;
      if (VP.isTree(v[0])) { const r = Math.max(b.hx, b.hy) * s; dot(v[1], v[2], r, 'rgba(63,174,109,.30)', c); dot(v[1], v[2], Math.max(2, 0.25 * s), '#7a5a3c'); }
      else { o.poly(VP.corners(b), (VP.UP[v[0]] ? 'rgba(255,192,77,.25)' : 'rgba(199,125,255,.25)'), c, on_ ? 2.2 : 1.1, bad ? [4, 3] : null); if (Math.min(b.hx, b.hy) * s > 7) path([beside(b, -b.hx * 0.7, b.hy * 0.7), beside(b, b.hx * 0.7, b.hy * 0.7)], c, 1.6); }        // the line: its back
      if (live && (on_ || (s > 34 && b.hx * s > 24))) o.label(VP.ITEMS[v[0]] || v[0], o.sx(b.x), o.sy(b.y), on_ ? C.cream : C.muted, 10, 'center', true);
    }
    function draw() {
      const p = plan(), k = here(), bad = badKeys(), none = new Set();
      // under the storey shown: the garden, and the walls it stands on, faint
      ctx.globalAlpha = 0.28; if (k >= 0) drawStorey(-1, false, none);
      if (k === -1) { ctx.globalAlpha = 0.35; drawStorey(0, false, none); }
      if (k > 0) { ctx.globalAlpha = 0.22; for (const [i, w] of p.walls.entries()) if (w[0] === k - 1) o.poly(VP.corners(VP.box(p, 'wall:' + i)), '#cfc7e0'); for (const s of p.slabs) if (s[0] === k - 1) o.poly([[s[1], s[2]], [s[3], s[2]], [s[3], s[4]], [s[1], s[4]]], 'rgba(150,132,190,.30)'); }
      ctx.globalAlpha = 1;
      drawStorey(k, true, bad);
      const one = S.gsel.size === 1 ? [...S.gsel][0] : null, b = one && VP.box(p, one);
      if (b && mine(one)) {
        if (turns(one) && !(S.drag && S.drag.kind === 'g-move')) { const h = handleOf(b); path([beside(b, 0, b.hy), h], C.teal, 1); dot(h[0], h[1], 5, C.teal); }
        for (const [, x, y] of ends(one)) dot(x, y, 5, C.teal);
        if (['slab', 'pool'].includes(kindOf(one))) o.label(fr(b.hx * 2 - (one === 'pool' ? T : 0)) + ' × ' + fr(b.hy * 2 - (one === 'pool' ? T : 0)) + ' m', o.sx(b.x), o.sy(b.y - b.hy) + 14, C.cream, 11, 'center', true);
      }
      if (spot && spot.k === k) { dot(spot.x, spot.y, 9, null, C.bad); dot(spot.x, spot.y, 3, C.bad); }
      const d = S.drag;
      if (d && d.kind === 'g-draw' && d.b) {
        if (DRAWN[d.what]) { path([d.a, d.b], C.orange, 4); o.label(fr(Math.hypot(d.b[0] - d.a[0], d.b[1] - d.a[1])) + ' m', o.sx((d.a[0] + d.b[0]) / 2), o.sy((d.a[1] + d.b[1]) / 2) - 12, C.orange, 12, 'center', true); }
        else { const c = d.what === 'hole' ? C.bad : d.what === 'pool' ? '#4aa8ff' : C.orange; o.poly([d.a, [d.b[0], d.a[1]], d.b, [d.a[0], d.b[1]]], c + '33', c, 1.6, d.what === 'hole' ? [5, 4] : null); o.label(fr(Math.abs(d.b[0] - d.a[0])) + ' × ' + fr(Math.abs(d.b[1] - d.a[1])) + ' m', o.sx((d.a[0] + d.b[0]) / 2), o.sy((d.a[1] + d.b[1]) / 2), c, 12, 'center', true); }
      }
      if (ghost && ghost.v && tool() && S.mode === '2d') drawGhost(ghost);
    }
    function drawGhost(g) {
      const v = g.v; ctx.globalAlpha = 0.65;
      if (g.kind === 'open') { if (v.s !== null) o.poly(VP.corners(VP.openingBox(v.w, [g.sub, v.s])), C.teal + '88', C.cream, 1.5); else o.poly(VP.corners(VP.box(plan(), 'wall:' + v.wall)), C.bad + '55', C.bad, 1.5); }
      else if (g.kind === 'item') drawItem(v, '', true, false, true); else if (g.kind === 'stair') drawStairs(v, true, false);
      else if (g.kind === 'garage') { const h = VP.GARAGES[Number(g.sub) || 1].wide / 2; o.poly([[v[0] - h, v[1]], [v[0] + h, v[1]], [v[0] + h, v[1] + VP.DEEP], [v[0] - h, v[1] + VP.DEEP]], 'rgba(143,180,255,.25)', C.cream, 1.5); }
      else if (g.kind === 'fgate') o.poly(VP.corners({ x: v[0], y: v[1], hx: VP.gateOf(g.sub).long / 2, hy: 0.1, a: turn }), 'rgba(255,62,150,.35)', C.cream, 1.5);
      else o.poly(VP.corners({ x: v[0], y: v[1], hx: 0.3, hy: 0.3, a: 0 }), 'rgba(255,250,244,.35)', C.cream, 1.2);
      ctx.globalAlpha = 1;
    }

    // ---- the panels ----------------------------------------------------------------------------------------------------------------------------------------------------------
    const button = (text, title, run, cls) => el('button', { type: 'button', class: 'tiny' + (cls ? ' ' + cls : ''), text, title, onclick: run });
    const choice = (name, value, list, run) => { const s = el('select', { onchange: (e) => run(e.target.value) }, list.map(([v, text]) => el('option', Object.assign({ value: v, text }, v === value ? { selected: '' } : {})))); s.value = value; return el('div', { class: 'row' }, [el('label', { text: name }), s]); };
    const typed = (name, value, most, run) => { const i = el('input', { type: 'text', maxlength: String(most), value }); i.value = value; i.addEventListener('keydown', (e) => e.stopPropagation()); i.addEventListener('change', () => run(String(i.value))); return el('div', { class: 'row' }, [el('label', { text: name }), i]); };
    const line = (name, value, cls, title) => el('div', { class: 'audit-line ' + (cls || ''), title: title || '' }, [el('span', { text: name }), el('span', { text: String(value) })]);
    // The left panel, in place of the catalogue: only what the game can build in a villa.
    function parts() {
      const host = $('villa-parts');
      if (!host) return;
      host.hidden = !on();
      if (!on()) return;
      const chip = (text, kind, sub, title) => el('button', { type: 'button', class: is(kind, sub || '') ? 'on' : '', text, title: title || text, onclick: arm(kind, sub) });
      const group = (name, ...lines) => el('details', { open: open_ === name ? '' : null, ontoggle: (e) => { if (e.target.open && open_ !== name) { open_ = name; parts(); } } }, [el('summary', { text: name })].concat(lines.map((l) => el('div', { class: 'chips' }, l))));
      const g = plan().garage;
      fill(host, el('div', { class: 'panel-title', text: 'Villa' }), el('div', { class: 'hint', text: 'Choose a part, then click or draw on the plan. New parts go ' + (storey().roof ? 'on the roof' : storeyIn(here())) + '.' }),
        group('Walls and doors', [chip('Wall', 'wall', '', 'Draw a wall (B): the inside is on its left')].concat(Object.entries(VP.OPENINGS).map(([k, t]) => chip(t, 'open', k, t + ': click on a wall. It takes ' + fr(VP.widthOf(k)) + ' m')))),
        group('Floors and stairs', [chip('Floor slab', 'slab'), chip('Roof slab', 'roof'), chip('Balcony or terrace', 'terrace', '', 'A slab with guards on its open sides, and pillars'), chip('Hole', 'hole', '', 'Takes a rectangle out of the slabs of this floor'), chip('Stairs', 'stair', '', 'Stone stairs to the floor above, 5.88 m long: it opens the floor above'), chip('Glass guard', 'rail'), chip('Metal railing', 'long'), chip('Pillar', 'post'), chip('Room name', 'room')]),
        group('Garden', Object.entries(VP.FENCES).map(([k, t]) => (VP.gateOf(k) ? chip(t, 'fgate', k, t + ', ' + fr(VP.gateOf(k).long) + ' m: it opens when you come near') : chip(t, 'fence', k))).concat(chip('Ornamental pool', 'pool', '', VP.POOL_TEXT)), ...VP.GROUPS.filter((q) => q.where === 'garden').map((q) => q.items.map(([k, t]) => chip(t, 'item', k)))),
        ...VP.GROUPS.filter((q) => q.where !== 'garden').map((q) => group(q.name, q.items.map(([k, t]) => chip(t, 'item', k)))),
        group('Garage', g ? [chip('Parking place', 'bay')].concat(VP.KITS.map((k) => chip(VP.KIT[k], 'kit', k))) : [1, 2, 3].map((n) => chip('Garage for ' + plural(n, 'car'), 'garage', String(n), 'With its walls, its doors, its floor and its roof: against the house or alone in the garden'))));
    }
    const say = (kind) => (HINTS[kind] || (kind === 'long' ? HINTS.rail : kind === 'roof' ? HINTS.slab : HINTS.other)) + BACK;
    // Esc in a field: what was typed is forgotten, and the tool goes back to Select as it does on the plan.
    function field(row, value) { const i = row.children[1]; if (i) i.addEventListener('keydown', (e) => { if (e.key !== 'Escape') return; i.value = value; i.blur(); if (tool()) o.setTool('select'); }); return row; }
    // A wall whose ends are typed: its openings follow, or it stays as it was.
    function setWall(key, i, n) {
      const w = get(key), c = w.slice(1, 5); c[i - 1] = n;
      if (change((p) => { const s = VP.reshape(w, ...c.map(r2)); if (!s) return false; VP.put(p, key, s); return true; }, true)) return;
      toast((w[5] || []).length ? 'The openings of this wall do not fit in that length: nothing was changed.' : 'A wall is ' + fr(VP.PANEL) + ' m long at least: nothing was changed.', true); o.inspect();
    }
    // The inspector. Always ours: a villa has no other pieces.
    function inspect() {
      for (const k of [...S.gsel]) if (!get(k)) S.gsel.delete(k);                 // an undo can take away what was chosen
      S.sel.clear();
      const host = $('inspector'), list = [...S.gsel], p = plan(), t = tool();
      if (!list.length) {
        if (t) { const names = { wall: 'New wall', rail: 'New glass guard', long: 'New metal railing', fence: 'New fence', slab: 'New floor slab', roof: 'New roof slab', hole: 'Hole in the floor', stair: 'New stairs', post: 'New pillar', room: 'New room name', pool: 'New ornamental pool', terrace: 'New balcony or terrace', fgate: VP.FENCES[t[1]], garage: 'New garage', bay: 'New parking place', kit: 'New station' };
          fill(host, el('div', { class: 'item-title', text: t[0] === 'open' ? VP.OPENINGS[t[1]] : t[0] === 'item' ? VP.ITEMS[t[1]] : names[t[0]] }), el('div', { class: 'hint', text: say(t[0]) + '.' }), t[0] === 'pool' ? el('div', { class: 'note', text: VP.POOL_TEXT + '.' }) : null, t[0] === 'stair' || t[0] === 'item' || t[0] === 'fgate' ? o.numberRow('Turned', turn, 15, (v) => { turn = VP.full(v); o.draw(); }, '°') : null);
          return true; }
        fill(host, el('div', { class: 'item-title', text: S.doc.property.name }), ...VP.facts(p).map((f) => el('div', { class: 'item-sub', text: f })), el('div', { class: 'hint', text: 'You see ' + (storey().roof ? 'the roof' : VP.inWords(here())) + '. Click a part to change it, drag a box to choose several. Page Up and Page Down go from floor to floor.' }),
          el('div', { class: 'buttons' }, [button('Plan as text…', 'The text the game reads: copy it, or open another one', askText)]));
        return true;
      }
      const del = button('Delete', 'Delete (Del)', remove, 'danger'), spin = button('Turn 90°', 'R (Shift+R: 15°)', () => rotate(90)), copy = button('Duplicate', 'Ctrl+D', duplicate);
      if (list.length > 1) {
        const n = {}; for (const k of list) { const q = VP.nameOf(p, k); n[q] = (n[q] || 0) + 1; }
        fill(host, el('div', { class: 'item-title', text: plural(list.length, 'part') }), el('div', { class: 'item-sub', text: Object.entries(n).slice(0, 8).map(([q, c]) => (c > 1 ? c + ' × ' : '') + q).join(', ') }), el('div', { class: 'buttons' }, [spin, copy, del]));
        return true;
      }
      const k = list[0], v = get(k), kind = kindOf(k), to = (fn) => change((q) => fn(VP.get(q, k), q), true), num = (name, value, step, run, unit) => field(o.numberRow(name, fr(value), step, run, unit === undefined ? 'm' : unit), fr(value));
      const body = [], more = [], end_ = (i) => (n) => (kind === 'wall' ? setWall(k, i, n) : to((t_) => { t_[i] = n; }));
      if (TWO.includes(kind)) {
        body.push(el('div', { class: 'item-sub', text: fr(R.line(kind === 'fence' ? [0].concat(v.slice(1)) : v)[0]) + ' m' }), num('From X', v[1], 0.05, end_(1)), num('From Y', v[2], 0.05, end_(2)), num('To X', v[3], 0.05, end_(3)), num('To Y', v[4], 0.05, end_(4)));
        if (kind === 'wall') { const wi = Number(k.split(':')[1]), coat = VP.paintOf(p, wi)[0]; body.push(choice('Outside', coat ? coat[5] : '', [['', 'Bare concrete']].concat(Object.entries(VP.PAINT)), (n) => { let long = true; change((q) => { long = VP.paint(q, wi, n); return long; }, true); if (!long) toast('Paint needs 2.95 m of wall without a door or a window.', true); o.inspect(); })); more.push(button('Turn it over', 'The inside goes to the other side', () => flip(k))); body.push(choice('Windows', '', [['', 'As they are'], ['ww', 'Fill with two windows'], ['sl', 'Fill with tall windows'], ['glass', 'Fill with glass']], (n) => { if (!n) return; let many = 0; change((q) => { many = VP.windows(q, wi, n); return many > 0; }, true); if (!many) noRoom(p.walls[wi], n); o.inspect(); })); body.push(el('div', { class: 'hint', text: 'Drag it to move it, an end to stretch it. The arrow shows the inside.' })); (v[5] || []).forEach((q, j) => body.push(el('div', { class: 'audit-line' }, [el('a', { text: VP.OPENINGS[q[0]], onclick: () => pick(['open:' + k.split(':')[1] + ':' + j]) }), el('span', { text: 'at ' + fr(q[1]) + ' m' })]))); }
        else if (kind === 'fence' && VP.gateOf(v[0])) body.push(el('div', { class: 'hint', text: 'It is ' + fr(VP.gateOf(v[0]).long) + ' m long and ' + VP.gateOf(v[0]).opens + ' open when you come near, on foot or in a car. It never closes on a car.' }));
        else if (kind === 'fence') body.push(choice('Kind', v[0], Object.entries(VP.FENCES).filter(([n]) => !VP.gateOf(n)), (n) => to((t_) => { t_[0] = n; })));
        else body.push(choice('Kind', v[5] ? 'long' : 'glass', [['glass', 'Glass guard'], ['long', 'Metal railing']], (n) => { if (n === 'long' && R.line(v)[0] < 5.1) { toast('The metal railing comes in lengths of 5.10 m.', true); o.inspect(); return; } to((t_) => { t_.length = 5; if (n === 'long') t_.push(true); }); }));
      } else if (kind === 'open') {
        const [, wi, j] = k.split(':'), w = p.walls[wi];
        const fits = (n, wide) => VP.fit(w, n, v[1], wide, Number(j));
        // the nearest place to what was typed ; a small step from where it is goes on to the next one
        const along = (n) => {
          let s = VP.fit(w, v[0], n, v[2], Number(j));
          if (s !== null && Math.abs(s - v[1]) < 0.005 && Math.abs(n - v[1]) > 0.005) s = VP.fit(w, v[0], n, v[2], Number(j), Math.sign(n - v[1])) || s;
          if (s === null) noRoom(w, v[0], v[2], Number(j)); else if (Math.abs(s - n) > 0.02) toast('It is put at ' + fr(s) + ' m: the nearest place where the wall beside it can be built.');
          if (s === null || Math.abs(s - v[1]) < 0.005) o.inspect(); else to((t_) => { t_[1] = s; });
        };
        body.push(el('div', { class: 'item-sub', text: 'In a wall of ' + fr(R.line(w)[0]) + ' m, takes ' + fr(VP.widthOf(v[0], v[2])) + ' m' }), choice('Kind', v[0], Object.entries(VP.OPENINGS), (n) => { const s = fits(n); if (s === null) { noRoom(w, n, undefined, Number(j)); o.inspect(); return; } to((t_) => { t_.length = 2; t_[0] = n; t_[1] = s; }); }),
          num('Along the wall', v[1], 0.05, along));
        if (v[0] === 'gap' || v[0] === 'glass') body.push(num('Width', v[2] || VP.widthOf(v[0]), 0.1, (n) => { const wide = r2(Math.max(0.8, Math.min(12, n))), s = fits(v[0], wide); if (s === null) { noRoom(w, v[0], wide, Number(j)); o.inspect(); return; } to((t_) => { t_[1] = s; t_[2] = wide; }); }));
        if (v[0] === 'dw' || v[0] === 'dm') more.push(button('Swap door and window', '', () => flip(k)));
        more.push(button('The wall', 'Choose the wall it is in', () => pick(['wall:' + wi])));
      } else if (kind === 'slab') {
        const least = (a, b) => (v[a] - v[b] >= 4.15 ? 1.38 : 4.16);               // a panel is 4.16 m long and 1.38 m wide at least
        body.push(el('div', { class: 'item-sub', text: fr(v[3] - v[1]) + ' × ' + fr(v[4] - v[2]) + ' m' }), num('Left', v[1], 0.05, (n) => to((t_) => { t_[1] = Math.min(n, t_[3] - least(4, 2)); })), num('Right', v[3], 0.05, (n) => to((t_) => { t_[3] = Math.max(n, t_[1] + least(4, 2)); })), num('Front', v[2], 0.05, (n) => to((t_) => { t_[2] = Math.min(n, t_[4] - least(3, 1)); })), num('Back', v[4], 0.05, (n) => to((t_) => { t_[4] = Math.max(n, t_[2] + least(3, 1)); })), choice('Kind', v[5], [['f', 'Floor'], ['r', 'Roof, one does not walk on it']], (n) => to((t_) => { t_[5] = n; })));
      } else if (kind === 'stair') {
        const tips_ = tips.filter((q) => q.src === k);
        body.push(el('div', { class: 'item-sub', text: 'Up to ' + VP.inWords(v[0] + 1) + ': ' + R.STEP.risers + ' steps, ' + fr(VP.RUN) + ' m long' }), num('Foot X', v[1], 0.05, (n) => to((t_) => { t_[1] = n; })), num('Foot Y', v[2], 0.05, (n) => to((t_) => { t_[2] = n; })), choice('Goes to', String(v[3]), [['0', 'The back'], ['90', 'The left'], ['180', 'The street'], ['270', 'The right']].concat([0, 90, 180, 270].includes(v[3]) ? [] : [[String(v[3]), v[3] + '°']]), (n) => to((t_) => { t_[3] = Number(n); })),
          choice('Glass side', String(v[4] || 0), [['0', 'None'], ['1', 'On the right'], ['-1', 'On the left'], ['2', 'On the right, first half']], (n) => to((t_) => { t_[4] = Number(n); })), ...tips_.map((q) => el('div', { class: 'hint warn', text: q.text })));
        more.push(button('Open the floor above', 'Makes the hole the stairs need', () => openAbove(k)));
      } else if (kind === 'item') {
        const e_ = VP.sizeOf(v[0]);
        body.push(el('div', { class: 'item-sub', text: [0, 1, 2].map((i) => Math.round((e_.hi[i] - e_.lo[i]) * 100)).join(' × ') + ' cm, ' + storeyIn(v[4]) }), num('X', v[1], 0.05, (n) => to((t_) => { t_[1] = n; })), num('Y', v[2], 0.05, (n) => to((t_) => { t_[2] = n; })), num('Turned', v[3] || 0, 15, (n) => to((t_) => { t_[3] = VP.full(n); }), '°'), num('Raised', v[5] || 0, 0.05, (n) => to((t_) => { t_[5] = Math.max(0, Math.min(12, n)); })));
      } else if (kind === 'room') body.push(typed('Name', v[3], 24, (n) => { const c = n.replace(/[^A-Za-z0-9 ]/g, ' ').replace(/ +/g, ' ').trim().slice(0, 24); if (c) to((t_) => { t_[3] = c; }); }), el('div', { class: 'hint', text: 'The check walks from the street to this place: put it where one stands.' }));
      else if (kind === 'post') body.push(num('X', v[1], 0.05, (n) => to((t_) => { t_[1] = n; })), num('Y', v[2], 0.05, (n) => to((t_) => { t_[2] = n; })), el('div', { class: 'hint', text: 'It holds the floor above.' }));
      else if (kind === 'pool') body.push(el('div', { class: 'note', text: VP.POOL_TEXT + '.' }), num('Width', v.w, 0.1, (n) => to((t_) => { t_.w = Math.max(2, Math.min(20, n)); })), num('Depth', v.d, 0.1, (n) => to((t_) => { t_.d = Math.max(2, Math.min(20, n)); })), num('X', v.x, 0.05, (n) => to((t_) => { t_.x = n; })), num('Y', v.y, 0.05, (n) => to((t_) => { t_.y = n; })));
      else if (kind === 'garage') body.push(el('div', { class: 'item-sub', text: plural(v.bays.length, 'place') + ', ' + plural(v.gates.length, 'door') }), num('Width', v.w, 0.1, (n) => to((t_) => { t_.w = n; })), num('Depth', v.d, 0.1, (n) => to((t_) => { t_.d = n; })), num('X', v.x, 0.05, (n) => to((t_) => { t_.x = n; })), num('Front', v.y, 0.05, (n) => to((t_) => { t_.y = n; })), el('div', { class: 'hint', text: 'The room inside its walls. "Delete" takes the places and the stations away ; the walls stay.' }));
      else if (kind === 'entry') body.push(el('div', { class: 'hint', text: 'Where one comes in from the street: the check walks from there. Drag it along the street.' }), num('X', v[0], 0.05, (n) => to((t_) => { t_[0] = n; })), num('Y', v[1], 0.05, (n) => to((t_) => { t_[1] = Math.max(0, n); })));
      else {
        body.push(num('X', v.x, 0.05, (n) => to((t_) => { t_.x = n; })), num('Y', v.y, 0.05, (n) => to((t_) => { t_.y = n; })), num('Turned', v.yaw || 0, 15, (n) => to((t_) => { t_.yaw = VP.full(n); }), '°'));
        if (kind === 'bay') body.push(num('Width', v.w, 0.05, (n) => to((t_) => { t_.w = Math.max(2, Math.min(6, n)); })), num('Length', v.l, 0.05, (n) => to((t_) => { t_.l = Math.max(4, Math.min(12, n)); })));
        else body.push(el('div', { class: 'hint', text: kind === 'kit' ? 'The place of the equipment. It is bought in the game.' : kind === 'drive' ? 'Where a car that comes in stands.' : 'Where one goes from the garage into the house.' }));
        more.push(button('The garage', 'Choose the whole garage', () => pick(['garage'])));
      }
      const can = kind !== 'entry' && k !== 'drive' && k !== 'door';
      fill(host, el('div', { class: 'item-title', text: VP.nameOf(p, k) }), ...body, el('div', { class: 'buttons' }, more.concat(turns(k) || TWO.includes(kind) || kind === 'slab' || kind === 'pool' ? spin : [], VP.LISTS[kind] || kind === 'bay' ? copy : [], can ? del : [])));
      return true;
    }
    function openAbove(k) { if (!change((q) => VP.openAbove(q, VP.get(q, k)), true)) toast('The floor above is already open there.'); }
    // The text form, as the game reads it.
    function askText() {
      const box = el('textarea', { rows: '7', spellcheck: 'false', 'aria-label': 'Plan as text' }); box.value = VP.text(D.plan(S.doc));
      box.addEventListener('keydown', (e) => e.stopPropagation());
      dialog([el('h3', { text: 'Plan as text' }), el('div', { class: 'hint', text: 'This text is the whole villa: keep it, pass it on, or put another one in its place and open it.' }), box],
        [{ label: 'Close' }, { label: 'Copy', run: () => { const n = root.navigator; if (n && n.clipboard) n.clipboard.writeText(box.value).then(() => toast('The text is copied.'), () => toast('The browser refused to copy: choose the text and press Ctrl+C.', true)); else toast('This browser cannot copy: choose the text and press Ctrl+C.', true); } },
          { label: 'Open this text', cls: 'accent', run: () => readText(box.value) }]);
    }
    const UNREAD = { unreadable: 'This text is not a villa, or a part of it is missing. Nothing was changed.', version: 'This villa comes from a newer version of VCL. Nothing was changed.', too_big: 'This text is too long for a villa. Nothing was changed.' };
    function readText(text) {
      const got = R.read(String(text).trim());
      if (!got.plan) { toast(UNREAD[got.why], true); return false; }
      o.openNew(() => D.make(got.plan, got.plan.name));
      return true;
    }
    // The "Finishes" panel: the name, the plot, the floors and how they are shown.
    function looks() {
      const p = plan(), size = (k, name, lo, hi, step) => o.numberRow(name, fr(p[k]), step, (v) => { change((q) => { q[k] = r2(Math.max(lo, Math.min(hi, v))); }, true); if (k !== 'raise') { o.fit(); o.draw(); } }, 'm');
      fill($('finishes'), typed('Name', S.doc.property.name, 40, (n) => { const v = D.nameText(n); if (v) { S.doc.property.name = v; o.changed(); o.homes(); } }),
        choice('Floors above', above, ABOVE, (v) => { above = v; o.refresh(); }), size('w', 'Plot, width', 8, 60, 0.5), size('d', 'Plot, depth', 8, 60, 0.5), size('raise', 'Ground floor raised by', 0, 0.32, 0.02),
        choice('Paint all outside walls', '', [['', 'As they are'], ['none', 'Bare concrete']].concat(Object.entries(VP.PAINT)), (n) => { if (!n) return; let many = 0; change((q) => { many = VP.paintAll(q, n === 'none' ? '' : n); return many > 0; }, true); if (!many) toast('Paint needs 2.95 m of wall without a door or a window.', true); looks(); }),
        el('div', { class: 'buttons' }, [button('Add a floor', 'A copy of the top floor, over it', addFloor), VP.top(p) > 0 ? button('Remove the top floor', '', () => removeFloor(), 'danger') : null].filter(Boolean)),
        here() >= 0 && !storey().roof ? el('div', { class: 'buttons' }, [button('Copy this floor', 'Its walls, slabs and guards, on a new floor right over it', () => copyFloor(here(), false)), button('Copy it with its furniture', 'The same with what stands on it', () => copyFloor(here(), true)), here() > 0 && here() < VP.top(p) ? button('Remove this floor', 'The floors above come down', () => removeFloor(here()), 'danger') : null].filter(Boolean)) : null,
        el('div', { class: 'hint', text: 'No basement: a villa stands on the ground of the city, and the game does not let anybody dig in it.' }),
        p.pool ? el('div', { class: 'note', text: VP.POOL_TEXT + '.' }) : null);
    }
    let checked = null;
    function check() {
      // furniture of the apartments has no place in a villa: whatever tool brought it, it goes
      if (S.doc.items.length || S.doc.walls.length) { S.doc.items = []; S.doc.walls = []; toast('A villa takes the parts of its own list, on the left.', true); }
      if (checked !== plan()) { checked = plan(); found = R.check(checked); tips = Help.advice(checked, found); spot = null; parts(); }
      return found;
    }
    function show(q) {
      if (q.src && get(q.src)) return pick([q.src]);
      if (q.k !== undefined) return go(q.k);
      if (!q.at) return undefined;
      const [k, x, y] = q.at; go(k); spot = { k, x, y }; clear(); S.view.cx = x; S.view.cy = y; o.setMode2d(); o.inspect(); o.draw();
      return undefined;
    }
    // One click: the page puts it right, as one step of undo.
    const FIXED = { wall: 'The openings went to the nearest places where the wall can be built.', slab_size: 'The slab is as large as its smallest panel now.', slab: 'The floor is laid between the walls.', over: 'It is covered now.', roof: 'The roof is laid.', open_above: 'The floor above is open for the stairs.', item: 'It stands beside the wall now.', way: 'There is a way through the wall now: move it, or choose another kind.', stairs: 'The stairs are where one can walk up them.' };
    const TITLES = { wall: 'Moves the openings of the wall, or makes a wall as long as a panel', slab_size: 'Makes the slab as large as the smallest panel', slab: 'Lays the floor between the walls', over: 'Lays a floor over it', roof: 'Lays a roof on the walls', open_above: 'Makes the hole the stairs need', item: 'Moves it out of the wall', way: 'Puts a door or an open way in a wall', stairs: 'Puts the stairs where one can walk up', floor: 'Puts a floor above, a copy of this one' };
    function mend(q) {
      if (q.fix === 'floor') return addFloor();
      const next = Help.mend(plan(), q);
      if (!next) return toast(q.fix === 'stairs' ? 'No place was found for the stairs: they need about 3 × 8 m free of walls and furniture, on both floors.' : 'That could not be put right by itself.', true);
      if (!change((p) => { for (const k of Object.keys(next)) p[k] = next[k]; })) return undefined;
      toast(FIXED[q.fix]);
      return undefined;
    }
    // The places one can fall from are one line for each level: a hole has dozens.
    function gathered(list) {
      const first = {};
      return list.filter((q) => { if (q.code !== 'fall') return true; const k = q.at[0]; if (first[k]) { first[k].more++; return false; } first[k] = { more: 0 }; return true; }).map((q) => (q.code === 'fall' && first[q.at[0]].more ? Object.assign({}, q, { text: q.text + ' And ' + plural(first[q.at[0]].more, 'more place') + ' there.' }) : q));
    }
    function audit() {
      const list = gathered(found.list).map((q) => Object.assign({}, q, Help.fixOf(plan(), q, tips))), n = list.length;
      const row = (q, cls) => [el('div', { class: 'audit-line ' + cls, 'data-code': q.code }, [q.src || q.at || q.k !== undefined ? el('a', { text: q.text, title: 'Show it', onclick: () => show(q) }) : el('span', { text: q.text }), q.fix ? button('Fix it', TITLES[q.fix], () => mend(q)) : null].filter(Boolean)), !q.fix && Help.noWay(plan(), q) ? el('div', { class: 'hint why', text: Help.noWay(plan(), q) }) : null];
      fill($('audit'), n ? null : el('div', { class: 'audit-line ok' }, [el('span', { text: 'Nothing wrong for the game' }), el('span', { text: plural(found.count, 'piece') })]), ...tips.filter((q) => q.code !== 'no_way_up' || !found.list.some((f) => f.code === 'no_way' && f.k === q.k)).flatMap((q) => row(q, 'warn')), ...list.slice(0, 12).flatMap((q) => row(q, 'bad')),
        n > 12 ? el('div', { class: 'hint', text: 'and ' + (n - 12) + ' more.' }) : null, el('div', { class: 'hint', text: n ? 'The game refuses a villa until these are put right.' : 'The same checks as the game: one walks from the street to every room.' }));
    }
    function weight() {
      const c = VP.count(found.parts), many = c.total > c.most;
      fill($('weight'), el('div', { class: 'wbar', role: 'img', 'aria-label': c.total + ' objects' }, [el('i', { class: many ? 'bad' : '', style: 'width:' + Math.min(100, c.total / (c.most * 1.25) * 100).toFixed(1) + '%' }), el('b', { style: 'left:80%' })]),
        line('Objects in game', c.total + ' / ' + c.most, many ? 'bad' : 'ok', 'What the game has to hold at once, cars not counted: only the furniture of the floor you are on stands'), ...c.parts.map(([name, n]) => line(name, n)),
        line('Building work, new', dollars(R.value(plan())), '', 'What this house is worth to its builders. The game counts it itself when you order the works: you pay what is more than what you paid before, and the builders'), button('Join what can be', 'Slabs, walls, guards and fences that go on in a line become one: fewer objects for the same house', tidy),
        line('Text of the plan', VP.text(plan()).length + ' / ' + VP.LIMITS.text, '', 'How long the text of a villa may be'), el('div', { class: 'hint', text: many ? 'Take some walls, fences or trees away, or join what can be.' : 'The furniture of the other floors and the low things of the garden make room when there is little: the fullest place counts.' }));
    }
    // The "Levels" box: the roof on top, the garden under everything.
    function levels() {
      return rows().map((s, i) => ({ s, i })).reverse().map(({ s, i }) => el('button', { class: 'tiny' + (i === S.floor ? ' on' : ''), text: s.name, title: s.k < 0 ? 'The plot: trees, fences, pool' : s.roof ? 'The roof, and the whole house in 3D' : 'Floor ' + fr(s.z) + ' m over the ground', onclick: () => go(s.k) }))
        .concat(el('button', { class: 'tiny', text: '+ floor', title: 'A copy of the top floor, over it', onclick: addFloor }));
    }

    // ---- where a villa starts: the same page as the ready-made apartments ----------------------------------------------------------------------------------------------
    const pictures = new Map();
    const image = (project) => { const k = project.villa; if (!pictures.has(k)) { if (pictures.size > 100) pictures.clear(); pictures.set(k, o.imageUrl(D.picture(project))); } return pictures.get(k); };
    function startPage(take) {
      const card = (name, make, text, what) => { const project = make(); return el('div', { class: 'pcard' }, [
        el('button', { type: 'button', class: 'ppic', title: 'Open "' + name + '"', onclick: () => { close(); take(make()); } }, [el('img', { src: image(project), alt: '', decoding: 'sync' })]),
        el('div', { class: 'phead' }, [el('b', { text: name })]), text ? el('div', { class: 'muted', text }) : null, ...(project.villa && VP.decode(project.villa).slabs.length ? D.facts(project) : []).map((f) => el('div', { class: 'muted', text: f })),
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny accent', text: 'Start from this ' + (what || 'villa'), onclick: () => { close(); take(make()); } })])].filter(Boolean)); };
      dialog([el('h3', { text: 'Villas' }), o.newTabs('villa'), el('div', { class: 'ptools' }, [el('span', { class: 'muted', text: 'Houses of several storeys with a garden. Start from one: walls, floors, stairs, garden and furniture are all yours to change. The villa of the game stays as it is.' })]),
        el('div', { class: 'pgrid', id: 'villa-presets' }, R.presets().map((id) => card(R.get(id).name, () => D.preset(id), D.TEXT[id]))),
        el('h3', { text: 'From nothing' }), el('div', { class: 'pgrid', id: 'villa-start' }, D.START.map((s) => card(s.name, () => D.start(s.id), s.text, 'plot'))),
        el('div', { class: 'hint', text: 'Checked as the game checks them. ' + VP.POOL_TEXT + '.' })], null, 'lib');
    }

    // ---- to the game (tools/studio_bridge.py, "villa") ------------------------------------------------------------------------------------------------------------------------
    const NOT_YET = 'Villas cannot be sent to the game yet: the mod on this computer does not say that it can build them.';
    const WHY = { running: 'The game is running: close it, then send again.', unknown: 'VCL Studio could not check whether the game is running.', no_report: NOT_YET, bad_target: 'That is not a villa of the game.', bad_plan: 'The plan could not be read.', unknown_villa: 'The game does not know this villa.', not_owned: 'You do not own this villa in the loaded save.' };
    const SAID = { version: 'it was made by a newer VCL Studio', mode: 'it was sent for the other game mode', bad_target: 'the game knows no such villa', unknown: 'the game knows no such villa', not_owned: 'you do not own it', unreadable: 'the plan could not be read', plan: 'the plan did not pass the checks', too_big: 'it has too many objects', kept: 'it could not be saved', too_many: 'too many plans at once' };
    function said(text) {
      const [word, a, more] = String(text || '').split('|'), dot = (t) => t.replace(/[. ]+$/, '') + '.';
      return word === 'applied' ? 'The last plan is built in the game.' : word === 'waiting' ? 'The last plan is in the game: ' + dot(a || 'later') : word === 'refused' ? 'The last plan was refused: ' + dot((SAID[a] || a) + (more && more !== '-' ? '. ' + more : '')) : '';
    }
    async function send(only) {
      const p = D.plan(S.doc), now = check(), open = only === 'open';
      if (!open && !now.ok) { toast('Not ready for the game: ' + now.list[0].text + (now.list.length > 1 ? ' (' + (now.list.length - 1) + ' more in "Check")' : ''), true); return; }
      let s;
      try { const r = await o.api('/api/villa'); s = r.res && r.res.ok ? r.res : null; } catch (e) { toast(o.DOWN, true); return; }
      if (!s) { toast(o.OLD, true); return; }
      if (!s.mode) return dialog([el('h3', { text: 'Not in the game yet' }), el('div', { text: NOT_YET }), el('div', { class: 'hint', text: 'Nothing was sent. "Save", "Export", "Share" and "Plan as text" keep your villa until then.' })]);
      if (s.running && !open) return dialog([el('h3', { text: 'The game is running' }), el('div', { text: 'Close the game, then click "Send to the game" again.' }), el('div', { class: 'hint', text: 'Nothing was sent.' })]);
      const ids = Object.keys(s.villas || {}).sort((a, b) => Number(s.villas[b].owned) - Number(s.villas[a].owned) || s.villas[a].name.localeCompare(s.villas[b].name)), text = VP.text(p);
      const kept = (id) => ((s.designs || {})[id] || []).filter((t) => t !== (s.plans || {})[id]), bill = (id) => R.works(R.value(p), (s.worth || {})[id] || 0);
      const row = (id) => { const q = s.villas[id], big = !open && (p.w > q.w || p.d > q.d), note = big ? 'Your plot is ' + fr(p.w) + ' × ' + fr(p.d) + ' m: too large for this one. Change "Plot, width" and "Plot, depth" in Finishes.' : said((s.status || {})[id]); return el('div', { class: 'pitem' }, [el('span', { class: 'ptext' }, [el('b', { text: q.name || id }), el('span', { class: 'muted', text: '  ' + plural(q.levels, 'level') + ' · ' + q.w + ' × ' + q.d + ' m' + (q.owned ? '' : ' · not yours') + ((s.waiting || {})[id] ? ' · a plan is waiting' : '') }), note ? el('div', { class: 'hint', text: note }) : null, !open && q.owned && !big && (s.worth || {})[id] !== undefined ? el('div', { class: 'hint', text: 'The works: about ' + dollars(bill(id)) + '. The game sets the price when you order them.' }) : null].filter(Boolean)),
        el('span', { class: 'pbuttons' }, [(s.waiting || {})[id] ? button('Take back', 'The plan that waits is removed', () => { close(); post(id, null); }) : null, (s.plans || {})[id] ? button('Open it', 'The plan the game has now', () => { close(); readText(s.plans[id]); }) : null, ...(open ? kept(id).map((t) => { const d = VP.decode(t); return d ? button('Open "' + d.name + '"', 'Another plan the game keeps for this villa', () => { close(); readText(t); }) : null; }) : []), q.owned && !open && !big ? button('Send here', '', () => { close(); post(id, text, q.name || id); }, 'accent') : null].filter(Boolean))]); };
      return dialog([el('h3', { text: open ? 'The villas of the game' : 'Which villa gets this plan?' }), open ? null : el('div', { text: '"' + p.name + '" · ' + plural(VP.top(p) + 1, 'level') + '. Nothing is built or paid yet: in the game, open the page of your villa, "Building works", see the price and order.' }), ids.length ? el('div', { class: 'plist' }, ids.map(row)) : el('div', { class: 'note', text: 'You have no villa in the game yet: buy one there first.' }), p.pool ? el('div', { class: 'hint', text: VP.POOL_TEXT + '.' }) : null].filter(Boolean), [{ label: open ? 'Close' : 'Cancel' }]);
    }
    // A plan that waits there and that this page did not send (another page of the Studio did, a moment ago perhaps) is not replaced
    // unasked: the server refuses, over: the one that may go.
    const sent = {};
    async function post(target, text, name, over) {
      let r;
      try { r = await o.api('/api/villa', over ? { target, plan: text, over } : { target, plan: text }); } catch (e) { toast(o.DOWN, true); return undefined; }
      if (r.res && r.res.ok) sent[target] = text;
      if (r.res && r.res.code === 'waits' && r.res.waiting) {
        const w = r.res.waiting, d = VP.decode(w), go_ = () => post(target, text, name, w);
        if (w === sent[target] && w !== over) return go_();
        return dialog([el('h3', { text: 'Another plan is waiting. Replace it?' }), el('div', { text: (d ? '"' + d.name + '"' : 'It') + ' waits for "' + name + '" and was not sent by this page. The game takes one plan at a time.' })],
          [{ label: 'Cancel' }, { label: 'Replace it', cls: 'accent', run: go_ }]);
      }
      if (r.res && r.res.ok) toast(text === null ? 'The plan was taken back.' : 'Sent to "' + name + '". Start the game, load your save and open the page of the villa: "Building works".');
      else if (r.status === 404 || r.status === 405) toast(o.OLD, true);
      else toast(((r.res && (WHY[r.res.code] || r.res.error || r.res.code)) || 'Error ' + r.status) + ' Nothing was sent.', true);
      return undefined;
    }

    // ---- what the page asks when a project is opened or changed ----------------------------------------------------------------------------------------------------------------
    function entered() {
      ghost = null; spot = null;
      if (!on()) { if (S.tool.startsWith('v:')) o.setTool('select'); parts(); return; }
      if (doc.body && doc.body.setAttribute) doc.body.setAttribute('data-project', 'villa');
      $('tool-window').hidden = true; $('tool-space').hidden = true;
      if (!['select', 'build', 'measure'].includes(S.tool)) o.setTool('select');
      if (S.floor === 0 && VP.top(plan()) >= 0) { S.floor = 1; o.floors(); }        // the ground floor first
      check(); parts(); audit(); o.inspect(); o.draw();
    }
    function hint() {
      if (!on()) return '';
      if (S.mode === 'walk') return 'WASD or arrows to walk, drag to look; you can climb the stairs';
      if (S.mode === 'air') return (S.gsel.size ? 'Drag the handles to move or turn the part; drag beside it to turn the view' : 'Drag to turn, wheel to zoom, click a part to choose it; the buttons on the right change floor');
      const t = tool();
      if (t) return say(t[0]);
      if (S.tool === 'measure') return 'Press and drag between two points to measure';
      return S.gsel.size ? 'R turns, Ctrl+D copies, arrow keys nudge, Del deletes' : 'Click a part to choose it, drag a box to choose several';
    }
    // Where a walk starts: at the street, or on the floor shown where the check could walk.
    function from() {
      const p = plan(), k = storey().roof ? 0 : here();
      if (k < 1) return { x: p.entry[0], y: p.entry[1], yaw: 0, z: 0 };
      const r = p.rooms.find((q) => q[0] === k && check().reached(q[0], q[1], q[2]) && found.body.fits(q[1], q[2], VP.level(p, k)));
      return r ? { x: r[1], y: r[2], yaw: 0, z: VP.level(p, k) } : { x: p.entry[0], y: p.entry[1], yaw: 0, z: 0 };
    }
    // In 3D the handles of the homes (js/gizmo.js) move and turn the selection. While it is dragged only its shapes move ; the plan is
    // checked and drawn again when it is let go: one drag, one step of undo.
    let shown = null, held = null;
    const spinning = (list) => list.length > 0 && list.every((k) => turns(k) || TWO.includes(kindOf(k)) || kindOf(k) === 'slab' || k === 'pool');
    function handles() {
      if (held) return { origin: held.origin, angle: 0, flat: true };
      const list = S.mode === 'air' ? moving() : [];
      if (!list.length) return null;
      return { origin: middle(list).concat(R.level(plan(), Math.max(-1, Math.min(...list.map((k) => VP.storeyOf(plan(), k)))))), angle: 0, flat: true };
    }
    function grab(handle, ray) {
      const list = moving(), g = handles();
      if (!g || handle === 'z' || (handle === 'ring' && !spinning(list))) return false;
      const st = root.VCLGizmo.begin(handle, ray, g);
      if (!st) return false;
      const lead = list[list.length - 1];
      held = { st, handle, from: g.origin, origin: g.origin, before: plan(), list, turn: 0, d: { kind: 'g-move', lead, x0: 0, y0: 0, pushed: true, before: plan(), start: list.map((k) => ({ k, t: VP.clone(get(k)) })) } };
      return true;
    }
    function pull(ray, e) {
      if (!held) return '';
      const ring = held.handle === 'ring', free = !!(e && e.altKey), res = root.VCLGizmo.drag(held.st, ray, { step: S.grid && !free && held.handle !== 'xy' ? S.step : 0, turn: square(held.list) ? 90 : e && e.shiftKey ? 1 : 15 });
      if (!res) return '';
      S.doc.villa = held.before;
      if (ring) { held.turn = res.turn; const next = VP.clone(held.before); spun(next, held.list, res.turn); S.doc.villa = next; o.inspect(); } else move(held.d, res.delta[0], res.delta[1], held.handle === 'xy' ? e : { altKey: true });
      const [x, y] = middle(held.list), dx = x - held.from[0], dy = y - held.from[1];
      if (!ring) held.origin = [x, y, held.from[2]];
      follow();
      return ring ? (res.turn < 0 ? '−' : '+') + fr(Math.abs(res.turn), 0) + '°' : 'X ' + fr(x) + '   Y ' + fr(y) + ' m   (' + fr(Math.hypot(dx, dy)) + ' m away)';
    }
    function follow() {
      if (!shown) return;
      const now = plan(), had = held.before, rad = (v) => v * Math.PI / 180;
      const lead = (key) => { const q = key.split(':'); return held.list.includes(key) ? key : q[0] === 'open' && held.list.includes('wall:' + q[1]) ? 'wall:' + q[1] : ['bay', 'kit', 'door', 'drive'].includes(q[0]) && held.list.includes('garage') ? 'garage' : null; };
      for (const list of [shown.made, shown.pads]) for (const [key, h] of list) {
        const k = lead(key), node = h.node || h;
        if (!k) continue;
        // against a wall a piece of furniture turns too
        const b0 = VP.box(had, k), b1 = VP.box(now, k), t = held.handle === 'ring' ? rad(held.turn) : rad((b1.a || 0) - (b0.a || 0)), c = Math.cos(t), s = Math.sin(t);
        node.rotation.y = t; node.position.set(b1.x - (b0.x * c - b0.y * s), 0, -(b1.y - (b0.x * s + b0.y * c)));
      }
      o.moved();
    }
    function release(cancelled) {
      const h = held;
      held = null;
      if (!h) return;
      const next = plan();
      S.doc.villa = h.before;
      if (cancelled || VP.text(next) === VP.text(h.before)) { o.inspect(); o.refresh(); return; }
      o.remember(); S.doc.villa = next;
      up(h.d);
    }
    const view = {
      handles, grab, pull, release,
      extra: (THREE) => { const v = o.view(), walk = S.mode === 'walk'; return shown = View ? View.build(THREE, plan(), { k: here(), above, chosen: S.gsel, walk, lamps: v.lamps, all: v.walls === 'all', shape: o.shape && ((m) => o.shape(THREE, m)), from: from() }) : null; },
      look: () => (View ? View.LOOK : null),
      clicked: (part, add) => { if (!add) clear(); if (part && get(part)) { const k = VP.storeyOf(plan(), part); if (k !== here() && !storey().roof) go(k); S.gsel.add(part); } o.inspect(); o.draw(); o.refresh(); },
      // One step of the walk: the height one stands at after it, or null when something is in the way.
      climb: () => (on() && S.mode === 'walk' ? (x, y, z) => { const p = plan(), b = check().body, B = R.BODY; if (Math.abs(x) > p.w / 2 || y < -1.5 || y > p.d) return null; const g = b.ground(x, y, z + B.step); return g < z - B.drop || !b.fits(x, y, g) ? null : g; } : null),
    };
    const count = () => plural((found || nowhere()).count, 'piece') + ' · ' + S.doc.property.name;
    return { on, down, move, up, boxed, hover, key, draw, parts, inspect, looks, audit, mend, weight, levels, startPage, send, said, entered, hint, check, clear, view, image, count, pick, put, drawn, remove, rotate, flip, duplicate, addFloor, removeFloor, copyFloor, tidy, newGarage, go, here, readText, askText, change,
      extent: () => [], sync: () => D.sync(S.doc), found: () => found, tips: () => tips, setAbove: (v) => { above = v; o.refresh(); }, HINTS };
  }
  root.VCLVilla = { start };
})(typeof self !== 'undefined' ? self : this);
