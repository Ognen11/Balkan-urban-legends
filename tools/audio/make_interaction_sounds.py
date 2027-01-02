"""Makes the sounds of hands, doors, drawers, lids and items from nothing, so they are ours.
make_interaction_sounds.py <output folder>. Needs numpy; Blender's Python has it. The game plays them through SFX/interaction_sounds.gd."""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(11)
t = lambda s: np.arange(int(SR * s)) / SR


def band(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / SR)
    shape = np.exp(-((np.log(np.maximum(f, 1)) - np.log((lo * hi) ** .5)) / np.log((hi / lo) ** .5)) ** 2)
    a = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * shape, n)
    return a / abs(a).max()


def bump(x, at, rise, fall):
    """An envelope that comes up over `rise` seconds and dies away over `fall`."""
    return np.where(x < at, np.exp(-((x - at) / rise) ** 2), np.exp(-(x - at) / fall))


def ring(x, at, partials):
    """Something struck at `at`: (frequency, loudness, how fast it dies)."""
    y = np.maximum(x - at, 0)
    return sum(g * np.sin(2 * np.pi * f * y) * np.exp(-y * d) for f, g, d in partials) * (x >= at)


def wander(x, steps, lo, hi):
    return np.interp(x, np.linspace(0, x[-1], steps), rng.uniform(lo, hi, steps))


def knock(x, at, pitch, weight=1.0):
    """Wood on wood: a click, the body of the board and a low thump."""
    k = pitch
    body = ring(x, at, ((k, .55, 46), (k * 1.58, .34, 62), (k * 2.71, .22, 95), (k * 4.3, .10, 150), (k * .48, .7 * weight, 26)))
    return body + band(len(x), 900, 5200) * bump(x, at, .0008, .006) * .55 + band(len(x), 70, 260) * bump(x, at, .002, .045) * .5 * weight


def cloth(x, at, length, loud=1.0):
    grain = np.clip(wander(x, int(x[-1] * 90) + 2, -.35, 1), 0, 1) ** 1.6
    return band(len(x), 700, 5600) * grain * np.exp(-((x - at) / (length / 2)) ** 2) * loud + band(len(x), 150, 600) * np.exp(-((x - at) / (length / 2.6)) ** 2) * .22 * loud


def stick_slip(x, rate, lo, hi):
    """Dry wood or rust that catches and lets go, `rate` times a second."""
    phase = np.cumsum(rate * (1 + .10 * np.interp(x, np.linspace(0, x[-1], int(x[-1] * 70) + 2), rng.normal(size=int(x[-1] * 70) + 2)))) / SR
    saw = (1 - phase % 1) ** 4
    return saw * band(len(x), lo, hi) * 1.1 + saw * np.sin(2 * np.pi * phase * 3) * .25


def save(name, a, peak=.8):
    a = a - a.mean()
    a = a / abs(a).max() * peak
    a[:60] *= np.linspace(0, 1, 60)
    a[-700:] *= np.linspace(1, 0, 700)
    w = wave.open(f"{sys.argv[1]}/{name}.wav", "wb")
    w.setparams((1, 2, SR, len(a), "NONE", ""))
    w.writeframes((a * 32767).astype("<i2").tobytes())
    w.close()


# an item slides into a pocket or the bag
for i in range(3):
    x = t(.48)
    save(f"pocket_{i + 1}", cloth(x, .13, .20) + cloth(x, .30, .12, .55) + band(len(x), 80, 300) * bump(x, .31 + i * .01, .006, .04) * .5, .6)
# something heavier is lifted to the hands or put away
for i in range(2):
    x = t(.42)
    save(f"raise_{i + 1}", cloth(x, .12 + .02 * i, .22), .5)
# fingers close on things of wood, metal, glass and paper
x = t(.22)
save("grab_soft", band(len(x), 120, 900) * bump(x, .02, .004, .025) + cloth(x, .05, .06, .4), .5)
x = t(.5)
save("grab_metal", ring(x, .012, ((1870, .4, 16), (2960, .5, 20), (4410, .35, 26), (6230, .3, 38), (8350, .2, 55))) + ring(x, .075, ((2110, .18, 22), (4630, .2, 34), (7020, .12, 50))) + band(len(x), 200, 1500) * bump(x, .012, .001, .014) * .5, .5)
x = t(.55)
save("grab_glass", ring(x, .012, ((1420, .55, 17), (2385, .35, 20), (3890, .30, 28), (5710, .2, 42))) + band(len(x), 2500, 9000) * bump(x, .012, .0006, .004) * .5 + band(len(x), 250, 900) * bump(x, .20, .03, .05) * .12, .5)
x = t(.45)
crackle = (rng.random(len(x)) < .004) * rng.uniform(.3, 1, len(x))
save("grab_paper", (band(len(x), 1800, 9000) * .5 + np.convolve(crackle, np.exp(-np.arange(120) / 14), "same") * band(len(x), 2500, 11000) * 2) * np.exp(-((x - .15) / .1) ** 2), .5)
# a door handle goes down and the latch lets go
x = t(.34)
save("handle", ring(x, .03, ((740, .3, 60), (1610, .4, 75), (3320, .25, 110))) + band(len(x), 1200, 5200) * bump(x, .03, .001, .008) * .5 + stick_slip(x, 120, 900, 3500) * np.exp(-((x - .075) / .025) ** 2) * .3 + ring(x, .125, ((520, .5, 55), (1190, .45, 70), (2750, .25, 110))) + band(len(x), 900, 4200) * bump(x, .125, .0008, .009) * .7, .6)
# a locked door is tried: the handle, then the bolt against its plate
x = t(.85)
rattle = sum(g * (knock(x, at, 205 + 14 * i) * .8 + ring(x, at + .006, ((1480 + 60 * i, .28, 42), (2890, .2, 60)))) for i, (at, g) in enumerate(((.05, .55), (.16, 1), (.27, .7), (.44, .85), (.53, .5))))
save("locked", rattle, .7)
# a key in an old lock, and the bolt drawn back
x = t(.9)
save("unlock", sum(ring(x, at, ((2300, .2, 60), (3900, .18, 80))) + band(len(x), 2000, 8000) * bump(x, at, .0006, .005) * .3 for at in (.05, .11, .19)) + stick_slip(x, 75, 700, 3000) * np.exp(-((x - .36) / .07) ** 2) * .3 + knock(x, .55, 250, .8) + ring(x, .55, ((880, .4, 30), (1730, .3, 42), (3150, .2, 65))), .7)
# hinges: slow and careful, then quick
for name, length, low in (("creak_slow", 1.25, 34), ("creak_quick", .55, 78)):
    x = t(length)
    push = np.sin(np.pi * np.clip(x / (length * .94), 0, 1)) ** .8
    save(name, stick_slip(x, low + 46 * push, 320, 1700) * push * wander(x, int(length * 14), .25, 1) + stick_slip(x, (low + 46 * push) * 2.02, 1300, 3600) * push * .22, .5)
# a door meets its frame; a door is thrown open and hits its stop
x = t(.6)
save("door_shut", knock(x, .02, 128, 1.6) + ring(x, .035, ((690, .2, 60), (1540, .2, 80), (2900, .1, 110))) + band(len(x), 60, 200) * bump(x, .02, .002, .09) * .5, .75)
x = t(.8)
save("door_thrown", knock(x, .015, 104, 2.0) + knock(x, .15, 150, .8) * .35 + knock(x, .24, 158, .6) * .16 + band(len(x), 45, 150) * bump(x, .015, .002, .13) * .8, .85)
# a drawer runs in its grooves and comes up against the end
x = t(.52)
run = np.sin(np.pi * np.clip(x / .30, 0, 1)) ** .6
save("drawer", (band(len(x), 260, 1700) * .5 + stick_slip(x, 150 + 90 * run, 500, 2600) * .45) * run * wander(x, 12, .5, 1) + knock(x, .30, 235, .9) * .8, .65)
# a heavy lid goes over and lands on its hinges
x = t(1.05)
lift = np.sin(np.pi * np.clip(x / .60, 0, 1)) ** .8
save("lid_open", stick_slip(x, 46 + 50 * lift, 300, 1900) * lift * wander(x, 11, .3, 1) * .5 + knock(x, .62, 145, 1.5) + knock(x, .74, 170, .7) * .3, .7)
# thin steel: the lid of a trunk or a bin
x = t(.9)
steel = ((97, .6, 9), (163, .5, 11), (241, .4, 13), (388, .35, 16), (655, .25, 20), (1120, .2, 28), (2050, .12, 40))
save("metal_open", ring(x, .05, ((1250, .3, 50), (2380, .25, 65))) + band(len(x), 900, 4200) * bump(x, .05, .001, .012) * .5 + stick_slip(x, 90 + 60 * np.clip(x / .4, 0, 1), 700, 3200) * np.exp(-((x - .22) / .11) ** 2) * .3 + ring(x, .40, steel) * .35, .6)
x = t(1.0)
save("metal_shut", ring(x, .02, steel) + band(len(x), 120, 900) * bump(x, .02, .002, .05) * .9 + ring(x, .05, ((1420, .2, 45), (2710, .16, 60))), .75)
# a body folds itself into a small space
x = t(.95)
save("climb_in", cloth(x, .18, .30) + cloth(x, .50, .34, .9) + band(len(x), 60, 240) * bump(x, .34, .008, .07) * .8 + knock(x, .58, 140, .7) * .25, .65)
# a lighter: lid, wheel and flame, lid again
x = t(.35)
save("lighter_open", ring(x, .02, ((2650, .4, 22), (4180, .45, 26), (6900, .3, 38), (9400, .18, 55))) + band(len(x), 2000, 9000) * bump(x, .02, .0006, .005) * .5, .5)
x = t(.75)
save("lighter_strike", stick_slip(x, 520, 2600, 9500) * np.exp(-((x - .05) / .022) ** 2) + band(len(x), 300, 3800) * bump(x, .11, .02, .10) * .7 + band(len(x), 120, 700) * bump(x, .13, .03, .22) * .4, .5)
x = t(.3)
save("lighter_shut", ring(x, .015, ((1850, .5, 30), (3120, .4, 38), (5200, .25, 55))) + band(len(x), 400, 3000) * bump(x, .015, .0008, .01) * .7, .5)
# smoke drawn in and let go
x = t(.75)
save("inhale", band(len(x), 1100, 5200) * np.sin(np.pi * np.clip(x / .7, 0, 1)) ** 1.5 * np.linspace(.5, 1, len(x)), .35)
x = t(1.15)
save("exhale", band(len(x), 320, 2100) * bump(x, .16, .09, .30) + band(len(x), 1800, 5200) * bump(x, .16, .08, .2) * .25, .4)
# the cork, and swallowing
x = t(.45)
y = np.maximum(x - .12, 0)
save("uncork", stick_slip(x, 170, 900, 3200) * np.exp(-((x - .07) / .035) ** 2) * .3 + np.sin(2 * np.pi * (430 * y + 900 * y ** 2)) * np.exp(-y * 46) * (x > .12) + band(len(x), 500, 2600) * bump(x, .12, .001, .012) * .5, .6)
for i in range(2):
    x = t(.34)
    y = np.maximum(x - .05, 0)
    throat = np.sin(2 * np.pi * (165 * y + (430 + 60 * i) * y ** 2)) * np.exp(-((y - .05) / .035) ** 2)
    save(f"gulp_{i + 1}", throat + band(len(x), 250, 1100) * bump(x, .055, .008, .02) * .5 + np.sin(2 * np.pi * (240 * y + 1500 * y ** 2)) * np.exp(-((y - .135) / .016) ** 2) * .4, .5)
# an arm or a hammer through the air
x = t(.42)
save("whoosh", band(len(x), 180, 900) * np.exp(-((x - .2) / .075) ** 2) + band(len(x), 700, 2600) * np.exp(-((x - .22) / .05) ** 2) * .5, .55)
# the sledgehammer against wood, stone, iron and earth
x = t(.8)
save("hit_wood", knock(x, .008, 92, 2.0) + knock(x, .03, 188, .5) * .4 + band(len(x), 800, 4200) * bump(x, .012, .001, .03) * .5, .9)
x = t(.9)
debris = np.convolve((rng.random(len(x)) < .0012 * np.exp(-x * 5) * (x > .05)) * rng.uniform(.2, 1, len(x)), np.exp(-np.arange(300) / 40), "same")
save("hit_stone", ring(x, .008, ((1310, .3, 40), (2240, .3, 48), (3870, .25, 60), (6100, .15, 90))) + band(len(x), 500, 6000) * bump(x, .008, .0008, .016) + band(len(x), 55, 220) * bump(x, .008, .002, .08) * 1.1 + debris * band(len(x), 1500, 7000) * 1.2, .9)
x = t(1.5)
save("hit_metal", ring(x, .008, ((212, .5, 5), (487, .5, 5.5), (913, .45, 6.5), (1502, .4, 8), (2390, .3, 10), (3710, .2, 15), (5480, .15, 22))) + band(len(x), 600, 5000) * bump(x, .008, .0008, .01) * .7, .85)
x = t(.5)
save("hit_dirt", band(len(x), 50, 260) * bump(x, .01, .003, .08) + band(len(x), 400, 2400) * bump(x, .02, .006, .05) * .35, .8)
# a wet rope and the wheel of a well
x = t(.55)
save("rope", stick_slip(x, 62, 380, 2000) * np.exp(-((x - .2) / .13) ** 2) * .6 + band(len(x), 500, 2800) * np.exp(-((x - .2) / .12) ** 2) * .25 + knock(x, .36, 260, .5) * .25, .5)
