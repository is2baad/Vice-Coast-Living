// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws contact sheets of the local model shapes (studio/models/*.json), to choose furniture by looking at it.
//
//   node tools/contact_sheet.js <out.png> [--models dir] [--cols 6] [--cell 260] [--back] <model> <model> ...
//   node tools/contact_sheet.js <out.png> --list names.txt
//
// Shapes only: the meshes hold no colour and no texture, so a sheet says what a model IS (a made bed or a bare
// base, a clean sofa or a torn one), never what colour it has. Each cell shows the model from the front (its -Y
// side; --back turns it around), its name and its size in metres. No dependency: a small z-buffer renderer and a
// PNG writer. The sheets show game shapes: they stay on this machine, like the meshes.
'use strict';
const fs = require('fs'), path = require('path'), zlib = require('zlib');

const FONT = {};     // 5x7 letters, one number per row
('0:14,17,19,21,25,17,14|1:4,12,4,4,4,4,14|2:14,17,1,2,4,8,31|3:31,2,4,2,1,17,14|4:2,6,10,18,31,2,2|5:31,16,30,1,1,17,14|6:6,8,16,30,17,17,14|' +
 '7:31,1,2,4,8,8,8|8:14,17,17,14,17,17,14|9:14,17,17,15,1,2,12|a:0,0,14,1,15,17,15|b:16,16,22,25,17,17,30|c:0,0,14,16,16,17,14|d:1,1,13,19,17,17,15|' +
 'e:0,0,14,17,31,16,14|f:6,9,8,28,8,8,8|g:0,15,17,17,15,1,14|h:16,16,22,25,17,17,17|i:4,0,12,4,4,4,14|j:2,0,6,2,2,18,12|k:16,16,18,20,24,20,18|' +
 'l:12,4,4,4,4,4,14|m:0,0,26,21,21,17,17|n:0,0,22,25,17,17,17|o:0,0,14,17,17,17,14|p:0,0,30,17,30,16,16|q:0,0,13,19,15,1,1|r:0,0,22,25,16,16,16|' +
 's:0,0,14,16,14,1,30|t:8,8,28,8,8,9,6|u:0,0,17,17,17,19,13|v:0,0,17,17,17,10,4|w:0,0,17,17,21,21,10|x:0,0,17,10,4,10,17|y:0,0,17,17,15,1,14|' +
 'z:0,0,31,2,4,8,31|_:0,0,0,0,0,0,31|.:0,0,0,0,0,12,12|-:0,0,0,31,0,0,0|?:14,17,1,2,4,0,4').split('|').forEach((s) => {
  FONT[s[0]] = s.slice(2).split(',').map(Number);
});

function canvas(w, h) {
  const px = new Uint8Array(w * h * 3).fill(18);
  return { w, h, px, set(x, y, r, g, b) { if (x >= 0 && y >= 0 && x < w && y < h) { const i = (y * w + x) * 3; px[i] = r; px[i + 1] = g; px[i + 2] = b; } } };
}
function text(c, x, y, s, col) {
  for (const ch of String(s).toLowerCase()) {
    const g = FONT[ch];
    if (g) for (let r = 0; r < 7; r++) for (let k = 0; k < 5; k++) if (g[r] & (16 >> k)) c.set(x + k, y + r, col[0], col[1], col[2]);
    x += 6;
  }
}
function png(c) {
  const crcT = new Int32Array(256).map((_, n) => { let k = n; for (let i = 0; i < 8; i++) k = k & 1 ? 0xEDB88320 ^ (k >>> 1) : k >>> 1; return k; });
  const crc = (b) => { let v = -1; for (const x of b) v = crcT[(v ^ x) & 255] ^ (v >>> 8); return (v ^ -1) >>> 0; };
  const part = (type, data) => {
    const b = Buffer.alloc(12 + data.length);
    b.writeUInt32BE(data.length, 0); b.write(type, 4, 'latin1'); data.copy(b, 8); b.writeUInt32BE(crc(b.subarray(4, 8 + data.length)), 8 + data.length);
    return b;
  };
  const head = Buffer.alloc(13); head.writeUInt32BE(c.w, 0); head.writeUInt32BE(c.h, 4); head[8] = 8; head[9] = 2;
  const raw = Buffer.alloc((c.w * 3 + 1) * c.h);
  for (let y = 0; y < c.h; y++) Buffer.from(c.px.buffer, y * c.w * 3, c.w * 3).copy(raw, y * (c.w * 3 + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part('IHDR', head), part('IDAT', zlib.deflateSync(raw)), part('IEND', Buffer.alloc(0))]);
}

// One mesh in the square (x0, y0, size): three-quarter view from above, light from the camera's left.
function draw(c, x0, y0, size, mesh, back) {
  const v = mesh.v, t = mesh.i, n = v.length / 3;
  const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (let i = 0; i < n; i++) for (let k = 0; k < 3; k++) { const p = v[3 * i + k]; if (p < lo[k]) lo[k] = p; if (p > hi[k]) hi[k] = p; }
  const mid = [0, 1, 2].map((k) => (lo[k] + hi[k]) / 2);
  const yaw = (back ? Math.PI : 0) + 0.6, tilt = 0.42;
  const cy = Math.cos(yaw), sy = Math.sin(yaw), ct = Math.cos(tilt), st = Math.sin(tilt);
  const P = new Float64Array(n * 3);
  let ax = 1e9, bx = -1e9, ay = 1e9, by = -1e9;
  for (let i = 0; i < n; i++) {
    const x = v[3 * i] - mid[0], y = v[3 * i + 1] - mid[1], z = v[3 * i + 2] - mid[2];
    const X = x * cy + y * sy, D = -x * sy + y * cy, Y = z * ct + D * st, Z = D * ct - z * st;   // X right, Y up, Z away
    P[3 * i] = X; P[3 * i + 1] = Y; P[3 * i + 2] = Z;
    ax = Math.min(ax, X); bx = Math.max(bx, X); ay = Math.min(ay, Y); by = Math.max(by, Y);
  }
  const s = (size - 16) / Math.max(bx - ax, by - ay, 1), ox = x0 + size / 2 - s * (ax + bx) / 2, oy = y0 + size / 2 + s * (ay + by) / 2;
  const zb = new Float64Array(size * size).fill(1e18);
  for (let q = 0; q < t.length; q += 3) {
    const a = t[q] * 3, b = t[q + 1] * 3, d = t[q + 2] * 3;
    const x1 = ox + s * P[a], y1 = oy - s * P[a + 1], x2 = ox + s * P[b], y2 = oy - s * P[b + 1], x3 = ox + s * P[d], y3 = oy - s * P[d + 1];
    const area = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1);
    if (Math.abs(area) < 1e-9) continue;
    const e1 = [P[b] - P[a], P[b + 1] - P[a + 1], P[b + 2] - P[a + 2]], e2 = [P[d] - P[a], P[d + 1] - P[a + 1], P[d + 2] - P[a + 2]];
    let nx = e1[1] * e2[2] - e1[2] * e2[1], ny = e1[2] * e2[0] - e1[0] * e2[2], nz = e1[0] * e2[1] - e1[1] * e2[0];
    const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
    if (nz > 0) { nx = -nx; ny = -ny; nz = -nz; }
    const lit = 45 + 190 * Math.max(0, -0.45 * nx + 0.62 * ny - 0.64 * nz);
    for (let y = Math.max(y0, Math.floor(Math.min(y1, y2, y3))); y <= Math.min(y0 + size - 1, Math.ceil(Math.max(y1, y2, y3))); y++) {
      for (let x = Math.max(x0, Math.floor(Math.min(x1, x2, x3))); x <= Math.min(x0 + size - 1, Math.ceil(Math.max(x1, x2, x3))); x++) {
        const px = x + 0.5, py = y + 0.5;
        const w1 = ((x2 - px) * (y3 - py) - (x3 - px) * (y2 - py)) / area, w2 = ((x3 - px) * (y1 - py) - (x1 - px) * (y3 - py)) / area, w3 = 1 - w1 - w2;
        if (w1 < 0 || w2 < 0 || w3 < 0) continue;
        const z = w1 * P[a + 2] + w2 * P[b + 2] + w3 * P[d + 2], k = (y - y0) * size + x - x0;
        if (z < zb[k]) { zb[k] = z; c.set(x, y, lit * 0.94, lit * 0.95, Math.min(255, lit * 1.04)); }
      }
    }
  }
  return [0, 1, 2].map((k) => (hi[k] - lo[k]) / 1000);
}

function sheet(names, opt) {
  const cols = opt.cols || 6, cell = opt.cell || 260, foot = 26, rows = Math.ceil(names.length / cols);
  const c = canvas(cols * cell, Math.max(1, rows) * (cell + foot)), missing = [];
  names.forEach((name, i) => {
    const x = (i % cols) * cell, y = Math.floor(i / cols) * (cell + foot);
    for (let k = 0; k < cell; k++) c.set(x + k, y + cell + foot - 1, 60, 60, 70);
    for (let k = 0; k < cell + foot; k++) c.set(x + cell - 1, y + k, 60, 60, 70);
    let size = 'no shape here';
    const file = path.join(opt.models, name + '.json');
    if (fs.existsSync(file)) size = draw(c, x, y, cell, JSON.parse(fs.readFileSync(file, 'utf8')), opt.back).map((v) => v.toFixed(2)).join(' x ');
    else missing.push(name);
    text(c, x + 4, y + cell + 3, name.slice(0, Math.floor((cell - 6) / 6)), [120, 230, 220]);
    text(c, x + 4, y + cell + 14, size, [190, 190, 200]);
  });
  return { png: png(c), missing };
}

if (require.main === module) {
  const argv = process.argv.slice(2), out = argv.shift(), opt = { models: path.join(__dirname, '..', 'studio', 'models') }, names = [];
  while (argv.length) {
    const a = argv.shift();
    if (a === '--models') opt.models = argv.shift();
    else if (a === '--cols') opt.cols = Number(argv.shift());
    else if (a === '--cell') opt.cell = Number(argv.shift());
    else if (a === '--back') opt.back = true;
    else if (a === '--list') names.push(...fs.readFileSync(argv.shift(), 'utf8').split(/\s+/).filter(Boolean));
    else names.push(a);
  }
  if (!out || !names.length) { console.log('usage: node tools/contact_sheet.js <out.png> [--list file] [--cols n] [--cell px] [--back] <model>...'); process.exit(2); }
  const r = sheet(names, opt);
  fs.writeFileSync(out, r.png);
  console.log(names.length + ' models drawn to ' + out + (r.missing.length ? '; no shape for: ' + r.missing.join(', ') : ''));
}
module.exports = { sheet };
