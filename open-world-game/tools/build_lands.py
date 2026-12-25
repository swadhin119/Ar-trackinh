"""Builds the lands beyond the tunnel: 3072 x 2048 m east of the valley (x 512 to 3584, z -1024 to 1024) with an airport, the
city of Madrid, a desert with canyon, bridge and dam, a jungle with a lake, and the roads that join them.

Run:  python3 tools/build_world.py          (the valley comes first: its eastern edge is taken over)
      python3 tools/build_lands.py          then import with Godot
Files in world/lands/ (little-endian float32 unless noted):
  heights.bin        769 x 513 heights, 4 m apart, row by row from -z to +z
  road_distance.bin  1536 x 1024 pairs of float16, 2 m apart: metres to the nearest paved road up to 20; metres to its middle line up to 2, negative on its left
  highway.bin, madrid_road.bin, nevada_road.bin   x, y, z per point of a closed road, 2 m apart
  jungle_road.bin    the same for the dirt road round the lake
  plants.bin         like ../terrain/plants.bin; jungle.bin the same with the kinds 0 jungle tree, 1 palm, 2 fern
  lamps.bin          x, y, z, turn per street lamp
  houses.bin         like ../village/houses.bin
  cap.bin            the hill above the tunnel: x, y, z per corner of its triangles
  places.bin         numbers that the game needs: see PLACES at the end
  ground_map.png     colour of the ground, 1 m per pixel; alpha: 0 soft ground, 1 stone
tools/lands/*.npz are heights measured in the downloaded models by tools/import_lands.py.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter, distance_transform_edt, map_coordinates
HERE = os.path.dirname(os.path.abspath(__file__)); GAME = os.path.join(HERE, ".."); OUT = os.path.join(GAME, "world", "lands")
X0, X1, Z0, Z1, STEP = 512, 3584, -1024, 1024, 4; W, D = (X1 - X0) // STEP + 1, (Z1 - Z0) // STEP + 1
rng = np.random.default_rng(5)
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
exec(open(os.path.join(HERE, "build_world.py")).read().split("# ------------------------------------------------------------------ heights")[1].split("def natural")[0])      # perlin(), eroded()
load = lambda name, k: np.fromfile(os.path.join(GAME, "world", name), "<f4").reshape(-1, k)
X, Z = np.meshgrid(np.arange(W) * STEP + float(X0), np.arange(D) * STEP + float(Z0))
def at(grid, x, z, order=1):
    x, z = np.asarray(x, float), np.asarray(z, float); return map_coordinates(grid, [np.atleast_1d(z - Z0) / STEP, np.atleast_1d(x - X0) / STEP], order=order, mode="nearest").reshape(x.shape)
def box(x, z, x0, x1, z0, z1): return np.hypot(np.maximum(np.maximum(x0 - x, x - x1), 0), np.maximum(np.maximum(z0 - z, z - z1), 0))      # metres to a rectangle

# where things are
AIRPORT = (850, 1790, 400, 775); AIRPORT_LEVEL = 9.0
NEVADA = (2750.0, 24.0, -520.0, .6); MADRID = (1180.0, 13.0, -480.0, .75)     # x, y, z of the model's origin; size
LAKE = (2680.0, 650.0, 92.0); LAKE_LEVEL = 6.0
RAVINE = (3060.0, 440.0, 860.0)               # x, z from, z to
CAMP = (3175.0, 700.0); HUTS = (2465.0, 640.0); TOWN = (1960.0, 235.0)
TUNNEL = (345.0, 300.0, 90.0)                 # where it begins; metres per unit of the model

# ------------------------------------------------------------------ hills, and mountains around it all
hills = eroded(X / 260 + 7, Z / 260 + 3, 6); ridge = np.clip(eroded(X / 330 + 1.3, Z / 330 + 8.1, 8) + .55, 0, None)
rim = np.minimum(np.minimum(X1 - X, Z - Z0), Z1 - Z) + 60 * perlin(X / 170 + 2, Z / 170 + 9)[0]
H = 10 + 9 * hills + 5 * perlin(X / 90, Z / 90 + 5)[0] + smooth(170, 0, rim) * (50 + 190 * ridge)
valley = np.fromfile(os.path.join(GAME, "world", "terrain", "heights.bin"), "<f4").reshape(513, 513)
edge = np.where(abs(Z) <= 512, np.interp(Z, np.arange(513) * 2 - 512., valley[:, -1]), 0); far = np.clip(abs(Z) - 512, 0, None)
edge = np.where(far > 0, np.interp(np.clip(Z, -512, 512), np.arange(513) * 2 - 512., valley[:, -1]) * (1 - .4 * smooth(0, 200, far)) + 40 * smooth(0, 200, far) * ridge, edge)
for k, away in ((4, 24), (12, 70), (30, 150)): t = smooth(away * .3, away, X - X0); edge = edge * (1 - t) + gaussian_filter(edge, (k, 0)) * t       # no long furrows
w = 1 - smooth(20, 270, X - X0); lift = (55 + 130 * ridge) * smooth(270, 60, X - X0); H = np.maximum(H, 10) * (1 - w) + (edge * (1 - smooth(0, 150, X - X0)) + lift * smooth(0, 150, X - X0)) * w

# ------------------------------------------------------------------ the measured models
def fill(a, blur=3):                          # closes what the model leaves open, with ground from around it
    bad = np.isnan(a); i = distance_transform_edt(bad, return_distances=False, return_indices=True); b = a[tuple(i)]
    for s in (24, 12, 6, blur): b = np.where(bad, gaussian_filter(b, s), a)
    return b
def model(name, key, at_, box_, x, z, order=1):
    x0, z0, cell = box_; a = np.pad(np.load(os.path.join(HERE, "lands", name + ".npz"))[key].astype(float), PAD, constant_values=np.nan); return a, [((z - at_[2]) / at_[3] - z0) / cell - .5 + PAD, ((x - at_[0]) / at_[3] - x0) / cell - .5 + PAD]
PAD = 280
NB, MB = (-1140, -800, 2), (-530, -377, 1)
n, ij = model("nevada", "H", NEVADA, NB, X, Z); road_n = np.load(os.path.join(HERE, "lands", "nevada.npz"))["R"].astype(float)
canyon = lambda x, z: smooth(75, 45, abs(x - 2745 - 18 * np.sin(z / 90)))         # the river's bed, north of the dam
nh = NEVADA[1] + .6 * map_coordinates(fill(n), ij, order=1, mode="nearest"); known = map_coordinates(distance_transform_edt(np.isnan(n)) * 2 * .6, ij, order=1, mode="constant", cval=400)
RIVER_LEVEL, RESERVOIR_LEVEL = -40.0, NEVADA[1] - .6 * 54
u, v = (X - NEVADA[0]) / .6, (Z - NEVADA[2]) / .6
w = smooth(150, 25, known) * smooth(0, 60, rim); H = H * (1 - w) + nh * w
c = canyon(X, Z) * (v < 330) * smooth(2, 14, known); H = H * (1 - c) + (RIVER_LEVEL - 4) * c
shape = np.hypot((u + 40) / 330, (v - 560) / 190) + .12 * perlin(X / 60, Z / 60)[0]; lake2 = smooth(1.12, .8, shape) * (v > 395); H = H * (1 - lake2) + (RESERVOIR_LEVEL - 5) * lake2
ring_ = (shape > 1.12) & (shape < 1.9) & (v > 420); H = np.where(ring_, np.maximum(H, RESERVOIR_LEVEL + 2.5), H)
m, ij = model("madrid", "H", MADRID, MB, X, Z); mh = MADRID[1] + .75 * map_coordinates(fill(m), ij, order=1, mode="nearest"); known_m = map_coordinates(distance_transform_edt(np.isnan(m)) * .75, ij, order=1, mode="constant", cval=400)
w = smooth(170, 15, known_m); H = H * (1 - w) + mh * w

# ------------------------------------------------------------------ level ground
a = box(X, Z, *AIRPORT); w = 1 - smooth(4, 130, a); H = H * (1 - w) + AIRPORT_LEVEL * w
jungle = smooth(60, -60, box(X, Z, 2130, 3420, 330, 930) - 60 + 50 * perlin(X / 80, Z / 80)[0]) * (Z > 262); H = H + jungle * (7 + 9 * eroded(X / 120 + 2, Z / 120, 6)) * smooth(270, 380, Z)
def shore(x, z): a = np.arctan2(z - LAKE[1], x - LAKE[0]); return np.hypot(x - LAKE[0], z - LAKE[1]) / (LAKE[2] * (1 + .18 * np.sin(2 * a + 1) + .1 * np.sin(3 * a) + .05 * np.sin(5 * a + 2)))
f = shore(X, Z); w = 1 - smooth(1.05, 1.9, f); H = H * (1 - w) + (LAKE_LEVEL + np.where(f < 1, -2.6 * smooth(1, .6, f), 3 * (f - 1))) * w
r = LAKE[2] * 1.45; q = np.maximum(abs(X - LAKE[0]), abs(Z - LAKE[1])); H = np.where((q < r + 60) & (f > 1.02), np.maximum(H, LAKE_LEVEL + .4), H)
for (x, z), size in ((CAMP, 34), (HUTS, 26)):
    d = np.hypot(X - x, Z - z); l = float(at(gaussian_filter(H, 8), x, z)) + 1; w = 1 - smooth(size, size + 40, d); H = H * (1 - w) + l * w
bend = RAVINE[0] + 14 * np.sin(Z / 45); run = smooth(RAVINE[1], RAVINE[1] + 60, Z) * smooth(RAVINE[2], RAVINE[2] - 60, Z); w = smooth(17, 7, abs(X - bend)) * run; H = H - 20 * w

# ------------------------------------------------------------------ roads
def spline(P, closed, per=40):
    P = np.array(P, float); out = []; n = len(P)
    for i in range(n if closed else n - 1):
        a, b, c, d = (P[(i + k) % n] if closed else P[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2)); t = np.arange(per)[:, None] / per
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.concatenate(out + ([] if closed else [P[-1:]]))
def even(c, closed, step=2.0):
    q = np.vstack([c, c[:1]]) if closed else c; s = np.r_[0, np.cumsum(np.hypot(*np.diff(q[:, :2], axis=0).T))]; n = int(round(s[-1] / step)); t = np.arange(n + (not closed)) * s[-1] / n
    return np.c_[[np.interp(t, s, q[:, k]) for k in range(q.shape[1])]].T
def run_mean(y, s, closed):
    k = np.exp(-.5 * (np.arange(-3 * s, 3 * s + 1) / s) ** 2); k /= k.sum(); p = 3 * s
    return np.convolve(np.r_[y[-p:], y, y[:p]] if closed else np.r_[2 * y[0] - y[p:0:-1], y, 2 * y[-1] - y[-2:-p - 2:-1]] if len(y) > p + 1 else np.pad(y, p, "edge"), k, "valid")
def centred(points, at_, box_, name, closed=True):
    """The middle of a road of the model near these places (in the model's metres), in the world: x, z, y."""
    a = np.load(os.path.join(HERE, "lands", name + ".npz"))["R"].astype(float); x0, z0, cell = box_; c = even(spline(points, closed), closed, 4.0)
    look = lambda p: map_coordinates(a, [(p[..., 1] - z0) / cell - .5, (p[..., 0] - x0) / cell - .5], order=0, mode="constant", cval=np.nan)
    for turn in range(6):
        t = np.roll(c, -1, 0) - np.roll(c, 1, 0) if closed else np.gradient(c, axis=0); t /= np.hypot(*t.T)[:, None]; side = np.c_[-t[:, 1], t[:, 0]]; o = np.arange(-26, 26.1, 1.0)
        ok = ~np.isnan(look(c[:, None] + side[:, None] * o[None, :, None])); shift = np.zeros(len(c))
        for i in range(len(c)):
            k = np.flatnonzero(ok[i])
            if not len(k): continue
            s = k[abs(o[k]).argmin()]; lo = hi = s
            while lo > 0 and ok[i, lo - 1]: lo -= 1
            while hi < len(o) - 1 and ok[i, hi + 1]: hi += 1
            if o[hi] - o[lo] < 34: shift[i] = (o[lo] + o[hi]) / 2
        shift = run_mean(shift, 4, closed); c = even(c + side * shift[:, None], closed, 4.0)
    y = look(c); g = ~np.isnan(y); y = np.interp(np.arange(len(y)), np.flatnonzero(g), y[g]); c = np.c_[c, y]; c = np.c_[at_[0] + at_[3] * c[:, 0], at_[2] + at_[3] * c[:, 1], at_[1] + at_[3] * c[:, 2]]
    for k in range(2): c[:, k] = run_mean(c[:, k], 2, closed)
    c = even(c, closed); c[:, 2] = run_mean(c[:, 2], 9, closed); return c
DECK = 52.3; nevada = centred([(540, -285), (400, -245), (200, -195), (0, -145), (-200, -95), (-360, -55), (-440, 0), (-500, 85), (-600, 125), (-800, 125), (-940, 170), (-1040, 260), (-1050, 330), (-950, 380), (-780, 405), (-600, 380), (-450, 345), (-250, 355), (-170, 355), (-100, 415), (10, 435), (110, 400), (160, 290), (170, 150), (160, 20), (165, -60), (205, -98), (245, -60), (270, 50), (335, 135), (420, 90), (520, 0), (620, -60), (690, -90), (715, -160), (690, -235), (630, -280)], NEVADA, NB, "nevada")
on_deck = lambda x, z, more=0: (x > 2544 + more) & (x < 2942 - more) & (z < -530) & (z > -690)                # the bridge is level all the way, the road climbs to it
_k = np.flatnonzero(on_deck(nevada[:, 0], nevada[:, 1]) & (nevada[:, 2] > 42)); _n = len(nevada); _d = np.minimum(abs(np.arange(_n) - _k.min()), abs(np.arange(_n) - _k.max())); _d = np.minimum(_d, _n - _d); _d[_k] = 0; nevada[:, 2] = np.maximum(nevada[:, 2], DECK - np.maximum(_d * 2 - 4, 0) * .11); nevada[:, 2] = np.where(_d == 0, DECK, run_mean(nevada[:, 2], 4, True))
madrid = centred([(-375, -140), (-365, -40), (-340, 60), (-320, 115), (-260, 125), (-150, 85), (-80, 45), (10, 25), (100, 55), (180, 115), (255, 160), (320, 105), (400, 85), (432, 20), (415, -45), (350, -62), (200, -48), (100, -60), (0, -125), (-100, -180), (-200, -240), (-300, -225), (-355, -190)], MADRID, MB, "madrid")
inner = [centred(p, MADRID, MB, "madrid", False) for p in ([(-372, -95), (-280, -150), (-200, -170), (-115, -185)], [(-120, 95), (-60, 113), (50, 128), (190, 133)])]
highway = even(spline([(860, 292), (1100, 300), (1300, 290), (1600, 250), (1900, 235), (2350, 235), (2700, 225), (3040, 200), (3215, 110), (3180, 0), (2980, -45), (2650, -28), (2330, -30), (2000, -60), (1700, -50), (1300, -40), (980, -30), (850, 25), (800, 130), (805, 235)], True), True)
def tunnel_line():                            # the middle of the model's road
    a = np.load(os.path.join(HERE, "lands", "tunnel.npz"))["line"]; k = TUNNEL[2]; return np.c_[TUNNEL[0] + (a[:, 0] - a[0, 0]) * k, TUNNEL[1] + (a[:, 1] - a[0, 1]) * k]
tunnel = tunnel_line()
near = lambda path, x, z: path[np.hypot(path[:, 0] - x, path[:, 1] - z).argmin()]
hy = at(gaussian_filter(H, 5), highway[:, 0], highway[:, 1]); highway = np.c_[highway, np.clip(run_mean(hy, 45, True), 4, 40)]
paved, dirt = [highway, madrid, nevada] + inner, []

taken = np.full(X.shape, 1e9)                 # metres to the roads made so far
def dist(path, x, z):
    t = cKDTree(path[:, :2]); d, i = t.query(np.c_[x.ravel(), z.ravel()], distance_upper_bound=260); i = np.minimum(i, len(path) - 1); return np.where(np.isinf(d), 1e6, d).reshape(x.shape), path[i, 2].reshape(x.shape)
def level_out(path, flat=6.5, soft=30, keep=None):
    global H, taken
    d, y = dist(path, X, Z); w = (1 - smooth(flat, soft, d)) * smooth(3, 12, taken)
    if keep is not None: w = w * keep(X, Z)
    H = H * (1 - w) + y * w; taken = np.minimum(taken, np.where(w > 0, d, 1e6))
over_canyon = lambda x, z: 1 - ((x > 2636) & (x < 2835) & (z < -540) & (z > -680))
dam = lambda x, z: (abs(x - 2752) < 72) & (z < -245)
level_out(nevada, 10, 34, lambda x, z: over_canyon(x, z) * ~dam(x, z)); level_out(nevada, 7, 11, lambda x, z: 1. * dam(x, z)); H = np.where((dist(nevada, X, Z)[0] < 11) & on_deck(X, Z, 5), np.minimum(H, DECK - .7), H); level_out(madrid, 11, 26)
for p in inner: level_out(p, 9, 20)
level_out(highway)
def join(points, ends, flat=6.5, soft=26, paved_=True):
    """An open road that begins and ends on others (or, with None, on the ground)."""
    c = even(spline(points, False), False); y = run_mean(at(gaussian_filter(H, 3), c[:, 0], c[:, 1]), 25, False); s = np.arange(len(c)) * 2.; e = [y[k] if q is None else near(q, *c[k, :2])[2] if not np.isscalar(q) else q for k, q in zip((0, -1), ends)]
    y = y + (e[0] - y[0]) * (1 - smooth(4, 90, s)) + (e[1] - y[-1]) * (1 - smooth(4, 90, s[-1] - s)); path = np.c_[c, y]; level_out(path, flat, soft); (paved if paved_ else dirt).append(path); return path
a, b = near(madrid, 962, -388), near(highway, 960, -31); join([a[:2], (955, -300), (985, -200), (965, -110), b[:2]], (madrid, highway))
a, b = near(madrid, 1503, -478), near(nevada, 2116, -340); join([a[:2], (1600, -488), (1760, -480), (1930, -390), b[:2]], (madrid, nevada))
a, b = near(nevada, 2330, -277), near(highway, 2330, -30); join([a[:2], (2338, -200), (2362, -120), b[:2]], (nevada, highway))
a, b = near(highway, 2650, -28), near(highway, 2700, 225); join([a[:2], (2690, 60), (2660, 150), b[:2]], (highway, highway))
a, b = near(highway, 1700, -50), near(highway, 1600, 250); join([a[:2], (1690, 60), (1620, 150), b[:2]], (highway, highway))
a = near(highway, 1300, 290); access = join([a[:2], (1302, 345), (1302, 408)], (highway, AIRPORT_LEVEL))
a = near(highway, 812, 262); FLOOR = float(np.fromfile(os.path.join(GAME, "world", "terrain", "tunnel.bin"), "<f4")[1]) if os.path.exists(os.path.join(GAME, "world", "terrain", "tunnel.bin")) else 6.0
gate = join([tunnel[-1] - (tunnel[-1] - tunnel[-4]) * .3, tunnel[-1] + (tunnel[-1] - tunnel[-4]) * .5 , a[:2]], (FLOOR, highway), 6.5, 16)
a = near(highway, 2350, 235); jungle_road = even(spline([(2560, 535), (2700, 505), (2850, 520), (2950, 610), (2925, 725), (2790, 800), (2620, 798), (2500, 745), (2505, 620)], True), True)
jungle_road = np.c_[jungle_road, np.maximum(run_mean(at(gaussian_filter(H, 3), *jungle_road.T), 18, True), LAKE_LEVEL + .8)]; dirt.append(jungle_road); level_out(jungle_road, 5, 18)
b = near(jungle_road, 2560, 535); join([a[:2], (2375, 320), (2330, 400), (2400, 470), b[:2]], (highway, jungle_road), 5, 18, False)
b = near(jungle_road, 2505, 660); join([b[:2], (2485, 650), HUTS], (jungle_road, None), 5, 14, False)
a = near(jungle_road, 2930, 720); join([a[:2], (2980, 800), (3050, 905), (3130, 860), (3165, 780), CAMP], (jungle_road, None), 5, 16, False)
b = near(jungle_road, 2950, 610); trail_y = float(at(H, 3030, 640)); join([b[:2], (2990, 628), (3032, 640)], (jungle_road, None), 3, 10, False); join([(3096, 640), (3130, 665), CAMP], (trail_y, None), 3, 12, False)
d, y = dist(np.array([[x, 640, trail_y] for x in np.arange(3022, 3104, 2.)]), X, Z); w = (1 - smooth(4, 12, d)) * (1 - smooth(17, 11, abs(X - RAVINE[0] - 14 * np.sin(Z / 45)))); H = H * (1 - w) + trail_y * w
for p in paved[:1]: assert len(p) < 9000

# ------------------------------------------------------------------ the tunnel: its floor is cut out, the hill above it is a mesh of its own
from build_tunnel import cut
H, cap, OPEN = cut(H, X, Z, STEP, tunnel, FLOOR, lambda x, z: x > 508); cap.astype("<f4").tofile(os.path.join(OUT, "cap.bin"))
H[abs(Z[:, 0]) <= 512, 0] = np.interp(Z[abs(Z[:, 0]) <= 512, 0], np.arange(513) * 2 - 512., valley[:, -1])

# ------------------------------------------------------------------ houses along the highway
DESIGNS = [(5.4, 6.6, 4.4, 6.6), (7.5, 6.3, 3.9, 6.5), (5, 5, 4, 5), (4.2, 4.2, 3.4, 6)]; houses = []
def add_house(path, i, side, kind, colour, back):
    global H
    i = i % len(path); t = path[(i + 2) % len(path), :2] - path[i - 2, :2]; t /= np.hypot(*t); q = path[i, :2] + side * back * np.array([-t[1], t[0]]); f_ = path[i, :2] - q; h = (q[0], path[i, 2], q[1], np.arctan2(*f_), kind, colour); houses.append(h)
    l, r, b, f = DESIGNS[kind]; c, s = np.cos(h[3]), np.sin(h[3]); u, v = (X - h[0]) * c - (Z - h[2]) * s, (X - h[0]) * s + (Z - h[2]) * c; d = np.hypot(np.maximum(np.maximum(-l - u, u - r), 0), np.maximum(np.maximum(-b - v, v - f), 0))
    w = (1 - smooth(4, 16, d)) * smooth(5, 9, taken); H = H * (1 - w) + h[1] * w
hi = lambda x, z: int(np.hypot(highway[:, 0] - x, highway[:, 1] - z).argmin())
for k, x in enumerate(range(1840, 2100, 22)):
    for side in (1, -1):
        if rng.random() < .85: add_house(highway, hi(x, 235), side, int(rng.choice([0, 1, 2, 2, 3])) if k % 4 else 3, int(rng.integers(5)), 17)
for k, x in enumerate((1060, 1110, 1160, 1215)): add_house(highway, hi(x, -36), 1 if k % 2 else -1, [2, 1, 0, 3][k], k % 5, 17)

# ------------------------------------------------------------------ 2 m maps
M = (np.arange(1536) * 2 + X0 + 1., np.arange(1024) * 2 + Z0 + 1.); MX, MZ = np.meshgrid(*M); best = np.full(MX.shape, 20.); line = np.full(MX.shape, 2.)
for k, p in enumerate(paved):
    fine = np.vstack([p, p[:1]]) if k < 3 else p; t = np.arange(0, len(fine) - 1, .1); fine = np.c_[[np.interp(t, np.arange(len(fine)), fine[:, c]) for c in range(3)]].T
    if k == 2: fine = fine[~(on_deck(fine[:, 0], fine[:, 1], 2) & (fine[:, 2] > 50))]        # the bridge has its own road
    t = np.gradient(fine[:, :2], axis=0); t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]; d, i = cKDTree(fine[:, :2]).query(np.c_[MX.ravel(), MZ.ravel()], distance_upper_bound=20); i = np.minimum(i, len(fine) - 1); d = np.minimum(d, 20)
    r = np.c_[MX.ravel(), MZ.ravel()] - fine[i, :2]; side = np.sign(t[i, 0] * r[:, 1] - t[i, 1] * r[:, 0]); ends = (i < 3) | (i > len(fine) - 4); d = d.reshape(MX.shape); better = d < best; best = np.where(better, d, best)
    if k < 3: line = np.where(better & (d < 9), (np.minimum(d, 2).ravel() * side).reshape(MX.shape), line)       # only the great roads have a line in the middle
    else: line = np.where(better & (d < 4.5), 2., line)
np.dstack([best, line]).astype("<f2").tofile(os.path.join(OUT, "road_distance.bin"))
MH = at(np.where(np.abs(H - OPEN) > .6, OPEN, H), MX, MZ, 3); gz, gx = np.gradient(MH, 2.0); nrm = np.dstack([-gx, np.ones_like(gx), -gz]); nrm /= np.linalg.norm(nrm, axis=2, keepdims=True); Image.fromarray(((nrm * .5 + .5) * 255).round().astype("u1")).save(os.path.join(OUT, "normals.png"))

# ------------------------------------------------------------------ colour of the ground, 1 m
GX, GZ = np.meshgrid(np.arange(X1 - X0, dtype='f4') + X0 + .5, np.arange(Z1 - Z0, dtype='f4') + Z0 + .5); big = lambda a: np.asarray(Image.fromarray(a.astype("f4")).resize((X1 - X0, Z1 - Z0), Image.BICUBIC)); steep = big(np.hypot(gx, gz)); GH = big(MH)
grain = rng.random(GX.shape, 'f4'); spots = big(perlin(MX / 9, MZ / 9)[0]); broad = big(perlin(MX / 60 + 4, MZ / 60)[0] + .5 * perlin(MX / 24, MZ / 24 + 8)[0])
col = np.array([48, 66, 20.]) + broad[..., None] * [15, 10, 6] + spots[..., None] * [10, 9, 5]; hard = np.zeros(GX.shape)
def lay(c, w): global col; col = col * (1 - w[..., None]) + np.asarray(c, float) * w[..., None]
sand = smooth(190, 40, big(map_coordinates(distance_transform_edt(np.isnan(n)) * 1.2, [((MZ - NEVADA[2]) / .6 + 800) / 2 - .5 + PAD, ((MX - NEVADA[0]) / .6 + 1140) / 2 - .5 + PAD], order=1, mode="constant", cval=400)) + 30 * broad) * smooth(-70, -170, GZ + 25 * broad)
desert = np.array([168, 118, 80]) + broad[..., None] * [18, 14, 12] + spots[..., None] * [16, 13, 11] + (grain[..., None] - .5) * 26; bush = (spots + broad > .75)[..., None]; desert = np.where(bush, desert * [.72, .8, .66], desert); lay(desert, sand)
px, pz = np.floor((GX + 9 * np.sin(GZ / 70)) / 74).astype(int), np.floor(GZ / 52).astype(int); lot = GRAD[pz & 255, px & 255] / 6.2832; crop = np.array([[118, 104, 44], [74, 84, 26], [96, 74, 44], [58, 82, 28], [134, 112, 52]], float)[(lot * 40).astype(int) % 5]       # fields between the two halves of the highway
rows = np.where(lot * 97 % 1 > .5, GX + 9 * np.sin(GZ / 70), GZ); crop = crop * (1 + .16 * np.sin(rows * 2.1))[..., None] + spots[..., None] * 9; rim_ = np.minimum((GX + 9 * np.sin(GZ / 70)) % 74, GZ % 52); lay(crop, (lot * 13 % 1 > .32) * smooth(1.5, 3.5, rim_) * smooth(14, 24, np.minimum(box(GX, GZ, -1, 1, -1, 1), big(np.minimum(np.minimum.reduce([dist(p, MX, MZ)[0] for p in paved]), 60)))) * ((GX > 1180) & (GX < 3120) & (GZ > -10) & (GZ < 205)) * smooth(.12, .06, steep))
J = big(at(jungle, MX, MZ)); floor = np.array([52, 62, 26]) + broad[..., None] * [16, 10, 6] + spots[..., None] * [15, 11, 7]; lay(floor, J * .92)
rock = np.where(sand[..., None] > .5, np.array([164, 98, 68]) + 22 * np.sin(GH * .55 + 2 * broad)[..., None] * [1, .8, .7], np.array([98, 92, 80.])) + broad[..., None] * 16 + spots[..., None] * 14; lay(rock, smooth(.55, .95, steep + .12 * spots))
lay([210, 214, 222], smooth(150, 185, GH + 14 * broad) * smooth(1.2, .8, steep))
stone = np.array([168, 156, 136]) - 26 * ((np.minimum((GX % 3), (GZ % 3)) < 1)[..., None]) + (grain[..., None] - .5) * 10; near_m = big(np.minimum.reduce([np.full(MX.shape, 40.)] + [dist(p, MX, MZ)[0] for p in (madrid, np.vstack(inner))])); w = smooth(13, 11.5, near_m); lay(stone, w); hard = np.maximum(hard, w)
soil = np.array([124, 92, 60]) + spots[..., None] * 16 + (grain[..., None] - .5) * 18
for p in dirt: d = big(np.minimum(dist(p, MX, MZ)[0], 40)); lay(soil * (1 - .22 * smooth(.9, .3, abs(d - 1.1))[..., None]), smooth(4.2, 2.6, d + spots * .8) * .95)
for (x, z), s in ((CAMP, 22), (HUTS, 20)): lay(soil, smooth(s + 6, s - 4, np.hypot(GX - x, GZ - z) + 5 * spots) * .9)
lay([150, 134, 100], smooth(1.16, 1.03, shore(GX, GZ)) * .85); lay([172, 134, 100], (GZ < -100) * smooth(RESERVOIR_LEVEL + 2.4, RESERVOIR_LEVEL + .4, GH) * (GH < RESERVOIR_LEVEL + 4) * sand)
for r, c in (((870, 1770, 697, 743), 62), ((870, 1770, 628, 652), 98), ((880, 904, 652, 697), 98), ((1290, 1314, 612, 697), 98), ((1040, 1064, 612, 628), 98), ((1640, 1664, 612, 628), 98), ((1736, 1760, 652, 697), 98), ((1140, 1460, 404, 430), 82)):
    w = smooth(1, -1, box(GX, GZ, *r)); lay(np.full(3, float(c)) + (grain[..., None] - .5) * 8, w); hard = np.maximum(hard, w)
a = box(GX, GZ, 1000, 1700, 470, 612); w = smooth(3, 1, a); lay(np.array([112, 112, 108]) - 16 * ((np.minimum(GX % 8, GZ % 8) < 1)[..., None]) + (grain[..., None] - .5) * 8, w); hard = np.maximum(hard, w)
road = big(np.minimum(abs(best), 20)); lay(soil * .92, smooth(5.6, 4.2, road + spots * .5) * (hard < .5)); lay([70, 70, 72], smooth(4.4, 3.4, road)); 
ao = np.clip(1 - .03 * np.clip(big(gaussian_filter(MH, 5) - MH), 0, 9) - .012 * np.clip(big(gaussian_filter(MH, 18) - MH), 0, 22), .5, 1)

# ------------------------------------------------------------------ plants: 0 broadleaf, 1 pine, 2 rock, 3 jungle tree, 4 palm, 5 bush
plants, cells = [], {}
to_paved = np.minimum.reduce([dist(p, X, Z)[0] for p in paved]); rd = lambda x, z: at(to_paved, x, z); C = np.c_[rng.uniform(X0 + 25, X1 - 25, 160000), rng.uniform(Z0 + 25, Z1 - 25, 160000)]; cx, cz = C.T
y = at(H, cx, cz); gz_, gx_ = np.gradient(H, STEP); s = np.hypot(at(gx_, cx, cz), at(gz_, cx, cz)); pr = rd(cx, cz); dr = at(np.minimum.reduce([dist(p, X, Z)[0] for p in dirt]), cx, cz); jn = at(jungle, cx, cz); sd = map_coordinates(sand, [cz - Z0, cx - X0], order=0, mode="nearest"); f = perlin(cx / 110 + 3, cz / 110)[0] + .5 * perlin(cx / 40, cz / 40 + 5)[0]; mk = at(known_m, cx, cz)
field = lambda x, z: (x > 1180) & (x < 3120) & (z > -10) & (z < 205)
free_ = lambda x, z: (~field(x, z) | (rng.random(len(x)) < .12)) & (box(x, z, *AIRPORT) > 12) & (shore(x, z) > 1.07) & (np.hypot(x - CAMP[0], z - CAMP[1]) > 27) & (np.hypot(x - HUTS[0], z - HUTS[1]) > 24) & (box(x, z, 330, 850, 270, 350) > 0)
ok = free_(cx, cz); hs = np.array(houses); ok &= cKDTree(hs[:, [0, 2]]).query(C)[0] > 13; ok &= (abs(cx - RAVINE[0] - 14 * np.sin(cz / 45)) > 14) | (cz < RAVINE[1]) | (cz > RAVINE[2]); count = [0] * 6
def put(i, kind, size, gap, most):
    x, z = C[i]; a, b = int(x // 10), int(z // 10)
    if count[kind] >= most or any((x - q[0]) ** 2 + (z - q[1]) ** 2 < max(gap, 3 if q[2] == 5 else 0) ** 2 for u in range(a - 1, a + 2) for v in range(b - 1, b + 2) for q in cells.get((u, v), ())): return
    cells.setdefault((a, b), []).append((x, z, kind)); count[kind] += 1; plants.append((x, y[i] - .15 * size, z, rng.uniform(0, 6.283), size, kind))
for i in np.flatnonzero(ok):
    if min(pr[i], 99) < 9: continue
    u = rng.random()
    if jn[i] > .5:
        if dr[i] < 5.5 or s[i] > 1.1: continue
        if u < .5: put(i, 3, rng.uniform(.8, 1.25), 7.6, 2700)
        elif u < .68: put(i, 4, rng.uniform(.8, 1.2), 7, 800)
        else: put(i, 5, rng.uniform(.9, 1.9), 2.6, 5200)
    elif sd[i] > .5:
        if y[i] < RESERVOIR_LEVEL + 1 and cz[i] > -330 or y[i] < RIVER_LEVEL + 1: continue
        if u < .03 and s[i] < .7: put(i, 5, rng.uniform(.4, .8), 9, 3000)
        elif u < .05: put(i, 2, float(np.clip(rng.lognormal(.2, .6), .4, 3.2)), 9, 700)
    elif mk[i] > 5 and s[i] < .8 and y[i] < 110 and f[i] > .08: put(i, int(y[i] + rng.normal(0, 9) > 42), rng.uniform(.8, 1.3), 11, 900)
    elif mk[i] > 5 and s[i] > .5 and u < .02: put(i, 2, float(np.clip(rng.lognormal(.2, .5), .5, 3.2)), 12, 700)
C2 = []                                       # avenue trees in Madrid and palms before the terminal
for p, gap, off, kind in ((madrid, 11, 8.6, 0),):
    t = np.gradient(p[:, :2], axis=0); t /= np.hypot(*t.T)[:, None]
    for i in range(0, len(p), gap):
        for side in (-1, 1):
            q = p[i, :2] + side * off * np.array([-t[i, 1], t[i, 0]])
            if rd(q[:1], q[1:])[0] > 7.5: C2.append((*q, kind, .62))
C2 += [(x, 400., 4, .9) for x in range(1130, 1480, 22) if abs(x - 1302) > 8]
_w = np.fromfile(os.path.join(OUT, "madrid_solid.bin"), "<f4").reshape(-1, 3, 3) + MADRID[:3] if os.path.exists(os.path.join(OUT, "madrid_solid.bin")) else np.zeros((1, 3, 3)); _w = np.einsum("wk,tkc->twc", rng.dirichlet((.6, .6, .6), 300), _w).reshape(-1, 3); _w = cKDTree(_w[_w[:, 1] - at(H, _w[:, 0], _w[:, 2]) < 9][:, [0, 2]])      # not into the houses
plants[:] = [p for p in plants if p[5] > 2 or _w.query((p[0], p[2]), distance_upper_bound=9)[0] > 3.4 * p[4]]; C2 = [c for c in C2 if _w.query(c[:2], distance_upper_bound=9)[0] > 3.4 * c[3]]
for x, z, kind, size in C2: plants.append((x, float(at(H, x, z)) - .1, z, x, size, kind)); count[kind] += 1
plants.sort(key=lambda p: (p[2] // 128, p[0] // 128)); np.array([p for p in plants if p[5] < 3], "<f4").tofile(os.path.join(OUT, "plants.bin")); np.array([(*p[:5], p[5] - 3) for p in plants if p[5] > 2], "<f4").tofile(os.path.join(OUT, "jungle.bin")); print("plants", count)
shade = np.ones(GX.shape)
for x, _, z, _, size, kind in plants:
    r = size * (3.3, 2.7, 1.5, 4.6, 2.6, 1.3)[int(kind)]; i, j = int(x - X0), int(z - Z0); R = int(r + 2); ys, xs = np.mgrid[max(j - R, 0):min(j + R + 1, 2048), max(i - R, 0):min(i + R + 1, 3072)]; shade[ys, xs] *= 1 - .45 * smooth(r, r * .25, np.hypot(xs + .5 + X0 - x, ys + .5 + Z0 - z))
Image.fromarray(np.dstack([(col.clip(0, 255) * (ao * np.maximum(shade, .4))[..., None]).clip(0, 255), 255 * hard]).round().astype("u1"), "RGBA").save(os.path.join(OUT, "ground_map.png"))

# ------------------------------------------------------------------ lamps, files
lamps = []
def light(path, every, off, where=lambda x, z: True):
    t = np.gradient(path[:, :2], axis=0); t /= np.hypot(*t.T)[:, None]
    for k, i in enumerate(range(4, len(path) - 3, every)):
        side = 1 if k % 2 else -1; q = path[i, :2] + side * off * np.array([-t[i, 1], t[i, 0]]); inward = path[i, :2] - q
        if where(*q) and rd(q[:1], q[1:])[0] > off - 1: lamps.append((q[0], float(at(H, *q)) - .05, q[1], np.arctan2(*inward)))
light(madrid, 13, 6.2); light(highway, 22, 5.0, lambda x, z: 1780 < x < 2140 and z > 100 or x < 1000 or 1220 < x < 1380 and z > 100); np.array(lamps, "<f4").tofile(os.path.join(OUT, "lamps.bin"))
SLABS = np.zeros(H.shape, bool)             # tools/build_places.py puts slabs of concrete there
for r in ((870, 1770, 697, 743), (870, 1770, 628, 652), (1000, 1700, 470, 612), (1140, 1460, 404, 430), (880, 904, 640, 710), (1290, 1314, 600, 710), (1736, 1760, 640, 710), (1040, 1064, 600, 640), (1640, 1664, 600, 640)): SLABS |= (X > r[0]) & (X < r[1]) & (Z > r[2]) & (Z < r[3])
np.array(houses, "<f4").tofile(os.path.join(OUT, "houses.bin")); np.where(SLABS, H - .5, H).astype("<f4").tofile(os.path.join(OUT, "heights.bin"))
for name, p in (("highway", highway), ("madrid_road", madrid), ("nevada_road", nevada), ("jungle_road", jungle_road)): p[:, [0, 2, 1]].astype("<f4").tofile(os.path.join(OUT, name + ".bin")); print(name, len(p) * 2, "m, steepest %.0f %%" % (50 * abs(np.diff(p[:, 2])).max()), "height", p[:, 2].min().round(), p[:, 2].max().round())
PLACES = [*LAKE, LAKE_LEVEL, RESERVOIR_LEVEL, RIVER_LEVEL, AIRPORT_LEVEL, *CAMP, float(at(H, *CAMP)), *HUTS, float(at(H, *HUTS)), trail_y]; np.array(PLACES, "<f4").tofile(os.path.join(OUT, "places.bin")); print("houses", len(houses), "lamps", len(lamps), "places", np.round(PLACES, 1))
if os.environ.get("PREVIEW"):
    l = np.clip(nrm @ np.array([-.5, .6, -.6]), 0, 1); im = np.asarray(Image.fromarray(np.dstack([col.clip(0, 255) * (ao * shade)[..., None]]).astype("u1")).resize((1536, 1024))) * (.45 + .9 * l)[..., None]; Image.fromarray(im.clip(0, 255).astype("u1")).save(os.environ["PREVIEW"])
