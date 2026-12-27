"""Icons, splash and brand art of Space Shooter Classic, from logo 01 (Twin
Engine). Run from the app root, then `dart run flutter_launcher_icons`:

    python tools/retro/build_brand.py

Never run `flutter_native_splash:create`: it overwrites the animated splash.
Splash shapes and timing live in three places, change them together: here
(drawable-v31), LaunchOverlay.kt and ios/Runner/SceneDelegate.swift.
"""
import re
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'docs/retro/logo'
BRAND, BUNDLED = ROOT / 'assets/branding', ROOT / 'assets/images/brand'
RES = ROOT / 'android/app/src/main/res'
IOS = ROOT / 'ios/Runner/Assets.xcassets'
PAPER, INK, AMBER, WHITE = '#ccdda4', '#1c321f', '#ffe0a1', '#ffffff'

svg = (SRC / 'SSC-01-Twin-Engine-LCD-mark.svg').read_text()
RECT = re.compile(r'<rect x="([\d.]+)" y="([\d.]+)" width="([\d.]+)" height="([\d.]+)"')
hull = svg[:svg.index('<path')]
# The hull as (x, y, width) runs on its 21 x 15 grid.
RUNS = [(int(float(x)) // 4, int(float(y)) // 4, int(float(w)) // 4)
        for x, y, w, h in RECT.findall(hull)]
W, H = 21, 15


def ship(size, cell, color, cx=.5, cy=.5, im=None):
    im = im or Image.new('RGBA', (size, size))
    d = ImageDraw.Draw(im)
    x0, y0 = int(size * cx - W * cell / 2), int(size * cy - H * cell / 2)
    for x, y, w in RUNS:
        d.rectangle([round(x0 + x * cell), round(y0 + y * cell),
                     round(x0 + (x + w) * cell) - 1, round(y0 + (y + 1) * cell) - 1], fill=color)
    return im


def mark(size, k, color):
    """The whole logo mark: ship, star and dot, filling k of the picture."""
    u = size * k / 100
    o = (size - 100 * u) / 2
    im = ship(size, 4 * u, color, cy=.5)
    d = ImageDraw.Draw(im)
    for x, y, w, h in [(68, 10, 4, 12), (64, 14, 12, 4), (79, 76, 4, 4)]:
        d.rectangle([round(o + x * u), round(o + y * u),
                     round(o + (x + w) * u) - 1, round(o + (y + h) * u) - 1], fill=color)
    return im


def ground(im, color=PAPER):
    out = Image.new('RGB', im.size, color)
    out.paste(im, (0, 0), im)
    return out


def word(scale):
    """The logo wordmark, centred in 200 x 80 at [scale]."""
    text = (SRC / 'SSC-01-Twin-Engine-LCD-word.svg').read_text()
    k = 78 / 196 * scale
    im = Image.new('RGBA', (round(200 * scale), round(80 * scale)))
    d = ImageDraw.Draw(im)
    ox, oy = (200 * scale - 420 * k) / 2, scale
    stack = [(0., 0., 1., 1.)]
    for tag in re.findall(r'<[^>]+>', text):
        if tag.startswith('<g'):
            x, y, sx, sy = stack[-1]
            if m := re.search(r'translate\(([-\d.]+)[ ,]+([-\d.]+)\)', tag):
                x, y = x + float(m[1]) * sx, y + float(m[2]) * sy
            if m := re.search(r'scale\(([-\d.]+)(?:[ ,]+([-\d.]+))?\)', tag):
                sx, sy = sx * float(m[1]), sy * float(m[2] or m[1])
            stack.append((x, y, sx, sy))
        elif tag == '</g>':
            stack.pop()
        elif m := RECT.search(tag):
            x, y, sx, sy = stack[-1]
            a, b, w, h = map(float, m.groups())
            d.rectangle([round(ox + (x + a * sx) * k), round(oy + (y + b * sy) * k),
                         round(ox + (x + (a + w) * sx) * k) - 1,
                         round(oy + (y + (b + h) * sy) * k) - 1], fill=INK)
    return im


def save(im, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)


# ---- icons -----------------------------------------------------------------
save(ground(mark(1024, .9, INK)), BRAND / 'icon-1024-master.png')
save(ground(mark(512, .9, INK)), BRAND / 'icon-512.png')
save(Image.new('RGB', (1024, 1024), PAPER), BRAND / 'ic_launcher_background-1024.png')
save(mark(1024, .6, INK), BRAND / 'ic_launcher_foreground-1024.png')
save(mark(1024, .56, WHITE), BRAND / 'ic_launcher_monochrome-1024.png')
save(mark(1024, .86, AMBER), BRAND / 'icon-ios-dark-1024.png')
save(mark(1024, .86, WHITE), BRAND / 'icon-ios-tinted-1024.png')
DENSITY = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for name, k in DENSITY.items():
    save(ship(int(24 * k), k, WHITE), RES / f'drawable-{name}/ic_stat_notify.png')

# ---- still splash: ship in a 256 dp box, 7 dp a dot; wordmark 200 x 80 dp ---
for night in ('', 'night-'):
    for name, k in DENSITY.items():
        save(ship(int(256 * k), 7 * k, INK), RES / f'drawable-{night}{name}/splash.png')
        save(word(k), RES / f'drawable-{night}{name}/branding.png')
        save(word(k), RES / f'drawable-{night}{name}-v31/android12branding.png')
for d in ('drawable', 'drawable-night', 'drawable-v21', 'drawable-night-v21'):
    save(Image.new('RGB', (1, 1), PAPER), RES / d / 'background.png')
for dark in ('', 'Dark'):
    for k, at in ((1, ''), (2, '@2x'), (3, '@3x')):
        save(ship(256 * k, 7 * k, INK), IOS / f'LaunchImage.imageset/LaunchImage{dark}{at}.png')
        save(word(k), IOS / f'BrandingImage.imageset/BrandingImage{dark}{at}.png')
for f in ('background', 'darkbackground'):
    save(Image.new('RGB', (1, 1), PAPER), IOS / f'LaunchBackground.imageset/{f}.png')
save(ship(1024, 28, INK), BUNDLED / 'splash-mark.png')
save(word(4), BUNDLED / 'splash-branding.png')

# ---- Android 12+ entrance: the hull switches on column by column ------------
cols = [[y for x, y, w in RUNS if x <= c < x + w] for c in range(W)]
X0, Y0 = 144 - W * 7 / 2, 144 - H * 7 / 2
cell = lambda c, y: f'M{X0 + c * 7:g},{Y0 + y * 7:g}h7v7h-7Z'
paths = ''.join(f'<path android:name="c{c}" android:fillColor="{INK}" android:fillAlpha="0" '
                f'android:pathData="{" ".join(cell(c, y) for y in ys)}"/>\n'
                for c, ys in enumerate(cols))
FLAMES = [[(-1, 7), (-3, 7)], [(-2, 7), (-1, 6), (-1, 8)]]
paths += ''.join(f'<path android:name="f{i}" android:fillColor="{INK}" android:fillAlpha="0" '
                 f'android:pathData="{" ".join(cell(*p) for p in f)}"/>\n' for i, f in enumerate(FLAMES))
NS = 'xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"'
HEAD = '<?xml version="1.0" encoding="utf-8"?>\n<!-- Generated by tools/retro/build_brand.py. Do not edit. -->\n'
(RES / 'drawable-v31/splash_launch_art.xml').write_text(
    f'{HEAD}<vector {NS} android:width="288dp" android:height="288dp" '
    f'android:viewportWidth="288" android:viewportHeight="288">\n{paths}</vector>\n', newline='\n')


def target(name, at, ms, a, z, extra=''):
    return (f'<target android:name="{name}"><aapt:attr name="android:animation"><objectAnimator '
            f'android:propertyName="fillAlpha" android:valueFrom="{a}" android:valueTo="{z}" '
            f'android:valueType="floatType" android:startOffset="{at}" android:duration="{ms}" {extra}/>'
            '</aapt:attr></target>\n')


loop = 'android:repeatCount="60" android:repeatMode="reverse"'
body = ''.join(target(f'c{c}', 60 + c * 22, 40, 0, 1) for c in range(W))
body += target('f0', 560, 90, 0, 1, loop) + target('f1', 650, 90, 0, 1, loop)
(RES / 'drawable-v31/splash_launch.xml').write_text(
    f'{HEAD}<animated-vector {NS}\n    android:drawable="@drawable/splash_launch_art">\n{body}'
    '</animated-vector>\n', newline='\n')

print('hull runs for Kotlin and Swift:', ', '.join(f'{x},{y},{w}' for x, y, w in RUNS))
