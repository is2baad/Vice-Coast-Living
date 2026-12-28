// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: which pieces of furniture the catalogue shows, and in which order. The selection of the best pieces
// comes from js/premium-data.js (window.VCL_PREMIUM), when that file is there; without it the whole catalogue is shown.
//   VCL_PREMIUM = { models: { "<model>": { style: ["modern", ...], level: 'game' | '3d', note } }, hidden: { "<model>": reason } }
// `level`: 'game' = seen in the game; '3d' = only its shape was looked at, outside the game. A hidden model stays
// out of the selection, and is listed last, with the reason, in the full catalogue.
// No DOM here: the same file runs in the browser (window.VCLCatalogue) and under Node for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.VCLCatalogue = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const PAGE = 120;                            // rows added at a time: the list stays light with thousands of pieces
  const REASONS = { dirty: 'dirty or worn', broken: 'broken', incomplete: 'incomplete', set_piece: 'part of a scene', unfit: 'not suited to a home' };
  const own = (o, k) => (o && typeof o === 'object' && Object.prototype.hasOwnProperty.call(o, k) ? o[k] : undefined);
  const plain = (t) => String(t || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim();

  // The same thing under other names: whatever is typed, the piece is found under the name it has here. A word of four
  // letters or more also counts while it is being typed ("refrig").
  const SAME = ['sofa couch settee', 'armchair chair', 'fridge refrigerator freezer', 'television tv telly', 'wardrobe closet armoire', 'lamp light', 'rug carpet mat', 'cabinet cupboard sideboard credenza buffet',
    'painting picture artwork poster canvas', 'bathtub bath tub', 'sink basin washbasin', 'shelf shelves shelving bookcase bookshelf', 'drawers drawer dresser chest', 'stove cooker oven hob', 'desk workstation',
    'plant plants greenery houseplant', 'curtain curtains drape drapes', 'toilet wc loo lavatory', 'nightstand bedside', 'pouf ottoman footstool hassock', 'computer pc laptop', 'speaker stereo hifi radio', 'bin trash garbage waste',
    'couchette lounger sunbed', 'microwave appliance', 'parasol umbrella', 'pillow cushion', 'vase pot', 'picture frame'].map((t) => t.split(' '));
  function sameAs(word) {
    const w = word.length > 3 && word.endsWith('s') && !word.endsWith('ss') ? word.slice(0, -1) : word, out = new Set([word, w]);
    for (const g of SAME) if (g.some((n) => n === w || n === word || (w.length > 3 && n.startsWith(w)))) for (const n of g) out.add(n);
    return [...out];
  }

  // How a piece is held, from its kind and its box: 'ceiling' (it hangs under its own origin), 'wall' or 'floor'
  // (which includes what is put on furniture). The size class goes by its longest side, in metres.
  const ON_WALL = /^(paintings|mirrors|frames|clocks|wall_lights|curtains|televisions)$/;
  function mountOf(e) {
    const h = e.max[2] - e.min[2], flat = Math.min(e.max[0] - e.min[0], e.max[1] - e.min[1]);
    if (e.sub === 'ceiling_lights') return 'ceiling';
    return ON_WALL.test(e.sub) && (e.sub === 'wall_lights' || (flat < 0.3 && h > 0.1)) ? 'wall' : 'floor';
  }
  const MOUNTS = [['floor', 'On the floor'], ['wall', 'On a wall'], ['ceiling', 'On the ceiling']];
  const SIZES = [['small', 'Small', 0.6], ['medium', 'Medium', 1.5], ['large', 'Large', Infinity]];
  const longest = (e) => Math.max(e.max[0] - e.min[0], e.max[1] - e.min[1], e.max[2] - e.min[2]);
  const sizeOf = (e) => SIZES.find((s) => longest(e) <= s[2])[0];
  const SORTS = { list: 'As listed', name: 'Name', small: 'Smallest first', large: 'Largest first' };

  // ---- what a person can do with a piece in the game ---------------------------------------------------------------
  // The game's own actions, seen on screen (key F) on 26 Dec 2026, on these very models and no other. '' = an action was
  // offered, its words were not noted.
  const ACTIONS = {
    'Freshen up': 'mint_sink_01a mint_sink_03a mint_sink_unit_01a mint_sink_unit_03a',
    Browse: 'prop_am_vending_coffee_01a prop_am_vending_snacks_01a prop_am_vending_soda_01a prop_am_vending_cigarettes_01a',
    Radio: 'prop_am_radio_01a', 'Portable stereo': 'prop_am_stereo_01a', Run: 'prop_am_gym_treadmill_01a', 'Bench press': 'prop_am_weight_bench_01a',
    '': 'prop_am_exercise_bike_01a',
  };
  const BY_GAME = new Map([].concat(...Object.keys(ACTIONS).map((k) => ACTIONS[k].split(' ').map((m) => [m, k]))));
  // VCL's own (key E): L.classify of core/vcl_living.luau, by name, the first that matches; null = never.
  const LIVING = [['workbench|benchpress|weight_bench|upright_bench|statue|_crib|animal|dog_bed|homeless|bunker|medical|barber|tattoo|lifeguard|stad_|stadium|lounger|bedpillow|bedroom|_street|ceiling|pendant', null],
    ['_bed_', 'bed'], ['chair_arm_|chair_club|ball_chair|sofa_.*_1s$', 'chair'], ['_sofa_|_couch', 'chair'], ['chair_office', 'chair'], ['chair_stool|makeup_stool', 'stool'], ['_bench_|_chair_', 'chair'],
    ['light_floor|floorlight|light_table|light_desk|_lamp_', 'lamp']].map((k) => [new RegExp(k[0]), k[1]]);
  const DOES = { bed: 'Lie down', chair: 'Sit down', stool: 'Sit down', lamp: 'Turn on the lamp' };
  // -> { by: 'game' | 'VCL', key, text } or null. `e`: its box; a seat or a bed too small for a person is not offered.
  function useOf(model, e) {
    if (BY_GAME.has(model)) return { by: 'game', key: 'F', text: BY_GAME.get(model) };
    const row = LIVING.find((k) => k[0].test(model)), kind = row && row[1];
    if (!kind || !e) return null;
    const w = e.max[0] - e.min[0], d = e.max[1] - e.min[1], top = e.max[2];
    if (kind === 'bed') {
      const across = w > d * 1.1;
      if ((across ? d : w) < 0.7 || (across ? w : d) < 1.6 || top < 0.15 || top > 2.5) return null;
    } else if (kind !== 'lamp' && (w < 0.25 || d < 0.25 || top < 0.3)) return null;
    return { by: 'VCL', key: 'E', text: DOES[kind] };
  }
  const useText = (u) => (u.by === 'game' ? (u.text ? 'The game offers "' + u.text + '" on it (key F), seen in the game' : 'The game offers an action on it (key F), seen in the game')
    : 'VCL offers "' + u.text + '" on it (key E)');

  // ---- the player's own collections: { name: [pattern, ...] }. Each function gives a new object. ------------------
  const MAX_COLLECTIONS = 40, NAME = 40;
  const cleanName = (t) => String(t || '').replace(/[\u0000-\u001F\u007F]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, NAME).trim();
  const Collections = {
    read(v) { const out = {}; if (v && typeof v === 'object' && !Array.isArray(v)) for (const k of Object.keys(v).slice(0, MAX_COLLECTIONS)) if (cleanName(k) === k && Array.isArray(v[k])) out[k] = [...new Set(v[k].filter((m) => typeof m === 'string'))]; return out; },
    // null when the name is empty, taken, or there are too many
    add(all, name) { const n = cleanName(name); return !n || own(all, n) || Object.keys(all).length >= MAX_COLLECTIONS ? null : Object.assign({}, all, { [n]: [] }); },
    rename(all, from, to) { const n = cleanName(to); if (!own(all, from) || !n || (n !== from && own(all, n))) return null; const out = {}; for (const k of Object.keys(all)) out[k === from ? n : k] = all[k]; return out; },
    remove(all, name) { const out = Object.assign({}, all); delete out[name]; return out; },
    toggle(all, name, pattern) { const l = own(all, name); return l ? Object.assign({}, all, { [name]: l.includes(pattern) ? l.filter((p) => p !== pattern) : l.concat(pattern) }) : all; },
  };

  // `entries`: those of P.Catalog. An entry stands for one or more models of the same shape (variants).
  function Catalogue(entries, data) {
    const models = data && data.models, hiddenList = data && data.hidden, info = new Map();
    const why = (m) => { const r = own(hiddenList, m); return typeof r === 'string' && r ? REASONS[r] || r.replace(/_/g, ' ').slice(0, 40) : null; };
    const rich = (m) => { const r = own(models, m); return r && typeof r === 'object' ? r : null; };
    for (const e of entries) {
      const open = e.models.filter((m) => !why(m)), best = open.filter(rich), rows = best.map(rich);
      const style = [...new Set([].concat(...rows.map((r) => (Array.isArray(r.style) ? r.style.filter((s) => typeof s === 'string' && s) : []))))];
      const inGame = best.filter((m) => rich(m).level === 'game');
      info.set(e, {
        premium: best.length > 0, style, note: (rows.find((r) => typeof r.note === 'string' && r.note) || { note: '' }).note,
        seen: !!e.confirmed || inGame.length > 0, level: rows.length ? (inGame.length ? 'game' : '3d') : null,
        hidden: open.length ? null : why(e.models[0]),
        // the variant taken when the piece is placed: one of the selection, seen in the game first; never a hidden one
        model: inGame[0] || best[0] || open[0] || e.models[0],
      });
    }
    const all = entries.filter((e) => !info.get(e).hidden).concat(entries.filter((e) => info.get(e).hidden));
    const any = entries.some((e) => info.get(e).premium);
    const of = (e) => info.get(e) || { premium: false, style: [], note: '', seen: false, level: null, hidden: null, model: e ? e.models[0] : null };
    const span = (e, k) => e.max[k] - e.min[k];

    // o: { base (entries to choose from, in their order; default: everything), premium, query, cat, sub, style: Set, seen, w, d, h (metres), mount, bulk (a size
    // class), among (Set of patterns), sort }: every condition given must hold
    function list(o) {
      const words = plain(o.query).split(/\s+/).filter(Boolean).map((w) => [].concat(...w.split('|').filter(Boolean).map(sameAs))).filter((a) => a.length);
      const over = (v, max) => max > 0 && v > max + 0.005;
      const found = (o.base || all).filter((e) => {
        const i = of(e);
        return !(o.premium && any && !i.premium) && !(o.cat && e.cat !== o.cat) && !(o.sub && e.sub !== o.sub) && !(o.seen && !i.seen)
          && !(o.style && o.style.size && !i.style.some((s) => o.style.has(s))) && !over(span(e, 0), o.w) && !over(span(e, 1), o.d) && !over(span(e, 2), o.h)
          && !(o.mount && mountOf(e) !== o.mount) && !(o.bulk && sizeOf(e) !== o.bulk) && !(o.among && !o.among.has(e.pattern))
          && words.every((alts) => alts.some((w) => e.words.includes(w)));
      });
      if (o.sort === 'name') return found.sort((a, b) => a.name.localeCompare(b.name));
      if (o.sort === 'small' || o.sort === 'large') return found.sort((a, b) => (longest(a) - longest(b)) * (o.sort === 'small' ? 1 : -1));
      return found;
    }
    // The styles present among some entries, the most frequent first: [{ id, name, count }].
    function styles(some) {
      const n = new Map();
      for (const e of some) for (const s of of(e).style) n.set(s, (n.get(s) || 0) + 1);
      return [...n].map(([id, count]) => ({ id, name: (id[0].toUpperCase() + id.slice(1)).replace(/_/g, ' '), count })).sort((a, b) => b.count - a.count || a.id.localeCompare(b.id));
    }
    // One model: { seen, hidden } (a variant may be hidden while the piece is not).
    const model = (m, e) => ({ seen: !!(e && e.confirmed) || !!(rich(m) && rich(m).level === 'game'), hidden: why(m) });
    return { any, of, list, styles, model, count: { premium: entries.filter((e) => of(e).premium).length, hidden: entries.filter((e) => of(e).hidden).length, all: entries.length } };
  }
  return { PAGE, sameAs, REASONS, MOUNTS, SIZES, SORTS, mountOf, sizeOf, useOf, useText, Collections, Catalogue };
});
