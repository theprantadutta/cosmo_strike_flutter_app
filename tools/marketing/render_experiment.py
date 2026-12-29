#!/usr/bin/env python3
"""Screenshots for a Google Play listing experiment: combat before Home.

    python tools/marketing/render_experiment.py
Outputs: play-store-screenshots/experiment-gameplay-first/{phone,tablet-7in,tablet-10in}/
"""
from concurrent.futures import ThreadPoolExecutor

import render_marketing as rm

OUT = rm.ROOT / "play-store-screenshots" / "experiment-gameplay-first"
ORDER = ["03_boss", "02_formation", "04_close_call", "01_home",
         "05_backlights", "08_level_clear", "07_hangar", "06_controls"]


def main():
    slides = {s[0]: s for s in rm.SLIDES}
    jobs = []
    for i, key in enumerate(ORDER, 1):
        for raws, w, h, kind, folder in (
            ("android_phone_screenshots", 2560, 1440, "phone", "phone"),
            ("android_tablet_screenshots", 1920, 1080, "tablet", "tablet-7in"),
            ("android_tablet_screenshots", 2560, 1440, "tablet", "tablet-10in"),
        ):
            jobs.append((i, slides[key], rm.ROOT / raws, w, h, kind,
                         OUT / folder / f"{i:02d}-{key[3:]}-{w}x{h}.jpg"))
    with ThreadPoolExecutor(3) as pool:
        list(pool.map(lambda job: rm.render(*job), jobs))
    print(f"{len(jobs)} images in {OUT.relative_to(rm.ROOT)}")


if __name__ == "__main__":
    main()
