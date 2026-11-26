#!/usr/bin/env python3
"""Render a terminal screen (ANSI text from `tmux capture-pane -e -p`) as a PNG with a
macOS-style window frame. Used to make the README screenshots from a demo folder, so no
real screen capture (and nothing private) is involved.

  python3 docs/tools/ansi2png.py screen.ansi out.png --title "yazi — ~/Downloads"

Needs rsvg-convert (brew install librsvg) and a Nerd Font (default: CaskaydiaCove NFM).
"""
import argparse
import re
import subprocess
import tempfile
import unicodedata
from html import escape

# Catppuccin Mocha
DEFAULT_FG, DEFAULT_BG = "#cdd6f4", "#1e1e2e"
ANSI16 = ["#45475a", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#bac2de",
          "#585b70", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#a6adc8"]


def color256(n):
    if n < 16:
        return ANSI16[n]
    if n < 232:
        n -= 16
        lv = [0, 95, 135, 175, 215, 255]
        return "#%02x%02x%02x" % (lv[n // 36], lv[(n // 6) % 6], lv[n % 6])
    g = 8 + (n - 232) * 10
    return "#%02x%02x%02x" % (g, g, g)


class Style:
    def __init__(self):
        self.reset()

    def reset(self):
        self.fg = self.bg = None
        self.bold = self.italic = self.underline = self.reverse = self.dim = False

    def copy(self):
        s = Style()
        s.__dict__.update(self.__dict__)
        return s

    def colors(self):
        fg, bg = self.fg or DEFAULT_FG, self.bg
        if self.reverse:
            fg, bg = (bg or DEFAULT_BG), fg or DEFAULT_FG
        return fg, bg


def apply_sgr(style, params):
    p = [int(x) if x.isdigit() else 0 for x in re.split("[;:]", params)] if params else [0]
    i = 0
    while i < len(p):
        c = p[i]
        if c == 0:
            style.reset()
        elif c == 1:
            style.bold = True
        elif c == 2:
            style.dim = True
        elif c == 3:
            style.italic = True
        elif c == 4:
            style.underline = True
        elif c == 7:
            style.reverse = True
        elif c == 22:
            style.bold = style.dim = False
        elif c == 23:
            style.italic = False
        elif c == 24:
            style.underline = False
        elif c == 27:
            style.reverse = False
        elif 30 <= c <= 37:
            style.fg = ANSI16[c - 30]
        elif 90 <= c <= 97:
            style.fg = ANSI16[c - 90 + 8]
        elif 40 <= c <= 47:
            style.bg = ANSI16[c - 40]
        elif 100 <= c <= 107:
            style.bg = ANSI16[c - 100 + 8]
        elif c == 39:
            style.fg = None
        elif c == 49:
            style.bg = None
        elif c in (38, 48):
            target = "fg" if c == 38 else "bg"
            if i + 1 < len(p) and p[i + 1] == 5 and i + 2 < len(p):
                setattr(style, target, color256(p[i + 2]))
                i += 2
            elif i + 1 < len(p) and p[i + 1] == 2:
                rgb = [x for x in p[i + 2:i + 6]]
                if len(rgb) == 4 and params.count(":") >= 4:  # 38:2::r:g:b (colour-space id)
                    rgb = rgb[1:]
                r, g, b = (rgb + [0, 0, 0])[:3]
                setattr(style, target, "#%02x%02x%02x" % (r, g, b))
                i += 4
        i += 1


def parse(text):
    """-> list of rows, each a list of (char, Style) cells"""
    rows = []
    style = Style()
    token = re.compile(r"\x1b\[([0-9;:]*)m|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b\[[0-9;?]*[A-Za-z]|(.)", re.S)
    for line in text.split("\n"):
        cells = []
        for m in token.finditer(line):
            if m.group(1) is not None:
                apply_sgr(style, m.group(1))
            elif m.group(2) is not None:
                ch = m.group(2)
                if ch == "\r":
                    continue
                cells.append((ch, style.copy()))
                if unicodedata.east_asian_width(ch) in ("W", "F"):
                    cells.append(("", style.copy()))
        rows.append(cells)
    while rows and not rows[-1]:
        rows.pop()
    return rows


def render(rows, title, out, font, size, cols):
    upem, asc, desc, adv = 2048, 1900, 480, 1200  # CaskaydiaCove metrics (see README of the tool)
    cw, ch = size * adv / upem, size * (asc + desc) / upem
    base = size * asc / upem
    pad, tb, inner = 36, 34, 14
    ncols = max(cols or 0, max((len(r) for r in rows), default=0))
    w = ncols * cw + 2 * inner
    h = len(rows) * ch + tb + 2 * inner
    W, H = w + 2 * pad, h + 2 * pad
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" viewBox="0 0 {W:.1f} {H:.1f}">',
         '<defs><filter id="sh" x="-20%" y="-20%" width="140%" height="140%">'
         '<feGaussianBlur in="SourceAlpha" stdDeviation="12"/><feOffset dy="10" result="b"/>'
         '<feComponentTransfer><feFuncA type="linear" slope="0.45"/></feComponentTransfer>'
         '<feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>'
         f'<clipPath id="win"><rect x="{pad}" y="{pad}" width="{w:.1f}" height="{h:.1f}" rx="12"/></clipPath></defs>',
         f'<rect x="{pad}" y="{pad}" width="{w:.1f}" height="{h:.1f}" rx="12" fill="{DEFAULT_BG}" filter="url(#sh)"/>',
         '<g clip-path="url(#win)">',
         f'<rect x="{pad}" y="{pad}" width="{w:.1f}" height="{tb}" fill="#181825"/>']
    for i, c in enumerate(["#ff5f57", "#febc2e", "#28c840"]):
        o.append(f'<circle cx="{pad + 20 + i * 20}" cy="{pad + tb / 2}" r="6.5" fill="{c}"/>')
    o.append(f'<text x="{pad + w / 2:.1f}" y="{pad + tb / 2 + 4.5:.1f}" text-anchor="middle" '
             f'font-family="Helvetica Neue, Helvetica, Arial" font-size="13" fill="#a6adc8">{escape(title)}</text>')
    x0, y0 = pad + inner, pad + tb + inner
    # backgrounds, merged per run
    for r, cells in enumerate(rows):
        c = 0
        while c < len(cells):
            bg = cells[c][1].colors()[1]
            n = 1
            while c + n < len(cells) and cells[c + n][1].colors()[1] == bg:
                n += 1
            if bg:
                o.append(f'<rect x="{x0 + c * cw:.2f}" y="{y0 + r * ch:.2f}" width="{n * cw + 0.6:.2f}" '
                         f'height="{ch + 0.6:.2f}" fill="{bg}"/>')
            c += n
    # glyphs, one element per cell so the grid stays exact
    o.append(f'<g font-family="{font}" font-size="{size}">')
    for r, cells in enumerate(rows):
        for c, (chr_, st) in enumerate(cells):
            if not chr_ or chr_ == " ":
                continue
            fg = st.colors()[0]
            attrs = f'fill="{fg}"'
            if st.bold:
                attrs += ' font-weight="bold"'
            if st.italic:
                attrs += ' font-style="italic"'
            if st.dim:
                attrs += ' opacity="0.6"'
            x, y = x0 + c * cw, y0 + r * ch + base
            o.append(f'<text x="{x:.2f}" y="{y:.2f}" {attrs}>{escape(chr_)}</text>')
            if st.underline:
                o.append(f'<rect x="{x:.2f}" y="{y + 2:.2f}" width="{cw:.2f}" height="1" fill="{fg}"/>')
    o.append("</g></g></svg>")
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write("\n".join(o))
        svg = f.name
    subprocess.run(["rsvg-convert", "-z", "2", "-o", out, svg], check=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("ansi")
    ap.add_argument("png")
    ap.add_argument("--title", default="")
    ap.add_argument("--font", default="CaskaydiaCove Nerd Font Mono")
    ap.add_argument("--size", type=float, default=15)
    ap.add_argument("--cols", type=int, default=0)
    a = ap.parse_args()
    try:
        with open(a.ansi, encoding="utf-8") as f:
            screen = f.read()
        render(parse(screen), a.title, a.png, a.font, a.size, a.cols)
    except (OSError, subprocess.CalledProcessError) as e:
        raise SystemExit(f"ansi2png: {e}")
