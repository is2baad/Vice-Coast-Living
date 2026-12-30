// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The pages that install VISE, with the real program behind them (VCL.Tests --desk), in a Chromium browser that has no window.
//   node tests/vise.mjs [shots]        VCL_BROWSER: the browser, else Chrome or Edge at its usual place
// The games, the archive of VISE and the network are made up. Nothing is shown, and nothing connects.
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { ROOT, scratch, until, wait } from './drive.mjs';

let ok = 0, no = 0;
const check = (what, yes, more) => { if (yes) ok++; else { no++; console.log('FAIL  ' + what + (more === undefined ? '' : '\n      ' + JSON.stringify(more))); } };
const shots = process.argv.includes('shots'), d = scratch('vise'), at = (...x) => join(d, ...x);
const BROWSER = process.env.VCL_BROWSER || ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe'].find(existsSync);
if (!BROWSER) { console.log('vise: no browser to show the pages. Set VCL_BROWSER.'); process.exit(1); }

// ---- the program ----
const desk = spawn(process.env.VCL_TESTS || join(ROOT, 'tests/VCL.Tests/bin/Release/net10.0-windows/VCL.Tests.exe'), ['--desk', d], { stdio: ['pipe', 'pipe', 'inherit'], windowsHide: true });
const asked = new Map(), opened = [];
let turn = 0, tell = () => {};
createInterface({ input: desk.stdout }).on('line', (l) => { const m = JSON.parse(l); if (m.event === 'opened') opened.push(m.value.address); else if (m.event) tell(m); else { asked.get(m.id)?.(m); asked.delete(m.id); } });
const send = (o) => new Promise((done) => { const id = ++turn; asked.set(id, done); desk.stdin.write(JSON.stringify({ ...o, id }) + '\n'); });
const set = (o) => send({ set: o });

// ---- the browser: every request of the page is answered by the program, as the window does ----
const web = spawn(BROWSER, ['--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check', '--disable-background-networking', '--disable-component-update', '--disable-sync', '--disable-extensions', '--mute-audio', '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1', '--user-data-dir=' + at('browser'), '--remote-debugging-port=0', '--window-size=1144,820', 'about:blank'], { stdio: 'ignore', windowsHide: true });
let ws, n = 0;
const waits = new Map(), errors = [], calls = [];
const cdp = (method, params = {}) => new Promise((yes, not) => { const id = ++n; waits.set(id, { yes, not }); ws.send(JSON.stringify({ id, method, params })); });
const run = async (t) => { const r = await cdp('Runtime.evaluate', { expression: t, awaitPromise: true, returnByValue: true, userGesture: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
const BRIDGE = `(() => { const hear = []; Object.defineProperty(window, 'chrome', { value: { webview: { postMessage: (m) => window.outward(JSON.stringify(m)), addEventListener: (_, f) => hear.push(f) } } }); window.inward = (m) => hear.forEach((f) => f({ data: m })); })()`;
async function heard(m) {
  if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
  if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') errors.push(m.params.entry.text);
  if (m.method === 'Fetch.requestPaused') {
    const u = new URL(m.params.request.url), r = u.origin === 'https://studio.vcl.example' ? await send({ get: u.pathname + u.search }) : { status: 403, type: 'text/plain', body: '', headers: [] };
    await cdp('Fetch.fulfillRequest', { requestId: m.params.requestId, responseCode: r.status, responseHeaders: [...r.headers, { name: 'Content-Type', value: r.type }], body: r.body }).catch(() => {});
  }
  if (m.method === 'Runtime.bindingCalled') {
    const q = JSON.parse(m.params.payload);
    calls.push(q.call);
    if (q.call === 'ready') return run(`inward({ event: 'page', value: { name: 'home' } })`);
    if (q.call === 'go') return run(`inward({ event: 'page', value: { name: ${JSON.stringify(q.args.page)} } })`);
    const a = await send({ call: q.call, args: q.args });
    await run(`inward(${JSON.stringify({ ...a, id: q.id })})`);
  }
}
const text = (q = '#page') => run(`document.querySelector(${JSON.stringify(q)})?.innerText || ''`), box = () => text('#layer .box');
const press = (words, inside = '#layer') => run(`(() => { const b = [...document.querySelectorAll(${JSON.stringify(inside)} + ' button')].filter((x) => x.offsetParent && !x.disabled).find((x) => x.innerText.trim().startsWith(${JSON.stringify(words)})); if (!b) return false; b.click(); return true; })()`);
const must = async (words, inside) => check('the button "' + words + '" is there', await press(words, inside), await box());
const sees = (words, ms) => until('"' + words + '"', async () => (await box()).includes(words), ms).then(() => true, async () => { check('it says "' + words + '"', false, await box()); return false; });
const go = async (name) => { await run(`App.go('${name}')`); await until('page ' + name, () => run(`App.page === '${name}'`)); await wait(300); };
const key = async (k, code, vk) => { for (const type of ['keyDown', 'keyUp']) await cdp('Input.dispatchKeyEvent', { type, key: k, code, windowsVirtualKeyCode: vk, text: type === 'keyDown' && k === 'Enter' ? '\r' : undefined }); };
const size = (width, height) => cdp('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
const shot = async (name) => { if (!shots) return; await wait(500); const r = await cdp('Page.captureScreenshot', { format: 'png' }); mkdirSync(join(ROOT, 'reports/screenshots'), { recursive: true }); writeFileSync(join(ROOT, 'reports/screenshots', 'vise-' + name + '.png'), Buffer.from(r.data, 'base64')); };
const read = (...x) => (existsSync(at(...x)) ? readFileSync(at(...x), 'utf8') : null);

const stop = () => { ws?.close(); web.kill(); desk.kill(); }, late = setTimeout(() => { console.log('STOPPED: too long'); stop(); process.exit(1); }, 120000);
try {
  const port = await until('the browser', () => (existsSync(at('browser/DevToolsActivePort')) ? readFileSync(at('browser/DevToolsActivePort'), 'utf8').split('\n')[0] : null), 30000);
  const target = await until('a page', async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page'));
  ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((yes, not) => { ws.onopen = yes; ws.onerror = not; });
  ws.onmessage = (e) => { const m = JSON.parse(e.data), w = waits.get(m.id); if (w) { waits.delete(m.id); m.error ? w.not(new Error(m.error.message)) : w.yes(m.result); } else heard(m).catch((x) => errors.push(String(x))); };
  tell = (m) => run(`window.inward && inward(${JSON.stringify(m)})`).catch(() => {});
  for (const x of ['Runtime', 'Log', 'Page']) await cdp(x + '.enable');
  await cdp('Runtime.addBinding', { name: 'outward' }); await cdp('Page.addScriptToEvaluateOnNewDocument', { source: BRIDGE }); await cdp('Fetch.enable', { patterns: [{ urlPattern: '*' }] });
  await size(1144, 820);
  await cdp('Page.navigate', { url: 'https://studio.vcl.example/desktop/index.html' });

  // ---- the first minute, on a computer that has the game and no VISE ----
  await sees('Welcome', 20000);
  await must('With my game'); await sees('Where is your game?'); await sees('VISE is not there yet');
  await shot('1-folder');
  await must('Continue'); await sees('VCL needs VISE');
  const said = await box();
  check('who makes it, its licence, its weight, what is written, what stays', ['letilav0, not by the author of VCL', 'MIT License', 'xinput1_4.dll', 'vise_core.dll', 'vise.ini', 'dxgi.dll', 'The game, your saves, and other mods', 'made up It was not tried on other computers', 'No program of VISE is run'].every((x) => said.includes(x)), said);
  check('nothing is downloaded or written before the click', !calls.includes('vise.install') && read('disk/Clean/vise_core.dll') === null);
  await shot('2-what');
  await must('Read the licence'); await sees('Copyright (c) 2026 letilav0'); await must('Close'); await run('App.guide()'); await sees('VCL needs VISE');
  // with the keyboard only
  check('the focus is in the box, and not on the button that installs', await run(`document.querySelector('#layer').contains(document.activeElement) && !document.activeElement.innerText.startsWith('Install')`));
  const reached = new Set(); for (let i = 0; i < 12; i++) { reached.add(await run('document.activeElement.innerText')); await key('Tab', 'Tab', 9); }
  check('every button is reached with the keyboard', ['Read the licence', 'Official page of VISE', 'Is there a newer one?', 'Not now', 'Install VISE 1.2.0'].every((x) => reached.has(x)), [...reached]);
  await must('Official page of VISE'); await wait(200); check('the official page', opened.at(-1) === 'https://github.com/letilav0/VISE/releases', opened);
  await must('Is there a newer one?'); await sees('VISE 1.2.1 is out. It was not tried with VCL yet'); await shot('3-newer');
  // refused, then done
  await set({ spoil: true }); await must('Install VISE 1.2.0'); await sees('not the one VCL was tried with'); check('nothing was written', read('disk/Clean/vise_core.dll') === null); await shot('4-refused'); await set({ spoil: false });
  await set({ full: true }); await must('Try again'); await sees('VCL needs VISE'); await must('Install VISE 1.2.0'); await sees('What was there is back as it was'); check('a full disk leaves nothing', read('disk/Clean/vise_core.dll') === null && !existsSync(at('disk/Clean/plugins'))); await set({ full: false });
  await must('Try again'); await sees('VCL needs VISE'); await run(`[...document.querySelectorAll('#layer .foot button')].at(-1).focus()`); await key('Enter', 'Enter', 13);
  await sees('VISE 1.2.0 is in your game', 20000); check('it is there', read('disk/Clean/vise_core.dll') === 'core 1.2.0'); await shot('5-done');
  await must('Continue with VCL'); await sees('Ready to install'); await must('Install'); await sees('is in your game', 30000); await must('Done');
  check('then VCL', existsSync(at('disk/Clean/scripts/vcl.luau')));
  await run(`App.set('updates.asked', true)`);
  // ---- more memory for mods ----
  await go('settings'); await must('Look at memory', '#page'); await sees('Give VCL more memory?'); const ini = read('disk/Clean/vise.ini'), said2 = await box();
  check('what it changes is said first', ['16 MB', '32 MB', 'vise.ini', 'for every mod', 'You can go back'].every((x) => said2.includes(x)), said2); await shot('13-memory');
  await must('Give VCL more memory'); await sees('Mods can use 32 MB each'); check('written, and the rest is as it was', read('disk/Clean/vise.ini').startsWith(ini) && read('disk/Clean/vise.ini').includes('max_memory_bytes = 33554432')); await shot('14-memory-given');
  await must('Go back to the former limit'); await sees('The former setting is back'); check('the same file again', read('disk/Clean/vise.ini') === ini);
  await set({ running: at('disk/Clean') }); await run('App.refresh().then(() => App.memory())'); await sees('The game is running'); check('not while it runs', await run(`[...document.querySelectorAll('#layer .foot button')].find((b) => b.innerText.startsWith('Give VCL')).disabled`));
  await set({ running: '' }); await must('Look again'); await wait(300); await must('Close');
  // ---- the way back ----
  await go('settings'); check('the settings speak of it', (await text()).includes('VISE in the game')); await must('Look at VISE', '#page'); await sees('is in your game'); await shot('6-installed');
  await must('Remove VISE'); await sees('Remove VISE?'); await must('Remove VISE'); await sees('Remove VCL first'); await must('Close');
  await run(`App.call('mod.remove', {})`); await run('App.vise()'); await sees('is in your game'); await must('Remove VISE'); await sees('Remove VISE?'); await must('Remove VISE'); await sees('VISE is out of the game'); check('gone', read('disk/Clean/vise_core.dll') === null && existsSync(at('disk/Clean/scarlett.exe'))); await must('Close');
  await go('home'); check('the home page says what is needed', (await text()).includes('VISE is needed'), await text()); await shot('7-home');
  await go('requirements'); check('so do the requirements', (await run(`document.querySelector('[data-id=vise]').innerText`)).includes('Look at VISE')); await go('diagnostics'); check('and the diagnostics', (await text()).includes('Look at VISE'));
  // ---- other folders ----
  const choose = async (name) => { await set({ folder: at('other', name) }); await run('void App.pickGame(() => App.guide())'); };
  await choose('Renamed'); await sees('Is this your game?'); await shot('8-unsure'); await must('Cancel'); await wait(200); check('"Cancel" keeps the former folder', (await run('App.state.game.path')).includes('Clean'));
  await choose('Several'); await sees('This folder cannot be used'); await sees('installer of VISE'); await shot('9-refused-folder'); await must('Close');
  await choose('Older'); await sees('Ready to install'); await must('Look at VISE 1.2.0'); await sees('VISE 0.9.7 is here'); await sees('garages'); await sees('other.asi'); check('it can be kept', (await box()).includes('Keep 0.9.7')); await shot('10-older');
  await must('Update to VISE 1.2.0'); await sees('VISE 1.2.0 is in your game', 20000); await must('Close'); check('updated, the mod of somebody else is there', read('other/Older/vise_core.dll') === 'core 1.2.0' && read('other/Older/plugins/other.asi') === 'another mod' && read('other/Older/vise.ini').includes('30'));
  await run('App.vise()'); await sees('Put back VISE 0.9.7'); await must('Put back VISE 0.9.7'); await sees('Put back VISE 0.9.7?'); await must('Put it back'); await sees('VISE 0.9.7 is back'); check('and back', read('other/Older/vise_core.dll') === 'core 0.9.7'); await must('Close');
  await choose('Newer'); await sees('Ready to install'); await must('Not now'); await run('App.vise()'); await sees('newer than 1.2.0'); check('a newer one is told, with the way down', !/Update to|Install VISE|Repair/.test(await box()) && (await box()).includes('black screen') && read('other/Newer/vise_core.dll') === 'core 1.2.1', await box()); await shot('10-newer');
  await must('Go back to VISE 1.2.0'); await sees('VISE 1.2.0 is in your game', 20000); check('the older one is there', read('other/Newer/vise_core.dll') === 'core 1.2.0'); await must('Close');
  await run('App.vise()'); await sees('Put back VISE 1.2.1'); await must('Put back VISE 1.2.1'); await sees('Put back VISE 1.2.1?'); await must('Put it back'); await sees('VISE 1.2.1 is back'); check('and the newer one again', read('other/Newer/vise_core.dll') === 'core 1.2.1'); await must('Close');
  // ---- while it runs, and narrow ----
  await set({ folder: at('disk/Clean') }); await run('void App.pickGame(() => App.guide())'); await sees('VCL needs VISE'); await set({ running: at('disk/Clean') }); await run('App.refresh().then(() => App.vise())'); await sees('The game is running');
  check('nothing can be installed while it runs', await run(`[...document.querySelectorAll('#layer .foot button')].find((b) => b.innerText.startsWith('Install VISE')).disabled`)); await set({ running: '' }); await must('Look again'); await sees('VCL needs VISE');
  await size(780, 560); await wait(300); check('a narrow window holds it', await run(`(() => { const b = document.querySelector('#layer .box'), f = b.querySelector('.foot').getBoundingClientRect(); return b.scrollWidth <= b.clientWidth + 1 && f.bottom <= innerHeight && f.right <= innerWidth; })()`)); await shot('11-narrow');
  await key('Escape', 'Escape', 27); await size(1144, 820);
  await go('about'); await run(`document.getElementById('vise').scrollIntoView()`); check('the credits name its author', /VISE[\s\S]*letilav0\. MIT License/.test(await run(`document.getElementById('vise').innerText`))); await shot('12-credits');
  check('no error on the pages', errors.length === 0, errors);
} catch (e) { no++; console.log('STOPPED ' + e.stack); errors.forEach((x) => console.log('      ' + x)); await shot('stopped').catch(() => {}); } finally { clearTimeout(late); stop(); }
console.log(`vise: ${ok} passed, ${no} failed`);
process.exit(no ? 1 : 0);
