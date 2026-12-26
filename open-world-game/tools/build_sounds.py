"""Calculates all sounds of the game into sounds/*.wav, with their import settings.
Run: python3 tools/build_sounds.py   (needs numpy)
Phone speakers play next to nothing below 300 Hz, so everything important has enough above that."""
import os, wave
import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "sounds")
rng = np.random.default_rng(7)
TAU = 2 * np.pi


def time(seconds): return np.arange(int(seconds * RATE)) / RATE
def noise(n, *bands):
    """Noise that repeats without a seam. bands: (middle in Hz, width in octaves, strength)."""
    f = np.fft.rfftfreq(n, 1 / RATE); shape = np.zeros(len(f)); f[0] = 1e-3
    for middle, width, strength in bands: shape += strength * np.exp(-(np.log2(f / middle) / width) ** 2)
    out = np.fft.irfft(shape * np.exp(1j * rng.uniform(0, TAU, len(f))), n)
    return out / np.abs(out).max()
def ring(source, modes, seconds=.25):
    """Lets a repeating source sound through a body. modes: (Hz, decay in s, strength)."""
    t = time(seconds); body = sum(a * np.sin(TAU * f * t) * np.exp(-t / d) for f, d, a in modes)
    return np.fft.irfft(np.fft.rfft(source) * np.fft.rfft(body, len(source)), len(source))
def struck(seconds, modes): t = time(seconds); return sum(a * np.sin(TAU * f * t + rng.uniform(0, 6)) * np.exp(-t / d) for f, d, a in modes)
def burst(seconds, decay, *bands): t = time(seconds); return noise(len(t), *bands) * np.exp(-t / decay)
def add(into, what, at, strength=1.):
    i = int(at * RATE); n = min(len(what), len(into) - i); into[i:i + n] += what[:n] * strength
def add_round(into, what, at, strength=1.): np.add.at(into, (int(at * RATE) + np.arange(len(what))) % len(into), what * strength)


def save(name, samples, peak, loop=False):
    samples = samples - samples.mean(); samples = samples / np.abs(samples).max() * peak
    if not loop:                                              # no clicks at the ends
        n = min(40, len(samples) // 8); samples[:n] *= np.linspace(0, 1, n); m = len(samples) // 6; samples[-m:] *= np.linspace(1, 0, m)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE); f.writeframes((samples * 32767).astype("<i2").tobytes())
    settings = os.path.join(OUT, name + ".wav.import")
    if not os.path.exists(settings):
        with open(settings, "w") as f:
            f.write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[deps]\n\nsource_file="res://sounds/%s.wav"\n\n[params]\n\n'
                    'force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nedit/trim=false\nedit/normalize=false\n'
                    'edit/loop_mode=%d\nedit/loop_begin=0\nedit/loop_end=-1\ncompress/mode=2\n' % (name, 2 if loop else 1))
    print("%-14s %5.2f s  loudness %.3f" % (name, len(samples) / RATE, np.sqrt((samples ** 2).mean())))


def engine(rpm, seconds, modes, hiss, drive):
    """A four-cylinder four-stroke engine: two bangs per turn, each cylinder a little different."""
    bangs = round(rpm / 30 * seconds / 4) * 4; n = round(bangs * 30 / rpm * RATE); push = np.zeros(n)
    cylinders = [1., .86, .95, .8]
    for k in range(bangs):
        at = (k + rng.normal(0, .012)) * n / bangs; i = int(at) % n
        push[i] += cylinders[k % 4] * rng.uniform(.9, 1.05); push[(i + 1) % n] += (at % 1) * .3
    beat = np.arange(n) * bangs / n % 1
    out = ring(push, modes); out /= np.abs(out).max()
    out += hiss * noise(n, (1800, 1.1, 1), (4200, .8, .5)) * np.exp(-beat * 2.2) + .12 * np.sin(TAU * np.arange(n) * (bangs / 2) / n)
    return np.tanh(drive * out)


os.makedirs(OUT, exist_ok=True)
# ------------------------------------------------------------------ the car
save("engine_low", engine(1500, 1.6, [(62, .05, .6), (118, .04, .7), (225, .035, .9), (430, .03, 1), (820, .018, 1), (1500, .01, .8)], .3, 1.8), .7, True)
save("engine_high", engine(4200, 1.6, [(140, .03, .6), (285, .022, .9), (560, .02, 1), (1150, .013, 1), (2300, .008, .9)], .3, 2.2), .6, True)
t = time(1.1); whirr = np.sin(TAU * np.cumsum(95 + 25 * np.sin(TAU * 7 * t)) / RATE * 3) * (.6 + .4 * np.sin(TAU * 7 * t)) + .5 * noise(len(t), (900, 1, 1))
whirr *= np.clip((.75 - t) / .08, 0, 1); go = engine(1900, 1.1, [(62, .05, 1), (118, .04, .9), (260, .03, .6), (800, .008, .3)], .2, 1.8); go = np.resize(go, len(t)) * np.clip((t - .62) / .12, 0, 1)
save("starter", whirr * .45 + go, .6)
n = int(2 * RATE); save("squeal", noise(n, (830, .035, 1), (1240, .03, .7), (1690, .04, .45), (2500, .05, .25), (1300, .8, .06)), .6, True)
save("road", noise(n, (110, .8, 1), (420, .8, .35), (1500, .9, .1)), .6, True)
save("wind", noise(int(3 * RATE), (320, .7, 1), (900, .6, .35)) * (1 + .25 * np.sin(TAU * np.arange(3 * RATE) / (1.5 * RATE))), .6, True)
stones = noise(n, (180, .8, .6), (700, .8, .3)) * .5
for _ in range(420): add_round(stones, burst(.03, .006, (rng.uniform(900, 3800), .5, 1)), rng.uniform(0, 2), rng.uniform(.1, .6))
save("offroad", stones, .6, True)
def horn():
    t = time(.55); out = sum(np.sin(TAU * f * k * t) / k ** 1.1 for f in (415, 523) for k in range(1, 8)); return out * np.minimum(np.minimum(t / .012, (.55 - t) / .06), 1)
save("horn", np.tanh(horn() * .5), .6)
def metal(seconds, low): return struck(seconds, [(low * r, .5 / r ** .7 * rng.uniform(.5, 1), rng.uniform(.4, 1) / r ** .4) for r in (1, 1.47, 2.09, 2.56, 3.39, 4.08, 5.2, 6.7, 8.9)])
for i, low in enumerate((150, 185)):
    out = burst(1., .09, (160, 1, 1), (700, 1.2, .8), (2600, 1, .5)) * 1.6 + metal(1., low) * .25
    for _ in range(14): add(out, struck(.18, [(rng.uniform(2800, 7000), .04, 1)]), rng.uniform(.08, .6), rng.uniform(.03, .14))
    save("crash_%d" % (i + 1), np.tanh(out * 1.4), .85)
save("bump", burst(.35, .05, (95, .8, 1), (380, .9, .5)) + metal(.35, 210) * .06, .7)
out = np.zeros(int(.5 * RATE)); add(out, burst(.05, .008, (2200, .7, 1)), 0, .5); add(out, burst(.4, .05, (85, .7, 1), (300, .8, .5)), .09, 1.); add(out, burst(.05, .01, (1500, .7, 1)), .1, .5); save("door", out, .7)
save("gear", burst(.09, .012, (420, .7, 1), (1700, .6, .5)), .4)

# ------------------------------------------------------------------ on foot
for i in range(3):
    t = time(.2); out = noise(len(t), (2600 + 300 * i, .9, 1), (700, .7, .4)) * np.sin(np.pi * np.clip(t / .17, 0, 1)) ** 1.5; add(out, burst(.1, .02, (110, .7, 1)), .02, .5); save("grass_%d" % (i + 1), out, .4)
    out = burst(.16, .014, (150 + 15 * i, .8, 1), (900 + 90 * i, .8, .6)); add(out, burst(.06, .01, (2100, .7, 1)), .035, .3); save("step_%d" % (i + 1), out, .5)

# ------------------------------------------------------------------ all around
LONG = 12
def breeze(strength): t = time(LONG); return noise(len(t), (260, .8, 1), (800, .8, .3)) * (1 + .5 * np.sin(TAU * t / 6) + .25 * np.sin(TAU * t / 4)) * strength
day = breeze(.16)
for bird in range(7):
    at = rng.uniform(0, LONG); pitch = rng.uniform(2300, 4300); near = rng.uniform(.12, .5); kind = bird % 3
    for k in range(rng.integers(3, 8)):
        length = (.07, .13, .05)[kind]; t = time(length); shape = np.sin(np.pi * t / length) ** 2
        bend = (1 + .35 * t / length, 1.15 - .3 * t / length, 1 + .18 * np.sin(TAU * 38 * t))[kind]
        add_round(day, np.sin(TAU * np.cumsum(pitch * bend) / RATE) * shape, at + k * (.16, .22, .085)[kind] + rng.uniform(0, .02), near)
save("day", day, .5, True)
night = breeze(.1); t = time(LONG)
for pitch, rate, strength in ((4150, 2.5, .3), (4550, 1.75, .2), (3700, 1.25, .12)):       # crickets: three pulses, a pause
    chirp = np.mod(t * rate, 1); night += np.sin(TAU * round(pitch * LONG) / LONG * t) * strength * (chirp < .42) * np.sin(np.pi * np.clip(chirp / .42, 0, 1) * 3) ** 2
save("night", night, .45, True)
hum = noise(len(t), (75, .7, 1), (260, .9, .4), (1100, .8, .07)) + .1 * sum(np.sin(TAU * f * t) / k for k, f in enumerate((50, 100, 150, 300), 1))
for _ in range(5): s = time(2.4); add_round(hum, noise(len(s), (300, .8, 1), (900, .6, .3)) * np.sin(np.pi * s / 2.4) ** 2, rng.uniform(0, LONG), rng.uniform(.3, .6))   # cars somewhere
for at, f in ((3.1, 390), (8.4, 470)): s = time(.5); add_round(hum, np.sin(TAU * f * s) * np.sin(np.pi * s / .5), at, .06)
save("city", hum, .5, True)
water = np.zeros(int(6 * RATE)) + noise(int(6 * RATE), (500, .8, .3)) * .1
for _ in range(16): s = time(rng.uniform(.7, 1.5)); add_round(water, noise(len(s), (rng.uniform(450, 1100), .8, 1)) * np.sin(np.pi * s / s[-1]) ** 2, rng.uniform(0, 6), rng.uniform(.2, .6))
save("water", water, .5, True)
save("click", burst(.05, .006, (1700, .5, 1)) + struck(.05, [(1250, .008, .5)]), .35)

# ------------------------------------------------------------------ helicopter: five blades that chop the air, over a turbine
t = time(2.0); chop = np.zeros(len(t))
for k in range(28): add_round(chop, burst(.13, .022, (70, .7, 1), (190, .8, .7), (520, .8, .35)) * (1 + .12 * np.sin(TAU * k / 7)), k / 14, 1.)
whine = sum(a * np.sin(TAU * f * t) for f, a in ((610, .5), (1220, .3), (1835, .2))) * .05 + noise(len(t), (2400, .8, .12), (120, .8, .3)) * .35
save("rotor", np.tanh(chop / np.abs(chop).max() * 2.2) + whine, .7, True)

# ------------------------------------------------------------------ weapons
def shot(seconds, crack, body, tail):
    """A sharp crack, the thump of the gas and what comes back from the hills."""
    t = time(seconds); out = np.zeros(len(t)); add(out, burst(.05, .004, (3200, 1.2, 1)), 0, crack); add(out, burst(.2, .022, (520, 1., 1), (1500, .9, .6)), .001, body); add(out, burst(seconds - .02, tail, (420, 1.1, 1), (1100, .9, .35)), .012, .32); return np.tanh(out / np.abs(out).max() * 3.2)
save("shot_pistol", shot(.55, .9, 1., .09), .75)
save("shot_smg", shot(.4, 1., .8, .06), .65)
save("shot_rifle", shot(.75, 1.2, 1., .13), .8)
save("shot_sniper", shot(1.5, 1.3, 1.2, .3), .9)
s = time(2.6); out = burst(2.6, .5, (90, 1., 1), (260, 1., .8), (700, 1.1, .45)); add(out, burst(.4, .05, (400, 1.4, 1), (1800, 1.2, .5)), 0, 1.3)
for _ in range(45): add(out, burst(.1, .012, (rng.uniform(600, 2600), .5, 1)), rng.uniform(.25, 1.7), rng.uniform(.02, .12))
save("explosion", np.tanh(out * 2.4), .95)
s = time(1.1); out = np.zeros(len(s))
for at, f, a in ((.02, 1900, .7), (.09, 1300, .5), (.55, 1500, .8), (.63, 2300, .5), (.93, 1100, 1.), (.98, 2600, .5)): add(out, burst(.09, .009, (f, .5, 1)) + struck(.09, [(f * 1.3, .012, .35)]), at, a)
save("reload", out, .45)
save("empty", burst(.05, .005, (2400, .5, 1)) + struck(.05, [(1900, .007, .5)]), .35)
save("hit", burst(.16, .02, (300, .8, 1), (900, .8, .5)), .6)
s = time(.55); save("money", (np.sin(TAU * 1319 * s) * np.exp(-s / .09) + np.where(s > .09, np.sin(TAU * 1976 * s) * np.exp(-(s - .09) / .16), 0)), .4)

# ------------------------------------------------------------------ aeroplanes, police
def jet():
    n = int(2.4 * RATE); t = np.arange(n) / RATE; whine = sum(a * np.sin(TAU * round(f * 2.4) / 2.4 * t + p) for f, a, p in ((2150, .10, 0), (2166, .08, 1), (3320, .05, 2), (1090, .07, 3)))
    return noise(n, (420, 1.3, 1), (1300, 1.2, .6), (3500, .9, .25)) + whine
save("jet", jet(), .7, True)
def wail(low, high, seconds, times):
    n = int(seconds * RATE); t = np.arange(n) / n; f = low + (high - low) * (.5 - .5 * np.cos(TAU * t * times)); cycles = f.sum() / RATE; phase = TAU * np.cumsum(f) / RATE * round(cycles) / cycles
    return np.tanh(2.2 * (np.sin(phase) + .35 * np.sin(2 * phase)) ) 
save("siren", wail(620, 1350, 3.2, 1), .5, True)
save("alarm", np.tanh(3 * np.sin(TAU * 740 * time(1.2))) * (np.arange(int(1.2 * RATE)) % (.4 * RATE) < .26 * RATE), .45, True)
# ------------------------------------------------------------------ the phone
def melody(seconds, notes):
    out = np.zeros(int(seconds * RATE))
    for at, f in notes: s = time(.4); add(out, (np.sin(TAU * f * s) + .3 * np.sin(TAU * 2 * f * s) + .12 * np.sin(TAU * 3 * f * s)) * np.exp(-s / .11) * np.minimum(s / .004, 1), at)
    return out
save("ring", melody(2.6, [(k * .16 + r * .8, f) for r in range(2) for k, f in enumerate((988, 1319, 1175, 1568))]), .45)
s = time(3.); save("dial", (np.sin(TAU * 425 * s) * .5) * (np.clip(s / .02, 0, 1) * np.clip((1. - s) / .02, 0, 1)), .22)
# ------------------------------------------------------------------ what breaks at a car
out = burst(1.3, .03, (3200, 1.1, 1), (1300, .8, .5)) * 1.2
for _ in range(70): add(out, struck(.2, [(rng.uniform(2600, 9000), rng.uniform(.01, .05), 1)]), min(rng.exponential(.22), 1.0), rng.uniform(.03, .3))
save("glass", np.tanh(out * 1.3), .75)
n = 2 * RATE; out = noise(n, (260, 1.3, 1), (700, 1, .5)) * (.6 + .4 * noise(n, (3, 1, 1)))
for _ in range(150): add_round(out, burst(.03, .004, (rng.uniform(900, 4500), .6, 1)), rng.uniform(0, 2), rng.uniform(.1, 1.1))
save("fire", np.tanh(out), .5, True)
