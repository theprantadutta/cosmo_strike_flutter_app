"""RETIRED (Dec 2026): old Cosmo Strike look, does not run with the new
render_marketing.py. Kept for reference only.

Render candidate app icons (1024 px masters + a small-size preview sheet).

The current icon (a small rocket on near-black) disappears at search-result
size; these concepts are brighter and show the game: the player's ship,
lasers and a bullet curtain. All art is drawn here as SVG.

  python tools/marketing/render_icon_options.py
  -> marketing/icon-options/{a,b,c}.png + preview.png
"""
from pathlib import Path
import subprocess, tempfile

import render_marketing as rm

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "marketing" / "icon-options"

# Player ship (nose to the right, swept delta wings), 100x100 box.
SHIP = ("M97 50 L56 42 L33 10 L21 12 L31 42 L9 45 L4 50 L9 55 L31 58 "
        "L21 88 L33 90 L56 58 Z")

DEFS = """
<linearGradient id="prism" x1="0" y1="1" x2="1" y2="0">
  <stop offset="0" stop-color="#7CF5FF"/><stop offset=".38" stop-color="#A78BFA"/>
  <stop offset=".7" stop-color="#FF8AD8"/><stop offset="1" stop-color="#FFD58A"/>
</linearGradient>
<linearGradient id="hull" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#D9D2FF"/>
</linearGradient>
<linearGradient id="flame" x1="1" y1="0" x2="0" y2="0">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset=".25" stop-color="#7CF5FF"/>
  <stop offset="1" stop-color="#7CF5FF" stop-opacity="0"/>
</linearGradient>
<radialGradient id="orb">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset=".45" stop-color="#FF8AD8"/>
  <stop offset="1" stop-color="#FF4FB8"/>
</radialGradient>
<radialGradient id="orbGold">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset=".45" stop-color="#FFD58A"/>
  <stop offset="1" stop-color="#FFB347"/>
</radialGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="14" result="b"/>
  <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
</filter>
"""


def ship(x, y, scale, angle, hull="url(#hull)", edge="url(#prism)"):
    """Ship centred at (x, y), `scale` px per unit/100, rotated `angle` deg."""
    s = scale / 100
    return f"""
<g transform="translate({x} {y}) rotate({angle}) scale({s}) translate(-50 -50)">
  <path d="M8 50 L-70 38 L-70 62 Z" fill="url(#flame)" opacity=".95"/>
  <path d="{SHIP}" fill="{hull}" stroke="{edge}" stroke-width="4" stroke-linejoin="round"/>
  <path d="M56 42 L33 10 L39 42 Z M56 58 L33 90 L39 58 Z" fill="#A78BFA" opacity=".55"/>
  <ellipse cx="66" cy="50" rx="13" ry="4.6" fill="#16131F"/>
  <ellipse cx="69" cy="48.6" rx="5" ry="1.4" fill="#7CF5FF" opacity=".9"/>
</g>"""


def laser(x1, y1, x2, y2, w=16):
    return (f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#7CF5FF" '
            f'stroke-width="{w}" stroke-linecap="round" filter="url(#glow)"/>'
            f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#FFFFFF" '
            f'stroke-width="{w*.45}" stroke-linecap="round"/>')


def orb(x, y, r, fill="url(#orb)"):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" filter="url(#glow)"/>'


def stars(seed, n=40):
    import random
    r = random.Random(seed)
    return "".join(
        f'<circle cx="{r.randint(0,1024)}" cy="{r.randint(0,1024)}" '
        f'r="{r.choice([2,2,3,4])}" fill="#fff" opacity="{r.uniform(.25,.8):.2f}"/>'
        for _ in range(n))


# A: "Strike" - big prism ship diving up-right, twin lasers, violet sky.
A = f"""
<rect width="1024" height="1024" fill="url(#bgA)"/>
<defs><radialGradient id="bgA" cx=".3" cy=".75" r=".95">
  <stop offset="0" stop-color="#5B2BB5"/><stop offset=".55" stop-color="#26114F"/>
  <stop offset="1" stop-color="#0C0718"/></radialGradient></defs>
{stars(1)}
{laser(640, 380, 900, 120)}{laser(700, 450, 960, 190)}
{ship(470, 560, 640, -40)}
"""

# B: "Graze" - ship threading a curtain of pink/gold bullets, cyan graze ring.
B_ORBS = [(170, 190, 46), (330, 120, 38), (520, 170, 50), (760, 140, 42),
          (900, 300, 48), (850, 520, 40), (930, 720, 46), (720, 880, 44),
          (480, 900, 40), (240, 860, 48), (110, 640, 42), (130, 410, 36)]
B = f"""
<rect width="1024" height="1024" fill="url(#bgB)"/>
<defs><radialGradient id="bgB" cx=".5" cy=".5" r=".75">
  <stop offset="0" stop-color="#3A1460"/><stop offset=".6" stop-color="#170A2E"/>
  <stop offset="1" stop-color="#08060F"/></radialGradient></defs>
{stars(2, 30)}
{''.join(orb(x, y, r, 'url(#orbGold)' if i % 3 == 1 else 'url(#orb)')
         for i, (x, y, r) in enumerate(B_ORBS))}
<circle cx="512" cy="530" r="250" fill="none" stroke="#7CF5FF" stroke-width="14"
        opacity=".85" filter="url(#glow)"/>
{ship(530, 530, 470, -35)}
"""

# C: brand rocket kept, but dark-on-bright: full-bleed prism ground.
C = f"""
<rect width="1024" height="1024" fill="url(#prism)"/>
<rect width="1024" height="1024" fill="url(#shade)"/>
<defs><radialGradient id="shade" cx=".7" cy=".3" r=".9">
  <stop offset="0" stop-color="#fff" stop-opacity=".25"/>
  <stop offset="1" stop-color="#000" stop-opacity=".25"/></radialGradient></defs>
{laser(700, 330, 930, 100, 18)}
{ship(470, 560, 660, -40, hull="#0E0B16", edge="#0E0B16")}
"""

CONCEPTS = {"a": A, "b": B, "c": C}


def shot(html, w, h, out):
    with tempfile.TemporaryDirectory() as d:
        page = Path(d) / "p.html"
        page.write_text(html, encoding="utf-8")
        subprocess.run([rm.CHROME, "--headless=new", "--disable-gpu",
                        "--hide-scrollbars", "--force-device-scale-factor=1",
                        f"--window-size={w},{h}", f"--screenshot={out}",
                        page.resolve().as_uri()], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def svg_page(body):
    return (f'<html><body style="margin:0;background:#000">'
            f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
            f'viewBox="0 0 1024 1024"><defs>{DEFS}</defs>{body}</svg></body></html>')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for k, body in CONCEPTS.items():
        shot(svg_page(body), 1024, 1024, str(OUT / f"{k}.png"))

    # Preview: each icon at Play-search sizes, on light and dark rows.
    cur = (ROOT / "assets/branding/icon-512.png").resolve().as_uri()
    items = [("Current", cur)] + [(f"Option {k.upper()}", (OUT / f"{k}.png").resolve().as_uri())
                                  for k in CONCEPTS]

    def row(bg, fg):
        cells = "".join(
            f'<div style="text-align:center;color:{fg};font:600 22px sans-serif">'
            f'<img src="{u}" style="width:192px;border-radius:40px"><br>'
            f'<img src="{u}" style="width:64px;border-radius:14px;margin:14px 10px 0">'
            f'<img src="{u}" style="width:44px;border-radius:10px">'
            f'<br>{n}</div>' for n, u in items)
        return (f'<div style="background:{bg};display:flex;gap:56px;'
                f'padding:36px 48px;justify-content:center">{cells}</div>')

    shot(f'<html><body style="margin:0">{row("#FFFFFF", "#202124")}'
         f'{row("#131314", "#E3E3E3")}</body></html>', 1200, 720, str(OUT / "preview.png"))
    print("wrote", OUT)


# Chosen concept (A, 2026-12-11): pieces for the launcher/store icon set.
A_GROUND = (f'<rect width="1024" height="1024" fill="url(#bgA)"/>'
            f'<defs><radialGradient id="bgA" cx=".3" cy=".75" r=".95">'
            f'<stop offset="0" stop-color="#5B2BB5"/><stop offset=".55" stop-color="#26114F"/>'
            f'<stop offset="1" stop-color="#0C0718"/></radialGradient></defs>{stars(1)}')
A_ART = f"{laser(640, 380, 900, 120)}{laser(700, 450, 960, 190)}{ship(470, 560, 640, -40)}"
A_MONO = (f'{laser(640, 380, 900, 120)}{laser(700, 450, 960, 190)}'
          f'{ship(470, 560, 640, -40, hull="#FFFFFF", edge="#FFFFFF")}')


def fit(body, k):
    """Scale artwork about the canvas centre (adaptive-icon safe zone)."""
    return f'<g transform="translate(512 512) scale({k}) translate(-512 -512)">{body}</g>'


def export_brand():
    """Write the chosen icon into assets/branding/ (sources for
    flutter_launcher_icons) and the 512 px Play store icon."""
    from PIL import Image
    b = ROOT / "assets" / "branding"

    def png(body, out, transparent=False):
        html = svg_page(body).replace("background:#000", "background:transparent")
        args = ["--default-background-color=00000000"] if transparent else []
        with tempfile.TemporaryDirectory() as d:
            page = Path(d) / "p.html"
            page.write_text(html, encoding="utf-8")
            subprocess.run([rm.CHROME, "--headless=new", "--disable-gpu",
                            "--hide-scrollbars", "--force-device-scale-factor=1",
                            "--window-size=1024,1024", *args, f"--screenshot={out}",
                            page.resolve().as_uri()], check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    png(A_GROUND + A_ART, b / "icon-1024-master.png")
    Image.open(b / "icon-1024-master.png").convert("RGB").resize(
        (512, 512), Image.LANCZOS).save(b / "icon-512.png")
    png(A_GROUND, b / "ic_launcher_background-1024.png")
    # Android masks to the central 72/108 dp: keep the ship inside ~62%.
    png(fit(A_ART, .62), b / "ic_launcher_foreground-1024.png", transparent=True)
    png(fit(A_MONO, .62), b / "ic_launcher_monochrome-1024.png", transparent=True)
    png(fit(A_ART, .8), b / "icon-ios-dark-1024.png", transparent=True)
    png(fit(A_MONO, .8), b / "icon-ios-tinted-1024.png", transparent=True)
    print("exported brand icons to", b)


if __name__ == "__main__":
    import sys
    export_brand() if "--export" in sys.argv else main()
