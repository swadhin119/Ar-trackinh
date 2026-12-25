"""Builds the weapons: weapons/models/*.glb (muzzle to -z, up +y, the right hand's grip at the origin, metres), their shared picture
and the pictures of fire and smoke. The shapes follow well-known historic arms.

Run:  python3 tools/build_weapons.py
"""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_vehicles import write_glb, look, shade, IMPORT
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "weapons", "models")
rng = np.random.default_rng(2)
# name: colour, how rough, how much metal
LOOKS = {"steel": ((62, 64, 68), .38, .9), "worn": ((112, 113, 115), .34, .95), "black": ((26, 27, 29), .55, .3), "wood": ((112, 66, 34), .5, 0), "dark": ((66, 40, 24), .55, 0),
         "olive": ((78, 88, 48), .6, .1), "brass": ((176, 132, 58), .3, .9), "tan": ((150, 128, 88), .8, 0), "glass": ((30, 54, 78), .08, .6)}
T = 64; NAMES = list(LOOKS)

def pictures():
    n = len(NAMES); col = np.zeros((T, T * n, 3)); orm = np.zeros((T, T * n, 3)); y, x = np.mgrid[0:T, 0:T]
    for i, k in enumerate(NAMES):
        c, r, m = LOOKS[k]; g = rng.normal(0, 1, (T, T))
        if k in ("wood", "dark"): a = np.sin((y + 5 * np.sin(x / 13) + g * .8) / 2.3) * .16 + rng.normal(0, .03, (T, 1)) + 1
        else: a = 1 + g * .035 + np.where(rng.random((T, T)) > .992, .35, 0) * (m > .5)
        col[:, i * T:(i + 1) * T] = np.array(c) * a[..., None]; orm[:, i * T:(i + 1) * T] = np.dstack([np.full((T, T), 255), (r + g * .03) * 255, np.full((T, T), m * 255)])
    for a, f in ((col, "arms_color.png"), (orm, "arms_rough.png")):
        Image.fromarray(a.clip(0, 255).astype("u1")).save(os.path.join(OUT, f)); open(os.path.join(OUT, f + ".import"), "w").write(IMPORT)

def ears(q):
    """Triangles of a simple polygon."""
    q = np.asarray(q, float); i = list(range(len(q))); cr = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]); out = []
    while len(i) > 3:
        for k in range(len(i)):
            a, b, c = i[k - 1], i[k], i[(k + 1) % len(i)]
            if cr(q[a], q[b], q[c]) <= 1e-12: continue
            if any(cr(q[a], q[b], q[p]) >= 0 and cr(q[b], q[c], q[p]) >= 0 and cr(q[c], q[a], q[p]) >= 0 for p in i if p not in (a, b, c)): continue
            out.append((a, b, c)); i.pop(k); break
        else: break
    out.append(tuple(i[:3])); return out

class Gun:
    def __init__(self): self.t, self.u, self.s = [], [], []
    def add(self, tri, look_, smooth=False, size=.12):
        tri = np.asarray(tri, float); n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); ax = np.argmax(abs(n), 1); uv = np.stack([np.where((ax == 2)[:, None], tri[..., 0], tri[..., 2]), np.where((ax == 1)[:, None], tri[..., 0], tri[..., 1])], -1) / size
        uv = uv - np.floor(uv.min(1, keepdims=True)); uv = np.clip(uv, .04, .96); k = NAMES.index(look_); self.t.append(tri); self.u.append(np.dstack([(uv[..., 0] + k) / len(NAMES), uv[..., 1]])); self.s.append(np.full(len(tri), smooth))
    def plate(self, outline, width, look_, bevel=.003, x=0.0):
        """A side view (z, y), counter-clockwise when z points right, `width` thick, with bevelled edges."""
        q = np.array(outline, float); a = ((q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum()); q = q if a > 0 else q[::-1]; d = np.roll(q, -1, 0) - q; d /= np.linalg.norm(d, axis=1, keepdims=True); nrm = np.c_[d[:, 1], -d[:, 0]]; m = nrm + np.roll(nrm, 1, 0); m /= np.maximum((m * nrm).sum(1, keepdims=True), .35); inner = q - m * bevel; w = width / 2; P = lambda p, s: np.array([x + s, p[1], p[0]]); tris = []; n = len(q)
        for a, b, c in ears(inner): tris += [[P(inner[a], -w), P(inner[b], -w), P(inner[c], -w)], [P(inner[a], w), P(inner[c], w), P(inner[b], w)]]
        rings = [(inner, -w), (q, -w + bevel), (q, w - bevel), (inner, w)]
        for (r0, s0), (r1, s1) in zip(rings, rings[1:]):
            for i in range(n): j = (i + 1) % n; a, b, c, d_ = P(r0[i], s0), P(r0[j], s0), P(r1[j], s1), P(r1[i], s1); tris += [[a, c, b], [a, d_, c]]
        self.add(tris, look_)
    def tube(self, z0, z1, y, r0, r1, look_, n=10, x=0.0, cap=True):
        t = np.arange(n) / n * 2 * np.pi; c = np.c_[np.cos(t), np.sin(t)]; A = np.c_[x + c[:, 0] * r0, y + c[:, 1] * r0, np.full(n, z0)]; B = np.c_[x + c[:, 0] * r1, y + c[:, 1] * r1, np.full(n, z1)]; s = 1 if z1 < z0 else -1; tris = []
        for i in range(n): j = (i + 1) % n; q = [A[i], A[j], B[j], B[i]]; q = q if s > 0 else q[::-1]; tris += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        self.add(tris, look_, True)
        if cap:
            for R, z, f in ((A, z0, -s), (B, z1, s)): m = np.array([x, y, z]); self.add([[m, R[i], R[(i + 1) % n]][::1 if f > 0 else -1] if True else 0 for i in range(n)], look_)
    def post(self, z, y0, y1, r, look_, x=0.0, n=6):
        t = np.arange(n) / n * 2 * np.pi; self.add(sum([[[(x + np.cos(a) * r, y0, z + np.sin(a) * r), (x + np.cos(a) * r, y1, z + np.sin(a) * r), (x + np.cos(b) * r, y1, z + np.sin(b) * r)], [(x + np.cos(a) * r, y0, z + np.sin(a) * r), (x + np.cos(b) * r, y1, z + np.sin(b) * r), (x + np.cos(b) * r, y0, z + np.sin(b) * r)]] for a, b in zip(t, np.roll(t, -1))], []), look_, True)
    def save(self, name):
        t, u, s = np.concatenate(self.t), np.concatenate(self.u), np.concatenate(self.s); n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12); P = t.reshape(-1, 3); N = np.repeat(n, 3, 0); S = np.repeat(s, 3)
        key = np.round(P / 1e-5); _, i = np.unique(key, axis=0, return_inverse=True); i = i.reshape(-1); near = np.zeros((i.max() + 1, 3)); np.add.at(near, i[S], N[S]); m = near[i[S]]; m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9); keep = (m * N[S]).sum(1, keepdims=True) > .5; N[S] = np.where(keep, m, N[S])
        ao = .45 + .55 * np.clip(shade(P, None, np.arange(len(P)).reshape(-1, 3), P, N, .12) * 1.4, 0, 1); q = np.c_[np.round(P, 5), np.round(N, 2), np.round(u.reshape(-1, 2), 4)]; _, first, f = np.unique(q, axis=0, return_index=True, return_inverse=True)
        write_glb(os.path.join(OUT, name + ".glb"), [(name, (0, 0, 0), [(P[first], N[first], u.reshape(-1, 2)[first], ao[first], f.reshape(-1, 3), 0)])], [look("arms")], pictures=["arms_color.png", "arms_rough.png"]); print(name, len(t), "triangles", P.min(0).round(3), P.max(0).round(3))

def grip(g, look_, z=0.0, lean=.35, h=.1, w=.03, l=.042): g.plate([(z - l / 2 + .0, .02), (z + l / 2 + .004, .02), (z + l / 2 + h * lean, -h), (z - l / 2 + h * lean, -h)], w, look_, .006)
def guard(g, z=-.05, look_="steel", y=.012): g.plate([(z - .03, y), (z + .034, y), (z + .034, y - .006), (z + .02, y - .03), (z - .02, y - .03), (z - .03, y - .008)], .009, look_, .001); g.post(z + .008, y - .022, y, .003, look_)

def pistol():                                                   # a big old service pistol
    g = Gun(); g.plate([(-.168, .032), (.03, .032), (.034, .04), (.03, .062), (-.166, .062), (-.168, .05)], .026, "steel", .004); g.plate([(-.15, .012), (.02, .012), (.044, .03), (.03, .034), (-.15, .034)], .023, "steel", .002); g.tube(-.15, -.176, .047, .0075, .0075, "worn", 8); grip(g, "wood", .012, .22, .098, .032, .05); g.plate([(-.012, .02), (.038, .02), (.062, -.1), (.008, -.1)], .024, "steel", .002); guard(g, -.036)
    g.plate([(.026, .05), (.05, .062), (.046, .068), (.022, .06)], .008, "worn", .001); g.plate([(-.158, .062), (-.146, .062), (-.146, .069), (-.156, .067)], .003, "steel", .0005); g.plate([(.008, .062), (.02, .062), (.02, .068), (.008, .068)], .016, "steel", .001); g.save("pistol")
def smg():                                                      # tube receiver, folding stock, long straight magazine
    g = Gun(); g.tube(.05, -.2, .045, .021, .021, "steel", 12); g.tube(-.2, -.4, .045, .0095, .009, "steel", 10); g.tube(-.385, -.41, .045, .0125, .0125, "steel", 8); g.plate([(-.24, .012), (.05, .012), (.05, .034), (-.24, .034)], .034, "dark", .006); grip(g, "dark", .02, .3, .1, .03); guard(g, -.035, "steel", .014)
    g.plate([(-.225, .03), (-.195, .03), (-.205, -.2), (-.235, -.2)], .022, "steel", .003); g.plate([(-.24, .035), (-.18, .035), (-.185, -.025), (-.235, -.025)], .034, "steel", .004); g.post(-.39, .055, .074, .003, "steel"); g.plate([(-.075, .064), (-.06, .064), (-.06, .078), (-.075, .078)], .014, "steel", .001)
    for x in (-.021, .021): g.plate([(.05, .03), (.27, .005), (.27, -.003), (.05, .02)], .006, "steel", .001, x)
    g.plate([(.262, .035), (.275, .035), (.275, -.07), (.262, -.07)], .05, "steel", .003); g.post(-.12, .045, .05, .006, "worn", .026); g.save("smg")
def rifle():                                                    # early assault rifle: stamped receiver, curved magazine, wooden stock
    g = Gun(); g.plate([(-.24, .015), (.06, .015), (.075, .035), (.06, .075), (-.24, .075)], .036, "steel", .006); g.plate([(-.44, .025), (-.24, .02), (-.24, .072), (-.44, .064)], .038, "steel", .008); g.tube(-.44, -.6, .046, .0095, .0085, "steel", 10); g.tube(-.44, -.55, .074, .008, .008, "steel", 8); g.tube(-.585, -.612, .046, .012, .012, "worn", 8); g.plate([(-.548, .05), (-.53, .05), (-.536, .108), (-.544, .108)], .008, "steel", .001)
    grip(g, "wood", .015, .32, .102, .034); guard(g, -.045, "steel", .014); g.plate([(.06, .02), (.3, -.045), (.315, -.05), (.32, .06), (.075, .066)], .04, "wood", .01); g.plate([(.315, -.05), (.325, -.05), (.33, .06), (.32, .06)], .04, "steel", .002)
    m = [(-.095, .02), (-.1, -.06), (-.118, -.135), (-.145, -.2)]; g.plate(m + [(a - .058, b + (.0 if b > 0 else -.012)) for a, b in m[::-1]], .024, "steel", .003); g.plate([(-.16, .02), (-.085, .02), (-.09, -.02), (-.158, -.02)], .034, "steel", .003); g.plate([(-.2, .075), (-.13, .075), (-.135, .092), (-.195, .098)], .016, "steel", .002); g.post(-.1, .055, .06, .007, "worn", -.026); g.save("rifle")
def lmg():                                                      # heavy automatic rifle with a bipod
    g = Gun(); g.plate([(-.27, .01), (.07, .01), (.085, .03), (.07, .082), (-.27, .082)], .04, "steel", .006); g.plate([(-.5, .012), (-.27, .012), (-.27, .07), (-.5, .058)], .046, "wood", .012); g.tube(-.27, -.8, .062, .0125, .0105, "steel", 10); g.tube(-.27, -.68, .036, .009, .009, "steel", 8); g.tube(-.79, -.86, .062, .016, .015, "worn", 10); g.plate([(-.76, .07), (-.74, .07), (-.745, .1), (-.755, .1)], .006, "steel", .001)
    grip(g, "wood", .02, .34, .105, .036, .046); guard(g, -.045, "steel", .01); g.plate([(.07, .01), (.34, -.055), (.355, -.055), (.36, .07), (.08, .08)], .044, "wood", .012); g.plate([(-.185, .012), (-.1, .012), (-.1, -.125), (-.185, -.125)], .03, "steel", .004); g.plate([(-.03, .082), (0, .082), (0, .104), (-.022, .1)], .018, "steel", .002)
    for s in (-1, 1): A = np.array([s * .012, .045, -.7]); B = np.array([s * .05, -.0, -.42]); d = np.array([.006, 0, 0]); e = np.array([0, .006, 0]); q = [(A - d - e), (A + d - e), (A + d + e), (A - d + e)]; r = [v + B - A for v in q]; g.add(sum([[[q[i], q[(i + 1) % 4], r[(i + 1) % 4]], [q[i], r[(i + 1) % 4], r[i]]] for i in range(4)], []) + sum([[[q[(i + 1) % 4], q[i], r[(i + 1) % 4]], [r[(i + 1) % 4], q[i], r[i]]] for i in range(4)], []), "steel")
    g.save("lmg")
def sniper():                                                   # bolt-action rifle with a telescope
    g = Gun(); g.plate([(-.62, .032), (-.3, .012), (-.02, .004), (.02, .01), (.055, -.02), (.09, -.035), (.34, -.075), (.36, -.07), (.365, .035), (.1, .045), (.05, .05), (-.62, .054)], .042, "wood", .011); g.tube(.03, -.2, .062, .0165, .0165, "steel", 12); g.tube(-.2, -.74, .062, .0125, .0085, "steel", 10); g.plate([(.36, -.07), (.37, -.07), (.375, .035), (.365, .035)], .042, "steel", .002)
    g.plate([(-.17, .012), (-.075, .012), (-.08, -.03), (-.165, -.024)], .026, "steel", .003); guard(g, -.03, "steel", .008); g.tube(-.2, .06, .118, .0125, .0125, "black", 10); g.tube(-.2, -.265, .118, .0125, .021, "black", 12, cap=False); g.tube(-.265, -.29, .118, .021, .021, "black", 12); g.tube(.06, .085, .118, .0125, .018, "black", 12); g.tube(.085, .11, .118, .018, .018, "black", 12); g.tube(-.2905, -.2915, .118, .018, .018, "glass", 12); g.tube(.1105, .1115, .118, .015, .015, "glass", 12)
    for z in (-.16, .0): g.plate([(z, .066), (z + .022, .066), (z + .022, .112), (z, .112)], .014, "steel", .002)
    g.post(-.07, .125, .145, .009, "black"); g.plate([(.012, .056), (.024, .056), (.03, .064), (.018, .066)], .075, "worn", .002, .04); g.post(.024, .045, .066, .009, "worn", .08); g.plate([(-.735, .068), (-.72, .068), (-.722, .09), (-.732, .09)], .005, "steel", .001); g.save("sniper")
def grenade():
    g = Gun(); n, m = 10, 8; v = lambda i, k: (lambda a, b, r: (np.cos(a) * np.sin(b) * r, -np.cos(b) * r * 1.3, np.sin(a) * np.sin(b) * r))(i / n * 2 * np.pi, k / m * np.pi, .031 * (1 + .05 * ((i + k) % 2)))
    g.add([t for i in range(n) for k in range(m) for t in ([v(i, k), v(i, k + 1), v(i + 1, k + 1)], [v(i, k), v(i + 1, k + 1), v(i + 1, k)])], "olive", True); g.post(0, .036, .058, .011, "worn", 0, 8); g.plate([(-.012, .056), (.018, .06), (.034, .03), (.04, -.012), (.035, -.014), (.028, .026), (.012, .05), (-.012, .05)], .012, "olive", .001)
    t = np.arange(10) / 10 * 2 * np.pi; r = lambda a, q: (-.028 - np.cos(a) * (.013 + q[0]), .05 + np.sin(a) * (.013 + q[0]), q[1]); sq = [(-.0015, -.0015), (.0015, -.0015), (.0015, .0015), (-.0015, .0015)]; g.add([x for i in range(10) for k in range(4) for x in ([r(t[i], sq[k]), r(t[i - 9], sq[k]), r(t[i - 9], sq[(k + 1) % 4])], [r(t[i], sq[k]), r(t[i - 9], sq[(k + 1) % 4]), r(t[i], sq[(k + 1) % 4])])], "worn"); g.save("grenade")
def rocket(): g = Gun(); g.tube(.5, -.35, 0, .06, .06, "olive", 10); g.tube(-.35, -.6, 0, .06, .01, "worn", 10); [g.plate([(.3, 0), (.5, 0), (.52, .14), (.42, .14)], .01, "black", .002) for _ in (0,)]; g.plate([(.3, 0), (.5, 0), (.52, -.14), (.42, -.14)], .01, "black", .002); g.save("rocket")

def fire():
    """16 moments of an explosion, and a flash."""
    def cloud(seed, n=128):
        r = np.random.default_rng(seed); a = np.zeros((n, n))
        for k in range(5): a += np.asarray(Image.fromarray(r.random((3 * 2 ** k + 2,) * 2).astype("f4")).resize((n, n), Image.BICUBIC)) / 1.7 ** k
        return (a - a.min()) / np.ptp(a)
    n = 128; y, x = (np.mgrid[0:n, 0:n] + .5) / n * 2 - 1; d = np.hypot(x, y); A, B = cloud(3), cloud(8); s = np.zeros((4 * n, 4 * n, 4))
    for i in range(16):
        t = (i + .5) / 16; R = .45 + .45 * t ** .5; f = np.roll(A, int(i * 5), 0) * .6 + np.roll(B, -int(i * 3), 1) * .4; dens = np.clip((1 - (d / R) ** 2) * 1.6 + (f - .5) * 1.7 - t * .55, 0, 1); heat = np.clip(dens * 1.5 - t * 2.1 + (f - .5) * .9 + .45, 0, 1.6)
        smoke = np.array([.1, .09, .085]) * (.6 + f[..., None]); c = np.dstack([np.clip(heat * 2.2, 0, 1), np.clip(heat * 1.3 - .2, 0, 1), np.clip(heat - .75, 0, 1)]); c = smoke * (1 - np.clip(heat * 1.8, 0, 1))[..., None] + c * np.clip(heat * 1.8, 0, 1)[..., None]; a = np.clip(dens * 1.9, 0, 1) * (1 - np.clip(t * 1.5 - .6, 0, 1)) * np.clip((1 - d) * 6, 0, 1); s[i // 4 * n:(i // 4 + 1) * n, i % 4 * n:(i % 4 + 1) * n] = np.dstack([c, a])
    Image.fromarray((s * 255).clip(0, 255).astype("u1")).save(os.path.join(OUT, "fire.png"), optimize=True)
    a = np.arctan2(y, x); star = np.clip(1 - d / (.35 + .5 * abs(np.cos(a * 2.5 + .4)) ** 5 + .2 * A), 0, 1); f = np.dstack([np.ones_like(d), np.clip(.55 + star, 0, 1), np.clip(star * 1.3, 0, 1), np.clip(star * 2.2, 0, 1)]); Image.fromarray((f * 255).astype("u1")).save(os.path.join(OUT, "flash.png"), optimize=True)
    puff = np.clip((1 - d) * 1.4 + (A - .55) * 1.2, 0, 1) * np.clip((1 - d) * 4, 0, 1); Image.fromarray((np.dstack([np.ones((n, n, 3)) * (.75 + .25 * B[..., None]), puff]) * 255).astype("u1")).save(os.path.join(OUT, "puff.png"), optimize=True)
    for q in ("fire", "flash", "puff"): open(os.path.join(OUT, q + ".png.import"), "w").write(IMPORT.replace("fix_alpha_border=false", "fix_alpha_border=true"))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); pictures(); fire()
    for f in (pistol, smg, rifle, lmg, sniper, grenade, rocket): f()
