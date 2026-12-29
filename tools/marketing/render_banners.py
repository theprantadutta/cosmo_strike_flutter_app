#!/usr/bin/env python3
"""Store banners in the LCD look, drawn from the game's own sprites.

    python3 tools/marketing/render_banners.py
Outputs: docs/store/google-play-feature-graphic-1024x500.png
         play-store-screenshots/feature-graphic-1024x500.png (same picture)
         app-store-creative-assets/header-3840x1646.png
         app-store-creative-assets/search-results-3840x2560.png
"""
import shutil

from PIL import Image

import render_marketing as rm

ROOT = rm.ROOT
P = rm.PAL["handset"]
TONES = {"ink": P["ink"], "dim": P["dim"], "light": P["light"], "mist": P["light"]}


def sprite(path, dot, x, y):
    """A game sprite as separate little dots; greys become inks as in flight."""
    im = Image.open(ROOT / "assets/game" / path).convert("RGBA")
    out = []
    for j in range(im.height):
        for i in range(im.width):
            r, g, b, a = im.getpixel((i, j))
            if a < 128:
                continue
            v = (r + g + b) / 3
            c = TONES["ink"] if v > 200 else TONES["dim"] if v > 120 else TONES["light"] if v > 50 else P["glow"]
            out.append(f'<rect x="{x + i * dot:.1f}" y="{y + j * dot:.1f}" width="{dot * .9:.1f}" height="{dot * .9:.1f}" fill="{c}"/>')
    return "".join(out)


def banner(w, h, out):
    s = min(w / 1024, h / 500)
    dot = max(3, round(3.2 * s))
    big = 6.2 * s
    cy = h * .47
    left = w / 2 - 452 * s
    # The menu ship with its flame, dot by dot like on Home.
    unit = 12.6 * s
    ship = sprite("player/player_ship.png", unit, w / 2 + 34 * s, cy - 95 * s)
    shots = "".join(f'<rect x="{w / 2 + (318 + k * 46) * s:.0f}" y="{cy - 10 * s:.0f}" width="{26 * s:.0f}" height="{9 * s:.0f}" fill="{P["ink"]}"/>' for k in range(2))
    foes = "".join(sprite(f, big * .62, w / 2 + x * s, cy + y * s) for f, x, y in FOES)
    doc = f"""<!doctype html><meta charset="utf-8"><style>{rm.FONTS}
*{{margin:0;box-sizing:border-box}}body{{width:{w}px;height:{h}px;overflow:hidden;font-family:LCD;font-weight:800;color:{P['ink']};
background:radial-gradient(ellipse at 50% 46%,{P['glow']},{P['paper']} 60%,{P['edge']})}}
.grid{{position:absolute;inset:0;opacity:.16;background:repeating-linear-gradient(0deg,{P['line']} 0 1px,transparent 1px {dot}px),
repeating-linear-gradient(90deg,{P['line']} 0 1px,transparent 1px {dot}px)}}
.t{{position:absolute;left:{left:.0f}px;top:{cy - 118 * s:.0f}px;font-size:{104 * s:.0f}px;line-height:.95;letter-spacing:-.05em}}
.c{{font-size:{38 * s:.0f}px;letter-spacing:.3em;margin-top:{16 * s:.0f}px;display:flex;align-items:center;font-weight:600}}
.c i{{width:{11 * s:.0f}px;height:{28 * s:.0f}px;background:{P['ink']};margin-right:{4 * s:.0f}px}}
</style><body><div class="grid"></div>{rm.scenery(w, h, dot, P, 7)}
<svg style="position:absolute;inset:0" width="{w}" height="{h}" shape-rendering="crispEdges">{ship}{shots}{foes}</svg>
<div class="t">SPACE<br>SHOOTER<div class="c">CLASSIC<i></i><i></i><i></i></div></div>"""
    rm.shoot(doc, w, h, out)
    print(out.relative_to(ROOT))


FOES = [("enemies/enemy_dart.png", 402, -120), ("enemies/enemy_dart.png", 408, 58)]


def main():
    global FOES
    have = sorted(p.name for p in (ROOT / "assets/game/enemies").glob("*.png"))
    FOES = [(f, x, y) for f, x, y in FOES if f.split("/")[1] in have] or [
        (f"enemies/{have[0]}", 402, -120), (f"enemies/{have[0]}", 408, 58)]
    play = ROOT / "docs/store/google-play-feature-graphic-1024x500.png"
    banner(1024, 500, play)
    shutil.copy(play, ROOT / "play-store-screenshots/feature-graphic-1024x500.png")
    banner(3840, 1646, ROOT / "app-store-creative-assets/header-3840x1646.png")
    banner(3840, 2560, ROOT / "app-store-creative-assets/search-results-3840x2560.png")


if __name__ == "__main__":
    main()
