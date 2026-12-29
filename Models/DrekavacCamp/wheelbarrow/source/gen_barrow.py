"""Soft, natural sounds for the old wheelbarrow. Usage: python gen_barrow.py <folder with footstep wavs> <out folder>
The ground and wood textures are cut from the game's own footstep recordings (dirt, grass, gravel, wood), so the wheel
sounds like the same ground the player walks on. Nothing here repeats once a turn, and nothing whistles."""
import sys, glob, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, sosfiltfilt, resample_poly, resample
SR = 32000; rng = np.random.default_rng(11); src, out = sys.argv[1:3]
def filt(x, f, kind, order=2): return sosfiltfilt(butter(order, f, kind, fs=SR, output='sos'), x)
def load(name):
    clips = []
    for path in sorted(glob.glob(f'{src}/{name}_*.wav')):
        rate, x = wavfile.read(path); x = x.astype(float) / 32768
        if x.ndim > 1: x = x.mean(1)
        x = resample_poly(x, SR // 1000, rate // 1000); clips.append(x / np.sqrt(np.mean(x ** 2)))
    return clips
def pitched(x, r): return resample(x, max(8, int(len(x) / r)))
def save(name, x, rms=None, peak=None):
    x = x - x.mean()
    if rms is not None: x = x * 10 ** (rms / 20) / np.sqrt(np.mean(x ** 2))
    if peak is not None: x = x * peak / np.abs(x).max()
    if np.abs(x).max() > .97: x = np.tanh(x / .97) * .97
    wavfile.write(f'{out}/{name}.wav', SR, (x * 32767).astype(np.int16)); print(name, round(len(x) / SR, 2), 's')
def modes(n, fs, ds, gs):
    t = np.arange(n) / SR; return sum(g * np.sin(2 * np.pi * f * t + rng.random() * 6) * np.exp(-t * d) for f, d, g in zip(fs, ds, gs))
def drift(n, rate):
    """slow random movement around 1, circular so the loop has no seam"""
    k = max(4, int(n / SR * rate)); spec = np.zeros(n // 2 + 1, complex); spec[1:k] = rng.standard_normal(k - 1) + 1j * rng.standard_normal(k - 1)
    x = np.fft.irfft(spec, n); return x / np.std(x)
def looped_noise(n, lo, hi, tilt):
    f = np.fft.rfftfreq(n, 1 / SR); mag = np.where(f > 0, np.maximum(f, 1.0) ** tilt, 0) / (1 + (lo / np.maximum(f, .1)) ** 4) / (1 + (f / hi) ** 4)
    x = np.fft.irfft(mag * np.exp(2j * np.pi * rng.random(len(f))), n); return x / np.std(x)
# ---- rolling: 16 s, seamless
N = 16 * SR; roll = np.zeros(N)
def scatter(clips, per_second, length, pitch, gain, spread):
    x = np.zeros(N)
    for i in range(int(per_second * 16)):
        c = pitched(clips[rng.integers(len(clips))], rng.uniform(*pitch)); L = min(len(c), int(rng.uniform(*length) * SR)); a = rng.integers(0, max(1, len(c) - L)); g = c[a:a + L] * np.hanning(L)
        x[(rng.integers(N) + np.arange(L)) % N] += g * 10 ** (rng.normal(0, spread) / 20)
    return x / np.std(x) * gain
dirt, grass, gravel, wood = [load(n) for n in ('dirt', 'grass', 'gravel', 'wood')]
earth = scatter(dirt, 46, (.10, .22), (.55, .85), 1.0, 3)
leaves = scatter(grass, 24, (.10, .25), (.7, 1.0), .34, 4)
grit = scatter(gravel, 9, (.05, .12), (.7, 1.0), .22, 6)
rumble = looped_noise(N, 38, 130, -.6) * (1 + .22 * drift(N, 1.6))
roll = earth * (1 + .20 * drift(N, 2.2)) + leaves + grit + rumble * .85
F = np.fft.rfft(roll); f = np.fft.rfftfreq(N, 1 / SR)          # circular filtering keeps the loop seamless
F *= 1 / (1 + (f / 1500) ** 2) / (1 + (28 / np.maximum(f, .1)) ** 4)   # dull: no hiss, no sub-bass
for f0, q, g in ((118, 5, .5), (205, 6, .45), (340, 7, .3)): F *= 1 + g / (1 + (q * (f / f0 - f0 / np.maximum(f, .1))) ** 2)   # the hollow tub
roll = np.fft.irfft(F, N); env = np.sqrt(np.convolve(np.r_[roll, roll, roll] ** 2, np.hanning(2400) / np.hanning(2400).sum(), 'same')[N:2 * N]); roll *= (np.median(env) / env) ** .35   # no lump stands out in the loop
save('wb_roll_loop', roll, rms=-21)
# ---- creak: dry wood giving way, a run of small uneven ticks through the resonance of the boards. Low and short.
for v, (dur, r0, r1, base) in enumerate([(.42, 24, 41, 1.0), (.70, 34, 22, .86), (.55, 28, 47, 1.12), (.85, 38, 19, .93)]):
    n = int((dur + .25) * SR); x = np.zeros(n); t = .02
    while t < dur:
        q = t / dur; amp = np.sin(np.pi * q) ** .8 * rng.uniform(.35, 1); L = int(.12 * SR); i = int(t * SR); L = min(L, n - i)
        x[i:i + L] += amp * modes(L, np.array([172, 296, 455, 720, 1080]) * base * rng.normal(1, .012, 5), [38, 48, 65, 95, 140], [.7, 1, .7, .32, .12])
        t += rng.normal(1, .22) / (r0 + (r1 - r0) * q)
    air = filt(rng.standard_normal(n), [300, 1300], 'band') * np.interp(np.arange(n) / SR, [0, dur / 2, dur, dur + .2], [0, 1, 0, 0]) * .10
    save(f'wb_creak_{v + 1}', filt(x / np.abs(x).max() + air, 1500, 'low'), peak=.5)
# ---- boards shifting over a bump: real wood steps, lower and duller, two or three together
for v in range(4):
    n = int(.6 * SR); x = np.zeros(n)
    for d, g in ((0, 1), (rng.uniform(.045, .09), .45), (rng.uniform(.12, .19), .25))[:rng.integers(2, 4)]:
        c = pitched(wood[rng.integers(len(wood))], rng.uniform(.55, .78)); i = int(d * SR); L = min(len(c), n - i); x[i:i + L] += c[:L] * g
    x[-3200:] *= np.linspace(1, 0, 3200); save(f'wb_rattle_{v + 1}', filt(filt(x, 1100, 'low'), 70, 'high'), peak=.55)
# ---- bumping into something, and setting the legs down
n = int(.7 * SR); x = np.zeros(n); c = pitched(wood[2], .45); x[:min(n, len(c))] += c[:n] / np.abs(c).max(); m = modes(n, [74, 121, 214, 335], [13, 17, 25, 36], [1, .8, .5, .25]); x += m / np.abs(m).max() * .8
c = pitched(wood[4], .7); i = int(.10 * SR); x[i:i + len(c)] += c[:n - i] / np.abs(c).max() * .3; x[-3200:] *= np.linspace(1, 0, 3200); save('wb_thud', filt(x, 1200, 'low'), peak=.85)
n = int(.6 * SR); x = np.zeros(n)
for d, g, k in ((0, 1, 1), (.12, .7, 3)):
    c = pitched(wood[k], .58); i = int(d * SR); L = min(len(c), n - i); x[i:i + L] += c[:L] / np.abs(c).max() * g
e = pitched(dirt[1], .7); x[:len(e)] += e[:n] / np.abs(e).max() * .4; x[-3200:] *= np.linspace(1, 0, 3200); save('wb_set_down', filt(x, 1500, 'low'), peak=.6)
