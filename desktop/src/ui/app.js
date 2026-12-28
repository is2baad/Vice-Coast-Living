// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The pages of VCL Desktop: the calls to the program, and the small pieces every page uses.
(function (root) {
  'use strict';
  const doc = root.document, host = root.chrome && root.chrome.webview;

  // ---- the calls: each has a number, and an answer ------------------------------------------------------------------
  const waiting = new Map(), hears = {};
  let turn = 0;
  function call(name, args) {
    return new Promise((ok, no) => {
      const id = ++turn;
      waiting.set(id, { ok, no });
      host.postMessage({ id, call: name, args: args || {} });
    });
  }
  const on = (name, run) => { (hears[name] = hears[name] || []).push(run); };
  if (host) host.addEventListener('message', (e) => {
    const m = e.data;
    if (m.event) { for (const run of hears[m.event] || []) run(m.value || {}); return; }
    const w = waiting.get(m.id);
    if (!w) return;
    waiting.delete(m.id);
    if (m.ok) w.ok(m.value); else w.no(new Error(m.error));
  });

  // ---- making things ----------------------------------------------------------------------------------------------------
  const ICONS = {
    studio: 'M3 17.500V7h8V3H3zM11 7h6v10.500H3M11 7v2.500M11 13v4.500M3 11h3.500', play: 'M6 4l10 6-10 6z', folder: 'M3 6v10h14V7h-7.500L8 4.500H3z', shield: 'M10 2.500l6.500 2.500v5c0 3.700-2.700 6.200-6.500 7.500-3.800-1.300-6.500-3.800-6.500-7.500V5zM7 10l2.200 2.200L13 8.200',
    game: 'M6.500 6h7a4.500 4.500 0 0 1 4.300 5.800l-.6 2.200a1.900 1.900 0 0 1-3.300.7L12.500 13h-5l-1.400 1.700a1.900 1.900 0 0 1-3.300-.7l-.6-2.200A4.500 4.500 0 0 1 6.500 6M6.700 8.200v3M5.200 9.700h3M13.300 8.800v.1M14.800 10.800v.1',
    home: 'M3.500 9.500L10 4l6.500 5.500M5 8.500V16.500h10V8.500', building: 'M4 17V5.500L10 3v14M10 8h6v9M2.500 17h15M7 7.500v.1M7 10.500v.1M7 13.500v.1M13 11v.1M13 14v.1', heart: 'M10 16.500S3 12.500 3 7.800A3.700 3.700 0 0 1 10 6a3.700 3.700 0 0 1 7 1.800c0 4.700-7 8.700-7 8.700z',
    more: 'M5 10v.1M10 10v.1M15 10v.1', search: 'M9 4a5 5 0 1 1 0 10A5 5 0 0 1 9 4M12.700 12.700L16.500 16.500', grid: 'M3.500 3.500h5.500v5.500H3.500zM11 3.500h5.500v5.500H11zM3.500 11h5.500v5.500H3.500zM11 11h5.500v5.500H11z', list: 'M7 5h10M7 10h10M7 15h10M3.500 5v.1M3.500 10v.1M3.500 15v.1',
    in: 'M10 3v9M6.500 8.800L10 12.300l3.500-3.500M3.500 13v3.500h13V13', out: 'M10 12.500v-9M6.500 7L10 3.500 13.500 7M3.500 13v3.500h13V13', note: 'M10 3a7 7 0 1 1 0 14 7 7 0 0 1 0-14M10 9v4.500M10 6.500v.1', warn: 'M10 3.500l7.500 13h-15zM10 8.500v3.700M10 14.300v.1', good: 'M4.500 10.500l3.700 3.700 7.300-8', again: 'M16.500 10a6.500 6.500 0 1 1-2-4.700M16.500 3v3h-3',
    clock: 'M10 3a7 7 0 1 1 0 14 7 7 0 0 1 0-14M10 6v4.300l2.800 1.700', pen: 'M4 16l.8-3.300L13.300 4.200a1.700 1.700 0 0 1 2.500 2.500L7.300 15.200z', copy: 'M7 7h9.500v9.500H7zM13 7V3.500H3.500V13H7', bin: 'M4 5.500h12M8 5.500V3.500h4v2M5.500 5.500l.7 11h7.600l.7-11M8.500 8.500v5M11.500 8.500v5', file: 'M5 2.500h6.500L15 6v11.500H5zM11.500 2.500V6H15',
  };
  function icon(name) {
    const s = doc.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = doc.createElementNS('http://www.w3.org/2000/svg', 'path');
    s.setAttribute('viewBox', '0 0 20 20'); s.setAttribute('class', 'i'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', ICONS[name] || ICONS.note); s.appendChild(p);
    return s;
  }
  // el('button.main', { onclick }, 'Text', child...): text is always text, never HTML.
  function el(kind, o, ...inside) {
    const [tag, ...cls] = kind.split('.'), e = doc.createElement(tag || 'div');
    if (cls.length) e.className = cls.join(' ');
    if (tag === 'button') e.type = 'button';
    for (const [k, v] of Object.entries(o || {})) {
      if (v === undefined || v === null || v === false) continue;
      if (k.startsWith('on')) e.addEventListener(k.slice(2), v); else if (k in e && typeof v !== 'string') e[k] = v; else e.setAttribute(k, v === true ? '' : v);
    }
    e.append(...inside.flat(Infinity).filter((x) => x !== null && x !== undefined && x !== false));
    return e;
  }
  const button = (text, run, cls, pic) => el('button' + (cls ? '.' + cls.split(' ').join('.') : ''), { onclick: run }, pic ? icon(pic) : null, text);

  // ---- messages, dialogs, menus --------------------------------------------------------------------------------------------
  function toast(text, bad) {
    const t = el('div.toast' + (bad ? '.bad' : ''), {}, text), all = doc.getElementById('toasts');
    all.append(t);
    while (all.children.length > 3) all.firstChild.remove();
    setTimeout(() => t.remove(), bad ? 9000 : 4500);
  }
  const layer = doc.getElementById('layer');
  let shut = null, back = null;
  // A dialog. foot: buttons; "locked" while a work goes on: nothing closes it.
  function dialog(body, foot, o) {
    const opt = o || {};
    if (!shut) back = doc.activeElement;
    const box = el('div.box' + (opt.wide ? '.wide' : ''), { role: 'dialog', 'aria-modal': 'true', 'aria-label': opt.label || '' }, el('div.body.scroll', {}, body), foot && foot.length ? el('div.foot', {}, foot) : null);
    layer.replaceChildren(box);
    layer.hidden = false;
    shut = opt.locked ? () => {} : close;
    const first = box.querySelector('[autofocus]') || box.querySelector('.foot button.main, .foot button:not(.bad), input, button');
    if (first) { first.focus(); if (first.select) first.select(); }
    return box;
  }
  function close() { layer.hidden = true; layer.replaceChildren(); shut = null; if (back && back.isConnected) back.focus(); back = null; }
  layer.addEventListener('pointerdown', (e) => { if (e.target === layer && shut) shut(); });
  doc.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { if (menu) { hideMenu(); e.preventDefault(); } else if (shut) { shut(); e.preventDefault(); } }
    if (e.key === 'Tab' && !layer.hidden) {
      const all = [...layer.querySelectorAll('button, input, select, [tabindex="0"]')].filter((x) => !x.disabled && x.offsetParent);
      if (!all.length) { e.preventDefault(); return; }
      const i = all.indexOf(doc.activeElement);
      if (e.shiftKey ? i <= 0 : i === all.length - 1) { e.preventDefault(); all[e.shiftKey ? all.length - 1 : 0].focus(); }
    }
    if (e.key === 'F5' || (e.ctrlKey && /^[rp]$/i.test(e.key))) e.preventDefault();
  });
  // A question: resolves to true, or to what "read" returns.
  function ask(title, text, yes, o) {
    const opt = o || {};
    return new Promise((done) => {
      const go = (v) => { close(); done(v); };
      const b = button(yes, () => go(opt.read ? opt.read() : true), opt.bad ? 'bad' : 'main');
      dialog([el('h2', {}, title), ...[].concat(text).map((t) => (typeof t === 'string' ? el('p', {}, t) : t))], [button('Cancel', () => go(null)), b], { label: title, wide: opt.wide });
      shut = () => go(null);
      layer.querySelectorAll('input[type=text]').forEach((i) => i.addEventListener('keydown', (e) => { if (e.key === 'Enter') b.click(); }));
    });
  }
  let menu = null;
  function hideMenu() { if (menu) { const m = menu; menu = null; m.el.remove(); m.at.focus(); } }
  function showMenu(at, rows) {
    hideMenu();
    const m = el('div.menu', { role: 'menu' }, rows.map((r) => (r ? el('button' + (r.bad ? '.bad' : ''), { role: 'menuitem', onclick: () => { hideMenu(); r.run(); } }, icon(r.icon), r.text) : el('hr'))));
    doc.body.append(m);
    const a = at.getBoundingClientRect(), w = m.offsetWidth, h = m.offsetHeight;
    m.style.left = Math.max(8, Math.min(a.right - w, innerWidth - w - 8)) + 'px';
    m.style.top = (a.bottom + h + 12 > innerHeight ? Math.max(8, a.top - h - 6) : a.bottom + 6) + 'px';
    menu = { el: m, at };
    const all = [...m.querySelectorAll('button')];
    all[0].focus();
    m.addEventListener('keydown', (e) => { const i = all.indexOf(doc.activeElement); if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); all[(i + (e.key === 'ArrowDown' ? 1 : all.length - 1)) % all.length].focus(); } });
  }
  doc.addEventListener('pointerdown', (e) => { if (menu && !menu.el.contains(e.target) && !menu.at.contains(e.target)) hideMenu(); }, true);

  // Runs a call from a button: the button waits, and a refusal is told.
  async function act(b, run) {
    if (b) b.disabled = true;
    try { return await run(); } catch (e) { toast(e.message, true); return undefined; } finally { if (b) b.disabled = false; }
  }

  // ---- words ---------------------------------------------------------------------------------------------------------------------
  function when(t) {
    const d = new Date(t);
    if (!t || isNaN(d)) return '';
    const now = new Date(), day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime(), days = Math.round((day(now) - day(d)) / 864e5), clock = d.toLocaleTimeString('en', { hour: '2-digit', minute: '2-digit', hour12: false });
    return days === 0 ? 'Today, ' + clock : days === 1 ? 'Yesterday, ' + clock : d.toLocaleDateString('en', { day: 'numeric', month: 'short', year: d.getFullYear() === now.getFullYear() ? undefined : 'numeric' }) + ', ' + clock;
  }
  const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many || one + 's');
  const note = (text, kind) => el('div.hint' + (kind ? '.' + kind : ''), {}, icon(kind ? 'warn' : 'note'), el('div', {}, text));

  // ---- the state of the program, and the page that is shown --------------------------------------------------------------------------
  const pages = {};
  const App = { AUTHOR: 'is2baad | @i2b', UNOFFICIAL: 'An unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive.', call, on, el, icon, button, toast, dialog, close, ask, showMenu, act, when, plural, note, pages, state: null, page: '', busy: false,
    go: (name) => host.postMessage({ call: 'go', args: { page: name } }),
    studio: (o) => act(null, () => call('studio.open', o || {})),
    async refresh() { App.state = await call('state'); doc.body.classList.toggle('calm', !!App.state.settings['motion.calm']); return App.state; },
    async show(name) {
      const main = doc.getElementById('page'), mine = App.page = name || App.page, token = (App.token = {});
      try {
        await App.refresh();
        const made = await pages[mine]();
        if (App.token !== token) return;                                      // another page was asked meanwhile
        main.replaceChildren(made);
        if (name) main.scrollTop = 0;
      } catch (e) {
        if (App.token !== token) return;
        main.replaceChildren(el('div.wrap', {}, el('div.empty', {}, icon('warn'), el('h2', {}, 'This page could not be shown'), el('p', {}, e.message), el('div.acts', {}, button('Try again', () => App.show(mine), 'main'), button('Diagnostics', () => App.go('diagnostics'))))));
      }
    },
    set: (key, value) => act(null, async () => { App.state = await call('settings.set', { key, value }); doc.body.classList.toggle('calm', !!App.state.settings['motion.calm']); }),
  };
  root.App = App;

  on('page', (v) => { if (pages[v.name]) { if (layer.hidden) App.show(v.name); else if (App.page !== v.name) { close(); App.show(v.name); } } });
  on('say', (v) => toast(v.text, true));
  on('busy', () => toast('VCL is working on your game. The window can be closed in a moment.', true));
  let running = null;
  on('game', (v) => { const now = v.set + ' ' + v.running; if (running !== null && running !== now && layer.hidden && !menu && /^(home|settings)$/.test(App.page)) App.show(); running = now; });
  on('library', () => { if (/^(home|projects)$/.test(App.page) && layer.hidden && !menu && doc.visibilityState === 'visible') App.show(); });
  doc.addEventListener('visibilitychange', () => doc.body.classList.toggle('away', doc.hidden));
  root.addEventListener('blur', () => doc.body.classList.add('away'));
  root.addEventListener('focus', () => doc.body.classList.remove('away'));
  for (const t of ['dragover', 'drop']) doc.addEventListener(t, (e) => e.preventDefault());
  doc.addEventListener('DOMContentLoaded', () => host && host.postMessage({ call: 'ready' }));
})(self);
