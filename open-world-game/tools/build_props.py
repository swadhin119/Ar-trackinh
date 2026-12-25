"""Builds the tree, rock and street lamp models (OBJ) and the leaf and bark textures.

Run:  python3 tools/build_props.py
      godot --path . --import
      godot --path . --rendering-method forward_plus -s tools/bake_trees.gd   (needs a display; far-away tree pictures)
"""
import os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world")
random.seed(4); rng = np.random.default_rng(4)
V = lambda *a: np.array(a, float)
unit = lambda v: v / max(np.linalg.norm(v), 1e-9)

class Obj:
    """Vertices carry position, uv, normal and colour (r: shade, g: how much the wind moves it)."""
    def __init__(self): self.v, self.f = [], {}
    def add(self, p, uv, n, c=(1, 0, 0)): self.v.append((*p, *c, *uv, *unit(n))); return len(self.v)
    def face(self, mat, *i):
        for k in range(1, len(i) - 1): self.f.setdefault(mat, []).append((i[0], i[k], i[k + 1]))
    def tube(self, mat, pts, radii, sides, vscale=.5, sway=(0, 0)):
        rows, dist = [], 0
        for k, (p, r) in enumerate(zip(pts, radii)):
            d = unit(pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]); a = unit(np.cross(d, V(.3, .1, 1))); b = np.cross(d, a)
            if k: dist += np.linalg.norm(p - pts[k - 1])
            g = sway[0] + (sway[1] - sway[0]) * k / (len(pts) - 1)
            rows.append([self.add(p + r * (math.cos(t) * a + math.sin(t) * b), (s / sides * max(1, round(radii[0] * 6)), dist * vscale),
                                  math.cos(t) * a + math.sin(t) * b, (.8, g, 0)) for s in range(sides + 1) for t in [s / sides * 2 * math.pi]])
        for A, B in zip(rows, rows[1:]):
            for s in range(sides): self.face(mat, A[s], A[s + 1], B[s + 1], B[s])
    def save(self, path):
        with open(path, "w") as o:
            for v in self.v: o.write("v %.4f %.4f %.4f %.3f %.3f %.3f\n" % v[:6])
            for v in self.v: o.write("vt %.4f %.4f\n" % v[6:8])
            for v in self.v: o.write("vn %.3f %.3f %.3f\n" % v[8:11])
            for m in sorted(self.f):
                o.write("usemtl %s\n" % m)
                for t in self.f[m]: o.write("f " + " ".join("%d/%d/%d" % (i, i, i) for i in t) + "\n")
        print(os.path.basename(path), sum(map(len, self.f.values())), "triangles")

# ------------------------------------------------------------------ broadleaf tree
def broadleaf(light=False):
    o, tips = Obj(), []
    trunk = [V(0, -.3, 0)]; d = V(.05, 1, .02)
    for k in range(6): d = unit(d + V(random.uniform(-.12, .12), .1, random.uniform(-.12, .12))); trunk.append(trunk[-1] + d * 1.05)
    o.tube("bark", trunk, [.34, .24, .2, .17, .14, .1, .05], 5 if light else 8)
    for b in range(12):
        t = 1.9 + b * .345; k = min(int(t), 5); base = trunk[k] + (trunk[k + 1] - trunk[k]) * (t - k) if t < 6 else trunk[6]
        a = b * 2.4 + random.uniform(-.3, .3); up = .25 + .075 * b; d = unit(V(math.cos(a), up, math.sin(a))); L = random.uniform(2.6, 3.4) * (1 - .045 * b)
        pts = [base]
        for s in range(3): d = unit(d + V(random.uniform(-.2, .2), .14, random.uniform(-.2, .2))); pts.append(pts[-1] + d * L / 3)
        o.tube("bark", pts, [.1, .07, .045, .02], 3, sway=(0, .3))
        for q in range(1, 4):
            for s in range(2):
                e = unit(d + V(*rng.normal(0, .75, 3))); end = pts[q] + e * random.uniform(.6, 1.2)
                tips.append(end)
                if not light: o.tube("bark", [pts[q], end], [.03, .01], 3, sway=(.2, .4))
        tips.append(pts[-1])
    tips.append(trunk[-1]); C = np.mean(tips, 0) - V(0, .5, 0); R = max(np.linalg.norm((t - C) / V(1, .8, 1)) for t in tips) + .5
    for t in tips:
        for q in range(3 if light else 6):
            p = t + rng.normal(0, .42, 3); out = unit(p - C); s = random.uniform(.48, .7) * (1.35 if light else 1)
            n = unit(out + rng.normal(0, .55, 3)); x = unit(np.cross(n, rng.normal(0, 1, 3))); y = np.cross(n, x)
            ids = []
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                w = p + s * (u * x + v * y); depth = np.linalg.norm((w - C) / V(1, .8, 1)) / R
                ids.append(o.add(w, (u * .5 + .5, v * .5 + .5), unit(w - C) + V(0, .25, 0), (np.clip(.25 + .8 * depth ** 1.6 + .1 * out[1], .2, 1), .7, random.random())))
            o.face("leaves", *ids)
    o.save(os.path.join(ROOT, "plants", "broadleaf_light.obj" if light else "broadleaf.obj"))

# ------------------------------------------------------------------ pine
def pine(light=False):
    o = Obj(); top = 11.5
    o.tube("bark", [V(0, -.3, 0), V(.05, 3.5, 0), V(-.03, 7.5, .04), V(0, top, 0)], [.27, .2, .11, .02], 4 if light else 7)
    levels = 15 if light else 21
    for k in range(levels):
        t = k / (levels - 1); y = 1.7 + (top - 1.9) * t ** .9; L = 2.7 * (1 - t) ** .85 + .42
        count = 6 if light else 9 if k < 9 else 7 if k < 15 else 5
        for b in range(count):
            a = b * 2 * math.pi / count + k * 1.1 + random.uniform(-.2, .2); l = L * random.uniform(.72, 1.15); lift = random.uniform(-.22, .22) * (1 - t)
            d = V(math.cos(a), 0, math.sin(a)); side = V(-d[2], 0, d[0]); w = l * (.52 if light else .36) + .1; rise = .35 * t - .05; ids = []
            for q, (f, drop) in enumerate(((0, 0), (.55, -.16), (1, -.52))):
                m = V(0, y + lift, 0) + d * l * f + V(0, (rise * f + drop) * l, 0)
                for s in (-1, 0, 1):
                    n = unit(d * (.35 + .5 * f) + V(0, .75, 0) + side * s * .45)
                    ids.append(o.add(m + side * s * w + V(0, -.62 * w * abs(s), 0), (s * .5 + .5, f), n, (.28 + .72 * f ** .8, .15 + .4 * f, random.random())))
            for q in (0, 3):
                for s in (0, 1): o.face("needles", ids[q + s], ids[q + s + 1], ids[q + s + 4], ids[q + s + 3])
    o.save(os.path.join(ROOT, "plants", "pine_light.obj" if light else "pine.obj"))

# ------------------------------------------------------------------ rock
def rock():
    g = (1 + 5 ** .5) / 2
    v = [unit(V(*p)) for p in [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(2):
        mid, nf = {}, []
        def m(a, b):
            k = (min(a, b), max(a, b))
            if k not in mid: v.append(unit(v[a] + v[b])); mid[k] = len(v) - 1
            return mid[k]
        for a, b, c in f: ab, bc, ca = m(a, b), m(b, c), m(c, a); nf += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        f = nf
    P = np.array(v); planes = [(unit(rng.normal(0, 1, 3)), random.uniform(.62, .9)) for _ in range(16)]
    r = np.full(len(P), 1.05)
    for n, h in planes: r = np.minimum(r, h / np.maximum(P @ n, 1e-3))
    r += .025 * np.sin(P @ V(9, 4, 7)) + .015 * np.sin(P @ V(-13, 17, 11)); P = P * r[:, None] * V(1.15, .8, .95)
    N = np.zeros_like(P)
    for a, b, c in f:
        n = np.cross(P[b] - P[a], P[c] - P[a])
        for i in (a, b, c): N[i] += n
    o = Obj(); ids = [o.add(p, (0, 0), n) for p, n in zip(P, N)]
    for a, b, c in f: o.face("rock", ids[a], ids[b], ids[c])
    o.save(os.path.join(ROOT, "plants", "rock.obj"))

# ------------------------------------------------------------------ street lamp: the arm points to +z
def lamp():
    o = Obj(); o.tube("metal", [V(0, -.4, 0), V(0, .5, 0), V(0, .55, 0), V(0, 4.9, 0), V(0, 5.35, .25), V(0, 5.5, .8), V(0, 5.5, 1.5)], [.12, .12, .07, .05, .045, .04, .04], 8)
    def box(mat, lo, hi):
        for ax in range(3):
            for s in (0, 1):
                n = V(0, 0, 0); n[ax] = 2 * s - 1; a, b = (ax + 1) % 3, (ax + 2) % 3; q = []
                for i, j in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = V(0, 0, 0); p[ax] = (lo, hi)[s][ax]; p[a] = (lo, hi)[i][a]; p[b] = (lo, hi)[j][b]; q.append(o.add(p, (i, j), n))
                o.face(mat, *(q if s else q[::-1]))
    box("metal", (-.13, 5.46, 1.2), (.13, 5.56, 1.95)); box("glow", (-.1, 5.43, 1.3), (.1, 5.462, 1.9))
    o.save(os.path.join(ROOT, "road", "street_lamp.obj"))

# ------------------------------------------------------------------ textures
def finish(im, name):
    """Shrinks the picture and spreads leaf colours into the transparent parts, so that no dark edges show."""
    a = np.asarray(im.resize((512, 512), Image.LANCZOS)).astype(float) / 255; rgb, al = a[..., :3] * a[..., 3:], a[..., 3:]
    fill, w = rgb.copy(), al.copy()
    for r in (2, 6, 18, 60):
        blur = lambda c: np.asarray(Image.fromarray((np.clip(c, 0, 1) * 255).astype("u1")).filter(ImageFilter.GaussianBlur(r))).astype(float) / 255
        b, bw = blur(fill), blur(w[..., 0])[..., None]; k = 1 - w; fill = fill + k * np.where(bw > .004, b / np.maximum(bw, .004), 0) * (bw > .004); w = np.where(bw > .004, 1, w)
    out = np.dstack([np.clip(fill, 0, 1), al]); Image.fromarray((out * 255).astype("u1"), "RGBA").save(os.path.join(ROOT, "plants", "textures", name))
def leaf(d, x, y, ang, L, W, col):
    c, s = math.cos(ang), math.sin(ang); tr = lambda u, v: (x + u * c - v * s, y + u * s + v * c)
    up = [(L * t, W * math.sin(math.pi * t ** .8) * .5) for t in np.linspace(0, 1, 9)]
    d.polygon([tr(*p) for p in up] + [tr(L, 0), tr(0, 0)], fill=col + (255,)); dk = tuple(int(c_ * .8) for c_ in col)
    d.polygon([tr(u, -v) for u, v in up] + [tr(L, 0), tr(0, 0)], fill=dk + (255,)); d.line([tr(0, 0), tr(L * .95, 0)], fill=tuple(int(min(255, c_ * 1.25)) for c_ in col) + (255,), width=4)
def leaf_card():
    im = Image.new("RGBA", (2048, 2048)); d = ImageDraw.Draw(im)
    for layer in range(3):
        for t in range(9):
            a = t * 2 * math.pi / 9 + layer * .4; ex, ey = 1024 + math.cos(a) * 800 * random.uniform(.7, 1), 1024 + math.sin(a) * 800 * random.uniform(.7, 1)
            d.line([(1024, 1024), (ex, ey)], fill=(80, 66, 44, 255), width=12)
            for k in range(8):
                u = .06 + .124 * k; x, y = 1024 + (ex - 1024) * u, 1024 + (ey - 1024) * u; b = (.5 + .22 * layer) * random.uniform(.8, 1.15)
                leaf(d, x, y, a + (1 if k % 2 else -1) * random.uniform(.5, 1.1) if k < 7 else a, random.uniform(190, 270), random.uniform(100, 140), tuple(int(c * b) for c in (112, 142, 52)))
    finish(im, "leaves.png")
def needle_card():
    """v = 0 (image bottom) is at the trunk."""
    im = Image.new("RGBA", (2048, 2048)); d = ImageDraw.Draw(im)
    def twig(x, y, ang, L):
        n = int(L / 9); ex, ey = x + math.cos(ang) * L, y + math.sin(ang) * L
        for k in range(n):
            u = k / n; px, py = x + (ex - x) * u, y + (ey - y) * u; b = random.uniform(.55, 1.15)
            for s in (-1, 1):
                a = ang + s * random.uniform(.45, .95); l = random.uniform(70, 110) * (1 - .4 * u)
                d.line([(px, py), (px + math.cos(a) * l, py + math.sin(a) * l)], fill=tuple(int(c * b) for c in (62, 92, 50)) + (255,), width=9)
        d.line([(x, y), (ex, ey)], fill=(84, 64, 44, 255), width=11)
    for k in range(15):
        u = k / 15; y = 2030 - 1700 * u; L = 900 * (1 - u) ** .7 * min(1, .55 + 2 * u) + 90
        for s in (-1, 1): twig(1024, y, -math.pi / 2 + s * 1.0, L * random.uniform(.85, 1.05))
    twig(1024, 2040, -math.pi / 2, 1900); finish(im, "needles.png")
def bark():
    S = 512; fy, fx = np.meshgrid(np.fft.fftfreq(S, 1 / S), np.fft.fftfreq(S, 1 / S), indexing="ij"); fr = np.hypot(fx, fy * 5)
    def n(lo, hi, p): a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((S, S))) * np.where((fr > lo) & (fr < hi), 1 / np.maximum(fr, 1) ** p, 0)).real; return a / a.std()
    h = np.clip(abs(n(5, 60, .8)) * .7, 0, 1) * .8 + .1 * np.clip(n(20, 250, .5), -2, 2)
    rgb = V(.36, .29, .23) * (.35 + .8 * h[..., None]); Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("u1")).save(os.path.join(ROOT, "plants", "textures", "bark.jpg"), quality=90)
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0); m = np.dstack([-3 * gx, 3 * gy, np.ones_like(h)]); m /= np.linalg.norm(m, axis=2, keepdims=True)
    Image.fromarray(((m * .5 + .5) * 255).astype("u1")).save(os.path.join(ROOT, "plants", "textures", "bark_normal.jpg"), quality=90)
broadleaf(); pine(); rock(); lamp(); leaf_card(); needle_card(); bark(); random.seed(4); broadleaf(True); pine(True)
