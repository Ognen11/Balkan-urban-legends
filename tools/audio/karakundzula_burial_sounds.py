"""Makes the sounds of the Karakundzula burying someone. Earth and the fall are pure maths. The voices are
layered from recordings already in SFX, so it needs Blender's own sound reader:
blender -b --python karakundzula_burial_sounds.py -- <SFX folder> <output folder>"""
import os
import sys
import wave
import aud
import numpy as np

SR = 32000
rng = np.random.default_rng(5)
source, out = sys.argv[sys.argv.index('--') + 1:]


def band(x, lo, hi):
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spectrum / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4), len(x))


def save(name, x, peak):
    x = (x / np.abs(x).max() * peak * 32767).astype(np.int16)
    with wave.open(os.path.join(out, name + '.wav'), 'wb') as file:
        file.setparams((1, 2, SR, 0, 'NONE', ''))
        file.writeframes(x.tobytes())


def noise(n, lo, hi):
    x = band(rng.standard_normal(n), lo, hi)
    return x / x.std()


def earth(weight, seconds=1.1):
    """An armful of wet earth: one dull blow, then lumps and crumbs settling."""
    n = int(SR * seconds)
    t = np.arange(n) / SR
    x = noise(n, 35, 170 / weight) * np.exp(-t * 17) * 1.0 + noise(n, 200, 1400) * np.exp(-t * 26) * .35
    for _ in range(int(46 * weight)):
        at, k = int(SR * rng.gamma(2, .09)), int(SR * rng.uniform(.01, .05))
        if at + k < n:
            x[at:at + k] += noise(k, 150, rng.uniform(600, 3500)) * np.exp(-np.linspace(0, 5, k)) * rng.uniform(.03, .30)
    return x * np.minimum(1, (seconds - t) * 10)


def scoop(seconds=.7):
    """Claws dragged through the heap."""
    n = int(SR * seconds)
    t = np.arange(n) / SR
    grain = np.abs(noise(n, 12, 70))
    return noise(n, 350, 3800) * grain * np.sin(np.pi * np.minimum(1, t / seconds)) ** 1.5 + .5 * noise(n, 80, 400) * np.sin(np.pi * t / seconds) ** 2


def body_fall(seconds=1.3):
    """A whole person onto the floor of a grave: hips, back, head, arms."""
    n = int(SR * seconds)
    x = np.zeros(n)
    for at, gain, high in ((0, 1, 120), (.07, .9, 160), (.15, .55, 260), (.24, .3, 300)):
        k, m = int(SR * at), int(SR * .5)
        t = np.arange(m) / SR
        x[k:k + m] += (noise(m, 30, high) * np.exp(-t * 15) + .22 * noise(m, 250, 1500) * np.exp(-t * 32)) * gain
    x[:int(SR * 1.1)] += .5 * earth(1.0)[:int(SR * 1.1)]
    return x


def recording(path, start_at=.08):
    """A recording from the game, from where it gets loud, and a reader that plays it slower or faster."""
    x = np.asarray(aud.Sound(os.path.join(source, path)).rechannel(1).resample(SR, True).data()).ravel()
    x = x[np.flatnonzero(np.abs(x) > start_at * np.abs(x).max())[0]:]
    return lambda rate, seconds: np.interp(np.arange(int(SR * seconds)) * rate, np.arange(len(x)), x, right=0)


def room(x, seconds=.9, amount=.3):
    """The dark around the voice."""
    n = int(SR * seconds)
    tail = noise(n, 200, 2500) * np.exp(-np.arange(n) / SR * 6)
    wet = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(tail, len(x) + n))[:len(x)]
    return x / np.abs(x).max() + amount * wet / np.abs(wet).max()


# No flutter and no growl under either voice: that made them sound like an engine that will not start.
def laugh(seconds=2.3):
    """Two old voices laughing not quite together, the lower one a little late."""
    voice = recording('BabaRogaSFX/baba_roga_cackle.mp3')
    late = int(SR * .045)
    y = voice(.80, seconds) + .7 * np.concatenate((np.zeros(late), voice(.72, seconds)))[:int(SR * seconds)]
    return room(band(y, 140, 5000)) * np.minimum(1, (seconds - np.arange(len(y)) / SR) * 4)


def scream(seconds=1.5):
    """It drops in front of your face: one hard shriek with a lower throat under it."""
    high = recording('BabaRogaSFX/randomscream.mp3')(1.18, seconds)
    throat = recording('DrekavacSFX/MosterScreamInPlace.mp3')(.86, seconds)
    t = np.arange(len(high)) / SR
    y = high / np.abs(high).max() + .8 * band(throat, 250, 7000) / np.abs(throat).max()
    return room(np.tanh(y * 1.6), .7, .25) * np.minimum(1, t * 200) * np.exp(-np.maximum(0, t - .75) * 5)


def cry(seconds=1.6):
    """The victim, going over backwards."""
    y = recording('BabaRogaSFX/randomscream.mp3')(.74, seconds)
    t = np.arange(len(y)) / SR
    return room(band(y, 200, 5000), .5, .15) * np.minimum(1, t * 60) * np.exp(-np.maximum(0, t - .8) * 6)


for i, weight in enumerate((.9, 1.15, 1.4)):
    save('earth_%d' % (i + 1), earth(weight), .85)
save('earth_scoop', scoop(), .6)
save('body_fall', body_fall(), .95)
save('laugh', laugh(), .92)
save('scream', scream(), .95)
save('cry', cry(), .8)
print('SOUNDS done')
