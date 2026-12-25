"""Builds the open world's data in world/terrain/: heights, normals, road, trees and textures.

Run:  pip install pillow numpy
      python3 tools/build_world.py

The world is 1024 x 1024 m, centred on the origin, with x to the right and z to the south as in
Godot. The hero's house stands on level ground at the origin; a ring road passes in front of it.
Files (little-endian float32):
  heights.bin  513 x 513 heights, 2 m apart, row by row from -z to +z
  plants.bin   x, y, z, turn, scale, kind (0 broadleaf, 1 pine, 2 rock) per plant
  road_distance.bin  1024 x 1024 signed distances to the road as float16, 1 m apart
  lamps.bin    x, y, z, turn per street lamp
  lake.bin     x, z, reach and level of the lake
  ../village/houses.bin  x, y, z, turn, design, colour per village house
  road.bin     x, y, z per point of the road's centre line, about 2 m apart
"""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "world", "terrain")
TEX = os.path.join(OUT, "textures")
os.makedirs(TEX, exist_ok=True)
HALF, STEP, N = 512, 2, 513
ROAD_HALF_WIDTH = 3.6
rng = np.random.default_rng(21)
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

# ------------------------------------------------------------------ heights
GRAD = rng.random((256, 256)) * 2 * np.pi
def perlin(x, z):
    """Gradient noise and its derivatives."""
    i, j = np.floor(x).astype(int), np.floor(z).astype(int); fx, fz = x - i, z - j
    def corner(a, b):
        t = GRAD[(j + b) & 255, (i + a) & 255]; gx, gz = np.cos(t), np.sin(t)
        return gx * (fx - a) + gz * (fz - b), gx, gz
    u, v = (f ** 3 * (f * (f * 6 - 15) + 10) for f in (fx, fz)); du, dv = (30 * f * f * (f * (f - 2) + 1) for f in (fx, fz))
    (a, ax, az), (b, bx, bz), (c, cx, cz), (d, dx, dz) = corner(0, 0), corner(1, 0), corner(0, 1), corner(1, 1)
    k = a - b - c + d
    val = a + u * (b - a) + v * (c - a) + u * v * k
    ddx = ax + u * (bx - ax) + v * (cx - ax) + u * v * (ax - bx - cx + dx) + du * (b - a + v * k)
    ddz = az + u * (bz - az) + v * (cz - az) + u * v * (az - bz - cz + dz) + dv * (c - a + u * k)
    return val, ddx, ddz

def eroded(x, z, octaves):
    """Octaves are damped on slopes, which leaves sharp ridges and smooth valleys."""
    total, sx, sz, amp = 0, 0, 0, 1.0
    for _ in range(octaves):
        n, dx, dz = perlin(x, z); sx, sz = sx + dx * .8, sz + dz * .8
        total = total + amp * n / (1 + sx * sx + sz * sz); amp *= .5
        x, z = 1.6 * x - 1.2 * z + 3.7, 1.2 * x + 1.6 * z + 8.1
    return total

def natural(x, z):
    r = np.hypot(x * .92, z - 165) + 75 * perlin(x / 150 + 31, z / 150 + 12)[0] + 25 * perlin(x / 50 + 3, z / 50 + 60)[0]
    edge = np.maximum(abs(x), abs(z))
    mountain = smooth(235, 560, r) * .8 + smooth(400, 512, edge) * .45
    ridge = np.clip(eroded(x / 210 + 5.3, z / 210 + 2.1, 8) + .55, 0, None)
    hills = eroded(x / 130 + 40, z / 130 + 17, 6)
    return mountain * (55 + 185 * ridge) + hills * 13 * smooth(40, 160, np.hypot(x, z)) + 3 * smooth(60, 200, r)

axis = np.arange(N) * STEP - HALF; X, Z = np.meshgrid(axis, axis)
H = natural(X, Z)
H *= smooth(34, 95, np.hypot(X, Z + 6))                # level ground around the house

# ------------------------------------------------------------------ road: one closed loop
P = np.array([(0, 26), (85, 24), (180, 66), (262, 160), (232, 285), (110, 345), (-40, 318), (-170, 340), (-292, 262), (-268, 120), (-190, 52), (-90, 28)], float)
def spline(P, per):
    out = []
    for i in range(len(P)):
        a, b, c, d = (P[(i + k) % len(P)] for k in (-1, 0, 1, 2)); t = np.arange(per)[:, None] / per
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.concatenate(out)
def even(c, step):
    q = np.vstack([c, c[:1]]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]
    n = int(round(s[-1] / step)); t = np.arange(n) * s[-1] / n
    return np.c_[np.interp(t, s, q[:, 0]), np.interp(t, s, q[:, 1])], s[-1]
road, LENGTH = even(spline(P, 200), 2.0)

def sample(grid, x, z):
    u, v = np.clip((x + HALF) / STEP, 0, N - 1.001), np.clip((z + HALF) / STEP, 0, N - 1.001)
    i, j = u.astype(int), v.astype(int); fu, fv = u - i, v - j
    return (grid[j, i] * (1 - fu) + grid[j, i + 1] * fu) * (1 - fv) + (grid[j + 1, i] * (1 - fu) + grid[j + 1, i + 1] * fu) * fv
ry = sample(H, *road.T); k = np.exp(-.5 * (np.arange(-60, 61) / 20) ** 2); k /= k.sum()
ry = np.convolve(np.r_[ry[-60:], ry, ry[:60]], k, "valid")
ry *= smooth(40, 110, np.hypot(*road.T))
print("road %.0f m, steepest %.1f %%" % (LENGTH, 100 * abs(np.diff(ry)).max() / 2))

def nearest(x, z):
    """Signed distance to the road (positive inside the loop), and the index along it."""
    shape = x.shape; q = np.c_[x.ravel(), z.ravel()]; dist = np.full(len(q), 1e9); idx = np.zeros(len(q), int)
    for s in range(0, len(q), 20000):
        d = ((q[s:s + 20000, None] - road[None]) ** 2).sum(2); idx[s:s + 20000] = d.argmin(1); dist[s:s + 20000] = d.min(1)
    T = np.roll(road, -1, 0) - np.roll(road, 1, 0); T /= np.hypot(*T.T)[:, None]
    rel = q - road[idx]; along = (rel * T[idx]).sum(1); side = T[idx, 0] * rel[:, 1] - T[idx, 1] * rel[:, 0]
    d = np.where(np.sqrt(dist) < 12, abs(side), np.sqrt(dist)) * np.sign(side)
    return d.reshape(shape), (idx + along / 2).reshape(shape)
D, I = nearest(X, Z)
level = np.interp(I, np.arange(-1, len(ry) + 1), np.r_[ry[-1], ry, ry[0]])
w = 1 - smooth(6.5, 30, abs(D)); H = H * (1 - w) + level * w

# ------------------------------------------------------------------ village: level ground for every house
WILD = H.copy()             # plants are chosen on this, so that a new house does not move the whole forest
DESIGNS = ["villa", "bungalow", "cottage", "shop"]
SIZES = [(5.4, 6.6, 4.4, 6.6), (7.5, 6.3, 3.9, 6.5), (5, 5, 4, 5), (4.2, 4.2, 3.4, 6)]     # reach to the left, right, back, front
HOUSES = [  # index along the road (lamps stand at 8, 28, 48, ...), side (1: inside the loop), design, colour
    (-2, 1, 3, 0), (18, -1, 0, 0), (18, 1, 1, 1), (38, 1, 0, 2), (38, -1, 2, 3), (58, 1, 2, 1), (-22, 1, 2, 4), (-22, -1, 1, 2), (-42, 1, 0, 3), (-42, -1, 0, 4),
    (178, 1, 2, 0), (278, 1, 3, 3), (298, 1, 1, 0), (418, 1, 0, 1), (438, 1, 2, 2), (558, 1, 1, 4)]
SETBACK = 16
RT = np.roll(road, -1, 0) - np.roll(road, 1, 0); RT /= np.hypot(*RT.T)[:, None]; houses = []
for i, side, kind, colour in HOUSES:
    i %= len(road); q = road[i] + side * SETBACK * np.array([-RT[i, 1], RT[i, 0]]); inward = road[i] - q
    houses.append((q[0], ry[i], q[1], np.arctan2(inward[0], inward[1]), kind, colour))
def local(h, x, z):          # position in front of (z) and beside (x) a house
    c, s = np.cos(h[3]), np.sin(h[3]); return (x - h[0]) * c - (z - h[2]) * s, (x - h[0]) * s + (z - h[2]) * c
def yard(h, x, z):           # distance to its outline
    u, v = local(h, x, z); l, r, b, f = SIZES[h[4]]; return np.hypot(np.maximum(np.maximum(-l - u, u - r), 0), np.maximum(np.maximum(-b - v, v - f), 0))
# ------------------------------------------------------------------ level ground for the neon city (see tools/build_city.py)
CITY = (-126, 186, -248, -56); AVENUE = 56.0            # x and z of its sides; x of the street that leads there
def city(x, z): return np.hypot(np.maximum(np.maximum(CITY[0] - x, x - CITY[1]), 0), np.maximum(np.maximum(CITY[2] - z, z - CITY[3]), 0))
def avenue(x, z): return np.hypot(np.maximum(abs(x - AVENUE) - 8, 0), np.maximum(np.maximum(CITY[3] - z, z - 26), 0))
w = (1 - smooth(3, 125, city(X, Z))) * smooth(6.5, 30, abs(D)); H = H * (1 - w)
end = float(sample(H, np.array([AVENUE]), np.array([20.]))[0]); w = (1 - smooth(1, 10, avenue(X, Z))) * smooth(3, 7, abs(D)); H = H * (1 - w) + end * smooth(-50, 10, Z) * w
print("avenue rises by %.2f m" % end)
for h in houses:
    w = (1 - smooth(1.5, 13, yard(h, X, Z))) * smooth(5, 8.5, abs(D)) * smooth(1, 4, avenue(X, Z)); H = H * (1 - w) + h[1] * w
# ------------------------------------------------------------------ lake in the middle of the ring
LAKE = (-15.0, 185.0, 74.0)                 # x, z, mean radius
def shore(x, z):                            # 1 on the shore, less inside
    a = np.arctan2(z - LAKE[1], x - LAKE[0]); r = LAKE[2] * (1 + .16 * np.sin(2 * a + .6) + .09 * np.sin(3 * a + 2.1) + .05 * np.sin(5 * a + .3))
    return np.hypot(x - LAKE[0], z - LAKE[1]) / r
f = shore(X, Z); LAKE_LEVEL = float(np.percentile(H[f < 1.15], 35))
bed = LAKE_LEVEL + np.where(f < 1, -1.35 * smooth(1, .72, f), 2.6 * np.clip(f - 1, 0, 1)); w = 1 - smooth(1.05, 1.75, f); H = H * (1 - w) + bed * w
r = LAKE[2] * 1.32 + 4; square = np.maximum(abs(X - LAKE[0]), abs(Z - LAKE[1])) < r   # no second pond in a hollow beside it
H = np.where(square & (f > 1), np.maximum(H, LAKE_LEVEL + np.minimum((f - 1) * 2.6, .3)), H)
np.array([LAKE[0], LAKE[1], LAKE[2] * 1.32, LAKE_LEVEL], "<f4").tofile(os.path.join(OUT, "lake.bin")); print("lake level", round(LAKE_LEVEL, 2))
np.array(houses, "<f4").tofile(os.path.join(OUT, "..", "village", "houses.bin")); print("houses", len(houses), "moved the ground by", abs(H - WILD).max().round(1))
H.astype("<f4").tofile(os.path.join(OUT, "heights.bin"))
np.c_[road[:, 0], ry, road[:, 1]].astype("<f4").tofile(os.path.join(OUT, "road.bin"))

# ------------------------------------------------------------------ 1 m maps
M = 1024; ax = np.arange(M) + .5 - HALF; MX, MZ = np.meshgrid(ax, ax)
def upsample(x, z):          # Catmull-Rom through the heights, for smooth shading
    def w4(t): return [((-t + 2) * t - 1) * t / 2, ((3 * t - 5) * t * t + 2) / 2, ((-3 * t + 4) * t + 1) * t / 2, (t - 1) * t * t / 2]
    u, v = (x + HALF) / STEP, (z + HALF) / STEP; i, j = np.floor(u).astype(int), np.floor(v).astype(int); a, b = w4(u - i), w4(v - j); r = 0
    for q in range(4):
        for p in range(4): r = r + a[p] * b[q] * H[np.clip(j + q - 1, 0, N - 1), np.clip(i + p - 1, 0, N - 1)]
    return r
MH = upsample(MX, MZ); MD, MI = nearest(MX, MZ)
gz, gx = np.gradient(MH); steep = np.hypot(gx, gz)
crag = eroded(MX / 14, MZ / 14, 5) * 5 * smooth(.45, .9, steep)
gz2, gx2 = np.gradient(MH + crag); nrm = np.dstack([-gx2, np.ones_like(gx), -gz2]); nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
Image.fromarray(((nrm * .5 + .5) * 255).round().astype("u1")).save(os.path.join(TEX, "normals.png"))
# finer distance next to the road, as half floats: 8 bits would make the painted lines jagged
fine, _ = even(road, .125); near = abs(MD) < 11; q = np.c_[MX[near], MZ[near]]; best = np.full(len(q), 1e9); pick = np.zeros(len(q), int)
base = (MI[near] * len(fine) / len(road)).round().astype(int)
for o in range(-24, 25):
    k = (base + o) % len(fine); dd = ((q - fine[k]) ** 2).sum(1); m = dd < best; best[m], pick[m] = dd[m], k[m]
FT = np.roll(fine, -4, 0) - np.roll(fine, 4, 0); FT /= np.hypot(*FT.T)[:, None]; rel = q - fine[pick]
MD[near] = FT[pick, 0] * rel[:, 1] - FT[pick, 1] * rel[:, 0]
np.clip(MD, -20, 20).astype("<f2").tofile(os.path.join(OUT, "road_distance.bin"))
# R: distance to the road up to 8 m; G, B: position along it as an angle (8 m per turn); A: bare ground
turns = round(LENGTH / 8); ang = MI / len(road) * turns * 2 * np.pi
drive = np.maximum(abs(MX + 2.05) - 1.1, np.maximum(1 - MZ, MZ - 24))
house = np.maximum(abs(MX) - 6.2, abs(MZ + 13.4) - 5.8); path = np.maximum(abs(MX + 2.05) - 1, np.maximum(-9 - MZ, MZ - 1.6))
yards = []
for h in houses:
    u, v = local(h, MX, MZ); f = SIZES[h[4]][3]; yards += [1 - smooth(-.6, .3, yard(h, MX, MZ)), 1 - smooth(-.4, .5, np.maximum(abs(u + (1 if h[4] == 0 else 0)) - 1.2, np.maximum(f - .5 - v, v - SETBACK + 3)))]
yards.append(1 - smooth(1.02, 1.12, shore(MX, MZ) + .05 * (perlin(MX / 6, MZ / 6)[0])))
yards.append(1 - smooth(.5, 1.5, np.minimum(city(MX, MZ), avenue(MX, MZ))))
bare = np.maximum.reduce(yards + [1 - smooth(-.4, .8, drive), 1 - smooth(-.5, .3, house), 1 - smooth(-.3, .3, path)])
mask = np.dstack([np.clip(abs(MD) / 8, 0, 1), np.cos(ang) * .5 + .5, np.sin(ang) * .5 + .5, bare])
Image.fromarray((mask * 255).round().astype("u1"), "RGBA").save(os.path.join(TEX, "road_mask.png"))

# ------------------------------------------------------------------ plants
plants = []; cell = {}
def free(x, z, gap):
    a, b = int(x // 8), int(z // 8)
    return all((x - q[0]) ** 2 + (z - q[1]) ** 2 > gap * gap for i in range(a - 2, a + 3) for j in range(b - 2, b + 3) for q in cell.get((i, j), ()))
C = rng.uniform(-HALF + 12, HALF - 12, (60000, 2)); cx, cz = C.T
y = sample(WILD, cx, cz); gzH, gxH = np.gradient(WILD, STEP); s = np.hypot(sample(gxH, cx, cz), sample(gzH, cx, cz))
f = perlin(cx / 90 + 9, cz / 90 + 4)[0] + .5 * perlin(cx / 35 + 1, cz / 35 + 7)[0]
d = abs(nearest(cx, cz)[0]); hd = np.maximum(abs(cx), abs(cz + 12))
count = [0, 0, 0]; TREES = 1500                         # more look better and make weak phones stutter
for i in range(len(C)):
    if d[i] < 13 or hd[i] < 22: continue
    high = (y[i] - 22) / 25 + rng.normal(0, .5); u = rng.random()
    if s[i] > .45 and u < .05 and count[2] < 500: kind, size, gap = 2, rng.lognormal(.1, .5), 5
    elif s[i] < .8 and y[i] < 120 + rng.normal(0, 10) and f[i] > -.02 + rng.normal(0, .08) and count[0] + count[1] < TREES:
        kind = int(high > .5); size, gap = rng.uniform(.75, 1.25), 7.5 if kind else 10
    elif u < .0012 and s[i] < .4: kind, size, gap = (0, rng.uniform(.9, 1.3), 14) if y[i] < 40 else (1, rng.uniform(.8, 1.2), 14)
    elif u > .997 and s[i] < .5: kind, size, gap = 2, rng.uniform(.3, .9), 6
    else: continue
    if not free(*C[i], gap): continue
    cell.setdefault((int(C[i][0] // 8), int(C[i][1] // 8)), []).append(C[i]); count[kind] += 1
    plants.append((C[i][0], y[i] - (.12 if kind < 2 else .25 * size), C[i][1], rng.uniform(0, 2 * np.pi), min(size, 3.2), kind))
for x, z, k_ in ((-15, -4, 0), (14.5, -20, 0), (6, -31, 1)):   # around the garden
    plants.append((x, sample(H, np.array([x]), np.array([z]))[0] - .1, z, x, 1.05, k_))
def in_yard(p):
    if shore(p[0], p[2]) < 1.1 or city(p[0], p[2]) < 5 or avenue(p[0], p[2]) < 4: return True
    return any(yard(h, p[0], p[2]) < (1.2 if p[5] == 2 else 3.4) or (abs(local(h, p[0], p[2])[0]) < 2.5 and 0 < local(h, p[0], p[2])[1] < SETBACK) for h in houses)
plants = [p for p in plants if not in_yard(p)]
plants = [(p[0], p[1] + float(sample(H, np.array([p[0]]), np.array([p[2]]))[0] - sample(WILD, np.array([p[0]]), np.array([p[2]]))[0]), *p[2:]) for p in plants]
plants.sort(key=lambda p: (p[2] // 128, p[0] // 128))
np.array(plants, "<f4").tofile(os.path.join(OUT, "plants.bin")); print("plants", count)

# how much light reaches the ground, 2048 x 2048: hollows, trees, rocks and the house (see bake_world.gd)
def blur(a, r):
    for _ in range(2):
        for ax_ in (0, 1):
            c = np.cumsum(np.pad(a, [(r + 1, r) if k == ax_ else (0, 0) for k in (0, 1)], "edge"), ax_)
            a = (np.take(c, range(2 * r + 1, c.shape[ax_]), ax_) - np.take(c, range(c.shape[ax_] - 2 * r - 1), ax_)) / (2 * r + 1)
    return a
ao = np.clip(1 - .05 * np.clip(blur(MH, 5) - MH, 0, 9) - .02 * np.clip(blur(MH, 22) - MH, 0, 18), .45, 1)
light = np.asarray(Image.fromarray(ao.astype("f4")).resize((2048, 2048), Image.BICUBIC)).copy()
for x, _, z, _, size, kind in plants:
    r = size * (3.3, 2.7, 1.5)[int(kind)] * 2; u, v = (x + HALF) * 2, (z + HALF) * 2; R = int(r + 2); i, j = int(u), int(v)
    ys, xs = np.mgrid[max(j - R, 0):min(j + R + 1, 2048), max(i - R, 0):min(i + R + 1, 2048)]
    light[ys, xs] *= 1 - (.5, .5, .6)[int(kind)] * smooth(r, r * .25, np.hypot(xs + .5 - u, ys + .5 - v))
g = (np.arange(2048) + .5) / 2 - HALF; GX, GZ = np.meshgrid(g, g)
light *= .5 + .5 * smooth(-.6, 1.6, np.maximum(abs(GX) - 5.6, np.where(GZ > -11, GZ + 11, -19 - GZ)))
for h in houses: light *= .45 + .55 * smooth(-.4, 1.8, yard(h, GX, GZ))
Image.fromarray((np.clip(light, 0, 1) * 255).astype("u1")).save(os.path.join(HERE, "ground_shade.png"))

T = np.roll(road, -1, 0) - np.roll(road, 1, 0); T /= np.hypot(*T.T)[:, None]; lamps = []
for n, i in enumerate(range(8, len(road) - 6, 20)):
    side = 1 if n % 2 else -1; q = road[i] + side * 5.0 * np.array([-T[i, 1], T[i, 0]]); inward = road[i] - q
    lamps.append((q[0], sample(H, q[:1], q[1:])[0] - .05, q[1], np.arctan2(inward[0], inward[1])))
np.array(lamps, "<f4").tofile(os.path.join(OUT, "lamps.bin")); print("lamps", len(lamps), "highest", H.max().round(), "max slope at home", abs(H[(abs(X) < 30) & (abs(Z + 6) < 26)]).max())

# ------------------------------------------------------------------ tiling textures
S = 1024; fy, fx = np.meshgrid(np.fft.fftfreq(S, 1 / S), np.fft.fftfreq(S, 1 / S), indexing="ij"); fr = np.hypot(fx, fy)
def noise(lo, hi, p=1):
    a = np.where((fr >= lo) & (fr <= hi), 1 / np.maximum(fr, 1) ** p, 0)
    n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((S, S))) * a).real
    return np.clip(n / n.std() / 5 + .5, 0, 1)
def save(name, rgb, height=None, strength=1):
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("u1")).save(os.path.join(TEX, name + ".jpg"), quality=90)
    if height is None: return
    gx = np.roll(height, -1, 1) - np.roll(height, 1, 1); gy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    n = np.dstack([-gx * strength, gy * strength, np.ones_like(gx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype("u1")).save(os.path.join(TEX, name + "_normal.jpg"), quality=90)
big, mid, fine = noise(1, 8), noise(6, 60), noise(60, 500)
crack = np.clip(abs(noise(3, 40) - .5) * 14, 0, 1); crack2 = np.clip(abs(noise(10, 120) - .5) * 9, 0, 1)
h = .5 * noise(1, 200, 1.5) + .3 * crack + .2 * crack2
save("rock", (np.array([.44, .41, .37]) * (.45 + .75 * h[..., None])) * (1 + (big[..., None] - .5) * np.array([.35, .3, .2])) * (.85 + .3 * fine[..., None]), h + fine * .06, 9)
agg = noise(120, 500, 0)
save("asphalt", np.array([.155, .155, .16]) * (.6 + .5 * agg + .3 * big)[..., None] * (.75 + .25 * np.clip(abs(noise(2, 18) - .5) * 60, 0, 1))[..., None], agg, 2.2)
save("dirt", np.array([.36, .28, .19]) * (.5 + .5 * mid + .5 * fine)[..., None], mid + fine * .6, 3)
c = noise(2, 128, 1.7); Image.fromarray((c * 255).astype("u1")).save(os.path.join(TEX, "clouds.png"))

# overview, to look at while editing (not shipped)
if os.environ.get("PREVIEW"):
    l = np.clip(nrm @ np.array([-.5, .6, -.6]), 0, 1)[..., None]; img = np.where((steep > .75)[..., None], [.5, .48, .45], [.3, .42, .2]) * (.3 + l)
    img[abs(MD) < ROAD_HALF_WIDTH] = .1
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype("u1")); px = im.load()
    for p in plants: px[int(p[0] + HALF), int(p[2] + HALF)] = [(20, 90, 20), (10, 50, 40), (200, 200, 200)][int(p[5])]
    im.save(os.environ["PREVIEW"])
