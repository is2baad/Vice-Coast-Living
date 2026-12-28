// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the pictures of the catalogue. Each piece is drawn on this computer from its real shape when
// studio/models holds it (js/meshes.js), else from its simplified volume (js/shapes.js); while it waits, and where there
// is no graphics card, a plain drawing of its box stands there. A picture is made only when its row comes into view,
// one after the other, and is then kept while the page is open.
(function (root) {
  'use strict';

  const W = 168, H = 126, KEEP = 900;
  const esc = (c) => (/^#[0-9a-fA-F]{6}$/.test(c || '') ? c : '#a0a8c0');
  const shade = (c, f) => '#' + [1, 3, 5].map((k) => Math.max(0, Math.min(255, Math.round(parseInt(c.slice(k, k + 2), 16) * f))).toString(16).padStart(2, '0')).join('');

  // The plain drawing: the box of the piece in its real proportions, seen from a corner. An SVG text, no name inside.
  function drawing(entry, colour) {
    const c = esc(colour), s = [0, 1, 2].map((k) => Math.max(entry.max[k] - entry.min[k], 0.01)), a = Math.cos(Math.PI / 6), b = 0.5;
    const w = (s[0] + s[1]) * a, h = (s[0] + s[1]) * b + s[2], k = Math.min((W - 28) / w, (H - 24) / h);
    const p = (x, y, z) => ((W / 2 + ((x - s[0] / 2) - (y - s[1] / 2)) * a * k).toFixed(1) + ',' + (H / 2 + (((x - s[0] / 2) + (y - s[1] / 2)) * b - (z - s[2] / 2)) * k).toFixed(1));
    const face = (pts, f) => '<polygon points="' + pts.join(' ') + '" fill="' + shade(c, f) + '" stroke="' + shade(c, 1.25) + '" stroke-width="1" stroke-linejoin="round"/>';
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W + ' ' + H + '" width="' + W + '" height="' + H + '">'
      + face([p(0, s[1], 0), p(s[0], s[1], 0), p(s[0], s[1], s[2]), p(0, s[1], s[2])], 0.62) + face([p(s[0], 0, 0), p(s[0], s[1], 0), p(s[0], s[1], s[2]), p(s[0], 0, s[2])], 0.45)
      + face([p(0, 0, s[2]), p(s[0], 0, s[2]), p(s[0], s[1], s[2]), p(0, s[1], s[2])], 0.9) + '</svg>';
  }
  const urlOf = (svg) => 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);

  // The queue of pictures. o: { make(job) -> a promise of { url, real } or null, later(fn), keep }.
  // want(img, key, job) when a row comes into view, forget(img) when it leaves before its turn.
  function Queue(o) {
    const done = new Map(), waiting = new Map(), max = o.keep || KEEP;
    let busy = false;
    const show = (img, got) => { if (got) { img.src = got.url; if (img.classList) img.classList.toggle('real', !!got.real); } };
    function next() {
      if (busy) return;
      const first = waiting.entries().next();
      if (first.done) return;
      const [key, w] = first.value;
      waiting.delete(key); busy = true;
      const end = (got) => {
        busy = false;
        if (got) { done.set(key, got); if (done.size > max) done.delete(done.keys().next().value); for (const img of w.imgs) show(img, got); }
        o.later(next);
      };
      let made;
      try { made = o.make(w.job); } catch (e) { made = null; }
      Promise.resolve(made).then(end, () => end(null));
    }
    return {
      want(img, key, job) {
        const got = done.get(key);
        if (got) { done.delete(key); done.set(key, got); show(img, got); return true; }        // used last: kept longest
        const w = waiting.get(key);
        if (w) w.imgs.add(img); else waiting.set(key, { job, imgs: new Set([img]) });
        o.later(next);
        return false;
      },
      forget(img) { for (const [key, w] of waiting) if (w.imgs.delete(img) && !w.imgs.size) waiting.delete(key); },
      has: (key) => done.has(key), size: () => done.size, waiting: () => waiting.size,
    };
  }

  // The painter: one small graphics context for all the pictures.
  function Painter() {
    const THREE = root.THREE, Shapes = root.VCLShapes, Meshes = root.VCLMeshes;
    const canvas = root.document.createElement('canvas'), dpr = Math.min(root.devicePixelRatio || 1, 2);
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, preserveDrawingBuffer: true });
    renderer.setPixelRatio(dpr); renderer.setSize(W, H, false);
    const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(26, W / H, 0.01, 400);
    scene.add(new THREE.HemisphereLight(0xffffff, 0x54407a, 1.9));
    const sun = new THREE.DirectionalLight(0xfff1dd, 2.1); sun.position.set(-3, 5, 4); scene.add(sun);
    const rim = new THREE.DirectionalLight(0xff9ecb, 0.7); rim.position.set(4, 2, -4); scene.add(rim);
    return (job) => (Meshes && Meshes.peek ? Meshes.peek(job.model) : Promise.resolve(null)).then((data) => {
      const e = job.entry;
      let g;
      if (data) {
        const colour = new THREE.Color(esc(job.colour)).lerp(new THREE.Color(0xffffff), 0.12);
        g = new THREE.Mesh(Meshes.geometryOf(THREE, data), new THREE.MeshStandardMaterial({ color: colour, roughness: 0.78, metalness: 0.04, side: THREE.DoubleSide }));
      } else g = Shapes.build(THREE, e, null, { model: job.model, tint: (root.VCL_COLOURS || {})[job.model] });
      scene.add(g);
      const box = new THREE.Box3().setFromObject(g), mid = box.getCenter(new THREE.Vector3()), size = box.getSize(new THREE.Vector3());
      // a picture or a mirror is looked at from its front, anything else from a corner, a little from above
      const flat = Math.min(size.x, size.z) < 0.12 * Math.max(size.x, size.y, size.z) && size.y > 0.12, yaw = flat ? (size.x < size.z ? Math.PI / 2 - 0.35 : 0.35) : 0.72, pitch = flat ? 0.12 : 0.42;
      const dir = new THREE.Vector3(Math.sin(yaw) * Math.cos(pitch), Math.sin(pitch), Math.cos(yaw) * Math.cos(pitch));
      camera.position.copy(mid).add(dir); camera.up.set(0, 1, 0); camera.lookAt(mid); camera.updateMatrixWorld();
      // as near as every corner of the box allows
      const inv = camera.matrixWorldInverse.copy(camera.matrixWorld).invert(), tv = Math.tan(camera.fov * Math.PI / 360) * 0.9, th = tv * camera.aspect;
      let far = 0.01;
      for (let k = 0; k < 8; k++) { const v = new THREE.Vector3(k & 1 ? box.max.x : box.min.x, k & 2 ? box.max.y : box.min.y, k & 4 ? box.max.z : box.min.z).applyMatrix4(inv); far = Math.max(far, Math.abs(v.x) / th + v.z + 1, Math.abs(v.y) / tv + v.z + 1); }
      camera.position.copy(mid).addScaledVector(dir, far); camera.near = far / 100; camera.far = far * 10; camera.updateProjectionMatrix();
      renderer.render(scene, camera);
      const url = canvas.toDataURL('image/webp', 0.86);
      scene.remove(g); g.traverse((o) => { if (o.geometry && !(o.geometry.userData && o.geometry.userData.shared)) o.geometry.dispose(); if (o.material) o.material.dispose(); });
      return { url, real: !!data };
    });
  }

  // For the catalogue: attach(img, { model, entry, colour }) once per row. `box`: the list that scrolls.
  function Thumbs(box, o) {
    const opt = o || {}, jobs = new Map();
    let paint = opt.paint || null, dead = false;
    const queue = Queue({ keep: opt.keep, later: opt.later || ((fn) => (root.requestIdleCallback ? root.requestIdleCallback(fn, { timeout: 120 }) : root.setTimeout(fn, 8))), make: (job) => {
      if (dead) return null;
      if (!paint) { try { paint = Painter(); } catch (e) { dead = true; return null; } }                       // no graphics card: the plain drawings stay
      return paint(job);
    } });
    const Seen = opt.Observer || root.IntersectionObserver;
    const eye = typeof Seen === 'function' ? new Seen((rows) => {
      for (const r of rows) { const job = jobs.get(r.target); if (!job) continue; if (r.isIntersecting) queue.want(r.target, job.model, job); else queue.forget(r.target); }
    }, { root: box || null, rootMargin: '240px 0px' }) : null;
    return {
      attach(img, job) { img.src = urlOf(drawing(job.entry, job.colour)); if (eye) { jobs.set(img, job); eye.observe(img); } return img; },
      // the rows are about to be replaced
      clear() { for (const img of jobs.keys()) { queue.forget(img); eye.unobserve(img); } jobs.clear(); },
      // at once, whatever is in view (a comparison, side by side)
      now(img, job) { img.src = urlOf(drawing(job.entry, job.colour)); queue.want(img, job.model, job); return img; },
      queue,
    };
  }

  root.VCLThumbs = { Thumbs, Queue, drawing, urlOf, W, H };
})(typeof self !== 'undefined' ? self : this);
