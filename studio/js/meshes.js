// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Optional shapes for the 3D view: studio/models/<model>.json. None is provided: every item is then a simplified volume.
// Grey geometry only, no textures.
// Without those files, or when the page is opened as a plain file, everything falls back to the simplified volumes.
(function (root) {
  'use strict';

  const cache = new Map();          // model -> { state: 'loading' | 'ready' | 'none', data }
  const listeners = [];
  let available = null;             // Set of model names, null until the list is read
  const http = typeof location !== 'undefined' && /^https?:$/.test(location.protocol) && typeof fetch === 'function';

  function notify() { for (const fn of listeners) { try { fn(); } catch (e) { /* a listener must not stop the others */ } } }

  function init() {
    if (!http) { available = new Set(); return Promise.resolve(0); }
    return fetch('models/index.json', { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : { models: [] }))
      .then((j) => { available = new Set(Array.isArray(j.models) ? j.models : []); notify(); return available.size; })
      .catch(() => { available = new Set(); return 0; });
  }

  // For a still picture (index.html?demo=...): the list and the shapes of these models are read before going on.
  function loadNow(models) {
    if (!http || typeof XMLHttpRequest !== 'function') return;
    const read = (url) => { try { const r = new XMLHttpRequest(); r.open('GET', url, false); r.send(); return r.status === 200 ? JSON.parse(r.responseText) : null; } catch (e) { return null; } };
    const list = read('models/index.json');
    available = new Set(list && Array.isArray(list.models) ? list.models : []);
    for (const m of new Set(models)) {
      if (!available.has(m) || cache.has(m)) continue;
      const j = read('models/' + encodeURIComponent(m) + '.json');
      cache.set(m, j && Array.isArray(j.v) && Array.isArray(j.i) && j.v.length >= 9 && j.i.length >= 3 ? { state: 'ready', data: j } : { state: 'none' });
    }
  }

  function has(model) { return !!available && available.has(model); }
  function count() { return available ? available.size : 0; }

  // The parsed file of a model, or null while it loads or when there is none. Loading starts on first ask.
  function data(model) {
    if (!has(model)) return null;
    const c = cache.get(model);
    if (c) return c.state === 'ready' ? c.data : null;
    cache.set(model, { state: 'loading' });
    fetch('models/' + encodeURIComponent(model) + '.json')
      .then((r) => (r.ok ? r.json() : null))
      .then((j) => {
        const ok = j && Array.isArray(j.v) && Array.isArray(j.i) && j.v.length >= 9 && j.i.length >= 3;
        cache.set(model, ok ? { state: 'ready', data: j } : { state: 'none' });
        if (ok) notify();
      })
      .catch(() => cache.set(model, { state: 'none' }));
    return null;
  }

  // The real shape of a model for one use (a thumbnail): a promise of its parsed file, or of null. It is not kept, so
  // that looking through the whole catalogue does not fill the memory; a shape already kept is given as it is.
  function peek(model) {
    if (!has(model)) return Promise.resolve(null);
    const c = cache.get(model);
    if (c && c.state !== 'loading') return Promise.resolve(c.state === 'ready' ? c.data : null);
    return fetch('models/' + encodeURIComponent(model) + '.json').then((r) => (r.ok ? r.json() : null))
      .then((j) => (j && Array.isArray(j.v) && Array.isArray(j.i) && j.v.length >= 9 && j.i.length >= 3 ? j : null)).catch(() => null);
  }
  // What is already in memory, without asking for anything.
  function ready(model) { const c = cache.get(model); return c && c.state === 'ready' ? c.data : null; }

  function geometryOf(THREE, d) {
    const n = Math.floor(d.v.length / 3), pos = new Float32Array(n * 3);
    for (let k = 0; k < n; k++) {
      pos[k * 3] = d.v[k * 3] / 1000;
      pos[k * 3 + 1] = d.v[k * 3 + 2] / 1000;
      pos[k * 3 + 2] = -d.v[k * 3 + 1] / 1000;
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    g.setIndex(new THREE.BufferAttribute(n > 65535 ? new Uint32Array(d.i) : new Uint16Array(d.i), 1));
    g.computeVertexNormals();
    return g;
  }

  // A THREE.Group with the model's real geometry, or null. Project axes (x right, y forward, z up, millimetres
  // in the file) are mapped to three.js as X = x, Y = z, Z = -y, like the simplified volumes.
  function build(THREE, model, colour) {
    const d = data(model);
    if (!d) return null;
    if (!d.geometry) {
      const g = geometryOf(THREE, d);
      g.userData.shared = true;       // kept in the cache: the views must not dispose it
      d.geometry = g;
    }
    const mesh = new THREE.Mesh(d.geometry, new THREE.MeshStandardMaterial({
      color: colour === undefined ? 0xc9cedd : colour, roughness: 0.8, metalness: 0.05, side: THREE.DoubleSide }));
    mesh.castShadow = true; mesh.receiveShadow = true;
    const group = new THREE.Group();
    group.add(mesh);
    group.userData.kind = 'mesh';
    return group;
  }

  root.VCLMeshes = { init, loadNow, has, count, data, peek, ready, geometryOf, build, onLoad: (fn) => listeners.push(fn) };
})(typeof self !== 'undefined' ? self : this);
