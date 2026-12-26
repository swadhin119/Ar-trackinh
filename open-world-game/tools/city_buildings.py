"""Takes downloaded models of whole cities (CREDITS.md) apart into single buildings that build_south_places.py and
build_madrid.py then set up along our own streets.

    houses, pictures = buildings("city_pack.glb")
    houses[i] = {P: corners (n, 3, 3), upright, its floor at y = 0 and its middle at x = z = 0; T: their places in the pictures;
                 I: which picture; size: width, height, depth}; the largest first
"""
import io, json, struct
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, label as label_
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull

KIND = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(path):
    """Corners in the world (n, 3, 3), places in the picture (n, 3, 2), material, mesh node; materials: (colour, picture, alpha mode, name)."""
    d = open(path, "rb").read(); n, = struct.unpack("<I", d[12:16]); j = json.loads(d[20:20 + n]); b = d[28 + n:]
    def values(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; at = v.get("byteOffset", 0) + a.get("byteOffset", 0); c = WIDE[a["type"]]; t = np.dtype(KIND[a["componentType"]]); step = v.get("byteStride", 0) or c * t.itemsize
        r = np.ndarray((a["count"], c), t, b, at, (step, t.itemsize)); return r.astype(float) if t.kind == "f" else r.astype(np.int64)
    pictures = {}
    def picture(i):
        k = j["textures"][i]["source"]
        if k not in pictures: v = j["bufferViews"][j["images"][k]["bufferView"]]; at = v.get("byteOffset", 0); pictures[k] = Image.open(io.BytesIO(b[at:at + v["byteLength"]])).convert("RGBA")
        return k
    materials = []
    for m in j["materials"]:
        q = m.get("pbrMetallicRoughness", {}); s = m.get("extensions", {}).get("KHR_materials_pbrSpecularGlossiness", {}); t = s.get("diffuseTexture", q.get("baseColorTexture"))
        materials.append((np.array(s.get("diffuseFactor", q.get("baseColorFactor", [1, 1, 1, 1])), float), picture(t["index"]) if t else None, m.get("alphaMode", "OPAQUE"), m.get("name", "")))
    def matrix(n):
        if "matrix" in n: return np.array(n["matrix"], float).reshape(4, 4).T
        x, y, z, w = n.get("rotation", [0, 0, 0, 1]); M = np.eye(4); M[:3, 3] = n.get("translation", [0, 0, 0])
        M[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(n.get("scale", [1, 1, 1])); return M
    out = []
    def walk(i, above):
        n = j["nodes"][i]; M = above @ matrix(n)
        for q in j["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            if q.get("mode", 4) != 4: continue  # lines
            p = values(q["attributes"]["POSITION"]) @ M[:3, :3].T + M[:3, 3]; f = (values(q["indices"]) if "indices" in q else np.arange(len(p))).reshape(-1, 3); uv = values(q["attributes"]["TEXCOORD_0"]) if "TEXCOORD_0" in q["attributes"] else np.zeros((len(p), 2))
            if np.linalg.det(M[:3, :3]) < 0: f = f[:, ::-1]
            out.append((p[f], uv[f], np.full(len(f), q.get("material", 0)), np.full(len(f), i)))
        for c in n.get("children", []): walk(c, M)
    for r in j["scenes"][j.get("scene", 0)]["nodes"]: walk(r, np.eye(4))
    return [np.concatenate(x) for x in zip(*out)] + [materials, pictures]


def joined(pairs, count):
    pairs = np.array(pairs, int).reshape(-1, 2); return connected_components(coo_matrix((np.ones(len(pairs)), (pairs[:, 0], pairs[:, 1])), (count, count)), False)[1]


def turned(p):
    """Angle of the smallest rectangle around some places in plan."""
    h = p[ConvexHull(p).vertices]; e = np.roll(h, -1, 0) - h; best = (np.inf, 0.)
    for a in np.arctan2(e[:, 1], e[:, 0]):
        c, s = np.cos(-a), np.sin(-a); area = np.prod(np.ptp(h @ np.array([[c, s], [-s, c]]), axis=0))
        if area < best[0] - 1e-3: best = (area, a)
    return best[1]


def buildings(path, scale=.01, low=1.2):
    P, T, M, _, materials, pictures = read(path); P = P * scale; has = np.array([m[1] is not None for m in materials])[M]; P, T, M = P[has], T[has], M[has]
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); area = np.linalg.norm(n, axis=1) / 2; up = np.abs(n[:, 1]) / np.maximum(area * 2, 1e-9); a, b = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
    # without the ground, and without a grey copy of everything that has no picture
    keep = (area > 1e-3) & (np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) > 1e-9) & ~((up > .9) & (P[..., 1].max(1) < low)); P, T, M = P[keep], T[keep], M[keep]
    _, i = np.unique(np.round(P.reshape(-1, 3) / .05).astype(int), axis=0, return_inverse=True); i = i.reshape(-1, 3); label = joined(np.r_[i[:, :2], i[:, 1:]], i.max() + 1)[i[:, 0]]
    parts = np.unique(label); box = np.array([np.r_[P[label == k].reshape(-1, 3).min(0), P[label == k].reshape(-1, 3).max(0)] for k in parts]); plan = np.maximum(box[:, 3] - box[:, 0], .1) * np.maximum(box[:, 5] - box[:, 2], .1); pairs = []
    for a in range(len(parts)):                       # what stands on or in another part belongs to it
        for b in range(a):
            w = min(box[a, 3], box[b, 3]) - max(box[a, 0], box[b, 0]); d = min(box[a, 5], box[b, 5]) - max(box[a, 2], box[b, 2]); s = a if plan[a] < plan[b] else b
            if w > 0 and d > 0 and (w * d > .85 * plan[s] or box[s, 1] > 2.5 and w * d > .5 * plan[s] or min(box[a, 1], box[b, 1]) > 2.5 and w * d > .3 * plan[s]): pairs.append((a, b))
    label = joined(pairs, len(parts))[np.searchsorted(parts, label)]; out = []
    for k in np.unique(label):
        t = label == k; p = P[t]; q = p.reshape(-1, 3); high = q[:, 1].max()
        if high < 3 or t.sum() < 6 or np.ptp(q[:, 0]) < 3 or np.ptp(q[:, 2]) < 3: continue
        a = turned(q[:, [0, 2]]); c, s = np.cos(-a), np.sin(-a); f = p[..., [0, 2]] @ np.array([[c, s], [-s, c]]); lo, hi = f.min((0, 1)), f.max((0, 1)); f = f - (lo + hi) / 2; uv = T[t]
        out.append(dict(P=np.dstack([f[..., 0], p[..., 1], f[..., 1]]), T=uv - np.round(uv.mean(1, keepdims=True)), I=np.array([materials[m][1] for m in M[t]]), size=(hi[0] - lo[0], high, hi[1] - lo[1])))
    return sorted(out, key=lambda b: -np.prod(b["size"])), pictures


def windows(picture, seed=0, lit=.42, single=False):
    """Alpha for the picture of a front: 1 is wall, .7 a dark window, .3 one that is lit at night.
    single: only what is as small as a window is one, no bands of glass."""
    a = np.asarray(picture.convert("RGB")).astype(float); light = a @ [.3, .6, .1]; S = len(a); s = S / 512; around = gaussian_filter(light, 20 * s, mode="wrap"); blue = a[..., 2] - a[..., 0]
    glass = np.clip((around - light) / np.maximum(around, 30) * 5, 0, 1) + np.clip((blue - 6) / 30, 0, 1) * .7; red = a[..., 0] - a[..., 2]; wall = np.percentile(red, 75)
    if wall > 45: glass = np.clip((wall * .5 - red) / 20, 0, 1) * (light > 25) * (light < 150)      # brick: glass is what is not red
    glass = gaussian_filter(np.clip(glass, 0, 1), .7 * s); glass[light > 235] = 0
    r = np.random.default_rng(seed); wide = max(int(14 * s), 3); high = max(int(12 * s), 3); y, x = np.mgrid[:S, :S]; cell = y // high * 1000 + (x + r.integers(0, wide, S // high + 1)[y // high]) // wide      # long bands of glass are many rooms
    part, n = label_((glass > .45).astype(int)); chance = r.random(n + 1); size = np.bincount(part.ravel(), minlength=n + 1)
    if single: glass = np.where((size[part] > 2200 * s * s) & (part > 0), 0, glass)
    one = size[part] < 700 * s * s; rooms = r.random(cell.max() + 1)
    on = (glass > .45) & (np.where(one, chance[part], rooms[cell]) < lit); return 1 - glass * np.where(gaussian_filter(on.astype(float), .5 * s) > .4, .68, .3)


def outline(P, height, least=2.0):
    """The walls of a building at some height above the ground: [(from, to)] in plan, seen from outside from left to right."""
    lines = {}; y = P[..., 1] - height
    for t, s in zip(P, y):
        if (s > 0).all() or (s <= 0).all(): continue
        q = [t[i] + (t[(i + 1) % 3] - t[i]) * s[i] / (s[i] - s[(i + 1) % 3]) for i in range(3) if (s[i] > 0) != (s[(i + 1) % 3] > 0)]; a, b = q[0][[0, 2]], q[1][[0, 2]]; n = np.cross(t[1] - t[0], t[2] - t[0])[[0, 2]]; size = np.linalg.norm(n)
        if size < 1e-6: continue
        n /= size; along = np.array([n[1], -n[0]]); lines.setdefault((*np.round(n, 1) + 0., round(float(a @ n) / .3)), []).append((*sorted((a @ along, b @ along)), a @ n, *n))
    out = []
    for got in lines.values():
        got.sort(); runs = [list(got[0])]
        for g in got[1:]:
            if g[0] < runs[-1][1] + .3: runs[-1][1] = max(runs[-1][1], g[1])
            else: runs.append(list(g))
        for u, v, o, nx, nz in runs:
            if v - u >= least: n = np.array([nx, nz]); d = np.array([nz, -nx]); out.append((n * o + d * u, n * o + d * v))
    return out


def evened(im, middle=100.):
    """Pictures taken in the shade and in the sun are made alike."""
    a = np.asarray(im).astype(float) / 255; bright = a[a.min(-1) < .97] @ [.3, .6, .1]; g = np.clip(np.log(middle / 255) / np.log(max(bright.mean(), .05)), .55, 1.45); return Image.fromarray((a ** g * 255).round().astype("u1"))

def photo(k, name, picture, number, roof=False, single=False):
    """Gives the Kit k (build_places.py) one of the pictures, once."""
    if name not in k.names: im = evened(picture.convert("RGB").resize((512, 512), Image.LANCZOS)); k.layer(name, np.asarray(im), None if roof else windows(im, number, single=single))


def street_fronts(k):
    """What runs along the foot of the houses: 4 shops, and the glass halls of the towers."""
    im = Image.new("RGB", (512, 512), (168, 160, 146)); d = ImageDraw.Draw(im); m = Image.new("L", (512, 512), 255); e = ImageDraw.Draw(m); r = np.random.default_rng(3)
    for i, c in enumerate(((132, 40, 36), (36, 66, 98), (150, 110, 48), (46, 80, 58))):
        x = i * 128; d.rectangle((x, 0, x + 8, 512), (120, 112, 100)); d.rectangle((x + 8, 66, x + 127, 150), c); e.rectangle((x + 22, 88, x + 112, 128), fill=90); d.rectangle((x + 22, 88, x + 112, 128), (242, 236, 222))
        for q in range(5): d.rectangle((x + 30 + q * 16, 98, x + 40 + q * 16, 118), tuple(int(v * .6) for v in c))
        for y in range(196, 470): t = (y - 196) / 274; d.line((x + 16, y, x + 120, y), tuple(int(v) for v in np.array((122, 152, 168)) * (1 - .45 * t) + 12 * np.sin(i + y / 30)))
        for q in range(7): h = r.integers(30, 90); g = x + 20 + q * 14; d.rectangle((g, 462 - h, g + 10, 462), tuple(int(v) for v in r.integers(60, 210, 3)))
        for q in (x + 14, x + 66, x + 118): d.rectangle((q, 192, q + 4, 505), (48, 50, 54))
        e.rectangle((x + 18, 196, x + 118, 462), fill=(112, 138, 124, 146)[i]); d.rectangle((x + 14, 466, x + 122, 506), (84, 78, 70))
        for q in range(8): d.polygon([(x + 8 + q * 15, 150), (x + 23 + q * 15, 150), (x + 23 + q * 15, 200), (x + 8 + q * 15, 200)], c if q % 2 else (236, 232, 222))
    k.layer("shops", np.asarray(im), np.asarray(m) / 255.)
    im = Image.new("RGB", (512, 512), (150, 150, 148)); d = ImageDraw.Draw(im); m = Image.new("L", (512, 512), 255); e = ImageDraw.Draw(m)
    for i in range(4):
        x = i * 128
        for y in range(70, 500): t = (y - 70) / 430; d.line((x + 14, y, x + 114, y), tuple(int(v) for v in np.array((112, 142, 158)) * (1.05 - .55 * t)))
        for q in (x + 14, x + 62, x + 110): d.rectangle((q, 70, q + 4, 500), (58, 62, 66))
        d.rectangle((x + 14, 190, x + 114, 195), (58, 62, 66)); e.rectangle((x + 18, 74, x + 110, 500), fill=178); e.rectangle((x + 18, 196, x + 110, 420), fill=(130, 178, 118, 142)[i]); d.rectangle((x, 0, x + 12, 512), (186, 184, 178)); d.rectangle((x + 116, 0, x + 127, 512), (186, 184, 178))
    d.rectangle((0, 0, 512, 60), (92, 95, 99)); d.rectangle((0, 56, 512, 62), (214, 212, 204)); k.layer("lobby", np.asarray(im), np.asarray(m) / 255.)


def along_foot(k, P, y, foot, rng):
    """Shops or glass halls around the foot of a house."""
    for a, b in outline(P, y + 2.2):
        L = np.linalg.norm(b - a); out = np.array([-(b - a)[1], (b - a)[0]]) / L * -.12; a, b = a - out, b - out; o = rng.integers(0, 4) / 4; u = max(round(L / 3.6), 1) / 4; h = 4.4 if foot == "shops" else 5.6
        k.quad((a[0], y, a[1]), (b[0], y, b[1]), (b[0], y + h, b[1]), (a[0], y + h, a[1]), foot, [(o, 1), (o + u, 1), (o + u, 0), (o, 0)], solid=False)
        k.quad((a[0], y + h, a[1]), (b[0], y + h, b[1]), (b[0] + out[0], y + h, b[1] + out[1]), (a[0] + out[0], y + h, a[1] + out[1]), "stone", solid=False)
