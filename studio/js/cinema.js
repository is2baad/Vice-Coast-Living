// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the presentation mode. The home alone on the whole screen, a camera that turns round it, glides from one saved
// view to the next, or plays a written shot, always the same way. Esc gives the editor back as it was.
//
// Load it after js/view3d.js and before js/app.js. It takes hold of the 3D view when the editor makes one, and of nothing
// else: no project is ever changed. VCLCinema.enter() starts it; see the list at the end of this file.
//
// A shot is written in metres, in the home's own frame (x to the right of the entrance, y into the home, z up), and is
// shared with the game: { seconds, ease, keys: [ { at: 0..1, eye: [x, y, z], look: [x, y, z], fov } ] }, or, in place of
// the keys, orbit: { around: [x, y, z], radius, height, from, to, fov } (degrees; from 0, to the right, counterclockwise).
// fov is vertical, in degrees. VCLCinema.pose(shot, t) says where the camera is at t (0..1): the mathematics are all there.
(function (root) {
  'use strict';
  const KEY = 'vcl-studio/cinema', MOST = 24;
  const rad = (d) => d * Math.PI / 180, clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const mix = (a, b, k) => a + (b - a) * k, mix3 = (a, b, k) => [0, 1, 2].map((i) => mix(a[i], b[i], k));
  const far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);

  // ---- the mathematics of a shot: no page, no 3D, the same in every language ---------------------------------------------
  const EASE = { linear: (t) => t, in: (t) => t * t, out: (t) => t * (2 - t), inout: (t) => t * t * (3 - 2 * t) };
  // Centripetal Catmull-Rom (Barry and Goldman) between b and c, s from 0 to 1. Two equal points do no harm.
  function curve(a, b, c, d, s) {
    const step = (p, q) => Math.max(Math.sqrt(far(p, q)), 1e-4), t1 = step(a, b), t2 = t1 + step(b, c), t3 = t2 + step(c, d), t = t1 + (t2 - t1) * s;
    const part = (p, q, from, to) => mix3(p, q, (t - from) / (to - from));
    const x = part(a, b, 0, t1), y = part(b, c, t1, t2), z = part(c, d, t2, t3);
    return part(part(x, y, 0, t2), part(y, z, t1, t3), t1, t2);
  }
  function along(points, i, s) {
    const n = points.length - 1, past = (p, q) => [0, 1, 2].map((k) => 2 * p[k] - q[k]);        // before the first and after the last: the mirror of the neighbour
    return curve(i > 0 ? points[i - 1] : past(points[0], points[1]), points[i], points[i + 1], i + 2 <= n ? points[i + 2] : past(points[n], points[n - 1]), s);
  }
  // { eye, look, fov } of a shot at t (0..1). The ease is applied once, to the whole shot.
  function pose(shot, t) {
    const u = (EASE[shot.ease] || EASE.inout)(clamp(t, 0, 1)), o = shot.orbit;
    if (o) {
      const a = rad(mix(o.from, o.to, u)), r = mix(o.radius, o.radiusTo === undefined ? o.radius : o.radiusTo, u), h = mix(o.height, o.heightTo === undefined ? o.height : o.heightTo, u);
      return { eye: [o.around[0] + Math.cos(a) * r, o.around[1] + Math.sin(a) * r, h], look: o.around.slice(), fov: o.fov || 45 };
    }
    const keys = shot.keys;
    if (keys.length === 1) return { eye: keys[0].eye.slice(), look: keys[0].look.slice(), fov: keys[0].fov || 50 };
    let i = 0;
    while (i < keys.length - 2 && u > keys[i + 1].at) i++;
    const a = keys[i], b = keys[i + 1], s = clamp((u - a.at) / Math.max(b.at - a.at, 1e-6), 0, 1);
    return { eye: along(keys.map((k) => k.eye), i, s), look: along(keys.map((k) => k.look), i, s), fov: mix(a.fov || 50, b.fov || 50, s) };
  }
  // What is wrong with a shot, or null.
  function check(shot) {
    const point = (p) => Array.isArray(p) && p.length === 3 && p.every(Number.isFinite), angle = (f) => f === undefined || (f > 5 && f < 120);
    if (!shot || typeof shot !== 'object' || !(shot.seconds > 0 && shot.seconds <= 600)) return 'a shot needs a length in seconds';
    if (shot.ease !== undefined && !EASE[shot.ease]) return 'unknown ease';
    if (shot.orbit) return point(shot.orbit.around) && [shot.orbit.radius, shot.orbit.height, shot.orbit.from, shot.orbit.to].every(Number.isFinite) && angle(shot.orbit.fov) ? null : 'an orbit needs around, radius, height, from and to';
    const k = shot.keys;
    if (!Array.isArray(k) || !k.length || !k.every((q) => q && point(q.eye) && point(q.look) && far(q.eye, q.look) > 1e-3 && angle(q.fov) && q.at >= 0 && q.at <= 1)) return 'a shot needs keys with at, eye and look';
    return k.every((q, i) => !i || q.at > k[i - 1].at) ? null : 'the keys go forward in time';
  }
  // From one view to another round what is looked at, not through it: direction, distance and height are led apart.
  function between(a, b, k) {
    const polar = (p) => { const d = [0, 1, 2].map((i) => p.eye[i] - p.look[i]), r = Math.hypot(d[0], d[1], d[2]) || 1; return { r, yaw: Math.atan2(d[1], d[0]), lift: Math.asin(d[2] / r) }; };
    const p = polar(a), q = polar(b), look = mix3(a.look, b.look, k), turn = Math.atan2(Math.sin(q.yaw - p.yaw), Math.cos(q.yaw - p.yaw));
    const r = Math.exp(mix(Math.log(p.r), Math.log(q.r), k)), yaw = p.yaw + turn * k, lift = mix(p.lift, q.lift, k);
    return { eye: [look[0] + Math.cos(yaw) * Math.cos(lift) * r, look[1] + Math.sin(yaw) * Math.cos(lift) * r, look[2] + Math.sin(lift) * r], look, fov: mix(a.fov, b.fov, k) };
  }

  const C = { EASE, pose, check, between };
  root.VCLCinema = C;
  const doc = root.document;
  if (!doc || !doc.documentElement) return;

  // ---- the hold on the camera ----------------------------------------------------------------------------------------------
  // move(now) gives the view of this frame while something plays; null: the camera is the visitor's.
  let view = null, move = null, held = null, free = null, last = null;
  function film(now, camera) {
    held = move ? move(now) : null;
    if (!held) {
      // where the visitor's own camera is, to leave from it and to save it
      const e = camera.matrixWorld.elements, eye = [e[12], -e[14], e[13]], ahead = [-e[8], e[10], -e[9]], h = floor(), r = ahead[2] < -0.15 ? clamp((h - eye[2]) / ahead[2], 1, 40) : 4;
      free = { eye, look: [0, 1, 2].map((i) => eye[i] + ahead[i] * r), fov: camera.fov || 60 };
    }
    last = held || free;
    return held;
  }
  const studio = () => root.VCLStudio || {}, project = () => (studio().state || {}).doc || null;
  const home = () => { const d = project(); return d ? d.zones.find((z) => z.kind !== 'exterior') || d.zones[0] || null : null; };
  const floor = () => { const z = home(); return z ? z.zmin : 0; };

  const make = root.VCLView3D;
  if (make) root.VCLView3D = function (box, api) {
    // the view offers the hook "film" (js/view3d.js); an older one that has none is held from outside
    const T = root.THREE;
    let v;
    try { root.THREE = Object.assign({}, T, { WebGLRenderer: function (o) { return hold(T, new T.WebGLRenderer(o), () => !!(v && v.film)); } }); v = make(box, api); } finally { root.THREE = T; }
    if (v.film) v.film(film);
    view = v;
    return v;
  };
  // Without the hook: the camera is put in its place just before the picture is drawn, and the walls that stand between the
  // eye and the room are asked for from where the eye really is.
  function hold(T, renderer, hooked) {
    const render = renderer.render.bind(renderer), E = root.VCLEdit;
    if (E && !E.cinema) {
      const { between: cut, seenFromOutside: seen } = E;
      E.cinema = true;
      E.between = (eye, at, walls) => (held ? cut(held.eye, held.look, walls) : cut(eye, at, walls));
      E.seenFromOutside = (eye, p, out) => seen(held ? held.eye : eye, p, out);
    }
    renderer.render = (scene, camera) => {
      if (hooked() || !camera.isPerspectiveCamera) return render(scene, camera);
      const shot = film(root.performance.now(), camera), was = camera.fov;
      if (!shot) return render(scene, camera);
      camera.fov = shot.fov; camera.updateProjectionMatrix();
      camera.position.set(shot.eye[0], shot.eye[2], -shot.eye[1]); camera.lookAt(shot.look[0], shot.look[2], -shot.look[1]); camera.updateMatrixWorld();
      // the weak light that goes with the eye
      for (const l of scene.children) if (l.isDirectionalLight && !l.castShadow) { l.position.copy(camera.position); camera.getWorldDirection(l.target.position).add(camera.position); l.target.updateMatrixWorld(); }
      render(scene, camera);
      camera.fov = was; camera.updateProjectionMatrix();
    };
    return renderer;
  }

  // ---- what moves the camera -------------------------------------------------------------------------------------------------
  let ended = null, again = null, round = false;
  const now = () => root.performance.now();
  function begin(fn) { const cut = ended; ended = null; round = false; move = fn; if (cut) cut(false); show(); }
  // Lets go of the camera: the visitor's own view is back.
  function stop() { again = null; begin(null); }
  // Plays a shot from its beginning; the promise says true when it went to its end. It stays on its last picture.
  function play(shot, o) {
    const why = check(shot), opt = o || {};
    if (why) return Promise.reject(new Error(why));
    const t0 = now(), long = shot.seconds * 1000;
    return new Promise((done) => {
      begin((t) => {
        const k = opt.loop ? ((t - t0) / long) % 1 : (t - t0) / long;
        if (k >= 1 && ended) { const say = ended; ended = null; say(true); }
        return pose(shot, k);
      });
      ended = done; again = () => play(shot, opt); show();
    });
  }
  const replay = () => (again ? again() : Promise.resolve(false));
  // Glides to a view, from wherever the camera is.
  function go(to, seconds) {
    const from = last || to, t0 = now(), long = Math.max(0.01, seconds === undefined ? 2.2 : seconds) * 1000;
    return new Promise((done) => {
      begin((t) => { const k = clamp((t - t0) / long, 0, 1); if (k >= 1 && ended) { const say = ended; ended = null; say(true); } return between(from, to, EASE.inout(k)); });
      ended = done;
    });
  }
  // Where a camera would see the home just as the plan shows it now: from straight above, at the same size.
  function above(fov) {
    const v = (studio().state || {}).view, c = doc.getElementById('plan'), f = fov || 42;
    if (!v || !c || !c._h) return null;
    return { eye: [v.cx, v.cy - 0.01, floor() + c._h / v.s / 2 / Math.tan(rad(f) / 2)], look: [v.cx, v.cy, floor()], fov: f };
  }
  // From the plan to the home in 3D without a cut: the camera starts where the plan was, comes down and goes round.
  function rise(o) { const top = above((o || {}).fov); studio().setMode('air'); if (top) last = top; orbit(Object.assign({ lead: 3.2 }, o)); }
  // Turns round the home until told otherwise; the first `lead` seconds bring it to the circle and to its speed.
  function orbit(o) {
    const z = home(), opt = Object.assign({ turn: 60, fov: 42 }, o), size = z ? Math.max(z.hx, z.hy) : 5, t0 = now(), from = last;
    const around = opt.around || (z ? [z.x, z.y, z.zmin + 0.6] : [0, 4, 0.6]), radius = opt.radius || size * 2.7, height = opt.height || floor() + size * 1.8;
    const start = opt.from === undefined ? (from ? Math.atan2(from.eye[1] - around[1], from.eye[0] - around[0]) * 180 / Math.PI : -60) : opt.from, lead = from && !(opt.from !== undefined && opt.lead === undefined) ? opt.lead || 2 : 0;
    again = () => orbit(o);
    begin((t) => {
      const s = (t - t0) / 1000, gone = lead ? (s < lead ? s * s / (2 * lead) : s - lead / 2) : s;
      const at = pose({ ease: 'linear', orbit: { around, radius, height, from: start + 360 / opt.turn * gone, to: 0, fov: opt.fov } }, 0);
      return lead && s < lead ? between(from, at, EASE.inout(s / lead)) : at;
    });
    round = true; show();
  }

  // ---- the views saved, for each home, in this browser ---------------------------------------------------------------------------
  const read = () => { try { const v = JSON.parse(root.localStorage.getItem(KEY)); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; } catch (e) { return {}; } };
  const place = () => { const d = project(); return (studio().state || {}).name || (d ? d.property.name : 'home'); };
  const saved = () => { const l = read()[place()]; return Array.isArray(l) ? l.filter((v) => v && !check({ seconds: 1, keys: [Object.assign({ at: 0 }, v)] })) : []; };
  function write(list) { const all = read(); if (list.length) all[place()] = list; else delete all[place()]; try { root.localStorage.setItem(KEY, JSON.stringify(all)); } catch (e) { return false; } show(); return true; }
  function save(name) {
    if (!last) return null;
    const list = saved(), short = (p) => p.map((v) => Math.round(v * 1000) / 1000), v = { name: String(name || 'View ' + (list.length + 1)).slice(0, 40), mode: (studio().state || {}).mode, eye: short(last.eye), look: short(last.look), fov: Math.round(last.fov * 10) / 10 };
    return list.length < MOST && write(list.concat(v)) ? v : null;
  }
  const remove = (i) => write(saved().filter((v, k) => k !== i));
  function to(i) { const v = saved()[i]; if (!v) return Promise.resolve(false); if (v.mode && v.mode !== studio().state.mode) studio().setMode(v.mode); return go(v); }
  // The saved views one after the other, as one shot: it can be kept, and given to the game.
  function tour(seconds) {
    const l = saved();
    return l.length < 2 ? null : { home: place(), seconds: seconds || (l.length - 1) * 4, ease: 'inout', keys: l.map((v, i) => ({ at: i / (l.length - 1), eye: v.eye, look: v.look, fov: v.fov })) };
  }

  // ---- the page ----------------------------------------------------------------------------------------------------------------
  // Its look is in studio.css ("presentation"): the page served by studio/serve.py refuses styles written by a script.
  let bar = null, on = null, timer = 0;
  const resized = () => root.dispatchEvent(new root.Event('resize'));
  function button(text, title, run, lit) { const b = doc.createElement('button'); b.type = 'button'; b.className = 'tiny' + (lit ? ' on' : ''); b.textContent = text; b.title = title; b.onclick = run; return b; }
  function show() {
    if (!bar) return;
    const three = studio().state.mode !== '2d', line = () => doc.createElement('i'), list = saved();
    bar.replaceChildren(
      button('Plan', 'The plan, seen from above', () => mode('2d'), !three), button('From the air', 'The home in 3D', () => mode('air'), studio().state.mode === 'air'), button('Eye level', 'Inside, at eye level', () => mode('walk'), studio().state.mode === 'walk'),
      ...(three ? [line(), button('Orbit', 'Turn round the home (O)', () => (round ? stop() : orbit()), round),
        ...list.map((v, i) => button(v.name, 'Glide to this view (' + (i + 1) + '); Shift+click forgets it', (e) => (e.shiftKey ? remove(i) : to(i)))),
        button('+ View', 'Keep this view of the home in this browser (S)', () => save()), ...(list.length > 1 ? [button('Play', 'From the first view to the last (Space)', () => play(tour()))] : []), ...(again ? [button('Again', 'The same, from its beginning (Space)', replay)] : [])] : []),
      line(), button('Panels', 'Show or hide the panels of the editor (P)', () => panels(), doc.body.classList.contains('cinema-panels')), button('Close', 'Back to the editor (Esc)', leave));
  }
  function mode(m) { const flat = studio().state.mode === '2d'; stop(); held = null; if (m === 'air' && flat) return rise(); studio().setMode(m); if (m === '2d') { const f = doc.getElementById('btn-fit'); if (f) f.click(); } show(); }
  function panels(shown) { doc.body.classList.toggle('cinema-panels', shown); resized(); show(); }
  function awake() {
    if (!bar) return;
    bar.classList.remove('quiet'); doc.body.classList.remove('cinema-quiet'); root.clearTimeout(timer);
    timer = root.setTimeout(() => { if (bar && !bar.matches(':hover, :focus-within') && !doc.body.classList.contains('cinema-panels')) { bar.classList.add('quiet'); doc.body.classList.add('cinema-quiet'); } }, 2600);
  }
  function keys(e) {
    if (e.ctrlKey || e.metaKey || e.altKey || /^(INPUT|SELECT|TEXTAREA)$/.test((e.target && e.target.tagName) || '') || doc.querySelector('dialog[open]')) return;
    const n = /^Digit([1-9])$/.exec(e.code || ''), three = studio().state.mode !== '2d', done = () => { e.preventDefault(); e.stopImmediatePropagation(); awake(); };
    if (e.key === 'Escape') { done(); leave(); } else if (e.code === 'KeyP') { done(); panels(); } else if (!three) return;
    else if (e.code === 'KeyO') { done(); if (move) stop(); else orbit(); } else if (e.code === 'Space') { done(); if (again) replay(); else if (tour()) play(tour()); }
    else if (e.code === 'KeyS' && studio().state.mode === 'air') { done(); save(); } else if (n) { done(); to(n[1] - 1); }
  }
  // Taking the view by hand stops what plays.
  const taken = (e) => { if (move && e.target && e.target.closest && e.target.closest('#view3d')) stop(); };
  const shut = () => { if (on && on.full && !doc.fullscreenElement) leave(); };                    // Esc, taken by the browser to leave the full screen
  // o: { mode: '2d' | 'air' | 'walk', orbit: turns at once, bar: false without the buttons, full: false in the window only }
  function enter(o) {
    const opt = o || {}, S = studio().state;
    if (!S || !S.doc) return false;
    if (!on) {
      on = { mode: S.mode, view: Object.assign({}, S.view), full: false };

      doc.body.classList.add('cinema');
      root.addEventListener('keydown', keys, true); root.addEventListener('pointermove', awake, true); root.addEventListener('pointerdown', taken, true); root.addEventListener('wheel', taken, true); doc.addEventListener('fullscreenchange', shut);
      if (opt.bar !== false) { bar = doc.createElement('div'); bar.id = 'cinema'; bar.setAttribute('role', 'toolbar'); bar.setAttribute('aria-label', 'Presentation'); doc.body.appendChild(bar); }
      if (opt.full !== false && doc.documentElement.requestFullscreen) doc.documentElement.requestFullscreen().then(() => { if (on) on.full = true; }, () => { /* refused: the window is filled instead */ });
    }
    studio().setMode(opt.mode || (S.mode === '2d' ? 'air' : S.mode));
    resized(); show(); awake();
    if (opt.orbit) orbit(opt.orbit === true ? {} : opt.orbit);
    return true;
  }
  function leave() {
    if (!on) return;
    const was = on;
    on = null; stop();
    root.clearTimeout(timer);
    root.removeEventListener('keydown', keys, true); root.removeEventListener('pointermove', awake, true); root.removeEventListener('pointerdown', taken, true); root.removeEventListener('wheel', taken, true); doc.removeEventListener('fullscreenchange', shut);
    if (bar) { bar.remove(); bar = null; }
    doc.body.classList.remove('cinema', 'cinema-panels', 'cinema-quiet');
    if (was.full && doc.fullscreenElement) doc.exitFullscreen().catch(() => {});
    studio().setMode(was.mode); Object.assign(studio().state.view, was.view);
    resized();
  }

  // enter, leave, active: the presentation. orbit, rise (from the plan), go, play, replay, stop: the camera, in the presentation or not, as long as
  // a 3D view is shown. here: where it is. save, saved, remove, to, tour: the views kept for this home. panels: shown or not.
  Object.assign(C, { enter, leave, active: () => !!on, orbit, rise, above, go, play, replay, stop, here: () => (last ? { eye: last.eye.slice(), look: last.look.slice(), fov: last.fov } : null), ready: () => !!view, save, saved, remove, to, tour, panels });
})(typeof self !== 'undefined' ? self : this);
