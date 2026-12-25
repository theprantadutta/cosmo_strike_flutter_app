"""Prism Noir pack art: dark hulls, one glowing gradient outline.

Everything is drawn 3x too big and scaled down. Sizes match the built-in art:
ground 1024x192 (tall 1024x384, tiles sideways), boss 512x384 facing LEFT,
ground obstacle 160x224.
"""
import io
import math
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 3
CYAN, VIOLET, PINK, GOLD, MINT, ICE = (
    "#7CF5FF", "#A78BFA", "#FF8AD8", "#FFD58A", "#9BFFC8", "#DDFBFF")


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def grad(size, stops, vertical=False, wrap=False):
    w, h = size
    stops = [rgb(s) for s in stops]
    if wrap:
        stops = stops + [stops[0]]
    n = h if vertical else w
    t = np.linspace(0, len(stops) - 1, n)
    xs = np.arange(len(stops))
    line = np.stack([np.interp(t, xs, [s[c] for s in stops]) for c in range(3)], 1)
    a = np.broadcast_to(line[:, None] if vertical else line[None, :], (h, w, 3))
    return Image.fromarray(a.astype("uint8"), "RGB")


class Art:
    def __init__(self, w, h, stops, wrap=False):
        self.w, self.h, self.wrap = w, h, wrap
        self.size = (w * S, h * S)
        self.img = Image.new("RGBA", self.size, (0, 0, 0, 0))
        self.line = grad(self.size, stops, wrap=wrap)
        self.body = grad(self.size, ["#1D1D26", "#0B0B10"], vertical=True)

    def _mask(self, draw):
        m = Image.new("L", self.size, 0)
        draw(ImageDraw.Draw(m))
        return m

    def _lay(self, mask, src, alpha=1.0):
        if alpha < 1:
            mask = mask.point(lambda v: int(v * alpha))
        layer = src.convert("RGBA")
        layer.putalpha(mask)
        self.img.alpha_composite(layer)

    def _blur(self, mask, r):
        if not self.wrap:
            return mask.filter(ImageFilter.GaussianBlur(r * S))
        w, h = mask.size
        wide = Image.new("L", (w * 3, h))
        for i in range(3):
            wide.paste(mask, (i * w, 0))
        return wide.filter(ImageFilter.GaussianBlur(r * S)).crop((w, 0, w * 2, h))

    def fill(self, pts, color=None, alpha=1.0):
        m = self._mask(lambda d: d.polygon([(x * S, y * S) for x, y in pts], fill=255))
        self._lay(m, Image.new("RGB", self.size, rgb(color)) if color else self.body, alpha)

    def stroke(self, pts, width, closed=False, glow=0.55, alpha=1.0, color=None):
        p = [(x * S, y * S) for x, y in pts]
        if closed:
            p.append(p[0])

        def draw(d):
            r = width * S / 2
            d.line(p, fill=255, width=int(width * S), joint="curve")
            for x, y in p:
                d.ellipse((x - r, y - r, x + r, y + r), fill=255)
        m = self._mask(draw)
        src = Image.new("RGB", self.size, rgb(color)) if color else self.line
        if glow:
            self._lay(self._blur(m, 7), src, glow)
        self._lay(m, src, alpha)

    def shape(self, pts, width=8, glow=0.55):
        self.fill(pts)
        self.stroke(pts, width, closed=True, glow=glow)

    def detail(self, pts, width=2.5, alpha=0.16):
        self.stroke(pts, width, glow=0, alpha=alpha, color="#FFFFFF")

    def dot(self, x, y, r, color, glow=0.8):
        m = self._mask(lambda d: d.ellipse(
            ((x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S), fill=255))
        src = Image.new("RGB", self.size, rgb(color))
        if glow:
            self._lay(self._blur(m, r * 0.9), src, glow)
        self._lay(m, src)

    def core(self, x, y, r):
        """The glowing eye every boss has."""
        self.stroke(circle(x, y, r * 1.32), 2.5, closed=True, glow=0,
                    alpha=0.3, color="#FFFFFF")
        self.dot(x, y, r, VIOLET, glow=0.9)
        for k, c in ((0.84, "#C98BF0"), (0.66, "#EE8ADF"), (0.46, "#FFA6E2"),
                     (0.24, "#FFE6F6")):
            self.dot(x - r * 0.1, y - r * 0.12, r * k, c, glow=0.35)

    def png(self):
        out = self.img.resize((self.w, self.h), Image.LANCZOS)
        buf = io.BytesIO()
        out.save(buf, "PNG", optimize=True)
        return buf.getvalue()


def circle(x, y, r, n=72, a0=0, a1=360):
    return [(x + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r,
             y + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r)
            for i in range(n + 1)]


def curve(p0, p1, p2, n=20):
    return [((1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1])
            for t in (i / n for i in range(n + 1))]


def mirror(pts, axis):
    return [(x, 2 * axis - y) for x, y in pts]


# ---- ground -----------------------------------------------------------------

def ground(kind, seed, tall=False):
    w, h = 1024, 384 if tall else 192
    rng = random.Random(seed * 10 + tall)
    lo, hi = h * 0.36, h * 0.09  # the surface moves between these
    colours = {"ice": [CYAN, ICE, CYAN, VIOLET], "lava": [GOLD, PINK, GOLD, "#FF9A6A"],
               "cloud": [VIOLET, CYAN, VIOLET, PINK], "void": [PINK, VIOLET, CYAN, VIOLET]}
    a = Art(w, h, colours[kind], wrap=True)
    pts = []
    if kind == "ice":
        x, up = 0, False
        while x < w - 60:
            top = rng.uniform(hi, hi + (lo - hi) * 0.45) if up else rng.uniform(lo - 8, lo)
            run = rng.uniform(46, 96) if up else rng.uniform(28, 60)
            pts += [(x + rng.uniform(4, 12), top + rng.uniform(0, 5)), (x + run, top)]
            x += run + rng.uniform(6, 14)
            up = not up
    elif kind == "lava":
        waves = [128, 160, 112, 144, 176, 128, 176]
        x = 0
        for run in waves:
            crest = rng.uniform(hi, hi + (lo - hi) * 0.5)
            pts += curve((x, lo), (x + run * 0.55, lo), (x + run * 0.72, crest), 14)
            pts += curve((x + run * 0.72, crest), (x + run * 0.74, lo * 0.94), (x + run, lo), 10)[1:]
            x += run
    elif kind == "cloud":
        puffs, x = [], 0
        while x < w:
            r = rng.uniform(34, 70) * (1.5 if tall else 1)
            puffs.append((x, min(r, (lo - hi) * 1.25)))
            x += r * 0.95
        for px in range(0, w, 3):
            best = lo + 6
            for cx, r in puffs:
                for off in (-w, 0, w):
                    d = abs(px - cx - off)
                    if d < r:
                        best = min(best, lo + 10 - math.sqrt(r * r - d * d) * 0.72)
            pts.append((px, max(best, hi)))
    else:
        x = 0
        while x < w - 40:
            top = rng.choice([hi, hi + (lo - hi) * 0.4, hi + (lo - hi) * 0.7, lo])
            run = rng.uniform(34, 92)
            pts += [(x + 3, top), (min(x + run, w - 4), top)]
            x += run
    first = pts[0][1]
    line = [(-30, first)] + pts + [(w, first), (w + 30, first)]
    a.fill(line + [(w + 30, h + 30), (-30, h + 30)])

    def surface(px):
        for (x0, y0), (x1, y1) in zip(line, line[1:]):
            if x0 <= px <= x1:
                return y0 if x1 == x0 else y0 + (y1 - y0) * (px - x0) / (x1 - x0)
        return lo
    for _ in range(26 if tall else 16):
        px = rng.uniform(30, w - 90)
        y0 = max(surface(px), surface(px + 40), lo) + rng.uniform(16, h * 0.4)
        if kind == "ice":
            a.detail([(px, y0), (px + rng.uniform(10, 40), y0 + rng.uniform(18, 50))], 2, 0.1)
        elif kind == "lava":
            a.detail(curve((px, y0), (px + 26, y0 - 12), (px + 56, y0)), 2, 0.09)
            if rng.random() < 0.5:
                a.dot(px, y0 + 8, rng.uniform(2, 4.5), rng.choice([GOLD, "#FF9A6A"]), 0.5)
        elif kind == "cloud":
            a.detail(circle(px, y0 + 20, rng.uniform(16, 34), 20, 200, 340), 2, 0.08)
        else:
            s = rng.uniform(16, 40)
            a.detail([(px, y0), (px + s, y0), (px + s, y0 + s * 0.6), (px, y0 + s * 0.6), (px, y0)], 2, 0.09)
            if rng.random() < 0.45:
                a.dot(px + 6, y0 + 6, 2.4, rng.choice([PINK, CYAN, VIOLET]), 0.5)
    a.stroke(line, 5 if not tall else 7)
    return a.png()


# ---- things standing on the ground --------------------------------------------

def obstacle(kind):
    a = Art(160, 224, {"ice": [CYAN, ICE, VIOLET], "lava": [GOLD, PINK],
                       "cloud": [VIOLET, CYAN], "void": [PINK, VIOLET, CYAN]}[kind])
    if kind == "ice":
        a.shape([(26, 214), (14, 130), (34, 96), (52, 140), (56, 214)], 6)
        a.shape([(104, 214), (112, 118), (132, 78), (146, 126), (138, 214)], 6)
        a.shape([(48, 214), (46, 70), (80, 14), (112, 74), (110, 214)], 6)
        a.detail([(80, 18), (74, 90), (82, 208)], 2, 0.2)
    elif kind == "lava":
        a.shape([(12, 214), (44, 118), (56, 70), (104, 70), (118, 120), (148, 214)], 6)
        a.fill([(60, 74), (100, 74), (92, 90), (68, 90)], GOLD, 0.9)
        for y, x in ((52, 72), (30, 88), (14, 78)):
            a.dot(x, y, 7 - (52 - y) * 0.08, GOLD if y > 20 else "#FF9A6A")
        a.detail([(80, 100), (70, 140), (86, 172), (76, 208)], 3, 0.2)
    elif kind == "cloud":
        a.shape([(56, 214), (68, 60), (92, 60), (104, 214)], 6)
        for y in (92, 128, 164):
            a.stroke([(46, y), (114, y)], 5, glow=0.4)
        a.dot(80, 34, 19, CYAN)
        a.dot(76, 30, 9, "#FFFFFF", 0.3)
    else:
        a.shape([(40, 214), (50, 62), (80, 12), (110, 62), (120, 214)], 6)
        a.dot(80, 92, 11, PINK)
        for y in (126, 150, 174):
            a.detail([(62, y), (98, y)], 3, 0.22)
    return a.png()


# ---- bosses (facing left) ------------------------------------------------------

def boss(kind):
    if kind == "warden":  # an ice fortress with a lance
        a = Art(512, 384, [ICE, CYAN, VIOLET, PINK])
        for pts in ([(300, 92), (332, 18), (366, 100)], [(380, 118), (436, 54), (440, 146)]):
            a.shape(pts, 7)
            a.shape(mirror(pts, 192), 7)
        a.shape([(18, 192), (150, 162), (150, 222)], 7)
        a.shape([(118, 192), (178, 96), (300, 70), (418, 112), (470, 192),
                 (418, 272), (300, 314), (178, 288)], 9)
        a.detail([(178, 96), (236, 192), (178, 288)])
        a.detail([(300, 70), (330, 192), (300, 314)])
        a.detail([(418, 112), (392, 192), (418, 272)])
        a.core(238, 192, 42)
        for y in (138, 246):
            a.dot(356, y, 6, CYAN)
    elif kind == "suneater":  # a burning ring around a core, jaws open
        a = Art(512, 384, [GOLD, "#FF9A6A", PINK, VIOLET])
        cx, cy = 280, 192
        for i in range(12):
            ang = i * 30 + 15
            if 150 < ang < 210:
                continue
            c, s = math.cos(math.radians(ang)), math.sin(math.radians(ang))
            reach = 178 if i % 2 else 158
            a.shape([(cx + c * 128 - s * 20, cy + s * 128 + c * 20),
                     (cx + c * reach, cy + s * reach),
                     (cx + c * 128 + s * 20, cy + s * 128 - c * 20)], 6)
        a.shape(circle(cx, cy, 136, a0=-154, a1=154) + circle(cx, cy, 78, a0=154, a1=-154), 9)
        for pts in ([(170, 118), (52, 132), (128, 168), (206, 158)],):
            a.shape(pts, 8)
            a.shape(mirror(pts, cy), 8)
        a.detail(circle(cx, cy, 108, a0=-140, a1=140), 3, 0.14)
        a.core(cx, cy, 44)
        for ang in (-90, -45, 0, 45, 90):
            a.dot(cx + 107 * math.cos(math.radians(ang)), cy + 107 * math.sin(math.radians(ang)), 5, GOLD)
    elif kind == "stormray":  # a manta with a whip tail
        a = Art(512, 384, [CYAN, VIOLET, PINK, GOLD])
        tail = curve((392, 192), (440, 150), (462, 206)) + curve((462, 206), (476, 248), (498, 214))
        a.stroke(tail, 13)
        a.stroke(tail, 6, glow=0, color="#17171F")
        wing = (curve((92, 178), (170, 96), (286, 22)) + curve((286, 22), (300, 90), (398, 170)))
        a.shape(wing + list(reversed(mirror(wing, 192))), 9)
        a.shape([(28, 160), (96, 168), (112, 192), (96, 216), (28, 224), (62, 192)], 7)
        for k in (0.35, 0.6, 0.82):
            rib = curve((140 + 60 * k, 180), (200 + 70 * k, 130), (268 + 30 * k, 60 + 40 * k))
            a.detail(rib)
            a.detail(mirror(rib, 192))
        a.core(196, 192, 38)
        for x, y in ((268, 128), (306, 104), (330, 146)):
            a.dot(x, y, 5, CYAN)
            a.dot(x, 384 - y, 5, CYAN)
    else:  # emperor: a horned mask behind orbiting blades
        a = Art(512, 384, [PINK, VIOLET, CYAN, MINT])
        horn = (curve((250, 104), (240, 30), (142, 14)) + curve((142, 14), (270, 6), (334, 92)))
        a.shape(horn, 8)
        a.shape(mirror(horn, 192), 8)
        blade = [(18, 104), (110, 116), (132, 136), (60, 136)]
        a.shape(blade, 6)
        a.shape(mirror(blade, 192), 6)
        a.shape([(66, 192), (152, 150), (214, 88), (344, 80), (430, 130), (486, 192),
                 (430, 254), (344, 304), (214, 296), (152, 234)], 9)
        a.detail([(214, 88), (262, 192), (214, 296)])
        a.detail([(344, 80), (372, 192), (344, 304)])
        a.fill([(108, 184), (190, 172), (190, 212), (108, 200)], "#050508")
        a.core(254, 192, 44)
        a.core(346, 134, 17)
        a.core(346, 250, 17)
        for x in (398, 420):
            a.dot(x, 192, 5, MINT)
    return a.png()
