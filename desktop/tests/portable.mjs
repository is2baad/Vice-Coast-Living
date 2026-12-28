// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The portable copy keeps everything beside itself.   node tests/portable.mjs FOLDER-WHERE-THE-ZIP-WAS-UNPACKED
import { App, until, wait } from './drive.mjs';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
const at = join(process.argv[2], 'VCL'); let no = 0;
const check = (n, ok) => { console.log((ok ? 'ok    ' : 'FAIL  ') + n); if (!ok) no++; };
const home = join(process.env.LOCALAPPDATA, 'VCL Desktop'), before = existsSync(home);
delete process.env.VCL_DESKTOP_DATA;
for (const n of ['first', 'second']) {
  const a = await App.start(at, { exe: join(at, 'VCL.exe'), env: { VCL_DESKTOP_DATA: undefined, VCL_DESKTOP_SEARCH: join(at, 'nothing') } });
  try {
    const p = await a.shell(); check(n + ' start: the pages open', true);
    if (n === 'first') await p.run(`App.set('welcome.done', true)`);
    else check('a choice was kept', (await p.run('App.state.ready')) === true);
    await p.run('App.studio()'); await a.studio(); check(n + ' start: the Studio opens', true);
    check(n + ' start: closes', await a.close());
  } catch (e) { check(n + ' start: ' + e.message, false); a.kill(); }
  await wait(1500);
}
check('its Data folder is beside it', existsSync(join(at, 'Data')));
check('nothing in the profile of the player', existsSync(home) === before);
console.log(`portable: ${no} failed`); process.exit(no ? 1 : 0);
