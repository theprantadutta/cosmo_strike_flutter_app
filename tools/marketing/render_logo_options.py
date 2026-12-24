"""Logo redesign, Dec 2026: one mark for the store icon AND in the game.

Round 1 drew a generic white plane for the store while the splash and Home
used a pink rocket and the game itself flies a silver dart. These concepts all
start from the real in-game ship.

  python tools/marketing/render_logo_options.py
  -> marketing/icon-options/v2/{d,f,g}.png + preview.png
"""
from render_icon_options import ROOT, shot, stars

OUT = ROOT / "marketing" / "icon-options" / "v2"

DEFS = """
<linearGradient id="prism" x1="0" y1="1" x2="1" y2="0">
  <stop offset="0" stop-color="#7CF5FF"/><stop offset=".38" stop-color="#A78BFA"/>
  <stop offset=".7" stop-color="#FF8AD8"/><stop offset="1" stop-color="#FFD58A"/>
</linearGradient>
<linearGradient id="lit" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#C9C6DE"/></linearGradient>
<linearGradient id="mid" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#B9B4D6"/><stop offset="1" stop-color="#7E78A6"/></linearGradient>
<linearGradient id="dim" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#6F6A94"/><stop offset="1" stop-color="#38335A"/></linearGradient>
<linearGradient id="burn" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset=".22" stop-color="#7CF5FF"/>
  <stop offset="1" stop-color="#7CF5FF" stop-opacity="0"/></linearGradient>
<radialGradient id="eye"><stop offset="0" stop-color="#fff"/><stop offset=".3" stop-color="#FFE3A8"/>
  <stop offset=".65" stop-color="#FF4FA3"/><stop offset="1" stop-color="#B0186E"/></radialGradient>
<filter id="soft" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="26"/></filter>
<filter id="wide" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="60"/></filter>
"""


def dart(x, y, s, a=0, flame=True):
    """The in-game silver dart, nose up, cut into lit and shaded facets."""
    burn = ('<path d="M-46 300 L0 640 L46 300 Z" fill="url(#burn)"/>'
            '<path d="M-60 300 L0 560 L60 300 Z" fill="#7CF5FF" opacity=".55" filter="url(#soft)"/>'
            if flame else "")
    return f"""<g transform="translate({x} {y}) rotate({a}) scale({s})">{burn}
<path d="M0 -430 L-62 -40 L-290 200 L-190 330 L0 235 Z" fill="url(#lit)"/>
<path d="M0 -430 L62 -40 L290 200 L190 330 L0 235 Z" fill="url(#dim)"/>
<path d="M-62 -40 L-290 200 L-190 330 L-70 150 Z" fill="url(#mid)"/>
<path d="M62 -40 L70 150 L190 330 L290 200 Z" fill="#4A446F"/>
<path d="M0 -430 L-16 -60 L-26 320 L26 320 L16 -60 Z" fill="url(#prism)"/>
<path d="M0 -205 C34 -150 38 -70 0 -20 C-38 -70 -34 -150 0 -205 Z" fill="#0B0914"/>
<path d="M-6 -182 C-24 -140 -26 -95 -12 -62 C-14 -100 -12 -140 -6 -182 Z" fill="#7CF5FF"/>
</g>"""


BG = lambda i, a, b, c, cx=.5, cy=.5: (
    f'<defs><radialGradient id="{i}" cx="{cx}" cy="{cy}" r=".85">'
    f'<stop offset="0" stop-color="{a}"/><stop offset=".5" stop-color="{b}"/>'
    f'<stop offset="1" stop-color="{c}"/></radialGradient></defs>'
    f'<rect width="1024" height="1024" fill="url(#{i})"/>')

# D: the dart, huge, climbing out of a hot horizon.
D = f"""{BG('bd', '#FF7AC8', '#6A2BD9', '#160A38', .22, .95)}{stars(5, 26)}
<circle cx="250" cy="900" r="260" fill="#FFD58A" opacity=".5" filter="url(#wide)"/>
{dart(560, 480, 1.05, 38)}"""

# F: dart in front of a giant prism sun, straight up, symmetrical.
F = f"""{BG('bf', '#2A1466', '#150A38', '#07040F')}{stars(3, 30)}
<circle cx="512" cy="470" r="350" fill="#FF8AD8" opacity=".55" filter="url(#wide)"/>
<circle cx="512" cy="470" r="330" fill="url(#prism)"/>
<clipPath id="sun"><circle cx="512" cy="470" r="331"/></clipPath>
<g fill="#1B0C46" clip-path="url(#sun)"><rect x="150" y="590" width="724" height="20"/><rect x="150" y="650" width="724" height="30"/>
<rect x="150" y="722" width="724" height="42"/></g>
{dart(512, 520, .98)}"""

# G: monogram: a C-shaped orbit the dart breaks out of.
G = f"""{BG('bg', '#241450', '#120A2C', '#07050F')}
<path d="M742 742 A325 325 0 1 1 742 282" fill="none" stroke="#A78BFA" stroke-width="150" opacity=".5" filter="url(#wide)"/>
<path d="M742 742 A325 325 0 1 1 742 282" fill="none" stroke="url(#prism)" stroke-width="132"/>
{dart(600, 512, .78, 90, False)}"""

CONCEPTS = {"d": D, "f": F, "g": G}


def page(body):
    return (f'<html><body style="margin:0"><svg xmlns="http://www.w3.org/2000/svg" width="1024" '
            f'height="1024" viewBox="0 0 1024 1024"><defs>{DEFS}</defs>{body}</svg></body></html>')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for k, body in CONCEPTS.items():
        shot(page(body), 1024, 1024, str(OUT / f"{k}.png"))
    items = [("Now", (ROOT / "assets/branding/icon-512.png").resolve().as_uri())] + [
        (k.upper(), (OUT / f"{k}.png").resolve().as_uri()) for k in CONCEPTS]

    def row(bg, fg):
        return (f'<div style="background:{bg};display:flex;gap:44px;padding:32px;justify-content:center">'
                + "".join(f'<div style="text-align:center;color:{fg};font:600 24px sans-serif">'
                          f'<img src="{u}" style="width:220px;border-radius:46px"><br>'
                          f'<img src="{u}" style="width:64px;border-radius:14px;margin:12px 10px 0">'
                          f'<img src="{u}" style="width:44px;border-radius:10px"><br>{n}</div>'
                          for n, u in items) + '</div>')
    shot(f'<html><body style="margin:0">{row("#fff", "#202124")}{row("#131314", "#eee")}</body></html>',
         1130, 790, str(OUT / "preview.png"))


# Chosen: F (owner, 2026-12-24). Store icon, launcher, splash and in-app mark.
F_GROUND = f"{BG('bf', '#2A1466', '#150A38', '#07040F')}{stars(3, 30)}"
F_GLOW = '<circle cx="512" cy="470" r="350" fill="#FF8AD8" opacity=".55" filter="url(#wide)"/>'
F_SUN = F[F.index('<circle cx="512" cy="470" r="330"'):F.index('<g transform')]
F_DART = dart(512, 520, .98)
F_ART = F_GLOW + F_SUN + F_DART
# Stand-alone marks need the whole flame inside the canvas.
F_DART_SHORT = F_DART.replace("L0 640", "L0 470").replace("L0 560", "L0 440")


def mark(k, glow=True, body=None):
    """The mark alone, centred and scaled (its box is about y 100-990)."""
    art = body or ((F_GLOW if glow else "") + F_SUN + F_DART_SHORT)
    return f'<g transform="translate(512 512) scale({k}) translate(-512 -540)">{art}</g>'


SPLASH_K = .66
SPLASH_SUN = .9  # the sun's size on the first frame; it swells to 1


def export_native_splash(b, png):
    """Splash bitmaps for both platforms + the Android 12 animated vector.

    The timeline and shapes are mirrored by hand in LaunchOverlay.kt and
    ios/Runner/SceneDelegate.swift: change all three together.
    """
    from PIL import Image
    res = ROOT / "android/app/src/main/res"
    full = Image.open(b / "splash-logo-1024.png")
    for dpi, px in dict(mdpi=256, hdpi=384, xhdpi=512, xxhdpi=768, xxxhdpi=1024).items():
        for night in ("", "night-"):
            full.resize((px, px), Image.LANCZOS).save(
                res / f"drawable-{night}{dpi}" / "splash.png", optimize=True)
    # iOS opens on the sun alone; the ship then flies in natively.
    sun = (f'<g transform="translate(512 470) scale({SPLASH_SUN}) translate(-512 -470)">'
           f'{F_GLOW + F_SUN}</g>')
    ios = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    png(mark(SPLASH_K, body=sun), ios / "tmp.png")
    im = Image.open(ios / "tmp.png")
    for name in ("LaunchImage", "LaunchImageDark"):
        for suffix, px in (("", 256), ("@2x", 512), ("@3x", 768)):
            im.resize((px, px), Image.LANCZOS).save(ios / f"{name}{suffix}.png", optimize=True)
    im.close()
    (ios / "tmp.png").unlink()

    # Art units per dp, and the art's centre on the 288 dp icon canvas.
    side = 288 * 1024 / (256 * SPLASH_K)
    tx, ty = side / 2 - 512, side / 2 - 540

    def grad(attr, coords, stops, kind="linear"):
        items = "".join(f'<item android:offset="{o}" android:color="{c}"/>' for o, c in stops)
        c = "".join(f' android:{k}="{v}"' for k, v in coords.items())
        return (f'<aapt:attr name="android:{attr}"><gradient android:type="{kind}"{c}>'
                f'{items}</gradient></aapt:attr>')

    def path(d, fill, name=""):
        n = f' android:name="{name}"' if name else ""
        if fill.startswith("#"):
            return f'<path{n} android:pathData="{d}" android:fillColor="{fill}"/>'
        return f'<path{n} android:pathData="{d}">{fill}</path>'

    def vert(y1, y2, *cols):
        return grad("fillColor", dict(startX=0, startY=y1, endX=0, endY=y2),
                    [(i / (len(cols) - 1), c) for i, c in enumerate(cols)])

    def circle(r, cx=512, cy=470):
        return f"M{cx - r},{cy} a{r},{r} 0 1,1 {2 * r},0 a{r},{r} 0 1,1 {-2 * r},0 Z"

    prism = [(0, "#FF7CF5FF"), (.38, "#FFA78BFA"), (.7, "#FFFF8AD8"), (1, "#FFFFD58A")]
    diag = dict(startX=182, startY=800, endX=842, endY=140)
    glow = grad("fillColor", dict(centerX=512, centerY=470, gradientRadius=470),
                [(0, "#99FF8AD8"), (.68, "#80FF8AD8"), (.82, "#26FF8AD8"), (1, "#00FF8AD8")], "radial")
    art = f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by tools/marketing/render_logo_options.py. Do not edit. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"
    android:width="288dp" android:height="288dp" android:viewportWidth="{side:.2f}" android:viewportHeight="{side:.2f}">
<group android:translateX="{tx:.2f}" android:translateY="{ty:.2f}">
<group android:name="sun" android:pivotX="512" android:pivotY="470" android:scaleX="{SPLASH_SUN}" android:scaleY="{SPLASH_SUN}">
{path(circle(470), glow)}
{path(circle(330), grad("fillColor", diag, prism))}
<clip-path android:pathData="{circle(331)}"/>
{path("M150,590h724v20h-724Z M150,650h724v30h-724Z M150,722h724v42h-724Z", "#1B0C46")}
</group>
<group android:name="ring" android:pivotX="512" android:pivotY="470">
<path android:name="ringPath" android:pathData="{circle(334)}" android:strokeWidth="10" android:strokeColor="#7CF5FF" android:strokeAlpha="0"/>
</group>
<group android:name="ship" android:pivotX="512" android:pivotY="520" android:scaleX="0" android:scaleY="0" android:translateY="260">
<group android:translateX="512" android:translateY="520" android:scaleX=".98" android:scaleY=".98">
<group android:name="flame" android:pivotY="300" android:scaleY="0">
{path("M-46,300 L0,470 L46,300 Z", vert(300, 470, "#FFFFFFFF", "#FF7CF5FF", "#007CF5FF"))}
</group>
{path("M0,-430 L-62,-40 L-290,200 L-190,330 L0,235 Z", vert(-430, 330, "#FFFFFFFF", "#FFC9C6DE"))}
{path("M0,-430 L62,-40 L290,200 L190,330 L0,235 Z", vert(-430, 330, "#FF6F6A94", "#FF38335A"))}
{path("M-62,-40 L-290,200 L-190,330 L-70,150 Z", vert(-40, 330, "#FFB9B4D6", "#FF7E78A6"))}
{path("M62,-40 L70,150 L190,330 L290,200 Z", "#4A446F")}
{path("M0,-430 L-16,-60 L-26,320 L26,320 L16,-60 Z", grad("fillColor", dict(startX=-26, startY=320, endX=26, endY=-430), prism))}
{path("M0,-205 C34,-150 38,-70 0,-20 C-38,-70 -34,-150 0,-205 Z", "#0B0914")}
{path("M-6,-182 C-24,-140 -26,-95 -12,-62 C-14,-100 -12,-140 -6,-182 Z", "#7CF5FF")}
</group></group></group></vector>
"""

    def anim(prop, a, z, at, ms, curve, extra=""):
        return (f'<objectAnimator android:propertyName="{prop}" android:valueFrom="{a}" android:valueTo="{z}" '
                f'android:valueType="floatType" android:startOffset="{at}" android:duration="{ms}" '
                f'android:interpolator="{curve}"{extra}/>')

    def target(name, *a):
        return (f'<target android:name="{name}"><aapt:attr name="android:animation"><set>'
                f'{"".join(a)}</set></aapt:attr></target>')

    over, quint = "@android:anim/overshoot_interpolator", "@android:interpolator/decelerate_quint"
    cubic, line = "@android:interpolator/decelerate_cubic", "@android:anim/linear_interpolator"
    flick = ' android:repeatCount="60" android:repeatMode="reverse"'
    avd = f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by tools/marketing/render_logo_options.py. Do not edit. -->
<animated-vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"
    android:drawable="@drawable/splash_launch_art">
{target("sun", anim("scaleX", SPLASH_SUN, 1, 0, 500, over), anim("scaleY", SPLASH_SUN, 1, 0, 500, over))}
{target("ship", anim("scaleX", 0, 1, 80, 620, quint), anim("scaleY", 0, 1, 80, 620, quint), anim("translateY", 260, 0, 80, 620, quint))}
{target("flame", anim("scaleY", 0, 1, 360, 320, over), anim("scaleY", 1, .78, 700, 110, line, flick))}
{target("ring", anim("scaleX", 1, 1.5, 520, 380, cubic), anim("scaleY", 1, 1.5, 520, 380, cubic))}
{target("ringPath", anim("strokeAlpha", .9, 0, 520, 380, line))}
</animated-vector>
"""
    d = res / "drawable-v31"
    d.mkdir(exist_ok=True)
    (d / "splash_launch_art.xml").write_text(art, encoding="utf-8", newline="\n")
    (d / "splash_launch.xml").write_text(avd, encoding="utf-8", newline="\n")


def export_brand():
    """Write every brand and splash file, then run
    `dart run flutter_launcher_icons`. Never `flutter_native_splash:create`:
    it would overwrite the animated splash."""
    import subprocess, tempfile
    from pathlib import Path
    from PIL import Image
    import render_marketing as rm
    b, g = ROOT / "assets/branding", ROOT / "assets/images/brand"

    def png(body, out, size=1024):
        with tempfile.TemporaryDirectory() as d:
            f, raw = Path(d) / "p.html", Path(d) / "o.png"
            f.write_text(page(body), encoding="utf-8")
            subprocess.run([rm.CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                            "--force-device-scale-factor=1", "--window-size=1024,1024",
                            "--default-background-color=00000000", f"--screenshot={raw}",
                            f.resolve().as_uri()], check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            im = Image.open(raw).convert("RGBA")
            im.resize((size, size), Image.LANCZOS).save(out, optimize=True)

    mono = (F_DART_SHORT.replace("url(#burn)", "#fff").replace("#7CF5FF", "#fff").replace("url(#lit)", "#fff").replace("url(#mid)", "#fff")
            .replace("url(#dim)", "#fff").replace("#4A446F", "#fff").replace("url(#prism)", "#fff")
            + '<circle cx="512" cy="470" r="330" fill="none" stroke="#fff" stroke-width="30"/>')
    png(F_GROUND + F_ART, b / "icon-1024-master.png")
    Image.open(b / "icon-1024-master.png").convert("RGB").resize(
        (512, 512), Image.LANCZOS).save(b / "icon-512.png")
    png(F_GROUND, b / "ic_launcher_background-1024.png")
    # Android masks to the central 72/108 dp.
    png(mark(.66), b / "ic_launcher_foreground-1024.png")
    png(mark(.6, body=mono), b / "ic_launcher_monochrome-1024.png")
    png(mark(.86), b / "icon-ios-dark-1024.png")
    png(mark(.86, body=mono), b / "icon-ios-tinted-1024.png")
    # Splash: 256 dp box, about 147 dp mark.
    png(mark(SPLASH_K), b / "splash-logo-1024.png")
    (g / "splash-mark.png").write_bytes((b / "splash-logo-1024.png").read_bytes())
    export_native_splash(b, png)
    png(mark(.98), g / "logo-mark-prism.png", 512)
    png(mark(1.08, glow=False), g / "logo-mark-prism-flat.png", 256)
    print("exported")


if __name__ == "__main__":
    import sys
    export_brand() if "--export" in sys.argv else main()
