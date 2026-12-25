"""Turns the two downloaded models (see CREDITS.md) into what the game needs.

Run:  python3 tools/import_models.py bridge_road_lowpoly_2.glb mountain_road.glb
Then: tools/build_world.py and tools/bake_world.gd

  world/bridge/   the bridge, cut to the width of the river: bridge.obj, solid.bin (triangles of the
                  deck, 9 floats each) and its four pictures
  tools/mountain_*.png, mountain_road.txt   the scanned mountain (a million triangles) as maps from above:
                  ground without its trees, how high the trees are, colour, and the middle of the road.
                  build_world.py makes them part of the ground, so that they cost nothing to draw.
"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "world", "bridge")

def load(path):
    """[(material, positions, normals, texture coordinates, triangles)], pictures"""
    d = open(path, "rb").read(); n = struct.unpack("<I", d[12:16])[0]; j = json.loads(d[20:20 + n]); b = d[28 + n:]
    def read(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        t = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]); wide = v.get("byteStride", 0) or t.itemsize * c
        at = np.arange(a["count"])[:, None] * wide + np.arange(t.itemsize * c) + v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(b, "u1")[at].reshape(-1).view(t).reshape(-1, c)
    out = []
    def walk(i, M):
        node = j["nodes"][i]; m = np.eye(4)
        if "matrix" in node: m = np.array(node["matrix"]).reshape(4, 4).T
        else:
            x, y, z, w = node.get("rotation", [0, 0, 0, 1])
            m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(node.get("scale", [1, 1, 1]))
            m[:3, 3] = node.get("translation", [0, 0, 0])
        M = M @ m
        for p in j["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
            at = p["attributes"]; out.append((p["material"], read(at["POSITION"]) @ M[:3, :3].T + M[:3, 3], read(at["NORMAL"]) @ np.linalg.inv(M[:3, :3]), read(at["TEXCOORD_0"]), read(p["indices"]).reshape(-1, 3).astype(int)))
        for c in node.get("children", []): walk(c, M)
    for r in j["scenes"][0]["nodes"]: walk(r, np.eye(4))
    return out, [Image.open(io.BytesIO(b[j["bufferViews"][i["bufferView"]].get("byteOffset", 0):][:j["bufferViews"][i["bufferView"]]["byteLength"]])).convert("RGB") for i in j["images"]]

# ------------------------------------------------------------------ bridge
# From the model's x (along), y, z to metres from the middle of its house end: the part around the three pylons, with a
# narrower gap between the two carriageways.
FROM, TO, LONG, HIGH, WIDE = -250.0, 171.0, .4, .4, .52
def deck(x): return np.interp(x, [FROM, TO], [-6.42, -3.7])        # height of the road at both ends
def place(p):
    z = p[:, 2] + 1.2; z = np.sign(z) * np.where(abs(z) < 5, abs(z) * .25, abs(z) - 3.75)
    return np.c_[z * WIDE, (p[:, 1] - deck(p[:, 0])) * HIGH, -(p[:, 0] - FROM) * LONG]
def clip(poly, side, at):       # rows of x y z, normal, uv
    out = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        ia, ib = (a[0] - at) * side >= 0, (b[0] - at) * side >= 0
        if ia: out.append(a)
        if ia != ib: t = (at - a[0]) / (b[0] - a[0]); out.append(a + (b - a) * t)
    return out
def bridge(path):
    os.makedirs(OUT, exist_ok=True); parts, pictures = load(path); names = ["steel", "concrete", "road", "walk"]; lines, solid, count = [], [], 1
    for name, picture in zip(names, pictures): picture.save(os.path.join(OUT, name + ".jpg"), quality=88)
    for material, P, N, T, F in sorted(parts, key=lambda p: p[0]):
        rows = np.c_[P, N, T]; lines.append("usemtl " + names[material]); tris = 0
        for f in F:
            poly = clip(clip([rows[i] for i in f], 1, FROM), -1, TO)
            if len(poly) < 3: continue
            q = np.array(poly); v = place(q[:, :3]); n = np.c_[q[:, 5] / WIDE, q[:, 4] / HIGH, -q[:, 3] / LONG]; n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
            for a in range(len(q)): lines += ["v %.3f %.3f %.3f" % tuple(v[a]), "vn %.3f %.3f %.3f" % tuple(n[a]), "vt %.4f %.4f" % (q[a, 6], 1 - q[a, 7])]
            for k in range(1, len(q) - 1):
                lines.append("f " + " ".join("%d/%d/%d" % ((count + i,) * 3) for i in (0, k, k + 1))); tris += 1
                if material >= 2: solid.append(v[[0, k, k + 1]].ravel())
            count += len(q)
        print("bridge", names[material], tris, "triangles")
    open(os.path.join(OUT, "bridge.obj"), "w").write("\n".join(lines) + "\n"); np.array(solid, "<f4").tofile(os.path.join(OUT, "solid.bin"))

# ------------------------------------------------------------------ mountain
CELL = .5                       # metres of the model per pixel
ROAD = [(1019, 325), (985, 362), (945, 397), (900, 420), (850, 428), (800, 424), (765, 437), (725, 480), (685, 535), (630, 592), (560, 650), (525, 695), (513, 750), (518, 810), (520, 860), (500, 900),  # by hand, thirds of a metre
        (460, 915), (418, 892), (392, 840), (377, 775), (380, 720), (410, 672), (455, 625), (505, 565), (550, 500), (572, 430), (570, 360), (558, 290), (553, 225), (545, 170), (505, 146), (465, 160), (448, 205),
        (465, 265), (497, 330), (493, 410), (455, 470), (395, 508), (330, 507), (265, 500), (210, 525), (178, 590), (155, 650), (100, 710)]
def slide(a, r, best):          # smallest or largest value within r pixels, or the mean
    for ax in (0, 1):
        q = np.pad(a, [(r, r) if k == ax else (0, 0) for k in (0, 1)], "edge"); a = best(np.stack([np.take(q, range(o, o + a.shape[ax]), ax) for o in range(2 * r + 1)]), 0)
    return a
def mountain(path):
    parts, (picture,) = load(path); T = np.asarray(picture); x0, z0, W, H = -170, -178, int(340 / CELL), int(356 / CELL)
    top = np.full(W * H, -1e9); color = np.zeros((W * H, 3)); hits = np.zeros(W * H)
    for _, P, _, UV, F in parts:
        for u, v in [(i / 6, k / 6) for i in range(7) for k in range(7 - i)]:
            w = np.array([1 - u - v, u, v])[:, None]; q = (P[F] * w).sum(1); t = (UV[F] * w).sum(1) % 1
            i = ((q[:, 2] - z0) / CELL).astype(int) * W + ((q[:, 0] - x0) / CELL).astype(int); np.maximum.at(top, i, q[:, 1])
            np.add.at(color, i, T[(t[:, 1] * (T.shape[0] - 1)).astype(int), (t[:, 0] * (T.shape[1] - 1)).astype(int)]); np.add.at(hits, i, 1)
    ok = hits > 0; color[ok] /= hits[ok, None]; top = top.reshape(H, W); color = color.reshape(H, W, 3); ok = ok.reshape(H, W)
    while not ok.all():         # holes take the colour and height of their neighbours
        n = sum(np.roll(ok, s, a) for s in (1, -1) for a in (0, 1)); new = ~ok & (n > 0)
        for q in (top, *(color[..., c] for c in range(3))): q[new] = (sum(np.where(np.roll(ok, s, a), np.roll(q, s, a), 0) for s in (1, -1) for a in (0, 1)) / np.maximum(n, 1))[new]
        ok |= new
    small = top[::2, ::2]; ground = small                                                   # 1 m cells
    for r in (3, 6, 10): ground = np.minimum(ground, slide(slide(slide(ground, r, np.min), r, np.max), r, np.mean))   # takes the trees away
    ground = slide(slide(ground, 3, np.mean), 3, np.mean)
    save = lambda a, name: Image.fromarray(a).save(os.path.join(HERE, name), optimize=True)
    save((np.clip(ground + 40, 0, 200) * 256).astype("<u2"), "mountain_ground.png"); save(np.clip((small - ground) * 10, 0, 255).astype("u1"), "mountain_trees.png")
    Image.fromarray(color.round().astype("u1")).save(os.path.join(HERE, "mountain_color.jpg"), quality=90)
    with open(os.path.join(HERE, "mountain_road.txt"), "w") as f:
        for x, y in ROAD:
            i, k = int(y / 3 / CELL), int(x / 3 / CELL); f.write("%.2f %.2f %.2f\n" % (x / 3, np.median(top[max(i - 4, 0):i + 5, max(k - 4, 0):k + 5]), y / 3))
    print("mountain", W, H, "ground", ground.min().round(), ground.max().round())

if __name__ == "__main__":
    bridge(sys.argv[1]); mountain(sys.argv[2])
