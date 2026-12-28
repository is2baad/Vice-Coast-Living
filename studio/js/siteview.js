// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the 3D view of a building's site. It shows what the game's own files place around the empty volume
// (the building's shell, the corridor, the pieces of the interiors, what stands nearby), in plain grey, with the
// doors, the empty volume and the rooms of the layout drawn over it.
//
// The pieces come from studio/models/sites/<id>.json, built on this machine by tools/build_site_views.py from the
// user's own game files (never committed). EVERYTHING shown is computed from those files: nothing was seen in the
// game, and what the game fails to draw or load at run time cannot be shown.
//
// The site frame (same as tools/siteview.py): origin at door 1 on the face of the volume, at floor height;
// x along the wall (the `s` of a layout, positive to the right when facing into the building), y into the volume,
// z up. It is mapped to three.js as X = x, Y = z, Z = -y, like the other 3D views.
(function (root, factory) {
  const api = factory(root);
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.VCLSiteView = api;
})(typeof self !== 'undefined' ? self : this, function (root) {
  'use strict';
  const FORMAT = 'vcl-site-view', VERSION = 1;
  const NOTE = 'Computed from the game files, not seen in the game. What the game fails to draw or load at run time cannot be shown.';

  // ---- pure part (tested without a browser) ----------------------------------------------------------------
  // The frame of a building row of js/buildings-data.js.
  function frameOf(b) {
    const n = Math.hypot(b.geo.ux, b.geo.uy) || 1;
    return { x: b.doors[0].x, y: b.doors[0].y, z: b.geo.floor, ux: b.geo.ux / n, uy: b.geo.uy / n };
  }
  function toSite(f, x, y, z) {
    const dx = x - f.x, dy = y - f.y;
    return [dx * f.uy - dy * f.ux, dx * f.ux + dy * f.uy, z - f.z];
  }
  function toWorld(f, x, y, z) {
    return [f.x + x * f.uy + y * f.ux, f.y - x * f.ux + y * f.uy, f.z + z];
  }
  function volumeOf(b) {
    return { lo: b.doors[0].lo, hi: b.doors[0].hi, depth: b.geo.depth, height: b.geo.height, hall: b.geo.hall || 0 };
  }
  // null when `d` is a well-formed site file, else what is wrong with it.
  function check(d) {
    if (!d || typeof d !== 'object' || d.format !== FORMAT) return 'not a site view';
    if (d.version !== VERSION) return 'another version';
    for (const k of ['id', 'frame', 'volume', 'doors', 'pieces', 'report']) if (!(k in d)) return 'no ' + k;
    if (!Array.isArray(d.pieces)) return 'no pieces';
    for (let n = 0; n < d.pieces.length; n++) {
      const p = d.pieces[n];
      if (!p || !Array.isArray(p.v) || !Array.isArray(p.i) || p.v.length % 3 || p.i.length % 3) return 'piece ' + n + ': lists of the wrong length';
      const count = p.v.length / 3;
      for (let k = 0; k < p.i.length; k++) if (!(p.i[k] >= 0 && p.i[k] < count)) return 'piece ' + n + ': a triangle points outside the piece';
      if (typeof p.name !== 'string' || (p.from !== 'interior' && p.from !== 'map')) return 'piece ' + n + ': no name or origin';
    }
    return null;
  }
  // Does the file describe this building as the Studio knows it now? (the survey may have been rebuilt since)
  function matches(d, b) {
    const f = frameOf(b), v = volumeOf(b), g = d.frame || {}, w = d.volume || {};
    const near = (a, c) => typeof a === 'number' && Math.abs(a - c) <= 0.011;
    return d.id === b.id && near(g.x, f.x) && near(g.y, f.y) && near(g.z, f.z) && near(g.ux, f.ux) && near(g.uy, f.uy)
      && near(w.lo, v.lo) && near(w.hi, v.hi) && near(w.depth, v.depth);
  }
  // The points of a piece, in three.js axes and metres.
  function positions(piece, unit) {
    const u = unit || 0.01, n = piece.v.length / 3, out = new Float32Array(n * 3);
    for (let k = 0; k < n; k++) {
      out[k * 3] = piece.v[k * 3] * u;
      out[k * 3 + 1] = piece.v[k * 3 + 2] * u;
      out[k * 3 + 2] = -piece.v[k * 3 + 1] * u;
    }
    return out;
  }
  // The box of a piece in the site frame: [x0, y0, z0, x1, y1, z1] in metres.
  function boxOf(piece, unit) {
    const u = unit || 0.01, b = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
    for (let k = 0; k < piece.v.length; k++) {
      const a = k % 3, v = piece.v[k] * u;
      if (v < b[a]) b[a] = v;
      if (v > b[a + 3]) b[a + 3] = v;
    }
    return b;
  }
  function meetsVolume(box, v) {
    return box[0] <= v.hi && box[3] >= v.lo && box[1] <= v.depth && box[4] >= 0 && box[2] <= v.height && box[5] >= 0;
  }
  // The triangles of a piece that reach into the volume, and the others: { inside: [indices], outside: [indices] }.
  // A large piece (a shell, a ground tile) that only enters the volume here and there is then painted red only
  // where it does. A triangle is judged by its box, in the volume shrunk by `margin`.
  function splitByVolume(piece, v, unit, margin) {
    const u = unit || 0.01, m = margin === undefined ? 0.15 : margin, out = { inside: [], outside: [] };
    const lo = [v.lo + m, m, 0.3], hi = [v.hi - m, v.depth - m, Math.min(v.height, 2.4)];
    for (let k = 0; k < piece.i.length; k += 3) {
      let meets = true;
      for (let a = 0; a < 3 && meets; a++) {
        const p = piece.v[piece.i[k] * 3 + a] * u, q = piece.v[piece.i[k + 1] * 3 + a] * u, r = piece.v[piece.i[k + 2] * 3 + a] * u;
        if (Math.max(p, q, r) < lo[a] || Math.min(p, q, r) > hi[a]) meets = false;
      }
      const list = meets ? out.inside : out.outside;
      list.push(piece.i[k], piece.i[k + 1], piece.i[k + 2]);
    }
    return out;
  }
  // The rooms of a layout sketch (P.Buildings.sketch), as boxes of the site frame. The sketch measures its depth
  // from the corridor: the entrance hall comes off.
  function roomBoxes(sk, height) {
    return ((sk && sk.rooms) || []).map((r, i) => ({ door: r.door, name: r.name, n: i, x0: r.x0, x1: r.x1,
      y0: Math.max(0, r.y0 - sk.hall), y1: r.y1 - sk.hall, z0: 0, z1: height }));
  }
  const pc = (v) => Math.round(v * 100) + ' %';
  const m2 = (v) => (Math.round(v * 100) / 100).toFixed(2) + ' m';
  // The report of a site file as lines to show: { label, text, cls } (cls: '', 'good', 'warn' or 'bad').
  function lines(d) {
    const r = d.report || {}, out = [];
    const f = r.floor || {}, c = r.ceiling || {}, i = r.inside || {}, k = r.corridor || {};
    let hole = '';
    if (f.hole_cells) hole = f.hole_drop === null || f.hole_drop === undefined ? ' Where it is missing, nothing lies below in what was read (' + Math.abs((d.region || [0, 0, -4.5])[2]) + ' m down).' : ' Where it is missing, the next surface is ' + m2(f.hole_drop) + ' lower.';
    out.push({ label: 'Floor under the volume', cls: f.covered >= 0.9 ? 'good' : (f.covered >= 0.5 ? 'warn' : 'bad'),
      text: pc(f.covered || 0) + ' of the plan has a surface at floor height' + (f.pieces && f.pieces.length ? ' (' + f.pieces.join(', ') + ').' : '.') + hole });
    out.push({ label: 'Standing in the volume', cls: i.cells > 0.25 ? 'bad' : (i.cells > 0.005 ? 'warn' : 'good'),
      text: i.count ? pc(i.cells) + ' of the plan, ' + (Math.round(i.area * 10) / 10) + ' m² of surfaces, ' + i.count + ' piece' + (i.count > 1 ? 's' : '') + ': '
        + i.pieces.slice(0, 6).map((p) => p.name + ' (' + (Math.round(p.area * 10) / 10) + ' m²)').join(', ') + (i.count > 6 ? '…' : '') + '.' : 'Nothing found between 0.30 and 2.40 m above the floor.' });
    if (r.unread_reaching && r.unread_reaching.length) out.push({ label: 'Not read, reaching the volume', cls: 'warn',
      text: r.unread_reaching.join(', ') + ': placed here, but the shape could not be read (orange box of its size). Not counted above: this site is less well known than the lines above say.' });
    out.push({ label: 'Corridor in front of the doors', cls: k.found ? 'good' : 'bad',
      text: (k.doors || []).map((q) => 'door ' + q.n + ': ' + pc(q.floor) + ' of the floor' + (q.piece ? ' (' + q.piece + ')' : '')).join('; ') + '.' });
    out.push({ label: 'Ceiling', cls: c.height === null || c.height === undefined ? 'warn' : (c.height < 2.4 ? 'bad' : 'good'),
      text: c.height === null || c.height === undefined ? 'No surface found above the volume in what was read.'
        : 'First surface above 1.80 m: ' + m2(c.height) + ' above the floor (median; lowest ' + m2(c.lowest) + '), over ' + pc(c.covered) + ' of the plan.' });
    const w = r.walls || {}, side = (name, list, ref) => (list && list.length ? name + ' ' + list.map((q) => m2(q[0] - ref) + ' (' + pc(q[1]) + ')').join(', ') : name + ' none');
    const v = d.volume || {};
    out.push({ label: 'Walls found near the limits', cls: '',
      text: [side('front, from the face of the volume:', w.front, 0), side('back, past the volume\'s depth:', w.back, v.depth || 0),
        side('left, from its left end:', w.left, v.lo || 0), side('right, from its right end:', w.right, v.hi || 0)].join(' · ') + '. In brackets: the share of that side a wall covers.' });
    const s = d.skipped || {};
    out.push({ label: 'What is drawn', cls: '',
      text: d.pieces.length + ' pieces, ' + (d.triangles || 0) + ' triangles. Left out: ' + (s.lod || 0) + ' low-detail doubles, ' + (s.small || 0) + ' small props'
        + (s.over_limit ? ', ' + s.over_limit + ' far pieces (size limit)' : '') + '. ' + ((s.unread || 0) + (s.unknown || 0)) + ' model(s) could not be read: drawn as a box or a pink mark.' });
    out.push({ label: 'Reading', cls: '', text: (r.verdict || '') + ' · mark ' + (r.score === undefined ? '?' : r.score) + ' / 100 (sorting aid only).' });
    return out;
  }
  // How to build the file of a site, said to the user when it is missing.
  function command(id) {
    return 'python tools\\build_site_views.py <model index folder> <levels.rpf> <map data folder> --sites ' + id;
  }

  // ---- the view ------------------------------------------------------------------------------------------------
  const http = typeof location !== 'undefined' && /^https?:$/.test(location.protocol) && typeof fetch === 'function';
  const cache = new Map();           // id -> Promise of { data } or { missing } or { error }
  let listing = null;                // Promise of the index of the sites built
  let current = null;                // the view on the page (one WebGL context at a time)

  function index() {
    if (!http) return Promise.resolve({});
    if (!listing) listing = fetch('models/sites/index.json', { cache: 'no-store' }).then((r) => (r.ok ? r.json() : {})).then((j) => (j && j.sites) || {}).catch(() => ({}));
    return listing;
  }
  function load(id) {
    if (!http) return Promise.resolve({ missing: true, offline: true });
    if (!cache.has(id)) {
      cache.set(id, fetch('models/sites/' + encodeURIComponent(id) + '.json', { cache: 'no-store' })
        .then((r) => (r.ok ? r.json().then((d) => { const bad = check(d); return bad ? { error: bad } : { data: d }; }) : { missing: true }))
        .catch(() => ({ missing: true })));
    }
    return cache.get(id);
  }

  const ROOM_COLOURS = [0x46e1d7, 0xff9646, 0xff3e96];
  const GROUPS = { interior: 0xe4e9fa, map: 0x767c92, inside: 0xff4040, box: 0xffb000 };

  // host: an element to fill. b: the building row. opts: { el, rooms: () => room boxes }.
  function open(host, b, opts) {
    close();
    const THREE = root.THREE, el = opts.el;
    const view = { host, b, disposed: false, setRooms: () => {}, close: () => close() };
    current = view;
    const status = el('div', { class: 'hint', text: 'Loading the site…' });
    host.replaceChildren(el('div', { class: 'note warn svnote', text: NOTE }), status);
    host.setAttribute('data-loading', '1');             // studio.css draws a shimmering placeholder meanwhile
    load(b.id).then((got) => {
      if (view.disposed) return;
      host.removeAttribute('data-loading');
      if (got.offline) { status.textContent = 'The 3D view needs the Studio started with Start-VCL-Studio.cmd (the page was opened as a file).'; return; }
      if (got.error) { status.textContent = 'The file of this site cannot be used (' + got.error + '). Build it again: ' + command(b.id) + ' --force'; return; }
      if (got.missing) {
        host.replaceChildren(el('div', { class: 'note warn svnote', text: NOTE }),
          el('div', { class: 'note', text: 'No 3D view has been built for this site yet. It is built on this computer from your own game files:' }),
          el('code', { class: 'svcmd', text: command(b.id) }),
          el('div', { class: 'hint', text: 'The model index folder is the one written by tools\\index_drawables.py; the map data folder is the one written by tools\\survey_map.py. Without --sites, The Borough and every site of confidence A are built; --all builds every site. Then open this view again.' }));
        return;
      }
      if (!THREE) { status.textContent = 'The 3D library did not load.'; return; }
      try { build(view, got.data, THREE, opts); } catch (e) { status.textContent = 'The 3D view could not start (' + (e && e.message) + ').'; }
    });
    return view;
  }

  function close() {
    if (!current) return;
    const v = current;
    current = null;
    v.disposed = true;
    if (v.dispose) { try { v.dispose(); } catch (e) { /* already gone */ } }
  }

  function label(THREE, text, colour) {
    const c = document.createElement('canvas');
    c.width = 256; c.height = 64;
    const g = c.getContext('2d');
    g.font = '600 34px Segoe UI, Arial, sans-serif';
    g.textAlign = 'center'; g.textBaseline = 'middle';
    g.lineWidth = 6; g.strokeStyle = 'rgba(10,4,24,.9)'; g.strokeText(text, 128, 32);
    g.fillStyle = colour; g.fillText(text, 128, 32);
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(c), depthTest: false, transparent: true }));
    s.scale.set(2.4, 0.6, 1);
    s.renderOrder = 10;
    return s;
  }

  function boxMesh(THREE, x0, x1, y0, y1, z0, z1, colour, opacity) {
    const g = new THREE.BoxGeometry(Math.max(0.01, x1 - x0), Math.max(0.01, z1 - z0), Math.max(0.01, y1 - y0));
    const group = new THREE.Group();
    const faces = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: colour, transparent: true, opacity, depthWrite: false, side: THREE.DoubleSide }));
    const edges = new THREE.LineSegments(new THREE.EdgesGeometry(g), new THREE.LineBasicMaterial({ color: colour }));
    group.add(faces); group.add(edges);
    group.position.set((x0 + x1) / 2, (z0 + z1) / 2, -(y0 + y1) / 2);
    return group;
  }

  function build(view, d, THREE, opts) {
    const el = opts.el, b = view.b, host = view.host, v = d.volume, unit = d.unit || 0.01;
    const stale = !matches(d, b);
    const canvasBox = el('div', { class: 'svcanvas' });
    const picked = el('div', { class: 'hint svpick', text: 'Drag to turn, wheel to zoom, right button (or Shift) to slide. Click a piece to read its name.' });
    const renderer = new THREE.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(root.devicePixelRatio || 1, 2));
    renderer.localClippingEnabled = true;
    canvasBox.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x180c2c);
    const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 600);
    scene.add(new THREE.HemisphereLight(0xffffff, 0x3a2a5a, 0.95));
    const sun = new THREE.DirectionalLight(0xffffff, 0.75);
    sun.position.set(8, 20, 12);
    scene.add(sun);
    const region = d.region || [v.lo - 15, -15, -4.5, v.hi + 15, v.depth + 15, v.height + 4.5];
    const plane = new THREE.Plane(new THREE.Vector3(0, -1, 0), v.height);

    // the pieces, merged by kind so that a site of some hundred pieces stays light to draw
    // (a piece that stands in the volume is red where it enters it, and keeps its own grey elsewhere)
    const kinds = { interior: [], map: [], inside: [], box: [] };
    d.pieces.forEach((p, n) => {
      const own = p.box ? 'box' : p.from;
      if (!p.inside) { kinds[own].push([n, p.i]); return; }
      const parts = splitByVolume(p, v, unit);
      if (parts.inside.length) kinds.inside.push([n, parts.inside]);
      if (parts.outside.length) kinds[own].push([n, parts.outside]);
    });
    const meshes = [], pieces = new THREE.Group();
    for (const kind of Object.keys(kinds)) {
      const list = kinds[kind];
      let nv = 0, ni = 0;
      for (const [n, tri] of list) { nv += d.pieces[n].v.length / 3; ni += tri.length; }
      if (!ni) continue;
      const pos = new Float32Array(nv * 3), idx = new Uint32Array(ni), ranges = [];
      let av = 0, ai = 0;
      for (const [n, tri] of list) {
        const p = d.pieces[n];
        pos.set(positions(p, unit), av * 3);
        for (let k = 0; k < tri.length; k++) idx[ai + k] = tri[k] + av;
        ranges.push([ai / 3, n]);
        av += p.v.length / 3; ai += tri.length;
      }
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
      g.setIndex(new THREE.BufferAttribute(idx, 1));
      const mesh = new THREE.Mesh(g, new THREE.MeshLambertMaterial({ color: GROUPS[kind], flatShading: true, side: THREE.DoubleSide, clippingPlanes: [plane],
        transparent: kind === 'box', opacity: kind === 'box' ? 0.45 : 1 }));
      mesh.userData = { kind, ranges };
      meshes.push(mesh); pieces.add(mesh);
    }
    scene.add(pieces);
    // models that could not be read and whose size is unknown: a pink mark where they are placed
    const marks = new THREE.Group();
    for (const m of (d.markers || [])) {
      const o = new THREE.Mesh(new THREE.OctahedronGeometry(0.18), new THREE.MeshBasicMaterial({ color: 0xff3e96, clippingPlanes: [plane] }));
      o.position.set(m.x, m.z, -m.y);
      marks.add(o);
    }
    pieces.add(marks);
    // the empty volume, the doors and their entrance halls
    const volume = new THREE.Group();
    volume.add(boxMesh(THREE, v.lo, v.hi, 0, v.depth, 0, v.height, 0xffe066, 0.07));
    for (const door of d.doors) {
      const w = (b.geo.door || 1.22) / 2;
      volume.add(boxMesh(THREE, door.at - w, door.at + w, -v.hall, 0, 0, 2.1, 0xffffff, 0.10));
      const t = label(THREE, 'Door ' + door.n, '#ffffff');
      t.position.set(door.at, 2.5, v.hall);
      volume.add(t);
    }
    const corridor = label(THREE, 'Corridor', '#b6a8cc');
    corridor.position.set((v.lo + v.hi) / 2, 0.3, v.hall + 1.6);
    volume.add(corridor);
    scene.add(volume);
    // a grid at floor height: where the building has no floor, the grid is all there is
    const span = Math.ceil(Math.max(v.hi - v.lo, v.depth) + 8);
    const grid = new THREE.GridHelper(span, span, 0x6d55a0, 0x3a2460);
    grid.position.set((v.lo + v.hi) / 2, 0.005, -v.depth / 2);
    scene.add(grid);
    // the rooms of the layout being composed
    let rooms = new THREE.Group();
    scene.add(rooms);
    const drawRooms = () => {
      scene.remove(rooms);
      rooms.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) { if (o.material.map) o.material.map.dispose(); o.material.dispose(); } });
      rooms = new THREE.Group();
      rooms.visible = show.rooms;
      for (const r of (opts.rooms ? opts.rooms() : [])) {
        const colour = ROOM_COLOURS[r.n % 3];
        rooms.add(boxMesh(THREE, r.x0, r.x1, r.y0, r.y1, 0, Math.min(2.6, v.height), colour, 0.22));
        const t = label(THREE, 'Apartment ' + r.door, '#' + colour.toString(16).padStart(6, '0'));
        t.position.set((r.x0 + r.x1) / 2, Math.min(2.6, v.height) + 0.4, -(r.y0 + r.y1) / 2);
        rooms.add(t);
      }
      scene.add(rooms);
      render();
    };

    // camera: an orbit around the middle of the volume, the corridor towards the viewer
    const home = { tx: (v.lo + v.hi) / 2, ty: 1.0, tz: -v.depth / 2, dist: Math.max(14, 1.25 * Math.max(v.hi - v.lo, v.depth) + 6), yaw: 0.35, pitch: 0.95 };
    const orbit = Object.assign({}, home);
    const place = () => {
      const c = Math.cos(orbit.pitch);
      camera.position.set(orbit.tx + orbit.dist * Math.sin(orbit.yaw) * c, orbit.ty + orbit.dist * Math.sin(orbit.pitch), orbit.tz + orbit.dist * Math.cos(orbit.yaw) * c);
      camera.lookAt(orbit.tx, orbit.ty, orbit.tz);
    };
    let queued = false;
    const render = () => {
      if (view.disposed || queued) return;
      queued = true;
      (root.requestAnimationFrame || ((f) => setTimeout(f, 16)))(() => {
        queued = false;
        if (view.disposed) return;
        const w = canvasBox.clientWidth || 800, h = canvasBox.clientHeight || 460;
        if (renderer.domElement.width !== Math.floor(w * renderer.getPixelRatio()) || renderer.domElement.height !== Math.floor(h * renderer.getPixelRatio())) renderer.setSize(w, h, false);
        camera.aspect = w / h; camera.updateProjectionMatrix();
        place();
        renderer.render(scene, camera);
      });
    };
    const dom = renderer.domElement;
    let drag = null;
    dom.addEventListener('contextmenu', (ev) => ev.preventDefault());
    dom.addEventListener('pointerdown', (ev) => {
      drag = { x: ev.clientX, y: ev.clientY, pan: ev.button === 2 || ev.shiftKey, moved: 0 };
      try { dom.setPointerCapture(ev.pointerId); } catch (e) { /* the drag still works over the view */ }
      ev.preventDefault(); ev.stopPropagation();
    });
    dom.addEventListener('pointermove', (ev) => {
      if (!drag) return;
      const dx = ev.clientX - drag.x, dy = ev.clientY - drag.y;
      drag.x = ev.clientX; drag.y = ev.clientY; drag.moved += Math.abs(dx) + Math.abs(dy);
      if (drag.pan) {
        const k = orbit.dist / 600, c = Math.cos(orbit.yaw), s = Math.sin(orbit.yaw);
        orbit.tx -= (dx * c + dy * s * Math.sin(orbit.pitch)) * k;
        orbit.tz -= (-dx * s + dy * c * Math.sin(orbit.pitch)) * k;
        orbit.ty += dy * Math.cos(orbit.pitch) * k;
      } else {
        orbit.yaw -= dx * 0.008;
        orbit.pitch = Math.min(1.55, Math.max(-0.6, orbit.pitch + dy * 0.008));
      }
      ev.stopPropagation();
      render();
    });
    const up = (ev) => {
      if (drag && drag.moved < 4) pick(ev);
      drag = null;
      ev.stopPropagation();
    };
    dom.addEventListener('pointerup', up);
    dom.addEventListener('pointercancel', () => { drag = null; });
    dom.addEventListener('wheel', (ev) => {
      orbit.dist = Math.min(260, Math.max(1.5, orbit.dist * (ev.deltaY > 0 ? 1.12 : 0.89)));
      ev.preventDefault(); ev.stopPropagation();
      render();
    }, { passive: false });

    // a click names the piece under the pointer, and says where the point is in the site frame
    const ray = new THREE.Raycaster();
    function pick(ev) {
      const box = dom.getBoundingClientRect();
      ray.setFromCamera(new THREE.Vector2((ev.clientX - box.left) / box.width * 2 - 1, -(ev.clientY - box.top) / box.height * 2 + 1), camera);
      const hit = ray.intersectObjects(meshes.filter((m) => m.visible && pieces.visible), false).find((h) => h.point.y <= plane.constant + 1e-6);
      if (!hit) { picked.textContent = 'Nothing of the game files under the pointer.'; return; }
      const ranges = hit.object.userData.ranges;
      let n = ranges[0][1];
      for (const r of ranges) { if (r[0] <= hit.faceIndex) n = r[1]; else break; }
      const p = d.pieces[n], x = hit.point.x, y = -hit.point.z, z = hit.point.y;
      const w = toWorld(d.frame, x, y, z);
      picked.textContent = p.name + ' · ' + (p.from === 'interior' ? 'piece of an interior' : 'placed by a map file') + (p.box ? ' · shape not read: drawn as its box' : '')
        + (p.inside ? ' · THIS PIECE REACHES INTO THE VOLUME' : '') + ' · here: ' + m2(x) + ' along the wall, ' + m2(y) + ' into the volume, ' + m2(z) + ' above the floor'
        + ' · game position ' + w.map((q) => (Math.round(q * 100) / 100).toFixed(2)).join(', ');
    }

    // controls
    const show = { pieces: true, around: true, volume: true, rooms: true };
    const toggle = (key, text, title, apply) => {
      const box = el('input', { type: 'checkbox' });
      box.checked = true;
      box.addEventListener('change', () => { show[key] = box.checked; apply(); render(); });
      return el('label', { class: 'svtoggle', title }, [box, el('span', { text })]);
    };
    const applyPieces = () => { for (const m of meshes) m.visible = m.userData.kind === 'map' || m.userData.kind === 'box' ? show.around : show.pieces; marks.visible = show.around; };
    const cut = el('input', { type: 'range', min: String(Math.floor(region[2] * 10)), max: String(Math.ceil(region[5] * 10)), step: '1', title: 'Everything above this height is hidden' });
    const cutText = el('span', { class: 'svcut' });
    const setCut = (h) => {
      plane.constant = h;
      cut.value = String(Math.round(h * 10));
      cutText.textContent = (h >= region[5] - 0.05 ? 'nothing cut' : 'cut ' + (Math.round(h * 10) / 10).toFixed(1) + ' m above the floor');
      render();
    };
    cut.addEventListener('input', () => setCut(Number(cut.value) / 10));
    const look = (text, title, set) => el('button', { type: 'button', class: 'tiny', text, title, onclick: () => { Object.assign(orbit, home, set); render(); } });
    const bar = el('div', { class: 'svbar' }, [
      el('label', { class: 'svtoggle', title: 'Cut the view at a height, to look at the floor from above' }, [el('span', { text: 'Height cut' }), cut, cutText]),
      el('button', { type: 'button', class: 'tiny', text: 'Under the ceiling', title: 'Cut just under the volume\'s ceiling', onclick: () => setCut(Math.min(v.height, 2.6)) }),
      el('button', { type: 'button', class: 'tiny', text: 'Knee height', title: 'Cut 0.5 m above the floor: only the floor and what is low', onclick: () => setCut(0.5) }),
      el('button', { type: 'button', class: 'tiny', text: 'No cut', onclick: () => setCut(region[5]) }),
      toggle('pieces', 'Building pieces', 'The pieces of the interiors: corridor, stairs, doors (light grey), and whatever stands in the volume (red)', applyPieces),
      toggle('around', 'Shell and surroundings', 'What the map files place: the building\'s shell, roofs, props around (darker grey); models not read (orange boxes, pink marks)', applyPieces),
      toggle('volume', 'Empty volume', 'The empty volume (yellow), the doors and their entrance halls (white)', () => { volume.visible = show.volume; grid.visible = show.volume; }),
      toggle('rooms', 'Rooms', 'The rooms of the layout shown on the plan', () => { rooms.visible = show.rooms; }),
      look('From above', 'Look straight down', { yaw: 0, pitch: 1.55 }),
      look('From inside', 'Stand at the back of the volume, facing its doors', { yaw: Math.PI, pitch: 0.12, dist: Math.max(3, v.depth * 0.92), tz: 0, ty: 1.4 }),
      look('Reset', 'Back to the first view', {})]);
    const report = el('div', { class: 'svreport' }, lines(d).map((l) => el('div', { class: 'svline ' + l.cls }, [el('b', { text: l.label }), el('span', { text: l.text })])));
    host.replaceChildren(...[
      el('div', { class: 'note warn svnote', text: NOTE }),
      stale ? el('div', { class: 'note bad', text: 'This view was built for an older survey of this site (its doors or volume changed since). Build it again: ' + command(b.id) + ' --force' }) : null,
      bar, canvasBox, picked,
      el('div', { class: 'hint', text: 'Light grey: pieces of the interiors (corridor, stairs, doors). Darker grey: the shell and what the map places around. Red: what reaches into the volume. Yellow box: the empty volume. Grid: the floor height. Only what the game draws is read, not what it lets you stand on (collision). One storey below and above, and 15 m around, are read; built ' + String(d.generated || '').replace('T', ' ') + '.' }),
      report].filter(Boolean));
    view.setRooms = drawRooms;
    view.dispose = () => {
      scene.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) { if (o.material.map) o.material.map.dispose(); o.material.dispose(); } });
      renderer.dispose();
      if (renderer.forceContextLoss) renderer.forceContextLoss();
    };
    view.state = { orbit, home, show, setCut, render, data: d, meshes };
    setCut(Math.min(v.height, 2.6));
    drawRooms();
  }

  return { FORMAT, VERSION, NOTE, frameOf, toSite, toWorld, volumeOf, check, matches, positions, boxOf, meetsVolume, splitByVolume, roomBoxes, lines, command, index, load, open, close,
    current: () => current };
});
