#!/usr/bin/env python3
"""Builds what stands in the south: world/lands/sagar.* (Sagar City with its pier and the bridge to the island), raceway.* and
windmills.* (with the lighthouses and the top of the mountain), in the form that world/lands/region.gd reads.

Run:  python3 tools/build_south_places.py [sagar] [raceway] [windmills]       (after build_south.py)
Parts whose name begins with "spin" turn about their own z axis. Alpha below 1 marks windows, which are lit at night.
"""
import os, sys
sys.argv, wanted = sys.argv[:1], sys.argv[1:]
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_places import Kit, T, OUT, sheet, draw, palette, text, noise
from scipy.ndimage import map_coordinates
rng = np.random.default_rng(21)
P = np.fromfile(os.path.join(OUT, "south.bin"), "<f4").astype(float); CX0, CX1, CZ0, CZ1, LEVEL, MX, MZ, TOP, IX, IZ, _, BX0, BZ0, BX1, BZ1, RX, RZ, RY = P
H = np.fromfile(os.path.join(OUT, "heights.bin"), "<f4").reshape(1025, 769); ground = lambda x, z: float(map_coordinates(H, [[(z + 1024) / 4], [(x - 512) / 4]], order=1)[0])
PITCH = 65

def facade(wall, pane, frame, windows, seed, bands=None, balcony=None):
    """4 x 4 windows; windows: (x0, y0, x1, y1) of one, in shares of its field. Returns the picture and its alpha."""
    a = sheet(wall, 4, seed); r = np.random.default_rng(seed); im = Image.fromarray(a.clip(0, 255).astype("u1")); d = ImageDraw.Draw(im); m = Image.new("L", (T, T), 255); dm = ImageDraw.Draw(m); s = T / 4
    for j in range(4):
        if bands is not None: d.rectangle((0, j * s, T, j * s + s * .12), tuple(bands))
        for i in range(4):
            for x0, y0, x1, y1 in windows:
                q = (i * s + x0 * s, j * s + y0 * s, i * s + x1 * s, j * s + y1 * s); c = np.array(pane) * r.uniform(.8, 1.18); d.rectangle((q[0] - 2, q[1] - 2, q[2] + 2, q[3] + 2), tuple(frame)); h = int(q[3] - q[1])
                for y in range(h): d.line((q[0], q[1] + y, q[2], q[1] + y), tuple(int(v) for v in np.clip(c * (1.28 - .5 * y / max(h, 1)), 0, 255)))
                dm.rectangle(q, fill=90)
            if balcony is not None: d.rectangle((i * s + 3, j * s + s * .66, (i + 1) * s - 3, j * s + s * .92), tuple(balcony)); d.line((i * s + 3, j * s + s * .66, (i + 1) * s - 3, j * s + s * .66), (235, 235, 235), 2); d.rectangle((i * s + 3, j * s + s * .92, (i + 1) * s - 3, j * s + s), tuple(int(c * .55) for c in balcony)); dm.rectangle((i * s + 3, j * s + s * .66, (i + 1) * s - 3, j * s + s), fill=255)
    return np.asarray(im).astype(float), np.asarray(m) / 255.
def sign(words, back, ink, wide=4):
    im = Image.new("RGB", (T * wide, T), back); d = ImageDraw.Draw(im); size = 200
    while d.textlength(words, font=text(size)) > T * wide * .92: size -= 6
    d.rectangle((8, 8, T * wide - 9, T - 9), outline=ink, width=7); d.text((T * wide / 2, T / 2), words, ink, text(size), "mm"); return np.asarray(im.resize((T, T), Image.LANCZOS))

def common(k):
    k.layer("plain", palette()); k.layer("stone", draw(sheet((176, 170, 158), 5, 1), lambda d: [d.line(q, (146, 141, 131), 2) for q in ((0, 0, T, 0), (0, 0, 0, T), (0, T / 2, T, T / 2), (T / 2, 0, T / 2, T))]))
    k.layer("planks", draw(sheet((136, 104, 74), 7, 2), lambda d: [d.line((0, y, T, y), (88, 66, 46), 3) for y in range(0, T, 32)])); k.layer("roof", sheet((116, 118, 122), 7, 3))

def sagar():
    k = Kit(((CX0 + CX1) / 2, LEVEL, (CZ0 + CZ1) / 2)); common(k); Y = LEVEL
    full = [(.04, .06, .96, .94)]; pair = [(.1, .2, .46, .8), (.54, .2, .9, .8)]; one = [(.2, .18, .8, .78)]
    LOOKS = {"blue": facade((58, 74, 92), (74, 126, 168), (52, 64, 78), full, 1), "teal": facade((66, 86, 88), (70, 146, 146), (196, 204, 204), [(.05, .16, .95, .92)], 2), "dark": facade((34, 38, 46), (52, 66, 88), (22, 24, 30), full, 3),
        "gold": facade((120, 96, 62), (176, 140, 84), (92, 74, 50), full, 4), "white": facade((206, 204, 198), (84, 112, 136), (150, 150, 148), one, 5, balcony=(168, 184, 190)), "cream": facade((204, 186, 150), (78, 100, 118), (236, 228, 208), pair, 6, bands=(224, 212, 184)),
        "coral": facade((196, 118, 92), (74, 98, 118), (232, 220, 204), pair, 7, bands=(226, 206, 184)), "mint": facade((150, 186, 166), (76, 104, 120), (232, 236, 230), one, 8, balcony=(214, 222, 214)), "office": facade((172, 174, 174), (72, 104, 130), (120, 124, 126), [(0, .28, 1, .82)], 9), "brick": facade((142, 84, 64), (80, 98, 112), (214, 206, 192), one, 10, bands=(176, 160, 138))}
    for name, (a, m) in LOOKS.items(): k.layer(name, a, m)
    def shop(d):
        for i, c in enumerate(((196, 52, 44), (36, 92, 150), (226, 158, 34), (52, 120, 74))): d.rectangle((i * 64 + 5, 96, i * 64 + 59, 236), (88, 124, 142)); d.rectangle((i * 64 + 26, 96, i * 64 + 30, 236), (54, 60, 66)); d.rectangle((i * 64, 40, i * 64 + 63, 84), c); d.polygon([(i * 64 + 2, 84), (i * 64 + 62, 84), (i * 64 + 58, 104), (i * 64 + 6, 104)], tuple(int(v * .7) for v in c)); d.rectangle((i * 64 + 10, 54, i * 64 + 52, 68), (238, 234, 222))
    m = np.ones((T, T)); m[96:236] = .4; m[40:84] = .6; k.layer("shops", draw(sheet((190, 184, 172), 4, 11), shop), m)
    for n, (w, b, i) in enumerate((("SAGAR CITY", (12, 60, 110), (255, 255, 255)), ("HOTEL SAGAR", (120, 20, 40), (255, 226, 160)), ("CHAI POINT", (220, 120, 20), (60, 20, 0)), ("BAZAAR MALL", (90, 24, 120), (255, 220, 60)), ("CINEMA", (20, 20, 26), (255, 70, 90)), ("SAMOSA KING", (240, 190, 30), (160, 20, 20)), ("METRO BANK", (10, 90, 70), (240, 250, 240)), ("SEA FUN PIER", (20, 130, 170), (255, 240, 120)))): k.layer("sign%d" % n, sign(w, b, i))
    def road(d): d.rectangle((9, 0, 12, T), (222, 220, 212)); d.rectangle((T - 13, 0, T - 10, T), (222, 220, 212)); [d.rectangle((T / 2 - 2, y, T / 2 + 1, y + 70), (226, 200, 90)) for y in (0, 128)]
    k.layer("road", draw(sheet((66, 67, 70), 4, 12), road))
    grid = lambda v: max(round(v / 3.3), 1) / 4
    def block(at, size, layer, turn=0.0, top="roof", solid=True):
        """A box with whole windows."""
        x, y, z = np.array(size) / [2, 1, 2]; c, s = np.cos(turn), np.sin(turn); f = lambda a, b, e: (at[0] + a * c + e * s, at[1] + b, at[2] - a * s + e * c); o = rng.integers(0, 16) / 4
        for q, w in (([(-x, 0, z), (x, 0, z), (x, y, z), (-x, y, z)], size[0]), ([(x, 0, -z), (-x, 0, -z), (-x, y, -z), (x, y, -z)], size[0]), ([(x, 0, z), (x, 0, -z), (x, y, -z), (x, y, z)], size[2]), ([(-x, 0, -z), (-x, 0, z), (-x, y, z), (-x, y, -z)], size[2])):
            u, v = grid(w), (1 if layer == "shops" else grid(size[1])); k.quad(*[f(*c_) for c_ in q], layer, [(o, v), (o + u, v), (o + u, 0), (o, 0)], solid=solid)
        k.quad(f(-x, y, z), f(x, y, z), f(x, y, -z), f(-x, y, -z), top, tile=6.0, solid=solid)
    def extras(x, z, y, w, d):
        for _ in range(int(rng.integers(1, 4))): k.box((x + rng.uniform(-.3, .3) * w, y, z + rng.uniform(-.3, .3) * d), (rng.uniform(1.5, 3.5), rng.uniform(1, 2.2), rng.uniform(1.5, 3)), "plain", color=int(rng.choice([0, 1])), solid=False)
        if rng.random() < .4: k.tube((x, y, z), (x, y + rng.uniform(5, 11), z), .16, .05, "plain", 4, color=4, solid=False)
    def board(x, y, z, w, h, n, turn=0.0):
        c, s = np.cos(turn), np.sin(turn); f = lambda a, b, e: (x + a * c + e * s, y + b, z - a * s + e * c); k.quad(f(-w / 2, 0, 0), f(w / 2, 0, 0), f(w / 2, h, 0), f(-w / 2, h, 0), "sign%d" % n, [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True)
    glass, stony = ["blue", "teal", "dark", "gold", "office"], ["white", "cream", "coral", "mint", "brick"]
    def tower(x, z, w, d, h, look):
        block((x, Y, z), (w + 8, 7.0, d + 8), "shops", top="stone"); y, a, b = Y + 7, w, d; steps = int(rng.integers(1, 4)); part = (h - 7) / steps
        for i in range(steps): hh = round(part * (1.25 if i == 0 and steps > 1 else 1) / 3.3) * 3.3; block((x, y, z), (a, hh, b), look); y += hh; a, b = a * .8, b * .8
        k.box((x, y, z), (a * .5, 3.2, b * .5), "plain", color=1); extras(x, z, y, a, b); return y
    def house(x, z, w, d, h, look): block((x, Y, z), (w, 4.4, d), "shops", top="stone"); hh = round((h - 4.4) / 3.3) * 3.3; block((x, Y + 4.4, z), (w - .3, hh, d - .3), look); y = Y + 4.4 + hh; k.box((x, y, z), (w + .5, .5, d + .5), "plain", color=10, solid=False); extras(x, z, y + .5, w, d)
    PARKS = {(2, 1), (5, 3), (0, 4)}
    for i in range(8):
        for j in range(5):
            x, z = CX0 + (i + .5) * PITCH, CZ0 + (j + .5) * PITCH; k.node = "block%d%d" % (i // 2, j // 2); middle = 1 - (np.hypot((i - 3.5) / 4, (j - 2) / 3.4))
            if (i, j) in PARKS:
                k.tube((x, Y, z), (x, Y + .8, z), 6, 6, "stone", 14); k.tube((x, Y + .8, z), (x, Y + 3, z), .7, .4, "stone", 8); k.tube((x, Y + 3, z), (x, Y + 3.4, z), 2.2, 2.4, "stone", 10); continue
            if (i, j) == (3, 2):                                                                        # the twisted tower, the highest of all
                block((x, Y, z), (40, 9, 40), "shops", top="stone"); n = 46
                for f in range(n): a, b = f * .035, (f + 1) * .035; s = 25 - 9 * (f / n) ** 1.6; block((x, Y + 9 + f * 3.3, z), (s, 3.3, s), "blue", a, solid=f % 3 == 0 or f > n - 3); 
                y = Y + 9 + n * 3.3; k.tube((x, y, z), (x, y + .5, z), 9.5, 9.5, "plain", 20, color=1); k.tube((x, y + .52, z), (x, y + .54, z), 5, 5, "plain", 20, color=5, solid=False); k.tube((x, y + .55, z), (x, y + .57, z), 4.2, 4.2, "plain", 20, color=1, solid=False); board(x, Y + 5.6, z + 20.1, 20, 4, 0); continue
            if (i, j) == (6, 1):                                                                        # the mall
                block((x, Y, z), (50, 9, 50), "shops", top="roof"); block((x, Y + 9, z), (42, 6.6, 42), "teal"); [board(x + a, Y + 9.5, z + b, 24, 5, 3, t) for a, b, t in ((0, 25.1, 0), (25.1, 0, np.pi / 2), (-25.1, 0, -np.pi / 2), (0, -25.1, np.pi))]; continue
            if j == 4:                                                                                  # hotels at the sea
                if i in (1, 4, 6): h = tower(x, z - 6, 34, 17, (62, 76, 54)[(1, 4, 6).index(i)], ("white", "mint", "cream")[(1, 4, 6).index(i)]); board(x, Y + 7.2, z + 6.8, 22, 4, 1); k.box((x, Y, z + 15), (18, .35, 9), "plain", color=0); k.quad((x - 8, Y + .4, z + 18.6), (x + 8, Y + .4, z + 18.6), (x + 8, Y + .4, z + 11.4), (x - 8, Y + .4, z + 11.4), "plain", k.plain(12), solid=False)
                else:
                    for a in (-17, 0, 17): house(x + a, z + 12, 16, 22, rng.uniform(12, 22), stony[int(rng.integers(5))])
                    for a in (-12, 12): house(x + a, z - 14, 22, 20, rng.uniform(16, 30), stony[int(rng.integers(5))])
                continue
            u = rng.random()
            if middle > .3 and u < .75 or u < .2: tower(x, z, rng.uniform(24, 34), rng.uniform(24, 34), 34 + 105 * max(middle, 0) * rng.uniform(.7, 1.15), glass[int(rng.integers(5))])
            elif u < .6:
                for a in (-1, 1): tower(x + a * 13.5, z + a * 7, 15, 19, rng.uniform(26, 52), (glass + stony)[int(rng.integers(10))])
            else:
                for a in (-1, 1):
                    for b in (-1, 1): house(x + a * 13, z + b * 13, rng.uniform(20, 25), rng.uniform(20, 25), rng.uniform(11, 31), stony[int(rng.integers(5))])

    # signs on posts at the corners of the avenue
    k.node = "street_small"
    for i, n in ((1, 2), (3, 4), (5, 5), (7, 6)):
        for j in (1, 3): x, z = CX0 + i * PITCH + 8, CZ0 + j * PITCH + 8; k.tube((x, Y, z), (x, Y + 6, z), .14, .14, "plain", 6, color=1); k.box((x, Y + 5.4, z), (6.4, 1.8, .24), "plain", color=2, bottom=True, solid=False); board(x, Y + 5.5, z + .14, 6, 1.6, n); board(x, Y + 5.5, z - .14, 6, 1.6, n, np.pi)
    for i in range(1, 8):                                                                                # zebra crossings
        for j in range(5):
            x, z = CX0 + i * PITCH, CZ0 + j * PITCH
            for s in range(-3, 4): k.quad((x + s - .28, Y + .05, z + 8), (x + s + .28, Y + .05, z + 8), (x + s + .28, Y + .05, z + 5), (x + s - .28, Y + .05, z + 5), "plain", k.plain(0), solid=False)
    # ---- the sea front: a wall, benches, sunshades on the beach
    k.node = "front_small"; z = CZ1 + 33
    for x0 in range(int(CX0) - 12, int(CX1) + 12, 16):
        if abs(x0 + 8 - 1658) > 14 and abs(x0 + 8 - BX0 - 2) > 16: k.box((x0 + 8, Y - .2, z), (11, .8, .5), "stone")
        if x0 % 32 == 4 or x0 % 32 == 20: k.box((x0 + 4, Y, CZ1 + 26), (2.2, .45, .6), "planks", tile=2); k.box((x0 + 4, Y + .45, CZ1 + 26.3), (2.2, .5, .1), "planks", tile=2, solid=False)
    for n in range(46):
        x, z = rng.uniform(CX0, CX1), rng.uniform(CZ1 + 56, CZ1 + 84)
        if abs(x - 1658) < 14 or abs(x - BX0 - 8) < 16: continue
        y = ground(x, z); c = int(rng.choice([4, 5, 6, 0, 11])); k.tube((x, y, z), (x, y + 2.3, z), .04, .04, "plain", 4, color=0, solid=False, caps=False)
        for i in range(8): a, b = i * np.pi / 4, (i + 1) * np.pi / 4; q = [(x, y + 2.75, z), (x + 1.7 * np.cos(b), y + 2.15, z + 1.7 * np.sin(b)), (x + 1.7 * np.cos(a), y + 2.15, z + 1.7 * np.sin(a))]; k.tris([q, q[::-1]], [k.plain(c if i % 2 else 0)[:3]] * 2, "plain", solid=False)
        for a in (-1.3, 1.3): k.box((x + a, y + .15, z + .4), (.7, .18, 1.9), "plain", color=0, solid=False); k.quad((x + a - .35, y + .3, z - .5), (x + a + .35, y + .3, z - .5), (x + a + .35, y + .85, z - 1.1), (x + a - .35, y + .85, z - 1.1), "plain", k.plain(c), solid=False)
    # ---- the pier and its wheel
    k.node = "pier"; x, z0, z1 = 1658.0, CZ1 + 31, CZ1 + 190
    for z in np.arange(z0, z1, 26.5): k.quad((x - 8, Y + .02, z + 26.5), (x + 8, Y + .02, z + 26.5), (x + 8, Y + .02, z), (x - 8, Y + .02, z), "planks", tile=5)
    k.box((x, Y - .8, (z0 + z1) / 2), (16, .7, z1 - z0), "planks", bottom=True); k.box((x, Y - .8, z1 + 26), (56, .82, 52), "planks", tile=5, bottom=True)
    for z in np.arange(z0 + 24, z1, 14): [k.tube((x + s, -7, z), (x + s, Y - .8, z), .4, .4, "planks", 6, caps=False, solid=False) for s in (-6.5, 6.5)]
    for a in np.linspace(-25, 25, 5): [k.tube((x + a, -14, z1 + b), (x + a, Y - .8, z1 + b), .5, .5, "planks", 6, caps=False, solid=False) for b in (4, 26, 48)]
    for s in (-1, 1): k.box((x + s * 7.8, Y, (z0 + z1) / 2), (.16, 1.05, z1 - z0), "plain", color=0); k.box((x + s * 27.8, Y, z1 + 26), (.16, 1.05, 52), "plain", color=0)
    k.box((x, Y, z1 + 51.8), (56, 1.05, .16), "plain", color=0); [k.box((x + s * 18, Y, z1 + .1), (20, 1.05, .16), "plain", color=0) for s in (-1, 1)]
    for s in (-1, 1): k.box((x + s * 7, Y, z0 + 3), (1.2, 8, 1.2), "plain", color=6)
    k.box((x, Y + 6.6, z0 + 3), (15.2, 3.4, .8), "plain", color=6, bottom=True); board(x, Y + 6.8, z0 + 2.58, 14, 3, 7, np.pi); board(x, Y + 6.8, z0 + 3.42, 14, 3, 7)
    for n, (a, b, c) in enumerate(((-20, 9, 4), (-20, 17, 5), (-20, 25, 6), (20, 9, 11))): k.box((x + a, Y, z1 + b), (5, 2.8, 5), "plain", color=0); k.box((x + a, Y + 2.8, z1 + b), (6, .6, 6), "plain", color=c); board(x + a + (2.6 if a < 0 else -2.6), Y + 1.7, z1 + b, 4, 1, (2, 5, 2, 5)[n], np.pi / 2 if a < 0 else -np.pi / 2)
    hub = np.array([x + 4, Y + 30, z1 + 34.0]); R = 27
    for s in (-1, 1): [k.tube((hub[0] + a, Y, hub[2] + s * 5), hub + [0, 0, s * 2.2], .7, .4, "plain", 8, color=0) for a in (-11, 11)]
    k.node = "spinwheel"; k.hubs["spinwheel"] = hub; n = 20
    for i in range(n):
        a, b = i / n * 2 * np.pi, (i + 1) / n * 2 * np.pi; p = lambda t, r, z: hub + [r * np.cos(t), r * np.sin(t), z]
        for s in (-1.5, 1.5): k.tube(p(a, R, s), p(b, R, s), .22, .22, "plain", 4, color=0, caps=False, solid=False); k.tube(hub + [0, 0, s], p(a, R, s), .1, .1, "plain", 3, color=0, caps=False, solid=False)
        k.tube(p(a, R + 1.4, -1.5), p(a, R + 1.4, 1.5), 1.35, 1.35, "plain", 8, color=(4, 5, 6, 11, 7)[i % 5], solid=False, glow=i % 2 == 0); k.tube(p(a, R, -1.6), p(a, R, 1.6), .12, .12, "plain", 4, color=1, solid=False)
    k.tube(hub - [0, 0, 2.4], hub + [0, 0, 2.4], 1.3, 1.3, "plain", 10, color=4, solid=False)
    # ---- the bridge to the island
    k.node = "bridge"; a, b = np.array([BX0, BZ0 + 5]), np.array([BX1, BZ1 + 2]); L = np.hypot(*(b - a)); d = (b - a) / L; r = np.array([-d[1], d[0]]); n = 40; W = 6.4
    def deck(t, s, up=0.0): q = a + d * L * t + r * s; return np.array([q[0], (LEVEL + .06) * (1 - t) + (ground(*b) + .06) * t + 13 * np.sin(np.pi * np.clip(t * 1.0, 0, 1)) ** 1.4 + up, q[1]])
    for i in range(n):
        t, u = i / n, (i + 1) / n; v = [(0, u * L / 12), (0, t * L / 12), (1, t * L / 12), (1, u * L / 12)]
        k.quad(deck(u, -W), deck(t, -W), deck(t, W), deck(u, W), "road", v) if np.cross(deck(t, -W) - deck(u, -W), deck(t, W) - deck(t, -W))[1] > 0 else k.quad(deck(u, W), deck(t, W), deck(t, -W), deck(u, -W), "road", v[::-1][:0] or [(1, u * L / 12), (1, t * L / 12), (0, t * L / 12), (0, u * L / 12)])
        for s in (-1, 1):
            for in_ in (0, 1):
                o = s * (W - .3 * in_); q = [deck(t, o, -1.3 * (1 - in_)), deck(u, o, -1.3 * (1 - in_)), deck(u, o, .95), deck(t, o, .95)]; f = np.cross(q[1] - q[0], q[2] - q[0]) @ np.array([r[0], 0, r[1]]) * s * (1 - 2 * in_); k.quad(*(q if f > 0 else [q[1], q[0], q[3], q[2]]), "stone", tile=3.0, solid=in_ == 1)
            q = [deck(t, s * W, .95), deck(u, s * W, .95), deck(u, s * (W - .3), .95), deck(t, s * (W - .3), .95)]; k.quad(*(q if np.cross(q[1] - q[0], q[2] - q[0])[1] > 0 else q[::-1]), "plain", k.plain(0), solid=False)
        q = [deck(t, -W, -1.3), deck(u, -W, -1.3), deck(u, W, -1.3), deck(t, W, -1.3)]; k.quad(*(q if np.cross(q[1] - q[0], q[2] - q[0])[1] < 0 else q[::-1]), "stone", solid=False)
    for t in (.3, .7):
        foot = deck(t, 0); high = foot[1] + 40
        for s in (-1, 1): p = deck(t, s * 7.6); k.tube((p[0], -20, p[2]), (p[0], foot[1], p[2]), 1.5, 1.3, "stone", 8, caps=False); k.tube((p[0], foot[1], p[2]), (foot[0] + s * r[0] * 2.2, high, foot[2] + s * r[1] * 2.2), 1.3, .8, "stone", 8)
        k.tube(deck(t, -7.2, 3.0 + 14), deck(t, 7.2, 3.0 + 14), .8, .8, "stone", 6, solid=False); k.tube((foot[0], high, foot[2]), (foot[0], high + 2, foot[2]), .5, .5, "plain", 6, color=4, solid=False, glow=True)
        for m in range(1, 8):
            for w in (-1, 1):
                for s in (-1, 1): k.tube(deck(t + w * m * .026, s * 6.3, .5), (foot[0] + s * r[0] * 2.4, high - 1.5 - m * 1.2, foot[2] + s * r[1] * 2.4), .07, .07, "plain", 3, color=0, caps=False, solid=False)
    for t in (.12, .5, .88): p = deck(t, 0); k.tube((p[0], -20, p[2]), (p[0], p[1] - 1.2, p[2]), 2.2, 2.0, "stone", 10, caps=False)
    k.save("sagar", 6.0)

def raceway():
    k = Kit((RX, RY, RZ)); common(k); k.layer("banner", sign("SAGAR RACEWAY", (150, 16, 24), (255, 255, 255))); Y = RY
    c = np.full((T, T, 3), 236.0); q = (np.arange(T) // 32); c[(q[:, None] + q[None]) % 2 == 0] = 20; k.layer("check", c)
    z = RZ + 122; x = RX - 40; k.node = "gantry"
    for s in (-1, 1): k.box((x, Y, z + s * 8), (1, 7.5, 1), "plain", color=1)
    k.box((x, Y + 6.2, z), (1.2, 2.6, 17), "plain", color=2, bottom=True)
    for s in (-1, 1): p = [(x + s * .65, Y + 6.3, z + s * 8), (x + s * .65, Y + 6.3, z - s * 8), (x + s * .65, Y + 8.7, z - s * 8), (x + s * .65, Y + 8.7, z + s * 8)]; k.quad(*p, "banner", [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True)
    k.quad((x - 1.2, Y + .06, z + 3.4), (x + 1.2, Y + .06, z + 3.4), (x + 1.2, Y + .06, z - 3.4), (x - 1.2, Y + .06, z - 3.4), "check", [(0, 3), (1, 3), (1, 0), (0, 0)], solid=False)
    k.node = "stand"
    for x0 in (-95, -35, 25):
        for i in range(7): k.box((RX + x0 + 22, Y, z + 16 + i * 1.6), (52, .7 + i * .75, 1.6), "stone", top="stone"); 
        for i in range(7):
            for n in range(0, 25): 
                if rng.random() < .8: k.box((RX + x0 - 3 + n * 2.05, Y + .7 + i * .75, z + 16.2 + i * 1.6), (1.5, .4, .5), "plain", color=(4, 6, 5)[(n // 8) % 3], solid=False)
        for a in (-24, 0, 24): k.tube((RX + x0 + 22 + a, Y, z + 27.5), (RX + x0 + 22 + a, Y + 11, z + 27.5), .3, .3, "plain", 6, color=0)
        k.box((RX + x0 + 22, Y + 10.6, z + 21), (54, .35, 15), "plain", color=0, bottom=True); k.quad((RX + x0 + 49, Y + 10.6, z + 13.4), (RX + x0 - 5, Y + 10.6, z + 13.4), (RX + x0 - 5, Y + 12.6, z + 13.4), (RX + x0 + 49, Y + 12.6, z + 13.4), "banner", [(0, 1), (2, 1), (2, 0), (0, 0)], solid=False)
    k.node = "pits"
    for i in range(8): x0 = RX - 60 + i * 11; k.box((x0, Y, z - 22), (11, 5, 9), "plain", color=0, top="roof"); k.quad((x0 - 4.4, Y, z - 17.4), (x0 + 4.4, Y, z - 17.4), (x0 + 4.4, Y + 3.8, z - 17.4), (x0 - 4.4, Y + 3.8, z - 17.4), "plain", k.plain((4, 6, 5, 7, 11, 2, 9, 12)[i]), solid=False)
    k.node = "tyres_small"; race = [(225, 60), (60, 0), (30, -20), (205, -140), (-20, -150), (-90, -80), (-225, 40), (-170, 120)]
    for n, (a, b) in enumerate(race):
        way = np.array([a, b], float); out = way / max(np.hypot(*way), 1) * (13 if n not in (1, 2, 5) else -13)
        for i in range(-3, 4): p = way + out + np.array([-out[1], out[0]]) / 13 * i * 1.5; k.tube((RX + p[0], Y, RZ + p[1]), (RX + p[0], Y + 1.1, RZ + p[1]), .7, .7, "plain", 8, color=(4, 0)[i % 2])
    k.save("raceway", 5.0)

def windmills():
    k = Kit((2300, 20, 2000)); common(k); k.layer("stripes", draw(sheet((226, 222, 214), 3, 4), lambda d: d.rectangle((0, T / 2, T, T), (188, 32, 34)))); k.layer("top", sign("HIM PAHAD  212 m", (30, 60, 110), (255, 255, 255)))
    spots = [(2170, 2075), (2255, 2120), (2350, 2080), (2445, 2065), (2540, 2110), (2220, 1975), (3010, 2275), (3110, 2255)]
    for i, (x, z) in enumerate(spots):
        y = ground(x, z); k.node = "masts%d" % (i // 3); k.tube((x, y - 2, z), (x, y + 46, z), 1.7, .9, "plain", 10, color=0, caps=False); k.box((x, y + 45, z + .8), (2, 2.2, 5), "plain", color=0, bottom=True, solid=False)
        k.node = "spin%d" % i; hub = np.array([x, y + 46.1, z + 3.9]); k.hubs[k.node] = hub; k.tube(hub - [0, 0, .6], hub + [0, 0, .9], .9, .3, "plain", 8, color=0, solid=False)
        for b in range(3):
            a = b * 2 * np.pi / 3 + i * .5; u, v = np.array([np.cos(a), np.sin(a), 0]), np.array([-np.sin(a), np.cos(a), 0]); p = [hub + u * .5 - v * .5, hub + u * 5 - v * 1.4, hub + u * 23 - v * .25, hub + u * 23 + v * .15, hub + u * 3 + v * .7, hub + u * .5 + v * .5]
            for c, d in zip(range(1, 5), range(2, 6)): f = [p[0], p[c], p[d]]; k.tris([f, f[::-1]], [k.plain(0)[:3]] * 2, "plain", solid=False)
    def light(x, z, h):
        y = ground(x, z) - .5; k.node = "lighthouse%d" % x; k.tube((x, y, z), (x, y + 1.6, z), 5.5, 5.2, "stone", 14); k.tube((x, y + 1.6, z), (x, y + h, z), 3.4, 2.2, "stripes", 14, h / 3.02, caps=False); k.tube((x, y + h, z), (x, y + h + .5, z), 3.4, 3.4, "plain", 14, color=1); k.tube((x, y + h + .5, z), (x, y + h + 3.4, z), 1.7, 1.7, "plain", 10, color=13, glow=True, solid=False); k.tube((x, y + h + 3.4, z), (x, y + h + 5.4, z), 2.3, .1, "plain", 12, color=4, solid=False); k.box((x, y + 1.6, z - 3.5), (1.6, 2.6, .6), "plain", color=6, solid=False)
    light(1995, 2840, 26); light(3215, 2262, 22)
    k.node = "summit_small"; k.tube((MX, TOP, MZ + 6), (MX, TOP + 12, MZ + 6), .15, .08, "plain", 6, color=0); [k.quad(*(q if s > 0 else q[::-1]), "plain", k.plain(c), solid=False) for i, c in enumerate((11, 0, 7)) for s in (-1, 1) for q in [[(MX, TOP + 11.6 - (i + 1) * .8, MZ + 6), (MX + 3.6, TOP + 11.6 - (i + 1) * .8, MZ + 6), (MX + 3.6, TOP + 11.6 - i * .8, MZ + 6), (MX, TOP + 11.6 - i * .8, MZ + 6)]]]
    k.box((MX - 14, TOP, MZ - 10), (7.4, 3.2, .4), "plain", color=2, turn=.5); c, s = np.cos(.5), np.sin(.5); f = lambda a, b, e: (MX - 14 + a * c + e * s, TOP + b, MZ - 10 - a * s + e * c); k.quad(f(-3.5, 1.4, .22), f(3.5, 1.4, .22), f(3.5, 3, .22), f(-3.5, 3, .22), "top", [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True)
    k.save("windmills", 5.0)

for name in wanted or ["sagar", "raceway", "windmills"]: globals()[name]()
