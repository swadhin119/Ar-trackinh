"""Builds the village houses in world/village/: models, solid parts and textures come from boxes.

Run:  python3 tools/build_village.py
      godot --path . --import

Metres, Y up, the front faces +Z, ground at y = 0. Each design gives
  <name>.obj         walls, roof, windows
  <name>_inside.obj  inner walls, floors and furniture, shown only close by
and an entry in village.bin (JSON): solid boxes, ramps, doors and lamps for village.gd.
Material names are those of world/house/materials/, plus "window" and "paint".
Where the houses stand is decided in build_world.py.
"""
import json, os
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "village")
TILE = dict(plaster=3, plaster_inside=3, stone=1.6, tiles=2, floor_wood=1.4, wood=1.2, roof=2.2)
F, T = .3, .22        # floor above the ground, thickness of walls
designs = {}

class Design:
    def __init__(self, name):
        self.name = name; self.parts = {"": {}, "_inside": {}}
        self.data = dict(walls=[], furniture=[], ramps=[], doors=[], lamps=[])
        designs[name] = self.data
    def quad(self, pts, mat, inside=False, uv=None):
        p = np.array(pts, float); n = np.cross(p[1] - p[0], p[2] - p[0]); n /= np.linalg.norm(n); ax = abs(n).argmax(); t = TILE.get(mat, 1)
        if uv is None: a, b = [(2, 1), (0, 2), (0, 1)][ax]; uv = [(q[a] / t, q[b] / t) for q in p]
        self.parts["_inside" if inside else ""].setdefault(mat, []).append((p, n, uv))
    def box(self, lo, hi, mat, inside=False, solid=None):
        lo, hi = np.array(lo, float), np.array(hi, float)
        for ax in range(3):
            a, b = [(2, 1), (0, 2), (0, 1)][ax]
            for side in (0, 1):
                c = []
                for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = np.zeros(3); p[ax] = (lo, hi)[side][ax]; p[a] = (lo, hi)[s][a]; p[b] = (lo, hi)[t][b]; c.append(p)
                if (np.cross(c[1] - c[0], c[2] - c[0])[ax] > 0) != (side == 1): c.reverse()
                self.quad(c, mat, inside)
        if solid: self.solid(lo, hi, solid)
    def solid(self, lo, hi, kind="walls"): self.data[kind].append([round(float(v), 3) for v in (*lo, *hi)])
    def f(self, lo, hi, mat, solid=False):      # furniture: heights from the floor `self.y`
        y = self.y; self.box((lo[0], lo[1] + y, lo[2]), (hi[0], hi[1] + y, hi[2]), mat, True, "furniture" if solid else None)
    def slab(self, c, mat, t):                  # four corners seen from above, thickened downwards
        c = [np.array(p, float) for p in c]; n = np.cross(c[1] - c[0], c[3] - c[0])
        if n[1] < 0: c = [c[1], c[0], c[3], c[2]]; n = -n
        n /= np.linalg.norm(n); d = [p - n * t for p in c]; lx, ly = np.linalg.norm(c[1] - c[0]) / 2.2, np.linalg.norm(c[3] - c[0]) / 2.2
        uv = [(0, 0), (lx, 0), (lx, ly), (0, ly)]; self.quad(c, mat, uv=uv); self.quad(d[::-1], "wood")
        for i in range(4): j = (i + 1) % 4; self.quad([d[i], d[j], c[j], c[i]], mat, uv=[(0, 0), (1, 0), (1, .05), (0, .05)])
        self.data["ramps"].append([[round(float(v), 3) for v in p] for p in c + d])
    def wall(self, axis, at, a, b, y0, y1, holes=(), inner=1):
        """inner: +1/-1 is the side with interior plaster. A hole is (from, to, sill, head[, "door"|"open"])."""
        h = T / 2; put = lambda u0, u1, v0, v1, d0, d1: ((u0, v0, at + d0), (u1, v1, at + d1)) if axis == "x" else ((at + d0, v0, u0), (at + d1, v1, u1))
        def piece(u0, u1, v0, v1):
            if u1 - u0 < 1e-3 or v1 - v0 < 1e-3: return
            o, i = ((-h, 0), (0, h)) if inner > 0 else ((0, h), (-h, 0))
            # at the corners the outer layer goes all the way round, so that no inner plaster shows
            e = 0 if axis == "x" else 2 * h; g = h if axis == "x" else 0; first, last = u0 == a, u1 == b
            self.box(*put(u0 - e * first, u1 + e * last, v0, v1, *o), "plaster"); self.box(*put(u0 + g * first, u1 - g * last, v0, v1, *i), "plaster_inside", True); self.solid(*put(u0, u1, v0, v1, -h, h))
        u = a
        for o0, o1, sill, head, *kind in sorted(holes):
            sill += y0; head += y0; piece(u, o0, y0, y1); piece(o0, o1, y0, sill); piece(o0, o1, head, y1); u = o1; w, d = .08, h + .03
            for q in ((o0, o0 + w, sill, head), (o1 - w, o1, sill, head), (o0 + w, o1 - w, head - w, head)): self.box(*put(*q, -d, d), "wood")
            if not kind:
                self.box(*put(o0 - .08, o1 + .08, sill - .07, sill, -d - .06, d + .06), "stone"); n = max(2, round((o1 - o0) / .7))
                for k in range(1, n): c = o0 + (o1 - o0) * k / n; self.box(*put(c - .025, c + .025, sill, head - w, -.03, .03), "wood")
                self.box(*put(o0 + w, o1 - w, sill, head - w, -.008, .008), "window"); self.solid(*put(o0, o1, sill, head, -.05, .05))
            elif kind[0] == "door": self.data["doors"].append(dict(at=[o0 + w, y0 + .01, at] if axis == "x" else [at, y0 + .01, o0 + w], along=axis, size=[o1 - o0 - 2 * w, head - y0 - w - .01]))
        piece(u, b, y0, y1)
    def shell(self, x0, x1, z0, z1, y0, y1, front=(), back=(), left=(), right=()):
        h = T / 2
        self.wall("x", z1, x0 - h, x1 + h, y0, y1, front, -1); self.wall("x", z0, x0 - h, x1 + h, y0, y1, back, 1)
        self.wall("z", x0, z0 + h, z1 - h, y0, y1, left, 1); self.wall("z", x1, z0 + h, z1 - h, y0, y1, right, -1)
        self.data["lamps"].append([(x0 + x1) / 2, y1 - .35, (z0 + z1) / 2]); self.box(((x0 + x1) / 2 - .15, y1 - .14, (z0 + z1) / 2 - .15), ((x0 + x1) / 2 + .15, y1, (z0 + z1) / 2 + .15), "lampshade", True)
    def parapet(self, x0, x1, z0, z1, y, height=.85, gaps=()):
        """A low wall around a roof. gaps: (side, from, to)."""
        for side, a, b in (("n", x0, x1), ("s", x0, x1), ("w", z0, z1), ("e", z0, z1)):
            cuts = sorted((g[1], g[2]) for g in gaps if g[0] == side); u = a
            for g0, g1 in cuts + [(b, b)]:
                if g0 - u > .02:
                    at = dict(n=z0, s=z1, w=x0, e=x1)[side]
                    q = lambda e, v0, v1: ((u - e, v0, at - .08 - e), (g0 + e, v1, at + .08 + e)) if side in "ns" else ((at - .08 - e, v0, u - e), (at + .08 + e, v1, g0 + e))
                    self.box(*q(0, y, y + height), "plaster", solid="walls"); self.box(*q(.035, y + height, y + height + .06), "stone")
                u = g1
    def stairs(self, x0, x1, z0, z1, height):
        """Outside stairs from the ground at z0 up to `height` at z1, with a ramp to walk on."""
        n = round(height / .19); d = (z1 - z0) / n
        for i in range(n):
            a, b = sorted((z0 + i * d, z1)); self.box((x0, height * i / n, a), (x1, height * (i + 1) / n, b), "stone")
        s = -np.sign(z1 - z0) * .25
        self.data["ramps"].append([[x, y, z] for x in (x0, x1) for y, z in ((0, z0 + s), (height, z1), (0, z1))])
    def rail(self, a, b, y):
        a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); d = (b - a) / L
        def bar(p, q, r, y0, y1): self.box((min(p[0], q[0]) - r, y0, min(p[1], q[1]) - r), (max(p[0], q[0]) + r, y1, max(p[1], q[1]) + r), "metal")
        bar(a, b, .03, y + .92, y + .98)
        for t in np.linspace(0, L, max(2, int(L / .22))): bar(a + d * t, a + d * t, .012, y, y + .92)
        self.solid((min(a[0], b[0]) - .04, y, min(a[1], b[1]) - .04), (max(a[0], b[0]) + .04, y + 1, max(a[1], b[1]) + .04), "furniture")
    def tank(self, x, z, y, r=.62, h=1.25):
        a = np.arange(13) * 2 * np.pi / 12; rows = [(r, y + .25), (r, y + .25 + h), (.25, y + .45 + h), (.25, y + .55 + h), (0.01, y + .56 + h)]
        for (r0, y0), (r1, y1) in zip(rows, rows[1:]):
            for t0, t1 in zip(a, a[1:]): self.quad([(x + r0 * np.cos(t0), y0, z + r0 * np.sin(t0)), (x + r1 * np.cos(t0), y1, z + r1 * np.sin(t0)), (x + r1 * np.cos(t1), y1, z + r1 * np.sin(t1)), (x + r0 * np.cos(t1), y0, z + r0 * np.sin(t1))], "black")
        self.box((x - r, y, z - r), (x + r, y + .25, z + r), "stone"); self.solid((x - r, y, z - r), (x + r, y + h, z + r))
    # ---- furniture
    def sofa(self, x0, z0, x1, z1, back, mat="fabric-sofa"):
        self.f((x0, .1, z0), (x1, .44, z1), mat, True); b = dict(w=((x0, z0), (x0 + .22, z1)), e=((x1 - .22, z0), (x1, z1)), n=((x0, z0), (x1, z0 + .22)), s=((x0, z1 - .22), (x1, z1)))[back]
        self.f((b[0][0], .44, b[0][1]), (b[1][0], .85, b[1][1]), mat)
    def table(self, x0, z0, x1, z1, h=.74):
        self.f((x0, h - .05, z0), (x1, h, z1), "wood")
        for x in (x0 + .04, x1 - .1):
            for z in (z0 + .04, z1 - .1): self.f((x, 0, z), (x + .06, h - .05, z + .06), "wood")
        self.solid((x0, self.y, z0), (x1, self.y + h, z1), "furniture")
    def chair(self, x, z, s): self.f((x - .2, .4, z - .2), (x + .2, .45, z + .2), "wood", True); self.f((x - .2, .45, z + s * .2 - .02), (x + .2, .9, z + s * .2 + .02), "wood"); [self.f((x + a - .02, 0, z + b - .02), (x + a + .02, .4, z + b + .02), "wood") for a in (-.18, .18) for b in (-.18, .18)]
    def bed(self, x0, z0, x1, z1):
        self.f((x0, .1, z0), (x1, .35, z1), "wood", True); self.f((x0, .35, z0), (x1, .95, z0 + .07), "wood"); self.f((x0 + .04, .35, z0 + .08), (x1 - .04, .54, z1 - .03), "white"); self.f((x0 + .02, .36, z0 + .75), (x1 - .02, .57, z1 - .01), "fabric-blanket")
        n = 2 if x1 - x0 > 1.4 else 1
        for i in range(n): w = (x1 - x0) / n; self.f((x0 + i * w + .1, .54, z0 + .14), (x0 + (i + 1) * w - .1, .66, z0 + .5), "white")
    def kitchen(self, x0, x1, z):
        self.f((x0, 0, z), (x1, .86, z + .58), "wood", True); self.f((x0 - .02, .86, z), (x1 + .02, .9, z + .62), "tiles"); self.f((x0 + .25, .9, z + .12), (x0 + .85, .93, z + .5), "black"); self.f((x1 - .9, .901, z + .12), (x1 - .3, .915, z + .48), "metal")
        self.f((x0, 1.5, z), (x1, 2.1, z + .32), "wood"); self.f((x1 + .1, 0, z), (x1 + .76, 1.75, z + .64), "white", True)
    def tv(self, x, z0, z1, s): self.f((min(x, x + s * .42), 0, z0), (max(x, x + s * .42), .48, z1), "wood", True); m = (z0 + z1) / 2; self.f((min(x + s * .08, x + s * .13), .62, m - .6), (max(x + s * .08, x + s * .13), 1.32, m + .6), "black")
    def cupboard(self, x0, z0, x1, z1): self.f((x0, 0, z0), (x1, 2.05, z1), "wood", True)
    def rug(self, x0, z0, x1, z1): y = self.y + .012; self.quad([(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)], "rug", True, [(0, 0), (1, 0), (1, 1), (0, 1)])
    def save(self):
        total = 0
        for part, mats in self.parts.items():
            with open(os.path.join(OUT, self.name + part + ".obj"), "w") as o:
                k = 0
                for m in sorted(mats):
                    o.write("usemtl %s\n" % m)
                    for p, n, uv in mats[m]:
                        for q in p: o.write("v %.3f %.3f %.3f\n" % tuple(q))
                        for q in uv: o.write("vt %.3f %.3f\n" % tuple(q))
                        for q in p: o.write("vn %.3f %.3f %.3f\n" % tuple(n))
                        o.write("f " + " ".join("%d/%d/%d" % (k + i, k + i, k + i) for i in range(1, len(p) + 1)) + "\n"); k += len(p); total += len(p) - 2
        print(self.name, total, "triangles,", len(self.data["walls"]) + len(self.data["furniture"]), "solid boxes")

WIN = lambda a, b: (a, b, .95, 2.3)
def base(d, x0, x1, z0, z1, y1):      # plinth, floor, ceiling
    d.box((x0 - .2, -1.2, z0 - .2), (x1 + .2, F - .02, z1 + .2), "stone"); d.box((x0, F - .03, z0), (x1, F, z1), "tiles", True); d.solid((x0 - .2, -1.2, z0 - .2), (x1 + .2, F, z1 + .2))
    d.box((x0 + .1, y1 - .02, z0 + .1), (x1 - .1, y1, z1 - .1), "plaster_inside", True); d.y = F
def step(d, x0, x1, z):               # two steps and a ramp up to the floor
    for i, y in enumerate((.2, .1)): d.box((x0, -.2, z + i * .32), (x1, y, z + (i + 1) * .32), "stone")
    d.data["ramps"].append([[x, y, q] for x in (x0, x1) for y, q in ((0, z - .02), (F, z - .02), (0, z + .95))])

# ---------------------------------------------------------------- two floors, terrace and balcony
d = Design("villa"); base(d, -5, 5, -4, 4, 3.3)
d.shell(-5, 5, -4, 4, F, 3.3, front=[(-1.6, -.4, 0, 2.25, "door"), WIN(-4.3, -2.5), WIN(1.2, 3.6)], back=[WIN(-1.3, .3), WIN(1.8, 3.5)], left=[WIN(-1, 1)], right=[WIN(1, 2.6)])
d.box((-5.15, 3.3, -4.15), (5.15, 3.5, 4.15), "plaster", solid="walls"); d.box((-4.9, 3.5, -3.9), (.9, 3.505, 3.9), "floor_wood", True); d.box((1.1, 3.5, -4), (5, 3.506, 4), "tiles")
d.box((-5.15, 3.3, 4.15), (1.1, 3.5, 5.6), "plaster", solid="walls"); step(d, -1.9, -.1, 5.6)   # balcony over the porch
d.box((-5.1, -1.2, 4.2), (1.1, F, 5.6), "stone", solid="walls")
for x in (-4.95, .75): d.box((x, F, 5.3), (x + .2, 3.3, 5.5), "plaster", solid="walls")
d.shell(-5, 1, -4, 4, 3.5, 6.4, front=[(-2.6, -1.4, 0, 2.2, "open"), WIN(-4.4, -3.2)], back=[WIN(-3, -1)], left=[WIN(-1, 1)], right=[(1.2, 2.3, 0, 2.2, "door"), WIN(-2.6, -1)])
d.box((-5.5, 6.4, -4.5), (1.5, 6.6, 4.9), "plaster", solid="walls"); d.box((-4.9, 6.38, -3.9), (.9, 6.4, 3.9), "plaster_inside", True); d.tank(-3.4, -2.6, 6.6)
d.rail((-5.05, 5.5), (1, 5.5), 3.5); d.rail((-5.05, 4.2), (-5.05, 5.5), 3.5); d.rail((1, 4.2), (1, 5.5), 3.5)
d.box((5.15, 3.3, -3.2), (6.35, 3.5, -1.9), "stone", solid="walls"); d.stairs(5.15, 6.35, 4.4, -1.9, 3.5); d.box((5.2, 0, -3.15), (6.3, 3.3, -1.9), "plaster", solid="walls")
d.parapet(1.1, 5.07, -4.07, 4.07, 3.5, gaps=[("e", -3.05, -2), ("w", -4.07, 4.07)]); d.rail((6.3, -3.15), (6.3, -1.95), 3.5); d.rail((5.2, -3.15), (6.3, -3.15), 3.5)
d.y = F; d.sofa(-4.85, -.9, -3.95, 1.4, "w"); d.table(-3.3, -.2, -2.6, .8, .42); d.rug(-4.2, -1.2, -1.6, 1.8); d.tv(4.88, -2.4, -.6, -1); d.sofa(1.7, -2.3, 2.6, -.4, "w", "fabric-cushion"); d.kitchen(-4.85, -2.4, -3.87)
d.table(1.8, 1.3, 3.4, 2.3); d.chair(2.2, 2.65, 1); d.chair(3, 2.65, 1); d.chair(2.2, .95, -1); d.chair(3, .95, -1)
d.y = 3.5; d.bed(-3.6, -3.85, -1.8, -1.75); d.cupboard(-4.88, 1.6, -4.3, 3.2); d.rug(-3.7, -1.6, -1.7, .4); d.table(-.1, -3.6, .8, -2.7)
d.save()

# ---------------------------------------------------------------- one floor, flat roof to walk on
d = Design("bungalow"); base(d, -6, 6, -3.5, 3.5, 3.3)
d.shell(-6, 6, -3.5, 3.5, F, 3.3, front=[(-.6, .6, 0, 2.25, "door"), WIN(-4.8, -2.4), WIN(2.4, 4.8)], back=[WIN(-4, -2.4), WIN(2.4, 4)], left=[WIN(-.8, .8)], right=[WIN(-2.4, -.8)])
d.box((-6.15, 3.3, -3.65), (6.15, 3.5, 5.6), "plaster", solid="walls"); d.box((-6, 3.5, -3.5), (6, 3.506, 5.5), "tiles")
d.box((-6.1, -1.2, 3.7), (6.1, F, 5.5), "stone", solid="walls"); step(d, -1.2, 1.2, 5.5)
for x in (-5.95, -2.1, 1.85, 5.7): d.box((x, F, 5.1), (x + .25, 3.3, 5.35), "plaster", solid="walls"); d.box((x - .06, F, 5.04), (x + .31, F + .35, 5.41), "stone"); d.box((x - .06, 3.1, 5.04), (x + .31, 3.3, 5.41), "stone")
for a, b in ((-5.7, -2.1), (2.1, 5.7)): d.rail((a, 5.22), (b, 5.22), F)
d.parapet(-6.07, 6.07, -3.57, 5.52, 3.5, gaps=[("w", -2.8, -1.7)])
d.stairs(-7.35, -6.15, 4.6, -1.6, 3.5); d.box((-7.35, 3.3, -2.9), (-6.15, 3.5, -1.6), "stone", solid="walls"); d.box((-7.3, 0, -2.85), (-6.15, 3.3, -1.6), "plaster", solid="walls"); d.rail((-7.3, -2.85), (-7.3, -1.65), 3.5); d.rail((-7.3, -2.85), (-6.2, -2.85), 3.5); d.tank(4.6, -2.3, 3.5)
d.y = F; d.sofa(-2.6, -3.35, -.4, -2.45, "n"); d.rug(-2.8, -2.4, -.2, -.4); d.table(-1.9, -1.9, -1, -1.3, .42); d.bed(3.9, -3.35, 5.7, -1.3); d.cupboard(5.3, 1.4, 5.88, 3); d.tv(-5.88, -2.9, -1.3, 1)
d.table(-4.6, .9, -3, 1.8); d.chair(-4.2, 2.15, 1); d.chair(-3.4, 2.15, 1); d.chair(-4.2, .55, -1); d.chair(-3.4, .55, -1); d.kitchen(.1, 1.55, -3.37)
d.save()

# ---------------------------------------------------------------- small house with a tiled roof
d = Design("cottage"); X, Z = 4.2, 3.3; base(d, -X, X, -Z, Z, 3.1)
d.shell(-X, X, -Z, Z, F, 3.1, front=[(-.55, .55, 0, 2.2, "door"), WIN(-3.3, -1.7), WIN(1.7, 3.3)], back=[WIN(-1, 1)], left=[WIN(-.8, .8)], right=[WIN(-.8, .8)])
step(d, -.9, .9, Z + .2); R, E_, O = 5.4, 2.95, .65; k = (R - E_) / (Z + O)
d.slab([(-X - O, E_, Z + O), (X + O, E_, Z + O), (X + O, R, 0), (-X - O, R, 0)], "roof", .1); d.slab([(X + O, E_, -Z - O), (-X - O, E_, -Z - O), (-X - O, R, 0), (X + O, R, 0)], "roof", .1)
d.box((-X - O, R - .07, -.12), (X + O, R + .06, .12), "roof")
for x in (-X - .05, X + .05):
    zz = (R - .12 - 3.1) / k
    for s in (-.06, .06): t = [(x + s, 3.1, -zz), (x + s, 3.1, zz), (x + s, R - .12, 0)]; d.quad(t[::-1] if s > 0 else t, "plaster")
d.slab([(-1.4, 2.62, Z + 1.5), (1.4, 2.62, Z + 1.5), (1.4, 2.98, Z + .1), (-1.4, 2.98, Z + .1)], "roof", .07)
for x in (-1.25, 1.15): d.box((x, 0, Z + 1.2), (x + .1, 2.65, Z + 1.3), "wood", solid="walls")
d.y = F; d.bed(-4.05, -3.15, -2.3, -1.1); d.sofa(2.2, -1.2, 3.05, .9, "w"); d.rug(1.6, -1.4, 3.9, 1.1); d.table(1.9, 1.5, 3.1, 2.3); d.chair(2.5, 1.15, -1); d.kitchen(1.2, 3, -3.17); d.cupboard(-4.08, 1.4, -3.5, 2.9)
d.save()

# ---------------------------------------------------------------- shop with an open front
d = Design("shop"); base(d, -3.8, 3.8, -3, 3, 3.3)
d.shell(-3.8, 3.8, -3, 3, F, 3.3, front=[(-3.1, 3.1, 0, 2.45, "open")], left=[WIN(-1, 1)])
d.box((-4, 3.3, -3.2), (4, 3.5, 3.2), "plaster", solid="walls"); d.parapet(-3.92, 3.92, -3.12, 3.12, 3.5, .55)
d.box((-3.4, 2.95, 3.12), (3.4, 3.75, 3.22), "sign"); d.slab([(-3.5, 2.45, 4.9), (3.5, 2.45, 4.9), (3.5, 2.92, 3.15), (-3.5, 2.92, 3.15)], "paint", .05)
for x in (-3.4, 3.3): d.box((x, 0, 4.7), (x + .1, 2.48, 4.8), "metal", solid="furniture")
d.box((-3.9, -1.2, 3.2), (3.9, F, 5), "stone", solid="walls"); step(d, -2.5, 2.5, 5)
d.y = F; d.f((-1.2, 0, .6), (2.6, .95, 1.2), "wood", True); d.f((-1.25, .95, .55), (2.65, 1, 1.25), "tiles"); rng = np.random.default_rng(5)
COL = ["paint", "fabric-cushion", "fabric-blanket", "white", "fabric-sofa", "lampshade"]
def shelf(x0, x1, z0, z1, along):
    d.solid((x0, F, z0), (x1, F + 2.1, z1), "furniture")
    for y in (.1, .62, 1.14, 1.66): 
        d.f((x0, y - .04, z0), (x1, y, z1), "wood"); a, b = ((x0, x1) if along == "x" else (z0, z1)); u = a + .05
        while u < b - .25:
            w, h = rng.uniform(.14, .3), rng.uniform(.18, .4); q = ((u, y, z0 + .05), (u + w, y + h, z1 - .06)) if along == "x" else ((x0 + .05, y, u), (x1 - .06, y + h, u + w)); d.f(*q, COL[rng.integers(6)]); u += w + rng.uniform(.01, .08)
shelf(-3.1, 3.1, -2.88, -2.45, "x"); shelf(3.25, 3.68, -2.3, 2.3, "z"); d.f((-3.65, 0, 1.5), (-2.95, 1.8, 2.3), "white", True); d.f((-2.95, .1, 1.55), (-2.93, 1.7, 2.25), "black")
d.box((-3.6, F, 3.6), (-2.9, F + .4, 4.3), "wood", True, "furniture"); d.box((2.7, F, 3.6), (3.2, F + .45, 4.2), "wood", True, "furniture")
d.save()
with open(os.path.join(OUT, "village.bin"), "w") as o: json.dump(designs, o, separators=(",", ":"))
