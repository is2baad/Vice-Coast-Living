// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the editor itself (2D plan, catalogue, inspector, projects). The logic that can be tested
// without a browser lives in vcl-project.js; this file is the screen.
(function (root) {
  'use strict';
  const P = root.VCLProject, Shapes = root.VCLShapes, Symbols = root.VCLSymbols, G = root.VCLGizmo, E = root.VCLEdit, Comfort = root.VCLComfort, Library = root.VCLLibrary, Finishes = root.VCLFinishes, Doors = root.VCLDoors, Entry = root.VCLEntry;
  const FIN = Finishes.read(root.VCL_FINISHES);                // js/finishes-data.js; empty without that file
  const $ = (id) => document.getElementById(id);
  const el = (tag, attrs, children) => {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (k === 'class') n.className = v; else if (k === 'text') n.textContent = v;
      else if (k.startsWith('on')) n.addEventListener(k.slice(2), v); else if (v !== undefined && v !== null) n.setAttribute(k, v);
    }
    if (tag === 'a' && attrs && attrs.onclick && !attrs.href) press(n);
    for (const c of [].concat(children || [])) if (c) n.appendChild(typeof c === 'string' ? document.createTextNode(c) : c);
    return n;
  };
  // A line that shows something when it is clicked ("Check"): reached with Tab, used with Enter or Space. Its box is often written again
  // by what it did: the line in its place has the keyboard then.
  function press(n) {
    n.setAttribute('role', 'button'); n.setAttribute('tabindex', '0');
    n.addEventListener('keydown', (e) => {
      if ((e.key !== 'Enter' && e.key !== ' ') || e.repeat || e.ctrlKey || e.metaKey || e.altKey) return;
      e.preventDefault(); e.stopPropagation();
      const all = (box) => [...((box && box.querySelectorAll && box.querySelectorAll('a[role=button]')) || [])], box = n.closest && n.closest('#audit'), i = all(box).indexOf(n);
      n.click();
      const next = n.isConnected === false && !$('dialog').open ? all(box)[i] : null;
      if (next) next.focus();
    });
  }
  // a small drawing in lines (null where the page cannot draw: the word takes its place)
  const icon = (d) => {
    if (!document.createElementNS) return null;
    const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    s.setAttribute('viewBox', '0 0 22 22'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', d); s.appendChild(p);
    return s;
  };
  const ALIGNS = [['left', 'Left sides on one line', 'M4 3v16M7 6h11v4H7zM7 13h6v4H7z'], ['centre_x', 'Middles on one line, across the width', 'M11 3v3M11 10v3M11 17v2M5 6h12v4H5zM7.5 13h7v4h-7z'], ['right', 'Right sides on one line', 'M18 3v16M4 6h11v4H4zM9 13h6v4H9z'],
    ['top', 'Back sides on one line (top of the plan)', 'M3 4h16M6 7h4v11H6zM13 7h4v6h-4z'], ['centre_y', 'Middles on one line, across the depth', 'M3 11h3M10 11h3M17 11h2M6 5h4v12H6zM13 7.5h4v7h-4z'], ['bottom', 'Front sides on one line (bottom of the plan)', 'M3 18h16M6 4h4v11H6zM13 9h4v6h-4z']];
  // replaceChildren() prints the word "null" for an empty slot: drop empty slots first.
  const fill = (node, ...kids) => node.replaceChildren(...kids.filter((k) => k !== null && k !== undefined && k !== false));
  const fr = (v, d) => v.toFixed(d === undefined ? 2 : d);
  const plural = (n, word) => n + ' ' + word + (n === 1 ? '' : 's');
  // Everything the Studio keeps for itself (never part of the exported project) is in the browser's storage.
  const KEY = { current: 'vcl-studio/current', projects: 'vcl-studio/projects', favs: 'vcl-studio/favourites', comps: 'vcl-studio/compositions',
    settings: 'vcl-studio/settings', recent: 'vcl-studio/recent', groups: 'vcl-studio/groups', base: 'vcl-studio/game-base',
    layouts: 'vcl-studio/layouts', work: 'vcl-studio/work', gizmo: 'vcl-studio/gizmo',
    catalogue: 'vcl-studio/catalogue', library: 'vcl-studio/library', aside: 'vcl-studio/aside',
    shelf: 'vcl-studio/catalogue-view', collections: 'vcl-studio/collections', clipboard: 'vcl-studio/clipboard', view3d: 'vcl-studio/view3d' };
  const RECENT = 24, VERSIONS = 5;
  // The colours of the in-game phone app: night purple, hot pink, sunset orange, teal, cream.
  const C = { teal: '#46e1d7', tealDim: '#2b7f86', pink: '#ff3e96', orange: '#ff9646', cream: '#fffaf4', muted: '#b6a8cc', bad: '#ff5470', warn: '#ffc04d',
    wallLine: '#75629a', gridText: '#8d7ab0', garden: '#58c98a', grid: ['#47306f', '#301c52', '#25153f'] };
  // Still pictures of the page (local pages only): index.html?demo=<ready-made plan>&view=2d|3d|walk&select=<n>...
  // opens that plan furnished, for looking at. Nothing kept in the browser is read, and nothing is written: the
  // storage of a demonstration is a list in memory, and it has no link with the game. See studio/README.txt.
  const DEMO = (() => {
    try {
      const l = root.location;
      if (!l || typeof l.search !== 'string' || !(l.protocol === 'file:' || /^(127\.0\.0\.1|localhost)$/.test(l.hostname))) return null;
      const q = new root.URLSearchParams(l.search);
      return q.get('demo') ? q : null;
    } catch (e) { return null; }
  })();
  const shelf = DEMO ? new Map() : null;
  let erased = false;                 // set by eraseAll: this page no longer writes anything
  const store = {
    get(key, fallback) { try { const t = shelf ? shelf.get(key) : root.localStorage.getItem(key); return t ? JSON.parse(t) : fallback; } catch (e) { return fallback; } },
    set(key, value) { if (erased) return false; try { const t = JSON.stringify(value); if (shelf) shelf.set(key, t); else root.localStorage.setItem(key, t); return true; } catch (e) { return false; } },
  };

  const catalog = P.Catalog(root.VCL_CATALOG || { categories: [] });
  const defOf = (model) => catalog.def(model) || root.VCLGaragePlan.piece(model);
  // The homes: the fixed ones, and for each building the apartments of the layout chosen for it (Buildings).
  // A layout is one of the ready-made ones of the data (js/buildings-data.js, when it is there), or one composed here with the
  // game's own computation (P.Layouts); a surveyed site has no apartment until a layout is composed for it.
  // Without a room builder in the game (js/edition.js), no apartment is built inside a building: homes are made at its doors.
  const BUILDER = !(root.VCL_EDITION && root.VCL_EDITION.builder === false);
  const every = (root.VCL_PROPERTIES || []).filter((p) => P.check(p).ok);
  const buildings = P.Buildings.list(root.VCL_BUILDINGS, every);
  const fixed = BUILDER ? every : every.filter((p) => !buildings.some((b) => b.doors.some((d) => d.unit === p.property.id)));
  // The addresses: the buildings with a true entrance, where a home can be made at a door (rows with place: true).
  const ENTRANCE = { lobby: 'doors in the lobby', street: 'front doors on the street', upstairs: 'doors of a corridor upstairs' };
  const addresses = (Array.isArray(root.VCL_BUILDINGS) ? root.VCL_BUILDINGS : []).filter((b) => b && b.place === true && typeof b.id === 'string' && typeof b.name === 'string'
    && Array.isArray(b.doors) && b.doors.length > 0 && b.doors.every((d, i) => d && d.n === i + 1 && ['x', 'y', 'z', 'ux', 'uy'].every((k) => Number.isFinite(d[k]))));
  // A home made at the door of a surveyed site belongs to the address of that site.
  const addressOf = (() => { const of = new Map(buildings.filter((b) => b.address).map((b) => [b.id, b.address])); return (id) => of.get(id) || id; })();
  const chosen = (() => { const v = store.get(KEY.layouts, {}); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; })();
  const homesNow = () => (BUILDER ? P.Buildings.homes(fixed, buildings, chosen) : fixed);
  let templates = homesNow();
  const layoutOf = (b) => (BUILDER ? P.Buildings.resolve(b, chosen[b.id]) : P.Buildings.NONE);
  const unitOf = (id) => (BUILDER ? P.Buildings.find(buildings, chosen, id) : null);
  const clone = (v) => JSON.parse(JSON.stringify(v));

  const Cat = root.VCLCatalogue.Catalogue(catalog.entries, root.VCL_PREMIUM);      // js/premium-data.js; without it, the whole catalogue
  const keptCat = store.get(KEY.catalogue, {}) || {};
  const kept = store.get(KEY.settings, {}) || {}, keptGizmo = store.get(KEY.gizmo, {}) || {};
  const flag = (v, d) => (typeof v === 'boolean' ? v : d);
  const stepOf = (v) => { const n = Math.round(parseFloat(String(v).replace(',', '.'))); return Number.isFinite(n) ? Math.max(1, Math.min(200, n)) / 100 : 0.05; };
  const turnOf = (v) => { const n = Math.round(parseFloat(String(v).replace(',', '.')) * 10) / 10; return Number.isFinite(n) ? Math.max(0.1, Math.min(90, n)) : 15; };
  const keptShelf = store.get(KEY.shelf, {}) || {}, Coll = root.VCLCatalogue.Collections;
  const S = {
    // the manipulator of the 3D view: the step of a turn (degrees), its arrows along the home or along the piece,
    // the drag in hand (null: none) and the piece picked last
    turn: turnOf(keptGizmo.turn), axes: keptGizmo.axes === 'item' ? 'item' : 'home', grip: null, lead: null,
    doc: null, sel: new Set(), history: P.History(100), dirty: false, groups: [], name: null,
    view: { cx: 0, cy: 3, s: 60 }, floor: 0, tool: 'select', magnet: flag(kept.magnet, true), grid: flag(kept.grid, true), step: stepOf((kept.step || 0.05) * 100),
    showGrid: flag(kept.showGrid, true), dims: flag(kept.dims, true), planDims: flag(kept.planDims, true), planLamps: flag(kept.planLamps, false), anchor: 'start', win: null, winKind: 'w', winDress: 'n',
    premium: Cat.any && keptCat.premium !== false, styles: new Set(), seenOnly: false, size: { w: 0, d: 0, h: 0 },
    // the catalogue: pictures or lines, their order, where a piece goes, its size class, the collection shown, what is compared
    shelf: keptShelf.view === 'list' ? 'list' : 'grid', sort: root.VCLCatalogue.SORTS[keptShelf.sort] ? keptShelf.sort : 'list', mount: null, bulk: null,
    collections: Coll.read(store.get(KEY.collections, {})), collection: null, compare: [],
    cat: null, sub: null, query: '', favOnly: false, recentOnly: false, favs: new Set(store.get(KEY.favs, [])),
    recent: (store.get(KEY.recent, []) || []).filter((m) => typeof m === 'string').slice(0, RECENT),
    comps: store.get(KEY.comps, []).filter(P.checkComposition), hidden: new Set(), again: null,
    drag: null, measure: null, hover: null, wsel: null, osel: null, wstyle: 'a', rooms: [], audit: { outside: new Set(), overlapping: new Set(), over: false }, clipboard: null, mode: '2d',
  };

  const canvas = $('plan'), ctx = canvas.getContext('2d');
  let view3d = null;

  // ---- messages --------------------------------------------------------------------------------------
  let toastTimer = 0, toastTurn = 0;
  // `carry`: a note raised while a project was being opened; the message that follows in the same turn keeps it.
  let carry = '';
  function toastPlace() {
    const t = $('toast'), d = $('dialog'), to = d.open ? d : $('stage');
    if (to && t.parentNode && t.parentNode !== to) to.appendChild(t);
  }
  function toast(text, bad) {
    const t = $('toast');
    // an open dialog covers the whole page: the message goes on it, and back to the page with the next one or when it closes
    toastPlace();
    if (carry && text !== carry) { text = text + ' ' + carry; bad = true; }
    t.textContent = text; t.className = bad ? 'bad' : ''; t.hidden = false;
    // a new message plays its entrance again (studio.css: two names for the same movement)
    toastTurn = 1 - toastTurn; t.setAttribute('data-turn', String(toastTurn));
    clearTimeout(toastTimer);
    // when its time is up the message folds away (class "out"), then leaves the page
    toastTimer = setTimeout(() => { t.classList.add('out'); toastTimer = setTimeout(() => { t.hidden = true; }, 260); }, bad ? Math.max(5000, text.length * 55) : 2600);
  }
  // One dialog at a time. A button of its footer closes it, then runs; a button inside its body does not close
  // it (the page's form never submits): such a button closes it itself, or opens the next dialog in its place.
  function closeDialog() { const d = $('dialog'); if (root.VCLSiteView) root.VCLSiteView.close(); if (d.open) { if (d.close) d.close(); else d.removeAttribute('open'); } }
  $('dialog').addEventListener('close', toastPlace);
  $('dialog').addEventListener('close', () => { if (root.VCLSiteView) root.VCLSiteView.close(); });      // closed with Esc: the 3D view of a site lets go of the graphics card
  function dialog(body, buttons, cls) {
    const d = $('dialog');
    d.className = cls || '';
    fill($('dialog-body'), ...[].concat(body));
    fill($('dialog-buttons'), ...(buttons || [{ label: 'Close' }]).map((b) => el('button', { text: b.label, class: b.cls || '', type: 'button',
      onclick: () => { closeDialog(); if (b.run) b.run(); } })));
    if (d.open) return;
    if (d.showModal) d.showModal(); else d.setAttribute('open', '');
  }
  function ask(question, yes, run) {
    dialog([el('h3', { text: question })], [{ label: 'Cancel' }, { label: yes, cls: 'accent', run }]);
  }

  // ---- document --------------------------------------------------------------------------------------
  function currentFloor() { return S.doc.floors[Math.min(S.floor, S.doc.floors.length - 1)] || { name: 'Level 1', z: 0, height: 2.8 }; }
  function onFloor(it, f) { return it.z >= f.z - 0.05 && it.z < f.z + (f.height || 2.8) - 0.05; }
  function selected() { return S.doc.items.filter((i) => S.sel.has(i.id)); }
  // A locked piece can be chosen and looked at, not moved, turned, changed or deleted. A hidden one is out of sight in the
  // Studio until "Show all" (or until another project is opened): nothing of that is written in the project.
  const movable = () => selected().filter((i) => !i.locked);
  const isHidden = (id) => S.hidden.has(id);
  const LOCKED = 'This piece is locked: press K, or "Unlock", to change it.';
  // A garage and a villa are projects like any other (js/garage-doc.js, js/villa-doc.js); Garage: the tools of the one that is open.
  const VD = root.VCLVillaDoc, GD = Object.assign({}, root.VCLGarageDoc, {
    open: (p) => VD.open(p) || root.VCLGarageDoc.open(p), pack: (d) => (d.villa ? VD.pack(d) : root.VCLGarageDoc.pack(d)), rescue: (p) => VD.rescue(p) || root.VCLGarageDoc.rescue(p),
    isGarage: (p) => VD.isVilla(p) || root.VCLGarageDoc.isGarage(p), words: (p) => (VD.isVilla(p) ? VD.words(p) : root.VCLGarageDoc.words(p)), preset: (id) => VD.preset(id) || root.VCLGarageDoc.preset(id), start: (id) => VD.start(id) || root.VCLGarageDoc.start(id) });
  const homeAngle = () => { const z = S.doc.zones.find((q) => q.kind !== 'exterior') || S.doc.zones[0]; return z ? z.angle || 0 : 0; };
  function freshId() { return (S.doc.items.reduce((m, i) => Math.max(m, i.id), 0) || 0) + 1; }

  // o.groups: the groups kept with that project (lists of item positions); o.name: the name it is saved under.
  // o.dirty: it was not saved in "My projects" yet (a working copy, or the page opened again).
  function load(project, keepView, o) {
    const next = GD.open(project), lost = P.Windows.parse(project.finish && project.finish.windows).dropped.length + P.Doors.read(project.doors, (Array.isArray(project.walls) ? project.walls : []).map(P.wallFromRow));
    keepDraft(project);
    S.doc = next;
    S.groups = P.Groups.fromIndexes(o && o.groups, S.doc.items); S.name = (o && o.name) || null;
    // A known home keeps the limits and levels of the current survey (same origin): a project saved or exported
    // before a survey was corrected must not bring the old floor height back.
    const t = templates.find((p) => p.property.id === S.doc.property.id), u = unitOf(S.doc.property.id);
    let note = '';
    if (u && u.unit) {
      // an apartment of a building: its room is the one of the layout chosen for the building. A project made
      // for another room keeps all its furniture and partitions; what is now outside is counted, never removed.
      const out = fitDoc(u.unit);
      if (out) note = 'This project was made for another room of ' + u.building.name + ': it now has the room of the layout chosen in "Buildings". ' + outsideText(out);
    } else if (u) {
      note = '"' + S.doc.property.name + '" is not part of the layout chosen for ' + u.building.name + ' ("Buildings"): the project is kept, but the game has no such apartment in that layout.';
    } else if (t && S.doc.frame && t.frame && ['x', 'y', 'z', 'heading'].every((k) => Math.abs((t.frame[k] || 0) - (S.doc.frame[k] || 0)) < 0.005)) {
      const now = P.expand(t);
      S.doc.zones = now.zones; S.doc.floors = now.floors;
    }
    if (lost) note += (note ? ' ' : '') + (lost === 1 ? 'One window or inner door of this project could not be read: it was left out.' : lost + ' windows or inner doors of this project could not be read: they were left out.');
    if (note) { toast(note, true); carry = note; Promise.resolve().then(() => { carry = ''; }); }
    S.sel.clear(); S.wsel = null; S.hidden.clear(); S.again = null; S.win = null; S.history.clear(); S.floor = 0; S.dirty = !!(o && o.dirty); S.measure = null; Garage.clear();
    if (!keepView) fit();
    changed(true);
    Garage.entered();
    renderPropertySelect();
  }
  // Gives the open document the room of `unit` (an apartment of a layout) when it has another one. Returns what
  // is then outside ({ items, walls }), or null when the room was already that one.
  // The note about the room ("Measured in the game." / "Computed room…"): for an apartment of a building it is
  // the one of its room in the chosen layout, whatever the project file says.
  function roomNote() {
    const u = unitOf(S.doc.property.id), m = u && u.unit ? u.unit.project.meta : S.doc.meta;
    return (m && typeof m.note === 'string' ? m.note : '') + (u && !u.building.verified ? ' ' + SURVEYED + '.' : '');
  }
  function fitDoc(unit) {
    if (P.sameRoom(P.pack(S.doc), unit.project)) return null;
    const now = P.expand(unit.project);
    S.doc.entry = null; S.doc.lift = null;
    S.doc.zones = now.zones; S.doc.floors = now.floors; S.doc.frame = now.frame; S.doc.property.name = now.property.name;
    const note = unit.project.meta && unit.project.meta.note;
    S.doc.meta = Object.assign({}, S.doc.meta); if (note) S.doc.meta.note = note; else delete S.doc.meta.note;
    return P.outside(S.doc, defOf);
  }
  function outsideText(o) {
    if (!o.items && !o.walls) return 'Everything is still inside the room.';
    const parts = [o.items ? plural(o.items, 'piece') : '', o.walls ? plural(o.walls, 'partition') : ''].filter(Boolean);
    return parts.join(' and ') + (o.items + o.walls === 1 ? ' is' : ' are') + ' now outside the room (nothing was removed: see "Check").';
  }
  // Call BEFORE changing items: remembers the state for undo.
  const snapshot = () => ({ items: S.doc.items, walls: S.doc.walls, groups: S.groups, finish: S.doc.finish, entry: S.doc.entry, lift: S.doc.lift, names: S.doc.names, lighter: S.doc.lighter, parking: S.doc.parking, villa: S.doc.villa });
  function remember() { S.history.push(snapshot()); }
  function restore(s) { if (!s) return; if (s.parking) { S.doc.parking = s.parking; Garage.sync(); } if (s.villa) { S.doc.villa = s.villa; Garage.sync(); } S.doc.items = s.items; S.doc.walls = s.walls || []; S.groups = s.groups || []; S.doc.finish = s.finish || {}; S.doc.entry = s.entry || null; S.doc.lift = s.lift || null; S.doc.names = s.names || []; S.doc.lighter = !!s.lighter; S.win = null; S.sel.clear(); S.wsel = null; changed(); }
  // The groups that go with a project are those of the home when the parking under it is shown.
  function groupIndexes() { const home = S.doc.above; return home ? P.Groups.toIndexes(home.kept ? home.kept.groups : [], home.items) : P.Groups.toIndexes(S.groups, S.doc.items); }
  let fullSaid = false;
  function changed(silent) {
    S.audit = P.audit(S.doc, defOf); if (Garage.on()) Garage.check();
    S.roomsKey = null; S.rooms = P.rooms(S.doc, currentFloor());
    if (!silent) S.dirty = true;
    S.groups = P.Groups.prune(S.groups, S.doc.items);
    if (!store.set(KEY.current, GD.pack(S.doc)) && !fullSaid) { fullSaid = true; toast('The browser has no room left: the open plan is no longer copied. Export it, or delete older projects in "My projects".', true); }
    store.set(KEY.groups, { id: S.doc.property.id, n: (S.doc.above || S.doc).items.length, name: S.name, groups: groupIndexes() });
    keepWork();
    renderInspector(); renderAudit(); renderWeight(); renderHome(); renderStatus(); renderFloors(); renderHidden(); draw();
    if (view3d && view3d.active()) view3d.refresh();
    tellEmpty();
    $('btn-undo').disabled = !S.history.canUndo(); $('btn-redo').disabled = !S.history.canRedo();
  }
  function tellEmpty() { if (welcome && S.doc) welcome.empty({ empty: !Garage.on() && !S.doc.items.length && !S.doc.walls.length, mode: S.mode, tool: S.tool, home: S.doc.property.id }); }
  // Each home has its own working copy in this browser, so going from one apartment to another loses nothing.
  function workCopies() { const v = store.get(KEY.work, {}); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; }
  function keepWork() {
    const all = workCopies();
    all[S.doc.property.id] = { project: GD.pack(S.doc), groups: groupIndexes(), name: S.name, dirty: S.dirty };
    store.set(KEY.work, all);
  }
  // Before the working copy of a home (or the one free plan) is replaced by another project: when it was never
  // saved, it is put aside, where "My projects" offers it.
  function keepDraft(project) {
    const w = workCopies()[project.property.id];
    if (w && w.dirty === true && w.project && JSON.stringify(w.project) !== JSON.stringify(GD.pack(GD.open(project)))) putAside(w.project, w.groups, w.name, 'replaced');
  }
  function putAside(project, groups, name, why) {
    store.set(KEY.aside, Library.putAside(store.get(KEY.aside, []), { at: new Date().toISOString(), name: name || project.property.name, why, project, groups: groups || [] }));
  }
  // Opens a home: its working copy, else the project last saved for it in "My projects", else the empty home.
  function openHome(id) {
    const t = templates.find((p) => p.property.id === id);
    if (!t) return false;
    const w = workCopies()[id];
    if (w && w.project && P.check(w.project).ok && w.project.property.id === id) { load(w.project, false, { groups: w.groups, name: w.name, dirty: w.dirty === true }); return true; }
    const saved = store.get(KEY.projects, {}) || {};
    const name = Object.keys(saved).filter((n) => saved[n] && saved[n].project && saved[n].project.property && saved[n].project.property.id === id && P.check(saved[n].project).ok)
      .sort((a, b) => String(saved[b].saved).localeCompare(String(saved[a].saved)))[0];
    if (name) load(saved[name].project, false, { groups: saved[name].groups, name }); else load(clone(t));
    return true;
  }
  function undo() { restore(S.history.undo(snapshot())); }
  function redo() { restore(S.history.redo(snapshot())); }

  // ---- partitions (VCL Architect) --------------------------------------------------------------------
  function wallOf(id) { return S.doc.walls.find((w) => w.id === id) || null; }
  function wallOnFloor(w, f) { return (w.z || 0) >= f.z - 0.3 && (w.z || 0) < f.z + (f.height || 2.8) - 0.3; }
  function freshWallId() { return S.doc.walls.reduce((m, w) => Math.max(m, w.id), S.doc.items.reduce((m, i) => Math.max(m, i.id), 0)) + 1; }
  // Adds a wall if it can be built. Returns it, or null (the reason is shown).
  function addWall(w) {
    const wall = { id: 0, x1: P.r2(w.x1), y1: P.r2(w.y1), x2: P.r2(w.x2), y2: P.r2(w.y2), z: P.r2(w.z), style: w.style || S.wstyle,
      openings: (w.openings || []).map((o) => E.opening(o)) };
    const why = S.doc.walls.length >= P.WALL.MAX_WALLS ? 'limit' : P.wallCheck(wall);
    if (why) { toast(P.WALL_MESSAGES[why] || why, true); return null; }
    remember();
    wall.id = freshWallId();
    S.doc.walls.push(wall);
    S.sel.clear(); S.wsel = wall.id;
    changed();
    return wall;
  }
  // Changes a wall if the result can still be built; otherwise nothing changes and the reason is shown.
  function setWall(id, change, quiet) {
    const w = wallOf(id);
    if (!w) return false;
    const next = Object.assign({}, w, change);
    for (const k of ['x1', 'y1', 'x2', 'y2', 'z']) next[k] = P.r2(next[k]);
    next.openings = (next.openings || []).map((o) => E.opening(o)).sort((a, b) => a.at - b.at);
    const why = P.wallCheck(next);
    if (why) { if (!quiet) toast(P.WALL_MESSAGES[why] || why, true); return false; }
    remember();
    Object.assign(w, next);
    if (change.style) S.wstyle = change.style;
    changed();
    return true;
  }
  function removeWall(id) {
    if (!wallOf(id)) return;
    remember();
    S.doc.walls = S.doc.walls.filter((w) => w.id !== id);
    S.wsel = null;
    changed();
  }
  function hitWall(x, y) {
    const f = currentFloor(), pad = P.WALL.THICK / 2 + 5 / S.view.s;
    for (const w of S.doc.walls.slice().reverse()) {
      if (!wallOnFloor(w, f)) continue;
      const L2 = (w.x2 - w.x1) ** 2 + (w.y2 - w.y1) ** 2;
      const t = Math.max(0, Math.min(1, ((x - w.x1) * (w.x2 - w.x1) + (y - w.y1) * (w.y2 - w.y1)) / L2));
      if (Math.hypot(x - w.x1 - t * (w.x2 - w.x1), y - w.y1 - t * (w.y2 - w.y1)) <= pad) return w;
    }
    return null;
  }
  // A point for the Build tool: on the grid, pulled to the ends of the other walls and to the limits of the
  // home when close (magnet), and squared with the first point `from` when nearly at a right angle with the home.
  function buildPoint(x, y, e, from, skipId) {
    let px = gridSnap(x, e), py = gridSnap(y, e);
    const free = e && e.altKey, tol = Math.max(0.1, 10 / S.view.s), f = currentFloor();
    const zone = S.doc.zones.find((z) => z.kind !== 'exterior' && f.z >= z.zmin - 0.5 && f.z < z.zmax);
    if (from && !free) {
      // right angles: along the home's own axes (or exactly, with Shift)
      const a = P.rad(zone ? (zone.angle || 0) : 0), c = Math.cos(a), s = Math.sin(a);
      const dx = px - from[0], dy = py - from[1], u = dx * c + dy * s, v = -dx * s + dy * c;
      const near = Math.abs(u) > Math.abs(v) ? Math.abs(v) / (Math.abs(u) || 1) : Math.abs(u) / (Math.abs(v) || 1);
      if (e.shiftKey || near < 0.14) {
        const [uu, vv] = Math.abs(u) > Math.abs(v) ? [u, 0] : [0, v];
        px = from[0] + uu * c - vv * s; py = from[1] + uu * s + vv * c;
      }
    }
    if (S.magnet && !free) {
      let best = tol, hit = null;
      const tryPoint = (qx, qy) => { const d = Math.hypot(qx - x, qy - y); if (d < best) { best = d; hit = [qx, qy]; } };
      for (const w of S.doc.walls) { if (w.id === skipId || !wallOnFloor(w, f)) continue; tryPoint(w.x1, w.y1); tryPoint(w.x2, w.y2); }
      if (zone) {
        const pts = P.corners({ x: zone.x, y: zone.y, hx: zone.hx, hy: zone.hy, a: P.rad(zone.angle || 0) });
        for (const p of pts) tryPoint(p[0], p[1]);
        if (!hit) {
          // the nearest point of the home's limits
          for (let i = 0; i < 4; i++) {
            const a = pts[i], b = pts[(i + 1) % 4], L2 = (b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2;
            const t = Math.max(0, Math.min(1, ((px - a[0]) * (b[0] - a[0]) + (py - a[1]) * (b[1] - a[1])) / L2));
            const qx = a[0] + t * (b[0] - a[0]), qy = a[1] + t * (b[1] - a[1]), d = Math.hypot(qx - px, qy - py);
            if (d < best) { best = d; hit = [qx, qy]; }
          }
        }
      }
      if (hit) { px = hit[0]; py = hit[1]; }
    }
    return [P.r2(px), P.r2(py)];
  }
  const finishColour = (letter) => (FIN.partitions[letter] && FIN.partitions[letter].color) || FINISH[letter] || FINISH.a;
  const finishName = (letter) => Finishes.partitionName(FIN, letter);
  const builtOf = (w) => P.wallBuilt(w, P.roomOf(S.doc));          // the partition as the game would build it
  const FINISH = { a: '#d9d4c7', b: '#cfd8dc', c: '#e7dcc4', d: '#c9d3c0', e: '#d8c9c9', f: '#c7cbe0', g: '#bdb7ad' };
  // The dimensions of the level: outside each side of the home, the free width between the partitions that end there.
  function drawDimensions(f) {
    const s = S.view.s, off = 26 / s;
    ctx.lineWidth = 1; ctx.strokeStyle = C.muted;
    for (const m of E.dimensions(S.doc, f)) {
      const at = (p, k) => [sx(p[0] + m.out[0] * off * k), sy(p[1] + m.out[1] * off * k)], a = at(m.a, 1), b = at(m.b, 1);
      ctx.beginPath(); ctx.moveTo(...a); ctx.lineTo(...b); for (const p of [m.a, m.b]) { ctx.moveTo(...at(p, 0.75)); ctx.lineTo(...at(p, 1.25)); } ctx.stroke();
      if (m.d * s > 26) label(fr(m.d) + (m.d * s > 44 ? ' m' : ''), (a[0] + b[0]) / 2 + m.out[0] * 20, (a[1] + b[1]) / 2 - m.out[1] * 10, C.cream, 11);
    }
  }
  // Partitions that go through each other, or lie one over the other: an orange cross.
  function drawCrossings(f) {
    ctx.strokeStyle = C.orange; ctx.lineWidth = 2;
    for (const c of E.crossings(S.doc.walls.filter((w) => wallOnFloor(w, f)))) { const x = sx(c.x), y = sy(c.y); ctx.beginPath(); ctx.moveTo(x - 6, y - 6); ctx.lineTo(x + 6, y + 6); ctx.moveTo(x + 6, y - 6); ctx.lineTo(x - 6, y + 6); ctx.stroke(); ctx.beginPath(); ctx.arc(x, y, 10, 0, Math.PI * 2); ctx.stroke(); }
  }
  // The ceiling lights the game will hang (js/lighting.js), only in a room of its own: it decides, nothing here moves them.
  function ceilingLamps() { const room = P.roomOf(S.doc); return room && root.VCLBuild ? root.VCLBuild.lamps(room.w, room.d, { finish: S.doc.finish, walls: S.doc.walls, items: S.doc.items }) : []; }
  const LAMP_NAMES = { main: 'light to look at', room: 'soft light', small: 'flat light', spot: 'downlight', plain: 'panel' }, LAMP_SIZE = { main: 0.3, room: 0.24, small: 0.17, spot: 0.09, plain: 0.2 };
  function drawLamps(f) {
    if (S.floor !== 0 || !f) return;
    const s = S.view.s;
    for (const l of ceilingLamps()) {
      const x = sx(l.x), y = sy(l.y), r = Math.max(l.part === 'spot' ? 3 : 5, LAMP_SIZE[l.part] * s), tint = l.glow ? 'rgba(' + l.glow.slice(1).join(',') + ',' : 'rgba(240,246,255,';
      ctx.fillStyle = tint + '.16)'; ctx.beginPath(); ctx.arc(x, y, r * 2.4, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = tint + '.35)'; ctx.strokeStyle = tint + '1)'; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
      if (l.part !== 'spot') { const k = r * 0.7; ctx.beginPath(); ctx.moveTo(x - k, y - k); ctx.lineTo(x + k, y + k); ctx.moveTo(x + k, y - k); ctx.lineTo(x - k, y + k); ctx.stroke(); }
      if (s > 60 && l.part !== 'spot') label(LAMP_NAMES[l.part], x, y + r + 12, C.muted, 10);
    }
  }
  // Where one comes in: an arrow into the home, at the place set by hand or, without one, at the origin of the home.
  function drawEntrance() {
    const e = S.doc.entry || [0, 0], z = S.doc.zones.find((q) => q.kind !== 'exterior'), s = S.view.s;
    if (!z) return;
    const l = Math.hypot(z.x - e[0], z.y - e[1]) || 1, a = P.rad(z.angle || 0), dx = e[0] - z.x, dy = e[1] - z.y, u = dx * Math.cos(a) + dy * Math.sin(a), v = -dx * Math.sin(a) + dy * Math.cos(a);
    // straight in from the side it is on; towards the middle when it stands inside the home
    const [gap, w] = [[z.hx - Math.abs(u), [-Math.sign(u || 1), 0]], [z.hy - Math.abs(v), [0, -Math.sign(v || -1)]]].sort((p, q) => p[0] - q[0])[0];
    const d = gap < 1 ? [w[0] * Math.cos(a) - w[1] * Math.sin(a), w[0] * Math.sin(a) + w[1] * Math.cos(a)] : [(z.x - e[0]) / l, (z.y - e[1]) / l];
    const x = sx(e[0]), y = sy(e[1]), q = [d[0], -d[1]], n = [-q[1], q[0]], set = !!S.doc.entry;
    ctx.fillStyle = C.teal; ctx.strokeStyle = C.teal; ctx.lineWidth = 2; if (!set) ctx.globalAlpha = 0.75;
    ctx.beginPath(); ctx.moveTo(x - q[0] * 24, y - q[1] * 24); ctx.lineTo(x + q[0] * 4, y + q[1] * 4); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(x + q[0] * 13, y + q[1] * 13); ctx.lineTo(x + n[0] * 6 + q[0] * 2, y + n[1] * 6 + q[1] * 2); ctx.lineTo(x - n[0] * 6 + q[0] * 2, y - n[1] * 6 + q[1] * 2); ctx.closePath(); ctx.fill();
    if (set) { ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(x, y, Math.max(9, P.WALK.RADIUS * s), 0, Math.PI * 2); ctx.stroke(); }
    ctx.globalAlpha = 1;
    if (s > 30) label('entrance', x - q[0] * 24 + (Math.abs(q[0]) > 0.5 ? -Math.sign(q[0]) * 28 : 0), y - q[1] * 34, C.teal, 11);
  }
  function drawWalls(f) {
    const s = S.view.s;
    Turning.list = []; Turning.walls = null;
    const key = S.floor + '|' + JSON.stringify(S.doc.names) + S.doc.walls.map((w) => P.wallRow(w).join(',')).join(';');
    if (key !== S.roomsKey) { S.roomsKey = key; S.rooms = P.rooms(S.doc, f); }
    const live = S.drag && S.drag.kind === 'wall' && S.drag.b ? [{ id: -1, x1: S.drag.a[0], y1: S.drag.a[1], x2: S.drag.b[0], y2: S.drag.b[1], z: f.z, style: S.wstyle, openings: [], live: true }] : [];
    for (const w of S.doc.walls.concat(live)) {
      if (!wallOnFloor(w, f)) continue;
      const L = P.wallLength(w);
      if (L < 0.01) continue;
      const ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, picked = S.wsel === w.id;
      const ok = !P.wallCheck(w), inside = P.wallInside(S.doc.zones, w), built = ok ? builtOf(w) : null;
      const t = built ? Math.max(built.thick / 2, 2.5 / s) : P.WALL.THICK / 2;         // a sheet of stone is thin: still a line one can see
      const quad = (a, b) => [[w.x1 + ux * a - uy * t, w.y1 + uy * a + ux * t], [w.x1 + ux * b - uy * t, w.y1 + uy * b + ux * t],
        [w.x1 + ux * b + uy * t, w.y1 + uy * b - ux * t], [w.x1 + ux * a + uy * t, w.y1 + uy * a - ux * t]];
      const runs = built ? built.runs : [[0, L]];
      for (const [a, b] of runs) {
        poly(quad(a, b), w.live ? (ok ? 'rgba(70,225,215,.35)' : 'rgba(255,84,112,.35)') : finishColour(built ? built.style : w.style),
          picked ? C.teal : (!inside ? C.bad : C.wallLine), picked ? 2 : 1, w.live ? [5, 4] : null);
      }
      // an opening at the width it will really have; a doorway keeps its lintel above it: tinted
      for (const o of (built ? built.openings : [])) if (o.width > 0.01) poly(quad(o.at, o.at + o.width), o.head ? finishColour(built.style) + '40' : null, C.muted, 1, [3, 3]);
      if (OPENING_MARKS.length) (w.openings || []).forEach((o, i) => { for (const mark of OPENING_MARKS) mark({ wall: w, opening: o, index: i, built: (built && built.openings[i]) || o, picked, point: (along, aside) => [w.x1 + ux * along - uy * (aside || 0), w.y1 + uy * along + ux * (aside || 0)] }); });
      if (s > 22 || picked || w.live) {
        const mx = w.x1 + ux * L / 2, my = w.y1 + uy * L / 2;
        label(fr(L) + ' m', sx(mx) - uy * 14, sy(my) - ux * 14 + 4, w.live && !ok ? C.bad : (picked || w.live ? C.teal : C.muted), picked || w.live ? 12 : 10, 'center', true);
      }
      if (picked) {
        ctx.fillStyle = C.teal;
        for (const [hx, hy] of [[w.x1, w.y1], [w.x2, w.y2]]) { ctx.beginPath(); ctx.arc(sx(hx), sy(hy), 5.5, 0, Math.PI * 2); ctx.fill(); }
      }
    }
  }
  // What can be set on one opening of a partition. Each part is given { wall, opening, index, set(change) } and returns a
  // list of rows; `set` keeps every field it is not told about. Something more to set on an opening is one more part here,
  // and what it looks like on the plan is one more entry of OPENING_MARKS below.
  const OPENING_PARTS = [
    ({ opening, index, set }) => [numberRow('Opening ' + (index + 1) + ' at', opening.at, 0.05, (v) => set({ at: v }), 'm'), numberRow('Width', opening.width, 0.05, (v) => set({ width: v }), 'm')],
    doorPart,
  ];
  // Drawn over an opening on the plan: fn({ wall, opening (as in the project), index, built (as the game will have it: at,
  // width, head), point(along, aside) -> [x, y] in metres, picked }).
  const OPENING_MARKS = [doorMark];
  // The doors as they are on the plan now, worked out once per drawing with the rules of the game (js/doors.js): list, the
  // inner doors of the level shown [{ wall, index, d }]; front: the front door of a room of our own, or null.
  const Turning = { list: [], walls: null, front: null };
  const doorOf = (wall, index) => Doors.measure(S.doc, wall, index, defOf);
  const roomFront = () => (wayIn().front ? Doors.front(S.doc, defOf) : null);
  // The opening whose door is being chosen: the one clicked, or the only one of the partition.
  const openingPicked = (wall, index) => (S.osel && S.osel.wall === wall.id && (wall.openings || [])[S.osel.index] ? S.osel.index === index : (wall.openings || []).length === 1);
  const showBlocks = (list) => { const items = (list || []).filter((b) => b.item !== undefined).map((b) => b.item), wall = (list || []).find((b) => b.wall !== undefined); S.sel = new Set(items); S.wsel = items.length || !wall ? null : wall.wall; renderInspector(); draw(); };
  // The leaves to choose from, as pictures: the real shape when it was read on this computer (js/thumbs.js), else a drawing.
  function doorTiles(wall, index, d, set) {
    const room = P.roomOf(S.doc), fits = Doors.choices(wall, index, room), Meshes = root.VCLMeshes, rest = P.Doors.MODELS.filter((m) => !fits.some((q) => q.m === m));
    const tile = (m, gap) => {
      const img = el('img', { class: 'door-pic' + (d && d.hinge === 'right' ? ' flip' : ''), alt: '', draggable: 'false', src: root.VCLThumbs.urlOf(Doors.picture(m, d ? d.hinge : 'left')) }), on = !!d && d.model === m.id, size = (m.slides ? m.leaves.map((l) => Math.round(l.w * 100)).filter((v, i, all) => !i || i === all.length - 1).join(' to ') : Math.round(m.w * 100)) + ' × ' + Math.round(m.h * 100) + ' cm';
      if (Meshes && Meshes.has(m.leaf)) thumbs.queue.want(img, m.leaf, { model: m.leaf, entry: { min: [0, -m.half, 0], max: [m.w, m.half, m.h] }, colour: (Doors.LOOK[m.id] || {}).colour });
      return el('button', Object.assign({ type: 'button', class: 'door-tile' + (on ? ' on' : '') + (gap === null ? ' no' : ''), 'data-door': m.id, 'aria-pressed': on ? 'true' : 'false',
        title: m.name + ', ' + size + (gap === null ? ': too large for this opening' : m.slides ? ': slides along the wall' : gap > 0.15 ? ': the wall closes the other ' + fr(gap) + ' m of the opening' : ''), onclick: () => { if (gap !== null) set({ door: Object.assign({ hinge: 'left', swing: 'in', open: false }, d, { model: m.id }) }); } }, gap === null ? { disabled: '' } : {}),
      [img, el('span', { class: 'door-name', text: m.name }), el('span', { class: 'muted', text: size })]);
    };
    return el('div', { class: 'door-tiles', role: 'group', 'aria-label': 'Doors' }, fits.map((q) => tile(q.m, q.gap)).concat(rest.map((m) => tile(m, null))));
  }
  // How far the door opens, and what keeps it from opening further.
  function doorTurns(wall, index, d, set) {
    const said = { in: 'To the left', out: 'To the right' }, told = (v) => (d.slides ? fr(v) + ' m' : Doors.deg(v) + '°'), full = told(d.wide), out = d.sides.map((side) => {
      const short = d.free[side] < d.wide - 1e-6, by = Doors.names(d.by[side], S.doc, defOf), text = told(d.free[side]) + (short ? ' of ' + full : '');
      return el('div', { class: 'audit-line door-turn ' + (!short ? 'ok' : d.free[side] < d.least ? 'bad' : 'warn'), 'data-side': side, title: 'Computed with the rules of the game, from the furniture and the walls as they stand' },
        [el('span', { text: d.sides.length === 2 ? said[side] : d.slides ? 'Slides by' : 'Turns by' }), short ? el('a', { text: text + ', stopped by ' + by.join(' and ') + ' (show)', onclick: () => showBlocks(d.by[side]) }) : el('span', { text })]);
    });
    if (d.usable) return out;
    const best = Doors.ways(S.doc, wall, index, d.door.model, defOf)[0];
    out.push(el('div', { class: 'audit-line bad door-out', text: 'The game leaves this door out and the opening stays free: ' + (d.slides ? 'it has to slide by ' + told(d.least) : 'a leaf has to turn by ' + told(Doors.RULES.LEAST)) + ' for a person to pass.' }));
    out.push(best ? el('button', { type: 'button', class: 'tiny door-fix', text: (d.slides ? 'Let it slide: towards the ' : 'Hang it where it turns: ') + (best.hinge === 'left' ? 'start' : 'end') + (d.slides ? ', on the ' : ' side, ') + (best.swing === 'in' ? (d.slides ? 'left' : 'to the left') : d.slides ? 'right' : 'to the right') + (d.slides ? ' face' : '') + ' (' + told(best.angle) + ')', onclick: () => set({ door: Object.assign({}, d.door, { hinge: best.hinge, swing: best.swing }) }) })
      : el('div', { class: 'hint', text: (d.slides ? 'It slides' : 'It turns') + ' nowhere here: move what stands in the way.' }));
    return out;
  }
  // The inner door of an opening: its model, the side of its hinge, the way it opens, and how far it can.
  function doorPart({ wall, opening, index, set }) {
    const d = opening.door, D = P.Doors, picked = openingPicked(wall, index), seg = (label, all, now, change) => el('div', { class: 'row' }, [el('label', { text: label }), el('div', { class: 'seg', role: 'group' }, all.map(([v, name, title]) => el('button', { type: 'button', class: 'tiny' + (now === v ? ' on' : ''), text: name, title: title || '', onclick: () => set({ door: Object.assign({}, d, change(v)) }) })))]);
    const sel = el('select', { onchange: (e) => set({ door: e.target.value ? Object.assign({ hinge: 'left', swing: 'in', open: false }, d, { model: e.target.value }) : undefined }) },
      [el('option', { value: '', text: 'No door' }), ...D.MODELS.map((m) => el('option', { value: m.id, text: m.name + ' · ' + Math.round(m.w * 100) + ' cm' + (m.seen ? '' : ' (not seen in the game yet)') })), d && !D.model(d.model) ? el('option', { value: d.model, text: d.model + ' (not known here)' }) : null].filter(Boolean));
    sel.value = d ? d.model : '';
    const rows = [el('div', { class: 'row' }, [el('label', { text: 'Door' }), sel]),
      picked ? doorTiles(wall, index, d, set) : el('button', { type: 'button', class: 'tiny door-choose', text: 'Pictures of the doors', onclick: () => { S.osel = { wall: wall.id, index }; renderInspector(); draw(); } })];
    if (!d) return rows;
    const at = D.place(wall, builtOf(wall).openings[index] || opening, d), turns = at.code ? null : doorOf(wall, index), slides = !!(D.model(d.model) || {}).slides;
    return rows.concat(
      at.code ? [] : el('div', { class: 'hint door-size', text: Math.round(at.m.w * 100) + ' cm wide, ' + Math.round(at.m.h * 100) + ' cm high. Handle ' + fr(Doors.HANDLE.up) + ' m up, on the ' + ((d.hinge === 'left') !== slides ? 'end' : 'start') + ' side (the dot on the plan).' + (slides ? ' It slides along the face of the wall.' : '') }),
      slides ? [seg('Goes to', [['left', 'Start side', 'Towards the start of the partition'], ['right', 'End side', 'Towards its end']], d.hinge, (hinge) => ({ hinge })),
        seg('Face', [['in', 'Left', 'The face on the left of the partition, walked from its start to its end'], ['out', 'Right']], d.swing === 'both' ? 'in' : d.swing, (swing) => ({ swing }))] : [seg('Hinge', [['left', 'Start side', 'At the end nearer the start of the partition'], ['right', 'End side', 'At the other end']], d.hinge, (hinge) => ({ hinge })),
      seg('Opens', [['in', 'To the left', 'Towards the left of the partition, walked from its start to its end'], ['out', 'To the right'], ['both', 'Both ways', 'Away from who opens it']], d.swing, (swing) => ({ swing }))],
      seg('At first', [[false, 'Closed', 'Closed when the home is built'], [true, 'Open', 'Open when the home is built']], d.open, (open) => ({ open })),
      el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny', text: slides ? 'Flip the way it goes' : 'Flip the hinge', onclick: () => set({ door: Object.assign({}, d, { hinge: d.hinge === 'left' ? 'right' : 'left' }) }) }), d.swing === 'both' ? null : el('button', { type: 'button', class: 'tiny', text: slides ? 'Flip the face' : 'Flip the way it opens', onclick: () => set({ door: Object.assign({}, d, { swing: d.swing === 'in' ? 'out' : 'in' }) }) }),
        turns && turns.usable ? el('button', { type: 'button', class: 'tiny door-try', text: 'Try it in 3D', title: 'Moves this door in the 3D view. Only to look: how it stands when the home is built is set by "At first".', onclick: () => tryDoors({ wall: wall.id, index }) }) : null]),
      turns ? doorTurns(wall, index, turns, set) : [],
      at.code ? el('div', { class: 'audit-line warn', text: at.code === 'unknown' ? 'This door model is not known here: it is kept as it is.' : 'This door is ' + Math.round(at.m.w * 100) + ' × ' + Math.round(at.m.h * 100) + ' cm, too large for this opening: the game leaves the opening free.' })
        : !slides && at.gap > 0.15 ? el('div', { class: 'hint', text: 'The wall closes the other ' + fr(at.gap) + ' m of this opening.' }) : []);
  }
  // A door on the plan: for each side it opens to, the arc it can go through, then in a warning colour the part something
  // keeps it from (red: the game would leave the door out); the leaf where it stands, its hinge and its handle.
  function drawDoor(d, colour, full) {
    if (d.slides) return drawSlide(d, colour, full);
    const [x, y] = [sx(d.hinge[0]), sy(d.hinge[1])], r = d.m.w * S.view.s, end = (a, far) => { const p = Doors.pointAt(d, a, far === undefined ? d.m.w : far); return [sx(p[0]), sy(p[1])]; };
    const arc = (from, to) => ctx.arc(x, y, r, -Doors.headingAt(d, from), -Doors.headingAt(d, to), (to - from) * d.turn > 0);
    const stopped = d.usable ? C.warn : C.bad, now = d.door.open ? Doors.openAngle(d) : 0;
    for (const side of d.sides) {
      const sign = Doors.SIGN[side], free = sign * d.free[side], short = d.free[side] < d.wide - 1e-6;
      if (full) { ctx.fillStyle = short ? stopped + '22' : 'rgba(70,225,215,.10)'; ctx.beginPath(); ctx.moveTo(x, y); arc(0, free); ctx.closePath(); ctx.fill(); }
      ctx.setLineDash([3, 3]); ctx.lineWidth = 1; ctx.strokeStyle = colour; ctx.beginPath(); arc(0, free); ctx.stroke();
      if (Math.abs(now - free) > 1e-6) { ctx.strokeStyle = short ? stopped : colour; ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(...end(free)); ctx.stroke(); }
      if (!short) continue;
      ctx.strokeStyle = stopped; ctx.lineWidth = 2; ctx.beginPath(); arc(free, sign * d.wide); ctx.stroke();
      if (S.view.s > 36) { const p = end((free + sign * d.wide) / 2, d.m.w + 14 / S.view.s); label(Doors.deg(d.free[side]) + '°', p[0], p[1] + 4, stopped, 11); }
    }
    ctx.setLineDash([]); ctx.lineWidth = 2.5; ctx.strokeStyle = d.usable ? colour : stopped; ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(...end(now)); ctx.stroke();
    ctx.fillStyle = colour; ctx.beginPath(); ctx.arc(x, y, 2.5, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = C.orange; ctx.beginPath(); ctx.arc(...end(now, d.m.w - Doors.HANDLE.edge), Math.max(2, 0.035 * S.view.s), 0, Math.PI * 2); ctx.fill();
  }
  // One that slides: the leaf on its face of the wall, the way it goes, and what keeps it from going all the way.
  function drawSlide(d, colour, full) {
    const side = d.sides[0], free = d.free[side], short = free < d.wide - 1e-6, stopped = d.usable ? C.warn : C.bad, now = d.door.open ? free : 0, at = (a, far) => { const p = Doors.pointAt(d, a, far); return [sx(p[0]), sy(p[1])]; };
    const stroke = (from, to, w, c, dash) => { ctx.setLineDash(dash || []); ctx.lineWidth = w; ctx.strokeStyle = c; ctx.beginPath(); ctx.moveTo(...from); ctx.lineTo(...to); ctx.stroke(); };
    if (full) stroke(at(0, 0), at(free, d.m.w), Math.max(6, 0.12 * S.view.s), 'rgba(70,225,215,.12)');
    stroke(at(0, 0), at(free, d.m.w), 1, colour, [3, 3]);
    if (short) { stroke(at(free, d.m.w), at(d.wide, d.m.w), 2, stopped, [3, 3]); if (S.view.s > 36) { const p = at(d.wide, d.m.w + 14 / S.view.s); label(free.toFixed(2) + ' m', p[0], p[1] + 4, stopped, 11); } }
    stroke(at(now, 0), at(now, d.m.w), 2.5, d.usable ? colour : stopped);
    ctx.fillStyle = C.orange; ctx.beginPath(); ctx.arc(...at(now, Doors.HANDLE.edge), Math.max(2, 0.035 * S.view.s), 0, Math.PI * 2); ctx.fill();
  }
  function doorMark({ wall, opening, index, picked }) {
    if (!opening.door) return;
    const d = Doors.measure(S.doc, wall, index, defOf, Turning.walls || (Turning.walls = Doors.wallBoxes(S.doc)));
    if (!d || d.code) return;
    Turning.list.push({ wall, index, d });
    drawDoor(d, picked ? C.teal : C.cream, picked && openingPicked(wall, index));
  }
  // The front door of a room of our own: the threshold, the floor to keep clear, the spot where one arrives, the arc.
  function drawFront() {
    const d = Turning.front = S.floor === 0 ? roomFront() : null;
    if (!d) return;
    const z = d.zone, busy = d.inZone.length > 0, colour = busy ? C.warn : C.teal, [ax, ay] = [sx(d.arrival[0]), sy(d.arrival[1])];
    poly(P.corners(z), busy ? C.warn + '1f' : 'rgba(70,225,215,.06)', colour, 1, [4, 4]);
    ctx.strokeStyle = C.teal; ctx.lineWidth = 4; ctx.beginPath(); ctx.moveTo(sx(d.threshold[0][0]), sy(d.threshold[0][1])); ctx.lineTo(sx(d.threshold[1][0]), sy(d.threshold[1][1])); ctx.stroke();
    drawDoor(d, C.teal, false);
    ctx.strokeStyle = colour; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(ax, ay, Math.max(4, 0.16 * S.view.s), 0, Math.PI * 2); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(ax - 4, ay + 2); ctx.lineTo(ax, ay - 3); ctx.lineTo(ax + 4, ay + 2); ctx.stroke();       // looking into the room
    if (S.view.s > 45) label('arrival', ax, ay + 0.16 * S.view.s + 13, colour, 10);
  }
  // What is told about the door under the pointer.
  function doorTip(x, y) {
    const e = Doors.under(Turning.list.concat(Turning.front ? [{ d: Turning.front, front: true }] : []), x, y, 4 / S.view.s);
    if (!e) return '';
    const text = Doors.say(e.d, S.doc, defOf);
    return e.front ? text + (e.d.inZone.length ? ' In the arrival zone: ' + Doors.names(e.d.inZone, S.doc, defOf).join(', ') + '.' : '') : text;
  }
  // The ways in of this home (js/entry.js): what it uses, in words.
  function wayIn() {
    const u = unitOf(S.doc.property.id), room = !!P.roomOf(S.doc), f = S.doc.floors[0], z = S.doc.zones.find((q) => q.kind !== 'exterior');
    return Entry.of({ id: S.doc.property.id, room, finished: !!(S.doc.finish && S.doc.finish.walls), atDoor: room && f.z < -0.5 && z.y - z.hy < -0.05, site: !!(S.doc.meta && S.doc.meta.place === 'site'), unit: !!u, seen: !!u && u.building.verified });
  }
  // The checks: the doors the game would leave out or stop half way, and what stands where one comes in.
  function doorLines() {
    const list = Doors.all(S.doc, defOf).filter((e) => !e.d.code), gone = list.filter((e) => !e.d.usable), short = list.filter((e) => e.d.usable && e.d.sides.some((side) => e.d.free[side] < e.d.wide - 1e-6)), out = [];
    const go = (e) => () => { const i = S.doc.floors.findIndex((f) => wallOnFloor(e.wall, f)); S.sel.clear(); S.wsel = e.wall.id; S.osel = { wall: e.wall.id, index: e.index }; if (i >= 0) S.floor = i; renderFloors(); renderInspector(); draw(); };
    const line = (id, name, l, cls) => el('div', { class: 'audit-line ' + cls, id, title: l.map((e) => Doors.say(e.d, S.doc, defOf)).join(' ') }, [el('span', { text: name }), el('a', { text: l.length + ' (show)', onclick: go(l[0]) })]);
    if (gone.length) out.push(line('audit-doors-out', 'Doors left out by the game', gone, 'bad'));
    if (short.length) out.push(line('audit-doors-short', 'Doors that do not open fully', short, 'warn'));
    const f = roomFront();
    if (f) {
      const say = (id, name, by) => out.push(el('div', { class: 'audit-line warn', id }, [el('span', { text: name }), el('a', { text: Doors.names(by, S.doc, defOf).join(', ') + ' (show)', onclick: () => { S.floor = 0; showBlocks(by); } })]));
      if (f.inZone.length) say('audit-arrival', 'In the arrival zone', f.inZone);
      if (f.limited) say('audit-front', 'Front door opens ' + Doors.deg(f.free.in) + '° of ' + Doors.deg(f.wide) + '°', f.by.in);
      if (f.ok) out.push(el('div', { class: 'audit-line ok', id: 'audit-arrival', title: 'Nothing stands between the front door and the spot where one arrives, ' + fr(f.arrival[1], 1) + ' m inside, nor in the arc kept for the door' }, [el('span', { text: 'Arrival' }), el('span', { text: 'clear' })]));
    }
    return out;
  }
  // The doors swung in the 3D view, to look at them; nothing of it is written in the project. at: one of them, or all.
  function tryDoors(at) {
    if (S.mode === '2d') setMode('air');
    if (!view3d || S.mode === '2d') return;
    if (!view3d.doors) return;
    const n = view3d.doors(at ? at.wall + '/' + at.index : null);
    if (!n) toast('No door to try here: put one in an opening of a partition.', true);
  }

  // ---- windows, in the outer walls ----------------------------------------------------------------------------------
  // They are written in the finish of the home (P.Windows, in js/vcl-project.js). S.win: the one picked, by its place in the list.
  const W = P.Windows, NO_WINDOWS = 'Windows go in a home that is one rectangular room of its own: this one is not.';
  const windowsNow = () => W.parse(S.doc.finish.windows).list;
  // The outer walls: their size as the game builds them, and where they are drawn.
  function outer() {
    const room = P.roomOf(S.doc), z = S.doc.zones.find((q) => q.kind !== 'exterior');
    if (!room || !z) return null;
    const skin = z.y - z.hy < -0.05;                                                          // a home at a door: its zone goes a little past its walls
    return skin ? { room, x0: -room.w / 2, x1: room.w / 2, y0: 0, y1: room.d } : { room: { w: z.hx * 2, d: z.hy * 2 }, x0: z.x - z.hx, x1: z.x + z.hx, y0: z.y - z.hy, y1: z.y + z.hy };
  }
  const winPoint = (o, wall, at, inward) => (wall === 'f' ? [at, o.y0 + inward] : wall === 'b' ? [at, o.y1 - inward] : wall === 'l' ? [o.x0 + inward, at] : [o.x1 - inward, at]);
  function pickedWindow() { return S.win !== null && !S.sel.size && S.wsel === null ? windowsNow()[S.win] || null : null; }
  function setWindows(list, quiet) {
    if (!quiet) remember();
    const finish = Object.assign({}, S.doc.finish), text = W.format(list);
    if (text) finish.windows = text; else delete finish.windows;
    S.doc.finish = finish; if (!quiet) changed();
  }
  // The outer wall nearest to a point, and the place along it: { wall, at, far }.
  function wallNear(o, x, y) {
    const far = { f: Math.abs(y - o.y0), b: Math.abs(o.y1 - y), l: Math.abs(x - o.x0), r: Math.abs(o.x1 - x) };
    const wall = Object.keys(far).sort((a, b) => far[a] - far[b])[0];
    return { wall, at: wall === 'f' || wall === 'b' ? x : y, far: far[wall] };
  }
  function hitWindow(x, y) {
    const o = outer();
    if (!o || S.floor !== 0) return -1;
    return windowsNow().findIndex((q) => { const [a, b] = W.ends(q), n = q.wall === 'f' || q.wall === 'b', p = n ? x : y, off = n ? y - (q.wall === 'f' ? o.y0 : o.y1) : x - (q.wall === 'l' ? o.x0 : o.x1); return p >= a && p <= b && Math.abs(off) <= Math.max(0.12, 8 / S.view.s); });
  }
  function pickWindow(i) { S.sel.clear(); S.wsel = null; S.win = i; renderInspector(); draw(); }
  function addWindow(x, y, e) {
    const o = outer(), list = windowsNow();
    if (!o) { toast(NO_WINDOWS, true); return false; }
    if (list.length >= W.MAX) { toast('A home holds at most ' + W.MAX + ' windows.', true); return false; }
    const near = wallNear(o, x, y), k = W.KINDS[S.winKind], row = { wall: near.wall, at: gridSnap(near.at, e || {}), kind: S.winKind, dress: k.dress.includes(S.winDress) ? S.winDress : 'n' };
    if (near.far > Math.max(1, 14 / S.view.s)) { toast('Click on an outer wall of the home.', true); return false; }
    const at = W.nearest(row, list, o.room);
    if (at === null) { toast('There is no room for it on this wall: ' + W.MESSAGES[W.problem(row, list, o.room)] + '.', true); return false; }
    setWindows(list.concat(Object.assign(row, { at }))); pickWindow(list.length);
    return true;
  }
  function changeWindow(change) {
    const list = windowsNow(), i = S.win, o = outer(), now = list[i];
    if (!now || !o) return false;
    const next = Object.assign({}, now, change), others = list.filter((q, k) => k !== i);
    if (!W.KINDS[next.kind].dress.includes(next.dress)) next.dress = 'n';
    const at = W.nearest(next, others, o.room);
    if (at === null || (change.at !== undefined && Math.abs(at - change.at) > 0.005)) { toast('It cannot be there: ' + W.MESSAGES[W.problem(next, others, o.room)] + '.', true); renderInspector(); return false; }
    next.at = at; setWindows(list.map((q, k) => (k === i ? next : q)));
    return true;
  }
  function removeWindow() { const i = S.win; if (!pickedWindow()) return; S.win = null; setWindows(windowsNow().filter((q, k) => k !== i)); }
  function dragWindow(d, x, y, e) {
    const list = windowsNow(), now = list[d.i], o = outer();
    if (!now || !o || (!d.pushed && Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3)) return;
    // it follows the pointer along its wall, and goes to another one when the pointer is clearly nearer to it
    const near = wallNear(o, x, y), own = now.wall === 'f' ? Math.abs(y - o.y0) : now.wall === 'b' ? Math.abs(o.y1 - y) : now.wall === 'l' ? Math.abs(x - o.x0) : Math.abs(o.x1 - x);
    const move = near.wall !== now.wall && near.far + 0.5 < own, wall = move ? near.wall : now.wall, along = wall === 'f' || wall === 'b' ? x : y;
    const want = Object.assign({}, now, { wall, at: gridSnap(move ? along : d.at0 + along - (now.wall === 'f' || now.wall === 'b' ? d.x0 : d.y0), e) }), at = W.nearest(want, list.filter((q, k) => k !== d.i), o.room);
    if (at === null || (at === now.at && wall === now.wall)) return;
    if (!d.pushed) { remember(); d.pushed = true; }
    if (move) { d.at0 = at; d.x0 = x; d.y0 = y; }
    setWindows(list.map((q, k) => (k === d.i ? Object.assign(want, { at }) : q)), true);
    renderInspector(); draw();
  }
  function drawWindows() {
    const o = outer(), list = o && S.floor === 0 ? windowsNow() : [], bad = o ? new Set(W.audit(list, o.room).bad.map((b) => list.indexOf(b.entry))) : null, t = Math.max(0.09, 4 / S.view.s);
    list.forEach((q, i) => {
      const [a, b] = W.ends(q), on = S.win === i && !!pickedWindow(), at = (v, n) => winPoint(o, q.wall, v, n), colour = bad.has(i) ? C.bad : on ? C.teal : '#9fdcff';
      poly([at(a, -t), at(b, -t), at(b, t), at(a, t)], '#180c2c', colour, on ? 2 : 1);                      // the gap in the wall
      ctx.strokeStyle = colour; ctx.lineWidth = 1;
      const line = (p, r) => { ctx.beginPath(); ctx.moveTo(sx(p[0]), sy(p[1])); ctx.lineTo(sx(r[0]), sy(r[1])); ctx.stroke(); };
      for (const n of [-t / 3, t / 3]) line(at(a, n), at(b, n));
      const parts = q.kind === 'b' ? 4 : W.KINDS[q.kind].glass ? W.KINDS[q.kind].width / 3 : 1;
      for (let k = 1; k < parts; k++) { const v = a + (b - a) * k / parts; line(at(v, -t), at(v, t)); }
      if (q.dress !== 'n') { ctx.lineWidth = 3; ctx.strokeStyle = C.orange; const s = q.dress === 'c' ? 0.35 : b - a; line(at(a, t * 1.6), at(a + s, t * 1.6)); if (q.dress === 'c') line(at(b - s, t * 1.6), at(b, t * 1.6)); }
    });
  }
  const winKinds = (now, set) => el('div', { class: 'row' }, [el('label', { text: 'Kind' }), (() => { const s = el('select', { onchange: (e) => set(e.target.value) }, Object.keys(W.KINDS).map((k) => el('option', { value: k, text: W.KINDS[k].name + (W.KINDS[k].glass ? '' : ', ' + fr(W.KINDS[k].width) + ' m') }))); s.value = now; return s; })()]);
  const winDress = (kind, now, set) => el('div', { class: 'row' }, [el('label', { text: 'Dressing' }), (() => { const s = el('select', { onchange: (e) => set(e.target.value) }, W.KINDS[kind].dress.map((k) => el('option', { value: k, text: W.DRESS[k] }))); s.value = W.KINDS[kind].dress.includes(now) ? now : 'n'; return s; })()]);
  const IN_THE_AIR = 'With windows the home is built up in the air above its building, for the real view. Without any it is built as before.';
  // What the inspector shows for the window picked, or for the tool; false when it is neither.
  // What the game does to the walls round the openings, said only when it concerns this home.
  function wallNotes() {
    const good = W.audit(windowsNow(), outer().room).good, painted = W.repainted((S.doc.finish || {}).walls, good), stone = W.piers(good), names = (l) => l.map((w) => W.WALLS[w].toLowerCase()).join(', ');
    return [painted.length ? el('div', { class: 'hint', text: 'Painted white in the game, in place of its stone or wood: ' + names(painted) + '. A wall with openings is always painted.' }) : null,
      stone.length ? el('div', { class: 'hint', text: 'Travertine between two openings, where the painted pieces are too wide (' + names([...new Set(stone.map((s) => s.wall))]) + ').' }) : null];
  }
  function winPresets(o) {
    const now = W.format(windowsNow());
    return el('div', {}, [el('div', { class: 'hint', text: 'Ready-made (takes the place of the windows there are):' }), el('div', { class: 'buttons' }, W.presets(o.room).map((p) => el('button', { type: 'button', class: 'tiny' + (p.windows === now ? ' on' : ''), text: p.name, onclick: () => { if (p.windows === now) return; S.win = null; setWindows(W.parse(p.windows).list); } })))]);
  }
  function renderWindow() {
    const q = pickedWindow(), box = $('inspector'), o = outer();
    if (q && o) {
      const k = W.KINDS[q.kind], [lo, hi] = W.span(q.wall, o.room), why = W.problem(q, windowsNow().filter((r, i) => i !== S.win), o.room);
      fill(box, el('div', { class: 'item-title', text: k.name }), el('div', { class: 'hint', text: W.WALLS[q.wall] + ' · ' + fr(k.width) + ' m wide · ' + (k.head ? 'from ' + fr(k.sill) + ' to ' + fr(k.head) + ' m high' : 'floor to ceiling') }),
        winKinds(q.kind, (kind) => changeWindow({ kind })), winDress(q.kind, q.dress, (dress) => changeWindow({ dress })),
        numberRow(q.wall === 'f' || q.wall === 'b' ? 'From the left' : 'From the entrance side', P.r2(q.at - k.width / 2 - lo), 0.05, (v) => changeWindow({ at: P.r2(lo + v + k.width / 2) }), 'm'),
        numberRow(q.wall === 'f' || q.wall === 'b' ? 'From the right' : 'From the far side', P.r2(hi - q.at - k.width / 2), 0.05, (v) => changeWindow({ at: P.r2(hi - v - k.width / 2) }), 'm'),
        why ? el('div', { class: 'audit-line bad', text: 'The game will leave it out: ' + W.MESSAGES[why] + '.' }) : null,
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny danger', text: 'Delete', onclick: removeWindow })]), el('div', { class: 'hint', text: 'Drag it along its wall, or to another one. ' + IN_THE_AIR }), ...wallNotes());
      return true;
    }
    if (S.tool !== 'window') return false;
    fill(box, el('div', { class: 'item-title', text: 'Windows' }), el('div', { class: 'hint', text: o ? 'Click on an outer wall to put one there.' : NO_WINDOWS }),
      winKinds(S.winKind, (v) => { S.winKind = v; renderInspector(); }), winDress(S.winKind, S.winDress, (v) => { S.winDress = v; }),
      el('div', { class: 'hint', text: 'Up to ' + W.MAX + ' per home. The game keeps them 0.30 m from the corners, 1.2 m from the entrance door and 1.25 m from each other (1.90 m beside a window); glass walls may touch. ' + IN_THE_AIR }), ...(o ? [winPresets(o), ...wallNotes()] : []));
    return true;
  }
  function windowLines() {
    const list = windowsNow(), o = outer(), out = [], line = (name, value, run, title) => el('div', { class: 'audit-line ' + (run ? 'warn' : 'ok'), title: title || '' }, [el('span', { text: name }), run ? el('a', { text: value, onclick: run }) : el('span', { text: value })]);
    if (!list.length) return out;
    if (!o) return [line('Windows', 'not possible here', () => toast(NO_WINDOWS, true))];
    const bad = W.audit(list, o.room).bad, f = S.doc.floors[0], front = [...new Set(W.covered(list, S.doc.items, defOf, o, f.z).map((c) => c.id))], cut = W.split(list, S.doc.walls, o);
    out.push(bad.length ? line('Windows', bad.length + ' of ' + list.length + ' refused (show)', () => { S.floor = 0; pickWindow(list.indexOf(bad[0].entry)); }) : line('Windows', list.length + ' / ' + W.MAX));
    if (front.length) out.push(line('In front of a window', front.length + ' (show)', () => { S.sel = new Set(front); S.wsel = null; renderInspector(); draw(); }, 'Furniture that hides an opening: anything before a bay or glass, a piece over 0.9 m before a window'));
    if (cut.length) out.push(line('Partition ends in a window', cut.length + ' (show)', () => { S.sel.clear(); S.wsel = cut[0].id; renderInspector(); draw(); }));
    return out;
  }

  // ---- the private lift ---------------------------------------------------------------------------------------------
  // Where it opens in this home (doc.lift, P.Lift). Picked on the plan, it takes the place of a window in S.win.
  const PL = P.Lift, LIFT = 'lift', NO_LIFT = 'A Private Lift goes in a home that is one rectangular room of its own: this one is not.', LIFT_PRICE = '$' + PL.PRICE.toLocaleString('en-US');
  const LIFT_TEXT = 'Without one, the lift of the building stops at the lobby and you walk to your front door. With one, it opens in this home. Price: ' + LIFT_PRICE + ', paid once in the game. Until it is paid, the home keeps the lobby. Once yours, you may move it for free, and it stays when the plan has none.';
  const liftNow = () => PL.parse(S.doc.lift), liftPicked = () => S.win === LIFT && !S.sel.size && S.wsel === null && !!liftNow();
  // What stands in its way: [room, windows, partitions, furniture], as P.Lift wants them.
  const liftAmong = (o) => [o.room, S.doc.finish.windows, S.doc.walls.map((w) => ({ x1: w.x1, y1: w.y1 - o.y0, x2: w.x2, y2: w.y2 - o.y0 })), PL.boxes(S.doc, defOf, o.y0)];
  function pickLift() { S.sel.clear(); S.wsel = null; S.win = LIFT; renderInspector(); draw(); }
  function setLift(p, quiet) { if (!quiet) remember(); S.doc.lift = p ? PL.format(p) : null; if (!p && S.win === LIFT) S.win = null; if (!quiet) changed(); }
  // Why it cannot be there, with the names of the furniture to move.
  function liftWhy(p, among) {
    const why = PL.problem(p, ...among), text = PL.MESSAGES[why];
    if (why !== 'furniture') return text;
    const names = [...new Set(PL.inWay(p, among[0], among[3]).map((q) => { const i = S.doc.items.find((one) => one.id === q.id), d = i && defOf(i.model); return d ? d.name : null; }).filter(Boolean))];
    return names.length ? text + ': ' + names.slice(0, 3).join(', ') + (names.length > 3 ? ' and ' + (names.length - 3) + ' more' : '') : text;
  }
  function placeLift(want, exact) {
    const o = outer();
    if (!o) { toast(NO_LIFT, true); return false; }
    const among = liftAmong(o), at = PL.nearest(want, ...among);
    if (at === null || (exact && Math.abs(at - want.at) > 0.005)) { toast((exact ? 'It cannot be there: ' : 'There is no room for it on this wall: ') + liftWhy(want, among) + '.', true); renderInspector(); return false; }
    setLift({ wall: want.wall, at }); return true;
  }
  function addLift(x, y, e) {
    const o = outer(), near = o && wallNear(o, x, y);
    if (near && near.far > Math.max(1, 14 / S.view.s)) { toast('Click on an outer wall of the home.', true); return; }
    const want = { wall: near ? near.wall : 'b', at: near ? gridSnap(near.at, e) : 0 };
    if (!placeLift(want)) {
      // Only furniture is in the way: it is picked, ready to be moved or deleted (a picture on a wall is hard to click).
      const among = o ? liftAmong(o) : null, some = among && PL.problem(want, ...among) === 'furniture' ? PL.inWay(want, among[0], among[3]) : [];
      if (!some.length) return;
      const said = 'In the way: ' + liftWhy(want, among).split(': ').pop() + '. ' + (some.length > 1 ? 'They are' : 'It is') + ' selected: move ' + (some.length > 1 ? 'them' : 'it') + ' or press Delete, then place the lift again.';
      setTool('select'); S.sel.clear(); S.win = null; for (const q of some) S.sel.add(q.id); renderInspector(); draw(); toast(said, true);
      return;
    }
    setTool('select'); pickLift();
  }
  function hitLift(x, y) {
    const o = outer(), p = liftNow();
    if (!o || !p || S.floor !== 0) return false;
    const near = { f: y - o.y0, b: o.y1 - y, l: x - o.x0, r: o.x1 - x }[p.wall], along = p.wall === 'f' || p.wall === 'b' ? x : y;
    return Math.abs(along - p.at) <= PL.HALF && near >= -Math.max(0.12, 8 / S.view.s) && near <= Math.max(0.3, 8 / S.view.s);
  }
  function dragLift(d, x, y, e) {
    const o = outer(), now = liftNow();
    if (!o || !now || (!d.pushed && Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3)) return;
    const near = wallNear(o, x, y), want = { wall: near.wall, at: gridSnap(near.at, e) }, at = PL.nearest(want, ...liftAmong(o));
    if (at === null || (at === now.at && want.wall === now.wall)) return;
    if (!d.pushed) { remember(); d.pushed = true; }
    setLift({ wall: want.wall, at }, true); renderInspector(); draw();
  }
  function drawLift() {
    const o = outer(), p = o && S.floor === 0 ? liftNow() : null;
    if (!p) return;
    const on = liftPicked(), colour = PL.problem(p, ...liftAmong(o)) ? C.bad : on ? C.teal : C.orange, at = (v, n) => winPoint(o, p.wall, p.at + v, n), t = Math.max(0.09, 4 / S.view.s);
    const line = (a, b) => { ctx.beginPath(); ctx.moveTo(sx(a[0]), sy(a[1])); ctx.lineTo(sx(b[0]), sy(b[1])); ctx.stroke(); };
    poly([at(-PL.HALF, -t), at(PL.HALF, -t), at(PL.HALF, t), at(-PL.HALF, t)], '#180c2c', colour, on ? 2 : 1);
    ctx.strokeStyle = colour; ctx.lineWidth = 1; line(at(0, -t), at(0, t));
    ctx.setLineDash([4, 4]); line(at(-PL.HALF, t), at(-PL.HALF, PL.CLEAR)); line(at(-PL.HALF, PL.CLEAR), at(PL.HALF, PL.CLEAR)); line(at(PL.HALF, PL.CLEAR), at(PL.HALF, t)); ctx.setLineDash([]);
    const m = at(0, PL.CLEAR / 2); if (S.view.s > 25) label('Private lift', sx(m[0]), sy(m[1]), colour, 11);
  }
  function renderLift() {
    const p = liftPicked() ? liftNow() : null, o = outer(), box = $('inspector');
    if (p && o) {
      const why = PL.problem(p, ...liftAmong(o)), [lo, hi] = W.span(p.wall, o.room), flat = p.wall === 'f' || p.wall === 'b';
      fill(box, el('div', { class: 'item-title', text: 'Private Lift' }), el('div', { class: 'hint', text: W.WALLS[p.wall] + ' · ' + LIFT_PRICE + ', paid in the game' }),
        numberRow(flat ? 'From the left' : 'From the entrance side', P.r2(p.at - PL.HALF - lo), 0.05, (v) => placeLift({ wall: p.wall, at: P.r2(lo + v + PL.HALF) }, true), 'm'),
        numberRow(flat ? 'From the right' : 'From the far side', P.r2(hi - p.at - PL.HALF), 0.05, (v) => placeLift({ wall: p.wall, at: P.r2(hi - v - PL.HALF) }, true), 'm'),
        why ? el('div', { class: 'audit-line bad', text: 'The game will refuse it: ' + liftWhy(p, liftAmong(o)) + '.' }) : null,
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny danger', text: 'Delete', onclick: () => setLift(null) })]), el('div', { class: 'hint', text: 'Drag it along its wall, or to another one. ' + LIFT_TEXT }));
      return true;
    }
    if (S.tool !== 'lift') return false;
    fill(box, el('div', { class: 'item-title', text: 'Private Lift' }), el('div', { class: 'hint', text: o ? 'Click on an outer wall: it will open there.' : NO_LIFT }), el('div', { class: 'hint', text: LIFT_TEXT }));
    return true;
  }
  // Its rows in the panel of the home.
  function liftRows() {
    const p = liftNow();
    if (!p && !outer()) return [];
    return [el('div', { class: 'row' }, [el('label', { text: 'Private Lift' }), el('span', { class: 'muted', text: p ? W.WALLS[p.wall].toLowerCase() + ', ' + LIFT_PRICE + ' in the game' : 'none: by the lobby' })]),
      el('div', { class: 'buttons' }, [
        p ? el('button', { type: 'button', class: 'tiny', text: 'Show the lift', onclick: () => { if (S.mode !== '2d') setMode('2d'); S.floor = 0; pickLift(); } })
          : el('button', { type: 'button', class: 'tiny' + (S.tool === 'lift' ? ' accent' : ''), text: S.tool === 'lift' ? 'Click on an outer wall…' : 'Place a Private Lift', title: LIFT_TEXT, onclick: () => { if (S.tool === 'lift') return setTool('select'); if (S.mode !== '2d') setMode('2d'); setTool('lift'); } }),
        p ? el('button', { type: 'button', class: 'tiny', text: 'Remove the lift', onclick: () => setLift(null) }) : null])];
  }
  function liftLine() {
    const p = liftNow(), o = outer(), why = p ? (o ? PL.problem(p, ...liftAmong(o)) : 'unreadable') : null;
    if (!p) return null;
    return el('div', { class: 'audit-line ' + (why ? 'bad' : 'ok'), title: why ? (o ? 'The game will refuse it: ' + liftWhy(p, liftAmong(o)) + '.' : NO_LIFT) : LIFT_TEXT }, [el('span', { text: 'Private Lift' }),
      why ? el('a', { text: (o ? 'refused' : 'not possible here') + ' (show)', onclick: () => { if (!o) return toast(NO_LIFT, true); S.floor = 0; pickLift(); } }) : el('span', { text: LIFT_PRICE })]);
  }

  function renderWallInspector(w) {
    const box = $('inspector'), L = P.wallLength(w), room = P.roomOf(S.doc), panels = P.wallPanels(w, room), built = P.wallBuilt(w, room);
    const angle = P.angle360(Math.atan2(w.y2 - w.y1, w.x2 - w.x1) * 180 / Math.PI);
    const ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
    const unseen = panels.some((p) => !p.seen);
    // each opening: what OPENING_PARTS gives for it, then the button that takes it away
    const change = (i, v) => setWall(w.id, { openings: w.openings.map((p, k) => (k === i ? E.opening(p, v) : p)) });
    const openings = (w.openings || []).map((o, i) => el('div', { class: 'opening' }, [].concat(...OPENING_PARTS.map((part) => part({ wall: w, opening: o, index: i, set: (v) => change(i, v) })),
      el('button', { class: 'tiny', text: 'Remove this opening', onclick: () => setWall(w.id, { openings: w.openings.filter((p, k) => k !== i) }) }))));
    const place = E.wallPlace(S.doc, currentFloor(), w, built.thick), sides = place && place.across === 'x' ? ['Free on the left', 'Free on the right'] : ['Free on the entrance side', 'Free on the far side'];
    const crossed = E.crossings(S.doc.walls).filter((c) => c.a === w.id || c.b === w.id);
    fill(box,
      el('div', { class: 'item-title', text: 'Partition' }),
      el('div', { class: 'hint', text: panels.length + ' ' + (built.finished ? 'piece' : 'panel') + (panels.length === 1 ? '' : 's') + ' · ' + fr(built.height, built.finished ? 2 : 1) + ' m high, ' + fr(built.thick) + ' m thick (fixed: the game cannot resize a ' + (built.finished ? 'piece' : 'panel') + ')' }),
      el('div', {}, [
        numberRow('Length', P.r2(L), 0.05, (v) => { if (v > 0) setWall(w.id, E.stretch(w, v, S.anchor)); }, 'm'),
        el('div', { class: 'row' }, [el('label', { text: 'Length keeps' }), el('div', { class: 'seg', role: 'group' }, [['start', 'Start'], ['middle', 'Middle'], ['end', 'End']].map(([k, name]) =>
          el('button', { type: 'button', class: 'tiny' + (S.anchor === k ? ' on' : ''), text: name, title: 'The point that stays in place when the length is typed', onclick: () => { S.anchor = k; renderInspector(); } })))]),
        place ? numberRow(sides[0], place.before, 0.05, (v) => setWall(w.id, E.wallTo(S.doc, currentFloor(), w, v, built.thick)), 'm') : null,
        place ? numberRow(sides[1], place.after, 0.05, (v) => setWall(w.id, E.wallTo(S.doc, currentFloor(), w, P.r2(place.before + place.after - v), built.thick)), 'm') : null,
        numberRow('Direction', angle, 15, (v) => { const a = P.rad(v); setWall(w.id, { x2: w.x1 + Math.cos(a) * L, y2: w.y1 + Math.sin(a) * L }); }, '°'),
        numberRow('Start x', w.x1, S.step, (v) => setWall(w.id, { x1: v }), 'm'), numberRow('Start y', w.y1, S.step, (v) => setWall(w.id, { y1: v }), 'm'),
        numberRow('End x', w.x2, S.step, (v) => setWall(w.id, { x2: v }), 'm'), numberRow('End y', w.y2, S.step, (v) => setWall(w.id, { y2: v }), 'm')]),
      el('div', { class: 'row' }, [el('label', {}, [el('span', { class: 'dot big', style: 'background:' + finishColour(w.style) }), 'Finish']), (() => {
        const sel = el('select', { onchange: (e) => setWall(w.id, { style: e.target.value }) },
          Finishes.partitionGroups(FIN).map((g) => el('optgroup', { label: g.name }, g.styles.map((c) => el('option', { value: c.letter, text: c.name })))));
        sel.value = w.style;
        return sel;
      })()]),
      built.style !== w.style ? el('div', { class: 'hint', text: 'The painted pieces do not fit here (too little room beside an opening or a free end, or an opening over 1.5 m): the game will use "' + finishName(built.style) + '" instead.' }) : null,
      ...openings,
      ...built.openings.map((o, i) => (o.head ? el('div', { class: 'hint', text: 'Opening ' + (i + 1) + ' will be a doorway ' + fr(o.width) + ' m wide and ' + fr(o.head) + ' m high, part of the painted piece, whatever the width asked.' })
        : Math.abs(o.width - o.asked) > 0.01 ? el('div', { class: 'hint', text: 'Opening ' + (i + 1) + ' will be ' + fr(o.width) + ' m wide: the pieces beside it are longer than their stretch of wall.' }) : null)),
      el('div', { class: 'buttons' }, [
        el('button', { class: 'tiny', text: 'Add an opening', title: built.style === 'h' ? 'A doorway in the middle' : 'A full-height gap, 1.2 m wide, in the middle', onclick: () => {
          const width = 1.2, at = P.r2((L - width) / 2);
          setWall(w.id, { openings: (w.openings || []).concat([{ at, width }]) });
        } }),
        el('button', { class: 'tiny', text: 'Quarter turn', onclick: () => {
          const mx = (w.x1 + w.x2) / 2, my = (w.y1 + w.y2) / 2;
          setWall(w.id, { x1: mx + (w.y1 - my), y1: my - (w.x1 - mx), x2: mx + (w.y2 - my), y2: my - (w.x2 - mx) });
        } }),
        el('button', { class: 'tiny', text: 'Duplicate', onclick: () => addWall(Object.assign({}, w, { x1: w.x1 - uy * 1, y1: w.y1 + ux * 1, x2: w.x2 - uy * 1, y2: w.y2 + ux * 1 })) }),
        el('button', { class: 'tiny', text: 'Delete', onclick: () => removeWall(w.id) })]),
      crossed.length ? el('div', { class: 'audit-line warn', text: crossed.some((c) => c.kind === 'overlap') ? 'This partition lies over another one: one of the two is not needed.' : 'This partition goes through another one: stop it there, or make two of it.' }) : null,
      !P.wallInside(S.doc.zones, w) ? el('div', { class: 'audit-line bad', text: 'An end of this partition is outside the home: the game will ignore it.' }) : null,
      unseen ? el('div', { class: 'hint', text: 'Stretches shorter than 3 m use the 1.5 m panel, which has not been seen in the game yet (finish A is shown as B on it).' }) : null,
      el('div', { class: 'hint', text: 'Drag the partition to move it, an end to stretch or turn it, an opening to slide it. ' + (built.style === 'h' ? 'Its openings are real doorways.' : 'Openings are full-height gaps.') }));
  }

  function addItems(list, select) {
    if (S.doc.villa) { toast('A villa takes the parts of its own list, on the left.', true); return []; }
    if (S.doc.items.length + list.length > (Garage.on() ? P.MAX_ITEMS : P.roomFor(S.doc))) { toast(P.fullText(S.doc.items.length), true); return []; }
    remember();
    const made = list.map((i) => Object.assign({ id: 0, model: i.model, x: P.r2(i.x), y: P.r2(i.y), z: P.r2(i.z), angle: P.angle360(i.angle || 0), flags: i.flags || 0 }, i.second ? { second: true } : {}, i.more ? { more: clone(i.more) } : {}));
    // on the very spot of the same pieces (a set placed twice), the lot goes aside together; the game would leave it out
    const onSpot = () => P.twins(S.doc.items.concat(made)).filter((t) => made.includes(t.item) && !made.includes(t.by)).length;
    if (onSpot()) {
      const from = made.map((m) => [m.x, m.y]), put = (dx, dy) => made.forEach((m, i) => { m.x = P.r2(from[i][0] + dx); m.y = P.r2(from[i][1] + dy); });
      const ways = [].concat(...[1, 2, 3, 4].map((n) => [[n, 0], [-n, 0], [0, n], [0, -n]]));
      if (!ways.some(([a, b]) => { put(a * P.ASIDE, b * P.ASIDE); return !onSpot() && made.every((m) => P.centreInside(S.doc.zones, m, defOf(m.model))); })) put(0, 0);
    }
    for (const m of made) { m.id = freshId(); S.doc.items.push(m); }
    const inner = P.twins(made);                                             // and two of them on one spot
    if (inner.length) { const moves = P.apart({ zones: S.doc.zones, items: made }, defOf); for (const m of made) if (moves[m.id]) Object.assign(m, moves[m.id]); }
    if (select) { S.sel = new Set(made.map((m) => m.id)); }
    changed();
    return made;
  }
  function removeSelected() {
    if (!S.sel.size) return;
    const gone = new Set(movable().map((i) => i.id)), kept = S.sel.size - gone.size;
    if (!gone.size) return toast(LOCKED, true);
    remember();
    S.doc.items = S.doc.items.filter((i) => !gone.has(i.id));
    S.sel.clear(); changed();
    if (kept) toast(plural(kept, 'locked piece') + ' not deleted.');
  }
  // Marks (locked, secondary) go through here too, and are the only thing a locked piece accepts.
  function applyChanges(map) {
    const free = {}; let stopped = 0;
    for (const id of Object.keys(map)) { const it = S.doc.items.find((i) => String(i.id) === id); if (it && it.locked && Object.keys(map[id]).some((k) => k !== 'locked' && k !== 'second')) stopped++; else free[id] = map[id]; }
    if (stopped) toast(stopped === 1 ? LOCKED : stopped + ' locked pieces stay as they are.', true);
    map = free;
    if (!Object.keys(map).length) return;
    remember();
    for (const it of S.doc.items) { const c = map[it.id]; if (c) Object.assign(it, c); }
    changed();
  }
  // Copies of `list`, shifted; the groups wholly inside the list are copied as groups too.
  function cloneItems(list, dx, dy) {
    if (!list.length) return [];
    const made = addItems(list.map((i) => Object.assign({}, i, { x: i.x + dx, y: i.y + dy })), true);
    if (!made.length) return made;
    const twin = new Map(list.map((it, i) => [it.id, made[i].id]));
    const copies = S.groups.filter((g) => g.every((id) => twin.has(id))).map((g) => g.map((id) => twin.get(id)));
    if (copies.length) { S.groups = S.groups.concat(copies); changed(); }
    return made;
  }
  function duplicateSelected() { S.again = [0.5, -0.5]; cloneItems(selected(), 0.5, -0.5); }
  // A copy right beside the selection, edge to edge along the home (Ctrl+arrow); the same step once more (Ctrl+Shift+D).
  function duplicateBeside(way) { const list = selected(); if (!list.length) return; S.again = E.beside(list, defOf, way, homeAngle()); cloneItems(list, S.again[0], S.again[1]); }
  function duplicateAgain() { const list = selected(); if (list.length) { const d = S.again || [0.5, -0.5]; cloneItems(list, d[0], d[1]); } }
  function mark(key, on, said) {
    const list = selected();
    if (!list.length) return toast('Select a piece first.', true);
    const next = on === undefined ? !list.every((i) => i[key]) : on, map = {};
    for (const it of list) if (!!it[key] !== next) map[it.id] = { [key]: next };
    applyChanges(map);
    if (said) toast(said(list.length, next));
  }
  const lock = (on) => mark('locked', on, (n, now) => (n === 1 ? 'Piece ' : n + ' pieces ') + (now ? 'locked: K unlocks.' : 'unlocked.'));
  function hideSelected() {
    if (!S.sel.size) return toast('Select what to hide first.', true);
    for (const id of S.sel) S.hidden.add(id);
    S.sel.clear(); sight();
  }
  function hideOthers() { const f = currentFloor(); for (const it of S.doc.items) if (!S.sel.has(it.id) && onFloor(it, f)) S.hidden.add(it.id); sight(); }
  function showAll() { S.hidden.clear(); sight(); }
  function sight() { renderHidden(); renderInspector(); draw(); if (view3d && view3d.active()) view3d.refresh(); }
  function renderHidden() {
    const n = S.doc.items.filter((i) => isHidden(i.id)).length, box = $('hidden-note');
    box.hidden = !n;
    fill(box, el('span', { text: plural(n, 'piece') + ' hidden, still in the project' }), el('button', { type: 'button', class: 'tiny', text: 'Show all', title: 'Shift+H', onclick: showAll }));
  }
  function mirrorSelected(side) { const list = selected(); if (list.length) applyChanges(E.mirror(list, defOf, side, homeAngle())); }
  function spreadSelected(side) {
    const r = E.spread(selected(), defOf, side, homeAngle());
    if (!r) return toast('Select at least three items.', true);
    applyChanges(r.changes); toast(r.gap < 0 ? 'There is not enough room: the pieces overlap by ' + fr(-r.gap) + ' m.' : 'The same ' + fr(r.gap) + ' m between them.', r.gap < 0);
  }
  // Rows and columns of the selection, with a chosen space between them.
  function askArray() {
    const list = selected();
    if (!list.length) return;
    const field = (name, value, min, max, step) => { const n = el('input', { type: 'number', value, min, max, step, title: name }); n.value = value; n.addEventListener('keydown', (e) => e.stopPropagation()); return [el('label', { text: name }), n]; };
    const c = field('Columns', '3', '1', '30', '1'), r = field('Rows', '1', '1', '30', '1'), gx = field('Space between columns (m)', '0', '0', '20', '0.05'), gy = field('Space between rows (m)', '0', '0', '20', '0.05');
    const val = (f, most, d) => { const v = parseFloat(String(f[1].value).replace(',', '.')); return Number.isFinite(v) ? Math.max(0, Math.min(most, v)) : d; };
    dialog([el('h3', { text: 'Rows and columns' }), el('div', { class: 'hint', text: 'Copies of the selection to the right and to the front, along the walls of the home. The selection is the first one.' }), ...[c, r, gx, gy].map((f) => el('div', { class: 'row two' }, f))],
      [{ label: 'Cancel' }, { label: 'Make the copies', cls: 'accent', run: () => {
        const at = E.array(list, defOf, { columns: Math.round(val(c, 30, 1)), rows: Math.round(val(r, 30, 1)), gapX: val(gx, 20, 0), gapY: val(gy, 20, 0), angle: homeAngle() });
        const made = addItems([].concat(...at.map((d) => list.map((i) => Object.assign({}, i, { x: i.x + d[0], y: i.y + d[1] })))), true);
        if (made.length) toast(plural(made.length, 'copy').replace('copys', 'copies') + ' made.');
      } }]);
  }
  // An angle typed with the keyboard (A): "37.5" to have it, "+10" to turn by it. Several pieces turn as one.
  function askAngle() {
    const list = movable(), box = $('angle-box'), input = $('angle-input');
    if (!list.length) return S.sel.size ? toast(LOCKED, true) : undefined;
    box.hidden = false; input.value = list.length === 1 ? fr(list[0].angle, 1) : '+'; input.focus(); if (input.select && list.length === 1) input.select();
  }
  function typeAngle(text) {
    const list = movable(), one = list.length === 1, now = one ? list[0].angle : 0, to = E.angleTyped(text, now);
    if (to === null) { toast('Type an angle, such as 37.5, or +10 to turn by 10°.', true); return false; }
    applyMoves(G.turn(list, G.bodyOf(list, defOf).pivot, G.turnBetween(now, to))); $('angle-box').hidden = true;
    return true;
  }
  // Copy and paste, also from one project to another and from one page of the Studio to another: the copy is kept in the
  // browser with its groups. In the same plan it is pasted beside; elsewhere in the middle of the view, on the level shown.
  function copySelected() {
    const list = selected();
    if (!list.length) return;
    S.clipboard = list.map((i) => Object.assign({}, i));
    const f = currentFloor(), inside = S.groups.filter((g) => g.every((id) => S.sel.has(id)));
    store.set(KEY.clipboard, { comp: P.makeComposition('Copy', list), up: P.r2(Math.min(...list.map((i) => i.z)) - f.z), second: list.map((i) => !!i.second), angle: homeAngle(), groups: P.Groups.toIndexes(inside, list) });
    toast(plural(list.length, 'item') + ' copied: Ctrl+V pastes, here or in another project.');
  }
  function pasteCopied() {
    // still on the plan: pasted like a duplicate (groups kept)
    if (S.clipboard && S.clipboard.length && S.clipboard.every((c) => S.doc.items.some((i) => i.id === c.id))) return cloneItems(S.clipboard, 0.5, -0.5);
    const c = store.get(KEY.clipboard, null);
    if (!c || !P.checkComposition(c.comp)) return;
    const items = P.placeComposition(c.comp, S.view.cx, S.view.cy, currentFloor().z + (Number.isFinite(c.up) ? c.up : 0), homeAngle() - (c.angle || 0));
    const made = addItems(items.map((i, k) => Object.assign(i, c.second && c.second[k] ? { second: true } : {})), true);
    const groups = P.Groups.fromIndexes(c.groups, made);
    if (groups.length) { S.groups = S.groups.concat(groups); changed(); }
    if (made.length) toast(plural(made.length, 'item') + ' pasted in the middle of the view.');
    return made;
  }
  function groupSelected() {
    if (S.sel.size < 2) return toast('Select at least two items to group them.', true);
    remember();
    S.groups = P.Groups.make(S.groups, [...S.sel]);
    changed();
    toast(S.sel.size + ' items grouped: click one to select them all (Ctrl+click: one item only).');
  }
  function ungroupSelected() {
    if (!S.groups.some((g) => g.some((id) => S.sel.has(id)))) return;
    remember();
    S.groups = P.Groups.split(S.groups, [...S.sel]);
    changed();
  }
  // Is the selection exactly one group?
  function wholeGroup() { const g = S.groups.find((q) => q.some((id) => S.sel.has(id))); return !!g && g.length === S.sel.size && g.every((id) => S.sel.has(id)); }

  // ---- view ------------------------------------------------------------------------------------------
  function resize() {
    const r = canvas.parentElement.getBoundingClientRect(), dpr = root.devicePixelRatio || 1;
    canvas.width = Math.max(1, Math.round(r.width * dpr)); canvas.height = Math.max(1, Math.round(r.height * dpr));
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    canvas._w = r.width; canvas._h = r.height;
    draw();
    if (view3d) view3d.resize();
  }
  const sx = (x) => canvas._w / 2 + (x - S.view.cx) * S.view.s;
  const sy = (y) => canvas._h / 2 - (y - S.view.cy) * S.view.s;
  const wx = (px) => S.view.cx + (px - canvas._w / 2) / S.view.s;
  const wy = (py) => S.view.cy - (py - canvas._h / 2) / S.view.s;
  function fit() {
    const pts = [];
    for (const z of S.doc.zones) pts.push(...P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) }));
    if (S.doc.parking) pts.push(...Garage.extent());
    if (!pts.length) pts.push([-4, 0], [4, 6]);
    const xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]);
    const w = Math.max(...xs) - Math.min(...xs), h = Math.max(...ys) - Math.min(...ys);
    // the room taken by what stands around the home: the bar of options above it, and the dimensions on its sides
    const W = canvas._w || 900, H = canvas._h || 600, bar = $('options').getBoundingClientRect(), under = bar.height > 0 && bar.height < H / 4 ? bar.height + 10 : 0;
    const m = S.planDims ? { left: 126 * textScale, right: 74 * textScale, top: under + 66, bottom: 62 } : { left: 64 * textScale, right: 40, top: under + 30, bottom: 44 };
    const s = Math.max(8, Math.min(400, Math.min((W - m.left - m.right) / Math.max(w, 1), (H - m.top - m.bottom) / Math.max(h, 1))));
    S.view.s = s;
    S.view.cx = (Math.max(...xs) + Math.min(...xs)) / 2 - (m.left - m.right) / 2 / s; S.view.cy = (Math.max(...ys) + Math.min(...ys)) / 2 + (m.top - m.bottom) / 2 / s;
  }

  function poly(points, fill, stroke, width, dash) {
    ctx.beginPath();
    points.forEach(([x, y], i) => { if (i) ctx.lineTo(sx(x), sy(y)); else ctx.moveTo(sx(x), sy(y)); });
    ctx.closePath();
    if (fill) { ctx.fillStyle = fill; ctx.fill(); }
    if (stroke) { ctx.setLineDash(dash || []); ctx.lineWidth = width || 1; ctx.strokeStyle = stroke; ctx.stroke(); ctx.setLineDash([]); }
  }
  let textScale = 1, comfort = null, welcome = null;                       // the text of the plan follows the text of the page
  // `halo`: a dark edge round the letters, for a text written over the furniture
  function label(text, x, y, colour, size, align, halo) {
    ctx.font = Math.round((size || 11) * textScale * 10) / 10 + 'px "Segoe UI", system-ui, sans-serif';
    ctx.fillStyle = colour || C.muted; ctx.textAlign = align || 'center'; ctx.textBaseline = 'middle';
    if (halo) { ctx.lineJoin = 'round'; ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(18,9,36,.85)'; ctx.strokeText(text, x, y); }
    ctx.fillText(text, x, y);
  }
  function textWidth(text, size) {
    ctx.font = Math.round(size * textScale * 10) / 10 + 'px "Segoe UI", system-ui, sans-serif';
    const m = ctx.measureText ? ctx.measureText(text) : null;
    return m && Number.isFinite(m.width) ? m.width : text.length * size * 0.55 * textScale;
  }
  const nameSize = () => Math.round(Math.max(10, Math.min(13, S.view.s / 10)) * 2) / 2;        // larger names when the plan is seen from near
  // A name in the room there is on the plan: over two lines when it is long, cut with dots when even that is too much.
  function nameLines(text, wide) {
    const fits = (t) => { const m = ctx.measureText ? ctx.measureText(t) : null; return !m || !Number.isFinite(m.width) || m.width <= wide; };
    ctx.font = nameSize() * textScale + 'px "Segoe UI", system-ui, sans-serif';
    if (fits(text)) return [text];
    const words = text.split(' ');
    for (let i = words.length - 1; i > 0; i--) if (fits(words.slice(0, i).join(' '))) {
      const rest = words.slice(i).join(' ');
      return fits(rest) ? [words.slice(0, i).join(' '), rest] : [words.slice(0, i).join(' ')];           // whole words only: "Table", never "Table cons…"
    }
    return [];
  }

  function draw() {
    if (!S.doc || !canvas._w) return;
    const W = canvas._w, H = canvas._h, s = S.view.s;
    ctx.clearRect(0, 0, W, H);
    // grid: the chosen step when it can be read at this zoom, else the next coarser one; metres and 5 m stronger
    const minor = [S.step, 0.25, 0.5, 1, 5, 10, 50].find((m) => m >= S.step - 1e-9 && m * s >= 9) || 50;
    const whole = (v, n) => Math.abs(v / n - Math.round(v / n)) < 1e-6, every = Math.max(5, minor);
    ctx.lineWidth = 1;
    for (let i = Math.floor(wx(0) / minor), n = Math.ceil(wx(W) / minor); i <= n; i++) {
      const x = i * minor, strong = whole(x, every);
      if (S.showGrid) {
        ctx.strokeStyle = strong ? C.grid[0] : (whole(x, 1) ? C.grid[1] : C.grid[2]);
        ctx.beginPath(); ctx.moveTo(Math.round(sx(x)) + 0.5, 0); ctx.lineTo(Math.round(sx(x)) + 0.5, H); ctx.stroke();
      }
      if (strong && sx(x) > 30) label(Math.round(x) + ' m', sx(x) + 3, H - 10, C.gridText, 10, 'left');
    }
    for (let i = Math.floor(wy(H) / minor), n = Math.ceil(wy(0) / minor); i <= n; i++) {
      const y = i * minor, strong = whole(y, every);
      if (S.showGrid) {
        ctx.strokeStyle = strong ? C.grid[0] : (whole(y, 1) ? C.grid[1] : C.grid[2]);
        ctx.beginPath(); ctx.moveTo(0, Math.round(sy(y)) + 0.5); ctx.lineTo(W, Math.round(sy(y)) + 0.5); ctx.stroke();
      }
      if (strong && sy(y) > 20 && sy(y) < H - 12) label(Math.round(y) + ' m', 6, sy(y) - 8, C.gridText, 10, 'left');
    }
    const f = currentFloor();
    // zones: the limits of the home, in the colour of the floor chosen
    const floorTint = Finishes.look(FIN, S.doc.finish).floor;
    for (const z of S.doc.zones) {
      const pts = P.corners({ x: z.x, y: z.y, hx: z.hx, hy: z.hy, a: P.rad(z.angle || 0) });
      const here = f.z >= z.zmin - 0.5 && f.z < z.zmax;
      if (z.kind === 'exterior') poly(pts, here ? 'rgba(90,214,122,.07)' : null, C.garden, 1.5, [6, 4]);
      else poly(pts, here ? (floorTint ? floorTint + '4d' : 'rgba(70,225,215,.05)') : null, here ? C.teal : C.tealDim, here ? 2 : 1);
      if (here && s > 18) {
        const [a, b, c] = pts, away = S.planDims ? 44 : 0;            // beyond the dimensions of the partitions
        label(fr(z.hx * 2) + ' m', (sx(a[0]) + sx(b[0])) / 2, (sy(a[1]) + sy(b[1])) / 2 - 10 - away, C.teal, 11);
        label(fr(z.hy * 2) + ' m', (sx(b[0]) + sx(c[0])) / 2 - 10 - away * 1.5 * textScale, (sy(b[1]) + sy(c[1])) / 2, C.teal, 11, 'right');
      }
    }
    drawWalls(f);
    // origin of the home's frame (the entrance side)
    ctx.strokeStyle = C.pink; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(sx(0) - 7, sy(0)); ctx.lineTo(sx(0) + 7, sy(0)); ctx.moveTo(sx(0), sy(0) - 7); ctx.lineTo(sx(0), sy(0) + 7); ctx.stroke();
    if (s > 30 && S.doc.entry && Math.hypot(S.doc.entry[0], S.doc.entry[1]) * s > 40) label('0, 0', sx(0) + 12, sy(0) - 9, C.pink, 10, 'left');       // where X and Y are counted from
    if (Garage.on()) Garage.draw(); else { drawWindows(); drawLift(); drawFront(); drawEntrance(); }
    // the game's own objects seen in the home: grey, not selectable (size unknown: a 50 cm mark)
    for (const n of (S.doc.natives || [])) {
      if (!onFloor(n, f)) continue;
      const b = n.box || [-0.25, -0.25, 0, 0.25, 0.25, 0.5], a = n.angle * Math.PI / 180, c = Math.cos(a), sn = Math.sin(a);
      const pad = (lo, hi) => (hi - lo < 0.12 ? [(lo + hi) / 2 - 0.06, (lo + hi) / 2 + 0.06] : [lo, hi]);
      const [x0, x1] = pad(b[0], b[3]), [y0, y1] = pad(b[1], b[4]);
      poly([[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map(([px, py]) => [n.x + px * c - py * sn, n.y + px * sn + py * c]), 'rgba(179,165,200,.18)', C.muted, 1, [3, 3]);
      if (s > 45 && n.name) label(n.name, sx(n.x), sy(n.y) + 3, C.muted, 9, 'center');
    }
    // furniture: other floors faint, then this floor
    const order = Symbols.order(S.doc.items.filter((i) => !isHidden(i.id)), defOf), names = [];
    for (const pass of [0, 1]) {
      for (const it of order) {
        const mine = onFloor(it, f);
        if ((pass === 1) !== mine) continue;
        const e = defOf(it.model), box = P.footprint(e, it), pts = P.corners(box);
        const colour = Shapes.CSS[e ? e.cat : 'other'] || Shapes.CSS.other;
        const bad = S.audit.outside.has(it.id), cut = S.audit.overlapping.has(it.id), sel = S.sel.has(it.id);
        ctx.globalAlpha = mine ? 1 : 0.22;
        poly(pts, colour + (mine ? '55' : '22'), bad ? C.bad : (cut ? C.warn : colour), sel ? 2.5 : 1.2, bad ? [4, 3] : null);
        if (mine) {
          // what it is and which way it faces (js/symbols.js), where there is room to see it
          if (Math.max(box.hx, box.hy) * 2 * s > 14) for (const m of Symbols.marks(e, it)) { if (m.close) poly(m.pts, m.fill ? colour + '50' : null, colour, 0.8); else { ctx.strokeStyle = colour; ctx.lineWidth = 0.8; ctx.beginPath(); m.pts.forEach(([x, y], i) => { if (i) ctx.lineTo(sx(x), sy(y)); else ctx.moveTo(sx(x), sy(y)); }); ctx.stroke(); } }
          if ((it.flags & P.FLAG.LIGHT) !== 0) {
            const rgb = P.LIGHT_COLOURS[(it.flags & P.FLAG.COLOUR_MASK) >> P.FLAG.COLOUR_SHIFT].rgb;
            const r = ((it.flags & P.FLAG.STRONG) ? 4 : 2.5) * s;
            const g = ctx.createRadialGradient(sx(it.x), sy(it.y), 0, sx(it.x), sy(it.y), r);
            g.addColorStop(0, 'rgba(' + rgb.join(',') + ',.28)'); g.addColorStop(1, 'rgba(' + rgb.join(',') + ',0)');
            ctx.fillStyle = g; ctx.beginPath(); ctx.arc(sx(it.x), sy(it.y), r, 0, Math.PI * 2); ctx.fill();
          }
          if (Math.min(box.hx, box.hy) * 2 * s > 34 && !(e && e.sub === 'rugs')) {
            const wide = 2 * s * (Math.abs(Math.cos(box.a)) * box.hx + Math.abs(Math.sin(box.a)) * box.hy) - 6, rows = nameLines(e ? Symbols.short(e.name) : it.model, wide);
            if (rows.length) names.push({ rows, x: sx(box.x), y: sy(box.y), first: sel ? 1 : 0, area: box.hx * box.hy });
          }
          if (it.locked && Math.min(box.hx, box.hy) * 2 * s > 14) padlock(sx(pts[1][0] * 0.85 + box.x * 0.15), sy(pts[1][1] * 0.85 + box.y * 0.15));
        }
        if (sel) {
          poly(pts, null, P.Groups.of(S.groups, it.id) >= 0 ? C.pink : C.cream, 1, [3, 3]);
          if (S.sel.size === 1 && !it.locked) {
            const h = rotateHandle(it, box);
            ctx.strokeStyle = C.teal; ctx.beginPath(); ctx.moveTo(sx(box.x), sy(box.y)); ctx.lineTo(sx(h[0]), sy(h[1])); ctx.stroke();
            ctx.fillStyle = C.teal; ctx.beginPath(); ctx.arc(sx(h[0]), sy(h[1]), 5, 0, Math.PI * 2); ctx.fill();
            label(fr(box.hx * 2) + ' × ' + fr(box.hy * 2) + ' m', sx(box.x), sy(box.y) + (box.hy + box.hx) * s * 0.75 + 14, C.cream, 11, 'center', true);
          }
        }
      }
    }
    ctx.globalAlpha = 1;
    drawNames(names, drawRooms(f));
    if (S.drag && S.drag.kind === 'marquee') {
      const d = S.drag;
      ctx.fillStyle = 'rgba(255,62,150,.15)'; ctx.strokeStyle = C.pink; ctx.lineWidth = 1;
      ctx.fillRect(sx(d.x0), sy(d.y0), sx(d.x1) - sx(d.x0), sy(d.y1) - sy(d.y0));
      ctx.strokeRect(sx(d.x0), sy(d.y0), sx(d.x1) - sx(d.x0), sy(d.y1) - sy(d.y0));
    }
    if (S.planLamps) drawLamps(f);
    if (S.planDims) drawDimensions(f);
    drawCrossings(f);
    if (S.dims && S.sel.size && !(S.drag && S.drag.kind === 'marquee')) drawMeasures(f);
    if (S.dims && S.wsel !== null) drawWallMeasures(f);
    if (S.measure) {
      const m = S.measure, bx = m.b ? m.b[0] : m.a[0], by = m.b ? m.b[1] : m.a[1];
      ctx.strokeStyle = C.orange; ctx.lineWidth = 1.5; ctx.setLineDash([5, 4]);
      ctx.beginPath(); ctx.moveTo(sx(m.a[0]), sy(m.a[1])); ctx.lineTo(sx(bx), sy(by)); ctx.stroke(); ctx.setLineDash([]);
      const d = Math.hypot(bx - m.a[0], by - m.a[1]);
      label(fr(d) + ' m', (sx(m.a[0]) + sx(bx)) / 2, (sy(m.a[1]) + sy(by)) / 2 - 12, C.orange, 13);
      if (d > 0.005) label('Δx ' + fr(Math.abs(bx - m.a[0])) + ' · Δy ' + fr(Math.abs(by - m.a[1])) + ' m · ' + fr(P.angle360(Math.atan2(by - m.a[1], bx - m.a[0]) * 180 / Math.PI), 1) + '°',
        (sx(m.a[0]) + sx(bx)) / 2, (sy(m.a[1]) + sy(by)) / 2 + 14, C.orange, 11);
    }
    $('st-zoom').textContent = Math.round(s) + ' px/m';
  }
  // The names go over all the pieces, never one over another: the rooms first, then what is selected, then the largest.
  // `taken`: the places already used [x0, y0, x1, y1]. Returns the names written.
  function drawNames(names, taken) {
    const used = taken || [], out = [], size = nameSize(), step = size * 1.2 * textScale;
    for (const n of names.sort((a, b) => b.first - a.first || b.area - a.area)) {
      const wide = Math.max(...n.rows.map((t) => textWidth(t, size))) / 2 + 2, high = n.rows.length * step / 2 + 1, at = [n.x - wide, n.y - high, n.x + wide, n.y + high];
      if (used.some((u) => at[0] < u[2] && at[2] > u[0] && at[1] < u[3] && at[3] > u[1])) continue;
      used.push(at); out.push(n.rows.join(' '));
      n.rows.forEach((t, i) => label(t, n.x, n.y + (i - (n.rows.length - 1) / 2) * step, C.cream, size, 'center', true));
    }
    return out;
  }
  // Areas of the rooms the partitions make (only once there is a partition: before, it is the home itself), and their names.
  function drawRooms(f) {
    const used = [], split = S.doc.walls.some((w) => wallOnFloor(w, f));
    if (S.view.s <= 18) return used;
    const write = (text, x, y, colour, size) => { const w = textWidth(text, size) / 2 + 3; label(text, x, y, colour, size, 'center', true); used.push([x - w, y - 8 * textScale, x + w, y + 8 * textScale]); };
    for (const r of S.rooms) {
      if (split) write(fr(r.area, 1) + ' m²', sx(r.x), sy(r.y) + (r.name ? 8 * textScale : 0), C.orange, 12);
      if (r.name) write(r.name, sx(r.x), sy(r.y) - (split ? 8 * textScale : 0), C.cream, 13);
    }
    return used;
  }
  function padlock(x, y) {
    ctx.strokeStyle = C.cream; ctx.fillStyle = C.cream; ctx.lineWidth = 1.4;
    ctx.beginPath(); ctx.arc(x, y - 2, 2.6, Math.PI, 0); ctx.stroke(); ctx.fillRect(x - 4, y - 2, 8, 6);
  }
  // Measures of the selection: one item, its free distance to each side of the home; several, the room they take.
  function measuresOf(f) {
    const list = selected().filter((i) => onFloor(i, f));
    if (!list.length) return null;
    const boxes = list.map((it) => P.footprint(defOf(it.model), it));
    const zone = S.doc.zones.find((z) => z.kind !== 'exterior' && f.z >= z.zmin - 0.5 && f.z < z.zmax) || null;
    if (list.length === 1) return { box: boxes[0], gaps: zone ? P.clearances(zone, boxes[0]).filter((g) => g.d > 0.005) : [] };
    return { boxes, extent: P.extent(boxes, zone ? zone.angle || 0 : 0) };
  }
  function drawMeasures(f) {
    const m = measuresOf(f);
    if (!m) return;
    if (m.gaps) {
      ctx.strokeStyle = C.orange; ctx.lineWidth = 1; ctx.setLineDash([2, 4]);
      for (const g of m.gaps) { ctx.beginPath(); ctx.moveTo(sx(g.a[0]), sy(g.a[1])); ctx.lineTo(sx(g.b[0]), sy(g.b[1])); ctx.stroke(); }
      ctx.setLineDash([]);
      for (const g of m.gaps) if (g.d * S.view.s > 34) label(fr(g.d) + ' m', (sx(g.a[0]) + sx(g.b[0])) / 2, (sy(g.a[1]) + sy(g.b[1])) / 2 - 8, C.orange, 11);
    } else {
      const top = Math.min(...m.boxes.map((b) => Math.min(...P.corners(b).map((p) => sy(p[1])))));
      const xs = m.boxes.map((b) => sx(b.x));
      label(fr(m.extent.w) + ' × ' + fr(m.extent.d) + ' m', (Math.min(...xs) + Math.max(...xs)) / 2, top - 12, C.orange, 12);
    }
  }
  // Measures of the partition picked: how far it is from each side of the home, and along it the stretches of wall
  // and the openings, as they change under the pointer.
  function wallMeasures(w, f) {
    const L = P.wallLength(w), zone = S.doc.zones.find((z) => z.kind !== 'exterior' && f.z >= z.zmin - 0.5 && f.z < z.zmax) || null;
    const built = P.wallCheck(w) ? null : builtOf(w);
    const box = { x: (w.x1 + w.x2) / 2, y: (w.y1 + w.y2) / 2, hx: L / 2, hy: (built ? built.thick : P.WALL.THICK) / 2, a: Math.atan2(w.y2 - w.y1, w.x2 - w.x1) };
    const parts = (w.openings || []).length && built ? built.runs.map(([a, b]) => ({ a, b, open: false })).concat(built.openings.map((o) => ({ a: o.at, b: o.at + o.width, open: true }))).sort((p, q) => p.a - q.a) : [];
    return { gaps: zone ? P.clearances(zone, box).filter((g) => g.d > 0.005) : [], parts };
  }
  function drawWallMeasures(f) {
    const w = wallOf(S.wsel);
    if (!w || !wallOnFloor(w, f) || P.wallLength(w) < 0.01) return;
    const m = wallMeasures(w, f), L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, s = S.view.s;
    ctx.strokeStyle = C.orange; ctx.lineWidth = 1; ctx.setLineDash([2, 4]);
    for (const g of m.gaps) { ctx.beginPath(); ctx.moveTo(sx(g.a[0]), sy(g.a[1])); ctx.lineTo(sx(g.b[0]), sy(g.b[1])); ctx.stroke(); }
    ctx.setLineDash([]);
    for (const g of m.gaps) if (g.d * s > 34) label(fr(g.d) + ' m', (sx(g.a[0]) + sx(g.b[0])) / 2, (sy(g.a[1]) + sy(g.b[1])) / 2 - 8, C.orange, 11);
    for (const p of m.parts) if ((p.b - p.a) * s > 30) { const k = (p.a + p.b) / 2; label(fr(p.b - p.a), sx(w.x1 + ux * k) + uy * 20, sy(w.y1 + uy * k) + ux * 20, p.open ? C.orange : C.muted, 11); }
  }
  // The opening of the picked partition under a point: its number, or -1.
  function hitOpening(w, x, y) {
    const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, k = (x - w.x1) * ux + (y - w.y1) * uy, off = Math.abs((y - w.y1) * ux - (x - w.x1) * uy);
    if (off > P.WALL.THICK / 2 + 5 / S.view.s) return -1;
    const built = P.wallCheck(w) ? [] : builtOf(w).openings;       // the doorway drawn may be wider than the opening asked for
    return (w.openings || []).findIndex((o, i) => { const b = built[i] || o; return k > Math.min(o.at, b.at) && k < Math.max(o.at + o.width, b.at + b.width); });
  }
  function rotateHandle(it, box) {
    const a = P.rad(it.angle || 0), r = box.hy + Math.max(0.35, 26 / S.view.s);
    return [box.x - Math.sin(a) * r, box.y + Math.cos(a) * r];
  }
  function hit(x, y) {
    const f = currentFloor();
    const list = Symbols.order(S.doc.items.filter((i) => onFloor(i, f) && !isHidden(i.id)), defOf).reverse();         // what is drawn on top is picked first
    for (const it of list) {
      const b = P.footprint(defOf(it.model), it), c = Math.cos(b.a), s = Math.sin(b.a), dx = x - b.x, dy = y - b.y;
      const pad = 4 / S.view.s;
      if (Math.abs(dx * c + dy * s) <= b.hx + pad && Math.abs(-dx * s + dy * c) <= b.hy + pad) return it;
    }
    return null;
  }

  // ---- plan interactions -----------------------------------------------------------------------------
  function pos(e) { const r = canvas.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; }
  function gridSnap(v, e) { return (S.grid && !(e && e.altKey)) ? Math.round(v / S.step) * S.step : v; }

  canvas.addEventListener('pointerdown', (e) => {
    const [px, py] = pos(e), x = wx(px), y = wy(py);
    canvas.setPointerCapture(e.pointerId);
    if (e.button === 1 || e.button === 2 || e.buttons === 4) { S.drag = { kind: 'pan', px, py, cx: S.view.cx, cy: S.view.cy }; return; }
    if (Garage.on() && Garage.down(x, y, e, px, py)) return;
    if (S.tool === 'entry') { setEntry([gridSnap(x, e), gridSnap(y, e)]); return; }
    // a window: picked and dragged with the window tool, or when it is already picked; the tool puts a new one elsewhere
    const wi = hitWindow(x, y), before = S.win;
    S.win = null;
    if (S.tool === 'lift') { addLift(x, y, e); return; }
    if (S.tool === 'select' && hitLift(x, y) && (before === LIFT || !hit(x, y))) { pickLift(); S.drag = { kind: 'lift', x0: x, y0: y, pushed: false }; return; }
    if (wi >= 0 && (S.tool === 'window' || (S.tool === 'select' && (before === wi || !hit(x, y))))) { pickWindow(wi); S.drag = { kind: 'window', i: wi, x0: x, y0: y, at0: windowsNow()[wi].at, pushed: false }; return; }
    if (S.tool === 'window') { S.sel.clear(); S.wsel = null; if (!addWindow(x, y, e)) { renderInspector(); draw(); } return; }
    if (S.tool === 'measure') { S.measure = { a: [gridSnap(x, e), gridSnap(y, e)], b: null, live: true }; draw(); return; }
    // a selected partition: its two ends are handles (in both tools)
    if (S.wsel !== null) {
      const w = wallOf(S.wsel);
      for (const end of (w ? [1, 2] : [])) {
        if (Math.hypot(sx(w['x' + end]) - px, sy(w['y' + end]) - py) < 9) { S.drag = { kind: 'wallend', id: w.id, end, pushed: false }; return; }
      }
    }
    // an opening of the picked partition slides along it
    const wp = S.wsel === null || e.shiftKey ? null : wallOf(S.wsel), oi = wp && wallOnFloor(wp, currentFloor()) ? hitOpening(wp, x, y) : -1;
    if (oi >= 0) { S.osel = { wall: wp.id, index: oi }; renderInspector(); draw(); S.drag = { kind: 'opening', id: wp.id, i: oi, at0: wp.openings[oi].at, x0: x, y0: y, pushed: false }; return; }
    if (S.tool === 'build') {
      const w = hitWall(x, y);
      if (w && !e.shiftKey) { S.sel.clear(); S.wsel = w.id; S.drag = { kind: 'wallmove', id: w.id, x0: x, y0: y, start: Object.assign({}, w), pushed: false }; renderInspector(); draw(); return; }
      S.sel.clear(); S.wsel = null;
      S.drag = { kind: 'wall', a: buildPoint(x, y, e, null), b: null };
      renderInspector(); draw();
      return;
    }
    if (S.sel.size === 1) {
      const it = selected()[0], h = rotateHandle(it, P.footprint(defOf(it.model), it));
      if (!it.locked && Math.hypot(sx(h[0]) - px, sy(h[1]) - py) < 9) { S.drag = { kind: 'rotate', id: it.id, pushed: false }; return; }
    }
    const it = hit(x, y);
    if (it) {
      // a grouped item brings its whole group (Ctrl+click: that item alone)
      const one = e.ctrlKey || e.metaKey, ids = one ? [it.id] : [...P.Groups.grow(S.groups, [it.id])];
      if (e.shiftKey) { const off = S.sel.has(it.id); for (const id of ids) { if (off) S.sel.delete(id); else S.sel.add(id); } }
      else if (one || !S.sel.has(it.id)) S.sel = new Set(ids);
      S.wsel = null;
      S.drag = it.locked ? null : { kind: 'move', x0: x, y0: y, start: movable().map((i) => ({ id: i.id, x: i.x, y: i.y })), pushed: false, lead: it.id };
      renderInspector(); draw();
    } else if (hitWall(x, y)) {
      const w = hitWall(x, y), i = hitOpening(w, x, y);
      S.sel.clear(); S.wsel = w.id; if (i >= 0) S.osel = { wall: w.id, index: i };
      S.drag = { kind: 'wallmove', id: w.id, x0: x, y0: y, start: Object.assign({}, w), pushed: false };
      renderInspector(); draw();
    } else {
      if (!e.shiftKey) S.sel.clear();
      S.wsel = null;
      S.drag = { kind: 'marquee', x0: x, y0: y, x1: x, y1: y, add: e.shiftKey };
      renderInspector(); draw();
    }
  });
  canvas.addEventListener('pointermove', (e) => {
    const [px, py] = pos(e), x = wx(px), y = wy(py), d = S.drag;
    $('st-cursor').textContent = 'x ' + fr(x) + ' m · y ' + fr(y) + ' m';
    if (S.measure && S.measure.live) { S.measure.b = [gridSnap(x, e), gridSnap(y, e)]; draw(); return; }
    if (Garage.on()) { if (!d) return Garage.hover(x, y, e); if (d.kind.startsWith('g-')) return Garage.move(d, x, y, e); }
    if (!d) { const tip = doorTip(x, y); if (tip !== S.tip) { S.tip = tip; canvas.title = tip; } return; }
    if (S.tip) { S.tip = ''; canvas.title = ''; }
    if (d.kind === 'pan') { S.view.cx = d.cx - (px - d.px) / S.view.s; S.view.cy = d.cy + (py - d.py) / S.view.s; draw(); }
    else if (d.kind === 'marquee') { d.x1 = x; d.y1 = y; draw(); }
    else if (d.kind === 'window') dragWindow(d, x, y, e);
    else if (d.kind === 'lift') dragLift(d, x, y, e);
    else if (d.kind === 'wall') { d.b = buildPoint(x, y, e, d.a); draw(); }
    else if (d.kind === 'wallend') {
      const w = wallOf(d.id);
      if (!w) return;
      const other = d.end === 1 ? [w.x2, w.y2] : [w.x1, w.y1], p = buildPoint(x, y, e, other, w.id);
      const next = Object.assign({}, w, d.end === 1 ? { x1: p[0], y1: p[1] } : { x2: p[0], y2: p[1] });
      if (P.wallCheck(next)) return;                       // cannot be built like that: the end stays where it was
      if (!d.pushed) { remember(); d.pushed = true; }
      Object.assign(w, next);
      renderInspector(); draw();
    } else if (d.kind === 'opening') {
      const w = wallOf(d.id), L = w ? P.wallLength(w) : 0;
      if (!w || !w.openings[d.i]) return;
      const at = P.r2(gridSnap(d.at0 + ((x - d.x0) * (w.x2 - w.x1) + (y - d.y0) * (w.y2 - w.y1)) / L, e));
      const openings = w.openings.map((o, i) => (i === d.i ? E.opening(o, { at }) : Object.assign({}, o)));
      if (at === w.openings[d.i].at || P.wallCheck(Object.assign({}, w, { openings }))) return;   // cannot be built like that: it stays where it was
      if (!d.pushed) { remember(); d.pushed = true; }
      w.openings = openings;
      renderInspector(); draw();
    } else if (d.kind === 'wallmove') {
      const w = wallOf(d.id);
      if (!w) return;
      if (!d.pushed) { if (Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3) return; remember(); d.pushed = true; }
      const nx = gridSnap(d.start.x1 + x - d.x0, e), ny = gridSnap(d.start.y1 + y - d.y0, e), dx = nx - d.start.x1, dy = ny - d.start.y1;
      Object.assign(w, { x1: P.r2(d.start.x1 + dx), y1: P.r2(d.start.y1 + dy), x2: P.r2(d.start.x2 + dx), y2: P.r2(d.start.y2 + dy) });
      renderInspector(); draw();
    }
    else if (d.kind === 'move') {
      if (!d.pushed) { if (Math.hypot(x - d.x0, y - d.y0) * S.view.s < 3) return; remember(); d.pushed = true; }
      let dx = x - d.x0, dy = y - d.y0;
      const lead = d.start.find((p) => p.id === d.lead);
      let nx = gridSnap(lead.x + dx, e), ny = gridSnap(lead.y + dy, e);
      if (S.magnet && !e.altKey) {
        const it = S.doc.items.find((i) => i.id === d.lead), f = currentFloor();
        const others = S.doc.items.filter((o) => !S.sel.has(o.id) && onFloor(o, f) && !isHidden(o.id));
        const r = P.snap(S.doc, Object.assign({}, it, { x: nx, y: ny }), defOf(it.model), others, defOf, Math.max(0.08, 10 / S.view.s));
        const w = E.snapPartitions(S.doc, Object.assign({}, it, { x: r.x, y: r.y }), defOf(it.model), f, Math.max(0.08, 10 / S.view.s));
        nx = w.x; ny = w.y;
      }
      dx = nx - lead.x; dy = ny - lead.y;
      for (const p of d.start) { const it = S.doc.items.find((i) => i.id === p.id); if (it) { it.x = P.r2(p.x + dx); it.y = P.r2(p.y + dy); } }
      S.audit = P.audit(S.doc, defOf);
      renderInspector(); draw();
    } else if (d.kind === 'rotate') {
      const it = S.doc.items.find((i) => i.id === d.id);
      if (!it) return;
      if (!d.pushed) { remember(); d.pushed = true; }
      const b = P.footprint(defOf(it.model), it);
      let deg = Math.atan2(y - b.y, x - b.x) * 180 / Math.PI - 90;
      const step = e.shiftKey ? 1 : (e.altKey ? 0.1 : 15);
      const before = it.angle;
      it.angle = P.angle360(Math.round(deg / step) * step);
      if (it.angle !== before) {
        // turn about the middle of the box, not about the model's origin: the piece stays where it is
        const nb = P.footprint(defOf(it.model), it);
        it.x = P.r2(it.x + b.x - nb.x); it.y = P.r2(it.y + b.y - nb.y);
      }
      S.audit = P.audit(S.doc, defOf);
      renderInspector(); draw();
    }
  });
  function endDrag() {
    const d = S.drag;
    S.drag = null;
    if (S.measure && S.measure.live) { S.measure.live = false; if (!S.measure.b) S.measure = null; draw(); return; }
    if (!d || Garage.up(d)) return;
    if (d.kind === 'marquee') {
      const x0 = Math.min(d.x0, d.x1), x1 = Math.max(d.x0, d.x1), y0 = Math.min(d.y0, d.y1), y1 = Math.max(d.y0, d.y1), f = currentFloor();
      if (!d.add) S.sel.clear();
      if ((x1 - x0) * S.view.s > 3 || (y1 - y0) * S.view.s > 3) {
        for (const it of S.doc.items) { if (!onFloor(it, f) || isHidden(it.id)) continue; const b = P.footprint(defOf(it.model), it); if (b.x >= x0 && b.x <= x1 && b.y >= y0 && b.y <= y1) S.sel.add(it.id); }
        S.sel = P.Groups.grow(S.groups, S.sel);
        if (Garage.on()) return Garage.boxed(x0, y0, x1, y1, d.add);
      }
      renderInspector(); draw();
    } else if (d.kind === 'wall') {
      if (d.b && Math.hypot(d.b[0] - d.a[0], d.b[1] - d.a[1]) * S.view.s > 4) addWall({ x1: d.a[0], y1: d.a[1], x2: d.b[0], y2: d.b[1], z: currentFloor().z });
      else draw();
    } else if ((d.kind === 'move' || d.kind === 'rotate' || d.kind === 'wallend' || d.kind === 'wallmove' || d.kind === 'opening' || d.kind === 'window' || d.kind === 'lift') && d.pushed) changed();
  }
  canvas.addEventListener('pointerup', endDrag);
  canvas.addEventListener('pointercancel', endDrag);
  canvas.addEventListener('contextmenu', (e) => e.preventDefault());
  canvas.addEventListener('wheel', (e) => {
    e.preventDefault();
    const [px, py] = pos(e), x = wx(px), y = wy(py);
    S.view.s = Math.max(6, Math.min(600, S.view.s * (e.deltaY > 0 ? 0.88 : 1.14)));
    S.view.cx = x - (px - canvas._w / 2) / S.view.s; S.view.cy = y + (py - canvas._h / 2) / S.view.s;
    draw();
  }, { passive: false });
  canvas.addEventListener('dblclick', (e) => { const [px, py] = pos(e); const it = hit(wx(px), wy(py)); if (it && !it.locked) { applyChanges({ [it.id]: turned(it, 90) }); } else if (Garage.on() && S.tool === 'select') Garage.rotate(90); });
  // drop from the catalogue
  canvas.addEventListener('dragover', (e) => { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; });
  canvas.addEventListener('drop', (e) => {
    e.preventDefault();
    const model = e.dataTransfer.getData('text/vcl-model'), comp = e.dataTransfer.getData('text/vcl-composition'), set = e.dataTransfer.getData('text/vcl-set');
    const [px, py] = pos(e), x = gridSnap(wx(px), e), y = gridSnap(wy(py), e);
    if (model) place(model, x, y);
    else if (comp !== '') placeComposition(S.comps[Number(comp)], x, y);
    else if (set) placeComposition(P.Sets.make(Number(set)), x, y);
  });

  // A quarter turn (or any turn) about the middle of the piece.
  function turned(it, degrees) {
    const e = defOf(it.model), b = P.footprint(e, it), angle = P.angle360((it.angle || 0) + degrees);
    const nb = P.footprint(e, Object.assign({}, it, { angle }));
    return { angle, x: P.r2(it.x + b.x - nb.x), y: P.r2(it.y + b.y - nb.y) };
  }
  function place(model, x, y) {
    const f = currentFloor(), zone = S.doc.zones.find((z) => z.kind !== 'exterior') || S.doc.zones[0];
    const angle = zone ? P.angle360(zone.angle || 0) : 0;
    const e = defOf(model);
    // centre the box (not the model's origin) under the cursor
    const b = P.footprint(e, { x: 0, y: 0, z: 0, angle });
    let item = { model, x: x - b.x, y: y - b.y, z: f.z - (e ? e.min[2] : 0), angle, flags: 0 }, on = null;
    const goes = e ? root.VCLCatalogue.mountOf(e) : 'floor', tall = e ? e.max[2] - e.min[2] : 0, high = P.roomOf(S.doc) ? P.roomHeight(S.doc.finish, f.height || 2.8) : f.height || 2.8;
    if (goes === 'ceiling' && tall < high) item.z = P.r2(f.z + high - e.max[2]);                                 // it hangs from the ceiling
    else if (goes === 'wall' && tall < 1.6) item.z = P.r2(f.z + 1.5 - tall / 2 - e.min[2]);                       // its middle at eye level
    else if (S.magnet && e && (on = surface(e, x, y, f))) item.z = P.r2(on.top - e.min[2]);
    if (S.magnet && !on) { const r = P.snap(S.doc, item, e, S.doc.items.filter((o) => onFloor(o, f) && !isHidden(o.id)), defOf), w = E.snapPartitions(S.doc, Object.assign({}, item, { x: r.x, y: r.y }), e, f, 0.15); item.x = w.x; item.y = w.y; }
    if (S.magnet && goes === 'wall') {
      // a picture, a mirror, a wall lamp: against the wall when there is one within a metre
      const r = G.againstWall([Object.assign({ id: 0 }, item)], S.doc, defOf, f);
      if (r && Math.abs(r.gap) <= 1) Object.assign(item, r.changes[0]);
    }
    const made = addItems([item], true);
    if (made.length) used(model);
    if (made.length && on) { const under = defOf(S.doc.items.find((i) => i.id === on.id).model); toast('Placed on top of "' + under.name + '". End puts it on the floor.'); }
    if (made.length && !P.centreInside(S.doc.zones, made[0], e)) toast('This item is outside the home: the game will refuse it on import.', true);
  }
  // The table, the desk, the shelf or the unit a small piece is put on when it is dropped there, or null. The height is
  // the one of the real shape when it is loaded, else the top of the box.
  const meshOf = (model) => (root.VCLMeshes && root.VCLMeshes.ready ? root.VCLMeshes.ready(model) : null);
  function surface(e, x, y, f) {
    const s = E.support(S.doc, defOf, meshOf, x, y, S.hidden, f), it = s && S.doc.items.find((i) => i.id === s.id), d = it && defOf(it.model);
    if (!Shapes.holds(d)) return null;
    const area = (q) => (q.max[0] - q.min[0]) * (q.max[1] - q.min[1]);
    return e.max[2] - e.min[2] < 0.9 && area(e) < area(d) * 0.7 && s.top > f.z + 0.1 ? s : null;
  }
  function placeComposition(c, x, y) {
    if (!c) return;
    const f = currentFloor(), zone = S.doc.zones.find((z) => z.kind !== 'exterior') || S.doc.zones[0];
    const items = P.placeComposition(c, x, y, f.z, zone ? zone.angle || 0 : 0);
    const made = addItems(items, true);
    if (made.length > 1) { S.groups = P.Groups.make(S.groups, made.map((m) => m.id)); changed(); }
    if (made.length) toast('Composition "' + c.name + '" placed: ' + made.length + ' items, as one group (Ungroup in the Selection panel to separate them).');
  }

  // ---- catalogue panel -------------------------------------------------------------------------------
  // The models placed last, newest first (kept in this browser).
  function used(model) {
    const e = defOf(model), m = e ? e.models[0] : null;
    if (!m) return;
    S.recent = [m].concat(S.recent.filter((x) => x !== m)).slice(0, RECENT);
    store.set(KEY.recent, S.recent);
    if (S.recentOnly) renderCatalog();
  }
  // The list shown: its rows are added a page at a time, as one scrolls (js/catalogue.js says which pieces). Their
  // pictures are made as the rows come into view (js/thumbs.js).
  const Shown = { key: null, list: [], n: 0 };
  const UNSEEN3D = 'Its shape was checked outside the game; not seen in the game yet';
  const thumbs = root.VCLThumbs.Thumbs($('entries')), wideThumbs = root.VCLThumbs.Thumbs(null, { keep: 60 });
  const colourOf = (model, e) => { const seen = (root.VCL_COLOURS || {})[model]; return /^#[0-9a-f]{6}$/.test(seen) ? seen : Shapes.CSS[e ? e.cat : 'other'] || Shapes.CSS.other; };
  const cm = (e, by) => [0, 1, 2].map((k) => Math.round((e.max[k] - e.min[k]) * 100)).join(by || '×');
  const mounted = (e) => root.VCLCatalogue.MOUNTS.find((m) => m[0] === root.VCLCatalogue.mountOf(e))[1].toLowerCase();
  // The small mark of a piece one can use in the game, with who offers what in its title.
  function usable(model, e) { const u = root.VCLCatalogue.useOf(model, e); return u ? el('span', { class: 'usable', text: 'Usable in game', title: root.VCLCatalogue.useText(u) }) : null; }
  // The catalogue without a mouse: Tab reaches one card, the arrows go from card to card, Enter places it, Space marks it.
  const cards = () => Array.from($('entries').children || []).filter((n) => /^entry\b/.test(n.className));
  function cardsReach(card) { for (const c of cards()) c.setAttribute('tabindex', c === card ? '0' : '-1'); }
  function cardKeys(ev, act) {
    if (ev.target !== ev.currentTarget || ev.ctrlKey || ev.metaKey || ev.altKey) return;
    if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); ev.stopPropagation(); return ev.key === 'Enter' ? act.place() : act.like(); }
    if (!ev.key.startsWith('Arrow') && ev.key !== 'Home') return;
    ev.preventDefault(); ev.stopPropagation();                                  // the piece chosen on the plan stays where it is
    const all = cards(), at = all.indexOf(ev.currentTarget), top = all[at].offsetTop, cols = Math.max(1, all.filter((c) => c.offsetTop === top).length);
    if (ev.key === 'ArrowUp' && at < cols) return $('search').focus();
    const to = ev.key === 'Home' ? 0 : at + { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -cols, ArrowDown: cols }[ev.key];
    if (all[to]) { cardsReach(all[to]); all[to].focus(); all[to].scrollIntoView({ block: 'nearest' }); }
  }
  const NO_MOUSE = [['Without a mouse', [['/ then ↓', 'search the catalogue, then go to the first piece'], ['Arrow keys, on a card', 'from piece to piece'], ['Enter / Space, on a card', 'place it in the middle of the view / mark it as a favourite'],
    ['Enter / Shift+Enter, on the plan', 'choose the next piece / the one before'], ['Tab / Shift+Tab', 'from one part of the page to the next']]]];
  // The plan without a mouse: Enter chooses the next piece of this level, in reading order.
  function nextPiece(back) {
    const f = currentFloor(), list = S.doc.items.filter((i) => onFloor(i, f) && !isHidden(i.id)).sort((a, b) => Math.round(b.y) - Math.round(a.y) || a.x - b.x || a.id - b.id);
    if (!list.length) return;
    const at = S.sel.size ? list.findIndex((i) => S.sel.has(i.id)) : (back ? 0 : -1), it = list[(at + (back ? -1 : 1) + list.length) % list.length], e = defOf(it.model);
    S.sel = new Set([it.id]); S.wsel = null; S.win = null; renderInspector(); draw();
    $('say').textContent = (e ? e.name : it.model) + ', ' + fr(it.x) + ' metres across, ' + fr(it.y) + ' deep';
  }
  function entryRow(e) {
    const i = Cat.of(e), model = i.model, stop = (run) => (ev) => { ev.stopPropagation(); run(ev); };
    const fav = el('span', { class: 'fav' + (S.favs.has(e.pattern) ? ' on' : ''), text: '♥', title: 'Favourite', onclick: stop(() => {
      const on = !S.favs.has(e.pattern);
      if (on) S.favs.add(e.pattern); else S.favs.delete(e.pattern);
      store.set(KEY.favs, [...S.favs]);
      if (S.favOnly) renderCatalog(); else fav.className = 'fav' + (on ? ' on' : '');
    }) });
    const pinned = () => S.compare.some((c) => c.model === model);
    const pin = el('span', { class: 'pin' + (pinned() ? ' on' : ''), text: '⇄', title: 'Compare: choose up to ' + COMPARED + ' pieces, then "Compare" above the list', onclick: stop(() => { toggleCompare(model, e); pin.className = 'pin' + (pinned() ? ' on' : ''); }) });
    const add = el('span', { class: 'coll', text: '+', title: 'Put it in one of your collections', onclick: stop(() => collect(e)) });
    return el('div', { class: 'entry' + (i.hidden ? ' off' : ''), draggable: 'true', tabindex: '-1', role: 'option', 'aria-label': e.name + ', ' + cm(e, ' by ') + ' centimetres',
      onfocus: (ev) => { cardsReach(ev.currentTarget || ev.target); if (preview) preview.show(model, e); },
      onkeydown: (ev) => cardKeys(ev, { place: () => place(model, S.view.cx, S.view.cy), like: () => fav.click() }),
      title: model + '\n' + e.catName + ' · ' + e.subName + (i.style.length ? ' · ' + i.style.join(', ') : '') + '\nWidth × depth × height in cm · ' + mounted(e) + '\n'
        + (i.hidden ? 'Not recommended: ' + i.hidden : i.seen ? 'Model already seen in the game' : i.level ? UNSEEN3D : 'Model to check in the game') + (i.note ? '\n' + i.note : ''),
      ondragstart: (ev) => { ev.dataTransfer.setData('text/vcl-model', model); ev.dataTransfer.effectAllowed = 'copy'; },
      onmouseenter: () => { if (preview) preview.show(model, e); },
      onclick: () => { if (preview) preview.show(model, e); },
      ondblclick: () => place(model, S.view.cx, S.view.cy) },
    [thumbs.attach(el('img', { class: 'thumb', alt: '', draggable: 'false' }), { model, entry: e, colour: colourOf(model, e) }),
      el('span', { class: 'name' }, [e.name, i.premium && !S.premium ? el('span', { class: 'star', text: '★', title: 'In the Premium selection' }) : null,
        i.seen ? el('span', { class: 'seen', text: 'seen in game' }) : null, i.hidden ? el('span', { class: 'why', text: i.hidden }) : null, usable(model, e),
        e.models.length > 1 ? el('button', { type: 'button', class: 'variants', tabindex: '-1', text: e.models.length + ' variants', title: 'See its variants side by side', onclick: stop(() => showCompare(e.models.map((m) => ({ model: m, entry: e })), e.name)) }) : null]),
      el('span', { class: 'size', text: cm(e) }), el('span', { class: 'acts' }, [add, pin, fav])]);
  }

  // ---- side by side: the variants of a piece, or up to four pieces of the catalogue ------------------------------
  const COMPARED = 4;
  function toggleCompare(model, entry) {
    if (S.compare.some((c) => c.model === model)) S.compare = S.compare.filter((c) => c.model !== model);
    else if (S.compare.length >= COMPARED) return toast('Up to ' + COMPARED + ' pieces are compared at once: take one out first.', true);
    else S.compare.push({ model, entry });
    renderCompare();
  }
  function renderCompare() {
    const b = $('cat-compare');
    b.hidden = !S.compare.length; b.textContent = 'Compare (' + S.compare.length + ')';
    b.onclick = () => showCompare(S.compare.slice(), 'Compare');
  }
  function showCompare(rows, title) {
    const tall = Math.max(...rows.map((r) => Math.max(...[0, 1, 2].map((k) => r.entry.max[k] - r.entry.min[k]))), 0.1);
    dialog([el('h3', { text: title }),
      el('div', { class: 'compare' }, rows.map(({ model, entry }) => {
        const state = Cat.model(model, entry), bar = (k, name) => el('div', { class: 'cbar' }, [el('span', { text: name }), el('i', { style: 'width:' + Math.max(2, Math.round((entry.max[k] - entry.min[k]) / tall * 100)) + '%' }), el('b', { text: Math.round((entry.max[k] - entry.min[k]) * 100) + ' cm' })]);
        return el('div', { class: 'pcard' }, [
          wideThumbs.now(el('img', { class: 'thumb wide', alt: '' }), { model, entry, colour: colourOf(model, entry) }),
          el('div', { class: 'phead' }, [el('b', { text: entry.name })]), el('div', { class: 'muted', text: model }),
          bar(0, 'Width'), bar(1, 'Depth'), bar(2, 'Height'),
          el('div', { class: state.hidden ? 'why' : 'muted', text: state.hidden ? 'Not recommended: ' + state.hidden : (state.seen ? 'Seen in the game' : 'To check in the game') + ' · ' + mounted(entry) }), usable(model, entry),
          el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny accent', text: 'Place', onclick: () => { closeDialog(); place(model, S.view.cx, S.view.cy); } }),
            S.sel.size === 1 && selected()[0].model !== model ? el('button', { type: 'button', class: 'tiny', text: 'Use for the selection', title: 'The piece selected becomes this model, where it stands', onclick: () => { closeDialog(); swapModel(model); } }) : null])]);
      })),
      el('div', { class: 'hint', text: 'Pictures are drawn here from the shapes of the models, without their textures. The bars share one scale.' })],
    title === 'Compare' ? [{ label: 'Empty the comparison', run: () => { S.compare = []; renderCompare(); renderCatalog(); } }, { label: 'Close' }] : null, 'lib');
  }
  // The piece selected becomes another model: the middle of its box and its underside stay where they are.
  function swapModel(model) {
    const it = selected()[0];
    if (!it) return;
    const a = P.footprint(defOf(it.model), it), b = P.footprint(defOf(model), Object.assign({}, it, { model }));
    applyChanges({ [it.id]: { model, x: P.r2(it.x + a.x - b.x), y: P.r2(it.y + a.y - b.y), z: P.r2(it.z + a.zmin - b.zmin) } });
  }

  // ---- the player's own collections ----------------------------------------------------------------------------------
  function keepCollections(next) { if (!next) return false; S.collections = next; if (!(S.collection in next)) S.collection = null; store.set(KEY.collections, next); renderCatalog(); return true; }
  function nameCollection(question, value, run) {
    const to = el('input', { type: 'text', maxlength: '40', value });
    to.value = value; to.addEventListener('keydown', (e) => e.stopPropagation());
    dialog([el('h3', { text: question }), to], [{ label: 'Cancel' }, { label: 'Keep', cls: 'accent', run: () => { if (!run(to.value)) toast('This name is empty or already taken.', true); } }]);
  }
  function collect(e) {
    const names = Object.keys(S.collections), fresh = el('input', { type: 'text', maxlength: '40', placeholder: 'New collection…' });
    fresh.addEventListener('keydown', (ev) => ev.stopPropagation());
    dialog([el('h3', { text: 'Collections of "' + e.name + '"' }),
      ...names.map((n) => el('label', { class: 'check' }, [el('input', Object.assign({ type: 'checkbox', onchange: () => keepCollections(Coll.toggle(S.collections, n, e.pattern)) }, S.collections[n].includes(e.pattern) ? { checked: '' } : {})), n + ' (' + S.collections[n].length + ')'])),
      el('div', { class: 'row wide' }, [el('label', { text: 'New' }), fresh, el('button', { type: 'button', text: 'Create and add', onclick: () => {
        const next = Coll.add(S.collections, fresh.value);
        if (!next) return toast('This name is empty or already taken.', true);
        const name = Object.keys(next).find((n) => !(n in S.collections));
        keepCollections(Coll.toggle(next, name, e.pattern)); closeDialog(); toast('"' + e.name + '" is in "' + name + '".');
      } })])]);
  }
  function renderCollections() {
    fill($('cat-collections'), ...Object.keys(S.collections).map((n) => el('button', { type: 'button', text: n + ' · ' + S.collections[n].length, class: S.collection === n ? 'on' : '', title: 'Your collection "' + n + '"', onclick: () => { S.collection = S.collection === n ? null : n; renderCatalog(); } })),
      el('button', { type: 'button', text: '+ Collection', title: 'A list of pieces of your own, kept in this browser', onclick: () => nameCollection('Name of the collection', '', (v) => keepCollections(Coll.add(S.collections, v))) }),
      S.collection ? el('button', { type: 'button', text: 'Rename', onclick: () => { const from = S.collection; nameCollection('Rename "' + from + '"', from, (v) => { const next = Coll.rename(S.collections, from, v); if (next) S.collection = Object.keys(next)[Object.keys(S.collections).indexOf(from)]; return keepCollections(next); }); } }) : null,
      S.collection ? el('button', { type: 'button', text: 'Delete', onclick: () => ask('Delete the collection "' + S.collection + '"? The pieces stay in the catalogue.', 'Delete', () => keepCollections(Coll.remove(S.collections, S.collection))) }) : null);
  }
  // Adds the next page under the rows already there.
  function moreEntries() {
    const box = $('entries');
    if (Shown.more) { box.removeChild(Shown.more); Shown.more = null; }
    const next = Shown.list.slice(Shown.n, Shown.n + root.VCLCatalogue.PAGE);
    Shown.n += next.length;
    for (const e of next) box.appendChild(entryRow(e));
    const left = Shown.list.length - Shown.n;
    if (left > 0) { Shown.more = el('button', { type: 'button', class: 'more', text: 'Show more (' + left + ' left)', onclick: moreEntries }); box.appendChild(Shown.more); }
  }
  function wholeCatalogue(on) { S.premium = !on && Cat.any; S.styles.clear(); store.set(KEY.catalogue, { premium: S.premium }); renderCatalog(); }
  const sized = () => S.size.w > 0 || S.size.d > 0 || S.size.h > 0;
  // What the filters keep; `free`: names of filters left out.
  function filtered(free) {
    const off = free || {}, base = S.favOnly ? catalog.entries.filter((e) => S.favs.has(e.pattern)) : S.recentOnly ? S.recent.map((m) => defOf(m)).filter(Boolean) : null;
    // favourites and recent pieces are the person's own choice: the Premium selection does not filter them
    return Cat.list({ base, premium: S.premium && !base && !S.collection && !off.premium, query: S.query, cat: off.cat ? null : S.cat, sub: off.cat ? null : S.sub, style: off.style ? null : S.styles, seen: S.seenOnly, w: S.size.w, d: S.size.d, h: S.size.h,
      mount: off.mount ? null : S.mount, bulk: off.bulk ? null : S.bulk, among: S.collection && !base ? new Set(S.collections[S.collection]) : null, sort: S.recentOnly ? null : S.sort });
  }
  // The styles of the pieces that could be shown, the ones chosen always among them.
  function styleChips() {
    const all = Cat.styles(filtered({ style: true })), top = all.filter((s, i) => i < 12 || S.styles.has(s.id));
    return top.concat([...S.styles].filter((id) => !all.some((s) => s.id === id)).map((id) => ({ id, name: id, count: 0 })));
  }
  function renderCatalog() {
    const mode = $('cat-mode');
    mode.hidden = !Cat.any;
    if (Cat.any) fill(mode,
      el('button', { type: 'button', class: S.premium ? 'on' : '', text: '★ Premium', title: 'The selection: ' + Cat.count.premium + ' pieces chosen for a modern or luxury home', onclick: () => wholeCatalogue(false) }),
      el('button', { type: 'button', class: S.premium ? '' : 'on', text: 'Full catalogue', title: 'Every piece of the game: ' + Cat.count.all + ', also the damaged or odd ones, with the reason', onclick: () => wholeCatalogue(true) }));
    const inMode = new Set(filtered({ cat: true, style: true }).map((e) => e.cat));
    // a category, the favourites and a style narrow the list together; "All" takes the first three off
    const go = (o) => () => { Object.assign(S, { cat: null, sub: null, favOnly: false, recentOnly: false }, o); if (!Object.keys(o).length) { S.styles.clear(); S.collection = null; } renderCatalog(); };
    fill($('cats'),
      el('button', { text: 'All', class: !S.cat && !S.favOnly && !S.recentOnly ? 'on' : '', onclick: go({}) }),
      el('button', { text: '♥ Favourites', class: S.favOnly ? 'on' : '', title: 'The items you marked with ♥', onclick: () => go({ favOnly: !S.favOnly, cat: S.cat, sub: S.sub })() }),
      el('button', { text: 'Recent', class: S.recentOnly ? 'on' : '', title: 'The items you placed last', onclick: () => go({ recentOnly: !S.recentOnly })() }),
      ...catalog.categories.map((c) => el('button', { text: c.name, class: (S.cat === c.id ? 'on' : '') + (inMode.has(c.id) || S.favOnly || S.recentOnly ? '' : ' none'), onclick: go({ cat: S.cat === c.id ? null : c.id, favOnly: S.favOnly }) })));
    const cat = catalog.categories.find((c) => c.id === S.cat);
    const inCat = cat ? new Set(filtered({ style: true, cat: true }).filter((e) => e.cat === cat.id).map((e) => e.sub)) : null;
    fill($('subs'), ...(cat ? cat.subs.filter((s) => inCat.has(s.id) || S.sub === s.id).map((s) => el('button', { text: s.name, class: S.sub === s.id ? 'on' : '', onclick: () => { S.sub = S.sub === s.id ? null : s.id; renderCatalog(); } })) : []));
    // the styles of the pieces that could be shown
    fill($('styles'), ...(Cat.any && !S.recentOnly ? styleChips().map((s) => el('button', { text: s.name, class: S.styles.has(s.id) ? 'on' : '', title: s.count + ' pieces',
      onclick: () => { if (S.styles.has(s.id)) S.styles.delete(s.id); else S.styles.add(s.id); renderCatalog(); } })) : []));
    const chip = (key, all) => all.map(([id, name]) => el('button', { type: 'button', text: name, class: S[key] === id ? 'on' : '', 'aria-pressed': String(S[key] === id), onclick: () => { S[key] = S[key] === id ? null : id; renderCatalog(); } }));
    fill($('cat-mount'), ...chip('mount', root.VCLCatalogue.MOUNTS)); fill($('cat-bulk'), ...chip('bulk', root.VCLCatalogue.SIZES.map((s) => [s[0], s[1] + (s[0] === 'small' ? ' (up to 60 cm)' : s[0] === 'medium' ? ' (up to 1.5 m)' : '')])));
    renderCollections(); renderCompare();
    $('cat-grid').classList.toggle('on', S.shelf === 'grid'); $('cat-list').classList.toggle('on', S.shelf === 'list'); $('entries').setAttribute('data-view', S.shelf);
    const more = sized() || S.seenOnly || S.mount || S.bulk || S.styles.size || S.collection;
    $('cat-filters').classList.toggle('on', !!more);
    $('cat-filter-note').textContent = more ? [...S.styles, S.collection, S.mount, S.bulk].filter(Boolean).map((t) => String(t).replace(/_/g, ' ')).concat([['w', 'width'], ['d', 'depth'], ['h', 'height']].filter(([k]) => S.size[k] > 0).map(([k, n]) => n + ' ≤ ' + Math.round(S.size[k] * 100)), S.seenOnly ? 'seen in the game' : []).join(', ') : '';

    const key = JSON.stringify([S.premium, S.query, S.cat, S.sub, S.favOnly, S.recentOnly, [...S.styles], S.seenOnly, S.size, S.mount, S.bulk, S.sort, S.shelf, S.collection, S.collection ? S.collections[S.collection] : 0]), same = key === Shown.key, box = $('entries'), top = same ? box.scrollTop : 0, count = same ? Shown.n : 0;
    Shown.key = key; Shown.list = filtered(); Shown.n = 0; Shown.more = null;
    $('cat-count').textContent = Shown.list.length + ' / ' + catalog.entries.length;
    thumbs.clear(); fill(box);
    do moreEntries(); while (Shown.n < count && Shown.n < Shown.list.length);
    if (cards()[0]) cardsReach(cards()[0]);
    box.scrollTop = top;
    if (!Shown.list.length) {
      const wider = S.premium && !S.favOnly && !S.recentOnly && !S.collection ? filtered({ premium: true, style: true }).length : 0;
      box.appendChild(el('div', { class: 'hint', style: 'padding:10px', text: S.favOnly && !S.favs.size ? 'No favourites: click ♥ to the right of an item.' : (S.recentOnly && !S.query.trim() ? 'Nothing placed yet: the items you place are listed here.' : S.collection && !S.collections[S.collection].length ? 'This collection is empty: click + on a piece to put it in.' : 'No item matches.') }));
      if (wider) box.appendChild(el('button', { type: 'button', class: 'more', text: 'Look in the full catalogue (' + wider + ')', onclick: () => wholeCatalogue(true) }));
    }
  }

  // ---- inspector -------------------------------------------------------------------------------------
  function numberRow(text, value, step, onChange, unit) {
    const input = el('input', { type: 'number', step: String(step), value: String(value) });
    input.addEventListener('change', () => { const v = parseFloat(input.value.replace(',', '.')); if (Number.isFinite(v)) onChange(v); });
    input.addEventListener('keydown', (e) => e.stopPropagation());
    return el('div', { class: 'row' }, [el('label', { text: text + (unit ? ' (' + unit + ')' : '') }), input]);
  }
  function keepButtons(list) {
    const all = (k) => list.every((i) => i[k]);
    return [el('button', { class: 'tiny' + (all('locked') ? ' on' : ''), text: all('locked') ? 'Unlock' : 'Lock', title: 'A locked piece cannot be moved, changed or deleted by accident (K)', onclick: () => lock() }),
      el('button', { class: 'tiny', text: 'Hide', title: 'Out of sight for now, still in the project (H; Shift+H shows all)', onclick: hideSelected }),
      el('button', { class: 'tiny', text: 'Hide the others', title: 'Only the selection stays in sight on this level', onclick: hideOthers }),
      el('button', { class: 'tiny' + (all('second') ? ' on' : ''), text: 'Secondary', title: 'Decoration the home stays complete without (see "Technical weight"). Only a mark: the piece stays in the project.', onclick: () => mark('second') })];
  }
  function renderInspector() { inspect(); afterSelection(); }
  function inspect() {
    const box = $('inspector'), list = selected();
    if (!S.doc || (Garage.on() && Garage.inspect())) return;
    if (list.length === 0 && S.wsel !== null && wallOf(S.wsel)) return renderWallInspector(wallOf(S.wsel));
    if (list.length === 0 && (renderLift() || renderWindow())) return;
    if (list.length === 0 && S.tool === 'build') {
      fill(box, el('div', { class: 'item-title', text: 'Build' }),
        el('div', { class: 'hint', text: 'Press and drag on the plan to draw a partition between two points. It follows the grid, squares itself with the home, and sticks to the ends of the other partitions and to the limits of the home (Alt: free, Shift: right angle).' }),
        el('div', { class: 'hint', text: 'A partition is at least 1.5 m long. Click one to change it: its finish, its openings.' }),
        el('div', { class: 'hint', text: S.doc.walls.length + ' / ' + P.WALL.MAX_WALLS + ' partitions in this home.' }));
      return;
    }
    if (list.length === 0) {
      fill(box, el('div', { class: 'hint', text: 'Nothing selected. Click an item, or draw a box to select several (Shift adds to the selection).' }),
        el('div', { class: 'buttons' }, [el('button', { class: 'tiny', text: 'Select all', onclick: () => { const f = currentFloor(); S.sel = new Set(S.doc.items.filter((i) => onFloor(i, f) && !isHidden(i.id)).map((i) => i.id)); renderInspector(); draw(); } })]));
      return;
    }
    if (list.length === 1) {
      const it = list[0], e = defOf(it.model), f = currentFloor(), inGroup = P.Groups.of(S.groups, it.id) >= 0;
      const lit = (it.flags & P.FLAG.LIGHT) !== 0, colour = (it.flags & P.FLAG.COLOUR_MASK) >> P.FLAG.COLOUR_SHIFT;
      const set = (c) => applyChanges({ [it.id]: c });
      const flag = (bit, on) => set({ flags: on ? (it.flags | bit) : (it.flags & ~bit) });
      fill(box, 
        el('div', { class: 'item-title', text: e ? e.name : it.model }),
        el('div', { class: 'item-sub', text: it.model + (e ? [e.catName, e.subName].filter(Boolean).map((t) => ' · ' + t).join('') : ' · model not in the catalogue') }),
        e ? el('div', { class: 'item-sub', text: 'Size: ' + fr(e.max[0] - e.min[0]) + ' × ' + fr(e.max[1] - e.min[1]) + ' × ' + fr(e.max[2] - e.min[2]) + ' m' + (Cat.model(it.model, e).seen ? ' · seen in game' : ' · to check in game') }) : null,
        root.VCLCatalogue.useOf(it.model, e) ? el('div', { class: 'item-sub', text: root.VCLCatalogue.useText(root.VCLCatalogue.useOf(it.model, e)) + '.' }) : null,
        Cat.model(it.model, e).hidden ? el('div', { class: 'item-sub why', text: 'Not recommended: ' + Cat.model(it.model, e).hidden }) : null,
        numberRow('X', it.x, 0.01, (v) => set({ x: P.r2(v) }), 'm'),
        numberRow('Y', it.y, 0.01, (v) => set({ y: P.r2(v) }), 'm'),
        numberRow('Height', P.r2(it.z - f.z + (e ? e.min[2] : 0)), 0.01, (v) => set({ z: P.r2(f.z + v - (e ? e.min[2] : 0)) }), 'm'),
        numberRow('Angle', it.angle, 1, (v) => set({ angle: P.angle360(v) }), '°'),
        el('div', { class: 'buttons' }, [
          el('button', { class: 'tiny', text: '⟲ 90°', onclick: () => set(turned(it, 90)) }), el('button', { class: 'tiny', text: '⟳ 90°', onclick: () => set(turned(it, -90)) }),
          el('button', { class: 'tiny', text: 'Straighten', title: 'Align with the walls of the home', onclick: () => { const z = S.doc.zones[0]; const a = z ? z.angle || 0 : 0; set(turned(it, Math.round(((it.angle - a)) / 90) * 90 + a - it.angle)); } }),
          el('button', { class: 'tiny', text: 'To floor', onclick: () => set({ z: P.r2(f.z - (e ? e.min[2] : 0)) }) }),
          ...placeButtons(),
        ]),
        el('label', { class: 'check' }, [el('input', Object.assign({ type: 'checkbox', onchange: (ev) => flag(P.FLAG.GHOST, !ev.target.checked) }, (it.flags & P.FLAG.GHOST) ? {} : { checked: '' })), 'Collision in game']),
        el('label', { class: 'check' }, [el('input', Object.assign({ type: 'checkbox', onchange: (ev) => flag(P.FLAG.LIGHT, ev.target.checked) }, lit ? { checked: '' } : {})), 'Light on']),
        lit ? el('div', { class: 'swatches' }, P.LIGHT_COLOURS.map((c, i) => el('span', { class: 'swatch' + (i === colour ? ' on' : ''), title: c.name, style: 'background:rgb(' + c.rgb.join(',') + ')',
          onclick: () => set({ flags: (it.flags & ~P.FLAG.COLOUR_MASK) | (i << P.FLAG.COLOUR_SHIFT) }) }))) : null,
        lit ? el('label', { class: 'check' }, [el('input', Object.assign({ type: 'checkbox', onchange: (ev) => flag(P.FLAG.STRONG, ev.target.checked) }, (it.flags & P.FLAG.STRONG) ? { checked: '' } : {})), 'Strong light']) : null,
        e && e.models.length > 1 ? el('div', { class: 'row' }, [el('label', { text: 'Variant' }), (() => {
          const sel = el('select', {}, e.models.map((m) => el('option', Object.assign({ value: m, text: m.slice(-12) }, m === it.model ? { selected: '' } : {}))));
          sel.addEventListener('change', () => set({ model: sel.value }));
          return sel; })()]) : null,
        el('div', { class: 'buttons' }, [
          el('button', { class: 'tiny', text: 'Duplicate', onclick: duplicateSelected }),
          el('button', { class: 'tiny', text: 'Rows…', title: 'Rows and columns of copies, with a chosen space between them', onclick: askArray }),
          el('button', { class: 'tiny', text: 'Row ×3', title: 'Three copies side by side, edge to edge', onclick: () => addItems(P.series(it, e, 3, 0), true) }),
          el('button', { class: 'tiny danger', text: 'Delete', onclick: removeSelected }),
        ]),
        el('div', { class: 'buttons' }, keepButtons(list)),
        inGroup ? el('div', { class: 'hint', text: 'This item belongs to a group (you picked it alone with Ctrl+click). Click it without Ctrl to select the whole group.' }) : null);
      return;
    }
    const zone0 = S.doc.zones.find((z) => z.kind !== 'exterior') || S.doc.zones[0];
    const ext = P.extent(list.map((it) => P.footprint(defOf(it.model), it)), zone0 ? zone0.angle || 0 : 0);
    const grouped = S.groups.some((g) => g.some((id) => S.sel.has(id)));
    fill(box, 
      el('div', { class: 'item-title', text: wholeGroup() ? 'Group of ' + list.length + ' items' : list.length + ' items selected' }),
      el('div', { class: 'item-sub', text: 'Takes ' + fr(ext.w) + ' × ' + fr(ext.d) + ' m (width × depth, along the walls of the home)' }),
      el('div', { class: 'buttons' }, [
        wholeGroup() ? null : el('button', { class: 'tiny', text: 'Group', title: 'Keep these items together: one click selects them all (Ctrl+G)', onclick: groupSelected }),
        grouped ? el('button', { class: 'tiny', text: 'Ungroup', title: 'Separate the items again (Ctrl+Shift+G)', onclick: ungroupSelected }) : null]),
      el('div', { class: 'hint', text: 'Align' }),
      el('div', { class: 'buttons aligns' }, ALIGNS.map(([how, name, d]) => el('button', { type: 'button', class: 'tiny', title: name, 'aria-label': name, onclick: () => applyChanges(E.align(list, how, defOf, homeAngle(), S.groups)) }, [icon(d) || name]))),
      el('div', { class: 'hint', text: 'Distribute evenly' }),
      el('div', { class: 'buttons' }, [el('button', { class: 'tiny', text: 'Horizontally', onclick: () => applyChanges(P.distribute(list, 'x')) }), el('button', { class: 'tiny', text: 'Vertically', onclick: () => applyChanges(P.distribute(list, 'y')) }),
        el('button', { class: 'tiny', text: 'Same gaps ↔', title: 'The same free space between neighbours, along the width of the home', onclick: () => spreadSelected('x') }), el('button', { class: 'tiny', text: 'Same gaps ↕', title: 'The same free space between neighbours, along the depth of the home', onclick: () => spreadSelected('y') })]),
      el('div', { class: 'hint', text: 'Mirror' }),
      el('div', { class: 'buttons' }, [el('button', { class: 'tiny', text: 'Left / right', title: 'Exchange left and right (X). A model cannot be flipped: each piece is turned to face the other way.', onclick: () => mirrorSelected('x') }), el('button', { class: 'tiny', text: 'Front / back', title: 'Exchange front and back (Shift+X)', onclick: () => mirrorSelected('y') })]),
      el('div', { class: 'hint', text: 'Rotate the group' }),
      el('div', { class: 'buttons' }, [[-90, '⟳ 90°'], [-15, '⟳ 15°'], [15, '⟲ 15°'], [90, '⟲ 90°']].map(([d, t]) => el('button', { class: 'tiny', text: t, onclick: () => applyChanges(P.rotateGroup(list, d)) }))),
      el('div', { class: 'buttons' }, [
        el('button', { class: 'tiny', text: 'All to floor', title: 'Put every selected item on the floor of this level', onclick: () => {
          const f = currentFloor(), changes = {};
          for (const it of list) { const e = defOf(it.model); changes[it.id] = { z: P.r2(f.z - (e ? e.min[2] : 0)) }; }
          applyChanges(changes);
        } }),
        ...placeButtons(),
      ]),
      el('div', { class: 'buttons' }, [
        el('button', { class: 'tiny', text: 'Duplicate', onclick: duplicateSelected }),
        el('button', { class: 'tiny', text: 'Rows…', title: 'Rows and columns of copies, with a chosen space between them', onclick: askArray }),
        el('button', { class: 'tiny', text: 'Save as composition', onclick: saveComposition }),
        el('button', { class: 'tiny danger', text: 'Delete', onclick: removeSelected }),
      ]),
      el('div', { class: 'buttons' }, keepButtons(list)));
  }

  // ---- compositions ----------------------------------------------------------------------------------
  function saveComposition() {
    const list = selected();
    if (list.length < 2) return toast('Select at least two items.', true);
    const name = el('input', { type: 'text', value: 'Composition ' + (S.comps.length + 1), maxlength: '40' });
    name.addEventListener('keydown', (e) => e.stopPropagation());
    dialog([el('h3', { text: 'Composition name' }), name], [{ label: 'Cancel' }, { label: 'Save', cls: 'accent', run: () => {
      S.comps.push(P.makeComposition(name.value.trim() || 'Composition', list));
      store.set(KEY.comps, S.comps); renderCompositions(); toast('Composition saved in this browser.');
    } }]);
  }
  function renderCompositions() {
    const box = $('compositions');
    const rows = S.comps.map((c, i) => el('div', { class: 'pitem', draggable: 'true', title: 'Drag onto the plan to place it',
      ondragstart: (ev) => { ev.dataTransfer.setData('text/vcl-composition', String(i)); ev.dataTransfer.effectAllowed = 'copy'; } },
    [el('img', { class: 'setpic', src: setImage(c), alt: '', draggable: 'false' }), el('span', { class: 'ptext', text: c.name + '  (' + c.items.length + ')' }), el('span', {}, [
      el('button', { class: 'tiny', text: 'Place', onclick: () => placeComposition(c, S.view.cx, S.view.cy) }),
      el('button', { class: 'tiny', text: '⤓', title: 'Export this composition', onclick: () => download(c, c.name.replace(/[^\w-]+/g, '_') + '.vclcomposition.json') }),
      el('button', { class: 'tiny danger', text: '×', title: 'Delete', onclick: () => ask('Delete the composition "' + c.name + '"? What it placed in your homes stays.', 'Delete', () => { S.comps.splice(i, 1); store.set(KEY.comps, S.comps); renderCompositions(); }) })])]));
    fill(box, ...rows, rows.length ? null : el('div', { class: 'hint', text: 'Select several items, then "Save as composition", to reuse them in any home.' }));
    renderSets();
  }
  // The ready-made sets of one kind of room: dragged onto the plan, or put in the middle of the view.
  function renderSets() {
    const box = $('sets');
    if (!box) return;
    const rooms = P.Sets.rooms(), room = rooms.includes(S.setRoom) ? S.setRoom : rooms[0];
    fill(box, el('div', { class: 'hint', text: 'Ready-made rooms, as seen in the game: drag one onto the plan.' }),
      el('div', { class: 'chips' }, rooms.map((r) => el('button', { type: 'button', class: 'chip' + (r === room ? ' on' : ''), text: r, onclick: () => { S.setRoom = r; renderSets(); } }))),
      el('div', { class: 'setgrid' }, P.Sets.list(room).map((q) => el('div', { class: 'pitem setcard', draggable: 'true', title: 'Drag onto the plan to place it. ' + q.count + ' pieces, as they were seen together in the game.',
        ondragstart: (ev) => { ev.dataTransfer.setData('text/vcl-set', String(q.index)); ev.dataTransfer.effectAllowed = 'copy'; } },
      [el('img', { class: 'setpic', src: setImage(P.Sets.make(q.index)), alt: '', draggable: 'false' }), el('span', { text: q.name + '  (' + q.count + ')' }), el('button', { type: 'button', class: 'tiny', text: 'Place', onclick: () => placeComposition(P.Sets.make(q.index), S.view.cx, S.view.cy) })]))));
  }

  // ---- the home itself: finishes, entrance, names of the rooms ------------------------------------------------
  function setFinish(key, id) {
    if ((S.doc.finish[key] || null) === (id || null)) return;
    remember(); S.doc.finish = Finishes.choose(S.doc.finish, key, id); changed();
  }
  function renderFinishes() {
    const box = $('finishes');
    const rows = Finishes.KINDS.filter((k) => FIN[k.key].length || S.doc.finish[k.key]).map((k) => {
      const now = Finishes.chosen(FIN, S.doc.finish, k.key);
      const swatch = (r) => el('button', { type: 'button', class: 'swatch' + ((now ? now.id : null) === (r ? r.id : null) ? ' on' : '') + (r && !r.seen ? ' unseen' : '') + (r ? '' : ' none'),
        style: r && r.color ? 'background:' + r.color : '', title: r ? r.name + (r.known === false ? ' (not in this list)' : r.seen ? ', seen in the game' : ', ' + Finishes.UNSEEN) : 'Default look',
        'aria-label': k.name + ': ' + (r ? r.name : 'default'), onclick: () => setFinish(k.key, r ? r.id : null) });
      const match = k.key === 'walls' && now && now.styles && S.doc.walls.some((w) => w.style !== now.styles[0]) ? now.styles[0] : null;
      return el('div', { class: 'finish' }, [
        el('div', { class: 'finish-head' }, [el('span', { text: k.name }), el('b', { text: now ? now.name : k.pick ? 'None' : 'Default' }), now && !now.seen ? el('span', { class: 'tag', text: now.known ? Finishes.UNSEEN : 'not in this list' }) : null]),
        k.pick ? el('div', { class: 'row' }, [(() => {
          const rows = [{ id: '', name: 'None', seen: true }].concat(FIN[k.key], now && !now.known ? [now] : []);
          const list = el('select', { 'aria-label': k.name, onchange: (ev) => setFinish(k.key, ev.target.value || null) }, rows.map((r) => el('option', { value: r.id, text: r.name + (r.seen || r.known === false ? '' : ' (' + Finishes.UNSEEN + ')') })));
          list.value = now ? now.id : ''; return list;
        })()])
          : el('div', { class: 'swatches' }, [swatch(null), ...FIN[k.key].map(swatch), now && !now.known ? swatch(now) : null]),
        k.pick && now && !(S.doc.finish.walls || windowsNow().length) ? el('div', { class: 'hint warn', text: 'Needs finished walls: choose some above, or the game leaves it out.' }) : null,
        match ? el('button', { type: 'button', class: 'tiny', text: 'Give the partitions the same finish', title: finishName(match), onclick: () => { remember(); for (const w of S.doc.walls) w.style = match; S.wstyle = match; changed(); } }) : null]);
    });
    fill(box, ...(rows.length ? rows.concat(el('div', { class: 'hint', text: 'Colours on the plan and in 3D stand for the material. A dashed ring: ' + Finishes.UNSEEN + '.' }))
      : [el('div', { class: 'hint', text: 'The list of finishes is not installed: homes keep their default look.' })]));
  }
  // The entrance: where "Circulation" starts from and where the walk begins. Studio only.
  function setEntry(at) {
    if (at) {
      const f = currentFloor(), inHome = S.doc.zones.some((z) => z.kind !== 'exterior' && P.inside(z, at[0], at[1], f.z + 0.1, 0.3));
      if (!inHome) { toast('The entrance has to be in the home, or on one of its sides.', true); return false; }
      at = [P.r2(at[0]), P.r2(at[1])];
    }
    remember(); S.doc.entry = at; if (S.tool === 'entry') setTool('select'); changed();
    return true;
  }
  // The name of the room `r` of the level shown (one of S.rooms); an empty name takes it away.
  function nameRoom(r, name) {
    const f = currentFloor(), clean = P.roomName(name);
    if (clean === (r.name || '')) return;
    remember();
    const at = r.at || [r.x, r.y], here = (n) => { const m = P.rooms(Object.assign({}, S.doc, { names: [n] }), f).find((q) => q.name); return !!m && Math.abs(m.x - r.x) < 0.01 && Math.abs(m.y - r.y) < 0.01; };
    S.doc.names = S.doc.names.filter((n) => Math.abs(n.z - f.z) >= 0.5 || !here(n));
    if (clean) S.doc.names.push({ x: P.r2(at[0]), y: P.r2(at[1]), z: P.r2(f.z), name: clean });
    changed();
  }
  function renderRooms() {
    fill($('rooms'), ...S.rooms.map((r, i) => {
      const inp = el('input', { type: 'text', value: r.name || '', maxlength: String(P.ROOM_NAME), placeholder: 'Room ' + (i + 1), title: 'Name of this room, written on the plan', onchange: (e) => nameRoom(r, e.target.value) });
      inp.addEventListener('keydown', (e) => { e.stopPropagation(); if (e.key === 'Enter') e.target.blur(); });
      return el('div', { class: 'row' }, [inp, el('span', { class: 'muted', text: fr(r.area, 1) + ' m²' })]);
    }),
      ((w) => el('div', { class: 'way-in', id: 'way-in', 'data-way': w.way || '', 'data-fallback': w.fallback || '' }, [el('div', { class: 'row' }, [el('label', { text: 'Way in' }), el('b', { id: 'way-in-name', text: w.line })]), el('div', { class: 'hint', id: 'way-in-text', text: w.text })]))(wayIn()),
      el('div', { class: 'row' }, [el('label', { text: 'Entrance' }), el('span', { class: 'muted', text: S.doc.entry ? 'set by hand' : 'at the home origin' })]),
      ...['x', 'y'].map((name, k) => numberRow('Entrance ' + name, (S.doc.entry || [0, 0])[k], 0.05, (v) => { const at = (S.doc.entry || [0, 0]).slice(); at[k] = v; if (!setEntry(at)) renderRooms(); }, 'm')),
      el('div', { class: 'buttons' }, [
        el('button', { type: 'button', class: 'tiny' + (S.tool === 'entry' ? ' accent' : ''), text: S.tool === 'entry' ? 'Click on the plan…' : 'Set the entrance', title: 'Then click on the plan. "Circulation" and the walk start from there; the door of the game does not move.', onclick: () => { if (S.tool === 'entry') { setTool('select'); return; } if (S.mode !== '2d') setMode('2d'); setTool('entry'); } }),
        S.doc.entry ? el('button', { type: 'button', class: 'tiny', text: 'Back to the origin', onclick: () => setEntry(null) }) : null]),
      el('div', { class: 'hint', text: 'Names and entrance are for the Studio: the game does not show them.' }), ...liftRows());
  }
  function renderHome() { if (Garage.on()) return Garage.looks(); renderFinishes(); renderRooms(); }

  // ---- audit, floors, status -------------------------------------------------------------------------
  // Circulation on the level shown: can a person walk from the origin of the home (its entrance) to all of the
  // floor? A warning only: it is geometry computed here, not the game's collision, and it never stops an export.
  function crossLine() {
    const list = E.crossings(S.doc.walls);
    if (!list.length) return null;
    return el('div', { class: 'audit-line warn', id: 'audit-crossings' }, [el('span', { text: 'Partitions that cross' }), el('a', { text: list.length + ' (show)', title: 'Each is marked with an orange cross on the plan', onclick: () => {
      const c = list[0], w = wallOf(c.b), i = S.doc.floors.findIndex((f) => wallOnFloor(w, f));
      S.sel.clear(); S.wsel = c.b; if (i >= 0) S.floor = i;
      S.view.cx = c.x; S.view.cy = c.y; renderFloors(); renderInspector(); draw();
    } })]);
  }
  function walkLine() {
    let w;
    try { w = P.walk(S.doc, currentFloor(), defOf); } catch (e) { return null; }
    if (!w.area) return null;
    const total = w.islands.reduce((n, i) => n + i.area, 0);
    const text = w.entryBlocked ? 'entrance blocked' : w.islands.length ? plural(w.islands.length, 'area') + (w.narrow ? ' behind a passage too narrow (' : ' cut off (') + fr(total, 1) + ' m²)'
      : w.blocked.length ? plural(w.blocked.length, 'opening') + ' obstructed' : 'all reachable';
    return el('div', { class: 'audit-line ' + (w.ok && !w.blocked.length ? 'ok' : 'warn'), id: 'audit-walk',
      title: 'Whether a person 0.6 m wide can walk from the entrance to every part of this level, past the furniture and through the openings of the partitions. Computed here, not by the game.' },
    [el('span', { text: 'Circulation' }), el('span', { text: text })]);
  }
  // The pieces the game would leave out (P.twins), by name, and a click that puts them 13 cm aside (P.apart).
  function twinLine() {
    const list = P.twins(S.doc.items);
    if (!list.length) return null;
    const names = [...new Set(list.map((t) => defOf(t.item.model) ? defOf(t.item.model).name : t.item.model))];
    return el('div', { class: 'audit-line warn', id: 'audit-twins', title: 'The game builds one of two pieces of the same model that stand less than ' + P.SAME_SPOT * 100 + ' cm apart: ' + names.join(', ') },
      [el('span', { text: 'Same spot, left out by the game: ' + names.slice(0, 2).join(', ') + (names.length > 2 ? '...' : '') + (list.length > 1 ? ' (' + list.length + ')' : '') }),
        el('a', { text: 'move ' + P.ASIDE * 100 + ' cm aside', onclick: () => {
          const moves = P.apart(S.doc, defOf), ids = Object.keys(moves);
          if (!ids.length) return toast(LOCKED, true);
          S.sel = new Set(S.doc.items.filter((i) => moves[i.id]).map((i) => i.id)); applyChanges(moves);
        } })]);
  }
  // Sofas and armchairs without room for the feet (js/seats.js): seen in the game, nobody can sit on them.
  function seatLine() {
    const list = root.VCLSeats ? root.VCLSeats.tight(S.doc, defOf) : [];
    if (!list.length) return null;
    const name = (i) => defOf(i.model) ? defOf(i.model).name : i.model;
    return el('div', { class: 'audit-line warn', id: 'audit-seats', title: 'Less than ' + root.VCLSeats.ROOM * 100 + ' cm of free floor for the feet: the game may answer "There is no room to sit here". '
      + list.map((t) => name(t.item) + ': ' + Math.round(t.gap * 100) + ' cm (' + name(t.by) + ')').join(', ') },
    [el('span', { text: 'No room to sit' }), el('a', { text: list.length + ' (show)', onclick: () => { S.sel = new Set(list.map((t) => t.item.id)); renderInspector(); draw(); } })]);
  }
  function renderAudit() {
    if (Garage.on()) return Garage.audit();
    const a = S.audit, n = S.doc.items.length, most = P.roomFor(S.doc), box = $('audit');
    const pick = (set) => () => { S.sel = new Set(set); renderInspector(); draw(); };
    const unknown = S.doc.items.filter((i) => !defOf(i.model)).map((i) => i.id);
    fill(box, 
      el('div', { class: 'audit-line ' + (n > most ? 'bad' : 'ok'), id: 'audit-pieces', title: 'What this home holds in the game, where a home has ' + P.HOME_MOST + ' objects at most, all counted: its room, partitions, doors and furniture. The game shows the first pieces and keeps the others.' }, [el('span', { text: 'Pieces' }), el('span', { text: n + ' / ' + most })]),
      n > most ? el('div', { class: 'hint bad', text: P.keptText(n - most) }) : null,
      el('div', { class: 'audit-line ' + (P.weight(S.doc) > P.WEIGHT_SEEN ? 'warn' : 'ok'), id: 'audit-weight',
        title: 'Furniture, partitions, doors, walls, windows, floor, ceiling and lamps, counted as the game builds them: what it has to hold at once. The small vestibule behind a street door adds about 20 more. Homes of up to ' + P.WEIGHT_SEEN + ' objects were seen working in the game; heavier ones have not been tried.' },
      [el('span', { text: 'Weight in game' }), el('span', { text: P.weight(S.doc) + (P.weight(S.doc) > P.WEIGHT_SEEN ? ' (not tried)' : '') })]),
      el('div', { class: 'audit-line ' + (a.outside.size ? 'bad' : 'ok') }, [el('span', { text: 'Outside the home' }), a.outside.size ? el('a', { text: a.outside.size + ' (show)', onclick: pick(a.outside) }) : el('span', { text: '0' })]),
      el('div', { class: 'audit-line ' + (a.overlapping.size ? 'warn' : 'ok') }, [el('span', { text: 'Overlapping' }), a.overlapping.size ? el('a', { text: a.overlapping.size + ' (show)', onclick: pick(a.overlapping) }) : el('span', { text: '0' })]),
      a.floating.size ? el('div', { class: 'audit-line warn' }, [el('span', { text: 'In the air' }), el('a', { text: a.floating.size + ' (show)', title: 'Nothing holds these pieces: no floor, no furniture under them, no wall, no ceiling. "To floor" (End) or "On top" (T) puts them down.', onclick: pick(a.floating) })]) : null,
      el('div', { class: 'audit-line ' + (S.doc.entry ? 'ok' : 'warn'), id: 'audit-entry', title: 'Circulation and the walk start at the entrance. Without one set by hand, they start at the origin of the home.' }, [el('span', { text: 'Entrance' }), S.doc.entry ? el('span', { text: 'set' }) : el('a', { text: 'home origin (set it)', onclick: () => { if (S.mode !== '2d') setMode('2d'); setTool('entry'); } })]),
      twinLine(),
      seatLine(),
      walkLine(),
      crossLine(),
      ...doorLines(),
      ...windowLines(),
      liftLine(),
      unknown.length ? el('div', { class: 'audit-line warn' }, [el('span', { text: 'Models not in the catalogue' }), el('a', { text: unknown.length + ' (show)', onclick: pick(unknown) })]) : null,
      S.doc.walls.length ? el('div', { class: 'audit-line ' + (S.doc.walls.some((w) => !P.wallInside(S.doc.zones, w)) ? 'bad' : 'ok') }, [el('span', { text: 'Partitions' }),
        el('span', { text: S.doc.walls.length + ' / ' + P.WALL.MAX_WALLS + (S.doc.walls.some((w) => !P.wallInside(S.doc.zones, w)) ? ' (some outside)' : '') })]) : null,
      S.doc.walls.length && S.rooms.length ? el('div', { class: 'audit-line ok' }, [el('span', { text: 'Rooms on this level' }),
        el('span', { text: S.rooms.map((r) => fr(r.area, 1)).join(' + ') + ' m²' })]) : null,
      el('div', { class: 'hint', text: a.outside.size ? 'The game refuses any item placed outside the home.' : 'Overlaps are allowed, but check them in the 3D walk.' }),
      roomNote() ? el('div', { class: 'hint', text: roomNote() }) : null);
  }
  // ---- the technical weight --------------------------------------------------------------------------------------
  const RISK = { tried: ['ok', 'Like homes seen working in the game'], near: ['warn', 'Close to the heaviest home tried in the game'], untested: ['bad', 'Heavier than anything tried in the game: it may work, nobody knows'], refused: ['bad', 'Too many items: the game refuses it'] };
  const SHELL_PARTS = [['wall', 'Walls'], ['cladding', 'Stone and wood on the walls'], ['trim', 'Skirting boards and cornices'], ['window', 'Windows and glass'], ['curtain', 'Curtains and blinds'], ['solid', 'Slabs behind the walls', 'Solid: nobody walks through a wall'], ['hidden', 'Slabs not drawn', 'Behind a wall with openings'],
    ['floor', 'Floor slabs'], ['tile', 'Floor tiles'], ['ceiling', 'Ceiling'], ['lamp', 'Ceiling lights'], ['door', 'Front door']];
  function renderWeight() {
    if (Garage.on()) return Garage.weight();
    const w = E.weigh(S.doc, defOf, meshOf), risk = RISK[w.risk], after = RISK[w.riskAfter], ids = E.minor(S.doc, defOf).filter((id) => { const it = S.doc.items.find((i) => i.id === id); return it && !it.second; });
    const line = (name, value, title, cls) => el('div', { class: 'audit-line ' + (cls || ''), title: title || '' }, [el('span', { text: name }), el('span', { text: value })]);
    const scale = Math.max(w.limit * 1.25, w.total), pct = (n) => Math.min(100, n / scale * 100).toFixed(1) + '%';
    const setMarks = (list, on) => { const map = {}; for (const it of list) map[it.id] = { second: on }; applyChanges(map); };
    const choose = (fn) => () => { S.sel = new Set(S.doc.items.filter(fn).map((i) => i.id)); S.wsel = null; renderInspector(); draw(); };
    fill($('weight'),
      el('div', { class: 'wbar', role: 'img', 'aria-label': w.total + ' objects, ' + w.limit + ' tried in the game' }, [el('i', { class: risk[0], style: 'width:' + pct(w.total) }), w.second ? el('i', { class: 'after', style: 'width:' + pct(w.after) }) : null, el('b', { style: 'left:' + pct(w.limit), title: 'The heaviest home seen working in the game: ' + w.limit + ' objects' })]),
      line('Objects in game', w.total + ' / ' + w.limit + ' tried', 'What the game has to hold at once. Homes of up to ' + w.limit + ' objects were seen working; more has not been tried.', risk[0]),
      el('div', { class: 'hint ' + risk[0], id: 'weight-risk', text: risk[1] + '.' }),
      line('Furniture', plural(w.items, 'piece')), line('Partitions', plural(w.panels, 'panel') + (w.cores ? ' + ' + w.cores + ' not drawn' : ''), 'The panels not drawn are inside finished partitions: they stop a person.'),
      w.doors ? line('Inner doors', plural(w.doors, 'object'), 'A leaf, and its frame where the partition has none') : null,
      line('Room of its own', plural(w.shell, 'object'), 'Counted piece by piece, as the game builds it'),
      w.shell ? el('details', { class: 'wtop', id: 'weight-shell' }, [el('summary', { text: 'What the room is made of' }), ...SHELL_PARTS.filter(([k]) => w.parts[k]).map(([k, name, title]) => line(name, String(w.parts[k]), title))]) : null,
      w.plain.length ? el('div', { class: 'hint warn', id: 'weight-plain', text: 'A room this large would take too many pieces: the game leaves its ' + w.plain.join(' and its ') + ' plain.' }) : null,
      w.lights ? line('Lamps on', String(w.lights), 'Pieces of furniture that are lit') : null,
      line('Build work', plural(w.total, 'object') + ', ' + plural(w.models, 'model'), 'What the game creates one after the other, and the different models it has to load first. How long it takes was not measured.'),
      line('Complexity', w.shaped ? Math.round(w.triangles / 1000) + ' k triangles' + (w.shaped < w.items ? ' (' + w.shaped + ' of ' + w.items + ' shapes read)' : '') : 'open the 3D view to read it', 'Triangles of the real shapes already read here. No limit is known for it: use it to compare.'),
      w.heaviest.length ? el('details', { class: 'wtop' }, [el('summary', { text: 'Heaviest shapes' }), ...w.heaviest.map((m) => { const d = defOf(m.model); return el('div', { class: 'audit-line' }, [el('a', { text: (d ? d.name : m.model) + (m.count > 1 ? ' ×' + m.count : ''), onclick: choose((i) => i.model === m.model) }), el('span', { text: Math.round(m.triangles / 1000) + ' k' })]); })]) : null,
      el('label', { class: 'check', title: 'Written in the project with the marks. No piece is ever taken out of it.' }, [el('input', Object.assign({ type: 'checkbox', id: 'weight-lighter', onchange: (e) => { remember(); S.doc.lighter = e.target.checked; changed(); } }, S.doc.lighter ? { checked: '' } : {})), 'Lighter in game']),
      line('Secondary pieces', String(w.second), 'Decoration the home stays complete without'),
      w.second ? el('div', { class: 'hint ' + after[0], text: 'Without them: ' + w.after + ' objects. ' + after[1] + '.' }) : null,
      el('div', { class: 'buttons' }, [
        ids.length ? el('button', { type: 'button', class: 'tiny', text: 'Mark ' + plural(ids.length, 'small thing'), title: 'Ornaments, books, tableware... never a lamp that is on, a locked piece or something that carries another. Undo takes it back.', onclick: () => setMarks(S.doc.items.filter((i) => ids.includes(i.id)), true) }) : null,
        w.second ? el('button', { type: 'button', class: 'tiny', text: 'Show them', onclick: choose((i) => i.second) }) : null,
        w.second ? el('button', { type: 'button', class: 'tiny', text: 'Unmark all', onclick: () => setMarks(S.doc.items.filter((i) => i.second), false) }) : null]),
      el('div', { class: 'hint', text: 'These are marks only: every piece stays in the project and is still sent. The game does not leave the secondary pieces out yet.' }));
  }
  function renderFloors() {
    const box = $('floors');
    fill(box, el('div', { class: 'title', text: 'Levels' }),
      ...Garage.levels([...S.doc.floors.map((f, i) => ({ f, i })).reverse().map(({ f, i }) => el('button', { class: 'tiny' + (i === S.floor ? ' on' : ''), text: f.name,
        title: 'Floor ' + fr(f.z) + ' m from the origin, height ' + fr(f.height) + ' m', onclick: () => { S.floor = i; S.sel.clear(); renderFloors(); renderInspector(); renderStatus(); draw(); if (view3d && view3d.active()) view3d.show(view3d.mode()); } })),
      el('button', { class: 'tiny', text: '+ level', title: 'Add a level above', onclick: () => {
        const top = S.doc.floors[S.doc.floors.length - 1] || { z: 0, height: 2.8 };
        S.doc.floors.push({ name: 'Level ' + (S.doc.floors.length + 1), z: P.r2(top.z + top.height), height: top.height });
        const z = S.doc.zones.find((q) => q.kind !== 'exterior');
        if (z && z.zmax < top.z + top.height * 2) z.zmax = P.r2(top.z + top.height * 2);
        S.floor = S.doc.floors.length - 1; changed();
      } })]));
  }
  function renderStatus() {
    $('st-count').textContent = S.doc.items.length + ' item' + (S.doc.items.length === 1 ? '' : 's')
      + (S.doc.walls.length ? ' · ' + S.doc.walls.length + ' partition' + (S.doc.walls.length === 1 ? '' : 's') : '') + ' · ' + S.doc.property.name;
    if (Garage.on()) $('st-count').textContent = Garage.count();
    $('st-saved').textContent = (S.name ? '"' + S.name + '" · ' : '') + (S.dirty ? 'modified (automatic copy made)' : !S.name && (S.doc.items.length || S.doc.villa) ? 'not saved yet' : 'up to date');
    const top = $('top-state');
    top.textContent = S.dirty ? 'Modified' : !S.name && (S.doc.items.length || S.doc.villa) ? 'Not saved yet' : 'Up to date'; top.setAttribute('data-dirty', S.dirty ? '1' : '0'); top.setAttribute('data-new', !S.dirty && !S.name && S.doc.items.length ? '1' : '0');
    // the floor area of the home on the level shown (its limits, not a survey)
    const f = currentFloor(), area = S.doc.zones.filter((z) => z.kind !== 'exterior' && f.z >= z.zmin - 0.5 && f.z < z.zmax).reduce((a, z) => a + 4 * z.hx * z.hy, 0);
    $('st-area').textContent = area > 0 ? fr(area, 1) + ' m² on this level' : '';
    renderGridStatus();
  }
  function renderGridStatus() {
    $('st-grid').textContent = 'grid ' + Math.round(S.step * 100) + ' cm' + (S.grid ? '' : ' (free)') + (S.magnet ? ' · snap' : '');
  }
  function renderPropertySelect() {
    const sel = $('property');
    const known = templates.some((t) => t.property.id === S.doc.property.id);
    const surveyed = (id) => { const u = unitOf(id); return u && !u.building.verified ? ' (surveyed, not seen in game)' : ''; };
    fill(sel, ...templates.map((t) => el('option', Object.assign({ value: t.property.id, text: t.property.name + surveyed(t.property.id) }, t.property.id === S.doc.property.id ? { selected: '' } : {}))),
      known ? null : el('option', { value: '__free', text: S.doc.property.name + (unitOf(S.doc.property.id) ? ' (not in the chosen layout)' : ''), selected: '' }),
      el('option', { value: '__new', text: '+ New apartment…' }));
    $('btn-buildings').hidden = buildings.length === 0;
  }

  // ---- files and local projects ----------------------------------------------------------------------
  function download(value, name) {
    const url = URL.createObjectURL(new Blob([JSON.stringify(value)], { type: 'application/json' }));
    const a = el('a', { href: url, download: name });
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  }
  // A share file counts the pieces from 1, the Studio from 0.
  const groupsOf = (share) => share.studio.groups.map((g) => g.map((i) => i - 1));
  const groupsFor = (groups) => (groups || []).map((g) => g.map((i) => i + 1));
  function openFile(file) {
    if (file.size > window.VCLShare.MAX_BYTES) return toast(window.VCLShare.MESSAGES.too_large, true);
    const reader = new FileReader();
    reader.onerror = () => toast('This file could not be read. Check that it still exists, then try again.', true);
    // whatever is wrong in a file, it is said: an error here would leave the page without a word
    reader.onload = () => { try { read(); } catch (e) { toast(P.MESSAGES.damaged, true); } };
    const read = () => {
      let data;
      try { data = JSON.parse(String(reader.result)); } catch (e) { return toast(window.VCLShare.MESSAGES.not_json, true); }
      // a share file (.vcl): read strictly, then opened as a project with its name and groups
      const Share = window.VCLShare;
      if (Share && Share.looksLike(data)) {
        const got = Share.parse(String(reader.result));
        if (!got.ok) return offerRepair(data.project, got.message, data.meta && data.meta.name);
        load(got.share.project, false, { groups: groupsOf(got.share), name: got.share.meta.name });
        return toast('"' + got.share.meta.name + '" opened: ' + plural(got.share.project.items.length, 'item') + (got.share.meta.author ? ', by ' + got.share.meta.author : '') + '.');
      }
      if (P.checkComposition(data)) { S.comps.push(data); store.set(KEY.comps, S.comps); renderCompositions(); return toast('Composition "' + data.name + '" added.'); }
      // the game's own storage file: projects exported from the game are in vcl_studio.outbox
      const box = data && data[data.vcl_trial && data.vcl_trial.on === true ? 'vcl_studio_trial' : 'vcl_studio'], out = box && box.outbox;
      if (out && typeof out === 'object') {
        const list = Object.values(out).map(P.unpack).filter((p) => P.check(p).ok);
        if (!list.length) return toast('This game file contains no exported home.', true);
        if (list.length === 1) { load(list[0]); return toast('Home "' + list[0].property.name + '" loaded from the game.'); }
        return dialog([el('h3', { text: 'Which home to open?' }), el('div', { class: 'plist' }, list.map((p) => el('div', { class: 'pitem' }, [el('span', { text: p.property.name + '  (' + plural(p.items.length, 'item') + ')' }),
          el('button', { class: 'tiny', text: 'Open', onclick: () => { load(p); closeDialog(); } })])))]);
      }
      const res = P.check(data);
      if (!res.ok) return offerRepair(data, P.MESSAGES[res.code] || 'Project refused.');
      load(data);
      toast('Project "' + data.property.name + '" opened: ' + plural(data.items.length, 'item') + '.');
    };
    reader.readAsText(file);
  }
  // A damaged project: what can still be read of it is counted, then opened as unsaved work when that is wanted (js/library.js).
  // The damaged one is left as it is.
  function offerRepair(data, why, name) {
    const whole = GD.rescue(data);                          // a garage: its plan alone says everything
    if (whole && P.check(whole).ok) { load(whole, false, { dirty: true }); toast('This ' + (whole.villa ? 'villa' : 'garage') + ' was damaged: it is open again from its plan. Look at it, then save it.', true); return true; }
    const r = data && data.property && (data.property.id === GD.ID || data.property.id === VD.ID) ? null : Library.repair(data);
    if (!r || !(r.items[0] + r.walls[0])) { toast(why, true); return false; }
    const line = (n, one, many) => n[0] + n[1] ? plural(n[0], one) + (n[1] ? ' (' + n[1] + ' lost)' : '') : '';
    dialog([el('h3', { text: 'This project is damaged' }),
      el('div', { class: 'note warn', text: 'What can still be read: ' + [line(r.items, 'piece'), line(r.walls, 'partition')].filter(Boolean).join(' and ') + '.' + (r.other.length ? ' Back to their default: ' + r.other.join(', ') + '.' : '') }),
      el('div', { class: 'hint', text: 'It opens as a new, unsaved plan. The damaged one is not changed.' })],
    [{ label: 'Cancel' }, { label: 'Open what is left', cls: 'accent', run: () => {
      const to = Library.cleanName(String(name || r.project.property.name || '')) || 'Plan';
      load(r.project, false, { dirty: true, name: Library.freeName(projectsKept(), to.slice(0, Library.NAME - 11).trim() + ' (repaired)') });
      toast('The plan is open. Look at it, then save it.');
    } }]);
    return true;
  }
  // Saved projects: { name: { saved, project, groups, versions: [{ saved, project, groups }] } }. Each save keeps
  // the state it replaces as a version (the last VERSIONS of them), so a save can be taken back.
  function saveLocal(as) {
    if (DEMO) { toast('This is a demonstration page: nothing is saved.', true); return false; }
    const all = store.get(KEY.projects, {});
    const name = Library.cleanName((typeof as === 'string' && as.trim()) || S.name || S.doc.property.name) || 'Untitled';
    const entry = { saved: new Date().toISOString(), project: GD.pack(S.doc), groups: groupIndexes() };
    const prev = all[name];
    let versions = (prev && Array.isArray(prev.versions)) ? prev.versions : [];
    if (prev && prev.project && JSON.stringify(prev.project) !== JSON.stringify(entry.project)) {
      versions = [{ saved: prev.saved, project: prev.project, groups: prev.groups || [] }].concat(versions).slice(0, VERSIONS);
    }
    all[name] = Object.assign(entry, { versions });
    let ok = store.set(KEY.projects, all);
    if (!ok && versions.length) { all[name].versions = []; ok = store.set(KEY.projects, all); }      // the browser is full: the versions go first
    if (ok) { S.name = name; S.dirty = false; changed(true); toast('Project "' + name + '" saved in this browser.'); }
    else toast('The browser refused to save. Use "Export" to keep a file.', true);
    return ok;
  }
  // ---- the library: every project of this browser as a card (js/library.js) ------------------------------------
  // a date kept in the world's time, as the clock of this computer shows it
  const when = (t) => { const d = new Date(t || ''), two = (n) => String(n).padStart(2, '0'); return Number.isFinite(d.getTime()) ? d.getFullYear() + '-' + two(d.getMonth() + 1) + '-' + two(d.getDate()) + ' ' + two(d.getHours()) + ':' + two(d.getMinutes()) : '(no date)'; };
  const contents = (p) => GD.isGarage(p) ? GD.words(p) + ((p.items || []).length ? ', ' + plural(p.items.length, 'item') : '') : (p.parking ? 'with a parking level, ' : '') + plural((p.items || []).length, 'item') + ((p.walls || []).length ? ', ' + plural(p.walls.length, 'partition') : '');
  const projectsKept = () => { const v = store.get(KEY.projects, {}); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; };
  const libraryKept = () => { const v = store.get(KEY.library, {}); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; };
  const planImage = (project) => GD.isGarage(project) ? Garage.image(project) : Library.imageUrl(Library.picture(project, { defOf, symbols: Symbols, colourOf: (e) => Shapes.CSS[e ? e.cat : 'other'] || Shapes.CSS.other, wallOf: finishColour, floor: Finishes.look(FIN, project.finish).floor }));
  // the picture of a composition: its pieces alone, made once
  const setImages = new Map();
  function setImage(c) {
    const key = JSON.stringify(c.items);
    if (!setImages.has(key)) { let url = ''; try { url = Library.imageUrl(Library.picture(Library.ofComposition(c), { width: 200, height: 130, defOf, symbols: Symbols, colourOf: (e) => Shapes.CSS[e ? e.cat : 'other'] || Shapes.CSS.other })); } catch (e) { url = ''; } setImages.set(key, url); }
    return setImages.get(key);
  }
  function touch(name) { const x = libraryKept(); x.opened = Object.assign({}, x.opened, { [name]: new Date().toISOString() }); store.set(KEY.library, x); }
  function openKept(entry, name) {
    if (!entry || !P.check(entry.project).ok) { offerRepair(entry && entry.project, 'This saved project is damaged, and nothing of it can be read.', name); return false; }
    load(entry.project, false, { groups: entry.groups, name }); touch(name); closeDialog(); toast('Project "' + name + '" opened.');
    return true;
  }
  const NO_ROOM = 'The browser has no room left for this. Nothing was changed: export or delete older projects first.';
  // A project file read as text, kept as a new project: nothing that exists is replaced. { ok, name } or { ok, why }.
  function importText(text) {
    let data;
    try { data = JSON.parse(text); } catch (e) { return { ok: false, why: 'not a readable file' }; }
    const Share = root.VCLShare;
    let project = data, groups = [], name = '';
    if (Share && Share.looksLike(data)) {
      const got = Share.parse(text);
      if (!got.ok) return { ok: false, why: got.message };
      project = got.share.project; groups = groupsOf(got.share); name = got.share.meta.name;
    }
    const res = P.check(project);
    if (!res.ok) return { ok: false, why: (P.MESSAGES[res.code] || 'refused') + (Library.repair(project) ? ' "Open a file" can open what is left of it.' : '') };
    const all = projectsKept(), to = Library.freeName(all, name || project.property.name);
    all[to] = { saved: new Date().toISOString(), project, groups, versions: [] };
    return store.set(KEY.projects, all) ? { ok: true, name: to } : { ok: false, why: NO_ROOM };
  }
  function importFiles(files) {
    const list = Array.from(files || []), done = [], bad = [];
    let left = list.length;
    for (const file of list) {
      const reader = new FileReader();
      const next = (r) => {
        if (r.ok) done.push(r.name); else bad.push(file.name + ' (' + r.why + ')');
        if (--left) return;
        showProjects();
        toast((done.length ? plural(done.length, 'project') + ' imported: ' + done.join(', ') + '. ' : '') + (bad.length ? 'Not imported: ' + bad.join('; ') : ''), bad.length > 0);
      };
      reader.onload = () => { let r; try { r = importText(String(reader.result)); } catch (e) { r = { ok: false, why: P.MESSAGES.damaged }; } next(r); };
      reader.onerror = () => next({ ok: false, why: 'it could not be read' });
      if (file.size > root.VCLShare.MAX_BYTES) next({ ok: false, why: root.VCLShare.MESSAGES.too_large }); else reader.readAsText(file);
    }
  }
  function exportKept(name, entry) {
    const Share = root.VCLShare, now = new Date().toISOString();
    const res = Share ? Share.wrap(entry.project, { meta: { name, created: entry.saved, modified: now, app: 'VCL Studio' }, method: 'free', groups: groupsFor(entry.groups) }) : { ok: false };
    if (!res.ok) return toast('This project cannot be exported.', true);
    download(res.share, Share.fileName(res.share));
    toast('"' + name + '" downloaded as a .vcl file.');
  }
  const LV = { query: '', fav: false };                       // what the library is showing
  function showProjects() {
    const as = el('input', { type: 'text', value: S.name || S.doc.property.name, maxlength: String(Library.NAME), title: 'Name of the project' });
    as.addEventListener('keydown', (e) => e.stopPropagation());
    const grid = el('div', { class: 'pgrid' }), count = el('span', { class: 'muted' });
    const search = el('input', { type: 'search', placeholder: 'Search a project…', title: 'Search by name or home' });
    search.value = LV.query;
    search.addEventListener('keydown', (e) => e.stopPropagation());
    search.addEventListener('input', () => { LV.query = search.value; draw2(); });
    const sort = el('select', { title: 'Order of the projects' }, Object.keys(Library.SORTS).map((k) => el('option', { value: k, text: Library.SORTS[k] })));
    sort.value = Library.SORTS[libraryKept().sort] ? libraryKept().sort : 'recent';
    sort.addEventListener('change', () => { const x = libraryKept(); x.sort = sort.value; store.set(KEY.library, x); draw2(); });
    const fav = el('button', { type: 'button', class: LV.fav ? 'on' : '', text: 'Favourites', title: 'Only the projects marked with a heart', onclick: () => { LV.fav = !LV.fav; fav.className = LV.fav ? 'on' : ''; draw2(); } });
    const back = () => showProjects();

    const rename = (c) => {
      const to = el('input', { type: 'text', value: c.name, maxlength: String(Library.NAME) });
      to.value = c.name;
      to.addEventListener('keydown', (e) => e.stopPropagation());
      dialog([el('h3', { text: 'Rename "' + c.name + '"' }), to], [{ label: 'Cancel', run: back }, { label: 'Rename', cls: 'accent', run: () => {
        const r = Library.rename(projectsKept(), libraryKept(), c.name, to.value);
        if (r.ok) {
          if (!store.set(KEY.projects, r.all)) toast(NO_ROOM, true);
          else { store.set(KEY.library, r.extra); if (S.name === c.name) { S.name = r.name; changed(!S.dirty); } }
        } else toast(r.code === 'taken' ? 'Another project already has this name.' : 'A project needs a name.', true);
        back();
      } }]);
    };
    const remove = (c) => dialog([el('h3', { text: 'Delete "' + c.name + '"?' }), el('div', { text: contents(c.entry.project) + (c.versions.length ? ', with ' + plural(c.versions.length, 'earlier version') : '') + '.' }),
      el('div', { class: 'hint', text: 'Its last state stays for a while under "Put aside" in this library. The earlier versions are deleted for good. Export it first if you want to keep a file.' })],
    [{ label: 'Cancel', run: back }, { label: 'Delete', cls: 'danger', run: () => {
      const r = Library.remove(projectsKept(), libraryKept(), c.name);
      if (c.ok) putAside(c.entry.project, c.entry.groups, c.name, 'deleted');
      store.set(KEY.projects, r.all); store.set(KEY.library, r.extra);
      if (S.name === c.name) { S.name = null; S.dirty = true; changed(); }
      back(); toast('"' + c.name + '" deleted.');
    } }]);

    const tile = (c) => el('div', { class: 'pcard' + (c.name === S.name ? ' on' : '') + (c.ok ? '' : ' bad') }, [
      el('button', { type: 'button', class: 'ppic', title: c.ok ? 'Open "' + c.name + '"' : 'Damaged', onclick: () => openKept(c.entry, c.name) }, [c.ok ? el('img', { src: planImage(c.entry.project), alt: '', decoding: 'sync' }) : el('span', { text: 'Damaged project' })]),
      el('div', { class: 'phead' }, [el('b', { text: c.name }),
        el('span', { class: 'fav' + (c.fav ? ' on' : ''), text: '♥', title: 'Favourite', role: 'button', onclick: () => {
          const x = libraryKept(); x.fav = Object.assign({}, x.fav); if (x.fav[c.name]) delete x.fav[c.name]; else x.fav[c.name] = 1; store.set(KEY.library, x); draw2(); } })]),
      el('div', { class: 'muted', text: (c.home && c.home !== c.name ? c.home + ' · ' : '') + fr(c.area, c.area % 1 ? 1 : 0) + ' m² · ' + (c.ok ? contents(c.entry.project) : '') }),
      el('div', { class: 'muted', text: 'Saved ' + when(c.saved) + (c.name === S.name ? ' · open now' : '') }),
      el('div', { class: 'buttons' }, [
        el('button', { type: 'button', class: 'tiny accent', text: c.ok ? 'Open' : 'Repair…', onclick: () => openKept(c.entry, c.name) }),
        el('button', { type: 'button', class: 'tiny', text: 'Duplicate', onclick: () => { const r = Library.duplicate(projectsKept(), c.name, new Date().toISOString()); if (r && store.set(KEY.projects, r.all)) draw2(); else toast(NO_ROOM, true); } }),
        el('button', { type: 'button', class: 'tiny', text: 'Rename', onclick: () => rename(c) }),
        c.ok ? el('button', { type: 'button', class: 'tiny', text: 'Export', title: 'Download it as a .vcl file', onclick: () => exportKept(c.name, c.entry) }) : null,
        el('button', { type: 'button', class: 'tiny danger', text: 'Delete', onclick: () => remove(c) })]),
      c.versions.length ? el('details', { class: 'pversions' }, [el('summary', { text: plural(c.versions.length, 'earlier version') }), ...c.versions.map((v) => el('div', { class: 'pitem version' }, [
        el('span', { class: 'ptext muted', text: when(v.saved) + ' · ' + contents(v.project || {}) }),
        el('span', { class: 'pbuttons' }, [el('button', { type: 'button', class: 'tiny', text: 'Open this version', title: 'Opens it; nothing is replaced until you save', onclick: () => openKept(v, c.name) })])]))]) : null]);
    const draw2 = () => {
      const all = projectsKept(), rows = Library.list(all, libraryKept(), { query: LV.query, sort: sort.value, fav: LV.fav }), total = Object.keys(all).length;
      count.textContent = rows.length === total ? plural(total, 'project') : rows.length + ' of ' + plural(total, 'project');
      fill(grid, ...(rows.length ? rows.map(tile) : [el('div', { class: 'hint pempty', text: total ? 'No project matches.' : 'No saved project yet: give the open one a name above, and save it.' })]));
    };
    draw2();
    const aside = (store.get(KEY.aside, []) || []).filter((r) => r && r.project && P.check(r.project).ok);
    dialog([el('h3', { text: 'My projects' }),
      el('div', { class: 'row wide' }, [el('label', { text: 'Save the open project as' }), as, el('button', { type: 'button', class: 'accent', text: 'Save', onclick: () => { closeDialog(); saveLocal(as.value); } })]),
      el('div', { class: 'ptools' }, [search, sort, fav, count, el('span', { class: 'spacer' }),
        el('button', { type: 'button', text: 'Import .vcl…', title: 'Add project files (.vcl or .json) to this library; nothing is replaced', onclick: () => $('file-import').click() })]),
      grid,
      aside.length ? el('details', { class: 'pasides' }, [el('summary', { text: 'Put aside (' + aside.length + '): work that was replaced or deleted before it was saved' }),
        ...aside.map((r) => el('div', { class: 'pitem paside' }, [el('img', { src: planImage(r.project), alt: '' }),
          el('span', { class: 'ptext' }, [el('b', { text: r.name }), el('span', { class: 'muted', text: contents(r.project) + ' · ' + (r.why === 'deleted' ? 'deleted ' : 'replaced ') + when(r.at) })]),
          el('span', { class: 'pbuttons' }, [el('button', { type: 'button', class: 'tiny', text: 'Open', title: 'Opens it as unsaved work', onclick: () => { load(r.project, false, { groups: r.groups, dirty: true }); closeDialog(); toast('"' + r.name + '" is back. Save it to keep it.'); } })])]))]) : null,
      el('div', { class: 'hint', text: 'Projects stay in this browser, on this PC. Each save keeps the state it replaces: the last ' + VERSIONS + ' versions of a project can be opened again. The open plan is copied after every change, and comes back when the page is closed and opened again. "Export" gives a file to keep or to pass on.' })],
    null, 'lib');
  }
  // ---- direct link with the game (only when the page comes from studio/serve.py) ---------------------------
  const Game = { on: false };
  const UNSURE = 'VCL Studio could not check whether the game is running (the list of programs could not be read). Nothing was written: try again.';
  async function gameState() {
    const r = await fetch('/api/game', { cache: 'no-store' });
    if (!r.ok) throw new Error('http ' + r.status);
    return r.json();
  }
  // Real shapes built from the user's own game files (studio/models, optional) and the catalogue preview.
  let preview = null;
  function shapesInit() {
    const Meshes = root.VCLMeshes;
    if (root.VCLPreview && $('preview')) { try { preview = root.VCLPreview($('preview'), $('preview-caption')); } catch (e) { preview = null; } }
    if (!Meshes) return;
    let timer = 0;
    Meshes.onLoad(() => {
      if (timer) return;
      timer = setTimeout(() => { timer = 0; if (view3d && view3d.active()) view3d.refresh(); }, 150);
    });
    Meshes.init().then((n) => {
      const note = $('shape-note');
      if (note && n > 0) note.textContent = n + ' real shapes from your game files, simplified volumes for the others.';
    });
  }

  // Nothing is ever sent through a server started before an update: it would write the projects in the old form, which
  // the game may refuse with the whole file. Asked again until it is recent enough: it may have been restarted.
  async function serverIsOld() {
    if (!(Game.link >= 2)) { const s = await gameState(); Game.link = (s && Number(s.link)) || 0; }
    return Game.link < 2;
  }
  async function api(path, body) {
    if (body !== undefined && await serverIsOld()) return { status: 409, res: { ok: false, code: 'old_server', error: OLD } };
    const r = await fetch(path, body === undefined ? { cache: 'no-store' }
      : { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-VCL-Studio': '1' }, body: JSON.stringify(body) });
    let res = null;
    try { res = await r.json(); } catch (e) { res = null; }
    return { status: r.status, res };
  }
  const DOWN = 'The link with the game is not responding. Restart the Studio (Start-VCL-Studio.cmd).';
  // A local server started before an update keeps running its old code: it knows neither revisions nor backups.
  const OLD = 'The Studio\'s local server is older than this page: close its window and start the Studio again (Start-VCL-Studio.cmd). Nothing was sent.';
  // What the open project was started from: the revision of the game's export, per home.
  function baseOf(id) { const all = store.get(KEY.base, {}) || {}; return all[id] && typeof all[id].rev === 'string' ? all[id] : null; }
  function setBase(id, rev) { const all = store.get(KEY.base, {}) || {}; if (rev) all[id] = { rev, at: new Date().toISOString() }; else delete all[id]; store.set(KEY.base, all); }

  // Without its link to the game the Studio says so, in one place, and how to set it (js/welcome.js); everything else works.
  function unlinked(why) {
    Game.on = false; Game.why = why;
    for (const id of ['btn-from-game', 'btn-to-game', 'btn-backups']) $(id).hidden = true;
    $('btn-link').hidden = false; $('btn-link').onclick = showLink; $('btn-export').classList.add('accent');
  }
  function showLink() {
    dialog(root.VCLWelcome.linkBody(el, Game.why), [{ label: 'Close' }, { label: 'Export the plan', run: exportProject }].concat(Game.why === 'file' ? [] : [{ label: 'Try again', cls: 'accent', run: async () => { await gameInit(); if (Game.on) toast('The Studio is linked with your game.'); else showLink(); } }]));
  }
  async function gameInit() {
    if (typeof location === 'undefined' || !$('btn-from-game')) return;
    if (location.protocol === 'file:') return unlinked('file');
    if (!/^https?:$/.test(location.protocol) || typeof fetch !== 'function') return;
    try {
      const s = await gameState();
      if (!s || typeof s.ok !== 'boolean') return;
      Game.link = Number(s.link) || 0;
      if (s.ok && Game.link < 2) toast(OLD, true);
      if (s.ok && (s.place === 'unset' || s.place === 'missing')) return unlinked(s.place);
    } catch (e) { if (Game.why) unlinked('down'); return; }
    Game.on = true; Game.why = null; $('btn-link').hidden = true;
    $('btn-from-game').hidden = false;
    $('btn-to-game').hidden = false;
    $('btn-backups').hidden = false;
    $('btn-export').classList.remove('accent');
    $('btn-from-game').onclick = fromGame;
    $('btn-to-game').onclick = () => toGame();
    $('btn-backups').onclick = showBackups;
  }
  function loadFromGame(s, id) {
    try {
      load(s.projects[id]);
      setBase(id, (s.rev || {})[id]);
      const n = (S.doc.natives || []).length;
      toast('"' + S.doc.property.name + '" loaded from the game: ' + plural(S.doc.items.length, 'item') + (S.doc.walls.length ? ', ' + plural(S.doc.walls.length, 'partition') : '') + (n ? ', ' + plural(n, 'game object') + ' in grey' : '') + '.');
    } catch (e) { toast(e.message || String(e), true); }
  }
  async function fromGame() {
    if (Garage.on()) return Garage.send('open');
    let s;
    try { s = await gameState(); } catch (e) { toast(DOWN, true); return; }
    if (!s.ok) { toast('Game file unreadable: ' + (s.error || ''), true); return; }
    const ids = Object.keys(s.projects || {});
    if (!ids.length) { toast('The game has not sent anything yet. In the game, enter your home: it is sent automatically.', true); return; }
    const here = S.doc && S.doc.property ? S.doc.property.id : null;
    // another home keeps its own working copy: only the open one is replaced
    const take = (id) => { if (id === here && S.dirty && S.doc.items.length + S.doc.walls.length) ask('Replace the open project with "' + (s.projects[id].property.name || id) + '" as it is in the game?', 'Replace', () => loadFromGame(s, id)); else loadFromGame(s, id); };
    // An apartment of a building is loaded as the game has it: when the game has another layout than the
    // Studio, the Studio takes the game's layout first (after showing what that does to the projects kept here).
    const go = async (id) => {
      const home = unitOf(id);
      if (home && await readGameLayouts()) {
        const b = home.building, inGame = gameLayout(b), mine = layoutOf(b);
        if (typeof inGame === 'string' && inGame !== mine.text && P.Buildings.exact(b, inGame)) {
          return dialog([el('h3', { text: 'The game has another layout for ' + b.name }),
            el('div', { text: 'In the game: ' + labelOf(b, inGame) }), el('div', { text: 'In the Studio: ' + mine.label }),
            el('div', { class: 'hint', text: 'A home loaded from the game has the room the game gives it. To load it, the Studio takes the layout of the game.' })],
          [{ label: 'Cancel' }, { label: 'Use the game\'s layout and load', cls: 'accent', run: () => chooseLayout(b, inGame, () => take(id)) }]);
        }
      }
      take(id);
    };
    if (ids.length === 1) return go(ids[0]);
    // several homes were exported: each one is its own project, the choice is never made silently
    dialog([el('h3', { text: 'Which home to load from the game?' }), el('div', { class: 'plist' }, ids.map((id) => el('div', { class: 'pitem' }, [
      el('span', { class: 'ptext' }, [el('b', { text: s.projects[id].property.name || id }), el('span', { class: 'muted', text: '  ' + plural(s.projects[id].items.length, 'item') + (id === here ? ' · the home open now' : '') })]),
      el('span', { class: 'pbuttons' }, [el('button', { class: 'tiny' + (id === here ? ' accent' : ''), text: 'Load', onclick: () => { closeDialog(); go(id); } })])])))], [{ label: 'Cancel' }]);
  }

  // A ready-made plan, or one drawn from an empty room, belongs to no home of the game, and the game only imports a project
  // into the home it was made for: the player says which home gets it. Homes: those the game exported, and the owned
  // homes at doors. The plan is laid with its front in the middle of the front of the room it goes to.
  function planInto(project, there) {
    const p = P.refit(project, there), a = (project.zones || []).find((z) => z.kind !== 'exterior'), b = (there.zones || []).find((z) => z.kind !== 'exterior');
    p.property = { id: there.property.id, name: there.property.name };
    if (a && b && !a.angle && !b.angle) {
      const dx = P.r2(b.x - a.x), dy = P.r2((b.y - b.hy) - (a.y - a.hy)), dz = P.r2(((there.floors || [])[0] || { z: 0 }).z - ((project.floors || [])[0] || { z: 0 }).z);
      if (dx || dy || dz) {
        const doc = P.expand(p);
        for (const i of doc.items) { i.x = P.r2(i.x + dx); i.y = P.r2(i.y + dy); i.z = P.r2(i.z + dz); }
        for (const w of doc.walls) { w.x1 = P.r2(w.x1 + dx); w.x2 = P.r2(w.x2 + dx); w.y1 = P.r2(w.y1 + dy); w.y2 = P.r2(w.y2 + dy); w.z = P.r2((w.z || 0) + dz); }
        return P.pack(doc);
      }
    }
    return p;
  }
  function chooseHome(s, project) {
    const homes = Object.keys(s.projects || {}).map((id) => s.projects[id]).filter((p) => p && p.property && p.property.id !== 'free' && P.check(p).ok);
    const R = Game.remote, size = (z) => (z ? fr(z.hx * 2, 1) + ' × ' + fr(z.hy * 2, 1) + ' m' : '');
    for (const id of R && R.homes ? Object.keys(R.homes) : []) { const h = R.homes[id]; if (h.owned === true && h.w > 0 && h.d > 0 && !homes.some((p) => p.property.id === id)) homes.push(P.blank(id, h.name || id, h.w / 100, h.d / 100)); }
    const row = (there) => {
      const p = planInto(project, there), out = P.outside(P.expand(p), defOf), lost = [out.items ? plural(out.items, 'item') : '', out.walls ? plural(out.walls, 'partition') : ''].filter(Boolean).join(' and ');
      return el('div', { class: 'pitem' }, [el('span', { class: 'ptext' }, [el('b', { text: there.property.name || there.property.id }), el('span', { class: 'muted' + (lost ? ' lost' : ''), text: '  ' + size((there.zones || []).find((z) => z.kind !== 'exterior')) + ' · ' + (lost ? lost + ' would not fit' : 'everything fits') })]),
        el('span', { class: 'pbuttons' }, [el('button', { type: 'button', class: 'tiny' + (lost ? '' : ' accent'), text: 'Choose', onclick: () => { closeDialog(); toGame(false, p); } })])]);
    };
    dialog([el('h3', { text: 'Which home gets this plan?' }), el('div', { text: 'This plan is not one of the homes of the game yet: choose the home that receives it. Its furniture is replaced only when you import the plan in the game.' }),
      homes.length ? el('div', { class: 'plist' }, homes.map(row)) : el('div', { class: 'note' }, ['The game has told the Studio about no home yet. In the game, go into a home you own: it is sent to the Studio by itself.']),
      el('div', { class: 'hint', text: 'Or make a new home for it: "Buildings" puts it behind a door of the city, at its own size. You buy it in the game.' })],
    [{ label: 'Cancel' }, { label: 'A new home: Buildings', run: () => showBuildings() }]);
  }

  // "Send to the game": nothing is written before the changes were shown and confirmed.
  // skipLayout (true only from the layout warning): the difference of layout was already shown.
  // into: the plan laid in the home chosen above, in place of the open project.
  async function toGame(skipLayout, into) {
    if (Garage.on() && !into) return Garage.send();
    if (S.audit.over) return toast('More than ' + P.MAX_ITEMS + ' items: the game will refuse this project.', true);
    let s;
    try { s = await gameState(); } catch (e) { toast(DOWN, true); return; }
    if (!s.ok) { toast('Game file unreadable: ' + (s.error || ''), true); return; }
    Game.link = Number(s.link) || 0;
    if (Game.link < 2 || !s.rev || typeof s.rev !== 'object') { toast(OLD, true); return; }
    const next = into || P.pack(S.doc), id = next.property.id, name = next.property.name, outside = into ? P.outside(P.expand(into), defOf).items : S.audit.outside.size;
    if (id === 'free' && !(s.projects || {})[id] && (next.items.length || (next.walls || []).length)) { await readGameRemote(); return chooseHome(s, next); }
    if (!BUILDER && buildings.some((b) => b.doors.some((d) => d.unit === id))) {
      toast('This edition has no apartment inside that building. Use "Buildings" to put this plan behind a door. Nothing was sent.', true);
      return;
    }
    const home = unitOf(id);
    if (home && skipLayout !== true) {
      // an apartment of a building: the game must have the layout this project was made for
      await readGameLayouts();
      if (Game.noLayouts) { toast(OLD, true); return; }
      const b = home.building, mine = layoutOf(b), inGame = gameLayout(b);
      if (inGame === undefined) { toast('The layout the game has for ' + b.name + ' could not be read. Nothing was sent.', true); return; }
      if (inGame !== mine.text) {
        const there = (P.Buildings.exact(b, inGame) || { units: [] }).units.some((q) => q.unit === id);
        return dialog([el('h3', { text: 'The game has another layout for ' + b.name }),
          el('div', { text: 'In the game: ' + labelOf(b, inGame) }), el('div', { text: 'In the Studio: ' + labelOf(b, mine.text) }),
          el('div', { class: 'note warn', text: (home.unit ? '' : 'This apartment is not part of the layout chosen in the Studio. ')
            + (there ? 'In the game this apartment has another room: what does not fit in it is left out on import.' : 'In the layout the game has, this apartment does not exist: the game would have nowhere to import it.')
            + ' Send the layout first, then the project.' })],
        [{ label: 'Cancel' }, { label: 'Send the project only', run: () => toGame(true, into) },
          home.unit ? { label: 'Send the layout first', cls: 'accent', run: () => sendLayout(b, mine, () => toGame(true, into)) } : null].filter(Boolean));
      }
    }
    if (s.running) {
      return dialog([el('h3', { text: 'The game is running' }), el('div', { text: 'Close the game, then click "Send to the game" again.' }),
        el('div', { class: 'hint', text: 'While it runs, the game keeps its exchange file in memory: it would not see the project and would overwrite it. Nothing was sent.' })]);
    }
    const cur = (s.projects || {})[id] || null, rev = (s.rev || {})[id] || null, base = baseOf(id);
    const stale = !!(cur && base && rev && base.rev !== rev);
    const d = cur ? P.diff(cur, next) : null;
    const cell = (n, cls) => el('td', { class: n ? cls : 'zero', text: String(n) });
    const line = (title, c) => el('tr', {}, [el('th', { text: title }), cell(c.added, 'add'), cell(c.modified, 'mod'), cell(c.removed, 'del'), cell(c.unchanged, 'same')]);
    const body = [el('h3', { text: into ? 'Send this plan to "' + name + '"' : 'Send "' + name + '" to the game' })];
    if (d) {
      body.push(el('div', { class: 'hint', text: 'Compared with the home as the game last exported it:' }),
        el('table', { class: 'changes' }, [
          el('tr', {}, [el('th', {}), el('th', { text: 'Added' }), el('th', { text: 'Moved or changed' }), el('th', { text: 'Removed' }), el('th', { text: 'Unchanged' })]),
          line('Furniture', d.items), d.walls.untouched ? null : line('Partitions', d.walls)]));
      if (d.walls.untouched) body.push(el('div', { class: 'hint', text: 'This project says nothing about partitions: the game keeps the ones it has.' }));
      if (d.same) body.push(el('div', { class: 'note', text: 'Nothing differs from what the game has: sending changes nothing.' }));
    } else {
      body.push(el('div', { class: 'note', text: 'The game has not exported this home, so there is nothing to compare with. The whole project is sent: ' + plural(next.items.length, 'item')
        + (next.walls ? ', ' + plural(next.walls.length, 'partition') : '') + '.' }));
      if (!templates.some((t) => t.property.id === id)) body.push(el('div', { class: 'note warn', text: 'This project is not one of the homes of the game ("' + id + '"): the game only imports a project into the home it was made for.' }));
    }
    if (!next.items.length && !(next.walls || []).length) body.push(el('div', { class: 'note warn', text: 'This plan is empty: importing it leaves the home without furniture and without partitions.' }));
    const looks = Finishes.describe(FIN, next.finish);
    if (looks.length) body.push(el('div', { class: 'note', text: 'Finishes in this project: ' + looks.join(' · ') + '.' }));
    if (liftNow()) body.push(el('div', { class: 'note', text: 'Private Lift in this project: ' + LIFT_PRICE + ', to pay in the game after the import (O > Furnishing > VCL Studio), unless it is yours already. Sending costs nothing.' }));
    else if (d && d.finish) body.push(el('div', { class: 'note', text: 'This project asks for the default look: the finishes the game has for this home differ.' }));
    if (home && !home.unit) body.push(el('div', { class: 'note warn', text: 'This apartment is not part of the layout chosen for ' + home.building.name + ' ("Buildings"): a game with that layout has no such apartment.' }));
    if (stale) body.push(el('div', { class: 'note bad', text: 'The game exported this home again after you loaded it. Your project was built on the older version: sending it replaces the newer one on import. Load the newer version first, or send anyway if that is what you want.' }));
    else if (cur && !base) body.push(el('div', { class: 'note warn', text: 'This project was not loaded from the game: on import it replaces the furniture the game has now (see "Removed").' }));
    if ((s.waiting || []).includes(id)) body.push(el('div', { class: 'note', text: 'A project is already waiting for the game for this home: it is replaced by this one, and kept in "Backups".' }));
    if (outside) body.push(el('div', { class: 'note warn', text: outside + ' item(s) outside the home will be ignored by the game.' }));
    const spare = next.villa || next.parking ? 0 : next.items.length - P.roomFor(P.expand(next));
    if (spare > 0) body.push(el('div', { class: 'note warn', id: 'send-full', text: P.keptText(spare) }));
    body.push(el('div', { class: 'hint', text: 'Only this home is touched. What is replaced is kept first ("Backups"). In the game the import is one action, which can be undone.' }));
    const send = async () => {
      let r;
      try { r = await api('/api/game', { project: next, base: base ? base.rev : null, force: stale }); } catch (e) { toast(DOWN, true); return; }
      const res = r.res;
      if (res && res.ok) {
        toast('Sent to the game: ' + plural(res.items, 'item') + (next.walls && next.walls.length ? ', ' + plural(next.walls.length, 'partition') : '') + '.'
          + (res.kept && res.kept.length ? ' ' + res.kept.length + ' backup' + (res.kept.length === 1 ? '' : 's') + ' kept.' : '') + ' Start the game, then O > Furnishing > VCL Studio > Import.');
      } else if (res && res.code === 'unknown') toast(UNSURE, true);
      else if (res && res.code === 'running') toast('The game is running: close it, then click "Send to the game" again. Nothing was sent.', true);
      else if (res && res.code === 'stale') toast('The game exported this home again in the meantime. Click "Send to the game" again to review. Nothing was sent.', true);
      else toast('Project refused: ' + ((res && (res.error || res.code)) || r.status) + '. Nothing was sent.', true);
    };
    dialog(body, [{ label: 'Cancel' }].concat(stale ? [{ label: 'Load the newer version', run: () => loadFromGame(s, id) }] : [],
      [{ label: stale ? 'Send anyway' : 'Send to the game', cls: stale ? 'danger' : 'accent', run: send }]));
  }

  // The projects kept before each replacement (studio/backups, through the local server).
  async function showBackups() {
    let r;
    try { r = await api('/api/backups'); } catch (e) { toast(DOWN, true); return; }
    if (!r.res || !r.res.ok) { toast(r.status === 404 ? OLD : 'The backups cannot be read.', true); return; }
    const list = r.res.backups || [], here = S.doc.property.id;
    const what = (b) => (b.side === 'inbox' ? 'sent from the Studio, replaced before the game imported it' : 'the home as the game had exported it');
    const fetchOne = async (b) => { try { const g = await api('/api/backups?id=' + encodeURIComponent(b.id)); return g.res && g.res.ok ? g.res.project : null; } catch (e) { return null; } };
    const open = async (b) => {
      const p = await fetchOne(b);
      if (!p || !P.check(p).ok) return toast('This backup cannot be read.', true);
      closeDialog(); load(p); setBase(p.property.id, null); S.dirty = true; renderStatus();
      toast('Backup of ' + b.at.replace('T', ' ') + ' opened in the Studio. Nothing was sent to the game.');
    };
    const back = (b) => ask('Put this version of "' + b.name + '" (' + b.at.replace('T', ' ') + ', ' + plural(b.items, 'item') + ') back in line for the game? It replaces what is waiting now, which is kept.', 'Restore', async () => {
      let g;
      try { g = await api('/api/restore', { id: b.id }); } catch (e) { toast(DOWN, true); return; }
      if (g.res && g.res.ok) toast('Restored: ' + plural(g.res.items, 'item') + ' waiting for the game. Start the game, then O > Furnishing > VCL Studio > Import.');
      else if (g.res && g.res.code === 'unknown') toast(UNSURE, true);
        else if (g.res && g.res.code === 'running') toast('The game is running: close it, then restore again. Nothing was changed.', true);
      else toast('This backup could not be restored: ' + ((g.res && (g.res.error || g.res.code)) || g.status) + '.', true);
    });
    const mine = list.filter((b) => b.property === here), first = mine[0];
    const row = (b) => el('div', { class: 'pitem' }, [
      el('span', { class: 'ptext' }, [el('b', { text: b.at.replace('T', ' ') + ' · ' + b.name }),
        el('span', { class: 'muted', text: plural(b.items, 'item') + (b.walls === null || b.walls === undefined ? '' : ', ' + plural(b.walls, 'partition')) + ' · ' + what(b) })]),
      el('span', { class: 'pbuttons' }, [el('button', { class: 'tiny', text: 'Open in the Studio', title: 'Look at it or work from it; nothing is sent', onclick: () => open(b) }),
        el('button', { class: 'tiny', text: 'Restore', title: 'Put it back in line for the game (game closed)', onclick: () => back(b) })])]);
    dialog([el('h3', { text: 'Backups' }),
      el('div', { class: 'hint', text: 'Before a project is sent to the game, what it replaces is kept here: the project that was still waiting, and the home as the game had exported it. The last 10 per home are kept, on this PC only (studio\\backups).' }),
      first ? el('div', { class: 'buttons' }, [el('button', { class: 'accent', text: 'Restore previous version of "' + first.name + '"', title: first.at.replace('T', ' ') + ' · ' + what(first), onclick: () => back(first) })]) : null,
      el('div', { class: 'plist' }, list.length ? list.map(row) : [el('div', { class: 'hint', text: 'No backup yet: the first one is made the first time a project is sent.' })])]);
  }

  // ---- buildings: how a building is shared between apartments ------------------------------------------------
  const L = P.Layouts;
  const SURVEYED = 'Surveyed offline - never seen in the game';
  const money = (n) => '$' + String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  const labelOf = (b, text) => {
    if (text === null || text === undefined) return 'no apartment';
    const l = P.Buildings.exact(b, text);
    return l ? l.label : 'a layout this Studio cannot build (' + text + ')';
  };
  // The layout the game has for a building: what was sent to it, else its own default (null: no apartment).
  // undefined when it is not known.
  const gameLayout = (b) => (Game.layouts ? (typeof Game.layouts[b.id] === 'string' ? Game.layouts[b.id] : b.default) : undefined);
  async function readGameLayouts() {
    Game.layouts = null; Game.status = {}; Game.noLayouts = false; Game.methods = {};
    if (!Game.on) return false;
    try {
      const r = await api('/api/buildings');
      if (r.status === 404) Game.noLayouts = true;
      else if (r.res && r.res.ok && r.res.layouts && typeof r.res.layouts === 'object') {
        Game.layouts = r.res.layouts;
        Game.status = r.res.status && typeof r.res.status === 'object' ? r.res.status : {};
        Game.methods = r.res.methods && typeof r.res.methods === 'object' ? r.res.methods : {};
      }
    } catch (e) { Game.layouts = null; }
    return !!Game.layouts;
  }
  // ---- homes at doors (a private room reached from a door): the game tells which exist, the Studio sets their
  // room and leaves the order for the game (core/vcl_remote_orders.luau, /api/remote of studio/serve.py).
  // The sizes are the game's: 3 to 25 m each way, on the half metre; the price follows the area (core/vcl_remote.luau).
  const ROOM = { min: 3, max: 25, step: 0.5, start: { w: 8, d: 6 }, rate: 7300, doors: 4 };
  const ROOM_RANGE = 'A room is ' + ROOM.min + ' to ' + ROOM.max + ' m each way.';
  const roomSnap = (v) => (Number.isFinite(v) && v >= ROOM.min && v <= ROOM.max ? Math.round(v / ROOM.step) * ROOM.step : null);
  const roomPrice = (w, d) => Math.max(5000, Math.round(w * d * ROOM.rate / 5000) * 5000);
  const roomText = (w, d) => Math.round(w * 100) + 'x' + Math.round(d * 100);
  const roomOf = (text) => { const m = /^(\d+)x(\d+)$/.exec(typeof text === 'string' ? text : ''); return m ? { w: Number(m[1]) / 100, d: Number(m[2]) / 100 } : null; };
  const roomSay = (r) => (r ? fr(r.w, 1) + ' × ' + fr(r.d, 1) + ' m' : 'a room');
  // Why the game (or the Studio's server) refused an order, in plain words.
  const REMOTE_WHY = {
    owned: 'the loaded save owns this home (sell it in the game to change its room)', inside: 'the player was standing in it',
    unknown: 'the game does not know this home or this building', unknown_home: 'the game does not know this home',
    unknown_building: 'this building is not in the game\'s list', too_small: 'the room is too small', too_large: 'the room is too large',
    bad_size: 'this is not a room size the game builds', too_close: 'there is already a home at this door', full: 'no more homes can be created',
    built_inside: 'the apartments of this building are built inside it', marked: 'the building is marked as not usable in the game',
    bad_door: 'this door is not known well enough', no_way: 'no way to this door from the street is known', door_taken: 'this door belongs to another property', not_ready: 'the game was not ready',
    catalog: 'the game refused this room', too_many: 'too many orders at once', bad_target: 'the order names nothing the game knows',
    no_report: 'the game has not told its homes yet: start it once, load a save, then close it' };
  async function readGameRemote() {
    Game.remote = null;
    if (!Game.on) return false;
    try {
      const r = await api('/api/remote');
      if (r.res && r.res.ok && r.res.homes && typeof r.res.homes === 'object' && !Array.isArray(r.res.homes)) {
        Game.remote = { mode: r.res.mode === 'real' || r.res.mode === 'trial' ? r.res.mode : null, homes: r.res.homes,
          orders: r.res.orders && typeof r.res.orders === 'object' ? r.res.orders : {}, status: r.res.status && typeof r.res.status === 'object' ? r.res.status : {},
          plans: Array.isArray(r.res.plans) ? r.res.plans : [] };
      }
    } catch (e) { Game.remote = null; }
    return !!Game.remote;
  }
  // The home that already stands at door n of a building: { id, name, owned }, or null. As in the game, two entrances
  // are never closer than 1.5 m; a home of this building whose entrance was put back in front of its real door by the
  // game (up to 3 m) holds that door too. Without positions (a server from before), what the game refused tells it.
  const DOOR = { back: 1.14, apart: 1.5, own: 3.5 };
  function homeAtDoor(b, n) {
    const R = Game.remote, d = b.doors[n - 1], g = b.place && d ? { ux: d.ux, uy: d.uy, floor: d.z } : b.geo;
    if (!R || !d) return null;
    const ids = Object.keys(R.homes), found = (id) => ({ id, name: R.homes[id].name || id, owned: R.homes[id].owned === true });
    const len = g ? Math.hypot(g.ux, g.uy) : 0;
    if (len > 0) {
      const spot = (q) => ({ x: q.x - g.ux / len * DOOR.back, y: q.y - g.uy / len * DOOR.back });
      const far = (h, q) => { const s = spot(q); return Math.hypot(h.x - s.x, h.y - s.y); };
      for (const id of ids) {
        const h = R.homes[id];
        if (![h.x, h.y, h.z].every(Number.isFinite) || Math.abs(h.z - (g.floor + 1)) >= 2) continue;
        const at = far(h, d);
        if (at < DOOR.apart || (addressOf(h.site) === b.id && at < DOOR.own && b.doors.every((q) => far(h, q) >= at))) return found(id);
      }
    }
    const said = R.status[b.id + '@' + n];
    const blind = ids.filter((id) => R.homes[id].site === b.id && !Number.isFinite(R.homes[id].x));
    return blind.length && typeof said === 'string' && said.startsWith('refused|too_close') ? found(blind[0]) : null;
  }
  // What the game did with the last order about a home or a door, in one sentence; null when it said nothing.
  function remoteSaid(raw) {
    if (typeof raw !== 'string') return null;
    const p = raw.split('|');
    if (p[0] === 'applied') return 'Last order: the game built ' + roomSay(roomOf(p[1])) + '.';
    if (p[0] === 'created') return 'Last order: the game created a home here (' + roomSay(roomOf(p[2])) + '). It is for sale in the game. A plan sent with it waits there: buy the home, go in, then import it from the furnishing menu.';
    if (p[0] === 'refused') return 'Last order (' + roomSay(roomOf(p[2])) + ') was refused by the game: ' + (REMOTE_WHY[p[1]] || p[1]) + '.';
    return null;
  }
  // Leaves one order for the game (size: "<w cm>x<d cm>"), or takes it back (size: null).
  // project: a plan made for that target (P.toRemote), left with the order in the same write.
  async function sendRemote(target, size, what, done, project) {
    let r;
    try { r = await api('/api/remote', project ? { target, size, project } : { target, size }); } catch (e) { toast(DOWN, true); return; }
    const res = r.res;
    if (res && res.ok) {
      toast(size === null ? 'Order taken back: the game keeps what it has.' : what + ' sent. The game takes it the next time a save is loaded.');
      if (done) await done();
    } else if (r.status === 404 || r.status === 405) toast(OLD, true);
    else if (res && res.code === 'unknown') toast(UNSURE, true);
    else if (res && res.code === 'running') toast('The game is running: close it, then send again. Nothing was sent.', true);
    else toast('Refused: ' + ((res && (REMOTE_WHY[res.code] || res.error || res.code)) || r.status) + '. Nothing was sent.', true);
  }
  // The free plan open in the editor, as the room the game would build for it; null when the open project is a
  // home of the game. { ok, w, d, size, name, items, walls, problems: [text] } or { ok: false, why }.
  const PLAN_WHY = { not_simple: 'only a one-level rectangular plan can be built at a door', too_small: 'the plan is under 3 m one way', too_large: 'the plan is over 25 m one way' };
  function openPlan() {
    if (!S.doc || S.doc.parking || S.doc.villa || !/^free(\.|$)/.test(S.doc.property.id)) return null;
    const r = P.toRemote(P.pack(S.doc), 'plan', S.doc.property.name);
    if (!r.ok) return { ok: false, why: PLAN_WHY[r.code] || P.MESSAGES[r.code] || r.code };
    const problems = [];
    if (S.audit && S.audit.outside.size) problems.push(plural(S.audit.outside.size, 'item') + ' outside the plan');
    let w = null;
    try { w = P.walk(S.doc, currentFloor(), defOf); } catch (e) { w = null; }
    if (w && w.entryBlocked) problems.push('the entrance is blocked');
    else if (w && w.islands.length) problems.push(plural(w.islands.length, 'area') + ' cannot be reached from the entrance');
    return { ok: true, w: r.w, d: r.d, size: r.size, name: S.doc.property.name, items: S.doc.items.length, walls: S.doc.walls.length, problems };
  }
  // Sends the open plan to a door or to a home at a door: the room at the plan's size, and the plan to import there.
  async function sendPlan(target, where, done) {
    const plan = openPlan();
    if (!plan || !plan.ok) return toast(plan ? 'This plan cannot be built at a door: ' + plan.why + '.' : 'Open a free plan first.', true);
    const go = async () => {
      const r = P.toRemote(P.pack(S.doc), target, plan.name);
      if (!r.ok) return toast('Refused: ' + (PLAN_WHY[r.code] || r.code) + '.', true);
      await sendRemote(target, r.size, '"' + plan.name + '" (' + roomSay({ w: r.w, d: r.d }) + ') for ' + where, done, r.project);
    };
    if (!plan.problems.length) return go();
    dialog(el('div', {}, [el('h3', { text: 'Send this plan as it is?' }), el('p', { text: 'The check found: ' + plan.problems.join('; ') + '.' }),
      el('p', { class: 'hint', text: 'Items outside the room are left out by the game.' })]),
    [{ label: 'Cancel' }, { label: 'Send anyway', cls: 'accent', run: go }]);
  }
  // What the game said it did with the layout of a building when it last started: { cls, text } or null.
  function gameSaid(b) {
    const raw = Game.status && Game.status[b.id];
    if (typeof raw !== 'string' || !raw.includes('|')) return null;
    const state = raw.slice(0, raw.indexOf('|')), value = raw.slice(raw.indexOf('|') + 1), stored = Game.layouts ? Game.layouts[b.id] : undefined;
    const last = ' This only tells about the last start of the game.';
    if (state === 'applied') {
      return { cls: 'note', text: 'The game applied this layout at its last start: ' + labelOf(b, value) + '.'
        + (value !== stored ? (typeof stored === 'string' ? ' Another layout was sent since: the game takes it at its next start.' : ' The layout was removed since: the game goes back to its own at its next start.') : '') + last };
    }
    if (state === 'refused') {
      // "refused|<code>|<the text that was sent>"; game files from before only say "refused|<code>"
      const cut = value.indexOf('|'), code = cut < 0 ? value : value.slice(0, cut), sent = cut < 0 ? '' : value.slice(cut + 1);
      return { cls: 'note bad', text: 'The game refused ' + (sent ? 'the layout "' + wordsOf(b, sent) + '"' : 'this layout') + ' at its last start: ' + L.reason(code, sent) + ' '
        + (b.default === null ? 'It built no apartment there.' : 'The building kept its usual apartment.')
        + (sent && sent !== stored ? (typeof stored === 'string' ? ' Another layout was sent since: the game checks it at its next start.' : ' The layout was removed since.') : '') + last };
    }
    if (state === 'unknown') return { cls: 'note bad', text: 'The game does not know this building (update the game files).' + last };
    return null;
  }
  // A layout text in words, even one that cannot be built (a refused one): the rooms and doors it names.
  function wordsOf(b, text) {
    const l = P.Buildings.exact(b, text);
    if (l) return l.label;
    const d = L.decode(text);
    if (!d.plan || !b.compose || d.plan.units.some((u) => !b.doors[u.door - 1] || (!L.isCustom(u) && !b.kits[u.kit - 1]))) return text;
    return L.label(b, d.plan.units, d.plan.parties.slice().sort((x, y) => x - y));
  }
  // Every project this browser keeps for the homes of a building, with what `layout` would do to it:
  // [{ where: 'work' | 'saved', key, name, items, walls, gone (no such apartment in the layout), out, next }].
  // Projects whose room does not change are not listed.
  function layoutImpact(b, layout) {
    const ids = P.Buildings.ids(b), rows = [];
    const look = (where, key, p) => {
      if (!p || !P.check(p).ok || !ids.has(p.property.id)) return;
      const row = { where, key, id: p.property.id, name: p.property.name, items: p.items.length, walls: (p.walls || []).length };
      const u = layout.units.find((q) => q.unit === p.property.id);
      if (!u) { rows.push(Object.assign(row, { gone: true })); return; }
      if (P.sameRoom(p, u.project)) return;
      const next = P.refit(p, u.project);
      rows.push(Object.assign(row, { gone: false, next, out: P.outside(P.expand(next), defOf) }));
    };
    keepWork();
    const work = workCopies(), saved = store.get(KEY.projects, {}) || {};
    for (const id of Object.keys(work)) look('work', id, work[id] && work[id].project);
    for (const name of Object.keys(saved)) look('saved', name, saved[name] && saved[name].project);
    return rows;
  }
  // Changes the layout chosen for a building: a ready-made one or one composed here (null: none, the building
  // goes back to its own). Projects already furnished keep everything; when some of them get another room, the
  // consequences are shown first and the change can be cancelled. `done` runs after the change, `cancelled`
  // when the user gives it up.
  function chooseLayout(b, text, done, cancelled) {
    const layout = text === null || text === undefined ? P.Buildings.resolve(b, undefined) : P.Buildings.exact(b, text);
    if (!layout) {
      const made = b.compose && P.Buildings.valid(text) ? L.compose(b, text) : null;
      toast('This layout cannot be used for ' + b.name + (made && made.code ? ': ' + L.reason(made.code, text) : '.'), true);
      return;
    }
    if (layout.text === layoutOf(b).text) { if (done) done(); return; }
    const rows = layoutImpact(b, layout), told = rows.filter((r) => r.items + r.walls > 0);
    const go = () => { applyLayout(b, layout, rows); if (done) done(); };
    if (!told.length) return go();
    const where = (r) => (r.where === 'saved' ? 'saved as "' + r.key + '"' : (r.id === S.doc.property.id ? 'open now' : 'working copy'));
    const has = (r) => [plural(r.items, 'piece'), r.walls ? plural(r.walls, 'partition') : ''].filter(Boolean).join(' and ');
    dialog([el('h3', { text: 'Change the layout of ' + b.name + '?' }),
      el('div', { class: 'hint', text: 'From: ' + layoutOf(b).label }), el('div', { class: 'hint', text: 'To: ' + layout.label }),
      ...told.map((r) => (r.gone
        ? el('div', { class: 'note warn', text: '"' + r.name + '" (' + where(r) + ', ' + has(r) + ') is not part of this layout. Its project is kept as it is and comes back with a layout that has this apartment.' })
        : el('div', { class: 'note' + (r.out.items + r.out.walls ? ' warn' : ''), text: '"' + r.name + '" (' + where(r) + ', ' + has(r) + ') gets another room. '
          + (r.out.items + r.out.walls ? [r.out.items ? plural(r.out.items, 'piece') : '', r.out.walls ? plural(r.out.walls, 'partition') : ''].filter(Boolean).join(' and ') + ' would be outside it.' : 'Everything still fits in it.') }))),
      el('div', { class: 'hint', text: 'Nothing is deleted: what ends up outside a room stays in the project, where you can move it back in or pick a larger room. The game leaves out what is outside.' })],
    [{ label: 'Cancel', run: cancelled }, { label: 'Change the layout', cls: 'accent', run: go }]);
  }
  function applyLayout(b, layout, rows) {
    const work = workCopies(), saved = store.get(KEY.projects, {}) || {};
    for (const r of rows) {
      if (r.gone || !r.next) continue;
      if (r.where === 'work' && work[r.key]) work[r.key].project = r.next;
      if (r.where === 'saved' && saved[r.key]) saved[r.key].project = r.next;        // its earlier versions are fitted when they are opened
    }
    store.set(KEY.work, work); store.set(KEY.projects, saved);
    if (layout.none) delete chosen[b.id]; else chosen[b.id] = layout.text;
    store.set(KEY.layouts, chosen);
    templates = homesNow();
    let tail = '';
    if (P.Buildings.ids(b).has(S.doc.property.id)) {
      const u = layout.units.find((q) => q.unit === S.doc.property.id);
      if (u) {
        const out = fitDoc(u);
        if (out) { fit(); changed(); if (out.items + out.walls) tail = ' In the open apartment, ' + outsideText(out).replace(/^./, (c) => c.toLowerCase()); }
      } else if (!(layout.units[0] && openHome(layout.units[0].unit)) && !(templates[0] && openHome(templates[0].property.id))) {
        load(P.blank());                             // the open apartment is not in this layout: its working copy is kept
      }
    }
    renderPropertySelect();
    toast((layout.none ? b.name + ' has no apartment now.' : b.name + ' is now laid out as: ' + layout.label + '.') + tail, !!tail);
  }

  // What the Buildings dialog is showing: the building, the layout being composed for it (which room behind
  // which door, where the party lines stand), and the filters of the list.
  // custom: the layout being composed is made of custom rooms (plan.units are then { door, left, right, depth });
  // edge: the edge of a custom room being dragged ({ door, edge: 'left' | 'right' | 'back' }).
  const BV = { id: null, picks: {}, plan: null, code: null, moved: false, custom: false, edge: null, edgeH: null, q: '', kind: 'all', conf: 'all', method: 'all', doors: 0, width: 0, sort: 'best', more: 80, drag: null, site3d: false };
  // How homes are made in a building, in the words of the game (core/vcl_methods.luau). The files say "built inside"
  // (measured in the game) or "not visited yet"; the game adds the homes made at a door and the "not usable" marks.
  const METHOD = {
    physical: { tag: 'built inside the building', cls: 'game', help: 'The rooms are built in the real empty volume, measured in the game.' },
    remote: { tag: 'private room at the door', cls: 'studio', help: 'A room of its own, reached from a door of this building. The room does not stand in the building itself: you are moved there while the door opens.' },
    unverified: { tag: 'not visited yet', cls: 'survey', help: 'Found in the map files. In the game, a home can be made at its door without measuring anything: M menu, "Buildings", then "Create a home at door 1".' },
    unsupported: { tag: 'marked as not usable', cls: 'none', help: 'You marked this building as not usable in the game ("Buildings" in the M menu clears the mark).' } };
  const methodOf = (x) => {
    const raw = Game.methods && typeof Game.methods[x.id] === 'string' ? Game.methods[x.id].split('|') : null;
    if (x.verified && BUILDER) return { key: 'physical', homes: raw ? Number(raw[1]) || 0 : 0 };
    if (x.verified && !raw) return { key: 'remote', homes: 0 };
    return raw && METHOD[raw[0]] ? { key: raw[0], homes: Number(raw[1]) || 0 } : { key: 'unverified', homes: 0 };
  };
  // What a confidence letter of the offline survey means.
  const CONFIDENCE = {
    A: 'A: the door was found, a room fits behind it, a lift is linked to the corridor and the place is of the corridor type.',
    B: 'B: the door was found, but something of the above is missing or unknown.',
  };
  const LIST_FILTERS = 8;                     // from this many buildings on, the list gets its filters
  const PLAN_DEPTH = 6.5;                     // metres behind the wall drawn on the plan of a deep volume
  const PLAN_DEPTH_CUSTOM = 12;               // the same while custom rooms are drawn (they can be as deep as the volume)
  const CUSTOM_START = { w: 5, d: 4 };        // the size a custom room starts with, where it fits
  const CUSTOM_LIMITS = 'Custom rooms are rectangles: inner shapes are made with partitions ("Build", VCL Architect) in the apartment\'s own project. '
    + 'Nothing of this has been seen in the game yet: a custom room is built from wall panels like the bare room, and was only tested in the game script\'s offline simulation.';
  // The composition starts from a layout (ready-made, composed, or none).
  function draftFrom(b, layout) {
    BV.id = b.id; BV.picks = {}; BV.plan = null; BV.code = null; BV.drag = null; BV.moved = false; BV.custom = false; BV.edge = null; BV.edgeH = null;
    if (!layout || !layout.units.length) return;
    if (layout.units.some((u) => u.custom)) {
      const c = L.decode(layout.text);
      BV.custom = true;
      BV.plan = c.plan ? { units: c.plan.units.slice().sort((x, y) => x.door - y.door), parties: [] } : null;
      return;
    }
    for (const u of layout.units) BV.picks[u.door] = u.kit;
    const d = L.decode(layout.text);
    BV.plan = d.plan ? { units: d.plan.units.slice().sort((x, y) => x.door - y.door), parties: d.plan.parties.slice().sort((x, y) => x - y) } : null;
    // party lines that are not in the middle were put there by someone: they are kept while they still work
    BV.moved = !!BV.plan && b.compose && L.start(b, BV.plan.units).text !== L.encode(BV.plan);
  }
  // A room was chosen behind a door (0: none). Party lines the user moved are kept when they still work; else
  // every line starts in the middle of what it can have.
  function setPick(b, door, kit) {
    if (kit) BV.picks[door] = kit; else delete BV.picks[door];
    const units = Object.keys(BV.picks).map((n) => ({ door: Number(n), kit: BV.picks[n] })).sort((x, y) => x.door - y.door);
    const old = BV.plan;
    BV.plan = null; BV.code = null;
    if (!units.length) return;
    if (BV.moved && old && old.parties.length === units.length - 1 && L.solve(b, { units, parties: old.parties }).units) { BV.plan = { units, parties: old.parties.slice() }; return; }
    BV.moved = false;
    const st = L.start(b, units);
    if (st.plan) BV.plan = st.plan; else BV.code = st.code;
  }
  // ---- custom rooms: any width and depth, placed freely along the wall ---------------------------------------
  // A layout is made of ready-made rooms or of custom rooms, never both (the game's rule): the composer is in
  // one mode or the other. Going to custom rooms keeps every ready-made room as a custom room of the same size
  // at the same place; `door`: a door that gets a room of the starting size when it has none.
  function toCustom(b, door) {
    const now = !BV.custom && BV.plan ? L.solve(b, BV.plan) : null, units = BV.custom && BV.plan ? BV.plan.units.slice() : [];
    for (const u of (now && now.units ? now.units.slice().sort((x, y) => x.at - y.at) : [])) {
      const k = b.kits[u.kit - 1], room = L.place(b, units, u.door, k.w, k.d, u.shift);
      if (room) units.push(Object.assign({ door: u.door }, room));
    }
    BV.custom = true; BV.code = null; BV.moved = false;
    BV.plan = units.length ? { units: units.sort((x, y) => x.door - y.door), parties: [] } : null;
    if (door && !units.some((u) => u.door === door)) setCustom(b, door, true);
  }
  // A custom room behind a door: added (starting size, or the size of ready-made room `kit`), resized to a
  // ready-made size (kept around its middle), or removed (on: false). Returns false when no room can stand there.
  function setCustom(b, door, on, kit) {
    const units = BV.plan ? BV.plan.units.filter((u) => u.door !== door) : [], old = BV.plan ? BV.plan.units.find((u) => u.door === door) : null;
    if (on) {
      const k = kit ? b.kits[kit - 1] : null;
      const room = L.place(b, units, door, k ? k.w : (old ? old.right - old.left : CUSTOM_START.w), k ? k.d : (old ? old.depth : CUSTOM_START.d), old ? (old.left + old.right) / 2 : 0);
      if (!room) { toast('No custom room can stand behind door ' + door + ': there is less than 3 m of free wall around it, or the volume is less than 3 m deep.', true); return false; }
      if (k && (P.r2(room.right - room.left) < k.w - 0.005 || room.depth < k.d - 0.005)) toast(k.name + ' does not fit there whole: the custom room takes what is free (' + fr(room.right - room.left) + ' × ' + fr(room.depth) + ' m).');
      units.push(Object.assign({ door }, room));
      if (kit) BV.picks[door] = kit;
    }
    BV.code = null;
    BV.plan = units.length ? { units: units.sort((x, y) => x.door - y.door), parties: [] } : null;
    return true;
  }
  // Back to ready-made rooms: behind each door, the ready-made room it had before, else the widest one that is
  // not larger than the custom room (the smallest when none is).
  function toReady(b) {
    const rooms = BV.custom && BV.plan ? BV.plan.units : [], picks = {};
    for (const u of rooms) {
      const fits = b.kits.filter((k) => !L.tooDeep(b, k.n) && k.w <= u.right - u.left + 0.005).sort((x, y) => y.w - x.w)[0] || b.kits.filter((k) => !L.tooDeep(b, k.n)).sort((x, y) => x.w - y.w)[0];
      picks[u.door] = BV.picks[u.door] || (fits ? fits.n : 0);
    }
    BV.custom = false; BV.plan = null; BV.code = null; BV.moved = false; BV.picks = {};
    for (const n of Object.keys(picks)) if (picks[n]) setPick(b, Number(n), picks[n]);
  }
  // What is composed now: { layout } (a layout that can be used, NONE included), or { code } when it is refused.
  function draft(b) {
    if (BV.code) return { code: BV.code };
    if (!BV.plan) return b.default === null ? { layout: P.Buildings.NONE } : { code: 'no_unit' };
    const text = L.encode(BV.plan), layout = P.Buildings.exact(b, text);
    if (layout) return { layout };
    const made = b.compose ? L.compose(b, text) : { code: 'damaged' };
    return { code: made.code || 'damaged' };
  }
  async function showBuildings(id, shown) {
    if (S.doc.above) Garage.go(S.doc.above);                  // a door gets the home, not the parking under it
    if (!buildings.length) return toast('This Studio has no building data (js/buildings-data.js, when it is there).', true);
    // opened in the first instant of the page: the link with the game is still being looked for
    try { await Game.ready; } catch (e) { /* no link */ }
    await readGameLayouts();
    await readGameRemote();
    const here = unitOf(S.doc.property.id);
    if (addresses.length) {
      const home = Game.remote && Game.remote.homes[S.doc.property.id], at = addresses.find((q) => q.id === (id || (home && addressOf(home.site))));
      if (at || (!id && !(here && here.building))) return renderAddresses(at && at.id);
    }
    const b = buildings.find((q) => q.id === id) || (here && here.building) || buildings.find((q) => q.id === BV.id) || buildings[0];
    renderBuildings(b.id, shown);
  }
  const linkButton = () => el('button', { type: 'button', class: 'link', text: 'How to link the game', onclick: () => showLink() });
  // The homes at the doors of this building: the room of each (while nobody owns it) and new homes, set here and
  // built by the game. Nothing is shown without the link with the game.
  function remotePanel(b, remoteBox, redraw) {
    const R = Game.on ? Game.remote : null;
    if (!R) { fill(remoteBox, BUILDER ? null : el('div', { class: 'hint' }, ['To make a home at a door of this building from here, link the game first. ', linkButton(), ' In the game: M, then "Buildings", or "Homes at doors" in front of any door.'])); return; }
    const title = el('b', { text: 'Homes at doors' + (R.mode === 'trial' ? ' (trial game)' : '') + ': ' });
    if (!R.mode) {
      fill(remoteBox, el('div', { class: 'note' }, [title, el('span', { text: 'the game has not told its homes yet. Start it once, load a save, close it, then open this page again.' })]));
      return;
    }
    const again = async () => { await readGameRemote(); redraw(); };
    const plan = openPlan();
    const ids = Object.keys(R.homes).sort((x, y) => Number(x.slice(7)) - Number(y.slice(7)));
    const hers = (id) => R.homes[id].site === b.id || (b.place === true && addressOf(R.homes[id].site) === b.id);
    const here = ids.filter(hers), others = ids.filter((id) => !hers(id));
    // Width and depth of a room, with its area and price as they are typed.
    const sizer = (w0, d0) => {
      const mk = (v, label) => { const i = el('input', { type: 'number', class: 'rsize', value: String(v), min: String(ROOM.min), max: String(ROOM.max), step: String(ROOM.step), title: label + ', metres' }); i.value = String(v); i.addEventListener('keydown', (e) => e.stopPropagation()); return i; };
      const w = mk(w0, 'Width'), d = mk(d0, 'Depth'), out = el('span', { class: 'muted' });
      const get = () => { const x = roomSnap(Number(w.value)), y = roomSnap(Number(d.value)); return x && y ? { w: x, d: y } : null; };
      const show = () => { const s = get(); out.textContent = s ? ' = ' + roomSay(s) + ' · ' + fr(s.w * s.d, 1) + ' m² · ' + money(roomPrice(s.w, s.d)) : ' ' + ROOM_RANGE; };
      w.addEventListener('input', show); d.addEventListener('input', show); show();
      return { nodes: [el('span', { text: 'Width ' }), w, el('span', { text: ' m · Depth ' }), d, el('span', { text: ' m' }), out], get, w, d };
    };
    const homeRow = (id) => {
      const h = R.homes[id], cur = { w: h.w / 100, d: h.d / 100 }, waiting = roomOf(R.orders[id]), said = remoteSaid(R.status[id]), name = h.name || id;
      const top = el('div', {}, [el('b', { text: name }), el('span', { class: 'muted', text: ' · ' + roomSay(cur) + ' in the game · ' + (h.owned ? 'yours in the loaded save' : 'for sale, ' + money(roomPrice(cur.w, cur.d))) })]);
      if (h.owned) return el('div', { class: 'rhome' }, [top, el('div', { class: 'hint', text: 'Its room cannot change while you own it: sell it in the game first.' })]);
      const s = sizer(waiting ? waiting.w : cur.w, waiting ? waiting.d : cur.d);
      return el('div', { class: 'rhome', 'data-home': id }, [top,
        el('div', { class: 'rline' }, [...s.nodes,
          el('button', { type: 'button', class: 'tiny accent', text: 'Send this room to the game', title: 'The game rebuilds the room of ' + name + ' at this size the next time a save is loaded',
            onclick: () => { const z = s.get(); if (!z) return toast(ROOM_RANGE, true); sendRemote(id, roomText(z.w, z.d), 'Room of ' + name + ' (' + roomSay(z) + ')', again); } }),
          waiting ? el('button', { type: 'button', class: 'tiny', text: 'Take back', title: 'The game keeps the room it has', onclick: () => sendRemote(id, null, '', again) }) : null]),
        plan && plan.ok ? el('div', { class: 'rline' }, [el('span', { class: 'muted', text: 'Or rebuild it as your open plan "' + plan.name + '" (' + roomSay(plan) + '): ' }),
          el('button', { type: 'button', class: 'tiny accent', 'data-plan': id, text: 'Send my plan here', title: 'The room takes the size of the plan; its partitions and furniture wait in the game to be imported there. What the home holds now is replaced when you import.',
            onclick: () => sendPlan(id, name, again) })]) : null,
        waiting ? el('div', { class: 'hint', text: 'Waiting for the game: ' + roomSay(waiting) + (R.plans.indexOf(id) >= 0 ? ', with a plan to import there' : '') + '. Furniture outside a smaller room stays stored, hidden until the room is big enough again.' }) : (said ? el('div', { class: 'hint', text: said }) : null)]);
    };
    // New homes: at a door of a building where homes are made at doors (never where they are built inside).
    // A surveyed volume is not always reached from the street: new homes are made from the list of the addresses.
    const m = methodOf(b), elsewhere = addresses.length > 0 && !b.place && !b.verified, doors = (b.verified && BUILDER) || elsewhere || m.key === 'unsupported' ? 0 : Math.min(b.doors.length, ROOM.doors);
    let fresh = null;
    if (elsewhere) {
      const to = addresses.find((q) => q.id === b.address);
      fresh = el('div', { class: 'hint' }, [el('span', { text: to ? 'New homes at the doors of this building: ' : 'No way from the street to these doors is known. ' }),
        el('button', { type: 'button', class: 'tiny', text: to ? to.name : 'See the buildings with a true entrance', onclick: () => renderAddresses(to && to.id) })]);
    }
    if (doors) {
      const s = sizer(ROOM.start.w, ROOM.start.d), all = Array.from({ length: doors }, (_, i) => ({ n: i + 1, id: b.id + '@' + (i + 1), home: homeAtDoor(b, i + 1) }));
      const targets = all.filter((t) => !t.home), taken = all.filter((t) => t.home);
      const takenLines = taken.map((t) => el('div', { class: 'hint', 'data-taken': t.id }, [el('b', { text: 'Door ' + t.n + ': "' + t.home.name + '" is here. ' }),
        el('span', { text: t.home.owned ? 'You own it, so nothing else can be made at this door.' : 'Change its room above.' })]));
      if (!targets.length) {
        fresh = el('div', { class: 'rhome' }, [...takenLines,
          el('div', { class: 'note warn', text: 'No free door in this building. ' + (plan && plan.ok ? 'To build "' + plan.name + '", pick another building in the list on the left.' : 'For a new home, pick another building in the list on the left.') })]);
      } else fresh = el('div', { class: 'rhome' }, [
        el('div', {}, [el('b', { text: 'New home' }), el('span', { class: 'muted', text: ' · a private room reached from the door through a short black screen; bought in the game afterwards' })]),
        el('div', { class: 'rline' }, [...s.nodes, ...targets.map((t) => el('button', { type: 'button', class: 'tiny accent', text: 'Create at door ' + t.n,
          onclick: () => { const z = s.get(); if (!z) return toast(ROOM_RANGE, true); sendRemote(t.id, roomText(z.w, z.d), 'New home at door ' + t.n + ' of ' + b.name + ' (' + roomSay(z) + ')', again); } }))]),
        plan ? el('div', { class: 'rline', id: 'plan-at-door' }, plan.ok
          ? [el('span', {}, [el('b', { text: 'Your open plan "' + plan.name + '"' }), el('span', { class: 'muted', text: ' · ' + roomSay(plan) + ' · ' + plural(plan.walls, 'partition') + ', ' + plural(plan.items, 'item') + ' · ' + money(roomPrice(plan.w, plan.d)) + ' ' })]),
            ...targets.map((t) => el('button', { type: 'button', class: 'tiny accent', 'data-plan': t.id, text: 'Build my plan at door ' + t.n,
              title: 'A new home with a room of the size of the plan; its partitions and furniture wait in the game to be imported once you own the home', onclick: () => sendPlan(t.id, 'door ' + t.n + ' of ' + b.name, again) }))]
          : [el('span', { class: 'muted', text: 'Your open plan cannot be built at a door: ' + plan.why + '.' })]) : null,
        ...takenLines,
        ...targets.map((t) => {
          const waiting = roomOf(R.orders[t.id]), said = remoteSaid(R.status[t.id]);
          if (waiting) return el('div', { class: 'hint' }, [el('span', { text: 'Door ' + t.n + ': a new home of ' + roomSay(waiting) + (R.plans.indexOf(t.id) >= 0 ? ', with its plan,' : '') + ' waits for the game. ' }),
            el('button', { type: 'button', class: 'tiny', text: 'Take back door ' + t.n, onclick: () => sendRemote(t.id, null, '', again) })]);
          return said ? el('div', { class: 'hint', text: 'Door ' + t.n + ': ' + said }) : null;
        })]);
    }
    if (!here.length && !others.length && !fresh) { fill(remoteBox); return; }
    fill(remoteBox, el('div', { class: 'note' }, [
      el('div', {}, [title, el('span', { text: here.length ? plural(here.length, 'home') + ' at the doors of this building.' : (doors ? 'none at the doors of this building yet.' : 'none here.') }),
        el('span', { class: 'muted', text: ' Orders are read by the game when a save is loaded; the game must be closed to send one.' })]),
      ...here.map(homeRow), fresh,
      others.length ? el('details', { class: 'rothers' }, [el('summary', { text: 'Homes at other doors (' + others.length + ')' }), ...others.map(homeRow)]) : null]));
  }

  // The list of the addresses, one entry per building: a home made at one of their doors has a room of its own, away
  // from the map, so nothing has to be measured there. None was seen in the game, and the page says so.
  const AV = { id: null, q: '', area: 'all', entrance: 'all', more: 80 };
  function tabs(which) {
    const tab = (key, text, title, run) => el('button', { type: 'button', class: which === key ? 'on' : '', text, title, onclick: run });
    return el('div', { class: 'buttons btabs' }, [
      tab('doors', 'Homes at doors (' + addresses.length + ')', 'Buildings with a true entrance: a home is made at one of their doors', () => renderAddresses()),
      tab('inside', (BUILDER ? 'Rooms built inside (' : 'Other buildings (') + buildings.length + ')',
        BUILDER ? 'Empty volumes of the map, where rooms can be built in place' : 'Buildings found by the survey: a home is made at one of their corridor doors', () => renderBuildings(BV.id))]);
  }
  function renderAddresses(id) {
    let b = addresses.find((q) => q.id === id) || addresses.find((q) => q.id === AV.id) || addresses[0];
    AV.id = b.id;
    const SV = root.VCLSiteView;
    if (SV) SV.close();
    const head = el('div', { class: 'bhead' }), remoteBox = el('div', { class: 'bremote' }), listBox = el('div', { class: 'blist' }), countBox = el('div', { class: 'hint' });
    const homesAt = (x) => (Game.on && Game.remote ? Object.keys(Game.remote.homes).filter((h) => addressOf(Game.remote.homes[h].site) === x.id).length : 0);
    const drawRemote = () => {
      if (Game.on && Game.remote) return remotePanel(b, remoteBox, () => { drawRemote(); drawList(); });
      fill(remoteBox, el('div', { class: 'note' }, [el('span', { text: 'The game is not linked to this page yet, so a home cannot be made here from the Studio. In the game it can: M menu, "Buildings". ' }), linkButton()]));
    };
    const drawHead = () => {
      const g = b.gps, gps = g && [g.x, g.y, g.z].every(Number.isFinite) ? [g.x, g.y, g.z].map((v) => fr(v)).join(', ') : '';
      fill(head,
        el('div', {}, [el('b', { text: b.name }), el('span', { class: 'muted', text: [' ', b.district, b.street].filter(Boolean).join(' · ') })]),
        el('div', { class: 'note bmethod' }, [el('b', { text: plural(b.doors.length, 'door') + ' known: ' + (ENTRANCE[b.kind] || 'doors') + '. ' }),
          el('span', { text: 'A home made here has a room of its own, reached from the door through a short black screen.' })]),
        el('div', { class: 'note warn bsurvey' }, [el('b', { text: SURVEYED }),
          el('div', { text: 'Its doors were read in the map files. The first time you stand at the door in the game, the home takes its exact place.' }),
          gps ? el('div', { class: 'bgps' }, [el('span', { class: 'muted', text: 'Way in (x, y, z): ' }), el('code', { text: gps })]) : null]));
    };
    const rowsNow = () => {
      const q = AV.q.trim().toLowerCase();
      return addresses.filter((x) => (!q || [x.name, x.district, x.street, x.id].filter(Boolean).join(' ').toLowerCase().includes(q))
        && (AV.area === 'all' || x.district === AV.area) && (AV.entrance === 'all' || x.kind === AV.entrance))
        .sort((x, y) => homesAt(y) - homesAt(x) || (x.district || '').localeCompare(y.district || '') || x.name.localeCompare(y.name) || x.id.localeCompare(y.id));
    };
    const drawList = () => {
      const rows = rowsNow();
      if (rows.indexOf(b) >= AV.more) AV.more = Math.ceil((rows.indexOf(b) + 1) / 80) * 80;
      const some = rows.slice(0, AV.more);
      countBox.textContent = rows.length === addresses.length ? plural(rows.length, 'building') : rows.length + ' of ' + plural(addresses.length, 'building');
      fill(listBox, ...some.map((x) => el('button', { type: 'button', class: 'bsite' + (x === b ? ' on' : ''), onclick: () => { b = x; AV.id = x.id; drawList(); drawHead(); drawRemote(); } }, [
        el('span', { class: 'bname', text: x.name }),
        el('span', { class: 'muted', text: [x.district, x.street, plural(x.doors.length, 'door')].filter(Boolean).join(' · ') }),
        el('span', { class: 'btags' }, [el('span', { class: 'ltag survey', text: 'not visited yet' }), el('span', { class: 'ltag none', text: ENTRANCE[x.kind] || 'doors' }),
          homesAt(x) ? el('span', { class: 'ltag studio', text: plural(homesAt(x), 'home') }) : null])])),
      rows.length > some.length ? el('button', { type: 'button', class: 'tiny', text: 'Show ' + Math.min(80, rows.length - some.length) + ' more', onclick: () => { AV.more += 80; drawList(); } }) : null,
      rows.length ? null : el('div', { class: 'hint', text: 'No building matches.' }));
      const on = listBox.children ? Array.from(listBox.children).find((n) => String(n.className).includes(' on')) : null;
      if (on && typeof on.scrollIntoView === 'function') on.scrollIntoView({ block: 'nearest' });
    };
    if (!rowsNow().includes(b)) Object.assign(AV, { q: '', area: 'all', entrance: 'all' });
    const again = () => { AV.more = 80; drawList(); };
    const search = el('input', { type: 'search', placeholder: 'Search: name, street, district…', title: 'Search the buildings' });
    search.value = AV.q;
    search.addEventListener('keydown', (ev) => ev.stopPropagation());
    search.addEventListener('input', () => { AV.q = search.value; again(); });
    const pick = (title, key, options) => {
      const sel = el('select', { title }, options.map((o) => el('option', { value: o[0], text: o[1] })));
      sel.value = AV[key];
      sel.addEventListener('change', () => { AV[key] = sel.value; again(); });
      return sel;
    };
    const count = new Map();
    for (const x of addresses) if (x.district) count.set(x.district, (count.get(x.district) || 0) + 1);
    const side = el('div', { class: 'bside' }, [search, el('div', { class: 'bfilters' }, [
      pick('District', 'area', [['all', 'All districts']].concat(Array.from(count.keys()).sort().map((k) => [k, k + ' (' + count.get(k) + ')']))),
      pick('Kind of entrance', 'entrance', [['all', 'Any entrance']].concat(Object.keys(ENTRANCE).map((k) => [k, ENTRANCE[k][0].toUpperCase() + ENTRANCE[k].slice(1)])))]), countBox, listBox]);
    drawHead(); drawRemote(); drawList();
    dialog([el('h3', { text: 'Buildings' }), tabs('doors'), el('div', { class: 'bwrap' }, [side, el('div', { class: 'bmain' }, [head, remoteBox])])], null, 'wide');
    drawList();
  }
  // shown: a layout text to start from (undefined: the layout chosen for the building).
  function renderBuildings(id, shown) {
    let b = buildings.find((q) => q.id === id) || buildings[0];
    draftFrom(b, (shown !== undefined && P.Buildings.exact(b, shown)) || layoutOf(b));
    const many = buildings.length > 1;
    const head = el('div', { class: 'bhead' }), planBox = el('div', { class: 'bplan' }), composer = el('div', { class: 'bcompose' }), rest = el('div', { class: 'brest' });
    const siteBox = el('div', { class: 'bsite3d' });
    const remoteBox = el('div', { class: 'bremote' });
    const main = el('div', { class: 'bmain' }, [head, remoteBox, planBox, siteBox, composer, rest]);
    const SV = root.VCLSiteView;
    if (SV) SV.close();
    let siteView = null;
    const listBox = el('div', { class: 'blist' }), countBox = el('div', { class: 'hint' });
    let sketchEl = null, sk = null, inputs = [], readouts = {}, roomInputs = {}, planH = 1, planDrawn = 0;
    const width = (q) => P.Buildings.width(q);
    // The suggested order: buildings seen in the game, then sites that have a layout (in the Studio or waiting
    // in the game), then the sites of confidence A, then B, then the rest; in each class the widest first.
    const rank = (q) => (q.verified ? 0 : (layoutOf(q).units.length || (Game.layouts && typeof Game.layouts[q.id] === 'string') ? 1 : (q.confidence === 'A' ? 2 : (q.confidence === 'B' ? 3 : 4))));
    const twins = new Map();
    for (const q of buildings) twins.set(q.name, (twins.get(q.name) || 0) + 1);

    const drawRemote = () => remotePanel(b, remoteBox, () => drawRemote());

    const drawHead = () => {
      const gps = b.gps && [b.gps.x, b.gps.y, b.gps.z].every((v) => typeof v === 'number') ? [b.gps.x, b.gps.y, b.gps.z].map((v) => fr(v)).join(', ') : '';
      const gpsText = gps ? el('code', { text: gps }) : null;
      // The browser may refuse to copy (no permission): the numbers are then selected, ready for Ctrl+C.
      const select = () => {
        try { const r = document.createRange(); r.selectNodeContents(gpsText); const sel = root.getSelection(); sel.removeAllRanges(); sel.addRange(r); } catch (e) { /* nothing to select with */ }
        toast('Not copied (the browser refused). The numbers are selected: press Ctrl+C.', true);
      };
      const gpsLine = gps ? el('div', { class: 'bgps' }, [el('span', { class: 'muted', text: 'GPS point (x, y, z): ' }), gpsText,
        el('button', { type: 'button', class: 'tiny', text: 'Copy', title: 'Copy "' + gps + '"', onclick: () => {
          try { root.navigator.clipboard.writeText(gps).then(() => toast('Copied: ' + gps), select); } catch (e) { select(); }
        } })]) : null;
      fill(head,
        el('div', {}, [el('b', { text: b.name }), el('span', { class: 'muted', text: (b.district ? ' · ' + b.district : '') + ' · ' + plural(b.doors.length, 'door') + ' · ' + fr(width(b), 1) + ' m of wall' + (b.note ? ' · ' + b.note : '') })]),
        ((m) => el('div', { class: 'note bmethod' }, [el('b', { text: 'Homes here: ' + METHOD[m.key].tag + (m.homes ? ' (' + plural(m.homes, 'home') + ' at its doors)' : '') + '. ' }),
          el('span', { text: METHOD[m.key].help + (m.key === 'unverified' || m.key === 'remote' ? ' Such a home is furnished here like any other: enter it once in the game, then "From the game".' : '') })]))(methodOf(b)),
        b.verified ? null : el('div', { class: 'note warn bsurvey' }, [
          el('b', { text: SURVEYED }),
          el('div', { text: 'Its volume and doors were worked out from the map files, not checked in the game: the rooms may not match the real walls.' }),
          b.confidence ? el('div', { text: 'Confidence of the survey: ' + (CONFIDENCE[b.confidence] || b.confidence + '.') }) : null,
          typeof b.access === 'string' && b.access ? el('div', { text: 'Way in, as read from the map: ' + b.access + '.' }) : null,
          Array.isArray(b.checks) && b.checks.length ? el('div', { text: 'To check in the game:' }) : null,
          ...(Array.isArray(b.checks) ? b.checks : []).map((c) => el('div', { text: '• ' + String(c) })),
          gpsLine]),
        b.verified ? gpsLine : null);
      drawRemote();
    };

    // The 3D view of the site: what the game files place around the volume (js/siteview.js). Opened on demand,
    // it stays open from one building to the next; the rooms drawn in it follow the plan.
    const drawSite = () => {
      if (!SV) return;
      if (SV.current()) SV.close();
      siteView = null;
      const host = el('div', { class: 'svhost' });
      fill(siteBox, el('div', { class: 'buttons' }, [
        el('button', { type: 'button', class: BV.site3d ? 'on' : '', text: BV.site3d ? 'Hide the 3D view of the site' : '3D view of the site',
          title: 'What the game files place around this volume: shell, corridor, floor, what stands inside. Computed from the files, not seen in the game.',
          onclick: () => { BV.site3d = !BV.site3d; drawSite(); } })]),
        BV.site3d ? host : null);
      if (BV.site3d) siteView = SV.open(host, b, { el, rooms: () => SV.roomBoxes(sk, b.geo.height) });
    };

    const drawPlan = () => {
      if (!BUILDER) { fill(planBox); fill(rest); return; }
      const now = draft(b), view = now.layout || P.Buildings.NONE, cur = layoutOf(b), same = !!now.layout && view.text === cur.text, inGame = gameLayout(b);
      // custom rooms are drawn as they are typed or dragged, even while the game would refuse them
      const free = BV.custom && !!BV.plan, text = BV.plan ? L.encode(BV.plan) : null;
      sk = P.Buildings.sketch(b, free ? { units: L.draftUnits(b, BV.plan) } : view);
      // a volume much deeper than any ready-made room (they are about 4 m deep) is drawn up to PLAN_DEPTH metres
      // behind the wall, and said so: the rooms stay readable. Custom rooms can be as deep as the volume: more
      // of it is drawn then (what is drawn does not change while an edge is dragged)
      const drawn = BV.custom ? (BV.edgeH || Math.max(PLAN_DEPTH_CUSTOM, ...sk.rooms.map((r) => r.d + 1.5))) : PLAN_DEPTH;
      const cut = b.wall.depth > drawn + 1;
      const W = sk.x1 - sk.x0, H = cut ? P.r2(sk.hall + drawn) : sk.y1, top = BV.custom ? 380 : 300;
      planH = H; planDrawn = cut ? drawn : b.wall.depth;
      const pc = (v) => (Math.round(v * 10000) / 100) + '%';
      const box = (cls, x0, x1, y0, y1, kids, title) => el('div', { class: cls, title, style: 'left:' + pc((x0 - sk.x0) / W) + ';width:' + pc((x1 - x0) / W) + ';bottom:' + pc(y0 / H) + ';height:' + pc((y1 - y0) / H) }, kids);
      // What shows the limits of a custom room: how far its side edges can go (the end of the volume, or the
      // neighbour room), the stretch of front wall that must stay in the room (its door), the smallest room, and
      // the three edges that can be dragged.
      const side = b.rules.side, half = b.geo.door / 2 - b.rules.slack;
      const line = (cls, x, y0, y1, title, attrs) => el('div', Object.assign({ class: cls, title, style: 'left:' + pc((x - sk.x0) / W) + ';bottom:' + pc(y0 / H) + ';height:' + pc((y1 - y0) / H) }, attrs || {}));
      const customMarks = free ? sk.rooms.map((r, i) => {
        const lim = L.limits(b, BV.plan.units, r.door), at = L.at(b, r.door), yTop = Math.min(H, sk.hall + lim.depth[1]);
        const m0 = Math.max(r.x0, Math.min(at - lim.minWidth / 2, r.x1 - lim.minWidth));
        return [
          line('blimit c' + (i % 3), at + lim.lo, sk.hall, yTop, 'Apartment ' + r.door + ': its left edge cannot go further than here (' + fr(-lim.lo) + ' m left of its door)'),
          line('blimit c' + (i % 3), at + lim.hi, sk.hall, yTop, 'Apartment ' + r.door + ': its right edge cannot go further than here (' + fr(lim.hi) + ' m right of its door)'),
          r.x1 - r.x0 >= lim.minWidth - 0.005 && r.d >= lim.depth[0] - 0.005 ? box('bmin', m0, m0 + lim.minWidth, sk.hall, sk.hall + lim.depth[0], null, 'The smallest custom room: ' + fr(lim.minWidth, 1) + ' × ' + fr(lim.depth[0], 1) + ' m') : null,
          box('bdoorband', at - half, at + half, sk.hall, sk.hall + Math.min(0.25, H / 40), null, 'Door ' + r.door + ' must stay in the front wall of its room'),
          line('bedge left', r.x0, r.y0, r.y1, 'Left edge of apartment ' + r.door + ': drag it', { 'data-edge': r.door + ':left' }),
          line('bedge right', r.x1, r.y0, r.y1, 'Right edge of apartment ' + r.door + ': drag it', { 'data-edge': r.door + ':right' }),
          el('div', { class: 'bedge back', title: 'Back edge of apartment ' + r.door + ': drag it', 'data-edge': r.door + ':back',
            style: 'left:' + pc((r.x0 - sk.x0) / W) + ';width:' + pc((r.x1 - r.x0) / W) + ';bottom:' + pc(Math.min(H, r.y1) / H) })];
      }).flat() : [];
      // drawn to scale; a narrow volume is not blown up to the full width (300 px high at most, 380 for custom rooms)
      sketchEl = el('div', { class: 'bsketch' + (BV.custom ? ' free' : ''), style: 'aspect-ratio:' + fr(W) + ' / ' + fr(H) + ';max-width:' + Math.round(top * W / H) + 'px' }, [
        box('bvol' + (cut ? ' cut' : ''), sk.x0, sk.x1, sk.hall, H, [el('span', { text: 'Empty volume ' + fr(W) + ' × ' + fr(b.wall.depth) + ' m' + (cut ? ' (the first ' + fr(drawn, 1) + ' m behind the wall are drawn)' : '') })]),
        ...sk.rooms.map((r, i) => (r.custom
          ? box('bspan c' + (i % 3), r.span[0], r.span[1], sk.hall, Math.min(H, r.y1), null, 'The room builder keeps ' + fr(side) + ' m free on each side of a room')
          : box('bspan c' + (i % 3), r.span[0], r.span[1], sk.hall, H, null, 'The share of the volume of apartment ' + r.door))),
        ...sk.rooms.map((r, i) => box('broom c' + (i % 3), r.x0, r.x1, r.y0, Math.min(H, r.y1), [el('b', { text: 'Apartment ' + r.door }), el('span', { text: r.custom ? fr(r.w) + ' × ' + fr(r.d) + ' m' : r.kit })], r.name)),
        ...customMarks,
        // an entrance hall too small on the plan for its label (some 20 px deep, 36 px wide): the label goes just above it
        ...sk.doors.map((d) => box('bhall' + (d.used ? ' used' : '') + (Math.min(300, 640 * H / W) * sk.hall / H < 20 || Math.min(640, 300 * W / H) * d.width / W < 36 ? ' low' : ''), d.at - d.width / 2, d.at + d.width / 2, 0, sk.hall, [el('span', { text: 'Door ' + d.n })],
          'Door ' + d.n + ': entrance hall, ' + fr(sk.hall) + ' m' + (d.used ? '' : ' (no apartment behind it)'))),
        ...(now.layout && BV.plan ? sk.parties : []).map((p, i) => el('div', { class: 'bparty', 'data-party': String(i), title: 'Party line at ' + fr(p) + ' m: drag it',
          style: 'left:' + pc((p - sk.x0) / W) + ';bottom:' + pc(sk.hall / H) + ';height:' + pc((H - sk.hall) / H) }))]);
      const rooms = sk.rooms.map((r, i) => el('div', { class: 'pitem' }, [
        el('span', { class: 'ptext' }, [el('b', {}, [el('span', { class: 'bdot c' + (i % 3) }), r.name]),
          el('span', { class: 'muted', text: 'Door ' + r.door + ' · ' + r.kit + ' · ' + fr(r.w, r.custom ? 2 : 1) + ' × ' + fr(r.d) + ' m · ' + fr(r.area, 1) + ' m² · ' + money(r.price)
            + ' · ' + (r.measured ? 'measured in the game' : 'computed, not yet seen in game') })]),
        el('span', { class: 'pbuttons' }, [same
          ? el('button', { type: 'button', class: 'tiny', text: 'Open apartment ' + r.door, title: 'Its own project: its furniture, partitions, saved versions and backups', onclick: () => { closeDialog(); if (openHome(r.unit)) toast('"' + r.name + '" opened.'); } })
          : null])]));
      fill(planBox, sketchEl,
        el('div', { class: 'bcorridor', text: 'Corridor (you face into the building)' }),
        now.code ? el('div', { class: 'note bad', text: (free ? 'The game would refuse this: ' : '') + L.reason(now.code, text) + ' This layout cannot be used or sent.' }) : null,
        rooms.length ? el('div', { class: 'plist' }, rooms) : (now.code ? null : el('div', { class: 'hint', text: 'No apartment yet: choose a room behind a door below.' })));

      const cards = b.layouts.map((l) => el('button', { type: 'button', class: 'lcard' + (l === view ? ' on' : ''), title: 'Load this layout in the plan', onclick: () => { draftFrom(b, l); drawComposer(); drawPlan(); } }, [
        el('span', { text: l.label }),
        l === cur ? el('span', { class: 'ltag studio', text: 'chosen in the Studio' }) : null,
        inGame === l.text ? el('span', { class: 'ltag game', text: 'in the game' }) : null]));
      let link;
      const mine = cur.none ? 'no apartment' : cur.label;
      if (!Game.on) link = el('div', { class: 'hint', text: 'The game is not linked (the page was opened as a file). Start the Studio with Start-VCL-Studio.cmd to send a layout' + (cur.none ? '.' : ', or use: python tools\\studio_bridge.py layout ' + b.id + ' "' + cur.text + '"') });
      else if (Game.noLayouts) link = el('div', { class: 'note warn', text: OLD.replace(' Nothing was sent.', '') });
      else if (inGame === undefined) link = el('div', { class: 'note warn', text: 'The layout the game has could not be read.' });
      else link = el('div', { class: 'note' + (inGame === cur.text ? '' : ' warn') }, [
        el('div', { text: 'In the game: ' + labelOf(b, inGame) + (typeof Game.layouts[b.id] === 'string' ? '' : (b.default === null ? ' (nothing was sent yet)' : ' (nothing was sent yet: its own default)')) }),
        el('div', { text: 'In the Studio: ' + mine }),
        el('div', { text: inGame === cur.text ? 'The game already has the layout chosen in the Studio.' : 'They differ: the game does not have the layout chosen in the Studio yet.' })]);
      const said = Game.on && !Game.noLayouts ? gameSaid(b) : null;
      fill(rest,
        b.layouts.length ? el('div', { class: 'hint', text: 'Ready-made layouts of this building (click one to load it in the plan):' }) : null,
        b.layouts.length ? el('div', { class: 'lcards' }, cards) : null,
        el('div', { class: 'buttons' }, [
          now.layout && !same ? el('button', { type: 'button', class: 'accent', text: view.none ? 'Use no apartment' : 'Use this layout', title: 'Make it the layout of ' + b.name + ' in the Studio',
            onclick: () => chooseLayout(b, view.text, () => renderBuildings(b.id), () => renderBuildings(b.id, view.text)) }) : null,
          now.layout && !same ? el('button', { type: 'button', text: 'Back to the chosen layout', onclick: () => { draftFrom(b, cur); drawComposer(); drawPlan(); } }) : null,
          same && Game.on && inGame !== undefined && inGame !== cur.text
            ? el('button', { type: 'button', class: 'accent', text: 'Send this layout to the game', onclick: () => sendLayout(b, cur, () => showBuildings(b.id)) }) : null]),
        link,
        said ? el('div', { class: said.cls + ' bsaid', text: said.text }) : (Game.on && !Game.noLayouts && inGame !== undefined
          ? el('div', { class: 'hint bquiet', text: typeof Game.layouts[b.id] === 'string'
            ? 'The game has not reported on this layout yet: it has not started since the layout was sent (or its files are older). It reports what it did with each layout every time it starts.'
            : 'The game has reported nothing about this building: it only reports on the buildings that had a layout waiting when it started.' }) : null));
      const on = cards[b.layouts.indexOf(view)];
      if (on && typeof on.scrollIntoView === 'function') on.scrollIntoView({ block: 'nearest' });
      // the figures of each custom room, next to its fields
      for (const r of (free ? sk.rooms : [])) if (readouts[r.door]) readouts[r.door].textContent = fr(r.w) + ' × ' + fr(r.d) + ' m · ' + fr(r.area, 1) + ' m² · ' + money(r.price);
      if (siteView) siteView.setRooms();
    };

    // Custom rooms: behind each door, no apartment or a room with its three sizes; a ready-made room gives a size to start from.
    const drawCustom = () => {
      const rows = [];
      for (const d of b.doors) {
        const u = BV.plan ? BV.plan.units.find((q) => q.door === d.n) : null;
        const sel = el('select', { title: 'Custom room behind door ' + d.n }, [el('option', { value: '0', text: 'No apartment' }), el('option', { value: 'c', text: 'Custom room' })]);
        sel.value = u ? 'c' : '0';
        sel.addEventListener('change', () => { setCustom(b, d.n, sel.value === 'c'); drawComposer(); drawPlan(); });
        const size = u ? el('select', { title: 'Start from a ready-made size (door ' + d.n + ')' }, [el('option', { value: '0', text: 'Start from a ready-made size…' }),
          ...b.kits.map((k) => el('option', { value: String(k.n), text: k.name + ' (' + fr(k.w, 1) + ' × ' + fr(k.d) + ' m)' }))]) : null;
        if (size) { size.value = '0'; size.addEventListener('change', () => { if (Number(size.value)) setCustom(b, d.n, true, Number(size.value)); drawComposer(); drawPlan(); }); }
        rows.push(el('div', { class: 'crow' }, [el('span', { text: 'Door ' + d.n }), sel, size]));
        if (!u) continue;
        const lim = L.limits(b, BV.plan.units, d.n);
        // left is typed as a distance to the left of the door (the layout text has it negative)
        const fields = [['left', 'Left of the door', -1, [-lim.left[1], -lim.left[0]]], ['right', 'Right of the door', 1, lim.right], ['depth', 'Depth', 1, lim.depth]].map(([key, label, sign, range]) => {
          const input = el('input', { type: 'number', step: '0.01', min: fr(range[0]), max: fr(range[1]), 'data-room': d.n + ':' + key,
            title: label + ' (door ' + d.n + '), in metres: from ' + fr(range[0]) + ' to ' + fr(range[1]) + (range[0] > range[1] ? ' (no value works while the other sizes stay)' : '') });
          input.value = fr(sign * u[key]);
          input.addEventListener('keydown', (ev) => ev.stopPropagation());
          // typed values are taken as they are, to the centimetre: the plan shows them and says when the game would refuse
          const set = (final) => {
            const v = Number(input.value), room = BV.plan && BV.plan.units.find((q) => q.door === d.n);
            if (room && Number.isFinite(v) && input.value !== '' && Math.abs(v) < 1000) room[key] = sign * Math.round(v * 100) / 100 + 0;
            if (final) drawComposer();
            drawPlan();
          };
          input.addEventListener('input', () => set(false));
          input.addEventListener('change', () => set(true));
          roomInputs[d.n + ':' + key] = input;
          return el('label', { class: 'cfield' }, [el('span', { text: label }), input, el('span', { class: 'muted', text: 'm · ' + fr(range[0]) + ' to ' + fr(range[1]) })]);
        });
        readouts[d.n] = el('b', { class: 'cread' });
        rows.push(el('div', { class: 'crow croom' }, fields), el('div', { class: 'crow croom' }, [el('span', { text: 'Apartment ' + d.n }), readouts[d.n]]));
      }
      fill(composer,
        el('div', { class: 'panel-title', text: 'Compose a layout: custom rooms' }),
        el('div', { class: 'hint', text: 'Each room is a rectangle behind its own door: drag its left, right and back edges on the plan, or type how far it goes on each side of the middle of its door and how deep it is (metres, steps of 1 cm). '
          + 'A room is at least ' + fr(L.limits(b, [], 1).minWidth, 1) + ' m wide and ' + fr(L.limits(b, [], 1).depth[0], 1) + ' m deep, keeps its door in its front wall, stops ' + fr(b.rules.side) + ' m before the ends of the volume and leaves ' + fr(Math.ceil(2 * b.rules.side * 100 - 1e-9) / 100) + ' m to a neighbour room. The dashed lines on the plan show how far each side can go.' }),
        ...rows,
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny', text: 'Back to ready-made rooms', title: 'A layout is made of ready-made rooms or of custom rooms, not both', onclick: () => { toReady(b); drawComposer(); drawPlan(); } })]),
        el('div', { class: 'hint bfree', text: CUSTOM_LIMITS }));
    };

    // One choice per door, then one field per party line.
    const drawComposer = () => {
      inputs = []; readouts = {}; roomInputs = {};
      if (!BUILDER) { fill(composer); return; }
      if (!b.compose) { fill(composer, el('div', { class: 'hint', text: 'This building only has its ready-made layouts.' })); return; }
      if (BV.custom) return drawCustom();
      const doors = b.doors.map((d) => {
        const sel = el('select', { title: 'The room behind door ' + d.n }, [el('option', { value: '0', text: 'No apartment' }),
          ...b.kits.map((k) => {
            const why = L.tooDeep(b, k.n) ? 'deeper than the space behind the wall' : (L.fit(b, k.n, d.lo, d.hi) ? '' : 'does not fit behind this door');
            return el('option', Object.assign({ value: String(k.n), text: k.name + ' (' + fr(k.w, 1) + ' × ' + fr(k.d) + ' m)' + (why ? ' - ' + why : '') }, why ? { disabled: '' } : {}));
          })]);
        sel.value = String(BV.picks[d.n] || 0);
        sel.addEventListener('change', () => { setPick(b, d.n, Number(sel.value) || 0); drawComposer(); drawPlan(); });
        return el('div', { class: 'crow' }, [el('label', { class: 'crow' }, [el('span', { text: 'Door ' + d.n }), sel]),
          el('button', { type: 'button', class: 'tiny', text: 'Custom room', title: 'Draw the room behind door ' + d.n + ' at the size you want. The rooms already chosen become custom rooms of the same size.',
            onclick: () => { toCustom(b, d.n); drawComposer(); drawPlan(); } })]);
      });
      const order = BV.plan ? BV.plan.units.slice().sort((x, y) => L.at(b, x.door) - L.at(b, y.door)) : [];
      const lines = (BV.plan ? BV.plan.parties : []).map((p, i) => {
        const range = L.rangeAt(b, BV.plan, i) || [p, p];
        const input = el('input', { type: 'number', step: '0.01', min: fr(range[0]), max: fr(range[1]), title: 'Where the two apartments are separated, in metres along the wall (0 at door 1)' });
        input.value = fr(p);
        input.addEventListener('keydown', (ev) => ev.stopPropagation());
        const set = (final) => {
          const v = Number(input.value), r = L.rangeAt(b, BV.plan, i);
          if (!Number.isFinite(v) || input.value === '' || !r) { if (final) drawComposer(); return; }
          BV.plan.parties[i] = P.r2(Math.min(r[1], Math.max(r[0], v)));
          BV.moved = true;
          if (final) drawComposer();
          drawPlan();
        };
        input.addEventListener('input', () => set(false));
        input.addEventListener('change', () => set(true));
        inputs[i] = input;
        return el('label', { class: 'crow' }, [el('span', { text: 'Party line between doors ' + order[i].door + ' and ' + order[i + 1].door }), input,
          el('span', { class: 'muted', text: 'm · from ' + fr(range[0]) + ' to ' + fr(range[1]) + (range[0] === range[1] ? ' (no play)' : '') })]);
      });
      const deep = b.kits.filter((k) => L.tooDeep(b, k.n));
      fill(composer,
        el('div', { class: 'panel-title', text: 'Compose a layout' }),
        el('div', { class: 'hint', text: 'Choose the room behind each door. The rooms are the ready-made rooms of the in-game builder; a party line is where two neighbouring apartments are separated (drag it on the plan, or type its position). "Custom room" lets you draw a room of any width and depth instead.' }),
        ...doors, ...lines,
        ...deep.map((k) => el('div', { class: 'hint', text: k.name + ': ' + L.reason('no_depth') })));
    };

    // The list of buildings: search and filters when there are many.
    const shownRows = () => {
      const q = BV.q.trim().toLowerCase();
      const rows = buildings.filter((x) => (!q || (x.name + ' ' + (x.district || '') + ' ' + x.id).toLowerCase().includes(q))
        && (BV.kind === 'all' || (BV.kind === 'seen') === x.verified) && (BV.conf === 'all' || x.confidence === BV.conf)
        && (BV.method === 'all' || methodOf(x).key === BV.method)
        && x.doors.length >= BV.doors && width(x) >= BV.width);
      const by = { name: (x, y) => x.name.localeCompare(y.name) || x.id.localeCompare(y.id), width: (x, y) => width(y) - width(x), doors: (x, y) => y.doors.length - x.doors.length,
        best: (x, y) => rank(x) - rank(y) || width(y) - width(x) };
      return rows.sort((x, y) => (BV.sort === 'name' ? 0 : by[BV.sort](x, y)) || Number(y.verified) - Number(x.verified) || by.name(x, y));
    };
    const drawList = () => {
      const rows = shownRows();
      if (rows.indexOf(b) >= BV.more) BV.more = Math.ceil((rows.indexOf(b) + 1) / 80) * 80;
      const some = rows.slice(0, BV.more);
      countBox.textContent = rows.length === buildings.length ? plural(buildings.length, 'building') : rows.length + ' of ' + plural(buildings.length, 'building');
      fill(listBox, ...some.map((x) => {
        const n = layoutOf(x).units.length;
        return el('button', { type: 'button', class: 'bsite' + (x === b ? ' on' : ''), onclick: () => { b = x; draftFrom(b, layoutOf(b)); drawList(); drawHead(); drawComposer(); drawPlan(); drawSite(); } }, [
          el('span', { class: 'bname', text: x.name }),
          el('span', { class: 'muted', text: [x.district, plural(x.doors.length, 'door'), fr(width(x), 1) + ' m', x.confidence ? 'confidence ' + x.confidence : '', twins.get(x.name) > 1 ? x.id : ''].filter(Boolean).join(' · ') }),
          el('span', { class: 'btags' }, [
            el('span', { class: 'ltag ' + (x.verified ? 'game' : 'survey'), text: x.verified ? 'measured in the game' : 'surveyed offline' }),
            ((m) => (m.key === 'unverified' && !m.homes ? null : el('span', { class: 'ltag ' + METHOD[m.key].cls, title: METHOD[m.key].help,
              text: METHOD[m.key].tag + (m.homes ? ' (' + plural(m.homes, 'home') + ')' : '') })))(methodOf(x)),
            n ? el('span', { class: 'ltag studio', text: plural(n, 'apartment') }) : (BUILDER ? el('span', { class: 'ltag none', text: 'no apartment yet' }) : null)])]);
      }),
      rows.length > some.length ? el('button', { type: 'button', class: 'tiny', text: 'Show ' + Math.min(80, rows.length - some.length) + ' more', onclick: () => { BV.more += 80; drawList(); } }) : null,
      rows.length ? null : el('div', { class: 'hint', text: 'No building matches.' }));
      reveal();
    };
    // The building shown is brought into sight in the list (the list shows 80 at a time: more when it is further down).
    const reveal = () => {
      const on = listBox.children ? Array.from(listBox.children).find((n) => String(n.className).includes(' on')) : null;
      if (on && typeof on.scrollIntoView === 'function') on.scrollIntoView({ block: 'nearest' });
    };
    let side = null;
    if (many) {
      if (!shownRows().includes(b)) Object.assign(BV, { q: '', kind: 'all', conf: 'all', method: 'all', doors: 0, width: 0 });       // the building shown is always in the list
      const again = () => { BV.more = 80; drawList(); };
      const search = el('input', { type: 'search', placeholder: 'Search: name, district…', title: 'Search the buildings' });
      search.value = BV.q;
      search.addEventListener('keydown', (ev) => ev.stopPropagation());
      search.addEventListener('input', () => { BV.q = search.value; again(); });
      const pick = (title, key, options, number) => {
        const sel = el('select', { title }, options.map((o) => el('option', { value: String(o[0]), text: o[1] })));
        sel.value = String(BV[key]);
        sel.addEventListener('change', () => { BV[key] = number ? Number(sel.value) : sel.value; again(); });
        return sel;
      };
      const confs = Array.from(new Set(buildings.map((x) => x.confidence).filter(Boolean))).sort();
      const filters = buildings.length >= LIST_FILTERS ? el('div', { class: 'bfilters' }, [
        pick('Seen in the game or not', 'kind', [['all', 'All buildings'], ['seen', 'Measured in the game'], ['survey', 'Surveyed offline']]),
        confs.length ? pick('Confidence of the survey', 'conf', [['all', 'Any confidence']].concat(confs.map((c) => [c, 'Confidence ' + c]))) : null,
        pick('How homes are made there. "Private room at the door" and "Marked as not usable" come from the game, when VCL Studio is started with its local server', 'method',
          [['all', 'Any build method'], ...(BUILDER ? [['physical', 'Built inside the building']] : []), ['remote', 'Private room at the door'], ['unverified', 'Not visited yet'], ['unsupported', 'Marked as not usable']]),
        pick('Number of doors', 'doors', [[0, 'Any doors'], [2, '2 doors or more'], [3, '3 doors or more']], true),
        pick('Usable width along the wall', 'width', [[0, 'Any width'], [10, '10 m or more'], [15, '15 m or more'], [20, '20 m or more']], true),
        pick('Order of the list. Suggested: buildings seen in the game, then sites with a layout, then confidence A, then B; the widest first', 'sort', [['best', 'Suggested order'], ['name', 'By name'], ['width', 'Widest first'], ['doors', 'Most doors first']])]) : null;
      side = el('div', { class: 'bside' }, [buildings.length >= LIST_FILTERS ? search : null, filters, countBox, listBox]);
      drawList();
    }

    // Dragging a party line on the plan.
    const lineOf = (ev) => { const v = ev.target && typeof ev.target.getAttribute === 'function' ? ev.target.getAttribute('data-party') : null; return v === null || v === undefined || v === '' ? -1 : Number(v); };
    const edgeOf = (ev) => {
      const v = ev.target && typeof ev.target.getAttribute === 'function' ? ev.target.getAttribute('data-edge') : null, m = typeof v === 'string' ? /^(\d+):(left|right|back)$/.exec(v) : null;
      return m ? { door: Number(m[1]), edge: m[2] } : null;
    };
    const capture = (ev) => {
      if (typeof main.setPointerCapture === 'function' && ev.pointerId !== undefined) { try { main.setPointerCapture(ev.pointerId); } catch (e) { /* not captured: the drag still works inside the plan */ } }
      if (ev.preventDefault) ev.preventDefault();
    };
    main.addEventListener('pointerdown', (ev) => {
      const edge = BV.custom && BV.plan ? edgeOf(ev) : null;
      if (edge && BV.plan.units.some((u) => u.door === edge.door)) { BV.edge = edge; BV.edgeH = planDrawn; capture(ev); return; }
      const i = lineOf(ev);
      if (i < 0 || !BV.plan || !(i < BV.plan.parties.length)) return;
      BV.drag = i;
      if (typeof main.setPointerCapture === 'function' && ev.pointerId !== undefined) { try { main.setPointerCapture(ev.pointerId); } catch (e) { /* not captured: the drag still works inside the plan */ } }
      if (ev.preventDefault) ev.preventDefault();
    });
    // Dragging an edge of a custom room: it follows the pointer to the centimetre and stops at its limits (the end
    // of the volume, the neighbour room, the door, the smallest room, what is drawn of a deep volume).
    const moveEdge = (ev) => {
      const u = BV.plan.units.find((q) => q.door === BV.edge.door), box = sketchEl.getBoundingClientRect();
      if (!u || !(box.width > 0) || !(box.height > 0)) return;
      const lim = L.limits(b, BV.plan.units, u.door), key = BV.edge.edge === 'back' ? 'depth' : BV.edge.edge;
      const range = key === 'depth' ? [lim.depth[0], Math.min(lim.depth[1], Math.floor(planDrawn * 100 + 1e-6) / 100)] : lim[key];
      if (range[0] > range[1]) return;
      const raw = key === 'depth' ? (box.top + box.height - ev.clientY) / box.height * planH - sk.hall : sk.x0 + (ev.clientX - box.left) / box.width * (sk.x1 - sk.x0) - L.at(b, u.door);
      const v = Math.min(range[1], Math.max(range[0], Math.round(raw * 100) / 100)) + 0;
      if (v === u[key]) return;
      u[key] = v;
      const input = roomInputs[u.door + ':' + key];
      if (input) input.value = fr(key === 'left' ? -v : v);
      drawPlan();
    };
    main.addEventListener('pointermove', (ev) => {
      if (BV.edge && BV.custom && BV.plan && sketchEl) return moveEdge(ev);
      if (BV.drag === null || !BV.plan || !sketchEl) return;
      const box = sketchEl.getBoundingClientRect(), range = L.rangeAt(b, BV.plan, BV.drag);
      if (!range || !(box.width > 0)) return;
      const v = P.r2(Math.min(range[1], Math.max(range[0], sk.x0 + (ev.clientX - box.left) / box.width * (sk.x1 - sk.x0))));
      if (v === BV.plan.parties[BV.drag]) return;
      BV.plan.parties[BV.drag] = v; BV.moved = true;
      if (inputs[BV.drag]) inputs[BV.drag].value = fr(v);
      drawPlan();
    });
    const drop = () => { if (BV.drag === null && !BV.edge) return; BV.drag = null; BV.edge = null; BV.edgeH = null; drawComposer(); drawPlan(); };
    main.addEventListener('pointerup', drop);
    main.addEventListener('pointercancel', drop);

    drawHead(); drawComposer(); drawPlan(); drawSite();
    dialog([el('h3', { text: 'Buildings' }), addresses.length ? tabs('inside') : null, many ? el('div', { class: 'bwrap' }, [side, main]) : main], null, many ? 'wide' : '');
    if (many) reveal();                       // now that the list is on the page
  }
  // Sends the layout chosen for a building to the game, after a confirmation in plain words. `done` runs after
  // a successful send.
  function sendLayout(b, layout, done) {
    const inGame = gameLayout(b);
    dialog([el('h3', { text: 'Send the layout of ' + b.name + ' to the game?' }),
      el('div', { text: 'New layout: ' + (layout.none ? 'no apartment' : layout.label) }),
      inGame !== undefined ? el('div', { class: 'hint', text: 'In the game now: ' + labelOf(b, inGame) }) : null,
      b.verified ? null : el('div', { class: 'note warn', text: SURVEYED + ': nobody has seen these rooms in the game. They may not match the real walls.' }),
      layout.units.some((u) => u.custom) ? el('div', { class: 'note warn', text: CUSTOM_LIMITS }) : null,
      el('div', { class: 'note' }, [
        el('div', { text: '• The game must be closed. It is checked again when you confirm.' }),
        el('div', { text: '• The rooms of the building are rebuilt at the next start of the game.' }),
        el('div', { text: '• Furniture that ends up outside a smaller room stays stored, but is hidden until the room is big enough again.' }),
        el('div', { text: '• Apartments are bought separately in the game.' })]),
      el('div', { class: 'hint', text: 'Only the layout of this building is changed; a dated copy of the game\'s exchange file is made first.'
        + (layout.composed ? ' The game checks a composed layout again when it starts; "Buildings" then shows whether it applied or refused it.' : '') })],
    [{ label: 'Cancel' }, { label: 'Send the layout', cls: 'accent', run: async () => {
      let r;
      try { r = await api('/api/buildings', { building: b.id, layout: layout.none ? null : layout.text }); } catch (e) { toast(DOWN, true); return; }
      const res = r.res;
      if (res && res.ok) {
        toast('Layout of ' + b.name + ' sent to the game: ' + (layout.none ? 'no apartment' : layout.label) + '. The rooms are rebuilt at the next start of the game.');
        if (done) done();
      } else if (r.status === 404) toast(OLD, true);
      else if (res && res.code === 'unknown') toast(UNSURE, true);
      else if (res && res.code === 'running') toast('The game is running: close it, then send the layout again. Nothing was sent.', true);
      else if (res && res.code === 'unknown_layout') toast(OLD, true);              // a server from before composed layouts
      else toast('Layout refused: ' + ((res && ((L.REASONS[res.code] && L.reason(res.code, layout.text)) || res.error || res.code)) || r.status) + ' Nothing was sent.', true);
    } }]);
  }

  function exportProject() {
    const a = S.audit;
    const go = () => { download(GD.pack(S.doc), S.doc.property.id.replace(/[^\w.-]+/g, '_') + '.vclproject.json'); toast('Project file downloaded. See Help to send it to the game.'); };
    if (a.over) return toast('More than ' + P.MAX_ITEMS + ' items: the game will refuse this project.', true);
    if (a.outside.size) return ask(a.outside.size + ' item(s) outside the home will be ignored by the game. Export anyway?', 'Export', go);
    go();
  }
  // The plan on paper (js/sheet.js): made when the page is printed, whether from the menu or with the browser's own Ctrl+P.
  function makeSheet() {
    const Sheet = root.VCLSheet, box = $('sheet'), f = currentFloor(), rows = Sheet.list(S.doc, defOf), half = Math.ceil(rows.length / 2);
    const svg = S.doc.villa ? VD.picture(VD.pack(S.doc), { width: 960, height: 640, paper: true, k: Garage.here() }) : Garage.on() ? GD.picture(GD.make(GD.plan(S.doc), S.doc.property.name, S.doc.meta), { width: 960, height: 640, paper: true }) : Sheet.drawing(S.doc, { floor: f, defOf, colourOf: (e) => Shapes.CSS[e ? e.cat : 'other'] || Shapes.CSS.other, rooms: S.rooms });
    const draw = root.DOMParser ? document.importNode(new root.DOMParser().parseFromString(svg, 'image/svg+xml').documentElement, true) : el('img', { src: Library.imageUrl(svg), alt: '' });
    const table = (list) => el('table', {}, list.map((r) => el('tr', {}, [el('td', { text: r.count + ' ×' }), el('td', { text: r.name }), el('td', { text: r.size ? r.size + ' cm' : '' })])));
    fill(box, el('div', { class: 'sh-head' }, [el('b', { text: S.name || S.doc.property.name }), el('span', { text: [S.name && S.name !== S.doc.property.name ? S.doc.property.name : '', S.doc.floors.length > 1 ? f.name : '', String($('st-area').textContent || '').replace(' on this level', ''), contents(P.pack(S.doc))].filter(Boolean).join(' · ') })]),
      draw, el('h3', { text: 'Furniture (width × depth × height)' }), el('div', { class: 'sh-list' }, [table(rows.slice(0, half)), table(rows.slice(half))]),
      el('div', { class: 'sh-foot', text: 'VCL Studio · Vice Coast Living. Unofficial fan project.' }));
  }
  function printPlan() {
    if (typeof root.print !== 'function') return toast('This browser cannot print.', true);
    makeSheet(); root.print();
  }
  // A .vcl file: the project with its name, a few words and its groups, to pass on or keep.
  function shareProject() {
    const Share = window.VCLShare;
    if (!Share) return toast('Sharing is not available in this page.', true);
    const name = el('input', { type: 'text', maxlength: String(Share.LIMITS.name), value: S.name || S.doc.property.name });
    const words = el('textarea', { rows: '3', maxlength: String(Share.LIMITS.description), placeholder: 'A few words about this project (optional)' });
    dialog([el('h3', { text: 'Share as .vcl' }),
      el('div', { class: 'hint', text: 'The file holds the plan, the partitions and the references of the furniture. It holds no resource of the game.' }),
      el('label', { text: 'Name' }), name, el('label', { text: 'Description' }), words],
    [{ label: 'Cancel' }, { label: 'Download', cls: 'accent', run: () => {
      const now = new Date().toISOString();
      const unit = unitOf(S.doc.property.id);
      const res = Share.wrap(GD.pack(S.doc), { meta: { name: name.value, description: words.value, created: now, modified: now, app: 'VCL Studio' },
        method: unit ? 'physical' : templates.some((t) => t.property.id === S.doc.property.id) ? 'native' : 'free', groups: groupsFor(groupIndexes()) });
      if (!res.ok) return toast(Share.MESSAGES.bad_project + '.', true);
      download(res.share, Share.fileName(res.share));
      toast('Share file downloaded.');
    } }]);
  }
  // The gallery of new apartments: the ready-made plans as cards (picture, size, what they hold), an empty room of
  // any size, and the open home again, empty. Furnished unless the switch is turned off (kept while the page is open).
  const NEW = { furnished: true, density: 'standard' };
  function openNew(make, then) {
    const go = () => { load(make()); if (then) then(); toast('"' + S.doc.property.name + '" is open. "Save" keeps it in "My projects".'); };
    closeDialog();
    if (!(S.doc && (S.doc.items.length || S.doc.villa) && S.dirty)) return go();
    dialog([el('h3', { text: 'The open plan has unsaved changes' }), el('div', { class: 'hint', text: 'It is not lost: a free plan goes under "Put aside" in "My projects", and a home of the game keeps its own copy.' })],
      [{ label: 'Cancel' }, { label: 'Open the new one', cls: 'accent', run: go }]);
  }
  // ---- Auto Design (js/autodesign.js): a few wishes, whole furnished homes to choose from. The wishes and the homes
  // proposed last stay while the page is open.
  const AD = root.VCLAutodesign, WISH = { by: 'size', width: 10, depth: 8, surface: 80, bedrooms: 2, bathrooms: 1, kitchen: 'open', style: 'modern', density: 'standard', windows: 'some', budget: '', seed: 1, result: null, turn: 0 };
  function wishes() {
    const num = (v) => (v === '' || v === null ? undefined : Number(v));
    return Object.assign({ bedrooms: Number(WISH.bedrooms), bathrooms: Number(WISH.bathrooms), kitchen: WISH.kitchen, style: WISH.style, density: WISH.density, windows: WISH.windows, seed: WISH.seed, count: 4 },
      WISH.by === 'size' ? { width: num(WISH.width), depth: num(WISH.depth) } : { surface: num(WISH.surface) }, num(WISH.budget) === undefined ? {} : { budget: num(WISH.budget) });
  }
  function autoDesign() {
    const dollars = (v) => '$' + Math.round(v).toLocaleString('en-US'), out = el('div', { class: 'ad-out', id: 'ad-out' }), form = el('div', { class: 'ad-form' });
    const field = (label, node) => el('label', { class: 'ad-field' }, [el('span', { text: label }), node]);
    const number = (key, min, max, step, hint) => { const n = el('input', { type: 'number', min, max, step, placeholder: hint || '' }); n.value = WISH[key]; n.addEventListener('keydown', (e) => e.stopPropagation()); n.addEventListener('change', () => { WISH[key] = n.value; }); return n; };
    const choice = (key, options, then) => { const s = el('select', {}, options.map(([v, text]) => { const o = el('option', { value: v, text }); if (String(v) === String(WISH[key])) o.selected = true; return o; })); s.value = String(WISH[key]); s.addEventListener('change', () => { WISH[key] = s.value; if (then) then(); }); return s; };
    const drawForm = () => fill(form,
      field('Size', choice('by', [['size', 'Width and depth'], ['surface', 'Surface']], drawForm)),
      ...(WISH.by === 'size' ? [field('Width (m)', number('width', AD.LIMITS.min, AD.LIMITS.max, 0.5)), field('Depth (m)', number('depth', AD.LIMITS.min, AD.LIMITS.max, 0.5))] : [field('Surface (m²)', number('surface', 9, 625, 1))]),
      field('Bedrooms', choice('bedrooms', [[0, 'Studio'], [1, '1'], [2, '2'], [3, '3'], [4, '4']])), field('Bathrooms', choice('bathrooms', [[1, '1'], [2, '2']])),
      field('Kitchen', choice('kitchen', [['open', 'Open'], ['closed', 'Closed']])), field('Style', choice('style', AD.STYLES.map((s) => [s.id, s.name]))),
      field('Furniture', choice('density', [['minimal', 'Minimal'], ['standard', 'Standard'], ['detailed', 'Detailed']])), field('Windows', choice('windows', [['none', 'None'], ['some', 'Some'], ['many', 'Many']])), field('Budget ($)', number('budget', 0, 100000000, 1000, 'no limit')),
      el('button', { type: 'button', class: 'accent', text: 'Design', onclick: () => run(() => { WISH.seed = 1; return AD.generate(wishes()); }) }));
    // The work takes a moment and holds the page: say so first, let the page draw it, then start.
    const run = (make) => {
      const turn = ++WISH.turn;
      fill(out, el('div', { class: 'hint ad-wait', role: 'status', text: 'Designing…' }));
      setTimeout(() => {
        if (turn !== WISH.turn) return;                        // asked again meanwhile
        let r;
        try { r = make(); } catch (e) { r = { ok: false, problem: 'This design could not be finished (' + (e && e.message || e) + '). Try another size or style.', proposals: [], notes: [] }; }
        if (r.ok) WISH.result = r;
        show(r);
      }, 30);
    };
    const again = (p, locks) => run(() => AD.regenerate(p, { seed: ++WISH.seed, lock: locks.filter((l) => l.box.checked).map((l) => l.id) }));
    const card = (p, i) => {
      const lock = (id, text) => { const box = el('input', { type: 'checkbox' }); box.checked = false; return { id, box, node: el('label', { class: 'ad-lock' }, [box, el('span', { text })]) }; };
      const locks = [lock('layout', 'Partitions'), lock('finish', 'Finishes')].concat(p.rooms.map((r) => lock(r.name, r.name))), make = () => clone(p.project);
      return el('div', { class: 'pcard' }, [
        el('button', { type: 'button', class: 'ppic', title: 'Open "' + p.title + '"', onclick: () => openNew(make) }, [el('img', { src: planImage(p.project), alt: '', decoding: 'sync' })]),
        el('div', { class: 'phead' }, [el('b', { text: (i + 1) + ' · ' + p.title })]),
        el('div', { class: 'muted', text: p.request.width + ' x ' + p.request.depth + ' m · ' + p.objects + ' items · about ' + dollars(p.cost.total) }),
        ...p.notes.map((n) => el('div', { class: 'hint', text: n })),
        el('details', {}, [el('summary', { text: 'Keep, and change the rest' }), el('div', { class: 'ad-locks' }, locks.map((l) => l.node)), el('div', { class: 'hint', text: 'Keeping a room keeps the partitions too.' }), el('button', { type: 'button', class: 'tiny', text: 'Regenerate', onclick: () => again(p, locks) })]),
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny accent', text: 'Open', onclick: () => openNew(make) })])]);
    };
    const table = (list) => {
      const c = AD.compare(list), row = (name, values, best) => el('tr', {}, [el('td', { text: name }), ...values.map((v, i) => el('td', { class: i === best ? 'best' : '', text: v }))]);
      return el('table', { class: 'ad-table' }, [el('tr', {}, [el('th', { text: '' }), ...c.titles.map((t, i) => el('th', { text: (i + 1) + ' · ' + t }))]),
        ...c.rooms.map((r) => row(r.name, r.areas.map((v) => (v === null ? '–' : fr(v, 1) + ' m²')))), row('Items', c.objects.map(String)), row('Weight in game', c.weight.map((v) => '' + (v && typeof v === 'object' ? v.total : v)), c.best.lightest),
        row('Furniture (estimate)', c.furniture.map(dollars)), row('Total (estimate)', c.total.map(dollars), c.best.cheapest), row('Longest walk', c.longestWalk.map((v) => fr(v, 1) + ' m'), c.best.shortestWalk)]);
    };
    const show = (r) => {
      if (!r) return fill(out, el('div', { class: 'hint', text: 'Choose a size and what the home needs, then "Design".' }));
      if (!r.ok) return fill(out, el('div', { class: 'audit-line bad', role: 'status', text: r.problem }), WISH.result ? el('button', { type: 'button', class: 'tiny', text: 'Back to the last homes', onclick: () => show(WISH.result) }) : null);
      fill(out, ...r.notes.map((n) => el('div', { class: 'hint', text: n })), el('div', { class: 'pgrid' }, r.proposals.map(card)),
        r.proposals.length > 1 ? el('h3', { text: 'Side by side' }) : null, r.proposals.length > 1 ? table(r.proposals) : null,
        el('div', { class: 'buttons' }, [el('button', { type: 'button', text: 'Other ideas', title: 'The same wishes, other homes', onclick: () => run(() => { WISH.seed++; return AD.generate(wishes()); }) })]));
    };
    drawForm(); show(WISH.result);
    dialog([el('h3', { text: 'Auto Design' }), form, el('div', { class: 'hint', text: 'Furniture prices are estimates of the Studio: the game charges its own. These homes passed the checks of the Studio; they have not been seen in the game.' }), out],
      [{ label: 'Back', run: newProject }, { label: 'Close' }], 'lib');
  }
  // ---- two levels (js/levels.js), to look at only: the game builds one level. Nothing here is saved, opened, exported or sent.
  const LEVELS_TITLE = 'Levels (preview, cannot be sent to the game yet)', UPPER = { up: 'empty', down: 'full', model: '' };
  // The home of the window: the open plan below, and above it the same one, its partitions alone, or an empty level.
  function twoLevels(model) {
    const L = root.VCLLevels, below = P.pack(UPPER.down === 'full' ? S.doc : Object.assign({}, S.doc, { items: [] })), stair = L.stairOf(model), storey = stair.rise, height = P.r2(Math.min(2.8, storey - L.LIMITS.slab)), bare = clone(below);
    bare.items = []; bare.models = []; if (UPPER.up === 'empty') { bare.walls = []; delete bare.doors; delete bare.rooms; }
    let home = L.create({ id: 'levels-preview', name: S.doc.property.name || 'Home', height, project: below });
    home = L.addLevel(home, { storey, height, project: UPPER.up === 'same' ? clone(below) : bare });
    const at = L.suggestStair(home, 'L1', 'L2', defOf, stair.model);
    return { L, stair, storey, height, home: at ? L.addStair(home, at) : home, at };
  }
  // The stair asked for, or the first of the shortlist that has a place (the first one when none has).
  function levelsWith(model) {
    if (model) return twoLevels(model);
    let first = null;
    for (const s of root.VCLLevels.STAIRS) { const v = twoLevels(s.model); if (v.at) return v; first = first || v; }
    return first;
  }
  // The plan of a level with its stair (from) or the hole in its floor (to) drawn over it.
  function levelPlan(v, level) {
    const { L, home } = v, room = P.roomOf(P.expand(level.project)), k = 34, pad = 16, w = room.w * k + pad * 2, h = room.d * k + pad * 2, X = (x) => pad + (x + room.w / 2) * k, Y = (y) => h - pad - y * k;
    const colour = (name, d) => (Shapes.CSS[name] || d), parts = [], shape = (b, fill, stroke, dash) => parts.push('<polygon points="' + P.corners(b).map((q) => X(q[0]).toFixed(1) + ',' + Y(q[1]).toFixed(1)).join(' ') + '" fill="' + fill + '" stroke="' + stroke + '"' + (dash ? ' stroke-dasharray="4 3"' : '') + '/>');
    const doc = P.expand(level.project), text = (x, y, s, c) => parts.push('<text x="' + x.toFixed(1) + '" y="' + y.toFixed(1) + '" fill="' + c + '" font-size="11" text-anchor="middle">' + s + '</text>');
    parts.push('<rect x="' + pad + '" y="' + pad + '" width="' + room.w * k + '" height="' + room.d * k + '" fill="#180c2c" stroke="' + C.teal + '" stroke-width="2"/>');
    for (const it of Symbols.order(doc.items, defOf)) { const e = defOf(it.model); shape(P.footprint(e, it), colour(e ? e.cat : 'other', '#8d7fa8') + '66', colour(e ? e.cat : 'other', '#8d7fa8')); }
    for (const q of doc.walls) { const n = P.wallLength(q), ux = (q.x2 - q.x1) / n, uy = (q.y2 - q.y1) / n, built = P.wallBuilt(q, room); for (const [a, b] of built.runs) shape({ x: q.x1 + ux * (a + b) / 2, y: q.y1 + uy * (a + b) / 2, hx: (b - a) / 2, hy: Math.max(0.05, built.thick / 2), a: Math.atan2(uy, ux) }, '#e9e4dc', '#e9e4dc'); }
    for (const s of home.stairs) {
      const land = L.landing(s), up = s.from === level.id;
      if (up) { shape(L.body(s), C.teal + '40', C.teal); const m = L.stairOf(s.model), t = P.rad(s.angle), at = (d) => [X(s.x - Math.sin(t) * d), Y(s.y + Math.cos(t) * d)], a = at(0.2), b = at(m.run - 0.2); parts.push('<line x1="' + a[0].toFixed(1) + '" y1="' + a[1].toFixed(1) + '" x2="' + b[0].toFixed(1) + '" y2="' + b[1].toFixed(1) + '" stroke="' + C.teal + '" stroke-width="2"/><circle cx="' + b[0].toFixed(1) + '" cy="' + b[1].toFixed(1) + '" r="4" fill="' + C.teal + '"/>'); text((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 6, 'up', C.cream); } else {
        const o = L.opening(home, s); shape(o, '#0b0518', C.orange); for (const r of L.railing(home, s)) parts.push('<line x1="' + X(r.x1).toFixed(1) + '" y1="' + Y(r.y1).toFixed(1) + '" x2="' + X(r.x2).toFixed(1) + '" y2="' + Y(r.y2).toFixed(1) + '" stroke="' + C.orange + '" stroke-width="3"/>'); text(X(o.x), Y(o.y) + 4, 'opening', C.cream);
      }
      shape(up ? land.foot : land.head, 'none', C.muted, true);
    }
    return Library.imageUrl('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + w.toFixed(0) + ' ' + h.toFixed(0) + '" font-family="sans-serif">' + parts.join('') + '</svg>');
  }
  function levelsPreview() {
    const L = root.VCLLevels, out = el('div', { class: 'lv-out', id: 'lv-out' }), room = P.roomOf(S.doc);
    const choice = (label, key, options) => { const s = el('select', { 'aria-label': label }, options.map(([v, text]) => el('option', { value: v, text }))); s.value = UPPER[key]; s.addEventListener('change', () => { UPPER[key] = s.value; show(); }); return el('label', { class: 'ad-field' }, [el('span', { text: label }), s]); };
    const show = () => {
      if (!L || !room) { fill(out, el('div', { class: 'audit-line warn', role: 'status', text: 'This preview needs a home that is one rectangular room of its own, on one level: this one is not.' })); return; }
      let v, found;
      try { v = levelsWith(UPPER.model); found = L.check(v.home, defOf); } catch (e) { fill(out, el('div', { class: 'audit-line bad', role: 'status', text: 'These levels could not be put together: ' + (e && e.message || e) })); return; }
      if (!v.at) found.unshift({ code: 'stair', text: (UPPER.model ? 'No place was found for this stair' : 'No place was found for any of the stairs') + ': ' + (UPPER.model ? 'it' : 'the first') + ' needs ' + fr(v.stair.box[2] - v.stair.box[0]) + ' × ' + fr(v.stair.box[3] - v.stair.box[1]) + ' m with free floor before and after it, on both levels.' + (UPPER.down === 'full' && S.doc.items.length ? ' Try the ground floor without its furniture.' : '') });
      const area = L.areas(v.home), way = L.route(v.home, defOf);
      fill(out,
        el('div', { class: 'lv-plans' }, v.home.levels.map((l, i) => el('figure', { class: 'lv-plan' }, [el('figcaption', {}, [el('b', { text: l.name }), el('span', { class: 'muted', text: ' floor at ' + fr(l.z) + ' m · ' + fr(area.levels[i].net, 1) + ' m²' + (area.levels[i].openings ? ' without the opening' : '') })]), el('img', { src: levelPlan(v, l), alt: l.name + ', seen from above', decoding: 'sync' })]))),
        el('div', { class: 'hint', text: v.stair.name + ': ' + v.stair.steps + ' steps, ' + v.stair.slope + '° · storey ' + fr(v.storey) + ' m, ceiling at ' + fr(v.height) + ' m · ' + v.stair.note + ' Not seen in the game yet.' }),
        el('h3', { text: 'Checks' }),
        ...(found.length ? found.map((f) => el('div', { class: 'audit-line warn', text: f.text })) : [el('div', { class: 'audit-line ok', text: 'The stair fits, and every level can be walked to from the front door.' })]),
        ...way.levels.map((l) => el('div', { class: 'audit-line ' + (l.reached ? 'ok' : 'bad') }, [el('span', { text: l.name }), el('span', { text: l.reached ? 'reached' : 'not reached' })])));
    };
    show();
    dialog([el('h3', { text: LEVELS_TITLE }), el('div', { class: 'hint', text: 'The open plan with a second level over it, to see whether a stair fits. The game builds one level: nothing here can be sent, and the open project is not changed.' }),
      el('div', { class: 'ad-form' }, [choice('Ground floor', 'down', [['full', 'The open plan'], ['bare', 'Without its furniture']]), choice('Upper level', 'up', [['empty', 'Empty'], ['walls', 'The same partitions, no furniture'], ['same', 'The same plan']]), choice('Stair', 'model', [['', 'The first that fits']].concat((L ? L.STAIRS : []).map((s) => [s.model, s.name + ' (' + fr(s.rise) + ' m)'])))]), out], [{ label: 'Close' }], 'lib');
  }
  // The two starts, apartments and garages, are two sides of the same page.
  function newTabs(now) {
    const tab = (id, text, run) => el('button', { type: 'button', class: 'tiny' + (now === id ? ' on' : ''), id: 'new-' + id, text, onclick: run });
    return el('div', { class: 'seg newtabs', role: 'group', 'aria-label': 'What to start' }, [tab('home', 'Apartments', () => newProject()), tab('garage', 'Garages & Parking', newGarage), tab('villa', 'Villas', newVilla)]);
  }
  function newGarage() { renderPropertySelect(); Garage.startPage((project) => openNew(() => project)); }
  function newVilla() { renderPropertySelect(); Villa.startPage((project) => openNew(() => project)); }
  function newProject(from) {
    renderPropertySelect();                                   // the list of homes shows the open one again, whatever is chosen next
    const open = openNew;
    const grid = el('div', { class: 'pgrid', id: 'new-grid' });
    const card = (x) => {
      const make = () => P.Plans.make(x.id, '', NEW.furnished, NEW.density), project = make();
      return el('div', { class: 'pcard' }, [
        el('button', { type: 'button', class: 'ppic', title: 'Open "' + x.name + '"', onclick: () => open(make) }, [el('img', { src: planImage(project), alt: '', decoding: 'sync' })]),
        el('div', { class: 'phead' }, [el('b', { text: x.name })]),
        el('div', { class: 'muted', text: fr(x.area, x.area % 1 ? 1 : 0) + ' m² · ' + fr(x.width, x.width % 1 ? 1 : 0) + ' x ' + fr(x.depth, x.depth % 1 ? 1 : 0) + ' m' }),
        el('div', { class: 'muted', text: contents(project) }),
        el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny accent', text: 'Open', onclick: () => open(make) })])]);
    };
    const draw2 = () => fill(grid, ...P.Plans.list().map(card));
    const furnished = el('input', { type: 'checkbox', id: 'new-furnished' });
    furnished.checked = NEW.furnished;
    const density = el('select', { id: 'new-density', title: 'How many small objects: only in the plans that have them' }, [['minimal', 'Few small objects'], ['standard', 'Lived in'], ['detailed', 'Full of details']].map(([value, text]) => el('option', { value, text })));
    density.value = NEW.density; density.disabled = !NEW.furnished;
    furnished.addEventListener('change', () => { NEW.furnished = !!furnished.checked; density.disabled = !NEW.furnished; draw2(); });
    density.addEventListener('change', () => { NEW.density = density.value; draw2(); });
    const number = (value, min, max, label) => {
      const n = el('input', { type: 'number', value, min, max, step: '0.1', title: label });
      n.value = value; n.addEventListener('keydown', (e) => e.stopPropagation());
      return n;
    };
    const w = number('8', '2', '60', 'Width (m)'), d = number('6', '2', '60', 'Depth (m)'), h = number('2.8', '2', '8', 'Height (m)');
    const size = (n, least, most, other) => (Number.isFinite(+n.value) && +n.value > 0 ? Math.min(most, Math.max(least, +n.value)) : other);
    const home = templates.find((t) => t.property.id === S.doc.property.id);
    draw2();
    dialog([el('h3', { text: 'New apartment' }), newTabs('home'),
      el('div', { class: 'ptools' }, [el('span', { class: 'muted', text: 'Click a plan to open it, then change anything.' }), el('span', { class: 'spacer' }),
        density, el('label', { class: 'newswitch' }, [furnished, el('span', { text: 'Furnished' })])]),
      AD ? el('div', { class: 'row wide newroom' }, [el('button', { type: 'button', class: 'accent', id: 'btn-autodesign', text: 'Auto Design', onclick: autoDesign }), el('span', { class: 'hint', text: 'Say the size, the bedrooms and the style: the Studio proposes furnished homes.' })]) : null,
      grid,
      el('h3', { text: 'Or an empty room' }),
      el('div', { class: 'row wide newroom' }, [el('label', { text: 'Width, depth, height (m)' }), w, d, h,
        el('button', { type: 'button', text: 'Open the empty room', onclick: () => open(() => P.blank('free', 'Free plan', size(w, 2, 60, 8), size(d, 2, 60, 6), size(h, 2, 8, 2.8))) })]),
      home ? el('div', { class: 'row wide newroom' }, [el('label', { text: 'The open home' }),
        el('button', { type: 'button', text: 'Empty "' + home.property.name + '"', title: 'Start this home of the game again without furniture', onclick: () => open(() => JSON.parse(JSON.stringify(home))) })]) : null,
      el('div', { class: 'hint', text: 'These plans belong to no building yet. "Buildings" puts the open plan behind a door of the game.' })],
    null, 'lib');
    if (from === 'room') { if (w.scrollIntoView) w.scrollIntoView({ block: 'center' }); w.focus(); w.select(); }
  }
  function eraseAll() {
    ask('Delete every project, version and setting that VCL Studio keeps in this browser? This cannot be undone. Export first what you want to keep.', 'Delete everything', () => {
      erased = true;
      try { for (const k of Object.keys(root.localStorage)) if (k.startsWith('vcl-studio/')) root.localStorage.removeItem(k); } catch (e) { /* no storage: nothing to delete */ }
      document.body.replaceChildren(el('p', { id: 'erased', style: 'padding:40px;font-size:16px', text: 'Everything VCL Studio kept in this browser is deleted. You can close this tab.' }));
    });
  }
  function help() {
    dialog([el('h3', { text: 'Shortcuts' }), el('div', { class: 'keys-list' }, Comfort.SHORTCUTS.concat(NO_MOUSE).map(([name, rows]) => el('section', {}, [el('h4', { text: name }), el('table', {}, rows.map(([k, v]) => el('tr', {}, [el('td', { text: k }), el('td', { text: v })])))]))),
      el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny', text: 'Tour of the Studio', onclick: () => { closeDialog(); comfort.tour(); } }), el('button', { type: 'button', class: 'tiny', text: 'Welcome page', onclick: () => welcome.show(false) })]),
      el('h3', { text: 'Send to the game', style: 'margin-top:12px' }),
      el('div', { class: 'hint', text: Game.on
        ? 'With the game closed, "Send to the game" shows what would change (added, moved or changed, removed) and sends only after you confirm. Then in the game: O > Furnishing > VCL Studio > Import. What is replaced is kept: "Backups" opens or restores an earlier version.'
        : 'The Studio is not linked with your game yet: "Link the game", at the top right, says how. Until then everything else works, and "Export" keeps the plan as a file.' }),
      Game.on ? null : el('div', { class: 'buttons' }, [el('button', { type: 'button', class: 'tiny', text: 'How to link the game', onclick: showLink })]),
      el('h3', { id: 'help-shapes', text: 'Why the furniture looks simple', style: 'margin-top:12px' }),
      el('div', { class: 'hint', text: 'The models of the game belong to its makers, so the Studio is given without them. Each piece is drawn as a simple volume of its own: the size is the real one, to the centimetre, the colour is the main colour of the model when it is known, else the colour of its category, and an arrow on the floor marks its front when it is selected. In the game you see the real furniture, in the same place.' }),
      el('div', { class: 'legend' }, catalog.categories.map((c) => el('span', {}, [el('i', { style: 'background:' + (Shapes.CSS[c.id] || Shapes.CSS.other) }), c.name]))),
      el('div', { class: 'hint', text: buildings.length && !BUILDER ? '"Buildings" lists places of the game where a home can be made at a door, and sends your open plan there. A place marked "surveyed offline" was worked out from map data and may never have been seen in the game.' : buildings.length ? '"Buildings" shows how a building is shared between apartments: choose a room behind each door (or a ready-made layout), move the party lines, open each apartment (each has its own project), and send the layout to the game before the projects. A site marked "surveyed offline" was never seen in the game.' : '' }),
      el('div', { class: 'hint', text: '"My projects" keeps every saved project of this browser, with search, copies, import and export. Finishes, names of rooms and the entrance travel in the project file; a finish marked "not seen in the game yet" may not show there. Groups, favourites, recent items, grid settings and saved versions belong to the Studio: they stay in this browser.' }),

      el('div', { class: 'hint', text: 'VCL Studio is free software, under the GNU GPL version 3 or later, WITHOUT ANY WARRANTY. The homes you design are yours. Unofficial fan project, not affiliated with Rockstar Games.' }),
      el('div', { style: 'margin-top:12px' }, [el('button', { id: 'btn-erase', class: 'danger', style: 'width:auto;max-width:none', text: 'Delete all Studio data from this browser', onclick: eraseAll })])]);
  }

  // ---- 3D --------------------------------------------------------------------------------------------
  // The manipulator: js/view3d.js draws it and gives the rays of the pointer, js/gizmo.js does the mathematics,
  // and the pieces moved are those of the document itself. One drag is one step of undo.
  const signed = (v, d) => (v < 0 ? '−' : '+') + fr(Math.abs(v), d);
  function gizmoFrame() {
    if (Villa.on()) return Villa.view.handles();
    const list = S.mode === 'air' ? movable() : [];
    if (!list.length) return null;
    if (S.grip) return { origin: S.grip.origin, angle: S.grip.angle };
    const b = G.bodyOf(list, defOf, S.lead);
    return { origin: b.pivot, angle: S.axes === 'item' ? b.angle : 0 };
  }
  function grab(handle, ray) {
    if (Villa.on()) return Villa.view.grab(handle, ray);
    const list = movable(), at = gizmoFrame();
    if (!at) return false;
    const st = G.begin(handle, ray, at);
    if (!st) return false;
    const b = G.bodyOf(list, defOf, S.lead), r = G.readout(list, defOf, currentFloor().z);
    S.grip = { st, handle, start: list.map((i) => Object.assign({}, i)), pivot: b.pivot, origin: b.pivot, angle: at.angle, turned: 0, moved: false,
      base: { x: r.x, y: r.y, z: r.height, angle: b.one ? r.angle : 0 }, before: clone(snapshot()) };
    return true;
  }
  function pull(ray, e) {
    if (Villa.on()) return Villa.view.pull(ray, e);
    const g = S.grip;
    if (!g) return '';
    const free = !!(e && e.altKey), res = G.drag(g.st, ray, { step: S.grid && !free ? S.step : 0, turn: free ? 0.1 : (e && e.shiftKey ? 1 : S.turn), base: g.base });
    if (!res) return '';
    const d = res.delta, flat = g.handle === 'x' || g.handle === 'y' || g.handle === 'xy';
    if (S.magnet && !free && flat) {
      // the piece picked last sticks to the walls and to its neighbours, as on the plan; along one arrow, only in its direction
      const lead = g.start.find((i) => i.id === S.lead) || g.start[0], f = currentFloor(), here = Object.assign({}, lead, { x: P.r2(lead.x + d[0]), y: P.r2(lead.y + d[1]) });
      const near = P.snap(S.doc, here, defOf(lead.model), S.doc.items.filter((o) => !S.sel.has(o.id) && onFloor(o, f) && !isHidden(o.id)), defOf, 0.1), side = E.snapPartitions(S.doc, Object.assign({}, here, { x: near.x, y: near.y }), defOf(lead.model), f, 0.1);
      const c = [side.x - here.x, side.y - here.y], ax = g.handle === 'xy' ? null : g.st.axes[g.handle], k = ax ? c[0] * ax[0] + c[1] * ax[1] : 0;
      if (ax) { d[0] += ax[0] * k; d[1] += ax[1] * k; } else { d[0] += c[0]; d[1] += c[1]; }
    }
    const put = G.apply(g.start, res, g.pivot);
    g.moved = false;
    for (const s of g.start) {
      const it = S.doc.items.find((i) => i.id === s.id);
      if (!it) continue;
      Object.assign(it, put[s.id]);
      if (it.x !== s.x || it.y !== s.y || it.z !== s.z || it.angle !== s.angle) g.moved = true;
    }
    g.origin = [g.pivot[0] + d[0], g.pivot[1] + d[1], g.pivot[2] + d[2]];
    if (S.axes === 'item') g.angle = g.st.angle + res.turn;
    renderInspector();
    if (view3d) view3d.follow();
    const now = G.readout(selected(), defOf, currentFloor().z);
    if (g.handle === 'ring') return signed(res.turn, 1) + '°' + (now.one ? '   →   ' + fr(now.angle, 1) + '°' : '');
    if (g.handle === 'z') return 'Height ' + fr(now.height) + ' m   (' + signed(d[2]) + ')';
    return 'X ' + fr(now.x) + '   Y ' + fr(now.y) + ' m   (' + fr(Math.hypot(d[0], d[1])) + ' m away)';
  }
  function release(cancelled) {
    if (Villa.on()) return Villa.view.release(cancelled);
    const g = S.grip;
    S.grip = null;
    if (!g) return;
    if (cancelled) for (const s of g.start) { const it = S.doc.items.find((i) => i.id === s.id); if (it) Object.assign(it, s); }
    if (cancelled || !g.moved) { renderInspector(); if (view3d) view3d.follow(); return; }
    S.history.push(g.before);
    changed();
  }
  // A click in the 3D view chooses like a click on the plan: a piece brings its group, Shift adds or takes out,
  // Ctrl takes that piece alone; the level shown becomes the one of the piece.
  function pick3d(o) {
    if (Garage.on() && (o.part !== undefined || o.item === null)) return Garage.view.clicked(o.part, o.add);
    const it = o.item === null ? null : S.doc.items.find((i) => i.id === o.item);
    if (it) {
      if (!onFloor(it, currentFloor())) {
        const n = S.doc.floors.findIndex((f) => onFloor(it, f));
        if (n >= 0) { S.floor = n; if (!o.add) S.sel.clear(); renderFloors(); renderStatus(); }
      }
      const ids = o.one ? [it.id] : [...P.Groups.grow(S.groups, [it.id])];
      if (o.add) { const off = S.sel.has(it.id); for (const id of ids) { if (off) S.sel.delete(id); else S.sel.add(id); } } else S.sel = new Set(ids);
      S.wsel = null; S.lead = it.id;
    } else if (o.wall !== null && wallOf(o.wall)) {
      S.sel.clear(); S.wsel = o.wall;
      if (o.door !== undefined) {
        S.osel = { wall: o.wall, index: o.door };
        const d = doorOf(wallOf(o.wall), o.door);
        if (d && !d.code && !d.usable) toast(Doors.say(d, S.doc, defOf), true);
      }
    }
    else if (!o.add) { S.sel.clear(); S.wsel = null; }
    renderInspector(); draw();
  }
  // Placing helpers, for the plan and the 3D view. A change that changes nothing is not a step of undo.
  function applyMoves(map, still) {
    const same = Object.keys(map).every((id) => { const it = S.doc.items.find((i) => String(i.id) === id); return !it || Object.keys(map[id]).every((k) => it[k] === map[id][k]); });
    if (same) { if (still) toast(still); return false; }
    applyChanges(map);
    return true;
  }
  const PLACE = {
    floor() { const list = selected(); if (list.length) applyMoves(G.toFloor(list, defOf, currentFloor().z), 'Already on the floor.'); },
    wall() {
      const list = selected();
      if (!list.length) return;
      const r = G.againstWall(list, S.doc, defOf, currentFloor());
      if (!r) return toast('No wall next to the selection.', true);
      applyMoves(r.changes, 'Already against the wall.');
    },
    top() {
      const list = selected();
      if (!list.length) return;
      // the real shape underneath when it is loaded (the seat of a sofa), else the box (the top of its back)
      const b = G.bodyOf(list, defOf), s = E.support(S.doc, defOf, meshOf, b.pivot[0], b.pivot[1], new Set([...S.sel, ...S.hidden]), currentFloor());
      const r = s ? { changes: G.shift(list, [0, 0, s.top - b.zmin]) } : null;
      if (!r) return toast('Nothing stands under the middle of the selection.', true);
      applyMoves(r.changes, 'Already on top of it.');
    },
  };
  function placeButtons() {
    return [el('button', { class: 'tiny', text: 'Against wall', title: 'Against the nearest wall or partition, squared with it (W). A model whose back is not known keeps the side it has.', onclick: PLACE.wall }),
      el('button', { class: 'tiny', text: 'On top', title: 'On top of the piece underneath (T): on its real surface when its shape is loaded (3D view), else on top of its box', onclick: PLACE.top })];
  }
  // The bar of the 3D view: the figures of the selection, typed or followed live, and the placing helpers.
  const Bar = { inputs: {} };
  function buildBar() {
    const field = (key, name, unit, step, title) => {
      const input = el('input', { type: 'number', step: String(step), title });
      input.addEventListener('keydown', (e) => { e.stopPropagation(); if (e.key === 'Escape') input.blur(); });
      input.addEventListener('change', () => { const v = parseFloat(String(input.value).replace(',', '.')); if (Number.isFinite(v)) applyMoves(G.typed(selected(), defOf, currentFloor().z, key, v)); renderBar(true); });
      Bar.inputs[key] = input;
      return el('label', { class: 'gz-field ' + key, title }, [el('span', { text: name }), input, el('span', { class: 'muted', text: unit })]);
    };
    Bar.title = el('span', { class: 'gz-title' });
    fill($('gizmo-panel'), Bar.title,
      el('div', { class: 'gz-row' }, [field('x', 'X', 'm', 0.01, 'Place across the home'), field('y', 'Y', 'm', 0.01, 'Place along the depth of the home'),
        field('height', 'Z', 'm', 0.01, 'Height of the underside above the floor'), field('angle', 'Angle', '°', 1, 'Angle; for several items, the turn to give the group')]),
      el('div', { class: 'gz-row' }, [
        el('button', { class: 'tiny', text: 'To floor', title: 'Down to the floor, as one (End)', onclick: PLACE.floor }), ...placeButtons(),
        el('button', { class: 'tiny', text: 'Duplicate', title: 'Copy beside it (Ctrl+D)', onclick: duplicateSelected }),
        el('button', { class: 'tiny danger', text: 'Delete', title: 'Delete (Del)', onclick: removeSelected })]));
  }
  function renderBar(force) {
    const list = S.mode !== '2d' ? selected() : [], r = list.length ? G.readout(list, defOf, currentFloor().z) : null;
    $('gizmo-panel').hidden = !r;
    if (!r) return;
    const e = list.length === 1 ? defOf(list[0].model) : null;
    Bar.title.textContent = list.length === 1 ? (e ? e.name : list[0].model) : plural(list.length, 'item');
    for (const k of Object.keys(Bar.inputs)) {
      const input = Bar.inputs[k];
      if (force || root.document.activeElement !== input) input.value = k === 'angle' ? fr(r.one ? r.angle : (S.grip && S.grip.handle === 'ring' ? P.r1(S.grip.st.total) : 0), 1) : fr(r[k]);
    }
  }
  // After anything that may have changed what is chosen: the bar and the marks of the 3D view follow.
  let marked = '';
  function tellHint() {
    if (!comfort) return;
    const list = selected();
    comfort.hint({ mode: S.mode, tool: S.tool, count: list.length, locked: list.filter((i) => i.locked).length, wall: S.wsel !== null && !list.length, window: !!pickedWindow(), lift: liftPicked(), items: S.doc.items.length });
    if (Garage.on() && comfort.pref.hints) $('st-hint').textContent = Garage.hint();
  }
  function afterSelection() {
    renderBar(); tellHint();
    const now = [...S.sel].join(',') + '|' + S.wsel;
    if (now === marked) return;
    marked = now;
    if (view3d && view3d.active() && !S.grip) view3d.selection();
  }
  function setAxes(axes) {
    S.axes = axes;
    $('gz-home').classList.toggle('on', axes === 'home'); $('gz-item').classList.toggle('on', axes === 'item');
    store.set(KEY.gizmo, { axes: S.axes, turn: S.turn });
  }

  // How the 3D views are shown (js/view3d.js, OPTIONS), kept in the browser.
  const View = Object.assign({ walls: 'auto', ceiling: false, roof: true, cut: 0, ortho: false, solids: false, stop: true, soft: true, lamps: true, names: true }, store.get(KEY.view3d, {}) || {});
  let cutAt = View.cut > 0 ? View.cut : 1.2;
  function setView(o) { Object.assign(View, o); store.set(KEY.view3d, View); if (view3d && view3d.options) view3d.options(View); showView(); }
  function showView() {
    const walk = S.mode === 'walk';
    for (const [id, w] of [['vo-auto', 'auto'], ['vo-all', 'all'], ['vo-none', 'none']]) $(id).classList.toggle('on', View.walls === w);
    $('vo-cut').checked = View.cut > 0; $('vo-height').value = String(cutAt); $('vo-height-text').textContent = fr(cutAt) + ' m';
    $('vo-ceiling').checked = walk ? View.roof : View.ceiling; $('vo-ortho').checked = View.ortho; $('vo-solids').checked = View.solids; $('vo-stop').checked = View.stop; $('vo-soft').checked = View.soft; $('vo-lamps').checked = View.lamps; $('vo-names').checked = View.names;
  }
  // The selection in view: on the plan, or in the 3D view from the same side.
  function frameSelection() {
    const list = selected();
    if (!list.length) return;
    const b = G.bodyOf(list, defOf), xs = b.pts.map((p) => p[0]), ys = b.pts.map((p) => p[1]), w = Math.max(...xs) - Math.min(...xs), h = Math.max(...ys) - Math.min(...ys);
    if (S.mode === 'air' && view3d) return view3d.fit([(Math.min(...xs) + Math.max(...xs)) / 2, (Math.min(...ys) + Math.max(...ys)) / 2, (b.zmin + b.zmax) / 2], Math.max(0.4, Math.hypot(w, h, b.zmax - b.zmin) / 2));
    S.view.cx = (Math.min(...xs) + Math.max(...xs)) / 2; S.view.cy = (Math.min(...ys) + Math.max(...ys)) / 2;
    S.view.s = Math.max(8, Math.min(400, Math.min(canvas._w / (w + 1.5), canvas._h / (h + 1.5)))); draw();
  }

  function setMode(mode) {
    if (S.grip) release(true);
    S.mode = mode;
    for (const [id, m] of [['view-2d', '2d'], ['view-air', 'air'], ['view-walk', 'walk']]) $(id).classList.toggle('on', m === mode);
    const three = mode !== '2d';
    $('view3d').hidden = !three; canvas.style.visibility = three ? 'hidden' : 'visible'; $('tools').hidden = three; $('options').hidden = three; $('walkhint').hidden = mode !== 'walk';
    $('gizmo-bar').hidden = mode !== 'air'; $('view-opts').hidden = !three; $('angle-box').hidden = true; renderBar();
    document.body.setAttribute('data-mode', mode);
    if (three) {
      if (!root.THREE) { toast('The 3D view could not load (lib/three.min.js is missing).', true); return setMode('2d'); }
      try {
        if (!view3d) view3d = root.VCLView3D($('view3d'), { getDoc: () => S.doc, defOf, currentFloor, isSelected: (id) => S.sel.has(id), isWallSelected: (id) => S.wsel === id, isHidden, audit: () => S.audit, framed: (id) => { S.sel = new Set(P.Groups.grow(S.groups, [id])); renderInspector(); draw(); frameSelection(); },
          gizmo: gizmoFrame, grab, pull, release, clicked: pick3d, still: !!DEMO,
          nameOf: (id) => { const it = S.doc.items.find((i) => i.id === id), e = it && defOf(it.model); return it ? (e ? e.name + ' · ' + cm(e, ' × ') + ' cm' : it.model) : ''; },
      extra: (THREE) => Garage.view.extra(THREE), look: () => Garage.view.look() || Finishes.look(FIN, S.doc.finish), climb: () => Garage.view.climb(), wallColour: finishColour });
        if (view3d.options) view3d.options(View);
        view3d.show(mode); showView();
      } catch (e) { toast('The 3D view is not available in this browser (WebGL).', true); view3d = null; return setMode('2d'); }
    } else if (view3d) view3d.hide();
    tellHint(); tellEmpty();
  }

  // ---- keyboard --------------------------------------------------------------------------------------
  const WAY = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] };
  const STRIDE = /^(Key[WASDZQ]|Arrow(Up|Down|Left|Right)|Shift(Left|Right))$/;      // the keys of the walk
  document.addEventListener('keydown', (e) => {
    if ($('dialog').open) return;
    const tag = (e.target && e.target.tagName) || '';
    if (tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA') { if (e.key === 'Escape') e.target.blur(); return; }
    if (S.mode === 'walk' && view3d) {
      if (e.key === 'Escape') { if (S.sel.size || S.wsel !== null) { S.sel.clear(); S.wsel = null; renderInspector(); return draw(); } return setMode('2d'); }
      // the keys that walk never move the piece chosen; the other shortcuts work on it as elsewhere
      if (STRIDE.test(e.code) && !e.ctrlKey && !e.metaKey) { view3d.key(e.code, true); if (e.code.startsWith('Arrow')) e.preventDefault(); return; }
    }
    const ctrl = e.ctrlKey || e.metaKey, k = e.key.toLowerCase();
    if (ctrl && k === 'z') { e.preventDefault(); return e.shiftKey ? redo() : undo(); }
    if (ctrl && k === 'y') { e.preventDefault(); return redo(); }
    if (ctrl && k === 's') { e.preventDefault(); saveLocal(); return; }
    if (Garage.on() && Garage.key(e, ctrl, k)) return;
    if (ctrl && k === 'd') { e.preventDefault(); return e.shiftKey ? duplicateAgain() : duplicateSelected(); }
    if (ctrl && WAY[e.key]) { e.preventDefault(); return duplicateBeside(WAY[e.key]); }
    if (ctrl && k === 'g') { e.preventDefault(); return e.shiftKey ? ungroupSelected() : groupSelected(); }
    if (ctrl && k === 'a') { e.preventDefault(); const f = currentFloor(); S.sel = new Set(S.doc.items.filter((i) => onFloor(i, f) && !isHidden(i.id)).map((i) => i.id)); S.wsel = null; renderInspector(); return draw(); }
    if (ctrl && k === 'c') return copySelected();
    if (ctrl && k === 'v') return pasteCopied();
    if (e.key === 'Enter' && e.target === canvas) { e.preventDefault(); return nextPiece(e.shiftKey); }
    if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); if (pickedWindow()) return removeWindow(); if (liftPicked()) return setLift(null); if (S.wsel !== null && !S.sel.size) return removeWall(S.wsel); return removeSelected(); }
    if (e.key === '?') return help();
    if (k === 'b') return setTool('build');
    if (k === 'n' && !ctrl) return setTool('window');
    if (ctrl) return;                                                           // a shortcut of the browser
    if (k === 'k') return lock();
    if (k === 'h') return e.shiftKey ? showAll() : hideSelected();
    if (k === 'a') { e.preventDefault(); return askAngle(); }
    if (k === 'x') return mirrorSelected(e.shiftKey ? 'y' : 'x');
    if (e.key === 'Escape') {
      if (S.tool === LIFT) return setTool('select');
      if (pickedWindow() || liftPicked()) { S.win = null; renderInspector(); return draw(); }
      if (view3d && view3d.active() && view3d.cancel()) return;                 // the drag in hand is given up, nothing moved
      const some = S.sel.size > 0 || S.wsel !== null;
      S.sel.clear(); S.wsel = null; S.measure = null;
      if (S.mode !== '2d' && !some) setMode('2d');                              // in 3D: first the selection, then back to the plan
      renderInspector(); return draw();
    }
    if (k === 'f') {
      if (S.mode !== '2d' && view3d) { if (S.mode === 'walk') return; if (e.shiftKey && S.sel.size) return frameSelection(); return view3d.fit(null); }
      if (e.shiftKey && S.sel.size) return frameSelection();
      fit(); return draw();
    }
    if (k === 'l' && S.mode === 'air') return setAxes(S.axes === 'home' ? 'item' : 'home');
    if (k === 'w') return PLACE.wall();
    if (k === 't') return PLACE.top();
    if (e.key === 'End') { e.preventDefault(); return PLACE.floor(); }
    if (e.key === 'PageUp' || e.key === 'PageDown') {
      const list = selected(); if (!list.length) return;
      e.preventDefault();
      return applyMoves(G.shift(list, [0, 0, S.step * (e.shiftKey ? 10 : 1) * (e.key === 'PageUp' ? 1 : -1)]));
    }
    if (k === 'm') return setTool('measure');
    if (k === 'v') return setTool('select');
    if (k === 'r') { const list = selected(); if (!list.length) return; const d = e.shiftKey ? 15 : 90; return applyChanges(list.length === 1 ? { [list[0].id]: turned(list[0], d) } : P.rotateGroup(list, d)); }
    if (e.key.startsWith('Arrow')) {
      const list = selected(); if (!list.length) return;
      e.preventDefault();
      const step = S.step * (e.shiftKey ? 10 : 1), dx = e.key === 'ArrowLeft' ? -step : e.key === 'ArrowRight' ? step : 0, dy = e.key === 'ArrowDown' ? -step : e.key === 'ArrowUp' ? step : 0;
      const map = {}; for (const it of list) map[it.id] = { x: P.r2(it.x + dx), y: P.r2(it.y + dy) };
      applyChanges(map);
    }
  });
  $('search').addEventListener('keydown', (e) => { if (e.key === 'ArrowDown' && cards()[0]) { e.preventDefault(); cardsReach(cards()[0]); cards()[0].focus(); } });
  document.addEventListener('keyup', (e) => { if (view3d) view3d.key(e.code, false); });
  function setTool(t) {
    S.tool = t;
    for (const name of ['select', 'measure', 'build', 'window']) $('tool-' + name).classList.toggle('on', t === name);
    $('tool-space').classList.toggle('on', t === 'g:bay');
    canvas.style.cursor = t === 'select' ? 'default' : 'crosshair';
    if (t !== 'measure') S.measure = null;
    renderInspector(); renderRooms(); tellEmpty(); Garage.parts(); draw();
  }

  // ---- garages and parkings (js/garage.js) -------------------------------------------------------------
  const PAGE = { S, P, el, fill, $, C, ctx, toast, dialog, ask, fr, plural, sx, sy, poly, label, draw, fit, remember, changed, gridSnap, place, buildPoint, hit, setTool, api, openNew, newTabs, numberRow, DOWN, OLD, defOf,
    close: closeDialog, inspect: renderInspector, homes: renderPropertySelect, imageUrl: Library.imageUrl, view: () => View,
    setMode2d: () => { if (S.mode !== '2d') setMode('2d'); }, refresh: () => { if (view3d && view3d.active()) view3d.refresh(); }, moved: () => { if (view3d) view3d.follow(); }, reshow: () => { if (view3d && view3d.active()) view3d.show(view3d.mode()); }, floors: () => { renderFloors(); renderStatus(); },
    shape: (THREE, model) => { const e = defOf(model), tint = Shapes.PALETTE[e ? e.cat : 'other'] || Shapes.PALETTE.other; return e ? (root.VCLMeshes && root.VCLMeshes.build(THREE, model, tint)) || Shapes.build(THREE, e, null, { model }) : null; } };
  // The two answer to the same names: what is called on Garage goes to the one whose project is open.
  const Parking = root.VCLGarage.start(PAGE), Villa = root.VCLVilla.start(PAGE), Garage = Object.assign({}, Parking);
  for (const k of Object.keys(Villa)) if (typeof Villa[k] === 'function') Garage[k] = (...a) => (Villa.on() || !Parking[k] ? Villa : Parking)[k](...a);
  Object.assign(Garage, { on: () => Parking.on() || Villa.on(), entered: () => { Parking.entered(); Villa.entered(); }, parts: () => { Parking.parts(); Villa.parts(); }, image: (project) => (VD.isVilla(project) ? Villa : Parking).image(project),
    startPage: Parking.startPage, view: { extra: (THREE) => (Villa.on() ? Villa : Parking).view.extra(THREE), look: () => (Villa.on() ? Villa : Parking).view.look(), clicked: (part, add) => (Villa.on() ? Villa : Parking).view.clicked(part, add), climb: () => (Villa.on() ? Villa.view.climb() : null) } });

  // ---- wiring ----------------------------------------------------------------------------------------
  $('dialog-form').addEventListener('submit', (e) => e.preventDefault());
  $('btn-new').onclick = newProject; $('btn-garage').onclick = newGarage; $('btn-villa').onclick = newVilla; $('btn-auto').onclick = autoDesign; $('btn-levels').onclick = levelsPreview;
  // choosing a home opens its own working copy (nothing is lost: each home keeps its own); "New" empties it
  $('property').onchange = () => { const v = $('property').value; if (v === '__new') newProject(); else if (v !== '__free') openHome(v); };
  $('btn-buildings').onclick = () => showBuildings();
  $('btn-open').onclick = () => $('file').click();
  $('file').onchange = (e) => { if (e.target.files[0]) openFile(e.target.files[0]); e.target.value = ''; };
  $('btn-save').onclick = () => saveLocal();
  $('btn-projects').onclick = showProjects;
  $('file-import').onchange = (e) => { importFiles(e.target.files); e.target.value = ''; };
  if ($('btn-share')) $('btn-share').onclick = shareProject;
  $('btn-print').onclick = printPlan; root.addEventListener('beforeprint', makeSheet);
  $('btn-export').onclick = exportProject; Game.ready = DEMO ? Promise.resolve() : gameInit(); shapesInit();
  $('btn-undo').onclick = undo; $('btn-redo').onclick = redo;
  $('view-2d').onclick = () => setMode('2d'); $('view-air').onclick = () => setMode('air'); $('view-walk').onclick = () => setMode('walk');
  if ($('vo-doors')) $('vo-doors').onclick = () => tryDoors(null);
  $('btn-help').onclick = help; $('btn-shortcuts').onclick = help; $('btn-tour').onclick = () => comfort.tour(); $('btn-welcome').onclick = () => welcome.show(false);
  $('btn-cinema').onclick = () => { const C = root.VCLCinema; if (C && C.enter) C.enter({ orbit: true }); else toast('The presentation did not load.', true); };
  $('btn-why').onclick = () => { help(); const h = $('help-shapes'); if (h && h.scrollIntoView) h.scrollIntoView({ block: 'start' }); };
  $('tool-select').onclick = () => setTool('select'); $('tool-measure').onclick = () => setTool('measure'); $('tool-window').onclick = () => setTool('window'); $('tool-build').onclick = () => setTool('build'); $('tool-space').onclick = () => setTool(S.tool === 'g:bay' ? 'select' : 'g:bay');
  const keep = () => { store.set(KEY.settings, { magnet: S.magnet, grid: S.grid, step: S.step, showGrid: S.showGrid, dims: S.dims, planDims: S.planDims, planLamps: S.planLamps }); renderGridStatus(); };
  // the grid, its step and "Snap" are the same settings on the plan and in the 3D view
  const showOptions = () => {
    $('opt-magnet').checked = $('gz-magnet').checked = S.magnet; $('opt-grid').checked = $('gz-grid').checked = S.grid;
    $('opt-step').value = $('gz-step').value = String(Math.round(S.step * 100)); $('gz-turn').value = String(S.turn);
  };
  $('opt-show-grid').checked = S.showGrid; $('opt-dims').checked = S.dims; $('opt-plan-dims').checked = S.planDims; $('opt-plan-lamps').checked = S.planLamps;
  showOptions(); buildBar(); setAxes(S.axes);
  $('opt-magnet').onchange = $('gz-magnet').onchange = (e) => { S.magnet = e.target.checked; keep(); showOptions(); };
  $('opt-grid').onchange = $('gz-grid').onchange = (e) => { S.grid = e.target.checked; keep(); showOptions(); };
  $('opt-show-grid').onchange = (e) => { S.showGrid = e.target.checked; keep(); draw(); };
  $('opt-dims').onchange = (e) => { S.dims = e.target.checked; keep(); draw(); };
  $('opt-plan-lamps').onchange = (e) => { S.planLamps = e.target.checked; keep(); draw(); };
  $('opt-plan-dims').onchange = (e) => { S.planDims = e.target.checked; keep(); draw(); };
  $('opt-step').onchange = $('gz-step').onchange = (e) => { S.step = stepOf(e.target.value); e.target.value = String(Math.round(S.step * 100)); keep(); showOptions(); renderInspector(); draw(); };
  $('gz-turn').onchange = (e) => { S.turn = turnOf(e.target.value); showOptions(); setAxes(S.axes); };
  for (const id of ['opt-step', 'gz-step', 'gz-turn']) $(id).addEventListener('keydown', (e) => e.stopPropagation());
  $('gz-home').onclick = () => setAxes('home'); $('gz-item').onclick = () => setAxes('item');
  $('gz-fit').onclick = () => { if (view3d) view3d.fit(); };
  $('btn-fit').onclick = () => { fit(); draw(); };
  for (const [id, w] of [['vo-auto', 'auto'], ['vo-all', 'all'], ['vo-none', 'none']]) $(id).onclick = () => setView({ walls: w });
  $('vo-cut').onchange = (e) => setView({ cut: e.target.checked ? cutAt : 0 });
  $('vo-height').oninput = (e) => { cutAt = Math.max(0.2, Math.min(4, parseFloat(e.target.value) || 1.2)); setView({ cut: cutAt }); };
  $('vo-ceiling').onchange = (e) => setView(S.mode === 'walk' ? { roof: e.target.checked } : { ceiling: e.target.checked });
  for (const [id, k] of [['vo-ortho', 'ortho'], ['vo-solids', 'solids'], ['vo-stop', 'stop'], ['vo-soft', 'soft'], ['vo-lamps', 'lamps'], ['vo-names', 'names']]) $(id).onchange = (e) => setView({ [k]: e.target.checked });
  $('vo-top').onclick = () => { if (view3d) view3d.look('top'); }; $('vo-corner').onclick = () => { if (view3d) view3d.look('corner'); }; $('vo-frame').onclick = frameSelection;
  $('angle-input').addEventListener('keydown', (e) => { e.stopPropagation(); if (e.key === 'Enter') { e.preventDefault(); typeAngle($('angle-input').value); } else if (e.key === 'Escape') $('angle-box').hidden = true; });
  $('angle-input').addEventListener('blur', () => { $('angle-box').hidden = true; });
  $('search').addEventListener('input', (e) => { S.query = e.target.value; renderCatalog(); });
  $('entries').addEventListener('scroll', () => { const b = $('entries'); if (Shown.more && b.scrollTop + b.clientHeight > b.scrollHeight - 500) moreEntries(); });
  for (const k of ['w', 'd', 'h']) {
    $('max-' + k).addEventListener('input', (e) => { const v = parseFloat(String(e.target.value).replace(',', '.')); S.size[k] = v > 0 ? v / 100 : 0; renderCatalog(); });
    $('max-' + k).addEventListener('keydown', (e) => e.stopPropagation());
  }
  $('cat-seen').onchange = (e) => { S.seenOnly = e.target.checked; renderCatalog(); };
  $('cat-clear').onclick = () => { S.size = { w: 0, d: 0, h: 0 }; S.seenOnly = false; S.mount = null; S.bulk = null; S.styles.clear(); S.collection = null; for (const k of ['w', 'd', 'h']) $('max-' + k).value = ''; $('cat-seen').checked = false; renderCatalog(); };
  const shelf2 = () => { store.set(KEY.shelf, { view: S.shelf, sort: S.sort }); renderCatalog(); };
  $('cat-grid').onclick = () => { S.shelf = 'grid'; shelf2(); }; $('cat-list').onclick = () => { S.shelf = 'list'; shelf2(); };
  fill($('cat-sort'), ...Object.keys(root.VCLCatalogue.SORTS).map((k) => el('option', { value: k, text: root.VCLCatalogue.SORTS[k] }))); $('cat-sort').value = S.sort;
  $('cat-sort').onchange = (e) => { S.sort = e.target.value; shelf2(); };
  root.addEventListener('resize', resize);
  // On a first visit the welcome (js/welcome.js) comes first, and offers the tour; it does not start over it.
  const newcomer = !DEMO && !store.get(KEY.projects, null) && !store.get(KEY.current, null);
  comfort = Comfort.start({ store, toast, scale: (v) => { textScale = v; if (S.doc) draw(); }, first: false });
  welcome = root.VCLWelcome.start({ el, dialog, close: closeDialog, store, image: (id) => planImage(P.Plans.make(id, '', true, 'standard')), go: {
    gallery: newProject, auto: AD ? autoDesign : null, room: () => newProject('room'), tour: () => { setMode('2d'); comfort.tour(); },
    example: (first) => { const make = () => P.Plans.make(root.VCLWelcome.EXAMPLE, '', true, 'standard'); if (first) { load(make()); setMode('air'); toast('Drag to turn round it. "2D plan" goes back to the drawing.'); } else openNew(make, () => setMode('air')); },
    draw: () => setTool('build'), place: () => { if (root.VCLShell && root.VCLShell.searchCatalogue) root.VCLShell.searchCatalogue(); else $('search').focus(); } } });
  if (newcomer && !welcome.seen()) setTimeout(() => welcome.show(true), 300);
  root.addEventListener('beforeunload', () => { if (S.doc) store.set(KEY.current, GD.pack(S.doc)); });

  // start: the last project of this browser, else the first property, else a free plan
  const last = DEMO ? GD.preset(DEMO.get('demo')) || GD.start(DEMO.get('demo')) || P.Plans.make(DEMO.get('demo'), '', DEMO.get('empty') !== '1') : store.get(KEY.current, null);
  const first = (last && P.check(last).ok) ? last : (templates[0] ? JSON.parse(JSON.stringify(templates[0])) : P.blank());
  // the groups and the name of that project, when they still match it
  const g0 = store.get(KEY.groups, null), packed = GD.pack(GD.open(first));
  const extras = (last === first && g0 && g0.id === packed.property.id && g0.n === packed.items.length) ? { groups: g0.groups, name: typeof g0.name === 'string' ? g0.name : null } : null;
  // closed before it was saved in "My projects": it is as it was left, and still said to be unsaved
  const w0 = last === first && !DEMO ? workCopies()[packed.property.id] : null, unsaved = !!(w0 && w0.dirty === true && packed.items.length + (packed.walls || []).length);
  S.doc = GD.open(first);
  resize();
  load(first, false, unsaved ? Object.assign({ dirty: true }, extras) : extras);
  if (last && last !== first) {
    // the open plan was damaged (a browser closed in the middle of a write): it is kept as it is in "My projects", and what is left of it is offered
    const all = projectsKept(), kept = Library.freeName(all, 'Damaged plan');
    all[kept] = { saved: new Date().toISOString(), project: last, groups: [], versions: [] };
    store.set(KEY.projects, all);
    offerRepair(last, 'The last plan of this browser is damaged and could not be opened. It is kept as "' + kept + '" in "My projects".', g0 && g0.name);
  }
  if (unsaved) toast('Your last plan is back as you left it. It is not saved in "My projects" yet.');
  if (DEMO && DEMO.get('list') === 'full') S.premium = false;
  renderCatalog(); renderCompositions();
  // the state asked for a still picture: select=<n> or <n>-<m> (pieces, 1 = the first), view=3d | walk, axes=item
  if (DEMO) {
    document.body.classList.add('still');
    if (root.VCLMeshes) root.VCLMeshes.loadNow(S.doc.items.map((i) => i.model).concat(...S.doc.walls.map((w) => P.wallPanels(w, P.roomOf(S.doc)).map((p) => p.model))));
    const m = /^(\d+)(?:-(\d+))?$/.exec(DEMO.get('select') || '');
    if (m) S.sel = new Set(S.doc.items.slice(m[1] - 1, m[2] || m[1]).map((i) => i.id));
    // finish=<floor>,<walls>,<ceiling>,<light>: ids of js/finishes-data.js ('' = default)
    const looks = (DEMO.get('finish') || '').split(',');
    ['floor', 'walls', 'ceiling', 'light'].forEach((k, i) => { if (P.FINISH_ID.test(looks[i] || '')) S.doc.finish = Finishes.choose(S.doc.finish, k, looks[i]); });
    const wall = Number(DEMO.get('wall'));                    // wall=<n>: the partition picked, 1 = the first
    if (S.doc.walls[wall - 1]) { S.sel.clear(); S.wsel = S.doc.walls[wall - 1].id; }
    if (DEMO.get('axes') === 'item') setAxes('item');
    if (Villa.on() && DEMO.get('floor')) Villa.go(Number(DEMO.get('floor')));             // floor=-1 : the garden, 0 the ground floor, 1...
    if (Garage.on() && DEMO.get('part')) Garage.pick(DEMO.get('part').split(','));       // part=bay:0,bay:1 : parts of a garage or of a villa
    renderInspector(); renderHome(); draw();
    if (DEMO.get('panel') === 'rooms') {
      S.rooms.forEach((r, i) => nameRoom(r, ['Living room', 'Bedroom', 'Study', 'Bathroom'][i] || ''));
      const z = S.doc.zones[0]; setEntry([z.x - z.hx + 1, z.y - z.hy]); $('rooms').parentElement.open = true; $('finishes').parentElement.open = false;
    }
    if (DEMO.get('panel') === 'library') {
      // the seven ready-made plans as if they had been saved: in the memory of this page only
      const all = {}, fav = {};
      P.Plans.list().forEach((p, i) => { all[p.name] = { saved: new Date(Date.UTC(2026, 11, 20 - i, 21, 40)).toISOString(), project: P.Plans.make(p.id, '', true), groups: [], versions: [] }; if (i % 3 === 1) fav[p.name] = 1; });
      store.set(KEY.projects, all); store.set(KEY.library, { fav }); showProjects();
    }
    if (DEMO.get('view') === '3d') setMode('air'); else if (DEMO.get('view') === 'walk') setMode('walk');
  }
  root.VCLStudio = Object.assign(root.VCLStudio || {}, { garage: Garage, newGarage, newVilla, comfort, welcome, showLink, draw, drawNames, doors: { tip: doorTip, plan: Turning, front: roomFront, wayIn, tryDoors }, openingParts: OPENING_PARTS, openingMarks: OPENING_MARKS, renderWeight, setView, view: View, typeAngle, askArray, duplicateBeside, duplicateAgain, hideOthers, showAll, frameSelection, showCompare, swapModel, thumbs, api, setFinish, setEntry, nameRoom, wallMeasures, library: { importText, recent: () => Library.list(projectsKept(), libraryKept()).filter((c) => c.ok && c.name !== S.name).slice(0, 6).map((c) => c.name), open: (name) => openKept(projectsKept()[name], name) },
     gizmo: { frame: gizmoFrame, grab, pull, release, clicked: pick3d, place: PLACE, axes: setAxes }, state: S, load, place, addItems, placeComposition, undo, redo, setMode, catalog, gameInit, toGame, fromGame, showBackups, saveLocal, showProjects, measuresOf,
    buildings, layoutOf, homes: () => templates, openHome, chooseLayout, showBuildings, renderBuildings, addresses, renderAddresses });
})(typeof self !== 'undefined' ? self : this);
