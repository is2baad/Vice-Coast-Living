// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL share file (.vcl): one project, with what a person needs to recognise it, in a file that can be passed on.
// No DOM here: the same file runs in the browser (window.VCLShare) and under Node for the tests.
//
// A .vcl file is plain JSON:
//   { "format": "vcl", "version": 1,                             2 when the project holds a garage or a parking level, 3 a villa
//     "meta":    { "name", "description", "author", "created", "modified", "app", "tags": [] },
//     "method":  "native" | "physical" | "remote" | "free",      how the home is meant to be made real
//     "project": { ...the project the game reads (vcl-project.js) },
//     "studio":  { "groups": [[item indexes]] },                 what only the Studio uses
//     "thumbnail": "data:image/png;base64,..." }                 optional, small
// It holds references only (model names, numbers, short texts): no game resource, and nothing that is run.
// A file is read strictly: unknown keys are dropped, every text is cut to its limit, and a file that is too
// large, of a newer version or damaged is refused whole with a plain reason.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'));
  else root.VCLShare = factory(root.VCLProject);
})(typeof self !== 'undefined' ? self : this, function (P) {
  'use strict';

  const FORMAT = 'vcl';
  const VERSION = 1;
  const WITH_PARKING = 2;                     // a file that holds a garage: an older Studio says that it comes from a newer one
  const WITH_VILLA = 3;                       // the same for a villa
  const versionOf = (p) => (p.villa !== undefined ? WITH_VILLA : p.parking === undefined ? VERSION : WITH_PARKING);
  const EXTENSION = '.vcl';
  const MAX_BYTES = 2 * 1024 * 1024;          // the whole file
  const MAX_THUMBNAIL = 300 * 1024;           // characters of the data URL
  const MAX_TAGS = 12;
  const METHODS = ['native', 'physical', 'remote', 'free'];
  const LIMITS = { name: 80, description: 600, author: 60, app: 40, tag: 24 };

  const MESSAGES = {
    too_large: 'This file is too large to be a VCL project (2 MB at most).',
    not_json: 'This file cannot be read: it is damaged, or it is not a VCL project.',
    not_vcl: 'This file is not a VCL share file.',
    newer: 'This file comes from a newer version of VCL Studio.',
    no_project: 'This file holds no project.',
    bad_project: 'The project in this file was refused',
  };

  // Text as a person typed it: one line or a few, no control characters, cut to its limit.
  function text(v, limit, lines) {
    if (typeof v !== 'string') return '';
    let s = v.replace(lines ? /[\u0000-\u0008\u000B-\u001F\u007F]/g : /[\u0000-\u001F\u007F]/g, ' ').trim();
    if (s.length > limit) s = s.slice(0, limit);
    return s;
  }
  function date(v) {
    if (typeof v !== 'string' || v.length > 40) return '';
    return /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/.test(v) ? v : '';
  }
  function meta(m, fallbackName) {
    const src = (m && typeof m === 'object' && !Array.isArray(m)) ? m : {};
    const tags = [];
    if (Array.isArray(src.tags)) {
      for (const t of src.tags) {
        const s = text(t, LIMITS.tag).toLowerCase();
        if (s && !tags.includes(s) && tags.length < MAX_TAGS) tags.push(s);
      }
    }
    return {
      name: text(src.name, LIMITS.name) || text(fallbackName, LIMITS.name) || 'Untitled',
      description: text(src.description, LIMITS.description, true),
      author: text(src.author, LIMITS.author),
      created: date(src.created),
      modified: date(src.modified),
      app: text(src.app, LIMITS.app),
      tags,
    };
  }
  function thumbnail(v) {
    if (typeof v !== 'string' || v.length > MAX_THUMBNAIL) return null;
    return /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/]+=*$/.test(v) ? v : null;
  }
  // Groups of item indexes (1-based: the first item is 1): only whole numbers that name an item, each once.
  function groups(v, count) {
    const out = [], seen = new Set();
    if (!Array.isArray(v)) return out;
    for (const g of v.slice(0, 200)) {
      if (!Array.isArray(g)) continue;
      const row = [];
      for (const i of g) {
        if (Number.isInteger(i) && i >= 1 && i <= count && !seen.has(i)) { seen.add(i); row.push(i); }
      }
      if (row.length >= 2) out.push(row);
    }
    return out;
  }
  // The project, copied key by key: only what the project format knows gets through.
  const PROJECT_KEYS = ['format', 'version', 'property', 'frame', 'models', 'items', 'zones', 'floors', 'walls', 'natives', 'meta', 'finish', 'entry', 'lift', 'rooms', 'marks', 'doors', 'parking', 'below', 'villa'];
  function cleanProject(p) {
    const out = {};
    for (const k of PROJECT_KEYS) {
      if (Object.prototype.hasOwnProperty.call(p, k)) out[k] = JSON.parse(JSON.stringify(p[k]));
    }
    if (out.finish && typeof out.finish === 'object' && !Array.isArray(out.finish)) {
      for (const k of Object.keys(out.finish)) if (!P.FINISH_KEYS.includes(k) && k !== 'windows') delete out.finish[k];
      if ('windows' in out.finish) { const w = P.Windows.format(P.Windows.parse(out.finish.windows).list); if (w) out.finish.windows = w; else delete out.finish.windows; }
    }
    if ('lift' in out) { const lift = P.Lift.clean(out.lift); if (lift) out.lift = lift; else delete out.lift; }
    // inner doors: only rows that are one, on partitions of the project
    if ('doors' in out) { const walls = Array.isArray(out.walls) ? out.walls.map((r) => P.wallFromRow(r) || { openings: [] }) : []; P.Doors.read(out.doors, walls); const rows = P.Doors.write(walls); if (rows.length) out.doors = rows; else delete out.doors; }
    // locked and secondary pieces (js/edit.js): places in the list of items, and nothing else
    if ('marks' in out) {
      const m = out.marks && typeof out.marks === 'object' && !Array.isArray(out.marks) ? out.marks : {}, marks = {};
      for (const k of ['locked', 'secondary']) { const l = Array.isArray(m[k]) ? m[k].filter((n) => Number.isInteger(n) && n >= 1 && n <= (out.items || []).length) : []; if (l.length) marks[k] = l; }
      if (m.lighter === true) marks.lighter = true;
      if (Object.keys(marks).length) out.marks = marks; else delete out.marks;
    }
    return out;
  }

  // Builds the share file of a packed project. opts: { meta, method, groups, thumbnail }.
  function wrap(project, opts) {
    const o = opts || {};
    const res = P.check(JSON.parse(JSON.stringify(project)));
    if (!res.ok) return { ok: false, code: 'bad_project', detail: res.code };
    const clean = cleanProject(project);
    const share = {
      format: FORMAT, version: versionOf(clean),
      meta: meta(o.meta, project.property && project.property.name),
      method: METHODS.includes(o.method) ? o.method : 'free',
      project: clean,
      studio: { groups: groups(o.groups, clean.items.length) },
    };
    const pic = thumbnail(o.thumbnail);
    if (pic) share.thumbnail = pic;
    return { ok: true, share };
  }

  // Older versions are brought to the current one here, one step at a time (none yet: 1 is the first).
  function migrate(raw) { return raw; }

  // Reads a share file: its text (as read from the disk) or the object already parsed.
  function parse(input) {
    const no = (code, detail) => ({ ok: false, code, detail, message: MESSAGES[code] + (detail && P.MESSAGES[detail] ? ': ' + P.MESSAGES[detail] : detail ? ' (' + detail + ').' : '') });
    let raw = input;
    if (typeof input === 'string') {
      if (input.length > MAX_BYTES) return no('too_large');
      try { raw = JSON.parse(input); } catch (e) { return no('not_json'); }
    } else {
      let size = 0;
      try { size = JSON.stringify(input).length; } catch (e) { return no('not_json'); }
      if (size > MAX_BYTES) return no('too_large');
    }
    if (!raw || typeof raw !== 'object' || Array.isArray(raw) || raw.format !== FORMAT) return no('not_vcl');
    if (!Number.isInteger(raw.version) || raw.version < 1) return no('not_vcl');
    if (raw.version > WITH_VILLA) return no('newer');
    raw = migrate(raw);
    const p = raw.project;
    if (!p || typeof p !== 'object' || Array.isArray(p)) return no('no_project');
    const clean = cleanProject(p);
    const res = P.check(clean);
    if (!res.ok) return no('bad_project', res.code);
    if (clean.property) {
      clean.property = { id: text(clean.property.id, 80), name: text(clean.property.name, 80) || text(clean.property.id, 80) };
      if (!clean.property.id) return no('bad_project', 'no_property');
    }
    const share = {
      format: FORMAT, version: versionOf(clean),
      meta: meta(raw.meta, clean.property && clean.property.name),
      method: METHODS.includes(raw.method) ? raw.method : 'free',
      project: clean,
      studio: { groups: groups(raw.studio && raw.studio.groups, clean.items.length) },
    };
    const pic = thumbnail(raw.thumbnail);
    if (pic) share.thumbnail = pic;
    return { ok: true, share };
  }

  // Whether an object read from a file claims to be a share file (to choose how to open it).
  function looksLike(data) { return !!data && typeof data === 'object' && data.format === FORMAT; }

  function fileName(share) {
    const base = (share.meta.name || 'project').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 48) || 'project';
    return base + EXTENSION;
  }

  return { FORMAT, VERSION, WITH_PARKING, WITH_VILLA, EXTENSION, MAX_BYTES, METHODS, LIMITS, MESSAGES, wrap, parse, looksLike, fileName };
});
