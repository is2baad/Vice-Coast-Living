// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the shell around the editor (js/app.js). Panels that fold away, the Project menu, the command
// palette (Ctrl+K), figures that roll when they change, lists that arrive row after row.
// It adds no project logic: a command clicks a control of the page, or replays a shortcut the editor already has.
(function (root) {
  'use strict';

  // ---- the commands of the palette -------------------------------------------------------------------
  // click: the id of a control of index.html.  key: a shortcut of the editor, replayed as a key press.
  // ui: something of the shell itself.  keys: what is shown at the right of the line.
  const commands = [
    { group: 'Tools', label: 'Select and move', keys: 'V', key: { key: 'v' } },
    { group: 'Tools', label: 'Measure a distance', keys: 'M', key: { key: 'm' } },
    { group: 'Tools', label: 'Build a partition', keys: 'B', key: { key: 'b' } },
    { group: 'Tools', label: 'Put a window in an outer wall', keys: 'N', key: { key: 'n' } },
    { group: 'View', label: '2D plan', click: 'view-2d' },
    { group: 'View', label: '3D aerial view', click: 'view-air' },
    { group: 'View', label: 'Walk through the home', click: 'view-walk' },
    { group: 'View', label: 'Fit the home in view', keys: 'F', click: 'btn-fit' },
    { group: 'View', label: 'Show or hide the catalogue', keys: 'C', ui: 'left' },
    { group: 'View', label: 'Show or hide the inspector', keys: 'I', ui: 'right' },
    { group: 'View', label: 'Search the catalogue', keys: '/', ui: 'search' },
    { group: 'Edit', label: 'Undo', keys: 'Ctrl Z', click: 'btn-undo' },
    { group: 'Edit', label: 'Redo', keys: 'Ctrl Y', click: 'btn-redo' },
    { group: 'Edit', label: 'Select everything on this level', keys: 'Ctrl A', key: { key: 'a', ctrlKey: true } },
    { group: 'Edit', label: 'Duplicate the selection', keys: 'Ctrl D', key: { key: 'd', ctrlKey: true } },
    { group: 'Edit', label: 'Copy the selection', keys: 'Ctrl C', key: { key: 'c', ctrlKey: true } },
    { group: 'Edit', label: 'Paste', keys: 'Ctrl V', key: { key: 'v', ctrlKey: true } },
    { group: 'Edit', label: 'Turn the selection by 90°', keys: 'R', key: { key: 'r' } },
    { group: 'Edit', label: 'Turn the selection by 15°', keys: 'Shift R', key: { key: 'R', shiftKey: true } },
    { group: 'Edit', label: 'Put the selection on the floor', keys: 'End', key: { key: 'End' } },
    { group: 'Edit', label: 'Duplicate once more, by the same step', keys: 'Ctrl Shift D', key: { key: 'D', ctrlKey: true, shiftKey: true } },
    { group: 'Edit', label: 'Turn the selection to a typed angle', keys: 'A', key: { key: 'a' } },
    { group: 'Edit', label: 'Mirror the selection: left and right', keys: 'X', key: { key: 'x' } },
    { group: 'Edit', label: 'Mirror the selection: front and back', keys: 'Shift X', key: { key: 'X', shiftKey: true } },
    { group: 'Edit', label: 'Lock or unlock the selection', keys: 'K', key: { key: 'k' } },
    { group: 'Edit', label: 'Hide the selection for now', keys: 'H', key: { key: 'h' } },
    { group: 'Edit', label: 'Show everything that is hidden', keys: 'Shift H', key: { key: 'H', shiftKey: true } },
    { group: 'Edit', label: 'Put the selection against the nearest wall', keys: 'W', key: { key: 'w' } },
    { group: 'Edit', label: 'Put the selection on top of the piece underneath', keys: 'T', key: { key: 't' } },
    { group: 'Edit', label: 'Group the selection', keys: 'Ctrl G', key: { key: 'g', ctrlKey: true } },
    { group: 'Edit', label: 'Ungroup the selection', keys: 'Ctrl Shift G', key: { key: 'G', ctrlKey: true, shiftKey: true } },
    { group: 'Edit', label: 'Delete the selection', keys: 'Del', key: { key: 'Delete' } },
    { group: 'Edit', label: 'Clear the selection', keys: 'Esc', key: { key: 'Escape' } },
    { group: 'Plan', label: 'Snap to the walls and to neighbouring items', click: 'opt-magnet', toggle: true },
    { group: 'Plan', label: 'Keep moves on the grid', click: 'opt-grid', toggle: true },
    { group: 'Plan', label: 'Draw the grid lines', click: 'opt-show-grid', toggle: true },
    { group: 'Plan', label: 'Show the measures of the selection', click: 'opt-dims', toggle: true },
    { group: 'Plan', label: 'Show the dimensions along the sides of the home', click: 'opt-plan-dims', toggle: true },
    { group: 'Plan', label: 'Show the ceiling lights of the game', click: 'opt-plan-lamps', toggle: true },
    { group: 'Project', label: 'Auto Design: propose furnished homes', click: 'btn-auto' },
    { group: 'Project', label: 'New villa: several floors, a garden, a pool, a garage', click: 'btn-villa' },
    { group: 'Project', label: 'New garage or parking: private, residential, underground, outdoor, workshop', click: 'btn-garage' },
    { group: 'Project', label: 'Levels: preview a second level with a stair', click: 'btn-levels' },
    { group: 'Display', label: 'Full screen', click: 'btn-full' },
    { group: 'Display', label: 'Compact page', click: 'opt-compact', toggle: true },
    { group: 'Display', label: 'Hints at the bottom', click: 'opt-hints', toggle: true },
    { group: 'Display', label: 'Tour of the Studio', click: 'btn-tour' },
    { group: 'Display', label: 'Welcome page: where to begin', click: 'btn-welcome' },
    { group: 'Display', label: 'Presentation: the home alone on the screen', click: 'btn-cinema' },
    { group: 'Project', label: 'Save in this browser', keys: 'Ctrl S', click: 'btn-save' },
    { group: 'Project', label: 'My projects', click: 'btn-projects' },
    { group: 'Project', label: 'Open a project file…', click: 'btn-open' },
    { group: 'Project', label: 'New apartment: ready-made plans or an empty room', click: 'btn-new' },
    { group: 'Project', label: 'Export the project file', click: 'btn-export' },
    { group: 'Project', label: 'Print the plan, with the list of the furniture', click: 'btn-print' },
    { group: 'Project', label: 'Buildings: share a building between apartments', click: 'btn-buildings' },
    { group: 'Game', label: 'From the game: load the home as last exported', click: 'btn-from-game' },
    { group: 'Game', label: 'Send to the game', click: 'btn-to-game' },
    { group: 'Game', label: 'Backups', click: 'btn-backups' },
    { group: 'Game', label: 'Link the Studio with the game', click: 'btn-link' },
    { group: 'Help', label: 'Shortcuts and help', click: 'btn-help' },
  ];
  // The lines that match what was typed: every word must be in the line; a line that starts with it comes first.
  function search(list, text) {
    const words = String(text || '').toLowerCase().split(/\s+/).filter(Boolean);
    if (!words.length) return list.slice();
    const hay = (c) => (c.group + ' ' + c.label).toLowerCase();
    return list.filter((c) => words.every((w) => hay(c).includes(w)))
      .sort((a, b) => Number(b.label.toLowerCase().startsWith(words[0])) - Number(a.label.toLowerCase().startsWith(words[0])));
  }
  root.VCLShell = { commands, search };

  // Without a real page (the tests run the editor on a stand-in) there is nothing to dress.
  const doc = root.document;
  if (!doc || typeof doc.querySelector !== 'function' || !doc.body || !doc.body.classList || typeof doc.body.classList.contains !== 'function') return;
  const $ = (id) => doc.getElementById(id);
  const body = doc.body;
  const still = () => !!(root.matchMedia && root.matchMedia('(prefers-reduced-motion: reduce)').matches);
  const typing = (t) => !!t && /^(INPUT|SELECT|TEXTAREA)$/.test(t.tagName || '');
  const make = (tag, cls, text) => { const n = doc.createElement(tag); if (cls) n.className = cls; if (text !== undefined) n.textContent = text; return n; };
  const dialog = $('dialog'), palette = $('palette');

  // ---- panels: the catalogue and the inspector fold away, and the plan takes the room ------------------
  const UI = 'vcl-studio/ui';
  const ui = (() => { try { return JSON.parse(root.localStorage.getItem(UI)) || {}; } catch (e) { return {}; } })();
  function panels(change) {
    if (change) { ui[change] = !ui[change]; try { root.localStorage.setItem(UI, JSON.stringify(ui)); } catch (e) { /* not kept */ } }
    body.classList.toggle('no-left', !!ui.left); body.classList.toggle('no-right', !!ui.right);
    $('btn-catalogue').setAttribute('aria-pressed', String(!ui.left)); $('btn-inspector').setAttribute('aria-pressed', String(!ui.right));
  }
  panels();
  $('btn-catalogue').onclick = () => panels('left');
  $('btn-inspector').onclick = () => panels('right');
  // the plan is drawn again at its new size while a panel moves (the editor listens to "resize")
  if (root.ResizeObserver) {
    let w = 0, h = 0;
    new root.ResizeObserver((list) => {
      const r = list[0].contentRect;
      if (Math.abs(r.width - w) < 0.5 && Math.abs(r.height - h) < 0.5) return;
      w = r.width; h = r.height;
      root.dispatchEvent(new root.Event('resize'));
    }).observe($('stage'));
  }
  function searchCatalogue() {
    if (ui.left) panels('left');
    const s = $('search');
    s.focus(); s.select();
  }
  root.VCLShell.searchCatalogue = searchCatalogue;
  root.requestAnimationFrame(() => root.requestAnimationFrame(() => body.classList.add('ready')));

  // ---- the Project menu: closes when one of its lines is used, on a click elsewhere, on Esc ------------
  const menu = $('menu-project'), menus = [menu, $('menu-display'), $('plan-show'), $('view-opts')].filter(Boolean);
  for (const m of menus) {
    if (m.id !== 'view-opts') m.addEventListener('click', (e) => { if (e.target.closest && e.target.closest('.menu-pop button') && !e.target.closest('.seg')) m.open = false; });
    doc.addEventListener('pointerdown', (e) => { if (m.open && !m.contains(e.target)) m.open = false; });
  }

  // ---- dialogs: the cross does what the Cancel or Close button of the dialog does ---------------------
  $('dialog-x').onclick = () => {
    const first = $('dialog-buttons').querySelector('button');
    if (first && /^(Cancel|Close)$/.test(first.textContent)) first.click(); else dialog.close();
  };

  // a click on the dimmed page closes the dialog like its cross, but only when the press began there: not at the end of a selection
  // of text, and not for a dialog that asks to choose (one with something typed or changed in it stays)
  let outside = false, touched = false;
  dialog.addEventListener('pointerdown', (e) => { outside = e.target === dialog; });
  dialog.addEventListener('input', () => { touched = true; });
  dialog.addEventListener('close', () => { touched = false; });
  dialog.addEventListener('click', (e) => { if (e.target === dialog && outside && !touched) $('dialog-x').onclick(); outside = false; });

  // ---- the command palette ----------------------------------------------------------------------------
  const input = $('palette-input'), listBox = $('palette-list');
  let shown = [], at = 0, cursor = null;
  const control = (c) => (c.click ? $(c.click) : null);
  // the homes of the "Home" list and the categories of the catalogue are commands too
  function dynamic() {
    const out = [], sel = $('property');
    for (const o of Array.from(sel.options)) if (!o.selected) out.push({ group: 'Homes', label: 'Open ' + o.textContent, run: () => { sel.value = o.value; sel.dispatchEvent(new root.Event('change')); } });
    const lib = root.VCLStudio && root.VCLStudio.library;
    for (const name of (lib ? lib.recent() : [])) out.push({ group: 'Recent projects', label: 'Open ' + name, run: () => lib.open(name) });
    for (const b of Array.from($('cats').querySelectorAll('button'))) out.push({ group: 'Catalogue', label: 'Show ' + b.textContent.replace(/^♥\s*/, ''), run: () => { if (ui.left) panels('left'); b.click(); } });
    return out;
  }
  const available = (c) => { const n = control(c); return !c.click || (!!n && !n.hidden); };
  const enabled = (c) => { const n = control(c); return !n || !n.disabled; };
  function run(c) {
    if (!c || !enabled(c)) return;
    palette.close();
    // after the palette has left: the editor ignores the keyboard while a dialog is open, and the focus is back
    root.setTimeout(() => {
      if (c.run) c.run();
      else if (c.click) control(c).click();
      else if (c.key) doc.dispatchEvent(new root.KeyboardEvent('keydown', Object.assign({ code: '', bubbles: true, cancelable: true }, c.key)));
      else if (c.ui === 'search') searchCatalogue();
      else if (c.ui) panels(c.ui);
    }, 0);
  }
  function move(to, glide) {
    const rows = Array.from(listBox.querySelectorAll('.pal-item'));
    if (!rows.length) { if (cursor) cursor.style.opacity = '0'; return; }
    at = Math.max(0, Math.min(rows.length - 1, to));
    rows.forEach((r, i) => r.setAttribute('aria-selected', String(i === at)));
    const r = rows[at];
    if (glide === false) cursor.style.transition = 'none';
    cursor.style.opacity = '1'; cursor.style.height = r.offsetHeight + 'px'; cursor.style.transform = 'translateY(' + r.offsetTop + 'px)';
    if (glide === false) { void cursor.offsetHeight; cursor.style.transition = ''; }
    if (r.scrollIntoView) r.scrollIntoView({ block: 'nearest' });
  }
  function render() {
    shown = search(commands.filter(available).concat(dynamic()), input.value).slice(0, 80);
    cursor = make('div', 'pal-cursor');
    const kids = [cursor];
    let group = null;
    shown.forEach((c, i) => {
      if (!input.value.trim() && c.group !== group) { group = c.group; kids.push(make('div', 'pal-group', group)); }
      const row = make('div', 'pal-item');
      row.setAttribute('role', 'option'); row.style.setProperty('--i', String(Math.min(i, 14)));
      if (!enabled(c)) row.setAttribute('aria-disabled', 'true');
      row.appendChild(make('span', 'what', (input.value.trim() ? c.group + ' · ' : '') + c.label));
      const n = control(c);
      if (c.toggle && n) row.appendChild(make('span', 'muted', n.checked ? 'on' : 'off'));
      if (c.keys) { const k = make('span', 'keys'); c.keys.split(' ').forEach((p) => k.appendChild(make('kbd', '', p))); row.appendChild(k); }
      row.addEventListener('pointermove', () => { if (at !== i) move(i); });
      row.addEventListener('click', () => run(c));
      kids.push(row);
    });
    if (!shown.length) kids.push(make('div', 'pal-empty', 'No action matches.'));
    listBox.replaceChildren(...kids);
    listBox.scrollTop = 0;
    move(0, false);
  }
  function openPalette() {
    if (palette.open || dialog.open || typeof palette.showModal !== 'function') return;
    if (menu) menu.open = false;
    input.value = '';
    palette.showModal();
    render();
    input.focus();
  }
  input.addEventListener('input', render);
  input.addEventListener('keydown', (e) => {
    e.stopPropagation();
    if (e.key === 'ArrowDown') { e.preventDefault(); move(at + 1); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); move(at - 1); }
    else if (e.key === 'PageDown') { e.preventDefault(); move(at + 8); }
    else if (e.key === 'PageUp') { e.preventDefault(); move(at - 8); }
    else if (e.key === 'Enter') { e.preventDefault(); run(shown[at]); }
    else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); palette.close(); }
  });
  palette.addEventListener('click', (e) => { if (e.target === palette) palette.close(); });      // a click on the dimmed page
  $('btn-palette').onclick = openPalette;

  // ---- keyboard of the shell (the editor keeps its own shortcuts) ---------------------------------------
  doc.addEventListener('keydown', (e) => {
    if (!e.isTrusted) return;                                    // a shortcut replayed by the palette
    const opened = e.key === 'Escape' && !dialog.open && !palette.open ? menus.find((m) => m.open) : null;
    if (opened) {                                                // Esc closes the menu, and only that; the focus goes back to its button
      opened.open = false; e.preventDefault(); e.stopPropagation();
      const s = opened.querySelector('summary'); if (s) s.focus();
      return;
    }
    if ((e.ctrlKey || e.metaKey) && !e.shiftKey && !e.altKey && e.key.toLowerCase() === 'k') { e.preventDefault(); if (palette.open) palette.close(); else openPalette(); return; }
    if (e.ctrlKey || e.metaKey || e.altKey || typing(e.target) || dialog.open || palette.open || body.getAttribute('data-mode') === 'walk') return;
    if (e.key === '/') { e.preventDefault(); searchCatalogue(); }
    else if (e.key.toLowerCase() === 'c') panels('left');
    else if (e.key.toLowerCase() === 'i') panels('right');
  }, true);

  // ---- figures that roll into place when they change ----------------------------------------------------
  function roller(el) {
    if (!el || !root.MutationObserver) return;
    let last = el.textContent;
    new root.MutationObserver(() => {
      const now = el.textContent;
      if (now === last) return;
      const a = last.match(/\d+|\D+/g) || [], b = now.match(/\d+|\D+/g) || [];
      last = now;
      if (still() || a.length !== b.length) return;
      const kids = [];
      let any = false;
      b.forEach((tok, i) => {
        if (!/^\d/.test(tok) || !/^\d/.test(a[i]) || tok === a[i]) { kids.push(doc.createTextNode(tok)); return; }
        const way = Number(tok) > Number(a[i]) ? 'up' : 'down', old = a[i].padStart(tok.length, ' ');
        tok.split('').forEach((ch, j) => {
          const s = make('span', 'roll' + (ch !== old[j] ? ' ' + way : ''), ch);
          if (ch !== old[j]) s.style.animationDelay = (tok.length - 1 - j) * 35 + 'ms';
          kids.push(s);
        });
        any = true;
      });
      if (any) el.replaceChildren(...kids);
    }).observe(el, { childList: true, characterData: true, subtree: true });
  }
  ['st-count', 'st-zoom', 'st-area', 'st-grid', 'cat-count'].forEach((id) => roller($(id)));

  // ---- lists arrive row after row, but only when what they show has changed -----------------------------
  const sigs = new root.WeakMap();
  function reveal(list) {
    if (!list) return;
    const kids = list.children, n = kids.length;
    const sig = n + '|' + (n ? kids[0].textContent : '') + '|' + (n ? kids[n - 1].textContent : '');
    // the same list, or more rows under the ones already there: nothing arrives again
    const last = sigs.get(list), more = last && last.first === kids[0] && last.n <= n;
    if (last && (last.sig === sig || more)) list.removeAttribute('data-reveal'); else list.setAttribute('data-reveal', '');
    sigs.set(list, { sig, first: kids[0], n });
  }
  if (root.MutationObserver) {
    const entries = $('entries');
    new root.MutationObserver(() => reveal(entries)).observe(entries, { childList: true });
    reveal(entries);
    new root.MutationObserver(() => reveal($('dialog-body').querySelector('.blist'))).observe($('dialog-body'), { childList: true, subtree: true });

    // the inspector settles in when the selection becomes another one (never while a piece is dragged or typed)
    const inspector = $('inspector');
    let shownKey = null;
    new root.MutationObserver(() => {
      const first = inspector.firstElementChild, key = first ? first.className + '|' + first.textContent : '';
      if (key === shownKey) return;
      shownKey = key;
      if (!still() && inspector.animate) inspector.animate([{ opacity: 0, transform: 'translateY(8px)' }, { opacity: 1, transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.2, .8, .2, 1)' });
    }).observe(inspector, { childList: true });
  }

  // ---- the preview card shows while the pointer is on the catalogue list (for browsers without :has) ------
  $('entries').addEventListener('pointerenter', () => body.classList.add('previewing'));
  $('entries').addEventListener('pointerleave', () => body.classList.remove('previewing'));

  // ---- a soft light follows the pointer over the lines of the lists ------------------------------------
  doc.addEventListener('pointermove', (e) => {
    const t = e.target && e.target.closest ? e.target.closest('.entry, .bsite, .lcard') : null;
    if (!t) return;
    const r = t.getBoundingClientRect();
    t.style.setProperty('--mx', Math.round(e.clientX - r.left) + 'px'); t.style.setProperty('--my', Math.round(e.clientY - r.top) + 'px');
  }, { passive: true });
})(typeof self !== 'undefined' ? self : this);
