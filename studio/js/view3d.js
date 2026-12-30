// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the 3D views. "air" is an orbit seen from above, "walk" is at the player's eye height.
// Project axes (x right, y forward, z up) are mapped to three.js as X = x, Y = z, Z = -y.
//
// The view draws the document of the editor and never keeps a copy of it. In "air" it also draws the manipulator
// of the selection (its mathematics are in js/gizmo.js) and tells the editor what the pointer does:
//   api.gizmo()              -> { origin: [x, y, z], angle } of the selection, or null
//   api.grab(handle, ray)    -> true when a drag starts;  api.pull(ray, event) -> the text to show;  api.release()
//   api.clicked({ item, wall, add, one })   a click without a drag (nothing under it: both null); on an inner door, wall is
//                               its partition and door the number of its opening
//   api.look()               -> { walls, floor, ceiling, light } as '#rrggbb' or null, api.wallColour(style)
//   api.isHidden(id)         -> true for a piece put out of sight for now;  api.audit() -> { outside, overlapping } (Sets of ids)
// view.doors(key) swings a door, "<partition>/<opening>" or "front", or all of them without a key, as far as the game would
// (js/doors.js); a click on a door does the same. It is only shown: the project is not changed.
// How it is shown is set with view.options({ walls, ceiling, cut, ortho, solids, stop, soft, lamps }), see OPTIONS.
(function (root) {
  'use strict';
  const EYE = 1.7, BODY = 0.25;                    // the height of the eyes, and half the width of who walks
  // walls: 'auto' (what stands between the eye and the room is taken away), 'all' (every wall, seen through) or 'none';
  // ceiling: shown from the air; roof: shown in the walk; cut: height above the floor where everything is cut, 0 = not cut;
  // ortho: without perspective; solids: what stops a person and what is badly placed is drawn; stop: the walk is stopped by it.
  // lamps: the ceiling lights the game hangs in a room of its own are drawn, and shine. names: what the larger pieces are is
  // written over them, seen from the air (most are simplified volumes, see js/shapes.js).
  const OPTIONS = { walls: 'auto', ceiling: false, roof: true, cut: 0, ortho: false, solids: false, stop: true, soft: true, lamps: true, names: true };
  const LIGHTS = 8;                                // point lights at once, whatever hangs or stands in the home

  function View3D(container, api) {
    const THREE = root.THREE, P = root.VCLProject, G = root.VCLGizmo, Shapes = root.VCLShapes, Meshes = root.VCLMeshes, E = root.VCLEdit, B = root.VCLBuild, D = root.VCLDoors;
    const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: !!api.still });
    renderer.setPixelRatio(Math.min(root.devicePixelRatio || 1, 2));
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.shadowMap.autoUpdate = false;                         // drawn again by paint(), only when what throws it changed
    renderer.localClippingEnabled = true;                          // finished partitions are cut where the ceiling hides them
    container.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x180c2c);
    scene.fog = new THREE.Fog(0x180c2c, 60, 160);
    const wide = new THREE.PerspectiveCamera(60, 1, 0.05, 400), flat = new THREE.OrthographicCamera(-1, 1, 1, -1, -200, 400);
    let camera = wide;
    const hemi = new THREE.HemisphereLight(0xd9d0ff, 0x2a1150, 0.85);
    scene.add(hemi);
    const sun = new THREE.DirectionalLight(0xfff1dd, 0.9);
    sun.position.set(12, 24, 9);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.04;      // no stripes on the surfaces the light grazes
    scene.add(sun, sun.target);
    // a weak light that comes with the eye: no side of a piece is ever black
    const fill = new THREE.DirectionalLight(0xffffff, 0);
    scene.add(fill, fill.target);
    const cut = new THREE.Plane(new THREE.Vector3(0, -1, 0), 1e6);      // the horizontal cut: what is above is not drawn
    let sides = [], partitions = new Map(), stops = [], begin = null;
    let world = new THREE.Group();
    scene.add(world);

    // what follows the selection is redrawn on its own: choosing or dragging a piece never rebuilds the home
    let marks = new THREE.Group(), itemNodes = new Map(), lamps = new Map(), hits = [];
    // the doors on show: key -> { d (js/doors.js), node, t (its movement), open, from, as (what the project says of it) }
    let swings = new Map(), before = new Map(), around = null;      // around: the walls that stop a leaf, once per scene
    scene.add(marks);
    const gizmo = Gizmo();
    scene.add(gizmo.group);
    const tip = root.document.createElement('div');
    tip.className = 'gizmo-tip'; tip.hidden = true;
    container.appendChild(tip);
    // the names of the pieces, over the picture: plain texts that follow it; and the one of the piece under the pointer
    const names = root.document.createElement('div'), told = root.document.createElement('div');
    names.className = 'view-names'; names.ariaHidden = 'true'; told.className = 'gizmo-tip told'; told.hidden = true;
    container.appendChild(names); container.appendChild(told);
    let tags = [], tagKey = '';
    const caster = new THREE.Raycaster();

    const state = { mode: 'air', running: false, raf: 0,
      orbit: { tx: 0, ty: 0, tz: 0, dist: 14, yaw: -0.6, pitch: 0.95 },
      walk: { x: 0, y: 0, z: 0, yaw: Math.PI / 2, pitch: 0 }, keys: new Set(), last: 0, goal: null, opts: Object.assign({}, OPTIONS) };

    function dispose(obj) {
      obj.traverse((o) => { if (o.geometry && !(o.geometry.userData && o.geometry.userData.shared)) o.geometry.dispose(); if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach((m) => { if (!m.userData.shared) m.dispose(); }); });
    }

    // The manipulator: three arrows, the square of the plane and the ring, drawn over everything at a constant size
    // on the screen. Same figures as G.SHAPE, in lengths of an arrow.
    function Gizmo() {
      const group = new THREE.Group(), parts = {}, S = G ? G.SHAPE : { from: 0.14, plane: [0.26, 0.5], ring: 1.2 };
      const paint = (colour, opacity) => new THREE.MeshBasicMaterial({ color: colour, transparent: true, opacity: opacity === undefined ? 0.95 : opacity, depthTest: false, depthWrite: false, fog: false, side: THREE.DoubleSide });
      const add = (name, colour, meshes, opacity) => {
        const m = paint(colour, opacity);
        parts[name] = { material: m, colour: new THREE.Color(colour), opacity: m.opacity };
        for (const mesh of meshes) { mesh.material = m; mesh.renderOrder = 20; group.add(mesh); }
      };
      const arrow = () => {
        const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.014, 0.014, 0.82 - S.from, 10)), head = new THREE.Mesh(new THREE.ConeGeometry(0.055, 0.18, 18));
        shaft.position.y = (0.82 + S.from) / 2; head.position.y = 0.91;
        const g = new THREE.Group(); g.add(shaft, head);
        return g;
      };
      const axis = (name, colour, turn) => { const g = arrow(); turn(g); group.add(g); add(name, colour, []); g.children.forEach((m) => { m.material = parts[name].material; m.renderOrder = 21; }); parts[name].node = g; };
      axis('x', 0xff6f61, (g) => { g.rotation.z = -Math.PI / 2; });
      axis('y', 0x46e1d7, (g) => { g.rotation.x = -Math.PI / 2; });
      axis('z', 0xb79cff, () => {});
      const [lo, hi] = S.plane, square = new THREE.Mesh(new THREE.PlaneGeometry(hi - lo, hi - lo));
      square.rotation.x = -Math.PI / 2; square.position.set((lo + hi) / 2, 0, -(lo + hi) / 2);
      add('xy', 0xfffaf4, [square], 0.5);
      const ring = new THREE.Mesh(new THREE.TorusGeometry(S.ring, 0.014, 8, 72));
      ring.rotation.x = Math.PI / 2;
      add('ring', 0xffc04d, [ring], 0.9);
      group.visible = false;
      return { group, light(name) {
        for (const k of Object.keys(parts)) {
          const p = parts[k], on = k === name;
          p.material.color.copy(on ? new THREE.Color(0xffffff) : p.colour); p.material.opacity = name && !on ? p.opacity * 0.45 : (on ? 1 : p.opacity);
        }
      }, axis: (name, shown) => { parts[name].node.visible = shown; } };
    }
    // The place, the angle and the size of the manipulator now; null when there is nothing to move.
    function grip() {
      const g = G && state.mode === 'air' && api.gizmo ? api.gizmo() : null;
      if (!g) return null;
      const far = camera === flat ? state.orbit.dist : camera.position.distanceTo(new THREE.Vector3(g.origin[0], g.origin[2], -g.origin[1]));
      const size = far * Math.tan(P.rad(wide.fov) / 2) * 2 * Math.min(100, (container.clientHeight || 600) * 0.2) / (container.clientHeight || 600);
      return { origin: g.origin, angle: g.angle || 0, flat: g.flat, size };
    }
    function placeGizmo() {
      const g = grip();
      gizmo.group.visible = !!g;
      if (!g) { tip.hidden = true; return; }
      gizmo.group.position.set(g.origin[0], g.origin[2], -g.origin[1]);
      gizmo.group.rotation.y = P.rad(g.angle);
      gizmo.group.scale.setScalar(g.size);
      // an arrow seen end-on cannot be dragged: it is not drawn
      const o = state.orbit, eye = camera === flat ? [Math.cos(o.yaw) * Math.cos(o.pitch), Math.sin(o.yaw) * Math.cos(o.pitch), Math.sin(o.pitch)]
        : [camera.position.x - g.origin[0], -camera.position.z - g.origin[1], camera.position.y - g.origin[2]], l = Math.hypot(eye[0], eye[1], eye[2]) || 1, ax = G.axesOf(g.angle);
      for (const k of ['x', 'y', 'z']) gizmo.axis(k, !(g.flat && k === 'z') && Math.abs(ax[k][0] * eye[0] + ax[k][1] * eye[1] + ax[k][2] * eye[2]) / l <= 0.985);
      if (!tip.hidden) {
        const v = new THREE.Vector3(g.origin[0], g.origin[2], -g.origin[1]).project(camera);
        tip.style.transform = 'translate(' + Math.round((v.x + 1) / 2 * container.clientWidth + 18) + 'px,' + Math.round((1 - v.y) / 2 * container.clientHeight + 18) + 'px)';
      }
    }
    // The ray under the pointer, in the axes of the project.
    function aim(e) {
      const r = renderer.domElement.getBoundingClientRect();
      caster.setFromCamera(new THREE.Vector2((e.clientX - r.left) / Math.max(r.width, 1) * 2 - 1, 1 - (e.clientY - r.top) / Math.max(r.height, 1) * 2), camera);
      const o = caster.ray.origin, d = caster.ray.direction;
      return { o: [o.x, -o.z, o.y], d: [d.x, -d.z, d.y] };
    }
    const inSight = (n) => { for (; n; n = n.parent) if (!n.visible) return false; return true; };
    // ---- the doors ----
    const calm = () => !!api.still || !!(root.matchMedia && root.matchMedia('(prefers-reduced-motion: reduce)').matches);
    const stand = (s) => { s.node.rotation.y = D.headingAt(s.d, s.t.angle); if (s.d.slides) { const p = D.pointAt(s.d, s.t.angle, 0); s.node.position.x = p[0]; s.node.position.z = -p[1]; } if (s.beyond) s.beyond.visible = Math.abs(s.t.angle) > 1e-3; };
    // One door of the new scene. It stands as the project says, or as it was left in this view; when something was moved in
    // its way, or out of it, it stands where it can now.
    function swinging(key, d, node, beyond) {
      const as = JSON.stringify(d.door), old = before.get(key), s = old && old.as === as ? old : { as, open: !!d.door.open, from: null, t: D.turner(0, d.slides), fresh: true };
      Object.assign(s, { d, node, beyond });
      const to = s.open ? D.openAngle(d, s.from) : 0;
      if (s.fresh || !d.usable) s.t.set(to); else if (Math.abs(to - s.t.to) > 1e-6) s.t.go(to, calm());
      s.fresh = false; swings.set(key, s); stand(s);
    }
    function swing(s, open) {
      if (!s.d.usable) return;
      s.open = open; s.from = open && state.mode === 'walk' ? [state.walk.x, state.walk.y] : null;
      s.t.go(open ? D.openAngle(s.d, s.from) : 0, calm()); stand(s); wake();
    }
    // One door the other way; without a key, all of them: open, or closed when they all are open. Returns how many swing.
    function doors(key) {
      const list = (key ? [swings.get(key)] : [...swings.values()]).filter((s) => s && s.d.usable), open = list.some((s) => !s.open);
      for (const s of list) swing(s, open);
      if (list.length && state.running && api.still) still();
      return list.length;
    }
    function under(e) {
      aim(e);
      // neither what is out of sight nor what is above the cut can be picked
      const hit = caster.intersectObjects(hits.filter(inSight), true).find((h) => h.point.y <= cut.constant + 1e-3);
      for (let n = hit ? hit.object : null; n; n = n.parent) if (n.userData && n.userData.pick) return n.userData.pick;
      return {};
    }
    // The outline of each selected piece: its own box, turned with it.
    function marked() {
      wake();
      scene.remove(marks); dispose(marks);
      marks = new THREE.Group();
      for (const it of api.getDoc().items) {
        if (!(api.isSelected && api.isSelected(it.id))) continue;
        const e = api.defOf(it.model), lo = e ? e.min : [-0.25, -0.25, 0], hi = e ? e.max : [0.25, 0.25, 0.5], pad = 0.015;
        const box = new THREE.BoxGeometry(hi[0] - lo[0] + pad * 2, Math.max(hi[2] - lo[2], 0.01) + pad * 2, hi[1] - lo[1] + pad * 2);
        const line = new THREE.LineSegments(new THREE.EdgesGeometry(box), new THREE.LineBasicMaterial({ color: 0x46e1d7, fog: false }));
        box.dispose();
        line.position.set((lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2, -(lo[1] + hi[1]) / 2);
        const holder = new THREE.Group();
        holder.add(line); holder.userData.id = it.id;
        // an arrow head on the floor, before the side taken as its front
        const way = Shapes.front ? Shapes.front(e, it.model) : null;
        if (way && lo[2] < 1) {
          const tri = new THREE.BufferGeometry(), s = way.size, y = lo[2] + 0.015;
          tri.setAttribute('position', new THREE.BufferAttribute(new Float32Array([way.x - s / 2, y, -way.y, way.x + s / 2, y, -way.y, way.x, y, -(way.y + way.up * s * 0.6)]), 3));
          holder.add(new THREE.Mesh(tri, new THREE.MeshBasicMaterial({ color: 0x46e1d7, side: THREE.DoubleSide, fog: false })));
        }
        marks.add(holder);
      }
      scene.add(marks);
      follow();
    }
    // The names: the pieces wide enough to be read, the nearest first, never one over another. Written again only when the
    // picture has moved or the home has changed.
    const TAGS = 40, SAME = 260;
    function nameTags() {
      const on = state.opts.names && state.mode === 'air' && !state.shot;
      names.hidden = !on;
      if (!on) return;
      const e = camera.matrixWorld.elements, W = container.clientWidth || 1, H = container.clientHeight || 1, doc = api.getDoc(), key = [W, H, camera.projectionMatrix.elements[0], tagTurn].concat(Array.from(e, (v) => Math.round(v * 500))).join();
      if (key === tagKey) return;
      tagKey = key;
      const eye = camera.position, rows = [], taken = [], v = new THREE.Vector3(), right = new THREE.Vector3(e[0], e[1], e[2]);
      for (const it of doc.items) {
        const d = itemNodes.has(it.id) ? api.defOf(it.model) : null;
        if (!d) continue;
        const b = P.footprint(d, it), wide = Math.max(b.hx, b.hy);
        if (wide < 0.3 || d.sub === 'rugs' || d.sub === 'paintings' || d.sub === 'curtains' || b.zmin > cut.constant) continue;
        v.set(b.x, Math.min(b.zmax, cut.constant), -b.y);
        const far = v.distanceTo(eye), end = v.clone().addScaledVector(right, wide).project(camera).x;
        v.project(camera);
        const x = (v.x + 1) / 2 * W, y = (1 - v.y) / 2 * H, room = Math.abs(end - v.x) * W;
        if (v.z > 1 || x < 10 || x > W - 10 || y < 10 || y > H - 10 || room < 34) continue;
        rows.push({ text: root.VCLSymbols ? root.VCLSymbols.short(d.name) : d.name, x, y, far });
      }
      rows.sort((a, b) => a.far - b.far);
      let n = 0;
      for (const r of rows) {
        const big = Number(root.document.documentElement && root.document.documentElement.style && root.document.documentElement.style.getPropertyValue ? root.document.documentElement.style.getPropertyValue('--ui') : 1) || 1, half = (r.text.length * 3.2 + 8) * big;
        if (n >= TAGS || taken.some((t) => Math.abs(t.x - r.x) < t.half + half && Math.abs(t.y - r.y) < 17 * big)) continue;
        if (taken.some((t) => t.text === r.text && Math.hypot(t.x - r.x, t.y - r.y) < SAME)) continue;                 // six chairs round a table: named once
        taken.push({ x: r.x, y: r.y, half, text: r.text });
        let s = tags[n];
        if (!s) { s = root.document.createElement('span'); names.appendChild(s); tags.push(s); }
        s.textContent = r.text; s.hidden = false; s.style.transform = 'translate(-50%,-50%) translate(' + Math.round(r.x) + 'px,' + Math.round(r.y) + 'px)';
        n++;
      }
      for (let i = n; i < tags.length; i++) tags[i].hidden = true;
    }
    let tagTurn = 0;
    // The name of the piece under the pointer, beside it.
    function tell(e) {
      const at = e && api.nameOf ? under(e) : {}, text = at.item === undefined ? '' : api.nameOf(at.item);
      told.hidden = !text;
      if (!text) return;
      const r = canvas.getBoundingClientRect();
      told.textContent = text;
      told.style.transform = 'translate(' + Math.round(Math.min(e.clientX - r.left + 16, r.width - 190)) + 'px,' + Math.round(Math.max(8, e.clientY - r.top - 30)) + 'px)';
    }

    // Everything that stands for an item is put where the document says it is.
    function follow() {
      wake();
      tagTurn++;
      const byId = new Map(api.getDoc().items.map((it) => [it.id, it]));
      const put = (node, it) => { node.position.set(it.x, it.z, -it.y); node.rotation.y = P.rad(it.angle || 0); };
      for (const [id, node] of itemNodes) { const it = byId.get(id); if (it) put(node, it); }
      for (const node of marks.children) { const it = byId.get(node.userData.id); if (it) put(node, it); }
      for (const [id, l] of lamps) { const it = byId.get(id); if (it) l.lamp.position.set(it.x, it.z + l.top, -it.y); }
    }

    function rebuild() {
      wake();
      scene.remove(world); dispose(world);
      world = new THREE.Group();
      itemNodes = new Map(); lamps = new Map(); hits = []; sides = []; partitions = new Map(); before = swings; swings = new Map(); around = null;
      const opts = state.opts;
      const doc = api.getDoc();
      const walk = state.mode === 'walk';
      // a room of our own (P.roomOf) takes its finish in the game: its ceiling then comes down to 2.78 m
      const room = P.roomOf(doc), heightOf = (f) => (room ? P.roomHeight(doc.finish, f.height || 2.8) : f.height || 2.8);
      const look = (api.look && api.look()) || {}, tone = (c, d) => (c ? new THREE.Color(c) : new THREE.Color(d));
      // A finished room is lit like the game lights it: the tint of its lamps, not a coloured filter (a white wall stays
      // white), and light sent back by the floor and the walls, so that nothing turns brown away from the sun.
      if (look.light) { hemi.color.set(0xffffff).lerp(new THREE.Color(look.light), 0.35); hemi.groundColor.set(0xb9aca2); hemi.intensity = walk ? 1.12 : 0.95; sun.intensity = walk ? 0.5 : 0.75; }
      else { hemi.color.set(0xd9d0ff); hemi.groundColor.set(0x2a1150); hemi.intensity = 0.85; sun.intensity = 0.9; }
      // soft: more light from everywhere, less from one side
      if (opts.soft) { hemi.intensity *= 1.45; sun.intensity *= 0.62; fill.intensity = walk ? 0.35 : 0.45; } else fill.intensity = 0;
      // the light of the sun falls on the whole home, whatever its size
      if (doc.zones.length) {
        const xs = [].concat(...doc.zones.map((z) => [z.x - z.hx - z.hy, z.x + z.hx + z.hy])), ys = [].concat(...doc.zones.map((z) => [z.y - z.hx - z.hy, z.y + z.hx + z.hy]));
        const cx = (Math.min(...xs) + Math.max(...xs)) / 2, cy = (Math.min(...ys) + Math.max(...ys)) / 2, r = Math.max(Math.max(...xs) - cx, Math.max(...ys) - cy, 4), z0 = Math.min(...doc.zones.map((z) => z.zmin));
        sun.position.set(cx + 12, z0 + 24, -cy + 9); sun.target.position.set(cx, z0, -cy); sun.target.updateMatrixWorld();
        Object.assign(sun.shadow.camera, { left: -r, right: r, top: r, bottom: -r, far: 80 }); sun.shadow.camera.updateProjectionMatrix();
      }
      const grid = new THREE.GridHelper(80, 80, 0x47306f, 0x2a1848);
      const lowest = doc.zones.length ? Math.min(...doc.zones.map((z) => z.zmin)) : 0;
      grid.position.y = lowest - 0.02;
      world.add(grid);
      // what the game puts together for this room (js/build.js): its windows and curtains, its stone piers, its lamps, its front door
      const made = room && B ? B.plan(room.w, room.d, { finish: doc.finish, walls: doc.walls, items: doc.items }) : null;
      const windows = made ? made.open : room ? P.Windows.parse(doc.finish && doc.finish.windows).list : [], faces = made ? B.faces(doc.finish, windows) : null;
      // floors and walls of each zone, one slab per storey that lies inside the zone
      for (const z of doc.zones) {
        const interior = z.kind !== 'exterior';
        const levels = doc.villa ? doc.floors.slice(0, 1) : doc.floors.filter((f) => f.z >= z.zmin - 0.5 && f.z < z.zmax);
        (levels.length ? levels : [{ z: z.zmin, height: z.zmax - z.zmin }]).forEach((f, i) => {
          const slab = new THREE.Mesh(new THREE.BoxGeometry(z.hx * 2, 0.06, z.hy * 2),
            new THREE.MeshStandardMaterial({ color: interior ? tone(look.floor, 0x3a2760) : 0x1f4a3a, roughness: 0.95, transparent: !walk && i > 0, opacity: !walk && i > 0 ? 0.55 : 1 }));
          slab.position.set(z.x, f.z - 0.03, -z.y);
          slab.rotation.y = P.rad(z.angle || 0);
          slab.receiveShadow = true;
          world.add(slab);
          if (!interior || look.open) return;                          // a parking in the open air has no walls
          const h = Math.min(heightOf(f), z.zmax - f.z);
          const solid = walk || opts.walls !== 'all';                // 'all': every wall stands, seen through
          const wallMat = new THREE.MeshStandardMaterial({ color: tone(look.walls, 0xcfd4e6), roughness: 0.95, transparent: !solid, opacity: solid ? 1 : (look.walls ? 0.3 : 0.16), side: THREE.DoubleSide, depthWrite: solid });
          const holder = new THREE.Group();
          holder.position.set(z.x, f.z, -z.y);
          holder.rotation.y = P.rad(z.angle || 0);
          for (const [w, px, pz, turn, side] of [[z.hx * 2, 0, -z.hy, 0, 'b'], [z.hx * 2, 0, z.hy, 0, 'f'], [z.hy * 2, -z.hx, 0, 1, 'l'], [z.hy * 2, z.hx, 0, 1, 'r']]) {
            const holes = i === 0 ? windows.filter((q) => q.wall === side) : [];
            // a wall with openings is painted, whatever covers the others; the stone of a home may be on its back wall only
            const face = i === 0 && faces ? faces[side] : null, shade = B && B.tone(face), mat = shade ? wallMat.clone() : wallMat;
            if (shade) mat.color.set(shade);
            const extra = i === 0 && made ? built3d(made.list.filter((p) => p.side === side), z, h) : { nodes: [], real: new Set() }, inside = -Math.sign(turn ? px : pz);
            const wall = holes.length ? pierced(w, h, mat, holes, turn ? z.y : z.x, inside, extra.real) : new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat);
            wall.userData.face = side; wall.userData.of = face ? face.slab || face.paint : '';
            wall.position.set(px, h / 2, pz);
            if (turn) wall.rotation.y = Math.PI / 2;
            wall.traverse((o) => { if (o.isMesh && o.material === mat) o.receiveShadow = solid; });
            const whole = new THREE.Group();
            whole.add(wall, ...extra.nodes); holder.add(whole);
            for (const q of extra.piers || []) whole.add(pier(q, side, room, z, h, px, pz, turn, inside));
            const lift = i === 0 && P.roomOf(doc) ? P.Lift.parse(doc.lift) : null;
            if (lift && lift.wall === side) whole.add(liftDoor(lift.at - (turn ? z.y : z.x), px, pz, turn, inside));
            if (side === 'f' && i === 0 && made) for (const n of entrance(made.list, z)) whole.add(n);
            if (walk || opts.walls === 'all') continue;
            // its foot stays when the wall is taken away: one still sees where the home ends
            const foot = new THREE.Mesh(new THREE.BoxGeometry(w + 0.06, 0.07, 0.03), new THREE.MeshStandardMaterial({ color: shade || tone(look.walls, 0xcfd4e6), roughness: 0.95 }));
            foot.position.set(px + Math.sign(px) * 0.015, 0.035, pz + Math.sign(pz) * 0.015); foot.rotation.y = wall.rotation.y;
            holder.add(foot);
            const a = P.rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a), out = [Math.sign(px) * c + Math.sign(pz) * s, Math.sign(px) * s - Math.sign(pz) * c];
            sides.push({ node: whole, p: [z.x + px * c + pz * s, z.y + px * s - pz * c], out });
          }
          // from above, the view looks through the ceiling unless it is asked for
          if (walk ? opts.roof : opts.ceiling) {
            const top = new THREE.Mesh(new THREE.PlaneGeometry(z.hx * 2, z.hy * 2), new THREE.MeshStandardMaterial({ color: tone(look.ceiling, 0xbdb7d0), roughness: 1, emissive: tone(look.ceiling, 0xbdb7d0), emissiveIntensity: 0.45, side: walk ? THREE.FrontSide : THREE.DoubleSide }));   // no lamp of the view shines upwards
            top.rotation.x = Math.PI / 2; top.position.y = h;
            holder.add(top);
          }
          world.add(holder);
        });
      }
      // the game's own objects seen in the home: their real shape when it was built, else a plain grey block
      for (const n of (doc.natives || [])) {
        const real = Meshes && n.name ? Meshes.build(THREE, n.name, 0xb6a8cc) : null;
        if (real) {
          real.position.set(n.x, n.z, -n.y);
          real.rotation.y = P.rad(n.angle || 0);
          world.add(real);
          continue;
        }
        const b = n.box || [-0.25, -0.25, 0, 0.25, 0.25, 0.8];
        const w = Math.max(b[3] - b[0], 0.06), d = Math.max(b[4] - b[1], 0.06), h = Math.max(b[5] - b[2], 0.06);
        const block = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), new THREE.MeshStandardMaterial({ color: 0xb6a8cc, roughness: 0.9, transparent: true, opacity: 0.7 }));
        block.position.set((b[0] + b[3]) / 2, (b[2] + b[5]) / 2, -(b[1] + b[4]) / 2);
        const holder = new THREE.Group();
        holder.position.set(n.x, n.z, -n.y);
        holder.rotation.y = P.rad(n.angle || 0);
        holder.add(block);
        world.add(holder);
      }
      // the player's partitions: every panel at its place, with its real shape when it was built
      for (const w of (doc.walls || [])) {
        const picked = api.isWallSelected && api.isWallSelected(w.id);
        const built = P.wallBuilt(w, room), paint = picked ? 0x46e1d7 : new THREE.Color((api.wallColour && api.wallColour(built.style)) || 0xd9d4c7);
        leaves(w, built, picked);
        if (built.finished) {
          const f = doc.floors.find((q) => (w.z || 0) >= q.z - 0.3 && (w.z || 0) < q.z + (q.height || 2.8) - 0.3);
          const g = finishedWall(w, built, room, paint, f ? f.z + heightOf(f) : (w.z || 0) + 2.8);
          g.userData.pick = { wall: w.id }; hits.push(g); standing(w, g, picked);
          world.add(g);
          continue;
        }
        for (const pn of P.wallPanels(w, room)) {
          let g = Meshes ? Meshes.build(THREE, pn.model, paint) : null;
          if (!g) {
            g = new THREE.Group();
            const box = new THREE.Mesh(new THREE.BoxGeometry(pn.length, P.WALL.HEIGHT, P.WALL.THICK),
              new THREE.MeshStandardMaterial({ color: paint, roughness: 0.9 }));
            box.position.y = P.WALL.HEIGHT / 2;
            box.castShadow = true; box.receiveShadow = true;
            g.add(box);
          }
          g.position.set(pn.x, pn.z, -pn.y);
          g.rotation.y = P.rad(pn.angle);
          g.userData.pick = { wall: w.id }; hits.push(g); standing(w, g, picked);
          world.add(g);
        }
        if (!walk && opts.walls !== 'all') {
          const L = P.wallLength(w) || 1;
          for (const [a, b] of built.runs) {
            const foot = new THREE.Mesh(new THREE.BoxGeometry(b - a, 0.07, built.thick), new THREE.MeshStandardMaterial({ color: paint, roughness: 0.9 })), k = (a + b) / 2 / L;
            foot.position.set(w.x1 + (w.x2 - w.x1) * k, (w.z || 0) + 0.036, -(w.y1 + (w.y2 - w.y1) * k)); foot.rotation.y = Math.atan2(w.y2 - w.y1, w.x2 - w.x1);
            foot.userData.pick = { wall: w.id }; hits.push(foot); world.add(foot);
          }
        }
      }
      // the ceiling lights first: they keep half of the lights at most when pieces of furniture are lit too
      const lit = doc.items.filter((it) => it.flags & P.FLAG.LIGHT && !(api.isHidden && api.isHidden(it.id))).length;
      let lights = made && opts.lamps ? ceilingLights(made.list.filter((p) => p.lamp), (doc.floors[0] || { z: 0 }).z, made.height, Math.max(LIGHTS - lit, LIGHTS / 2)) : 0;
      // what a parking adds (js/garage-view.js): its spaces and cars, pillars, gate, lift, stations and lamps
      const more = api.extra ? api.extra(THREE) : null;
      begin = more ? more.from : null;                       // where a walk starts in a parking
      if (more) { world.add(more.group); hits.push(...more.hits); sides.push(...more.sides); lights += more.lights; }
      // furniture
      for (const it of doc.items) {
        if (api.isHidden && api.isHidden(it.id)) continue;
        const entry = api.defOf(it.model);
        const lit = (it.flags & P.FLAG.LIGHT) !== 0;
        const rgb = lit ? P.LIGHT_COLOURS[(it.flags & P.FLAG.COLOUR_MASK) >> P.FLAG.COLOUR_SHIFT].rgb : null;
        const seen = (window.VCL_COLOURS || {})[it.model];        // its own colour when it was seen in the game
        const known = /^#[0-9a-f]{6}$/.test(seen), tint = known ? parseInt(seen.slice(1), 16) : Shapes.PALETTE[entry ? entry.cat : 'other'] || Shapes.PALETTE.other;
        const g = (Meshes && Meshes.build(THREE, it.model, tint)) || Shapes.build(THREE, entry, rgb, { model: it.model, tint: known ? seen : null });
        g.position.set(it.x, it.z, -it.y);
        g.rotation.y = P.rad(it.angle || 0);
        g.userData.pick = { item: it.id }; hits.push(g); itemNodes.set(it.id, g);
        world.add(g);
        if (lit && lights < LIGHTS) {
          lights++;
          const top = entry ? entry.max[2] : 0.5;
          const strong = (it.flags & P.FLAG.STRONG) !== 0;
          const lamp = new THREE.PointLight(new THREE.Color(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255), strong ? 1.6 : 0.9, strong ? 12 : 7, 1.6);
          lamp.position.set(it.x, it.z + top * 0.9, -it.y);
          lamps.set(it.id, { lamp, top: top * 0.9 });
          world.add(lamp);
        }
      }
      const here = api.currentFloor() || { z: 0 };
      stops = E ? E.solids(Object.assign({}, doc, { items: doc.items.filter((it) => !(api.isHidden && api.isHidden(it.id))) }), api.defOf, here.z) : [];
      if (more) stops = stops.concat(more.stops);
      if (opts.solids) obstacles(doc, here);
      // one plane cuts everything that belongs to the home
      const seen = new Set();
      world.traverse((o) => { for (const m of o.material ? [].concat(o.material) : []) if (!seen.has(m)) { seen.add(m); m.clippingPlanes = (m.clippingPlanes || []).concat(cut); } });
      setCut();
      scene.add(world);
      marked();
    }
    // What the game adds on one outer wall: the pieces whose shape was read here stand as they are (real: 'window' or
    // 'curtain' of an opening that needs no drawing any more), and the stone piers, once each.
    const keyOf = (kind, q) => kind + ' ' + q.wall + q.at;
    function built3d(list, z, h) {
      const nodes = [], real = new Set(), missing = new Set(), piers = [];
      for (const p of list) {
        if (p.from !== undefined) { if (!piers.some((q) => q.from === p.from)) piers.push(p); continue; }
        if (p.run) { nodes.push(board(p, z)); continue; }
        if (p.kind !== 'window' && p.kind !== 'curtain') continue;
        const key = keyOf(p.kind, p.entry), g = Meshes ? Meshes.build(THREE, p.m, p.kind === 'curtain' ? 0xe9dfd0 : 0xf4f2ee) : null;
        if (!g) { missing.add(key); continue; }
        g.position.set(p.x - z.x, p.z, -(p.y - z.y)); g.rotation.y = P.rad(p.yaw); g.userData.built = p.kind; g.userData.key = key; nodes.push(g);
      }
      // half an opening is worse than a drawn one: every piece of it must be there
      return { nodes: nodes.filter((g) => { if (missing.has(g.userData.key)) return false; real.add(g.userData.key); return true; }), real, piers };
    }
    // A board of the trim, only where it shows (in the game its end may go through a hidden corner).
    function board(p, z) {
      const a = P.rad(p.yaw - 90), c = (p.run[0] + p.run[1]) / 2 - p.at, m = new THREE.Mesh(new THREE.BoxGeometry(p.run[1] - p.run[0], 0.119, 0.028), new THREE.MeshStandardMaterial({ color: ((api.look && api.look()) || {}).trim || 0xa98458, roughness: 0.8 }));
      m.position.set(p.x + Math.cos(a) * c + Math.sin(a) * 0.014 - z.x, p.z + 0.0595, -(p.y + Math.sin(a) * c - Math.cos(a) * 0.014 - z.y)); m.rotation.y = a; m.receiveShadow = true; m.userData.trim = p.side;
      return m;
    }
    // A pier too narrow for paint: a slab of pale stone, only where it shows.
    function pier(p, side, room, z, h, px, pz, turn, inside) {
      const s = (p.from + p.to) / 2, at = side === 'f' ? s - room.w / 2 - z.x : side === 'b' ? room.w / 2 - s - z.x : (side === 'r' ? s : room.d - s) - z.y;
      const m = new THREE.Mesh(new THREE.BoxGeometry(p.to - p.from, h, 0.02), new THREE.MeshStandardMaterial({ color: (B.tone({ slab: 'travertine' })) || 0xd8cdba, roughness: 0.6 }));
      if (turn) { m.rotation.y = Math.PI / 2; m.position.set(px + inside * 0.012, h / 2, -at); } else m.position.set(at, h / 2, pz + inside * 0.012);
      m.receiveShadow = true; m.userData.pier = side;
      return m;
    }
    // The doorway of a private lift: a frame, two shut leaves and the light over them, on the side of the room.
    function liftDoor(at, px, pz, turn, inside) {
      const g = new THREE.Group(), steel = (c) => new THREE.MeshStandardMaterial({ color: c, roughness: 0.35, metalness: 0.6 });
      for (const [x, y, w, h, d, c] of [[-0.52, 1.05, 1.02, 2.1, 0.04, 0xb9bec9], [0.52, 1.05, 1.02, 2.1, 0.04, 0xb9bec9], [-1.09, 1.12, 0.12, 2.24, 0.1, 0x6d7280], [1.09, 1.12, 0.12, 2.24, 0.1, 0x6d7280], [0, 2.17, 2.3, 0.14, 0.1, 0x6d7280], [0, 2.17, 0.3, 0.06, 0.12, 0xffc04d]]) {
        const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), steel(c)); m.position.set(x, y, 0); g.add(m);
      }
      if (turn) { g.rotation.y = Math.PI / 2; g.position.set(px + inside * 0.06, 0, -at); } else g.position.set(at, 0, pz + inside * 0.06);
      g.userData.lift = true;
      return g;
    }
    // The front door of the home, in the middle of the front wall: the game puts it there in a finished room.
    function entrance(list, z) {
      const nodes = list.filter((p) => p.kind === 'door').map((p, i) => {
        let g = Meshes ? Meshes.build(THREE, p.m, 0xefebe4) : null;
        if (!g) {
          g = new THREE.Group();
          const add = (x, y, w, h, d) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), new THREE.MeshStandardMaterial({ color: i ? 0xd9d2c6 : 0xefebe4, roughness: 0.7 })); m.position.set(x, y, 0); g.add(m); };
          if (i === 0) add(0.55, 1.1, 1.1, 2.2, 0.05); else { add(-0.59, 1.12, 0.08, 2.24, 0.09); add(0.59, 1.12, 0.08, 2.24, 0.09); add(0, 2.24, 1.26, 0.08, 0.09); }
        }
        g.position.set(p.x - z.x, p.z, -(p.y - z.y)); g.rotation.y = P.rad(p.yaw); g.userData.front = i ? 'frame' : 'leaf';
        return g;
      });
      const d = D && nodes.length ? D.front(api.getDoc(), api.defOf) : null;
      if (d) {
        // what is behind it is not part of the home: a dark sheet, seen when the leaf turns
        const beyond = new THREE.Mesh(new THREE.PlaneGeometry(d.m.w, d.m.h), new THREE.MeshBasicMaterial({ color: 0x0d0718, side: THREE.DoubleSide }));
        beyond.position.set(-z.x, 0.012 + d.m.h / 2, z.y - 0.012); beyond.userData.beyond = true; nodes.push(beyond);
        nodes[0].userData.pick = { swing: 'front' }; hits.push(nodes[0]); swinging('front', d, nodes[0], beyond);
      }
      return nodes;
    }
    // The lamps of the ceiling: their real shape when it was read, else a plain one of their height. The ones to look at
    // shine first, up to `most`; the others only glow. Returns how many shine.
    function ceilingLights(list, floor, height, most) {
      const rank = { main: 0, room: 1, small: 2, plain: 3, spot: 4 }, power = { main: 1.5, room: 1.2, small: 0.8, plain: 0.8, spot: 0.6 };
      let on = 0;
      for (const p of list.slice().sort((a, b) => rank[a.lamp.part] - rank[b.lamp.part])) {
        const s = p.lamp, rgb = s.glow ? s.glow.slice(1) : [240, 246, 255], colour = new THREE.Color(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255), low = p.z - s.lamp.lift, dark = !!s.glow && !(s.glow[0] > 0);      // a light that is off hangs there all the same
        let g = Meshes ? Meshes.build(THREE, p.m, 0xd8d0c4) : null;
        if (!g) {
          g = new THREE.Group();
          const flat = height - low < 0.2, add = (geo, y) => { const m = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color: 0xf4efe6, roughness: 0.6 })); m.position.y = y; g.add(m); };
          if (s.part === 'plain') add(new THREE.BoxGeometry(0.6, 0.04, 0.6), 0.02);
          else if (flat) add(new THREE.CylinderGeometry(s.part === 'spot' ? 0.07 : 0.16, s.part === 'spot' ? 0.07 : 0.13, 0.05, 20), height - p.z - 0.025);
          else { const r = Math.min(0.2, (height - low) / 2.5); add(new THREE.SphereGeometry(r, 18, 12), r - s.lamp.lift); add(new THREE.CylinderGeometry(0.012, 0.012, height - low - 2 * r, 8), (height - p.z + 2 * r - s.lamp.lift) / 2); }
        }
        g.traverse((o) => { if (o.isMesh) { o.castShadow = false; if (o.material.emissive) { o.material.emissive.copy(colour); o.material.emissiveIntensity = dark ? 0 : 0.55; } } });
        g.position.set(p.x, floor + p.z, -p.y); g.userData.ceilingLamp = s.part;
        world.add(g);
        if (dark || on >= most) continue;
        on++;
        const light = new THREE.PointLight(colour, power[s.part], s.part === 'spot' ? 5 : 8, 1.6);
        light.position.set(p.x, floor + low - 0.12, -p.y); light.userData.of = s.part; world.add(light);
      }
      return on;
    }
    // An outer wall with its windows, in place of one whole sheet of w x h around its middle: what is left of the wall, bluish
    // glass and white frames. holes: entries of P.Windows; mid: the middle of the wall in the home; inside: 1 or -1, the
    // side of the sheet the room is on (for what dresses the window). real: what already stands with its real shape (built3d).
    function pierced(w, h, wallMat, holes, mid, inside, real) {
      const g = new THREE.Group(), K = P.Windows.KINDS, glass = new THREE.MeshStandardMaterial({ color: 0x9fdcff, transparent: true, opacity: 0.26, roughness: 0.1, metalness: 0.1, side: THREE.DoubleSide, depthWrite: false });
      const frame = new THREE.MeshStandardMaterial({ color: 0xf4f2ee, roughness: 0.6 }), cloth = new THREE.MeshStandardMaterial({ color: 0xe9dfd0, roughness: 0.95, side: THREE.DoubleSide }), bamboo = new THREE.MeshStandardMaterial({ color: 0xb98d58, roughness: 0.9, side: THREE.DoubleSide });
      const sheet = (x0, x1, y0, y1, m, name) => { if (x1 - x0 < 0.005 || y1 - y0 < 0.005) return null; const p = new THREE.Mesh(new THREE.PlaneGeometry(x1 - x0, y1 - y0), m); p.position.set((x0 + x1) / 2, (y0 + y1) / 2 - h / 2, 0); if (name) p.userData[name] = true; g.add(p); return p; };
      const bar = (x, y, bw, bh) => { const b = new THREE.Mesh(new THREE.BoxGeometry(bw, bh, 0.06), frame); b.position.set(x, y - h / 2, 0); g.add(b); };
      let from = -w / 2;
      for (const q of holes.slice().sort((a, b) => a.at - b.at)) {
        const k = K[q.kind], a = Math.max(from, q.at - mid - k.width / 2), b = Math.min(w / 2, q.at - mid + k.width / 2), top = Math.min(h, k.head || h), low = k.sill;
        if (b <= a) continue;
        sheet(from, a, 0, h, wallMat); sheet(a, b, 0, low, wallMat); sheet(a, b, top, h, wallMat);
        from = b;
        if (!real.has(keyOf('window', q))) {
        sheet(a, b, low, top, glass, 'glass');
        const cols = q.kind === 'w' ? 4 : q.kind === 'b' ? 4 : Math.round(k.width / 3), rows = q.kind === 'w' ? 3 : 1, t = q.kind === 'w' ? 0.035 : 0.05;
        for (let c = 0; c <= cols; c++) bar(a + (b - a) * c / cols, (low + top) / 2, c === 0 || c === cols ? 0.06 : t, top - low);
        for (let r = 0; r <= rows; r++) bar((a + b) / 2, low + (top - low) * r / rows, b - a, r === 0 || r === rows ? 0.06 : t);
        }
        if (real.has(keyOf('curtain', q))) continue;
        const dress = [];
        if (q.dress === 'c') dress.push(sheet(a - 0.1, a + 0.3, 0.02, h - 0.1, cloth, 'dress'), sheet(b - 0.3, b + 0.1, 0.02, h - 0.1, cloth, 'dress'));
        if (q.dress === 'v') for (let c = 0; c < 12; c++) dress.push(sheet(a + (b - a) * (c + 0.15) / 12, a + (b - a) * (c + 0.6) / 12, low, top, cloth, 'dress'));
        if (q.dress === 'r') dress.push(sheet(a, b, top - (top - low) * 0.45, top + 0.05, bamboo, 'dress'));
        for (const d of dress) if (d) d.position.z = 0.09 * inside;
      }
      sheet(from, w / 2, 0, h, wallMat);
      return g;
    }
    // What the game puts round a leaf so that no hole stays there: its frame, and the pieces above it and beside it.
    function closing(w, at, built, shown) {
      const LOOKS = [[/marble/, 0xd8cdba], [/wood/, 0x3b2f29], [/stonepanel/, 0x4a4a4c], [/slats|drywall/, 0xecebe6]], add = (box, x, y, z, a, pitch, roll, colour, clear) => {
        const holder = new THREE.Group(), [lo, hi] = box, mesh = new THREE.Mesh(new THREE.BoxGeometry(hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1]), new THREE.MeshStandardMaterial({ color: colour, roughness: 0.8, transparent: !!clear, opacity: clear ? 0.35 : 1 }));
        // the model's own axes: x, y (deep), z (up); tipped about x, rolled about y, then turned
        mesh.position.set((lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2, -(lo[1] + hi[1]) / 2); mesh.castShadow = mesh.receiveShadow = true; holder.add(mesh);
        holder.position.set(x, z, -y); holder.rotation.set(P.rad(pitch), a, -P.rad(roll), 'YXZ');
        holder.userData.closes = true; world.add(holder); standing(w, holder, shown);
      };
      if (at.frame) for (const box of [[[-0.61, -0.033, 0], [-0.55, 0.033, 2.261]], [[0.55, -0.033, 0], [0.61, 0.033, 2.261]], [[-0.55, -0.033, 2.202], [0.55, 0.033, 2.261]]]) add(box, at.middle[0], at.middle[1], w.z || 0, at.along, 0, 0, /_02a$/.test(at.frame) ? 0xc79a62 : 0xefebe4);
      const K = P.CLOSING, boxes = new Map([...Object.values(K.LINTELS).map((q) => q.slab), K.SHEET].map((q) => [q.model, [q.lo, q.hi]]).concat(K.TRANSOMS.map((q) => [q.model, [[-q.w / 2, -0.05, 0], [q.w / 2, 0.05, q.h]]])));
      for (const t of P.Doors.trim(w, at, P.roomOf(api.getDoc()), api.getDoc().walls)) add(boxes.get(t.model), t.x, t.y, t.z, t.angle, t.pitch, t.roll, (LOOKS.find(([re]) => re.test(t.model)) || [0, 0xbfd8de])[1], /glass/.test(t.model));
    }
    // The leaf of an inner door: a plain slab with its real size and its handle on both sides. It stands as it does when
    // the home is built until it is swung. One the game leaves out is a faint shape that does not swing.
    function leaves(w, built, shown) {
      (w.openings || []).forEach((o, i) => {
        const at = o.door && built.openings[i] ? P.Doors.place(w, built.openings[i], o.door) : null;
        if (!at || at.code) return;
        const d = D ? D.measure(api.getDoc(), w, i, api.defOf, around || (around = D.wallBoxes(api.getDoc()))) : null, gone = !!d && !d.usable, key = w.id + '/' + i;
        const see = gone ? 0.22 : at.m.id === 'glass' ? 0.4 : 1, leaf = new THREE.Mesh(new THREE.BoxGeometry(at.m.w, at.m.h, at.m.half * 2 || 0.05), new THREE.MeshStandardMaterial({ color: ({ oak: 0xc79a62, dark: 0x4a3226, dark_tall: 0x4a3226, dark_narrow: 0x4a3226, dark_medium: 0x4a3226, slide: 0x4a3226, glass: 0x9fdcff })[at.m.id] || 0xefebe4, roughness: 0.7, transparent: see < 1, opacity: see })), turn = new THREE.Group();
        leaf.position.set(at.m.w / 2, at.m.h / 2, 0); leaf.castShadow = !gone; turn.add(leaf);
        if (d && !gone) for (const side of [-1, 1]) { const h = new THREE.Mesh(new THREE.BoxGeometry(0.13, 0.02, 0.02), new THREE.MeshStandardMaterial({ color: 0xb9b2a6, roughness: 0.35, metalness: 0.6 })); if (at.slides) { h.scale.set(0.15, 12, 0.5); h.position.set(D.HANDLE.edge, D.HANDLE.up, side * (at.m.half + 0.005)); } else h.position.set(at.m.w - D.HANDLE.edge - 0.05, D.HANDLE.up, side * (at.m.half + 0.04)); turn.add(h); }
        turn.position.set(at.hinge[0], (w.z || 0) + 0.012, -at.hinge[1]); turn.rotation.y = o.door.open ? at.opened[0] : at.closed;
        if (at.slides && o.door.open) { const p = [at.hinge[0] + Math.cos(at.closed) * at.wide, at.hinge[1] + Math.sin(at.closed) * at.wide]; turn.position.x = p[0]; turn.position.z = -p[1]; }
        closing(w, at, built, shown);
        turn.userData.door = at.m.id; turn.userData.left = gone; turn.userData.pick = { wall: w.id, door: i, swing: key };
        if (d) swinging(key, d, turn);
        hits.push(turn); world.add(turn); standing(w, turn, shown);
      });
    }
    // The pieces of a partition are known together, to be taken away together.
    function standing(w, node, picked) { const e = partitions.get(w.id) || { nodes: [], picked }; e.nodes.push(node); partitions.set(w.id, e); }
    function setCut() { const f = api.currentFloor(), on = state.mode === 'air' && state.opts.cut > 0; cut.constant = on ? (f ? f.z : 0) + state.opts.cut : 1e6; }
    // The walls and the partitions that stand between the eye and the room, now.
    function hideWalls() {
      if (state.mode !== 'air' || state.opts.walls === 'all') return;
      const none = state.opts.walls === 'none', o = state.orbit, cp = Math.cos(o.pitch);
      // without perspective the eye is as far as one likes in the same direction
      const far = camera === flat ? 500 : o.dist, eye = state.shot ? state.shot.eye : [o.tx + Math.cos(o.yaw) * cp * far, o.ty + Math.sin(o.yaw) * cp * far, o.tz + Math.sin(o.pitch) * far];
      for (const s of sides) reveal(s.node, !none && !E.seenFromOutside(eye, s.p, s.out));
      const gone = none ? null : E.between(eye, state.shot ? state.shot.look : [o.tx, o.ty, o.tz], api.getDoc().walls);
      for (const [id, e] of partitions) for (const n of e.nodes) reveal(n, !!e.picked || (!none && !gone.has(id)));
      hideHung(gone);
    }
    // What hangs on a wall goes with it: a picture alone in the air, seen from behind, tells nothing. What is selected stays.
    const HUNG = /^(paintings|mirrors|frames|clocks|curtains|wall_lights|televisions)$/, ON = 0.22;
    function hideHung(gone) {
      const doc = api.getDoc(), walls = gone ? doc.walls.filter((w) => gone.has(w.id)) : [];             // null: every wall is taken away, the pieces stay
      for (const it of doc.items) {
        const node = itemNodes.get(it.id), e = node && api.defOf(it.model);
        if (!e || !HUNG.test(e.sub) || Math.min(e.max[0] - e.min[0], e.max[1] - e.min[1]) > 0.3) continue;
        const b = P.footprint(e, it), off = gone && sides.some((s) => !s.node.visible && Math.abs((b.x - s.p[0]) * s.out[0] + (b.y - s.p[1]) * s.out[1]) < ON)
          || walls.some((w) => { const L = P.wallLength(w) || 1, ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, k = (b.x - w.x1) * ux + (b.y - w.y1) * uy; return k > 0 && k < L && Math.abs((b.y - w.y1) * ux - (b.x - w.x1) * uy) < ON; });
        reveal(node, !off || !!(api.isSelected && api.isSelected(it.id)));
      }
    }
    // What stops a person who walks (orange plates on the floor, computed here and not by the game), the pieces outside
    // the home (red) and those that go into each other (yellow), and the places nobody can reach (red dots).
    function obstacles(doc, floor) {
      const plate = (w, d, colour, opacity) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, d), new THREE.MeshBasicMaterial({ color: colour, transparent: true, opacity, depthWrite: false, side: THREE.DoubleSide })); m.rotation.x = -Math.PI / 2; return m; };
      for (const s of stops) {
        const g = new THREE.Group(), p = plate(s.hx * 2 + 0.06, s.hy * 2 + 0.06, 0xff9646, 0.5);
        g.add(p); g.position.set(s.x, floor.z + 0.012, -s.y); g.rotation.y = s.a; g.userData.solid = s.item || s.wall; world.add(g);
      }
      const bad = (api.audit && api.audit()) || {};
      for (const it of doc.items) {
        const colour = bad.outside && bad.outside.has(it.id) ? 0xff5470 : bad.overlapping && bad.overlapping.has(it.id) ? 0xffc04d : null;
        if (colour === null || !itemNodes.has(it.id)) continue;
        const b = P.footprint(api.defOf(it.model), it), box = new THREE.BoxGeometry(b.hx * 2 + 0.02, Math.max(b.zmax - b.zmin, 0.02) + 0.02, b.hy * 2 + 0.02);
        const line = new THREE.LineSegments(new THREE.EdgesGeometry(box), new THREE.LineBasicMaterial({ color: colour }));
        box.dispose(); line.position.set(b.x, (b.zmin + b.zmax) / 2, -b.y); line.rotation.y = b.a; line.userData.bad = it.id; world.add(line);
      }
      let way = null;
      try { way = P.walk(doc, floor, api.defOf); } catch (e) { /* no answer: nothing to show */ }
      for (const i of (way ? way.islands.concat(way.blocked || []) : [])) if (Number.isFinite(i.x) && Number.isFinite(i.y)) { const d = new THREE.Mesh(new THREE.CircleGeometry(0.22, 24), new THREE.MeshBasicMaterial({ color: 0xff5470, transparent: true, opacity: 0.85 })); d.rotation.x = -Math.PI / 2; d.position.set(i.x, floor.z + 0.02, -i.y); world.add(d); }
    }

    // A finished partition: each piece where the game puts it, with its real shape when it was built, else as its box
    // (a painted piece: its plain stretch, its lintel and its short stretch, so the doorway is there). Nothing is drawn
    // above `top`, the ceiling: these pieces go through it. A cap closes the cut, seen from above.
    function finishedWall(w, built, room, paint, top) {
      const out = new THREE.Group(), K = P.FINISHED.PAINT, glass = built.style === 'l';
      const cut = [new THREE.Plane(new THREE.Vector3(0, -1, 0), top)];
      if (built.style === 'h') {
        // what a painted piece has too much at an end is inside an outer wall: not drawn outside the home
        const L = P.wallLength(w), u = new THREE.Vector3((w.x2 - w.x1) / L, 0, -(w.y2 - w.y1) / L);
        cut.push(new THREE.Plane().setFromNormalAndCoplanarPoint(u, new THREE.Vector3(w.x1, 0, -w.y1)), new THREE.Plane().setFromNormalAndCoplanarPoint(u.clone().negate(), new THREE.Vector3(w.x2, 0, -w.y2)));
      }
      const skin = (extra) => new THREE.MeshStandardMaterial(Object.assign({ color: paint, roughness: glass ? 0.15 : 0.85, transparent: glass, opacity: glass ? 0.35 : 1, depthWrite: !glass, side: THREE.DoubleSide, clippingPlanes: cut }, extra));
      // a box in the model's own axes: x0..x1, y0..y1, z0..z1
      const box = (g, x0, x1, y0, y1, z0, z1, m) => {
        if (x1 - x0 < 1e-3 || z1 - z0 < 1e-3) return;
        const b = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, z1 - z0, y1 - y0), m);
        b.position.set((x0 + x1) / 2, (z0 + z1) / 2, -(y0 + y1) / 2);
        b.castShadow = !glass; b.receiveShadow = true;
        g.add(b);
      };
      for (const pn of P.wallPanels(w, room)) {
        const frame = !pn.box;
        let g = Meshes ? Meshes.build(THREE, pn.model, frame ? 0x2b2826 : paint) : null;
        if (g) g.traverse((o) => { if (o.material) { o.material.dispose(); o.material = frame ? skin({ color: 0x2b2826, transparent: false, opacity: 1, depthWrite: true }) : skin(); } });
        else {
          g = new THREE.Group();
          const m = frame ? skin({ color: 0x2b2826, transparent: false, opacity: 1, depthWrite: true }) : skin();
          if (frame) {
            // the two posts of the dark frame (its real width: 1.23 or 1.74 m)
            const half = /_03a$/.test(pn.model) ? 0.871 : 0.617;
            for (const s of [-1, 1]) box(g, s < 0 ? -half : half - 0.05, s < 0 ? -half + 0.05 : half, -0.12, 0.04, 0, 3, m);
          } else if (built.style === 'h') {
            box(g, K.from, K.plain, -K.half, K.half, K.low, K.top, m); box(g, K.plain, K.open, -K.half, K.half, K.head, K.top, m); box(g, K.open, K.over, -K.half, K.half, K.low, K.top, m);
          } else box(g, pn.box.lo[0], pn.box.hi[0], pn.box.lo[1], pn.box.hi[1], pn.box.lo[2], pn.box.hi[2], m);
        }
        g.position.set(pn.x, pn.z, -pn.y);
        g.rotation.y = P.rad(pn.angle);
        out.add(g);
      }
      if (state.mode !== 'walk' && !glass && top <= (w.z || 0) + built.height) {
        const L = P.wallLength(w), cap = new THREE.Group();
        for (const [a, b] of (built.style === 'h' ? [[0, L]] : built.runs)) box(cap, a, b, -built.thick / 2, built.thick / 2, top - 0.006, top - 0.001, skin({ clippingPlanes: null }));
        cap.position.set(w.x1, 0, -w.y1);
        cap.rotation.y = Math.atan2(w.y2 - w.y1, w.x2 - w.x1);
        out.add(cap);
      }
      return out;
    }

    function frame() {
      const doc = api.getDoc();
      const zs = doc.zones.filter((z) => z.kind !== 'exterior');
      const z = zs[0] || doc.zones[0];
      const f = api.currentFloor();
      if (z) {
        const o = state.orbit;
        o.tx = z.x; o.ty = z.y; o.tz = f ? f.z : z.zmin;
        // far enough for the whole home to be in view, whatever the shape of the window
        o.dist = Math.max(z.hx, z.hy) * 2 / Math.min(1, wide.aspect || 1) + 4;
        state.goal = null;
        state.walk.x = z.x; state.walk.y = z.y; state.walk.z = f ? f.z : z.zmin;
        // look down the long side of the room, slightly towards the floor: facing the near wall shows one flat colour
        state.walk.yaw = P.rad((z.angle || 0) + (z.hx >= z.hy ? 0 : 90)); state.walk.pitch = -0.12;
        // the walk begins just inside the entrance, looking where the view goes the furthest (at its middle when the entrance is elsewhere)
        const e = doc.entry || [0, 0], away = Math.hypot(z.x - e[0], z.y - e[1]), k = Math.min(0.8, away) / (away || 1), x = e[0] + (z.x - e[0]) * k, y = e[1] + (z.y - e[1]) * k;
        if (away > 1 && allowed(x, y, state.walk.z)) Object.assign(state.walk, { x, y, yaw: clearest(x, y, state.walk.z, Math.atan2(z.y - e[1], z.x - e[0])) });
        if (begin && allowed(begin.x, begin.y, state.walk.z)) Object.assign(state.walk, { x: begin.x, y: begin.y, yaw: P.rad(begin.yaw + 90) }, begin.z === undefined ? null : { z: begin.z, eye: begin.z });
        free();
      }
    }

    // The walk never begins inside a piece of furniture: the nearest free place is taken.
    function free() {
      const w = state.walk;
      if (!E || !E.depthIn(stops, w.x, w.y, BODY)) return;
      for (let r = 0.2; r < 4; r += 0.2) for (let i = 0; i < 16; i++) {
        const x = w.x + Math.cos(i * Math.PI / 8) * r, y = w.y + Math.sin(i * Math.PI / 8) * r;
        if (allowed(x, y, w.z) && !E.depthIn(stops, x, y, BODY)) { w.x = x; w.y = y; return; }
      }
    }

    // The direction in which one sees the furthest from a place, before a side of the home or a partition; `first`
    // (towards the middle) wins when nothing is clearly better.
    function clearest(x, y, z, first) {
      const runs = [];
      const room = P.roomOf(api.getDoc());
      for (const w of (api.getDoc().walls || [])) {
        const L = P.wallLength(w) || 1, ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
        for (const [a, b] of P.wallBuilt(w, room).runs) runs.push([w.x1 + ux * a, w.y1 + uy * a, w.x1 + ux * b, w.y1 + uy * b]);
      }
      const sees = (yaw) => {
        const dx = Math.cos(yaw), dy = Math.sin(yaw);
        let far = 0.5;
        while (far < 30 && allowed(x + dx * far, y + dy * far, z)) far += 0.25;
        for (const [ax, ay, bx, by] of runs) {
          const ex = bx - ax, ey = by - ay, k = dx * ey - dy * ex;
          if (Math.abs(k) < 1e-9) continue;
          const t = ((ax - x) * ey - (ay - y) * ex) / k, u = ((ax - x) * dy - (ay - y) * dx) / k;
          if (t > 0 && u >= 0 && u <= 1) far = Math.min(far, t);
        }
        return far;
      };
      let best = first, most = sees(first) + 1;
      for (let i = 1; i < 24; i++) { const yaw = first + i * Math.PI / 12, d = sees(yaw); if (d > most) { most = d; best = yaw; } }
      return best;
    }

    function allowed(x, y, z) {
      const doc = api.getDoc();
      if (doc.villa) return doc.zones.some((zn) => P.inside(zn, x, y, zn.zmin, 0));          // its own check says where one stands (climb)
      return doc.zones.length === 0 || doc.zones.some((zn) => P.inside(zn, x, y, z + 1, -0.25) || (zn.kind === 'exterior' && P.inside(zn, x, y, z + 1, 0)));
    }

    function tick(now) {
      if (!state.running) return;
      state.raf = root.requestAnimationFrame(tick);
      paint(now);
    }
    // AT REST. A picture is drawn again when the eye moved or when something was changed (wake), and once a second otherwise,
    // for what nobody announced: a home one only looks at does not keep the graphics card at work.
    // The shadow of the sun is every piece drawn a second time: turning the view does not change it, so it is drawn again only when
    // something was changed (wake), when a wall comes or goes (put), and once a second.
    const REST = 1000, FEW = 3;
    let due = FEW, drawn = -REST, shade = true, shaded = -REST;
    const eyeWas = new Float64Array(32);
    function wake() { due = FEW; shade = true; }
    function reveal(node, on) { if (node.visible !== on) { node.visible = on; shade = true; } }
    function resting(now, seen) {
      const a = seen.matrixWorld.elements, b = seen.projectionMatrix.elements;
      let moved = false;
      for (let i = 0; i < 16; i++) { if (eyeWas[i] !== a[i] || eyeWas[i + 16] !== b[i]) moved = true; eyeWas[i] = a[i]; eyeWas[i + 16] = b[i]; }
      if (moved) due = FEW;
      if (due <= 0 && now - drawn < REST && now >= drawn) return true;
      if (due > 0) due--;
      drawn = now;
      return false;
    }
    function paint(now) {
      const dt = Math.min((now - state.last) / 1000 || 0, 0.05);
      state.last = now;
      for (const s of swings.values()) if (s.t.step(dt)) { stand(s); wake(); }
      if (state.mode === 'walk') {
        const w = state.walk, k = state.keys;
        let f = 0, s = 0;
        if (k.has('KeyW') || k.has('KeyZ') || k.has('ArrowUp')) f += 1;
        if (k.has('KeyS') || k.has('ArrowDown')) f -= 1;
        if (k.has('KeyD') || k.has('ArrowRight')) s += 1;
        if (k.has('KeyA') || k.has('KeyQ') || k.has('ArrowLeft')) s -= 1;
        if (f || s) {
          const speed = (k.has('ShiftLeft') || k.has('ShiftRight') ? 4.5 : 2.2) * dt;
          const dx = (Math.cos(w.yaw) * f + Math.sin(w.yaw) * s) * speed, dy = (Math.sin(w.yaw) * f - Math.cos(w.yaw) * s) * speed;
          const climb = api.climb ? api.climb() : null;             // a villa: over the stairs, floor after floor
          const step = climb ? (x, y) => { const z = climb(x, y, w.z); if (z !== null) w.z = z; return z !== null; } : (x, y) => allowed(x, y, w.z) && (!state.opts.stop || !E || E.canStep(stops, w.x, w.y, x, y, BODY));
          if (step(w.x + dx, w.y)) w.x += dx;
          if (step(w.x, w.y + dy)) w.y += dy;
        }
        // from step to step the eye rises softly
        if (w.eye === undefined || Math.abs(w.eye - w.z) > 1.2 || api.still) w.eye = w.z; else w.eye += (w.z - w.eye) * Math.min(1, dt * 10);
        camera.position.set(w.x, w.eye + EYE, -w.y);
        const cp = Math.cos(w.pitch);
        camera.lookAt(w.x + Math.cos(w.yaw) * cp, w.eye + EYE + Math.sin(w.pitch), -(w.y + Math.sin(w.yaw) * cp));
      } else {
        const o = state.orbit;
        if (state.goal) {
          // a view asked for (a piece, the home, from above) is reached in a short glide
          const g = state.goal, k = api.still ? 1 : 1 - Math.pow(0.0004, dt), left = Object.keys(g).map((n) => { const d = g[n] - o[n]; o[n] += d * k; return Math.abs(d * (1 - k)); });
          if (Math.max(...left) < 0.002) { Object.assign(o, g); state.goal = null; }
        }
        const cp = Math.cos(o.pitch);
        if (camera === flat) { const h = o.dist * Math.tan(P.rad(wide.fov) / 2), w = h * (wide.aspect || 1); Object.assign(flat, { left: -w, right: w, top: h, bottom: -h }); flat.updateProjectionMatrix(); }
        camera.position.set(o.tx + Math.cos(o.yaw) * cp * o.dist, o.tz + Math.sin(o.pitch) * o.dist, -(o.ty + Math.sin(o.yaw) * cp * o.dist));
        camera.lookAt(o.tx, o.tz, -o.ty);
      }
      camera.updateMatrixWorld();
      // the presentation (js/cinema.js) may hold the camera: { eye, look, fov }, in metres, in the frame of the home
      const shot = state.shot = state.film ? state.film(now, camera) : null, seen = shot ? wide : camera, fov = shot ? shot.fov : 60;
      if (wide.fov !== fov) { wide.fov = fov; wide.updateProjectionMatrix(); }
      if (shot) { wide.position.set(shot.eye[0], shot.eye[2], -shot.eye[1]); wide.lookAt(shot.look[0], shot.look[2], -shot.look[1]); wide.updateMatrixWorld(); }
      if (resting(now, seen)) return;
      hideWalls();
      if (fill.intensity) { fill.position.copy(seen.position); seen.getWorldDirection(fill.target.position).add(seen.position); fill.target.updateMatrixWorld(); }
      placeGizmo();
      nameTags();
      if (shade || now - shaded >= REST || now < shaded) { renderer.shadowMap.needsUpdate = true; shade = false; shaded = now; }
      renderer.render(scene, seen);
    }

    function resize() {
      wake();
      const w = container.clientWidth || 1, h = container.clientHeight || 1;
      renderer.setSize(w, h, false);
      wide.aspect = w / h;
      wide.updateProjectionMatrix();
    }

    // mouse: a handle of the manipulator moves the selection; anywhere else a drag turns the view (both modes),
    // a right drag or Shift+drag pans the orbit, the wheel zooms it; a click without a drag chooses a piece
    let drag = null;
    const canvas = renderer.domElement;
    const hover = (name) => { if (name !== state.hover) { wake(); state.hover = name; gizmo.light(name); canvas.style.cursor = name ? 'grab' : 'default'; } };
    canvas.addEventListener('pointerdown', (e) => {
      try { canvas.setPointerCapture(e.pointerId); } catch (err) { /* not captured: the drag still works inside the view */ }
      const g = e.button === 0 ? grip() : null;
      if (g) {
        const ray = aim(e), handle = G.pick(ray, g);
        if (handle && api.grab(handle, ray)) { drag = { handle, x0: e.clientX, y0: e.clientY, still: true }; hover(handle); canvas.style.cursor = 'grabbing'; return; }
      }
      state.goal = null;
      drag = { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, still: e.button === 0, pan: e.button === 2 || e.button === 1 || e.shiftKey };
    });
    const drop = (e, cancelled) => {
      const d = drag;
      drag = null;
      if (!d) return;
      if (d.handle) { tip.hidden = true; state.hover = undefined; hover(null); api.release(cancelled); return; }
      if (d.still && !cancelled && api.clicked) {
        const at = under(e);
        if (at.swing && !e.shiftKey) doors(at.swing);
        api.clicked(Object.assign({ item: at.item === undefined ? null : at.item, wall: at.wall === undefined ? null : at.wall, add: e.shiftKey, one: e.ctrlKey || e.metaKey }, at.door === undefined ? {} : { door: at.door }, at.part === undefined ? {} : { part: at.part }));
      }
    };
    canvas.addEventListener('pointerup', (e) => drop(e, false));
    canvas.addEventListener('pointercancel', (e) => drop(e, true));
    canvas.addEventListener('contextmenu', (e) => e.preventDefault());
    canvas.addEventListener('pointerleave', () => { told.hidden = true; });
    canvas.addEventListener('pointermove', (e) => {
      if (!drag) { const g = grip(); hover(g ? G.pick(aim(e), g) : null); tell(state.hover ? null : e); return; }
      if (!told.hidden) told.hidden = true;
      if (drag.handle) {
        if (drag.still && Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) < 3) return;
        drag.still = false;
        const text = api.pull(aim(e), e);
        if (text) { tip.textContent = text; tip.hidden = false; }
        return;
      }
      const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
      if (drag.still && Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) < 4) return;      // a click with a trembling hand
      drag.still = false;
      drag.x = e.clientX; drag.y = e.clientY;
      if (state.mode === 'walk') {
        state.walk.yaw -= dx * 0.004;
        state.walk.pitch = Math.max(-1.2, Math.min(1.2, state.walk.pitch - dy * 0.004));
      } else if (drag.pan) {
        const o = state.orbit, k = o.dist * 0.0016;
        o.tx += (Math.sin(o.yaw) * dx + Math.cos(o.yaw) * dy) * k;
        o.ty += (-Math.cos(o.yaw) * dx + Math.sin(o.yaw) * dy) * k;
      } else {
        state.orbit.yaw += dx * 0.006;
        state.orbit.pitch = Math.max(0.12, Math.min(1.52, state.orbit.pitch + dy * 0.005));
      }
    });
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      if (state.mode !== 'air') return;
      // towards the pointer: the point of the floor under it stays under it
      const o = state.orbit, dist = Math.max(1.2, Math.min(150, o.dist * (e.deltaY > 0 ? 1.12 : 0.89))), k = 1 - dist / o.dist, at = G ? G.rayPlane(aim(e), [o.tx, o.ty, o.tz], [0, 0, 1]) : null;
      state.goal = null;
      if (at && Math.hypot(at[0] - o.tx, at[1] - o.ty) < o.dist * 4) { o.tx += (at[0] - o.tx) * k; o.ty += (at[1] - o.ty) * k; }
      o.dist = dist;
    }, { passive: false });
    canvas.addEventListener('dblclick', (e) => { if (state.mode === 'air' && api.framed) { const at = under(e); if (at.item !== undefined) api.framed(at.item); } });

    // A still picture: the first image is drawn now, and copied to a plain canvas over the 3D one (a browser without a
    // window may take its picture before it has put a 3D canvas on the page).
    let copy = null;
    function still() {
      wake(); paint(state.last);
      const c = renderer.domElement;
      if (copy) copy.remove();
      copy = root.document.createElement('canvas'); copy.width = c.width; copy.height = c.height;
      copy.getContext('2d').drawImage(c, 0, 0);
      copy.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none';
      container.appendChild(copy);
    }
    function choose() { camera = state.opts.ortho && state.mode === 'air' ? flat : wide; }
    // Every setting of OPTIONS that is given, and valid, is taken.
    function options(o) {
      const n = state.opts, before = JSON.stringify([n.walls, n.ceiling, n.roof, n.solids, n.soft, n.lamps]);
      for (const k of Object.keys(OPTIONS)) if (o && typeof o[k] === typeof OPTIONS[k] && (k !== 'walls' || ['auto', 'all', 'none'].includes(o.walls))) n[k] = o[k];
      if (!(n.cut >= 0)) n.cut = 0;
      choose(); setCut(); wake();
      if (state.running && JSON.stringify([n.walls, n.ceiling, n.roof, n.solids, n.soft, n.lamps]) !== before) rebuild();
      if (state.running && api.still) still();
    }

    return {
      show(mode) {
        const changed = state.mode !== mode;
        state.mode = mode;
        choose(); rebuild(); resize();
        if (!state.running || changed) frame();
        wake();
        if (!state.running) { state.running = true; state.last = performance.now(); state.raf = root.requestAnimationFrame(tick); }
        if (api.still) still();
      },
      film(fn) { state.film = fn; },                                                                           // fn(now, camera) gives the view of a frame, or null
      hide() { state.running = false; told.hidden = true; root.cancelAnimationFrame(state.raf); state.keys.clear(); },
      refresh() { if (state.running) rebuild(); },
      selection() { if (state.running) { if ((api.getDoc().walls || []).length) rebuild(); else marked(); } },   // only what is chosen changed
      follow() { if (state.running) follow(); },                                                               // only places and angles changed
      // Gives up the drag in hand: true when there was one (the editor puts the pieces back).
      cancel() { if (!drag || !drag.handle) return false; drop(null, true); return true; },
      // Looks at the whole home again, or at a point (radius: of what has to be in view, in metres).
      fit(at, radius) { if (at) state.goal = { tx: at[0], ty: at[1], tz: at[2], dist: Math.max(1.6, Math.min(60, (radius || 1.2) / Math.sin(P.rad(wide.fov) / 2) * 1.5 / Math.min(1, wide.aspect || 1))) }; else frame(); },
      // 'top': straight from above, the home upright on the screen; 'corner': the first view.
      look(name) { const z = api.getDoc().zones[0], a = P.rad(z ? z.angle || 0 : 0), o = state.orbit, near = (yaw) => yaw + Math.round((o.yaw - yaw) / (Math.PI * 2)) * Math.PI * 2; state.goal = name === 'top' ? { yaw: near(a - Math.PI / 2), pitch: 1.5698 } : { yaw: near(a - 0.6), pitch: 0.95 }; },
      options,
      doors,
      resize,
      key(code, down) { if (down) state.keys.add(code); else state.keys.delete(code); },
      active() { return state.running; },
      mode() { return state.mode; },
    };
  }

  root.VCLView3D = View3D;
})(typeof self !== 'undefined' ? self : this);
