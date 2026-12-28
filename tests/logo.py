# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The logo files are exactly what tools/build_logo.py draws, are well formed, and load nothing from elsewhere.

  python tests/logo.py
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import build_logo  # noqa: E402


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


drawn = build_logo.drawings()
for name, text in drawn.items():
    assert read("docs", "images", name) == text, name + " is not what the tool draws"
    ids = re.findall(r' id="([^"]+)"', text)
    assert len(ids) == len(set(ids)), "an id twice in " + name
    assert set(re.findall(r"url\(#([^)]+)\)", text)) <= set(ids), "a paint or a clip is missing in " + name
    tags = {e.tag.split("}")[1] for e in ET.fromstring(text).iter() if isinstance(e.tag, str)}
    assert not tags & {"image", "text", "script", "style", "use", "foreignObject"}, "something from elsewhere in " + name
assert read("studio", "icon.svg") == drawn["logo-mark.svg"], "studio/icon.svg is not the mark"
assert 'href="icon.svg"' in read("studio", "index.html")
assert "docs/images/banner.svg" in read("README.md")
print("%d passed, 0 failed (logo)" % len(drawn))
