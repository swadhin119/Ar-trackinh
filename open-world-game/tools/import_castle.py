#!/usr/bin/env python3
"""Makes the castle in the sea of a downloaded model (CREDITS.md): world/lands/castle.*, in the form that world/lands/region.gd
reads: the castle and its little town without the land around them, turned towards the beach, and a causeway to it.

Run:  python3 tools/import_castle.py FOLDER       (FOLDER holds castle.glb)
"""
import os, sys
sys.argv, folder = sys.argv[:1], sys.argv[1]
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_places import Kit, T, draw, sheet
from city_buildings import read
from import_vehicles import reduce_
from PIL import Image

AT = np.array([1430.0, 0.0, 2452.0]); SCALE = 3.2; MIDDLE = np.array([17.7, 21.2, 0.0])      # where the middle of the town is; the model's water is its sea level
SKIP = {18, 21, 59, 61, 86, 94, 99}                                                             # sea bed, trees, cliffs, water, and the black back of everything
MOST = 21000

def main():
    P, U, M, _, materials, pictures = read(os.path.join(folder, "castle.glb")); c = P.mean(1); keep = ~np.isin(M, list(SKIP)) & (c[:, 0] > 1) & (c[:, 0] < 34.5) & (c[:, 2] > -33) & (c[:, 2] < 9.5); P, U, M = P[keep], U[keep], M[keep]
    P = (P - MIDDLE) * SCALE * [-1, 1, -1] + AT; n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); area = np.linalg.norm(n, axis=1) / 2; n /= np.maximum(area[:, None] * 2, 1e-9); k = Kit((AT[0], 0, AT[2])); one = np.zeros(len(P) * 3); F = np.arange(len(P) * 3).reshape(-1, 3)
    k.layer("stone", draw(sheet((128, 122, 110), 6, 1), lambda d: [d.line(q, (92, 88, 80), 2) for y in range(8) for q in ((0, y * 32, T, y * 32), (y % 2 * 32 + 16, y * 32, y % 2 * 32 + 16, y * 32 + 32), (y % 2 * 32 + 144, y * 32, y % 2 * 32 + 144, y * 32 + 32))]))
    share = np.array([area[M == m].sum() ** .5 * (M == m).sum() ** .5 for m in range(len(materials))]); total = 0
    for m in np.unique(M):
        _, i, mode, _ = materials[m]; im = pictures[i].resize((T, T), Image.LANCZOS); a = np.asarray(im).astype(float); cut = mode != "OPAQUE" and (a[..., 3] < 128).mean() > .04; name = "p%d" % i
        if name not in k.names: k.layer(name, a[..., :3], a[..., 3] / 255 if cut else None)
        t = M == m; goal = max(int(MOST * share[m] / share.sum()), 12)
        far = P[t].mean(1)[:, 2] > AT[2] + 26; tall = 87 == m
        if t.sum() <= goal: p, uv = P[t], U[t]
        else: q, _, u, f = reduce_(P.reshape(-1, 3), np.repeat(n, 3, 0), U.reshape(-1, 2), one, F[t], goal, .004, .35 if not tall else .25); p, uv = q[f].astype(float), u[f].astype(float)
        castle = p.mean(1)[:, 2] > AT[2] + 26; small = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1) < .25
        for node, q in (("castle", castle), ("town", ~castle & ~small), ("town_small", ~castle & small)):
            if q.any(): k.node = node; k.tris(p[q], uv[q], name, cut=cut, solid=node != "town_small" and not cut); total += int(q.sum())
    print(len(P), "->", total)
    # the causeway, from the beach up to the square
    k.node = "causeway"; z0, z1 = 2362., AT[2] - 8.0 * SCALE; y0, y1 = 1.9, (21.75 - MIDDLE[1]) * SCALE; x, w = AT[0], 4.2
    for i in range(8):
        a, b = z0 + (z1 - z0) * i / 8, z0 + (z1 - z0) * (i + 1) / 8; h = lambda z: y0 + (y1 - y0) * (z - z0) / (z1 - z0)
        k.quad((x - w, h(b), b), (x + w, h(b), b), (x + w, h(a), a), (x - w, h(a), a), "stone")
        for s in (-1, 1):
            q = [(x + s * w, -5, b), (x + s * w, -5, a), (x + s * w, h(a) + .8, a), (x + s * w, h(b) + .8, b)]; k.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stone"); q = [(x + s * (w - .5), h(a), a), (x + s * (w - .5), h(b), b), (x + s * (w - .5), h(b) + .8, b), (x + s * (w - .5), h(a) + .8, a)]; k.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stone", solid=False)
            q = [(x + s * w, h(a) + .8, a), (x + s * w, h(b) + .8, b), (x + s * (w - .5), h(b) + .8, b), (x + s * (w - .5), h(a) + .8, a)]; k.quad(*(q if s < 0 else q[::-1]), "stone", solid=False)
    k.save("castle", 5.0); print(len(k.layers), "pictures")

main()
