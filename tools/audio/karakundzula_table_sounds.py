"""Makes the fire and the little bell of the Karakundzula's death from nothing but maths, so they are free to sell.
python karakundzula_table_sounds.py <output folder>"""
import os
import sys
import wave
import numpy as np

SR = 32000
rng = np.random.default_rng(12)


def band(x, lo, hi):
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spectrum / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4), len(x))


def save(name, x, peak):
    x = (x / np.abs(x).max() * peak * 32767).astype(np.int16)
    with wave.open(os.path.join(sys.argv[1], name + '.wav'), 'wb') as out:
        out.setparams((1, 2, SR, 0, 'NONE', ''))
        out.writeframes(x.tobytes())


def fire(seconds=6):
    """A body-sized fire: a low roar that flutters, fat spitting, hair crackling. Noise made in the
    frequency domain repeats exactly, so it loops."""
    n = SR * seconds
    flutter = band(rng.standard_normal(n), .5, 9)
    roar = band(rng.standard_normal(n), 60, 420) * (1 + .35 * flutter / flutter.std())
    hiss = band(rng.standard_normal(n), 1800, 7000) * (1 + .5 * flutter / flutter.std())
    snaps = np.zeros(n)
    for at in rng.integers(0, n, seconds * 38):
        k = int(SR * rng.uniform(.001, .012))
        snap = rng.standard_normal(k) * np.exp(-np.linspace(0, 6, k)) * rng.uniform(.1, 1) ** 2
        snaps[(at + np.arange(k)) % n] += snap
    return roar / roar.std() * .3 + hiss / hiss.std() * .06 + snaps * 1.6


def bell(seconds=3.5):
    """A hand bell: partials of a small bronze cup, the high ones dying first, some split into slow beats."""
    t = np.arange(int(SR * seconds)) / SR
    x = np.zeros(len(t))
    for ratio, gain, decay in ((.5, .25, 1.0), (1, 1, 1.3), (1.19, .4, 1.9), (2.0, .7, 2.2), (2.74, .5, 3.2), (4.07, .35, 5), (5.4, .25, 8), (8.2, .12, 14)):
        for detune in (-.6, .6):
            x += gain * np.sin(2 * np.pi * (1480 * ratio + detune) * t) * np.exp(-t * decay)
    x[:200] += rng.standard_normal(200) * np.linspace(2, 0, 200)
    return x * np.minimum(1, (seconds - t) * 8)


save('fire', fire(), .7)
save('bell', bell(), .6)
