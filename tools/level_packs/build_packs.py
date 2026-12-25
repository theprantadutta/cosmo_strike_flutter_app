"""Builds the downloadable level packs (levels 13+).

    python tools/level_packs/build_packs.py            # writes level_packs/
    python tools/level_packs/build_packs.py --publish  # ...and copies to the API repo

See README.md in this folder. After building, run
`flutter test test/level_pack_test.dart`: it reads every pack with the app's own
reader and flies every level.
"""
import base64
import hashlib
import json
import pathlib
import shutil
import sys

import art

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "level_packs"
API = ROOT.parent / "cosmo-strike-dotnet-api/src/CosmoStrike.Api/wwwroot/public/level-packs"


# ---- short names for writing scripts -------------------------------------------

def wave(d, shape, enemy, n, **k):
    return {"t": "wave", "d": d, "shape": shape, "enemy": enemy, "n": n, **k}


def new(d, shape, enemy, n, **k):
    """Opens a new section (HUD wave) once the field is clear."""
    return wave(d, shape, enemy, n, section=True, wait=True, **k)


def drop(d, kind, y=0.5):
    return {"t": "drop", "d": d, "kind": kind, "y": y}


def place(d, banner, duration=10, **k):
    return {"t": "setPiece", "d": d, "banner": banner, "duration": duration, **k}


BOSS = {"t": "boss"}


def atk(a, **k):
    return {"a": a, **k}


def level(name, sky, stats, boss, script, **k):
    hp, speed, fire, score, obstacles = stats
    bhp, interval, bullet, spray, aimed = boss
    return {"name": name, "sky": sky, "hpScale": hp, "speedScale": speed,
            "fireRateScale": fire, "scoreScale": score, "obstacles": obstacles,
            "boss": {"hp": bhp, "interval": interval, "bulletSpeed": bullet,
                     "spray": spray, "aimed": aimed},
            "script": script + [BOSS], **k}


def sky(landmark, ridge, a, b, **k):
    return {"landmark": landmark, "ridge": ridge, "a": a, "b": b, **k}


def rock(size="small"):
    small = size == "small"
    return {"image": f"terrain/obstacle_asteroid_{size}.png", "w": 40 if small else 72,
            "h": 40 if small else 72, "weight": 1, "hp": 2 if small else 5,
            "points": 25 if small else 60}


# ---- the areas -------------------------------------------------------------------
# Difficulty: L12 is hp 2.5 / speed 1.5 / fire 1.5. Each new area opens a touch
# softer than the last one ended, because it can be started without run upgrades.

FROST = {
    "id": "frost", "version": 1, "name": "FROZEN REACH", "ground": "ice", "ceiling": False,
    "starTint": "#D6F6FF", "extra": [rock("big")], "bossArt": "warden",
    "boss": {
        "name": "Frost Warden", "shieldPods": True,
        "phases": [
            {"until": 0.66, "attacks": [atk("shardRain", columns=5, waves=1), atk("aimedBurst")]},
            {"until": 0.33, "interval": 0.92, "pods": 2, "podsShield": True,
             "attacks": [atk("fan"), atk("shardRain", columns=5, waves=2)]},
            {"until": 0, "interval": 0.8, "move": "sweepVertical",
             "attacks": [atk("gridBeams", lanes=4), atk("shardRain", columns=5, waves=2),
                         atk("aimedBurst")]},
        ]},
    "levels": [
        level("COLD SILENCE", sky("frozenComet", "glaciers", "#8FE3FF", "#6E8BFF"),
              (2.3, 1.42, 1.38, 2.7, 3), (400, 1.6, 260, 13, 4), [
            wave(0.8, "vWedge", "wasp", 7, section=True),
            wave(3.2, "stream", "drone", 4, every=0.8, y=0.35),
            new(1.2, "wallWithGap", "dart", 8, gap=0.6),
            wave(3.0, "columnDive", "chevron", 6),
            drop(1.5, "weapon", 0.4),
            new(1.4, "ringSpinner", "saucer", 6),
            wave(3.0, "stream", "turret", 2, every=2.2),
            place(2.0, "ICE SHELF", 9, floor=2.6, scroll=1.3),
            wave(9.5, "pincer", "wasp", 8, section=True, drop="shield"),
            new(1.5, "escortConvoy", "beetle", 5, escort="gunship", bonus=400),
        ]),
        level("ICEBREAKER", sky("iceMoons", "glaciers", "#7CC8FF", "#5FE0D0", x=0.6),
              (2.45, 1.46, 1.42, 2.85, 3.5), (430, 1.5, 268, 14, 4), [
            wave(0.8, "serpentine", "chevron", 8, section=True),
            wave(3.0, "vWedge", "dart", 7, y=0.35),
            new(1.2, "pincer", "kamikaze", 6),
            wave(2.6, "stream", "crawler", 3, every=1.4),
            drop(1.4, "shield", 0.55),
            place(1.5, "BREAK THE ICE", 11, floor=3.0, scroll=1.6, mines=0.5, wait=True),
            wave(12.0, "wallWithGap", "wasp", 9, section=True, gap=0.35),
            new(1.6, "ambushRear", "chevron", 5, drop="x2"),
            wave(2.8, "ringSpinner", "saucer", 7),
            new(1.4, "columnDive", "drone", 7, drop="missiles"),
        ]),
        level("FROST WARDEN", sky("frostGate", "glaciers", "#A6F0FF", "#8A7BFF", scale=1.05),
              (2.6, 1.5, 1.46, 3.0, 4), (470, 1.42, 275, 15, 4), [
            wave(0.8, "wallWithGap", "chevron", 8, section=True, gap=0.5),
            wave(2.6, "serpentine", "wasp", 8),
            new(1.2, "escortConvoy", "beetle", 6, escort="gunship", bonus=450),
            wave(3.4, "stream", "turret", 3, every=1.8),
            drop(1.5, "weapon", 0.35),
            new(1.4, "pincer", "drone", 8),
            place(2.0, "WHITEOUT", 12, floor=3.1, scroll=1.7, mines=0.7),
            wave(13.0, "ringSpinner", "saucer", 8, section=True, drop="shield"),
            wave(2.6, "ambushRear", "kamikaze", 5),
            new(1.5, "wallWithGap", "mine", 9, gap=0.6),
        ]),
    ],
}

SOLAR = {
    "id": "solar", "version": 1, "name": "SOLAR FORGE", "ground": "lava", "ceiling": True,
    "starTint": "#FFE3C2", "extra": [rock()], "bossArt": "suneater",
    "boss": {
        "name": "Sun Eater",
        "phases": [
            {"until": 0.66, "attacks": [atk("echoRing", n=12), atk("aimedBurst")]},
            {"until": 0.33, "interval": 0.9,
             "add": {"shape": "serpentine", "enemy": "wasp", "n": 4, "y": 0.35, "spacing": 44, "bonus": 150},
             "attacks": [atk("dash"), atk("echoRing", n=14), atk("fan", spread=46)]},
            {"until": 0, "interval": 0.8, "move": "sweepVertical",
             "attacks": [atk("dash"), atk("spiral", arms=3, duration=1.5), atk("echoRing", n=14, rings=3)]},
        ]},
    "levels": [
        level("HEAT HAZE", sky("twinSuns", "volcanoes", "#FF9A4D", "#FF5F6A"),
              (2.5, 1.46, 1.42, 3.1, 3), (450, 1.52, 268, 14, 4), [
            wave(0.8, "columnDive", "dart", 7, section=True),
            wave(3.0, "stream", "kamikaze", 5, every=0.7),
            new(1.2, "vWedge", "beetle", 5),
            wave(3.0, "stream", "turret", 2, every=2.0, ceiling=True),
            drop(1.4, "weapon", 0.6),
            new(1.4, "serpentine", "saucer", 7),
            place(2.0, "LAVA TUBE", 10, floor=2.6, ceil=2.4, scroll=1.4),
            wave(10.5, "wallWithGap", "dart", 9, section=True, gap=0.4, drop="shield"),
            new(1.4, "pincer", "chevron", 8),
        ]),
        level("CORONA RUN", sky("flareSun", "volcanoes", "#FFB04D", "#FF6A3D", scale=1.05, y=0.46),
              (2.65, 1.5, 1.46, 3.25, 3.5), (480, 1.45, 275, 15, 4), [
            wave(0.8, "pincer", "wasp", 8, section=True),
            wave(2.8, "vWedge", "chevron", 7, y=0.6),
            new(1.2, "ringSpinner", "drone", 7),
            drop(1.4, "speed", 0.4),
            place(1.5, "CORONA RUN", 13, floor=3.0, ceil=2.8, scroll=1.8, mines=0.6, wait=True),
            wave(14.0, "escortConvoy", "beetle", 6, section=True, escort="gunship", bonus=450, drop="missiles"),
            wave(3.0, "stream", "turret", 3, every=1.6),
            new(1.4, "ambushRear", "chevron", 6, drop="x2"),
            wave(2.6, "wallWithGap", "wasp", 9, gap=0.65),
            new(1.4, "serpentine", "kamikaze", 7),
        ]),
        level("SUN EATER", sky("nova", "volcanoes", "#FFD070", "#E04A7A", scale=1.1, moment="battleFlash"),
              (2.8, 1.54, 1.5, 3.4, 4), (520, 1.38, 282, 16, 5), [
            wave(0.8, "ringSpinner", "saucer", 8, section=True),
            wave(2.8, "stream", "crawler", 4, every=1.3),
            new(1.2, "wallWithGap", "chevron", 9, gap=0.3),
            wave(2.6, "columnDive", "kamikaze", 7),
            drop(1.4, "shield", 0.5),
            new(1.4, "escortConvoy", "beetle", 6, escort="gunship", bonus=500),
            place(2.0, "FURNACE", 12, floor=3.1, ceil=2.9, scroll=1.7, mines=0.8),
            wave(13.0, "pincer", "drone", 8, section=True, drop="weapon"),
            wave(2.6, "vWedge", "wasp", 7, y=0.35),
            new(1.4, "wallWithGap", "mine", 9, gap=0.5),
        ]),
    ],
}

STORM = {
    "id": "storm", "version": 1, "name": "TEMPEST BELT", "ground": "cloud", "ceiling": False,
    "starTint": "#E2D8FF", "extra": [rock(), rock("big")], "bossArt": "stormray",
    "boss": {
        "name": "Storm Ray",
        "phases": [
            {"until": 0.66, "attacks": [atk("whip", duration=1.5), atk("aimedBurst")]},
            {"until": 0.33, "interval": 0.9, "move": "sweepVertical",
             "attacks": [atk("crossfire"), atk("whip", duration=1.7), atk("fan")]},
            {"until": 0, "interval": 0.8, "move": "sweepVertical",
             "attacks": [atk("gridBeams", lanes=4), atk("whip", duration=2.0, sway=40), atk("dash")]},
        ]},
    "levels": [
        level("STATIC", sky("stormGiant", "clouds", "#A78BFA", "#5FB8FF"),
              (2.7, 1.5, 1.46, 3.5, 3.5), (500, 1.46, 274, 15, 4), [
            wave(0.8, "serpentine", "dart", 8, section=True),
            wave(3.0, "ringSpinner", "wasp", 7),
            new(1.2, "columnDive", "saucer", 6),
            wave(2.8, "stream", "mine", 4, every=0.9),
            drop(1.4, "weapon", 0.5),
            new(1.4, "vWedge", "drone", 7),
            wave(3.0, "stream", "turret", 3, every=1.7),
            place(2.0, "TURBULENCE", 10, floor=2.8, scroll=2.0, mines=0.5),
            wave(10.5, "pincer", "chevron", 9, section=True, drop="shield"),
            new(1.4, "wallWithGap", "wasp", 9, gap=0.55),
        ]),
        level("THUNDERHEAD", sky("thunderhead", "clouds", "#8FA0FF", "#7A4FD0", scale=1.1, y=0.44, moment="battleFlash"),
              (2.85, 1.54, 1.5, 3.65, 4), (530, 1.4, 281, 16, 5), [
            wave(0.8, "wallWithGap", "kamikaze", 8, section=True, gap=0.45),
            wave(2.6, "vWedge", "wasp", 7, y=0.65),
            new(1.2, "escortConvoy", "beetle", 6, escort="gunship", bonus=500),
            wave(3.2, "ambushRear", "chevron", 5),
            drop(1.4, "missiles", 0.35),
            new(1.4, "ringSpinner", "saucer", 8),
            wave(2.8, "serpentine", "drone", 7),
            place(2.0, "EYE OF THE STORM", 13, floor=3.2, scroll=2.1, mines=0.9),
            wave(14.0, "columnDive", "chevron", 8, section=True, drop="shield"),
            new(1.4, "pincer", "kamikaze", 8, drop="x2"),
        ]),
        level("TEMPEST KING", sky("eclipse", "clouds", "#C08BFF", "#4F8CFF", scale=1.05),
              (3.0, 1.58, 1.54, 3.8, 4), (570, 1.34, 288, 17, 5), [
            wave(0.8, "pincer", "chevron", 9, section=True),
            wave(2.6, "stream", "gunship", 2, every=2.4, spread=0.3),
            new(1.2, "serpentine", "wasp", 9),
            wave(2.6, "stream", "turret", 3, every=1.5),
            drop(1.4, "shield", 0.6),
            new(1.4, "wallWithGap", "drone", 9, gap=0.35),
            wave(2.8, "ambushRear", "kamikaze", 6),
            new(1.4, "escortConvoy", "beetle", 6, escort="gunship", bonus=550, drop="weapon"),
            place(2.0, "LIGHTNING ALLEY", 12, floor=3.2, scroll=1.9, mines=1.0),
            wave(13.0, "ringSpinner", "saucer", 9, section=True),
            new(1.4, "columnDive", "dart", 9, drop="x2"),
        ]),
    ],
}

VOID = {
    "id": "void", "version": 1, "name": "VOID CITADEL", "ground": "void", "ceiling": True,
    "starTint": "#FFD6F1", "extra": [rock()], "bossArt": "emperor",
    "boss": {
        "name": "Void Emperor",
        "phases": [
            {"until": 0.7, "pods": 4, "podsShield": True,
             "attacks": [atk("whip", duration=1.5), atk("fan")]},
            {"until": 0.35, "interval": 0.9,
             "add": {"shape": "vWedge", "enemy": "drone", "n": 3, "spacing": 48, "bonus": 150},
             "attacks": [atk("gridBeams", lanes=4), atk("echoRing", n=14), atk("shardRain", columns=5, waves=2)]},
            {"until": 0, "interval": 0.76, "move": "sweepVertical",
             "attacks": [atk("gapRadial", n=22), atk("gridBeams", lanes=4), atk("spiral", arms=3, duration=1.7),
                         atk("dash")]},
        ]},
    "levels": [
        level("EVENT HORIZON", sky("galaxy", "spires", "#FF8AD8", "#7A5BFF", scale=1.2),
              (2.9, 1.54, 1.5, 3.9, 3.5), (470, 1.42, 280, 16, 5), [
            wave(0.8, "vWedge", "chevron", 7, section=True),
            wave(2.8, "columnDive", "drone", 7),
            new(1.2, "ringSpinner", "kamikaze", 7),
            wave(2.8, "stream", "turret", 3, every=1.6, ceiling=True),
            drop(1.4, "weapon", 0.45),
            new(1.4, "wallWithGap", "saucer", 8, gap=0.5),
            place(2.0, "GRAVITY WELL", 11, floor=2.9, ceil=2.7, scroll=0.7, mines=0.7),
            wave(12.0, "pincer", "wasp", 9, section=True, drop="shield"),
            wave(2.6, "stream", "crawler", 4, every=1.2),
            new(1.4, "serpentine", "chevron", 9),
        ]),
        level("THE CITADEL", sky("citadel", "spires", "#B08BFF", "#FF6AC0", scale=1.1, y=0.45, moment="battleFlash"),
              (3.05, 1.58, 1.54, 4.05, 4), (500, 1.36, 287, 17, 5), [
            wave(0.8, "escortConvoy", "beetle", 6, section=True, escort="gunship", bonus=550),
            wave(3.2, "serpentine", "wasp", 9),
            new(1.2, "pincer", "drone", 9),
            wave(2.6, "stream", "turret", 3, every=1.5),
            wave(2.0, "stream", "turret", 2, every=1.8, ceiling=True),
            drop(1.4, "shield", 0.5),
            place(1.5, "BREACH THE GATE", 13, floor=3.1, ceil=2.9, scroll=1.9, mines=0.8, wait=True),
            wave(14.0, "wallWithGap", "chevron", 9, section=True, gap=0.6, drop="missiles"),
            new(1.4, "ambushRear", "kamikaze", 6, drop="x2"),
            wave(2.6, "ringSpinner", "saucer", 9),
            new(1.4, "columnDive", "dart", 9),
        ]),
        level("VOID EMPEROR", sky("riftEye", "spires", "#FF9AE0", "#6A4FFF", scale=1.2, moment="battleFlash"),
              (3.2, 1.62, 1.58, 4.3, 4), (550, 1.3, 294, 18, 5), [
            wave(0.8, "ringSpinner", "saucer", 9, section=True),
            wave(2.6, "vWedge", "chevron", 7, y=0.35),
            new(1.2, "wallWithGap", "kamikaze", 9, gap=0.4),
            wave(2.6, "stream", "turret", 3, every=1.5),
            new(1.4, "escortConvoy", "beetle", 6, escort="gunship", bonus=600, drop="weapon"),
            wave(3.0, "ambushRear", "chevron", 6),
            drop(1.4, "shield", 0.5),
            new(1.4, "pincer", "drone", 9),
            place(2.0, "THRONE ROOM", 13, floor=3.2, ceil=3.0, scroll=2.0, mines=1.0),
            wave(14.0, "serpentine", "wasp", 10, section=True, drop="missiles"),
            wave(2.4, "columnDive", "kamikaze", 8),
            new(1.4, "wallWithGap", "mine", 10, gap=0.5, drop="life"),
        ]),
    ],
}

AREAS = [FROST, SOLAR, STORM, VOID]  # campaign order; append new areas here


def build(area, first, seed):
    kind = area["ground"]
    images = {
        "floor": art.ground(kind, seed), "floor_tall": art.ground(kind, seed, True),
        "obstacle": art.obstacle(kind), "boss": art.boss(area["bossArt"]),
    }
    biome = {"floor": "floor", "floorTall": "floor_tall", "floorHeight": 58,
             "starTint": area["starTint"],
             "obstacles": [{"image": "obstacle", "w": 48, "h": 66, "weight": 3,
                            "grounded": True}] + area["extra"]}
    if area["ceiling"]:
        images["ceiling"] = art.ground(kind, seed + 50)
        images["ceiling_tall"] = art.ground(kind, seed + 50, True)
        biome |= {"ceiling": "ceiling", "ceilingTall": "ceiling_tall", "ceilingHeight": 46}
    return images, {
        "id": area["id"], "version": area["version"], "engine": 1, "firstLevel": first,
        "name": area["name"], "biome": biome, "boss": {**area["boss"], "image": "boss"},
        "levels": area["levels"],
        "images": {k: base64.b64encode(v).decode() for k, v in images.items()},
    }


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir()
    preview = ROOT / "build/level_pack_art"
    preview.mkdir(parents=True, exist_ok=True)
    packs, first = [], 13
    for i, area in enumerate(AREAS):
        images, pack = build(area, first, 11 + i)
        for k, v in images.items():
            (preview / f"{area['id']}_{k}.png").write_bytes(v)
        raw = json.dumps(pack, separators=(",", ":")).encode()
        # The version is in the name, so old files can be cached forever.
        name = f"{area['id']}-v{area['version']}.json"
        (OUT / name).write_bytes(raw)
        packs.append({"id": area["id"], "version": area["version"], "engine": pack["engine"],
                      "firstLevel": first, "file": name, "sha256": hashlib.sha256(raw).hexdigest()})
        print(f"{name}: levels {first}-{first + 2}, {len(raw) // 1024} KB")
        first += len(area["levels"])
    (OUT / "manifest.json").write_text(json.dumps({"packs": packs}, indent=1), newline="\n")
    if "--publish" in sys.argv:
        API.mkdir(parents=True, exist_ok=True)
        for f in OUT.iterdir():
            shutil.copy2(f, API / f.name)
        print("copied to", API)


if __name__ == "__main__":
    main()
