"""Makes the sounds of the Christmas table from nothing, so they are ours: make_sounds.py <output folder>. Run with Blender's Python."""
import sys, wave
import numpy as np

SR, rng = 44100, np.random.default_rng(7)


def band(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / SR)
    s = np.fft.rfft(rng.normal(size=n)) * np.exp(-((np.log(np.maximum(f, 1)) - np.log((lo * hi) ** .5)) / np.log((hi / lo) ** .5)) ** 2)
    a = np.fft.irfft(s, n)
    return a / abs(a).max()


def room(a, length, mix, dull=3000):
    n = int(SR * length)
    r = band(n, 200, dull) * np.exp(-np.arange(n) / SR * 6 / length)
    size = len(a) + n
    wet = np.fft.irfft(np.fft.rfft(a, size) * np.fft.rfft(r, size), size)
    return np.pad(a, (0, n)) + wet / abs(wet).max() * mix * abs(a).max()


def save(name, a, peak=.85):
    a = a / abs(a).max() * peak
    a[-400:] *= np.linspace(1, 0, 400)
    w = wave.open(f"{sys.argv[1]}/{name}.wav", "wb"); w.setparams((1, 2, SR, len(a), "NONE", "")); w.writeframes((a * 32767).astype("<i2").tobytes()); w.close()


t = lambda s: np.arange(int(SR * s)) / SR
# a hand bell: partials of cast brass, struck twice as it is set down
x = t(3.2)
one = sum(g * np.sin(2 * np.pi * f * x + p) * np.exp(-x * d) for f, g, d, p in ((1180, .5, 1.5, 0), (1186, .4, 1.6, 1), (2390, 1, 2.2, 2), (2402, .6, 2.4, 0), (3560, .5, 3.4, 1), (5010, .45, 5, 2), (6720, .3, 8, 0), (9100, .2, 14, 1)))
one[:300] += band(300, 3000, 12000) * .5
bell = np.zeros(int(SR * 3.8)); bell[:len(one)] += one; k = int(.31 * SR); bell[k:k + len(one)] += one[:len(bell) - k] * .55
save("bell", room(bell, .7, .15))
# a wick catching
x = t(.8)
save("candle_light", band(len(x), 500, 5000) * (np.exp(-((x - .07) / .035) ** 2) + .4 * np.exp(-((x - .22) / .13) ** 2)) + band(len(x), 60, 300) * np.exp(-((x - .16) / .09) ** 2) * .5, .5)
# a breath, and the wick smoking
x = t(1.0)
save("candle_out", band(len(x), 250, 1800) * np.exp(-((x - .16) / .075) ** 2) + band(len(x), 3500, 9000) * np.exp(-np.maximum(x - .22, 0) * 7) * (x > .2) * .14, .6)
# four chair legs dragged over stone: they stick and slip
x = t(2.7)
speed = np.sin(np.pi * np.clip(x / 2.55, 0, 1)) ** .7
rate = np.cumsum(38 + 85 * speed + 14 * np.interp(x, np.linspace(0, 2.7, 40), rng.normal(size=40))) / SR
saw = (1 - (rate % 1)) ** 5
scrape = saw * band(len(x), 220, 1500) * 1.2 + saw * band(len(x), 1500, 5200) * .35 + band(len(x), 90, 420) * .35
wobble = np.interp(x, np.linspace(0, 2.7, 24), rng.uniform(.45, 1, 24))
save("chair", room(scrape * speed * wobble, .6, .3))


def crow(notes):
    """A rooster's call: a buzzing source with a gliding pitch, through the shape of an open beak."""
    out = []
    for length, pitches, loud in notes:
        x = t(length)
        f0 = np.interp(x / length, np.linspace(0, 1, len(pitches)), pitches)
        f0 = f0 * (1 + .012 * np.sin(2 * np.pi * 27 * x) + .006 * np.interp(x, np.linspace(0, length, 60), rng.normal(size=60)))
        ph = 2 * np.pi * np.cumsum(f0) / SR
        a = np.zeros_like(x)
        for h in range(1, 13):
            f = f0 * h
            shape = np.exp(-((f - 1500) / 750) ** 2) + .55 * np.exp(-((f - 3100) / 900) ** 2) + .1 * np.exp(-((f - 5200) / 1300) ** 2) + .05
            a += shape * np.sin(ph * h + h) * (f < 9000)
        a *= 1 + .35 * np.sin(ph * .5)  # hoarse
        a += band(len(x), 1500, 5000) * .22
        env = np.clip(x / .035, 0, 1) * np.clip((length - x) / .06, 0, 1)
        out += [a * env * np.interp(x / length, np.linspace(0, 1, len(loud)), loud), np.zeros(int(SR * .035))]
    return np.concatenate(out)


call = crow([(.2, [520, 690, 640], [.6, .8, .5]), (.17, [700, 860, 800], [.7, .9, .6]), (.3, [780, 990, 930], [.9, 1, .8]), (1.05, [860, 1010, 960, 830, 640, 470], [.9, 1, 1, .8, .5, .15])])
f = np.fft.rfftfreq(len(call), 1 / SR)
call = np.fft.irfft(np.fft.rfft(call) / (1 + (f / 3800) ** 4), len(call))  # out in the yard, through a wall
save("rooster", room(call, 1.6, .5, 1800))
