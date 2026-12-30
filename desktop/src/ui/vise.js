// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VISE, by letilav0: what it is, what would be written, the installation of the official release on a click, and the way back.
(function (root) {
  'use strict';
  const App = root.App, { el, icon, button, call, toast, dialog, close, ask, act, plural, note } = App;
  const page = () => act(null, () => call('page.open', { which: 'vise-releases' }));
  const list = (title, rows) => [el('h3', { style: 'margin-top:16px' }, title), el('ul', { style: 'margin-top:4px' }, rows.filter(Boolean).map((t) => el('li', {}, t)))];

  // ---- the folder of the game, with or without VISE ----------------------------------------------------------------------------
  // "made" is the answer of game.use or game.pick. When VCL is not sure of the folder, the player decides.
  App.settle = async (made) => {
    if (!made) return null;
    if (made.unsure) {
      const u = made.unsure;
      const yes = await ask('Is this your game?', [el('p.sel', {}, u.path), note(u.text, 'warn'), 'VISE has to be beside the program that you start to play. If this is another program, choose another folder.'], 'Yes, this is my game', { wide: true });
      if (!yes) return null;
      made = await call('game.use', { path: u.path, sure: true });
    }
    App.state = made;
    return made;
  };
  App.folderRefused = (e, again) => dialog([el('h2', {}, 'This folder cannot be used'), ...e.message.split('\n').map((t) => el('p', {}, t))],
    [button('Close', () => { close(); App.show(); }), button('Page of VISE', page), button('Choose another folder', again, 'main')], { label: 'This folder cannot be used', wide: true });
  App.pickGame = async (then) => {
    try { if (await App.settle(await call('game.pick'))) then(); } catch (e) { App.folderRefused(e, () => { close(); App.pickGame(then); }); }
  };

  // ---- the page of VISE -------------------------------------------------------------------------------------------------------------
  const LICENCE = () => act(null, async () => App.readText('vise'));
  // then: where to go on after it (the installation of VCL), or nothing.
  App.vise = async (then, looked) => {
    const v = looked || await act(null, () => call('vise.state'));
    if (!v) return;
    if (v.state === 'nogame') { App.guide(); return; }
    const after = then || (() => { close(); App.show(); }), running = App.state.game && App.state.game.running === true;
    const titles = { missing: 'VCL needs VISE', older: 'VISE ' + v.version + ' is here', same: 'VISE ' + v.version + ' is in your game', newer: 'VISE ' + v.version + ' is in your game', unknown: 'A VISE is here, of a version VCL cannot read', broken: 'VISE ' + v.version + ' needs a repair', halfway: 'VISE is switched off' };
    const box = [el('h2', {}, titles[v.state]), el('p', {}, 'VISE is the free script extender that lets mods run in the game. It is made by letilav0, not by the author of VCL, and it has its own page. Its licence is the MIT License. ', el('button.link', { onclick: LICENCE }, 'Read the licence')), el('p.sel.soft', {}, v.path)];
    if (v.state === 'halfway') box.push(note('A change of VISE was stopped half way, for example by a power cut. No mod starts until it is finished, or until what was there is put back. The copy is in the folder of the game.', 'warn'));
    if (v.state === 'broken') box.push(note('Missing or changed: ' + v.lost.join(', ') + '. If your antivirus took a file, look at its messages first: VCL never changes your antivirus.', 'warn'));
    if (v.state === 'unknown') box.push(note('VCL does not replace what it cannot name. Update VISE from its own page.', 'warn'));
    if (v.state === 'newer') box.push(note('It is newer than ' + v.offer + ', the last one that was tried with VCL. If your game and your mods start, you can keep it. If the game stays on a black screen, or if mods do not start any more, go back to VISE ' + v.offer + '.', 'warn'));
    if (v.state === 'older') box.push(el('p', {}, /^0\./.test(v.version) ? 'VCL runs on it, but the garages of VCL need VISE 1.0 or later.' : 'VCL runs on it. You can keep it.'));
    if (/^(install|update|repair|finish|down)$/.test(v.can)) {
      box.push(...list('What happens when you press the button', ['VCL downloads VISE ' + v.offer + ' (' + v.size + ') from the page of its author on GitHub, and checks that it is exactly the file that was tried with VCL.',
        'It copies the files of VISE beside the program of your game, about ' + v.placed + ': xinput1_4.dll, vise_core.dll, ViceHook.dll, and its folders profiles, plugins, scripts\\lib, scripts\\examples, tools and mods. No program of VISE is run.',
        v.state === 'missing' ? 'VISE then starts with the game each time. You can remove it from here.' : 'Each file that is replaced is copied first, in the folder of the game. You can go back from here.',
        v.can === 'down' ? 'The files that only VISE ' + v.version + ' has are copied too, then leave, so that the two versions do not mix.' : null]),
      ...list('What stays as it is', ['The game, your saves, and other mods.', 'vise.ini, the settings of its menu, and the plugins you switched off.', 'Tools such as dxgi.dll. If another tool already uses xinput1_4.dll, VCL stops and tells you.']),
      note(v.tried + ' It was not tried on other computers.'));
      if (v.others.length && v.state !== 'missing') box.push(note('Other mods here use VISE too: ' + v.others.slice(0, 5).join(', ') + (v.others.length > 5 ? ' and ' + (v.others.length - 5) + ' more' : '') + (v.can === 'down' ? '. A mod made for VISE ' + v.version + ' may not start with ' + v.offer + '.' : '. Look at their pages: a mod made for an older VISE may need an update.')));
    }
    if (v.newer) box.push(note('VISE ' + v.newest + ' is out. It was not tried with VCL yet, so VCL does not install it. It is on the page of VISE.'));
    else if (v.newest) box.push(note('VISE ' + v.newest + ' is the newest one.'));
    if (running) box.push(note('The game is running. Close it, then continue.', 'warn'));
    box.push(el('p', {}, el('button.link', { onclick: page }, 'Official page of VISE'), v.newest ? null : '  ·  ', v.newest ? null : el('button.link', { onclick: (e) => act(e.currentTarget, async () => App.vise(then, await call('vise.latest'))) }, 'Is there a newer one?')));
    const words = { install: 'Install VISE ' + v.offer, update: 'Update to VISE ' + v.offer, repair: 'Repair VISE', finish: 'Finish the installation', down: 'Go back to VISE ' + v.offer, again: 'Repair VISE' }, undo = { back: 'Put back VISE ' + v.before, remove: 'Remove VISE', cut: 'Put back what was there' };
    const can = v.can ? button(words[v.can], () => install(v, then), v.can === 'again' || v.can === 'down' ? '' : 'main') : null, back = v.undo ? button(undo[v.undo], () => putBack(v), v.undo === 'remove' ? 'bad' : '') : null;
    for (const b of [can, back]) if (b) b.disabled = running;
    const useful = v.state === 'older' && then && !App.state.game.viseBad ? button('Keep ' + v.version, then) : null;       // VCL runs on it: the choice is the player's
    dialog(box, [el('button.plain.left', { onclick: () => { close(); App.show(); } }, then ? 'Not now' : 'Close'), running ? button('Look again', async () => { await App.refresh(); App.vise(then); }) : null, back, useful, can, then && (!can || v.can === 'down') ? button(can ? 'Keep ' + v.version : 'Continue', after, 'main') : null], { label: titles[v.state], wide: true });
  };

  // ---- one setting of VISE: how much memory a script may use ----------------------------------------------------------------------
  App.memory = async (done) => {
    const m = await act(null, () => call('memory.state'));
    if (!m) return;
    const running = App.state.game && App.state.game.running === true, title = m.full ? 'Mods can use ' + m.mb + ' MB each' : 'Give VCL more memory?';
    const box = [el('h2', {}, title), el('p', {}, 'VISE stops a script that uses more memory than it allows. The usual limit is ' + m.usual + ' MB for each script, and ' + m.most + ' MB is the most VISE accepts. Here it is ' + m.mb + ' MB.')];
    if (m.cannot) box.push(note(m.cannot, 'warn'));
    else if (!m.full) box.push(el('p', {}, 'VCL is made to fit in ' + m.usual + ' MB. More gives it room to spare, for example with several villas. It is a limit, not memory taken from the game: a script uses only what it needs.'),
      ...list('What happens when you press the button', ['VCL Desktop adds three lines at the end of vise.ini, the settings of VISE. The rest of that file stays as it is.', 'A copy is kept beside it first (' + m.copy + ').', 'The limit counts for every mod that runs on VISE, not only for VCL.', 'It works from the next start of the game. You can go back from here.']));
    if (done) box.splice(1, 0, note(done));
    if (running) box.push(note('The game is running. Close it, then continue.', 'warn'));
    const write = (name, words) => async (e) => { const r = await act(e.currentTarget, () => call(name)); if (r) { await App.refresh(); App.memory(words); } };
    const give = !m.full && !m.cannot ? button('Give VCL more memory', write('memory.give', 'Done. It works from the next start of the game.'), 'main') : null, back = m.ours ? button('Go back to the former limit', write('memory.back', 'The former setting is back.')) : null;
    for (const b of [give, back]) if (b) b.disabled = running;
    dialog(box, [button('Close', () => { close(); App.show(); }, 'plain'), running ? button('Look again', async () => { await App.refresh(); App.memory(); }) : null, back, give], { label: title, wide: true });
  };

  let progress = null;
  App.on('vise', (v) => { if (progress) progress(v); });
  function working(title, foot) {
    const bar = el('i'), text = el('p', { 'aria-live': 'polite' }, 'Starting'), rail = el('div.bar', { role: 'progressbar', 'aria-label': 'Progress', 'aria-valuemin': '0', 'aria-valuemax': '100' }, bar);
    dialog([el('h2', {}, title), text, rail, el('p.soft.small', {}, 'Leave the game closed. If anything stops, what was there comes back.')], foot ? [foot] : [], { locked: true, label: title, wide: true });
    progress = (v) => { const n = Math.round(v.part * 100); bar.style.width = n + '%'; rail.setAttribute('aria-valuenow', String(n)); text.textContent = v.text; if (foot && v.cut === false) foot.disabled = true; };
  }
  async function install(v, then) {
    working('Installing VISE ' + v.offer, button('Cancel', (e) => { e.currentTarget.disabled = true; call('vise.cancel').catch(() => {}); }));
    try {
      const r = await call('vise.install', { down: v.can === 'down' });
      await App.refresh();
      dialog([el('h2', {}, 'VISE ' + r.version + ' is in your game'), el('p', {}, r.written ? plural(r.written, 'file') + ' written, each one checked.' : 'Everything was already in place.'), ...r.notes.map((t) => note(t)), r.backup && v.state !== 'missing' ? el('p.soft.small', {}, 'What was there is kept (' + r.backup + ').') : null],
        [button('Close', () => { close(); App.show(); }), then ? button('Continue with VCL', then, 'main') : App.state.mod.state === 'notinstalled' ? button('Install VCL', () => App.guide(), 'main') : null], { label: 'VISE is in your game', wide: true });
    } catch (e) { stopped(e, 'VISE was not installed', () => App.vise(then)); } finally { progress = null; }
  }
  function stopped(e, title, again) {
    dialog([el('h2', {}, title), ...e.message.split('\n').map((t) => el('p', {}, t))], [button('Close', () => { close(); App.show(); }), button('Page of VISE', page), button('Try again', async () => { await App.refresh(); again(); }, 'main')], { label: title, wide: true });
  }
  async function putBack(v) {
    const remove = v.undo === 'remove';
    if (v.undo !== 'cut') {
      const text = [remove ? 'Only the files that VCL Desktop put there leave, and only if nobody changed them since. The game starts without mods.' : 'The files that were there before come back, from the copy in the folder of the game. Files changed since stay as they are.',
        v.others.length ? note('Other mods here need VISE: ' + v.others.slice(0, 8).join(', ') + (v.others.length > 8 ? ' and ' + (v.others.length - 8) + ' more' : '') + (remove ? '. They will not start any more.' : '. They may need the newer one.'), 'warn') : null,
        !remove && /^0\./.test(v.before) && v.vcl ? note('The garages of VCL need VISE 1.0 or later. Keep a copy of your saves before you play.', 'warn') : null].filter(Boolean);
      if (!await ask(remove ? 'Remove VISE?' : 'Put back VISE ' + v.before + '?', text, remove ? 'Remove VISE' : 'Put it back', { bad: remove, wide: true })) return;
    }
    working(remove ? 'Removing VISE' : 'Putting back what was there');
    try {
      const r = await call('vise.undo');
      await App.refresh();
      const title = r.version ? 'VISE ' + r.version + ' is back' : 'VISE is out of the game';
      dialog([el('h2', {}, title), ...r.notes.map((t) => note(t)), r.version ? null : el('p', {}, 'The game folder is still linked with the Studio.')], [button('Close', () => { close(); App.show(); }, 'main')], { label: title, wide: true });
    } catch (e) { stopped(e, 'It was not done', () => App.vise()); } finally { progress = null; }
  }
})(self);
