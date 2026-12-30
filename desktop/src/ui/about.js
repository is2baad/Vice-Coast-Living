// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// About and credits, and what VCL needs. The credits are the project's own CREDITS.md, shown as it is: nobody is left out.
(function (root) {
  'use strict';
  const App = root.App, { el, icon, button, call, toast, dialog, close, act, pages } = App;
  const open = (which) => act(null, () => call('page.open', { which }));
  const guide = () => act(null, () => call('guide.open'));
  let links = [];

  // ---- the project's documents: headings, lists, tables, links. Text stays text, a link opens only when the program knows it. ---------------
  function inline(text) {
    const out = [], parts = /\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)\s]+)\)|(https:\/\/[^\s)|]*[^\s)|.,;:])/g;
    let at = 0, m;
    while ((m = parts.exec(text))) {
      if (m.index > at) out.push(text.slice(at, m.index));
      at = parts.lastIndex;
      if (m[1]) out.push(el('b', {}, inline(m[1]))); else if (m[2]) out.push(el('code', {}, m[2])); else out.push(link(m[3] ? inline(m[3]) : m[5], m[4] || m[5]));
    }
    if (at < text.length) out.push(text.slice(at));
    return out;
  }
  const plain = (a) => a.replace(/\/$/, '');
  function link(words, to) {
    if (links.some((l) => plain(l) === plain(to))) return el('button.link', { title: to, onclick: () => open(to), 'data-to': to }, words);
    if (TEXTS[to]) return el('button.link', { onclick: () => read(to), 'data-text': to }, words);
    return el('span', {}, words);                                             // a document that does not come with the program
  }
  function paper(text) {
    const box = el('div.paper.sel'), lines = text.replace(/\r/g, '').split('\n');
    let i = 0;
    const plainLine = (l) => l.trim() && !/^(#|- |\||    )/.test(l);
    while (i < lines.length) {
      const l = lines[i];
      if (!l.trim()) { i++; continue; }
      const h = /^(#{1,4}) (.*)$/.exec(l);
      if (h) { box.append(el('h' + Math.min(4, h[1].length + 1), {}, inline(h[2]))); i++; continue; }
      if (l.startsWith('- ')) {
        const list = el('ul');
        while (i < lines.length && lines[i].startsWith('- ')) { let t = lines[i++].slice(2); while (i < lines.length && /^ {2,}\S/.test(lines[i])) t += ' ' + lines[i++].trim(); list.append(el('li', {}, inline(t))); }
        box.append(list); continue;
      }
      if (l.startsWith('|')) {
        const rows = [];
        while (i < lines.length && lines[i].startsWith('|')) rows.push(lines[i++].replace(/^\||\|\s*$/g, '').split('|').map((c) => c.trim()));
        box.append(el('div.wide-table', { tabindex: '0', role: 'group', 'aria-label': 'Table' }, el('table', {}, el('thead', {}, el('tr', {}, rows[0].map((c) => el('th', {}, inline(c))))), el('tbody', {}, rows.slice(2).map((r) => el('tr', {}, r.map((c) => el('td', {}, inline(c)))))))));
        continue;
      }
      if (l.startsWith('    ')) { let t = ''; while (i < lines.length && (lines[i].startsWith('    ') || !lines[i].trim())) t += lines[i++].slice(4) + '\n'; box.append(el('pre', {}, t.trim())); continue; }
      let t = '';
      while (i < lines.length && plainLine(lines[i])) t += (t ? ' ' : '') + lines[i++].trim();
      if (!t) { t = lines[i++]; }
      box.append(el('p', {}, inline(t)));
    }
    return box;
  }

  const TEXTS = {
    LICENSE: 'Licence of VCL: GNU GPL version 3', 'LICENSE-EXCEPTION.txt': 'Additional permission for the game', 'THIRD-PARTY-NOTICES.md': 'Third-party notices', 'DEPENDENCIES.md': 'Dependencies of the mod and of the Studio', 'VCL-DESKTOP-DEPENDENCIES.md': 'Dependencies of VCL Desktop',
    'CREDITS.md': 'Credits', 'AUTHORS.md': 'Authors', 'DISCLAIMER.md': 'Disclaimer', 'TRADEMARKS.md': 'Name and logo', 'PRIVACY.md': 'Privacy',
    'LICENSES/MIT.txt': 'MIT License', 'LICENSES/CC-BY-4.0.txt': 'Creative Commons Attribution 4.0', 'LICENSES/CC0-1.0.txt': 'Creative Commons Zero 1.0', 'three.js': 'three.js: MIT License', dotnet: '.NET: MIT License', 'dotnet-notices': '.NET: third-party notices', 'dotnet-library': '.NET Library licence',
    wpf: 'WPF: MIT License', webview: 'WebView2 SDK: licence', 'webview-notices': 'WebView2 SDK: notices', inno: 'Inno Setup License', vise: 'VISE: licences',
  };
  async function read(name) {
    const text = await act(null, () => call('text.read', { name }));
    if (typeof text !== 'string') return;
    const body = /\.md$/.test(name) ? paper(text) : el('pre.scroll', { tabindex: '0' }, text);
    if (body.classList.contains('paper')) { const h = body.querySelector('h2'); if (h) h.remove(); }
    dialog([el('h2', {}, TEXTS[name]), body], [button('Close', close, 'main')], { label: TEXTS[name], wide: true });
  }
  App.readText = read;
  const textButton = (name, words) => button(words || TEXTS[name], () => read(name));

  // What the application adds to the credits of the mod: the parts it is made of.
  const PARTS = [
    ['.NET 10', 'By Microsoft and the .NET contributors. MIT License. It is inside the program.', 'dotnet', 'dotnet', ['dotnet-notices', 'dotnet-library']],
    ['WPF', 'By Microsoft and the .NET contributors. MIT License; a few of its native files are Microsoft\'s, under the .NET Library licence. It draws the window.', 'wpf', 'wpf', []],
    ['WebView2 SDK', 'By Microsoft. Its own licence, of the BSD kind. It shows the Studio in the window. The WebView2 Runtime itself is a part of Windows and is not included.', 'webview-sdk', 'webview', ['webview-notices']],
    ['Inno Setup', 'By Jordan Russell and Martijn Laan. Inno Setup License. It makes VCL-Setup.exe.', 'inno', 'inno', []],
  ];

  pages.about = async () => {
    const s = App.state;
    links = await call('links');
    const credits = paper((await call('text.read', { name: 'CREDITS.md' })).replace(/^# .*\n/, ''));
    credits.id = 'credits';
    const mark = el('img', { src: 'img/mark.svg', alt: '', width: '84', height: '84' });
    return el('div.wrap.about', {},
      el('div.who', {}, mark, el('div', {}, el('h1', {}, 'Vice Coast Living'), el('p.by', {}, 'Created by ', el('b', { id: 'author' }, App.AUTHOR)), el('p.soft', {}, 'Version ' + s.version + '. Free software: GNU GPL version 3 or later. ' + App.UNOFFICIAL),
        el('div.acts', {}, button('Project page', () => open('project'), 'main'), button('Community', () => open('community')), button("Player's guide", guide, '', 'file'), button('Requirements', () => App.go('requirements')), textButton('LICENSE', 'Licence')))),
      el('section.section', {}, el('h2', {}, 'Thank you'), credits),
      el('section.section', {}, el('h2', {}, 'Inside VCL Desktop'), el('p.soft', {}, 'What this application adds to the mod and to the Studio.'), el('div.lines', { id: 'parts', style: 'margin-top:12px' }, PARTS.map(([name, text, to, licence, more]) => el('div.line', {}, el('div.grow', {}, el('h3', {}, name), el('p', {}, text)), el('div.acts', {}, button('Page', () => open(to), 'plain'), more.map((m) => textButton(m, m.endsWith('notices') ? 'Notices' : 'Library licence')), textButton(licence, 'Licence')))))),
      el('section.section', { id: 'vise' }, el('h2', {}, 'Not inside, installed when you ask'), el('div.lines', { style: 'margin-top:12px' }, el('div.line', {}, el('div.grow', {}, el('h3', {}, 'VISE'), el('p', {}, 'By letilav0. MIT License. The script extender that VCL runs on. VCL Desktop holds no file of it: it downloads the official release from the page of its author when you press Install VISE. It uses ViceHook, by Ethan Aldrich, and Luau, by Roblox and Lua.org, both under the MIT License.')),
        el('div.acts', {}, button('Page', () => open('vise'), 'plain'), textButton('vise', 'Licences'))))),
      el('section.section', {}, el('h2', {}, 'Full texts'), el('p.soft', {}, 'They come with the program and need no connection.'), el('div.texts', { id: 'texts' }, ['LICENSE', 'LICENSE-EXCEPTION.txt', 'THIRD-PARTY-NOTICES.md', 'DEPENDENCIES.md', 'VCL-DESKTOP-DEPENDENCIES.md', 'three.js', 'LICENSES/MIT.txt', 'LICENSES/CC-BY-4.0.txt', 'LICENSES/CC0-1.0.txt', 'AUTHORS.md', 'DISCLAIMER.md', 'TRADEMARKS.md', 'PRIVACY.md'].map((n) => textButton(n)))));
  };

  // ---- what VCL needs -----------------------------------------------------------------------------------------------------------------------
  const STATES = { found: ['good', 'Found'], choose: ['note', 'Found, not chosen'], unsure: ['note', 'Found, to check'], old: ['bad', 'Too old'], missing: ['bad', 'Missing'], included: ['good', 'Included'], unneeded: ['good', 'Not needed'] };
  App.requirement = (r) => el('div.line.need', { 'data-id': r.id, 'data-state': r.state }, el('div.grow', {}, el('h3', {}, r.name), el('p', {}, r.what), el('p.how', {}, r.text)), el('span.tag.' + STATES[r.state][0], {}, STATES[r.state][1]),
    r.link || r.id === 'game' && r.state !== 'found' ? el('div.acts', {}, r.id === 'vise' && App.state.game ? button('Look at VISE', () => App.vise(), r.state === 'found' ? '' : 'main') : null, r.link ? button(r.linkText, () => open(r.link)) : button('Choose the folder', () => App.guide())) : null);
  pages.requirements = async () => {
    const all = await call('requirements'), bad = all.filter((r) => /^(missing|old)$/.test(r.state)), notes = all.filter((r) => /^(choose|unsure)$/.test(r.state));
    return el('div.wrap', {}, el('div.top', {}, el('div', {}, el('h1', {}, 'What VCL needs'), el('p', {}, 'The Studio only needs WebView2. The game and VISE are for playing with VCL. The buttons open official pages in your browser: Only VISE can also be installed from here, when you ask.')), el('div.acts', {}, button('Look again', () => App.show(), 'main', 'again'))),
      el('div.state', {}, el('div.ring' + (bad.length ? '.bad' : notes.length ? '.note' : ''), {}, icon(bad.length || notes.length ? 'warn' : 'good')), el('div', {}, el('h2', {}, bad.length ? (bad.length === 1 ? 'One thing is' : bad.length + ' things are') + ' missing to play in the game' : notes.length ? 'Almost ready' : 'You have everything'), el('p', {}, bad.length ? bad.map((r) => r.name).join(', ') + '.' : notes.length ? notes.map((r) => r.name).join(', ') + ': see below.' : 'VCL can run in your game.'))),
      el('div.lines', { id: 'needs', style: 'margin-top:18px' }, all.map(App.requirement)),
      el('section.section', {}, el('h2', {}, 'How to play, step by step'), el('div.lines', { style: 'margin-top:12px' }, el('div.line', {}, el('div.grow', {}, el('h3', {}, "Player's guide"), el('p', {}, 'Your first home, the keys, renting, repairs. Its page "Install it" speaks of the archive (ZIP) of VCL: with VCL Desktop, the Install button does that, and Python is not needed.')), el('div.acts', {}, button('Open the guide', guide))))));
  };
})(self);
