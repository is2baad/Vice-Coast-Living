// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the comfort of the page around the editor. Text size, width of the panels, compact and full screen modes,
// the hint of the moment, the tour of a first visit, and the list of shortcuts (one list, shown by Help and by "?").
// js/app.js starts it and tells it what is going on; nothing here changes a project.
(function (root) {
  'use strict';

  const KEY = 'vcl-studio/comfort', SIZES = [0.9, 1, 1.15, 1.3, 1.5], PANEL = { min: 220, max: 620 };
  // Without a choice, the text follows the screen: a 4K screen shown at 100 % would make it tiny.
  const autoSize = (width) => (width >= 3400 ? 1.5 : 1);
  const clampPanel = (v) => Math.round(Math.max(PANEL.min, Math.min(PANEL.max, v)));
  // What the browser kept, with only what makes sense in it.
  function read(v) {
    const o = v && typeof v === 'object' ? v : {}, out = { size: SIZES.includes(o.size) ? o.size : null, compact: o.compact === true, hints: o.hints !== false, tour: o.tour === true };
    for (const k of ['left', 'right']) out[k] = Number.isFinite(o[k]) ? clampPanel(o[k]) : null;
    return out;
  }

  // ---- shortcuts ------------------------------------------------------------------------------------------------------
  const SHORTCUTS = [
    ['Choose', [['Click / Shift+click / box', 'select, add to the selection, select several'], ['Ctrl+click', 'pick one item of a group'], ['Ctrl+A', 'select all on this level'], ['Esc', 'clear the selection, leave the walk']]],
    ['Place and move', [['Drag from the catalogue', 'place an item: small things land on the table or the unit under them'], ['Drag an item', 'move (Alt: no grid, no snapping)'], ['Arrow keys', 'nudge by one step (Shift: ×10)'], ['Page Up / Page Down', 'raise or lower by one step (Shift: ×10)'], ['End / W / T', 'to the floor / against the nearest wall / on top of the piece underneath']]],
    ['Turn', [['A', 'type an angle: 37.5, or +10 to turn by 10°'], ['R / Shift+R', 'turn by 90° / by 15°'], ['Turquoise handle', 'turn by 15° (Shift: 1°, Alt: 0.1°)'], ['Double-click an item', 'quarter turn'], ['X / Shift+X', 'mirror: left and right / front and back']]],
    ['Copy', [['Ctrl+D', 'duplicate'], ['Ctrl+arrow', 'a copy right beside, edge to edge'], ['Ctrl+Shift+D', 'once more, by the same step'], ['Ctrl+C / Ctrl+V', 'copy / paste, also into another project']]],
    ['Keep', [['K', 'lock or unlock'], ['H / Shift+H', 'hide for now / show all'], ['Ctrl+G / Ctrl+Shift+G', 'group / ungroup the selection'], ['Delete', 'delete'], ['Ctrl+Z / Ctrl+Y', 'undo / redo'], ['Ctrl+S', 'save in the browser']]],
    ['Build', [['B then drag', 'build a partition (click it to change it, Delete to remove it)'], ['N then click', 'put a window in an outer wall'], ['Drag an opening', 'of the partition picked: slide it along'], ['M then drag', 'measure'], ['V', 'back to select and move']]],
    ['Plan', [['Wheel', 'zoom towards the pointer'], ['Right click or wheel button + drag', 'move the plan'], ['F / Shift+F', 'the whole home / the selection in view']]],
    ['3D', [['3D: arrows, square, ring', 'move along one direction, over the floor, turn'], ['3D: drag elsewhere', 'turn the view; right drag or Shift+drag moves it, the wheel zooms towards the pointer'], ['3D: double-click', 'choose a piece and bring it in view'], ['3D: L', 'arrows along the home, or along the piece'], ['3D: F / Shift+F', 'the whole home / the selection in view'], ['3D: Esc', 'give up the drag, then clear the selection, then the plan'], ['Walk: WASD, ZQSD or arrows', 'walk (Shift: faster); drag to look, click to choose a piece']]],
    ['Page', [['Ctrl+K', 'search every action, home and catalogue category'], ['C / I', 'show or hide the catalogue / the inspector'], ['/', 'search the catalogue'], ['?', 'this list']]],
  ];

  // ---- the hint of the moment ----------------------------------------------------------------------------------------
  // s: { mode, tool, count, locked, wall, window, lift, items }
  function hintFor(s) {
    if (s.mode === 'walk') return s.count ? 'A piece is chosen: K locks it, H hides it, Del deletes it, Esc lets go' : 'WASD or arrows to walk, drag to look, click a piece to choose it';
    if (s.count && s.locked === s.count) return (s.count === 1 ? 'This piece is' : 'These pieces are') + ' locked: K unlocks';
    if (s.mode === 'air') return s.count ? 'Pull an arrow to move, the ring to turn; Shift+F brings it in view' : 'Drag to turn, wheel to zoom, click a piece to choose it';
    if (s.window) return 'Drag the window along its wall, or to another one; Del removes it';
    if (s.lift) return 'Drag the lift along its wall, or to another one; Del removes it';
    if (s.wall) return 'Drag the partition to move it, an end to stretch it; its length can be typed on the right';
    if (s.tool === 'build') return 'Press and drag to draw a partition; V goes back to choosing';
    if (s.tool === 'window') return 'Click on an outer wall to put a window there; V goes back to choosing';
    if (s.tool === 'measure') return 'Press and drag between two points to measure';
    if (s.tool === 'lift') return 'Click on an outer wall: the Private Lift will open there';
    if (s.tool === 'entry') return 'Click where one comes in';
    if (s.count > 1) return 'X mirrors, Ctrl+G groups, A turns them together; "Same gaps" spreads them';
    if (s.count === 1) return 'Ctrl+arrow puts a copy right beside, A types an angle, W goes against the wall';
    return s.items ? 'Click a piece to choose it, drag a box to choose several, ? lists the shortcuts' : 'Drag a piece from the catalogue onto the plan, or press B to draw a partition';
  }

  // ---- the tour ---------------------------------------------------------------------------------------------------------
  const TOUR = [
    { at: 'btn-new', near: 'menu-project', title: 'Start from a home', text: 'The Project menu opens a ready-made apartment, furnished or empty, or a room of your size.' },
    { at: 'left', title: 'Furnish it', text: 'Search, filter, keep favourites and collections. Drag a piece onto the plan. "Variants" shows its versions side by side.' },
    { at: 'tools', title: 'Build', text: 'Draw partitions with B, put windows in the outer walls with N, measure with M.' },
    { at: 'right', title: 'Set it exactly', text: 'What is selected is set here in metres and degrees. Below: finishes, rooms, checks and the technical weight.' },
    { at: 'view-air', title: 'See it', text: 'Turn round the home in 3D, cut it, or walk through it at eye height.' },
    { at: 'btn-help', title: 'Find anything', text: 'Ctrl+K searches every action, "?" lists the shortcuts. This tour starts again from Help.' },
  ];

  function start(o) {
    const doc = root.document, $ = (id) => doc.getElementById(id), page = doc.documentElement || null, store = o.store;
    const pref = read(store.get(KEY, null)), keep = () => store.set(KEY, pref);
    const width = () => root.innerWidth || 1920, scale = () => pref.size || autoSize(width());

    function apply() {
      o.scale(scale());
      if (page && page.style && page.style.setProperty) {
        page.style.setProperty('--ui', String(scale()));
        for (const [k, v] of [['left', '--lw'], ['right', '--rw']]) { if (pref[k]) page.style.setProperty(v, pref[k] + 'px'); else page.style.removeProperty(v); }
      }
      doc.body.classList.toggle('compact', pref.compact); doc.body.classList.toggle('no-hints', !pref.hints);
      SIZES.forEach((s) => { const b = $('text-' + Math.round(s * 100)); b.classList.toggle('on', pref.size === s); b.onclick = () => setSize(pref.size === s ? null : s); });
      $('opt-compact').checked = pref.compact; $('opt-hints').checked = pref.hints;
      if (page && root.Event && root.dispatchEvent) root.dispatchEvent(new root.Event('resize'));
    }
    function setSize(s) { pref.size = SIZES.includes(s) ? s : null; keep(); apply(); }
    function setPanel(side, px) { pref[side] = px === null ? null : clampPanel(px); keep(); apply(); }

    // the bars between the panels and the plan: drag, arrow keys, double click for the usual width
    for (const [side, id, way] of [['left', 'size-left', 1], ['right', 'size-right', -1]]) {
      const bar = $(id), panel = $(side), now = () => pref[side] || Math.round(panel.getBoundingClientRect().width / scale());
      let from = null;
      bar.addEventListener('pointerdown', (e) => { from = { x: e.clientX, w: now() }; if (bar.setPointerCapture) bar.setPointerCapture(e.pointerId); doc.body.classList.add('sizing'); });
      bar.addEventListener('pointermove', (e) => { if (from) setPanel(side, from.w + (e.clientX - from.x) * way / scale()); });
      const end = () => { from = null; doc.body.classList.remove('sizing'); };
      bar.addEventListener('pointerup', end); bar.addEventListener('pointercancel', end);
      bar.addEventListener('dblclick', () => setPanel(side, null));
      bar.addEventListener('keydown', (e) => { const k = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0; if (!k) return; e.preventDefault(); e.stopPropagation(); setPanel(side, now() + k * way * 20); });
    }
    $('opt-compact').onchange = (e) => { pref.compact = e.target.checked; keep(); apply(); };
    $('opt-hints').onchange = (e) => { pref.hints = e.target.checked; keep(); apply(); };
    function full() {
      if (!page || !page.requestFullscreen) return;
      const done = doc.fullscreenElement ? doc.exitFullscreen() : page.requestFullscreen();
      if (done && done.catch) done.catch(() => o.toast('The browser did not allow the full screen.', true));
    }
    $('btn-full').onclick = full;

    // the tour: a card beside each thing in turn. Skipped or finished, it does not come back by itself.
    let step = -1;
    const card = $('tour'), ring = $('tour-ring');
    function show(i) {
      step = i;
      const s = TOUR[i];
      card.hidden = ring.hidden = !s;
      if (!s) { pref.tour = true; keep(); return; }
      $('tour-step').textContent = (i + 1) + ' / ' + TOUR.length; $('tour-title').textContent = s.title; $('tour-text').textContent = s.text;
      $('tour-back').hidden = i === 0; $('tour-next').textContent = i === TOUR.length - 1 ? 'Done' : 'Next';
      const r = $(s.near || s.at).getBoundingClientRect(), W = width(), H = root.innerHeight || 1080, z = scale();
      Object.assign(ring.style, { left: r.left - 5 + 'px', top: r.top - 5 + 'px', width: r.width + 10 + 'px', height: r.height + 10 + 'px' });
      // beside what it speaks of, on the side where there is room (the card is written at the size of the text)
      const cw = 320 * z, ch = 190 * z, left = r.left + r.width + cw + 24 < W ? r.left + r.width + 16 : r.left - cw - 16 > 0 ? r.left - cw - 16 : Math.max(12, Math.min(W - cw - 12, r.left));
      const below = left < r.left + r.width && left + cw > r.left;
      Object.assign(card.style, { left: left / z + 'px', top: Math.max(12, Math.min(H - ch - 12, below ? r.top + r.height + 14 : r.top)) / z + 'px' });
      if (card.focus) $('tour-next').focus();
    }
    $('tour-next').onclick = () => show(step + 1); $('tour-back').onclick = () => show(Math.max(0, step - 1)); $('tour-skip').onclick = () => show(TOUR.length);
    card.addEventListener('keydown', (e) => { e.stopPropagation(); if (e.key === 'Escape') show(TOUR.length); });

    root.addEventListener('resize', () => { const z = String(scale()); if (page && page.style && page.style.getPropertyValue && page.style.getPropertyValue('--ui') !== z) apply(); if (step >= 0 && TOUR[step]) show(step); });
    apply();
    if (o.first && !pref.tour && page) (root.setTimeout || ((f) => f()))(() => show(0), 900);
    return { pref, setSize, setPanel, full, tour: () => show(0), tourStep: () => (TOUR[step] ? step : -1), hint(s) { $('st-hint').textContent = pref.hints ? hintFor(s) : ''; } };
  }

  root.VCLComfort = { start, read, autoSize, hintFor, SHORTCUTS, TOUR, SIZES, PANEL };
})(typeof self !== 'undefined' ? self : this);
