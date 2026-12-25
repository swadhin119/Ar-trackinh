"""Paints the walls, advertisements and streets of the neon city into world/city/.

Run:  pip install pillow numpy fonttools
      npm install @fontsource/orbitron @fontsource/bungee @fontsource/tilt-neon @fontsource/noto-sans-jp @fontsource/noto-sans-devanagari
      FONTS=node_modules/@fontsource python3 tools/build_city_textures.py

  atlas.png   4 x 4 layers of 1024 x 1024: colour, and in alpha how much of it glows by itself
  street.png  one crossing with the halves of the four streets around it (52 x 52 m); alpha: how wet
All names on the signs are made up.
"""
import glob, math, os
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "world", "city"); os.makedirs(OUT, exist_ok=True)
FONTS = os.environ.get("FONTS", "node_modules/@fontsource")
rng = np.random.default_rng(77); S = 1024
PINK, CYAN, BLUE, ORANGE, VIOLET, YELLOW, RED, WHITE, GREEN = (255, 45, 150), (40, 230, 255), (60, 110, 255), (255, 125, 35), (165, 70, 255), (255, 215, 60), (255, 40, 60), (245, 245, 255), (70, 255, 170)
NEON = [PINK, CYAN, BLUE, ORANGE, VIOLET, YELLOW, RED, WHITE]
pick = lambda a: a[rng.integers(len(a))]
R = lambda a, b: int(rng.integers(a, b))

from fontTools.ttLib import TTFont
_jp = {}
for f in glob.glob(FONTS + "/noto-sans-jp/files/noto-sans-jp-*-900-normal.woff"):
    for c in TTFont(f, lazy=True).getBestCmap(): _jp.setdefault(chr(c), f)
_cache = {}
def font(name, size, ch=""):
    f = {"tech": "orbitron/files/orbitron-latin-900-normal.woff", "fat": "bungee/files/bungee-latin-400-normal.woff", "tube": "tilt-neon/files/tilt-neon-latin-400-normal.woff",
         "hindi": "noto-sans-devanagari/files/noto-sans-devanagari-devanagari-800-normal.woff"}.get(name)
    f = os.path.join(FONTS, f) if f else _jp[ch]
    return _cache.setdefault((f, size), ImageFont.truetype(f, size))

class Layer:
    """Colour and glow, painted together."""
    def __init__(self, w=S, h=S, base=(20, 20, 34), glow=0):
        self.w, self.h = w, h; self.c = Image.new("RGB", (w, h), base); self.g = Image.new("L", (w, h), glow)
    def rect(self, box, color, glow=0):
        ImageDraw.Draw(self.c).rectangle(box, fill=tuple(int(v) for v in color)); ImageDraw.Draw(self.g).rectangle(box, fill=glow)
    def line(self, pts, color, width, glow=255):
        ImageDraw.Draw(self.c).line(pts, fill=color, width=width, joint="curve"); ImageDraw.Draw(self.g).line(pts, fill=glow, width=width, joint="curve")
    def shape(self, mask, color, glow=255):
        self.c.paste(color if isinstance(color, Image.Image) else Image.new("RGB", (self.w, self.h), color), (0, 0), mask); self.g.paste(Image.new("L", (self.w, self.h), glow), (0, 0), mask)
    def text(self, at, s, kind, size, color, glow=255, halo=None, anchor="mm"):
        m = Image.new("L", (self.w, self.h)); f = font(kind, size, s[0]); ImageDraw.Draw(m).text(at, s, font=f, fill=255, anchor=anchor)
        if halo:                                                # the tube itself is paler than its glow
            self.halo(m, halo, power=1.1)
            if color in NEON[:-1] or color == GREEN: color = tuple(int(v * .5 + 127) for v in color)
        self.shape(m, color, glow)
    def halo(self, m, color, radius=14, power=1.5):
        b = m.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: min(255, int(v * power)))
        lit = ImageChops.multiply(Image.new("RGB", (self.w, self.h), color), Image.merge("RGB", (b, b, b))); self.c = ImageChops.screen(self.c, lit); self.g = ImageChops.lighter(self.g, b)
    def paste(self, other, at): self.c.paste(other.c, at); self.g.paste(other.g, at)
    def rgba(self): return Image.merge("RGBA", (*self.c.split(), self.g))

def gradient(w, h, stops):
    t = np.linspace(0, 1, h); a = np.stack([np.interp(t, [s[0] for s in stops], [s[1][k] for s in stops]) for k in range(3)], 1)
    return Image.fromarray(np.repeat(a[:, None], w, 1).astype("u1"))
def dirty(layer, amount=.25):
    """Streaks and stains, repeating at the edges."""
    n = rng.standard_normal((S, S)); f = np.fft.fft2(n); fy, fx = np.meshgrid(np.fft.fftfreq(S, 1 / S), np.fft.fftfreq(S, 1 / S), indexing="ij")
    def band(sx, sy): v = np.fft.ifft2(f * np.exp(-(fx / sx) ** 2 - (fy / sy) ** 2)).real; return v / v.std()
    k = np.clip(1 + amount * (.5 * band(90, 5) + .4 * band(12, 12) + .22 * band(300, 300)), .35, 1.7)
    a = np.asarray(layer.c).astype(float); g = np.asarray(layer.g)[..., None] / 255
    layer.c = Image.fromarray(np.clip(a * (k[..., None] * (1 - g) + g), 0, 255).astype("u1"))
def panel(l, x0, y0, x1, y1, color, deep=False):
    """A plate with a lit upper and a dark lower edge."""
    c = np.array(color, float); l.rect((x0, y0, x1, y1), c); d = 2.0 if not deep else .45
    l.rect((x0, y0, x1, y0 + 2), np.minimum(c * d, 255)); l.rect((x0, y0, x0 + 2, y1), np.minimum(c * (1.5 if not deep else .55), 255)); l.rect((x0, y1 - 3, x1, y1), c * .35); l.rect((x1 - 3, y0, x1, y1), c * .45)
def window(l, x0, y0, x1, y1, lit, tint=None):
    l.rect((x0 - 3, y0 - 3, x1 + 3, y1 + 3), (12, 12, 24)); w, h = x1 - x0, y1 - y0
    if not lit:
        l.rect((x0, y0, x1, y1), (26, 32, 62)); l.c.paste(gradient(w, max(h // 2, 1), [(0, (62, 78, 140)), (1, (30, 38, 76))]), (x0, y0)); return
    c = np.array(tint or pick([(255, 190, 120), (120, 220, 255), (255, 120, 200), (170, 150, 255), (255, 225, 170), (90, 160, 255)]), float); k = rng.uniform(.55, 1)
    l.rect((x0, y0, x1, y1), c * k, R(150, 235)); l.rect((x0, y0 + h * 2 // 3, x1, y1), c * k * .55, R(90, 150))
    if rng.random() < .5: x = R(x0, max(x0 + 1, x1 - w // 4)); l.rect((x, y0 + h // 3, x + w // 5, y1), c * .2, 40)    # somebody, or furniture
    if rng.random() < .4: l.rect((x0, y0, x1, y0 + h // 4), c * .4, 90)                                                  # a blind
F = 128                      # one storey: 3 m

def wall_panels():
    l = Layer(base=(34, 34, 62))
    for y in range(0, S, F):
        x = 0
        while x < S:
            w = min(pick([64, 96, 128, 192]), S - x); t = rng.uniform(.75, 1.25); h2 = pick([F, F, F // 2])
            for k in range(0, F, h2): panel(l, x, y + k, x + w - 1, y + k + h2 - 1, np.array((38, 38, 70)) * t * rng.uniform(.85, 1.15), rng.random() < .2)
            if w >= 96 and rng.random() < .42: window(l, x + 16, y + 30, x + w - 18, y + 80, rng.random() < .55)
            elif rng.random() < .3:
                for k in range(5): l.rect((x + 14, y + 26 + k * 14, x + w - 16, y + 32 + k * 14), (14, 14, 28))
            elif rng.random() < .22: l.rect((x + 10, y + 8, x + 13, y + F - 10), pick([CYAN, PINK, BLUE]), 230)
            x += w
    for _ in range(5): x = R(1, 15) * 64; l.rect((x - 5, 0, x + 5, S), (22, 22, 44)); l.rect((x - 5, 0, x - 3, S), (70, 70, 120))
    dirty(l); return l
def wall_bands():
    l = Layer(base=(24, 26, 50))
    for y in range(0, S, F):
        panel(l, 0, y + 84, S - 1, y + F - 1, (40, 42, 80)); mood = pick([(120, 220, 255), (255, 130, 205), (150, 140, 255), (255, 200, 140)]); run = rng.random() < .6
        for x in range(0, S, 64):
            if rng.random() < .25: run = not run
            window(l, x + 4, y + 10, x + 59, y + 78, run, mood)
    for x in range(0, S, 256): panel(l, x, 0, x + 21, S - 1, (48, 48, 90))
    l.rect((0, 4 * F - 6, S, 4 * F - 1), CYAN, 245); dirty(l, .18); return l
def wall_flats():
    l = Layer(base=(46, 38, 72))
    for y in range(0, S, F):
        for x in range(0, S, F):
            panel(l, x, y, x + F - 1, y + F - 1, np.array((52, 42, 78)) * rng.uniform(.8, 1.15)); lit = rng.random() < .45; window(l, x + 22, y + 22, x + 76, y + 84, lit)
            r = rng.random()
            if r < .3:                                        # air conditioner
                l.rect((x + 84, y + 52, x + 121, y + 82), (118, 116, 150)); ImageDraw.Draw(l.c).ellipse((x + 90, y + 55, x + 114, y + 79), fill=(34, 32, 54)); l.rect((x + 84, y + 82, x + 121, y + 86), (20, 18, 34))
            elif r < .5: l.rect((x + 90, y + 20, x + 112, y + 88), (24, 22, 40)); l.rect((x + 94, y + 24, x + 108, y + 40), pick(NEON), 200)
            if rng.random() < .5:                             # balcony
                l.rect((x + 10, y + 94, x + 120, y + 120), (26, 22, 44))
                for k in range(x + 12, x + 120, 10): l.rect((k, y + 90, k + 2, y + 118), (104, 92, 150))
                l.rect((x + 8, y + 88, x + 122, y + 92), (140, 124, 190))
            if rng.random() < .2: l.rect((x + 84, y + 90, x + 100, y + 108), pick([(200, 60, 90), (60, 120, 200), (220, 200, 210)]))      # washing
    for _ in range(4): x = R(1, 8) * F - 8; l.rect((x, 0, x + 9, S), (76, 66, 112)); l.rect((x + 7, 0, x + 9, S), (24, 20, 40))
    dirty(l, .3); return l
def wall_machines():
    l = Layer(base=(28, 28, 52))
    for y in range(0, S, 256):
        for x in range(0, S, 256):
            panel(l, x, y, x + 255, y + 255, np.array((36, 36, 68)) * rng.uniform(.8, 1.2)); r = R(0, 4)
            if r == 0:
                for k in range(9): l.rect((x + 26, y + 26 + k * 24, x + 228, y + 38 + k * 24), (12, 12, 24)); l.rect((x + 26, y + 38 + k * 24, x + 228, y + 40 + k * 24), (84, 84, 140))
            elif r == 1:
                for cx in (70, 186):
                    for cy in (70, 186):
                        d = ImageDraw.Draw(l.c); d.ellipse((x + cx - 48, y + cy - 48, x + cx + 48, y + cy + 48), fill=(14, 14, 26), outline=(96, 96, 150), width=6)
                        for a in range(6): d.line((x + cx, y + cy, x + cx + 42 * math.cos(a * 1.047), y + cy + 42 * math.sin(a * 1.047)), fill=(56, 56, 96), width=12)
            elif r == 2:
                l.rect((x + 30, y + 40, x + 226, y + 100), (14, 16, 30)); 
                for k in range(8): l.rect((x + 40 + k * 23, y + 52, x + 52 + k * 23, y + 88), pick([CYAN, ORANGE, RED, BLUE]), R(60, 255))
                for k in range(12):
                    if k % 2: ImageDraw.Draw(l.c).polygon([(x + 20 + k * 18, y + 200), (x + 38 + k * 18, y + 200), (x + 28 + k * 18, y + 226), (x + 10 + k * 18, y + 226)], fill=(230, 130, 30))
            else: panel(l, x + 40, y + 30, x + 216, y + 226, (48, 48, 86), True); l.rect((x + 60, y + 60, x + 196, y + 66), PINK, 240)
    for _ in range(9):                                      # pipes
        x, w = R(0, 30) * 32 + 8, pick([10, 16, 22]); c = np.array(pick([(64, 62, 110), (90, 60, 90), (150, 74, 44)]))
        for k in range(w): l.rect((x + k, 0, x + k, S), c * (.45 + 1.1 * math.sin(math.pi * (k + 1) / (w + 1))))
        for y in range(60, S, 256): l.rect((x - 4, y, x + w + 4, y + 9), c * 1.3)
    dirty(l, .3); return l
def wall_slabs():
    l = Layer(base=(104, 98, 160))
    for y in range(0, S, 256):
        for x in range(0, S, 512): panel(l, x, y, x + 511, y + 255, np.array((112, 106, 172)) * rng.uniform(.9, 1.08))
    for x in (0, 512): l.rect((x + 40, 0, x + 47, S), CYAN if x else BLUE, 250)
    for y in range(40, S, 256):
        for x in range(90, S, 160): l.rect((x, y, x + 5, y + 5), (56, 52, 92)); l.rect((x, y + 180, x + 5, y + 185), (56, 52, 92))
    l.rect((230, 330, 420, 480), (74, 70, 118)); l.text((325, 405), "07", "tech", 96, (150, 144, 210), 0); dirty(l, .2); return l
def solids():
    """16 plain squares for beams, roofs, lamps ..."""
    l = Layer(); q = 256
    cells = [((30, 30, 54), 0), ((225, 92, 40), 0), ((104, 98, 160), 0), ((62, 60, 104), 0), (WHITE, 255), (CYAN, 255), (PINK, 255), (ORANGE, 255),
             (BLUE, 255), (VIOLET, 255), (YELLOW, 255), (RED, 255), ((16, 16, 28), 0), ((150, 146, 190), 0), ((60, 34, 40), 0), ((44, 120, 92), 40)]
    for i, (c, g) in enumerate(cells): l.rect((i % 4 * q, i // 4 * q, i % 4 * q + q - 1, i // 4 * q + q - 1), c, g)
    dirty(l, .12); return l
def scan(l, step=6, k=.82):
    a = np.asarray(l.c).astype(float); a[::step] *= k; a[1::step] *= k; l.c = Image.fromarray(a.astype("u1"))
def frame(l, color, w=10):
    for a, b in (((0, 0, l.w, w), 0), ((0, l.h - w, l.w, l.h), 0), ((0, 0, w, l.h), 0), ((l.w - w, 0, l.w, l.h), 0)): l.rect(a, (14, 12, 26), 0)
    ImageDraw.Draw(l.c).rectangle((w, w, l.w - w - 1, l.h - w - 1), outline=color, width=5); ImageDraw.Draw(l.g).rectangle((w, w, l.w - w - 1, l.h - w - 1), outline=255, width=5)
def picture(w, h, stops, glow=215): l = Layer(w, h, glow=glow); l.c = gradient(w, h, stops); return l
def tall(text, kind, size, w, h, color, halo, base, step=None):
    """Letters under each other."""
    l = Layer(w, h, base, 60 if sum(base) > 60 else 25); step = step or h // (len(text) + 1); y = (h - step * (len(text) - 1)) // 2
    for i, ch in enumerate(text): l.text((w // 2, y + i * step), ch, kind, size, color, 255, halo)
    return l

def ads_portrait():
    out = []
    # a mouth
    l = picture(512, 1024, [(0, (250, 60, 130)), (.5, (255, 176, 190)), (1, (190, 20, 100))]); m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m)
    up = [(96, 420), (170, 350), (225, 335), (256, 356), (287, 335), (342, 350), (416, 420), (330, 408), (256, 416), (182, 408)]; lo = [(96, 420), (182, 432), (256, 436), (330, 432), (416, 420), (350, 505), (256, 540), (162, 505)]
    d.polygon(up, fill=255); d.polygon(lo, fill=255); m = m.filter(ImageFilter.GaussianBlur(5)).point(lambda v: 255 if v > 120 else int(v * 1.1)); l.shape(m, (214, 8, 50), 235)
    t = Image.new("L", (512, 1024)); ImageDraw.Draw(t).polygon([(110, 420), (182, 410), (256, 418), (330, 410), (402, 420), (330, 431), (256, 435), (182, 431)], fill=255); l.shape(t, (70, 0, 24), 120)
    g = Image.new("L", (512, 1024)); ImageDraw.Draw(g).ellipse((200, 462, 300, 486), fill=200); l.shape(g.filter(ImageFilter.GaussianBlur(9)), (255, 190, 205), 255)
    l.text((256, 700), "GLOSS", "tech", 108, WHITE, 255, PINK);
    for i, ch in enumerate("新発売"): l.text((146 + i * 110, 820), ch, "jp", 96, (255, 245, 140), 255, RED)
    l.text((256, 930), "NEW COLOUR 2099", "tech", 34, WHITE); out.append(l)
    # sun over a grid
    l = picture(512, 1024, [(0, (18, 8, 70)), (.4, (140, 20, 150)), (.6, (255, 90, 130)), (.61, (20, 6, 60)), (1, (50, 8, 100))]); m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m); d.ellipse((86, 270, 426, 610), fill=255)
    for k in range(7): d.rectangle((0, 440 + k * 25, 512, 440 + k * 25 + 3 + k * 2), fill=0)
    d.rectangle((0, 614, 512, 1024), fill=0); l.halo(m, ORANGE, 40, .8); l.shape(m, gradient(512, 1024, [(0, YELLOW), (.27, YELLOW), (.6, PINK), (1, PINK)]))
    for k in range(-12, 13): l.line([(256 + k * 14, 616), (256 + k * 130, 1024)], CYAN, 3)
    for k in range(9): y = 616 + int(408 * (k / 9) ** 2); l.line([(0, y), (512, y)], CYAN, 3)
    l.text((256, 120), "NEO", "tech", 150, WHITE, 255, CYAN); l.text((256, 226), "INDIA", "tech", 92, YELLOW, 255, PINK); l.text((256, 930), "NIGHT DRIVE", "tech", 52, WHITE, 255, VIOLET); out.append(l)
    # a bowl of noodles
    l = picture(512, 1024, [(0, (255, 190, 40)), (.6, (255, 90, 30)), (1, (150, 10, 40))])
    for i, ch in enumerate("ラーメン"): l.text((256, 110 + i * 118), ch, "jp", 116, (255, 250, 235), 255, RED)
    m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m); d.pieslice((66, 560, 446, 900), 0, 180, fill=255); l.shape(m, (190, 10, 34), 190); m = Image.new("L", (512, 1024)); ImageDraw.Draw(m).ellipse((66, 690, 446, 776), fill=255); l.shape(m, (255, 220, 130), 230)
    for k in range(9): l.line([(110 + k * 34, 730 + (k % 3) * 8), (130 + k * 34, 716), (150 + k * 34, 740)], (255, 246, 200), 8)
    l.line([(300, 700), (450, 560)], (70, 20, 20), 10, 60); l.line([(330, 706), (476, 578)], (70, 20, 20), 10, 60); l.text((256, 950), "24 H", "tech", 84, WHITE, 255, YELLOW); out.append(l)
    # eye of a machine
    l = picture(512, 1024, [(0, (4, 20, 60)), (.5, (10, 90, 150)), (1, (10, 10, 50))])
    for r, c, w in ((210, BLUE, 6), (178, CYAN, 14), (140, WHITE, 4), (104, CYAN, 26), (60, PINK, 40)): m = Image.new("L", (512, 1024)); ImageDraw.Draw(m).ellipse((256 - r, 400 - r, 256 + r, 400 + r), outline=255, width=w); l.halo(m, c, 12, .7); l.shape(m, c)
    for a in range(48): x, y = math.cos(a * math.pi / 24), math.sin(a * math.pi / 24); l.line([(256 + 218 * x, 400 + 218 * y), (256 + (232 + a % 4 * 7) * x, 400 + (232 + a % 4 * 7) * y)], CYAN, 4)
    l.text((256, 730), "SYNTH", "tech", 98, WHITE, 255, CYAN); l.text((256, 826), "MIND", "tech", 98, PINK, 255, PINK); l.text((256, 926), "THINK FASTER", "tech", 42, CYAN); out.append(l)
    # drink, runner in stripes, koi, chai
    l = picture(512, 1024, [(0, (0, 60, 90)), (.5, (0, 190, 190)), (1, (0, 40, 90))]); m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m); d.rounded_rectangle((166, 250, 346, 700), 34, fill=255); l.halo(m, GREEN, 40, .9); l.shape(m, gradient(512, 1024, [(0, WHITE), (.25, (190, 255, 220)), (.45, (20, 200, 140)), (.7, (0, 90, 90)), (1, (0, 0, 0))]))
    for k in range(40): x, y = R(180, 332), R(270, 680); l.rect((x, y, x + 5, y + 9), WHITE, 255)
    for i, ch in enumerate("VOLT"): l.text((256, 330 + i * 92), ch, "tech", 90, (10, 30, 60), 80)
    l.text((256, 130), "ICE", "tech", 150, WHITE, 255, CYAN); l.text((256, 800), "ZERO", "tech", 110, YELLOW, 255, GREEN); l.text((256, 910), "SLEEP", "tech", 96, YELLOW, 255, GREEN); out.append(l)
    l = picture(512, 1024, [(0, (90, 0, 160)), (.5, (255, 30, 150)), (1, (255, 140, 60))]); 
    for k in range(13): l.line([(R(-60, 200), 60 + k * 58), (R(250, 560), 20 + k * 58)], pick([CYAN, YELLOW, WHITE, VIOLET]), R(4, 26), 240)
    m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m)      # somebody running
    d.ellipse((276, 270, 350, 350), fill=255)
    for p, w in ((((300, 350), (240, 520)), 76), (((290, 380), (372, 450), (430, 392)), 34), (((280, 380), (188, 420), (150, 500)), 34), (((250, 520), (340, 610), (300, 740)), 48), (((236, 520), (170, 640), (64, 660)), 46)): d.line(p, fill=255, width=w, joint="curve"); [d.ellipse((q[0] - w // 2, q[1] - w // 2, q[0] + w // 2, q[1] + w // 2), fill=255) for q in p]
    l.shape(m, (24, 4, 50), 60); l.text((256, 850), "RUN", "fat", 170, WHITE, 255, PINK); l.text((256, 960), "THE CITY", "tech", 60, YELLOW); out.append(l)
    l = picture(512, 1024, [(0, (8, 16, 60)), (1, (30, 4, 70))])
    for ox, oy, c, f in ((256, 330, ORANGE, 1), (256, 690, PINK, -1)):
        for k in range(40): t = k / 39; x, y = ox + f * 130 * math.sin(t * 3.6 - .6), oy - 170 + 340 * t; r = 46 * math.sin(math.pi * min(t * 1.15 + .12, 1)) + 5; m = Image.new("L", (512, 1024)); ImageDraw.Draw(m).ellipse((x - r, y - r, x + r, y + r), fill=255); l.shape(m, tuple(int(v) for v in np.array(c) * (.6 + .4 * (k % 4 > 0))) if k % 9 else WHITE, 250)
    for i, ch in enumerate("錦鯉"): l.text((420, 90 + i * 100), ch, "jp", 86, WHITE, 255, CYAN)
    l.text((256, 960), "KOI CLUB", "tech", 66, CYAN, 255, BLUE); out.append(l)
    l = picture(512, 1024, [(0, (70, 10, 30)), (.6, (200, 50, 30)), (1, (60, 6, 30))]); l.text((256, 170), "चाय", "hindi", 210, YELLOW, 255, ORANGE); m = Image.new("L", (512, 1024)); d = ImageDraw.Draw(m); d.polygon([(150, 480), (362, 480), (330, 790), (182, 790)], fill=255); l.halo(m, ORANGE, 30, .6); l.shape(m, gradient(512, 1024, [(0, (255, 220, 170)), (.5, (230, 150, 80)), (.78, (150, 70, 30)), (1, (0, 0, 0))]), 220)
    for k in range(3): l.line([(200 + k * 56 + 16 * math.sin(j / 3 + k), 460 - j * 9) for j in range(18)], WHITE, 7, 200)
    l.text((256, 900), "CHAI BAR", "tech", 72, WHITE, 255, PINK); l.text((256, 970), "OPEN ALL NIGHT", "tech", 34, CYAN); out.append(l)
    for l, c in zip(out, (PINK, CYAN, YELLOW, CYAN, GREEN, PINK, ORANGE, ORANGE)): scan(l); frame(l, c)
    return out
def ads_wide():
    out = []
    for text, kind, c, h, bg in (("HARDMODE", "tech", WHITE, CYAN, (10, 12, 26)), ("FUTURE NOW", "tech", WHITE, PINK, (60, 10, 90)), ("KAIJU MOTORS", "fat", YELLOW, ORANGE, (90, 10, 30)), ("NOVA BANK", "tech", CYAN, BLUE, (6, 24, 70)),
                                 ("PIXEL ARCADE", "fat", PINK, VIOLET, (30, 6, 60)), ("NEON NAGAR", "tech", WHITE, PINK, (90, 20, 140)), ("MASALA BYTES", "fat", ORANGE, RED, (60, 14, 10)), ("ZEN PHARMA", "tech", GREEN, GREEN, (4, 40, 40))):
        l = picture(1024, 256, [(0, bg), (.55, tuple(min(255, int(v * 2.2)) for v in bg)), (1, bg)], 170)
        for _ in range(7): x = R(0, 1000); l.line([(x, 0), (x - 130, 256)], h, R(2, 12), 130)
        size = 170
        while font(kind, size).getlength(text) > 940: size -= 6
        l.text((512, 120 if size < 130 else 128), text, kind, size, c, 255, h); scan(l, 5); frame(l, h, 8); out.append(l)
    return out
def ads_strip():
    out = []
    for text, kind, size, c, h, bg in (("ホテル夢見", "jp", 104, WHITE, PINK, (150, 10, 80)), ("居酒屋竜宮", "jp", 104, YELLOW, RED, (110, 10, 20)), ("RUNNING", "tech", 96, WHITE, ORANGE, (190, 70, 10)), ("電脳街", "jp", 108, CYAN, BLUE, (8, 20, 70)),
                                       ("CYBER", "fat", 108, PINK, VIOLET, (30, 6, 60)), ("薬局二四", "jp", 104, WHITE, GREEN, (4, 80, 60)), ("DANGER", "tech", 100, YELLOW, RED, (80, 6, 10)), ("音楽喫茶", "jp", 104, WHITE, VIOLET, (80, 20, 150))):
        l = tall(text, kind, size, 128, 1024, c, h, bg); l.g = l.g.point(lambda v: max(v, 120)); frame(l, h, 5); out.append(l)
    return out
def ads_small():
    out = []
    for i in range(16):
        bg, c = pick([(20, 10, 50), (150, 10, 70), (10, 60, 120), (170, 60, 10), (240, 240, 250)]), pick(NEON); l = Layer(256, 256, bg, 170); dark = sum(bg) > 600; c = (200, 20, 80) if dark else c; k = i % 8
        if k == 0: l.text((128, 128), pick("酒茶寿司肉魚"), "jp", 170, c, 255, c)
        elif k == 1: l.text((128, 96), "24", "tech", 110, c, 255, c); l.text((128, 196), "HOURS", "tech", 42, WHITE if not dark else (20, 20, 40))
        elif k == 2: l.line([(60, 60), (196, 60), (196, 196), (60, 196), (60, 60)], c, 16); l.line([(100, 160), (156, 96)], c, 16)
        elif k == 3: l.line([(128, 40), (128, 176)], c, 26); l.line([(74, 130), (128, 196), (182, 130)], c, 26)
        elif k == 4: l.text((128, 128), pick(["BAR", "GYM", "ATM", "VR"]), "tech", 92, c, 255, c)
        elif k == 5:
            for j in range(4): l.rect((40, 50 + j * 44, R(120, 216), 76 + j * 44), pick(NEON), 240)
        elif k == 6: m = Image.new("L", (256, 256)); ImageDraw.Draw(m).ellipse((44, 44, 212, 212), outline=255, width=22); l.halo(m, c, 10); l.shape(m, c); l.text((128, 128), "?", "fat", 110, c)
        else: l.text((128, 128), pick(["चाय", "पान"]), "hindi", 100, c, 255, c)
        frame(l, c, 6); out.append(l)
    return out
def shops():
    """Fronts at street level, 12 x 4.5 m: 1024 x 384."""
    out = []
    for name, kind, c, inside in (("NOODLE HOUSE", "fat", ORANGE, (255, 170, 80)), ("KEBAB 2099", "tech", RED, (255, 120, 90)), ("GAME CENTER", "tech", CYAN, (110, 120, 255)), ("ROBOT REPAIR", "tech", GREEN, (120, 230, 220))):
        l = Layer(1024, 384, (30, 26, 48)); size = 74
        l.rect((0, 0, 1024, 104), (24, 14, 40), 40); l.text((512, 54), name, kind, size, c, 255, c)
        for x in range(0, 1024, 256):
            l.c.paste(gradient(228, 236, [(0, tuple(int(v * .95) for v in inside)), (.7, tuple(int(v * .55) for v in inside)), (1, tuple(int(v * .3) for v in inside))]), (x + 14, 120)); ImageDraw.Draw(l.g).rectangle((x + 14, 120, x + 241, 355), fill=170)
            for k in range(3): 
                y = 176 + k * 56; l.rect((x + 24, y + 30, x + 232, y + 36), (40, 24, 40), 20)
                for j in range(7): w = R(10, 22); l.rect((x + 30 + j * 29, y + 30 - R(12, 34), x + 30 + j * 29 + w, y + 30), np.array(pick(NEON)) * .7, 150)
            if rng.random() < .6: px = x + R(60, 180); l.rect((px - 16, 230, px + 16, 355), (24, 14, 30), 0); ImageDraw.Draw(l.c).ellipse((px - 13, 200, px + 13, 230), fill=(24, 14, 30)); ImageDraw.Draw(l.g).ellipse((px - 13, 200, px + 13, 230), fill=0)
        l.rect((0, 356, 1024, 384), (20, 18, 34)); l.rect((0, 104, 1024, 109), c, 255); out.append(l)
    return out

layers = [wall_panels(), wall_bands(), wall_flats(), wall_machines(), wall_slabs(), solids()]
p = ads_portrait()
for i in range(0, 8, 2): l = Layer(); l.paste(p[i], (0, 0)); l.paste(p[i + 1], (512, 0)); layers.append(l)                 # 6..9
w = ads_wide()
for i in range(0, 8, 4): l = Layer(); [l.paste(w[i + k], (0, k * 256)) for k in range(4)]; layers.append(l)                 # 10, 11
l = Layer(); [l.paste(s, (k * 128, 0)) for k, s in enumerate(ads_strip())]; layers.append(l)                                 # 12
l = Layer(); [l.paste(s, (k % 4 * 256, k // 4 * 256)) for k, s in enumerate(ads_small())]; layers.append(l)                  # 13
s = shops(); l = Layer(); l.paste(s[0], (0, 0)); l.paste(s[1], (0, 512)); layers.append(l); l = Layer(); l.paste(s[2], (0, 0)); l.paste(s[3], (0, 512)); layers.append(l)     # 14, 15
atlas = Image.new("RGBA", (4 * S, 4 * S))
for i, l in enumerate(layers): atlas.paste(l.rgba(), (i % 4 * S, i // 4 * S))
atlas.save(os.path.join(OUT, "atlas.png"))

# ------------------------------------------------------------------ street: 52 x 52 m, the crossing in the middle
M = 2048; k = M / 52.0; g = (np.arange(M) + .5) / k - 26; X, Z = np.meshgrid(g, g); ax, az = abs(X), abs(Z)
def noise(lo, hi, p):
    fy, fx = np.meshgrid(np.fft.fftfreq(M, 1 / M), np.fft.fftfreq(M, 1 / M), indexing="ij"); fr = np.hypot(fx, fy)
    a = np.where((fr >= lo) & (fr <= hi), 1 / np.maximum(fr, 1) ** p, 0); n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((M, M))) * a).real; return n / n.std()
ROAD, WALK = 5.0, 8.0
away = np.minimum(ax, az); grain = noise(200, 1000, 0); stain = noise(2, 40, 1.2); road = away < ROAD; walk = (away >= ROAD) & (away < WALK)
col = np.array([.085, .083, .12])[None, None] * (1 + .22 * grain + .16 * stain)[..., None]
patchy = noise(1, 9, 1); col[road] *= (1 + .12 * np.sign(patchy) * (abs(patchy) > .9))[road][:, None]
tx, tz = (X / .75) % 1, (Z / .75) % 1; joint = np.minimum(np.minimum(tx, 1 - tx), np.minimum(tz, 1 - tz)) < .035; tone = rng.random((70, 70))[(np.floor(Z / .75).astype(int) + 35) % 70, (np.floor(X / .75).astype(int) + 35) % 70]
pave = np.array([.2, .19, .28])[None, None] * (.85 + .25 * tone + .08 * grain + .1 * stain)[..., None]; pave[joint] *= .45
yard = np.array([.14, .135, .21])[None, None] * (1 + .1 * grain + .12 * stain)[..., None]; big = (np.minimum((X / 3) % 1, 1 - (X / 3) % 1) < .012) | (np.minimum((Z / 3) % 1, 1 - (Z / 3) % 1) < .012); yard[big] *= .4
col = np.where(walk[..., None], pave, np.where(road[..., None], col, yard)); curb = abs(away - ROAD - .15) < .15; col[curb] = [.33, .31, .42]; col[abs(away - ROAD + .12) < .12] *= .4
def paint(m, c, wear=.85): col[m] = col[m] * (1 - wear) + np.array(c) * wear * (1 + .1 * grain[m])[:, None]
far = np.maximum(ax, az)
for a, b in ((X, Z), (Z, X)):
    arm = (abs(b) > 10.2)
    paint(arm & (abs(abs(a) - .12) < .05) & (abs(b) < 15), [.75, .6, .15]); paint(arm & (abs(a) < .07) & (abs(b) >= 15) & ((b % 4) < 2), [.7, .68, .75])
    paint(arm & (abs(abs(a) - 4.6) < .06), [.5, .85, .95]); paint((abs(abs(b) - 7.6) < 1.5) & (abs(a) < 4.7) & (((a + .4) % 1.25) < .62), [.72, .7, .8], .8); paint((abs(abs(b) - 9.8) < .16) & (abs(a) < 4.6) & (a * b > 0), [.72, .7, .8])
for x, z in ((2.2, 14), (-2.4, -17), (15, -2.1), (-13, 2.3)):
    r = np.hypot(X - x, Z - z); col[r < .42] = [.1, .1, .15]; col[abs(r - .4) < .035] = [.24, .23, .32]; col[(r < .36) & (((X - x) * 8 % 1) < .25)] *= .5
puddle = np.clip((noise(2, 26, 1.1) - .35) * 1.4, 0, 1) * np.where(road, 1, .45); wet = np.clip(.12 + .88 * puddle, 0, 1); col *= (1 - .5 * puddle)[..., None]
srgb = np.clip(col, 0, 1) ** (1 / 2.2)
Image.fromarray((np.dstack([srgb, wet]) * 255).astype("u1"), "RGBA").save(os.path.join(OUT, "street.png"))
