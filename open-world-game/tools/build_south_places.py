#!/usr/bin/env python3
"""Builds what stands in the south: world/lands/sagar.* (Sagar City with its pier and the bridge to the island), raceway.* and
windmills.* (with the lighthouses and the top of the mountain), in the form that world/lands/region.gd reads.

Run:  python3 tools/build_south_places.py FOLDER [sagar] [raceway] [windmills]       (after build_south.py)
FOLDER holds the models that Sagar City is made of: city_pack.glb and shopping_centre.glb (CREDITS.md).
Parts whose name begins with "spin" turn about their own z axis. Alpha below 1 marks windows, which are lit at night.
"""
import os, sys
sys.argv, folder, wanted = sys.argv[:1], sys.argv[1], sys.argv[2:]
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from city_buildings import along_foot, buildings, photo, read, street_fronts
from import_vehicles import ball, reduce_, scene_of
from build_places import Kit, T, OUT, sheet, draw, palette, text, noise
from scipy.ndimage import map_coordinates
rng = np.random.default_rng(21)
P = np.fromfile(os.path.join(OUT, "south.bin"), "<f4").astype(float); CX0, CX1, CZ0, CZ1, LEVEL, MX, MZ, TOP, IX, IZ, _, BX0, BZ0, BX1, BZ1, RX, RZ, RY = P
H = np.fromfile(os.path.join(OUT, "heights.bin"), "<f4").reshape(1025, 769); ground = lambda x, z: float(map_coordinates(H, [[(z + 1024) / 4], [(x - 512) / 4]], order=1)[0])
PITCH = 65

def sign(words, back, ink, wide=4):
    im = Image.new("RGB", (T * wide, T), back); d = ImageDraw.Draw(im); size = 200
    while d.textlength(words, font=text(size)) > T * wide * .92: size -= 6
    d.rectangle((8, 8, T * wide - 9, T - 9), outline=ink, width=7); d.text((T * wide / 2, T / 2), words, ink, text(size), "mm"); return np.asarray(im.resize((T, T), Image.LANCZOS))

def common(k):
    k.layer("plain", palette()); k.layer("stone", draw(sheet((176, 170, 158), 5, 1), lambda d: [d.line(q, (146, 141, 131), 2) for q in ((0, 0, T, 0), (0, 0, 0, T), (0, T / 2, T, T / 2), (T / 2, 0, T / 2, T))]))
    k.layer("planks", draw(sheet((136, 104, 74), 7, 2), lambda d: [d.line((0, y, T, y), (88, 66, 46), 3) for y in range(0, T, 32)])); k.layer("roof", sheet((116, 118, 122), 7, 3))

def stand(k, house, pictures, at, w, d, towards, foot, most=1.9):
    """Sets up a house in a field of w x d metres, as large as it fits, at the side of the field that lies at the street."""
    if house["size"][0] > 60: house = capitol(house)
    P, size = house["P"], np.array(house["size"]); fits = lambda a, b: min(w / a, d / b, most); turn = fits(size[2], size[0]) > fits(size[0], size[2]) + .02; s = fits(size[2], size[0]) if turn else fits(size[0], size[2])
    if turn: P = np.stack([P[..., 2], P[..., 1], -P[..., 0]], -1); size = size[[2, 1, 0]]
    P = P * s + np.array(at) + [towards[0] * (w - size[0] * s) / 2, 0, towards[1] * (d - size[2] * s) / 2]
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); keep = ~((np.abs(n[:, 1]) > .9 * np.linalg.norm(n, axis=1)) & (P[..., 1].max(1) < at[1] + 1)); P, T, I = P[keep], house["T"][keep], house["I"][keep]
    for i in np.unique(I):
        photo(k, "photo%d" % i, pictures[i], i, i in ROOFS); t = I == i; k.tris(P[t], T[t], "photo%d" % i)
    print("%5.1f m high, %.2f x" % (size[1] * s, s), "x".join("%.0f" % (v * s) for v in size[[0, 2]]))
    if foot: along_foot(k, P, at[1], foot, rng)

def capitol(house):
    """The house with the golden dome, without its hill."""
    P = house["P"]; keep = (house["I"] == 82) | (P[..., 1].min(1) > 7) & (np.abs(P[..., 0]).max(1) < 20); q = P[keep].reshape(-1, 3); lo, hi = q.min(0), q.max(0)
    return dict(P=P[keep] - [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2], T=house["T"][keep], I=house["I"][keep], size=hi - lo)

def centre(k, path, x, y, z, most=5200):
    """The shopping centre: only what is seen from outside, in our own pictures."""
    P, _, M, _, materials, _ = read(path); name = [m[3] for m in materials]; keep = np.isin(M, [i for i, n in enumerate(name) if n not in ("material_24", "material_3", "material_8", "material_15", "material_20", "RAL_9011")]); P, M = P[keep], M[keep]
    q = P.reshape(-1, 3); q = q[:, [0, 2]]; mid = (q.min(0) + q.max(0)) / 2; size = np.ptp(q, axis=0); s = 50 / size[0]; P = (P - [mid[0], 0, mid[1]]) * s; F = np.arange(len(P) * 3).reshape(-1, 3); s = scene_of(P.reshape(-1, 3), F)
    seen = np.zeros(len(P), bool); n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    for w in ((1, 1, 1), (4, 1, 1), (1, 4, 1), (1, 1, 4)):
        c = np.einsum("k,tkc->tc", np.array(w) / sum(w), P)
        for v in ball(48, -.2):
            for side in (1, -1): seen |= s.run((c + n * side * .01).astype("f4"), np.tile(v.astype("f4"), (len(c), 1)), query="DISTANCE") > 200
    P, M, n = P[seen], M[seen], n[seen]; F = np.arange(len(P) * 3).reshape(-1, 3); one = np.zeros(len(P) * 3); got = []
    LOOK = {"material_17": ("clad", 5), "material_1": ("plain", 15), "Glass_-_Cognac": ("glass", 7.2), "material_23": ("glass", 7.2), "material_22": ("dark", 5), "material_19": ("dark", 5), "RAL_9010": ("dark", 5), "Kling_RAL_7034_PEB": ("roof", 6), "material_16": ("plain", 0), "material_25": ("plain", 0), "Kling_RAL_2003_VER": ("plain", 11), "material": ("plain", 1)}
    groups = {}
    for i in np.unique(M): groups.setdefault(LOOK.get(name[i], ("plain", 2)), []).append(i)
    for look, which in groups.items():
        t = np.isin(M, which); goal = max(int(most * t.sum() / len(M)), 30); p, nn, _, f = reduce_(P.reshape(-1, 3), np.repeat(n, 3, 0), np.zeros((len(P) * 3, 2)), one, F[t], goal, .002, .08); tri = p[f].astype(float); m = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); a = np.abs(m); flat = a[:, 1] > a[:, [0, 2]].max(1)
        if look[0] == "plain": uv = np.tile(np.array(k.plain(look[1])[:3])[None], (len(tri), 1, 1))
        else: u = np.where(flat[:, None], tri[..., 0], np.where((a[:, 0] > a[:, 2])[:, None], tri[..., 2], tri[..., 0])); v = np.where(flat[:, None], tri[..., 2], -tri[..., 1]); uv = np.dstack([u, v]) / look[1]
        k.tris(tri + [x, y, z], uv, look[0], solid=False); got.append(len(tri))
    print("shopping centre", len(seen), "->", int(seen.sum()), "->", sum(got))
    for a, w in ((-19, 12), (0, 26), (19, 12)): b = P.reshape(-1, 3); b = b[np.abs(b[:, 0] - a) < w / 2]; k.solid.append(walls(x + a, y, z + (b[:, 2].min() + b[:, 2].max()) / 2, w, float(b[:, 1].max()) - .8, np.ptp(b[:, 2]) - .4))

def walls(x, y, z, w, h, d):
    """The triangles of a box to bump into."""
    c = np.array([(a, b, e) for a in (-.5, .5) for b in (0, 1) for e in (-.5, .5)]) * [w, h, d] + [x, y, z]; return c[np.array([(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)])]

def centre_looks(k):
    lines = lambda c, l: draw(sheet(c, 4, 21), lambda d: [d.line(q, l, 2) for y in range(4) for q in ((0, y * 64, T, y * 64), (y % 2 * 64 + 32, y * 64, y % 2 * 64 + 32, y * 64 + 64), (y % 2 * 64 + 160, y * 64, y % 2 * 64 + 160, y * 64 + 64))])
    k.layer("clad", lines((104, 80, 62), (60, 46, 36))); k.layer("dark", lines((66, 68, 72), (38, 40, 44)))
    im = Image.new("RGB", (T, T), (70, 92, 104)); d = ImageDraw.Draw(im); m = Image.new("L", (T, T), 178); e = ImageDraw.Draw(m)
    for i in range(4):
        d.rectangle((i * 64, 0, i * 64 + 2, T), (40, 42, 46)); e.rectangle((i * 64, 0, i * 64 + 2, T), fill=255)
        for j in range(2):
            d.rectangle((i * 64, j * 128, i * 64 + 64, j * 128 + 3), (40, 42, 46))
            if (i + j) % 3: e.rectangle((i * 64 + 3, j * 128 + 4, i * 64 + 63, j * 128 + 127), fill=100)
    k.layer("glass", np.asarray(im), np.asarray(m) / 255.)
ROOFS = {1, 3, 5, 7, 9, 11}

def sagar():
    k = Kit(((CX0 + CX1) / 2, LEVEL, (CZ0 + CZ1) / 2)); common(k); Y = LEVEL
    street_fronts(k); centre_looks(k)
    for n, (w, b, i) in enumerate((("SAGAR CITY", (12, 60, 110), (255, 255, 255)), ("HOTEL SAGAR", (120, 20, 40), (255, 226, 160)), ("CHAI POINT", (220, 120, 20), (60, 20, 0)), ("BAZAAR MALL", (90, 24, 120), (255, 220, 60)), ("CINEMA", (20, 20, 26), (255, 70, 90)), ("SAMOSA KING", (240, 190, 30), (160, 20, 20)), ("METRO BANK", (10, 90, 70), (240, 250, 240)), ("SEA FUN PIER", (20, 130, 170), (255, 240, 120)))): k.layer("sign%d" % n, sign(w, b, i))
    def road(d): d.rectangle((9, 0, 12, T), (222, 220, 212)); d.rectangle((T - 13, 0, T - 10, T), (222, 220, 212)); [d.rectangle((T / 2 - 2, y, T / 2 + 1, y + 70), (226, 200, 90)) for y in (0, 128)]
    k.layer("road", draw(sheet((66, 67, 70), 4, 12), road))
    def board(x, y, z, w, h, n, turn=0.0):
        c, s = np.cos(turn), np.sin(turn); f = lambda a, b, e: (x + a * c + e * s, y + b, z - a * s + e * c); k.quad(f(-w / 2, 0, 0), f(w / 2, 0, 0), f(w / 2, h, 0), f(-w / 2, h, 0), "sign%d" % n, [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True)
    def post(x, z, y, w, h, n):
        """A big sign on two legs."""
        for a in (-w * .38, w * .38): k.box((x + a, Y, z), (.5, y, .5), "plain", color=1)
        k.box((x, Y + y, z), (w + .5, h + .5, .5), "plain", color=1, bottom=True); board(x, Y + y + .25, z + .27, w, h, n); board(x, Y + y + .25, z - .27, w, h, n, np.pi)
    # ---- the blocks: which of the houses of city_pack.glb stand on them, in the largest scale that fits
    houses, pictures = buildings(os.path.join(folder, "city_pack.glb"))
    whole, front_back, sides, quarters = [(0, 0, 48, 48)], [(0, 12.3, 48, 23.4), (0, -12.3, 48, 23.4)], [(-12.3, 0, 23.4, 48), (12.3, 0, 23.4, 48)], [(-12.3, 12.3, 23.4, 23.4), (12.3, 12.3, 23.4, 23.4), (-12.3, -12.3, 23.4, 23.4), (12.3, -12.3, 23.4, 23.4)]; three = [front_back[0]] + quarters[2:]
    BLOCKS = {(3, 2): (front_back, 20, 16), (4, 2): (whole, 14), (2, 2): (sides, 41, 49), (5, 2): (whole, 26), (3, 1): (front_back, 42, 39), (4, 1): (front_back, 45, 43), (3, 3): (sides, 36, 65), (4, 3): (whole, 37), (2, 3): (whole, 22), (5, 1): (front_back, 57, 69), (6, 2): (front_back, 54, 71), (1, 2): (sides, 56, 75),
        (1, 1): (whole, 4), (6, 3): (sides, 77, 81), (1, 3): (three, 84, 79, 92), (0, 0): (whole, 74), (1, 0): (whole, 63), (2, 0): (sides, 93, 97), (3, 0): (quarters, 130, 129, 120, 102), (4, 0): (three, 91, 117, 98), (5, 0): (whole, 27), (6, 0): (quarters, 124, 132, 127, 143), (7, 0): (sides, 87, 101), (7, 1): (quarters, 106, 115, 110, 138),
        (7, 2): (sides, 94, 88), (7, 3): (three, 121, 122, 137), (0, 1): (sides, 80, 85), (0, 2): (three, 86, 101, 124), (0, 3): (quarters, 135, 128, 143, 111), (1, 4): (front_back, 81, 116), (2, 4): (three, 84, 120, 115), (3, 4): (three, 122, 129, 130), (4, 4): (front_back, 75, 88), (5, 4): (quarters, 110, 124, 138, 117), (6, 4): (front_back, 108, 121), (7, 4): (three, 98, 137, 102)}
    PARKS = {(2, 1), (5, 3), (0, 4)}; GRAND = {4, 63, 74, 120, 124, 129, 130}; LOBBY = {20, 16, 14, 41, 49, 26, 42, 39, 45, 43, 36, 65, 37, 22, 57, 69, 54, 71, 56, 75, 91, 27}
    for i in range(8):
        for j in range(5):
            x, z = CX0 + (i + .5) * PITCH, CZ0 + (j + .5) * PITCH; k.node = "block%d%d" % (i // 2, j // 2)
            if (i, j) in PARKS: k.tube((x, Y, z), (x, Y + .8, z), 6, 6, "stone", 14); k.tube((x, Y + .8, z), (x, Y + 3, z), .7, .4, "stone", 8); k.tube((x, Y + 3, z), (x, Y + 3.4, z), 2.2, 2.4, "stone", 10); continue
            if (i, j) == (6, 1): k.node = "mall"; centre(k, os.path.join(folder, "shopping_centre.glb"), x, Y, z); k.node = "block30"; post(x - 14, z + 24.6, 4.2, 14, 3, 3); continue
            slots, *numbers = BLOCKS[i, j]
            for n, (a, b, w, d) in zip(numbers, slots): stand(k, houses[n], pictures, (x + a, Y, z + b), w, d, (np.sign(a), np.sign(b)), None if n in GRAND else "lobby" if n in LOBBY else "shops")
            if j == 4 and i in (1, 4, 6): post(x, z + 25, 4.6, 14, 2.6, 1)
    post(CX0 + 3.5 * PITCH, CZ0 + 2 * PITCH + 9.5, 5, 15, 3, 0)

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
    k.size = (512, 512); k.save("sagar", 6.0); print(len(k.layers), "pictures")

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
