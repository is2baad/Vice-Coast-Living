// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// A small stand-in for the page, shared by the tests that run the real js/app.js without a browser.
// It proves what the editor does with its data; it does not prove what the page looks like.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const STUDIO = path.join(path.dirname(path.dirname(__dirname)), 'studio');
const noop = () => {};
const ctx2d = new Proxy({}, { get: (t, k) => (k === 'createRadialGradient' ? () => ({ addColorStop: noop }) : (k in t ? t[k] : noop)), set: (t, k, v) => { t[k] = v; return true; } });

function fakeEl(tag) {
  const classes = new Set();
  const store = { tagName: String(tag).toUpperCase(), children: [], style: {}, listeners: {}, attrs: {}, hidden: false, open: false, value: '', files: [], textContent: '', className: '', scrollTop: 0, scrollHeight: 0, clientHeight: 0,
    classList: { toggle: (c, on) => { if (on === undefined ? !classes.has(c) : on) classes.add(c); else classes.delete(c); }, add: (c) => classes.add(c), remove: (c) => classes.delete(c), contains: (c) => classes.has(c) } };
  const methods = {
    addEventListener: (n, f) => { store.listeners[n] = f; },
    setAttribute: (k, v) => { store.attrs[k] = v; if (k === 'value') store.value = v; },
    getAttribute: (k) => (k in store.attrs ? store.attrs[k] : null),
    getContext: () => ctx2d,
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 900, height: 600 }),
    replaceChildren: (...c) => { store.children = c.filter(Boolean); },
    appendChild: (c) => { store.children.push(c); return c; },
    click: () => { if (store.listeners.click) store.listeners.click({ stopPropagation: noop, preventDefault: noop }); },
    removeChild: (c) => { store.children = store.children.filter((x) => x !== c); return c; },
    close: () => { store.open = false; }, showModal: () => { store.open = true; },
  };
  return new Proxy(store, {
    get(t, k) { if (k in t) return t[k]; if (k in methods) return methods[k]; if (k === 'parentElement') return stage; if (typeof k === 'symbol') return undefined; return noop; },
    set(t, k, v) { t[k] = v; return true; },
  });
}
const stage = fakeEl('section');

// The scripts of index.html in their order (without the optional data files, given by `before` when a test wants them).
const scripts = () => [...fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8').matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);

// o.storage: a Map kept from another page (the browser closed and opened again); o.location; o.before(sandbox): run
// just before js/app.js. The 3D view is a recorder: `view.api` is what the editor gives it, `view.calls` what it asks.
function openPage(o) {
  const opt = o || {}, byId = {}, docListeners = {}, winListeners = {}, storage = opt.storage || new Map(), downloads = [];
  const view = { api: null, calls: [], mode: null };
  const sandbox = {
    console: { log: console.log, error: console.error, warn: noop },
    setTimeout: () => 0, clearTimeout: noop, devicePixelRatio: 1, performance: { now: () => 0 }, URLSearchParams,
    requestAnimationFrame: () => 0, cancelAnimationFrame: noop, addEventListener: (n, f) => { winListeners[n] = f; },
    localStorage: { getItem: (k) => (storage.has(k) ? storage.get(k) : null), setItem: (k, v) => { storage.set(k, String(v)); }, removeItem: (k) => { storage.delete(k); } },
    URL: { createObjectURL: (b) => { downloads.push(b); return 'blob:x'; }, revokeObjectURL: noop },
    Blob: function (parts) { this.text = parts.join(''); },
    document: {
      getElementById: (id) => (byId[id] || (byId[id] = fakeEl(id))),
      createElement: (tag) => fakeEl(tag), createTextNode: (text) => ({ text }),
      addEventListener: (n, f) => { docListeners[n] = f; }, body: fakeEl('body'),
    },
  };
  if (opt.location) sandbox.location = opt.location;
  sandbox.self = sandbox; sandbox.window = sandbox;
  vm.createContext(sandbox);
  for (const rel of scripts()) {
    if (rel === 'js/shell.js') continue;
    if (rel === 'js/app.js') {
      const call = (name) => (...a) => { view.calls.push([name, ...a]); };
      sandbox.VCLView3D = (container, api) => { view.api = api; let on = false; return { show(m) { on = true; view.mode = m; view.calls.push(['show', m]); }, hide() { on = false; view.calls.push(['hide']); },
        active: () => on, mode: () => view.mode, refresh: call('refresh'), selection: call('selection'), follow: call('follow'), resize: noop, key: call('key'), fit: call('fit'), options: call('options'), look: call('look'), doors(key) { view.calls.push(['doors', key]); return 1; },
        cancel() { if (!view.dragging) return false; view.dragging = false; api.release(true); return true; } }; };
      sandbox.VCL_EDITION = { builder: opt.builder !== false };          // most tests: with a room builder
      if (opt.before) opt.before(sandbox);
    }
    vm.runInContext(fs.readFileSync(path.join(STUDIO, rel), 'utf8'), sandbox, { filename: rel });
    // one invented piece with four versions, for what the page does with versions
    if (rel === 'js/catalog-data.js') vm.runInContext("VCL_CATALOG.categories[0].subs.find((s) => s.id === 'sofas').items.push('test_sofa_01*|abcd|Test sofa 01|-90,-45,0|90,45,80|'); VCL_CATALOG.categories.find((c) => c.id === 'deco').subs.find((s) => s.id === 'paintings').items.push('test_frame_01||Test frame 01|-10,-2,0|10,2,20|', 'test_frame_02||Test frame 02|-10,-2,0|10,2,20|')", sandbox);
  }
  const V = sandbox.VCLStudio;
  const key = (k, extra) => docListeners.keydown(Object.assign({ key: k, code: k, target: { tagName: 'BODY' }, preventDefault: noop, ctrlKey: false, shiftKey: false }, extra || {}));
  return { sandbox, byId, storage, downloads, view, V, S: V.state, P: sandbox.VCLProject, key, winListeners, docListeners, read: (k) => JSON.parse(storage.get(k) || 'null') };
}
const walk = (node, out) => { out = out || []; if (node && typeof node === 'object') { out.push(node); for (const c of (node.children || [])) walk(c, out); } return out; };
const str = (v) => (typeof v === 'string' ? v : '');
const textOf = (node) => walk(node).map((n) => str(n.textContent) || str(n.text)).filter(Boolean).join(' ');
const click = (node, extra) => node.listeners.click(Object.assign({ stopPropagation: noop, preventDefault: noop, target: node }, extra || {}));
const button = (parent, label) => walk(parent).find((n) => n.tagName === 'BUTTON' && String(n.textContent).startsWith(label));
const change = (node, value) => { node.value = value; node.listeners.change({ target: node }); };
const input = (node, value) => { node.value = value; node.listeners.input({ target: node }); };
const having = (parent, cls) => walk(parent).filter((n) => String(n.className || '').split(' ').includes(cls));

module.exports = { STUDIO, openPage, walk, textOf, click, button, change, input, having, scripts, noop };
