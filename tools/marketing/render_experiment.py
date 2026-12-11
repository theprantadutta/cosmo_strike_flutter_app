#!/usr/bin/env python3
"""Render a Google Play store-listing experiment variant (screenshots).

Variant "gameplay-first": same frames as the live listing, reordered so the
first screenshots are combat (boss, graze, formations) instead of Home. The
first 2-3 screenshots are what search results and the listing fold show.

Usage (from tools/marketing):
    python render_experiment.py
Outputs: play-store-screenshots/experiment-gameplay-first/{phone,tablet-7in,tablet-10in}/
"""
import render_marketing as rm

ROOT = rm.ROOT
OUT = ROOT / "play-store-screenshots" / "experiment-gameplay-first"
BY_KEY = {s[4]: s for s in rm.SLIDES}
ORDER = [
    "04_gameplay_boss",
    "03_gameplay_graze",
    "02_gameplay_formation",
    "05_level_clear",
    "01_home",
    "06_directives",
    "07_hangar",
    "08_armory_liveries",
]


def main():
    for i, key in enumerate(ORDER, 1):
        s = BY_KEY[key]
        phone = ROOT / "android_phone_screenshots" / f"{key}.png"
        tablet = ROOT / "android_tablet_screenshots" / f"{key}.png"
        jobs = [
            (phone, 2560, 1440, "phone", OUT / "phone" / f"{i:02d}-{key}-2560x1440.jpg"),
            (tablet, 1920, 1080, "tablet", OUT / "tablet-7in" / f"{i:02d}-{key}-1920x1080.jpg"),
            (tablet, 2560, 1440, "tablet", OUT / "tablet-10in" / f"{i:02d}-{key}-2560x1440.jpg"),
        ]
        for shot, w, h, kind, out in jobs:
            out.parent.mkdir(parents=True, exist_ok=True)
            rm.render(i, s[0], s[1], s[2], s[3], shot, w, h, kind, out)
            print(out.relative_to(ROOT))


if __name__ == "__main__":
    main()
