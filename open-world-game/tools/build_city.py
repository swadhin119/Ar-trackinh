"""Builds the neon city Kata Nagar's models, solid parts, light on the ground and traffic loop into world/city/.

Run after tools/build_city_textures.py:  python3 tools/build_city.py

The city lies behind the hero's house, across the river: streets every 52 m, 5 x 3 blocks, and a row of towers around
them. PLAN (also in world/city/city.gd, ui/map.gdshader and tools/build_world.py):
streets at x = -100 ... 160 and z = -326 ... -170, level ground x -126 ... 186, z -352 ... -160.
Files:
  city.bin    length and JSON text of the list of parts, then each part, gzipped. For every block a "base" (towers
              and big signs, always there) and a "near" (street furniture, loaded only close by), and
              "far", the whole city in one piece for looking at it from the distance
  solid.bin   x0, y0, z0, x1, y1, z1 per solid box
  glow.png    coloured light of the signs on the ground, 0.5 m per pixel, square root of the value
  road.bin    x, y, z per point of the loop that the traffic drives, 2 m apart
"""
import gzip, json, math, os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "world", "city")
rng = np.random.default_rng(2099); U = rng.uniform; R = lambda a, b: int(rng.integers(a, b)); pick = lambda a: a[R(0, len(a))]
XS, ZS = [-100, -48, 4, 56, 108, 160], [-222, -170, -118, -66]; X0, X1, Z0, Z1 = -126, 186, -248, -56; HALF_STREET = 8
PANELS, BANDS, FLATS, MACHINES, SLABS, SOLID = range(6); STRIPS, SMALL = 12, 13
DARK, ORANGE_STEEL, LILAC, METAL, WHITE, CYAN, PINK, ORANGE, BLUE, VIOLET, YELLOW, RED, BLACK, LIGHT, BROWN, LEAF = range(16)
STEADY, FLICKER = 1, 2                      # how something glows; 0: windows, dim by day
atlas = np.asarray(Image.open(os.path.join(OUT, "atlas.png"))).astype(float) / 255

SHIFT = -104                                # everything is written this much farther north than it is planned below

class Mesh:
    def __init__(self): self.p, self.n, self.u, self.k, self.t = [], [], [], [], []
    def quad(self, pts, uvs, layer, effect=0, tint=(1, 1, 1), normal=None):
        """Corners in order around the quad; `normal` says which side is the front."""
        pts = [np.array(q, float) for q in pts]; n = np.cross(pts[1] - pts[0], pts[2] - pts[0]); n /= np.linalg.norm(n) + 1e-9
        if normal is not None and np.dot(n, normal) < 0: n = -n; pts, uvs = pts[::-1], uvs[::-1]
        # Godot's front is clockwise
        self.p += pts[::-1]; self.n += [n] * 4; self.u += list(uvs[::-1]); self.k += [(layer, effect)] * 4; self.t += [tint] * 4
    def add(self, *others):
        for o in others: self.p += o.p; self.n += o.n; self.u += o.u; self.k += o.k; self.t += o.t
        return self
    def pack(self):
        v = np.array(self.p, "f4"); v[:, 2] += SHIFT; low, high = v.min(0), v.max(0); t = np.clip(np.array(self.t) * 127.5, 0, 255).round().astype("u1"); t = np.c_[t, np.full(len(t), 255, "u1")]
        i = (np.arange(0, len(v), 4)[:, None] + np.array([0, 1, 2, 0, 2, 3])).astype("<i4")
        return len(v), [low.tolist(), high.tolist()], [v.astype("<f4").tobytes(), np.array(self.n, "<f4").tobytes(), np.array(self.u, "<f4").tobytes(), np.array(self.k, "<f4").tobytes(), t.tobytes(), i.tobytes()]
def cell(i): c = ((i % 4 + .5) / 4, (i // 4 + .5) / 4); return [c] * 4
glow = np.zeros(((Z1 - Z0) * 2, (X1 - X0) * 2, 3)); GZ, GX = np.mgrid[0:glow.shape[0], 0:glow.shape[1]] / 2 + .25
def shine(x, y, z, color, power, spread=None):
    """Light of a sign at a place, falling onto the ground around it."""
    r = spread or 1.6 + .55 * y; px, pz = (x - X0) * 2, (z - Z0) * 2; R_ = int(r * 5) + 1; a, b, c, d = max(int(pz) - R_, 0), min(int(pz) + R_, glow.shape[0]), max(int(px) - R_, 0), min(int(px) + R_, glow.shape[1])
    if a >= b or c >= d: return
    f = np.exp(-(((GX[a:b, c:d] + X0 - x) ** 2 + (GZ[a:b, c:d] + Z0 - z) ** 2) / (r * r))); glow[a:b, c:d] += f[..., None] * np.array(color) * power / (r * r) * 6
_mean = {}
def color_of(layer, u0, v0, u1, v1):
    key = (layer, u0, v0, u1, v1)
    if key not in _mean:
        x, y = layer % 4 * 1024, layer // 4 * 1024; a = atlas[y + int(v0 * 1024):y + int(v1 * 1024), x + int(u0 * 1024):x + int(u1 * 1024)]; _mean[key] = (a[..., :3] ** 2.2 * a[..., 3:]).mean((0, 1))
    return _mean[key]
solid = []
def block(x0, y0, z0, x1, y1, z1): solid.append((x0, y0, z0, x1, y1, z1))

SIDES = {"n": (0, 0, -1), "s": (0, 0, 1), "w": (-1, 0, 0), "e": (1, 0, 0)}
def side(s, b):
    """Lower corners of one side of the box b, from left to right as seen from outside."""
    x0, _, z0, x1, _, z1 = b; return {"n": ((x1, z0), (x0, z0)), "s": ((x0, z1), (x1, z1)), "w": ((x0, z0), (x0, z1)), "e": ((x1, z1), (x1, z0))}[s]
def wall(m, s, b, layer, tint=(1, 1, 1), shift=(0, 0), scale=24.0):
    (ax, az), (bx, bz) = side(s, b); w = math.hypot(bx - ax, bz - az); y0, y1 = b[1], b[4]; u0 = shift[0]; u1 = u0 + w / scale; v0, v1 = -y0 / scale + shift[1], -y1 / scale + shift[1]
    m.quad([(ax, y0, az), (bx, y0, bz), (bx, y1, bz), (ax, y1, az)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], layer, 0, tint, SIDES[s])
def picture(m, s, b, layer, uv, effect=STEADY, tint=(1, 1, 1)):
    (ax, az), (bx, bz) = side(s, b); y0, y1 = b[1], b[4]; u0, v0, u1, v1 = uv
    m.quad([(ax, y0, az), (bx, y0, bz), (bx, y1, bz), (ax, y1, az)], [(u0, v1), (u1, v1), (u1, v0), (u0, v0)], layer, effect, tint, SIDES[s])
def box(m, b, color, effect=STEADY, sides="nswe", top=True, bottom=False, tint=(1, 1, 1)):
    for s in sides: (ax, az), (bx, bz) = side(s, b); m.quad([(ax, b[1], az), (bx, b[1], bz), (bx, b[4], bz), (ax, b[4], az)], cell(color), SOLID, effect, tint, SIDES[s])
    for on, y, n in ((top, b[4], 1), (bottom, b[1], -1)):
        if on: m.quad([(b[0], y, b[2]), (b[3], y, b[2]), (b[3], y, b[5]), (b[0], y, b[5])], cell(color), SOLID, effect, tint, (0, n, 0))
def beam(m, a, b, w, color=ORANGE_STEEL, tint=(1, 1, 1)):
    """Two crossed strips, seen from everywhere."""
    a, b = np.array(a, float), np.array(b, float); d = b - a; d /= np.linalg.norm(d); e = np.cross(d, (0, 1, 0) if abs(d[1]) < .9 else (1, 0, 0)); e /= np.linalg.norm(e)
    for q in (e, np.cross(d, e)):
        for f in (1, -1): m.quad([a - q * w / 2, b - q * w / 2, b + q * w / 2, a + q * w / 2], cell(color), SOLID, STEADY, tint, np.cross(d, q) * f)
def out(s, b, along, off):
    """A place on a side of a box: metres from its left end, metres away from it."""
    (ax, az), (bx, bz) = side(s, b); w = math.hypot(bx - ax, bz - az); n = SIDES[s]; return ax + (bx - ax) * along / w + n[0] * off, az + (bz - az) * along / w + n[2] * off
def slab(s, b, along, y0, w, h, d, off=0.0):
    """Box of width w, height h and depth d standing out from a side."""
    p, q = out(s, b, along - w / 2, off), out(s, b, along + w / 2, off + d); return (min(p[0], q[0]), y0, min(p[1], q[1]), max(p[0], q[0]), y0 + h, max(p[1], q[1]))
def length(s, b): return b[3] - b[0] if s in "ns" else b[5] - b[2]
def lit(s, b, y, w, h, along, layer, uv, k=1.0):
    x, z = out(s, b, along, 2.0 + y * .12)
    if y < 34: shine(x, max(y, 1.5), z, color_of(layer, *uv), w * h * k)

PORTRAITS = [(l, (h * .5, 0, h * .5 + .5, 1)) for l in range(6, 10) for h in (0, 1)]; WIDES = [(l, (0, k / 4, 1, k / 4 + .25)) for l in (10, 11) for k in range(4) if (l, k) != (11, 1)]; NAGAR = (11, (0, .25, 1, .5))
_deck = {}
def deal(name, cards):
    """Every picture once before any comes again."""
    if not _deck.get(name): _deck[name] = [cards[i] for i in rng.permutation(len(cards))]
    return _deck[name].pop()
def portrait(m, far, s, b, along, y, h):
    layer, uv = deal("p", PORTRAITS); w = h / 2; q = slab(s, b, along, y, w, h, .6); box(m, q, BLACK, 0, "".join(o for o in "nswe" if o != s)); picture(m, s, q, layer, uv); picture(far, s, q, layer, uv); lit(s, b, y, w, h, along, layer, uv, .5)
def wide(m, far, s, b, along, y, w, card=None):
    layer, uv = card or deal("w", WIDES); q = slab(s, b, along, y, w, w / 4, .7); box(m, q, BLACK, 0, "".join(o for o in "nswe" if o != s), True, True); picture(m, s, q, layer, uv, pick([STEADY, STEADY, FLICKER + U(0, .9)])); picture(far, s, q, layer, uv); lit(s, b, y, w, w / 4, along, layer, uv, .7)
def strip(m, far, s, b, along, y, h):
    """A narrow sign standing out from the wall, to be read from both sides."""
    k = deal("s", list(range(8))); uv = (k / 8, 0, k / 8 + .125, 1); w = h / 8; q = slab(s, b, along, y, .35, h, w, .3)
    for o in ("we" if s in "ns" else "ns"): picture(m, o, q, STRIPS, uv, pick([STEADY, STEADY, STEADY, FLICKER + U(0, .9)])); picture(far, o, q, STRIPS, uv)
    box(m, q, VIOLET, STEADY, s, False); lit(s, b, y, w * 2, h, along, STRIPS, uv, .5)
def neon(m, far, b, color, y, d=.12, h=.16, sides="nswe"):
    q = (b[0] - d, y, b[2] - d, b[3] + d, y + h, b[5] + d); box(m, q, color, STEADY, sides, False); box(far, (q[0], y, q[2], q[3], y + h * 2.5, q[5]), color, STEADY, sides, False)
def truss(m, s, b, along, y0, y1, w=2.6, off=.9):
    p = lambda t, y: (lambda c: (c[0], y, c[1]))(out(s, b, along + t, off)); n = max(1, round((y1 - y0) / w / 1.25)); h = (y1 - y0) / n
    for t in (-w / 2, w / 2): beam(m, p(t, y0), p(t, y1), .42)
    for i in range(n): a, c = (-w / 2, w / 2) if i % 2 else (w / 2, -w / 2); beam(m, p(a, y0 + i * h), p(c, y0 + i * h + h), .26); beam(m, p(-w / 2, y0 + i * h), p(w / 2, y0 + i * h), .26)

def tower(base, near, far, b, height, streets, style=None):
    """b: x0, z0, x1, z1. streets: sides that people walk past."""
    x0, z0, x1, z1 = b; w, d = x1 - x0, z1 - z0; style = style or pick(["stack", "stack", "fins", "flats", "head"]); shift = (R(0, 8) / 8, R(0, 8) / 8); t = np.array(pick([(1, 1, 1.05), (.85, .95, 1.2), (1.15, .92, 1.15), (1.05, 1, 1.25), (.8, .85, 1.05)])) * U(.9, 1.15); tint = tuple(t)
    def tier(inset, y0, y1, layer, solid_=True, cap=DARK):
        q = (x0 + inset, y0, z0 + inset, x1 - inset, y1, z1 - inset)
        for s in "nswe": wall(base, s, q, layer, tint, shift); wall(far, s, q, layer, tint, shift)
        box(base, q, cap, 0, "", True, inset < 0); box(far, q, cap, 0, "", True)
        if solid_: block(*q)
        return q
    # ground floor
    H = 4.5; ground = (x0, 0, z0, x1, H, z1); block(*ground)
    for s in "nswe":
        n = max(1, round(length(s, ground) / 12)); front = R(0, 4)
        if s in streets:
            for i in range(n):
                g = (front + i) % 4; v = .5 * (g % 2); a = i * length(s, ground) / n; q = slab(s, ground, a + length(s, ground) / n / 2, 0, length(s, ground) / n, H, .01); uv = (0, v, 1, v + .375); picture(base, s, q, 14 + g // 2, uv, STEADY, (1, 1, 1)); x, z = out(s, ground, a + 6, 1.8); shine(x, 1.5, z, color_of(14 + g // 2, *uv), 46, 4.2)
                c = [ORANGE, RED, CYAN, LEAF][g]                   # awning over the door
                w_ = length(s, ground) / n - 1.5; A = slab(s, ground, a + length(s, ground) / n / 2, 2.95, w_, .12, 1.3); box(near, A, c if c != LEAF else GREEN_AWNING, 0, "nswe", True, True, (.8, .8, .8))
        else: wall(base, s, ground, MACHINES, tint, shift)
        wall(far, s, ground, PANELS, tint, shift)
    neon(base, far, ground, pick([CYAN, PINK, VIOLET, BLUE]), H)
    y = H; body = [PANELS, BANDS, MACHINES] if style != "flats" else [FLATS]; tiers = []
    if style == "fins":
        q = tier(1.2, y, height, pick([BANDS, PANELS])); tiers.append(q); f = min(w, d) * .2
        for fx, fz in ((x0, z0), (x1 - f, z1 - f)) if U(0, 1) < .5 else ((x1 - f, z0), (x0, z1 - f)):
            p = (fx, y, fz, fx + f, height + U(3, 9), fz + f); block(*p)
            for s in "nswe": wall(base, s, p, SLABS, tint, shift); wall(far, s, p, SLABS, tint, shift)
            box(base, p, LILAC, 0, ""); box(far, p, LILAC, 0, "")
    elif style == "head":
        mid = height * U(.55, .7); tiers.append(tier(2.0, y, mid, pick([PANELS, MACHINES]))); q = tier(-.8, mid, height, pick([BANDS, PANELS])); tiers.append(q); neon(base, far, q, pick([PINK, CYAN, ORANGE]), mid)
        s = pick(streets) if streets else "s"; L = length(s, q); D = slab(s, q, L / 2, mid + 6, L * .8, .8, 4.0)      # platform on orange struts
        box(base, D, DARK, 0, "nswe", True, True); box(far, D, DARK, 0, "nswe"); neon(base, far, D, ORANGE, mid + 6.3)
        for a in (L * .2, L * .5, L * .8): p, r = out(s, q, a, .1), out(s, q, a, 3.8); beam(base, (p[0], mid + 1, p[1]), (r[0], mid + 6, r[1]), .4)
    else:
        n = 1 if style == "flats" and height < 40 else R(2, 5); cuts = [y] + sorted((np.arange(1, n) / n + U(-.08, .08, n - 1)) * (height - y) + y) + [height]; cuts = [c if i in (0, len(cuts) - 1) else round(c / 3) * 3 for i, c in enumerate(cuts)]; inset = 0
        for i in range(n):
            q = tier(inset, cuts[i], cuts[i + 1], pick(body) if style != "flats" else (FLATS if i < n - 1 or n == 1 else PANELS)); tiers.append(q)
            if i and U(0, 1) < .6: neon(base, far, q, pick([CYAN, PINK, VIOLET, BLUE, ORANGE]), cuts[i] + .1)
            inset = max(-1.0, min(inset + pick([1.2, 1.8, 2.4, -1.4]), min(w, d) * .28))
    top = tiers[-1]
    # roof
    cx, cz = (top[0] + top[3]) / 2, (top[2] + top[5]) / 2; r = min(top[3] - top[0], top[5] - top[2]); q = (cx - r * .3, top[4], cz - r * .22, cx + r * .2, top[4] + U(2, 4.5), cz + r * .3)
    for s in "nswe": wall(base, s, q, MACHINES, tint, shift)
    box(base, q, DARK, 0, "")
    for _ in range(R(1, 4)): ax, az, h = cx + U(-.3, .3) * r, cz + U(-.3, .3) * r, U(6, 16); beam(base, (ax, top[4], az), (ax, top[4] + h, az), .22, METAL); box(base, (ax - .2, top[4] + h, az - .2, ax + .2, top[4] + h + .4, az + .2), RED, FLICKER + .5)
    if U(0, 1) < .5: neon(base, far, top, pick([CYAN, PINK, VIOLET]), top[4] - .5, h=.25)
    # signs
    for s in streets:
        L = length(s, ground); used = []
        first = tiers[0]; room = first[4] - H
        if room > 14 and U(0, 1) < .8: h = min(U(13, 20), room - 3, L * 1.6); portrait(base, far, s, first, L * U(.42, .58), H + U(1.5, max(1.6, min(room - h - 1, 14))), h); used.append(0)
        elif L > 11: wide(base, far, s, first, length(s, first) / 2, H + 2, min(L * .8, 16))
        for a in rng.permutation([1.2, L - 1.2])[:R(1, 3)]: strip(base, far, s, ground, float(a), H + U(.3, 4), U(8, 14))
        if height > 44 and U(0, 1) < .75: t_ = tiers[-1]; w_ = min(length(s, t_) * .85, 20); wide(base, far, s, t_, length(s, t_) / 2, t_[4] - w_ / 4 - U(1.5, 5), w_)
        if height > 60 and U(0, 1) < .5: t_ = tiers[len(tiers) // 2]; h = min(26, t_[4] - t_[1] - 4, length(s, t_) * 1.5); h > 10 and portrait(base, far, s, t_, length(s, t_) / 2, t_[1] + 2, h)
        if U(0, 1) < .4: truss(base, s, first, U(.2, .8) * length(s, first), H, min(first[4], H + U(18, 40)))
        dress(near, s, ground, first, L)

GREEN_AWNING = LEAF
def dress(m, s, ground, first, L):
    """Small things on the wall and in front of it, seen only from close by."""
    for _ in range(int(L / 4)):
        a, y = U(1, L - 1), 4.5 + 3 * R(0, 6) + U(.2, 1)
        if y > first[4] - 2: continue
        q = slab(s, first, min(a, length(s, first) - .7), y, 1.1, .8, .55); box(m, q, LIGHT, 0, "nswe", True, True, (.75, .75, .8)); (ax, az) = out(s, first, min(a, length(s, first) - .7), .3); beam(m, (ax, y, az), (ax, y - U(1, 3), az), .07, BROWN)
    for _ in range(int(L / 7)):
        k = R(0, 16); uv = (k % 4 / 4, k // 4 / 4, k % 4 / 4 + .25, k // 4 / 4 + .25); a, y, h = U(1.5, L - 1.5), U(4.9, 9), U(1.2, 2); q = slab(s, ground, a, y, .2, h, h, .25)
        for o in ("we" if s in "ns" else "ns"): picture(m, o, q, SMALL, uv, pick([STEADY, FLICKER + U(0, .9)]))
        lit(s, ground, 4, h, h, a, SMALL, uv)
    for k in range(R(2, 5)): a = U(.5, L - .5); x, z = out(s, ground, a, .15); beam(m, (x, 0, z), (x, 4.4, z), U(.1, .2), pick([ORANGE_STEEL, METAL, BROWN]))
    if U(0, 1) < .7:                                      # vending machines
        a = U(2, L - 4); 
        for k in range(R(1, 4)): q = slab(s, ground, a + k * 1.15, 0, 1.0, 1.95, .8, .1); box(m, q, METAL, 0, "nswe"); g = slab(s, ground, a + k * 1.15, .5, .82, 1.25, .02, .9); c = R(0, 16); picture(m, s, g, SMALL, (c % 4 / 4, c // 4 / 4, c % 4 / 4 + .25, c // 4 / 4 + .25)); block(*q); lit(s, ground, 1.5, 1, 1.4, a + k, SMALL, (0, 0, 1, 1))
def pavement(m, s, b):
    """Along the edge of the street: lamps, planters, bollards. b: the block without its pavement."""
    L = length(s, b)
    for a in (L * .25, L * .75):
        x, z = out(s, b, a, 2.3); n = SIDES[s]; beam(m, (x, 0, z), (x, 6, z), .16, METAL); e = (x + n[0] * 1.6, z + n[2] * 1.6); beam(m, (x, 5.9, z), (e[0], 6.1, e[1]), .12, METAL)
        c = pick([CYAN, PINK, VIOLET]); q = (min(x, e[0]) - .1, 5.95, min(z, e[1]) - .1, max(x, e[0]) + .1, 6.05, max(z, e[1]) + .1); box(m, q, c, STEADY, "nswe", False, True); block(x - .1, 0, z - .1, x + .1, 5, z + .1); shine(e[0], 5, e[1], [(.1, .8, 1), (1, .1, .35), (.45, .15, 1)][[CYAN, PINK, VIOLET].index(c)], 26, 4.5)
        box(m, (x - .12, 1.0, z - .12, x + .12, 1.5, z + .12), c, STEADY, "nswe", False)
    for _ in range(2):
        a = U(3, L - 3); q = slab(s, b, a, 0, 2.6, .55, .9, 1.3); box(m, q, DARK, 0, "nswe"); g = (q[0] + .12, .5, q[2] + .12, q[3] - .12, U(.9, 1.3), q[5] - .12); box(m, g, LEAF, 0, "nswe", True, False, (.9, 1.1, 1)); box(m, (q[0] - .02, .4, q[2] - .02, q[3] + .02, .46, q[5] + .02), pick([CYAN, PINK]), STEADY, "nswe", False); block(q[0], 0, q[2], q[3], g[4], q[5])
    for a in np.arange(1, L, 3.4): x, z = out(s, b, a, 2.75); box(m, (x - .07, 0, z - .07, x + .07, .8, z + .07), METAL, 0, "nswe", False); box(m, (x - .08, .8, z - .08, x + .08, .9, z + .08), CYAN, STEADY)
def cables(m, a, b, sag, lamps=False):
    a, b = np.array(a, float), np.array(b, float); pts = [a + (b - a) * t - np.array([0, sag * 4 * t * (1 - t), 0]) for t in np.linspace(0, 1, 9)]
    for p, q in zip(pts, pts[1:]): beam(m, p, q, .05, BLACK)
    if lamps:
        c = pick([PINK, ORANGE, YELLOW, CYAN])
        for p in pts[1:-1]: box(m, (p[0] - .13, p[1] - .42, p[2] - .13, p[0] + .13, p[1] - .06, p[2] + .13), c, STEADY, "nswe", True, True)

parts, whole = {}, Mesh(); cx, cz = 30, -144
def tall_here(x, z): r = math.hypot((x - cx) / 130, (z - cz) / 90); return float(np.clip(U(62, 112) * (1.05 - .55 * r), 26, 112))
for j in range(3):
    for i in range(5):
        base, near = Mesh(), Mesh(); a, b, c, d = XS[i] + HALF_STREET, ZS[j] + HALF_STREET, XS[i + 1] - HALF_STREET, ZS[j + 1] - HALF_STREET; plan = [["four", "wide", "two", "three", "four"], ["two", "three", "plaza", "four", "wide"], ["three", "four", "two", "three", "two"]][j][i]; m = 18
        lots = {"four": [(a, b, a + 16.5, b + 16.5, "nw"), (c - 16.5, b, c, b + 16.5, "ne"), (a, d - 16.5, a + 16.5, d, "sw"), (c - 16.5, d - 16.5, c, d, "se")], "two": [(a, b, a + 16, d, "nws"), (c - 15, b + 1, c, d - 1, "nes")],
                "three": [(a, b, c, b + 15, "nwe"), (a, d - 17, a + 17, d, "sw"), (c - 15, d - 17, c, d, "se")], "wide": [(a + 1, b + 1, c - 1, d - 1, "nswe")], "plaza": [(a, b, a + 17, b + 17, "nwse"), (c - 13, d - 13, c, d, "senw")]}[plan]
        for x0, z0, x1, z1, st in lots: tower(base, near, whole, (x0, z0, x1, z1), tall_here((x0 + x1) / 2, (z0 + z1) / 2) * (1.12 if plan == "wide" else 1), st, "fins" if plan == "wide" and U(0, 1) < .6 else None)
        B = (a, 0, b, c, 4, d)
        for s in "nswe": pavement(near, s, B)
        for k in range(3):                                 # across the street to the east and to the south
            if i < 4: z = U(b + 3, d - 3); cables(near, (c, U(8, 13), z), (c + 16, U(8, 13), z + U(-4, 4)), U(1, 2), k == 0)
            if j < 2: x = U(a + 3, c - 3); cables(near, (x, U(8, 13), d), (x + U(-4, 4), U(8, 13), d + 16), U(1, 2), k == 0)
        parts["base%d" % len([p for p in parts if p.startswith("base")])] = base; parts["near%d" % (j * 5 + i)] = near
# the row around it: north, west, east
for name, lots in (("n", [(x, Z0 + 2, x + w, -230, "s") for x, w in ((-108, 24), (-80, 20), (-56, 26), (-26, 20), (-2, 26), (28, 22), (54, 26), (84, 20), (108, 26), (138, 26))]), ("w", [(X0 + 2, z, -108, z + w, "e") for z, w in ((-228, 24), (-200, 22), (-174, 26), (-144, 22), (-118, 26), (-88, 24))]), ("e", [(168, z, X1 - 2, z + w, "w") for z, w in ((-228, 22), (-202, 26), (-172, 22), (-146, 26), (-116, 22), (-90, 26))])):
    base, near = Mesh(), Mesh()
    for x0, z0, x1, z1, st in lots: tower(base, near, whole, (x0, z0, x1, z1), tall_here((x0 + x1) / 2, (z0 + z1) / 2) * 1.15, st)
    k = len([p for p in parts if p.startswith("base")]); parts["base%d" % k] = base; parts["near%d" % k] = near
# gate over the avenue
gate = Mesh(); G = (47, 0, -58, 65, 0, -57)
for x in (46.6, 64.2):
    q = (x, 0, -58.2, x + 1.2, 12, -57); block(*q)
    for s in "nswe": wall(gate, s, q, SLABS); wall(whole, s, q, SLABS)
    box(gate, (x - .1, 1, -58.3, x + 1.3, 1.2, -56.9), CYAN); box(gate, (x - .1, 9, -58.3, x + 1.3, 9.2, -56.9), PINK); beam(gate, (x + .6, 0, -57.6), (x + .6, 15, -57.6), .3, ORANGE_STEEL)
q = (45, 8, -56.9, 67, 13.5, -56.2); picture(gate, "s", q, *NAGAR); picture(gate, "n", (45, 8, -59, 67, 13.5, -58.3), *NAGAR); picture(whole, "s", q, *NAGAR); box(gate, q, BLACK, 0, "we", True, True); shine(56, 6, -55, (1, .2, .7), 60); shine(56, 6, -60, (1, .2, .7), 60)
parts["base0"].add(gate); parts["far"] = whole

head, data, at = [], [], 0
for name, m in parts.items():
    n, bounds, arrays = m.pack(); packed = gzip.compress(b"".join(arrays), 9, mtime=0)
    head.append({"name": name, "vertices": n, "low": bounds[0], "high": bounds[1], "at": at, "size": len(packed), "full": sum(map(len, arrays))}); data.append(packed); at += len(packed)
    print("%-7s %6d triangles" % (name, n // 2), end="   " if len(head) % 4 else "\n")
head = json.dumps(head).encode()
with open(os.path.join(OUT, "city.bin"), "wb") as f: f.write(len(head).to_bytes(4, "little") + head + b"".join(data))
(np.array(solid) + [0, 0, SHIFT] * 2).astype("<f4").tofile(os.path.join(OUT, "solid.bin"))
print("\nsolid boxes", len(solid), " bytes", at)
grey = glow.mean(2, keepdims=True); glow = np.clip(grey + (glow - grey) * 1.7, 0, None); glow = glow / (1 + 1.1 * glow.max(2, keepdims=True))     # keeps the colours where much light meets
print("light on the ground: mean", glow.mean((0, 1)).round(2), "most", glow.max().round(2))
Image.fromarray((np.clip(glow, 0, 1) ** .5 * 255).astype("u1")).save(os.path.join(OUT, "glow.png"))

# the loop for the traffic: corners with a radius of 7 m
x0, x1, z0, z1, r = -48, 108, -222, -66, 7; pts = []
for cx_, cz_, a0 in ((x1 - r, z0 + r, -90), (x1 - r, z1 - r, 0), (x0 + r, z1 - r, 90), (x0 + r, z0 + r, 180)):
    pts += [(cx_ + r * math.cos(math.radians(a0 + a)), cz_ + r * math.sin(math.radians(a0 + a))) for a in range(0, 91, 5)]
q = np.array(pts + pts[:1]); s_ = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; n = round(s_[-1] / 2); t = np.arange(n) * s_[-1] / n
np.c_[np.interp(t, s_, q[:, 0]), np.zeros(n), np.interp(t, s_, q[:, 1]) + SHIFT].astype("<f4").tofile(os.path.join(OUT, "road.bin")); print("traffic loop", round(s_[-1]), "m")
