// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the first minute. A short welcome (what this is, the way through it, where to begin), shown once and opened
// again from Display or Help; the card an empty home shows on the plan; and how to link the Studio with the game.
// js/app.js gives what the page can do; nothing here changes a project by itself.
(function (root) {
  'use strict';

  const KEY = 'vcl-studio/welcome';
  // the example behind the first welcome: one of the ready-made plans (P.Plans)
  const EXAMPLE = 'signature';
  const STEPS = [
    ['Start', 'Open a ready-made home, or an empty room of your size.'],
    ['Draw', 'Partitions, doors and windows, on a plan with real metres.'],
    ['Furnish', 'Drag pieces from the catalogue. Everything snaps into place.'],
    ['Look', 'Turn round your home in 3D, or walk through it.'],
    ['Check', 'The Studio points out what overlaps or blocks the way.'],
    ['Send', 'With the game closed, send the plan, then import it in your home.'],
  ];
  const ICONS = {
    gallery: 'M4 19V9l7-5 7 5v10zM9 19v-6h4v6', auto: 'M11 3l1.8 5.2L18 10l-5.2 1.8L11 17l-1.8-5.2L4 10l5.2-1.8zM17.5 15.5l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z',
    room: 'M4 4h14v14H4zM4 11h6M13 11h5M10 18v-4', draw: 'M3 5h16v12H3zM3 9h16M3 13h16M8.5 5v4M13.5 5v4M11 9v4M6 13v4M16 13v4', place: 'M4 12v-2a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v2M3 12h16v4H3zM5 16v2M17 16v2',
  };
  const icon = (doc, d) => {
    if (!doc.createElementNS) return null;
    const s = doc.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = doc.createElementNS('http://www.w3.org/2000/svg', 'path');
    s.setAttribute('viewBox', '0 0 22 22'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', d); s.appendChild(p);
    return s;
  };

  // o: { el, dialog, close, store, image(id) -> the picture of a ready-made plan, go: { gallery, auto (or null), room, example, tour, draw, place } }
  function start(o) {
    const { el, dialog, close, store, go } = o, doc = root.document;
    const choice = (key, name, text, run, main) => el('button', { type: 'button', class: 'wchoice' + (main ? ' main' : ''), onclick: () => { close(); run(); } }, [icon(doc, ICONS[key]), el('b', { text: name }), el('span', { text })]);

    // `first`: on a first visit, with the example open behind.
    function show(first) {
      store.set(KEY, { seen: true });
      const picture = o.image ? o.image(EXAMPLE) : '';
      dialog([
        el('h3', { text: 'Welcome to VCL Studio' }),
        el('div', { class: 'wtop' }, [
          el('div', {}, [el('p', { class: 'wlead', text: 'Design the homes you own in Vice Coast Living: draw them, furnish them, walk through them, then send them to the game.' }),
            el('ol', { class: 'wsteps' }, STEPS.map(([name, text]) => el('li', {}, [el('b', { text: name }), el('span', { text })])))]),
          picture ? el('figure', { class: 'wshow' }, [el('img', { src: picture, alt: 'The plan of a furnished home' }), el('button', { type: 'button', text: 'See this one in 3D', onclick: () => { close(); go.example(first); } })]) : null]),
        el('h3', { text: 'Where do you want to begin?' }),
        el('div', { class: 'wchoices' }, [
          choice('gallery', 'A ready-made home', 'Furnished plans, from a studio to a penthouse. Change anything.', go.gallery, true),
          go.auto ? choice('auto', 'Auto Design', 'Say the size, the rooms and the style. It proposes furnished homes.', go.auto) : null,
          choice('room', 'An empty room', 'Your own measures. Then draw the partitions and furnish.', go.room)]),
        el('div', { class: 'hint', text: 'Furniture is drawn here as simplified volumes: the sizes are the real ones, the game shows its own models. Everything stays on this computer.' }),
      ], [{ label: 'Take the tour', run: go.tour }, { label: first ? 'Skip' : 'Close' }], 'welcome');
    }

    // What an empty home proposes, on the plan. s: { empty, mode, tool, busy }
    const card = doc.getElementById('empty-card');
    let shut = null, home = null, made = false;             // the home it was closed for, the one open now
    function empty(s) {
      if (!card) return;
      home = s.home;
      const on = s.empty && s.mode === '2d' && s.tool === 'select' && shut !== s.home;
      if (on && !made) {
        made = true;
        card.replaceChildren(el('div', { class: 'ehead' }, [el('b', { text: 'This home is empty' }), el('button', { type: 'button', class: 'tiny ghost', text: '×', title: 'Close', 'aria-label': 'Close', onclick: () => { shut = home; card.hidden = true; } })]),
          el('div', { class: 'eacts' }, [
            el('button', { type: 'button', class: 'accent', text: 'Open a furnished plan', title: 'Ready-made homes, to change as you like', onclick: go.gallery }),
            el('button', { type: 'button', text: 'Draw a partition', title: 'Press and drag on the plan (B)', onclick: go.draw }),
            el('button', { type: 'button', text: 'Add furniture', title: 'Search the catalogue, then drag a piece onto the plan (/)', onclick: go.place })]));
      }
      card.hidden = !on;
    }
    return { show, empty, seen: () => !!store.get(KEY, null) };
  }

  // How to link the Studio with the game. why: 'file' (the page was opened as a file), 'unset', 'missing' or 'down'.
  const LINK = {
    file: ['This page was opened as a file, without its link to the game.', ['Close this page.', 'In the "studio" folder, double-click Start-VCL-Studio.cmd (it needs Python 3.8 or later).', 'The Studio opens again, with "Send to the game".']],
    unset: ['The Studio does not know where your game is.', ['Run the VCL installer: it tells the Studio where the game is.', 'Or, without the installer: drop the file  scripts\\.data\\vcl.json  of your game folder on Start-VCL-Studio.cmd, in the "studio" folder (the game makes that file the first time it runs with VCL). It is remembered.', 'Close the black window of the Studio, then start the Studio again.']],
    missing: ['The game has not written its exchange file yet.', ['Start the game once with VCL, load a save, then quit the game.', 'Come back here and click "Try again".', 'If the game was moved: drop its file  scripts\\.data\\vcl.json  on Start-VCL-Studio.cmd, in the "studio" folder.']],
    down: ['The small program behind this page has stopped.', ['Start the Studio again with Start-VCL-Studio.cmd, and leave its black window open.', 'Come back here and click "Try again". Your plan is kept in this browser.']],
  };
  function linkBody(el, why) {
    const [title, steps] = LINK[why] || LINK.unset;
    return [el('h3', { text: 'Link the Studio with the game' }), el('div', { class: 'note warn', text: title }), el('ol', { class: 'lsteps' }, steps.map((t) => el('li', { text: t }))),
      el('div', { class: 'note', text: 'You do not need the link to design: everything else works. "Export" keeps a plan as a file, to send later or to pass on.' })];
  }

  root.VCLWelcome = { start, linkBody, STEPS, LINK, KEY, EXAMPLE };
})(typeof self !== 'undefined' ? self : this);
