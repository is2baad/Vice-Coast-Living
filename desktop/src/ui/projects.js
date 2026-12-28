// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// My Projects: the library of VCL Studio itself (its storage, its rules and its pictures), shown outside of it.
(function (root) {
  'use strict';
  const App = root.App, { el, icon, button, call, toast, ask, when, plural } = App, Library = root.VCLLibrary, P = root.VCLProject, Share = root.VCLShare, doc = root.document;
  const KEY = { projects: 'vcl-studio/projects', library: 'vcl-studio/library', aside: 'vcl-studio/aside', groups: 'vcl-studio/groups', renamed: 'vcl-studio/renamed' };
  const own = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
  const get = (k, usual) => { try { const v = JSON.parse(root.localStorage.getItem(k)); return v === null ? usual : v; } catch (e) { return usual; } };
  // What is changed here is copied too, as the Studio does for its own work.
  let due = 0;
  function keep() {
    clearTimeout(due);
    due = setTimeout(() => { const keys = {}, s = root.localStorage; for (let i = 0; i < s.length; i++) { const k = s.key(i); if (k.startsWith('vcl-studio/')) keys[k] = s.getItem(k); } call('library.save', { keys }).catch(() => {}); }, 600);
  }
  function put(k, v) { try { root.localStorage.setItem(k, JSON.stringify(v)); if (k === KEY.projects) keep(); return true; } catch (e) { toast('There is no room left for this. Nothing was changed: export or delete older projects first.', true); return false; } }
  const all = () => own(get(KEY.projects, {})), extra = () => own(get(KEY.library, {}));

  // ---- pictures: the data of the furniture (430 KB) is read only when the first one is drawn -----------------------------
  let ready = null;
  const script = (src) => new Promise((ok) => { const s = doc.createElement('script'); s.src = src; s.onload = s.onerror = ok; doc.head.append(s); });
  function drawing() {
    ready = ready || (async () => {
      for (const s of ['/js/catalog-data.js', '/js/shapes.js', '/js/seats-data.js', '/js/seats.js', '/js/symbols.js', '/js/finishes-data.js', '/js/finishes.js']) await script(s);
      const catalog = P.Catalog(root.VCL_CATALOG || { categories: [] }), F = root.VCLFinishes, FIN = F.read(root.VCL_FINISHES), CSS = root.VCLShapes.CSS;
      return (project) => Library.imageUrl(Library.picture(project, { defOf: (m) => catalog.def(m), symbols: root.VCLSymbols, colourOf: (e) => CSS[e ? e.cat : 'other'] || CSS.other, wallOf: (s) => FIN.partitions[s] && FIN.partitions[s].color, floor: F.look(FIN, project.finish).floor }));
    })();
    return ready;
  }
  const kept = new Map();
  function picture(key, project) {
    const box = el('span.pic');
    const show = (url) => { if (url) box.replaceChildren(el('img', { src: url, alt: '' })); else { box.classList.add('none'); box.replaceChildren(icon('home')); } };
    if (kept.has(key)) show(kept.get(key));
    else drawing().then((draw) => { let url = ''; try { url = draw(project); } catch (e) { url = ''; } if (kept.size > 400) kept.clear(); kept.set(key, url); show(url); });
    return box;
  }

  // ---- what can be done with one ---------------------------------------------------------------------------------------------
  const told = (from, to) => { root.localStorage.setItem(KEY.renamed, JSON.stringify({ from, to, at: Date.now() })); };
  async function rename(c) {
    const box = el('input', { type: 'text', value: c.name, maxlength: String(Library.NAME), 'aria-label': 'Name of the project', autofocus: true });
    const to = await ask('Rename this project', [box], 'Rename', { read: () => box.value });
    if (to === null) return;
    const r = Library.rename(all(), extra(), c.name, to);
    if (!r.ok) return toast(r.code === 'taken' ? 'Another project already has this name.' : r.code === 'missing' ? 'This project is not there any more.' : 'A project needs a name.', true);
    if (!put(KEY.projects, r.all)) return;
    put(KEY.library, r.extra);
    const g = get(KEY.groups, null);
    if (g && g.name === c.name) put(KEY.groups, Object.assign(g, { name: r.name }));
    told(c.name, r.name);
    App.show();
  }
  function duplicate(c) {
    const r = Library.duplicate(all(), c.name, new Date().toISOString());
    if (r && put(KEY.projects, r.all)) { toast('"' + r.name + '" is there.'); App.show(); }
  }
  async function remove(c) {
    if (!(await ask('Delete "' + c.name + '"?', ['It leaves your library. Its last state stays for a while under "Put aside" in the Studio, and the copies of your library on the Backups page still hold it.'], 'Delete', { bad: true }))) return;
    const now = all(), e = now[c.name];
    if (!e) return App.show();
    const r = Library.remove(now, extra(), c.name);
    if (c.ok) put(KEY.aside, Library.putAside(get(KEY.aside, []), { at: new Date().toISOString(), name: c.name, why: 'deleted', project: e.project, groups: e.groups || [] }));
    if (!put(KEY.projects, r.all)) return;
    put(KEY.library, r.extra);
    const g = get(KEY.groups, null);
    if (g && g.name === c.name) put(KEY.groups, Object.assign(g, { name: null }));
    told(c.name, null);
    toast('"' + c.name + '" deleted.');
    App.show();
  }
  async function exportOne(c) {
    const r = Share.wrap(c.entry.project, { meta: { name: c.name, created: c.entry.saved, modified: new Date().toISOString(), app: 'VCL Studio' }, method: 'free', groups: (c.entry.groups || []).map((g) => g.map((i) => i + 1)) });
    if (!r.ok) return toast('This project is damaged: it cannot be exported.', true);
    if (await App.act(null, () => call('file.save', { name: Share.fileName(r.share), text: JSON.stringify(r.share) }))) toast('"' + c.name + '" exported.');
  }
  function favourite(c) { const x = extra(); x.fav = Object.assign({}, x.fav); if (x.fav[c.name]) delete x.fav[c.name]; else x.fav[c.name] = 1; put(KEY.library, x); App.show(); }
  // The same reading as "Import" in the Studio: a new project each time, nothing is replaced.
  function take(text) {
    let data, project, groups = [], name = '';
    try { data = JSON.parse(text); } catch (e) { return { ok: false, why: 'it cannot be read' }; }
    project = data;
    if (Share.looksLike(data)) { const got = Share.parse(text); if (!got.ok) return { ok: false, why: got.message }; project = got.share.project; groups = got.share.studio.groups.map((g) => g.map((i) => i - 1)); name = got.share.meta.name; }
    const res = P.check(JSON.parse(JSON.stringify(project)));
    if (!res.ok) return { ok: false, why: P.MESSAGES[res.code] || 'it was refused' };
    const now = all(), to = Library.freeName(now, name || project.property.name);
    now[to] = { saved: new Date().toISOString(), project, groups, versions: [] };
    return put(KEY.projects, now) ? { ok: true, name: to } : { ok: false, why: 'there is no room left' };
  }
  async function bring(b) {
    const files = await App.act(b, () => call('file.open'));
    if (!files || !files.length) return;
    const done = [], bad = [];
    for (const f of files) { const r = f.text === undefined ? { ok: false, why: f.error } : take(f.text); if (r.ok) done.push(r.name); else bad.push(f.file + ': ' + r.why); }
    if (done.length) toast(plural(done.length, 'project') + ' imported: ' + done.join(', '));
    if (bad.length) toast('Not imported:\n' + bad.join('\n'), true);
    App.show();
  }

  // ---- a card -----------------------------------------------------------------------------------------------------------------------
  function about(c) {
    if (!c.ok) return 'This project is damaged. Open it to see what can be saved.';
    const rooms = (c.entry.project.rooms || []).length;
    return [c.area ? (Math.round(c.area * 10) / 10) + ' m²' : null, plural(c.items, 'piece') + ' of furniture', rooms ? plural(rooms, 'room') : null].filter(Boolean).join(' · ');
  }
  function card(c) {
    const more = el('button.icon.plain.more', { title: 'More', 'aria-label': 'More for ' + c.name, 'aria-haspopup': 'menu', onclick: () => App.showMenu(more, [
      { icon: 'studio', text: 'Open', run: () => App.studio({ name: c.name }) }, { icon: 'copy', text: 'Duplicate', run: () => duplicate(c) }, { icon: 'pen', text: 'Rename', run: () => rename(c) }, c.ok ? { icon: 'out', text: 'Export', run: () => exportOne(c) } : null, null,
      { icon: 'bin', text: 'Delete', bad: true, run: () => remove(c) }].filter((x, i, a) => x || a[i - 1])) }, icon('more'));
    return el('article.plan', {},
      el('button.open', { title: 'Open "' + c.name + '" in the Studio', onclick: () => App.studio({ name: c.name }) }, picture(c.name + c.saved, c.entry.project), el('span.txt', {}, el('span.name', {}, c.name), el('span.about', {}, about(c)), el('span.about', {}, c.last ? when(c.last) : ''))),
      el('button.icon.plain.heart' + (c.fav ? '.is' : ''), { title: c.fav ? 'Remove from the favourites' : 'Add to the favourites', 'aria-label': 'Favourite: ' + c.name, 'aria-pressed': String(c.fav), onclick: () => favourite(c) }, icon('heart')), more);
  }

  const look = { query: '', fav: false };
  App.pages.projects = () => {
    const rows = App.state.settings['projects.view'] === 'list', every = Library.cards(all(), extra()), sorts = Library.SORTS, sort = sorts[extra().sort] ? extra().sort : 'recent';
    const list = el('div'), count = el('span.soft.small');
    const fill = () => {
      const got = Library.list(all(), extra(), { query: look.query, sort, fav: look.fav });
      count.textContent = got.length === every.length ? plural(got.length, 'project') : got.length + ' of ' + every.length;
      list.className = rows ? 'rows' : 'grid';
      list.replaceChildren(...got.map(card));
      if (!got.length) { list.className = ''; list.replaceChildren(el('div.empty', {}, icon('search'), el('h2', {}, 'Nothing matches'), el('p', {}, look.fav ? 'No favourite with these words.' : 'Try another word, or part of the name of the home.'))); }
    };
    const find = el('input', { type: 'search', placeholder: 'Search a project or a home', 'aria-label': 'Search', oninput: () => { look.query = find.value; fill(); } });
    find.value = look.query;
    const order = el('select', { 'aria-label': 'Order', onchange: () => { const x = extra(); x.sort = order.value; put(KEY.library, x); App.show(); } }, Object.entries(sorts).map(([k, t]) => el('option', { value: k }, t)));
    order.value = sort;
    const view = (name, pic, text) => el('button' + ((rows ? 'list' : 'grid') === name ? '.on' : ''), { title: text, 'aria-label': text, onclick: async () => { await App.set('projects.view', name); App.show(); } }, icon(pic));
    const bringIt = button('Import', (e) => bring(e.currentTarget), '', 'in');
    const page = el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'My Projects'), el('p', {}, 'The homes you drew in VCL Studio, kept on this computer.')), el('div.acts', {}, bringIt, button('New project', () => App.studio(), 'main', 'studio'))));
    if (!every.length) { page.append(el('div.empty', {}, icon('home'), el('h2', {}, 'No project yet'), el('p', {}, 'Draw a home in the Studio and save it (Ctrl+S): it appears here, with its plan. A .vcl file from a friend can be imported too.'), el('div.acts', {}, button('Open the Studio', () => App.studio(), 'main', 'studio')))); return page; }
    page.append(el('div.tools', {}, el('div.find', {}, icon('search'), find), order, el('button' + (look.fav ? '.on' : ''), { 'aria-pressed': String(look.fav), onclick: () => { look.fav = !look.fav; App.show(); } }, icon('heart'), 'Favourites'), el('div.seg', { role: 'group', 'aria-label': 'View' }, view('grid', 'grid', 'Cards'), view('list', 'list', 'List')), count), list);
    fill();
    return page;
  };

  // ---- the copies of the library (Backups page) ----------------------------------------------------------------------------------------
  // Adds what the copy holds and the library does not: nothing that exists is replaced.
  function addFrom(keys) {
    let old = {};
    try { old = own(JSON.parse(keys[KEY.projects] || '{}')); } catch (e) { return null; }
    const now = all(), same = (a, b) => JSON.stringify(a.project) === JSON.stringify(b.project), back = [];
    for (const [name, e] of Object.entries(old)) {
      if (!e || !e.project || (now[name] && same(now[name], e))) continue;
      const to = Library.freeName(now, name);
      now[to] = e;
      back.push(to);
    }
    return back.length && !put(KEY.projects, now) ? null : back;
  }
  App.library = { all, extra, cards: () => Library.list(all(), extra(), { sort: 'recent' }), card, picture, addFrom, area: Library.area, last: () => { const g = get(KEY.groups, null); return g && typeof g.name === 'string' && all()[g.name] ? g.name : null; } };
})(self);
