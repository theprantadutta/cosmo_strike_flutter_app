#!/usr/bin/env python3
"""Render the store screenshots of Space Shooter Classic (retro phone-LCD look).

Every image is a lit LCD: dot grid, pixel ridge, a fat headline and a real
in-app capture in a handset frame. Colours are the app's own backlights
(lib/theme/lcd_palette.dart). Rendered with headless Chrome.

Usage (from the app root, Windows or macOS):
    python3 tools/marketing/render_marketing.py [filter ...]
Filters are parts of the output path: `app-store`, `play-store`, `phone`, `01_`.

Raw captures, same file names in every folder (see SLIDES and
docs/store/SCREENSHOTS.md for how to take them; a missing one is skipped):
    android_phone_screenshots/  android_tablet_screenshots/   -> Google Play
    iphone_screenshots/         ipad_screenshots/             -> App Store
Other languages (Google Play code, e.g. `de-DE`): raws in <folder>/<code>/, taken
with the screenshot tour, headlines in slides_l10n.json, output in
play-store-screenshots/<code>/. `python .../render_marketing.py play-store-screenshots/de-DE`
Outputs:
    play-store-screenshots/{phone,tablet-7in,tablet-10in}/  (first 8 slides)
    app-store-screenshots/  app-store-ipad-screenshots/     (first 10 slides)
"""
import html
import json
import os
import random
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CHROME = next(
    (c for c in (
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    ) if Path(c).exists()),
    "google-chrome",
)
# Python 3.9 (the Mac's own) does not know this option yet.
TMP_ARGS = {"ignore_cleanup_errors": True} if sys.version_info >= (3, 10) else {}

# Order = store order. (raw name, backlight, eyebrow, headline, layout)
# layout: handheld = in a retro handheld, frame = plain frame, wall = the nine
# backlights. The backlight must be the one the raw was captured in.
SLIDES = [
    ("01_home", "handset", "Retro arcade shooter", "Old-school screen. All-new fight.", "handheld"),
    ("02_formation", "afterburn", "Kill chains", "Blast through the swarm.", "frame"),
    ("03_boss", "afterburn", "Multi-phase bosses", "Big pixels. Bigger bosses.", "frame"),
    ("04_close_call", "handset", "Close calls pay", "Fly close. Score big.", "frame"),
    ("05_backlights", "graphite", "Nine backlights", "Pick your glow.", "wall"),
    ("06_controls", "handset", "Drag, D-pad, joystick or keypad", "Play it like you used to.", "frame"),
    ("07_hangar", "afterburn", "Ships and upgrades", "Build your ship.", "frame"),
    ("08_level_clear", "handset", "Every clear pays", "Three stars or try again.", "frame"),
    ("09_liveries", "afterburn", "Liveries and exhausts", "Make it yours.", "frame"),
    ("10_campaign", "handset", "Over 20 levels", "One more level.", "frame"),
    ("11_directives", "afterburn", "Daily directives", "Clear all three.", "frame"),
    ("12_standings", "handset", "Standings", "Beat the high score.", "frame"),
]

# The raws of the `wall`: Home in every backlight.
WALL = ["handset", "afterburn", "graphite", "crimson", "abyss", "ion", "aurora", "solar", "contrast"]

DART_IDS = {"handset": "prismNoir", "afterburn": "neonGrid", "graphite": "monochrome", "contrast": "highContrast"}


def palettes():
    src = (ROOT / "lib/theme/lcd_palette.dart").read_text(encoding="utf8")
    out = {}
    for block in re.findall(r"LcdPalette\(\s*id: '(\w+)',(.*?)\);", src, re.S):
        out[block[0]] = {k: "#" + v for k, v in re.findall(r"(\w+): Color\(0xFF([0-9A-F]{6})\)", block[1])}
    return {name: out[DART_IDS.get(name, name)] for name in WALL}


PAL = palettes()


def font_face(weight, name):
    file = ROOT / "assets" / "fonts" / f"JetBrainsMono-{name}.ttf"
    return f"@font-face{{font-family:LCD;font-weight:{weight};src:url('{file.as_uri()}')}}"


FONTS = font_face(800, "ExtraBold") + font_face(600, "SemiBold")


def ship(colour):
    svg = (ROOT / "docs/retro/logo/SSC-01-Twin-Engine-LCD-mark.svg").read_text(encoding="utf8")
    svg = svg.replace("#1c321f", colour)
    return svg.replace('viewBox="0 0 100 100" width="100" height="100"', 'viewBox="7 18 84 60"', 1)


def scenery(w, h, dot, p, seed):
    """Pixel stars and the ridge along the bottom, on one dot grid."""
    rnd = random.Random(seed)
    cols, rows = w // dot + 1, h // dot
    out = []
    add = lambda x, y, c, o=1.0: out.append(
        f'<rect x="{x * dot}" y="{y * dot}" width="{dot - 1}" height="{dot - 1}" fill="{c}" opacity="{o}"/>')
    for _ in range(46):
        x, y = rnd.randrange(2, cols - 2), rnd.randrange(2, int(rows * .84))
        cross = rnd.random() < .3
        for dx, dy in ([(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)] if cross else [(0, 0)]):
            add(x + dx, y + dy, p["line"], .5)
    height = rows * .07
    for x in range(cols):
        height += rnd.choice([-1, -1, 0, 0, 1, 1])
        height = min(max(height, rows * .035), rows * .11)
        top = rows - int(height)
        add(x, top, p["ink"])
        for y in range(top + 1, rows + 1):
            if rnd.random() < .42:
                add(x, y, p["line"], .55)
    return f'<svg style="position:absolute;inset:0" width="{w}" height="{h}" shape-rendering="crispEdges">{"".join(out)}</svg>'


def keys(p, cells, size, gap):
    """A block of phone keys; `cells` is rows of labels, '' = no key."""
    rows = []
    for row in cells:
        rows.append('<div class="kr">' + "".join(
            f'<i class="{"k" if c else "k off"}">{html.escape(c.strip())}</i>' for c in row) + "</div>")
    return (f'<div class="keys" style="--k:{size:.0f}px;--g:{gap:.0f}px">{"".join(rows)}</div>')


def render(n, slide, raw_dir, w, h, kind, out, code):
    name, light, eyebrow, headline, layout = slide
    joined = code in ("hi-IN", "ar")  # letters that must not be spaced apart
    p = PAL[light]
    dark = int(p["paper"][1:3], 16) < 0x60
    u = w / 100
    dot = max(5, round(w / 320))
    tall = h / w > .62
    # iPhone images are wider than 16:9, so the same header takes more of the height.
    head_h = h * (.24 if tall else .255 if h / w < .5 else .215)
    room_h = h - head_h - h * (.075 if tall else .06)
    body = "#12160f" if not dark else "#0b0906"

    if layout == "wall":
        shots = [raw_dir / f"home_{x}.png" for x in WALL]
        sw, sh = Image.open(shots[0]).size
        gap = u * 1.1
        cell_h = (room_h - gap * 2) / 3
        cell_w = min(cell_h * sw / sh, (w * .93 - gap * 2) / 3)
        cell_h = cell_w * sh / sw
        cells = "".join(
            f'<img src="{s.resolve().as_uri()}" style="width:{cell_w:.0f}px;height:{cell_h:.0f}px;'
            f'border-radius:{u * .8:.0f}px;border:{u * .28:.0f}px solid {body}">' for s in shots)
        stage = (f'<div style="display:grid;grid-template-columns:repeat(3,{cell_w:.0f}px);gap:{gap:.0f}px;'
                 f'justify-content:center">{cells}</div>')
    else:
        shot = raw_dir / f"{name}.png"
        sw, sh = Image.open(shot).size
        bezel = u * (1.15 if layout == "frame" else 1.5)
        wing = u * 13.2 if layout == "handheld" else 0
        inner_h = room_h - bezel * 2
        inner_w = min(inner_h * sw / sh, w * (.9 if layout == "frame" else .965) - (bezel + wing) * 2)
        inner_h = inner_w * sh / sw
        radius = u * (2.2 if layout == "frame" else 4.2)
        screen = (f'<img src="{shot.resolve().as_uri()}" style="width:{inner_w:.0f}px;height:{inner_h:.0f}px;'
                  f'border-radius:{u * 1.1:.0f}px;box-shadow:0 0 0 {u * .22:.0f}px #000">')
        left = right = ""
        if layout == "handheld":
            k = u * 3.3
            left = (f'<div class="wing">{keys(p, [["", "▲", ""], ["◀", " ", "▶"], ["", "▼", ""]], k, 0)}</div>')
            right = (f'<div class="wing">{keys(p, [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]], u * 3.1, u * .55)}</div>')
        stage = (f'<div class="body" style="padding:{bezel:.0f}px;border-radius:{radius:.0f}px;--wing:{wing:.0f}px">'
                 f'{left}{screen}{right}</div>')

    size = u * (4.5 if tall else 3.85)
    if len(headline) > 27:
        size *= .92
    doc = f"""<!doctype html><meta charset="utf-8"><style>{FONTS}
*{{margin:0;box-sizing:border-box}}
body{{width:{w}px;height:{h}px;overflow:hidden;font-family:LCD;color:{p['ink']};
 background:radial-gradient(ellipse at 50% 46%,{p['glow']},{p['paper']} 58%,{p['edge']})}}
.grid{{position:absolute;inset:0;opacity:{.35 if dark else .16};
 background:repeating-linear-gradient(0deg,{p['line']} 0 1px,transparent 1px {dot}px),
 repeating-linear-gradient(90deg,{p['line']} 0 1px,transparent 1px {dot}px)}}
.head{{position:absolute;left:{4 * u:.0f}px;right:{4 * u:.0f}px;top:{(3.4 if tall else 2.3) * u:.0f}px}}
.row{{display:flex;justify-content:space-between;align-items:center;font-weight:600;
 font-size:{(1.35 if tall else 1.12) * u:.1f}px;letter-spacing:{0 if joined else '.14em'};text-transform:uppercase;
 border-bottom:{max(2, u * .1):.0f}px solid {p['line']};padding-bottom:{.75 * u:.0f}px}}
.brand{{display:flex;align-items:center;gap:{.8 * u:.0f}px;font-weight:800}}
.brand svg{{height:{(2.5 if tall else 2.1) * u:.0f}px;width:auto}}
.eyebrow{{color:{p['dim']}}}
h1{{font-weight:800;font-size:{size:.0f}px;line-height:{1.25 if joined else 1};letter-spacing:{0 if joined else '-.045em'};text-transform:uppercase;
 white-space:nowrap;margin-top:{(1.7 if tall else 1.2) * u:.0f}px}}
.stage{{position:absolute;left:0;right:0;top:{head_h:.0f}px;height:{room_h:.0f}px;display:flex;align-items:center;justify-content:center}}
.body{{display:flex;align-items:center;background:linear-gradient(160deg,#2c3327,{body} 45%,#070906);
 box-shadow:inset 0 {u * .12:.0f}px 0 #ffffff26,0 {u * .9:.0f}px {u * 2.4:.0f}px #0008}}
.body img{{display:block}}
.wing{{width:var(--wing);display:flex;justify-content:center}}
.kr{{display:flex;justify-content:center;gap:var(--g);margin-bottom:var(--g)}}
.k{{width:var(--k);height:var(--k);border-radius:calc(var(--k)*.24);display:flex;align-items:center;justify-content:center;
 font-style:normal;font-weight:800;font-size:calc(var(--k)*.44);color:{PAL['handset']['paper']};
 background:linear-gradient(#4a543f,#2b3225);box-shadow:inset 0 2px 0 #ffffff2e,0 {u * .16:.0f}px 0 #000}}
.off{{visibility:hidden}}
</style><body><div class="grid"></div>{scenery(w, h, dot, p, n)}
<div class="head" lang="{code[:2]}" dir="{'rtl' if code == 'ar' else 'ltr'}"><div class="row"><div class="brand" lang="en">{ship(p['ink'])}Space Shooter Classic</div>
<div class="eyebrow">{html.escape(eyebrow)}</div></div><h1 lang="{code[:2]}">{html.escape(headline)}</h1></div>
<div class="stage">{stage}</div><script>
const h=document.querySelector('h1');let s=parseFloat(getComputedStyle(h).fontSize);
while(h.scrollWidth>h.clientWidth&&s>10)h.style.fontSize=(s-=2)+'px';</script>"""
    shoot(doc, w, h, out)


def shoot(doc, w, h, out):
    """HTML to an opaque image (stores reject transparency)."""
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(**TMP_ARGS) as tmp:
        page, png = Path(tmp) / "page.html", Path(tmp) / "shot.png"
        page.write_text(doc, encoding="utf8")
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                        "--force-device-scale-factor=1", f"--window-size={w},{h}",
                        f"--user-data-dir={Path(tmp) / 'profile'}", "--no-first-run",
                        "--virtual-time-budget=4000", "--allow-file-access-from-files",
                        f"--screenshot={png}", page.as_uri()],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        im = Image.open(png).convert("RGB")
        im.save(out, quality=94) if out.suffix == ".jpg" else im.save(out)


def _local(dest, code):
    """play-store-screenshots/phone -> play-store-screenshots/de-DE/phone."""
    top = ROOT / dest.relative_to(ROOT).parts[0]
    return top / code / dest.relative_to(top)


def main():
    targets = [  # raw folder, kind, slides, size, output folder, type
        ("android_phone_screenshots", "phone", 8, (2560, 1440), "play-store-screenshots/phone", "jpg"),
        ("android_tablet_screenshots", "tablet", 8, (1920, 1080), "play-store-screenshots/tablet-7in", "jpg"),
        ("android_tablet_screenshots", "tablet", 8, (2560, 1440), "play-store-screenshots/tablet-10in", "jpg"),
        ("iphone_screenshots", "phone", 10, (2868, 1320), "app-store-screenshots", "png"),
        ("ipad_screenshots", "tablet", 10, (2752, 2064), "app-store-ipad-screenshots", "jpg"),
    ]
    texts = json.loads((Path(__file__).parent / "slides_l10n.json").read_text(encoding="utf8"))
    jobs = []
    for code in ["en-US", *texts]:
        for folder, kind, count, (w, h), dest, ext in targets:
            raw_dir, dest = ROOT / folder, ROOT / dest
            if code != "en-US":
                raw_dir, dest = raw_dir / code, _local(dest, code)
                if not raw_dir.exists():
                    continue
            for n, slide in enumerate(SLIDES[:count], 1):
                slide = (slide[0], slide[1], *(texts[code][slide[0]] if code != "en-US" else slide[2:4]), slide[4])
                need = [f"home_{x}" for x in WALL] if slide[4] == "wall" else [slide[0]]
                out = dest / f"{slide[0]}-{w}x{h}.{ext}"
                if sys.argv[1:] and not any(a in out.relative_to(ROOT).as_posix() for a in sys.argv[1:]):
                    continue
                missing = [x for x in need if not (raw_dir / f"{x}.png").exists()]
                if missing:
                    print(f"SKIP {out.relative_to(ROOT)}: no {raw_dir.name}/{missing[0]}.png")
                    continue
                jobs.append((n, slide, raw_dir, w, h, kind, out, code))

    def run(job):
        render(*job)
        print(job[-2].relative_to(ROOT))

    with ThreadPoolExecutor(3) as pool:
        list(pool.map(run, jobs))


if __name__ == "__main__":
    main()
