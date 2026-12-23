"""Makes the sounds of Baba Roga's pot cutscene from nothing but maths, so they are free to sell.
python pot_cutscene_sounds.py <output folder>
victim_voice follows the animation (24 fps): rips at frames 74, 117, 158, 201 and 244."""
import sys, os
import numpy as np
from scipy.signal import butter, sosfilt, lfilter, fftconvolve
from scipy.io import wavfile

SR = 32000
rng = np.random.default_rng(44)


def curve(keys, t):
    k = np.array(keys, float)
    return np.interp(t, k[:, 0], k[:, 1])


def smooth_noise(n, hz):
    m = max(4, int(n / SR * hz) + 4)
    return np.interp(np.linspace(0, m - 1, n), np.arange(m), rng.standard_normal(m))


def band(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)


def formants(x, table):
    out = np.zeros_like(x)
    for f, bw, gain in table:
        r = np.exp(-np.pi * bw / SR)
        a = [1, -2 * r * np.cos(2 * np.pi * f / SR), r * r]
        out += gain * lfilter([1 - r, 0, -(1 - r)], a, x)
    return out


def room(x, length=0.5, mix=0.22):
    n = int(SR * length)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR * 11)
    ir = band(ir, 250, 4200)
    ir /= np.sqrt((ir ** 2).sum())
    return x + mix * fftconvolve(x, ir)[:len(x)]


def save(name, x, peak=0.89):
    x = x / np.abs(x).max() * peak
    f = int(SR * 0.004)
    x[:f] *= np.linspace(0, 1, f)
    x[-f:] *= np.linspace(1, 0, f)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16))
    print(name, round(len(x) / SR, 2), "s rms", round(float(np.sqrt((x ** 2).mean())), 3))


def voice():
    end = 10.75
    t = np.arange(int(SR * end)) / SR
    s74, s117, s158, s201, s244 = [f / 24 for f in (74, 117, 158, 201, 244)]
    pitch = [(0, 170), (.25, 230), (.5, 180), (.8, 190), (1.0, 260), (1.3, 200), (1.6, 230), (1.85, 330), (2.2, 260), (2.55, 250), (2.95, 390),
             (s74, 480), (s74 + .10, 690), (s74 + .5, 640), (s74 + .9, 560), (s74 + 1.15, 380), (4.35, 300), (4.6, 340), (s117, 520), (s117 + .08, 760), (s117 + .45, 700), (s117 + .85, 610),
             (s117 + 1.1, 420), (6.05, 300), (6.3, 380), (s158, 540), (s158 + .1, 800), (s158 + .5, 720), (s158 + .95, 540), (s158 + 1.25, 330), (7.95, 260), (8.2, 360),
             (s201, 480), (s201 + .1, 660), (s201 + .5, 520), (s201 + .8, 300), (9.4, 220), (9.7, 260), (9.95, 390), (s244, 470), (end, 120)]
    loud = [(0, 0), (.05, .25), (.32, .3), (.42, 0), (.78, 0), (.84, .3), (1.15, .34), (1.3, 0), (1.52, 0), (1.6, .4), (2.0, .5), (2.25, .05), (2.5, .1), (2.6, .45), (2.95, .6),
            (s74 - .02, .5), (s74 + .04, 1), (s74 + .85, .9), (s74 + 1.15, .3), (s74 + 1.22, 0), (4.42, 0), (4.46, .5), (s117 - .02, .65), (s117 + .03, 1), (s117 + .75, .92), (s117 + 1.05, .3),
            (s117 + 1.12, 0), (6.1, 0), (6.16, .5), (s158 - .02, .65), (s158 + .03, 1), (s158 + .9, .85), (s158 + 1.2, .25), (s158 + 1.28, 0), (8.0, 0), (8.06, .45), (s201 - .02, .55),
            (s201 + .03, .85), (s201 + .5, .7), (s201 + .8, .15), (s201 + .86, 0), (9.36, 0), (9.42, .25), (9.62, .28), (9.7, .12), (9.78, .4), (s244 - .01, .75), (s244 + .012, 0), (end, 0)]
    rough = [(0, .1), (2.4, .2), (s74, .5), (s74 + .3, .85), (s74 + 1.1, .4), (4.5, .4), (s117 + .2, .9), (s117 + 1, .5), (6.2, .5), (s158 + .2, 1), (s158 + 1.2, .7), (8.1, .7), (s201 + .3, 1), (9.4, .8), (s244, 1), (end, 1)]
    f0 = curve(pitch, t) * (1 + .35 * curve(loud, t)) * (1 + .014 * smooth_noise(len(t), 14) + .012 * np.sin(2 * np.pi * 6.1 * t + smooth_noise(len(t), 2)))
    a, r = curve(loud, t), curve(rough, t)
    f0 *= 1 + r * .022 * smooth_noise(len(t), 90)
    phase = np.cumsum(f0 / SR)
    p = phase % 1
    glottis = np.where(p < .62, np.sin(np.pi * p / .62) ** 2 * (p / .62), 0) - .22
    glottis = np.diff(glottis, prepend=0) * SR / 900
    sub = 1 - r * .42 * (.5 + .5 * np.sign(np.sin(np.pi * phase)))      # the voice splitting in two
    growl = 1 - r * .30 * (.5 + .5 * np.sin(2 * np.pi * 71 * t + 3 * smooth_noise(len(t), 30)))
    breath = rng.standard_normal(len(t)) * (.16 + .55 * r) * (.35 + .65 * (p < .5))
    src = (glottis * sub * growl + breath) * a
    ah = formants(src, [(880, 120, 1.0), (1420, 150, .85), (2850, 240, 1.7), (3700, 320, 1.3), (4900, 450, .7)])
    eh = formants(src, [(650, 110, 1.0), (1850, 170, .8), (2700, 240, 1.6), (3800, 320, 1.3), (4900, 450, .7)])
    w = np.clip(.30 + .35 * smooth_noise(len(t), 1.6), 0, 1)
    x = ah * (1 - w) + eh * w
    x = band(x, 420, 7500, 1) + .9 * band(x, 1500, 6500, 1)   # a throat wide open, heard by a cheap microphone
    x = np.tanh(x / np.percentile(np.abs(x), 99.3) * 2.2)
    # sharp breaths dragged in between the screams
    for at, n in ((.45, .28), (1.33, .2), (2.28, .24), (s74 + 1.24, .24), (s117 + 1.14, .1), (s158 + 1.3, .2), (9.0, .3), (9.25, .12)):
        k = int(n * SR)
        g = formants(rng.standard_normal(k), [(700, 200, .6), (1500, 260, .9), (2600, 400, .8), (4300, 700, .4)]) * np.sin(np.linspace(0, np.pi, k)) ** 1.5
        i = int(at * SR)
        x[i:i + k] += g / np.abs(g).max() * .24
    # what is left when the throat goes
    k, i = int(.5 * SR), int(s244 * SR)
    tt = np.arange(k) / SR
    bub = np.sin(2 * np.pi * np.cumsum(95 + 60 * smooth_noise(k, 22)) / SR) * (np.clip(smooth_noise(k, 34), 0, 2)) + .5 * band(rng.standard_normal(k), 250, 1500) * np.clip(smooth_noise(k, 40), 0, 2)
    x[i:i + k] += bub * np.exp(-tt * 5.5) * .42
    save("victim_voice", room(band(x, 170, 9000, 1), .55, .2))


def crackle(n, rate, decay):
    """Many tiny breaks, as fibres part one after another."""
    x = np.zeros(n)
    for i in np.flatnonzero(rng.random(n) < rate / SR):
        k = min(n - i, int(SR * rng.uniform(.0015, .008)))
        x[i:i + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / k * 5) * rng.uniform(.2, 1)
    return x * decay


def rip(seconds, seed):
    global rng
    rng = np.random.default_rng(seed)
    n = int(SR * seconds)
    t = np.arange(n) / SR
    pull = .42                                           # the joint gives here
    build = np.clip(t / pull, 0, 1) ** 2 * (t < pull) + (t >= pull) * np.exp(-(t - pull) * 7)
    cloth = band(crackle(n, 420, build), 900, 7000) * 1.1
    meat = band(rng.standard_normal(n) * np.clip(.3 + smooth_noise(n, 46), 0, 2), 160, 1300) * build * .5
    x = cloth + meat
    for at, size, low in ((.13, .30, 240), (.27, .45, 190), (pull, 1.35, 120), (pull + .045, .75, 170), (pull + .11, .4, 260)):
        i, k = int((at + rng.uniform(-.015, .015)) * SR), int(.16 * SR)
        u = np.arange(k) / SR
        snap = rng.standard_normal(k) * np.exp(-u * 95) + .8 * np.sin(2 * np.pi * low * u * (1 - u)) * np.exp(-u * 32) + .5 * np.sin(2 * np.pi * low * 5.3 * u) * np.exp(-u * 75)
        x[i:i + k] += snap[:len(x[i:i + k])] * size
    i = int(pull * SR)                                   # wet slap and spatter
    u = t[:n - i]
    x[i:] += band(rng.standard_normal(n - i), 120, 900) * np.exp(-u * 11) * 1.0
    x[i:] += band(crackle(n - i, 75, np.exp(-u * 3.0)), 500, 3800) * 1.7
    return room(np.tanh(x * 1.2), .4, .15)


def squelch():
    n = int(SR * .5)
    t = np.arange(n) / SR
    x = band(rng.standard_normal(n) * np.clip(smooth_noise(n, 60), 0, 2), 180, 1700) * np.sin(np.pi * np.clip(t / .5, 0, 1)) ** .7
    return x + .5 * np.sin(2 * np.pi * np.cumsum(140 + 90 * smooth_noise(n, 18)) / SR) * np.clip(smooth_noise(n, 28), 0, 1) * np.exp(-t * 5)


def spurt():
    """Blood under pressure hitting boards, slowing with the heart."""
    n = int(SR * 2.2)
    t = np.arange(n) / SR
    beat = np.exp(-((t * 2.6) % 1) * 5) * np.exp(-t * 1.0)
    x = band(rng.standard_normal(n), 700, 5200) * beat * .5 + band(crackle(n, 60, .3 + beat), 350, 3000) * 1.3 * np.exp(-t * .8)
    return room(x, .4, .2)


OUT = sys.argv[1]
voice()
save("limb_rip_1", rip(1.25, 5))
save("limb_rip_2", rip(1.25, 8))
rng = np.random.default_rng(21)
save("squelch", squelch(), .7)
save("blood_spurt", spurt(), .7)
