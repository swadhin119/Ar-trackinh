"""Builds characters/hero/hero.glb: a rigged, animated, realistic human.

Inputs (not in this repo, see ../CREDITS.md for where they come from):
  --mh    MakeHuman checkout          (base mesh, body shapes, skeleton; CC0)
  --data  ara3d-data "assets" folder  (clothes, hair, eyes, textures; CC0)
  --cmu   cmu-mocap checkout          (BVH motion capture)

Run:  pip install bpy pillow numpy
      python3 tools/build_hero.py --mh ... --data ... --cmu ...
With  --wardrobe  it makes only the hero's other clothes and hair.
With  --emotes  it makes only the dances and gestures: characters/hero/emotes.bin, read by characters/hero/emotes.gd.
With  --person NAME  it makes one of the people of tools/people.py instead: characters/people/NAME.glb and .png.

MakeHuman and BVH space are both Y up, facing +Z, character's left = +X. All maths
happens there, in metres; conversion to Blender's Z up is done when creating objects.
"""
import argparse, json, os, re, struct, subprocess, sys, zlib
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ap = argparse.ArgumentParser()
for a in ("mh", "data", "cmu"):
    ap.add_argument("--" + a, required=True)
ap.add_argument("--person", help="one of tools/people.py instead of the hero")
ap.add_argument("--wardrobe", action="store_true", help="other clothes and hair for the hero: characters/hero/wardrobe/*.glb")
ap.add_argument("--emotes", action="store_true", help="dances and gestures: characters/hero/emotes.bin")
args = ap.parse_args()
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "characters", "hero")
MHD = os.path.join(args.mh, "makehuman", "data")

# ---------------------------------------------------------------- look of the hero
SHAPE = {
    # face / ancestry blend
    "macrodetails/caucasian-male-young": .50,
    "macrodetails/asian-male-young": .15,
    "macrodetails/african-male-young": .35,
    # athletic, not bodybuilder
    "macrodetails/universal-male-young-averagemuscle-averageweight": .75,
    "macrodetails/universal-male-young-maxmuscle-averageweight": .25,
    "macrodetails/height/male-young-averagemuscle-averageweight-maxheight": .02,
    "macrodetails/proportions/male-young-averagemuscle-averageweight-idealproportions": .7,
}
EXPRESSIONS = {
    "blink_L": ["eye-left-closure"], "blink_R": ["eye-right-closure"],
    "smile": ["mouth-corner-puller"], "mouth_open": ["mouth-open"],
    "brows_up": ["eyebrows-left-up", "eyebrows-right-up"],
    "brows_down": ["eyebrows-left-down", "eyebrows-right-down"],
}
PARTS = [  # pack, mesh name, material name, textures copied as <name>[_normal]
    ("outfit_male_casualsuit05", "Outfit", "outfit"),
    ("shoes_shoes04", "Shoes", "shoes"),
    ("hair_short04", "Hair", "hair"),
    ("eyes_high-poly", "Eyes", "eyes"),
    ("eyebrows_eyebrow010", "Eyebrows", "eyebrows"),
    ("eyelashes_eyelashes02", "Eyelashes", "eyelashes"),
    ("teeth_teeth_base", "Teeth", "teeth"),
    ("tongue_tongue01", "Tongue", "tongue"),
]
# name -> pack; what the hero can wear instead
CLOTHES = {"tshirt": "outfit_male_casualsuit06", "shirt": "outfit_male_casualsuit03", "sweater": "outfit_male_casualsuit01", "suit": "outfit_male_elegantsuit01"}
HAIRS = {"short": "hair_short01", "side": "hair_short02", "curly": "hair_short03", "afro": "hair_afro01", "long": "hair_long01"}
PERSON = args.person
if PERSON:
    from people import PEOPLE, TAN
    SHAPE, SKIN, OUTFIT, SHOES, HAIR, HAIR_COLOR, CLOTH = PEOPLE[PERSON]; EXPRESSIONS = {}; OUT = os.path.join(HERE, "..", "characters", "people"); os.makedirs(OUT, exist_ok=True)
    PARTS = [("outfit_" + OUTFIT, "Outfit", "outfit"), ("shoes_" + SHOES, "Shoes", "shoes"), (HAIR, "Hair", "hair"), ("eyes_low-poly", "Eyes", "eyes"), ("eyebrows_eyebrow010", "Eyebrows", "eyebrows")]

# ---------------------------------------------------------------- loading
DT = {"Uint32Array": "u4", "Uint16Array": "u2", "Uint8Array": "u1", "Float32Array": "f4",
      "Int32Array": "i4", "Int16Array": "i2", "Int8Array": "i1"}

def load_pack(name):
    d = open(os.path.join(args.data, "proxies", name + ".pack"), "rb").read()
    if d[:2] == b"\x1f\x8b":
        d = zlib.decompress(d, 31)
    n = struct.unpack("<I", d[4:8])[0]
    head, base = json.loads(d[8:8 + n]), (8 + n + 3) // 4 * 4
    return head["meta"], {a["name"]: np.frombuffer(d, DT[a["type"]], a["length"], base + a["offset"])
                          for a in head["arrays"]}

def load_target(name):
    out = np.zeros_like(BASE)
    with open(os.path.join(MHD, "targets", name + ".target")) as f:
        for line in f:
            p = line.split()
            if len(p) == 4 and p[0] != "#":
                out[int(p[0])] = [float(x) for x in p[1:]]
    return out

verts, uvs, faces, faceuv, group = [], [], [], [], None
for line in open(os.path.join(MHD, "3dobjs", "base.obj")):
    p = line.split()
    if not p: continue
    if p[0] == "v": verts.append([float(x) for x in p[1:4]])
    elif p[0] == "vt": uvs.append([float(x) for x in p[1:3]])
    elif p[0] == "g": group = p[1]
    elif p[0] == "f" and group == "body":
        c = [q.split("/") for q in p[1:]]
        faces.append([int(q[0]) - 1 for q in c]); faceuv.append([int(q[1]) - 1 for q in c])
BASE = np.array(verts); uvs = np.array(uvs)
print("base", BASE.shape, "body faces", len(faces))

body = BASE.copy()
for n, w in SHAPE.items():
    body += w * load_target(n)
expr = {k: sum(load_target("expression/units/caucasian/" + t) for t in v) for k, v in EXPRESSIONS.items()}

def fit(meta, arr, base):
    """MakeHuman proxy fitting: barycentric on three base vertices plus a scaled offset."""
    r = arr["refs"].reshape(-1, 3); w = arr["weights"].reshape(-1, 3, 1); o = arr["offsets"]
    p = (base[r] * w).sum(1)
    if len(o):
        s = np.array([abs(base[int(a), i] - base[int(b), i]) / d for i, (a, b, d) in enumerate(meta["scale"])]) \
            if meta.get("scale") else np.ones(3)
        p = p + o.reshape(-1, 3) * s
    return p

parts = [(load_pack(p), mesh, mat) for p, mesh, mat in PARTS]
fitted = [fit(m, a, body) for (m, a), _, _ in parts]
SCALE = 0.1                                             # decimetres -> metres
ground = min(f[:, 1].min() for f, p in zip(fitted, parts) if p[1] in ("Shoes", "Outfit"))
off = np.array([0, -ground, 0])
def M(p): return (p + off) * SCALE

# ---------------------------------------------------------------- skeleton
# Humanoid names (Godot's SkeletonProfileHumanoid), so any humanoid clip can be retargeted later.
rig = json.load(open(os.path.join(MHD, "rigs", "default.mhskel")))
weights = json.load(open(os.path.join(MHD, "rigs", "default_weights.mhw")))["weights"]
def joint(n): return M(body[rig["joints"][n]].mean(0)[None])[0]
def head(b): return joint(rig["bones"][b]["head"])
def tail(b): return joint(rig["bones"][b]["tail"])

BONES = {}   # name -> (parent, head, tail, [MakeHuman bones merged into it])
def bone(n, parent, h, t, src): BONES[n] = (parent, head(h), tail(t), src)
bone("Hips", None, "root", "root", ["root"])
bone("Spine", "Hips", "spine05", "spine05", ["spine05"])
bone("Chest", "Spine", "spine04", "spine03", ["spine04", "spine03"])
bone("UpperChest", "Chest", "spine02", "spine01", ["spine02", "spine01"])
bone("Neck", "UpperChest", "neck01", "neck03", ["neck01", "neck02", "neck03"])
bone("Head", "Neck", "head", "head", ["head"])
if not PERSON: bone("Jaw", "Head", "jaw", "jaw", ["jaw"])
for s, S in (("L", "Left"), ("R", "Right")):
    if not PERSON: bone(S + "Eye", "Head", "eye." + s, "eye." + s, ["eye." + s])
    bone(S + "Shoulder", "UpperChest", "clavicle." + s, "clavicle." + s, ["clavicle." + s, "shoulder01." + s])
    bone(S + "UpperArm", S + "Shoulder", "upperarm01." + s, "upperarm02." + s, ["upperarm01." + s, "upperarm02." + s])
    bone(S + "LowerArm", S + "UpperArm", "lowerarm01." + s, "lowerarm02." + s, ["lowerarm01." + s, "lowerarm02." + s])
    bone(S + "Hand", S + "LowerArm", "wrist." + s, "wrist." + s, ["wrist." + s] + [f"metacarpal{i}.{s}" for i in range(1, 5)])
    for i, f in enumerate(() if PERSON else ("Thumb", "Index", "Middle", "Ring", "Little"), 1):
        par = S + "Hand"
        for j, seg in enumerate(("Metacarpal", "Proximal", "Distal") if i == 1 else ("Proximal", "Intermediate", "Distal"), 1):
            b = f"finger{i}-{j}.{s}"
            bone(S + f + seg, par, b, b, [b]); par = S + f + seg
    bone(S + "UpperLeg", "Hips", "upperleg01." + s, "upperleg02." + s, ["pelvis." + s, "upperleg01." + s, "upperleg02." + s])
    bone(S + "LowerLeg", S + "UpperLeg", "lowerleg01." + s, "lowerleg02." + s, ["lowerleg01." + s, "lowerleg02." + s])
    bone(S + "Foot", S + "LowerLeg", "foot." + s, "foot." + s, ["foot." + s])
    bone(S + "Toes", S + "Foot", "toe3-1." + s, "toe3-3." + s, [])
NAMES = list(BONES); BI = {n: i for i, n in enumerate(NAMES)}
for n in ("LeftHand", "RightHand"):  # point hands at the middle finger rather than the wrist stub
    p, h, t, src = BONES[n]; BONES[n] = (p, h, BONES[n[:-4] + "MiddleProximal"][1] if not PERSON else head("finger3-1." + n[0]), src)
for n in ("LeftFoot", "RightFoot"):
    p, h, t, src = BONES[n]; BONES[n] = (p, h, BONES[n[:-4] + "Toes"][1], src)

src2bone = {s: n for n, v in BONES.items() for s in v[3]}
def owner(b):
    m = re.match(r"toe\d-\d\.([LR])", b)
    if m: return ("Left" if m[1] == "L" else "Right") + "Toes"
    if b.startswith("tongue") or b == "special04": return "Head" if PERSON else "Jaw"
    while b not in src2bone: b = rig["bones"][b]["parent"]
    return src2bone[b]
# lower-lip/chin helper bones hang off the jaw, upper face ones off the head
W = np.zeros((len(BASE), len(NAMES)))
for b, lst in weights.items():
    for v, w in lst: W[v, BI[owner(b)]] += w

def norm4(w):
    idx = np.argsort(-w, 1)[:, 4:]
    w = w.copy(); np.put_along_axis(w, idx, 0, 1); w[w < .004] = 0
    s = w.sum(1, keepdims=True); bad = s[:, 0] < 1e-6; w[bad, BI["Head"]] = 1; s[bad] = 1
    return w / s

# ---------------------------------------------------------------- motion capture
def rot(axis, a):
    c, s = np.cos(a), np.sin(a); z, o = np.zeros_like(a), np.ones_like(a)
    m = {"X": [o, z, z, z, c, -s, z, s, c], "Y": [c, z, s, z, o, z, -s, z, c], "Z": [c, -s, z, s, c, z, z, z, o]}[axis]
    return np.stack(m, -1).reshape(a.shape + (3, 3))

def read_bvh(clip):
    path = f"data/{int(clip.split('_')[0]):03d}/{clip}.bvh"
    txt = subprocess.run(["git", "-C", args.cmu, "show", "HEAD:" + path], capture_output=True, text=True, check=True).stdout
    hier, motion = txt.split("MOTION")
    J, stack, cur, end = [], [], None, False
    for line in hier.splitlines():
        p = line.split()
        if not p: continue
        if p[0] in ("ROOT", "JOINT"): J.append(dict(name=p[1], parent=stack[-1] if stack else None)); cur = len(J) - 1; end = False
        elif p[0] == "End": end = True
        elif p[0] == "{": stack.append(cur)
        elif p[0] == "}": stack.pop()
        elif p[0] == "OFFSET" and not end: J[cur]["off"] = np.array([float(x) for x in p[1:]])
        elif p[0] == "CHANNELS": J[cur]["ch"] = p[2:]
    data = np.array([[float(x) for x in l.split()] for l in motion.strip().splitlines()[2:]])
    R, P, c = {}, {}, 0
    for j in J:
        m, t = np.eye(3)[None], np.broadcast_to(j["off"], (len(data), 3)).copy()
        for ch in j["ch"]:
            if ch.endswith("position"): t[:, "XYZ".index(ch[0])] = data[:, c]
            else: m = m @ rot(ch[0], np.radians(data[:, c]))
            c += 1
        if j["parent"] is None: R[j["name"]], P[j["name"]] = np.broadcast_to(m, (len(data), 3, 3)), t
        else:
            q = J[j["parent"]]["name"]
            P[j["name"]] = P[q] + np.einsum("nij,nj->ni", R[q], t); R[j["name"]] = R[q] @ m
    return R, P

def swing(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)

MAP = {"Hips": "Hips", "Spine": "LowerBack", "Chest": "Spine", "UpperChest": "Spine1", "Neck": "Neck1", "Head": "Head"}
for S in ("Left", "Right"):
    MAP |= {S + "Shoulder": S + "Shoulder", S + "UpperArm": S + "Arm", S + "LowerArm": S + "ForeArm", S + "Hand": S + "Hand",
            S + "UpperLeg": S + "UpLeg", S + "LowerLeg": S + "Leg", S + "Foot": S + "Foot", S + "Toes": S + "ToeBase"}
DIRS = {}
for S in ("Left", "Right"):
    DIRS |= {S + "UpperArm": (S + "Arm", S + "ForeArm"), S + "LowerArm": (S + "ForeArm", S + "Hand"), S + "Hand": (S + "ForeArm", S + "Hand"),
             S + "UpperLeg": (S + "UpLeg", S + "Leg"), S + "LowerLeg": (S + "Leg", S + "Foot")}
LEG = sum(np.linalg.norm(BONES["Left" + a][1] - BONES["Left" + b][1]) for a, b in (("UpperLeg", "LowerLeg"), ("LowerLeg", "Foot")))
HIP0 = BONES["Hips"][1]

def retarget(clip):
    """Per frame: world delta rotation from rest for every bone, and the hip position."""
    R, P = read_bvh(clip)
    leg = np.linalg.norm(P["LeftUpLeg"][0] - P["LeftLeg"][0]) + np.linalg.norm(P["LeftLeg"][0] - P["LeftFoot"][0])
    k = LEG / leg
    D = {}
    for b, s in MAP.items():
        d = R[s][1:] @ R[s][0].T
        if b in DIRS:
            a, c = DIRS[b]
            rest = BONES[b][2] - BONES[b][1]
            if b.endswith("Leg") : rest = BONES[b.replace("Upper", "Lower") if "Upper" in b else b[:-8] + "Foot"][1] - BONES[b][1]
            d = d @ swing(rest, P[c][0] - P[a][0])
        D[b] = d
    hips = P["Hips"][1:] * k
    # face along +Z
    f = D["Hips"][:, :, 2].mean(0) if np.ptp(hips[:, [0, 2]], 0).max() < 1 else hips[-1] - hips[0]
    Y = rot("Y", np.array(-np.arctan2(f[0], f[2])))
    D = {b: Y @ d for b, d in D.items()}
    for b, a in (("Neck", 4), ("Head", 9)):                 # CMU's neutral pose holds the chin too high
        D[b] = D[b] @ rot("X", np.radians(np.array(float(a))))
    return D, hips @ Y.T

def fk(D, hips):
    pos, full = {}, {}
    for n, (p, h, t, _) in BONES.items():
        full[n] = D.get(n, full.get(p))
        pos[n] = hips if p is None else pos[p] + np.einsum("nij,j->ni", full[p], h - BONES[p][1])
    return pos, full

def sole(D, hips):
    """Lowest shoe point per frame, using heel/toe points measured on the rest pose."""
    pos, full = fk(D, hips); out = []
    for S in ("Left", "Right"):
        a = BONES[S + "Foot"][1]; t = BONES[S + "Toes"][1]
        heel = np.array([a[0], 0, a[2] - .05]) - a
        out.append((pos[S + "Foot"] + full[S + "Foot"] @ heel)[:, 1])
        out.append((pos[S + "Toes"] + full[S + "Toes"] @ (np.array([t[0], 0, t[2]]) - t))[:, 1])
    return np.array(out)

def ortho(m):
    u, _, v = np.linalg.svd(m); return u @ v

def cut_loop(D, hips, lo, hi, start=0, stop=None, blend=.2):
    """Best-matching loop of lo..hi frames; the tail is cross-faded into the frames before the start."""
    stop = stop or len(hips); feat = np.concatenate([D[b].reshape(len(hips), 9) for b in MAP if b not in ("LeftHand", "RightHand")], 1)
    feat = np.concatenate([feat, np.gradient(feat, axis=0) * 8], 1)
    best = (1e9,)
    for T in range(lo, min(hi, stop - start - 1)):
        pad = int(T * blend)
        for i in range(start + pad, stop - T, 2):
            e = np.abs(feat[i] - feat[i + T]).mean()
            if e < best[0]: best = (e, i, T)
    e, i, T = best; pad = int(T * blend)
    print(f"   loop start {i} length {T} ({T/120:.2f}s) error {e:.4f}")
    seg = np.arange(i, i + T); w = np.zeros(T); w[T - pad:] = .5 - .5 * np.cos(np.linspace(0, np.pi, pad))
    vel = (hips[i + T] - hips[i]) / T
    h = hips - vel * np.arange(len(hips))[:, None] * [1, 1, 1]
    H = h[seg] * (1 - w[:, None]) + h[seg - T if i >= T else np.maximum(seg - T, 0)] * w[:, None]
    O = {b: ortho(d[seg] * (1 - w[:, None, None]) + d[np.maximum(seg - T, 0)] * w[:, None, None]) for b, d in D.items()}
    return O, H, abs(vel[2]) * 120, T / 120

def resample(D, hips, n, closed):
    N = len(hips); t = np.arange(n) * N / n if closed else np.linspace(0, N - 1, n)
    a = np.floor(t).astype(int); f = t - a; b = (a + 1) % N if closed else np.minimum(a + 1, N - 1)
    return ({k: ortho(d[a] * (1 - f)[:, None, None] + d[b] * f[:, None, None]) for k, d in D.items()},
            hips[a] * (1 - f)[:, None] + hips[b] * f[:, None])

def plant(D, hips, per_frame=False):
    hips = hips.copy(); hips[:, [0, 2]] += HIP0[[0, 2]] - hips[:, [0, 2]].mean(0)
    low = sole(D, hips).min(0)
    hips[:, 1] -= low if per_frame else np.percentile(low, 10)
    return hips

def stand(D, hips):
    """Two-bone IK that keeps both shoes flat on the floor, for clips where the feet should not leave it."""
    D = dict(D); hips = hips.copy(); hips[:, 1] -= .015                 # soft knees so both legs can reach
    pos, full = fk(D, hips)
    for S in ("Left", "Right"):
        a, k, f = (S + x for x in ("UpperLeg", "LowerLeg", "Foot"))
        l1, l2 = np.linalg.norm(BONES[k][1] - BONES[a][1]), np.linalg.norm(BONES[f][1] - BONES[k][1])
        goal = pos[f].copy(); goal[:] = goal.mean(0); goal[:, 1] = BONES[f][1][1]
        yaw = full[f][:, :, 2].mean(0); flat = rot("Y", np.array(np.arctan2(yaw[0], yaw[2])))
        for i in range(len(hips)):
            A = pos[a][i]; v = goal[i] - A; d = min(np.linalg.norm(v), (l1 + l2) * .9995); v = v / np.linalg.norm(v)
            pole = pos[k][i] - A + np.array([0, 0, .05]); pole -= v * (pole @ v); pole /= np.linalg.norm(pole)
            c = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d); K = A + l1 * (v * c + pole * np.sqrt(max(0, 1 - c * c)))
            if i == 0: D[a], D[k] = D[a].copy(), D[k].copy()
            D[a][i] = swing(full[a][i] @ (BONES[k][1] - BONES[a][1]), K - A) @ full[a][i]
            D[k][i] = swing(full[k][i] @ (BONES[f][1] - BONES[k][1]), A + v * d - K) @ full[k][i]
        D[f] = np.repeat(flat[None], len(hips), 0); D[S + "Toes"] = D[f]
    return D, hips

# name: clip, from, to (seconds), does it go round
EMOTES = {
    "wave": ("113_27", .2, 2.6, 0), "bow": ("111_02", .4, 3.4, 0), "shrug": ("141_21", .3, 2.1, 0), "laugh": ("13_14", 0, 6, 0), "backflip": ("87_04", .5, 1.75, 0),
    "chicken": ("143_34", .1, 6.3, 1), "twist": ("141_12", .8, 4.2, 1), "macarena": ("143_35", .7, 9.8, 1), "charleston": ("93_03", .3, 3.4, 1), "hiphop": ("111_05", .3, 7.4, 1),
    "robot": ("120_21", 8.7, 20, 1), "moonwalk": ("90_32", .4, 5.8, 1), "russian": ("90_30", 4.6, 9.8, 1), "salsa": ("60_01", 1, 17.5, 1), "bollywood": ("94_08", .5, 21, 1),
    "bharatanatyam": ("94_03", .5, 26, 1), "breakdance": ("85_14", .6, 23.5, 1), "exercise": ("13_29", 1, 16, 1), "drums": ("79_18", .9, 5.6, 1), "sit": ("82_05", 1, 12, 1), "phone": ("80_25", 3.2, 6.7, 1), "swim": ("125_02", 0, 99, 1),
    "kick": ("143_24", 4.5, 5.75, 0), "punch": ("02_05", 2.2, 3.5, 0), "open": ("02_05", 2.3, 3.4, 0)}
if args.emotes:
    import bpy
    from mathutils import Matrix
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "hero.glb"))
    arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    CC = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float); REST = {b.name: CC.T @ np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    names = list(MAP); blob, about = b"", {}
    for name, (clip, t0, t1, closed) in EMOTES.items():
        D, h = retarget(clip)
        if name == "swim":                               # lies in the water, his head towards +Z; the best round trip of one stroke
            z = D["Hips"][:, :, 1].mean(0); Y = rot("X", np.array(-.24)) @ rot("Y", np.array(-np.arctan2(z[0], z[2]))); D = {k: Y @ d for k, d in D.items()}; h = h @ Y.T
            D, h, _, _ = cut_loop(D, h, 130, 300, 150); h = h * [0, 1, 0] + HIP0 * [1, 0, 1]; h[:, 1] += 1 - h[:, 1].mean(); t1, closed = 99, 2
        if name == "open":                               # reaches for the handle of a car's door, slower and lower than a punch
            low = rot("X", np.array(.62)); D = {k: low @ d if k in ("RightUpperArm", "RightLowerArm", "RightHand") else d for k, d in D.items()}
        a, b = int(t0 * 120), min(int(t1 * 120), len(h) - 1); pad = 48 if closed == 1 else 0
        b += closed == 2
        f = D["Hips"][a:a + 60, :, 2].mean(0) if name not in ("phone", "swim") else D["Hips"][:, :, 2].mean(0) if name == "phone" else np.array([0, 0, 1]); Y = rot("Y", np.array(-np.arctan2(f[0], f[2]))); D = {k: Y @ d for k, d in D.items()}; h = h @ Y.T
        far = np.pad(h[:, [0, 2]], ((120, 120), (0, 0)), "edge"); c = np.cumsum(np.vstack([np.zeros(2), far]), 0); h[:, [0, 2]] -= (c[240:] - c[:-240])[:len(h)] / 240      # stays on the spot, but sways
        h[:, [0, 2]] += HIP0[[0, 2]]
        w = np.clip((np.arange(a, b) - (b - pad)) / max(pad, 1), 0, 1); w = w * w * (3 - 2 * w); j = np.clip(np.arange(a, b) - (b - a), 0, None)
        if closed == 1:                                  # the end runs into what comes before the start
            D = {k: ortho(d[a:b] * (1 - w)[:, None, None] + d[j] * w[:, None, None]) for k, d in D.items()}; h = h[a:b] * (1 - w)[:, None] + h[j] * w[:, None]
        else: D = {k: d[a:b] for k, d in D.items()}; h = h[a:b].copy()
        n = round((b - a) / 120 * 15 * (1.25 if name == "open" else 1)); D, h = resample(D, h, n, bool(closed)); low = np.minimum(sole(D, h).min(0), fk(D, h)[0]["Hips"][:, 1] - .1)
        h[:, 1] -= np.percentile(low, 12) if closed < 2 else 0; pos, full = fk(D, h); q = np.zeros((n, len(names), 4))
        for i, bone in enumerate(names):
            up = BONES[bone][0]
            for k in range(n):
                m = full[bone][k] @ REST[bone]
                if up: m = (full[up][k] @ REST[up]).T @ m
                r = Matrix(m.tolist()).to_quaternion(); q[k, i] = (r.x, r.y, r.z, r.w)
                if k and q[k, i] @ q[k - 1, i] < 0: q[k, i] *= -1
        about[name] = dict(at=len(blob), frames=n, loop=bool(closed)); blob += np.round(q * 32767).astype("<i2").tobytes() + h.astype("<f4").tobytes(); print(name, n / 15, "s", "height", h[:, 1].min().round(2), h[:, 1].max().round(2))
    head = json.dumps(dict(rate=15, bones=names, clips=about)).encode()
    open(os.path.join(OUT, "emotes.bin"), "wb").write(struct.pack("<I", len(head)) + head + blob); sys.exit()

CLIPS, INFO = {}, {}
print("idle"); D, h = retarget("40_10")
D, h, _, dur = cut_loop(D, h, 600, 900, blend=.25)
f = D["Hips"][:, :, 2].mean(0); Y = rot("Y", np.array(-np.arctan2(f[0], f[2])))   # the actor turns around while waiting
D, h = {b: Y @ d for b, d in D.items()}, h @ Y.T
D, h = resample(D, h, round(dur * 30), True); CLIPS["idle"] = (*stand(D, plant(D, h, True)), dur)
for name, clip, lo, hi in (("walk", "35_01", 100, 160), ("jog", "35_17", 70, 100), ("sprint", "16_46", 60, 90))[:2 if PERSON else 3]:
    print(name); D, h = retarget(clip); D, h, speed, dur = cut_loop(D, h, lo, hi)
    # start each cycle when the left foot is furthest forward, so gaits blend in phase
    pos, _ = fk(D, h); s = int(np.argmax(pos["LeftFoot"][:, 2] - pos["RightFoot"][:, 2]))
    D = {b: np.roll(d, -s, 0) for b, d in D.items()}; h = np.roll(h, -s, 0)
    D, h = resample(D, h, 30, True)          # every gait cycle is exactly one second; the game sets the rate
    CLIPS[name] = (D, plant(D, h), 1.0); INFO[name] = dict(speed=round(float(speed), 3), stride=round(float(speed * dur), 3))
if not PERSON:
    print("jump"); D, h = retarget("16_01")
    low = sole(D, h).min(0); low -= np.percentile(low, 10); top = int(np.argmax(low))
    up = top - int(np.argmax(low[top::-1] < .03)); down = top + int(np.argmax(low[top:] < .03))
    print("   takeoff", up, "apex", top, "landing", down, "of", len(h), "height", low[top])
    def piece(a, b, air):
        d = {k: v[a:b] for k, v in D.items()}; q = h[a:b].copy(); q[:, [0, 2]] = HIP0[[0, 2]]
        if air: q[:, 1] = HIP0[1]                # physics moves the body in the air
        else: q[:, 1] -= sole(d, q).min(0)
        n = max(2, round((b - a) / 4)); d, q = resample(d, q, n, False); return d, q, n / 30
    CLIPS["jump"] = piece(up - 6, top, True)
    CLIPS["fall"] = tuple([{k: np.repeat(v[top:top + 1], 2, 0) for k, v in D.items()}, np.repeat(HIP0[None], 2, 0), 1 / 15])
    CLIPS["land"] = piece(down, min(down + 70, len(h)), False)
print("die"); D, h = retarget("139_18")           # somebody gets up from the ground: backwards and quicker, he falls
t = np.linspace(0, 1, 36); i = np.interp(t, [0, .3, .62, .8, 1], [846, 560, 330, 150, 60]).astype(int)
D = {b: d[i] for b, d in D.items()}; h = h[i]; f = D["Hips"][0][:, 2]; Y = rot("Y", np.array(-np.arctan2(f[0], f[2]))); D = {b: Y @ d for b, d in D.items()}; h = h @ Y.T; h[:, [0, 2]] += HIP0[[0, 2]] - h[0, [0, 2]]
low = sole(D, h).min(0); h[:, 1] -= np.where(t < .3, low, np.interp(t, [.3, .6], [low[t < .3][-1], np.percentile(low, 5)])); CLIPS["die"] = (D, h, 1.2)
if not PERSON: json.dump(INFO, open(os.path.join(OUT, "gaits.json"), "w"), indent=1)
print(INFO)

# ---------------------------------------------------------------- Blender scene
import bpy
from mathutils import Matrix, Quaternion
C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)     # Y up -> Z up
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene; scene.render.fps = 30
arm = bpy.data.objects.new("Hero", bpy.data.armatures.new("Hero")); scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
for n, (p, h_, t_, _) in BONES.items():
    e = arm.data.edit_bones.new(n); e.head, e.tail = C @ h_, C @ t_
    if n in ("Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"):
        e.tail = e.head + type(e.head)((0, 0, max(.05, (C @ (t_ - h_))[2])))
    e.align_roll((0, -1, 0) if "Foot" not in n and "Toes" not in n else (0, 0, 1))
    if p: e.parent = arm.data.edit_bones[p]
bpy.ops.object.mode_set(mode="OBJECT")

def make(name, mat, co, fs, fuv, uv, w, keys):
    me = bpy.data.meshes.new(name); me.from_pydata((M(co) @ C.T).tolist(), [], fs)
    lay = me.uv_layers.new(name="UVMap"); lay.data.foreach_set("uv", uv[np.concatenate(fuv)].astype("f4").ravel())
    me.polygons.foreach_set("use_smooth", [True] * len(fs))
    me.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
    ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob); ob.parent = arm
    for i, n in enumerate(NAMES):
        nz = np.nonzero(w[:, i])[0]
        if len(nz):
            g = ob.vertex_groups.new(name=n)
            for v in nz: g.add([int(v)], float(w[v, i]), "REPLACE")
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    if keys:
        ob.shape_key_add(name="Basis")
        for k, pos in keys.items():
            sk = ob.shape_key_add(name=k, from_mix=False); sk.value = 0
            sk.data.foreach_set("co", (M(pos) @ C.T).astype("f4").ravel())
    me.validate(); return ob

hidden = np.zeros(len(BASE), bool)
for (m, a), mesh, _ in parts:
    if "deleteVerts" in a: hidden[a["deleteVerts"]] = True
keep = [i for i, f in enumerate(faces) if not hidden[f].all()]
used = np.unique(np.concatenate([faces[i] for i in keep])); remap = np.full(len(BASE), -1); remap[used] = np.arange(len(used))
if PERSON:                                  # everything in one mesh of few triangles, with one picture
    from PIL import Image
    from import_vehicles import reduce_, shade
    from scipy.spatial import cKDTree
    T = os.path.join(args.data, "textures"); pic = lambda f, w, h: np.asarray(Image.open(os.path.join(T, f)).convert("RGBA").resize((w, h), Image.LANCZOS)).astype(float) / 255
    tiles = {"skin": (0, 0, 512, 512), "outfit": (512, 0, 512, 512), "shoes": (1024, 0, 256, 256), "hair": (1024, 256, 256, 256), "eyes": (1280, 0, 128, 128), "eyebrows": (1280, 128, 128, 64)}; sheet = np.zeros((512, 1408, 4)); sheet[..., 3] = 1
    budget = {"skin": 1000, "outfit": 1050, "shoes": 160, "hair": 520 if HAIR[:3] == "hat" else 760, "eyes": 40, "eyebrows": 30}; got = []
    def add(mat, co, fs, fuv, uv, w, most=0):
        x, y, tw, th = tiles[mat]; tri = [(f[0], f[i], f[i + 1]) for f in fs for i in range(1, len(f) - 1)]; tuv = [(f[0], f[i], f[i + 1]) for f in fuv for i in range(1, len(f) - 1)]; F = np.array(tri); P = M(co); n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); N = np.zeros_like(P); [np.add.at(N, F[:, c], n) for c in range(3)]; N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        U = uv[np.array(tuv)].reshape(-1, 2); k = np.arange(len(F) * 3).reshape(-1, 3); p, nn, u, f = reduce_(P[F].reshape(-1, 3), N[F].reshape(-1, 3), U, np.zeros(len(U)), k, most or budget[mat], .002, .006 if most > 1000 else .02 if mat != "hair" else .03, .8 if most > 1000 else .35) if len(F) > (most or budget[mat]) * 1.2 else (P[F].reshape(-1, 3), N[F].reshape(-1, 3), U, k)
        u = u % 1.0001; near = cKDTree(P).query(p)[1]; got.append((p, nn, np.c_[(x + 1 + u[:, 0] * (tw - 2)) / 1408, 1 - (y + 1 + (1 - u[:, 1]) * (th - 2)) / 512], f, norm4(w)[near], mat in ("hair", "eyebrows") and HAIR[:3] != "hat" or mat == "eyebrows")); print("   ", mat, len(F), "->", len(f))
    def put(mat, a): x, y, w, h = tiles[mat]; sheet[y:y + h, x:x + w] = a
    face = [W[faces[i]][:, [BI["Head"], BI["Neck"]]].sum() > 2 for i in keep]                   # the face gets most of it
    for q in (True, False): k = [i for i, f in zip(keep, face) if f == q]; add("skin", body, [faces[i] for i in k], [faceuv[i] for i in k], uvs, W, 1150 if q else 620)
    put("skin", pic("skin_%s.jpg" % SKIN, 512, 512) * [*TAN[PERSON], 1])
    for ((m, a), mesh, mat), co in zip(parts, fitted):
        ends = np.cumsum(a["faceSizes"].astype(int))[:-1]; r = a["refs"].reshape(-1, 3); w = (W[r] * np.clip(a["weights"].reshape(-1, 3, 1), 0, None)).sum(1)
        if mat == "hair": w = np.zeros_like(w); w[:, BI["Head"]] = 1
        add(mat, co, np.split(a["faceVerts"].astype(int), ends), np.split(a["faceUVs"].astype(int), ends), a["uvs"].reshape(-1, 2), w)
        src = {"eyes": "eyes_brown.png", "eyebrows": "eyebrows_eyebrow010.png"}.get(mat) or m["material"]["diffuse"]; q = pic(src, *tiles[mat][2:])
        if mat == "hair" and HAIR[:3] != "hat": g = q[..., :3].mean(2, keepdims=True); g = g / max(np.average(g, weights=q[..., 3:] + 1e-6), .02); q = np.dstack([(np.array(HAIR_COLOR) * (.35 + .65 * g)).clip(0, 1), q[..., 3:]])
        if mat == "outfit" and CLOTH == "camouflage":
            r_ = np.random.default_rng(4); z = [np.asarray(Image.fromarray(r_.random((k, k)).astype("f4")).resize((512, 512), Image.BICUBIC)) for k in (40, 34, 60)]; c = np.full((512, 512, 3), (.36, .37, .22)); c[z[0] > .58] = (.2, .25, .13); c[z[1] > .63] = (.27, .19, .12); c[z[2] > .78] = (.08, .08, .07); g = q[..., :3].mean(2, keepdims=True); q = np.dstack([(c * (.45 + .75 * g / g.mean())).clip(0, 1), q[..., 3:]])
        elif mat == "outfit" and CLOTH == "khaki": g = q[..., :3].mean(2, keepdims=True); q = np.dstack([(np.array((.5, .42, .27)) * (.5 + g) * (.35 + .65 * np.clip(g * 2, 0, 1))).clip(0, 1), q[..., 3:]])
        elif mat == "outfit" and CLOTH == "navy": g = q[..., :3].mean(2, keepdims=True); q = np.dstack([(np.array((.055, .07, .125)) * (.8 + .2 * np.clip(g / g.mean(), 0, 2))).clip(0, 1), q[..., 3:]])
        elif mat == "outfit": q = np.dstack([(q[..., :3] * np.array(CLOTH)).clip(0, 1), q[..., 3:]])
        if mat not in ("hair", "eyebrows") or HAIR[:3] == "hat" and mat == "hair": q[..., 3] = 1
        put(mat, q)
    # hair gets its own colour where it is clear, so that no light rim shows
    x, y, w, h = tiles["hair"]; q = sheet[y:y + h, x:x + w]; q[q[..., 3] < .3, :3] = q[q[..., 3] > .5, :3].mean(0)
    x, y, w, h = tiles["eyebrows"]; sheet[y:y + h, x:x + w, :3] = np.array(HAIR_COLOR if HAIR[:3] != "hat" else (.12, .09, .07)) * .9
    P = np.concatenate([g[0] for g in got]); o = np.cumsum([0] + [len(g[0]) for g in got]); allF = np.concatenate([g[3] + k for g, k in zip(got, o)]); me = None
    for cut in (False, True):
        q = [g for g in got if g[5] == cut]; k = np.cumsum([0] + [len(g[0]) for g in q]); p, nn, u, w = [np.concatenate([g[i] for g in q]) for i in (0, 1, 2, 4)]; f = np.concatenate([g[3] + a for g, a in zip(q, k)]); name = "Hair" if cut else "Body"
        me = bpy.data.meshes.new(name); me.from_pydata((p @ C.T).tolist(), [], f.tolist()); lay = me.uv_layers.new(name="UVMap"); lay.data.foreach_set("uv", u[f.ravel()].astype("f4").ravel()); me.polygons.foreach_set("use_smooth", [True] * len(f)); me.normals_split_custom_set((nn[f.ravel()] @ C.T).tolist())
        me.materials.append(bpy.data.materials.new("cut" if cut else "full")); ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob); ob.parent = arm
        for i, n in enumerate(NAMES):
            nz = np.nonzero(w[:, i])[0]
            if len(nz):
                g = ob.vertex_groups.new(name=n)
                for v in nz: g.add([int(v)], float(w[v, i]), "REPLACE")
        ob.modifiers.new("Armature", "ARMATURE").object = arm
    Image.fromarray((sheet * 255).round().clip(0, 255).astype("u1")).save(os.path.join(OUT, PERSON + ".png"), optimize=True)
    from import_vehicles import IMPORT; open(os.path.join(OUT, PERSON + ".png.import"), "w").write(IMPORT.replace("fix_alpha_border=false", "fix_alpha_border=true"))
else:
    make("Body", "skin", body[used], [remap[faces[i]].tolist() for i in keep], [faceuv[i] for i in keep], uvs,
         norm4(W[used]), {k: (body + d)[used] for k, d in expr.items()})
    for ((m, a), mesh, mat), co in zip(parts, fitted):
        ends = np.cumsum(a["faceSizes"].astype(int))[:-1]
        fs = [f.tolist() for f in np.split(a["faceVerts"].astype(int), ends)]; fu = np.split(a["faceUVs"].astype(int), ends)
        r = a["refs"].reshape(-1, 3); w = (W[r] * np.clip(a["weights"].reshape(-1, 3, 1), 0, None)).sum(1)
        if mesh == "Hair": w = np.zeros_like(w); w[:, BI["Head"]] = 1
        keys = {k: fit(m, a, body + d) for k, d in expr.items()} if mesh in ("Eyebrows", "Eyelashes", "Teeth", "Tongue") else None
        make(mesh, mat, co, fs, fu, a["uvs"].reshape(-1, 2), norm4(w), keys)

if args.wardrobe:
    from PIL import Image
    from import_vehicles import IMPORT
    TO = os.path.join(OUT, "wardrobe"); os.makedirs(TO, exist_ok=True)
    for ob in list(scene.objects):
        if ob.type == "MESH": bpy.data.objects.remove(ob)
    for name, pack in {**CLOTHES, **HAIRS}.items():
        m, a = load_pack(pack); co = fit(m, a, body); is_hair = name in HAIRS
        fs = [f.tolist() for f in np.split(a["faceVerts"].astype(int), np.cumsum(a["faceSizes"].astype(int))[:-1])]; fu = np.split(a["faceUVs"].astype(int), np.cumsum(a["faceSizes"].astype(int))[:-1])
        w = (W[a["refs"].reshape(-1, 3)] * np.clip(a["weights"].reshape(-1, 3, 1), 0, None)).sum(1)
        if is_hair: w = np.zeros_like(w); w[:, BI["Head"]] = 1
        made = [make("Hair" if is_hair else "Outfit", "hair" if is_hair else "outfit", co, fs, fu, a["uvs"].reshape(-1, 2), norm4(w), None)]
        if not is_hair:
            root = list(range(len(co)))                  # which pieces are trousers: a second UV layer tells the shader
            def find(i):
                while root[i] != i: root[i] = root[root[i]]; i = root[i]
                return i
            for f in fs:
                for v in f[1:]: root[find(v)] = find(f[0])
            piece = np.array([find(i) for i in range(len(co))]); y = M(co)[:, 1]; low = np.array([y[piece == q].mean() < .9 for q in piece], float)
            if low.min() == low.max(): low = (y < .97).astype(float)   # sewn together
            lay = made[0].data.uv_layers.new(name="Zone"); lay.data.foreach_set("uv", np.c_[low[np.concatenate(fs)], np.zeros(sum(map(len, fs)))].astype("f4").ravel())
            hides = np.zeros(len(BASE), bool); hides[a["deleteVerts"]] = True
            for (m2, a2), mesh, _ in parts:
                if mesh == "Shoes" and "deleteVerts" in a2: hides[a2["deleteVerts"]] = True
            show = [i for i, f in enumerate(faces) if hidden[f].all() and not hides[f].all()]
            if show:                                      # arms that the hero's usual jacket covers
                at = np.unique(np.concatenate([faces[i] for i in show])); re_ = np.full(len(BASE), -1); re_[at] = np.arange(len(at))
                made.append(make("Skin", "skin", body[at], [re_[faces[i]].tolist() for i in show], [faceuv[i] for i in show], uvs, norm4(W[at]), None))
            print(name, "trousers", low.mean().round(2), "skin faces", len(show))
        bpy.ops.export_scene.gltf(filepath=os.path.join(TO, name + ".glb"), export_format="GLB", export_animations=False, export_materials="PLACEHOLDER", export_tangents=True, export_morph=False, export_yup=True, export_def_bones=False)
        for ob in made: bpy.data.objects.remove(ob)
        for kind in ("diffuse", "normal"):
            src = m.get("material", {}).get(kind)
            if src:
                im = Image.open(os.path.join(args.data, "textures", src)); size = 512 if is_hair else 1024; end = name + ("_normal" if kind == "normal" else "") + (".png" if is_hair else ".jpg")
                im.convert("RGBA" if is_hair else "RGB").resize((size, size), Image.LANCZOS).save(os.path.join(TO, end), **({} if is_hair else {"quality": 90}))
                if kind == "diffuse": open(os.path.join(TO, end + ".import"), "w").write(IMPORT.replace("fix_alpha_border=false", "fix_alpha_border=true"))
    sys.exit()

REST = {n: np.array(arm.data.bones[n].matrix_local.to_3x3()) for n in NAMES}
CURL = {"idle": 14, "walk": 16, "jog": 38, "sprint": 25, "jump": 12, "fall": 8, "land": 12, "die": 20}
FLEX = {}    # axis that bends each finger towards the palm
for b in NAMES:
    if not re.search("(Index|Middle|Ring|Little)", b): continue
    S = "Left" if b.startswith("Left") else "Right"; w0 = BONES[S + "Hand"][1]
    palm = np.cross(BONES[S + "IndexProximal"][1] - w0, BONES[S + "LittleProximal"][1] - w0) * (-1 if S == "Left" else 1)
    ax = np.cross(BONES[b][2] - BONES[b][1], palm); FLEX[b] = ax / np.linalg.norm(ax)
arm.animation_data_create()
for name, (D, hips, dur) in CLIPS.items():
    act = bpy.data.actions.new(name); arm.animation_data.action = act
    n = len(hips); closed = name in ("idle", "walk", "jog", "sprint"); full = {}
    if closed: D = {b: np.concatenate([d, d[:1]]) for b, d in D.items()}; hips = np.concatenate([hips, hips[:1]])
    for b, (p, _, _, _) in BONES.items():
        full[b] = C @ D[b] @ C.T if b in D else full[p]
        pb = arm.pose.bones[b]; pb.rotation_mode = "QUATERNION"; prev = None
        curl = re.search("(Index|Middle|Ring|Little)", b)
        if b not in D and not curl: continue
        for f in range(len(hips)):
            pose = full[b][f] @ REST[b]; par = full[p][f] @ REST[p] if p else np.eye(3); rl = REST[p].T @ REST[b] if p else REST[b]
            q = Matrix((rl.T @ par.T @ pose).tolist()).to_quaternion()
            if curl: q = q @ Quaternion(REST[b].T @ C @ FLEX[b], np.radians(CURL[name]))
            if prev and q.dot(prev) < 0: q.negate()
            pb.rotation_quaternion = prev = q; pb.keyframe_insert("rotation_quaternion", frame=f)
            if b == "Hips":
                pb.location = REST[b].T @ C @ (hips[f] - HIP0); pb.keyframe_insert("location", frame=f)
    tr = arm.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 0, act); tr.mute = True
arm.animation_data.action = None
for pb in arm.pose.bones: pb.matrix_basis = Matrix()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, (PERSON or "hero") + ".glb"), export_format="GLB", export_animation_mode="NLA_TRACKS",
                          export_materials="EXPORT", export_tangents=not PERSON, export_morph=True, export_morph_normal=True,
                          export_optimize_animation_size=False, export_yup=True, export_def_bones=False)
top = max(f[:, 1].max() for f in fitted)
print("height without hair", M(body[used])[:, 1].max(), "tris", sum(len(o.data.loop_triangles) or sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"))

if PERSON: sys.exit()
# ---------------------------------------------------------------- textures
from PIL import Image, ImageFilter
T = os.path.join(args.data, "textures"); TO = os.path.join(OUT, "textures")
def save(src, dst, size=None):
    im = Image.open(os.path.join(T, src)); im = im.convert("RGBA" if src.endswith("png") else "RGB")
    if size: im = im.resize((size, size), Image.LANCZOS)
    im.save(os.path.join(TO, dst), **({"quality": 93} if dst.endswith("jpg") else {})); return im
for (m, a), _, mat in parts:
    t = m.get("material", {})
    src = {"eyes": "eyes_darkbrown.png", "eyebrows": "eyebrows_eyebrow010.png", "eyelashes": "eyelashes_eyelashes02.png",
           "teeth": "teeth_teeth_base.png", "tongue": "tongue_tongue01.jpg"}.get(mat) or t.get("diffuse")
    if src: save(src, mat + os.path.splitext(src)[1])
    if t.get("normal"): save(t["normal"], mat + "_normal.jpg")
    print(mat, t)
skin = save("skin_young_asian_male.jpg", "skin.jpg")
# fine relief (creases, stubble, lips) from the photo's high frequencies
g = np.asarray(skin.convert("L"), float); hp = g - np.asarray(skin.convert("L").filter(ImageFilter.GaussianBlur(6)), float)
hp = np.clip(hp, -18, 18); gy, gx = np.gradient(hp); nrm = np.dstack([-gx * .10, gy * .10, np.ones_like(g)])
nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
Image.fromarray(((nrm * .5 + .5) * 255).astype("u1")).save(os.path.join(TO, "skin_normal.jpg"), quality=93)
# tiling pores: cellular noise
rng = np.random.default_rng(7); N = 512; pts = rng.random((2600, 2)) * N; yy, xx = np.mgrid[0:N, 0:N]
hgt = np.zeros((N, N))
for (py, px), r in zip(pts, rng.uniform(2, 4.5, len(pts))):
    ys = np.arange(int(py) - 10, int(py) + 11); xs = np.arange(int(px) - 10, int(px) + 11)
    hgt[np.ix_(ys % N, xs % N)] -= np.exp(-((ys[:, None] - py) ** 2 + (xs[None] - px) ** 2) / r ** 2)
gx = np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1); gy = np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)
nrm = np.dstack([-gx, gy, np.ones_like(gx) * 1.2]); nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
Image.fromarray(((nrm * .5 + .5) * 255).astype("u1")).save(os.path.join(TO, "skin_pores_normal.png"))
