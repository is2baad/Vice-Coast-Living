// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// A real update, from the button to the new version that opens by itself, on made-up folders. The new version comes from a folder of
// this computer in place of GitHub; everything else is what a player gets, but for the questions of Windows.
//   node tests/update.mjs archive|locked|setup NEW-DIST NEW-VERSION [OLD-DIST]
// "setup" writes the usual entries of an installed program and removes them; it does not start when VCL Desktop is installed here.
import { App, scratch, newGame, wait, until, ROOT } from './drive.mjs';
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync, mkdirSync, readdirSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';

const [kind, fresh, version, old = join(ROOT, 'dist')] = process.argv.slice(2), setup = kind === 'setup';
let no = 0; const check = (n, ok, more) => { console.log((ok ? 'ok    ' : 'FAIL  ') + n + (ok || more === undefined ? '' : '\n      ' + JSON.stringify(more))); if (!ok) no++; };
const key = 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{7C1B5E0A-52D3-4E0B-9C1E-3A6E6B0F7D21}_is1', reg = (name) => { try { return execFileSync('reg', ['query', key, '/v', name], { stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim().split(/\s{4}/).at(-1); } catch (e) { return null; } };
if (setup && reg('DisplayName')) { console.log('VCL Desktop is installed on this computer. The test was not started.'); process.exit(2); }

const d = scratch('update-' + kind), game = newGame(join(d, 'disk', 'Vice City é'), '1.1.0'), at = setup ? join(d, 'Program é folder') : join(d, 'My VCL', 'VCL'), exe = join(at, 'VCL.exe'), data = setup ? join(d, 'data') : join(at, 'Data');
const name = setup ? 'VCL-Setup.exe' : 'VCL-Desktop-Portable.zip', file = resolve(fresh, name), list = join(d, 'releases.json');
writeFileSync(list, JSON.stringify([{ tag_name: 'v' + version, name: 'v' + version, body: 'Test', draft: false, prerelease: false, published_at: '2027-01-01T00:00:00Z', html_url: 'https://github.com/is2baad/Vice-Coast-Living/releases/tag/v' + version, assets: [{ name, size: statSync(file).size, digest: 'sha256:' + createHash('sha256').update(readFileSync(file)).digest('hex') }] }]));
const env = { VCL_DESKTOP_TEST: '1', VCL_DESKTOP_DATA: setup ? data : undefined, VCL_DESKTOP_SEARCH: join(d, 'disk'), VCL_DESKTOP_UPDATES: list, VCL_DESKTOP_UPDATES_FILES: resolve(fresh), VCL_DESKTOP_TEST_ANSWERS: join(d, 'answers.txt') };
const inGame = () => JSON.parse(readFileSync(join(game, 'vcl-installed.json'), 'utf8')).version, wrong = () => readFileSync(join(at, 'files.sha256'), 'utf8').split('\n').filter(Boolean).filter((l) => { const f = join(at, l.slice(66)); return !existsSync(f) || createHash('sha256').update(readFileSync(f)).digest('hex').toUpperCase() !== l.slice(0, 64); });
let a, lock, before;
try {
  if (setup) execFileSync(resolve(old, name), ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/DIR=' + at], { env: { ...process.env, ...env } });
  else { mkdirSync(join(d, 'My VCL')); execFileSync('powershell', ['-NoProfile', '-Command', `Add-Type -A System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory('${resolve(old, name)}', '${join(d, 'My VCL')}')`]); writeFileSync(join(at, 'my notes.txt'), 'mine'); }
  a = await App.start(d, { exe, env }); let p = await a.shell();
  const was = await p.run('App.state.version'), text = (q) => p.run(`document.querySelector('${q}')?.innerText || ''`);
  const press = (w, q) => p.run(`(() => { const b = [...document.querySelectorAll('${q} button')].find((x) => x.offsetParent && !x.disabled && x.innerText.trim().startsWith('${w}')); if (!b) return false; b.click(); return true; })()`);
  await until('the welcome', async () => (await text('#layer .box')).length > 0);
  await p.run(`(async () => { App.close(); App.state = await App.call('game.use', { path: ${JSON.stringify(game)} }); await App.call('mod.install'); await App.set('welcome.done', true); localStorage.setItem('vcl-studio/projects', '{"Kept é":{"saved":"2026-12-28T00:00:00Z","project":null}}'); })()`);
  check('the old version is in the game', inGame() === was, inGame());
  const oldMod = readFileSync(join(game, 'scripts/vcl.luau'));
  // the question, once
  await p.run('App.show()'); await until('the question', async () => (await text('#layer .box')).includes('Tell you when a new version is out?'));
  check('nothing was asked of GitHub before the answer', (await p.run('App.state.updates.checked')) === false && !(await p.run(`App.state.settings['updates.auto']`)));
  await press('Yes', '#layer'); await until('the new version is said', async () => (await text('#page')).includes('VCL ' + version + ' is available'));
  check('the answer is kept', await p.run(`App.state.settings['updates.auto'] && App.state.settings['updates.asked']`));
  before = kind === 'locked' ? readFileSync(join(at, 'files.sha256'), 'utf8') : '';
  if (kind === 'locked') { lock = spawn('powershell', ['-NoProfile', '-Command', `$f=[IO.File]::Open('${join(at, 'payload', 'studio', 'index.html')}','Open','Read','Read'); 'held'; Start-Sleep 90`]); await new Promise((ok) => lock.stdout.once('data', ok)); }
  check('the button is there', await press('Update', '#page .hint'));
  await until('what will happen', async () => (await text('#layer .box')).includes('Update to VCL ' + version)); check('it says what will happen', /exactly the published one[\s\S]*opens again[\s\S]*in your game is updated too/.test(await text('#layer .box')), await text('#layer .box'));
  const t0 = Date.now(); await press('Update', '#layer .foot');
  check('the window closes by itself', (await Promise.race([a.gone, wait(40000).then(() => 'still there')])) === 0);
  a = await App.again(a, exe, 90000); p = await a.shell(); console.log(`      open again after ${Math.round((Date.now() - t0) / 100) / 10} s`);
  if (kind === 'locked') {
    await until('it says so', async () => (await text('#layer .box')).includes('did not finish'));
    check('the old version is back, and says why', (await p.run('App.state.version')) === was && (await text('#layer .box')).includes('put back'), await text('#layer .box'));
    check('every file of the old version is there and right', wrong().length === 0 && readFileSync(join(at, 'files.sha256'), 'utf8') === before, wrong().slice(0, 5)); check('the game was not touched', inGame() === was);
  } else {
    check('the new version is open', (await p.run('App.state.version')) === version, await p.run('App.state.version'));
    check('it says it', await until('the message', async () => (await text('#toasts')).includes('VCL is now ' + version), 5000).catch(() => false), await text('#layer .box'));
    check('every file is there and right', wrong().length === 0, wrong().slice(0, 5));
    const mod = join(at, 'payload/mod/scripts'), list = readdirSync(mod, { recursive: true }).filter((f) => statSync(join(mod, f)).isFile()), missed = list.length < 100 ? ['only ' + list.length + ' files'] : list.filter((f) => !existsSync(join(game, 'scripts', f)) || !readFileSync(join(game, 'scripts', f)).equals(readFileSync(join(mod, f))));
    check('the mod in the game is the new one', inGame() === version && missed.length === 0 && !readFileSync(join(game, 'scripts/vcl.luau')).equals(oldMod), missed.slice(0, 5));
    check('the other mod is as it was', readFileSync(join(game, 'scripts/other_mod.luau'), 'utf8') === 'other');
    if (setup) check('Windows knows the new version', reg('DisplayVersion') === version, reg('DisplayVersion'));
  }
  check('the projects and the settings are kept', (await p.run(`localStorage.getItem('vcl-studio/projects')`)).includes('Kept é') && (await p.run(`App.state.settings['updates.asked'] && App.state.ready && !!App.state.game`)));
  if (!setup) check('what the player put in the folder stays', readFileSync(join(at, 'my notes.txt'), 'utf8') === 'mine' && existsSync(join(at, 'portable.txt')));
  if (lock) lock.kill();
  check('what was downloaded is deleted', await until('the folder goes', () => !existsSync(join(data, 'Updates')), 35000).catch(() => false), existsSync(join(data, 'Updates')) && readdirSync(join(data, 'Updates')));
  check('no error on the pages', p.said.length === 0, p.said);
  check('it closes', await a.close());
} catch (e) { no++; console.log('STOPPED ' + e.stack); try { const q = await a.shell(); console.log(JSON.stringify(await q.run(`({ page: App.page, ready: App.state.ready, settings: App.state.settings, box: document.querySelector('#layer .box')?.innerText, hidden: document.getElementById('layer').hidden })`))); } catch (x) { /* closed */ } const f = join(data, 'Logs/vcl-desktop.log'); if (existsSync(f)) console.log(readFileSync(f, 'utf8').split('\n').filter((l) => !l.includes('written:')).slice(-25).join('\n')); if (a) a.kill(); } finally {
  if (lock) lock.kill();
  if (setup && existsSync(join(at, 'unins000.exe'))) { execFileSync(join(at, 'unins000.exe'), ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'], { env: { ...process.env, ...env } }); check('removed, and Windows forgot it', await until('gone', () => !reg('DisplayName'), 30000).catch(() => false)); }
}
console.log(`update ${kind}: ${no} failed`); process.exit(no ? 1 : 0);
