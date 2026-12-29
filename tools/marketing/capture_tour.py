#!/usr/bin/env python3
"""Saves a screenshot for every `[SHOT] language/name` the screenshot tour logs.

    python tools/marketing/capture_tour.py <adb serial> <output folder>

Start it first, then open the app built with COSMO_SHOT_TOUR (docs/store/SCREENSHOTS.md).
Stops at `[SHOT] done`, or with Ctrl+C for the flight tour.
"""
import re
import subprocess
import sys
from pathlib import Path

serial, dest = sys.argv[1], Path(sys.argv[2])
adb = ["adb", "-s", serial]
subprocess.run(adb + ["logcat", "-c"], check=True)
log = subprocess.Popen(adb + ["logcat", "-s", "flutter:I"], stdout=subprocess.PIPE, text=True, encoding="utf8", errors="replace")
count = 0
try:
    for line in log.stdout:
        m = re.search(r"\[SHOT\] (\S+)", line)
        if not m:
            continue
        if m[1] == "done":
            break
        out = dest / f"{m[1]}.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(subprocess.run(adb + ["exec-out", "screencap", "-p"], stdout=subprocess.PIPE, check=True).stdout)
        count += 1
        print(count, m[1], flush=True)
finally:
    log.terminate()
    subprocess.run(adb + ["shell", "input", "keyevent", "KEYCODE_HOME"])
    print(count, "pictures")
