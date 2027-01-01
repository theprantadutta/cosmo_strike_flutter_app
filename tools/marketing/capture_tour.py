#!/usr/bin/env python3
"""Saves a screenshot for every `[SHOT] language/name` the screenshot tour logs.

Android: start it first, then open the app built with COSMO_SHOT_TOUR.
    python tools/marketing/capture_tour.py <adb serial> <output folder>
iOS simulator (Mac): pipe `flutter run` into it.
    flutter run -d <udid> --dart-define=COSMO_SHOT_ACK=<output folder>/ack --dart-define=... | python3 -u tools/marketing/capture_tour.py ios:<udid> <output folder>

Stops at `[SHOT] done`, or with Ctrl+C for the flight tour. See docs/store/SCREENSHOTS.md.
"""
import re
import struct
import subprocess
import sys
from pathlib import Path


def island(path):
    """The iPhone simulator sometimes draws a black Dynamic Island into the picture."""
    from PIL import Image

    with Image.open(path) as im:
        w, h = im.size
        if w < h * 2:  # iPad: no island
            return False
        im = im.convert("RGB")
        return any(im.getpixel((x, h // 2)) == (0, 0, 0) for x in (97, w - 98))


def main(target, dest):
    ios = target.startswith("ios:")
    log = None
    if ios:
        udid = target[4:]
        lines = sys.stdin
        (dest / "ack").unlink(missing_ok=True)
    else:
        adb = ["adb", "-s", target]
        subprocess.run(adb + ["logcat", "-c"], check=True)
        log = subprocess.Popen(adb + ["logcat", "-s", "flutter:I"], stdout=subprocess.PIPE, text=True, encoding="utf8", errors="replace")
        lines = log.stdout

    count = 0
    try:
        for line in lines:
            m = re.search(r"\[SHOT\] (\S+)", line)
            if not m:
                if ios:
                    print(line, end="", flush=True)  # keep overflow errors visible
                continue
            if m[1] == "done":
                break
            out = dest / f"{m[1]}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            if ios:
                for _ in range(4):  # retake while the picture is still held
                    subprocess.run(["xcrun", "simctl", "io", udid, "screenshot", str(out)], check=True, stderr=subprocess.DEVNULL)
                    if not island(out):
                        break
            else:
                out.write_bytes(subprocess.run(adb + ["exec-out", "screencap", "-p"], stdout=subprocess.PIPE, check=True).stdout)
            if ios:
                (dest / "ack").write_text(m[1])  # COSMO_SHOT_ACK: the game may go on
            count += 1
            w, h = struct.unpack(">II", out.read_bytes()[16:24])
            print(count, m[1], f"{w}x{h}", "" if w > h else "PORTRAIT: rotate the simulator to landscape",
                  "ISLAND: retake" if ios and island(out) else "", flush=True)
    except KeyboardInterrupt:
        pass
    finally:
        if log:
            log.terminate()
            subprocess.run(adb + ["shell", "input", "keyevent", "KEYCODE_HOME"])
        print(count, "pictures")


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
