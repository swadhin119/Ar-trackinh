#!/usr/bin/env python3
"""Builds the houses of Madrid: world/lands/madrid.*, whole houses of a downloaded old town (CREDITS.md) set up along the streets
that are there, a few towers behind them, and pavements around them in ground_map.png; trees that stood there are taken away.

Run:  python3 tools/build_madrid.py FOLDER       (after build_lands.py and build_south.py; FOLDER holds old_town.glb and city_pack.glb)
"""
import os, sys
sys.argv, folder = sys.argv[:1], sys.argv[1]
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_places import Kit, OUT, T, draw, palette, sheet
from city_buildings import along_foot, buildings, outline, photo, street_fronts
Image.MAX_IMAGE_PIXELS = None
rng = np.random.default_rng(12); load = lambda name, w: np.fromfile(os.path.join(OUT, name), "<f4").reshape(-1, w).astype(float)
H = load("heights.bin", 769); ground = lambda x, z: map_coordinates(H, [(np.asarray(z) + 1024) / 4, (np.asarray(x) - 512) / 4], order=1)
WAY = np.abs(np.frombuffer(open(os.path.join(OUT, "road_distance.bin"), "rb").read(), "<f2").reshape(2048, 1536, 2)[..., 0].astype(float)); to_way = lambda x, z: map_coordinates(WAY, [(np.asarray(z) + 1024) / 2 - .5, (np.asarray(x) - 512) / 2 - .5], order=1)
ROAD = load("madrid_road.bin", 3)[:, [0, 2]]
FREE = [(1428.8, -382.3, 24), (1424, -389, 24), (1365.2, -379.1, 20), (1369, -386, 18)]              # the bank and the shops (BankSites, BazaarSites)
KEEP = 11.2                                                                                          # metres from the middle of a street to a house
SCALE = {8: 2.2, 18: 2.1, 53: 2.0}; PLAIN = [3, 5, 6, 9, 10, 11, 12, 13, 14, 16, 19, 22, 23, 24, 25, 26, 27, 28, 29, 31, 32, 33, 34, 35, 36, 38, 40, 43, 44, 45, 46, 47, 48, 49, 51]
TOWERS = [(778, -712, 20, 2.0), (838, -742, 14, 1.9), (900, -752, 26, 2.1), (1470, -440, 16, 1.6)]   # x, z, number in city_pack.glb, scale

BARE = {6, 8, 57, 101}                                                                               # pictures of rough stone, on walls that nobody was to see

def backs(k):
    """Plaster with plain windows, 4 x 4 of them, for those walls."""
    im = Image.fromarray(np.asarray(Image.fromarray(sheet((158, 143, 118), 7, 6).astype("u1")).resize((512, 512), Image.BICUBIC))); d = ImageDraw.Draw(im); m = Image.new("L", (512, 512), 255); e = ImageDraw.Draw(m); r = np.random.default_rng(8)
    for y in range(0, 512, 128):
        d.rectangle((0, y, 512, y + 5), (176, 163, 140)); d.line((0, y + 6, 512, y + 6), (122, 110, 92), 2)
        for x in range(0, 512, 128):
            d.rectangle((x + 38, y + 28, x + 90, y + 108), (186, 176, 156)); d.rectangle((x + 34, y + 106, x + 94, y + 112), (130, 119, 101)); d.rectangle((x + 44, y + 34, x + 84, y + 102), (52, 62, 72)); e.rectangle((x + 44, y + 34, x + 84, y + 102), fill=80 if r.random() < .4 else 178)
            for q in ((x + 63, y + 34, x + 65, y + 102), (x + 44, y + 58, x + 84, y + 60)): d.rectangle(q, (196, 190, 176)); e.rectangle(q, fill=255)
    k.layer("backs", np.asarray(im), np.asarray(m) / 255.)

def main():
    k = Kit((1180, 13, -480)); houses, pictures = buildings(os.path.join(folder, "old_town.glb")); towers, others = buildings(os.path.join(folder, "city_pack.glb"))
    k.layer("plain", palette()); k.layer("stone", draw(sheet((128, 123, 114), 5, 1), lambda d: [d.line(q, (104, 100, 93), 2) for q in ((0, 0, T, 0), (0, 0, 0, T), (0, T / 2, T, T / 2), (T / 2, 0, T / 2, T))])); street_fronts(k); backs(k)
    taken = np.zeros((700, 920), bool); X0, Z0 = 700, -820                                            # m2 with a house, and a little around it
    def field(x, z, a, w, d, more=0.):
        u, v = np.meshgrid(np.linspace(-.5, .5, max(int(w / 2), 2)) * (w + more), np.linspace(-.5, .5, max(int(d / 2), 2)) * (d + more)); c, s = np.cos(a), np.sin(a); return x + u * c + v * s, z - u * s + v * c
    def fits(x, z, a, w, d, steep=6.5):
        p, q = field(x, z, a, w, d); i, j = (q - Z0).astype(int), (p - X0).astype(int)
        if i.min() < 0 or j.min() < 0 or i.max() >= 700 or j.max() >= 920 or taken[i, j].any() or to_way(p, q).min() < KEEP: return False
        return np.ptp(ground(p, q)) < steep and all(np.hypot(p - a_, q - b_).min() > r for a_, b_, r in FREE)
    plan = Image.new("L", (920, 700)); pen = ImageDraw.Draw(plan); used = {}; count = [0]
    def put(n, house, of, look, x, z, a, s, foot):
        w, h, d = np.array(house["size"]) * s; p, q = field(x, z, a, w, d, 3.); g = ground(p, q); near = to_way(p, q) < KEEP + 8; y = float(np.percentile(g[near] if near.any() else g, 30)); low = float(g.min()) - .6
        c, e = np.cos(a), np.sin(a); P = house["P"] * s; P = np.dstack([x + P[..., 0] * c + P[..., 2] * e, y + P[..., 1], z - P[..., 0] * e + P[..., 2] * c]); k.node = "houses%d%d" % ((x - 720) // 230, (z + 800) // 240)
        m = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); keep = ~((np.abs(m[:, 1]) > .9 * np.linalg.norm(m, axis=1)) & (P[..., 1].max(1) < y + 1))
        if look == "town":
            bare = keep & np.isin(house["I"], list(BARE)) & (np.abs(m[:, 1]) < .3 * np.linalg.norm(m, axis=1)); keep &= ~bare
            if bare.any(): along = np.stack([m[bare, 2], -m[bare, 0]], 1); along /= np.linalg.norm(along, axis=1)[:, None]; k.tris(P[bare], np.dstack([np.einsum("nij,nj->ni", P[bare][..., [0, 2]] - [x, z], along) / 13, (y - P[bare][..., 1]) / 13.6]), "backs")
        else: bare = np.zeros(len(P), bool)
        for i in np.unique(house["I"][keep]): t = keep & (house["I"] == i); photo(k, look + str(i), of[i], i, look == "photo" and i in (1, 3, 5, 7, 9, 11), look == "town"); k.tris(P[t], house["T"][t], look + str(i))
        if low < y - .1:                                                                               # down to the lowest ground
            for f, t in outline(P[keep | bare], y + .4): L = np.linalg.norm(t - f) / 3; k.quad((f[0], low, f[1]), (t[0], low, t[1]), (t[0], y + .5, t[1]), (f[0], y + .5, f[1]), "stone", [(0, (y - low) / 3), (L, (y - low) / 3), (L, 0), (0, 0)])
        if foot: along_foot(k, P[keep | bare], y, foot, rng)
        p, q = field(x, z, a, w, d, 5.); taken[(q - Z0).astype(int).clip(0, 699), (p - X0).astype(int).clip(0, 919)] = True; f = [(p[i, j] - X0, q[i, j] - Z0) for i, j in ((0, 0), (0, -1), (-1, -1), (-1, 0))]; pen.polygon(f, fill=255); taken[:] |= np.asarray(plan) > 0; used[n] = used.get(n, 0) + 1; count[0] += 1
    for x, z, n, s in TOWERS: put("tower%d" % n, towers[n], others, "photo", x, z, .3, s, "lobby")
    # the churches and the town hall first, then street front beside street front
    seg = np.roll(ROAD, -1, 0) - ROAD; way = np.arctan2(-seg[:, 1], seg[:, 0]); out = lambda i, side: np.array([-seg[i, 1], seg[i, 0]]) / np.hypot(*seg[i]) * side
    def beside(i, side, n, turns=(0, 1, 2, 3), shift=0.):
        s = SCALE.get(n, 1.9); size = np.array(houses[n]["size"]) * s
        for t in turns:
            w, d = (size[0], size[2]) if t % 2 == 0 else (size[2], size[0])
            for back in np.arange(KEEP + .3, KEEP + 9, 1.5): 
                p = ROAD[i] + out(i, side) * (back + d / 2); a = way[i] + t * np.pi / 2
                if fits(*p, a, size[0], size[2]): put(n, houses[n], pictures, "town", *p, a, s, "shops" if n not in SCALE and rng.random() < .4 else None); return w
        return 0
    N = len(ROAD); near = lambda x, z: int(np.argmin(np.hypot(ROAD[:, 0] - x, ROAD[:, 1] - z)))
    for n, x, z in ((8, 1190, -475), (18, 1190, -420), (53, 925, -620)):
        i0 = near(x, z); done = 0
        for k_ in range(0, 120, 3):
            for i in ((i0 + k_) % N, (i0 - k_) % N):
                for side in (1, -1): done = done or beside(i, side, n)
        print(n, "stands" if done else "found no room")
    for side in (1, -1):
        i = 0
        while i < N:
            order = sorted(PLAIN, key=lambda n: (used.get(n, 0), rng.random())); w = 0
            for n in order[:14]:
                w = beside(i, side, n, rng.permutation(4))
                if w: break
            i += 2 if not w else max(int(w / 2 / 2), 2)
    first = count[0]
    for _ in range(4000):                                                                             # the second row
        if count[0] >= 86: break
        i = rng.integers(N); n = min(rng.choice(PLAIN, 3), key=lambda n: used.get(n, 0)); s = 1.9; p = ROAD[i] + out(i, rng.choice([-1, 1])) * rng.uniform(40, 105); w, _, d = np.array(houses[n]["size"]) * s; a = way[i] + rng.integers(4) * np.pi / 2
        if fits(*p, a, w, d, 9.): put(n, houses[n], pictures, "town", *p, a, s, None)
    print(first, "houses at the streets,", count[0], "in all,", len(k.layers), "pictures"); k.size = (512, 256); k.save("madrid", 6.0)
    # ---- pavements, and no trees in the houses
    built = np.asarray(plan) > 0; away = distance_transform_edt(~built); z, x = np.mgrid[Z0:Z0 + 700, X0:X0 + 920]; soft = np.clip((9 - away + 3 * gaussian_filter(rng.normal(size=away.shape), 3)) / 3, 0, 1) * (to_way(x, z) > 4.5)
    file = os.path.join(OUT, "ground_map.png"); a = np.array(Image.open(file)); part = a[Z0 + 1024:Z0 + 1724, X0 - 512:X0 + 408].astype(float); stone = np.array([112, 106, 97.]) - 14 * ((np.minimum(x % 3, z % 3) < 1)[..., None]) + rng.normal(size=(700, 920, 1)) * 3; hard = part[..., 3] > 120; part[hard & (part[..., :3].mean(-1) > 115), :3] *= .72; m = np.where(hard, 0, soft)[..., None]
    part[..., :3] = part[..., :3] * (1 - m) + stone * m; part[..., 3] = np.where(m[..., 0] > .5, 255, part[..., 3]); a[Z0 + 1024:Z0 + 1724, X0 - 512:X0 + 408] = part.round().clip(0, 255).astype("u1"); Image.fromarray(a, "RGBA").save(file)
    plants = load("plants.bin", 6); i, j = (plants[:, 2] - Z0).astype(int), (plants[:, 0] - X0).astype(int); inside = (i >= 0) & (j >= 0) & (i < 700) & (j < 920); gone = inside.copy(); gone[inside] = away[i[inside], j[inside]] < 3; plants[~gone].astype("<f4").tofile(os.path.join(OUT, "plants.bin")); print(gone.sum(), "trees less")

main()
