"""
Photo Animation
---------------
Photo hazaron chamakte particles se judkar banti hai, phir zinda ho jaati hai:
slow cinematic zoom, sequins/jewellery pe sparkle, light sweep aur girti petals.

Install:  pip install opencv-python numpy
Chalao:   python animate_photo.py photo.jpg
Video:    python animate_photo.py photo.jpg --save animation.mp4
Keys:     Q / Esc = band karo,  Space = shuru se chalao
"""
import argparse
import math
import sys
import time
from pathlib import Path

import cv2
import numpy as np

DURATION = 14.0   # poora loop (seconds)
BUILD = 3.5       # particles se photo banne ka time
BREAK = 2.0       # end mein photo ke bikharne ka time
BLOCK = 5         # particle size (pixels), chhota = zyada detail
N_SPARKLES = 70
N_PETALS = 22


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def load_photo(path, height):
    # imdecode Windows pe Hindi/Unicode path ke saath bhi chalta hai
    try:
        img = cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_COLOR)
    except (OSError, cv2.error):
        img = None
    if img is None:
        sys.exit(f"Photo nahi khuli: {path}")
    # Even size video codecs ke liye zaroori hai
    h = height // 2 * 2
    w = max(2, round(img.shape[1] * h / img.shape[0] / 2) * 2)
    shrink = h < img.shape[0]
    return cv2.resize(img, (w, h), interpolation=cv2.INTER_AREA if shrink else cv2.INTER_CUBIC)


class PhotoAnimation:
    def __init__(self, img, seed=7):
        self.img = img
        self.h, self.w = img.shape[:2]
        self.rng = np.random.default_rng(seed)
        self._init_particles()
        self._init_sparkles()
        self._init_petals()
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        self.diag = (xx + yy * 0.35) / (self.w + self.h * 0.35)
        self.luma = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)[..., None] / 255

    # ---------- setup ----------
    def _init_particles(self):
        ys, xs = np.mgrid[0:self.h:BLOCK, 0:self.w:BLOCK]
        self.py, self.px = ys.ravel(), xs.ravel()
        n = self.px.size
        angle = self.rng.uniform(0, 2 * math.pi, n)
        radius = np.sqrt(self.rng.uniform(0, 1, n)) * self.h * 0.75
        self.sx = self.w / 2 + np.cos(angle) * radius
        self.sy = self.h / 2 + np.sin(angle) * radius
        # Neeche se upar ki taraf photo banti hai
        self.delay = (1 - self.py / self.h) * 0.4 + self.rng.uniform(0, 0.15, n)
        self.swirl = self.rng.uniform(0.5, 1.0, n) * self.w * 0.25

    def _init_sparkles(self):
        """Photo ke chamakdaar points (sequins, jewellery) dhoondo."""
        gray = cv2.cvtColor(self.img, cv2.COLOR_BGR2GRAY)
        k = max(3, self.h // 90) | 1
        kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))
        shine = cv2.morphologyEx(gray, cv2.MORPH_TOPHAT, kernel).astype(np.float32)
        # Jahan aas-paas bhi shine ho wahi chuno, taaki akela point (jaise aankh) na aaye
        density = cv2.GaussianBlur(shine, (0, 0), self.h / 60)
        score = shine * density
        gap = max(4, self.h // 45)
        self.sparkles = []
        for _ in range(N_SPARKLES):
            _, best, _, (x, y) = cv2.minMaxLoc(score)
            if best <= 0:
                break
            self.sparkles.append((x, y, self.rng.uniform(0, 1), self.rng.uniform(1.4, 2.8),
                                  self.rng.uniform(0.010, 0.022) * self.h))
            cv2.circle(score, (x, y), gap, 0, -1)

    def _init_petals(self):
        r = self.rng
        colors = [(190, 120, 240), (170, 90, 225), (215, 165, 250)]  # BGR gulabi
        self.petals = [dict(
            x=r.uniform(0, 1), y=r.uniform(0, 1), depth=r.uniform(0.35, 1.0),
            laps=int(r.integers(1, 4)), phase=r.uniform(0, 2 * math.pi),
            spin=r.uniform(-1.6, 1.6), color=colors[int(r.integers(len(colors)))],
        ) for _ in range(N_PETALS)]

    # ---------- layers ----------
    def _particles(self, p, t):
        """p: 0 = poora bikhra hua, 1 = poori photo."""
        local = smooth((p - self.delay) / 0.45)
        away = 1 - local
        x = self.sx * away + self.px * local + np.sin(t * 2 + self.py * 0.02) * self.swirl * away * local * 2
        y = self.sy * away + self.py * local + np.cos(t * 2 + self.px * 0.02) * self.swirl * away * local * 2
        x, y = np.rint(x).astype(int), np.rint(y).astype(int)
        frame = np.zeros_like(self.img)
        size = np.where(local > 0.97, BLOCK, 2)
        for dy in range(BLOCK):
            for dx in range(BLOCK):
                tx, ty = x + dx, y + dy
                srcx, srcy = self.px + dx, self.py + dy
                ok = ((size > max(dx, dy)) & (tx >= 0) & (tx < self.w) & (ty >= 0) & (ty < self.h)
                      & (srcx < self.w) & (srcy < self.h))
                frame[ty[ok], tx[ok]] = self.img[srcy[ok], srcx[ok]]
        glow = cv2.GaussianBlur(frame, (0, 0), 5)
        return cv2.addWeighted(frame, 1.0, glow, 0.5 * (1 - smooth((p - 0.8) / 0.2)), 0)

    def _light_sweep(self, frame, t):
        pos = ((t - BUILD) % 4.0) / 2.2 * 1.4 - 0.2
        if pos > 1.2:
            return frame
        band = np.exp(-((self.diag - pos) / 0.07) ** 2)[..., None]
        light = band * (0.15 + self.luma) * np.array([120, 175, 210], np.float32) * 0.55
        return np.clip(frame + light, 0, 255).astype(np.uint8)

    def _draw_sparkles(self, layer, t, strength):
        for x, y, phase, period, size in self.sparkles:
            power = max(0.0, math.sin(2 * math.pi * (t / period + phase))) ** 6 * strength
            if power < 0.05:
                continue
            r = size * (0.4 + 0.6 * power)
            color = tuple(c * power for c in (200, 235, 255))
            for dx, dy in ((r, 0), (0, r), (r * 0.4, r * 0.4), (r * 0.4, -r * 0.4)):
                cv2.line(layer, (round(x - dx), round(y - dy)), (round(x + dx), round(y + dy)),
                         color, 1, cv2.LINE_AA)
            cv2.circle(layer, (x, y), max(1, round(r * 0.14)), color, -1, cv2.LINE_AA)

    def _draw_petals(self, frame, t, strength):
        overlay = frame.copy()
        for p in self.petals:
            size = self.h * 0.013 * p["depth"]
            y = ((p["y"] + p["laps"] * t / DURATION) % 1.0) * (self.h + 6 * size) - 3 * size
            x = p["x"] * self.w + math.sin(t * 0.9 + p["phase"]) * self.w * 0.07
            flip = 0.35 + 0.65 * abs(math.sin(t * 1.3 + p["phase"]))   # 3D jaisa palatna
            axes = (max(1, round(size)), max(1, round(size * 0.6 * flip)))
            angle = math.degrees(p["phase"] + p["spin"] * t)
            shade = 0.65 + 0.35 * flip
            cv2.ellipse(overlay, (round(x), round(y)), axes, angle, 0, 360,
                        tuple(c * shade for c in p["color"]), -1, cv2.LINE_AA)
        return cv2.addWeighted(overlay, 0.85 * strength, frame, 1 - 0.85 * strength, 0)

    # ---------- final frame ----------
    def frame(self, t):
        t %= DURATION
        end = DURATION - BREAK
        if t < BUILD:
            frame, alive = self._particles(t / BUILD, t), 0.0
        elif t > end:
            frame, alive = self._particles(1 - (t - end) / BREAK, t), 0.0
        else:
            alive = float(min(smooth((t - BUILD) / 0.8), smooth((end - t) / 0.8)))
            frame = self._light_sweep(self.img, t) if alive >= 1 else self.img.copy()
            layer = np.zeros_like(self.img)
            self._draw_sparkles(layer, t, alive)
            layer = cv2.addWeighted(layer, 1.0, cv2.GaussianBlur(layer, (0, 0), 3), 1.6, 0)
            frame = cv2.add(frame, layer)

            # Slow zoom + halka camera sway, start aur end pe zero
            u = (t - BUILD) / (end - BUILD)
            zoom = 1 + 0.09 * math.sin(math.pi * u) ** 2
            sway = math.sin(2 * math.pi * u) * self.w * 0.01 * alive
            m = np.float32([[zoom, 0, (1 - zoom) * self.w * 0.55 + sway],
                            [0, zoom, (1 - zoom) * self.h * 0.35]])
            frame = cv2.warpAffine(frame, m, (self.w, self.h), flags=cv2.INTER_LINEAR,
                                   borderMode=cv2.BORDER_REPLICATE)
            # Photo poori hote hi ek flash
            flash = math.exp(-(t - BUILD) * 5) * smooth((t - BUILD) / 0.08)
            frame = cv2.convertScaleAbs(frame, alpha=1 + 0.5 * float(flash), beta=35 * float(flash))
        if alive > 0:
            frame = self._draw_petals(frame, t, alive)
        return frame


def save_video(anim, path, fps):
    out = cv2.VideoWriter(str(path), cv2.VideoWriter_fourcc(*"mp4v"), fps, (anim.w, anim.h))
    if not out.isOpened():
        sys.exit(f"Video file nahi ban payi: {path}")
    total = int(DURATION * fps)
    for i in range(total):
        out.write(anim.frame(i / fps))
        print(f"\rVideo ban rahi hai: {100 * (i + 1) // total}%", end="", flush=True)
    out.release()
    print(f"\nSave ho gayi: {path}")


def play(anim):
    title = "Photo Animation (Q = band, Space = restart)"
    cv2.namedWindow(title, cv2.WINDOW_AUTOSIZE)
    start = time.perf_counter()
    while True:
        cv2.imshow(title, anim.frame(time.perf_counter() - start))
        key = cv2.waitKey(10) & 0xFF
        if key in (27, ord("q"), ord("Q")):
            break
        if key == ord(" "):
            start = time.perf_counter()
        if cv2.getWindowProperty(title, cv2.WND_PROP_VISIBLE) < 1:   # X button
            break
    cv2.destroyAllWindows()


def main():
    ap = argparse.ArgumentParser(description="Photo ko particle animation mein badlo")
    ap.add_argument("photo", nargs="?", default=str(Path(__file__).with_name("photo.jpg")),
                    help="photo ka path (default: script ke saath wali photo.jpg)")
    ap.add_argument("--save", metavar="FILE.mp4", help="window ki jagah video save karo")
    ap.add_argument("--height", type=int, help="height pixels mein (window 800, video 1280)")
    ap.add_argument("--fps", type=int, default=30, help="video ka fps")
    a = ap.parse_args()
    if a.fps < 1 or (a.height is not None and a.height < 100):
        ap.error("--fps kam se kam 1 aur --height kam se kam 100 hona chahiye")

    if a.save:
        save_video(PhotoAnimation(load_photo(a.photo, a.height or 1280)), a.save, a.fps)
        return
    anim = PhotoAnimation(load_photo(a.photo, a.height or 800))
    try:
        play(anim)
    except cv2.error:
        # Phone / server / headless OpenCV mein window nahi khulti
        print("Window nahi khul payi, isliye video save kar raha hoon.")
        save_video(anim, "animation.mp4", a.fps)


if __name__ == "__main__":
    main()
