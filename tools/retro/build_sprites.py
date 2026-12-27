"""Draws every bundled gameplay sprite of Space Shooter Classic, one pixel per
LCD dot, into assets/game/.  Run from the app root:

    python tools/retro/build_sprites.py [--sheet out.png]

Colours are codes, not final colours: lib/game/lcd/ maps them to the theme.
  # ink   + dim   : light   , mist   - screen (opaque)   o accent   . transparent

Reading the screen at a glance: solid badge = take it, open outline or spikes =
danger, mist = scenery. Dangers and pickups get a one-dot clear edge.
"""
import math, os, random, sys
from PIL import Image, ImageDraw

OUT = 'assets/game/'
C = {'#': (255, 255, 255, 255), '+': (150, 150, 150, 255), ':': (84, 84, 84, 255),
     ',': (62, 62, 62, 255), '-': (0, 0, 0, 255), 'o': (255, 106, 60, 255), '.': (0, 0, 0, 0)}
INK, DIM, LIGHT, MIST, PAPER, HOT, CLEAR = (C[k] for k in '#+:,-o.')
made = {}


def rows(text):
    return [r.strip() for r in text.strip().splitlines()]


def mirror(top, odd=True):
    """Top half -> whole sprite (the last row is the middle one when odd)."""
    return top + (top[-2::-1] if odd else top[::-1])


def bitmap(r):
    w = max(map(len, r))
    im = Image.new('RGBA', (w, len(r)), CLEAR)
    for y, row in enumerate(r):
        for x, ch in enumerate(row):
            im.putpixel((x, y), C[ch])
    return im


def cleared(im):
    """One dot of empty screen around the shape, so scenery never touches it."""
    out = Image.new('RGBA', (im.width + 2, im.height + 2), CLEAR)
    for y in range(im.height):
        for x in range(im.width):
            if im.getpixel((x, y))[3]:
                for dx, dy in ((0, 1), (2, 1), (1, 0), (1, 2)):
                    out.putpixel((x + dx, y + dy), PAPER)
    out.alpha_composite(im, (1, 1))
    return out


EDGED = ('enemies/', 'bosses/', 'powerups/', 'terrain/obstacle_',
         'projectiles/bullet_enemy', 'projectiles/bullet_boss', 'projectiles/mortar')


def save(path, im):
    if path.startswith(EDGED) and not path.endswith('_sheet.png'):
        im = cleared(im)
    os.makedirs(os.path.dirname(OUT + path), exist_ok=True)
    im.save(OUT + path, optimize=True)
    made[path] = im


def strip(path, frames):
    if path.startswith(EDGED):
        frames = [cleared(f) for f in frames]
    w = max(f.width for f in frames); h = max(f.height for f in frames)
    w = h = max(w, h)
    im = Image.new('RGBA', (w * len(frames), h), CLEAR)
    for i, f in enumerate(frames):
        im.paste(f, (i * w + (w - f.width) // 2, (h - f.height) // 2))
    save(path, im)


# ---------------------------------------------------------------- player ----
# The Twin Engine from the logo, dot for dot.
SHIP = rows('''
....#########........
..###############....
....####.............
.....+#######........
..++++####--###......
##++######---####....
..++################.
...oo################
..++################.
##+++############....
..+++##########......
.....+#######........
....####.............
..###############....
....#########........''')
save('player/player_ship.png', bitmap(SHIP))
# The same ship in flight, smaller so there is room to slip between shots.
FLIGHT = rows('''
...######.....
.###########..
...+####......
++###--###....
.o############
++###+####....
...+####......
.###########..
...######.....''')
save('player/flight_ship.png', bitmap(FLIGHT))
strip('player/player_exhaust_sheet.png', [bitmap(rows(f)) for f in ('''
.......
..+.+oo
+.+.ooo
..+.+oo
.......''', '''
.......
.+.+.oo
..+.ooo
.+.+.oo
.......''', '''
.......
...+.oo
.+.+ooo
...+.oo
.......''')])

# --------------------------------------------------------------- enemies ----
E = {}
E['dart'] = mirror(rows('''
.......###
....#####.
..######..
.##--####+
#########+'''))
E['wasp'] = mirror(rows('''
......##..
...+++#...
....+##...
..#######.
.#--####+#
########..'''))
E['drone'] = rows('''
...###...
..#####..
.##---##.
##-ooo-##
##-ooo-##
.##---##.
..#####..
.#.###.#.
#.......#''')
E['beetle'] = mirror(rows('''
...#...#.....
....#...#....
...########..
..##########.
.###++##++###
##--########+
#-oo-#######+'''))
E['chevron'] = mirror(rows('''
.....###
...####.
.####...
####+...'''))
E['kamikaze'] = mirror(rows('''
.......###.
....#####..
..######+..
o##-###++++'''))
E['gunship'] = mirror(rows('''
......####....
...########...
.....+####....
..##########..
.####--######+
########--###+
###########oo+'''))
E['gunship'][0] = '..########....'
E['gunship'][-1] = '..########....'
E['crawler'] = rows('''
....######...
..####--####.
.############
#oo##########
.############
..+.++.++.+..
.##.##.##.##.
##.##.##.##..''')
E['saucer'] = rows('''
....####....
...#----#...
..########..
.##########.
#o##o##o##o#
.++++++++++.
...##..##...''')
E['turret'] = rows('''
###........
.####......
..#####....
....#####..
...#######.
..###oo####
..#########
.++++++++++
###########''')
SIZE = {}
for name, r in E.items():
    save(f'enemies/enemy_{name}.png', bitmap(r))
# The other half of the arcade two-step: row -> new row (mirrored rows follow).
STEP = {
    'dart': {0: '......###.', 3: '.##--####.', 4: '########+.'},
    'wasp': {0: '..........', 1: '...######.'},
    'drone': {7: '..#.#.#..', 8: '.#.....#.'},
    'beetle': {0: '.....#...#...', 1: '....#...#....'},
    'chevron': {0: '....###.', 3: '####....'},
    'kamikaze': {2: '..######++', 3: 'o##-###++.'},
    'gunship': {4: '.####--#####+.', 5: '########--###.', 6: '###########o+.'},
    'crawler': {6: '##.##.##.##..', 7: '.##.##.##.##.'},
    'saucer': {4: '##o##oo##o##', 6: '..##....##..'},
}
for name, new in STEP.items():
    r = list(E[name])
    for y, row in new.items():
        twin = len(r) - 1 - y
        if r[twin] == r[y]:
            r[twin] = row
        r[y] = row
    save(f'enemies/enemy_{name}_b.png', bitmap(r))
mine_a = bitmap(mirror(rows('''
....#....
.#.###.#.
..#####..
.###-###.
###-o-###''')))
strip('enemies/enemy_mine_sheet.png',
      [mine_a, mine_a.rotate(30), mine_a.rotate(45), mine_a.rotate(60)])

# ----------------------------------------------------------- projectiles ----
save('projectiles/bullet_player.png', bitmap(['######', '######']))
save('projectiles/bullet_player_heavy.png', bitmap(['.#######', '########', '.#######']))
save('projectiles/missile_player.png', bitmap(rows('''
#.......
+######.
o+######
+######.
#.......''')))
save('projectiles/beam_segment.png', bitmap(['########'] * 3))
# Hostile fire is always a pointed star with a hole, ours a solid dash.
save('projectiles/bullet_enemy.png', bitmap(rows('''
..o..
.ooo.
oo-oo
.ooo.
..o..''')))
save('projectiles/bullet_boss.png', bitmap(rows('''
...o...
..ooo..
.oo-oo.
oo---oo
.oo-oo.
..ooo..
...o...''')))
save('projectiles/mortar_shell.png', bitmap(rows('''
.....o.....
.o.ooooo.o.
..ooooooo..
.ooo---ooo.
.oo--o--oo.
ooo-ooo-ooo
.oo--o--oo.
.ooo---ooo.
..ooooooo..
.o.ooooo.o.
.....o.....''')))
save('enemies/shard_bomber.png', bitmap(rows('''
..........ooo
.......oooo..
.oooooooooo..
oo-oo-oo-oooo
.oooooooooo..
...+oo+oo....
....o..o.....''')))

# --------------------------------------------------------------- pickups ----
# Always the same solid badge with a light symbol: nothing hostile looks so.
GLYPH = {
    'shield': '#######|###...#|###...#|###...#|.##..#.|..#.#..|...#...',
    'life': '.##.##.|#######|#######|#######|.#####.|..###..|...#...',
    'bomb': '....#.#|...#.#.|..###..|.#####.|.#####.|.#####.|..###..',
    'x2': '.......|....###|#.#...#|.#..###|#.#.#..|....###|.......',
    'weapon': '...#...|..###..|.#####.|#######|..###..|..###..|..###..',
    'speed': '#..#...|##.##..|.##.##.|..##.##|.##.##.|##.##..|#..#...',
    'slowmo': '#######|.#...#.|.#####.|...#...|..#.#..|.#####.|#######',
    'magnet': '###.###|#.#.#.#|###.###|###.###|###.###|#######|.#####.',
    # Warp Escape only exists as Tactical Gear, not as a pickup.
    'warp': '.#####.|#.....#|#.###.#|#.#.#.#|#.#...#|#.####.|.#.....',
    'ghost': '..###..|.#####.|#.##.##|#.##.##|#######|#######|#.#.#.#',
    'missiles': '...#...|..###..|..#.#..|..###..|..###..|.#####.|##.#.##'}
for name, g in GLYPH.items():
    im = Image.new('RGBA', (11, 11), INK)
    for p in ((0, 0), (10, 0), (0, 10), (10, 10)):
        im.putpixel(p, CLEAR)
    for y, row in enumerate(g.split('|')):
        for x, ch in enumerate(row):
            if ch == '#':
                im.putpixel((x + 2, y + 2), PAPER)
    save(f'powerups/powerup_{name}.png', im)

# -------------------------------------------------------------------- fx ----
def burst(size, r, n, seed, core=0):
    im = Image.new('RGBA', (size, size), CLEAR)
    c = size // 2
    for i in range(n):
        a = i * 2 * math.pi / n
        for k, col in ((1.0, INK), (.58, DIM)):
            rr = r * k * (1.2 if i % 2 else 1)
            x, y = round(c + math.cos(a) * rr), round(c + math.sin(a) * rr)
            if 0 <= x < size and 0 <= y < size:
                im.putpixel((x, y), col)
    d = ImageDraw.Draw(im)
    if core:
        d.line((c - core, c, c + core, c), fill=HOT)
        d.line((c, c - core, c, c + core), fill=HOT)
        d.rectangle((c - core // 2, c - core // 2, c + core // 2, c + core // 2), fill=INK)
    return im

strip('fx/explosion_small_sheet.png', [burst(13, r, 10, i, c) for i, (r, c) in
      enumerate([(1, 1), (2, 2), (3, 2), (4, 1), (5, 0), (5.4, 0)])])
strip('fx/explosion_big_sheet.png', [burst(27, r, n, i, c) for i, (r, n, c) in
      enumerate([(2, 8, 2), (4, 10, 4), (6, 12, 5), (8, 14, 4), (9, 16, 2), (10, 16, 1), (11, 16, 0), (12, 16, 0)])])
strip('fx/hit_spark_sheet.png', [burst(7, r, 6, i, c) for i, (r, c) in enumerate([(1, 1), (2, 1), (3, 0), (3, 0)])])
strip('fx/muzzle_flash_sheet.png', [bitmap(rows(f)) for f in
      ('.#...\n##o..\n####.\n##o..\n.#...', '.....\n#o...\n###..\n#o...\n.....', '.....\n.....\n#....\n.....\n.....')])
strip('fx/warp_flash_sheet.png', [burst(17, r, 12, i, c) for i, (r, c) in enumerate([(1, 2), (3, 3), (5, 2), (6, 0), (7, 0)])])
strip('fx/combo_burst_sheet.png', [burst(17, r, 8, i) for i, r in enumerate([2, 4, 6, 7])])
im = Image.new('RGBA', (21, 15), CLEAR)
ImageDraw.Draw(im).ellipse((0, 0, 20, 14), outline=INK)
for y in range(15):
    for x in range(21):
        if im.getpixel((x, y))[3] and (x + y) % 3 == 0:
            im.putpixel((x, y), CLEAR)
save('fx/shield_bubble.png', im)

# --------------------------------------------------------------- terrain ----
W, H, BASE = 256, 64, 10   # BASE: the row of the solid (deadly) edge


def heights(kind, rng):
    h = [0.0] * W
    if kind == 'asteroid':
        for c, a, s in [(24, 9, .8), (61, 4, .5), (98, 7, .6), (140, 10, .7), (183, 5, .5), (222, 8, .7)]:
            for x in range(W):
                h[x] = max(h[x], a - min(abs(x - c), W - abs(x - c)) * s)
        n = 0
        for x in range(W):
            n = max(-1, min(2, n + rng.choice((-1, 0, 0, 1))))
            h[x] = max(0, h[x]) + n * (1 if x < W - 3 else 0)
    elif kind == 'city':
        x = 0
        while x < W:
            w = rng.choice((5, 7, 9, 12)); v = rng.choice((0, 2, 3, 5, 6, 8))
            for i in range(x, min(W, x + w)):
                h[i] = v
            if v > 5 and x + w // 2 < W:
                h[x + w // 2] = v + 2
            x += w + rng.choice((0, 1, 2))
    elif kind == 'hive':
        for x in range(W):
            h[x] = 3 + 4 * abs(math.sin(x * math.pi / 16)) + 2 * abs(math.sin(x * math.pi / 32 + 1))
    else:  # crystal
        x = 0
        while x < W:
            w = rng.choice((5, 7, 9, 11)); v = rng.choice((3, 5, 7, 10))
            for i in range(w):
                if x + i < W:
                    h[x + i] = max(0, v * (1 - abs(i - w // 2) / (w / 2)))
            x += w
    return [max(0, min(BASE, round(v))) for v in h]


def terrain(kind, seed):
    rng = random.Random(seed)
    h = heights(kind, rng)
    im = Image.new('RGBA', (W, H), CLEAR)
    for x in range(W):
        top = BASE - h[x]
        edge = max(top + 2, BASE - min(h[x - 1], h[(x + 1) % W]) + 1)
        for y in range(top, H):
            if y < edge:
                col = INK
            else:
                deep = y - top
                if kind == 'city':
                    col = LIGHT if (x % 4 == 1 and y % 3 == 0) else MIST if (x + y) % 2 and y % 3 else CLEAR
                elif kind == 'hive':
                    col = LIGHT if ((x + (y // 4 % 2) * 4) % 8 == 0 or y % 4 == 0) and rng.random() < .7 - deep * .03 else MIST if deep < 7 or (x + y) % 2 else CLEAR
                elif kind == 'crystal':
                    col = LIGHT if (x + deep) % 7 == 0 else MIST if (x - y) % 5 == 0 else CLEAR
                else:
                    r = rng.random(); fade = max(0, 1 - deep / 16)
                    col = LIGHT if r > .97 - .22 * fade else MIST if r > .78 - .4 * fade else CLEAR
            im.putpixel((x, y), col)
    return im


for kind, seed in (('asteroid', 5), ('city', 8), ('hive', 3), ('crystal', 11)):
    t = terrain(kind, seed)
    save(f'terrain/terrain_{kind}_floor.png', t)
    save(f'terrain/terrain_{kind}_floor_tall.png', t)
    if kind in ('asteroid', 'hive'):
        c = terrain(kind, seed + 40)
        save(f'terrain/terrain_{kind}_ceiling.png', c)
        save(f'terrain/terrain_{kind}_ceiling_tall.png', c)


def rock(n, seed):
    rng = random.Random(seed)
    im = Image.new('RGBA', (n, n), CLEAR); c = (n - 1) / 2
    wob = [rng.uniform(.8, 1) for _ in range(8)]
    for y in range(n):
        for x in range(n):
            a = (math.atan2(y - c, x - c) / (2 * math.pi) * 8) % 8
            r = c * (wob[int(a)] * (1 - a % 1) + wob[(int(a) + 1) % 8] * (a % 1)) + .3
            d = math.hypot(x - c, y - c)
            if d <= r:
                lit = (x - c) + (y - c)
                im.putpixel((x, y), INK if d > r - 1.3 or lit > c * .8 else DIM if lit > 0 and (x + y) % 2 else LIGHT)
    for _ in range(max(1, n // 6)):
        x, y = rng.randint(n // 4, n * 3 // 4), rng.randint(n // 4, n * 3 // 4)
        for dx, dy in ((0, 0), (1, 0), (0, 1)):
            im.putpixel((min(n - 1, x + dx), min(n - 1, y + dy)), INK)
    return im


save('terrain/obstacle_asteroid_big.png', rock(17, 4))
save('terrain/obstacle_asteroid_small.png', rock(10, 9))
save('terrain/obstacle_spike_plant.png', bitmap(rows('''
......#......
......#......
..#..###..#..
..##.#+#.##..
...###+###...
.#..##+##..#.
.##.##+##.##.
..####+####..
....##+##....
#...##+##...#
##.###+###.##
.#####+#####.
...###+###...
...###+###...
..####+####..
.#####+#####.''')))
save('terrain/obstacle_crystal.png', bitmap(rows('''
......#......
.....###.....
.....#-#.....
....##-+#....
....#--+#....
.#..#--+#....
###.#--+#..#.
#-#.#--+#.###
#-###--+#.#+#
#-+##--+###+#
#-+##--+##-+#
#-+##--+##-+#
#-+##--+##-+#
#############''')))

# ---------------------------------------------------------------- bosses ----
BW, BH = 50, 38


class Half:
    """Draws the upper half; finish() mirrors it so bosses are symmetric."""
    def __init__(self):
        self.im = Image.new('RGBA', (BW, BH), CLEAR); self.d = ImageDraw.Draw(self.im)
    def box(self, x0, y0, x1, y1, c=INK): self.d.rectangle((x0, y0, x1, y1), fill=c)
    def poly(self, pts, c=INK): self.d.polygon(pts, fill=c)
    def finish(self):
        top = self.im.crop((0, 0, BW, BH // 2))
        self.im.paste(top.transpose(Image.FLIP_TOP_BOTTOM), (0, BH // 2))
        return self
    def disc(self, cx, cy, r, c):
        for y in range(BH):
            for x in range(BW):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.im.putpixel((x, y), c)


def cores(b, cx, radii):
    for r, c in radii:
        b.disc(cx, (BH - 1) / 2, r, c)


# War Machine: reactor between two armoured jaws (design screen 10).
b = Half()
b.box(26, 11, 44, 18, DIM); b.box(29, 11, 31, 18, PAPER); b.box(37, 11, 39, 18, INK)
b.box(8, 4, 48, 12); b.box(11, 9, 43, 11, PAPER)
for x in range(12, 43, 5): b.box(x, 9, x + 2, 11, HOT)
b.box(2, 2, 36, 5, DIM); b.box(0, 4, 24, 5); b.box(4, 0, 13, 1); b.box(22, 0, 40, 2, HOT)
b.finish(); cores(b, 21, [(10.5, INK), (8.6, PAPER), (6.8, HOT), (4.8, PAPER), (2.9, INK)])
save('bosses/boss_war_machine.png', b.im)

# Dreadnought: a long battleship prow with stacked gun decks.
b = Half()
b.poly([(0, 19), (10, 12), (30, 9), (49, 9), (49, 19)])
b.poly([(16, 9), (24, 3), (42, 3), (46, 9)]); b.box(28, 0, 36, 2, DIM)
b.box(6, 6, 20, 7); b.box(2, 6, 6, 6, HOT); b.box(18, 7, 22, 10)
b.box(14, 14, 44, 14, PAPER)
for x in range(16, 44, 4): b.box(x, 14, x + 1, 14, HOT)
b.box(26, 5, 39, 6, PAPER); b.box(28, 5, 29, 6, INK); b.box(34, 5, 35, 6, INK)
b.box(44, 11, 49, 17, DIM); b.box(24, 11, 40, 11, DIM)
b.finish(); cores(b, 10, [(5, INK), (3.8, PAPER), (2.3, HOT)])
save('bosses/boss_dreadnought.png', b.im)

# Scout Leader: a small raider with one gun, the first boss anyone meets.
save('bosses/boss_scout.png', bitmap(mirror(rows('''
..............######......
...........##########.....
........#####++++####.....
.....########++++#####....
...######...########......
............#######.......
.........###########..##..
......##############..####
...##########oo##oo#######
.#######---#########++####
#######-ooo-########++####'''))))

# Hive Queen: segmented abdomen, mandibles, wings.
b = Half()
for i, (x, r) in enumerate([(40, 7), (32, 9), (23, 10)]):
    b.disc(x, 18.5, r, INK); b.disc(x, 18.5, r - 2, DIM if i % 2 else LIGHT); b.disc(x + 2, 18.5, r - 3, INK)
b.poly([(20, 10), (30, 0), (47, 0), (34, 9)]); b.poly([(28, 7), (33, 2), (41, 2), (33, 7)], LIGHT)
b.poly([(0, 14), (6, 8), (14, 10), (7, 11), (4, 16)])
b.disc(13, 18.5, 7, INK); b.disc(10, 15.5, 2.2, PAPER); b.disc(9.5, 15.5, 1.1, HOT)
b.box(18, 4, 19, 10); b.box(14, 3, 18, 4)
b.finish(); save('bosses/boss_hive_queen.png', b.im)

# Leviathan: a mechanical deep-space fish with a hinged jaw.
b = Half()
b.poly([(4, 13), (16, 6), (34, 7), (44, 15), (44, 19), (4, 19)])
b.poly([(18, 7), (26, 0), (33, 1), (30, 8)], DIM); b.poly([(42, 16), (49, 5), (49, 15), (45, 19), (42, 19)])
b.poly([(0, 18), (4, 13), (18, 17), (18, 19), (0, 19)], PAPER)
for x in range(2, 18, 4): b.poly([(x, 14 + x // 8), (x + 3, 14 + x // 8), (x + 1, 17)])
b.disc(15, 11, 2.6, PAPER); b.disc(15, 11, 1.2, HOT)
for x in range(23, 41, 5): b.box(x, 10, x, 18, PAPER); b.box(x + 2, 12, x + 3, 13, DIM)
b.finish(); save('bosses/boss_leviathan.png', b.im)

# Mothership: a wide saucer fortress with hangar lights.
b = Half()
b.poly([(0, 19), (6, 14), (18, 10), (36, 10), (46, 14), (49, 19)])
b.poly([(14, 10), (18, 4), (34, 4), (40, 10)], DIM); b.box(20, 1, 31, 4); b.box(25, 0, 26, 1, HOT)
for x in range(17, 38, 4): b.box(x, 6, x + 1, 7, PAPER)
b.box(6, 16, 45, 17, PAPER)
for x in range(7, 45, 4): b.box(x, 16, x + 1, 17, HOT)
b.box(10, 13, 38, 13, DIM); b.box(4, 11, 10, 12)
b.finish(); cores(b, 8, [(5, INK), (3.6, PAPER), (2, HOT)])
save('bosses/boss_mothership.png', b.im)

save('bosses/boss_pod_shield.png', bitmap(mirror(rows('''
..#####..
.#-----#.
#--###--#
#-#ooo#-#
#-#ooo#-#'''))))
save('bosses/boss_pod_escort.png', bitmap(mirror(rows('''
.....####
..#####..
.##--####
##-oo-##+
o#-oo-##+'''))))

if '--sheet' in sys.argv:
    s = 7
    x = y = rowh = 0
    sheet = Image.new('RGB', (1500, 1500), (176, 199, 140))
    ramp = {INK: (27, 49, 30), DIM: (69, 94, 56), LIGHT: (140, 163, 106), PAPER: (199, 215, 159), HOT: (178, 70, 20)}
    for p, im in made.items():
        if '_up' in p or '_down' in p or '_tall' in p: continue
        im = im.crop((0, 0, min(im.width, 100), min(im.height, 40)))
        o = Image.new('RGB', im.size, (176, 199, 140))
        for j in range(im.height):
            for i in range(im.width):
                c = im.getpixel((i, j))
                if c[3]: o.putpixel((i, j), ramp.get(c, (255, 0, 255)))
        o = o.resize((o.width * s, o.height * s), 0)
        if x + o.width > 1500: x = 0; y += rowh + 10; rowh = 0
        sheet.paste(o, (x, y)); x += o.width + 10; rowh = max(rowh, o.height)
    sheet.crop((0, 0, 1500, min(1500, y + rowh))).save(sys.argv[sys.argv.index('--sheet') + 1])
print(len(made), 'sprites')

# -------------------------------------------------------------- liveries ----
# Hull patterns: the same silhouette, a different paint job in LCD shades.
def livery(fn, frames=1, ship=SHIP, dx=0, dy=0):
    out = []
    for f in range(frames):
        im = bitmap(ship); src = im.copy()
        def solid(x, y): return 0 <= x < im.width and 0 <= y < im.height and src.getpixel((x, y))[3] > 0
        for y in range(im.height):
            for x in range(im.width):
                c = src.getpixel((x, y))
                if c[3] and c != PAPER:
                    edge = not all(solid(x + i, y + j) for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                    im.putpixel((x, y), fn(x + dx, y + dy, edge, f) or INK)
        out.append(im)
    return out


def body(y): return 3 <= y <= 11


PATTERNS = {
    'aurum': (lambda x, y, e, f: PAPER if y in (6, 8) and 4 < x < 17 else HOT if y == 7 and x > 2 else None, 1),
    'vanta': (lambda x, y, e, f: INK if e else PAPER, 1),
    'redline': (lambda x, y, e, f: PAPER if body(y) and not e and (x + abs(y - 7)) % 5 == 0 else None, 1),
    'glacier': (lambda x, y, e, f: LIGHT if not e and (x + y) % 2 else None, 1),
    'solstice': (lambda x, y, e, f: None if x + y > 15 or e else DIM if x + y < 15 else PAPER, 1),
    'viridian': (lambda x, y, e, f: DIM if not e and (x + abs(y - 7)) % 4 < 2 else None, 1),
    'ionic': (lambda x, y, e, f: PAPER if x + abs(y - 7) == 2 + f * 4 and not e else DIM if not e and y in (6, 8) else None, 6),
    'prism': (lambda x, y, e, f: [None, DIM, LIGHT, DIM][((x - f) // 2) % 4] if not e else None, 8),
}
for name, (fn, n) in PATTERNS.items():
    for prefix, fr in (('livery', livery(fn, n)), ('flight', livery(fn, n, FLIGHT, 4, 3))):
        w, h = fr[0].size
        sheet = Image.new('RGBA', (w * n, h), CLEAR)
        for i, f in enumerate(fr):
            sheet.paste(f, (i * w, 0))
        save(f'player/{prefix}_{name}.png', sheet)

# ------------------------------------------------------------- menu icons ----
# '#' ink, '+' half ink, 'o' paper
ICONS = {
    'coin': ['..#####..', '.#ooooo#.', '#oo###oo#', '#oo#ooo+#', '#oo#ooo+#', '#oo#ooo+#', '#oo###o+#', '.#ooo++#.', '..#####..'],
    'gem': ['.........', '..#####..', '.#o#o#+#.', '#########', '#oo#o#++#', '.#o#o#+#.', '..#o#+#..', '...###...', '....#....'],
    'star': ['....#....', '....#....', '...###...', '#########', '.#######.', '..#####..', '..#####..', '.##...##.', '.#.....#.'],
    'medal': ['#.#...#.#', '.#.#.#.#.', '..#.#.#..', '...###...', '..#ooo#..', '.#oo#oo#.', '.#o###o#.', '.#oo#oo#.', '..#####..'],
}
for name, rows in ICONS.items():
    im = Image.new('RGBA', (len(rows[0]), len(rows)), CLEAR)
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c != '.':
                im.putpixel((x, y), {'#': INK, '+': DIM, 'o': PAPER}[c])
    save(f'ui/{name}.png', im)
