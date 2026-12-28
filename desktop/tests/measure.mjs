// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Times and memory of the real program, away from the screen.   VCL_EXE=... node tests/measure.mjs
// "First page" is from the start of the process to a page that can be used. Memory is the private working set of VCL.exe and of its browser processes.
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';
import { App, scratch, wait, newGame, EXE } from './drive.mjs';
const d = scratch('measure'); newGame(join(d, 'disk/Game'));
const ps = (t) => execFileSync('powershell', ['-NoProfile', '-Command', t]).toString().trim();
const mine = (a) => `$all = Get-CimInstance Win32_Process; $ids = @(${a.child.pid}); for ($k = 0; $k -lt 4; $k++) { $ids += @($all | Where-Object { $ids -contains $_.ParentProcessId -and $ids -notcontains $_.ProcessId } | ForEach-Object ProcessId) }; `;
const memory = (a) => ps(mine(a) + `$m = Get-CimInstance Win32_PerfRawData_PerfProc_Process | Where-Object { $ids -contains $_.IDProcess }; '{0} MB in {1} processes' -f [int](($m | Measure-Object WorkingSetPrivate -Sum).Sum / 1MB), @($m).Count`);
const cpu = (a) => Number(ps(mine(a) + `$x = 0; Get-Process -Id $ids -ErrorAction SilentlyContinue | ForEach-Object { $x += $_.TotalProcessorTime.TotalMilliseconds }; [int]$x`));
const idle = async (a) => { const x = cpu(a), t = Date.now(); await wait(10000); const y = cpu(a); return ((y - x) / (Date.now() - t) * 100).toFixed(1) + ' % of one core over 10 s'; };
console.log(EXE);
for (const n of ['first start, new profile', 'second start', 'third start', 'fourth start']) {
  const a = await App.start(d); const p = await a.shell(); console.log(`${n}: first page after ${Date.now() - a.t0} ms`);
  if (n.startsWith('first')) await p.run(`App.set('welcome.done', true)`);          // no welcome over the home page when it is measured
  if (n === 'fourth start') {
    await wait(14000);
    console.log('a dialog is open: ' + await p.run(`!document.querySelector('#layer').hidden`)); console.log('home page: ' + memory(a)); console.log('home page, nothing to do: ' + await idle(a));
    const t = Date.now(); await p.run('App.studio()'); const s = await a.studio(); console.log(`the Studio opens in ${Date.now() - t} ms`);
    await wait(14000); console.log('with the Studio: ' + memory(a)); console.log('with the Studio, nothing to do: ' + await idle(a));
  }
  const ids = ps(mine(a) + `$ids -join ','`), t = Date.now(); console.log(`closes: ${await a.close()} in ${Date.now() - t} ms`); await wait(2500);
  console.log('processes left: ' + ps(`@(Get-Process -Id ${ids} -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'VCL|msedgewebview2' }).Count`));
}
