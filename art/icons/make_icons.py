"""SlimeWorld icon generator (PROMPT 04b).

Writes hand-built SVG illustrations (128x128, ink outline #3B2A4D, gradient volume, shine, ground shadow)
to art/icons/svg/ and the atlas layout to art/icons/atlas.html (8x8 cells of 128 px = 1024x1024).
Run with any Python 3:  python art/icons/make_icons.py
Then render the atlas:   chrome --headless=new --default-background-color=00000000 --window-size=1024,1024
                          --screenshot=art/icons/atlas.png art/icons/atlas.html
"""

import os

ROOT = os.path.dirname(os.path.abspath(__file__))
SVG_DIR = os.path.join(ROOT, "svg")
INK = "#3B2A4D"


def mix(a, b, t):
    a, b = a.lstrip("#"), b.lstrip("#")
    ca = [int(a[i:i + 2], 16) for i in (0, 2, 4)]
    cb = [int(b[i:i + 2], 16) for i in (0, 2, 4)]
    return "#" + "".join(f"{round(x + (y - x) * t):02X}" for x, y in zip(ca, cb))


def light(c, t=0.45):
    return mix(c, "#FFFFFF", t)


def dark(c, t=0.3):
    return mix(c, "#2A1A3A", t)


class Icon:
    def __init__(self):
        self.defs = []
        self.body = []
        self.n = 0

    def grad(self, top, bottom, mid=None, horizontal=False):
        self.n += 1
        gid = f"g{self.n}"
        x2, y2 = ("1", "0") if horizontal else ("0", "1")
        stops = f'<stop offset="0" stop-color="{top}"/>'
        if mid:
            stops += f'<stop offset="0.5" stop-color="{mid}"/>'
        stops += f'<stop offset="1" stop-color="{bottom}"/>'
        self.defs.append(f'<linearGradient id="{gid}" x1="0" y1="0" x2="{x2}" y2="{y2}">{stops}</linearGradient>')
        return f"url(#{gid})"

    def vol(self, c):
        """Volume gradient for a base color: light top, base, darker bottom."""
        return self.grad(light(c, 0.5), dark(c, 0.18), c)

    def radial(self, inner, outer, cx=0.4, cy=0.35, r=0.7, outer_opacity=1):
        self.n += 1
        gid = f"g{self.n}"
        self.defs.append(
            f'<radialGradient id="{gid}" cx="{cx}" cy="{cy}" r="{r}"><stop offset="0" stop-color="{inner}"/>'
            f'<stop offset="1" stop-color="{outer}" stop-opacity="{outer_opacity}"/></radialGradient>')
        return f"url(#{gid})"

    def add(self, s):
        self.body.append(s)
        return self

    def shadow(self, rx=34, cy=118):
        return self.add(f'<ellipse cx="64" cy="{cy}" rx="{rx}" ry="5" fill="{INK}" opacity="0.2"/>')

    def path(self, d, fill, sw=6, extra=""):
        return self.add(f'<path d="{d}" fill="{fill}" stroke="{INK}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round" {extra}/>')

    def circle(self, cx, cy, r, fill, sw=6, extra=""):
        return self.add(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" stroke="{INK}" stroke-width="{sw}" {extra}/>')

    def ellipse(self, cx, cy, rx, ry, fill, sw=6, rot=0, extra=""):
        return self.add(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}" stroke="{INK}" stroke-width="{sw}" transform="rotate({rot} {cx} {cy})" {extra}/>')

    def line(self, d, color, w=4, opacity=1):
        return self.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" opacity="{opacity}"/>')

    def shine(self, cx, cy, rx=9, ry=5, rot=-30, opacity=0.9):
        return self.add(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="#FFFFFF" opacity="{opacity}" transform="rotate({rot} {cx} {cy})"/>')

    def dot(self, cx, cy, r, color="#FFFFFF", opacity=1):
        return self.add(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{color}" opacity="{opacity}"/>')

    def sparkle(self, cx, cy, s=7, color="#FFFFFF"):
        d = f"M{cx} {cy - s} L{cx + s * 0.3} {cy - s * 0.3} L{cx + s} {cy} L{cx + s * 0.3} {cy + s * 0.3} L{cx} {cy + s} L{cx - s * 0.3} {cy + s * 0.3} L{cx - s} {cy} L{cx - s * 0.3} {cy - s * 0.3} Z"
        return self.add(f'<path d="{d}" fill="{color}"/>')

    def glow(self, cx, cy, r, color):
        g = self.radial(color, color, 0.5, 0.5, 0.5, 0)
        return self.add(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{g}" opacity="0.75"/>')

    def svg(self):
        return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128"><defs>' + "".join(self.defs)
                + "</defs>" + "".join(self.body) + "</svg>")


ICONS = {}


def icon(name):
    def wrap(fn):
        ICONS[name] = fn
        return fn
    return wrap


# ---------- shared shapes ----------
def drop(i, color, cx=64, top=14, bottom=110, w=38):
    mid = (top + bottom) / 2 + 12
    d = f"M{cx} {top} C{cx + 10} {top + 26} {cx + w} {mid - 14} {cx + w} {mid + 8} C{cx + w} {bottom - 6} {cx + 18} {bottom} {cx} {bottom} C{cx - 18} {bottom} {cx - w} {bottom - 6} {cx - w} {mid + 8} C{cx - w} {mid - 14} {cx - 10} {top + 26} {cx} {top} Z"
    i.path(d, i.vol(color))
    i.shine(cx - w * 0.45, mid, 7, 12, 20)


def crystal(i, color, x, y, w, h, rot=0, sw=5):
    d = f"M{x} {y - h} L{x + w} {y - h * 0.62} L{x + w * 0.8} {y} L{x - w * 0.8} {y} L{x - w} {y - h * 0.62} Z"
    i.add(f'<g transform="rotate({rot} {x} {y})">')
    i.path(d, i.grad(light(color, 0.65), dark(color, 0.15), color, True), sw)
    i.line(f"M{x} {y - h} L{x} {y}", light(color, 0.7), 2.5, 0.8)
    i.line(f"M{x - w * 0.45} {y - h * 0.72} L{x - w * 0.35} {y - 6}", "#FFFFFF", 3, 0.85)
    i.add("</g>")


def pile(i, color, specks):
    i.shadow(46)
    i.path("M12 104 C18 80 36 62 64 60 C92 62 110 80 116 104 C102 112 26 112 12 104 Z", i.vol(color))
    i.path("M34 74 C44 56 62 48 74 54 C86 60 90 72 88 80 C72 86 48 84 34 74 Z", i.vol(light(color, 0.15)), 5)
    i.shine(52, 62, 9, 4, -20)
    for (x, y, r) in specks:
        i.dot(x, y, r, light(color, 0.8))


def gem(i, color, cx=64, cy=64, r=40):
    pts = " ".join(f"{cx + r * c} {cy + r * s}" for c, s in [(0, -1), (0.87, -0.5), (0.87, 0.5), (0, 1), (-0.87, 0.5), (-0.87, -0.5)])
    i.add(f'<polygon points="{pts}" fill="{i.grad(light(color, 0.6), dark(color, 0.2), color)}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    inner = " ".join(f"{cx + r * 0.55 * c} {cy + r * 0.55 * s}" for c, s in [(0, -1), (0.87, -0.5), (0.87, 0.5), (0, 1), (-0.87, 0.5), (-0.87, -0.5)])
    i.add(f'<polygon points="{inner}" fill="{light(color, 0.35)}" opacity="0.7"/>')
    for c, s in [(0, -1), (0.87, -0.5), (0.87, 0.5), (0, 1), (-0.87, 0.5), (-0.87, -0.5)]:
        i.line(f"M{cx + r * 0.55 * c} {cy + r * 0.55 * s} L{cx + r * c} {cy + r * s}", dark(color, 0.1), 2, 0.5)


def shell(i, color, cy=86):
    i.path(f"M12 {cy - 10} C16 {cy + 22} 40 {cy + 30} 64 {cy + 30} C88 {cy + 30} 112 {cy + 22} 116 {cy - 10} Z", i.vol(color))
    for x0, x1 in [(34, 40), (64, 64), (94, 88)]:
        i.line(f"M{x0} {cy - 6} L{x1} {cy + 24}", light(color, 0.4), 4, 0.7)


def arch_gate(i, stone, glow_color, rune):
    i.shadow(50)
    i.glow(64, 70, 40, glow_color)
    i.path("M18 112 V52 C18 26 38 12 64 12 C90 12 110 26 110 52 V112 H86 V56 C86 42 76 34 64 34 C52 34 42 42 42 56 V112 Z", i.vol(stone))
    for y in (52, 76, 98):
        i.line(f"M20 {y} H40 M88 {y} H108", dark(stone, 0.25), 3, 0.6)
    i.path("M42 112 V56 C42 42 52 34 64 34 C76 34 86 42 86 56 V112 Z", i.grad(light(glow_color, 0.5), glow_color), 5)
    i.add(f'<path d="{rune}" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>')
    i.shine(30, 34, 8, 4, -40, 0.6)


def number_badge(i, n, color):
    i.circle(100, 28, 17, i.vol(color), 5)
    i.add(f'<text x="100" y="37" font-family="Fredoka One, Arial Black, sans-serif" font-size="26" font-weight="900" text-anchor="middle" fill="#FFFFFF" stroke="{INK}" stroke-width="3" paint-order="stroke">{n}</text>')


def fence(i, wood="#D9A066", big=False):
    h = 70 if big else 58
    top = 110 - h
    for x in (22, 52, 82) if not big else (16, 44, 72, 100):
        i.path(f"M{x - 9} 110 V{top + 10} L{x} {top} L{x + 9} {top + 10} V110 Z", i.vol(wood), 5)
    for y in (top + 22, top + 44):
        i.path(f"M8 {y} H120 V{y + 10} H8 Z", i.vol(dark(wood, 0.1)), 5)


# ---------- FOOD ----------
@icon("rootbulb")
def _(i):
    i.shadow(30)
    for d, c in [("M64 40 C50 22 40 14 30 16 C40 26 50 36 60 44 Z", "#6FCB5A"), ("M64 40 C64 20 70 8 78 6 C78 20 72 32 66 44 Z", "#8FE06A"), ("M64 40 C80 22 92 18 100 22 C90 32 78 40 68 46 Z", "#5DB84A")]:
        i.path(d, i.vol(c), 5)
    i.path("M64 38 C88 38 104 58 104 80 C104 102 86 114 64 114 C42 114 24 102 24 80 C24 58 40 38 64 38 Z", i.vol("#C9824F"))
    for y in (62, 78, 94):
        i.line(f"M{36 + (y - 62) * 0.2} {y} C52 {y + 5} 76 {y + 5} {92 - (y - 62) * 0.2} {y}", dark("#C9824F", 0.25), 3, 0.6)
    i.shine(44, 58, 10, 6, -35)


@icon("crunchcap")
def _(i):
    i.shadow(36)
    i.path("M50 70 C48 88 46 104 50 112 H78 C82 104 80 88 78 70 Z", i.grad("#FFF8E8", "#E2CFAE"), 5)
    i.path("M10 72 C12 36 38 16 64 16 C90 16 116 36 118 72 C100 80 28 80 10 72 Z", i.vol("#5CF2E0"))
    for x, y, r in [(40, 44, 8), (70, 34, 10), (94, 54, 7), (58, 60, 5)]:
        i.circle(x, y, r, "#FFFFFF", 3)
    i.shine(30, 46, 10, 5, -45)


@icon("sunberry")
def _(i):
    i.shadow(40)
    i.path("M64 30 C60 18 52 12 44 12 C48 22 56 28 64 32 Z", i.vol("#6FCB5A"), 4)
    i.path("M64 30 C74 14 88 10 98 14 C90 26 76 32 66 34 Z", i.vol("#5DB84A"), 5)
    for cx, cy, r in [(42, 74, 26), (86, 74, 26), (64, 92, 26), (64, 52, 22)]:
        i.circle(cx, cy, r, i.radial("#FFF0A8", "#FF9A1E", 0.38, 0.32, 0.8), 6)
        i.shine(cx - r * 0.35, cy - r * 0.38, r * 0.28, r * 0.16, -30)
    i.sparkle(104, 34, 7, "#FFE27A")


@icon("glowmite")
def _(i):
    i.glow(64, 74, 54, "#E8FF8A")
    i.shadow(26)
    i.ellipse(36, 50, 22, 12, "#FFFFFF", 4, -30, 'fill-opacity="0.55"')
    i.ellipse(92, 50, 22, 12, "#FFFFFF", 4, 30, 'fill-opacity="0.55"')
    i.ellipse(64, 82, 26, 30, i.radial("#FAFFD6", "#B8F03A", 0.45, 0.4, 0.8))
    for y in (74, 88):
        i.line(f"M42 {y} C54 {y + 5} 74 {y + 5} 86 {y}", "#8CC22A", 3, 0.7)
    i.circle(64, 46, 16, i.vol("#4A3A5E"), 5)
    i.line("M56 32 C50 18 42 14 36 16 M72 32 C78 18 86 14 92 16", INK, 4)
    i.dot(36, 16, 5, "#E8FF8A").dot(92, 16, 5, "#E8FF8A")
    i.dot(58, 44, 4).dot(70, 44, 4)
    i.shine(54, 70, 6, 10, 15, 0.8)


@icon("cinder_plum")
def _(i):
    i.shadow(36)
    i.line("M64 30 C64 20 68 12 74 8", "#6B4A2A", 6)
    i.path("M68 22 C78 10 94 10 102 16 C94 26 80 30 70 28 Z", i.vol("#5DB84A"), 5)
    i.path("M64 30 C92 26 112 46 110 74 C108 100 88 116 64 116 C40 116 20 100 18 74 C16 46 36 26 64 30 Z", i.radial("#FF8AA0", "#8E1A30", 0.36, 0.3, 0.85))
    i.line("M64 34 C58 54 58 84 64 112", dark("#C2304A", 0.35), 4, 0.6)
    i.line("M40 98 L50 90 L46 82 M86 100 L80 92 L88 86", "#FFB347", 4)
    i.shine(40, 52, 10, 6, -35)


@icon("ashmoth")
def _(i):
    i.shadow(30)
    for sx in (-1, 1):
        d = f"M64 60 C{64 + sx * 18} 24 {64 + sx * 52} 14 {64 + sx * 56} 36 C{64 + sx * 60} 56 {64 + sx * 40} 70 64 66 Z"
        i.path(d, i.vol("#FF9A3C"), 5)
        d2 = f"M64 70 C{64 + sx * 30} 72 {64 + sx * 48} 86 {64 + sx * 40} 102 C{64 + sx * 30} 112 {64 + sx * 12} 96 64 76 Z"
        i.path(d2, i.vol("#FFB86B"), 5)
        i.circle(64 + sx * 34, 40, 8, "#FFF1C8", 3)
        i.dot(64 + sx * 34, 40, 3.5, INK)
    i.ellipse(64, 72, 9, 30, i.vol("#6A5550"), 5)
    i.line("M60 44 C56 32 50 28 44 28 M68 44 C72 32 78 28 84 28", INK, 3)


# ---------- RESOURCES ----------
@icon("moss_dew")
def _(i):
    i.shadow(42)
    i.path("M14 104 C14 90 26 84 36 88 C40 78 54 76 60 84 C66 74 84 74 88 84 C98 80 114 88 114 104 C96 112 32 112 14 104 Z", i.vol("#5DB84A"), 5)
    for x in (30, 50, 78, 98):
        i.line(f"M{x} 100 L{x - 3} 92 M{x + 4} 100 L{x + 6} 93", "#3E8E34", 2.5, 0.8)
    drop(i, "#8BD17C", 64, 10, 88, 30)
    i.sparkle(100, 30, 6)


@icon("fizz_crystal")
def _(i):
    i.shadow(40)
    crystal(i, "#FF8A3D", 50, 110, 18, 80, -10)
    crystal(i, "#FFB06B", 82, 110, 14, 56, 14)
    for x, y, r in [(96, 30, 6), (106, 46, 4), (90, 16, 4), (30, 40, 5)]:
        i.circle(x, y, r, "#FFE6C8", 2.5, 'fill-opacity="0.8"')


@icon("tide_pearl")
def _(i):
    i.shadow(46)
    shell(i, "#5A8FC8")
    i.circle(64, 58, 28, i.radial("#FFFFFF", "#7FD3FF", 0.36, 0.3, 0.8))
    i.shine(54, 48, 9, 6, -30, 0.95)


@icon("thorn_shard")
def _(i):
    i.shadow(30)
    i.path("M64 6 C74 40 86 78 82 112 H46 C42 78 54 40 64 6 Z", i.grad(light("#9B5DE5", 0.5), dark("#9B5DE5", 0.25), "#9B5DE5", True))
    for y, s in [(52, 1), (74, -1), (94, 1)]:
        x = 64 + s * 16
        i.path(f"M{64 + s * 8} {y} L{x + s * 18} {y - 12} L{64 + s * 12} {y + 8} Z", i.vol("#B48CFF"), 4)
    i.line("M60 22 L54 96", "#FFFFFF", 3.5, 0.75)


@icon("lumen_drop")
def _(i):
    i.glow(64, 66, 56, "#CFF6FF")
    i.shadow(26)
    drop(i, "#B8ECFF")
    i.sparkle(98, 26, 8).sparkle(28, 34, 5)


@icon("dusk_pollen")
def _(i):
    pile(i, "#B39CFF", [(40, 88, 3), (70, 96, 3), (92, 90, 2.5), (60, 76, 2.5)])
    i.sparkle(96, 40, 8, "#E6DAFF").sparkle(36, 44, 5, "#E6DAFF")


@icon("spore_glow")
def _(i):
    i.glow(64, 60, 56, "#5CE1FF")
    i.shadow(26)
    for a in range(8):
        import math
        x = 64 + math.cos(a * math.pi / 4) * 42
        y = 60 + math.sin(a * math.pi / 4) * 42
        i.line(f"M64 60 L{x:.1f} {y:.1f}", "#5CE1FF", 4, 0.8)
        i.dot(x, y, 5, "#C8F6FF")
    i.circle(64, 60, 24, i.radial("#EFFFFF", "#28B4E0", 0.38, 0.32, 0.8))
    i.shine(56, 52, 6, 4, -30)


@icon("ink_pearl")
def _(i):
    i.shadow(46)
    i.path("M22 96 C14 84 24 72 36 78 C44 66 60 70 60 82 C74 74 90 78 92 92 C104 90 112 100 104 106 C80 114 40 114 22 96 Z", i.vol("#3A2D6B"), 5)
    i.circle(64, 58, 28, i.radial("#B8A8F0", "#2A1D58", 0.36, 0.3, 0.85))
    i.line("M52 58 C52 48 66 46 70 54 C74 62 62 68 58 60", "#D8CCFF", 3, 0.8)
    i.shine(54, 46, 8, 5, -30)


@icon("moth_silk")
def _(i):
    i.shadow(36)
    i.path("M32 30 H96 V40 H32 Z M32 92 H96 V102 H32 Z", i.vol("#C08A55"), 5)
    i.path("M38 40 H90 C94 56 94 76 90 92 H38 C34 76 34 56 38 40 Z", i.vol("#EDE4FF"))
    for y in (50, 60, 70, 80):
        i.line(f"M40 {y} C56 {y + 4} 72 {y - 4} 88 {y}", "#C8B8F0", 2.5, 0.8)
    i.line("M90 66 C104 70 110 86 104 104 C100 112 108 116 116 112", "#EDE4FF", 4)
    i.shine(46, 50, 4, 10, 0, 0.8)


@icon("hollow_feather")
def _(i):
    i.shadow(30)
    i.path("M100 14 C72 20 40 50 30 92 C46 84 60 78 70 66 C62 64 58 62 56 58 C70 58 80 54 88 44 C80 42 76 40 74 36 C86 34 96 26 100 14 Z", i.grad("#C8A27A", "#6E4E36", "#8C6B4F", True))
    i.line("M100 14 C78 34 52 64 24 112", "#4A3424", 5)
    i.shine(70, 40, 8, 3, -45, 0.6)


@icon("veil_essence")
def _(i):
    i.shadow(30)
    i.path("M52 18 H76 V34 C96 42 104 62 100 82 C96 104 80 114 64 114 C48 114 32 104 28 82 C24 62 32 42 52 34 Z", "#E8F8FF", 6, 'fill-opacity="0.55"')
    i.path("M36 78 C36 64 50 58 60 66 C66 52 86 54 90 70 C96 92 80 106 64 106 C48 106 36 96 36 78 Z", i.radial("#FFFFFF", "#8ED8FF", 0.4, 0.3, 0.8), 0)
    i.path("M48 10 H80 V20 H48 Z", i.vol("#B88A5A"), 5)
    i.line("M54 88 C60 78 68 92 76 80", "#FFFFFF", 3, 0.9)
    i.shine(40, 58, 5, 12, 10, 0.8)


@icon("star_geode")
def _(i):
    i.shadow(44)
    i.path("M12 80 C12 46 36 24 64 24 C92 24 116 46 116 80 C116 100 96 114 64 114 C32 114 12 100 12 80 Z", i.vol("#8C7A9E"))
    i.path("M26 80 C26 56 44 40 64 40 C84 40 102 56 102 80 C102 94 86 100 64 100 C42 100 26 94 26 80 Z", "#3A2A50", 4)
    for x, y, w, h, r in [(48, 96, 9, 40, -25), (64, 96, 10, 50, 0), (80, 96, 9, 40, 25), (40, 98, 7, 24, -55), (88, 98, 7, 24, 55)]:
        crystal(i, "#FF7AE6", x, y, w, h, r, 3.5)
    i.sparkle(64, 18, 10, "#FFE27A")


@icon("cinder_flake")
def _(i):
    i.glow(64, 64, 52, "#FFB060")
    for x, y, s, r in [(50, 60, 26, -15), (84, 44, 16, 25), (82, 88, 18, 50), (34, 94, 12, 10)]:
        i.path(f"M{x} {y - s} L{x + s * 0.8} {y - s * 0.2} L{x + s * 0.4} {y + s} L{x - s * 0.6} {y + s * 0.7} L{x - s} {y - s * 0.1} Z", i.vol("#FF8C42"), 4, f'transform="rotate({r} {x} {y})"')
        i.dot(x - s * 0.2, y - s * 0.2, s * 0.15, "#FFE6A0")


@icon("ash_dust")
def _(i):
    pile(i, "#9A918C", [(42, 90, 3), (76, 96, 3), (94, 88, 2.5)])
    i.path("M58 44 C50 36 56 24 66 28 C70 16 88 18 88 30 C98 32 98 46 88 48 C80 52 64 52 58 44 Z", "#D6D0CC", 4, 'fill-opacity="0.85"')


@icon("magma_drop")
def _(i):
    i.glow(64, 70, 54, "#FF6A2E")
    i.shadow(30)
    drop(i, "#FF4E1F")
    i.line("M50 84 C56 76 64 90 72 80", "#FFE08A", 4)


@icon("scorch_plume")
def _(i):
    i.glow(64, 60, 52, "#FFC23D")
    i.shadow(28)
    i.path("M98 12 C70 18 40 48 32 90 C46 82 58 76 66 66 C60 64 56 60 54 56 C68 56 78 52 86 42 C80 40 76 38 74 34 C86 32 94 24 98 12 Z", i.grad("#FFF4A8", "#FF5A2A", "#FFC23D", True))
    i.line("M98 12 C76 32 50 62 26 110", "#B8401A", 5)
    i.path("M30 90 C24 98 26 106 34 108 C30 100 36 98 40 92 Z", "#FFE27A", 3)


@icon("pyre_core")
def _(i):
    i.glow(64, 62, 58, "#FF5A3A")
    i.shadow(34)
    i.circle(64, 64, 30, i.radial("#FFF1A8", "#E0201E", 0.45, 0.4, 0.75), 0)
    i.path("M30 24 H98 V34 H30 Z M30 94 H98 V104 H30 Z", i.vol("#5A4A55"), 5)
    for x in (36, 54, 74, 92):
        i.path(f"M{x - 4} 34 H{x + 4} V94 H{x - 4} Z", i.vol("#7A6A78"), 4)
    i.sparkle(64, 64, 10, "#FFF8D0")


@icon("sun_shard")
def _(i):
    i.glow(64, 60, 56, "#FFE873")
    i.shadow(22)
    for a in range(0, 360, 45):
        i.add(f'<path d="M64 6 L68 20 L60 20 Z" fill="#FFE873" transform="rotate({a} 64 60)"/>')
    crystal(i, "#FFD43B", 64, 108, 22, 86)


@icon("ember_opal")
def _(i):
    i.shadow(36)
    i.ellipse(64, 64, 34, 46, i.radial("#FFE6C0", "#E04A12", 0.4, 0.32, 0.85))
    for x, y, c in [(52, 50, "#7FE8C8"), (74, 70, "#B48CFF"), (58, 82, "#FFE27A"), (76, 44, "#FF86BD")]:
        i.ellipse(x, y, 6, 4, c, 0, 30, 'opacity="0.9"')
    i.shine(50, 36, 9, 5, -35)


@icon("magma_pebble")
def _(i):
    i.shadow(42)
    i.path("M18 84 C14 60 34 40 60 40 C90 38 112 56 110 80 C108 102 86 112 62 112 C38 112 20 104 18 84 Z", i.vol("#8C5A44"))
    i.line("M34 70 L50 80 L46 96 M50 80 L72 74 L84 88 M72 74 L78 56", "#FF6A2E", 5)
    i.line("M34 70 L50 80 L46 96 M50 80 L72 74 L84 88 M72 74 L78 56", "#FFE08A", 1.8)
    i.shine(42, 54, 9, 4, -20, 0.5)


@icon("sprout_seed")
def _(i):
    i.shadow(28)
    i.ellipse(64, 86, 26, 30, i.vol("#C8925A"), 6, 15)
    i.line("M52 76 C58 70 66 70 70 78", dark("#C8925A", 0.25), 3, 0.6)
    i.line("M66 58 C66 44 64 36 60 30", "#4FA83E", 6)
    i.path("M60 32 C48 18 32 18 26 26 C36 36 50 38 60 34 Z", i.vol("#A6E36B"), 5)
    i.path("M62 36 C70 20 88 16 98 22 C90 34 74 40 64 38 Z", i.vol("#8FD45A"), 5)
    i.shine(52, 76, 6, 9, 15, 0.7)


@icon("petal_dust")
def _(i):
    pile(i, "#FFB3D1", [(40, 92, 3), (70, 98, 3), (92, 90, 2.5)])
    for x, y, r in [(40, 34, -30), (88, 28, 40), (66, 18, 10)]:
        i.ellipse(x, y, 12, 7, i.vol("#FF86BD"), 4, r)


@icon("river_stone")
def _(i):
    i.shadow(44)
    i.ellipse(64, 94, 46, 18, i.vol("#7F98AE"))
    i.ellipse(62, 66, 34, 14, i.vol("#9FB4C7"))
    i.ellipse(66, 42, 22, 10, i.vol("#B8CCDC"))
    for cx, cy, rx in [(48, 88, 12), (50, 62, 9), (58, 38, 6)]:
        i.shine(cx, cy, rx, 3, -5, 0.7)


@icon("spore_cap")
def _(i):
    i.shadow(42)
    for cx, s, col in [(42, 0.75, "#E8543F"), (76, 1, "#FF6B4F")]:
        base = 112
        i.path(f"M{cx - 9 * s} {base} C{cx - 10 * s} {base - 26 * s} {cx - 8 * s} {base - 40 * s} {cx - 6 * s} {base - 48 * s} H{cx + 6 * s} C{cx + 8 * s} {base - 40 * s} {cx + 10 * s} {base - 26 * s} {cx + 9 * s} {base} Z", i.grad("#FFF8E8", "#E2CFAE"), 5)
        top = base - 46 * s
        i.path(f"M{cx - 34 * s} {top} C{cx - 32 * s} {top - 36 * s} {cx + 32 * s} {top - 36 * s} {cx + 34 * s} {top} C{cx + 20 * s} {top + 8 * s} {cx - 20 * s} {top + 8 * s} {cx - 34 * s} {top} Z", i.vol(col), 5)
        for dx, dy, r in [(-14, -14, 5), (8, -22, 6), (18, -8, 4)]:
            i.dot(cx + dx * s, top + dy * s, r * s)


@icon("honey_drop")
def _(i):
    i.shadow(36)
    hexes = [(40, 84), (88, 84), (64, 98)]
    for x, y in hexes:
        pts = " ".join(f"{x + 18 * c} {y + 18 * s}" for c, s in [(1, 0), (0.5, 0.87), (-0.5, 0.87), (-1, 0), (-0.5, -0.87), (0.5, -0.87)])
        i.add(f'<polygon points="{pts}" fill="{i.vol("#E8A020")}" stroke="{INK}" stroke-width="5" stroke-linejoin="round"/>')
    drop(i, "#FFC23D", 64, 10, 80, 26)


@icon("buzz_nectar")
def _(i):
    i.shadow(36)
    i.path("M34 40 H94 C100 56 102 86 96 104 C92 112 36 112 32 104 C26 86 28 56 34 40 Z", "#FFF6D8", 6, 'fill-opacity="0.6"')
    i.path("M36 62 H92 C96 76 96 92 92 104 C88 110 40 110 36 104 C32 92 32 76 36 62 Z", i.vol("#FFE14D"), 0)
    i.path("M30 26 H98 V42 H30 Z", i.vol("#3B2A4D"), 5)
    i.line("M42 30 V40 M58 30 V40 M74 30 V40 M90 30 V40", "#FFE14D", 5)
    i.shine(42, 76, 4, 12, 0, 0.8)


@icon("seed_fluff")
def _(i):
    import math
    i.shadow(24)
    i.line("M64 60 C62 84 66 100 60 116", "#7FB85A", 5)
    for a in range(12):
        x = 64 + math.cos(a * math.pi / 6) * 38
        y = 46 + math.sin(a * math.pi / 6) * 38
        i.line(f"M64 46 L{x:.1f} {y:.1f}", "#E6ECFF", 3)
        i.circle(x, y, 7, "#FFFFFF", 3)
    i.circle(64, 46, 10, i.vol("#D8C8A0"), 4)


@icon("lily_gem")
def _(i):
    i.shadow(46)
    i.path("M12 92 C12 70 40 62 64 62 C88 62 116 70 116 92 C116 108 88 114 64 114 C40 114 12 108 12 92 Z M64 92 L84 62 L64 64 Z", i.vol("#4FA85A"))
    gem(i, "#4FC27A", 64, 58, 30)
    i.sparkle(100, 30, 7)


@icon("gnash_fang")
def _(i):
    i.shadow(30)
    i.path("M34 22 C66 10 100 22 104 50 C108 80 88 104 58 116 C68 92 68 70 56 54 C46 42 34 38 34 22 Z", i.grad("#FFFBF0", "#D9C6A2", None, True))
    i.line("M34 22 C52 18 74 20 88 30", "#B89A6A", 8)
    i.line("M72 46 C84 58 86 76 78 92", "#FFFFFF", 5, 0.9)


def chord(name, color):
    @icon(name)
    def _(i):
        i.glow(64, 60, 54, light(color, 0.3))
        i.shadow(34)
        gem(i, color, 64, 60, 42)
        i.add(f'<path d="M58 78 V40 L82 34 V70" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'
              f'<ellipse cx="52" cy="80" rx="8" ry="6" fill="#FFFFFF"/><ellipse cx="76" cy="72" rx="8" ry="6" fill="#FFFFFF"/>')


chord("sprout_spark_chord", "#FFD166")
chord("dewdrop_chord", "#6FE0C8")
chord("hearthstone_chord", "#FFA040")


# ---------- UPGRADES ----------
@icon("up_corral_2")
def _(i):
    i.shadow(52)
    fence(i)
    number_badge(i, 2, "#5FD68C")


@icon("up_corral_3")
def _(i):
    i.shadow(52)
    fence(i)
    number_badge(i, 3, "#5DB2FF")


@icon("up_corral_level_2")
def _(i):
    i.shadow(56)
    fence(i, "#E0B070", True)
    i.path("M100 8 L120 32 H108 V52 H92 V32 H80 Z", i.vol("#5FD68C"), 5)


@icon("up_auto_feeder")
def _(i):
    i.shadow(44)
    i.path("M24 14 H104 L80 64 H48 Z", i.vol("#5DB2FF"))
    i.path("M30 18 H98 L84 46 H44 Z", "#BDEBFF", 0, 'opacity="0.5"')
    for x, y, c in [(50, 34, "#FFB830"), (66, 30, "#C2304A"), (80, 36, "#5CF2E0"), (60, 44, "#D6FF6B")]:
        i.circle(x, y, 7, c, 3)
    i.path("M54 64 H74 V76 H54 Z", i.vol("#7E8FA8"), 5)
    i.path("M22 88 C22 80 106 80 106 88 V104 C106 112 22 112 22 104 Z", i.vol("#C98A55"))
    for x, c in [(48, "#FFB830"), (64, "#5CF2E0"), (80, "#C2304A")]:
        i.circle(x, 86, 7, c, 3)


@icon("up_high_walls")
def _(i):
    i.shadow(52)
    i.path("M12 112 V40 H26 V28 H42 V40 H56 V28 H72 V40 H86 V28 H102 V40 H116 V112 Z", i.vol("#A8A0B8"))
    for y in (56, 76, 96):
        off = 0 if y % 40 == 16 else 14
        i.line(f"M12 {y} H116", dark("#A8A0B8", 0.3), 3, 0.7)
        for x in range(26 + off, 116, 28):
            i.line(f"M{x} {y} V{y + 20 if y < 96 else 112}", dark("#A8A0B8", 0.3), 3, 0.7)
    i.shine(30, 48, 9, 4, -10, 0.6)


@icon("up_stamina_plus")
def _(i):
    i.shadow(40)
    i.path("M30 26 H62 V70 C80 72 100 78 104 94 V106 H24 V94 C24 80 28 50 30 26 Z", i.vol("#FF86BD"))
    i.path("M22 104 H106 V114 H22 Z", i.vol("#FFF6E5"), 5)
    i.path("M64 30 C76 18 96 16 108 22 C98 28 86 34 74 36 C86 38 98 42 104 50 C90 52 76 48 64 44 Z", i.vol("#FFFFFF"), 5)
    i.path("M44 52 L58 52 L50 66 L62 66 L40 92 L46 72 L36 72 Z", "#FFE14D", 4)


@icon("up_puffer_pack")
def _(i):
    i.shadow(40)
    for x, y, r in [(30, 22, 12), (48, 14, 14), (70, 18, 12)]:
        i.circle(x, y, r, "#FFFFFF", 4)
    i.path("M30 40 C30 30 40 26 64 26 C88 26 98 30 98 40 V100 C98 108 90 114 80 114 H48 C38 114 30 108 30 100 Z", i.vol("#7FCB5A"))
    i.path("M40 66 H88 V96 C88 102 84 106 78 106 H50 C44 106 40 102 40 96 Z", i.vol("#5DB84A"), 5)
    i.path("M58 76 H70 V88 H58 Z", i.vol("#FFC93C"), 4)
    i.line("M40 40 V58 M88 40 V58", dark("#7FCB5A", 0.3), 4, 0.7)
    i.shine(42, 38, 8, 4, -10)


@icon("up_seeker_lens")
def _(i):
    i.shadow(40)
    i.path("M78 76 L110 108 C114 112 110 118 104 116 L72 84 Z", i.vol("#C98A55"), 5)
    i.circle(54, 52, 38, i.vol("#F2A922"))
    i.circle(54, 52, 28, i.radial("#FFFFFF", "#8FD3FF", 0.36, 0.3, 0.9), 5)
    i.shine(44, 42, 10, 5, -35)
    i.sparkle(54, 52, 9, "#FFE27A")


@icon("up_thistle_guard")
def _(i):
    i.shadow(40)
    i.path("M64 10 C80 20 98 22 110 22 C110 64 98 96 64 116 C30 96 18 64 18 22 C30 22 48 20 64 10 Z", i.vol("#9CCB5A"))
    i.path("M64 24 C76 32 88 34 96 34 C96 64 86 88 64 102 C42 88 32 64 32 34 C40 34 52 32 64 24 Z", i.vol("#7FB045"), 4)
    i.path("M52 56 L46 34 L58 48 L64 28 L70 48 L82 34 L76 56 Z", i.vol("#B48CFF"), 4)
    i.path("M52 56 H76 C78 70 72 80 64 84 C56 80 50 70 52 56 Z", i.vol("#6FCB5A"), 4)
    i.shine(34, 32, 8, 4, -30, 0.7)


@icon("up_kiln_nozzle")
def _(i):
    i.glow(96, 56, 34, "#FF8A3D")
    i.shadow(46)
    i.path("M10 50 H40 V82 H10 Z", i.vol("#5A4A66"), 5)
    i.path("M40 46 L86 56 V76 L40 86 Z", i.vol("#9C98B8"), 5)
    i.path("M86 52 H96 V80 H86 Z", i.vol("#F2A922"), 5)
    i.path("M96 58 C110 48 118 40 120 30 C126 50 124 70 112 80 C106 84 98 80 96 74 Z", i.grad("#FFF4A8", "#FF4A2A", "#FF9A3D"), 5)
    i.path("M100 64 C108 58 112 52 114 46 C118 58 116 68 110 72 Z", "#FFF8D0", 0)
    i.line("M46 56 L80 62", "#FFFFFF", 3, 0.7)


@icon("up_gate_gloomwood")
def _(i):
    arch_gate(i, "#6A5A8E", "#A98BFF", "M64 50 C56 58 56 70 64 76 C72 70 72 58 64 50 Z M64 76 V96")


@icon("up_gate_ember")
def _(i):
    arch_gate(i, "#6A3A26", "#FF7A2E", "M64 48 C72 58 74 66 70 74 C68 80 60 80 58 74 C56 68 60 62 64 48 Z M56 96 H72")


# ---------- PROMPT 05: Frostveil и новые виды ----------
@icon("snowroot")
def _(i):
    i.shadow(30)
    for d, c in [("M64 40 C50 22 40 14 30 16 C40 26 50 36 60 44 Z", "#4F9E8A"), ("M64 40 C64 20 70 8 78 6 C78 20 72 32 66 44 Z", "#6FC4A8"), ("M64 40 C80 22 92 18 100 22 C90 32 78 40 68 46 Z", "#3E8A76")]:
        i.path(d, i.vol(c), 5)
    i.path("M64 38 C88 38 104 58 104 78 C104 96 84 106 70 116 C66 118 62 118 58 116 C44 106 24 96 24 78 C24 58 40 38 64 38 Z", i.vol("#DCE8F7"))
    i.path("M30 66 C40 52 56 46 64 46 C78 46 92 54 98 66 C84 60 44 60 30 66 Z", "#B7A3E8", 0, 'opacity="0.55"')
    i.line("M40 84 C54 90 74 90 88 84", dark("#DCE8F7", 0.25), 3, 0.6)
    i.shine(44, 60, 10, 6, -35)
    i.sparkle(94, 92, 6)


@icon("frostberry")
def _(i):
    i.shadow(40)
    for (x, y, r) in [(44, 80, 24), (84, 80, 24), (64, 56, 24)]:
        i.circle(x, y, r, i.radial("#E6F6FF", "#3F8FE8", 0.35, 0.3, 0.85))
        i.shine(x - 8, y - 9, 6, 4, -30)
    i.path("M64 32 C60 20 52 14 44 14 C48 24 56 30 64 34 Z", i.vol("#CFEFFF"), 4)
    i.path("M64 32 C70 20 80 16 88 18 C84 26 76 32 66 34 Z", i.vol("#A8DDF5"), 4)
    i.sparkle(100, 46, 7)
    i.sparkle(26, 58, 5)


@icon("snow_puff")
def _(i):
    i.shadow(40)
    for (x, y, r) in [(40, 82, 24), (88, 82, 24), (64, 62, 30), (64, 90, 24)]:
        i.circle(x, y, r, i.radial("#FFFFFF", "#C9DCF2", 0.4, 0.3, 0.9))
    i.shine(52, 48, 10, 5, -30)
    i.sparkle(98, 46, 7, "#BFE3FF")


@icon("pine_resin")
def _(i):
    i.shadow(30)
    drop(i, "#E0A646", top=16, bottom=112, w=34)
    i.path("M56 66 L64 52 L72 66 L68 66 L76 80 L52 80 L60 66 Z", "#4F7A3A", 0, 'opacity="0.55"')


@icon("frost_shard")
def _(i):
    i.shadow(36)
    crystal(i, "#8FE3FF", 46, 112, 16, 70, -12)
    crystal(i, "#BDEBFF", 82, 112, 14, 56, 14)
    crystal(i, "#6FCFF5", 64, 112, 20, 96, 0)
    i.sparkle(100, 30, 7)


@icon("spring_salt")
def _(i):
    pile(i, "#FFD9C7", [(46, 86, 3), (70, 80, 3), (88, 92, 2.5), (60, 96, 2.5)])
    for x, y in [(40, 36), (60, 24), (80, 34)]:
        i.add(f'<path d="M{x} {y + 16} C{x - 6} {y + 10} {x + 6} {y + 4} {x} {y}" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" opacity="0.9"/>')


@icon("aurora_silk")
def _(i):
    i.glow(64, 64, 52, "#7DFFC4")
    i.shadow(40)
    i.path("M18 96 C30 60 44 92 58 58 C70 30 86 70 110 34 L114 52 C92 86 76 50 64 78 C50 108 36 80 24 110 Z", i.grad("#7DFFC4", "#B48CFF", "#9AF7FF", True))
    i.line("M28 98 C38 74 48 96 60 66", "#FFFFFF", 3, 0.7)
    i.sparkle(100, 92, 7)
    i.sparkle(30, 40, 6)


@icon("yeti_tuft")
def _(i):
    i.shadow(38)
    i.path("M30 110 C22 84 28 54 44 38 C40 56 46 64 52 70 C50 48 56 28 70 16 C68 40 74 54 82 62 C84 48 92 40 102 36 C96 56 106 84 96 110 Z", i.vol("#D9E4F2"))
    for d in ["M46 104 C42 88 44 76 50 70", "M64 104 C62 84 64 64 70 50", "M84 104 C84 90 86 76 92 66"]:
        i.line(d, dark("#D9E4F2", 0.2), 3, 0.6)
    i.shine(48, 52, 7, 12, 20)


@icon("polar_star")
def _(i):
    i.glow(64, 64, 54, "#BFE8FF")
    pts = []
    import math as _m
    for k in range(10):
        a = -_m.pi / 2 + k * _m.pi / 5
        r = 46 if k % 2 == 0 else 20
        pts.append(f"{64 + r * _m.cos(a):.1f} {66 + r * _m.sin(a):.1f}")
    i.add(f'<polygon points="{" ".join(pts)}" fill="{i.grad("#FFFFFF", "#7FC8F5", "#CFEFFF")}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    i.shine(54, 50, 8, 5, -30)
    i.sparkle(104, 26, 7)


@icon("clover_leaf")
def _(i):
    i.shadow(30)
    i.path("M64 70 C66 90 74 104 86 114", "none", 6)
    for rot in (0, 90, 180, 270):
        i.add(f'<g transform="rotate({rot + 45} 64 62)">')
        i.path("M64 62 C52 50 50 30 62 26 C66 24 64 30 64 30 C64 30 62 24 66 26 C78 30 76 50 64 62 Z", i.vol("#3FBF5A"), 5)
        i.add("</g>")
    i.circle(64, 62, 6, "#2E9E48", 3)
    i.shine(46, 40, 7, 4, -40)


@icon("wick_wax")
def _(i):
    i.glow(64, 30, 30, "#FFC24A")
    i.shadow(34)
    i.path("M36 52 H92 V108 C92 114 36 114 36 108 Z", i.vol("#FFE7A8"))
    i.path("M36 52 C36 46 92 46 92 52 C92 58 82 60 82 70 C82 76 76 76 76 70 C76 62 56 60 52 66 C50 72 44 72 44 64 C44 58 36 58 36 52 Z", i.vol("#FFF4D6"), 5)
    i.line("M64 50 V38", INK, 4)
    i.path("M64 12 C72 22 74 30 70 36 C68 40 60 40 58 36 C54 30 56 22 64 12 Z", i.grad("#FFF4A8", "#FF8A3D", "#FFC24A"), 4)
    i.shine(46, 70, 5, 12, 10, 0.7)


@icon("geyser_pearl")
def _(i):
    i.shadow(36)
    shell(i, "#8C7A6A", 92)
    i.circle(64, 70, 26, i.radial("#FFFFFF", "#8FD8F0", 0.35, 0.3, 0.9))
    i.shine(56, 60, 8, 5, -30)
    for x, y in [(44, 30), (64, 20), (84, 30)]:
        i.add(f'<path d="M{x} {y + 18} C{x - 6} {y + 12} {x + 6} {y + 6} {x} {y}" fill="none" stroke="#DFF6FF" stroke-width="5" stroke-linecap="round"/>')


@icon("up_gate_frostveil")
def _(i):
    arch_gate(i, "#7A8FA8", "#8FE3FF", "M64 50 V90 M47 60 L81 80 M81 60 L47 80")


# Order in the atlas (row-major, 8 per row). Must match client/UI/ItemArt.luau.
ATLAS = [
    # currency / misc (existing Figma icons)
    "spark", "vigor", "chest", "capsule", "relic",
    # food
    "rootbulb", "crunchcap", "sunberry", "glowmite", "cinder_plum", "ashmoth",
    # resources
    "moss_dew", "fizz_crystal", "tide_pearl", "thorn_shard", "lumen_drop", "dusk_pollen", "spore_glow", "ink_pearl",
    "moth_silk", "hollow_feather", "veil_essence", "star_geode", "cinder_flake", "ash_dust", "magma_drop", "scorch_plume",
    "pyre_core", "sun_shard", "ember_opal", "magma_pebble", "sprout_seed", "petal_dust", "river_stone", "spore_cap",
    "honey_drop", "buzz_nectar", "seed_fluff", "lily_gem", "gnash_fang",
    # chord gems
    "sprout_spark_chord", "dewdrop_chord", "hearthstone_chord",
    # materials (existing Figma icons)
    "glimmer_ore", "ancient_gear", "thistle_heart", "mire_pearl", "slag_core", "matriarch_glass", "kiln_ember",
    # upgrades
    "up_corral_2", "up_corral_3", "up_corral_level_2", "up_auto_feeder", "up_high_walls", "up_stamina_plus",
    "up_puffer_pack", "up_seeker_lens", "up_thistle_guard", "up_kiln_nozzle", "up_gate_gloomwood", "up_gate_ember",
]


# PROMPT 05: второй атлас 512x512 (4x4 по 128 px) — первый заполнен (62 из 64).
ATLAS2 = [
    "snowroot", "frostberry", "snow_puff", "pine_resin", "frost_shard", "spring_salt", "aurora_silk", "yeti_tuft",
    "polar_star", "clover_leaf", "wick_wax", "geyser_pearl", "up_gate_frostveil",
]


# ---------- PROMPT 09: Everwinter, backpacks, collector (ATLAS3) ----------
def star_path(cx, cy, r, inner=0.45, points=5, turn=0.0):
    import math as _m
    pts = []
    for k in range(points * 2):
        a = -_m.pi / 2 + turn + k * _m.pi / points
        q = r if k % 2 == 0 else r * inner
        pts.append(f"{cx + q * _m.cos(a):.1f} {cy + q * _m.sin(a):.1f}")
    return "M" + " L".join(pts) + " Z"


@icon("hush_flake")
def _(i):
    i.glow(64, 62, 50, "#BFE6FF")
    i.shadow(30)
    for rot in range(0, 360, 60):
        i.add(f'<g transform="rotate({rot} 64 60)">')
        i.line("M64 60 V16", INK, 15)
        i.line("M64 34 L50 22 M64 34 L78 22", INK, 12)
        i.add("</g>")
    for rot in range(0, 360, 60):
        i.add(f'<g transform="rotate({rot} 64 60)">')
        i.line("M64 60 V16", "#E8F7FF", 7)
        i.line("M64 34 L50 22 M64 34 L78 22", "#A9DBFF", 5)
        i.add("</g>")
    i.circle(64, 60, 11, i.vol("#8FC8FF"), 5)
    i.shine(60, 56, 4, 2.5)


@icon("warm_yarn")
def _(i):
    i.shadow(42)
    i.circle(60, 66, 42, i.vol("#FF7A6B"))
    for d in ["M24 52 C46 36 78 40 98 60", "M20 70 C44 52 80 58 100 78", "M28 90 C50 72 78 78 90 94"]:
        i.line(d, "#FFB3A8", 5, 0.9)
    for d in ["M44 28 C34 52 38 84 54 106", "M72 26 C86 48 86 82 74 106"]:
        i.line(d, dark("#FF7A6B", 0.25), 4, 0.7)
    i.line("M96 92 C112 96 118 108 106 116", INK, 13)
    i.line("M96 92 C112 96 118 108 106 116", "#FF7A6B", 6)
    i.shine(42, 46, 10, 6)


@icon("globe_glass")
def _(i):
    i.glow(64, 54, 50, "#9BE8FF")
    i.shadow(38)
    i.path("M34 96 H94 L102 114 H26 Z", i.vol("#B9784E"))
    i.circle(64, 56, 42, i.radial("#FFFFFF", "#8FDCF8", 0.35, 0.3, 0.8))
    i.path("M26 72 C42 62 56 70 70 64 C84 58 96 66 103 72 C98 88 82 98 64 98 C46 98 31 88 26 72 Z", "#FFFFFF", 0)
    i.path("M66 34 L80 66 H52 Z", i.vol("#3FA07A"), 4)
    for x, y in [(40, 40), (90, 44), (46, 58), (88, 62), (62, 24)]:
        i.dot(x, y, 3)
    i.shine(42, 34, 10, 6)


@icon("night_ribbon")
def _(i):
    i.glow(64, 64, 54, "#8C7BFF")
    i.shadow(38)
    i.path("M16 40 C36 14 54 62 74 34 C88 16 104 22 114 34 L108 60 C94 44 86 48 76 62 C58 88 38 42 24 70 Z", i.grad("#7DFFC4", "#8C7BFF", "#7FB8FF", True))
    i.path("M24 78 C42 52 58 98 78 72 C90 58 102 62 112 72 L104 98 C94 86 86 88 78 100 C62 120 44 84 32 106 Z", i.grad("#B48CFF", "#5A4BD0", "#8C7BFF", True))
    i.line("M30 48 C46 34 56 66 74 46", "#FFFFFF", 4, 0.8)
    i.sparkle(100, 20, 8, "#FFF3C2")
    i.sparkle(22, 24, 6, "#FFF3C2")


@icon("velvet_tine")
def _(i):
    i.glow(64, 60, 50, "#8FF3E6")
    i.shadow(26)
    d = "M62 114 C58 86 60 70 64 58 C52 56 38 48 34 26 C46 40 56 44 66 46 C66 32 62 22 70 10 C78 24 78 36 76 50 C86 46 94 38 98 24 C104 46 92 60 76 64 C74 80 76 96 78 114 Z"
    i.path(d, i.grad("#F2FFFD", "#4FC8BC", "#A8F2E8"))
    i.line("M68 108 C66 84 68 66 71 50", "#FFFFFF", 5, 0.8)
    i.sparkle(106, 72, 7)


@icon("frozen_wish")
def _(i):
    i.glow(64, 60, 58, "#FFE9A8")
    i.shadow(34)
    i.path("M64 8 L104 34 V88 L64 114 L24 88 V34 Z", i.grad("#F4FDFF", "#8FD8F5", "#CFF3FF"), 6, 'opacity="0.95"')
    i.path(star_path(64, 62, 30), i.vol("#FFC93C"), 5)
    i.line("M36 40 L54 28", "#FFFFFF", 6, 0.95)
    i.line("M32 52 V70", "#FFFFFF", 5, 0.7)
    i.shine(56, 52, 6, 4)


chord("winter_chord", "#8FDFFF")


@icon("winter_heart")
def _(i):
    i.glow(64, 62, 56, "#8FE9FF")
    i.shadow(34)
    i.path("M64 112 L22 66 C8 46 24 18 46 22 C56 24 62 32 64 40 C66 32 72 24 82 22 C104 18 120 46 106 66 Z", i.grad("#F2FFFF", "#4FA8E8", "#A8ECFF"))
    i.line("M64 40 L52 62 L70 74 L60 100", "#FFFFFF", 5, 0.9)
    i.line("M52 62 L32 58 M70 74 L92 64", "#FFFFFF", 4, 0.7)
    i.shine(40, 40, 9, 6)
    i.sparkle(104, 22, 8)


@icon("up_auto_collector")
def _(i):
    i.shadow(46)
    i.path("M40 10 H88 L80 34 H48 Z", i.vol("#FFC93C"))
    i.path("M52 34 H76 V50 H52 Z", i.vol("#D9963C"), 5)
    i.path("M18 56 H110 V108 C110 114 18 114 18 108 Z", i.vol("#C98A55"))
    i.path("M12 48 H116 V62 H12 Z", i.vol("#8A5A33"))
    i.line("M18 80 H110", dark("#C98A55", 0.3), 4, 0.6)
    crystal(i, "#7FE3FF", 46, 106, 10, 34, -8, 4)
    crystal(i, "#FF9AD5", 66, 108, 11, 42, 3, 4)
    crystal(i, "#B8FF7D", 86, 106, 10, 32, 10, 4)


@icon("tab_backpacks")
def _(i):
    i.shadow(42)
    i.path("M44 26 C44 8 84 8 84 26", "none", 9)
    i.path("M24 48 C24 28 40 22 64 22 C88 22 104 28 104 48 V100 C104 112 24 112 24 100 Z", i.vol("#E0A35A"))
    i.path("M24 46 C24 28 40 22 64 22 C88 22 104 28 104 46 C92 58 36 58 24 46 Z", i.vol("#A8673A"))
    i.circle(64, 80, 24, "#DFF6FF")
    i.path("M44 86 C44 70 54 64 64 64 C74 64 84 70 84 86 C84 98 44 98 44 86 Z", i.vol("#7FD98A"), 4)
    i.dot(57, 82, 3.6, INK)
    i.dot(71, 82, 3.6, INK)
    i.line("M60 90 C62 93 66 93 68 90", INK, 3)
    i.shine(50, 66, 6, 4)


@icon("guide_button")
def _(i):
    i.shadow(40)
    i.path("M20 84 C20 54 40 42 64 42 C88 42 108 54 108 84 C108 112 92 114 64 114 C36 114 20 112 20 84 Z", i.vol("#FFD34D"))
    i.path("M8 46 C24 36 104 36 120 46 C112 60 16 60 8 46 Z", i.vol("#A8703C"))
    i.path("M36 42 C34 18 46 12 64 16 C82 12 94 18 92 42 Z", i.vol("#B9804A"))
    i.line("M37 38 C52 44 76 44 91 38", "#D94F45", 8)
    i.circle(64, 30, 8, "#8FE3FF", 4)
    for x in (49, 79):
        i.add(f'<ellipse cx="{x}" cy="80" rx="8" ry="11" fill="{INK}"/>')
        i.dot(x - 2, 75, 3.4)
    i.line("M57 94 C61 99 67 99 71 94", INK, 4)
    i.add('<ellipse cx="36" cy="93" rx="7" ry="4" fill="#FF8F7A" opacity="0.8"/><ellipse cx="92" cy="93" rx="7" ry="4" fill="#FF8F7A" opacity="0.8"/>')


ATLAS3 = [
    "hush_flake", "warm_yarn", "globe_glass", "night_ribbon", "velvet_tine", "frozen_wish", "winter_chord", "winter_heart",
    "up_auto_collector", "tab_backpacks", "guide_button",
]


# ---------- Touch buttons (ATLAS4, cells of 256 px): shapes are bold, they are shown at ~50 px ----------
def nozzle(i, c="#8F6BFF"):
    """Vacuum muzzle in the lower left corner, opening to the upper right."""
    i.add('<g transform="rotate(45 64 64)">')
    i.add(f'<rect x="50" y="98" width="28" height="30" rx="7" fill="{i.vol("#5B3FC4")}" stroke="{INK}" stroke-width="6"/>')
    i.add(f'<path d="M51 102 L36 72 H92 L77 102 Z" fill="{i.vol(c)}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    i.add(f'<rect x="30" y="60" width="68" height="16" rx="8" fill="{i.vol("#FFC93C")}" stroke="{INK}" stroke-width="6"/>')
    i.add('<path d="M46 80 L54 96" stroke="#FFFFFF" stroke-opacity="0.65" stroke-width="5" stroke-linecap="round"/></g>')


def blob(i, cx, cy, r, c, happy=True):
    i.add(f'<path d="M{cx - r} {cy + r * 0.45} C{cx - r} {cy - r * 1.15} {cx + r} {cy - r * 1.15} {cx + r} {cy + r * 0.45} C{cx + r} {cy + r * 0.95} {cx - r} {cy + r * 0.95} {cx - r} {cy + r * 0.45} Z" fill="{i.vol(c)}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    for s in (-1, 1):
        i.add(f'<ellipse cx="{cx + s * r * 0.36}" cy="{cy + r * 0.08}" rx="{r * 0.15}" ry="{r * 0.24}" fill="{INK}"/>')
        i.add(f'<circle cx="{cx + s * r * 0.36 - r * 0.04}" cy="{cy - r * 0.02}" r="{r * 0.07}" fill="#FFF"/>')
    i.add(f'<path d="M{cx - r * 0.16} {cy + r * 0.42} Q{cx} {cy + r * 0.64} {cx + r * 0.16} {cy + r * 0.42}" stroke="{INK}" stroke-width="4" fill="none" stroke-linecap="round"/>')
    i.add(f'<ellipse cx="{cx - r * 0.42}" cy="{cy - r * 0.42}" rx="{r * 0.2}" ry="{r * 0.11}" fill="#FFF" fill-opacity="0.75" transform="rotate(-32 {cx - r * 0.42} {cy - r * 0.42})"/>')


def outlined(i, d, color, w=9):
    i.add(f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 8}" stroke-linecap="round" stroke-linejoin="round"/>')
    i.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')


@icon("act_catch")
def _(i):
    outlined(i, "M66 40 Q44 20 72 12", "#BFF6FF", 7)
    outlined(i, "M90 64 Q112 84 118 54", "#BFF6FF", 7)
    blob(i, 88, 38, 25, "#FF8FC7")
    nozzle(i)


@icon("act_release")
def _(i):
    nozzle(i)
    blob(i, 70, 60, 22, "#7FD957")
    outlined(i, "M86 42 L112 16 M92 14 H114 V36", "#FFFFFF", 9)


@icon("act_drain")
def _(i):
    nozzle(i, "#FF6B9A")
    i.add(f'<path d="M92 8 L60 48 H80 L70 78 L110 34 H88 L102 8 Z" fill="{i.grad("#FFF3A0", "#FFB020", "#FFD93C")}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


@icon("act_sprint")
def _(i):
    for y, x in ((52, 8), (72, 2), (92, 10)):
        outlined(i, f"M{x + 4} {y} H{x + 24}", "#FFFFFF", 6)
    i.add(f'<path d="M44 34 Q60 42 70 32 Q80 54 104 62 Q120 68 120 84 V92 H40 Q34 92 35 84 Z" fill="{i.vol("#FF6262")}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    i.add(f'<path d="M34 90 H121 Q124 106 112 106 H44 Q32 106 34 90 Z" fill="{i.vol("#FFF6E5")}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    i.add('<path d="M76 56 L66 64 M86 63 L77 72" stroke="#FFF" stroke-width="6" stroke-linecap="round"/>')
    i.add(f'<path d="M52 62 Q26 60 18 30 Q34 40 42 36 Q38 26 34 16 Q62 26 64 56 Q60 64 52 62 Z" fill="{i.grad("#FFFFFF", "#CFE6FF")}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


@icon("act_dash")
def _(i):
    for d in ("M6 44 H40", "M14 66 H32", "M6 88 H40"):
        outlined(i, d, "#E8FBFF", 7)
    for x, c in ((40, "#8FE3FF"), (72, "#FFFFFF")):
        i.add(f'<path d="M{x} 26 L{x + 34} 66 L{x} 106 L{x + 14} 106 Q{x + 18} 106 {x + 21} 102 L{x + 50} 66 L{x + 21} 30 Q{x + 18} 26 {x + 14} 26 Z" fill="{i.vol(c)}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


@icon("act_throw")
def _(i):
    outlined(i, "M14 108 Q18 50 62 40", "#FFFFFF", 7)
    outlined(i, "M36 112 Q40 76 68 66", "#FFE49A", 6)
    i.circle(84, 46, 32, i.radial("#FFE9A0", "#FF8A2A"), 6)
    i.add('<path d="M66 34 Q74 22 88 22" stroke="#FFF" stroke-opacity="0.8" stroke-width="6" fill="none" stroke-linecap="round"/>')
    i.add(f'<path d="{star_path(86, 50, 15)}" fill="#FFF6D0" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>')


ATLAS4 = ["act_catch", "act_release", "act_drain", "act_sprint", "act_dash", "act_throw"]


def main():
    os.makedirs(SVG_DIR, exist_ok=True)
    for name, fn in ICONS.items():
        i = Icon()
        fn(i)
        with open(os.path.join(SVG_DIR, name + ".svg"), "w", encoding="utf-8") as f:
            f.write(i.svg())
    missing = [n for n in ATLAS if not os.path.exists(os.path.join(SVG_DIR, n + ".svg"))]
    assert not missing, missing
    assert len(ATLAS) <= 64 and len(set(ATLAS)) == len(ATLAS), len(ATLAS)
    cells = []
    for index, name in enumerate(ATLAS):
        x, y = (index % 8) * 128, (index // 8) * 128
        cells.append(f'<img src="svg/{name}.svg" style="position:absolute;left:{x + 4}px;top:{y + 4}px;width:120px;height:120px">')
    with open(os.path.join(ROOT, "atlas.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:transparent;width:1024px;height:1024px;position:relative">' + "".join(cells) + "</body></html>")
    # Preview sheet on a cream card background (for review only).
    with open(os.path.join(ROOT, "preview.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:#FFF6E5;width:1024px;height:1024px;position:relative">' + "".join(cells) + "</body></html>")
    cells2 = []
    for index, name in enumerate(ATLAS2):
        assert os.path.exists(os.path.join(SVG_DIR, name + ".svg")), name
        x, y = (index % 4) * 128, (index // 4) * 128
        cells2.append(f'<img src="svg/{name}.svg" style="position:absolute;left:{x + 4}px;top:{y + 4}px;width:120px;height:120px">')
    with open(os.path.join(ROOT, "atlas2.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:transparent;width:512px;height:512px;position:relative">' + "".join(cells2) + "</body></html>")
    with open(os.path.join(ROOT, "preview2.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:#FFF6E5;width:512px;height:512px;position:relative">' + "".join(cells2) + "</body></html>")
    cells3 = []
    for index, name in enumerate(ATLAS3):
        x, y = (index % 4) * 128, (index // 4) * 128
        cells3.append(f'<img src="svg/{name}.svg" style="position:absolute;left:{x + 4}px;top:{y + 4}px;width:120px;height:120px">')
    with open(os.path.join(ROOT, "atlas3.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:transparent;width:512px;height:512px;position:relative">' + "".join(cells3) + "</body></html>")
    cells4 = []
    for index, name in enumerate(ATLAS4):
        x, y = (index % 4) * 256, (index // 4) * 256
        cells4.append(f'<img src="svg/{name}.svg" style="position:absolute;left:{x + 8}px;top:{y + 8}px;width:240px;height:240px">')
    with open(os.path.join(ROOT, "atlas4.html"), "w", encoding="utf-8") as f:
        f.write('<html><body style="margin:0;background:transparent;width:1024px;height:512px;position:relative">' + "".join(cells4) + "</body></html>")
    print(f"{len(ICONS)} generated, atlas {len(ATLAS)} cells, atlas2 {len(ATLAS2)} cells")


if __name__ == "__main__":
    main()
