#!/usr/bin/env python3
"""Mends three places of world/lands. Run once after build_lands.py and import_lands.py:

  - a gate where the road out of Madrid meets a wall of houses (Lands._add_gate() builds its frame)
  - a rock that was left in the air when the road below it was dug
  - ground that rises to the ends of the big bridge in the desert, and the road with it
"""
import json, os, struct
import numpy as np
from scipy.ndimage import map_coordinates
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "lands") + "/"
MADRID, NEVADA = np.array([1180.0, 13.0, -480.0]), np.array([2750.0, 24.0, -520.0])
KIND = {5121: ("u1", 1), 5125: ("<u4", 4), 5126: ("<f4", 4)}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
DECK = 52.3


def edit(name, origin, change):
    """change(node name, corners in the world, all values per corner, faces) returns the last two anew, or None."""
    d = open(OUT + name + ".glb", "rb").read(); n = struct.unpack("<I", d[12:16])[0]; j = json.loads(d[20:20 + n]); b = d[28 + n:]
    data = []
    for a in j["accessors"]:
        v = j["bufferViews"][a["bufferView"]]; t = np.dtype(KIND[a["componentType"]][0]); data.append(np.frombuffer(b, t, a["count"] * WIDE[a["type"]], v["byteOffset"]).reshape(a["count"], -1))
    for node in j["nodes"]:
        for p in j["meshes"][node["mesh"]]["primitives"]:
            keys = list(p["attributes"].values()); all_ = np.hstack([data[k].astype(float) for k in keys]); P = data[p["attributes"]["POSITION"]] + np.array(node["translation"]) + origin
            new = change(node["name"], P, all_, data[p["indices"]].reshape(-1, 3).astype(int))
            if new is None: continue
            all_, F = new; at = 0
            for k in keys:
                w = data[k].shape[1]; data[k] = all_[:, at:at + w].round().astype("u1") if data[k].dtype == np.uint8 else all_[:, at:at + w].astype("<f4"); at += w
            data[p["indices"]] = F.reshape(-1, 1).astype("<u4")
    blob = b""
    for a, x in zip(j["accessors"], data):
        blob += b"\0" * (-len(blob) % 4); v = j["bufferViews"][a["bufferView"]]; v["byteOffset"] = len(blob); v["byteLength"] = x.nbytes; a["count"] = len(x); blob += x.tobytes()
        if "min" in a: a["min"], a["max"] = x.min(0).tolist(), x.max(0).tolist()
    blob += b"\0" * (-len(blob) % 4); j["buffers"][0]["byteLength"] = len(blob); js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    open(OUT + name + ".glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def part(poly, value):
    """The part of a polygon (values per corner) where value(corner) is above 0."""
    out = []
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]; u, v = value(a), value(b)
        if u >= 0: out.append(a)
        if (u >= 0) != (v >= 0): out.append(a + (b - a) * u / (u - v))
    return out


# ------------------------------------------------------------------ the gate
WALL_A, WALL_B = np.array([936.7, -343.4]), np.array([971.4, -367.4])
heights = np.fromfile(OUT + "heights.bin", "<f4").reshape(513, 769)
ground = lambda x, z: map_coordinates(heights, [(np.atleast_1d(z) + 1024) / 4, (np.atleast_1d(x) - 512) / 4], order=1, mode="nearest")
dist = np.frombuffer(open(OUT + "road_distance.bin", "rb").read(), "<f2").reshape(1024, 1536, 2)[..., 0].astype(float)
to_road = lambda x, z: np.abs(map_coordinates(dist, [(np.atleast_1d(z) + 1024) / 2 - .5, (np.atleast_1d(x) - 512) / 2 - .5], order=1, mode="nearest"))
along = (WALL_B - WALL_A) / np.linalg.norm(WALL_B - WALL_A); steps = np.arange(0, np.linalg.norm(WALL_B - WALL_A), .1); line = WALL_A + steps[:, None] * along
near = to_road(line[:, 0], line[:, 1]); mouth = line[near < near.min() + .3].mean(0); floor = float(ground(*mouth)[0])
HALF, TOP = 8.6, floor + 8.2
side = lambda c: (c[:, [0, 2]] - mouth) @ along; off = lambda c: (c[:, [0, 2]] - mouth) @ np.array([-along[1], along[0]])


def cut(P, all_, F):
    big = np.hstack([P, all_]); keep, extra = [], []
    s, o = side(P)[F], off(P)[F]; y = P[:, 1][F]; hit = (np.abs(o) < 3).all(1) & (s.min(1) < HALF) & (s.max(1) > -HALF) & (y.min(1) < TOP)
    where = lambda c: (np.array([c[0], c[2]]) - mouth) @ along
    for f in F[hit]:
        poly = list(big[f]); middle = part(part(poly, lambda c: where(c) + HALF), lambda c: HALF - where(c))
        for piece in (part(poly, lambda c: -HALF - where(c)), part(poly, lambda c: where(c) - HALF), part(middle, lambda c: c[1] - TOP)):
            extra += [(piece[0], piece[i], piece[i + 1]) for i in range(1, len(piece) - 1)]
    if not hit.any(): return None
    more = np.array(extra).reshape(-1, big.shape[1]); print("gate at", mouth.round(2), "floor", round(floor, 2), "cut", hit.sum())
    return np.vstack([all_, more[:, 3:]]), np.vstack([F[~hit], np.arange(len(more)).reshape(-1, 3) + len(P)])


edit("madrid", MADRID, lambda name, P, all_, F: cut(P, all_, F) if name in ("west", "middle") else None)
solid = np.fromfile(OUT + "madrid_solid.bin", "<f4").reshape(-1, 3).astype(float); new = cut(solid + MADRID, solid, np.arange(len(solid)).reshape(-1, 3))
if new: new[0][new[1].ravel()].astype("<f4").tofile(OUT + "madrid_solid.bin")


# ------------------------------------------------------------------ the rock
def fallen(P, F, all_=None):
    u, inv = np.unique(P.round(1), axis=0, return_inverse=True); inv = inv.ravel(); E = inv[F]
    _, label = connected_components(coo_matrix((np.ones(len(E) * 2), (np.r_[E[:, 0], E[:, 1]], np.r_[E[:, 1], E[:, 2]])), shape=(len(u),) * 2), directed=False); of = label[E[:, 0]]; bad = np.zeros(len(F), bool)
    for k in np.unique(of):
        q = P[F[of == k]].reshape(-1, 3)
        if np.abs(q.mean(0)[[0, 2]] - (2088, -336)).max() < 14 and (q[:, 1] - ground(q[:, 0], q[:, 2])).min() > 1.5: bad |= of == k; print("rock", q.min(0).round(1), q.max(0).round(1), (of == k).sum())
    return bad


edit("nevada", NEVADA, lambda name, P, all_, F: (all_, F[~fallen(P, F)]) if name == "props_13" else None)
solid = np.fromfile(OUT + "nevada_solid.bin", "<f4").reshape(-1, 3, 3); m = (np.abs((solid + NEVADA).mean(1)[:, [0, 2]] - (2088, -336)) < 20).all(1); k = np.flatnonzero(m); print("solid there", m.sum())
if m.any(): bad = fallen((solid[k] + NEVADA).reshape(-1, 3).astype(float), np.arange(len(k) * 3).reshape(-1, 3)); np.delete(solid, k[bad], 0).tofile(OUT + "nevada_solid.bin")

# ------------------------------------------------------------------ the ends of the bridge
road = np.fromfile(OUT + "nevada_road.bin", "<f4").reshape(-1, 3).astype(float)
gz, gx = np.mgrid[0:513, 0:769]; X, Z = 512 + gx * 4.0, -1024 + gz * 4.0
for first, way, left, right in ((53, -1, 10.6, 19.4), (279, 1, 19.6, 10.4)):   # last point of the road on the slab, which way it leads off, metres of slab to the left and right of it
    index = np.arange(-24, 75); points = road[(first + way * index) % len(road)]; s = index * 2.0
    top = np.where(s < 0, DECK, np.maximum(points[:, 1], DECK - .1 - np.maximum(s - 8, 0) * .15)); end = np.argmax((s > 8) & (top <= points[:, 1] + .01)) or len(s)
    d = np.gradient(points[:, [0, 2]], axis=0) * way; d /= np.linalg.norm(d, axis=1)[:, None]; r = np.stack([-d[:, 1], d[:, 0]], 1)      # to the right along the road's own direction
    near, k = cKDTree(points[:, [0, 2]]).query(np.stack([X, Z], -1)); q = np.stack([X, Z], -1) - points[k][..., [0, 2]]; lateral = (q * r[k]).sum(-1); s_ = s[k] + (q * d[k]).sum(-1) * way
    wide = np.clip(1 - s_ / 34, 0, 1); room = np.where(lateral < 0, 7.5 + (left - 7.5) * wide, 7.5 + (right - 7.5) * wide)
    rise = np.interp(s_, s, top) - .02 - np.maximum(np.abs(lateral) - room, 0) * .5; rise = np.where(s_ < 0, DECK - .4 - np.maximum(-s_ - 4.5, 0) * .8 - np.maximum(np.abs(lateral) - room, 0) * .5, rise)
    heights = np.where((k > 0) & (k < min(end, len(s) - 1)) & (near < 60) & (rise > heights), rise, heights).astype("<f4")
    for a in range(24 - 14, len(s)): road[(first + way * index[a]) % len(road), 1] = max(top[a], road[(first + way * index[a]) % len(road), 1])
    print("bridge end", points[24].round(1), "rises over", s[min(end, len(s) - 1)], "m")
heights.tofile(OUT + "heights.bin"); road.astype("<f4").tofile(OUT + "nevada_road.bin")
