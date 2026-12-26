#!/usr/bin/env python3
"""Paints vehicles/damage.png: cracked glass, scratches, a bullet hole in metal and one in glass, 2 x 2 squares of 256 pixels."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
rng = np.random.default_rng(4); N = 1024; out = Image.new("RGBA", (512, 512))

def star(rays, first, rings, wide):
    im = Image.new("L", (N, N)); d = ImageDraw.Draw(im); angles = np.sort(rng.uniform(0, 2 * np.pi, rays)); ways = []
    for a in angles:
        p = np.array([N / 2, N / 2]); way = [p.copy()]; r = 0; end = rng.uniform(.55, .97) * N / 2; b = a
        while r < end: r += rng.uniform(20, 60); b = a + rng.normal(0, .07); way.append(N / 2 + r * np.array([np.cos(b), np.sin(b)]))
        ways.append(way)
        for i, (q, s) in enumerate(zip(way, way[1:])): d.line([tuple(q), tuple(s)], fill=int(255 * (1 - .75 * i / len(way))), width=max(int(wide * (1 - i / len(way))), 2))
    for r in rings:
        for i in range(rays):
            a, b = angles[i], angles[(i + 1) % rays]; b += 2 * np.pi * (b < a)
            if b - a < 1.2 and rng.random() < .8: q = [r * N / 2 * rng.uniform(.88, 1.12) * np.array([np.cos(t), np.sin(t)]) + N / 2 for t in (a, b)]; d.line([tuple(q[0]), tuple(q[1])], fill=int(230 * (1 - r)), width=4)
    if first: d.ellipse([N / 2 - first, N / 2 - first, N / 2 + first, N / 2 + first], fill=255)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(1.6)).resize((256, 256), Image.LANCZOS)) / 255.

def put(at, color, alpha): a = np.dstack([np.broadcast_to(np.asarray(color, float), (256, 256, 3)), np.clip(alpha, 0, 1) * 255]).round().astype("u1"); a[:2, :, 3] = a[-2:, :, 3] = 0; a[:, :2, 3] = a[:, -2:, 3] = 0; out.paste(Image.fromarray(a, "RGBA"), at)

y, x = np.mgrid[-1:1:256j, -1:1:256j]; r = np.hypot(x, y)
c = star(26, 60, (.1, .2, .33, .5, .7), 9); put((0, 0), (214, 226, 232), c * .9 + .12 * np.clip(1 - r * 1.2, 0, 1))
im = Image.new("L", (N, N)); d = ImageDraw.Draw(im)                                         # scratches, mostly one way
for i in range(150):
    p = N / 2 + rng.normal(0, .17, 2) * N; a = rng.normal(.12, .16) + (np.pi / 2 if rng.random() < .1 else 0); L = rng.uniform(40, 330); q = np.array([np.cos(a), np.sin(a)]) * L / 2; d.line([tuple(p - q), tuple(p + q)], fill=int(rng.uniform(70, 235)), width=int(rng.integers(2, 9)))
s = np.asarray(im.filter(ImageFilter.GaussianBlur(1.5)).resize((256, 256), Image.LANCZOS)) / 255. * np.clip((1 - r) * 3, 0, 1); bare = rng.random((256, 256, 1)) < .5; dirt = np.asarray(Image.fromarray((rng.random((24, 24)) * 255).astype("u1")).resize((256, 256), Image.BICUBIC)) / 255.
put((256, 0), np.where(s[..., None] > .45, (120, 122, 126), (38, 34, 31)), np.maximum(s, np.clip(dirt * 1.5 - .75, 0, .55) * np.clip((1 - r) * 2.4, 0, 1)))
hole = np.clip((.2 - r) * 30, 0, 1); rim = np.exp(-((r - .27) / .07) ** 2); put((0, 256), np.where((hole > .4)[..., None], (8, 8, 9), (156, 158, 162)), np.maximum(hole, rim * .85) + .35 * np.clip(.6 - r, 0, 1) * (r > .3))
c = star(15, 0, (.18, .32, .5), 8); hole = np.clip((.1 - r) * 40, 0, 1); put((256, 256), np.where((hole > .4)[..., None], (6, 7, 8), (220, 230, 236)), np.maximum(c * .9, np.maximum(hole, .5 * np.clip(.3 - r, 0, .3) / .3)))
out.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "vehicles", "damage.png"))
