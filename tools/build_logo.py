# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws the logo and the banner of Vice Coast Living out of nothing: the letters are strokes written below, no font is used.

  python tools/build_logo.py [folder]      writes docs/images/logo*.svg, banner.svg, social.svg, and studio/icon.svg

The mark: a roof above a V, with a lit window between them. social.svg is the picture a GitHub page shows when it is shared.
"""
import math
import os
import sys

PINK, ORANGE, TEAL, VIOLET = "#ff3d8b", "#ff9a4d", "#3fe0cf", "#8b5cf6"
NIGHT, DEEP, PAPER, WARM = "#1b0f2e", "#120a20", "#fdf6ff", "#ffd9a0"

# Letters on a height of 100: (width, path). Slanted strokes run past the line, which is then cut flat.
LETTERS = {
    "A": (74, "M-4,111 L37,-6 L78,111 M12,70 H62"),
    "B": (62, "M0,49 H34 C52,49 62,58 62,74.5 C62,91 52,100 34,100 H0 V0 H33 C48,0 56,9 56,24.5 C56,40 48,49 33,49"),
    "C": (62, "M62,27 C57,9 47,0 34,0 C12,0 0,17 0,50 C0,83 12,100 34,100 C47,100 57,91 62,73"),
    "D": (66, "M0,0 H28 C54,0 66,17 66,50 C66,83 54,100 28,100 H0 Z"),
    "E": (54, "M54,0 H0 V100 H54 M0,49 H46"),
    "G": (65, "M62,27 C57,9 47,0 34,0 C12,0 0,17 0,50 C0,83 12,100 34,100 C54,100 65,87 65,56 H39"),
    "I": (0, "M0,0 V100"),
    "L": (50, "M0,0 V100 H50"),
    "N": (62, "M0,111 V0 L62,100 V-11"),
    "O": (72, "M36,0 C59,0 72,17 72,50 C72,83 59,100 36,100 C13,100 0,83 0,50 C0,17 13,0 36,0 Z"),
    "S": (57, "M54,23 C50,8 41,0 28,0 C11,0 2,10 2,25 C2,41 14,46 29,50 C45,54 57,60 57,75 C57,91 46,100 29,100 C13,100 4,92 0,76"),
    "T": (62, "M0,0 H62 M31,0 V100"),
    "U": (62, "M0,0 V63 C0,88 11,100 31,100 C51,100 62,88 62,63 V0"),
    "V": (74, "M-4,-11 L37,106 L78,-11"),
    "W": (104, "M-3,-11 L25,106 L52,4 L79,106 L107,-11"),
    ".": (0, "M0,99 V100"),
}


def width(text, stroke, gap):
    return sum(34 if ch == " " else LETTERS[ch][0] + stroke + gap for ch in text) - gap


def line(text, x, y, height, stroke, gap, paint):
    """One line of text; x, y = its top left corner. Returns (svg, width on the page)."""
    k = height / (100 + stroke)
    cid, out, at = "line-%s" % "".join(c for c in text.lower() if c.isalpha()), [], 0.0
    for ch in text:
        if ch == " ":
            at += 34
            continue
        w, d = LETTERS[ch]
        out.append('<path transform="translate(%.1f 0)" d="%s"/>' % (at + stroke / 2, d))
        at += w + stroke + gap
    total = width(text, stroke, gap)
    return ('<clipPath id="%s"><rect x="-20" y="%.1f" width="%.1f" height="%.1f"/></clipPath>'
            '<g transform="translate(%.2f %.2f) scale(%.4f) translate(0 %.1f)"><g clip-path="url(#%s)" fill="none" stroke="%s" '
            'stroke-width="%s" stroke-linecap="square" stroke-linejoin="miter" stroke-miterlimit="8">%s</g></g>'
            % (cid, -stroke / 2, total + 40, 100 + stroke, x, y, k, stroke / 2, cid, paint, stroke, "".join(out))), total * k


def mark(x, y, size, tile=True):
    """The mark in a square of `size`."""
    k = size / 200.0
    s = '<g transform="translate(%.2f %.2f) scale(%.4f)">' % (x, y, k)
    if tile:
        s += '<rect width="200" height="200" rx="44" fill="url(#tile)"/><rect x="1.5" y="1.5" width="197" height="197" rx="42.5" fill="none" stroke="#fff" stroke-opacity=".10" stroke-width="3"/>'
    s += ('<path d="M34,96 L100,38 L166,96" fill="none" stroke="url(#roof)" stroke-width="20" stroke-linecap="butt" stroke-linejoin="miter"/>'
          '<path d="M48,112 L100,164 L152,112" fill="none" stroke="%s" stroke-width="20" stroke-linecap="butt" stroke-linejoin="miter"/>' % TEAL)
    for wx, wy in ((83, 80), (102.5, 80), (83, 99.5), (102.5, 99.5)):
        s += '<rect x="%s" y="%s" width="14.5" height="14.5" fill="%s"/>' % (wx, wy, WARM)
    return s + "</g>"


DEFS = ('<linearGradient id="roof" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
        '<linearGradient id="tile" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#33194f"/><stop offset="1" stop-color="%s"/></linearGradient>'
        '<linearGradient id="night" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2b1445"/><stop offset=".55" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
        '<radialGradient id="glow"><stop offset="0" stop-color="%s" stop-opacity=".38"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>'
        % (PINK, ORANGE, NIGHT, NIGHT, DEEP, PINK, PINK))


def svg(w, h, body, label):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" role="img" aria-label="%s">'
            '<!-- SPDX-FileCopyrightText: 2026 is2baad --><!-- SPDX-License-Identifier: GPL-3.0-or-later --><defs>%s</defs>%s</svg>\n'
            % (w, h, w, h, label, DEFS, body))


# ---- the cut-away apartment of the banner -----------------------------------------------------------------------------
def shade(colour, k):
    v = [int(colour[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join("%02x" % max(0, min(255, round(c * k))) for c in v)


def apartment(ox, oy, u):
    c30, s30 = math.cos(math.radians(30)), 0.5

    def p(x, y, z=0.0):
        return "%.1f,%.1f" % (ox + (x - y) * c30 * u, oy + ((x + y) * s30 - z) * u)

    def poly(points, fill, extra=""):
        return '<polygon points="%s" fill="%s"%s/>' % (" ".join(p(*q) for q in points), fill, extra)

    def box(x, y, w, d, h, colour, z=0.0):
        a, b, t = x + w, y + d, z + h
        return (poly([(x, b, z), (a, b, z), (a, b, t), (x, b, t)], shade(colour, .72))
                + poly([(a, y, z), (a, b, z), (a, b, t), (a, y, t)], shade(colour, .52))
                + poly([(x, y, t), (a, y, t), (a, b, t), (x, b, t)], colour))

    W, D, H, T = 10.0, 8.0, 2.5, 0.22
    wall = "#f3e6ff"
    s = '<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="url(#glow)"/>' % (ox + u * .8, oy + u * 4.4, u * 11, u * 6.6)
    s += box(-T, -T, W + T, D + T, .28, "#4a2a6b", -.28)
    s += poly([(0, 0), (W, 0), (W, D), (0, D)], "#cdb7dd")
    for i in range(1, 10):                                                  # floor joints
        s += '<polyline points="%s %s" fill="none" stroke="#a98fc0" stroke-opacity=".45" stroke-width="1"/>' % (p(i, 0), p(i, D))
    s += poly([(0, 0), (4.2, 0), (4.2, 3.6), (0, 3.6)], "#b79ad6")          # the bedroom's floor
    # back walls and their windows, lit
    s += box(-T, -T, W + T, T, H, wall) + box(-T, 0, T, D, H, wall)
    s += poly([(0, 0, 0), (W, 0, 0), (W, 0, H), (0, 0, H)], "#8a63b8") + poly([(0, 0, 0), (0, D, 0), (0, D, H), (0, 0, H)], "#6f4a9c")
    for x, w in ((1.0, 2.2), (5.4, 3.6)):
        s += poly([(x, 0, .8), (x + w, 0, .8), (x + w, 0, 2.05), (x, 0, 2.05)], ORANGE)
        s += poly([(x, 0, 1.38), (x + w, 0, 1.38), (x + w, 0, 2.05), (x, 0, 2.05)], PINK, ' fill-opacity=".75"')
        s += '<polyline points="%s %s" stroke="%s" stroke-width="2.5"/>' % (p(x + w / 2, 0, .8), p(x + w / 2, 0, 2.05), wall)
    s += poly([(0, 4.7, .8), (0, 7.1, .8), (0, 7.1, 2.05), (0, 4.7, 2.05)], TEAL, ' fill-opacity=".85"')
    # the bedroom: rug, bed, night table, then the partitions that close it
    s += poly([(.5, 1.2), (3.7, 1.2), (3.7, 3.2), (.5, 3.2)], PINK, ' fill-opacity=".55"')
    s += box(.15, .5, .5, .5, .5, ORANGE)
    s += box(.15, 1.2, .2, 1.8, 1.05, VIOLET) + box(.35, 1.2, 2.1, 1.8, .5, "#f7efff") + box(1.1, 1.2, 1.35, 1.8, .08, PINK, .5)
    s += box(4.2, 0, .16, 2.2, 1.5, "#d9c2f0")
    s += box(0, 3.6, 2.7, .16, 1.5, "#d9c2f0")
    # living room
    s += poly([(5.2, 1.0), (8.9, 1.0), (8.9, 3.9), (5.2, 3.9)], VIOLET, ' fill-opacity=".45"')
    s += box(5.6, .45, 2.9, .3, .95, shade(TEAL, .85)) + box(5.6, .75, 2.9, .75, .48, TEAL)
    s += box(6.3, 2.2, 1.5, .8, .35, ORANGE)
    s += box(9.3, 1.1, .45, 1.9, .5, "#5b3a86")
    # kitchen along the left wall, its island, the table
    s += box(.1, 4.4, .7, 3.2, .92, PINK)
    s += box(2.0, 5.0, .85, 2.1, .95, VIOLET)
    for y in (5.15, 5.95):
        s += box(3.1, y, .42, .42, .6, ORANGE)
    s += box(5.9, 5.1, .4, .4, .5, TEAL) + box(7.2, 5.1, .4, .4, .5, TEAL)
    s += box(5.5, 5.6, 2.5, 1.05, .74, ORANGE)
    s += box(5.9, 6.8, .4, .4, .5, TEAL) + box(7.2, 6.8, .4, .4, .5, TEAL)
    return s


def grid(w, h, step):
    """Faint lines at 30 degrees, as on a drawing board."""
    t, s = math.tan(math.radians(30)), ""
    n = int(w * t / step) + 2
    for i in range(0, int(h / step) + n):
        y = i * step
        s += '<path d="M0,%.1f L%d,%.1f M0,%.1f L%d,%.1f"/>' % (y, w, y - w * t, y - w * t, w, y)
    return '<g stroke="#b48cff" stroke-opacity=".07" stroke-width="1.2" fill="none">%s</g>' % s


def lockup(x, y, size, ink, tile=True):
    """The mark with the name on two lines beside it. Returns (svg, width)."""
    big = size * .40
    a, wa = line("VICE COAST", x + size * 1.22, y + size * .045, big, 19, 17, ink)
    b, wb = line("LIVING", x + size * 1.22, y + size * .555, big, 19, 17, PINK)
    return mark(x, y, size, tile) + a + b, size * 1.22 + max(wa, wb)


def banner(w, h, size, ux, uy, u, x):
    y = h / 2 - size * .62
    text, _ = lockup(x, y, size, PAPER)
    tag, _ = line("DESIGN IT. BUILD IT. LIVE IN IT.".replace(" ", "  "), x + size * 1.22, y + size * 1.13, size * .12, 17, 34, WARM)
    return ('<rect width="%d" height="%d" fill="url(#night)"/>' % (w, h) + grid(w, h, 64) + apartment(ux, uy, u) + text + tag)


def drawings():
    """{file: text}."""
    files = {"logo-mark.svg": (512, 512, mark(0, 0, 512))}
    for name, ink in (("logo.svg", PAPER), ("logo-dark-text.svg", NIGHT)):
        body, w = lockup(0, 0, 200, ink)
        files[name] = (math.ceil(w), 200, body)
    files["banner.svg"] = (1600, 500, banner(1600, 500, 190, 1190, 128, 37, 90))
    files["social.svg"] = (1280, 640, banner(1280, 640, 150, 940, 215, 33, 64))
    return {name: svg(w, h, body, "Vice Coast Living") for name, (w, h, body) in files.items()}


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "docs", "images")
    os.makedirs(out, exist_ok=True)
    files = {os.path.join(out, name): text for name, text in drawings().items()}
    if len(sys.argv) == 1:
        files[os.path.join(root, "studio", "icon.svg")] = files[os.path.join(out, "logo-mark.svg")]
    for path, text in files.items():
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("%-20s %d bytes" % (os.path.basename(path), len(text)))


if __name__ == "__main__":
    main()
