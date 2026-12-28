// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the finishes of a home (materials of the walls, floor and ceiling, tone of the light).
// The list comes from js/finishes-data.js (window.VCL_FINISHES), when that file is there; a project only keeps
// the ids chosen. A finish is a colour on the plan and in the 3D view: an approximation, not the game's texture.
// `level`: 'game' = seen in the game; anything else is said to be "not seen in the game yet" wherever it is shown.
// No DOM here: the same file runs in the browser (window.VCLFinishes) and under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'));
  else root.VCLFinishes = factory(root.VCLProject);
})(typeof self !== 'undefined' ? self : this, function (P) {
  'use strict';

  const KINDS = [{ key: 'walls', list: 'walls', name: 'Walls' }, { key: 'floor', list: 'floors', name: 'Floor' },
    { key: 'ceiling', list: 'ceilings', name: 'Ceiling' }, { key: 'light', list: 'lights', name: 'Light' }, { key: 'trim', list: 'trims', name: 'Trim', pick: true }];      // pick: a list to choose from, not swatches
  const UNSEEN = 'not seen in the game yet';
  const colour = (c) => (typeof c === 'string' && /^#[0-9a-fA-F]{6}$/.test(c) ? c.toLowerCase() : null);
  const text = (v, d) => (typeof v === 'string' && v.trim() ? v.trim().slice(0, 60) : d);

  // The list as the Studio uses it; a row that is not well formed is left out. Never fails, even without data.
  function read(data) {
    const src = data && typeof data === 'object' ? data : {}, out = { any: false, partitions: {} };
    for (const k of KINDS) {
      const seen = new Set();
      out[k.key] = (Array.isArray(src[k.list]) ? src[k.list] : []).filter((r) => r && P.FINISH_ID.test(r.id) && colour(r.color) && !seen.has(r.id) && seen.add(r.id))
        .map((r) => ({ id: r.id, name: text(r.name, r.id), color: colour(r.color), seen: r.level === 'game', styles: typeof r.styles === 'string' ? [...r.styles].filter((c) => P.WALL.STYLES.includes(c)).join('') : '' }));
      if (out[k.key].length) out.any = true;
    }
    for (const r of (Array.isArray(src.partitions) ? src.partitions : [])) {
      if (r && typeof r.letter === 'string' && r.letter.length === 1 && P.WALL.STYLES.includes(r.letter)) out.partitions[r.letter] = { name: text(r.name, 'Finish ' + r.letter.toUpperCase()), color: colour(r.color), seen: r.level === 'game' };
    }
    return out;
  }
  // The finish chosen for one part: { id, name, color, seen, known }, or null for the default look.
  function chosen(list, finish, key) {
    const id = finish && finish[key];
    if (!id) return null;
    const row = list[key].find((r) => r.id === id);
    return row ? Object.assign({ known: true }, row) : { id, name: id, color: null, seen: false, styles: '', known: false };
  }
  // The colours for the 2D plan and the 3D view; null = the default look.
  function look(list, finish) {
    const out = {};
    for (const k of KINDS) { const c = chosen(list, finish, k.key); out[k.key] = c ? c.color : null; }
    return out;
  }
  // The choice changed for one part (null: back to the default). A new object; the one given is left alone.
  function choose(finish, key, id) {
    const next = Object.assign({}, finish);
    if (id) next[key] = id; else delete next[key];
    return next;
  }
  // One line per part that is not the default: "Walls: Warm white (not seen in the game yet)".
  function describe(list, finish) {
    return KINDS.map((k) => { const c = chosen(list, finish, k.key); return c ? k.name + ': ' + c.name + (c.seen ? '' : ' (' + UNSEEN + ')') : null; }).filter(Boolean);
  }
  // The name of a style of partition, and all of them in the order they are offered: [{ name, styles: [{ letter, name }] }].
  function partitionName(list, letter) {
    const f = list.partitions[letter];
    return f ? f.name + (f.seen ? '' : ' (' + UNSEEN + ')') : 'Finish ' + letter.toUpperCase();
  }
  function partitionGroups(list) {
    const rows = (letters) => letters.map((letter) => ({ letter, name: partitionName(list, letter) })), all = [...P.WALL.STYLES], bare = (c) => P.WALL.BARE.includes(c);
    return [{ name: 'Finished', styles: rows(all.filter((c) => !bare(c))) }, { name: 'Building-site panels', styles: rows(all.filter(bare)) }];
  }

  return { KINDS, UNSEEN, read, chosen, look, choose, describe, partitionName, partitionGroups };
});
