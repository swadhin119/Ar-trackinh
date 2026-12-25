"""Builds the plants of the jungle (OBJ, a full and a light model each) and the picture of their fronds.

Run:  python3 tools/build_jungle.py
      godot --path . --import
      godot --path . --rendering-method forward_plus -s tools/bake_trees.gd -- jungle    (needs a display)
"""
import os, re
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_props.py")).read()
exec(src.replace("__file__", "'%s'" % os.path.abspath(__file__)).rsplit("\nbroadleaf(); pine();", 1)[0])      # Obj, leaf cards and so on, without building anything

def giant(light):
    """A tall jungle tree: buttress roots, a bare trunk, an umbrella of leaves, creepers."""
    random.seed(8); np.random.seed(8); o = Obj(); trunk = [V(0, -.4, 0), V(.05, 1.6, 0), V(.25, 5, .1), V(.1, 9, .3), V(.35, 12.4, .2)]
    o.tube("bark", trunk, [.75, .42, .34, .27, .16], 5 if light else 9)
    for k in range(3 if light else 5):
        a = k * 2 * math.pi / (3 if light else 5); d = V(math.cos(a), 0, math.sin(a)); o.tube("bark", [d * 1.7 + V(0, -.3, 0), d * .7 + V(0, .7, 0), d * .2 + V(0, 2.6, 0)], [.1, .16, .06], 3)
    tips = []
    for b in range(7 if light else 10):
        a = b * 2.4; base = trunk[3] + (trunk[4] - trunk[3]) * (b / 10); L = random.uniform(3.2, 5.2); d = V(math.cos(a), .45, math.sin(a)); end = base + unit(d) * L
        o.tube("bark", [base, base + unit(d) * L * .5 + V(0, .3, 0), end], [.13, .08, .03], 3, sway=(0, .3)); tips += [end, base + unit(d) * L * .62 + V(0, .6, 0)] + ([] if light else [end + V(*rng.normal(0, .8, 3))])
    tips.append(trunk[-1] + V(0, .8, 0)); C = np.mean(tips, 0) - V(0, 1.6, 0); R = 6.2
    for t in tips:
        for q in range(4 if light else 8):
            p = t + rng.normal(0, 1, 3) * V(.95, .42, .95); out = unit(p - C); s = random.uniform(.75, 1.05) * (1.5 if light else 1); n = unit(V(out[0] * .5, 1, out[2] * .5) + rng.normal(0, .38, 3)); x = unit(np.cross(n, rng.normal(0, 1, 3))); y = np.cross(n, x); ids = []
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                w = p + s * (u * x + v * y); ids.append(o.add(w, (u * .5 + .5, v * .5 + .5), unit(w - C) + V(0, .35, 0), (np.clip(.3 + .55 * np.linalg.norm((w - C) / V(1, .55, 1)) / R + .25 * out[1], .22, 1), .6, random.random())))
            o.face("leaves", *ids)
    for k in range(4 if light else 9):                       # creepers
        a = random.uniform(0, 6.28); r = random.uniform(1.5, 4); x, z = math.cos(a) * r, math.sin(a) * r; top = 11 - r * .25; low = random.uniform(3, 7); w = V(-math.sin(a), 0, math.cos(a)) * .32
        ids = [o.add(p, uv, V(x, 0, z), (.5, .8, .3)) for p, uv in ((V(x, low, z) - w, (0, 0)), (V(x, low, z) + w, (1, 0)), (V(x, top, z) + w, (1, 1)), (V(x, top, z) - w, (0, 1)))]; o.face("fronds", *ids)
    o.save(os.path.join(ROOT, "plants", "jungle%s.obj" % ("_light" if light else "")))

def frond(o, base, a, up, L, wide, n, fold, shade=1.0):
    d = V(math.cos(a), 0, math.sin(a)); side = V(-d[2], 0, d[0]); rows = []; p = base.copy(); tilt = up
    for k in range(n + 1):
        t = k / n; w = wide * (.55 + .9 * t - 1.25 * t * t + .12); drop = V(0, -fold * w, 0)
        rows.append([o.add(p + side * s * w + drop * abs(s), (s * .5 + .5, t), unit(V(d[0] * -tilt * .4, 1, d[2] * -tilt * .4) + side * s * .5), (shade * (.45 + .55 * t), .25 + .7 * t, random.random())) for s in (-1, 0, 1)])
        p = p + (d * math.cos(tilt) + V(0, math.sin(tilt), 0)) * L / n; tilt -= (1.9 if up > .3 else 1.4) / n
    for A, B in zip(rows, rows[1:]):
        for s in (0, 1): o.face("fronds", A[s], A[s + 1], B[s + 1], B[s])

def palm(light):
    random.seed(3); o = Obj(); pts = [V(.9 * (k / 6) ** 1.8, -.3 + 7.6 * k / 6, .15 * math.sin(k)) for k in range(7)]
    o.tube("bark", pts[::2] if light else pts, [.24, .17, .15, .13] if light else [.26, .19, .17, .16, .15, .14, .15], 5 if light else 7)
    for k in range(11 if light else 18): frond(o, pts[-1] + V(0, .05, 0), k * 2.4 + random.uniform(-.2, .2), random.uniform(.05, 1.15), random.uniform(3.0, 3.8), .62 if light else .55, 3 if light else 5, .5, random.uniform(.75, 1))
    o.save(os.path.join(ROOT, "plants", "palm%s.obj" % ("_light" if light else "")))

def fern(light):
    random.seed(6); o = Obj()
    for k in range(7 if light else 14): frond(o, V(random.uniform(-.1, .1), 0, random.uniform(-.1, .1)), k * 2.4 + random.uniform(-.3, .3), random.uniform(.6, 1.25), random.uniform(1.1, 1.75), .38 if light else .3, 2 if light else 3, .3, random.uniform(.7, 1))
    o.save(os.path.join(ROOT, "plants", "fern%s.obj" % ("_light" if light else "")))

def frond_card():
    im = Image.new("RGBA", (2048, 2048)); d = ImageDraw.Draw(im)
    for k in range(46):
        y = 2030 - k * 43; u = k / 46; L = 980 * (1 - .55 * u ** 3)
        for s in (-1, 1):
            b = random.uniform(.72, 1.1); a = -math.pi / 2 + s * (1.15 - .75 * u + random.uniform(-.06, .06)); leaf(d, 1024, y, a, L * random.uniform(.86, 1), 52, tuple(int(c * b) for c in (86, 122, 40)))
    d.line([(1024, 2048), (1024, 60)], fill=(124, 126, 62, 255), width=22); finish(im, "frond.png")
for each in (giant, palm, fern): each(False); each(True)
frond_card()
