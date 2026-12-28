// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Runs in the page of VCL Studio before its own scripts, inside VCL Desktop only. The files of the Studio are the published ones,
// unchanged: this one replaces a few words that speak of Python and of a black window, tells the window the name of the plan,
// opens what the other pages ask for, stills the background, and hands over a copy of the projects to keep.
(function () {
  'use strict';
  const host = window.chrome && window.chrome.webview;
  if (!host || window.top !== window || location.pathname.startsWith('/desktop/')) return;
  const PREFIX = 'vcl-studio/', tell = (what, more) => host.postMessage(Object.assign({ tell: what }, more));
  const keys = () => { const o = {}; for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k.startsWith(PREFIX)) o[k] = localStorage.getItem(k); } return o; };
  let S = null, last = '', sent = '', due = 0;

  function words() {
    const L = window.VCLWelcome && window.VCLWelcome.LINK;
    if (L) {
      L.unset = ['VCL Desktop does not know where your game is.', ['Go back to the home page of VCL Desktop ("Home", at the top left).', 'Choose the folder of your game in Settings.', 'Come back here and click "Try again".']];
      L.missing = ['The game has not written its exchange file yet.', ['Start the game once with VCL, load a save, then quit the game.', 'Come back here and click "Try again".', 'If the game was moved: choose its folder again in Settings, on the home page of VCL Desktop.']];
      L.down = ['The link with the game did not answer.', ['Click "Try again".', 'If it goes on, close VCL Desktop and open it again: your plan is kept.']];
      L.file = L.unset;
    }
  }

  function state() {
    if (!S || !S.doc) return;
    const title = S.name || (S.doc.property && S.doc.property.name) || 'New plan';
    const say = S.dirty ? 'Modified' : S.name ? 'Saved in My Projects' : S.doc.items.length ? 'Not saved yet' : '';
    if (title + '|' + say !== last) { last = title + '|' + say; tell('state', { title, state: say }); }
  }

  // A copy of the projects when they changed, at most every 20 seconds: reading them is quick, writing is the window's work.
  function copy(now) {
    if (!now && Date.now() < due) return;
    due = Date.now() + 20000;
    const all = keys(), text = JSON.stringify([all[PREFIX + 'projects'], all[PREFIX + 'current'], all[PREFIX + 'compositions'], all[PREFIX + 'collections']]);
    if (text === sent) return;
    sent = text;
    tell('keys', { keys: all });
  }

  // Two lights behind the plan and the colours of the logo move without end, too slowly to be seen, and cost close to half a processor
  // core while nobody does anything. They stay where they are; the movements that say something go on.
  function rest() { for (const a of document.getAnimations()) if (/^(drift-a|drift-b|logo)$/.test(a.animationName) && a.playState === 'running') a.pause(); }

  function start() {
    const V = window.VCLStudio;
    if (!V || !V.state || !V.state.doc) { tell('ready'); return; }           // the page itself says that it did not load
    S = V.state;
    tell('ready');
    state();
    setInterval(state, 700);
    setInterval(() => { if (document.visibilityState === 'visible') { copy(false); rest(); } }, 5000);
    setTimeout(() => copy(true), 3000);
  }

  host.addEventListener('message', (e) => {
    const m = e.data || {}, V = window.VCLStudio;
    if (m.do === 'leave') { window.dispatchEvent(new Event('beforeunload')); tell('left', { keys: keys() }); return; }
    if (!V || !V.library) return;
    if (m.do === 'state') { last = ''; state(); }
    if (m.do === 'open' && typeof m.name === 'string') { if (S && S.name === m.name) return; V.library.open(m.name); }
    if (m.do === 'import' && typeof m.text === 'string') {
      const r = V.library.importText(m.text);
      if (r && r.ok) V.library.open(r.name); else tell('say', { text: 'This file could not be opened: ' + ((r && r.why) || 'it was refused') });
    }
  });

  window.addEventListener('keydown', (e) => {
    if (e.key === 'F11') { e.preventDefault(); tell('full'); }
    if (e.key === 'F5' || (e.ctrlKey && (e.key === 'r' || e.key === 'R'))) e.preventDefault();
    if (e.ctrlKey && !e.shiftKey && !e.altKey && (e.key === 'p' || e.key === 'P')) { e.preventDefault(); const b = document.getElementById('btn-print'); if (b) b.click(); }
  }, true);
  // a file dropped beside the plan must not replace the page
  for (const t of ['dragover', 'drop']) window.addEventListener(t, (e) => { if (e.dataTransfer && [...e.dataTransfer.types].includes('Files')) e.preventDefault(); });
  // the project was renamed or deleted from the page of the projects: the open plan follows
  window.addEventListener('storage', (e) => {
    if (e.key !== PREFIX + 'renamed' || !e.newValue || !S) return;
    try { const r = JSON.parse(e.newValue); if (r && S.name === r.from) { S.name = r.to || null; if (!r.to) S.dirty = true; last = ''; state(); } } catch (x) { /* not ours */ }
  });
  document.addEventListener('DOMContentLoaded', () => { words(); setTimeout(start, 0); });
})();
