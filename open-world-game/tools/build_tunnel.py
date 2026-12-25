"""Cuts the tunnel out of the mountains, for tools/build_world.py (its western half) and tools/build_lands.py."""
import numpy as np
from scipy.ndimage import binary_dilation
from scipy.spatial import cKDTree
WIDTH, COVER = 10.5, 9.0       # metres from its middle to the cut; how high its roof reaches above the floor

def cut(H, X, Z, step, line, floor, mine):
    """Returns the ground with the tunnel cut out, the hill above it as triangles (x, y, z each), and the ground without the cut."""
    t = np.linspace(0, len(line) - 1, 2000); q = np.c_[np.interp(t, np.arange(len(line)), line[:, 0]), np.interp(t, np.arange(len(line)), line[:, 1])]
    d, i = cKDTree(q).query(np.c_[X.ravel(), Z.ravel()], distance_upper_bound=60); d, i = d.reshape(H.shape), np.minimum(i, 1999).reshape(H.shape); inside = (i > 0) & (i < 1999)
    top = np.where(inside & (d < 40), np.maximum(H, floor + COVER + 1.5 - .5 * np.clip(d - 14, 0, None)), H)         # it is covered all the way
    hole = inside & (d < WIDTH + step * .5); low = np.where(hole, floor - .35, top)
    w = np.clip((17 - d) / 8, 0, 1) * ~inside * (d < 17); low = low * (1 - w) + floor * w                       # level before the gates
    any_ = lambda q: q[:-1, :-1] | q[1:, 1:] | q[1:, :-1] | q[:-1, 1:]
    tris = []; out = any_(~inside); cells = any_(binary_dilation(hole, iterations=5)) & ~out                      # wider than the hole, because the ground is coarse far away
    for a, b in zip(*np.nonzero(cells)):
        if not mine(X[a, b] + step / 2, 0): continue
        at = lambda r, c: (X[r, c], top[r, c] + .02 + .1 * (not hole[r, c]), Z[r, c])
        p = [at(a, b), at(a, b + 1), at(a + 1, b), at(a + 1, b + 1)]; tris += [p[0], p[1], p[2], p[1], p[3], p[2]]
        for da, db, i, j in ((-1, 0, 0, 1), (1, 0, 3, 2), (0, -1, 2, 0), (0, 1, 1, 3)):                           # where the hill ends above the gates: a wall
            if 0 <= a + da < cells.shape[0] and 0 <= b + db < cells.shape[1] and out[a + da, b + db]:
                u, v = p[i], p[j]; u0, v0 = (u[0], floor + 7.7, u[2]), (v[0], floor + 7.7, v[2]); tris += [u, u0, v, v, u0, v0]
    return low, np.array(tris).reshape(-1, 3), np.where(inside, top, low)
