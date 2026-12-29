# Ritual / final encounter sounds for the Forgotten Sanctuary (Dec 2026).
# Original synthesis (numpy/scipy). A few cues are derived from the project's existing
# Drekavac screams and roars (SFX/DrekavacSFX, Models/Drekavac) so the creature keeps one voice.
# 44.1 kHz mono 16-bit WAV.  Usage:  python3 gen_ritual_audio.py <src_dir_with_converted_wavs> <out_dir>
import sys, numpy as np, scipy.signal as sg, scipy.io.wavfile as wf

SR = 44100
SRC = sys.argv[1] if len(sys.argv) > 1 else '.'
OUT = (sys.argv[2] if len(sys.argv) > 2 else '.') + '/'
rng = np.random.default_rng(1871)


def norm(x, peak=0.7):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def save(name, x, peak=0.7):
    x = np.asarray(x, dtype=np.float64)
    fade = min(len(x) // 4, int(0.01 * SR))
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade:] *= np.linspace(1, 0, fade)
    wf.write(OUT + name, SR, (norm(x, peak) * 32767).astype(np.int16))
    print(f'{name:32s} {len(x) / SR:5.2f}s')


def load(name):
    sr, x = wf.read(f'{SRC}/{name}.wav')
    x = x.astype(np.float64)
    if x.ndim > 1:
        x = x.mean(axis=1)
    return x / (np.max(np.abs(x)) + 1e-9)


def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def env_adsr(n, a, d, s, r):
    a, d, r = int(a * SR), int(d * SR), int(r * SR)
    sus = max(0, n - a - d - r)
    e = np.r_[np.linspace(0, 1, a, endpoint=False), np.linspace(1, s, d, endpoint=False), np.full(sus, s), np.linspace(s, 0, r)]
    return np.pad(e, (0, max(0, n - len(e))))[:n]


def lp(x, f, o=2):
    return sg.lfilter(*sg.butter(o, f / (SR / 2)), x)


def hp(x, f, o=2):
    return sg.lfilter(*sg.butter(o, f / (SR / 2), 'high'), x)


def bp(x, lo, hi, o=2):
    return sg.lfilter(*sg.butter(o, [lo / (SR / 2), hi / (SR / 2)], 'band'), x)


def noise(n):
    return rng.standard_normal(n)


def smooth_rand(n, rate, seed):
    r = np.random.default_rng(seed)
    k = max(4, int(n / SR * rate) + 4)
    return np.interp(np.linspace(0, k - 3, n), np.arange(k), r.random(k))


def reverb(x, t60=2.5, mix=0.4, pre=0.02, damp=3500.0, seed=5):
    r = np.random.default_rng(seed)
    n = int(t60 * SR)
    ir = r.standard_normal(n) * np.exp(-6.9 * np.arange(n) / n)
    ir = lp(ir, damp, 1)
    ir = np.r_[np.zeros(int(pre * SR)), ir]
    y = np.r_[x, np.zeros(len(ir))]
    wet = sg.fftconvolve(y, ir)[:len(y)]
    dry = np.r_[x, np.zeros(len(ir))]
    return dry * (1 - mix) + norm(wet, np.max(np.abs(x)) + 1e-9) * mix


def echoes(x, taps):
    out = np.r_[x, np.zeros(int(max(d for d, _ in taps) * SR) + 10)]
    for d, g in taps:
        k = int(d * SR)
        out[k:k + len(x)] += lp(x, 1800, 1) * g
    return out


def resample_curve(x, rate_curve):
    """Variable-speed playback (pitch+time) with a per-output-sample rate curve."""
    pos = np.cumsum(rate_curve)
    pos = pos[pos < len(x) - 1]
    return np.interp(pos, np.arange(len(x)), x)


def pitch(x, ratio):
    return resample_curve(x, np.full(int(len(x) / ratio) + 2, ratio))


def formant_voice(f0, sec, formants, breath=0.05, seed=1):
    """Glottal pulse train through formant resonators. f0 is an array (Hz) of length sec*SR."""
    n = len(f0)
    r = np.random.default_rng(seed)
    jitter = 1.0 + 0.012 * (smooth_rand(n, 30, seed) - 0.5)
    phase = np.cumsum(f0 * jitter / SR)
    frac = phase % 1.0
    # Rosenberg-like glottal pulse: open 60%, closed 40%
    g = np.where(frac < 0.6, np.sin(np.pi * frac / 0.6) ** 2, 0.0)
    src = np.diff(np.r_[0.0, g])  # derivative -> brighter, voice-like spectrum
    src /= np.max(np.abs(src)) + 1e-9
    src += breath * hp(r.standard_normal(n), 1500) * (0.3 + 0.7 * g)
    out = np.zeros(n)
    for f, bw, amp in formants:
        b, a = sg.iirpeak(f / (SR / 2), f / bw)
        out += sg.lfilter(b, a, src) * amp
    return out


# ------------------------------------------------------------------ the Last Cry
def last_cry():
    sec = 9.5
    n = int(sec * SR)
    t = np.arange(n) / SR
    f0 = np.full(n, 1.0)
    amp = np.zeros(n)
    # cry bursts (start, length, base f0, peak f0): wah - aaah - ah... then a long wail that sinks
    bursts = [(0.15, 1.05, 430, 560), (1.55, 1.25, 450, 600), (3.2, 0.7, 470, 590), (4.25, 3.9, 520, 610)]
    for k, (s0, L, fb, fp) in enumerate(bursts):
        i0, i1 = int(s0 * SR), int((s0 + L) * SR)
        u = np.linspace(0, 1, i1 - i0)
        contour = fb + (fp - fb) * np.sin(np.pi * np.clip(u * 1.25, 0, 1)) ** 0.7
        if k == len(bursts) - 1:
            # the last wail falls far below a child's voice: the creature shows through
            contour = contour * (1.0 - 0.62 * np.clip((u - 0.35) / 0.65, 0, 1) ** 1.6)
        f0[i0:i1] = contour
        e = np.minimum(1, u / 0.06) * np.minimum(1, (1 - u) / 0.22)
        amp[i0:i1] = np.maximum(amp[i0:i1], e ** 0.8)
    f0 *= 1.0 + 0.025 * np.sin(2 * np.pi * 6.1 * t) * amp  # cry vibrato
    vowel_a = [(950, 130, 1.0), (1550, 160, 0.7), (2850, 220, 0.35), (4100, 300, 0.12)]
    v = formant_voice(f0, sec, vowel_a, breath=0.09, seed=3) * amp
    # sub-octave "second throat", only on the last wail
    ghost = formant_voice(f0 * 0.5, sec, [(520, 90, 1.0), (980, 120, 0.6), (2300, 200, 0.2)], breath=0.03, seed=8)
    ghost *= amp * np.clip((t - 5.2) / 2.0, 0, 1) * 0.55
    voice = v + ghost
    # unnatural: slow ring modulation and a trace of the real creature's scream beneath it
    voice *= 1.0 - 0.28 * (0.5 + 0.5 * np.sin(2 * np.pi * 31.0 * t))
    scream = load('scream_sus')
    sc = pitch(scream, 1.32)
    sc = bp(sc, 600, 4200)
    layer = np.zeros(n)
    k0 = int(4.6 * SR)
    m = min(len(sc), n - k0)
    layer[k0:k0 + m] = sc[:m] * np.linspace(0, 1, m) ** 2 * 0.22
    x = norm(voice) + layer
    x = hp(x, 160)
    x = echoes(x, [(0.47, 0.32), (1.05, 0.2), (1.9, 0.11)])  # mountain slapback
    x = reverb(x, 4.8, 0.48, damp=4200, seed=11)
    save('rt_last_cry.wav', x, 0.82)


# ------------------------------------------------------------------ answers from far away
def answers():
    base = load('scream_sus')
    place = load('scream_place')
    for k, (src, ratio, cutoff, rv, gain) in enumerate([(base, 0.86, 900, 0.62, 1.0), (place, 0.92, 1400, 0.5, 1.0), (base, 1.02, 2300, 0.38, 1.0)]):
        x = pitch(src, ratio)
        x = lp(x, cutoff, 3)
        x = hp(x, 140)
        x = echoes(x, [(0.6, 0.35), (1.4, 0.22), (2.3, 0.12)])
        x = reverb(x, 4.5 - k * 0.8, rv, damp=cutoff + 500, seed=20 + k)
        save(f'rt_cry_answer_{k + 1}.wav', x * gain, 0.8)


# ------------------------------------------------------------------ growls, breath, steps
def creature_body():
    a = load('roar_a')
    b = load('roar_b')
    picks = [(a, 0.6, 1.7, 0.74), (b, 0.3, 1.5, 0.7), (a, 2.4, 1.9, 0.66)]
    for k, (src, start, L, ratio) in enumerate(picks):
        s = src[int(start * SR):int((start + L) * SR)]
        x = pitch(s, ratio)
        x = lp(x, 2600, 2)
        x *= env_adsr(len(x), 0.12, 0.3, 0.8, 0.5)
        x = reverb(x, 1.2, 0.2, seed=30 + k)
        save(f'rt_growl_{k + 1}.wav', x, 0.75)
    # wet panting breath with a low throat rattle
    sec = 3.2
    n = int(sec * SR)
    t = np.arange(n) / SR
    pant = 0.5 + 0.5 * np.sin(2 * np.pi * 1.45 * t - 1.2)
    br = bp(noise(n), 300, 2600) * pant ** 2.2
    rattle = bp(noise(n), 60, 260) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 38 * t))) * pant ** 3
    save('rt_breath.wav', br + 1.6 * rattle, 0.55)
    # heavy padded steps with a claw tick (stone)
    for k in range(3):
        n = int(0.42 * SR)
        tt = np.arange(n) / SR
        thud = lp(noise(n), 220 + 40 * k, 2) * np.exp(-tt * 28) * 3.0
        tick = hp(noise(n), 2500) * np.exp(-np.maximum(tt - 0.018 * (k + 1), 0) * 220) * (tt > 0.018 * (k + 1)) * 0.5
        grit = bp(noise(n), 1200, 5000) * np.exp(-tt * 40) * 0.25
        save(f'rt_step_{k + 1}.wav', thud + tick + grit, 0.6)


# ------------------------------------------------------------------ stone mechanisms
def stone_slide(sec, lo=90, hi=900, rough=40, seed=1):
    n = int(sec * SR)
    r = np.random.default_rng(seed)
    grain = (r.random(n) < rough / SR * 60).astype(float) * r.standard_normal(n)
    x = bp(noise(n), lo, hi) * (0.6 + 0.8 * smooth_rand(n, 14, seed)) + lp(grain, 2500, 1) * 0.6
    return x


def click(n, f=1800, decay=180, amp=1.0):
    tt = np.arange(n) / SR
    return (bp(noise(n), f * 0.6, f * 1.6) * np.exp(-tt * decay) + np.sin(2 * np.pi * f * 0.5 * tt) * np.exp(-tt * decay * 1.3) * 0.4) * amp


def mechanisms():
    # Eye: a long stone slide, a latch, and a low resonance that lingers (the eye "opens")
    sl = stone_slide(1.6, 80, 700, seed=2) * env_adsr(int(1.6 * SR), 0.2, 0.2, 0.9, 0.35)
    n = int(4.2 * SR)
    x = np.zeros(n)
    x[:len(sl)] += sl
    x[int(1.55 * SR):int(1.55 * SR) + int(0.3 * SR)] += click(int(0.3 * SR), 900, 60, 2.2)
    tt = np.arange(n - int(1.6 * SR)) / SR
    hum = (np.sin(2 * np.pi * 98 * tt) + 0.5 * np.sin(2 * np.pi * 146.8 * tt) + 0.25 * np.sin(2 * np.pi * 197 * tt)) * np.exp(-tt * 0.9) * np.minimum(1, tt / 0.08)
    x[int(1.6 * SR):] += hum * 0.55
    save('rt_pillar_eye.wav', reverb(x, 2.2, 0.32, seed=41), 0.75)
    # Hand: a ratchet of six heavy clicks slowing down, then the stone thunks home
    x = np.zeros(int(3.6 * SR))
    p = 0.05
    for k in range(7):
        i = int(p * SR)
        c = click(int(0.25 * SR), 1300 - k * 80, 90, 1.4 + k * 0.1)
        x[i:i + len(c)] += c
        p += 0.16 + 0.05 * k
    i = int((p + 0.1) * SR)
    th = lp(noise(int(0.9 * SR)), 180, 2) * np.exp(-np.arange(int(0.9 * SR)) / SR * 9) * 4.0
    x[i:i + len(th)] += th[:len(x) - i]
    save('rt_pillar_hand.wav', reverb(x, 1.8, 0.3, seed=42), 0.75)
    # Heart: two deep thumps like a heartbeat inside the stone, then a long rumble
    n = int(4.5 * SR)
    x = np.zeros(n)
    for s0, g in [(0.05, 1.0), (0.38, 0.75), (1.35, 0.9), (1.66, 0.65)]:
        m = int(0.6 * SR)
        tt = np.arange(m) / SR
        thump = np.sin(2 * np.pi * (52 - 18 * tt) * tt) * np.exp(-tt * 9) * g + lp(noise(m), 120, 2) * np.exp(-tt * 14) * g * 0.8
        i = int(s0 * SR)
        x[i:i + m] += thump
    rum = lp(noise(n), 90, 2) * env_adsr(n, 1.2, 0.5, 0.6, 1.6) * 0.7
    save('rt_pillar_heart.wav', reverb(x + rum, 2.6, 0.35, seed=43), 0.8)
    # keystone scraping while the player pushes (loopable 1.5 s)
    L = int(1.5 * SR)
    sl = stone_slide(1.5 + 0.3, 120, 1400, rough=70, seed=7)
    a = sl[:L].copy()
    tail = sl[L:L + int(0.3 * SR)]
    a[:len(tail)] = a[:len(tail)] * np.linspace(0, 1, len(tail)) + tail * np.linspace(1, 0, len(tail))
    save('rt_keystone_scrape_loop.wav', a, 0.5)
    # binding circle: heavy grinding of many stones, 5 s
    n = int(5.0 * SR)
    g = sum(stone_slide(5.0, 50 + 30 * k, 500 + 250 * k, rough=25 + 10 * k, seed=60 + k) * (0.8 - 0.15 * k) for k in range(3))
    g += lp(noise(n), 60, 2) * 2.0
    g *= env_adsr(n, 0.6, 0.6, 0.85, 1.4)
    save('rt_stone_grind_heavy.wav', reverb(g, 2.5, 0.3, seed=61), 0.8)
    # cross seated into the stone: metal against stone, a short scrape, then a faint chord
    n = int(3.0 * SR)
    x = np.zeros(n)
    sc = stone_slide(0.35, 600, 3500, rough=120, seed=9) * np.linspace(1, 0.2, int(0.35 * SR))
    x[:len(sc)] += sc * 0.5
    tt = np.arange(n - int(0.35 * SR)) / SR
    ring = sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt * d) * g for f, d, g in [(1240, 6, 0.5), (1873, 8, 0.3), (2930, 11, 0.2)])
    hum = (np.sin(2 * np.pi * 73.4 * tt) + 0.6 * np.sin(2 * np.pi * 110 * tt)) * np.exp(-tt * 0.9) * np.minimum(1, tt / 0.3) * 0.35
    x[int(0.35 * SR):] += ring * 0.6 + hum + click(len(tt), 2200, 160, 1.2)
    save('rt_cross_seat.wav', reverb(x, 2.4, 0.35, seed=44), 0.7)


# ------------------------------------------------------------------ blood
def blood():
    # cork pulled from the vial
    n = int(0.5 * SR)
    tt = np.arange(n) / SR
    squeak = np.sin(2 * np.pi * (900 + 500 * tt / 0.14) * tt) * (tt < 0.14) * 0.15
    pop = bp(noise(n), 400, 2400) * np.exp(-np.maximum(tt - 0.15, 0) * 70) * (tt > 0.15) * 2.0
    save('rt_uncork.wav', squeak + pop, 0.6)
    # thick liquid poured into stone: slow glugs and a viscous trickle
    sec = 3.6
    n = int(sec * SR)
    t = np.arange(n) / SR
    x = bp(noise(n), 250, 1600) * 0.3 * env_adsr(n, 0.3, 0.3, 0.8, 0.7)
    p = 0.25
    while p < sec - 0.5:
        m = int(0.18 * SR)
        tt = np.arange(m) / SR
        f = rng.uniform(170, 320)
        glug = np.sin(2 * np.pi * (f + 260 * tt / 0.18) * tt) * np.exp(-tt * 22) * rng.uniform(0.6, 1.1)
        i = int(p * SR)
        x[i:i + m] += glug
        p += rng.uniform(0.11, 0.3)
    save('rt_pour.wav', reverb(lp(x, 3000), 0.9, 0.18, seed=50), 0.6)
    # low supernatural swell when the Last Cry wakes in the basin
    sec = 7.0
    n = int(sec * SR)
    t = np.arange(n) / SR
    tone = (np.sin(2 * np.pi * 41.2 * t) + 0.7 * np.sin(2 * np.pi * 43.65 * t) + 0.35 * np.sin(2 * np.pi * 61.7 * t + 0.4)
            + 0.18 * np.sin(2 * np.pi * 116.5 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.37 * t)))
    tone += 0.12 * bp(noise(n), 300, 1200) * smooth_rand(n, 3, 51)
    tone *= env_adsr(n, 2.2, 0.8, 0.75, 2.6)
    save('rt_blood_tone.wav', reverb(tone, 3.5, 0.45, seed=51), 0.7)


# ------------------------------------------------------------------ final binding & death
def finale():
    # rising pressure (9 s): pitch-climbing cluster, dust, stone stress
    sec = 9.0
    n = int(sec * SR)
    t = np.arange(n) / SR
    climb = (t / sec) ** 1.7
    x = np.zeros(n)
    for f, g in [(55, 1.0), (82.4, 0.7), (110.6, 0.5), (164.8, 0.35), (233, 0.2)]:
        x += np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * climb)) / SR) * g
    x *= 0.3 + 0.7 * climb
    x += bp(noise(n), 1500, 7000) * climb ** 2.5 * 0.5
    x += stone_slide(sec, 50, 400, rough=30, seed=70) * (0.2 + 0.6 * climb)
    save('rt_riser.wav', reverb(x, 2.0, 0.3, seed=71), 0.75)
    # the binding pulse: one deep impact, a pressure wave and a long tail
    sec = 7.0
    n = int(sec * SR)
    t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * (46 - 26 * np.minimum(t, 1.0)) * t) * np.exp(-t * 1.6) * 1.4
    crack = hp(noise(n), 900) * np.exp(-t * 18) * 0.9
    whoosh = bp(noise(n), 200, 3000) * np.exp(-((t - 0.35) / 0.35) ** 2) * 0.6
    x = boom + crack + whoosh
    save('rt_binding_pulse.wav', reverb(x, 4.5, 0.4, seed=72), 0.9)
    # the creature's final cry: its real scream, slowed and split, with the child's cry inside it
    sc = load('scream_sus')
    sec = 7.5
    n = int(sec * SR)
    rate = np.linspace(0.95, 0.55, n)  # sinks as it dies
    a = resample_curve(sc, rate)
    b = resample_curve(sc, rate * 1.5)
    m = min(len(a), len(b), n)
    x = np.zeros(n)
    x[:m] = a[:m] + 0.45 * bp(b[:m], 800, 5000)
    child_f0 = np.linspace(610, 260, n)
    child = formant_voice(child_f0, sec, [(950, 130, 1.0), (1550, 160, 0.7), (2850, 220, 0.3)], breath=0.08, seed=13)
    child *= env_adsr(n, 0.4, 0.5, 0.7, 3.5) * 0.35
    x = norm(x) + norm(child) * 0.4
    x *= env_adsr(n, 0.05, 0.6, 0.85, 3.2)
    x *= 1.0 - 0.3 * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(np.linspace(18, 6, n)) / SR))
    save('rt_death_cry.wav', reverb(x, 4.0, 0.42, seed=73), 0.9)
    # disintegration: dry crackle and a soft rushing hiss (ash and smoke)
    sec = 8.0
    n = int(sec * SR)
    t = np.arange(n) / SR
    crack = (rng.random(n) < (40 * np.exp(-t * 0.25)) / SR).astype(float) * rng.standard_normal(n)
    crack = hp(lp(crack, 6000), 900) * 3.0
    hiss = bp(noise(n), 800, 6000) * env_adsr(n, 0.6, 1.0, 0.6, 4.0) * 0.4
    low = lp(noise(n), 140) * env_adsr(n, 1.0, 1.0, 0.5, 4.0) * 0.6
    save('rt_ash_hiss.wav', reverb(crack + hiss + low, 2.0, 0.3, seed=74), 0.6)


# ------------------------------------------------------------------ cross ward
def ward():
    sec = 6.0
    n = int(sec * SR)
    t = np.arange(n) / SR
    hum = (np.sin(2 * np.pi * 220 * t) + 0.5 * np.sin(2 * np.pi * 330.5 * t) + 0.3 * np.sin(2 * np.pi * 441.2 * t))
    hum *= 0.55 + 0.45 * smooth_rand(n, 0.8, 80)
    hum += 0.05 * bp(noise(n), 2000, 6000)
    L = int(5.0 * SR)
    loop = hum[:L].copy()
    tail = hum[L:L + int(1.0 * SR)]
    loop[:len(tail)] = loop[:len(tail)] * np.linspace(0, 1, len(tail)) + tail * np.linspace(1, 0, len(tail))
    save('rt_ward_hum_loop.wav', lp(loop, 2500), 0.35)
    sec = 2.2
    n = int(sec * SR)
    t = np.arange(n) / SR
    f = 220 * (1 - 0.55 * np.minimum(t / 1.2, 1) ** 1.5)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_adsr(n, 0.01, 0.2, 0.7, 1.4)
    x *= 0.5 + 0.5 * (np.sin(2 * np.pi * 23 * t) > 0)
    save('rt_ward_fail.wav', reverb(x, 1.8, 0.35, seed=81), 0.55)


# ------------------------------------------------------------------ forest: branches, dawn chorus
def forest():
    n = int(1.8 * SR)
    t = np.arange(n) / SR
    snap = hp(noise(n), 1200) * np.exp(-t * 60) * 2.0 + lp(noise(n), 500) * np.exp(-t * 35) * 0.8
    rustle = bp(noise(n), 1500, 7000) * (smooth_rand(n, 25, 90) ** 3) * np.exp(-t * 1.8) * 0.9
    save('rt_branch_snap.wav', snap + rustle, 0.6)
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    rustle = bp(noise(n), 1200, 8000) * (smooth_rand(n, 18, 91) ** 2.5) * env_adsr(n, 0.2, 0.4, 0.7, 1.0)
    save('rt_leaves_rustle.wav', rustle, 0.5)
    # dawn chorus, 30 s loop: blackbird-like phrases, robin trills and distant chiffchaff
    sec = 32.0
    n = int(sec * SR)
    out = np.zeros(n)

    def tone(f_curve, amp_curve, harm=(1.0, 0.18, 0.06)):
        ph = 2 * np.pi * np.cumsum(f_curve) / SR
        return sum(np.sin(ph * (k + 1)) * h for k, h in enumerate(harm)) * amp_curve

    def place(sig, at, gain, pan_dist):
        i = int(at * SR)
        m = min(len(sig), n - i)
        if m <= 0:
            return
        s = lp(sig[:m], 9000 - 4000 * pan_dist) * gain
        out[i:i + m] += s

    p = 0.5
    while p < sec - 3:  # blackbird: fluting notes with slides
        notes = []
        for k in range(rng.integers(4, 8)):
            L = rng.uniform(0.08, 0.28)
            m = int(L * SR)
            tt = np.linspace(0, 1, m)
            f0 = rng.uniform(1500, 2600)
            f1 = f0 * rng.uniform(0.82, 1.25)
            fc = f0 + (f1 - f0) * tt + 40 * np.sin(2 * np.pi * rng.uniform(18, 30) * tt * L)
            ac = np.sin(np.pi * tt) ** 0.6
            notes.append(tone(fc, ac))
            notes.append(np.zeros(int(rng.uniform(0.03, 0.09) * SR)))
        place(np.concatenate(notes), p, rng.uniform(0.25, 0.5), rng.uniform(0.2, 0.7))
        p += rng.uniform(3.0, 6.0)
    p = 2.0
    while p < sec - 2:  # robin: rapid high trills
        L = rng.uniform(0.8, 1.6)
        m = int(L * SR)
        tt = np.arange(m) / SR
        rate = rng.uniform(16, 26)
        fc = rng.uniform(3800, 5200) + 900 * np.sin(2 * np.pi * rate * tt) + 400 * np.sin(2 * np.pi * 1.3 * tt)
        ac = (0.5 + 0.5 * np.sin(2 * np.pi * rate * tt)) ** 2 * env_adsr(m, 0.05, 0.2, 0.8, 0.3)
        place(tone(fc, ac, (1.0, 0.08)), p, rng.uniform(0.12, 0.25), rng.uniform(0.3, 0.9))
        p += rng.uniform(4.0, 8.0)
    p = 1.0
    while p < sec - 2:  # chiffchaff far away: two alternating notes
        seq = []
        for k in range(rng.integers(5, 9)):
            m = int(0.09 * SR)
            tt = np.linspace(0, 1, m)
            f = 4600 if k % 2 == 0 else 3900
            seq.append(tone(f - 300 * tt, np.sin(np.pi * tt), (1.0, 0.05)))
            seq.append(np.zeros(int(0.26 * SR)))
        place(np.concatenate(seq), p, 0.08, 0.95)
        p += rng.uniform(6.0, 10.0)
    out = reverb(out, 1.6, 0.35, damp=7000, seed=95)[:n]
    L = int(30.0 * SR)
    loop = out[:L].copy()
    tail = out[L:L + int(2.0 * SR)]
    loop[:len(tail)] = loop[:len(tail)] * np.linspace(0, 1, len(tail)) + tail * np.linspace(1, 0, len(tail))
    loop += 0.02 * bp(noise(L), 400, 2000)  # air
    save('rt_dawn_chorus_loop.wav', loop, 0.45)


last_cry()
answers()
creature_body()
mechanisms()
blood()
finale()
ward()
forest()
