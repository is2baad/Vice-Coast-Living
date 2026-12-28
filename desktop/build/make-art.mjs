// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the pictures of the installer (installer/art) from the scene of the home page and the logo, with VCL itself.  node build/make-art.mjs
import { App, scratch, ROOT, wait } from '../tests/drive.mjs';
import { join } from 'node:path';
const a = await App.start(scratch('art'));
try {
  const p = await a.shell();
  await p.run(`document.querySelector('#aurora').remove(); document.querySelectorAll('main, #layer').forEach((x) => x.remove()); const s = document.createElement('div'); s.id = 'art'; s.style = 'position:fixed;inset:0;overflow:hidden'; document.body.append(s); document.body.classList.add('calm');`);
  const make = async (name, w, h, html) => { await p.run(`document.getElementById('art').innerHTML = ${html}`); await p.size(w, h, 1); await wait(200); await p.shot(join(ROOT, 'installer/art', name + '.png')); };
  // the back of every page: night, with an evening light in the corners
  await make('back', 1272, 922, `'<div style="position:absolute;inset:0;background:radial-gradient(60% 55% at 100% 0,rgba(255,62,150,.22),transparent 70%),radial-gradient(55% 60% at 0 100%,rgba(120,60,220,.30),transparent 72%),rgb(24,12,44)"></div>'`);
  // the first and the last page: the house at the end of the day, tall, with the logo
  await make('side', 430, 824, `'<div style="position:absolute;inset:0">' + VCLScene.draw().replace('viewBox="0 0 1200 420"', 'viewBox="843 -240 356 682"').replace('xMaxYMax slice', 'xMidYMid slice').replace('<svg ', '<svg style="width:100%;height:100%" ').replace('<rect width="1200" height="293" fill="url(#sky)"/>', '<rect y="-260" width="1260" height="553" fill="url(#sky)"/>') + '</div><img src="img/mark.svg" style="position:absolute;left:36px;top:40px;width:104px">'`);
  await make('small', 159, 159, `'<img src="img/mark.svg" style="position:absolute;inset:0;width:100%">'`);
} finally { await a.close(); a.kill(); }
