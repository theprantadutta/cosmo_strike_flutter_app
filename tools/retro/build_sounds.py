"""One-voice phone beeps for Space Shooter Classic -> assets/audio/*.wav
Run from the app root:  python tools/retro/build_sounds.py
Everything is original: one square wave at a time, like an old handset buzzer.
"""
import wave
import numpy as np

SR = 22050
N = {n: i for i, n in enumerate('C C# D D# E F F# G G# A A# B'.split())}


def hz(note):
    return 0 if note == '-' else 440 * 2 ** ((N[note[:-1]] - 9) / 12 + int(note[-1]) - 4)


def tone(f0, sec, f1=None, vol=1.0, duty=.5, gate=1.0):
    n = int(SR * sec)
    if not f0:
        return np.zeros(n)
    f = np.linspace(f0, f1 or f0, n)
    ph = np.cumsum(f) / SR % 1
    s = np.where(ph < duty, 1.0, -1.0) - (2 * duty - 1)
    env = np.ones(n)
    on = int(n * gate); env[on:] = 0
    r = min(60, on // 4)
    if r:
        env[:r] = np.linspace(0, 1, r); env[on - r:on] = np.linspace(1, 0, r)
    return s * env * vol


def noise(sec, step=6, vol=1.0, seed=1):
    n = int(SR * sec); r = np.random.default_rng(seed)
    s = np.repeat(r.choice([-1.0, 1.0], n // step + 1), step)[:n]
    return s * np.linspace(1, 0, n) ** 1.5 * vol


def tune(text, beat, **k):
    """'C5 E5:2 -' = notes with lengths in beats."""
    k.setdefault('gate', .86)
    out = []
    for t in text.split():
        note, _, l = t.partition(':')
        out.append(tone(hz(note), beat * float(l or 1), **k))
    return np.concatenate(out)


def save(name, *parts, vol=.42):
    s = np.concatenate(parts)
    # the small-speaker sound: soften the very top and drop the bass
    s = np.convolve(s, [.25, .5, .25], 'same')
    lo = np.empty_like(s); acc = 0.0
    for i, v in enumerate(s):
        acc += (v - acc) * .035; lo[i] = acc
    s = s - lo
    s = s / max(1e-6, np.abs(s).max()) * vol
    with wave.open(f'assets/audio/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((s * 32767).astype('<i2').tobytes())


# --- menus ---
save('button_click', tone(1900, .018), tone(1250, .014), vol=.30)
save('power_on', tune('A5 E6 - B5 C#6:2 E5 A5:3', .075), vol=.34)  # our own tune
save('coin_collect', tune('B5 E6:2', .05))
save('power_up', tune('E5 A5 C#6 E6:2', .05))
save('level_up', tune('A5 A5 E6 - C#6 E6 A6:3', .06))
save('high_score', tune('E5 G5 C6 G5 C6 E6 C6 E6 G6:4', .065))
save('game_start', tune('G5 - G5 C6:2 E6:3', .07))
# --- flight ---
save('shoot', tone(1500, .045, 780, duty=.3), vol=.17)
save('missile', tone(300, .16, 900, duty=.3), noise(.16, 5, .7), vol=.34)
save('enemy_down', tone(900, .05, 420), noise(.07, 5, .8), vol=.32)
save('player_hit', tone(240, .07), tone(170, .10), noise(.06, 12), vol=.46)
save('pickup', tune('C6 E6 G6', .045))
save('graze', tone(2300, .025), vol=.20)
save('combo_up', tune('G5 B5 D6', .04), vol=.34)
save('combo_break', tune('D5 A#4 F4:2', .06), vol=.34)
save('meter_full', tune('E6 - E6 - E6:2 B6:2', .045))
save('formation_wipe', tune('C6 G5 C6 E6 G6:2', .05))
save('revive', tune('C5 E5 G5 C6 E6:3', .07))
save('level_clear', tune('C5 E5 G5 C6:2 G5 C6:4', .085))
save('game_over', tune('E5:2 D#5:2 D5:2 C#5:5', .10))
# --- bosses ---
save('boss_warn', *[np.concatenate([tone(740, .11), tone(523, .11)]) for _ in range(4)])
save('telegraph', tone(990, .05), tone(0, .03), tone(990, .05), tone(0, .03), tone(1320, .09), vol=.32)
save('boss_phase', tone(200, .2, 1100), tone(1100, .2, 300), noise(.15, 7))
save('beam_fire', *[tone(1200 - i * 40, .022, 700 - i * 25, duty=.25) for i in range(18)], noise(.2, 4, .5), vol=.34)
save('mortar', tone(1000, .22, 260), noise(.14, 12), vol=.34)
save('boss_down', noise(.22, 5), noise(.22, 9, seed=2), noise(.30, 15, seed=3), tune('C5 G5 C6 E6 G6:3', .06))

# --- the theme: an original march in A minor, one voice, 16 bars, seamless ---
A = 'A4 - A4 C5 E5:2 D5 C5   B4 - B4 D5 F5:2 E5 D5   C5 - C5 E5 A5:2 G5 E5   F5 E5 D5 C5 B4:2 E4:2 '
A2 = 'A4 - A4 C5 E5:2 D5 C5   B4 - B4 D5 F5:2 E5 D5   C5 E5 A5 E5 G5 E5 D5 B4   A4:2 E5 E5 A4:2 -:2 '
B = 'F5:2 F5 A5 C6:2 A5 F5   E5:2 E5 G5 B5:2 G5 E5   D5:2 D5 F5 A5:2 F5 D5   E5 F5 E5 D5 C5 B4 G#4 B4 '
B2 = 'F5:2 F5 A5 C6:2 A5 F5   G5:2 G5 B5 D6:2 B5 G5   A5 G5 E5 C5 D5 C5 B4 G4   A4 A4 E5 E5 A5:2 -:2 '
save('background_music', tune((A + A2 + B + B2) * 2, .135, gate=.62, duty=.5), vol=.26)
print('sounds done')
