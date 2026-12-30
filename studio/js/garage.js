// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio, Garage Builder: what the page does when the open project is a garage or a parking level. The page stays the
// one of the apartments (js/app.js): the furniture tools go on working for the decoration, and this file adds the parts of a
// parking (places, walls, pillars, lamps, gate, lift, stations), its checks, its start page and how it is sent.
// js/app.js calls it at a few points, always behind on(); with an apartment open nothing here runs.
(function (root) {
  'use strict';
  const PARTS = [
    ['bay', 'Parking space', 'P'], ['pillar', 'Pillar'], ['lamp', 'Lamp'], ['gate', 'Roller gate'], ['barrier', 'Barrier'], ['lift', 'Lift'], ['drive', 'Arrival', null, 'Where a car that comes in stands'],
    ['repair', 'Repair station'], ['paint', 'Paint station'], ['custom', 'Customization'],
  ];
  const KITS = ['repair', 'paint', 'custom'], ONCE = ['gate', 'lift', 'drive'];
  const HINTS = { bay: 'Click where the place goes; it sticks to the walls and to the place beside (Alt: free), R turns it, V goes back to choosing',
    wall: 'Press and drag to draw a wall; V goes back to choosing', other: 'Click on the plan to put it there; V goes back to choosing' };

  function start(o) {
    const { S, P, el, fill, $, C, ctx, toast, dialog, close, fr, plural } = o, GP = root.VCLGaragePlan, D = root.VCLGarageDoc, View = root.VCLGarageView, doc = root.document;
    const { r2 } = P, r1 = (v) => fr(v, 1);
    const NEXT = { t: 'standard', w: 2.6, l: 5.2, yaw: 0 };                    // the next parking space to put down
    const on = () => !!(S.doc && S.doc.parking), plan = () => S.doc.parking, sel = () => S.gsel;
    let found = { ok: true, list: [] }, ghost = null, cars = 'some', more = false, gear = false;
    S.gsel = new Set();

    // ---- the parts: a key is "bay:3", "wall:0", "pillar:2", "lamp:1", "gate", "lift", "drive", "kit:repair" ---------------
    const LISTS = { bay: 'bays', wall: 'walls', pillar: 'pillars', lamp: 'lamps' };
    function get(key) {
      const [k, i] = key.split(':'), p = plan();
      return LISTS[k] ? (p[LISTS[k]] || [])[i] || null : k === 'kit' ? (p.kit || {})[i] || null : p[k] || null;
    }
    const kindOf = (key) => key.split(':')[0];
    const nameOf = (key) => { const [k, i] = key.split(':'), t = get(key); return k === 'bay' ? 'Place ' + t.n : k === 'kit' ? GP.KIT[i] : { wall: 'Wall', pillar: 'Pillar', lamp: 'Lamp', gate: t && t.kind === 'barrier' ? 'Barrier' : 'Roller gate', lift: plan().kind === 'private' ? 'Door' : 'Lift', drive: 'Arrival' }[k]; };
    function keys() {
      const p = plan(), out = [];
      for (const k of Object.keys(LISTS)) (p[LISTS[k]] || []).forEach((x, i) => out.push(k + ':' + i));
      for (const k of ONCE) if (p[k]) out.push(k);
      for (const k of KITS) if (p.kit && p.kit[k]) out.push('kit:' + k);
      return out;
    }
    // The box of a part on the plan.
    function box(key) {
      const k = kindOf(key), t = get(key);
      if (!t) return null;
      if (k === 'bay') return GP.bayBox(t);
      if (k === 'wall') return GP.wallBox(t);
      if (k === 'pillar') return GP.pillarBox(t);
      if (k === 'lamp') return { x: t.x, y: t.y, hx: 0.36, hy: 0.36, a: 0 };
      if (k === 'gate') return { x: t.x, y: t.y, hx: t.w / 2, hy: 0.3, a: t.yaw };
      if (k === 'lift') return GP.cabinBox(t);
      if (k === 'kit') return GP.kitBox(t);
      return { x: t.x, y: t.y, hx: 0.9, hy: 2.25, a: t.yaw || 0 };
    }
    const within = (b, x, y, pad) => { const [rx, ry] = GP.right(b.a), [fx, fy] = GP.fwd(b.a), dx = x - b.x, dy = y - b.y; return Math.abs(dx * rx + dy * ry) <= b.hx + pad && Math.abs(dx * fx + dy * fy) <= b.hy + pad; };
    const ORDER = ['kit', 'pillar', 'lamp', 'gate', 'lift', 'wall', 'bay', 'drive'];
    function hit(x, y) {
      const pad = 3 / S.view.s, list = keys().sort((a, b) => ORDER.indexOf(kindOf(a)) - ORDER.indexOf(kindOf(b)));
      return list.find((k) => within(box(k), x, y, kindOf(k) === 'bay' ? 0 : pad + (k === 'gate' ? 0.15 : 0))) || null;
    }
    const freeNumber = () => { const used = new Set(plan().bays.map((b) => b.n)); let n = 1; while (used.has(n)) n++; return n; };
    function pick(list) { S.sel.clear(); S.wsel = null; S.win = null; S.gsel = new Set(list); o.inspect(); o.draw(); }
    function clear() { S.gsel.clear(); }
    // Every change goes through here: undo first, then the plan, then the page.
    // What the text of a plan cannot say (too many parts, out of reach) is not done: a file is never written that cannot be read.
    const sayable = () => !!GP.decode(GP.encode(Object.assign({}, plan(), { items: [] })));
    function change(fn, keep) {
      const before = S.doc.parking, next = GP.clone(before);
      S.doc.parking = next; fn(next);
      if (!sayable()) { S.doc.parking = before; toast('That is more than one level can hold.', true); return; }
      S.doc.parking = before; o.remember(); S.doc.parking = next; D.sync(S.doc); if (!keep) S.gsel = new Set([...S.gsel].filter((k) => get(k)));
      o.changed();
    }

    // ---- sticking to what is beside: one axis of the space at a time -------------------------------------------------------
    function stick(b, others, e) {
      if (!S.magnet || (e && e.altKey)) return b;
      const tol = Math.max(0.12, 10 / S.view.s), [rx, ry] = GP.right(b.yaw), [fx, fy] = GP.fwd(b.yaw), p = plan(), out = Object.assign({}, b);
      const along = (q, ax) => GP.corners(q).map((c) => c[0] * ax[0] + c[1] * ax[1]), span = (q, ax) => { const k = along(q, ax); return [Math.min(...k), Math.max(...k)]; };
      const boxes = others.filter((q) => { const t = Math.abs(GP.turn(q.yaw - b.yaw)) % 90; return Math.min(t, 90 - t) < 0.5; }).map(GP.bayBox);
      if (Math.abs(b.yaw % 90) < 0.5) boxes.push({ x: 0, y: p.d / 2, hx: p.w / 2, hy: p.d / 2, a: 0, room: true });
      for (const ax of [[rx, ry], [fx, fy]]) {
        const other = ax[0] === rx && ax[1] === ry ? [fx, fy] : [rx, ry], me = span(GP.bayBox(out), ax), mine = span(GP.bayBox(out), other);
        let best = tol, move = 0;
        for (const q of boxes) {
          const it = span(q, ax), side = span(q, other);
          if (!q.room && (side[0] > mine[1] + 0.5 || side[1] < mine[0] - 0.5)) continue;             // nowhere near on the other axis
          for (const d of [it[0] - me[0], it[1] - me[1]].concat(q.room ? [] : [it[0] - me[1], it[1] - me[0]])) if (Math.abs(d) < best) { best = Math.abs(d); move = d; }
        }
        out.x = r2(out.x + ax[0] * move); out.y = r2(out.y + ax[1] * move);
      }
      return out;
    }

    // ---- putting a new part ------------------------------------------------------------------------------------------------
    const tool = () => (typeof S.tool === 'string' && S.tool.startsWith('g:') ? S.tool.slice(2) : null);
    function at(what, x, y, e) {
      const p = plan(), gx = r2(o.gridSnap(x, e)), gy = r2(o.gridSnap(y, e));
      if (what === 'bay') return stick({ n: freeNumber(), x: gx, y: gy, yaw: NEXT.yaw, w: NEXT.w, l: NEXT.l, t: NEXT.t }, p.bays, e);
      if (what === 'pillar' || what === 'lamp') return { x: gx, y: gy };
      if (what === 'gate' || what === 'barrier') { const g = GP.toEdge(p, gx, gy, 5); return { x: g.x, y: g.y, yaw: g.yaw, w: 5, kind: what === 'gate' ? 'roller' : 'barrier' }; }
      if (what === 'lift') { const g = GP.toEdge(p, gx, gy, GP.CABIN.w); return { x: g.x, y: g.y, yaw: g.yaw }; }
      if (what === 'drive') return { x: gx, y: gy, yaw: p.gate ? p.gate.yaw : 0 };
      const g = GP.toEdge(p, gx, gy, GP.KITBOX.w);                              // a station stands against a wall
      return { x: g.x, y: g.y, yaw: g.yaw };
    }
    function put(what, x, y, e) {
      const t = at(what, x, y, e), list = LISTS[what];
      if (what === 'bay') { const i = plan().bays.findIndex((b) => Math.hypot(b.x - t.x, b.y - t.y) < 0.3); if (i >= 0) return pick(['bay:' + i]); }       // a double click makes one space, not two
      let key = what === 'barrier' ? 'gate' : KITS.includes(what) ? 'kit:' + what : what;
      change((p) => {
        if (list) { if (!p[list]) p[list] = []; p[list].push(t); key = what + ':' + (p[list].length - 1); }
        else if (KITS.includes(what)) { p.kit = p.kit || {}; p.kit[what] = t; }
        else p[key] = t;
        // the first gate says where a car arrives; without that the game would not know
        if (key === 'gate' && (what === 'gate' || what === 'barrier')) { const q = GP.beside(t, 0, 4, 0, 0); p.drive = { x: r2(q.x), y: r2(q.y), yaw: t.yaw }; }
      }, true);
      S.sel.clear(); S.gsel = new Set(get(key) ? [key] : []);
      if (!list) o.setTool('select');
      o.inspect(); o.draw();
    }

    // ---- the pointer on the plan. true: it was for a part of the garage ------------------------------------------------------
    const handleOf = (b) => { const [fx, fy] = GP.fwd(b.a), k = b.hy + 24 / S.view.s; return [b.x + fx * k, b.y + fy * k]; };
    const turns = (key) => ['bay', 'kit', 'drive'].includes(kindOf(key));
    function down(x, y, e, px, py) {
      const t = tool();
      if (t) { put(t, x, y, e); return true; }
      if (S.tool === 'build') { S.sel.clear(); clear(); S.drag = { kind: 'g-wall', a: o.buildPoint(x, y, e, null), b: null }; o.inspect(); return true; }
      if (S.tool !== 'select') return false;
      if (S.gsel.size === 1) {
        const key = [...S.gsel][0], b = box(key);
        if (b && turns(key)) { const h = handleOf(b); if (Math.hypot(o.sx(h[0]) - px, o.sy(h[1]) - py) < 9) { S.drag = { kind: 'g-turn', key, pushed: false }; return true; } }
        if (b && kindOf(key) === 'wall') { const w = get(key); for (const i of [0, 2]) if (Math.hypot(o.sx(w[i]) - px, o.sy(w[i + 1]) - py) < 9) { S.drag = { kind: 'g-end', key, i, pushed: false }; return true; } }
      }
      if (o.hit(x, y)) { if (S.gsel.size) clear(); return false; }              // the decoration stands on the floor: it comes first
      const key = hit(x, y);
      if (!key) { if (!e.shiftKey && S.gsel.size) { clear(); o.inspect(); } return false; }
      S.sel.clear(); S.wsel = null;
      if (e.shiftKey) { if (S.gsel.has(key)) S.gsel.delete(key); else S.gsel.add(key); } else if (!S.gsel.has(key)) S.gsel = new Set([key]);
      S.drag = S.gsel.has(key) ? { kind: 'g-move', lead: key, x0: x, y0: y, start: [...S.gsel].map((k) => ({ k, t: GP.clone(get(k)) })), pushed: false } : null;
      o.inspect(); o.draw();
      return true;
    }
    function set(key, v) {
      const [k, i] = key.split(':'), p = plan();
      if (LISTS[k]) p[LISTS[k]][i] = v; else if (k === 'kit') p.kit[i] = v; else p[k] = v;
    }
    function moved(key, t, dx, dy, alone) {
      const k = kindOf(key), p = plan(), r2 = (v) => Math.max(-90, Math.min(90, P.r2(v)));
      if (k === 'wall') return [r2(t[0] + dx), r2(t[1] + dy), r2(t[2] + dx), r2(t[3] + dy)];
      if (alone && (k === 'gate' || k === 'lift')) { const g = GP.toEdge(p, t.x + dx, t.y + dy, k === 'gate' ? t.w : GP.CABIN.w); return Object.assign({}, t, { x: g.x, y: g.y, yaw: g.yaw }); }
      if (alone && k === 'kit') { const g = GP.toEdge(p, t.x + dx, t.y + dy, GP.KITBOX.w); if (g.dist < 1.2) return { x: g.x, y: g.y, yaw: g.yaw }; }
      return Object.assign({}, t, { x: r2(t.x + dx), y: r2(t.y + dy) });
    }
    function move(d, x, y, e) {
      if (d.kind === 'g-wall') { d.b = o.buildPoint(x, y, e, d.a); o.draw(); return; }
      if (!d.pushed) { if (d.kind === 'g-move' && Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3) return; o.remember(); d.pushed = true; }
      if (d.kind === 'g-end') {
        const w = get(d.key).slice(), other = d.i ? [w[0], w[1]] : [w[2], w[3]], q = o.buildPoint(x, y, e, other);
        if (Math.hypot(q[0] - other[0], q[1] - other[1]) < 0.5) return;
        w[d.i] = r2(q[0]); w[d.i + 1] = r2(q[1]); set(d.key, w);
      } else if (d.kind === 'g-turn') {
        const t = get(d.key), b = box(d.key), step = e.shiftKey ? 1 : 15;
        set(d.key, Object.assign({}, t, { yaw: GP.full(Math.round((Math.atan2(y - b.y, x - b.x) * 180 / Math.PI - 90) / step) * step) }));
      } else {
        const lead = d.start.find((s) => s.k === d.lead), wall = kindOf(d.lead) === 'wall', from = wall ? { x: lead.t[0], y: lead.t[1] } : lead.t;
        let nx = o.gridSnap(from.x + x - d.x0, e), ny = o.gridSnap(from.y + y - d.y0, e);
        if (kindOf(d.lead) === 'bay') { const held = new Set(d.start.map((s) => s.k)), q = stick(Object.assign({}, lead.t, { x: nx, y: ny }), plan().bays.filter((b, i) => !held.has('bay:' + i)), e); nx = q.x; ny = q.y; }
        for (const s of d.start) set(s.k, moved(s.k, s.t, nx - from.x, ny - from.y, d.start.length === 1));
      }
      check(); o.inspect(); o.draw();
    }
    // The end of a drag. true: it was one of ours.
    function up(d) {
      if (!d.kind.startsWith('g-')) return false;
      if (d.kind === 'g-wall') {
        if (d.b && Math.hypot(d.b[0] - d.a[0], d.b[1] - d.a[1]) >= 0.5) { change((p) => { p.walls = (p.walls || []).concat([[r2(d.a[0]), r2(d.a[1]), r2(d.b[0]), r2(d.b[1])]]); }); S.gsel = new Set(plan().walls.length ? ['wall:' + (plan().walls.length - 1)] : []); o.inspect(); }
        o.draw();
      } else if (d.pushed) o.changed();
      return true;
    }
    // A box drawn on the plan takes the spaces first; without any, the decoration (js/app.js did that already).
    function boxed(x0, y0, x1, y1, add) {
      const inIt = keys().filter((k) => { const b = box(k); return k !== 'drive' && b.x >= x0 && b.x <= x1 && b.y >= y0 && b.y <= y1; }), bays = inIt.filter((k) => kindOf(k) === 'bay'), take = bays.length ? bays : inIt;
      if (!add) clear();
      if (take.length) { S.sel.clear(); for (const k of take) S.gsel.add(k); }
      o.inspect(); o.draw();
    }
    function hover(x, y, e) { const t = tool(); if (!t) { if (ghost) { ghost = null; o.draw(); } return; } ghost = { t, v: at(t, x, y, e) }; o.draw(); }

    // ---- what is done to the selection -----------------------------------------------------------------------------------------
    const chosen = (kind) => [...S.gsel].filter((k) => kindOf(k) === kind);
    function remove() {
      const gone = new Set(S.gsel);
      if (!gone.size) return;
      S.gsel = new Set();
      change((p) => {
        for (const k of Object.keys(LISTS)) if (p[LISTS[k]]) p[LISTS[k]] = p[LISTS[k]].filter((x, i) => !gone.has(k + ':' + i));
        for (const k of ONCE) if (gone.has(k)) delete p[k];
        for (const k of KITS) if (gone.has('kit:' + k)) delete p.kit[k];
        if (p.lamps && !p.lamps.length) delete p.lamps;
      });
    }
    function rotate(by) {
      const list = [...S.gsel].filter(turns), body = list.map(box);
      if (!list.length) return;
      const cx = body.reduce((t, b) => t + b.x, 0) / body.length, cy = body.reduce((t, b) => t + b.y, 0) / body.length, [c, s] = GP.right(by);
      change(() => { for (const k of list) { const t = get(k), dx = t.x - cx, dy = t.y - cy; set(k, Object.assign({}, t, list.length > 1 ? { x: r2(cx + dx * c - dy * s), y: r2(cy + dx * s + dy * c) } : {}, { yaw: GP.full((t.yaw || 0) + by) })); } }, true);
    }
    // Copies of the places chosen: `times` more rows right beside (side 1 or -1), or one across a lane, turned round.
    function copies(side, times, across) {
      const list = chosen('bay').map(get);
      if (!list.length) return toast('Choose one or more parking spaces first.', true);
      const a = list[0].yaw, [rx, ry] = GP.right(a), [fx, fy] = GP.fwd(a), ks = list.flatMap((b) => GP.corners(GP.bayBox(b))), us = ks.map((k) => k[0] * rx + k[1] * ry), vs = ks.map((k) => k[0] * fx + k[1] * fy);
      const wide = Math.max(...us) - Math.min(...us), mid = Math.max(...us) + Math.min(...us), back = Math.min(...vs), made = [];
      const used = new Set(plan().bays.map((b) => b.n)), next = () => { let n = 1; while (used.has(n)) n++; used.add(n); return n; };
      for (let i = 1; i <= (across ? 1 : times); i++) for (const b of list) {
        const u = b.x * rx + b.y * ry, v = b.x * fx + b.y * fy, nu = across ? mid - u : u + side * wide * i, nv = across ? 2 * back - GP.LANE - v : v;
        made.push(Object.assign({}, b, { n: next(), x: r2(nu * rx + nv * fx), y: r2(nu * ry + nv * fy), yaw: across ? GP.full(b.yaw + 180) : b.yaw }));
      }
      const from = plan().bays.length;
      change((p) => { p.bays = p.bays.concat(made); }, true);
      pick(made.map((b, i) => 'bay:' + (from + i)));
      const out = made.filter((b) => !GP.inside(plan(), GP.bayBox(b), 0.02)).length;
      if (out) toast(plural(out, 'place') + ' out of the room: make the room larger, or move ' + (out === 1 ? 'it' : 'them') + '.', true);
    }
    function askRow() {
      const n = el('input', { type: 'number', min: '1', max: '20', step: '1', value: '4' });
      n.addEventListener('keydown', (e) => e.stopPropagation());
      const run = (side) => () => copies(side, Math.max(1, Math.min(20, Math.round(Number(n.value)) || 1)));
      dialog([el('h3', { text: 'Repeat the row' }), el('div', { class: 'hint', text: 'Copies of the places chosen, side by side. Each gets the next free number.' }), el('div', { class: 'row two' }, [el('label', { text: 'How many copies' }), n])],
        [{ label: 'Cancel' }, { label: 'On the left', run: run(-1) }, { label: 'On the right', cls: 'accent', run: run(1) }]);
    }
    // 1, 2, 3... row after row, from the front, left to right as one looks into the room.
    function renumber() {
      const order = plan().bays.map((b, i) => ({ b, i })).sort((p, q) => Math.round(p.b.y - q.b.y) || p.b.x - q.b.x);
      change((p) => order.forEach(({ i }, k) => { p.bays[i] = Object.assign({}, p.bays[i], { n: k + 1 }); }), true);
      toast('Spaces numbered from 1 to ' + order.length + '.');
    }
    function number(key, n) {
      const v = Math.round(n), old = get(key).n;
      if (!(v >= 1 && v <= 999)) return toast('A place has a number from 1 to 999.', true);
      change((p) => { p.bays = p.bays.map((b, i) => ('bay:' + i === key ? Object.assign({}, b, { n: v }) : b.n === v ? Object.assign({}, b, { n: old }) : b)); }, true);        // the other one takes the old number
    }
    function type(list, t) {
      const [w, l] = GP.SIZES[t];
      if (!list.length) { Object.assign(NEXT, { t }, t === 'custom' ? {} : { w, l }); o.inspect(); parts(); return; }
      change(() => { for (const k of list) set(k, Object.assign({}, get(k), { t }, t === 'custom' ? {} : { w, l })); }, true);
    }
    function sized(list, k, v) {
      const m = Math.max(k === 'w' ? 2 : 4, Math.min(k === 'w' ? 6 : 12, v));
      const to = (b) => { const n = Object.assign({}, b, { [k]: r2(m) }), s = GP.SIZES[n.t]; if (s[0] !== n.w || s[1] !== n.l) n.t = 'custom'; return n; };
      if (!list.length) { Object.assign(NEXT, to(NEXT)); o.inspect(); parts(); return; }
      change(() => { for (const q of list) set(q, to(get(q))); }, true);
    }
    function nudge(dx, dy) { change(() => { for (const k of S.gsel) set(k, moved(k, get(k), dx, dy, false)); }, true); }

    // ---- keyboard. true: done here -----------------------------------------------------------------------------------------------
    const WAY = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] };
    function key(e, ctrl, k) {
      const some = S.gsel.size > 0, done = () => { e.preventDefault(); return true; };
      if (!ctrl && k === 'p') { o.setTool('g:bay'); return done(); }
      if (!ctrl && k === 'n') { toast('A garage has no windows.'); return done(); }
      if (e.key === 'Escape' && tool()) { o.setTool('select'); return done(); }
      if (!some && tool() === 'bay' && k === 'r' && !ctrl) { NEXT.yaw = GP.full(NEXT.yaw + (e.shiftKey ? 15 : 90)); if (ghost) ghost.v.yaw = NEXT.yaw; o.inspect(); o.draw(); return done(); }
      if (ctrl && k === 'a' && !S.sel.size) { pick(plan().bays.map((b, i) => 'bay:' + i)); return done(); }
      if (!some) return false;
      if (e.key === 'Escape') { clear(); o.inspect(); o.draw(); return done(); }
      if (e.key === 'Delete' || e.key === 'Backspace') { remove(); return done(); }
      if (k === 'r' && !ctrl) { rotate(e.shiftKey ? 15 : 90); if (tool() === 'bay' && S.gsel.size === 1) NEXT.yaw = get([...S.gsel][0]).yaw; return done(); }
      if (ctrl && k === 'd') { copies(1, 1); return done(); }
      if (WAY[e.key]) {
        const [x, y] = WAY[e.key];
        if (ctrl) { const b = chosen('bay')[0]; if (b) { const [rx, ry] = GP.right(get(b).yaw); copies(x * rx + y * ry >= 0 ? 1 : -1, 1); } return done(); }
        const step = S.step * (e.shiftKey ? 10 : 1); nudge(x * step, y * step); return done();
      }
      return !ctrl && 'khaxwtlg'.includes(k) && k.length === 1;                 // shortcuts of the furniture: nothing to do here
    }

    // ---- the drawing of the plan ---------------------------------------------------------------------------------------------------
    const path = (list, colour, width, dash) => { ctx.strokeStyle = colour; ctx.lineWidth = width || 1; ctx.setLineDash(dash || []); ctx.beginPath(); list.forEach((q, i) => { if (i) ctx.lineTo(o.sx(q[0]), o.sy(q[1])); else ctx.moveTo(o.sx(q[0]), o.sy(q[1])); }); ctx.stroke(); ctx.setLineDash([]); };
    const spot = (b, u, v) => { const q = GP.beside({ x: b.x, y: b.y, yaw: b.a === undefined ? b.yaw : b.a }, u, v, 0, 0); return [q.x, q.y]; };
    const badBays = () => new Set(found.list.map((q) => q.n).filter((n) => n !== undefined));
    function drawBay(b, picked, bad) {
      const c = bad ? C.bad : D.INK[b.t] || D.INK.custom, bx = GP.bayBox(b), w = b.w / 2, l = b.l / 2, cw = GP.carWide(b) / 2, cl = b.l * 0.44;
      o.poly(GP.corners(bx), c + (picked ? '3a' : '1c'));
      path([spot(b, -w, -l), spot(b, -w, l), spot(b, w, l), spot(b, w, -l)], c, picked ? 2.5 : 1.5, bad ? [4, 3] : null);
      o.poly([[-cw, -cl], [-cw, cl * 0.82], [-cw * 0.7, cl], [cw * 0.7, cl], [cw, cl * 0.82], [cw, -cl]].map(([u, v]) => spot(b, u, v)), c + '2c', c + '88', 0.8);
      o.poly([[-cw * 0.76, cl * 0.12], [-cw * 0.7, cl * 0.42], [cw * 0.7, cl * 0.42], [cw * 0.76, cl * 0.12]].map(([u, v]) => spot(b, u, v)), 'rgba(24,12,44,.55)');
      if (S.view.s * b.w > 22) { const q = spot(b, 0, -b.l * 0.2); o.label(String(b.n).padStart(2, '0'), o.sx(q[0]), o.sy(q[1]), C.cream, Math.max(11, Math.min(20, S.view.s * 0.42)), 'center', true); }
    }
    // The figures of one space: its size, the room for the doors, the way out.
    function drawFigures(b) {
      const [left, right] = GP.doors(plan(), b), half = GP.carWide(b) / 2, way = GP.lane(plan(), b), sign = way.end === 'nose' ? 1 : -1, need = way.gate || way.free >= laneNeed();
      const [q0, q1] = [spot(b, -b.w / 2, sign * -(b.l / 2 + 0.25)), spot(b, b.w / 2, sign * -(b.l / 2 + 0.25))];
      const say = (p, q, text, colour) => { path([p, q], colour, 1.2); o.label(text, o.sx(p[0]) * 0.8 + o.sx(q[0]) * 0.2, o.sy(p[1]) * 0.8 + o.sy(q[1]) * 0.2 - 8, colour, 11, 'center', true); };         // at the side: the handle that turns it is in the middle
      say(q0, q1, fr(b.w) + ' × ' + fr(b.l) + ' m', C.cream);
      for (const [g, k] of [[left, -1], [right, 1]]) { const c = g >= GP.DOOR - 1e-9 ? C.teal : C.warn, p = spot(b, k * half, 0), q = spot(b, k * (half + g), 0); path([p, q], c, 2); const m = spot(b, k * (half + Math.max(g, 0.35) / 2), 0.35); o.label((g >= 1.5 ? '> ' : '') + fr(g), o.sx(m[0]), o.sy(m[1]), c, 10, 'center', true); }
      const c = need ? C.teal : C.bad, p = spot(b, 0, sign * b.l / 2), q = spot(b, 0, sign * (b.l / 2 + Math.max(way.free, 0.3)));
      path([p, q], c, 1.5, [5, 4]);
      o.label(way.gate ? 'gate' : 'lane ' + (way.free >= 9 ? '> ' : '') + r1(way.free) + ' m', o.sx((p[0] + q[0]) / 2) + 8, o.sy((p[1] + q[1]) / 2), c, 11, 'left', true);
    }
    const laneNeed = () => GP.LANE;
    function draw() {
      const p = plan(), bad = badBays(), s = S.view.s;
      p.bays.forEach((b, i) => { if (!S.gsel.has('bay:' + i)) drawBay(b, false, bad.has(b.n)); });
      p.bays.forEach((b, i) => { if (S.gsel.has('bay:' + i)) drawBay(b, true, bad.has(b.n)); });
      (p.walls || []).forEach((w, i) => o.poly(GP.corners(GP.wallBox(w)), S.gsel.has('wall:' + i) ? '#fffaf4' : '#a99fbd', C.wallLine, 1));
      (p.pillars || []).forEach((q, i) => { ctx.fillStyle = S.gsel.has('pillar:' + i) ? C.cream : '#a99fbd'; ctx.strokeStyle = C.wallLine; ctx.lineWidth = 1; ctx.beginPath(); ctx.arc(o.sx(q.x), o.sy(q.y), GP.PILLAR / 2 * s, 0, Math.PI * 2); ctx.fill(); ctx.stroke(); });
      if (S.planLamps || p.lamps || S.tool === 'g:lamp') GP.lamps(p).forEach((q, i) => { ctx.strokeStyle = p.lamps && S.gsel.has('lamp:' + i) ? C.cream : C.warn; ctx.lineWidth = 1.2; ctx.globalAlpha = p.lamps ? 1 : 0.55; const k = 0.3 * s; ctx.strokeRect(o.sx(q.x) - k, o.sy(q.y) - k, k * 2, k * 2); ctx.beginPath(); ctx.moveTo(o.sx(q.x) - k, o.sy(q.y)); ctx.lineTo(o.sx(q.x) + k, o.sy(q.y)); ctx.stroke(); ctx.globalAlpha = 1; });
      for (const k of KITS) if (p.kit && p.kit[k]) { const b = GP.kitBox(p.kit[k]), c = D.KITS[k]; o.poly(GP.corners(b), c + '55', S.gsel.has('kit:' + k) ? C.cream : c, S.gsel.has('kit:' + k) ? 2 : 1.2); if (s > 24) o.label(GP.KIT[k].replace(' station', ''), o.sx(b.x), o.sy(b.y), C.cream, 10.5, 'center', true); }
      // what dresses a workshop place once it is bought: found by the game, nothing to place
      for (const c of GP.dressing(p)) for (const u of c.units) o.poly(GP.corners(GP.beside(u, 0, u.d / 2, u.w, u.d)), D.KITS.repair + '22', D.KITS.repair + '99', 1);
      if (p.lift) drawLift(p.lift, S.gsel.has('lift'));
      if (p.gate) drawGate(p.gate, S.gsel.has('gate'));
      if (p.drive) drawDrive(p.drive, S.gsel.has('drive'));
      if (ghost && tool() && S.mode === '2d') drawGhost();
      if (S.drag && S.drag.kind === 'g-wall' && S.drag.b) { const { a, b } = S.drag; path([a, b], C.orange, 4); o.label(fr(Math.hypot(b[0] - a[0], b[1] - a[1])) + ' m', o.sx((a[0] + b[0]) / 2), o.sy((a[1] + b[1]) / 2) - 12, C.orange, 12, 'center', true); }
      if (S.gsel.size === 1) {
        const k = [...S.gsel][0], b = box(k);
        if (b && turns(k) && !(S.drag && S.drag.kind === 'g-move')) { const h = handleOf(b), e = spot(b, 0, b.hy); path([e, h], C.teal, 1); ctx.fillStyle = C.teal; ctx.beginPath(); ctx.arc(o.sx(h[0]), o.sy(h[1]), 5, 0, Math.PI * 2); ctx.fill(); }
        if (b && kindOf(k) === 'bay' && S.dims) drawFigures(get(k));
        if (b && kindOf(k) === 'wall') { const w = get(k); ctx.fillStyle = C.teal; for (const i of [0, 2]) { ctx.beginPath(); ctx.arc(o.sx(w[i]), o.sy(w[i + 1]), 5, 0, Math.PI * 2); ctx.fill(); } o.label(fr(Math.hypot(w[2] - w[0], w[3] - w[1])) + ' m', o.sx(b.x), o.sy(b.y) - 14, C.cream, 11, 'center', true); }
      }
    }
    function drawGate(g, picked) {
      const w = g.w / 2, c = picked ? C.cream : C.pink;
      path([spot(g, -w, 0), spot(g, w, 0)], c, 6);
      const a = spot(g, 0, 0.35), b = spot(g, 0, 1.35), l = spot(g, -0.35, 0.95), r = spot(g, 0.35, 0.95);
      path([a, b], c, 1.6); path([l, b, r], c, 1.6);
      if (S.view.s > 18) { const q = spot(g, 0, -0.55); o.label(g.kind === 'barrier' ? 'Barrier' : 'Gate', o.sx(q[0]), o.sy(q[1]), c, 11, 'center', true); }
    }
    function drawLift(l, picked) {
      const b = GP.cabinBox(l), c = picked ? C.cream : '#4aa8ff';
      if (plan().kind === 'private') {
        // A house has no lift: an ordinary door in the wall.
        path([spot(l, -0.55, 0), spot(l, 0.55, 0)], c, 4); path([spot(l, 0.55, 0), spot(l, 0.55, 1.1)], c, 1.2);
        if (S.view.s > 18) { const q = spot(l, 0, -0.55); o.label('Door', o.sx(q[0]), o.sy(q[1]), C.cream, 11, 'center', true); }
        return;
      }
      o.poly(GP.corners(b), 'rgba(74,168,255,.20)', c, picked ? 2.2 : 1.4);
      path([spot(l, -0.9, 0), spot(l, 0.9, 0)], c, 4); path([spot(b, -0.8, -0.8), spot(b, 0.8, 0.8)], c, 0.8); path([spot(b, 0.8, -0.8), spot(b, -0.8, 0.8)], c, 0.8);
      if (S.view.s > 18) { const q = spot(l, 0, -0.55); o.label('Lift', o.sx(q[0]), o.sy(q[1]), C.cream, 11, 'center', true); }
    }
    function drawDrive(d, picked) {
      const c = picked ? C.cream : C.orange;
      path([[-0.9, -2.25], [-0.9, 2.25], [0.9, 2.25], [0.9, -2.25], [-0.9, -2.25]].map(([u, v]) => spot(d, u, v)), c, picked ? 1.8 : 1, [6, 5]);
      path([spot(d, -0.45, 1.2), spot(d, 0, 1.75), spot(d, 0.45, 1.2)], c, 1.5);
      if (S.view.s > 24) o.label('arrival', o.sx(d.x), o.sy(d.y), c, 10, 'center', true);
    }
    function drawGhost() {
      const v = ghost.v; ctx.globalAlpha = 0.65;
      if (ghost.t === 'bay') drawBay(Object.assign({ n: 0 }, v), true, false);
      else if (ghost.t === 'gate' || ghost.t === 'barrier') drawGate(v, true); else if (ghost.t === 'lift') drawLift(v, true); else if (ghost.t === 'drive') drawDrive(v, true);
      else if (KITS.includes(ghost.t)) o.poly(GP.corners(GP.kitBox(v)), D.KITS[ghost.t] + '66', C.cream, 1.5);
      else o.poly(GP.corners({ x: v.x, y: v.y, hx: 0.3, hy: 0.3, a: 0 }), 'rgba(255,250,244,.35)', C.cream, 1.2);
      ctx.globalAlpha = 1;
    }

    // ---- the panels -------------------------------------------------------------------------------------------------------------------
    const button = (text, title, run, cls) => el('button', { type: 'button', class: 'tiny' + (cls ? ' ' + cls : ''), text, title, onclick: run });
    const chip = (text, title, run, active) => el('button', { type: 'button', class: active ? 'on' : '', text, title: title || '', onclick: run });
    const choice = (name, value, rows, run) => { const s = el('select', { onchange: (e) => run(e.target.value) }, rows.map(([v, text]) => el('option', Object.assign({ value: v, text }, v === value ? { selected: '' } : {})))); s.value = value; return el('div', { class: 'row' }, [el('label', { text: name }), s]); };
    const typeChips = (now, list) => el('div', { class: 'chips small' }, Object.keys(GP.TYPES).map((t) => chip(GP.TYPES[t], GP.SIZES[t].map((v) => fr(v)).join(' × ') + ' m', () => type(list, t), now === t)));

    // The left panel: what can be put in a parking, over the catalogue.
    // A piece of the game's list. What hangs goes to the nearest wall, as high as the game hangs its own.
    function decorate(k) {
      const n = S.doc.items.length, d = GP.piece(GP.modelOf(k)), up = { mirror: 2.45, camera: plan().h - 0.35, extinguisher: 0.1, pegboard: 1.6 };
      o.setMode2d(); o.setTool('select'); clear();
      const magnet = S.magnet; if (d.hung) S.magnet = false;                       // not on the table under it
      o.place(d.models[0], S.view.cx, S.view.cy); S.magnet = magnet;
      const it = S.doc.items[n];
      if (it && !d.hung && GP.GEAR[k]) {
        // against a wall, where nothing is yet: five of them in a row were all put in the middle, one on the other
        const wide = d.max[0] - d.min[0], deep = d.max[1] - d.min[1];
        const more = S.doc.items.slice(0, n).map((i) => { const b = P.footprint(o.defOf(i.model), i); return { x: b.x, y: b.y, hx: b.hx, hy: b.hy, a: i.angle || 0 }; });
        const g = GP.alongWall(plan(), S.view.cx, S.view.cy, wide, deep, more);
        if (!g) toast('No free room left for ' + GP.GEAR[k].name.toLowerCase() + ': it is in the middle. Move it, or take something away.');
        else if (g.floor) { const b = P.footprint(d, { x: 0, y: 0, z: 0, angle: g.yaw }); Object.assign(it, { x: r2(g.x - b.x), y: r2(g.y - b.y), angle: GP.full(g.yaw) }); o.changed(); toast('No wall is free: it stands on the floor.'); }
        else { const [fx, fy] = GP.fwd(g.yaw), out = 0.034 + deep / 2, b = P.footprint(d, { x: 0, y: 0, z: 0, angle: GP.full(g.yaw + 180) }); Object.assign(it, { x: r2(g.x + fx * out - b.x), y: r2(g.y + fy * out - b.y), angle: GP.full(g.yaw + 180) }); o.changed(); }
        return;
      }
      if (!it || !d.hung) return;
      const g = GP.toEdge(plan(), S.view.cx, S.view.cy, d.max[0] - d.min[0] + 0.2), [fx, fy] = GP.fwd(g.yaw), out = 0.034 + d.max[1];
      Object.assign(it, { x: r2(g.x + fx * out), y: r2(g.y + fy * out), z: r2(up[k] || 1.5), angle: GP.full(g.yaw + 180) }); o.changed();
    }
    function parts() {
      const host = $('garage-parts');
      host.hidden = !on();
      if (!on()) return;
      const t = tool(), arm = (k) => () => { o.setMode2d(); o.setTool(t === k ? 'select' : 'g:' + k); };
      const line = (list) => el('div', { class: 'chips' }, PARTS.filter((q) => list.includes(q[0])).map(([k, name, short, title]) => chip(name, title || (name + ': click, then click on the plan' + (short ? ' (' + short + ')' : '')), arm(k), t === k)));
      fill(host, el('div', { class: 'panel-title', text: 'Garage' }), line(['bay', 'pillar', 'lamp']), t === 'bay' ? typeChips(NEXT.t, []) : null, line(['gate', 'barrier', 'lift', 'drive']), line(KITS),
        el('details', { open: more ? '' : null, ontoggle: (e) => { more = !!e.target.open; } }, [el('summary', { text: 'Decoration the game builds' }), el('div', { class: 'chips' }, Object.entries(GP.DECOR).map(([k, name]) => chip(name, name + ': ' + (GP.piece(GP.modelOf(k)).hung ? 'hung on the nearest wall' : 'put in the middle of the view, then drag it'), () => decorate(k))))]),
        el('details', { open: gear ? '' : null, ontoggle: (e) => { gear = !!e.target.open; } }, [el('summary', { text: 'Equipment you buy in the game' }), el('div', { class: 'chips' }, Object.entries(GP.GEAR).map(([k, d]) => chip(d.name, d.about + ' Place it, send the plan, then buy it in My Garages, Purchase Upgrade.', () => decorate(k)))), el('div', { class: 'hint', text: 'It stands in the garage once you bought it there.' })]));
    }
    // The inspector. false: nothing of the garage is chosen, the furniture has it.
    function inspect() {
      for (const k of [...S.gsel]) if (!get(k)) S.gsel.delete(k);                // an undo can take away what was chosen
      if (S.sel.size) { clear(); return false; }                                // one selection at a time
      const box_ = $('inspector'), list = [...S.gsel], p = plan();
      if (!list.length) {
        if (tool() === 'bay') {
          fill(box_, el('div', { class: 'item-title', text: 'New parking space' }), el('div', { class: 'hint', text: HINTS.bay + '.' }), typeChips(NEXT.t, []),
            o.numberRow('Width', fr(NEXT.w), 0.05, (v) => sized([], 'w', v), 'm'), o.numberRow('Length', fr(NEXT.l), 0.05, (v) => sized([], 'l', v), 'm'),
            o.numberRow('Nose', NEXT.yaw, 15, (v) => { NEXT.yaw = GP.full(v); o.draw(); }, '°'));
          return true;
        }
        const n = {}; for (const b of p.bays) n[b.t] = (n[b.t] || 0) + 1;
        fill(box_, el('div', { class: 'item-title', text: S.doc.property.name + (S.doc.above ? ' · parking level' : '') }),
          el('div', { class: 'item-sub', text: plural(p.bays.length, 'place') + (p.bays.length ? ': ' + Object.keys(n).map((t) => n[t] + ' ' + (t === 'suv' ? 'SUV' : GP.TYPES[t].toLowerCase())).join(', ') : '') + ' · ' + r1(p.w * p.d) + ' m²' }),
          tool() || S.tool === 'build' ? el('div', { class: 'hint', text: (S.tool === 'build' ? HINTS.wall : HINTS.other) + '.' }) : null,
          o.numberRow('Width', fr(p.w), 0.1, (v) => resize('w', v), 'm'), o.numberRow('Depth', fr(p.d), 0.1, (v) => resize('d', v), 'm'), o.numberRow('Ceiling', fr(p.h), 0.05, (v) => resize('h', v), 'm'),
          el('div', { class: 'buttons' }, [button('Add places', 'Parking space tool (P)', () => { o.setMode2d(); o.setTool('g:bay'); }, 'accent'), button('Renumber', '1, 2, 3... from the front, left to right', renumber),
            p.lamps ? button('Automatic lamps', 'The game spreads the lamps itself', () => change((q) => { delete q.lamps; })) : button('Place the lamps', 'Starts from the ones the game would hang', () => change((q) => { q.lamps = GP.lamps(q); }))]),
          el('div', { class: 'hint', text: 'Click a part of the plan to set it, drag a box to choose several places.' }));
        return true;
      }
      if (list.length > 1) {
        const bays = chosen('bay');
        fill(box_, el('div', { class: 'item-title', text: plural(list.length, 'part') }), bays.length ? el('div', { class: 'item-sub', text: plural(bays.length, 'parking space') }) : null,
          bays.length === list.length ? typeChips(bays.every((k) => get(k).t === get(bays[0]).t) ? get(bays[0]).t : '', bays) : null,
          el('div', { class: 'buttons' }, bayButtons(bays).concat(button('Delete', 'Delete (Del)', remove, 'danger'))));
        return true;
      }
      const k = list[0], t = get(k), kind = kindOf(k), to = (c) => change(() => set(k, Object.assign({}, get(k), c)), true);
      const place = () => [o.numberRow('X', fr(t.x), 0.05, (v) => to({ x: r2(v) }), 'm'), o.numberRow('Y', fr(t.y), 0.05, (v) => to({ y: r2(v) }), 'm')], del = button('Delete', 'Delete (Del)', remove, 'danger');
      if (kind === 'bay') {
        const [left, right] = GP.doors(p, t), way = GP.lane(p, t), room = (v) => (v >= 1.5 ? '> 1.50' : fr(v)) + ' m', line = (name, text, cls, title) => el('div', { class: 'audit-line ' + cls, title }, [el('span', { text: name }), el('span', { text })]);
        fill(box_, el('div', { class: 'item-title', text: 'Place ' + t.n }), el('div', { class: 'item-sub', text: GP.TYPES[t.t] + ' · ' + fr(t.w) + ' × ' + fr(t.l) + ' m' }), typeChips(t.t, [k]),
          o.numberRow('Number', t.n, 1, (v) => number(k, v)), o.numberRow('Width', fr(t.w), 0.05, (v) => sized([k], 'w', v), 'm'), o.numberRow('Length', fr(t.l), 0.05, (v) => sized([k], 'l', v), 'm'), ...place(), o.numberRow('Nose', t.yaw, 15, (v) => to({ yaw: GP.full(v) }), '°'),
          line('Doors, left', room(left), left >= GP.DOOR - 1e-9 ? 'ok' : 'warn', 'Free beside a usual car: ' + fr(GP.DOOR) + ' m opens a door'), line('Doors, right', room(right), right >= GP.DOOR - 1e-9 ? 'ok' : 'warn', 'Free beside a usual car: ' + fr(GP.DOOR) + ' m opens a door'),
          GP.small(t) ? line('Fits', 'small cars only', 'warn', 'An ordinary saloon is 5.46 m long and may stand 0.30 m out of its place') : null,
          line('Way out', way.gate ? 'straight to the gate' : (way.free >= 9 ? '> ' : '') + r1(way.free) + ' m', way.gate || way.free >= laneNeed() ? 'ok' : 'bad', 'Free in front of the place; ' + r1(laneNeed()) + ' m to turn in'),
          el('div', { class: 'buttons' }, bayButtons([k]).concat(del)));
        return true;
      }
      const body = kind === 'wall' ? [el('div', { class: 'item-sub', text: fr(Math.hypot(t[2] - t[0], t[3] - t[1])) + ' m' }), el('div', { class: 'hint', text: 'Drag it to move it, an end to stretch it.' })]
        : kind === 'gate' ? [el('div', { class: 'item-sub', text: fr(t.w) + ' m wide, in the wall it is dragged to' }), choice('Kind', t.kind, [['roller', 'Roller gate'], ['barrier', 'Barrier']], (v) => to({ kind: v }))]
          : kind === 'lift' ? [el('div', { class: 'hint', text: plan().kind === 'private' ? 'The door to the house and to the street. Drag it along the walls.' : 'The cabin stands behind the wall; its doors open into the parking. Drag it along the walls.' })]
            : kind === 'kit' ? [el('div', { class: 'item-sub', text: '2.40 × 1.00 m, against a wall' }), ...place(), o.numberRow('Looks', t.yaw, 15, (v) => to({ yaw: GP.full(v) }), '°'), el('div', { class: 'hint', text: 'The place of the equipment. It is bought in the game.' })]
              : kind === 'drive' ? [el('div', { class: 'hint', text: 'Where a car that comes through the gate stands. Keep it clear.' }), ...place(), o.numberRow('Nose', t.yaw || 0, 15, (v) => to({ yaw: GP.full(v) }), '°')] : place();
      fill(box_, el('div', { class: 'item-title', text: nameOf(k) }), ...body, el('div', { class: 'buttons' }, [turns(k) ? button('Turn 90°', 'R (Shift+R: 15°)', () => rotate(90)) : null, del].filter(Boolean)));
      return true;
    }
    const bayButtons = (list) => (list.length ? [button('Turn 90°', 'R (Shift+R: 15°)', () => rotate(90)), button('Duplicate', 'Right beside (Ctrl+D)', () => copies(1, 1)), button('Repeat…', 'Several copies side by side', askRow), button('Facing row', 'The same row across a lane of ' + r1(GP.LANE) + ' m', () => copies(0, 1, true))] : []);
    function resize(k, v) {
      const n = r2(Math.max(k === 'h' ? 2.5 : 5, Math.min(k === 'h' ? 6 : 60, v))), p = plan(), edges = ['gate', 'lift'].filter((q) => p[q]).map((q) => [q, GP.edgeOf(p, p[q])]);
      const kits = KITS.filter((q) => p.kit && p.kit[q]).map((q) => [q, GP.edgeOf(p, p.kit[q])]);
      change((q) => {
        q[k] = n;
        // what stands in a wall stays in it
        const follow = (t, edge, wide) => { if (!edge) return; const g = GP.onEdge(q, edge, edge === 'front' || edge === 'back' ? t.x : t.y), c = GP.toEdge(q, g.x, g.y, wide); if (c.edge === edge) { t.x = c.x; t.y = c.y; } else { t.x = g.x; t.y = g.y; } };
        for (const [q2, edge] of edges) follow(q[q2], edge, q2 === 'gate' ? q.gate.w : GP.CABIN.w);
        for (const [q2, edge] of kits) follow(q.kit[q2], edge, GP.KITBOX.w);
      }, true);
      if (k === 'w' || k === 'd') { o.fit(); o.draw(); }
    }
    // The "Finishes" panel: the name, the kind and the look.
    function looks() {
      const p = plan(), name = el('input', { type: 'text', maxlength: '60', value: S.doc.property.name });
      name.value = S.doc.property.name;
      name.addEventListener('keydown', (e) => e.stopPropagation());
      name.addEventListener('change', () => { const v = String(name.value).replace(/[^\x20-\x7e]|[|;,]/g, ' ').trim().slice(0, 60); if (v) { S.doc.property.name = v; o.changed(); o.homes(); } });
      const outdoor = !!(S.doc.meta && S.doc.meta.outdoor);
      fill($('finishes'), S.doc.above ? null : el('div', { class: 'row' }, [el('label', { text: 'Name' }), name]), choice('Kind', p.kind, Object.entries(GP.KINDS), (v) => change((q) => { q.kind = v; }, true)),
        choice('Look', p.look, Object.entries(GP.LOOKS), (v) => change((q) => { q.look = v; }, true)),
        choice('Cars shown', cars, [['some', 'A few'], ['all', 'In every place'], ['none', 'None']], (v) => { cars = v; o.refresh(); }),
        S.doc.above ? el('div', { class: 'buttons' }, [button('Remove the parking level', 'The home stays as it is', () => o.ask('Remove the parking level of "' + S.doc.property.name + '"? The home stays as it is. This cannot be undone.', 'Remove', removeUnder), 'danger')]) : null,
        outdoor ? el('div', { class: 'hint warn', text: 'Drawn in the open air. The game builds closed levels: sent there, it gets walls and a ceiling.' }) : null);
    }
    function check() { found = GP.check(D.plan(S.doc)); return found; }
    function audit() {
      const p = plan(), n = found.list.length, left = D.left(S.doc);
      const small = p.bays.map((b, i) => (GP.small(b) ? 'bay:' + i : '')).filter(Boolean);
      const line = (q) => { const i = p.bays.findIndex((b) => b.n === q.n), text = i < 0 ? null : 'Place ' + q.n; return el('div', { class: 'audit-line bad', 'data-code': q.code }, [text ? el('a', { text: q.text, title: 'Show ' + text, onclick: () => pick(['bay:' + i]) }) : el('span', { text: q.text })]); };
      fill($('audit'), n ? null : el('div', { class: 'audit-line ok' }, [el('span', { text: 'Ready for the game' }), el('span', { text: plural(p.bays.length, 'place') })]), ...found.list.slice(0, 12).map(line),
        n > 12 ? el('div', { class: 'hint', text: 'and ' + (n - 12) + ' more.' }) : null, S.audit.outside.size ? el('div', { class: 'audit-line bad' }, [el('span', { text: 'Decoration outside the room' }), el('span', { text: String(S.audit.outside.size) })]) : null,
        small.length ? el('div', { class: 'audit-line warn', 'data-code': 'small' }, [el('a', { text: 'Small cars only', title: 'An ordinary saloon is 5.46 m long and may stand 0.30 m out of its place', onclick: () => pick(small) }), el('span', { text: plural(small.length, 'place') })]) : null,
        left ? el('div', { class: 'audit-line warn', title: 'The game knows what it can put in a parking; the rest is kept in your project' }, [el('span', { text: 'Decoration that stays in the Studio' }), el('span', { text: String(left) })]) : null,
        el('div', { class: 'hint', text: n ? 'The game refuses a plan until these are put right.' : 'The same checks as the game.' }));
    }
    function weight() {
      const c = GP.count(D.plan(S.doc)), line = (name, value, title, cls) => el('div', { class: 'audit-line ' + (cls || ''), title: title || '' }, [el('span', { text: name }), el('span', { text: String(value) })]);
      const many = c.total > c.most, w = Math.min(100, c.total / (c.most * 1.25) * 100).toFixed(1);
      fill($('weight'), el('div', { class: 'wbar', role: 'img', 'aria-label': c.total + ' objects' }, [el('i', { class: many ? 'bad' : '', style: 'width:' + w + '%' }), el('b', { style: 'left:80%' })]),
        line('Objects in game', c.total + ' / ' + c.most, 'What the game has to hold at once, cars not counted', many ? 'bad' : 'ok'), ...c.parts.map(([name, n]) => line(name, n)),
        el('div', { class: 'hint', text: 'Counted as the game builds it, every station bought.' }));
    }
    // The "Levels" box: the homes and the parking under them. rows: the buttons js/app.js made for the home.
    function levels(rows) {
      if (on() && !S.doc.above) return [el('button', { class: 'tiny on', text: 'Parking', title: 'One level' })];
      const under = S.doc.above ? S.doc : S.doc.below;
      if (!under) return rows.concat(el('button', { class: 'tiny', text: '+ parking', title: 'A parking level under this home', onclick: () => addUnder() }));
      const home = S.doc.above || S.doc;
      return (on() ? home.floors.map((f, i) => ({ f, i })).reverse().map(({ f }) => el('button', { class: 'tiny', text: f.name, title: 'Back to the home', onclick: () => go(home) })) : rows)
        .concat(el('button', { class: 'tiny' + (on() ? ' on' : ''), text: 'Parking', title: 'The parking level under this home', onclick: () => go(under) }));
    }
    // From one level of the open project to the other: each keeps its own undo and its groups.
    function go(to) {
      if (to === S.doc) return;
      S.doc.kept = { history: S.history, groups: S.groups };
      S.doc = to; S.history = to.kept ? to.kept.history : P.History(100); S.groups = to.kept ? to.kept.groups : [];
      if (S.tool.startsWith('g:') || S.tool === 'window' || S.tool === 'entry') S.tool = 'select';
      S.floor = 0; S.sel.clear(); clear(); S.wsel = null; S.win = null; S.measure = null; S.hidden.clear();
      const dirty = S.dirty;
      entered(); o.setTool(S.tool); o.fit(); o.changed(true); S.dirty = dirty; o.reshow();
    }
    function addUnder() {
      startPage((project) => {
        const g = D.docOf(root.VCLGaragePlan.decode(project.parking), project);
        D.join(S.doc, g); S.dirty = true; go(g); S.dirty = true; o.changed();
        toast('Parking level added under "' + g.property.name + '". "Levels" goes back to the home.');
      }, 'A parking level under this home');
    }
    function removeUnder() { const home = S.doc.above; if (!home) return; go(home); D.split(home); o.changed(); toast('The parking level is removed.'); }

    // ---- where a garage starts: the same page as the ready-made apartments -----------------------------------------------------------
    const pictures = new Map();
    const image = (project) => { const k = project.parking + (project.meta && project.meta.outdoor ? '|out' : ''); if (!pictures.has(k)) { if (pictures.size > 200) pictures.clear(); pictures.set(k, o.imageUrl(D.picture(project))); } return pictures.get(k); };
    const facts = (project) => { const p = GP.decode(project.parking); return r1(p.w * p.d) + ' m² · ' + r1(p.w) + ' x ' + r1(p.d) + ' m'; };
    function startPage(take, title) {
      const card = (name, make, text) => { const project = make(); return project ? el('div', { class: 'pcard' }, [
        el('button', { type: 'button', class: 'ppic', title: 'Open "' + name + '"', onclick: () => { close(); take(make()); } }, [el('img', { src: image(project), alt: '', decoding: 'sync' })]),
        el('div', { class: 'phead' }, [el('b', { text: name })]), el('div', { class: 'muted', text: text || facts(project) }), el('div', { class: 'muted', text: text ? facts(project) : D.words(project) }),
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny accent', text: text ? 'Create' : 'Open', onclick: () => { close(); take(make()); } })])]) : null; };
      dialog([el('h3', { text: title || 'Garages & Parking' }), title ? null : o.newTabs('garage'),
        el('div', { class: 'ptools' }, [el('span', { class: 'muted', text: 'Create one, then change its size, its places and its walls.' })]),
        el('div', { class: 'pgrid', id: 'garage-start' }, D.START.map((s) => card(s.name, () => D.start(s.id), s.text))),
        el('h3', { text: 'Ready-made plans' }), el('div', { class: 'pgrid', id: 'garage-presets' }, GP.presets().map((id) => card(D.title(id), () => D.preset(id)))),
        el('div', { class: 'hint', text: 'Plans to scale, checked as the game checks them. The cars are only there to judge the room.' })].filter(Boolean), null, 'lib');
    }

    // ---- to the game (tools/studio_bridge.py, "parking") ------------------------------------------------------------------------------
    const WHY = { running: 'The game is running: close it, then send again.', unknown: 'VCL Studio could not check whether the game is running.', no_report: 'The game has not told its parkings yet: start it once, load a save, then close it.',
      bad_target: 'That is not a parking of the game.', bad_plan: 'The plan could not be read.', unknown_parking: 'The game does not know this parking.', not_owned: 'You do not own this parking in the loaded save.' };
    const SAID = { mode: 'it was sent for the other game mode', bad_target: 'the game knows no such parking', unknown: 'the game knows no such parking', not_owned: 'you do not own it', unreadable: 'the plan could not be read', plan: 'the plan did not pass the checks',
      fewer: 'a place that is owned or holds a car would disappear', too_big: 'it has too many objects', kind: 'this kind of plan does not go there', kept: 'it could not be saved', too_many: 'too many plans at once' };
    function said(text) {
      const [word, a, b] = String(text || '').split('|');
      if (word === 'applied') return 'The last plan is in the game' + (a ? ' (' + plural(Number(a), 'place') + ')' : '') + '.';
      if (word === 'waiting') return 'The last plan waits in the game: ' + (a || 'later') + '.';
      if (word === 'refused') return 'The last plan was refused: ' + (SAID[a] || a) + (b && b !== '-' ? ' (place ' + b + ')' : '') + '.';
      return '';
    }
    async function parkings() { const r = await o.api('/api/parking'); return r.res && r.res.ok ? r.res : null; }
    async function send(only) {
      const p = D.plan(S.doc), now = check(), open = only === 'open';             // 'open': to look at what the game has, nothing is sent
      if (!open && !now.ok) { toast('Not ready for the game: ' + now.list[0].text + (now.list.length > 1 ? ' (' + (now.list.length - 1) + ' more in "Check")' : ''), true); return; }
      if (!open && S.audit.outside.size) { toast('Some decoration is outside the room. Nothing was sent.', true); return; }
      let s;
      try { s = await parkings(); } catch (e) { toast(o.DOWN, true); return; }
      if (!s) { toast(o.OLD, true); return; }
      if (s.running && !open) return dialog([el('h3', { text: 'The game is running' }), el('div', { text: 'Close the game, then click "Send to the game" again.' }), el('div', { class: 'hint', text: 'Nothing was sent.' })]);
      const ids = Object.keys(s.parkings || {}).sort((a, b) => Number(s.parkings[b].owned) - Number(s.parkings[a].owned) || s.parkings[a].name.localeCompare(s.parkings[b].name));
      const text = GP.encode(p), row = (id) => {
        const q = s.parkings[id], less = p.bays.length < q.places, note = said((s.status || {})[id]);
        return el('div', { class: 'pitem' }, [el('span', { class: 'ptext' }, [el('b', { text: q.name || id }), el('span', { class: 'muted' + (less ? ' lost' : ''), text: '  ' + (GP.KINDS[q.kind] || q.kind) + ' · ' + plural(q.places, 'place') + ' now' + (q.owned ? '' : ' · not yours') + ((s.waiting || {})[id] ? ' · a plan is waiting' : '') }), note ? el('div', { class: 'hint', text: note }) : null].filter(Boolean)),
          el('span', { class: 'pbuttons' }, [(s.waiting || {})[id] ? button('Take back', 'The plan that waits is removed', () => { close(); post(id, null); }) : null,
            (s.plans || {})[id] ? button('Open it', 'The plan the game has now', () => { const g = GP.decode(s.plans[id]); if (!g) return toast('That plan could not be read.', true); close(); o.openNew(() => D.make(g, q.name || g.name)); }) : null,
            q.owned && !open ? button('Send here', '', () => { close(); post(id, text, q.name || id); }, 'accent') : null].filter(Boolean))]);
      };
      dialog([el('h3', { text: open ? 'The parkings of the game' : 'Which parking gets this plan?' }), open ? null : el('div', { text: '"' + p.name + '" · ' + plural(p.bays.length, 'place') + '. The game applies it when a save is loaded.' }),
        ids.length ? el('div', { class: 'plist' }, ids.map(row)) : el('div', { class: 'note', text: s.mode ? 'You have no parking in the game yet: buy one there first.' : WHY.no_report }),
        el('div', { class: 'hint', text: 'Works are paid in the game, at its own prices. A place that is owned or holds a car is never removed.' })].filter(Boolean), [{ label: open ? 'Close' : 'Cancel' }]);
    }
    async function post(target, text, name) {
      let r;
      try { r = await o.api('/api/parking', { target, plan: text }); } catch (e) { toast(o.DOWN, true); return; }
      if (r.res && r.res.ok) toast(text === null ? 'The plan was taken back.' : 'Sent to "' + name + '". Start the game and load your save: it is applied there.');
      else if (r.status === 404 || r.status === 405) toast(o.OLD, true);
      else toast(((r.res && (WHY[r.res.code] || r.res.error || r.res.code)) || 'Error ' + r.status) + ' Nothing was sent.', true);
    }

    // ---- what the page asks when a project is opened or changed --------------------------------------------------------------------------
    // Called whenever another document is on the page: the panels that make no sense for a garage go, its own come.
    function entered() {
      const g = on();
      if (doc.body && doc.body.setAttribute) doc.body.setAttribute('data-project', g ? 'garage' : 'home');
      $('tool-window').hidden = g; $('tool-space').hidden = !g; ghost = null;
      if (g) check(); else if (S.tool.startsWith('g:')) o.setTool('select');
      parts();
    }
    function hint() {
      if (!on()) return '';
      if (S.mode === 'walk') return 'WASD or arrows to walk, drag to look';
      if (S.mode === 'air') return 'Drag to turn, wheel to zoom, click a place to choose it';
      if (tool()) return tool() === 'bay' ? HINTS.bay : HINTS.other;
      if (S.tool === 'build') return HINTS.wall;
      if (S.tool === 'measure') return 'Press and drag between two points to measure';
      return S.gsel.size ? 'R turns, Ctrl+D copies beside, arrow keys nudge, Del deletes' : 'Click a place to choose it, drag a box to choose several, P adds one';
    }
    const view = {
      extra: (THREE) => (on() && View ? View.build(THREE, D.plan(S.doc), { cars, chosen: S.gsel, lamps: o.view().lamps, outdoor: !!(S.doc.meta && S.doc.meta.outdoor), walk: S.mode === 'walk', ceiling: S.mode === 'walk' ? o.view().roof : o.view().ceiling }) : null),
      look: () => (on() && View ? View.look(plan().look, !!(S.doc.meta && S.doc.meta.outdoor)) : null),
      clicked: (part, add) => { if (!add) clear(); if (part) { S.sel.clear(); S.gsel.add(part); } o.inspect(); o.draw(); o.refresh(); },
    };
    const saidGarage = () => { const p = plan(); return plural(p.bays.length, 'place') + (S.doc.items.length ? ' · ' + plural(S.doc.items.length, 'item') : '') + ' · ' + S.doc.property.name; };

    // Where the plan ends, what stands behind the walls included: for the size it is shown at.
    const extent = () => (plan().lift ? GP.corners(GP.cabinBox(plan().lift)) : []);
    return { extent, on, down, move, up, boxed, hover, key, draw, parts, inspect, looks, audit, weight, levels, go, addUnder, removeUnder, startPage, send, said, entered, hint, check, clear, view, image, count: saidGarage, pick, put, copies, renumber, rotate, remove, resize, type, next: NEXT,
      sync: () => D.sync(S.doc), found: () => found, setCars: (v) => { cars = v; o.refresh(); } };
  }
  root.VCLGarage = { start, PARTS };
})(typeof self !== 'undefined' ? self : this);
