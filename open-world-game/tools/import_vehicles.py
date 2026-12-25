"""Makes phone-sized vehicles of the detailed models in the folder given: cars/*.glb, vehicles/helicopter/*.glb and the
jet that stands on the military base.

Run:  pip install numpy pillow scipy meshoptimizer embreex
      python3 tools/import_vehicles.py FOLDER [name ...]     (FOLDER holds supra.glb, kuhl.glb, ... see VEHICLES)
Then: godot --headless --path . --import  and  godot --headless --path . -s tools/bake_cars.gd

What nobody can see from outside is thrown away (windows count as dark, so seats and engines go), the rest is
reduced to some thousand triangles, and all its materials are painted into one picture. A car is then drawn with two or three
draw calls plus one per wheel, whatever the original looked like.
"""
import os, re, sys, json, struct
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import ctypes
import meshoptimizer
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_reader import load, material

HERE = os.path.dirname(os.path.abspath(__file__)); GAME = os.path.join(HERE, "..")
# paint: takes the car's colour; glass: windows, made dark; drop: glass in front of lamps, shadows on the ground
VEHICLES = {
    "supra": dict(out="cars/toyota_supra_a91", length=4.38, paint="PaintTNR", glass="Window|glass_surr", drop="Light_Glass|red_glass|Orange_Glass", tyre="TireBlur"),
    "kuhl": dict(out="cars/kuhl_supra", length=4.52, paint="PaintTNR", glass="Window|glass_surr", drop="Light_Glass|red_glass|Orange_Glass", tyre="3DWheel3A"),
    "charger": dict(out="cars/dodge_charger_ev", length=5.25, paint="^bodypaint", glass="wind_glass", drop="Shadow|out_glass|Outer_glass|logo_outer|ind_f_gls|gls__", tyre="tyre"),
    "lambo": dict(out="cars/lamborghini_aventador", length=4.78, paint="leather_(7|69)$", glass="leather_15$", drop="leather_(4|8|37)$", tyre="leather_(83|84)$"),
    "ferrari": dict(out="cars/ferrari_daytona_sp3", length=4.69, paint="^Carpaint", glass="^window$", drop="^Glass$|Glass_int|Internal_Glass", tyre="^TYRE", behind="Metal_Black|Black_Base|Metal_Brushed"),
    "bus": dict(out="cars/scania_touring", length=14.85, paint="^Main_Body_Colur", glass="^GL_Glass|^sun_Net|^glass_black", drop="^Glass_Covers|^glas_clear", tyre="^Front_wheel|^Back_wheels"),
}
# the Python package forgets to say what this function takes
meshoptimizer.simplifier.lib.meshopt_simplifyWithAttributes.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_float, ctypes.c_uint, ctypes.c_void_p]
meshoptimizer.simplifier.lib.meshopt_simplifyWithAttributes.restype = ctypes.c_size_t
srgb = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 1e-9, None) ** (1 / 2.4) - .055)
linear = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def gather(path, all_=True):
    """One soup of triangles: P, N, UV per vertex, F, material per triangle and island per triangle."""
    j, parts, image = load(path, all_)
    if not all_: return j, image
    P, N, U, F, M, n = [], [], [], [], [], 0
    for _, m, p, nn, uv, f in parts:
        P.append(p); N.append(nn); U.append(uv); F.append(f + n); M.append(np.full(len(f), m)); n += len(p)
    P, N, U, F, M = map(np.concatenate, (P, N, U, F, M))
    return j, image, P, N, U, F, M

def islands(P, F):
    _, first = np.unique(np.round(P / np.ptp(P, axis=0).max() * 60000).astype(np.int64), axis=0, return_inverse=True); f = first.reshape(-1)[F]
    n = f.max() + 1; g = coo_matrix((np.ones(len(f) * 2), (np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]])), (n, n))
    return connected_components(g, False)[1][f[:, 0]]

def boxes(P, F, label):
    k = label.max() + 1; lo, hi = np.full((k, 3), np.inf), np.full((k, 3), -np.inf)
    for c in range(3): np.minimum.at(lo, label, P[F[:, c]]); np.maximum.at(hi, label, P[F[:, c]])
    return lo, hi

def scene_of(P, F):
    s = rtcore_scene.EmbreeScene(); TriangleMesh(s, P[F].astype(np.float32)); return s

def ball(n, low=-1.0):
    y = 1 - (1 - low) * (np.arange(n) + .5) / n; a = np.arange(n) * 2.39996; r = np.sqrt(1 - y * y); return np.c_[np.cos(a) * r, y, np.sin(a) * r]

def seen(P, F, directions, pixels):
    """Triangles hit by parallel rays from these directions: > 0 from their front, < 0 mostly from behind."""
    s = scene_of(P, F); hit = np.zeros(len(F)); face = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); lo, hi = P[F].reshape(-1, 3).min(0), P[F].reshape(-1, 3).max(0); mid, r = (lo + hi) / 2, np.linalg.norm(hi - lo) / 2
    g = (np.arange(pixels) + .5) / pixels * 2 - 1; gx, gy = [a.ravel() * r for a in np.meshgrid(g, g)]
    for d in directions:
        a = np.cross(d, [0, 1, 0] if abs(d[1]) < .9 else [1, 0, 0]); a /= np.linalg.norm(a); b = np.cross(d, a)
        o = mid + d * r * 1.5 + gx[:, None] * a + gy[:, None] * b
        h = s.run(o.astype(np.float32), np.repeat(-d[None].astype(np.float32), len(o), 0)); h = h[h >= 0]; hit += np.bincount(h, minlength=len(F)) * np.where(face @ d > 0, 1., -1.)
    return hit

def grow(P, F, keep, rings):
    """Adds neighbours that were missed, but not the back of the same sheet."""
    _, w = np.unique(np.round(P * 20000).astype(np.int64), axis=0, return_inverse=True); f = w.reshape(-1)[F]; face = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-20)
    for _ in range(rings):
        near = np.zeros((f.max() + 1, 3)); v = np.zeros(f.max() + 1, bool); v[f[keep]] = True
        for c in range(3): np.add.at(near, f[keep, c], face[keep])
        n = near[f].sum(1); keep = keep | (v[f].sum(1) >= 2) & ((n * face).sum(1) > .6 * np.linalg.norm(n, axis=1))
    return keep

def shade(P, N, F, points, normals, reach):
    """How open the sky is above each point, 0 to 1: dark gaps and undersides."""
    s = scene_of(P, F); d = ball(72); open_, total = np.zeros(len(points)), np.zeros(len(points)); o = (points + normals * reach * .012)
    for v in d:
        c = np.clip(normals @ v, 0, None); q = c > .02
        if q.any():
            t = s.run(o[q].astype(np.float32), np.repeat(v[None].astype(np.float32), q.sum(), 0), query="DISTANCE"); open_[q] += c[q] * np.clip(t / reach, 0, 1); total[q] += c[q]
    return open_ / np.maximum(total, 1e-6)

def reduce_(P, N, U, C, F, target, error, most, sharp=.35):
    """Fewer triangles; keeps the corners' own normals and places in the picture. `most`: metres it may be wrong at worst."""
    size = np.ptp(P[F].reshape(-1, 3), axis=0).max()
    for attempt in range(8):            # more and more daring until few enough are left
        fine = max(.0004, most / 12) if attempt > 3 else .0004
        key = np.c_[np.round(P / fine), np.round(N * [12, 6, 3, 2][min(attempt, 3)]) * (attempt < 5), np.round(U * (700 if attempt < 4 else 60)), C]
        _, first, back = np.unique(key[F.ravel()], axis=0, return_index=True, return_inverse=True); src = F.ravel()[first]
        f = back.reshape(-1, 3).astype(np.uint32); f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        n = np.zeros((len(src), 3)); np.add.at(n, back.reshape(-1), N[F.ravel()]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        p, u = P[src].astype(np.float32), U[src].astype(np.float32); att = np.c_[n, u].astype(np.float32)
        out = np.zeros(f.size, np.uint32); w = np.array([sharp] * 3 + [.4] * 2, np.float32) / 1.8 ** attempt
        k = meshoptimizer.simplify_with_attributes(out, f.ravel().copy(), p, att, w, target_index_count=int(target) * 3, target_error=min(error * 1.6 ** attempt, most / size) * (1 if attempt < 7 else 2))
        g = out[:k].reshape(-1, 3)
        if len(g) <= target * 1.15: break
    else:                               # what is left are many tiny pieces: the largest are kept
        label = islands(p, g); lo, hi = boxes(p, g, label); weight = np.bincount(label, np.linalg.norm(np.cross(p[g[:, 1]] - p[g[:, 0]], p[g[:, 2]] - p[g[:, 0]]), axis=1)); order = np.argsort(-weight); keep = order[(np.cumsum(np.bincount(label, minlength=len(weight))[order]) <= target * 1.15) | (np.arange(len(order)) == 0)]; g = g[np.isin(label, keep)]
    used, g = np.unique(g, return_inverse=True); return p[used], n[used].astype(np.float32), u[used], g.reshape(-1, 3)

def smooth_out(P, N, U, F, M, group, off):
    """Takes away detail finer than `off` metres first: hidden triangles are then found without leaving holes."""
    out, n = [[] for _ in range(6)], 0
    for g in np.unique(group):
        for m in np.unique(M[group == g]):
            q = F[(group == g) & (M == m)]; key = np.c_[np.round(P * 4000), np.round(N * 10), np.round(U * 4000)]; _, first, back = np.unique(key[q.ravel()], axis=0, return_index=True, return_inverse=True)
            src = q.ravel()[first]; f = back.reshape(-1, 3).astype(np.uint32); p = P[src].astype(np.float32); o = np.zeros(f.size, np.uint32); size = np.ptp(p, axis=0).max()
            u = U[src]; u = u / max(np.ptp(u), 1.) if np.ptp(u) < 1e4 else u * 0
            k = meshoptimizer.simplify_with_attributes(o, f.ravel().copy(), p, np.c_[N[src], u].astype(np.float32), np.array([.01] * 3 + [.02] * 2, np.float32), target_index_count=0, target_error=off / size)
            f = o[:k].reshape(-1, 3).astype(int); used, f = np.unique(f, return_inverse=True); f = f.reshape(-1, 3)
            for a, v in zip(out, (P[src[used]], N[src[used]], U[src[used]], f + n, np.full(len(f), m), np.full(len(f), g))): a.append(v)
            n += len(used)
    return map(np.concatenate, out)

def atlas(j, image, U, F, M, area, kinds, size, paint_color=None):
    """Paints all materials into one picture and moves U there. Returns the colour (RGBA), roughness/metal picture and U per corner."""
    cells, corner = [], U[F].copy()
    for m in np.unique(M):
        q, t = material(j, m), M == m; kind = kinds.get(m, ""); c = corner[t]; col = np.array(q["col"][:4], float); rm = np.array([q["rough"], q["metal"]])
        if kind == "glass": col, rm, tex = np.array([.012, .015, .018, 1]), np.array([.06, .45]), None
        else: tex = image(q["tex"]).convert("RGBA") if q["tex"] else None
        orm = image(q["orm"]).convert("RGB") if q["orm"] and kind != "glass" else None
        if kind == "paint":
            if tex is not None:         # only its lines and shades stay; the colour comes from the material
                a = linear(np.asarray(tex)[..., :3] / 255.); top = np.maximum(np.percentile(a.reshape(-1, 3), 80, axis=0), .02); l = (a / top).max(2).clip(0, 1); tex = Image.fromarray((srgb(np.dstack([l] * 3 + [np.ones_like(l)])) * 255).astype(np.uint8), "RGBA"); paint_color[:] = top * col[:3]
            else: paint_color[:] = col[:3]
            col = np.ones(4); rm = np.clip(rm, [.2, .1], [.3, .6]); orm = None
        c = c - np.floor(c.mean(1, keepdims=True)); fits = ((c > -.03) & (c < 1.03)).all((1, 2))
        tiled = fits.mean() < .9; c = c.clip(0, 1)
        if tiled or (tex is None and orm is None):
            if tex is not None:
                a = np.asarray(tex).astype(float) / 255; w = a[..., 3:] if q["alpha"] != "OPAQUE" else np.ones_like(a[..., 3:]); col = np.r_[(linear(a[..., :3]) * w).sum((0, 1)) / max(w.sum(), 1e-6) * col[:3] * (w.mean() if kind != "badge" else 1), 1.]
            if orm is not None: rm = rm * np.asarray(orm).reshape(-1, 3).mean(0)[1:] / 255
            cells.append([m, 12, 12, None, None, col, rm, t, None, kind]); continue
        lo, hi = c[fits].reshape(-1, 2).min(0), c[fits].reshape(-1, 2).max(0); hi = np.maximum(hi, lo + 1e-3); native = np.array((tex or orm).size) * (hi - lo)
        want = np.sqrt(area[t].sum() / area.sum()) * size * 1.1; s = np.clip(want / native.max(), 0, 1); wh = np.maximum(native * s, np.minimum(native.max(), 40) * native / native.max()).clip(8, size - 8)
        cells.append([m, *wh, tex, orm, col, rm, t, (lo, hi, c), kind])
    k = 1.25
    while True:                         # shelves, tallest first
        k *= .95; x = y = row = 0; spots = {}; ok = True
        for i in sorted(range(len(cells)), key=lambda i: -cells[i][2]):
            w, h = [int(np.ceil(v * (k if cells[i][8] else 1))) + 6 for v in cells[i][1:3]]
            if x + w > size: x, y, row = 0, y + row, 0
            ok &= y + h <= size and w <= size; spots[i] = (x, y, w, h); x += w; row = max(row, h)
        if ok: break
    high = next(h for h in (size // 4, size // 2, size) if h >= max(s[1] + s[3] for s in spots.values())); full = np.array([size, high])      # half a picture if that is enough
    color, rough = np.zeros((high, size, 4), np.uint8), np.zeros((high, size, 3), np.uint8); color[..., 3] = 255
    for i, (m, _, _, tex, orm, col, rm, t, box, kind) in enumerate(cells):
        x, y, w, h = spots[i]; iw, ih = w - 6, h - 6
        def crop(im):
            W, H = im.size; b = (box[0][0] * W, box[0][1] * H, box[1][0] * W, box[1][1] * H); a = np.asarray(im.resize((iw, ih), Image.BOX if (b[2] - b[0]) > iw else Image.BILINEAR, box=b)).astype(float) / 255; return np.pad(a, ((3, 3), (3, 3), (0, 0)), mode="edge")
        a = crop(tex) if tex is not None else np.ones((h, w, 4)); alpha = a[..., 3:].copy() if tex is not None and material(j, m)["alpha"] != "OPAQUE" else np.ones((h, w, 1))
        rgb = linear(a[..., :3]) * col[:3] * (alpha if kind != "badge" else 1)
        color[y:y + h, x:x + w] = (np.dstack([srgb(rgb.clip(0, 1)), alpha if kind == "badge" else np.ones((h, w, 1))]) * 255 + .5).astype(np.uint8)
        b = crop(orm)[..., 1:] if orm is not None else np.ones((h, w, 2)); rough[y:y + h, x:x + w] = (np.dstack([np.ones((h, w)), b * rm]).clip(0, 1) * 255 + .5).astype(np.uint8)
        corner[t] = (np.array([x + 3, y + 3]) + (np.array([iw, ih]) / 2 if box is None else (box[2] - box[0]) / (box[1] - box[0]) * [iw, ih])) / full
        if box is not None: corner[t] = corner[t].clip(np.array([x + 1, y + 1]) / full, np.array([x + w - 1, y + h - 1]) / full)
    return color, rough, corner

def write_glb(path, nodes, materials, picture=None, pictures=None):
    """nodes: [(name, translation, [(P, N, U, AO, F, material index)])]"""
    blob, views, acc = b"", [], []
    def put(a, kind, target, comp, norm=False, box=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4); views.append(dict(buffer=0, byteOffset=len(blob), byteLength=a.nbytes, target=target)); blob += a.tobytes()
        d = dict(bufferView=len(views) - 1, componentType=comp, count=len(a) if kind != "SCALAR" else a.size, type=kind)
        if norm: d["normalized"] = True
        if box: d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        acc.append(d); return len(acc) - 1
    J = dict(asset=dict(version="2.0", generator="import_vehicles.py"), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=[], meshes=[], materials=materials)
    for name, at, prims in nodes:
        J["nodes"].append(dict(name=name, translation=[float(v) for v in at], mesh=len(J["meshes"]))); pr = []
        for P, N, U, A, F, m in prims:
            c = np.repeat((np.clip(A, 0, 1)[:, None] * 255).astype(np.uint8), 4, 1); c[:, 3] = 255
            pr.append(dict(material=m, indices=put(F.astype(np.uint32).ravel(), "SCALAR", 34963, 5125), attributes=dict(POSITION=put(P.astype(np.float32), "VEC3", 34962, 5126, box=True), NORMAL=put(N.astype(np.float32), "VEC3", 34962, 5126), TEXCOORD_0=put(U.astype(np.float32), "VEC2", 34962, 5126), COLOR_0=put(c, "VEC4", 34962, 5121, True))))
        J["meshes"].append(dict(name=name, primitives=pr))
    pictures = pictures or [picture + "_color.png", picture + "_rough.png"]; J["images"] = [dict(uri=u) for u in pictures]; J["textures"] = [dict(source=i) for i in range(len(pictures))]
    blob += b"\0" * (-len(blob) % 4); J.update(buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=acc); js = json.dumps(J, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + blob)

IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map=0\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nprocess/fix_alpha_border=false\ndetect_3d/compress_to=0\n'
def save_pictures(base, color, rough, rough_size):
    os.makedirs(os.path.dirname(base), exist_ok=True)
    Image.fromarray(color).save(base + "_color.png", optimize=True); Image.fromarray(rough).resize((rough_size, rough_size * rough.shape[0] // rough.shape[1]), Image.BOX).save(base + "_rough.png", optimize=True)
    for k in ("_color", "_rough"):
        if not os.path.exists(base + k + ".png.import"): open(base + k + ".png.import", "w").write(IMPORT)

def look(name, color=(1, 1, 1), extra=None):
    d = dict(name=name, pbrMetallicRoughness=dict(baseColorFactor=[*map(float, color), 1.], metallicFactor=1., roughnessFactor=1., baseColorTexture=dict(index=0), metallicRoughnessTexture=dict(index=1))); d.update(extra or {}); return d

def car(folder, name, v):
    """Cars in two steps: what is seen is kept in FOLDER/name.npz, so that the second can be tried again quickly."""
    kept = os.path.join(folder, name + ".npz")
    j, image, *_ = gather(os.path.join(folder, name + ".glb"), False); names = [m.get("name", "") for m in j["materials"]]
    if not os.path.exists(kept): np.savez(kept, *look_at(folder, name, v))
    P, N, U, F, M, group, centres, radii = np.load(kept).values(); wheels = [(n, c, r) for n, c, r in zip([a + b for b in ("_left", "_right") for a in ["front", "rear", "last"][:len(centres) // 2]], centres, radii)]
    kinds = kinds_of(j, names, v)
    tri = P[F]; area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    paint = np.ones(3); color, rough, corner = atlas(j, image, U, F, M, area, kinds, 1024, paint)
    n = len(F); P2, N2, U2, F2 = P[F].reshape(-1, 3), N[F].reshape(-1, 3), corner.reshape(-1, 2), np.arange(n * 3).reshape(-1, 3); face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); C = np.repeat(M, 3)
    N2 = N2 * np.where((N2 * np.repeat(face, 3, 0)).sum(1, keepdims=True) < 0, -1, 1)
    kind = np.array([{"paint": 0, "badge": 2}.get(kinds[m], 1) for m in range(len(names))])[M]; nodes, count = [], []
    for i, (label_, c, r) in [(-1, ("body", np.zeros(3), 0))] + list(enumerate(wheels)):
        prims = []
        for m, target, error, most in ((0, 6500, .001, .015), (1, 4600, .002, .03), (2, 260, .01, .02)) if i < 0 else ((1, 820, .01, .02),):
            q = (group == i) & ((kind == m) if i < 0 else True)
            if not q.any(): continue
            jobs = [(q, target)]
            if i >= 0:                  # tyre, rim and disc each get their share, bolts and the like nothing
                size = {x: area[q & (M == x)].sum() for x in np.unique(M[q]) if not re.search(v.get("behind", "^$"), names[x])}; total = sum(size.values()); size = {x: s ** .5 for x, s in size.items() if s > .035 * total}
                jobs = [(q & (M == x), 1100 * s / sum(size.values())) for x, s in size.items()]
            elif m == 1:                # windows for themselves: one layer, a little behind their frames
                pane = np.array([kinds[x] == "glass" for x in range(len(names))])[M]; w = np.flatnonzero(q & pane); unit = face[w] / np.maximum(np.linalg.norm(face[w], axis=1, keepdims=True), 1e-20)
                over = scene_of(P, F[w]).run((tri[w].mean(1) + unit * .0015).astype(np.float32), unit.astype(np.float32), query="DISTANCE") < .05; behind = np.zeros(len(F), bool); behind[w[over]] = True
                P2[np.repeat(q & pane, 3)] -= .004 * N2[np.repeat(q & pane, 3)]; jobs = [(q & pane & ~behind, 520), (q & ~pane, target)]
            got, n_ = [], 0
            for q, target in jobs:
                p, nn, u, f = reduce_(P2, N2, U2, C, F2[q], target, error, most, (.8 if m == 0 or target == 520 else .35) if i < 0 else .1); got.append((p, nn, u, f + n_)); n_ += len(p)
            p, nn, u, f = map(np.concatenate, zip(*got))
            if i < 0 and m == 1:        # a dark block inside, so that one cannot look through vents and gaps
                dark = U2[np.repeat(pane, 3)][0]; b = np.array([(x, y, z) for x in (-.62, .62) for y in (.3, .55) for z in (wheels[1][1][2] + .1, wheels[0][1][2] - .1)]); g = np.array([(0, 1, 3), (0, 3, 2), (4, 7, 5), (4, 6, 7), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)])
                f = np.vstack([f, g + len(p)]); p = np.vstack([p, b]); nn = np.vstack([nn, b / np.linalg.norm(b, axis=1, keepdims=True)]); u = np.vstack([u, np.repeat(dark[None], 8, 0)])
            if len(f):
                ao = shade(P2, N2, F2 if i < 0 else F2[group == i], p, nn, .5 if i < 0 else .2); prims.append((p - c, nn, u, .28 + .72 * np.clip(ao * 1.3, 0, 1), f, m)); count.append(len(f))
        nodes.append((label_ if i < 0 else "wheel_" + label_, c, prims))
    base = os.path.join(GAME, v["out"]); save_pictures(base, color, rough, 512)
    write_glb(base + ".glb", nodes, [look("paint", paint), look("trim"), look("badge", extra=dict(alphaMode="MASK", alphaCutoff=.5))], os.path.basename(base))
    print(name, "seen", len(F), "triangles", count, "radius", [round(float(w[2]), 3) for w in wheels], "wheel z", [round(float(w[1][2]), 2) for w in wheels], "paint", paint.round(3), flush=True)

def kinds_of(j, names, v): return {i: "paint" if re.search(v["paint"], n) else "glass" if re.search(v["glass"], n) else "badge" if j["materials"][i].get("alphaMode") == "BLEND" and re.search("[Bb]adge|[Ll]ogo", n) else "" for i, n in enumerate(names)}

def look_at(folder, name, v):
    j, image, P, N, U, F, M = gather(os.path.join(folder, name + ".glb")); names = [m.get("name", "") for m in j["materials"]]
    find = lambda pattern: np.array([bool(re.search(pattern, n)) for n in names])
    keep = ~find(v["drop"])[M] & (np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1) > 1e-16); F, M = F[keep], M[keep]
    body = P[F].reshape(-1, 3); lo, hi = body.min(0), body.max(0); k = v["length"] / (hi[2] - lo[2]); P = (P - [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]) * k
    # wheels: the tyres' material lies in four places
    t = P[F[find(v["tyre"])[M]]].reshape(-1, 3); wheels = []
    for sx in (1, -1):
        near = t[t[:, 0] * sx > 0]; z = np.sort(near[:, 2]); ends = z[np.flatnonzero(np.diff(z) > .15)]; axle = len(ends) - np.searchsorted(ends, near[:, 2])     # 0 is the front one
        for front in range(axle.max() + 1):
            q = near[axle == front]; a, b = q.min(0), q.max(0); wheels.append((["front", "rear", "last"][front] + ("_left" if sx > 0 else "_right"), (a + b) / 2, max(b[1] - a[1], b[2] - a[2]) / 2, a[0], b[0]))
    ground = min(c[1] - r for _, c, r, _, _ in wheels); P[:, 1] -= ground; label = islands(P, F); lo, hi = boxes(P, F, label); group = np.full(len(F), -1); caliper = np.array([bool(re.search("[Cc]alip|BREMBO", n)) for n in names])[M]
    for i, (_, c, r, a, b) in enumerate(wheels):
        c[1] -= ground; inside = (np.maximum(abs(lo[:, 1:] - c[1:]), abs(hi[:, 1:] - c[1:])).max(1) < r * 1.06) & (lo[:, 0] > a - .12) & (hi[:, 0] < b + .12); group[inside[label] & ~caliper] = i
    small = np.linalg.norm(hi - lo, axis=1) < .022; keep = ~small[label]; F, M, group = F[keep], M[keep], group[keep]        # bolts
    kinds = kinds_of(j, names, v)
    if len(F) > 400000:                 # only what is not smooth paint
        fine = ~np.isin(M, [m for m in kinds if kinds[m]]); a = smooth_out(P, N, U, F[fine], M[fine], group[fine], .0008); a = list(a); n = len(a[0])
        P, N, U, F, M, group = [np.concatenate(b) for b in zip(a, (P, N, U, F[~fine] + n, M[~fine], group[~fine]))]
    show = np.zeros(len(F), bool); hits = np.zeros(len(F)); down = ball(56, -.22); b = group < 0
    hits[b] = seen(P, F[b], down, 760); show[b] = grow(P, F[b], hits[b] != 0, 2)
    for i in range(len(wheels)):
        w = np.flatnonzero(group == i); side = np.sign(wheels[i][1][0]); d = ball(90); d = d[d[:, 0] * side > .45]; hits[w] = seen(P, F[w], d, 520); show[w] = grow(P, F[w], hits[w] != 0, 2)
    F[hits < 0] = F[hits < 0][:, ::-1]             # those that show their back are turned round, so that no material needs two sides
    return P, N, U, F[show], M[show], group[show], np.array([w[1] for w in wheels]), np.array([w[2] for w in wheels])

def aircraft(folder, name, out, budget, size, rotors):
    """Helicopter and jet: one picture, dark cockpit glass, and turning parts as nodes of their own. The origin stays on the
    ground below the middle of the main rotor."""
    j, image, P, N, U, F, M = gather(os.path.join(folder, name + ".glb")); label = islands(P, F); lo, hi = boxes(P, F, label); mid = (lo + hi) / 2; group = np.zeros(len(F), int); centres = [np.zeros(3)]
    for g, (centre, belongs) in enumerate(rotors, 1): group[belongs(lo, hi, mid)[label]] = g; centres.append(np.array(centre))
    kept = os.path.join(folder, name + ".npz")
    if not os.path.exists(kept):
        fine = np.ones(len(F), bool); hits = np.zeros(len(F)); show = np.zeros(len(F), bool)
        for g in range(len(centres)): q = group == g; hits[q] = seen(P, F[q], ball(56, -.8), 900); show[q] = grow(P, F[q], hits[q] != 0, 2)
        F[hits < 0] = F[hits < 0][:, ::-1]; np.savez(kept, show, F)
    show, F = np.load(kept).values(); F, M, group = F[show], M[show], group[show]
    glass = {m: "glass" for m, d in enumerate(j["materials"]) if d.get("alphaMode") == "BLEND" and not d["pbrMetallicRoughness"].get("baseColorTexture")}
    tri = P[F]; face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); area = np.linalg.norm(face, axis=1) / 2; color, rough, corner = atlas(j, image, U, F, M, area, glass, size)
    n = len(F); P2, N2, U2, F2, C = tri.reshape(-1, 3), N[F].reshape(-1, 3), corner.reshape(-1, 2), np.arange(n * 3).reshape(-1, 3), np.repeat(M, 3); N2 = N2 * np.where((N2 * np.repeat(face, 3, 0)).sum(1, keepdims=True) < 0, -1, 1)
    ground = P[:, 1].min(); nodes = []
    for g, c in enumerate(centres):
        p, nn, u, f = reduce_(P2, N2, U2, C, F2[group == g], budget[g], .0005, .035); ao = shade(P2, N2, F2[group == g], p, nn, 1.0)
        nodes.append((("body", "rotor", "tail_rotor")[g], c - [0, ground if g else 0, 0], [(p - c - [0, 0 if g else ground, 0], nn, u, .35 + .65 * np.clip(ao * 1.3, 0, 1), f, 0)])); print(name, nodes[-1][0], len(f), nodes[-1][1].round(2))
    base = os.path.join(GAME, out); save_pictures(base, color, rough, size // 2); write_glb(base + ".glb", nodes, [look(name)], os.path.basename(base))

if __name__ == "__main__":
    for name in sys.argv[2:] or [*VEHICLES, "heli", "rafale"]:
        if name == "heli": aircraft(sys.argv[1], name, "vehicles/helicopter/aw249", (12500, 1700, 500), 2048, [((0, 1.8, 0), lambda lo, hi, mid: (lo[:, 1] > 1.6) & (np.hypot(mid[:, 0], mid[:, 2]) < 5)), ((-.35, 1.1, -9.16), lambda lo, hi, mid: (hi[:, 0] < -.04) & (lo[:, 0] < -.3) & (np.hypot(mid[:, 1] - 1.1, mid[:, 2] + 9.16) < 1.1))])
        elif name == "rafale": aircraft(sys.argv[1], name, "world/base/rafale", (9000,), 1024, [])
        elif name == "f15": aircraft(sys.argv[1], name, "world/lands/f15", (7000,), 1024, [])
        else: car(sys.argv[1], name, VEHICLES[name])
