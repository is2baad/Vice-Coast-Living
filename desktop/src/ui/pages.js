// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Home, My Properties, Backups, Updates, Settings, Diagnostics, and the way through an installation.
(function (root) {
  'use strict';
  const App = root.App, { el, icon, button, call, toast, dialog, close, ask, act, when, plural, note, pages } = App;
  const STEPS_LEFT = { nogame: 'Choose the game', notinstalled: 'Install', damaged: 'Repair', halfway: 'Finish the installation', byhand: 'Repair' };
  const SAVES = 'Your homes live inside your story saves. If you load a story and save it while VCL is not installed, that save can lose your homes for good, even if you install VCL again.';

  // ---- installing, step by step ---------------------------------------------------------------------------------------------
  const steps = (n) => el('div.steps', { 'aria-label': 'Step ' + n + ' of 4' }, [1, 2, 3, 4].map((i) => el('i' + (i <= n ? '.on' : ''))));
  async function guide() {
    const found = [], bare = [];
    const s = App.state.game ? App.state : await App.refresh();
    if (s.game) return ready();
    const list = el('div'), next = button('Continue', null, 'main');
    let chosen = null;
    next.disabled = true;
    const choose = (path) => { chosen = path; next.disabled = false; list.replaceChildren(...found.map((p) => el('button.pick' + (p === chosen ? '.is' : ''), { onclick: () => choose(p) }, icon('folder'), el('span', {}, p, bare.includes(p) ? el('span.soft.small', {}, ' (VISE is not there yet)') : null)))); };
    next.addEventListener('click', () => act(next, async () => { try { if (await App.settle(await call('game.use', { path: chosen }))) ready(); else guide(); } catch (e) { App.folderRefused(e, guide); } }));
    dialog([steps(1), el('h2', {}, 'Where is your game?'), el('p', {}, 'The folder of the program that you start to play. VCL runs on VISE, a script extender that is in that folder: if it is not there yet, the next page can install it. Nothing is written now.'), list],
      [el('button.plain.left', { onclick: later }, 'Use the Studio only'), button('Choose a folder', (e) => act(e.currentTarget, () => App.pickGame(ready))), next], { label: 'Where is your game?', wide: true });
    list.append(el('p.soft', {}, 'Looking on your disks…'));
    try { found.push(...(await call('game.find'))); if (!found.length) { bare.push(...(await call('game.launchers'))); found.push(...bare); } } catch (e) { /* the choice by hand is there */ }
    if (!list.isConnected) return;
    if (found.length === 1) choose(found[0]); else if (found.length) choose(null), (next.disabled = true); else list.replaceChildren(note('No game was found in the usual places. Choose the folder of the program that you start to play. VCL checks it, and can install VISE there.'), el('p', {}, el('button.link', { onclick: () => act(null, () => call('page.open', { which: 'vise-releases' })) }, 'Official releases of VISE')));
  }
  async function later() { close(); await App.set('welcome.done', true); App.show(); }

  async function ready() {
    const s = App.state, g = s.game, m = s.mod, bad = g.viseBad;
    if (bad || g.viseCut) return App.vise(ready);
    const again = m.state !== 'notinstalled', rows = [
      'The files of VCL ' + s.packaged + ' go in the "scripts" folder of the game. Nothing else is replaced: not the game, not VISE, not your other mods.',
      again ? 'The version that is there is copied first, with what VCL keeps. Backups can bring it back.' : 'Your saves are not touched.',
      'If anything stops half way, what was there comes back.'];
    const start = button(m.state === 'halfway' ? 'Finish' : m.update ? 'Update' : again ? 'Repair' : 'Install', work, 'main');
    start.disabled = bad || g.running === true;
    const box = [steps(2), el('h2', {}, again ? 'Ready to put VCL ' + s.packaged + ' in place' : 'Ready to install'), el('p', {}, g.path), el('ul', {}, rows.map((t) => el('li', {}, t)))];
    if (g.viseState !== 'fine') box.push(note(g.vise, 'warn'));
    if (g.viseUpdate) box.push(note([g.noGarages ? g.vise + '. ' : g.vise + ' is enough for VCL ' + s.packaged + '. ', el('button.link', { onclick: () => App.vise(ready) }, 'Look at VISE ' + g.viseUpdate)]));
    if (g.viseDown) box.push(note(['If the game stays on a black screen with this VISE, you can go back. ', el('button.link', { onclick: () => App.vise(ready) }, 'Look at VISE ' + g.viseDown)]));
    if (m.newer) box.push(note('The game has VCL ' + m.version + ', newer than this copy of VCL Desktop. Going back can lose what the newer version keeps in your saves.', 'warn'));
    if (g.running === true) box.push(note('The game is running. Close it, then continue.', 'warn'));
    dialog(box, [el('button.plain.left', { onclick: () => { close(); } }, 'Not now'), g.running === true ? button('Look again', async () => { await App.refresh(); ready(); }) : null, start], { label: 'Ready', wide: true });
  }
  async function work() {
    const bar = el('i'), text = el('p', {}, 'Starting');
    dialog([steps(3), el('h2', {}, 'Installing'), text, el('div.bar', { role: 'progressbar', 'aria-label': 'Progress' }, bar), el('p.soft.small', {}, 'It takes a few seconds. Leave the game closed.')], [], { locked: true, label: 'Installing', wide: true });
    progress = (v) => { bar.style.width = Math.round(v.part * 100) + '%'; text.textContent = v.text; };
    try {
      const r = await call('mod.install');
      await App.set('welcome.done', true);
      await App.refresh();
      dialog([steps(4), el('h2', {}, 'VCL ' + r.version + ' is in your game'), el('p', {}, 'Start the game the way you always do. In the story, open the VCL app: it shows your first steps.'), ...r.notes.map((t) => note(t)), r.backup ? el('p.soft.small', {}, 'The version that was there is kept (' + r.backup + ').') : null],
        [button('Open the Studio', () => { close(); App.studio(); }), button('Done', () => { close(); App.show(); }, 'main')], { label: 'Done', wide: true });
    } catch (e) {
      dialog([el('h2', {}, 'The installation stopped'), ...e.message.split('\n').map((t) => el('p', {}, t))], [button('Close', () => { close(); App.show(); }), button('Try again', async () => { await App.refresh(); ready(); }, 'main')], { label: 'Stopped', wide: true });
    }
  }
  // ---- a new version of VCL: downloaded and checked while the player looks, then VCL closes and opens again ----
  App.update = async () => {
    const u = App.state.updates, m = App.state.mod;
    if (!u.newer || !u.ready) { App.go('updates'); return; }
    const yes = await ask('Update to VCL ' + u.newer + '?', [
      el('ul', {}, ['VCL downloads ' + u.ready + ' from its page on GitHub, and checks that the file is exactly the published one.', 'Then VCL closes, replaces itself and opens again. Your projects, settings and copies stay.', m.state === 'installed' ? 'VCL in your game is updated too, after a copy of what is there. Leave the game closed.' : null].filter(Boolean).map((t) => el('li', {}, t))),
      note('VCL is not signed yet, so Windows may ask before it starts the new version. If your antivirus stops it, leave it on: nothing is lost, and you keep the version you have.')], 'Update', { wide: true });
    if (!yes) return;
    const bar = el('i'), text = el('p', {}, 'Starting');
    dialog([el('h2', {}, 'Getting VCL ' + u.newer), text, el('div.bar', { role: 'progressbar', 'aria-label': 'Progress' }, bar), el('p.soft.small', {}, 'Nothing is replaced until the whole file is here and checked.')],
      [button('Cancel', (e) => { e.currentTarget.disabled = true; call('updates.cancel').catch(() => {}); })], { locked: true, label: 'Getting the update', wide: true });
    updating = (v) => { bar.style.width = Math.round(v.part * 100) + '%'; text.textContent = v.text; };
    try {
      const got = await call('updates.start');
      dialog([el('h2', {}, 'VCL closes now'), el('p', {}, 'It opens again by itself with version ' + got.version + ', after a few seconds.')], [], { locked: true, label: 'VCL closes now' });
      await call('updates.apply');
    } catch (e) {
      dialog([el('h2', {}, 'The update did not start'), el('p', {}, e.message)], [button('Open the release page', () => act(null, () => call('page.open', { which: 'releases' }))), button('Close', () => { close(); App.show(); }, 'main')], { label: 'The update did not start', wide: true });
    } finally { updating = null; }
  };
  let updating = null;
  App.on('updating', (v) => { if (updating) updating(v); });

  let progress = null;
  App.on('progress', (v) => { if (progress) progress(v); });
  App.guide = guide;

  // ---- home -------------------------------------------------------------------------------------------------------------------------
  function modFact() {
    const s = App.state, m = s.mod;
    const words = { nogame: ['Not linked', 'The Studio works without a game. Choose yours to live in what you draw.'], notinstalled: ['Not installed yet', 'VCL ' + s.packaged + ' is ready to install.'], installed: ['VCL ' + m.version, m.update ? 'VCL ' + s.packaged + ' is ready to replace it.' : m.newer ? 'Newer than this copy of VCL Desktop.' : 'Installed, all files in order.'],
      damaged: ['VCL ' + m.version + ' needs a repair', plural((m.wrong || []).length, 'file') + ' missing or changed.'], halfway: ['Installation stopped half way', 'VCL is switched off in the game until it is finished.'], byhand: ['Files copied by hand', 'A repair puts version ' + s.packaged + ' in order.'] }[m.state];
    const kind = m.state === 'installed' ? 'good' : /damaged|halfway/.test(m.state) ? 'bad' : 'note', todo = m.update ? 'Update' : STEPS_LEFT[m.state];
    return el('div.fact', {}, icon('home'), el('h3', {}, el('span.dot.' + kind), words[0]), el('p', {}, words[1]), todo ? el('div.act', {}, button(todo, guide, m.state === 'nogame' ? '' : 'main')) : null);
  }
  function gameFact() {
    const g = App.state.game, lost = App.state.lost;
    if (!g) return el('div.fact', {}, icon('game'), el('h3', {}, 'Your game'), el('p', {}, lost ? 'The folder ' + lost + ' is not there any more, or has no VISE.' : 'No folder chosen.'), el('div.act', {}, button('Choose the folder', () => App.pickGame(() => App.show()))));
    if (g.viseBad || g.viseCut) return el('div.fact', {}, icon('game'), el('h3', {}, el('span.dot.bad'), g.viseCut ? 'VISE is switched off' : 'VISE is needed'), el('p', {}, g.viseCut ? 'A change of VISE was stopped half way. Mods do not start for now.' : g.vise + ' VCL runs on it.'), el('div.act', {}, button(g.viseCut ? 'See what to do' : 'Look at VISE', () => App.vise(), 'main')));
    return el('div.fact', {}, icon('game'), el('h3', {}, el('span.dot.' + (g.running === null ? 'note' : g.running ? 'note' : 'good')), g.running === null ? 'Game state unknown' : g.running ? 'Game running' : 'Game closed'), el('p', {}, g.vise + (g.linked ? '. Linked with the Studio.' : '. Start the game once to link the Studio.')), el('div.act', {}, button('Open game folder', () => act(null, () => call('folder.open', { which: 'game' }))), g.viseUpdate ? button('VISE ' + g.viseUpdate, () => App.vise()) : g.viseDown ? button('Black screen?', () => App.vise()) : null));
  }
  function backupFact() {
    const b = App.state.backup, g = App.state.game;
    return el('div.fact', {}, icon('shield'), el('h3', {}, b ? 'Last copy: ' + when(b.at) : 'No copy yet'), el('p', {}, b ? b.size + (b.saves ? ', with your story saves' : ', without your story saves') : g ? 'Keep one before you try something new.' : 'Copies start once a game is chosen.'), el('div.act', {}, button('Backups', () => App.go('backups'))));
  }
  pages.home = () => {
    const h = new Date().getHours(), hello = h < 5 || h >= 18 ? 'Good evening' : h < 12 ? 'Good morning' : 'Good afternoon', cards = App.library.cards(), last = cards[0];
    const art = el('div.hero'), say = el('div.say', {}, el('div.hello', {}, hello + '. VCL ' + App.state.version), el('h1', {}, last ? 'Your homes are waiting.' : 'Your first home starts here.'),
      el('p.lead', {}, last ? 'Pick up "' + last.name + '" where you left it, or draw something new by the bay.' : 'Draw it, furnish it, walk through it. Then live in it, in Vice City.'),
      el('div.acts', {}, last ? button('Continue "' + (last.name.length > 26 ? last.name.slice(0, 25) + '…' : last.name) + '"', () => App.studio({ name: last.name }), 'main big', 'play') : null, button('Open the Studio', () => App.studio(), (last ? 'glass' : 'main') + ' big', 'studio')));
    art.innerHTML = root.VCLScene.draw();                                     // our own drawing, numbers only
    art.append(say);
    const body = el('div.home', {}, el('div.facts', {}, modFact(), gameFact(), backupFact()));
    const u = App.state.updates;
    if (u.newer) body.append(el('div.hint', {}, icon('in'), el('div', {}, 'VCL ' + u.newer + ' is available. ', u.ready ? el('button.link', { onclick: () => App.update() }, 'Update') : null, u.ready ? ' or ' : null, el('button.link', { onclick: () => App.go('updates') }, 'see what is new'))));
    body.append(el('div.head', {}, el('h2', {}, 'Recent projects'), el('div.gap'), cards.length ? button('All projects', () => App.go('projects'), 'plain') : null));
    body.append(cards.length ? el('div.grid', {}, cards.slice(0, 4).map(App.library.card)) : el('div.empty', {}, icon('studio'), el('h2', {}, 'Nothing drawn yet'), el('p', {}, 'The Studio opens with ready-made homes, from a small room to a penthouse. Change anything, and save: your plans appear here.')));
    return el('div', {}, art, body);
  };

  // ---- my properties: only what the game wrote ------------------------------------------------------------------------------------------
  pages.homes = async () => {
    const top = el('div.top', {}, el('div', {}, el('h1', {}, 'My Properties'), el('p', {}, 'What the game last wrote about your homes. This page only reads.')), el('div.acts', {}, button('Read again', () => App.show(), '', 'again')));
    const page = el('div.wrap', {}, top), h = await call('homes');
    const nothing = (title, text, ...b) => { page.append(el('div.empty', {}, icon('building'), el('h2', {}, title), el('p', {}, text), el('div.acts', {}, b))); return page; };
    if (h.state === 'nogame') return nothing('No game linked', 'Choose the folder of your game: the homes you own or prepare with VCL appear here.', button('Choose the game', guide, 'main'));
    if (h.state === 'nothing') return nothing('The game has written nothing yet', 'Start the game with VCL, open the VCL app once, then quit. Your homes appear here after that.');
    const cards = [], used = new Set(), place = (id) => { const p = h.places[id]; return p ? p.name + (p.district ? ', ' + p.district : '') : null; };
    const make = (id, name, rows, project) => {
      const pic = project ? App.library.picture('game ' + id + h.changed, project) : el('span.pic', {}, icon('building'));
      return el('article.prop', {}, pic, el('div.txt', {}, el('h3', {}, name), el('dl', {}, rows.filter((r) => r && r[1]).map(([k, v]) => [el('dt', {}, k), el('dd', {}, v)]))));
    };
    const plan = (id) => { used.add(id); return h.exported[id] || h.waiting[id] || null; };
    const facts = (id, p) => [p ? ['Furniture', plural(p.items.length, 'piece')] : null, h.waiting[id] ? ['Sent by you', 'Waits for the game'] : null];
    for (const [id, r] of Object.entries(h.homes)) {
      const p = plan(id), meters = (v) => String(v / 100);
      cards.push(make(id, r.name || 'Home ' + id.split('.')[1], [['Place', r.site ? place(r.site) || 'A building of the city' : 'A door in the city'], ['Size', meters(r.w) + ' × ' + meters(r.d) + ' m'], ['State', r.owned ? 'Yours' : 'Not bought'], ...facts(id, p), h.orders[id] ? ['New size asked', h.orders[id].split('x').map(meters).join(' × ') + ' m'] : null], p));
    }
    for (const [id, p] of [...Object.entries(h.exported), ...Object.entries(h.waiting)]) if (!used.has(id)) { used.add(id); const a = App.library.area(p); cards.push(make(id, p.property.name || id, [['Place', place(id.split('@')[0])], ['Area', a ? a + ' m²' : null], ...facts(id, p)], p)); }
    if (!cards.length) return nothing('No home to show yet', 'In the game, buy or place a home with VCL, or export its plan from the VCL app. It appears here after you quit.');
    if (h.trial) page.append(note('The game is in trial mode: these are the homes of the trial, not of your story.'));
    page.append(el('div.props', {}, cards), note('Values, rents, tenants and works are kept inside your story saves, which VCL Desktop does not open. The VCL app in the game shows them. Last written: ' + when(h.changed) + '.'));
    return page;
  };

  // ---- backups ---------------------------------------------------------------------------------------------------------------------------------
  const REASONS = { manual: 'Made by you', 'before-vise': 'Before VISE was changed', 'before-update': 'Before an update', 'before-repair': 'Before a repair', 'before-restore': 'Before a restore' };
  function stampOf(name) { const m = /(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})/.exec(name); return m ? when(new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +m[6])) : name; }
  pages.backups = async () => {
    const l = await call('backups.list'), s = App.state, line = (title, text, ...acts) => el('div.line', {}, el('div.grow', {}, el('h3', {}, title), el('p', {}, text)), el('div.acts', {}, acts));
    const create = button('Make a copy now', (e) => act(e.currentTarget, async () => { const b = await call('backups.create'); toast('Copy made: ' + b.size + '.'); App.show(); }), 'main', 'shield');
    create.disabled = !s.game;
    const page = el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'Backups'), el('p', {}, 'Copies of what you care about, on this computer. Before anything is put back, what is there now is copied too.')), el('div.acts', {}, button('Open the folder', () => act(null, () => call('folder.open', { which: 'backups' })), '', 'folder'), create)));
    if (l.damaged) page.append(note('The file that links the game and the Studio (vcl.json) is damaged. Put back one of the copies below while the game is closed.', 'bad'));
    // the data
    const data = el('section.section', {}, el('h2', {}, 'Your homes and saves'), el('p', {}, s.saves ? 'Each copy holds vcl.json and the folder of your story saves.' : 'Each copy holds vcl.json. Your homes themselves live in your story saves: say where their folder is, and they are copied too.'));
    if (s.game && !s.saves) data.append(note(['The folder of your story saves is not set. ', el('button.link', { onclick: () => act(null, async () => { if (await call('saves.pick')) App.show(); }) }, 'Choose it')], 'warn'), el('div', { style: 'height:14px' }));
    data.append(l.data.length ? el('div.lines', {}, l.data.map((b) => line(when(b.at), [REASONS[b.reason] || b.reason, b.size, b.saves ? plural(b.saves, 'save file') : 'no saves', b.vcl ? 'VCL ' + b.vcl : null].filter(Boolean).join(' · '),
      button('Restore', () => restore(b)), dots([{ icon: 'good', text: 'Check it', run: () => act(null, async () => { const w = await call('backups.verify', { id: b.id }); toast(w.length ? 'This copy is damaged: ' + w[0] : 'This copy is whole.', w.length > 0); }) }, { icon: 'out', text: 'Export', run: () => act(null, async () => { if (await call('backups.export', { id: b.id })) toast('Copy exported.'); }) }, null,
        { icon: 'bin', text: 'Delete', bad: true, run: async () => { if (await ask('Delete this copy?', 'It goes to the recycle bin of Windows.', 'Delete', { bad: true })) act(null, async () => { await call('backups.delete', { id: b.id }); App.show(); }); } }])))) : el('div.empty', {}, icon('shield'), el('h2', {}, 'No copy yet'), el('p', {}, s.game ? 'VCL makes one before each update, repair and restore. You can make one at any time.' : 'Choose the folder of your game first.')));
    page.append(data);
    // the projects
    page.append(el('section.section', {}, el('h2', {}, 'Your projects'), el('p', {}, 'While you work in the Studio, a copy of your library is kept. Putting one back adds the projects it holds and replaces none.'),
      l.library.length ? el('div.lines', {}, l.library.slice(0, 6).map((c) => line(stampOf(c.name), c.size, button('Bring back', (e) => act(e.currentTarget, async () => {
        const back = App.library.addFrom(await call('library.read', { name: c.name }));
        if (back === null) toast('This copy could not be read.', true); else toast(back.length ? plural(back.length, 'project') + ' added: ' + back.join(', ') : 'Your library already holds everything in this copy.');
      }))))) : el('p.soft', {}, 'None yet: the first one is made a few seconds after you open the Studio.')));
    // the former versions of the mod
    if (l.versions.length) page.append(el('section.section', {}, el('h2', {}, 'Earlier versions of VCL in the game'), el('p', {}, 'Kept in the folder of the game each time its files change.'), el('div.lines', {}, l.versions.map((v) => {
      const b = button('Go back to it', async () => { if (await ask('Go back to VCL ' + v.version + '?', ['The files that are there now are copied first.', note('Before you save the game, keep a copy of your story saves: a save made with an older version can lose what the newer one kept.', 'warn')], 'Go back')) back(v.name); });
      b.disabled = !v.whole;
      return line('VCL ' + v.version, stampOf(v.name) + ' · ' + plural(v.files, 'file') + (v.whole ? '' : ' · damaged'), b);
    }))));
    if (l.exchange.length) page.append(el('section.section', {}, el('h2', {}, 'Copies of vcl.json'), el('p', {}, 'Made beside it each time the Studio sends something to the game.'), el('div.lines', {}, l.exchange.slice(0, l.damaged ? 20 : 4).map((x) => {
      const b = button('Put back', async () => { if (await ask('Put back this vcl.json?', 'Homes made at doors, layouts and plans that wait for the game return to what they were on ' + stampOf(x.name) + '. What is there now is copied first.', 'Put back')) act(null, async () => { await call('exchange.restore', { name: x.name }); toast('Put back.'); App.show(); }); });
      b.disabled = !x.readable;
      return line(stampOf(x.name), x.size + (x.readable ? '' : ' · damaged'), b);
    }))));
    return page;
  };
  const dots = (rows) => { const b = el('button.icon.plain', { title: 'More', 'aria-label': 'More', onclick: () => App.showMenu(b, rows) }, icon('more')); return b; };
  async function restore(b) {
    const one = (name, title, text, on, can) => el('label.opt', {}, el('input.tick', { type: 'checkbox', name, checked: on, disabled: !can }), el('div', {}, el('b', {}, title), el('span', {}, text)));
    const data = one('data', 'What VCL keeps (vcl.json)', b.data ? 'Homes made at doors, layouts, plans that wait for the game.' : 'Not in this copy.', b.data, b.data), can = b.saves > 0 && !!App.state.saves;
    const saves = one('saves', 'Story saves', !b.saves ? 'Not in this copy.' : can ? plural(b.saves, 'file') + ' replace those with the same name. Newer saves stay where they are.' : 'Say first where their folder is, in Settings.', false, can);
    const got = await ask('Restore the copy of ' + when(b.at) + '?', ['What is there now is copied first, so you can come back. The game must be closed.', data, saves], 'Restore', { wide: true, read: () => ({ data: data.querySelector('input').checked, saves: saves.querySelector('input').checked }) });
    if (!got) return;
    await act(null, async () => { await call('backups.restore', { id: b.id, data: got.data, saves: got.saves }); toast('Restored. What was there is kept as a new copy.'); });
    App.show();
  }
  async function back(name) {
    const text = el('p', {}, 'Starting'), bar = el('i');
    dialog([el('h2', {}, 'Going back'), text, el('div.bar', {}, bar)], [], { locked: true, label: 'Going back' });
    progress = (v) => { bar.style.width = Math.round(v.part * 100) + '%'; text.textContent = v.text; };
    try { const r = await call('mod.restore', { name }); close(); toast('VCL ' + r.version + ' is back in the game.'); } catch (e) { close(); toast(e.message, true); }
    App.show();
  }

  // ---- updates --------------------------------------------------------------------------------------------------------------------------------------
  pages.updates = async () => {
    const u = await call('updates.state'), s = App.state;
    const look = button('Check now', (e) => act(e.currentTarget, async () => { await call('updates.check'); App.show(); }), 'main', 'again');
    const page = el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'Updates'), el('p', {}, 'VCL looks at the public list of its releases on GitHub when you ask. It downloads a new version only when you press Update.'))));
    if (u.test) page.append(note([el('span.tag.test', {}, 'TEST DATA'), ' This list comes from a file of this computer, not from GitHub.'], 'warn'), el('div', { style: 'height:14px' }));
    const title = !u.checked ? 'VCL ' + u.installed : u.newer ? 'VCL ' + u.newer + ' is available' : !u.published ? 'Nothing is published yet' : 'You have the latest version';
    const text = [u.newer ? 'You have ' + u.installed + '.' : null, u.game && u.game !== u.installed ? 'The game has ' + u.game + '.' : null, !u.checked ? 'Not checked since VCL was opened.' : !u.published ? 'The project has no public release on GitHub for now.' : null, u.last ? 'Last check: ' + when(u.last.replace(' ', 'T')) + '.' : null].filter(Boolean).join(' ');
    page.append(el('div.state', {}, el('div.ring' + (u.newer ? '.note' : ''), {}, icon(u.newer ? 'in' : u.checked && u.published ? 'good' : 'clock')), el('div', {}, el('h2', {}, title), el('p', {}, text)), el('div', {}, u.newer ? [button('Release page', () => act(null, () => call('page.open', { which: 'releases' }))), u.ready ? button('Update', () => App.update(), 'main', 'in') : null] : look)));
    if (u.newer && !u.ready) page.append(note('This version cannot be put in place from here. Download it from its page, have it checked below, then run it. Your projects and settings stay.'));
    if (u.releases.length) page.append(el('section.section', {}, el('h2', {}, 'What is new'), el('div.lines', { style: 'margin-top:12px' }, u.releases.map((r) => el('div.release', {}, el('h3', {}, r.title === 'v' + r.version || r.title === r.version ? 'VCL ' + r.version : r.title, ' ', r.preview ? el('span.tag', {}, 'Preview') : null, ' ', r.version === u.installed ? el('span.tag.good', {}, 'Yours') : null), el('p.soft.small', {}, r.date), el('div.notes', {}, r.notes.replace(/^#+\s*/gm, '').replace(/\*\*|`/g, '').replace(/^\s*[-*] /gm, '• ').trim() || 'No description.'))))));
    const seg = (v, t) => el('button' + (u.channel === v ? '.on' : ''), { 'aria-pressed': String(u.channel === v), onclick: async () => { await App.set('updates.channel', v); App.show(); } }, t);
    page.append(el('section.section', {}, el('h2', {}, 'How'), el('div.lines', { style: 'margin-top:12px' },
      row('Channel', 'Preview shows versions that are still being tested.', el('div.seg', { role: 'group', 'aria-label': 'Channel' }, seg('stable', 'Stable'), seg('preview', 'Preview'))),
      row('Check when VCL opens', 'Once a day at most. GitHub sees the address of your connection, as for any page; nothing else is sent.', toggle('updates.auto')),
      row('Check a file you downloaded', 'Compares its fingerprint with the one GitHub published. It proves the file is the published one, not who made it: VCL is not signed yet.', button('Choose the file', (e) => act(e.currentTarget, async () => {
        const r = await call('updates.verify');
        if (!r) return;
        dialog([el('h2', {}, r.release ? 'This is the published file' : 'This file is not in the list'), el('p', {}, r.release ? r.file + ' is exactly the file of VCL ' + r.release + '.' : r.named ? 'A file with this name was published, but its content is another one. Do not run it: download it again from the page of the project.' : 'No published file has this content. It may be older than the list, or come from elsewhere.'), el('pre', {}, r.file + '\nSHA-256 ' + r.hash)], [button('Close', close, 'main')], { label: 'Result' });
      }))))));
    return page;
  };
  const row = (title, text, ...acts) => el('div.line', {}, el('div.grow', {}, el('h3', {}, title), text ? el('p', {}, text) : null), el('div.acts', {}, acts));
  const toggle = (key) => { const b = el('input.switch', { type: 'checkbox', role: 'switch', checked: !!App.state.settings[key], 'aria-label': key, onchange: () => App.set(key, b.checked) }); return b; };

  // ---- settings ---------------------------------------------------------------------------------------------------------------------------------------
  pages.settings = () => {
    const s = App.state, pick = (name) => () => act(null, async () => { if (await call(name)) App.show(); }), keep = el('select', { 'aria-label': 'Copies to keep', onchange: () => App.set('backups.keep', Number(keep.value)) }, [5, 10, 20, 50].map((n) => el('option', { value: String(n) }, n + ' copies')));
    keep.value = String([5, 10, 20, 50].includes(s.settings['backups.keep']) ? s.settings['backups.keep'] : 10);
    const page = el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'Settings'))));
    page.append(el('section', {}, el('h2', {}, 'Game'), el('div.lines', { style: 'margin-top:12px' },
      row('Game folder', s.game ? s.game.path : s.lost ? s.lost + ' (not found)' : 'Not chosen. The Studio works without it.', s.game || s.lost ? button('Forget', () => act(null, async () => { await call('game.forget'); App.show(); }), 'plain') : null, button(s.game ? 'Change' : 'Choose', () => App.pickGame(() => App.show()))),
      s.game ? row('VISE in the game', s.game.vise + (s.game.viseUpdate ? '. VISE ' + s.game.viseUpdate + ' can be installed from here.' : s.game.viseDown ? ' You can go back to VISE ' + s.game.viseDown + ' from here.' : ''), button('Look at VISE', () => App.vise(), s.game.viseBad ? 'main' : '')) : null,
      s.game && !s.game.viseBad ? row('Memory for mods', 'How much memory VISE lets each script use. More gives VCL room to spare.', button('Look at memory', () => App.memory())) : null,
      row('Folder of your story saves', s.saves || 'Not chosen. VCL never guesses it: with it, your saves are part of each copy.', s.saves ? button('Forget', () => act(null, async () => { await call('saves.forget'); App.show(); }), 'plain') : null, button(s.saves ? 'Change' : 'Choose', pick('saves.pick'))),
      s.game ? row('VCL in the game', s.mod.state === 'installed' ? 'Version ' + s.mod.version : s.mod.state === 'notinstalled' ? 'Not installed' : 'Needs a repair', s.mod.state !== 'notinstalled' ? button('Remove', removeMod, 'bad') : null, button(s.mod.state === 'notinstalled' ? 'Install' : s.mod.update ? 'Update' : 'Repair', guide)) : null)),
    el('section.section', {}, el('h2', {}, 'VCL Desktop'), el('div.lines', { style: 'margin-top:12px' },
      row('Automatic copies', 'The oldest ones leave when there are more. The ones you made stay.', keep),
      row('Calm interface', 'No movement in the pages. The setting of Windows is followed too.', toggle('motion.calm')),
      row('Your data', 'Projects, settings and copies stay in one folder of this computer.' + (s.portable ? ' This is a portable copy: it is beside the program.' : ''), button('Open the folder', () => act(null, () => call('folder.open', { which: 'data' })))))),
    el('section.section', {}, el('h2', {}, 'About'), el('div.lines', { style: 'margin-top:12px' },
      row('Vice Coast Living ' + s.version, 'Created by ' + App.AUTHOR + '. Free software, GNU GPL version 3 or later. ' + App.UNOFFICIAL, button('About and credits', () => App.go('about')), button('Requirements', () => App.go('requirements'))),
      row('Community', 'Questions, ideas, homes to show: on Fluxer. Something does not work? The issues of GitHub keep it from being lost. Both open in your browser.', button('Report a problem', () => act(null, () => call('page.open', { which: 'issues' }))), button('Join us on Fluxer', () => act(null, () => call('page.open', { which: 'community' })))),
      row("Player's guide", 'Everything you can do in the game, in plain words. It opens in your browser and needs no connection.', button('Open the guide', () => act(null, () => call('guide.open')))),
      row('Privacy', 'No account, no statistics, nothing sent. The only connections are to GitHub: the check for updates when you ask for it or allow it, the download when you press Update, and the page of VISE when you press Install VISE or ask for its newest version.'))));
    return page;
  };
  async function removeMod() {
    const s = App.state, tick = el('input.tick', { type: 'checkbox', checked: !!s.saves, disabled: !s.saves });
    const got = await ask('Remove VCL from the game?', [note(SAVES, 'warn'), 'Only the files of VCL are removed. What it keeps (vcl.json) stays in the game folder, and is copied too. To be paid for your homes, sell them in the game first.', el('label.opt', {}, tick, el('div', {}, el('b', {}, 'Copy my story saves first'), el('span', {}, s.saves || 'Their folder is not set. Choose it in Settings, or copy it yourself.')))], 'Remove VCL', { bad: true, wide: true, read: () => ({ saves: tick.checked }) });
    if (!got) return;
    await act(null, async () => {
      const r = await call('mod.remove', got);
      dialog([el('h2', {}, 'VCL is out of the game'), r.copied ? el('p', {}, 'The copies are in "' + r.copied + '", in the folder of the game, with a note that says how to come back.') : null, r.left.length ? note('Changed since the installation, left where they are: ' + r.left.join(', ')) : null, el('p', {}, 'The Studio and your projects are still here.')], [button('Open game folder', () => act(null, () => call('folder.open', { which: 'game' }))), button('Close', close, 'main')], { label: 'Removed' });
    });
    App.show();
  }

  // ---- diagnostics -----------------------------------------------------------------------------------------------------------------------------------------
  pages.diagnostics = async () => {
    const all = await call('diagnostics.run'), bad = all.filter((f) => f.state === 'bad').length, notes = all.filter((f) => f.state === 'note').length, s = App.state;
    const page = el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'Diagnostics'), el('p', {}, 'What VCL needs, and how it is. Looking changes nothing.')), el('div.acts', {}, button('Open logs', () => act(null, () => call('folder.open', { which: 'logs' })), '', 'folder'), button('Export support report', report, '', 'file'), button('Run again', () => App.show(), 'main', 'again'))));
    page.append(el('div.state', {}, el('div.ring' + (bad ? '.bad' : notes ? '.note' : ''), {}, icon(bad || notes ? 'warn' : 'good')), el('div', {}, el('h2', {}, bad ? plural(bad, 'problem') + ' to look at' : notes ? 'It works, with ' + plural(notes, 'remark') : 'Everything is in order'), el('p', {}, 'Looked at ' + all.length + ' things.')), s.game && s.mod.state !== 'notinstalled' ? button('Repair installation', guide, all.some((f) => f.id === 'mod' && f.state === 'bad') ? 'main' : '') : el('span')));
    page.append(el('div.lines', { style: 'margin-top:18px' }, all.map((f) => el('div.line', {}, el('span.dot.' + f.state, { role: 'img', 'aria-label': { good: 'Good', note: 'Remark', bad: 'Problem' }[f.state] }), el('div.grow.sel', {}, el('h3', {}, f.name), el('p', {}, f.text + (f.help ? ' ' + f.help : ''))), f.id === 'memory' && f.state !== 'good' ? el('div.acts', {}, button('Look at memory', () => App.memory(), f.state === 'bad' ? 'main' : '')) : f.id === 'vise' && f.state === 'bad' ? el('div.acts', {}, button('Page of VISE', () => act(null, () => call('page.open', { which: 'vise' }))), button('Look at VISE', () => App.vise(), 'main')) : null))));
    return page;
  };
  async function report() {
    const text = await act(null, () => call('report.preview'));
    if (!text) return;
    dialog([el('h2', {}, 'The report, as it will be saved'), el('p', {}, 'Folders, names and addresses were taken out. Nothing is sent: you choose who gets this file.'), el('pre.scroll', { tabindex: '0' }, text)], [button('Cancel', close), button('Save', () => act(null, async () => { if (await call('report.save')) { close(); toast('Report saved.'); } }), 'main')], { label: 'Support report', wide: true });
  }

  // ---- the first minute, and the check of the day ----------------------------------------------------------------------------------------------------------------
  let once = false;
  const home = pages.home;
  pages.home = () => {
    if (!once) {
      once = true;
      const s = App.state;
      if (!s.ready && !s.game) setTimeout(welcome, 250);
      call('updates.result').then((r) => {
        if (!r) return;
        if (r.done && !r.why) { toast('VCL is now ' + r.version + '.'); return; }
        dialog([el('h2', {}, r.done ? 'VCL Desktop is now ' + r.version : 'The update to ' + r.version + ' did not finish'), el('p', {}, r.why || 'You still have VCL ' + s.version + ', and nothing is lost.'), r.done ? null : el('p.soft', {}, 'You can try again from Updates, or download the new version from its page.')], [r.done ? null : button('Open the release page', () => act(null, () => call('page.open', { which: 'releases' }))), button('Close', () => { close(); App.show(); }, 'main')], { label: 'The update', wide: true });
      }, () => {});
      const last = s.updates.last ? Date.parse(s.updates.last.replace(' ', 'T')) : 0;
      if (s.settings['updates.auto'] && Date.now() - last > 864e5) setTimeout(() => call('updates.check').then((u) => { if (u.newer && App.page === 'home' && document.getElementById('layer').hidden) App.show(); }, () => {}), 4000);
    }
    if (App.state.ready && !App.state.settings['updates.asked'] && !App.state.settings['updates.auto']) setTimeout(askUpdates, 600);
    return home();
  };
  // Asked once, after the welcome: nothing connects before the player says yes.
  async function askUpdates() {
    if (App.page !== 'home' || !document.getElementById('layer').hidden || App.state.settings['updates.asked']) return;
    const say = (yes) => act(null, async () => { close(); if (yes) await App.set('updates.auto', true); await App.set('updates.asked', true); if (yes) { await call('updates.check'); App.show(); } });
    dialog([el('h2', {}, 'Tell you when a new version is out?'), el('p', {}, 'VCL can look at its list of releases on GitHub when it opens, once a day at most. GitHub sees the address of your connection, as for any page. Nothing else is sent, and nothing is downloaded until you press Update.'), el('p.soft', {}, 'You can change this at any time in Updates.')],
      [button('No, I will look myself', () => say(false)), button('Yes, tell me', () => say(true), 'main')], { label: 'New versions', wide: true });
  }
  async function welcome() {
    const needs = await call('requirements').catch(() => []), short = needs.filter((r) => /^(missing|old)$/.test(r.state));
    if (App.page !== 'home' || !document.getElementById('layer').hidden) return;
    dialog([el('h2', {}, 'Welcome to Vice Coast Living'), el('p', {}, 'Draw homes in the Studio, then live in them in Vice City. How do you want to begin?'),
      el('button.pick', { onclick: () => guide() }, icon('game'), el('div', {}, el('b', {}, 'With my game'), el('p.soft.small', { style: 'margin:0' }, 'Finds the game, checks VISE, installs it if you want, and installs VCL ' + App.state.packaged + '. Everything can be undone.'))),
      el('button.pick', { onclick: later }, icon('studio'), el('div', {}, el('b', {}, 'With the Studio only'), el('p.soft.small', { style: 'margin:0' }, 'No game needed. It can be linked later, from the home page.'))),
      short.length ? el('div.short', {}, el('h3', {}, 'To play with VCL in the game, you still need'), short.map(App.requirement), el('p.soft.small', {}, 'The Studio works without them.')) : null, el('div', { style: 'height:20px' })], [], { label: 'Welcome', wide: short.length > 0 });
  }
})(self);
