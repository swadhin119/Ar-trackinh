"""Takes the jeep, the rocket launcher and the tank out of the downloaded military base (CREDITS.md), so that one can drive them:
vehicles/army/*.glb with the body, one node per wheel and, for the tank, its turret; and vehicles/army/places.bin, where they stand
(kind, x, z, turn per vehicle, from the middle of the base).

Run:  python3 tools/import_army.py base.glb       then import with Godot and run  godot --headless --path . -s tools/bake_army.gd
"""
import os, re, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image
from import_vehicles import load, material, islands, boxes, shade, write_glb, look, IMPORT
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "vehicles", "army")
KINDS = {"jeep": "^Gypsy", "launcher": "^Missile_Launcher_Track", "tank": "^Tanker_Tanker"}

def upright(name, P, F):
    """Which way it looks (angle around y of its front, 0: +z), and the middle of its floor."""
    label = islands(P, F); lo, hi = boxes(P, F, label); n = np.bincount(label); mid = (lo + hi) / 2
    if name == "tank":
        tracks = np.flatnonzero((lo[:, 1] < .1) & (n > 40)); q = P[np.unique(F[np.isin(label, tracks)])][:, [0, 2]]; barrel = mid[np.flatnonzero(lo[:, 1] > 2.2)[0]]; way = None
    else:
        tracks = np.flatnonzero((n == 56) & (lo[:, 1] < P[:, 1].min() + .3)); q = np.vstack([mid[t][[0, 2]] for t in tracks]); way = None
    c = (q.min(0) + q.max(0)) / 2
    if name != "tank":
        c = q.mean(0); e = np.linalg.eigh(np.cov((q - c).T))[1][:, 1]
        back = mid[(n == 56) & (lo[:, 1] > P[:, 1].min() + .5)][0] if name == "jeep" else mid[np.argmax(n * (lo[:, 1] > P[:, 1].min() + 1.5) * (hi[:, 1] > P[:, 1].max() - .1))]; way = e * -np.sign(e @ (back[[0, 2]] - c))
    else:
        best = None                                                  # the turn at which the tracks are narrowest
        for a in np.radians(np.arange(-20, 20, .25)):
            r = q @ np.array([[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]]); w = np.ptp(r[:, 0])
            if best is None or w < best[0]: best = (w, a, r)
        a = best[1]; r = best[2]; c = np.array([(r[:, 0].min() + r[:, 0].max()) / 2, (r[:, 1].min() + r[:, 1].max()) / 2]) @ np.array([[np.cos(a), np.sin(a)], [-np.sin(a), np.cos(a)]]); way = np.array([0., 1.]) @ np.array([[np.cos(a), np.sin(a)], [-np.sin(a), np.cos(a)]]); way = way * np.sign(way @ (barrel[[0, 2]] - c))
    return np.arctan2(way[0], way[1]), np.array([c[0], P[F].reshape(-1, 3)[:, 1].min(), c[1]])

def main(path):
    os.makedirs(OUT, exist_ok=True); j, parts, image = load(path); places, done = [], set()
    for where, m, P, N, U, F in parts:
        label_ = where.split("/")[-1]; name = next((k for k, v in KINDS.items() if re.search(v, label_)), None)
        if name is None: continue
        turn, floor = upright(name, P, F); places.append((list(KINDS).index(name), -floor[2], floor[0], turn - np.pi / 2)); print(label_, name, "turn %.0f" % np.degrees(turn), floor.round(2))
        if name in done or name == "jeep" and "__1__" not in label_: continue
        done.add(name); c, s = np.cos(-turn), np.sin(-turn); R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]); p = (P - floor) @ R.T; n = N @ R.T
        label = islands(P, F); lo, hi = boxes(p, F, label); count = np.bincount(label); ao = .4 + .6 * np.clip(shade(p, None, np.vstack([F]), p, n, 1.6) * 1.35, 0, 1); nodes = []
        def add(node, t, at):
            f = F[t]; used, f = np.unique(f, return_inverse=True); nodes.append((node, at, [(p[used] - at, n[used], U[used], ao[used], f.reshape(-1, 3), 0)]))
        wheels = [i for i in range(len(lo)) if count[i] == 56 and lo[i, 1] < .3] if name != "tank" else []
        own = np.isin(label, wheels)
        if name == "tank":
            # The gun is a piece of its own, the turret is a part of the hull's piece: whatever is above the deck in the middle.
            q = p[F]; top = (q[..., 1].min(1) > 2.14) & (q[..., 1].max(1) > 2.275) & (abs(q[..., 0]).max(1) < 1.22) & (q[..., 2].max(1) < 2.06) & (q[..., 2].min(1) > -2.45)
            gun = (lo[label][:, 1] > 2.2) | top; at = np.array([0., 2.18, 0.]); add("body", ~gun, np.zeros(3)); add("turret", gun, at); print("gun reaches", p[F[gun]][..., 2].max().round(2), top.sum())
            # The deck had a hole where the turret stood.
            node = nodes[0][2]; P_, N_, U_, A_, F_, m_ = node[0]; i = np.argmin(np.linalg.norm(P_ - [1.63, 2.15, 2.03], axis=1)); k = len(P_); x, z0, z1 = 1.64, -.1, 2.03
            node[0] = (np.r_[P_, [[-x, 2.2, z0], [x, 2.2, z0], [x, 2.15, z1], [-x, 2.15, z1]]], np.r_[N_, np.tile([[0., 1., 0.]], (4, 1))], np.r_[U_, U_[[i] * 4] + [[0, 0], [.03, 0], [.03, .03], [0, .03]]], np.r_[A_, np.full(4, .6)], np.r_[F_, [[k, k + 2, k + 1], [k, k + 3, k + 2]]], m_)
        else:
            add("body", ~own, np.zeros(3))
            for k, i in enumerate(sorted(wheels, key=lambda i: (-round((lo[i, 2] + hi[i, 2]) / 2, 1), lo[i, 0]))): add("wheel_%d" % k, label == i, (lo[i] + hi[i]) / 2)
        base = os.path.join(OUT, name + "_color.png"); im = image(material(j, m)["tex"]).convert("RGB"); im.resize((512, 512), Image.LANCZOS).save(base, optimize=True); open(base + ".import", "w").write(IMPORT)
        d = look("paint"); d["pbrMetallicRoughness"].pop("metallicRoughnessTexture"); d["pbrMetallicRoughness"].update(metallicFactor=0., roughnessFactor=.8)
        write_glb(os.path.join(OUT, name + ".glb"), nodes, [d], pictures=[name + "_color.png"]); print(name, [x[0] for x in nodes], p.min(0).round(2), p.max(0).round(2))
    for k, p in enumerate(places):
        if p[2] > 36 and np.cos(p[3]) > .9: places[k] = (*p[:3], p[3] + np.pi)   # with its nose at the wall it could only leave backwards
    np.array(places, "<f4").tofile(os.path.join(OUT, "places.bin"))

if __name__ == "__main__": main(sys.argv[1])
