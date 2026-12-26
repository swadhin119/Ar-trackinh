"""world/lands/sagar_road.bin: x, y, z per point, 2 m apart, of the closed way that the traffic takes through the inner
streets of Sagar City. Run after tools/build_south.py: python3 tools/build_sagar_road.py"""
import os
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "lands")
X0, X1, Z0, Z1, LEVEL = np.fromfile(os.path.join(OUT, "south.bin"), "<f4")[:5].astype(float)
PITCH, ROUND = 65.0, 9.0
# Crossings, counted in blocks. The street by the sea belongs to the coast road.
turns = np.array([(0, 0), (8, 0), (8, 4), (6, 4), (6, 1), (4, 1), (4, 4), (2, 4), (2, 1), (0, 1)]) * PITCH + (X0, Z0)
points = []
for before, here, after in zip(np.roll(turns, 1, 0), turns, np.roll(turns, -1, 0)):
    a, b = (before - here) / np.hypot(*(before - here)), (after - here) / np.hypot(*(after - here))
    t = np.linspace(0, 1, 12)[:, None]; points.append((1 - t) ** 2 * (here + a * ROUND) + 2 * t * (1 - t) * here + t ** 2 * (here + b * ROUND))
line = np.vstack(points); line = np.vstack([line, line[:1]]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]; n = round(s[-1] / 2); t = np.arange(n) * s[-1] / n
np.c_[np.interp(t, s, line[:, 0]), np.full(n, LEVEL), np.interp(t, s, line[:, 1])].astype("<f4").tofile(os.path.join(OUT, "sagar_road.bin")); print(n, "points", round(s[-1]), "m")
