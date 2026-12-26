#!/usr/bin/env python3
"""Gives Sagar City light pavements in world/lands/ground_map.png (1 m per pixel) instead of greenish ones. Run once after build_south.py."""
import os
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "lands", "ground_map.png")
X0, X1, Z0, Z1 = 1547, 2094, 1952, 2300
a = np.array(Image.open(FILE)); part = a[Z0 + 1024:Z1 + 1024, X0 - 512:X1 - 512].astype(float); c = part[..., :3]; paved = (part[..., 3] > 120) & (c[..., 1] > c[..., 2] + 12) & (np.abs(c[..., 0] - c[..., 1]) < 24)
z, x = np.mgrid[Z0:Z1, X0:X1]; r = np.random.default_rng(4); plates = r.random((400, 400))[z // 3 - Z0 // 3, x // 3 - X0 // 3]; seam = (x % 6 == 0) | (z % 6 == 0); light = c.mean(-1, keepdims=True) / c[paved].mean()
new = np.array([100, 98, 93.]) * (.94 + .1 * plates[..., None]) * np.where(seam, .87, 1)[..., None] * np.clip(light, .8, 1.15); c[paved] = new[paved]; part[..., :3] = c
a[Z0 + 1024:Z1 + 1024, X0 - 512:X1 - 512] = part.round().clip(0, 255).astype("u1"); Image.fromarray(a, "RGBA").save(FILE); print(int(paved.sum()), "m2 paved")
