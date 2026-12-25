"""Makes the buildings of world/lands/ of downloaded models (CREDITS.md): Madrid, the desert's bridge, dam, mine, farm and
filling station, the tunnel; and measures their ground and roads for tools/build_lands.py.

Run:  pip install numpy pillow scipy meshoptimizer embreex
      python3 tools/import_lands.py FOLDER measure|nevada|madrid|tunnel ...      (FOLDER holds nevada.glb, madrid.glb, tunnel.glb)
Each region becomes one GLB of a few meshes by distance, one picture with a layer per material (the alpha of the vertex
colour tells which), and NAME_solid.bin, the triangles to bump into. See world/lands/region.gd.
"""
import multiprocessing, os, re, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_vehicles import load, material, islands, boxes, scene_of, shade, reduce_, write_glb, srgb, linear
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "world", "lands")
NEVADA, MADRID = (2750.0, 24.0, -520.0, .6), (1180.0, 13.0, -480.0, .75)          # as in build_lands.py
LAYER = 256
ARRAY = '[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=8\nslices/vertical=%d\n'


def soup(parts, wanted):
    P, N, U, F, M, G, n, names = [], [], [], [], [], [], 0, []
    for path, m, p, nn, u, f in parts:
        g = wanted(path, m)
        if g is None: continue
        if g not in names: names.append(g)
        P.append(p); N.append(nn); U.append(u); F.append(f + n); M.append(np.full(len(f), m)); G.append(np.full(len(f), names.index(g))); n += len(p)
    return [*map(np.concatenate, (P, N, U, F, M, G)), names]

def height_map(j, parts, wanted, box):
    """Height of the first thing under the sky."""
    P, _, _, F, _, _, _ = soup(parts, wanted); x0, x1, z0, z1, cell = box; X, Z = np.meshgrid(np.arange(x0 + cell / 2, x1, cell), np.arange(z0 + cell / 2, z1, cell))
    s = scene_of(P, F); o = np.c_[X.ravel(), np.full(X.size, 2000.), Z.ravel()].astype("f4"); d = np.tile(np.array([0, -1, 0], "f4"), (len(o), 1)); t = s.run(o, d, query="DISTANCE"); h = s.run(o, d)
    return np.where(h >= 0, 2000 - t, np.nan).reshape(X.shape).astype("f2")

def measure(folder):
    j, parts, _ = load(os.path.join(folder, "nevada.glb")); box = (-1140, 1030, -800, 800, 2); group = lambda p: p.split("/")[5]
    ground = re.compile(r"^nev_(area_\d\d[ab]?(_levelshapes2?|_roads?|_ground)?|race_\d\d|dam_LevelShapes03|smallbridge_road|bigbridge_road)$")
    np.savez_compressed(os.path.join(HERE, "lands", "nevada.npz"), H=height_map(j, parts, lambda p, m: 0 if ground.match(group(p)) else None, box), R=height_map(j, parts, lambda p, m: 0 if re.match(r"^nev_race_\d\d$|.*_road$", group(p)) else None, box))
    j, parts, _ = load(os.path.join(folder, "madrid.glb")); box = (-530, 535, -377, 275, 1); road = {8, 33, 34, 40, 41, 45, 46}
    np.savez_compressed(os.path.join(HERE, "lands", "madrid.npz"), H=height_map(j, parts, lambda p, m: 0 if m in road | {29, 65, 59} else None, box), R=height_map(j, parts, lambda p, m: 0 if m in road else None, box))
    _, parts, _ = load(os.path.join(folder, "tunnel.glb")); _, _, P, _, U, F = parts[0]; T = P[F]; n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); up = n[:, 1] / np.linalg.norm(n, axis=1); T = T[(up > .8) & (U[F].mean(1)[:, 1] % 1 > .5)]
    q = np.einsum("wk,tkc->twc", np.random.default_rng(0).dirichlet((1, 1, 1), 200), T).reshape(-1, 3); near = lambda x: q[abs(q[:, 0] - x) < .03, 2]
    np.savez(os.path.join(HERE, "lands", "tunnel.npz"), line=np.array([(x, (near(x).min() + near(x).max()) / 2, np.ptp(near(x))) for x in np.linspace(T[..., 0].min() + .02, T[..., 0].max() - .02, 40)]))

def call(g): return one(g)

def region(name, j, image, P, N, U, F, M, G, names, plan, brighten=1.0):
    """plan: name -> (triangles at most, metres it may be wrong, solid). P is in metres, seen from the region's middle."""
    used = [m for m in np.unique(M)]; layers = []; clear = {}
    for m in used:
        q = material(j, m); im = image(q["tex"]).convert("RGBA").resize((LAYER, LAYER), Image.LANCZOS) if q["tex"] else Image.new("RGBA", (LAYER, LAYER), (255,) * 4); a = np.asarray(im).astype(float) / 255
        rgb = srgb((linear(a[..., :3]) * np.array(q["col"][:3]) * brighten).clip(0, 1)); clear[m] = q["alpha"] != "OPAQUE" and (a[..., 3] < .5).mean() > .04; layers.append(np.dstack([rgb, a[..., 3:] if clear[m] else np.ones_like(a[..., 3:])]))
    rows = -(-len(layers) // 8); sheet = np.zeros((rows * LAYER, 8 * LAYER, 4))
    for i, a in enumerate(layers): sheet[i // 8 * LAYER:(i // 8 + 1) * LAYER, i % 8 * LAYER:(i % 8 + 1) * LAYER] = a
    Image.fromarray((sheet * 255).round().astype(np.uint8)).save(os.path.join(OUT, name + ".png"), optimize=True); open(os.path.join(OUT, name + ".png.import"), "w").write(ARRAY % rows)
    tri = P[F]; face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); n = len(F); P2, N2, U2, C, F2 = tri.reshape(-1, 3), N[F].reshape(-1, 3), U[F].reshape(-1, 2), np.repeat(M, 3), np.arange(n * 3).reshape(-1, 3); solid, nodes = [], []
    global one
    def one(g):
        label, solid = names[g], []; most, wrong, is_solid = next(v for k, v in plan.items() if re.match(k, label)); prims = []; q = G == g; total = q.sum(); size = np.linalg.norm(np.ptp(tri[q].reshape(-1, 3), axis=0)); mid = tri[q].reshape(-1, 3); mid = (mid.min(0) + mid.max(0)) / 2
        for cut in (False, True):
            got, k0 = [], 0
            for m in np.unique(M[q]):
                if clear[m] != cut: continue
                t = q & (M == m); goal = max(int(most * t.sum() / total), 2); p, nn, u, f = (P2[F2[t]].reshape(-1, 3), N2[F2[t]].reshape(-1, 3), U2[F2[t]].reshape(-1, 2), np.arange(t.sum() * 3).reshape(-1, 3)) if t.sum() <= max(goal, 12) else reduce_(P2, N2, U2, C, F2[t], goal, wrong / max(np.ptp(tri[t].reshape(-1, 3), axis=0).max(), .1), wrong)
                if not len(f): continue
                got.append((p, nn, u, f + k0, np.full(len(p), used.index(m)))); k0 += len(p)
            if got:
                p, nn, u, f, l = map(np.concatenate, zip(*got)); ao = shade(P2, N2, F2[q], p, nn, 4.0); prims.append((p - mid, nn, u, .4 + .6 * np.clip(ao * 1.3, 0, 1), f, int(cut), l))
                if is_solid and not cut: solid.append(p[f].reshape(-1, 3))
        print(name, label, total, "->", sum(len(x[4]) for x in prims), "size %.0f" % size, "at", mid.round(), flush=True); return (label, mid, prims), solid
    with multiprocessing.get_context("fork").Pool(4) as pool:
        for node, walls in pool.map(call, range(len(names)), 1): nodes.append(node); solid += walls
    write_layers(os.path.join(OUT, name + ".glb"), nodes, name); np.concatenate(solid).astype("<f4").tofile(os.path.join(OUT, name + "_solid.bin")); print(name, len(layers), "layers", sum(len(s) for s in solid) // 3, "solid triangles")

def write_layers(path, nodes, name):
    """write_glb() with the layer in the alpha of the vertex colours, and no pictures."""
    import json, struct
    blob, views, acc = b"", [], []
    def put(a, kind, target, comp, norm=False, box=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4); views.append(dict(buffer=0, byteOffset=len(blob), byteLength=a.nbytes, target=target)); blob += a.tobytes(); d = dict(bufferView=len(views) - 1, componentType=comp, count=len(a) if kind != "SCALAR" else a.size, type=kind)
        if norm: d["normalized"] = True
        if box: d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        acc.append(d); return len(acc) - 1
    J = dict(asset=dict(version="2.0", generator="import_lands.py"), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=[], meshes=[], materials=[dict(name="full"), dict(name="cut", alphaMode="MASK")])
    for label, at, prims in nodes:
        J["nodes"].append(dict(name=label, translation=[float(c) for c in at], mesh=len(J["meshes"]))); pr = []
        for p, nn, u, a, f, m, l in prims:
            c = np.repeat((np.clip(a, 0, 1)[:, None] * 255).astype(np.uint8), 4, 1); c[:, 3] = l
            pr.append(dict(material=m, indices=put(f.astype(np.uint32).ravel(), "SCALAR", 34963, 5125), attributes=dict(POSITION=put(p.astype("f4"), "VEC3", 34962, 5126, box=True), NORMAL=put(nn.astype("f4"), "VEC3", 34962, 5126), TEXCOORD_0=put(u.astype("f4"), "VEC2", 34962, 5126), COLOR_0=put(c, "VEC4", 34962, 5121, True))))
        J["meshes"].append(dict(name=label, primitives=pr))
    blob += b"\0" * (-len(blob) % 4); J.update(buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=acc); js = json.dumps(J, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + blob)

def nevada(folder):
    j, parts, image = load(os.path.join(folder, "nevada.glb")); names = [m["name"] for m in j["materials"]]
    keep = [("bridge", "^nev_bigbridge$|^nev_bigbridge_road$"), ("bridge_small", "^nev_bigbridge_props$"), ("dam", "^nev_dam_LevelShapes0[12]$"), ("dam_small", "^nev_dam_Props0[12]$"), ("oldbridge", "^nev_smallbridge(_road)?$"), ("station", "OilStation$"), ("scrapyard", "^nev_scrapyard$"), ("farm", "^nev_DestrotedFarm$"), ("mine", "^nev_OpenMine$"), ("arch", "^nev_DecoBridge$"), ("props", r"^nev_race_\d\d_[Pp]rops$")]
    def wanted(path, m):
        g = path.split("/")[5]
        if re.search("glow|decal|vxl|Ad_Space|arrow", path, re.I): return None
        for label, pattern in keep:
            if re.search(pattern, g): return label if label != "props" else "props_" + g[9:11]
        return None
    P, N, U, F, M, G, labels = soup(parts, wanted); P = P * NEVADA[3]
    region("nevada", j, image, P, N, U, F, M, G, labels, {"bridge$": (4200, .12, True), "bridge_small": (1600, .1, False), "dam$": (6500, .15, True), "dam_small": (1400, .1, False), "oldbridge": (3800, .12, True), "station": (3200, .05, True), "scrapyard": (2200, .06, True), "farm": (1800, .06, True), "mine": (3600, .1, True), "arch": (1500, .08, True), "props": (1500, .1, False)})

def madrid(folder):
    j, parts, image = load(os.path.join(folder, "madrid.glb")); skip = {0, 1, 2, 3, 4, 6, 8, 12, 20, 29, 30, 31, 32, 33, 34, 38, 39, 40, 41, 45, 46, 51, 54, 58, 59, 61, 65, 66, 67, 68, 69, 70, 71, 72, 53, 55, 5, 35}
    P, N, U, F, M, G, labels = soup(parts, lambda p, m: None if m in skip else "all"); P = P * MADRID[3]
    label = islands(P, F); lo, hi = boxes(P, F, label); mid = (lo + hi) / 2; far = np.isin(M, [21, 22, 23, 49]); cell = np.where(far, 0, 1 + (mid[label][:, 0] > -150).astype(int) + (mid[label][:, 0] > 60) + 0); names = ["towers", "west", "middle", "east"]
    region("madrid", j, image, P, N, U, F, M, cell, names, {".*": (99999, .01, True)})

def tunnel(folder):
    j, parts, image = load(os.path.join(folder, "tunnel.glb")); _, _, P, N, U, F = parts[0]; line = np.load(os.path.join(HERE, "lands", "tunnel.npz"))["line"]; P = (P - [line[0, 0], P[:, 1].min(), line[0, 1]]) * [90, 58, 90]          # a little lower than it was
    region("tunnel", j, image, P, N, U, F, np.zeros(len(F), int), np.zeros(len(F), int), ["tunnel"], {".*": (99999, .01, True)}); print("tunnel", P.min(0).round(1), P.max(0).round(1))

if __name__ == "__main__":
    for step in sys.argv[2:]: globals()[step](sys.argv[1])
