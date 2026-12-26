"""Builds the airport and the places in the jungle (rope bridge, rock arch, huts, camp): world/lands/airport.* and jungle.*, in the
form that world/lands/region.gd reads. With a folder that holds airliner.glb it also makes world/lands/airliner.glb.

Run:  python3 tools/build_places.py [airport] [jungle] [airliner FOLDER]       (after build_lands.py)
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_lands import ARRAY, LAYER, write_layers
from import_vehicles import shade
HERE = os.path.dirname(os.path.abspath(__file__)); GAME = os.path.join(HERE, ".."); OUT = os.path.join(GAME, "world", "lands")
rng = np.random.default_rng(5); T = LAYER
PLAIN = [(200, 200, 197), (130, 132, 135), (60, 62, 66), (24, 25, 27), (196, 42, 36), (232, 178, 30), (36, 84, 150), (60, 110, 70),
         (120, 84, 52), (90, 98, 62), (206, 190, 150), (240, 120, 30), (110, 180, 215), (255, 240, 200), (255, 90, 60), (90, 60, 38)]

def noise(size, seed=0):
    r = np.random.default_rng(seed); a = np.zeros((T, T))
    for k in range(size): a += np.asarray(Image.fromarray(np.tile(r.random((2 ** (k + 2),) * 2), (1, 1)).astype("f4")).resize((T, T), Image.BICUBIC)) / 1.6 ** k
    return (a - a.mean()) / a.std()
def sheet(color, rough=6, seed=0): return np.clip(np.array(color, float) + noise(6, seed)[..., None] * rough, 0, 255)
def draw(a, what): im = Image.fromarray(np.clip(a, 0, 255).astype("u1")); what(ImageDraw.Draw(im)); return np.asarray(im).astype(float)

class Kit:
    size = (T, T)  # width and height of a picture in the file
    def __init__(self, origin): self.o = np.array(origin, float); self.parts = {}; self.solid = []; self.layers, self.names = [], {}; self.node = "main"; self.hubs = {}; self.move = (np.eye(3), np.zeros(3))
    def layer(self, name, a, alpha=None): self.names[name] = len(self.layers); a = np.asarray(a, float) / 255; self.layers.append(np.dstack([a, np.ones(a.shape[:2]) if alpha is None else alpha])); return self
    def at(self, x, y, z, turn=0.0): c, s = np.cos(turn), np.sin(turn); self.move = (np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), np.array([x, y, z], float)); return self
    def tris(self, p, uv, layer, solid=True, glow=False, cut=False):
        """p: (n, 3, 3) corners, counter-clockwise seen from outside; uv: (n, 3, 2)."""
        p = np.asarray(p, float) @ self.move[0].T + self.move[1]; self.parts.setdefault((self.node, cut), []).append((p, np.asarray(uv, float), np.full(len(p), self.names[layer]), np.full(len(p), glow)))
        if solid: self.solid.append(p)
    def quad(self, a, b, c, d, layer, uv=None, tile=4.0, **k):
        a, b, c, d = [np.array(v, float) for v in (a, b, c, d)]
        if uv is None: w, h = np.linalg.norm(b - a) / tile, np.linalg.norm(d - a) / tile; uv = [(0, h), (w, h), (w, 0), (0, 0)]
        self.tris([[a, b, c], [a, c, d]], [[uv[0], uv[1], uv[2]], [uv[0], uv[2], uv[3]]], layer, **k)
    def plain(self, i): e = .3 / 4; return [((i % 4 + .5) / 4, (i // 4 + .5) / 4)] * 4
    def box(self, at, size, layer, tile=4.0, turn=0.0, top=None, bottom=False, color=None, **k):
        """`at` is the middle of its floor."""
        x, y, z = np.array(size) / [2, 1, 2]; c, s = np.cos(turn), np.sin(turn); f = lambda a, b, e: (at[0] + a * c + e * s, at[1] + b, at[2] - a * s + e * c); uv = self.plain(color) if color is not None else None
        for q in ([(-x, 0, z), (x, 0, z), (x, y, z), (-x, y, z)], [(x, 0, -z), (-x, 0, -z), (-x, y, -z), (x, y, -z)], [(x, 0, z), (x, 0, -z), (x, y, -z), (x, y, z)], [(-x, 0, -z), (-x, 0, z), (-x, y, z), (-x, y, -z)]): self.quad(*[f(*v) for v in q], layer, uv, tile, **k)
        self.quad(f(-x, y, z), f(x, y, z), f(x, y, -z), f(-x, y, -z), top or layer, uv, tile, **k)
        if bottom: self.quad(f(-x, 0, -z), f(x, 0, -z), f(x, 0, z), f(-x, 0, z), layer, uv, tile, **k)
    def tube(self, a, b, r0, r1, layer, n=8, tile=2.0, color=None, caps=True, **k):
        a, b = np.array(a, float), np.array(b, float); d = b - a; L = np.linalg.norm(d); d /= L; u = np.cross(d, [0, 0, 1] if abs(d[2]) < .9 else [1, 0, 0]); u /= np.linalg.norm(u); v = np.cross(d, u); t = np.arange(n + 1) / n * 2 * np.pi; ring = np.cos(t)[:, None] * u + np.sin(t)[:, None] * v
        for i in range(n):
            uv = self.plain(color) if color is not None else [(i / n * 2, L / tile), ((i + 1) / n * 2, L / tile), ((i + 1) / n * 2, 0), (i / n * 2, 0)]
            self.quad(a + ring[i] * r0, a + ring[i + 1] * r0, b + ring[i + 1] * r1, b + ring[i] * r1, layer, uv, **k)
            if caps and r1 > .02: self.tris([[b, b + ring[i] * r1, b + ring[i + 1] * r1]], [[(0, 0)] * 3] if color is None else [self.plain(color)[:3]], layer, **k)
    def save(self, name, reach=5.0, smooth=()):
        rows = -(-len(self.layers) // 8); W, S = self.size; s = np.zeros((rows * S, 8 * W, 4))
        for i, a in enumerate(self.layers): s[i // 8 * S:(i // 8 + 1) * S, i % 8 * W:(i % 8 + 1) * W] = a if a.shape[:2] == (S, W) else np.dstack([np.asarray(Image.fromarray(a[..., c].astype("f4")).resize((W, S), Image.LANCZOS)) for c in range(4)])
        im = Image.fromarray((s * 255).round().clip(0, 255).astype("u1")); end = ".webp" if W > T else ".png"
        im.save(os.path.join(OUT, name + end), **(dict(quality=90, alpha_quality=80, method=4, exact=True) if W > T else dict(optimize=True))); open(os.path.join(OUT, name + end + ".import"), "w").write(ARRAY % rows)
        all_ = np.concatenate([x[0] for v in self.parts.values() for x in v]); P = all_.reshape(-1, 3); F = np.arange(len(P)).reshape(-1, 3); nodes = {}
        for (node, cut), v in self.parts.items():
            p, uv, l, g = [np.concatenate(x) for x in zip(*v)]; n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); N = np.repeat(n, 3, 0); p = p.reshape(-1, 3)
            if node in smooth: _, i = np.unique(np.round(p, 2), axis=0, return_inverse=True); i = i.reshape(-1); a = np.zeros((i.max() + 1, 3)); np.add.at(a, i, N); N = a[i] / np.maximum(np.linalg.norm(a[i], axis=1, keepdims=True), 1e-9)
            ao = .4 + .6 * np.clip(shade(P, None, F, p, N, reach) * 1.35, 0, 1); ao[np.repeat(g, 3)] = 0
            key = np.c_[np.round(p, 3), np.round(N, 2), np.round(uv.reshape(-1, 2), 4), np.repeat(l, 3)]; _, first, f = np.unique(key, axis=0, return_index=True, return_inverse=True); f = f.reshape(-1, 3)
            nodes.setdefault(node, []).append((p[first], N[first], uv.reshape(-1, 2)[first], ao[first], f, int(cut), np.repeat(l, 3)[first]))
        out = []
        for node, prims in nodes.items(): q = np.concatenate([x[0] for x in prims]); mid = np.array(self.hubs.get(node, (q.min(0) + q.max(0)) / 2), float); out.append((node, mid - self.o, [(x[0] - mid, *x[1:]) for x in prims])); print(name, node, sum(len(x[4]) for x in prims), "triangles at", mid.round())
        write_layers(os.path.join(OUT, name + ".glb"), out, name); (np.concatenate(self.solid).reshape(-1, 3) - self.o).astype("<f4").tofile(os.path.join(OUT, name + "_solid.bin"))

def palette():
    a = np.zeros((T, T, 3)); s = T // 4
    for i, c in enumerate(PLAIN): a[i // 4 * s:(i // 4 + 1) * s, i % 4 * s:(i % 4 + 1) * s] = c
    return a
def text(size): return ImageFont.load_default(size)

def airport():
    k = Kit((1300, 9, 600)); Y = 9.0
    k.layer("plain", palette())
    k.layer("concrete", draw(sheet((124, 123, 118), 5, 1), lambda d: [d.line(q, (92, 91, 87), 2) for q in ((0, 0, T, 0), (0, 0, 0, T), (0, T / 2, T, T / 2), (T / 2, 0, T / 2, T))]))
    tar = sheet((50, 51, 54), 4, 2); m = T / 46
    def runway(d): d.rectangle((1.5 * m, 0, 2.6 * m, T), (225, 225, 220)); d.rectangle((T - 2.6 * m, 0, T - 1.5 * m, T), (225, 225, 220)); d.rectangle((T / 2 - .5 * m, T * .1, T / 2 + .5 * m, T * .6), (225, 225, 220)); d.rectangle((T / 2 - 5 * m, 0, T / 2 - 1.5 * m, T), (42, 43, 46)); d.rectangle((T / 2 + 1.5 * m, 0, T / 2 + 5 * m, T), (42, 43, 46))
    k.layer("runway", draw(tar, runway)); k.layer("asphalt", tar)
    def keys(d):
        for i in range(12): x = T / 2 + ((i - 5.5) * 3 + (1 if i > 5 else -1)) * m; d.rectangle((x - .9 * m, T * .05, x + .9 * m, T * .5), (228, 228, 222))
    k.layer("keys", draw(tar, keys))
    for number in ("09", "27"):
        im = Image.new("L", (T, T)); ImageDraw.Draw(im).text((T / 2, T / 2), number, 255, text(110), "mm"); a = np.asarray(im)[..., None] / 255.0; k.layer(number, tar * (1 - a) + 226 * a)
    k.layer("taxi", draw(sheet((80, 80, 79), 5, 3), lambda d: d.rectangle((T / 2 - 4, 0, T / 2 + 3, T), (222, 172, 36))))
    def panes(d):
        for i in range(4):
            for j in range(4): d.rectangle((i * T / 4 + 3, j * T / 4 + 3, (i + 1) * T / 4 - 3, (j + 1) * T / 4 - 3), tuple(int(c) for c in np.array((96, 140, 164)) + (3 - j) * 14 + rng.integers(-9, 9)))
    k.layer("glass", draw(sheet((205, 208, 210), 2, 4), panes))
    k.layer("panel", draw(sheet((186, 188, 188), 3, 5), lambda d: [d.line(q, (150, 152, 152), 2) for q in ((0, 0, T, 0), (0, 0, 0, T), (0, T / 2, T, T / 2))]))
    x = np.arange(T); k.layer("roof", np.repeat((np.array((140, 150, 158))[None] * (1 - .22 * (x % 32 < 5))[:, None])[None], T, 0) + noise(5, 6)[..., None] * 3)
    k.layer("steel", np.repeat((np.array((126, 140, 146))[None] * (.86 + .14 * np.sin(x / T * 2 * np.pi * 16))[:, None])[None], T, 0) + noise(5, 7)[..., None] * 6)
    im = Image.new("RGB", (T * 4, T), (26, 48, 92)); d = ImageDraw.Draw(im); d.text((T * 2, T / 2), "AIRPORT", (255, 255, 255), text(215), "mm"); im = im.resize((T, T)); k.layer("sign", np.asarray(im))
    def lot(d): d.line((0, 0, 0, T), (225, 225, 220), 6); d.line((0, 2, T, 2), (225, 225, 220), 5)
    k.layer("lot", draw(sheet((84, 85, 88), 5, 8), lot))
    # ---- the ground: slabs in place of the ground below them
    def slab(x0, z0, x1, z1, layer, uv=None, tile=20.0, up=0.0):
        y = Y + up; nx = max(int(round((x1 - x0) / 120)), 1); nz = max(int(round((z1 - z0) / 120)), 1); W, D = (x1 - x0) / nx, (z1 - z0) / nz
        for i in range(nx):
            for j in range(nz):
                a, b = x0 + i * W, z0 + j * D; k.quad((a, y, b + D), (a + W, y, b + D), (a + W, y, b), (a, y, b), layer, uv(i, nx) if uv else [((a) / tile, (b + D) / tile), ((a + W) / tile, (b + D) / tile), ((a + W) / tile, b / tile), (a / tile, b / tile)])
        for a, b in (((x0, z1), (x1, z1)), ((x1, z1), (x1, z0)), ((x1, z0), (x0, z0)), ((x0, z0), (x0, z1))): k.quad((a[0], y - .9, a[1]), (b[0], y - .9, b[1]), (b[0], y, b[1]), (a[0], y, a[1]), "concrete", solid=False)
    k.node = "ground"
    along = lambda length, flip=False: (lambda i, n: [(0, i * length), (0, (i + 1) * length), (1, (i + 1) * length), (1, i * length)])   # the picture's height runs along x
    slab(910, 697, 1730, 743, "runway", along(2)); slab(870, 697, 910, 743, "keys", lambda i, n: [(0, 0), (0, 1), (1, 1), (1, 0)]); slab(1730, 697, 1770, 743, "keys", lambda i, n: [(0, 1), (0, 0), (1, 0), (1, 1)])
    for x0, number, uv in ((918, "09", [(1, 1), (1, 0), (0, 0), (0, 1)]), (1702, "27", [(0, 0), (0, 1), (1, 1), (1, 0)])): k.quad((x0, Y + .03, 730), (x0 + 20, Y + .03, 730), (x0 + 20, Y + .03, 710), (x0, Y + .03, 710), number, uv, solid=False)
    slab(870, 628, 1770, 652, "taxi", along(5)); slab(1000, 470, 1700, 612, "concrete")
    for x0 in (880, 1290, 1736): slab(x0, 652, x0 + 24, 697, "taxi", lambda i, n: [(0, 0), (1, 0), (1, 2), (0, 2)])
    for x0 in (1040, 1290, 1640): slab(x0, 612, x0 + 24, 628, "taxi", lambda i, n: [(0, 0), (1, 0), (1, 1), (0, 1)])
    slab(1140, 404, 1460, 430, "asphalt"); 
    k.node = "marks"
    for x0 in (1190, 1270, 1350, 1430): k.box((x0, Y + .02, 545), (.4, .02, 90), "plain", color=5, solid=False); k.box((x0, Y + .02, 503), (12, .02, .4), "plain", color=5, solid=False)
    for i in range(30): x0 = 1330 + i * 3.2; k.quad((x0, Y + .03, 429), (x0 + 3.2, Y + .03, 429), (x0 + 3.2, Y + .03, 423.5), (x0, Y + .03, 423.5), "lot", [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False)
    # ---- the terminal: a glass hall under a curved roof
    k.node = "terminal"; X0, X1, Z0, Z1 = 1150, 1450, 432, 468; n = 10; arch = lambda z: 11 + 6.5 * np.sin((z - Z0 + 5) / (Z1 - Z0 + 10) * np.pi * .86 + .25)
    for i in range(12):
        a, b = X0 + i * 25, X0 + (i + 1) * 25; zs = np.linspace(Z0 - 5, Z1 + 5, n + 1)
        for h0, h1, lay, glow in ((0, 4.4, "glass", i % 3 != 1), (4.4, 5.4, "panel", False), (5.4, 11.4, "glass", i % 2 == 0)):
            for z, s in ((Z1, 1), (Z0, -1)): p = [(a, Y + h0, z), (b, Y + h0, z), (b, Y + h1, z), (a, Y + h1, z)]; k.quad(*(p if s > 0 else [p[1], p[0], p[3], p[2]]), lay, tile=8.0, glow=glow)
        for j in range(n):
            q = [(a, Y + arch(zs[j]), zs[j]), (a, Y + arch(zs[j + 1]), zs[j + 1]), (b, Y + arch(zs[j + 1]), zs[j + 1]), (b, Y + arch(zs[j]), zs[j])]; k.quad(*q, "roof", [(0, j), (0, j + 1), (3, j + 1), (3, j)], solid=False); k.quad(q[0] + np.array([0, -.5, 0]), q[3] + np.array([0, -.5, 0]), q[2] + np.array([0, -.5, 0]), q[1] + np.array([0, -.5, 0]), "panel", solid=False)
        for z, s in ((Z0 - 5, -1), (Z1 + 5, 1)): y = Y + arch(z); p = [(a, y - .7, z), (b, y - .7, z), (b, y + .05, z), (a, y + .05, z)]; k.quad(*(p if s > 0 else [p[1], p[0], p[3], p[2]]), "plain", k.plain(0), solid=False)
        k.tube((a, Y, Z0 - 4), (a, Y + arch(Z0 - 4) - .5, Z0 - 4), .35, .35, "plain", 6, color=0, caps=False)
    for x0, s in ((X0, -1), (X1, 1)):
        zs = np.linspace(Z0, Z1, 9)
        for z, w in zip(zs, zs[1:]): p = [(x0, Y, w), (x0, Y, z), (x0, Y + arch(z), z), (x0, Y + arch(w), w)]; k.quad(*(p if s > 0 else [p[1], p[0], p[3], p[2]]), "glass", [(w / 8, 2), (z / 8, 2), (z / 8, 2 - arch(z) / 8), (w / 8, 2 - arch(w) / 8)], glow=True)
    k.quad((1330, Y + 12.4, Z0 - 5.3), (1270, Y + 12.4, Z0 - 5.3), (1270, Y + 16, Z0 - 5.3), (1330, Y + 16, Z0 - 5.3), "sign", [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True); k.box((1300, Y + 12.2, Z0 - 4.9), (61, 4, .5), "plain", color=2, solid=False)
    k.quad((1270, Y + 12.6, Z1 + 5.4), (1330, Y + 12.6, Z1 + 5.4), (1330, Y + 16.2, Z1 + 5.4), (1270, Y + 16.2, Z1 + 5.4), "sign", [(0, 1), (1, 1), (1, 0), (0, 0)], solid=False, glow=True)
    # ---- jet bridges
    k.node = "gates"
    for x0 in (1190, 1270, 1350, 1430):
        k.tube((x0 - 12, Y, 482), (x0 - 12, Y + 7.6, 482), 2.6, 2.6, "panel", 10); a, b = np.array([x0 - 12, Y + 4.6, 470]), np.array([x0 - 5.4, Y + 4.8, 507]); side = np.array([1.6, 0, -.2])
        for s, u in ((1, 0), (-1, 0)): p, q = a + side * s, b + side * s; r = [p, q, q + [0, 2.8, 0], p + [0, 2.8, 0]]; k.quad(*(r if s < 0 else [r[1], r[0], r[3], r[2]]), "glass", tile=6.0, solid=False, glow=True)
        k.quad(a - side + [0, 2.8, 0], b - side + [0, 2.8, 0], b + side + [0, 2.8, 0], a + side + [0, 2.8, 0], "roof", solid=False); k.quad(a + side, b + side, b - side, a - side, "panel", solid=False); k.box((x0 - 5, Y + 4.4, 508.5), (4.4, 3.4, 4), "panel", solid=False, bottom=True); k.box((x0 - 6, Y, 503), (.7, 4.6, .7), "plain", color=1); k.box((x0 - 6, Y, 503), (3.4, .9, 1.2), "plain", color=3)
    # ---- tower
    k.node = "tower"; k.at(1500, Y, 446); k.box((0, 0, 0), (22, 6, 16), "panel", top="roof"); k.box((0, 1.2, 8.05), (18, 3, .1), "glass", glow=True, solid=False)
    k.tube((0, 6, 0), (0, 32, 0), 4.2, 3.0, "panel", 10, 8.0); k.tube((0, 32, 0), (0, 35, 0), 3.0, 6.6, "panel", 10, 8.0); k.tube((0, 35, 0), (0, 39, 0), 6.4, 7.2, "glass", 10, 8.0, glow=True, solid=False); k.tube((0, 39, 0), (0, 39.9, 0), 7.8, 7.4, "plain", 10, color=0); k.tube((0, 39.9, 0), (0, 47, 0), .12, .06, "plain", 4, color=4)
    # ---- hangars, open towards the apron
    k.node = "hangars"; k.at(0, 0, 0)
    for x0 in (1570, 1640):
        t = np.linspace(0, np.pi, 13)
        for z0, z1 in ((428, 446), (446, 466)):
            for u, v in zip(t, t[1:]):
                p = lambda w, z: (x0 - np.cos(w) * 29, Y + 3 + np.sin(w) * 15, z); q = [p(u, z1), p(v, z1), p(v, z0), p(u, z0)]; k.quad(*q[::-1], "steel", [(z0 / 6, u * 5), (z0 / 6, v * 5), (z1 / 6, v * 5), (z1 / 6, u * 5)][::-1])
        for s in (-1, 1): p = [(x0 + 29 * s, Y, 466), (x0 + 29 * s, Y, 428), (x0 + 29 * s, Y + 3, 428), (x0 + 29 * s, Y + 3, 466)]; k.quad(*(p if s > 0 else [p[1], p[0], p[3], p[2]]), "steel")
        for u, v in zip(t, t[1:]): a, b = x0 - np.cos(u) * 29, x0 - np.cos(v) * 29; k.quad((b, Y, 428), (a, Y, 428), (a, Y + 3 + np.sin(u) * 15, 428), (b, Y + 3 + np.sin(v) * 15, 428), "steel")
        for s in (-1, 1): k.box((x0 + s * 23, Y, 466.3), (12, 11, .4), "steel")
        k.quad((x0 - 29, Y + .05, 466), (x0 + 29, Y + .05, 466), (x0 + 29, Y + .05, 428), (x0 - 29, Y + .05, 428), "concrete", tile=20)
    # ---- the vehicles of the apron, and small things
    k.node = "service_small"
    def wheels(l, w, r=.45):
        for a in (-l, l):
            for b in (-w, w): k.tube((b - .15, r, a), (b + .15, r, a), r, r, "plain", 8, color=3, solid=False)
    def tug(x, z, turn, carts):
        k.at(x, Y, z, turn); k.box((0, .35, 0), (1.7, .8, 3), "plain", color=5); k.box((0, 1.1, .5), (1.5, 1, 1.2), "plain", color=12, solid=False); k.box((0, 2.1, .5), (1.7, .12, 1.5), "plain", color=0, solid=False); wheels(1, .8, .38)
        for i in range(carts):
            z0 = 3.6 + i * 3.6; k.box((0, .5, z0), (1.7, .15, 2.9), "plain", color=2); wheels_ = [(-1, z0 - .9), (1, z0 - .9), (-1, z0 + .9), (1, z0 + .9)]
            for a, b in wheels_: k.tube((a * .8 - .1, .28, b), (a * .8 + .1, .28, b), .28, .28, "plain", 6, color=3, solid=False)
            for q in range(5): k.box((rng.uniform(-.4, .4), .65 + .45 * (q > 2), z0 + (q % 3 - 1) * .8), (.8, .45, .6), "plain", color=int(rng.choice([4, 6, 8, 2, 7])), turn=rng.uniform(-.2, .2), solid=q == 0)
    def lorry(x, z, turn, kind):
        k.at(x, Y, z, turn); k.box((0, .9, -3.2), (2.4, 2.0, 2.0), "plain", color=0); k.box((0, 1.7, -4.22), (2.1, .9, .06), "plain", color=3, solid=False); k.box((0, .7, .6), (2.4, .3, 7), "plain", color=2); wheels(2.9, 1.05, .5)
        if kind == "fuel": k.tube((0, 2.1, -1.8), (0, 2.1, 4), 1.15, 1.15, "plain", 12, color=0); k.box((0, 1.75, 1), (2.36, .5, 5.4), "plain", color=4, solid=False)
        if kind == "food": k.box((0, 1.1, 1), (2.4, 2.6, 5.4), "panel", color=None); k.box((0, 2.2, 1), (2.44, .5, 5.44), "plain", color=6, solid=False)
        if kind == "fire": k.box((0, 1.0, .6), (2.5, 2.1, 6.6), "plain", color=4); k.box((0, 1.6, .6), (2.54, .25, 6.64), "plain", color=0, solid=False); k.tube((0, 3.3, 3), (0, 3.6, -3), .18, .12, "plain", 6, color=1)
        if kind == "stairs": k.quad((-.9, 1, 4), (.9, 1, 4), (.9, 5, -2), (-.9, 5, -2), "steel", tile=1.0); [k.quad((s * .9, 1, 4), (s * .9, 5, -2), (s * .9, 6, -2), (s * .9, 2, 4), "plain", k.plain(0), solid=False) for s in (-1, 1)]; k.box((0, 1, -1.6), (1.6, 3.8, .8), "plain", color=1)
    tug(1206, 520, .4, 3); tug(1300, 512, -1.2, 4); tug(1380, 540, 2.0, 2); tug(1250, 486, 1.57, 3)
    lorry(1222, 540, 1.7, "fuel"); lorry(1303, 545, -1.5, "food"); lorry(1372, 520, 1.4, "stairs"); lorry(1468, 500, .2, "fire"); lorry(1478, 500, .2, "fire"); lorry(1165, 500, 2.9, "food")
    k.at(0, 0, 0)
    for x0 in range(880, 1771, 60):
        for z in (694, 746): k.box((x0, Y - .3, z), (.3, .7, .3), "plain", color=13, glow=True, solid=False)
    for x0 in range(1000, 1701, 35): k.box((x0, Y, 613.5), (.35, .5, .35), "plain", color=12, glow=True, solid=False)
    k.tube((1010, Y, 760), (1010, Y + 6, 760), .1, .08, "plain", 5, color=0); k.tube((1010, Y + 5.7, 760), (1013.4, Y + 5.2, 761), .45, .22, "plain", 8, color=11, solid=False)
    for x0 in (1010, 1100, 1500, 1690): k.tube((x0, Y, 474), (x0, Y + 17, 474), .22, .14, "plain", 6, color=1); k.box((x0, Y + 16.6, 474.6), (3.4, .7, .5), "plain", color=13, glow=True, solid=False)
    k.save("airport", 6.0)

def heights():
    H = np.fromfile(os.path.join(OUT, "heights.bin"), "<f4").reshape(513, 769)
    def y(x, z): u, v = (x - 512) / 4, (z + 1024) / 4; i, j = int(u), int(v); f, g = u - i, v - j; return (H[j, i] * (1 - f) + H[j, i + 1] * f) * (1 - g) + (H[j + 1, i] * (1 - f) + H[j + 1, i + 1] * f) * g
    return y

def jungle():
    y = heights(); p = np.fromfile(os.path.join(OUT, "places.bin"), "<f4"); CAMP, HUTS, trail = (p[7], p[8]), (p[10], p[11]), p[13]; k = Kit((2820, 19, 650)); k.layer("plain", palette())
    def planks(d):
        for i in range(8): c = np.array((122, 90, 58)) + rng.integers(-16, 16); d.rectangle((0, i * T // 8, T, (i + 1) * T // 8 - 3), tuple(int(v) for v in c)); [d.line((0, i * T // 8 + q, T, i * T // 8 + q + int(rng.integers(-2, 3))), tuple(int(v) for v in c - 14), 1) for q in rng.integers(3, 26, 4)]
    k.layer("planks", draw(sheet((50, 36, 24), 5, 11), planks))
    def straw(d):
        for _ in range(2600): a, b = rng.integers(0, T, 2); c = np.array((150, 122, 66)) + rng.integers(-34, 30); L = int(rng.integers(20, 60)); w = int(rng.integers(-5, 6)); [d.line((a, b + o, a + w, b + L + o), tuple(int(v) for v in c), 2) for o in (0, -T)]
    k.layer("thatch", draw(sheet((112, 88, 48), 8, 12), straw))
    stone = sheet((104, 104, 96), 20, 13); moss = np.clip(noise(6, 14) * .9 + .75, 0, 1)[..., None]; k.layer("moss", stone * (1 - moss) + sheet((70, 104, 44), 18, 15) * moss)
    q = noise(3, 16); camo = np.where((q > .5)[..., None], (74, 86, 48), np.where((q < -.5)[..., None], (60, 52, 36), (104, 108, 68))); k.layer("canvas", camo + noise(6, 17)[..., None] * 5)
    k.layer("bag", draw(sheet((150, 134, 98), 8, 18), lambda d: [d.line((0, i * T // 4, T, i * T // 4), (96, 84, 58), 5) for i in range(5)] + [d.line(((i % 2) * T // 4 + j * T // 2, i * T // 4, (i % 2) * T // 4 + j * T // 2, (i + 1) * T // 4), (96, 84, 58), 5) for i in range(4) for j in range(3)]))
    def crate(d): d.rectangle((6, 6, T - 7, T - 7), None, (70, 66, 42), 16); d.line((14, 14, T - 14, T - 14), (70, 66, 42), 18); d.text((T / 2, T / 2 + 60), "AMMO", (226, 214, 150), text(44), "mm")
    k.layer("crate", draw(sheet((98, 96, 62), 7, 19), crate)); k.layer("bark", np.asarray(Image.open(os.path.join(GAME, "world/plants/textures/bark.jpg")).convert("RGB").resize((T, T)), float))
    # ---- the rope bridge over the ravine: hangs a little, planks in a row, three ropes on each side
    k.node = "ropebridge"; A, B = 3030.0, 3098.0; n = 34; sag = lambda t: trail + .12 - 2.2 * 4 * t * (1 - t); rope = lambda t, h: sag(t) + h + .7 * (2 * t - 1) ** 2 * (h > .5)
    for i in range(n):
        a, b = i / n, (i + 1) / n; x0, x1 = A + (B - A) * a, A + (B - A) * b; k.quad((x0, sag(a), 641.2), (x1, sag(b), 641.2), (x1, sag(b), 638.8), (x0, sag(a), 638.8), "planks", [(0, i), (0, i + 1), (1, i + 1), (1, i)]); k.quad((x0, sag(a) - .12, 638.8), (x1, sag(b) - .12, 638.8), (x1, sag(b) - .12, 641.2), (x0, sag(a) - .12, 641.2), "planks", [(0, i), (0, i + 1), (1, i + 1), (1, i)], solid=False)
        for z in (638.8, 641.2):
            for h in (.05, .6, 1.15): k.tube((x0, rope(a, h), z), (x1, rope(b, h), z), .045, .045, "plain", 4, color=10, caps=False, solid=False)
            k.tube((x0, sag(a), z), (x0, rope(a, 1.15), z), .035, .035, "plain", 4, color=10, caps=False, solid=False)
            k.quad((x0, sag(a), z), (x1, sag(b), z), (x1, sag(b) + 1.2, z), (x0, sag(a) + 1.2, z), "plain", k.plain(10), solid=True) if False else k.solid.append(np.array([[(x0, sag(a), z), (x1, sag(b), z), (x1, sag(b) + 1.2, z)], [(x0, sag(a), z), (x1, sag(b) + 1.2, z), (x0, sag(a) + 1.2, z)]]))
    for x0 in (A - .3, B + .3):
        for z in (638.6, 641.4): k.tube((x0, trail - 1.5, z), (x0, trail + 2.6, z), .2, .16, "bark", 7)
        k.tube((x0, trail + 2.5, 638.3), (x0, trail + 2.5, 641.7), .1, .1, "bark", 6, solid=False)
    # ---- an arch of mossy rock over the jungle road
    road = np.fromfile(os.path.join(OUT, "jungle_road.bin"), "<f4").reshape(-1, 3); i = np.hypot(road[:, 0] - 2790, road[:, 2] - 508).argmin(); w = road[(i + 3) % len(road)] - road[i - 3]; w[1] = 0; w /= np.linalg.norm(w); across = np.array([-w[2], 0, w[0]]); mid = road[i]
    k.node = "arch"; k.at(0, 0, 0); m, n = 22, 12; ring = np.zeros((m + 1, n + 1, 3)); bump = np.random.default_rng(3)
    for a in range(m + 1):
        t = a / m * np.pi; c = mid + across * -np.cos(t) * 13 + np.array([0, np.sin(t) * 13 - 3.5 * np.cos(t) ** 8 - .5, 0]); out = across * -np.cos(t) + np.array([0, np.sin(t), 0]); r = 3.4 + 2.2 * abs(np.cos(t)) ** 2
        for b in range(n): f = b / n * 2 * np.pi; g = r * (1 + bump.uniform(-.2, .22)); ring[a, b] = c + (out * np.cos(f) + w * np.sin(f) * 1.5) * g
        ring[a, n] = ring[a, 0]
    for a in range(m):
        for b in range(n): k.quad(ring[a, b + 1], ring[a + 1, b + 1], ring[a + 1, b], ring[a, b], "moss", [(a / 3, (b + 1) / 3), ((a + 1) / 3, (b + 1) / 3), ((a + 1) / 3, b / 3), (a / 3, b / 3)])
    for a in range(5, 18, 2):                                                                       # creepers
        c = ring[a, 6]; L = bump.uniform(1.5, 3.2); k.tube(c + [0, .4, 0], c - [0, L, 0], .12, .03, "plain", 4, color=7, solid=False)
    # ---- huts on stilts
    k.node = "huts"
    for dx, dz, turn in ((-13, -8, .5), (3, -15, 0), (14, -5, -.8), (9, 12, -2.4), (-9, 12, 2.5)):
        x, z = HUTS[0] + dx, HUTS[1] + dz; k.at(x, y(x, z), z, turn); f = 1.0
        for a in (-2.4, 2.4):
            for b in (-2, 2): k.tube((a, -1.2, b), (a, f, b), .14, .14, "bark", 6)
        k.box((0, f, .4), (5.6, .15, 5.6), "planks", bottom=True); k.box((0, f + .15, -.2), (4.6, 2.2, 3.8), "planks", 2.5); k.box((0, f + .15, 1.72), (1.1, 1.8, .06), "plain", color=3, solid=False); k.box((1.6, f + .95, 1.72), (.7, .6, .06), "plain", color=13, solid=False, glow=True)
        top, low = f + 4.4, f + 2.2; e = [(-3.4, low, 3.1), (3.4, low, 3.1), (3.4, low, -2.9), (-3.4, low, -2.9)]; r0, r1 = (-1.3, top, 0), (1.3, top, 0)
        k.quad(e[0], e[1], r1, r0, "thatch", tile=3.0); k.quad(e[2], e[3], r0, r1, "thatch", tile=3.0); k.tris([[e[1], e[2], r1], [e[3], e[0], r0]], [[(0, 1), (2, 1), (1, 0)]] * 2, "thatch")
        k.quad((-.6, -.6, 4.6), (.6, -.6, 4.6), (.6, f + .15, 3.2), (-.6, f + .15, 3.2), "planks", tile=2.0)
    x, z = HUTS; k.at(x, y(x, z), z)
    for a in range(9): t = a / 9 * 6.283; k.box((np.cos(t) * .9, -.1, np.sin(t) * .9), (.45, .4, .35), "moss", turn=t, solid=False)
    k.tube((-.6, .1, 0), (.6, .3, .1), .1, .1, "bark", 5, solid=False); k.tube((0, .1, -.6), (.1, .3, .6), .1, .1, "bark", 5, solid=False)
    # ---- the camp
    k.node = "camp"
    for dx, dz, turn in ((-10, -9, .4), (0, -13, 0), (10, -9, -.4)):
        x, z = CAMP[0] + dx, CAMP[1] + dz; k.at(x, y(x, z), z, turn); a, h, l = 2.3, 2.5, 3.0
        k.quad((-a, 0, l), (-a, 0, -l), (0, h, -l), (0, h, l), "canvas", [(0, 1), (2, 1), (2, 0), (0, 0)]) if False else [k.quad(*q, "canvas", tile=3.0) for q in ([(a, 0, l), (a, 0, -l), (0, h, -l), (0, h, l)], [(-a, 0, -l), (-a, 0, l), (0, h, l), (0, h, -l)])]
        k.tris([[(-a, 0, l), (a, 0, l), (0, h, l)], [(a, 0, -l), (-a, 0, -l), (0, h, -l)]], [[(0, 1), (1.4, 1), (.7, 0)]] * 2, "canvas"); k.tris([[(-.8, 0, l + .02), (.8, 0, l + .02), (0, 1.9, l + .02)]], [k.plain(3)[:3]], "plain", solid=False)
    def tower(x, z):
        k.at(x, y(x, z), z)
        for a in (-1.3, 1.3):
            for b in (-1.3, 1.3): k.tube((a * 1.25, -.5, b * 1.25), (a, 7.6, b), .13, .1, "bark", 6)
        for s in (-1, 1): k.tube((-1.6, .4, 1.55 * s), (1.45, 4.6, 1.4 * s), .06, .06, "bark", 4, solid=False); k.tube((1.55 * s, .4, 1.6), (1.4 * s, 4.6, -1.45), .06, .06, "bark", 4, solid=False)
        k.box((0, 5, 0), (3.4, .15, 3.4), "planks", bottom=True)
        for a, b, c, d in ((0, 1.65, 3.4, .1), (0, -1.65, 3.4, .1), (1.65, 0, .1, 3.4)): k.box((a, 5.15, b), (c, .95, d), "planks", 2.0)
        for q in ([(-2, 7.5, 2), (2, 7.5, 2), (0, 8.7, 0)], [(2, 7.5, 2), (2, 7.5, -2), (0, 8.7, 0)], [(2, 7.5, -2), (-2, 7.5, -2), (0, 8.7, 0)], [(-2, 7.5, -2), (-2, 7.5, 2), (0, 8.7, 0)]): k.tris([q], [[(0, 1), (1, 1), (.5, 0)]], "thatch")
        for i in range(14): k.box((-1.95 + i * .012, i * .37, 0), (.08, .06, .7), "bark", solid=False)
    tower(CAMP[0] + 16, CAMP[1] + 9); tower(CAMP[0] - 16, CAMP[1] + 8)
    for t0, t1 in ((.35, 1.1), (1.9, 2.7), (3.5, 4.4), (5.2, 6.0)):
        for a, b in zip(np.linspace(t0, t1, 5), np.linspace(t0, t1, 5)[1:]):
            q = [(CAMP[0] + np.cos(v) * 20, CAMP[1] + np.sin(v) * 20) for v in (a, b)]; k.at(0, 0, 0); m_ = np.mean(q, 0); k.box((m_[0], y(*m_) - .3, m_[1]), (np.hypot(*(np.array(q[1]) - q[0])) + .3, 1.35, .7), "bag", 1.6, turn=-np.arctan2(q[1][1] - q[0][1], q[1][0] - q[0][0]))
    for dx, dz, s, n in ((5, 4, 1.1, 3), (-6, 3, 1.1, 2), (7, 5.6, .9, 1), (-3, -7, 1.0, 2), (12, 2, 1.2, 2)):
        x, z = CAMP[0] + dx, CAMP[1] + dz
        for i in range(n): k.at(x + (i % 2) * 1.25, y(x, z) + (i // 2) * s, z + (i % 2) * .2, i * .3); k.box((0, 0, 0), (s, s, s), "crate", s)
    for i, (dx, dz) in enumerate(((9, -3), (10, -3.4), (9.4, -2.1), (-11, 1), (-12, 1.5))): x, z = CAMP[0] + dx, CAMP[1] + dz; k.at(x, y(x, z), z); k.tube((0, 0, 0), (0, .95, 0), .32, .32, "plain", 10, color=(4, 6, 9)[i % 3])
    k.at(CAMP[0], y(*CAMP), CAMP[1])
    for a in range(9): t = a / 9 * 6.283; k.box((np.cos(t) * .9, -.1, np.sin(t) * .9), (.45, .4, .35), "moss", turn=t, solid=False)
    for a in range(5): t = a / 5 * 6.283; k.tube((np.cos(t) * .7, .05, np.sin(t) * .7), (np.cos(t) * .05, .75, np.sin(t) * .05), .07, .06, "bark", 5, solid=False); k.tris([[(np.cos(t) * .35 - .2, .1, np.sin(t) * .35), (np.cos(t) * .35 + .2, .1, np.sin(t) * .35), (0, 1.1, 0)]], [k.plain(14)[:3]], "plain", solid=False, glow=True)
    k.save("jungle", 4.0, ("arch",))

def airliner(folder):
    from glb_reader import load, material
    from import_vehicles import write_glb, look, IMPORT
    j, parts, image = load(os.path.join(folder, "airliner.glb")); _, m, P, N, U, F = parts[0]; ao = shade(P, N, F, P, N, 8.0); base = os.path.join(OUT, "airliner_color.png")
    image(material(j, m)["tex"]).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(base, optimize=True); open(base + ".import", "w").write(IMPORT)
    d = look("airliner"); d["pbrMetallicRoughness"].pop("metallicRoughnessTexture"); d["pbrMetallicRoughness"].update(metallicFactor=0., roughnessFactor=.45); write_glb(os.path.join(OUT, "airliner.glb"), [("airliner", (0, 0, 0), [(P, N, U, .4 + .6 * np.clip(ao * 1.3, 0, 1), F, 0)])], [d], pictures=["airliner_color.png"]); print("airliner", len(F))

if __name__ == "__main__":
    todo = sys.argv[1:] or ["airport", "jungle"]
    if "airport" in todo: airport()
    if "jungle" in todo: jungle()
    if "airliner" in todo: airliner(todo[todo.index("airliner") + 1])
