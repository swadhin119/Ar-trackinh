#!/usr/bin/env python3
"""Doubles the lands beyond the tunnel: adds the south, x 512 to 3584 and z 1024 to 3072, to the files that build_lands.py wrote
for the north (z -1024 to 1024). A pass through the mountains, a coast road, Sagar City by the sea, a snowy mountain with a road to
its top, a raceway, fields of flowers and an island.

Run:  python3 tools/build_south.py NORTH        NORTH is a folder with heights.bin, road_distance.bin, plants.bin, jungle.bin,
                                                lamps.bin, houses.bin, ground_map.png and normals.png as build_lands.py and
                                                fix_lands.py left them (before this tool changed them)
      python3 tools/build_south_places.py       then import with Godot
Writes the same files in world/lands/, twice as deep, and south_road.bin (the closed coast road) and south.bin (numbers: see PLACES).
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter, map_coordinates
Image.MAX_IMAGE_PIXELS = None
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "world", "lands")
X0, X1, Z0, ZM, Z1, STEP = 512, 3584, -1024, 1024, 3072, 4; W, D = (X1 - X0) // STEP + 1, (Z1 - Z0) // STEP + 1; HALF = (ZM - Z0) // STEP
rng = np.random.default_rng(11)
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
exec(open(os.path.join(HERE, "build_world.py")).read().split("# ------------------------------------------------------------------ heights")[1].split("def natural")[0])      # perlin(), eroded()
exec("def spline" + open(os.path.join(HERE, "build_lands.py")).read().split("def spline")[1].split("def centred")[0])                                                           # spline(), even(), run_mean()
X, Z = np.meshgrid(np.arange(W) * STEP + float(X0), np.arange(D) * STEP + float(Z0))
def at(grid, x, z, order=1): x, z = np.asarray(x, float), np.asarray(z, float); return map_coordinates(grid, [np.atleast_1d(z - Z0) / STEP, np.atleast_1d(x - X0) / STEP], order=order, mode="nearest").reshape(x.shape)
def box(x, z, x0, x1, z0, z1): return np.hypot(np.maximum(np.maximum(x0 - x, x - x1), 0), np.maximum(np.maximum(z0 - z, z - z1), 0))
def dist(path, x, z, most=600):
    d, i = cKDTree(path[:, :2]).query(np.c_[x.ravel(), z.ravel()], distance_upper_bound=most); i = np.minimum(i, len(path) - 1); return np.where(np.isinf(d), 1e6, d).reshape(x.shape), path[i, 2].reshape(x.shape), i.reshape(x.shape)

# ------------------------------------------------------------------ where things are
CITY = (1560, 2080, 1965, 2290); LEVEL = 6.0; PITCH = 65        # 8 x 5 blocks; its streets are the lines of this grid
MOUNT = (2800.0, 1640.0, 400.0, 235.0)                          # x, z, reach, height
ISLAND = (1950.0, 2800.0, 118.0)
BRIDGE = (1885.0, 2290.0, 1932.0, 2705.0)                       # from the sea front to the island: x, z, x, z
RACE = (1110.0, 1690.0)
FLOWERS = (2065, 2390, 1330, 1930)
coast = lambda x: 2395 + smooth(120, 420, box(x, 0, CITY[0], CITY[1], -1, 1)) * (70 * np.sin(x / 210 + .6) + 38 * np.sin(x / 83 + 2)) - 60 * smooth(2350, 2700, x)

# ------------------------------------------------------------------ the shape of it
north = np.fromfile(os.path.join(sys.argv[1], "heights.bin"), "<f4").reshape(HALF + 1, W).astype(float)
hills = eroded(X / 240 + 3, Z / 240 + 9, 6); ridge = np.clip(eroded(X / 330 + 1.3, Z / 330 + 8.1, 8) + .55, 0, None)
H = 11 + 9 * hills + 5 * perlin(X / 85, Z / 85 + 2)[0]
side = np.minimum(X - X0, X1 - X) + 60 * perlin(X / 170 + 2, Z / 170 + 9)[0]; H = H + smooth(190, 0, side) * (45 + 170 * ridge)            # mountains west and east
r = np.hypot(X - MOUNT[0], Z - MOUNT[1]); a = np.arctan2(Z - MOUNT[1], X - MOUNT[0]); reach = MOUNT[2] * (1 + .10 * np.sin(3 * a + 1) + .06 * np.sin(5 * a)); q = np.clip(1 - r / reach, 0, 1)
H = H + MOUNT[3] * (q ** 1.12) * (1 + .20 * eroded(X / 95, Z / 95 + 3, 7) * smooth(0, .2, q))
H = np.where(Z > ZM, H, 0); away = Z - ZM; edge = np.repeat(north[-1:], D, 0)
for k, far in ((3, 24), (8, 70), (20, 160)): t = smooth(far * .3, far, away); edge = edge * (1 - t) + gaussian_filter(edge, (0, k)) * t
t = smooth(10, 235, away + 40 * perlin(X / 120, Z / 120 + 4)[0] * smooth(0, 80, away)); H = np.where(away > 0, edge * (1 - t) + H * t + 17 * eroded(X / 62, Z / 62, 6) * smooth(4, 50, away) * smooth(260, 130, away), 0)
d = Z - coast(X); cliff = smooth(2420, 2650, X) * smooth(3500, 3300, X) * .9
land = np.maximum(H, 2.2); beach = 3.0 - 3.0 * smooth(-60, 0, d)
w = smooth(-150, -22, d); shore = land * (1 - w) + beach * w; rock = land * (1 - smooth(-26, 0, d)) + 0 * d; S_ = shore * (1 - cliff) + np.maximum(rock, (13 + 5 * perlin(X / 30, Z / 30)[0]) * smooth(4, -14, d)) * cliff
sea = -.055 * np.clip(d, 0, 80) - 9 * smooth(60, 260, d) - 9 * smooth(200, 600, d); H = np.where(d > 0, sea, S_)
H = np.where((d < -8) & (Z > 2100), np.maximum(H, 1.4), H)                                                          # nothing but the sea lies below its level
u = np.hypot(X - ISLAND[0], Z - ISLAND[1]) / (ISLAND[2] * (1 + .13 * np.sin(2 * np.arctan2(Z - ISLAND[1], X - ISLAND[0]) + 2) + .07 * np.sin(5 * np.arctan2(Z - ISLAND[1], X - ISLAND[0]))))
isle = np.where(u < 1, 3.2 * smooth(1, .82, u) + 13 * smooth(.55, .1, np.hypot(X - ISLAND[0] - 45, Z - ISLAND[1] - 40) / ISLAND[2]), -21 * smooth(1, 1.9, u)); H = np.where(u < 1.9, np.maximum(isle, np.where(u < 1, -99, H)), H)
H[:HALF + 1] = north
w = 1 - smooth(6, 110, box(X, Z, CITY[0] - 14, CITY[1] + 14, CITY[2] - 14, CITY[3] + 34)); w = np.where(d > -62, w * smooth(-46, -66, d - 0), w); H = np.where(Z > ZM, H * (1 - w) + LEVEL * w, H)

# ------------------------------------------------------------------ roads
paved, taken = [], np.full(X.shape, 1e9)
def level_out(path, flat=6.5, soft=30):
    global H, taken
    d, y, _ = dist(path, X, Z, 60); w = (1 - smooth(flat, soft, d)) * smooth(3, 12, taken); H = H * (1 - w) + y * w; taken = np.minimum(taken, np.where(w > 0, d, 1e6))
near = lambda path, x, z: path[np.hypot(path[:, 0] - x, path[:, 1] - z).argmin()]
front = CITY[3]
loop = even(spline([(1985, 1262), (1700, 1290), (1380, 1300), (1040, 1330), (800, 1470), (742, 1720), (800, 1990), (985, 2160), (1230, 2235), (1430, 2283), (1560, front), (1690, front), (1820, front), (1950, front), (2080, front), (2230, 2268), (2420, 2215), (2650, 2185), (2900, 2190), (3130, 2130), (3290, 1960), (3345, 1740), (3310, 1490), (3160, 1290), (2900, 1212), (2560, 1205), (2250, 1240)], True), True)
hy = at(gaussian_filter(H, 5), *loop.T); hy = np.where(abs(loop[:, 1] - front) < 3, LEVEL, hy); w = np.exp(-(box(loop[:, 0], loop[:, 1], *CITY) / 120) ** 2); hy = np.clip(run_mean(hy * (1 - w) + LEVEL * w, 45, True), 4.5, 60); w = smooth(60, 5, box(loop[:, 0], loop[:, 1], *CITY)); loop = np.c_[loop, hy * (1 - w) + LEVEL * w]
highway = np.fromfile(os.path.join(OUT, "highway.bin"), "<f4").reshape(-1, 3)[:, [0, 2, 1]].astype(float)
# the pass: a valley cut through the mountains between north and south, and its road
a, b = near(highway, 1812, 243), near(loop, 1985, 1262); way = even(spline([a[:2], (1826, 330), (1880, 480), (1905, 640), (1880, 800), (1925, 930), (2010, 1040), (1990, 1160), b[:2]], False), False); s = np.arange(len(way)) / (len(way) - 1)
way = np.c_[way, run_mean(a[2] * (1 - smooth(0, 1, s)) + b[2] * smooth(0, 1, s) + 24 * np.exp(-((s - .76) / .16) ** 2) * smooth(1, .88, s), 12, False)]
d, y, _ = dist(way, X, Z, 420); most = y + 1.5 + np.maximum(d - 15, 0) * (.42 + .16 * perlin(X / 50, Z / 50)[0]) + 5 * smooth(20, 60, d) * hills; H = np.where((d < 420) & (Z > 300) & (Z < 1500), np.minimum(H, np.maximum(most, y - .5)), H)
level_out(way, 7, 28); level_out(loop, 7, 32); paved += [loop, way]
def join(points, ends, flat=6.5, soft=26):
    c = even(spline(points, False), False); y = run_mean(at(gaussian_filter(H, 3), *c.T), 25, False); s = np.arange(len(c)) * 2.; e = [q if np.isscalar(q) else near(q, *c[k, :2])[2] for k, q in zip((0, -1), ends)]
    y = y + (e[0] - y[0]) * (1 - smooth(4, 90, s)) + (e[1] - y[-1]) * (1 - smooth(4, 90, s[-1] - s)); path = np.c_[c, y]; level_out(path, flat, soft); paved.append(path); return path
b = near(loop, 1900, 1268); MIDDLE = CITY[0] + 4 * PITCH; join([(MIDDLE, CITY[2]), (MIDDLE, 1900), (MIDDLE + 8, 1700), (1880, 1480), b[:2]], (LEVEL, loop))
# to the top of the mountain: a spiral
a0, GRADE = 2.35, .082; rr = np.linspace(372, 44, 1200); rise = MOUNT[3] / MOUNT[2] * 1.12 * (1 - rr / MOUNT[2]) ** .12; ang = a0 - np.r_[0, np.cumsum((rise / (GRADE * rr))[1:] * -np.diff(rr))]      # so tight that it climbs evenly
rr = rr * (1 + (.06 * np.sin(3 * ang + .4) + .04 * np.sin(5 * ang + 2)) * smooth(372, 330, rr) * smooth(60, 160, rr)); spiral = np.c_[MOUNT[0] + rr * np.cos(ang), MOUNT[1] + rr * np.sin(ang)]
b = near(loop, 2300, 1232); start = np.array([b[:2], (2330, 1330), (2375, 1480), (2395, 1640), (2425, 1800), (2480, 1885)]); c = np.vstack([spline(start, False)[:-8], spiral[4:]]); c = even(np.c_[[run_mean(c[:, k], 6, False) for k in range(2)]].T, False)
s = np.arange(len(c)) * 2.; TOP = 212.0; y = run_mean(at(gaussian_filter(H, 9), *c.T), 55, False); t = smooth(s[-1] - 260, s[-1] - 10, s); y = np.minimum(y * (1 - t) + TOP * t, TOP); y = run_mean(np.maximum.accumulate(np.where(s < 500, np.minimum(y, y[250]), y)), 45, False); y += (b[2] - y[0]) * (1 - smooth(4, 90, s)); climb = np.c_[c, y]; level_out(climb, 7.5, 21); paved.append(climb)
print("mountain road %d m, steepest %.0f %%" % (s[-1], 50 * abs(np.diff(y)).max()))
top = np.hypot(X - MOUNT[0], Z - MOUNT[1]); w = 1 - smooth(34, 50, top); H = H * (1 - w) + TOP * w; crag = smooth(24, 40, top) * smooth(78, 50, top) * smooth(-.1, .7, -(Z - MOUNT[1]) / np.maximum(top, 1)); H += crag * (20 + 14 * eroded(X / 26, Z / 26, 4)) * smooth(7, 16, taken)
# the raceway, and the way to it
race = even(spline([(RACE[0] + x, RACE[1] + z) for x, z in ((-170, 120), (0, 122), (165, 118), (225, 60), (180, 5), (90, 20), (30, -20), (75, -80), (180, -95), (205, -140), (120, -165), (-20, -150), (-90, -80), (-150, -115), (-215, -80), (-225, 40))], True), True)
w = 1 - smooth(10, 80, box(X, Z, RACE[0] - 235, RACE[0] + 235, RACE[1] - 175, RACE[1] + 150)); FLAT = float(np.median(at(H, *race.T))); H = np.where(Z > ZM, H * (1 - w) + FLAT * w, H); race = np.c_[race, np.full(len(race), FLAT)]; level_out(race, 9, 20); paved.append(race)
b = near(loop, 760, 1610); join([(RACE[0] - 224, RACE[1] + 20), (840, 1670), b[:2]], (race, loop))
# streets of the city; the southern one is part of the loop
for i in range(9): x = CITY[0] + i * PITCH; paved.append(np.c_[np.full(163, x), np.linspace(CITY[2], CITY[3], 163), np.full(163, LEVEL)])
for i in range(5): z = CITY[2] + i * PITCH; paved.append(np.c_[np.linspace(CITY[0], CITY[1], 261), np.full(261, z), np.full(261, LEVEL)])
taken = np.minimum(taken, np.where(box(X, Z, *CITY) < 12, 0, 1e6))
# island: a road round the villas
isl = even(spline([(1932, 2712), (1938, 2745), (1925, 2790), (1945, 2835), (1985, 2800), (1975, 2755), (1938, 2745)], False), False); isl = np.c_[isl, np.full(len(isl), 3.4)]; level_out(isl, 6, 14); paved.append(isl)
bridge = np.c_[np.linspace(BRIDGE[0], BRIDGE[2], 200), np.linspace(BRIDGE[1], BRIDGE[3], 200), np.zeros(200)]

# ------------------------------------------------------------------ houses
DESIGNS = [(5.4, 6.6, 4.4, 6.6), (7.5, 6.3, 3.9, 6.5), (5, 5, 4, 5), (4.2, 4.2, 3.4, 6)]; houses = []
def add_house(path, x, z, side, kind, colour, back=17):
    global H
    i = int(np.clip(np.hypot(path[:, 0] - x, path[:, 1] - z).argmin(), 2, len(path) - 3)); t = path[i + 2, :2] - path[i - 2, :2]; t /= np.hypot(*t); q = path[i, :2] + side * back * np.array([-t[1], t[0]]); f_ = path[i, :2] - q; h = (q[0], path[i, 2], q[1], np.arctan2(*f_), kind, colour)
    if houses and min(np.hypot(q[0] - o[0], q[1] - o[2]) for o in houses) < 17: return
    houses.append(h); l, r, b, f = DESIGNS[kind]; c, s = np.cos(h[3]), np.sin(h[3]); u, v = (X - h[0]) * c - (Z - h[2]) * s, (X - h[0]) * s + (Z - h[2]) * c; d = np.hypot(np.maximum(np.maximum(-l - u, u - r), 0), np.maximum(np.maximum(-b - v, v - f), 0))
    w = (1 - smooth(4, 15, d)) * smooth(5, 9, taken); H = H * (1 - w) + h[1] * w
for k, x in enumerate(range(2440, 2860, 27)): add_house(loop, x, 2200, 1 if k % 3 else -1, [0, 2, 1, 2, 3][k % 5], k % 5)                  # a fishing village on the cliffs
for k, x in enumerate(range(1080, 1360, 30)): add_house(loop, x, 1315, 1 if k % 2 else -1, [2, 1, 2, 3][k % 4], (k * 2) % 5)            # and one of farmers
for k, (x, z, sd) in enumerate(((1925, 2790, 1), (1945, 2835, 1), (1985, 2800, 1))): add_house(isl, x, z, -sd, (0, 1, 0)[k], k, 17)
for k, g in enumerate((.4, 1.1, 1.8)): houses.append((MOUNT[0] + 26 * np.cos(g + .3), TOP, MOUNT[1] + 26 * np.sin(g + .3), np.arctan2(-np.cos(g + .3), -np.sin(g + .3)), (2, 1, 2)[k], (1, 3, 0)[k]))
hs = np.array(houses)

# ------------------------------------------------------------------ 2 m maps, of the south and of what changed in the north
MX, MZ = np.meshgrid(np.arange(1536) * 2 + X0 + 1., np.arange(2048) * 2 + Z0 + 1.); old = np.fromfile(os.path.join(sys.argv[1], "road_distance.bin"), "<f2").reshape(1024, 1536, 2).astype(float); best, line = np.full(MX.shape, 20.), np.full(MX.shape, 2.); best[:1024], line[:1024] = abs(old[..., 0]), old[..., 1]
closed = {0, 4}
for k, p in enumerate(paved):
    fine = np.vstack([p, p[:1]]) if k in closed or p is race else p; t = np.arange(0, len(fine) - 1, .1); fine = np.c_[[np.interp(t, np.arange(len(fine)), fine[:, c]) for c in range(3)]].T; t = np.gradient(fine[:, :2], axis=0); t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]
    d, i = cKDTree(fine[:, :2]).query(np.c_[MX.ravel(), MZ.ravel()], distance_upper_bound=20); i = np.minimum(i, len(fine) - 1); d = np.minimum(d, 20); q = np.c_[MX.ravel(), MZ.ravel()] - fine[i, :2]; sg = np.sign(t[i, 0] * q[:, 1] - t[i, 1] * q[:, 0]); d = d.reshape(MX.shape); better = d < best; best = np.where(better, d, best)
    great = p is loop or p is way or p is climb; line = np.where(better & (d < 9), (np.minimum(d, 2).ravel() * sg).reshape(MX.shape), line) if great else np.where(better & (d < 4.5), 2., line)
np.dstack([best, line]).astype("<f2").tofile(os.path.join(OUT, "road_distance.bin"))
MH = at(H, MX, MZ, 3); gz, gx = np.gradient(MH, 2.0); nrm = np.dstack([-gx, np.ones_like(gx), -gz]); nrm /= np.linalg.norm(nrm, axis=2, keepdims=True); nrm = ((nrm * .5 + .5) * 255).round().astype("u1")
to_way = dist(way, MX, MZ, 420)[0]; mine = (to_way < 260) & (abs(MH - at(np.vstack([north, H[HALF + 1:]]), MX, MZ)) > .02) | (MZ > ZM) | (to_way < 9)      # what of the north is new
nrm[:1024] = np.where(mine[:1024, :, None], nrm[:1024], np.asarray(Image.open(os.path.join(sys.argv[1], "normals.png")).convert("RGB"))); Image.fromarray(nrm).save(os.path.join(OUT, "normals.png"))

# ------------------------------------------------------------------ colour of the ground, 1 m
GX, GZ = np.meshgrid(np.arange(X1 - X0, dtype='f4') + X0 + .5, np.arange(Z1 - Z0, dtype='f4') + Z0 + .5); big = lambda a: np.asarray(Image.fromarray(a.astype("f4")).resize((X1 - X0, Z1 - Z0), Image.BICUBIC)); steep = big(np.hypot(gx, gz)); GH = big(MH); GD = GZ - coast(GX).astype('f4')
grain = rng.random(GX.shape, 'f4'); spots = big(perlin(MX / 9, MZ / 9)[0]); broad = big(perlin(MX / 60 + 4, MZ / 60)[0] + .5 * perlin(MX / 24, MZ / 24 + 8)[0]); col = (np.array([48, 66, 20.]) + broad[..., None] * [15, 10, 6] + spots[..., None] * [10, 9, 5]).astype('f4'); hard = np.zeros(GX.shape, 'f4')
def lay(c, w): global col; w = np.asarray(w, 'f4')[..., None]; col = (col * (1 - w) + np.asarray(c, 'f4') * w).astype('f4')
to_road = big(np.minimum(best, 20))
meadow = big(perlin(MX / 210 + 7, MZ / 210 + 1)[0] + .5 * perlin(MX / 95, MZ / 95 + 3)[0]); lay([112, 104, 46], .5 * smooth(.1, .7, meadow)); lay([34, 58, 18], .5 * smooth(-.1, -.7, meadow))
# fields: wheat and vegetables by the farmers, stripes of flowers below the mountain
px, pz = np.floor((GX + 9 * np.sin(GZ / 70)) / 74).astype(int), np.floor(GZ / 52).astype(int); lot = GRAD[pz & 255, px & 255] / 6.2832; crop = np.array([[142, 118, 46], [74, 90, 26], [104, 78, 46], [58, 86, 28], [156, 130, 58]], float)[(lot * 40).astype(int) % 5]; rows = np.where(lot * 97 % 1 > .5, GX + 9 * np.sin(GZ / 70), GZ)
rim_ = np.minimum((GX + 9 * np.sin(GZ / 70)) % 74, GZ % 52); farm = smooth(12, -6, box(GX, GZ, 880, 1760, 1345, 1480)); lay(crop * (1 + .16 * np.sin(rows * 2.1))[..., None] + spots[..., None] * 9, farm * smooth(1.5, 3.5, rim_) * smooth(12, 18, to_road) * smooth(.14, .08, steep) * (lot * 13 % 1 > .2))
tulip = np.array([[196, 28, 62], [232, 176, 24], [206, 74, 150], [226, 222, 214], [118, 48, 158], [232, 98, 22]], float); bed = np.floor((GX - FLOWERS[0]) / 15).astype(int); inside = smooth(3, -3, box(GX, GZ, *FLOWERS)) * smooth(9, 14, to_road) * smooth(.3, .2, steep); furrow = smooth(1.2, 2.2, np.minimum((GX - FLOWERS[0]) % 15, (GZ - FLOWERS[2]) % 74)); c = tulip[(bed * 5 // 2) % 6]; row = .5 + .5 * np.sin(GX * 2 * np.pi / 2.0)
lay(np.where((row * .5 + grain > .52)[..., None], c * (.82 + .3 * grain[..., None]), [52, 82, 26]), inside * furrow)
# rock, snow, sand
rock = np.array([98, 92, 82.]) + broad[..., None] * 16 + spots[..., None] * 14 + 9 * np.sin(GH * .9 + 2 * broad)[..., None]; lay(rock, smooth(.55, .95, steep + .12 * spots))
wood = big(np.hypot(MX - MOUNT[0], MZ - MOUNT[1])); lay([44, 54, 30], smooth(430, 360, wood) * smooth(150, 110, GH) * smooth(.9, .5, steep) * .7)
snow = smooth(118, 150, GH + 16 * broad + 6 * spots) * smooth(1.35, .85, steep) * np.where(wood < 520, 1, smooth(150, 185, GH + 14 * broad)); lay(np.array([214, 219, 228]) + (grain[..., None] - .5) * 8, snow)
isle = np.hypot(GX - ISLAND[0], GZ - ISLAND[1]) < 260; dune = np.where(isle, smooth(3.1, 2.2, GH + .5 * spots), smooth(-58, -30, GD + 9 * broad) * smooth(5.4, 3.4, GH)) * (GZ > 2050); lay(np.array([206, 184, 142]) + spots[..., None] * 7 + (grain[..., None] - .5) * 16, dune); lay([150, 130, 96], dune * smooth(.55, .1, GH)); lay([60, 86, 84], (GZ > 2050) * smooth(-.8, -4, GH))
# the city: paving, lawns, a promenade
city = smooth(1, -1, box(GX, GZ, CITY[0] - 13, CITY[1] + 13, CITY[2] - 13, CITY[3] + 33)); stone = np.array([150, 146, 138]) - 18 * ((np.minimum(GX % 4, GZ % 4) < 1)[..., None]) + (grain[..., None] - .5) * 9; lay(stone, city); hard = np.maximum(hard, city)
prom = city * (GZ > CITY[3] + 8); lay(np.where((((GX // 4) + (GZ // 4)) % 2 == 0)[..., None], [186, 160, 124], [160, 92, 74]) + (grain[..., None] - .5) * 9, prom)
park = np.zeros(GX.shape, 'f4')
for i, j in ((2, 1), (5, 3), (0, 4)): park = np.maximum(park, smooth(1, -1, box(GX, GZ, CITY[0] + i * PITCH + 11, CITY[0] + (i + 1) * PITCH - 11, CITY[2] + j * PITCH + 11, CITY[2] + (j + 1) * PITCH - 11)))
lay(np.array([54, 78, 24]) + spots[..., None] * 9, park); hard *= 1 - park
top_ = smooth(30, 26, np.hypot(GX - MOUNT[0], GZ - MOUNT[1])); lay(stone, top_); hard = np.maximum(hard, top_)
# kerbs of the raceway
f = np.vstack([race, race[:1]]); dr, _, ir = dist(even(f[:, :2], False, .5) @ np.array([[1, 0, 0], [0, 1, 0]]), GX, GZ, 14); kerb = (dr > 3.2) & (dr < 5.4); lay(np.where(((ir // 6) % 2 == 0)[..., None], [196, 36, 30], [222, 220, 214]), kerb); lay([98, 92, 78], (dr >= 5.4) * smooth(11, 6, dr)); hard = np.where(kerb, 1, hard)
soil = np.array([124, 104, 74]) + spots[..., None] * 16 + (grain[..., None] - .5) * 18; lay(soil * .92, smooth(5.6, 4.2, to_road + spots * .5) * (hard < .5) * (GH < 150)); lay([70, 70, 72], smooth(4.4, 3.4, to_road))
ao = np.clip(1 - .03 * np.clip(big(gaussian_filter(MH, 5) - MH), 0, 9) - .012 * np.clip(big(gaussian_filter(MH, 18) - MH), 0, 22), .5, 1)

# ------------------------------------------------------------------ plants: 0 broadleaf, 1 pine, 2 rock; 3 jungle tree, 4 palm, 5 fern
read = lambda name, k: np.fromfile(os.path.join(sys.argv[1], name), "<f4").reshape(-1, k)
plants, cells, count = [], {}, [0] * 6; C = np.c_[rng.uniform(X0 + 25, X1 - 25, 150000), rng.uniform(1010, Z1 - 60, 150000)]; cx, cz = C.T
all_paved = np.vstack(paved + [bridge]); rd = cKDTree(all_paved[:, :2]); pr = rd.query(C)[0]; y = at(H, cx, cz); gz_, gx_ = np.gradient(H, STEP); s = np.hypot(at(gx_, cx, cz), at(gz_, cx, cz)); f = perlin(cx / 110 + 3, cz / 110)[0] + .5 * perlin(cx / 40, cz / 40 + 5)[0]; m = np.hypot(cx - MOUNT[0], cz - MOUNT[1]); cd = cz - coast(cx); iu = np.hypot(cx - ISLAND[0], cz - ISLAND[1])
ok = (box(cx, cz, CITY[0] - 14, CITY[1] + 14, CITY[2] - 14, CITY[3] + 40) > 4) & (box(cx, cz, *FLOWERS) > 4) & (box(cx, cz, RACE[0] - 240, RACE[0] + 240, RACE[1] - 180, RACE[1] + 155) > 4) & (box(cx, cz, 880, 1760, 1345, 1480) > 3) & (cKDTree(hs[:, [0, 2]]).query(C)[0] > 13) & (y > 1.6) & (m > 54) & (pr > 9)
ok &= (box(cx, cz, 1385, 1475, 2235, 2300) > 0) & (box(cx, cz, 2150, 2290, 2230, 2310) > 0)          # kept free for the bazaar and the bank
def put(i, kind, size, gap, most):
    x, z = C[i]; a, b = int(x // 10), int(z // 10)
    if count[kind] >= most or any((x - q[0]) ** 2 + (z - q[1]) ** 2 < gap ** 2 for u in range(a - 1, a + 2) for v in range(b - 1, b + 2) for q in cells.get((u, v), ())): return
    cells.setdefault((a, b), []).append((x, z, kind)); count[kind] += 1; plants.append((x, y[i] - .15 * size, z, rng.uniform(0, 6.283), size, kind))
for i in np.flatnonzero(ok):
    u = rng.random()
    if iu[i] < 160: put(i, 4 if u < .8 else 2, rng.uniform(.8, 1.2) if u < .8 else rng.uniform(.5, 1.4), 8.5, 300)
    elif m[i] < 440 and s[i] < 1.0 and y[i] < 172:
        if u < .9 - .8 * smooth(100, 165, y[i]): put(i, 1, rng.uniform(.75, 1.35), 8.5, 1500)
        elif u > .985: put(i, 2, float(np.clip(rng.lognormal(.3, .6), .5, 3.2)), 12, 500)
    elif -75 < cd[i] < -14 and cx[i] < 2450:
        if u < .4: put(i, 4, rng.uniform(.8, 1.25), 9, 300)
    elif cd[i] < -40 and s[i] < .8 and y[i] < 110 and f[i] > .02: put(i, int(y[i] + rng.normal(0, 9) > 40), rng.uniform(.8, 1.3), 8.5 if f[i] > .4 else 11, 2300)
    elif s[i] > .5 and u < .02 and cd[i] < -10: put(i, 2, float(np.clip(rng.lognormal(.2, .5), .5, 3.2)), 12, 500)
for x in np.arange(CITY[0] - 8, CITY[1] + 12, 13): 
    if abs(x - BRIDGE[0]) > 10 and abs(x - 1658) > 9: plants.append((x, LEVEL - .1, CITY[3] + 14, x, .95, 4))
for i, j in ((2, 1), (5, 3), (0, 4)):
    for k in range(7): plants.append((CITY[0] + i * PITCH + rng.uniform(16, 49), LEVEL - .1, CITY[2] + j * PITCH + 16 + k * 5, k, rng.uniform(.6, .9), 0))
for i in range(8):                                                                                      # young trees along the pavements
    for j in range(4):
        for o in (22, 43): plants.append((CITY[0] + i * PITCH + o, LEVEL - .1, CITY[2] + j * PITCH + 7.2, o + i, .42, 0))
gone = lambda P: (cKDTree(way[:, :2]).query(P[:, [0, 2]])[0] < 9.5)
def settle(P): P = P[~gone(P)]; n = cKDTree(way[:, :2]).query(P[:, [0, 2]])[0] < 260; h = at(H, P[:, 0], P[:, 2]); P[n, 1] = np.minimum(P[n, 1], h[n] - .1); return P
old_plants, old_jungle = settle(read("plants.bin", 6)), settle(read("jungle.bin", 6)); mine_ = np.array(plants); order = np.lexsort((mine_[:, 0] // 128, mine_[:, 2] // 128)); mine_ = mine_[order]
np.vstack([old_plants, mine_[mine_[:, 5] < 3]]).astype("<f4").tofile(os.path.join(OUT, "plants.bin")); j = mine_[mine_[:, 5] > 2].copy(); j[:, 5] -= 3; np.vstack([old_jungle, j]).astype("<f4").tofile(os.path.join(OUT, "jungle.bin")); print("plants", count)
shade = np.ones(GX.shape, 'f4')
for x, _, z, _, size, kind in plants:
    r = size * (3.3, 2.7, 1.5, 4.6, 2.6, 1.3)[int(kind)]; i, j = int(x - X0), int(z - Z0); R = int(r + 2); ys, xs = np.mgrid[max(j - R, 0):min(j + R + 1, 4096), max(i - R, 0):min(i + R + 1, 3072)]; shade[ys, xs] *= 1 - .45 * smooth(r, r * .25, np.hypot(xs + .5 + X0 - x, ys + .5 + Z0 - z))
new = np.dstack([(col.clip(0, 255) * (ao * np.maximum(shade, .4))[..., None]).clip(0, 255), 255 * hard]).round().astype("u1"); before = np.asarray(Image.open(os.path.join(sys.argv[1], "ground_map.png")).convert("RGBA")); m = np.asarray(Image.fromarray((mine * 255).astype("u1")).resize((X1 - X0, Z1 - Z0), Image.BILINEAR))[:2048, :, None] / 255.
new[:2048] = np.where((before[..., 3:] > 128) & (big(np.minimum(to_way, 99))[:2048, :, None] > 5), before, before * (1 - m) + new[:2048] * m).round().astype("u1"); Image.fromarray(new, "RGBA").save(os.path.join(OUT, "ground_map.png"))

# ------------------------------------------------------------------ lamps, files
lamps = []
def light(path, every, off, where=lambda x, z: True):
    t = np.gradient(path[:, :2], axis=0); t /= np.hypot(*t.T)[:, None]
    for k, i in enumerate(range(4, len(path) - 3, every)):
        side = 1 if k % 2 else -1; q = path[i, :2] + side * off * np.array([-t[i, 1], t[i, 0]]); inward = path[i, :2] - q
        if where(*q) and rd.query(q)[0] > off - 1: lamps.append((q[0], float(at(H, *q)) - .05, q[1], np.arctan2(*inward)))
light(loop, 15, 5.0, lambda x, z: CITY[0] - 160 < x < CITY[1] + 120 and z > 2000 or 2430 < x < 2870 and z > 2000 or 1070 < x < 1370 and z < 1500); light(climb[-300:], 24, 5.2); light(isl, 14, 5.0)
for i in range(1, 8): light(np.c_[np.full(163, CITY[0] + i * PITCH), np.linspace(CITY[2], CITY[3], 163), np.full(163, LEVEL)], 16, 5.0)
np.vstack([read("lamps.bin", 4), np.array(lamps)]).astype("<f4").tofile(os.path.join(OUT, "lamps.bin")); np.vstack([read("houses.bin", 6), hs]).astype("<f4").tofile(os.path.join(OUT, "houses.bin"))
new_h = H.copy(); m = dist(way, X, Z, 420)[0] > 415; new_h[:HALF + 1] = np.where(m[:HALF + 1], north, H[:HALF + 1]); new_h.astype("<f4").tofile(os.path.join(OUT, "heights.bin")); loop[:, [0, 2, 1]].astype("<f4").tofile(os.path.join(OUT, "south_road.bin"))
PLACES = [*CITY, LEVEL, MOUNT[0], MOUNT[1], TOP, *ISLAND, *BRIDGE, *RACE, FLAT]; np.array(PLACES, "<f4").tofile(os.path.join(OUT, "south.bin")); print("loop", len(loop) * 2, "m, steepest %.0f %%" % (50 * abs(np.diff(loop[:, 2])).max()), "pass %.0f %%" % (50 * abs(np.diff(way[:, 2])).max()), way[:, 2].max().round(), "race", len(race) * 2, FLAT, "houses", len(houses), "lamps", len(lamps), "sizes", H.shape)
if os.environ.get("PREVIEW"):
    l = np.clip((nrm / 127.5 - 1) @ np.array([-.5, .6, -.6]), 0, 1); im = np.asarray(Image.fromarray(new[..., :3]).resize((1536, 2048))) * (.45 + .9 * l)[..., None]; im[MH < 0] = im[MH < 0] * .4 + np.array([10, 60, 90]); Image.fromarray(im.clip(0, 255).astype("u1")).save(os.environ["PREVIEW"])
