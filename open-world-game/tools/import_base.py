"""Turns the downloaded military base (CREDITS.md) into world/base/: a few large meshes that share one picture, and one
picture of the whole yard with road, markings and the shade of all buildings painted in.

Run:  pip install numpy pillow scipy meshoptimizer embreex
      python3 tools/import_base.py base.glb        then import with Godot

The model's trees, rubbish, advertisements and its toy helicopter are left out; its vehicles are made by tools/import_army.py. Its gate (+z) is turned to the west (-x).
Files: base.glb with the nodes ground, big_*, small_*, wire; solid.bin: triangles to bump into (float32), in metres from
the middle of the base (see base.gd).
"""
import os, re, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_vehicles import load, material, islands, boxes, scene_of, ball, shade, reduce_, atlas, write_glb, save_pictures, srgb, linear, IMPORT

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "base")
LEAVE_OUT = "Trees_Sheet|FAR_PLANE|Dry_Median|Tree_Base|Street_Props|Small_Ad_Board|X_Marker|Chopper_Chopper|^Pole_001|Gate_005|Gypsy|Missile_Launcher_Track|Tanker_Tanker"
FLAT = "concreate|CITY_2_LANE|Road_markings|Chopper_landing|Construction.*Floor"
X0, X1, Z0, Z1 = -51.0, 51.0, -54.5, 47.5; PIXELS = 2048
turned = lambda P: np.c_[-P[:, 2], P[:, 1], P[:, 0]]        # the gate looks to -x


def main(path):
    j, parts, image = load(path); names = [m["name"] for m in j["materials"]]
    P, N, U, F, M, flat, big, wire, n = [], [], [], [], [], [], [], [], 0
    for where, m, p, nn, u, f in parts:
        label = where.split("/")[-1]
        if re.search(LEAVE_OUT, label) or re.search(LEAVE_OUT, names[m]): continue
        size = np.ptp(p, axis=0); is_flat = bool(re.search(FLAT, label)) and size[1] < .45
        P.append(p); N.append(nn); U.append(u); F.append(f + n); M.append(np.full(len(f), m)); n += len(p)
        flat.append(np.full(len(f), is_flat)); big.append(np.full(len(f), np.linalg.norm(size) > 4.5)); wire.append(np.full(len(f), names[m] == "barbwire"))
    P, N, U, F, M, flat, big, wire = map(np.concatenate, (P, N, U, F, M, flat, big, wire))

    # ---------------------------------------------------------------- the yard as one picture
    g = (np.arange(PIXELS) + .5) / PIXELS; gx, gz = np.meshgrid(X0 + g * (X1 - X0), Z0 + g * (Z1 - Z0)); top = np.c_[gx.ravel(), np.full(gx.size, 1.5), gz.ravel()]
    picture = np.full((PIXELS * PIXELS, 3), .13); order = [("concreate|Construction", 1), ("CITY_2_LANE", 1), ("Chopper_landing|Tanker", 1), ("Road_markings", .8)]
    for pattern, strength in order:
        t = np.flatnonzero(flat & np.array([bool(re.search(pattern, x)) for x in names])[M]); s = scene_of(P, F[t]); o = top.astype(np.float32); d = np.tile(np.array([0, -1, 0], np.float32), (len(o), 1))
        hit = s.run(o, d); q = np.flatnonzero(hit >= 0); tri = t[hit[q]]; a, b, c = [P[F[tri, k]][:, [0, 2]] for k in range(3)]; x = top[q][:, [0, 2]]
        v0, v1, v2 = b - a, c - a, x - a; det = v0[:, 0] * v1[:, 1] - v1[:, 0] * v0[:, 1]; det[abs(det) < 1e-12] = 1e-12; w1 = (v2[:, 0] * v1[:, 1] - v1[:, 0] * v2[:, 1]) / det; w2 = (v0[:, 0] * v2[:, 1] - v2[:, 0] * v0[:, 1]) / det
        uv = U[F[tri, 0]] * (1 - w1 - w2)[:, None] + U[F[tri, 1]] * w1[:, None] + U[F[tri, 2]] * w2[:, None]
        for m in np.unique(M[tri]):
            k = M[tri] == m; im = np.asarray(image(material(j, m)["tex"]).convert("RGBA").resize((1024, 1024), Image.BOX)).astype(float) / 255; e = (uv[k] % 1 * 1024).astype(int) % 1024; px = im[e[:, 1], e[:, 0]]
            alpha = px[:, 3] if im[..., 3].min() < .5 else np.ones(k.sum())
            if "markings" in pattern: alpha = alpha * np.clip(px[:, :3].max(1) * 2.2 - .5, 0, 1)
            alpha = (alpha * strength)[:, None]; picture[q[k]] = picture[q[k]] * (1 - alpha) + linear(px[:, :3]) * alpha
    G = 512; s = P[F[~flat]]; g = (np.arange(G) + .5) / G; ax, az = np.meshgrid(X0 + g * (X1 - X0), Z0 + g * (Z1 - Z0)); solid = F[~flat & ~wire]
    ao = shade(P, N, solid, np.c_[ax.ravel(), np.full(G * G, .04), az.ravel()], np.tile([0., 1., 0.], (G * G, 1)), 9.0).reshape(G, G)
    ao = np.asarray(Image.fromarray(ao.astype("f4")).resize((PIXELS, PIXELS), Image.BICUBIC)).clip(.12, 1)
    picture = (srgb((picture.reshape(PIXELS, PIXELS, 3) * ao[..., None] ** 1.2).clip(0, 1)) * 255).astype(np.uint8)
    os.makedirs(OUT, exist_ok=True); Image.fromarray(picture).save(os.path.join(OUT, "ground.jpg"), quality=88)
    im = image(material(j, names.index("barbwire"))["tex"]).convert("RGBA").resize((512, 256), Image.LANCZOS); im.save(os.path.join(OUT, "wire.png"), optimize=True)
    for f in ("ground.jpg", "wire.png"): 
        if not os.path.exists(os.path.join(OUT, f + ".import")): open(os.path.join(OUT, f + ".import"), "w").write(IMPORT)

    # ---------------------------------------------------------------- everything that stands on it
    t = ~flat; F, M, big, wire = F[t], M[t], big[t], wire[t]; tri = P[F]; area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    clear = {}
    for m in np.unique(M):
        a = np.asarray(image(material(j, m)["tex"]).convert("RGBA").resize((256, 256), Image.BOX))[..., 3]; c = U[F[M == m]]; c = c - np.floor(c.mean(1, keepdims=True)); w = np.random.default_rng(0).dirichlet((1, 1, 1), 24)
        q = np.einsum("wk,tkc->twc", w, c) % 1; share = ((a[(q[..., 1] * 256).astype(int) % 256, (q[..., 0] * 256).astype(int) % 256] < 128).mean(1) * area[M == m]).sum() / area[M == m].sum()
        if share > .12 and m != names.index("barbwire"): clear[m] = "badge"
    print("see-through:", [names[m] for m in clear])
    solid_ = ~wire; color, rough, corner = atlas(j, image, U, F[solid_], M[solid_], area[solid_], clear, 2048); full = np.zeros((len(F), 3, 2)); full[solid_] = corner; full[wire] = U[F[wire]]
    rough[..., 1] = np.maximum(rough[..., 1], 190); Image.fromarray(color).save(os.path.join(OUT, "base_color.png"), optimize=True)
    if not os.path.exists(os.path.join(OUT, "base_color.png.import")): open(os.path.join(OUT, "base_color.png.import"), "w").write(IMPORT)
    n = len(F); P2, N2, U2, F2, C = tri.reshape(-1, 3), N[F].reshape(-1, 3), full.reshape(-1, 2), np.arange(n * 3).reshape(-1, 3), np.repeat(M, 3); middle = tri.mean(1)
    ground = np.array([[X0, 0, Z0], [X1, 0, Z0], [X1, 0, Z1], [X0, 0, Z1]], float); see = np.isin(M, list(clear)); nodes = []
    def add(name, q, m, target):
        if not q.any(): return
        p, nn, u, f = reduce_(P2, N2, U2, C, F2[q], target, .00005, .02); a = shade(np.vstack([P2, ground]), None, np.vstack([F2[~wire], [[n * 3, n * 3 + 2, n * 3 + 1], [n * 3, n * 3 + 3, n * 3 + 2]]]), p, nn, 3.0) if m != 2 else np.ones(len(p))
        nodes.append((name, np.zeros(3), [(turned(p), turned(nn), u, .35 + .65 * np.clip(a * 1.25, 0, 1), f, m)])); print(name, q.sum(), "->", len(f))
    nodes.append(("ground", np.zeros(3), [(turned(ground), np.tile([0., 1, 0], (4, 1)), np.array([[0, 0], [1, 0], [1, 1], [0, 1.]]), np.ones(4), np.array([[0, 2, 1], [0, 3, 2]]), 3)]))
    for a, half in ((0, middle[:, 2] < 0), (1, middle[:, 2] >= 0)):
        add("big_%d" % a, half & big & ~wire & ~see, 0, 10**6); add("small_%d" % a, half & ~big & ~wire & ~see, 0, 10**6)
    add("clear", see, 1, 2500); add("wire", wire, 2, 3800)
    tex = lambda name, i, **more: dict(name=name, pbrMetallicRoughness=dict(baseColorTexture=dict(index=i), metallicFactor=0., roughnessFactor=.9), **more)
    write_glb(os.path.join(OUT, "base.glb"), nodes, [tex("base", 0), tex("clear", 0, alphaMode="MASK", alphaCutoff=.5, doubleSided=True), tex("wire", 1, alphaMode="MASK", alphaCutoff=.45, doubleSided=True), tex("ground", 2)], pictures=["base_color.png", "wire.png", "ground.jpg"])

    # what one bumps into: the outline is enough
    label = islands(P, F); lo, hi = boxes(P, F, label); thick = (hi - lo).max(1) > .7; q = thick[label]
    p, _, _, f = reduce_(P2, N2 * 0 + [0, 1, 0], U2 * 0, C * 0, F2[q], 5500, .001, .12); print("solid", len(f)); turned(p[f].reshape(-1, 3)).astype("<f4").tofile(os.path.join(OUT, "solid.bin"))

if __name__ == "__main__": main(sys.argv[1])
