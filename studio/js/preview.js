// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: a small turning preview of one catalogue model, so that the user sees what they are about to place.
// Real shape when it was built from the user's game files (VCLMeshes), simplified volume otherwise.
(function (root) {
  'use strict';

  function Preview(container, caption) {
    const THREE = root.THREE, Shapes = root.VCLShapes, Meshes = root.VCLMeshes;
    let renderer;
    try { renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true }); } catch (e) { return { show() {}, refresh() {} }; }
    renderer.setPixelRatio(Math.min(root.devicePixelRatio || 1, 2));
    container.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    const camera = new THREE.PerspectiveCamera(35, 1, 0.01, 200);
    scene.add(new THREE.HemisphereLight(0xdfe8ff, 0x2a2440, 1.0));
    const sun = new THREE.DirectionalLight(0xffffff, 0.9);
    sun.position.set(3, 6, 4);
    scene.add(sun);
    const turn = new THREE.Group();
    scene.add(turn);
    const state = { model: null, entry: null, raf: 0, real: false };

    function clear() {
      while (turn.children.length) {
        const o = turn.children[0];
        turn.remove(o);
        o.traverse((m) => {
          if (m.geometry && !(m.geometry.userData && m.geometry.userData.shared)) m.geometry.dispose();
          if (m.material) m.material.dispose();
        });
      }
    }

    function resize() {
      const w = container.clientWidth || 1, h = container.clientHeight || 1;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }

    function build() {
      clear();
      const e = state.entry;
      if (!e) return;
      const real = Meshes ? Meshes.build(THREE, state.model) : null;
      const seen = (root.VCL_COLOURS || {})[state.model], g = real || Shapes.build(THREE, e, null, { model: state.model, tint: seen });
      state.real = !!real;
      // centre the model on the turntable
      const cx = (e.min[0] + e.max[0]) / 2, cy = (e.min[1] + e.max[1]) / 2, cz = (e.min[2] + e.max[2]) / 2;
      g.position.set(-cx, -cz, cy);
      turn.add(g);
      // which side is taken as its front: an arrow head on the floor before it
      const way = Shapes.front && e.min[2] < 1 ? Shapes.front(e, state.model) : null;
      if (way) {
        const tri = new THREE.BufferGeometry(), s = way.size * 1.2, y = e.min[2] - cz + 0.004, z = cy - way.y;
        tri.setAttribute('position', new THREE.BufferAttribute(new Float32Array([-s / 2, y, z, s / 2, y, z, 0, y, z - way.up * s * 0.6]), 3));
        turn.add(new THREE.Mesh(tri, new THREE.MeshBasicMaterial({ color: 0x46e1d7, side: THREE.DoubleSide })));
      }
      const r = Math.max(0.05, Math.hypot(e.max[0] - e.min[0], e.max[1] - e.min[1], e.max[2] - e.min[2]) / 2);
      const dist = r / Math.sin((camera.fov / 2) * Math.PI / 180) * 1.15;
      camera.position.set(0, dist * 0.42, dist);
      camera.lookAt(0, 0, 0);
      if (caption) {
        const cm = (i) => Math.round((e.max[i] - e.min[i]) * 100);
        caption.textContent = e.name + '  ·  ' + cm(0) + ' × ' + cm(1) + ' × ' + cm(2) + ' cm  ·  ' +
          (state.real ? 'real shape' : (Meshes && Meshes.has(state.model) ? 'loading the shape…' : 'simplified volume'));
      }
    }

    function tick(now) {
      state.raf = root.requestAnimationFrame(tick);
      turn.rotation.y = (now / 1000) * 0.6;
      renderer.render(scene, camera);
    }

    function show(model, entry) {
      if (state.model === model && state.entry === entry) return;
      state.model = model; state.entry = entry;
      resize();
      build();
      if (!state.raf && entry) state.raf = root.requestAnimationFrame(tick);
    }

    if (Meshes) Meshes.onLoad(() => { if (state.entry && !state.real) build(); });
    return { show, refresh: () => { resize(); build(); }, isReal: () => state.real };
  }

  root.VCLPreview = Preview;
})(typeof self !== 'undefined' ? self : this);
