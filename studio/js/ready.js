// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the last script of the page. When something before it did not load, it says so in place of a page that looks
// right and does nothing.
(function (root) {
  'use strict';
  const doc = root.document, box = doc && doc.getElementById('not-ready');
  if (!box) return;
  const ok = !!(root.VCLStudio && root.VCLStudio.state && root.VCLStudio.state.doc);
  box.hidden = ok;
  const again = doc.getElementById('btn-reload');
  if (again) again.onclick = () => root.location.reload();
})(typeof self !== 'undefined' ? self : this);
