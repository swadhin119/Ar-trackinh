"""Builds world/house/house.glb and its tiling textures: the hero's small house.

Run:  pip install bpy pillow numpy
      python3 tools/build_house.py

Written in Godot's axes: Y up, metres, the front of the house faces +Z.
Objects named "*-colonly" become collision only; names starting with "Furn" are furniture,
which house.gd moves to its own layer so that the camera does not bump into it.
"""
import os
import bpy
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "world", "house")
TEX = os.path.join(OUT, "textures")
rng = np.random.default_rng(3)

# ------------------------------------------------------------------ textures
N = 1024
YY, XX = np.mgrid[0:N, 0:N] / N

def noise(lo, hi, ax=1.0, ay=1.0):
    """Tileable noise in 0..1 with features between lo and hi cycles per tile."""
    fy, fx = np.meshgrid(np.fft.fftfreq(N, 1 / N) * ay, np.fft.fftfreq(N, 1 / N) * ax, indexing="ij")
    f = np.hypot(fx, fy); amp = np.where((f >= lo) & (f <= hi), 1 / np.maximum(f, 1), 0)
    n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return np.clip(n / n.std() / 5 + .5, 0, 1)

def save(name, rgb, height, strength):
    rgb = np.clip(rgb, 0, 1)
    Image.fromarray((rgb * 255).astype("u1")).save(os.path.join(TEX, name + ".jpg"), quality=90)
    gx = np.roll(height, -1, 1) - np.roll(height, 1, 1); gy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    n = np.dstack([-gx * strength, gy * strength, np.ones_like(gx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype("u1")).save(os.path.join(TEX, name + "_normal.jpg"), quality=90)

def tint(base, *terms):
    out = np.ones((N, N, 3)) * base
    for t, k in terms: out = out * (1 + (t[..., None] - .5) * np.array(k))
    return out

def cells(nx, ny, gap, offset=.5):
    """Running-bond pattern: random value per cell and distance-based joint mask."""
    y = YY * ny; row = np.floor(y).astype(int); x = XX * nx + (row % 2) * offset; col = np.floor(x).astype(int) % nx
    val = rng.random((ny, nx))[row, col]; fx, fy = x % 1, y % 1
    d = np.minimum(np.minimum(fx, 1 - fx) / nx, np.minimum(fy, 1 - fy) / ny)
    return val, np.clip(d / gap, 0, 1), fx, fy

def textures():
    os.makedirs(TEX, exist_ok=True)
    big, mid, fine = noise(1, 6), noise(6, 60), noise(60, 400)
    save("plaster", tint((.86, .80, .68), (big, (.16, .17, .2)), (mid, .07), (fine, .06)), mid * .5 + fine * .5, 2.5)
    save("plaster_inside", tint((.87, .86, .82), (big, .05), (fine, .04)), fine, 1.2)
    v, j, _, _ = cells(4, 8, .008)
    m = j[..., None]
    save("stone", tint((.50, .47, .43), (v, .5), (mid, .5), (fine, .35)) * (.45 + .55 * m), j * .7 + mid * .8 + fine * .25, 5)
    v, j, _, _ = cells(5, 5, .004, 0)
    save("tiles", tint((.80, .77, .72), (v, .08), (big, .08), (mid, .06)) * (.6 + .4 * j[..., None]), j, 2)
    # planks run along V
    k = 7; col = np.floor(XX * k).astype(int); fx = XX * k % 1; v = rng.random(k)[col]
    grain = noise(3, 300, ax=.12 * 8, ay=9); grain = np.roll(grain, 0); j = np.clip(np.minimum(fx, 1 - fx) / k / .003, 0, 1)
    save("floor_wood", tint((.45, .28, .16), (v, .45), (grain, .7), (big, .15)) * (.35 + .65 * j[..., None]), j + grain * .35, 2.5)
    save("wood", tint((.36, .20, .11), (grain, .8), (big, .2)), grain, 2)
    # clay roof tiles: overlapping rows of half-round pans
    nx, ny = 10, 6; v, _, fx, fy = cells(nx, ny, .01, 0)
    arch = np.sqrt(np.clip(1 - (2 * fx - 1) ** 2, 0, 1)); h = arch * .9 + fy * .5
    save("roof", tint((.60, .27, .16), (v, .5), (big, .4), (mid, .45), (fine, .25)) * (.45 + .55 * arch * np.clip(fy * 7 + .35, 0, 1))[..., None], h + mid * .12, 7)
    weave = (np.sin(XX * 2 * np.pi * 128) * np.sin(YY * 2 * np.pi * 128)) * .5 + .5
    save("fabric", tint((.82, .82, .82), (weave, .25), (mid, .1), (fine, .15)), weave + fine * .4, 2)
    r = np.maximum(abs(XX - .5), abs(YY - .5)); band = ((r > .40) & (r < .43)) | ((r > .30) & (r < .315)); dia = (abs((XX * 12) % 1 - .5) + abs((YY * 12) % 1 - .5) < .28) & (r < .29)
    rug = np.where((band | dia)[..., None], (.78, .66, .45), np.where((r > .43)[..., None], (.20, .10, .09), (.42, .09, .08)))
    save("rug", rug * tint(1, (weave, .25), (mid, .2)), weave + fine, 2)
    save("grass", tint((.21, .29, .10), (big, (.5, .3, .3)), (mid, (.55, .5, .4)), (fine, .9)), mid * .5 + fine, 5)

# ------------------------------------------------------------------ geometry
V3 = lambda p: (p[0], -p[2], p[1])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
BUCKET = {}     # object name -> material -> (verts, faces, uvs)

def quad_box(lo, hi, mat, obj, tile):
    lo, hi = np.array(lo, float), np.array(hi, float)
    vs, fs, uv = BUCKET.setdefault(obj, {}).setdefault(mat, ([], [], []))
    for ax in range(3):
        a, b = [(2, 1), (0, 2), (0, 1)][ax]
        for side in (0, 1):
            c = []
            for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = np.zeros(3); p[ax] = (lo, hi)[side][ax]; p[a] = (lo, hi)[s][a]; p[b] = (lo, hi)[t][b]; c.append(p)
            n = np.cross(c[1] - c[0], c[2] - c[0])[ax]
            if (n > 0) != (side == 1): c.reverse()
            i = len(vs); vs += [tuple(p) for p in c]; fs.append((i, i + 1, i + 2, i + 3))
            uv += [((p[a] - lo[a]) / (hi - lo)[a], (p[b] - lo[b]) / (hi - lo)[b]) if mat == "rug" else (p[a] / tile, p[b] / tile) for p in c]

TILE = dict(plaster=3, plaster_inside=3, stone=1.6, tiles=2, floor_wood=1.4, wood=1.2, roof=2.2, fabric=.6)
def box(lo, hi, mat, obj="House"): quad_box(lo, hi, mat, obj, TILE.get(mat.split("-")[0], 1))
COL = []
def solid(lo, hi, furn=False): COL.append((lo, hi, furn))
def sbox(lo, hi, mat, furn=False): box(lo, hi, mat); solid(lo, hi, furn)

ROUND = []
def soft(lo, hi, mat, r=.04, seg=3):
    """Box with rounded edges, for furniture."""
    ROUND.append((lo, hi, mat, r, seg))

# House: x -5.5..5.5, z -4..4; floor at y .3, ceiling at 3.4
F, H, T = .3, 3.4, .22
X0, X1, Z0, Z1 = -5.5, 5.5, -4.0, 4.0
DIV = 1.6                                   # wall between living room (left) and bedroom (right)

def wall(axis, at, a, b, openings, inner):
    """Wall along x or z. inner: +1/-1 side with interior plaster, 0 for both."""
    def piece(u0, u1, y0, y1):
        if u1 - u0 < 1e-4 or y1 - y0 < 1e-4: return
        h = T / 2
        def put(d0, d1, mat):
            lo, hi = ((u0, y0, at + d0), (u1, y1, at + d1)) if axis == "x" else ((at + d0, y0, u0), (at + d1, y1, u1))
            box(lo, hi, mat)
        if inner == 0: put(-h, h, "plaster_inside")
        elif inner > 0: put(-h, 0, "plaster"); put(0, h, "plaster_inside")
        else: put(0, h, "plaster"); put(-h, 0, "plaster_inside")
        solid(*(((u0, y0, at - h), (u1, y1, at + h)) if axis == "x" else ((at - h, y0, u0), (at + h, y1, u1))))
    u = a
    for o0, o1, sill, head in sorted(openings):
        piece(u, o0, F, H); piece(o0, o1, F, sill); piece(o0, o1, head, H); u = o1
        frame(axis, at, o0, o1, sill, head)
    piece(u, b, F, H)

def frame(axis, at, o0, o1, sill, head):
    w, d = .07, T / 2 + .03
    def put(u0, u1, y0, y1, dd, mat):
        lo, hi = ((u0, y0, at - dd), (u1, y1, at + dd)) if axis == "x" else ((at - dd, y0, u0), (at + dd, y1, u1))
        box(lo, hi, mat); return lo, hi
    put(o0, o0 + w, sill, head, d, "wood"); put(o1 - w, o1, sill, head, d, "wood"); put(o0 + w, o1 - w, head - w, head, d, "wood")
    if sill > F + .1:                       # window
        put(o0 - .06, o1 + .06, sill - .06, sill, d + .06, "stone")
        n = max(2, round((o1 - o0) / .7))
        for i in range(1, n):
            u = o0 + (o1 - o0) * i / n; put(u - .025, u + .025, sill, head - w, .03, "wood")
        put(o0 + w, o1 - w, sill + (head - sill) * .68, sill + (head - sill) * .68 + .05, .03, "wood")
        put(o0 + w, o1 - w, sill, sill + .05, .035, "wood")
        put(o0 + w, o1 - w, sill, head - w, .006, "glass")
        solid(*(((o0, sill, at - .05), (o1, head, at + .05)) if axis == "x" else ((at - .05, sill, o0), (at + .05, head, o1))))

DOOR = (-2.6, -1.5)                         # front door opening
wall("x", Z1, X0, X1, [(*DOOR, F, 2.5), (-4.8, -3.3, 1.2, 2.5), (-.7, .8, 1.2, 2.5), (2.6, 4.4, 1.2, 2.5)], -1)
wall("x", Z0, X0, X1, [(-4.4, -2.8, 1.45, 2.5), (2.7, 4.3, 1.2, 2.5)], 1)
wall("z", X0, Z0, Z1, [(.4, 2.2, 1.2, 2.5)], 1)
wall("z", X1, Z0, Z1, [(-1.0, 1.0, 1.2, 2.5)], -1)
BED_DOOR = (1.6, 2.6)
wall("z", DIV, Z0 + T / 2, Z1 - T / 2, [(*BED_DOOR, F, 2.45)], 0)

# plinth, floors, ceiling, porch
sbox((X0 - .2, 0, Z0 - .2), (X1 + .2, F - .02, Z1 + .2), "stone")
sbox((X0, F - .02, Z0), (DIV, F, Z1), "floor_wood"); sbox((DIV, F - .02, Z0), (X1, F, Z1), "floor_wood")
box((X0 + .1, F, Z0 + .1), (-1.9, F + .006, -1.7), "tiles")
sbox((X0 - .1, H, Z0 - .1), (X1 + .1, H + .12, Z1 + .1), "plaster_inside")
PZ = Z1 + 2.4                               # porch
sbox((-4.4, 0, Z1 + .2), (.3, F - .02, PZ), "stone"); box((-4.4, F - .02, Z1 + .1), (.3, F, PZ), "tiles")
solid((-4.4, 0, Z1), (.3, F, PZ))
for x in (-4.2, .1):
    sbox((x - .13, F, PZ - .33), (x + .13, 2.75, PZ - .07), "wood"); box((x - .2, F, PZ - .4), (x + .2, F + .25, PZ), "stone")
box((-4.4, 2.75, PZ - .3), (.3, 2.95, PZ - .1), "wood")
for i, y in enumerate((.2, .1)): box((-2.9, 0, PZ + i * .32), (-1.2, y, PZ + (i + 1) * .32), "stone")
for x0, x1 in ((-4.05, -3.05), (-1.05, -.05)):          # porch railing
    box((x0, 1.05, PZ - .23), (x1, 1.12, PZ - .15), "wood")
    for x in np.arange(x0 + .06, x1, .15): box((x, F, PZ - .21), (x + .035, 1.05, PZ - .175), "wood")
    solid((x0, F, PZ - .25), (x1, 1.1, PZ - .13), True)

# roofs: slabs given by four corners, thickened downwards
def slab(c, mat, t, tile):
    c = [np.array(p, float) for p in c]; n = np.cross(c[1] - c[0], c[3] - c[0]); n /= np.linalg.norm(n)
    if n[1] < 0: c = [c[1], c[0], c[3], c[2]]; n = -n
    lowr = [p - n * t for p in c]; vs, fs, uv = BUCKET.setdefault("House", {}).setdefault(mat, ([], [], []))
    ex = c[1] - c[0]; lx = np.linalg.norm(ex); ey = c[3] - c[0]; ly = np.linalg.norm(ey)
    def add(q, uvs): i = len(vs); vs.extend(tuple(p) for p in q); fs.append((i, i + 1, i + 2, i + 3)); uv.extend(uvs)
    full = [(0, 0), (lx / tile, 0), (lx / tile, ly / tile), (0, ly / tile)]
    add(c, full)
    add(lowr[::-1], full[::-1])
    for i in range(4):
        j = (i + 1) % 4; add([lowr[i], lowr[j], c[j], c[i]], [(0, 0), (1, 0), (1, .05), (0, .05)])
RIDGE, EAVE, OV = 5.3, 3.35, .7
xa, xb = X0 - OV, X1 + OV
slab([(xa, EAVE, Z1 + OV), (xb, EAVE, Z1 + OV), (xb, RIDGE, 0), (xa, RIDGE, 0)], "roof", .1, 2.2)
slab([(xb, EAVE, Z0 - OV), (xa, EAVE, Z0 - OV), (xa, RIDGE, 0), (xb, RIDGE, 0)], "roof", .1, 2.2)
slab([(-4.8, 2.92, PZ + .35), (.7, 2.92, PZ + .35), (.7, 3.45, Z1 + .3), (-4.8, 3.45, Z1 + .3)], "roof", .08, 2.2)
box((xa, RIDGE - .06, -.12), (xb, RIDGE + .07, .12), "roof")
for z0, z1 in ((Z1 + OV - .04, Z1 + OV + .02), (Z0 - OV - .02, Z0 - OV + .04)): box((xa, EAVE - .2, z0), (xb, EAVE - .02, z1), "wood")
for x in (X0 - .05, X1 + .05):              # gables
    k = (RIDGE - EAVE) / (Z1 + OV); y0 = H; zz = (RIDGE - .11 - y0) / k
    vs, fs, uv = BUCKET["House"].setdefault("plaster", ([], [], []))
    for s in (-.06, .06):
        tri = [(x + s, y0, -zz), (x + s, y0, zz), (x + s, RIDGE - .11, 0)]
        if s > 0: tri.reverse()
        i = len(vs); vs += tri; fs.append((i, i + 1, i + 2)); uv += [(p[2] / 3, p[1] / 3) for p in tri]
sbox((3.2, 3.9, -2.2), (3.9, 6.0, -1.6), "stone"); box((3.1, 6.0, -2.3), (4.0, 6.1, -1.5), "stone")

# skirting along the outer rooms
for lo, hi in (((X0 + .11, F, Z0 + .11), (X0 + .13, F + .1, Z1 - .11)), ((X1 - .13, F, Z0 + .11), (X1 - .11, F + .1, Z1 - .11)),
               ((X0 + .11, F, Z0 + .11), (X1 - .11, F + .1, Z0 + .13))): box(lo, hi, "wood")

# ------------------------------------------------------------------ furniture (heights from the floor)
def f(lo, hi): return (lo[0], lo[1] + F, lo[2]), (hi[0], hi[1] + F, hi[2])
def put(lo, hi, mat, r=.02): lo, hi = f(lo, hi); soft(lo, hi, mat, r)
def block(lo, hi): solid(*f(lo, hi), True)
# sofa against the left wall, facing the TV on the dividing wall
put((-5.3, .12, -.9), (-4.35, .42, 1.3), "fabric-sofa", .05)
put((-5.35, .12, -.9), (-5.05, .88, 1.3), "fabric-sofa", .09)
for z in (-1.1, 1.3): put((-5.35, .1, z), (-4.35, .64, z + .2), "fabric-sofa", .08)
for z in (-.88, .22): put((-5.08, .38, z), (-4.32, .56, z + 1.06), "fabric-sofa", .08)
put((-5.0, .5, -.75), (-4.8, .9, -.35), "fabric-cushion", .09); put((-5.0, .5, .75), (-4.8, .9, 1.15), "fabric-cushion", .09)
block((-5.35, 0, -1.1), (-4.35, .85, 1.5))
put((-3.6, .38, -.35), (-2.9, .43, .75), "wood", .015)
for x in (-3.55, -3.01):
    for z in (-.3, .64): put((x, 0, z), (x + .06, .38, z + .06), "wood", .005)
put((-3.55, .12, -.25), (-2.95, .15, .65), "wood", .01); block((-3.6, 0, -.35), (-2.9, .43, .75))
put((-3.35, .43, .1), (-3.13, .46, .4), "fabric-cushion", .008)
box(*f((-4.4, 0, -1.1), (-2.3, .012, 1.5)), "rug")
put((1.0, 0, -.9), (1.47, .5, 1.1), "wood", .02); block((1.0, 0, -.9), (1.47, .5, 1.1))
for z in (-.24, .42): put((.985, .06, z - .62 if z < 0 else z), (1.0, .44, z + .02 if z < 0 else z + .62), "wood", .005)
put((1.36, .78, -.65), (1.43, 1.52, .85), "black", .01); put((1.355, .8, -.63), (1.362, 1.5, .83), "screen", .001)
# kitchen along the back wall
put((-5.35, .08, -3.87), (-2.0, .86, -3.28), "wood", .01); put((-5.37, .86, -3.88), (-1.98, .9, -3.24), "tiles", .01)
for x in np.arange(-5.3, -2.1, .66): put((x, .14, -3.285), (x + .62, .8, -3.262), "white", .008); put((x + .5, .6, -3.262), (x + .52, .75, -3.24), "metal", .005)
put((-4.9, .902, -3.72), (-4.25, .915, -3.38), "metal", .003); put((-4.6, .9, -3.8), (-4.56, 1.2, -3.76), "metal", .015); put((-4.6, 1.17, -3.8), (-4.56, 1.2, -3.55), "metal", .012)
put((-3.0, .9, -3.75), (-2.4, .93, -3.35), "black", .008)
for x in (-2.86, -2.56): put((x - .09, .93, -3.64), (x + .09, .95, -3.46), "metal", .008)
put((-2.66, .95, -3.65), (-2.46, 1.1, -3.45), "metal", .05)
put((-1.9, 0, -3.87), (-1.2, 1.8, -3.2), "white", .03); put((-1.27, .9, -3.2), (-1.24, 1.5, -3.16), "metal", .008); box(*f((-1.89, 1.19, -3.2), (-1.21, 1.2, -3.195)), "black")
block((-5.35, 0, -3.88), (-1.2, 1.0, -3.2)); block((-1.9, 0, -3.88), (-1.2, 1.8, -3.2))
# dining table
put((-.75, .72, -3.1), (.75, .77, -2.2), "wood", .015)
for x in (-.68, .6):
    for z in (-3.03, -2.35): put((x, 0, z), (x + .08, .72, z + .08), "wood", .008)
block((-.75, 0, -3.1), (.75, .77, -2.2))
for x, s in ((-.45, 1), (.45, 1), (-.45, -1), (.45, -1)):
    zc = -2.65 + s * .72
    put((x - .21, .42, zc - .21), (x + .21, .46, zc + .21), "wood", .015)
    for dx in (-.2, .16):
        for dz in (-.2, .16): put((x + dx, 0, zc + dz), (x + dx + .04, .42, zc + dz + .04), "wood", .006)
    b = zc + s * .19; put((x - .2, .46, b - .02), (x + .2, .92, b + .02), "wood", .015)
    block((x - .21, 0, zc - .21), (x + .21, .9, zc + .21))
put((-.13, .77, -2.78), (.13, .82, -2.52), "white", .04)
# bedroom
put((2.7, .12, -3.8), (4.5, .34, -1.6), "wood", .02); put((2.65, 0, -3.88), (4.55, 1.05, -3.8), "wood", .02)
put((2.74, .3, -3.76), (4.46, .56, -1.64), "white", .08); put((2.7, .33, -3.0), (4.5, .61, -1.58), "fabric-blanket", .09)
for x in (2.85, 3.68): put((x, .54, -3.7), (x + .68, .7, -3.25), "white", .08)
block((2.65, 0, -3.88), (4.55, .6, -1.58))
for x in (2.05, 4.68): put((x, 0, -3.85), (x + .45, .5, -3.42), "wood", .015); block((x, 0, -3.85), (x + .45, .5, -3.42))
put((2.22, .5, -3.7), (2.32, .72, -3.6), "metal", .02); put((2.13, .7, -3.79), (2.41, .95, -3.51), "lampshade", .03)
put((4.75, 0, 1.6), (5.36, 2.1, 3.7), "wood", .015); block((4.75, 0, 1.6), (5.36, 2.1, 3.7))
for z in (1.63, 2.67): put((4.73, .06, z), (4.752, 2.04, z + 1.0), "wood", .006); put((4.71, .95, z + (.9 if z < 2 else .06)), (4.73, 1.2, z + (.93 if z < 2 else .09)), "metal", .005)
box(*f((2.5, 0, -1.4), (4.7, .012, .6)), "rug")
# wall art and ceiling lamps
put((-5.38, 1.35, -.2), (-5.35, 2.0, .8), "wood", .005); box(*f((-5.352, 1.41, -.14), (-5.345, 1.94, .74)), "fabric-cushion")
for x, z in ((-2.0, .2), (3.5, .3)): put((x - .16, 2.98, z - .16), (x + .16, 3.1, z + .16), "lampshade", .05)

# ------------------------------------------------------------------ build Blender objects
def material(n): return bpy.data.materials.get(n) or bpy.data.materials.new(n)
def mesh(name, parts, loc=(0, 0, 0)):
    me = bpy.data.meshes.new(name); V, FC, U, MI = [], [], [], []
    for mi, (mat, (vs, fs, uv)) in enumerate(parts.items()):
        base = len(V); V += [V3(np.array(v) - loc) for v in vs]; FC += [tuple(i + base for i in q) for q in fs]; U += uv; MI += [mi] * len(fs)
        me.materials.append(material(mat))
    me.from_pydata(V, [], FC); me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(U, "f4").ravel())
    me.polygons.foreach_set("material_index", MI); ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob); ob.location = V3(loc); return ob
house = mesh("House", BUCKET["House"])
soft_objs = []
for lo, hi, mat, r, seg in ROUND:
    BUCKET.pop("_", None); box(lo, hi, mat, "_"); ob = mesh("s", BUCKET["_"])
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.object.mode_set(mode="OBJECT")
    m = ob.modifiers.new("b", "BEVEL"); m.width = min(r, min(np.array(hi) - np.array(lo)) * .49); m.segments = 1 if r < .03 else seg; m.limit_method = "NONE"
    bpy.ops.object.modifier_apply(modifier="b"); ob.data.polygons.foreach_set("use_smooth", [r >= .03] * len(ob.data.polygons)); ob.select_set(False); soft_objs.append(ob)
for o in soft_objs: o.select_set(True)
bpy.context.view_layer.objects.active = soft_objs[0]; bpy.ops.object.join(); bpy.context.object.name = "Furniture"; bpy.ops.object.select_all(action="DESELECT")

def door(name, axis, at, o0, o1, head):
    BUCKET.pop(name, None); g = .075
    a, b, y0, y1 = o0 + g, o1 - g, F + .01, head - .08
    def p(u0, u1, v0, v1, d, mat):
        box(*(((u0, v0, at - d), (u1, v1, at + d)) if axis == "x" else ((at - d, v0, u0), (at + d, v1, u1))), mat, name)
    p(a, b, y0, y1, .02, "wood")
    for v0, v1 in ((.2, .85), (1.05, 1.95)):
        p(a + .14, b - .14, y0 + v0, y0 + v1, .028, "wood")
    p(b - .1, b - .07, y0 + .9, y0 + 1.05, .06, "metal")
    mesh(name, BUCKET.pop(name), (a, F, at) if axis == "x" else (at, F, a))
door("FrontDoor", "x", Z1, *DOOR, 2.5); door("BedroomDoor", "z", DIV, *BED_DOOR, 2.45)

for i, (lo, hi, furn) in enumerate(COL):
    lo, hi = np.array(lo), np.array(hi); BUCKET.pop("_", None); quad_box(lo, hi, "wood", "_", 1)
    o = mesh(f"{'Furn' if furn else 'Wall'}{i}-colonly", BUCKET["_"], tuple((lo + hi) / 2)); o.data.materials.clear()
# a ramp instead of steps, so that walking up is smooth
r = bpy.data.meshes.new("ramp"); xs = (-2.9, -1.2)
r.from_pydata([V3((x, y, z)) for x in xs for y, z in ((0, PZ - .02), (F, PZ - .02), (0, PZ + .95))], [], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)])
scene.collection.objects.link(bpy.data.objects.new("WallRamp-convcolonly", r))
textures()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "house.glb"), export_format="GLB", export_yup=True, export_tangents=True)
print("materials", sorted(m.name for m in bpy.data.materials), "tris", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if "colonly" not in o.name))
