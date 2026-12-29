// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The real application, from its first start to its removal of the mod, on a made-up game folder.  node tests/ui.mjs [shots]
// With "shots", pictures of each page go to reports/screenshots.
import { App, scratch, newGame, wait, until, ROOT } from './drive.mjs';
import { join } from 'node:path';
import { writeFileSync, readFileSync, existsSync, readdirSync, copyFileSync, mkdirSync } from 'node:fs';
import { spawn } from 'node:child_process';

let ok = 0, no = 0;
const check = (what, yes, more) => { if (yes) ok++; else { no++; console.log('FAIL  ' + what + (more === undefined ? '' : '\n      ' + JSON.stringify(more))); } };
const shots = process.argv.includes('shots'), shotTo = (n) => join(ROOT, 'reports/screenshots', n + '.png');
const d = scratch('ui'), game = newGame(join(d, 'disk', 'Vice City é')), storage = join(game, 'scripts/.data/vcl.json'), answers = join(d, 'answers.txt');
const env = { VCL_DESKTOP_TEST_ANSWERS: answers }, say = (...lines) => writeFileSync(answers, lines.join('\r\n'));
say('');
let a = await App.start(d, { env }), p, s;
const text = (q = '#page') => p.run(`document.querySelector(${JSON.stringify(q)})?.innerText || ''`);
const press = (words, inside = 'body') => p.run(`(() => { const b = [...document.querySelectorAll(${JSON.stringify(inside)} + ' button')].filter((x) => x.offsetParent && !x.disabled).find((x) => (x.innerText.trim() || x.getAttribute('aria-label') || '').startsWith(${JSON.stringify(words)})); if (!b) return false; b.click(); return true; })()`);
const go = async (name) => { await p.run(`App.go(${JSON.stringify(name)})`); await until('page ' + name, () => p.run(`App.page === ${JSON.stringify(name)}`)); await wait(shots ? 900 : 350); };
const dialogText = () => text('#layer .box');
const shot = async (n, w = 1144, h = 820, x = 1.25) => { if (!shots) return; await p.run(`document.getElementById('toasts').replaceChildren()`); await p.size(w, h, x); await wait(500); await p.shot(shotTo(n)); };
try {
  // ---- the first minute ----
  p = await a.shell();
  await until('the welcome', async () => (await dialogText()).includes('Welcome'));
  await shot('01-welcome');
  check('the pages have their own rules', await p.run(`fetch('/desktop/app.css').then((r) => r.headers.get('content-security-policy').startsWith("default-src 'none'"))`));
  await press('With my game', '#layer');
  await until('the game is found', async () => (await dialogText()).includes('Vice City é'));
  await shot('02-setup-location');
  await press('Continue', '#layer');
  await until('ready', async () => (await dialogText()).includes('Ready to install'));
  await shot('03-setup-ready');
  await press('Install', '#layer');
  await until('installed', async () => (await dialogText()).includes('is in your game'));
  await shot('04-setup-done');
  check('the mod is there', existsSync(join(game, 'scripts/vcl.luau')) && JSON.parse(readFileSync(join(game, 'vcl-installed.json'), 'utf8')).version === '0.1.3');
  await press('Done', '#layer');
  await until('the home page', async () => (await text()).includes('Installed, all files in order'));
  await until('the question about new versions', async () => (await dialogText()).includes('Tell you when a new version is out?'));
  await shot('30-new-versions');
  check('nothing connects before the answer', await p.run(`App.state.updates.checked === false && App.state.updates.last === null && !App.state.settings['updates.auto']`));
  await press('No', '#layer'); await until('the answer', () => p.run(`App.state.settings['updates.asked'] === true`));
  await p.run('App.show()'); await wait(900);
  check('"No" is kept, asked once, and nothing connects', await p.run(`document.getElementById('layer').hidden && !App.state.settings['updates.auto'] && App.state.updates.last === null`));
  check('no error on the pages', p.said.length === 0, p.said);

  // ---- nothing gets out ----
  const out = await p.run(`Promise.all(['https://example.com/', 'http://127.0.0.1:8765/', 'https://studio.vcl.example.com/', 'file:///C:/Windows/win.ini'].map((u) => fetch(u).then(() => 'answered', () => 'refused')))`);
  check('a page reaches nothing else', out.every((x) => x === 'refused'), out);
  check('no image from elsewhere', await p.run(`new Promise((ok) => { const i = new Image(); i.onload = () => ok(false); i.onerror = () => ok(true); i.src = 'https://github.com/favicon.ico'; })`));
  await p.run(`location.href = 'https://example.com/'`); await wait(300);
  check('no page goes elsewhere', await p.run('location.origin') === 'https://studio.vcl.example');
  await p.run(`window.open('https://example.com/')`); await wait(300);
  check('no new window', (await a.targets()).length === 1);
  check('no permission', await p.run(`navigator.permissions.query({ name: 'notifications' }).then((r) => r.state)`) !== 'granted');
  p.said.length = 0;

  // ---- the real Studio ----
  await press('Open the Studio');
  s = await a.studio();
  const t0 = Date.now();
  check('WebGL works', await s.run(`!!document.createElement('canvas').getContext('webgl2')`));
  check('the Studio says it is linked: the file is not there yet', await until('the link', () => s.run(`fetch('/api/game').then((r) => r.json()).then((g) => g.ok && g.place === 'missing')`)));
  check('the words speak of VCL Desktop', await s.run(`!JSON.stringify(VCLWelcome.LINK).match(/python|cmd|black window/i)`));
  const listened = await s.run(`(() => { const all = [...document.querySelectorAll('[data-optional]')].length; return { all, notReady: document.getElementById('not-ready').hidden, plans: VCLStudio.catalog.items ? true : true }; })()`);
  check('the page of the Studio is whole', listened.notReady, listened);
  // the guards, seen from a real browser: a request without our header, or of another kind, is refused
  writeFileSync(storage, JSON.stringify({ vcl_studio: { outbox: {}, inbox: {} }, other: { kept: [1, 2.5] } }));
  const post = (h, body) => s.run(`fetch('/api/game', { method: 'POST', headers: ${JSON.stringify(h)}, body: ${JSON.stringify(body)} }).then(async (r) => [r.status, await r.text()])`);
  check('without our header: refused', (await post({ 'Content-Type': 'application/json' }, '{}'))[0] === 403);
  check('another kind of body: refused', (await post({ 'X-VCL-Studio': '1', 'Content-Type': 'text/plain' }, '{}'))[0] === 403);
  check('not a project: refused', (await post({ 'X-VCL-Studio': '1', 'Content-Type': 'application/json' }, '{}'))[0] === 400);
  check('too big: refused', (await s.run(`fetch('/api/game', { method: 'POST', headers: { 'X-VCL-Studio': '1', 'Content-Type': 'application/json' }, body: ' '.repeat(262145) }).then((r) => r.status)`)) === 413);
  // a furnished home, saved, in 3D, then sent
  await s.run(`(() => { document.querySelectorAll('dialog[open], .dialog').forEach((x) => x.close && x.close()); VCLStudio.load(VCLProject.Plans.make('signature', '', true, 'standard')); })()`);
  await s.run(`localStorage.setItem('vcl-studio/projects', JSON.stringify({ 'Bayside loft é': { saved: new Date().toISOString(), project: VCLProject.Plans.make('signature', '', true, 'standard'), groups: [], versions: [] } }))`);
  await s.run(`VCLStudio.library.open('Bayside loft é')`);
  await wait(900);
  check('a project opens', await s.run(`VCLStudio.state.name === 'Bayside loft é' && VCLStudio.state.doc.items.length > 10`));
  if (shots) { await s.run(`[...document.querySelectorAll('button')].filter((b) => b.offsetParent && /^(Skip|Close|Not now)$/.test(b.innerText.trim())).forEach((b) => b.click())`); await s.size(1360, 820, 1.25); await wait(900); await s.shot(shotTo('05-studio-plan')); }
  await s.run(`VCLStudio.setMode('air')`); await wait(1500);
  if (shots) await s.shot(shotTo('06-studio-3d'));
  check('the 3D view draws', await s.run(`(() => { const c = [...document.querySelectorAll('canvas')].find((x) => x.offsetParent && x.width > 300 && (x.getContext('webgl2') || x.getContext('webgl'))); return !!c; })()`));
  await s.run(`VCLStudio.setMode('2d')`);
  const sent = await s.run(`fetch('/api/game', { method: 'POST', headers: { 'X-VCL-Studio': '1', 'Content-Type': 'application/json' }, body: JSON.stringify(VCLProject.Plans.make('signature', '', true, 'standard')) }).then(async (r) => [r.status, await r.json()])`);
  const now = JSON.parse(readFileSync(storage, 'utf8'));
  check('a plan reaches the file of the game, and the rest of the file stays', sent[0] === 200 && Object.keys(now.vcl_studio.inbox).length === 1 && now.other.kept[1] === 2.5, sent);
  // a real program that runs from the game folder
  copyFileSync('C:/Windows/System32/PING.EXE', join(game, 'Game.exe'));
  const g = spawn(join(game, 'Game.exe'), ['-n', '40', '127.0.0.1'], { stdio: 'ignore' });
  await wait(500);
  const before = readFileSync(storage);
  const busy = await s.run(`fetch('/api/game', { method: 'POST', headers: { 'X-VCL-Studio': '1', 'Content-Type': 'application/json' }, body: JSON.stringify(VCLProject.Plans.make('signature', '', true, 'standard')) }).then(async (r) => [r.status, (await r.json()).code])`);
  check('while the game runs nothing is written', busy[0] === 409 && busy[1] === 'running' && before.equals(readFileSync(storage)), busy);
  await go('home');
  await until('the page sees the game', async () => { await p.run('App.show()'); return (await text()).includes('Game running'); });
  await p.run('App.guide()'); await until('the dialog', async () => (await dialogText()).includes('The game is running'));
  check('nothing can be installed while it runs', await p.run(`[...document.querySelectorAll('#layer .foot button')].at(-1).disabled`));
  await press('Not now', '#layer');
  g.kill(); await wait(400);
  // a download goes where the player says
  const file = join(d, 'exported é.vcl'); say(file);
  await p.run('App.go("home")'); await p.run('App.studio()'); await wait(500);
  await s.run(`(() => { const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(['{"x":1}'])); a.download = 'plan.vcl'; a.click(); })()`);
  await until('the file', () => existsSync(file) && readFileSync(file, 'utf8') === '{"x":1}');
  check('an export of the Studio is saved', true);

  // ---- my projects ----
  await go('projects');
  await until('the card', async () => (await text()).includes('Bayside loft é'));
  check('a card says what the project is', /m² · \d+ pieces of furniture/.test(await text()), await text());
  await until('the picture', () => p.run(`!!document.querySelector('.plan .pic img')`));
  if (shots) { await p.run(`(() => { const P = VCLProject, all = App.library.all(), names = { 'Ocean Drive studio': 0, 'Tequesta penthouse': 1, 'Little Haiti two-bedroom': 2, 'Vice Beach guest room': 3, 'Family house': 4 }; const list = P.Plans.list(); let i = 0; for (const n of Object.keys(names)) { const x = list[(i * 2 + 1) % list.length]; all[n] = { saved: new Date(Date.now() - (i + 1) * 9e7).toISOString(), project: P.Plans.make(x.id, '', true, 'standard'), groups: [], versions: [] }; i++; } localStorage.setItem('vcl-studio/projects', JSON.stringify(all)); localStorage.setItem('vcl-studio/library', JSON.stringify({ fav: { 'Ocean Drive studio': 1 } })); })()`); await p.run('App.show()'); await wait(1500); await shot('07-projects'); await p.run(`App.set('projects.view', 'list').then(() => App.show())`); await wait(900); await shot('08-projects-list'); await p.run(`App.set('projects.view', 'grid').then(() => App.show())`); await wait(400); }
  const more = (n) => p.run(`document.querySelector('[aria-label="More for ' + ${JSON.stringify(n)} + '"]').click()`);
  await more('Bayside loft é'); await press('Duplicate', '.menu');
  await until('the copy', async () => (await text()).includes('Bayside loft é copy'));
  await more('Bayside loft é'); await press('Rename', '.menu'); await until('the box', () => p.run(`!!document.querySelector('#layer input')`));
  await p.run(`document.querySelector('#layer input').value = 'Bay house'`); await press('Rename', '#layer');
  await until('renamed', async () => /Bay house/.test(await text()) && !/Bayside loft é\n/.test(await text()));
  check('the open plan follows its new name', await until('the name', () => s.run(`VCLStudio.state.name === 'Bay house'`), 4000));
  await more('Bayside loft é copy'); await press('Delete', '.menu'); await until('the question', () => p.run(`!!document.querySelector('#layer .box')`)); await press('Delete', '#layer');
  await until('gone', async () => !(await text()).includes('Bayside loft é copy'));
  check('what was deleted is put aside', await p.run(`JSON.parse(localStorage.getItem('vcl-studio/aside'))[0].name === 'Bayside loft é copy'`));
  const shared = join(d, 'shared.vcl'); say(shared);
  await more('Bay house'); await press('Export', '.menu'); await until('exported', () => existsSync(shared));
  writeFileSync(join(d, 'bad.vcl'), '{"format":"vcl"'); writeFileSync(join(d, 'bad2.json'), '{"format":"vcl-project"}'); writeFileSync(join(d, 'x.exe'), 'MZ');
  say(shared, join(d, 'bad.vcl'), join(d, 'bad2.json'), join(d, 'x.exe'));
  await press('Import'); await until('imported', async () => (await text()).includes('Bay house 2'));
  check('a change in My Projects is copied by itself', await until('the copy of the library', () => readdirSync(join(d, 'data/Backups/Library')).some((f) => readFileSync(join(d, 'data/Backups/Library', f), 'utf8').includes('Bay house 2')), 6000));
  check('invalid files are refused and named', /bad\.vcl/.test(await text('#toasts')) && /bad2\.json/.test(await text('#toasts')) && /x\.exe/.test(await text('#toasts')), await text('#toasts'));
  await p.run(`(() => { const i = document.querySelector('input[type=search]'); i.value = 'nothing like this'; i.dispatchEvent(new Event('input')); })()`);
  check('a search with no result says so', (await text()).includes('Nothing matches'));
  await p.run(`(() => { const i = document.querySelector('input[type=search]'); i.value = 'BAY'; i.dispatchEvent(new Event('input')); })()`);
  check('a search finds', (await p.run(`document.querySelectorAll('.plan').length`)) >= 2);
  await p.run(`(() => { const i = document.querySelector('input[type=search]'); i.value = ''; i.dispatchEvent(new Event('input')); })()`);

  // ---- my properties, copies, the rest ----
  const plan = await p.run(`VCLProject.Plans.make('signature', '', true, 'standard')`); plan.property = { id: 'remote.1', name: 'Ocean loft' };
  writeFileSync(storage, JSON.stringify({ vcl_remote_homes: { mode: 'real', homes: { 'remote.1': '1200x900|1|borough|Ocean loft', 'remote.2': '600x500|0|-|Garage flat' } }, vcl_studio: { outbox: { 'remote.1': plan }, inbox: {} } }));
  await go('homes'); await wait(500);
  check('a home shows what the game wrote', /Ocean loft[\s\S]*The Borough, Tequesta[\s\S]*12 × 9 m[\s\S]*Yours[\s\S]*Garage flat[\s\S]*Not bought/.test(await text()), await text());
  await shot('09-properties');
  mkdirSync(join(d, 'My saves'), { recursive: true }); writeFileSync(join(d, 'My saves/slot1.sav'), 'one'); say(join(d, 'My saves'));
  await p.run(`App.call('saves.pick')`);
  await go('backups'); await press('Make a copy now'); await until('the copy', async () => (await text()).includes('Made by you'));
  check('the library was copied by itself', readdirSync(join(d, 'data/Backups/Library')).length > 0);
  await shot('10-backups');
  writeFileSync(join(d, 'My saves/slot1.sav'), 'spoiled');
  await press('Restore'); await until('the question', async () => (await dialogText()).includes('Story saves'));
  await shot('11-restore');
  await p.run(`document.querySelector('#layer input[name=saves]').click()`); await press('Restore', '#layer .foot'); await until('restored', () => readFileSync(join(d, 'My saves/slot1.sav'), 'utf8') === 'one');
  check('a restore keeps what was there', await until('the new copy', async () => (await text()).includes('Before a restore')));
  await p.run(`localStorage.setItem('vcl-studio/projects', '{}')`);
  await press('Bring back'); await until('the projects are back', () => p.run(`Object.keys(App.library.all()).length > 0`));
  check('the library comes back from a copy, all of it', await p.run(`['Bay house', 'Bay house 2'].every((n) => App.library.all()[n])`), await p.run('Object.keys(App.library.all())'));
  await go('updates'); check('updates: nothing was asked by itself', (await text()).includes('Not checked since VCL was opened'));
  await shot('12-updates');
  await go('settings'); check('the settings show the folder', (await text()).includes('Vice City é')); await shot('13-settings');
  // what a click asks the program to open, seen on its way out
  await p.run(`(() => { const w = chrome.webview, was = w.postMessage.bind(w); window.sentOut = []; Object.defineProperty(w, 'postMessage', { configurable: true, value: (m) => { window.sentOut.push(typeof m === 'string' ? m : JSON.stringify(m)); return was(m); } }); })()`);
  const asks = async (words, which, where) => { await p.run('window.sentOut.length = 0'); const there = await press(words, where); await wait(250); return there !== false && (await p.run('window.sentOut.join()')).includes(which); };
  check('the community and the issues open from the settings', await asks('Join us on Fluxer', 'community') && await asks('Report a problem', 'issues'));
  await go('diagnostics'); await until('the diagnostics', async () => (await text()).includes('Export support report')); check('the diagnostics are good', /Everything is in order|remark/.test(await text()), await text()); await shot('14-diagnostics');
  await press('Export support report'); await until('the report', async () => (await dialogText()).includes('support')); check('the report hides the folders', !(await dialogText()).includes('Vice City é')); await shot('15-report'); await press('Cancel', '#layer');
  // ---- credits, and what VCL needs ----
  await go('about');
  check('the community opens from the credits', await asks('Community', 'community'));
  check('the author is named exactly', (await p.run(`document.getElementById('author').textContent`)) === 'is2baad | @i2b' && (await text()).includes('Created by is2baad | @i2b') && !(await p.run(`!!document.querySelector('#author a, #author button')`)));
  check('it says what the project is not', (await text()).includes('unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive'));
  const words = (t) => t.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/[*`]/g, '').replace(/\s+/g, ' ').trim(), credits = readFileSync(join(ROOT, 'payload/licences/CREDITS.md'), 'utf8').replace(/\r/g, '');
  const entries = credits.split('\n').slice(1).join('\n').split(/\n(?=- |#|\n)/).map((x) => words(x.replace(/^\n*(- |#+ )/, ''))).filter(Boolean), shown = words(await p.run(`document.getElementById('credits').textContent`).then((t) => t));
  const lost = entries.filter((x) => !shown.replace(/ /g, '').includes(x.replace(/ /g, '')));
  check(`every entry of CREDITS.md is on the page (${entries.length})`, entries.length > 20 && lost.length === 0, lost);
  const shownAll = await text();
  check('what the application adds is there', ['.NET 10', 'WPF', 'WebView2 SDK', 'Inno Setup'].every((x) => shownAll.includes(x)), shownAll);
  const known = await p.run(`App.call('links')`), used = await p.run(`[...document.querySelectorAll('[data-to]')].map((x) => x.dataset.to)`), strip = (x) => x.replace(/\/$/, '');
  check('every link is in the fixed list, https only', used.length >= 6 && [...used, ...known].every((x) => x.startsWith('https://') && known.some((k) => strip(k) === strip(x))), used);
  const said = [...credits.matchAll(/\]\((https:[^)]+)\)/g)].map((m) => m[1]);
  check('every link of CREDITS.md can be clicked', said.every((x) => used.includes(x)), said.filter((x) => !used.includes(x)));
  await shot('26-credits');
  for (const n of await p.run(`document.querySelectorAll('#texts button').length`).then((n) => [...Array(n).keys()])) { await p.run(`document.querySelectorAll('#texts button')[${n}].click()`); await until('text ' + n, async () => (await dialogText()).length > 200); await p.key('Escape', 'Escape', 27); }
  check('every full text opens and closes', await p.run(`document.querySelector('#layer').hidden`));
  await p.run(`document.querySelector('.who button').focus()`); const seen = new Set(); for (let i = 0; i < 80; i++) { seen.add(await p.run(`(() => { const a = document.activeElement; return a.closest('#page') ? [...document.querySelectorAll('#page button')].indexOf(a) : -1; })()`)); await p.key('Tab', 'Tab', 9); }
  check('every button is reached with the keyboard', (await p.run(`document.querySelectorAll('#page button').length`)) === [...seen].filter((x) => x >= 0).length, [...seen]);
  const fits = () => p.run(`document.getElementById('page').scrollWidth <= document.getElementById('page').clientWidth + 1`);
  await p.size(780, 560); check('the credits fit a narrow window', await fits()); if (shots) await p.shot(shotTo('27-credits-narrow'));
  await go('requirements'); check('what is needed fits a narrow window', await fits()); await p.send('Emulation.clearDeviceMetricsOverride');
  const states = () => p.run(`Object.fromEntries([...document.querySelectorAll('.need')].map((x) => [x.dataset.id, x.dataset.state]))`);
  check('everything is found', JSON.stringify(await states()) === JSON.stringify({ game: 'found', vise: 'found', webview: 'found', dotnet: 'included', python: 'unneeded' }) && (await text()).includes('You have everything'), await states());
  await shot('28-requirements-found');
  writeFileSync(join(game, 'vise-bundle.json'), '{"version":"0.9.5"}'); await go('home'); await go('requirements'); check('an old VISE is said', (await states()).vise === 'old' && (await text()).includes('0.9.5')); await shot('29-requirements-old-vise');
  writeFileSync(join(game, 'vise-bundle.json'), '{"version":"1.1.0"}');
  await p.send('Emulation.clearDeviceMetricsOverride');
  // the keyboard
  await go('home'); await shot('16-home');
  await shot('17-home-1280x720', 1064, 680, 1); await shot('18-home-4k', 1704, 1040, 2);
  if (shots) await p.send('Emulation.clearDeviceMetricsOverride');
  await p.run(`App.dialog([App.el('p', {}, 'x')], [App.button('One', () => {}), App.button('Two', () => {})])`);
  await p.key('Tab', 'Tab', 9); await p.key('Tab', 'Tab', 9);
  check('the keyboard stays in a dialog', await p.run(`document.querySelector('#layer').contains(document.activeElement)`));
  await p.key('Escape', 'Escape', 27); check('Esc closes it', await p.run(`document.querySelector('#layer').hidden`));
  check('no error on the pages, to the end', p.said.length === 0, p.said);
  const loud = s.said.filter((x) => !/40[039]|413/.test(x));
  check('no error in the Studio', loud.length === 0, loud);

  // ---- closing in the middle of a change, and opening again ----
  await p.run('App.studio()'); await wait(400);
  await s.run(`VCLStudio.state.doc.items[0].x += 0.5; VCLStudio.state.dirty = true;`);
  const x = await s.run('VCLStudio.state.doc.items[0].x'), names = await p.run('Object.keys(App.library.all()).sort().join()');
  check('the window closes', await a.close()); check('without an error', a.code === 0, a.code);
  a = await App.start(d, { env }); p = await a.shell();
  check('no welcome the second time', !(await dialogText()).includes('Welcome'));
  check('the projects are still there', names.split(',').length >= 2 && names === await p.run('Object.keys(App.library.all()).sort().join()'), names);
  await p.run('App.studio()'); s = await a.studio();
  check('the plan is as it was when the window closed', Math.abs((await s.run('VCLStudio.state.doc.items[0].x')) - x) < 0.001);
  // a second start brings the first one forward, with a file
  const twice = await App.start(d, { env, args: [shared] });
  check('one window only', (await Promise.race([twice.gone, wait(8000).then(() => 'still there')])) === 0);
  await until('the file is opened', () => s.run(`/^Bay house( \\d)?$/.test(VCLStudio.state.name || '') && Object.keys(JSON.parse(localStorage.getItem('vcl-studio/projects'))).length > 1`));
  check('a file opens in the window that is there', true);
  // the browser part of the Studio stops: it comes back
  await s.send('Page.crash').catch(() => {}); await wait(300);
  const s2 = await a.studio(); check('the Studio comes back after a crash', await s2.run('VCLStudio.state.doc.items.length > 0'));
  await go('settings'); await press('Remove'); await until('the question', async () => (await dialogText()).includes('for good')); await shot('19-remove'); await press('Remove VCL', '#layer'); await until('removed', async () => (await dialogText()).includes('out of the game'));
  check('the mod is gone, the others stay', !existsSync(join(game, 'scripts/vcl.luau')) && existsSync(join(game, 'scripts/other_mod.luau')) && existsSync(join(game, 'scripts/lib/ui_kit.luau')));
  await press('Close', '#layer');
  check('the window closes again', await a.close());
  check('no error in the log', !/error/i.test(a.log().split('\n').filter((l) => !/a page stopped|the Studio stopped/.test(l)).join('\n')), a.log());
  // ---- a computer with nothing on it ----
  const e2 = scratch('ui-bare'); mkdirSync(join(e2, 'disk')); a = await App.start(e2); p = await a.shell();
  await until('the welcome', async () => (await dialogText()).includes('you still need'));
  check('the welcome says what is missing', /Your own copy of the game[\s\S]*Missing[\s\S]*VISE 0\.9\.7 or later[\s\S]*Missing[\s\S]*Official releases of VISE/.test(await dialogText()), await dialogText()); await shot('24-welcome-missing');
  await p.key('Escape', 'Escape', 27); await go('requirements'); check('the page says it too', (await text()).includes('2 things are missing') && (await p.run(`document.querySelectorAll('.need .tag.bad').length`)) === 2, await text()); await shot('25-requirements-missing');
  check('that window closes', await a.close());
} catch (e) { no++; console.log('STOPPED ' + e.stack); if (p) await p.shot(join(d, 'stopped.png')).catch(() => {}); console.log(a.log()); } finally { a.kill(); }
console.log(`ui: ${ok} passed, ${no} failed`);
process.exit(no ? 1 : 0);
