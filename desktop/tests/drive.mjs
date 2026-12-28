// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Starts the real VCL.exe with folders of its own, away from the screen and without taking the focus (VCL_DESKTOP_TEST=1), and
// speaks to its pages with the debugging protocol of the browser control. Nothing to install: Node 22 or later.
import { spawn, execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, existsSync, readFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const HERE = dirname(fileURLToPath(import.meta.url)), ROOT = dirname(HERE);
export const EXE = resolve(process.env.VCL_EXE || join(ROOT, 'src/VCL.Desktop/bin/Release/net10.0-windows/win-x64/VCL.exe'));
export const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
export async function until(what, test, ms = 15000) { const end = Date.now() + ms; for (;;) { let v; try { v = await test(); } catch (e) { v = null; } if (v) return v; if (Date.now() > end) throw new Error('waited in vain: ' + what); await wait(60); } }
const freePort = () => new Promise((ok) => { const s = createServer(); s.listen(0, '127.0.0.1', () => { const { port } = s.address(); s.close(() => ok(port)); }); });

export function newGame(folder, vise = '1.1.0') {
  mkdirSync(join(folder, 'scripts/lib'), { recursive: true }); mkdirSync(join(folder, 'scripts/.data'), { recursive: true });
  writeFileSync(join(folder, 'scripts/lib/ui_kit.luau'), '-- vise'); writeFileSync(join(folder, 'scripts/other_mod.luau'), 'other'); writeFileSync(join(folder, 'Game.exe'), 'not a program'); writeFileSync(join(folder, 'vise-bundle.json'), JSON.stringify({ version: vise }));
  return folder;
}

class Page {
  constructor(url) { this.ws = new WebSocket(url); this.n = 0; this.waits = new Map(); this.said = []; this.open = new Promise((ok, no) => { this.ws.onopen = ok; this.ws.onerror = no; });
    this.ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id) { const w = this.waits.get(m.id); this.waits.delete(m.id); m.error ? w.no(new Error(m.error.message)) : w.ok(m.result); } else if (m.method === 'Runtime.exceptionThrown') this.said.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); else if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') this.said.push(m.params.entry.text + ' ' + (m.params.entry.url || '')); }; }
  send(method, params = {}) { return new Promise((ok, no) => { const id = ++this.n; this.waits.set(id, { ok, no }); this.ws.send(JSON.stringify({ id, method, params })); }); }
  async run(text) { const r = await this.send('Runtime.evaluate', { expression: text, awaitPromise: true, returnByValue: true, userGesture: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; }
  async size(width, height, scale = 1) { await this.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile: false }); await wait(250); }
  async shot(file) { const r = await this.send('Page.captureScreenshot', { format: 'png' }); mkdirSync(dirname(file), { recursive: true }); writeFileSync(file, Buffer.from(r.data, 'base64')); }
  async key(key, code, vk, modifiers = 0, text) { for (const type of ['keyDown', 'keyUp']) await this.send('Input.dispatchKeyEvent', { type, key, code, windowsVirtualKeyCode: vk, modifiers, text: type === 'keyDown' ? text : undefined }); }
}

export class App {
  static async start(folder, o = {}) {
    const a = new App();
    a.folder = folder; a.port = await freePort(); a.t0 = Date.now();
    a.child = spawn(o.exe || EXE, o.args || [], { stdio: 'ignore', env: { ...process.env, VCL_DESKTOP_TEST: '1', VCL_DESKTOP_DATA: join(folder, 'data'), VCL_DESKTOP_SEARCH: o.search || join(folder, 'disk'), WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: '--remote-debugging-port=' + a.port, ...o.env } });
    a.gone = new Promise((ok) => a.child.on('exit', (c) => { a.code = c; ok(c); }));
    return a;
  }
  /** The same program, opened again by itself after an update: found by its place on the disk. What the setup asks of VCL.exe without a window does not count. */
  static async again(old, exe, ms = 60000) {
    const find = () => { const t = execFileSync('powershell', ['-NoProfile', '-Command', `[Console]::OutputEncoding=[Text.Encoding]::UTF8; Get-CimInstance Win32_Process -Filter "Name='VCL.exe'" | Where-Object { $_.ExecutablePath -eq '${exe.replace(/'/g, "''")}' -and $_.CommandLine -notmatch ' --' } | ForEach-Object ProcessId`]).toString().trim(); return t ? Number(t.split(/\s+/)[0]) : 0; };
    const a = new App(), pid = await until('VCL opens again', async () => find(), ms), alive = () => { try { process.kill(pid, 0); return true; } catch (e) { return false; } };
    a.folder = old.folder; a.port = old.port; a.child = { pid, kill: () => { try { process.kill(pid); } catch (e) { /* gone */ } } };
    a.gone = (async () => { while (alive()) await wait(100); a.code = 0; return 0; })();
    return a;
  }
  async targets() { return (await (await fetch(`http://127.0.0.1:${this.port}/json`)).json()).filter((t) => t.type === 'page'); }
  async page(desktop) {
    const t = await until(desktop ? 'the pages' : 'the Studio', async () => (await this.targets()).find((x) => x.url.startsWith('https://studio.vcl.example') && x.url.includes('/desktop/') === desktop), 25000);
    const p = new Page(t.webSocketDebuggerUrl);
    await p.open; await p.send('Runtime.enable'); await p.send('Log.enable'); await p.send('Page.enable');
    return p;
  }
  async shell() { const p = await this.page(true); await until('the first page', () => p.run('!!(window.App && App.state && document.querySelector("#page > *"))')); return p; }
  async studio() { const p = await this.page(false); await until('the Studio', () => p.run('!!(window.VCLStudio && VCLStudio.state && VCLStudio.state.doc)')); return p; }
  /** Closes the window as its own button does. */
  async close(ms = 9000) { execFileSync('powershell', ['-NoProfile', '-Command', `Add-Type -Namespace N -Name W -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessageW(System.IntPtr h, int m, System.IntPtr w, System.IntPtr l);[DllImport("user32.dll")] public static extern bool EnumWindows(P p, System.IntPtr l); public delegate bool P(System.IntPtr h, System.IntPtr l);[DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(System.IntPtr h, out int p);[DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h); public static void Close(int id) { EnumWindows((h, l) => { int p; GetWindowThreadProcessId(h, out p); if (p == id && IsWindowVisible(h)) PostMessageW(h, 0x10, System.IntPtr.Zero, System.IntPtr.Zero); return true; }, System.IntPtr.Zero); }'; [N.W]::Close(${this.child.pid})`]); return Promise.race([this.gone.then(() => true), wait(ms).then(() => false)]); }
  kill() { if (this.code === undefined) this.child.kill(); }
  log() { const f = join(this.folder, 'data/Logs/vcl-desktop.log'); return existsSync(f) ? readFileSync(f, 'utf8') : ''; }
}
export function scratch(name) { const d = join(HERE, 'run', name); rmSync(d, { recursive: true, force: true, maxRetries: 20, retryDelay: 150 }); mkdirSync(d, { recursive: true }); return d; }
