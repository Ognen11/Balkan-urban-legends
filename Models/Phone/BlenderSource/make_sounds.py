"""Synthesises the flip phone's sounds (no samples used).  python make_sounds.py <output dir>"""
import sys, wave
import numpy as np
RATE = 44100
rng = np.random.default_rng(7)


def t(s):
    return np.arange(int(RATE * s)) / RATE


def save(name, x, peak=0.8):
    x = x / max(1e-6, np.abs(x).max()) * peak
    fade = min(len(x) // 2, 200)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open("%s/%s.wav" % (sys.argv[1], name), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def speaker(x, low=500, high=4200):
    """A tiny phone speaker: band-limited."""
    s = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(s * (1 / (1 + (low / np.maximum(f, 1)) ** 4)) * (1 / (1 + (f / high) ** 4)), len(x))


def clack(at, length, tone, sharp, gain):
    x = np.zeros(int(RATE * length)); n = t(length - at)
    body = rng.normal(size=len(n)) * np.exp(-n * sharp) + 0.7 * np.sin(2 * np.pi * tone * n) * np.exp(-n * sharp * 0.6)
    x[-len(n):] += body * gain
    return x


# Two-voice square-wave ringtone, an original minor-key tune in 7/8, the metre of many Balkan dances.
step = 0.115
tune = [69, 0, 72, 71, 0, 69, 68, 69, 0, 76, 75, 0, 72, 71, 69, 0, 72, 71, 0, 69, 68, 64, 0, 68, 69, 0, 0, 0]
bass = [45, 0, 0, 52, 0, 52, 0, 45, 0, 0, 52, 0, 52, 0, 45, 0, 0, 52, 0, 52, 0, 40, 0, 0, 45, 0, 0, 0]
ring = np.zeros(int(RATE * (step * len(tune) + 1.0)))
for voice, duty, gain, hold in ((tune, 0.5, 1.0, 1.7), (bass, 0.25, 0.45, 1.2)):
    for i, note in enumerate(voice):
        if note:
            n = t(step * hold); f = 440 * 2 ** ((note + 12 - 69) / 12)
            pulse = np.where((n * f) % 1 < duty, 1.0, -1.0) * np.exp(-n * 7) * np.minimum(1, n * 400)
            a = int(i * step * RATE); ring[a:a + len(n)] += pulse * gain
save("ringtone", speaker(ring), 0.6)
save("flip_open", clack(0.0, 0.32, 900, 260, 0.35) + clack(0.13, 0.32, 1500, 170, 1.0) + clack(0.155, 0.32, 700, 220, 0.4))
save("flip_close", clack(0.0, 0.3, 700, 300, 0.2) + clack(0.16, 0.3, 520, 130, 1.0))
save("key", clack(0.0, 0.09, 2100, 260, 1.0) + clack(0.045, 0.09, 1500, 400, 0.35), 0.5)
n = t(5.0)
save("ringback", speaker(np.sin(2 * np.pi * 425 * n) * (n < 1.0)), 0.35)
n = t(1.5)
save("hang_up", speaker(np.sin(2 * np.pi * 425 * n) * ((n % 0.5) < 0.25)), 0.35)
n = t(0.62)
buzz = np.sin(2 * np.pi * 165 * n + 1.5 * np.sin(2 * np.pi * 23 * n)) + 0.4 * np.sign(np.sin(2 * np.pi * 165 * n))
save("buzz", buzz * (((n < 0.22) | ((n > 0.32) & (n < 0.56))) * 1.0), 0.4)
