// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// "Delete all Studio data from this browser" (Help):  node tests/studio/erase.test.js
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, textOf } = require('./page.js');

// a storage like the one of a browser: its keys are listed, its functions are not
const store = { 'vcl-studio/projects': '{"A":{}}', 'vcl-studio/comfort': '{}', 'another-page/x': 'kept' };
const hidden = (name, value) => Object.defineProperty(store, name, { value, enumerable: false });
hidden('getItem', (k) => (Object.keys(store).includes(k) ? store[k] : null));
hidden('setItem', (k, v) => { store[k] = String(v); });
hidden('removeItem', (k) => { delete store[k]; });
let shown = null;
const p = openPage({ before: (box) => { box.localStorage = store; box.document.body.replaceChildren = (n) => { shown = n; }; } });
const ours = () => Object.keys(store).filter((k) => k.startsWith('vcl-studio/'));

p.key('?');
const erase = button(p.byId['dialog-body'], 'Delete all Studio data');
assert.ok(erase, 'the button is in Help');
click(erase);
assert.ok(ours().length > 0, 'nothing is deleted before the answer');
assert.ok(textOf(p.byId['dialog-body']).includes('cannot be undone'));
click(button(p.byId['dialog-buttons'], 'Delete everything'));
assert.deepEqual(ours(), []);
assert.equal(store['another-page/x'], 'kept', 'only our own entries');
assert.ok(String(shown && (shown.textContent || shown.text)).includes('is deleted'));
// the page saves itself when it closes: not any more
for (const name of ['beforeunload', 'pagehide', 'blur']) if (p.winListeners[name]) p.winListeners[name]({ preventDefault() {} });
assert.deepEqual(ours(), [], 'nothing comes back when the page closes');
console.log('1 passed, 0 failed (delete everything)');
