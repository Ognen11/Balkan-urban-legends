"""Makes the sound of the three videos that follow the first one (Models/Phone/clip_camera.gd films them live).
python phone_clip_sounds.py <repo>
Needs numpy and ffmpeg. Her song is the game's own file; every other sound is made here."""
import subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from lady_phone_video import SR, add, breath, decoded, filtered, noise, thud, write

# The same lengths and moments as in clip_camera.gd and clip_turn.gd.
FAR, NEAR, BEHIND = 8.6, 10.8, 9.0
HEAD_FROM = 5.0
FEET_DOWN = (7.26, 7.62, 7.98, 8.34, 8.7)
TILT_AT = 9.0
HAND_AT = 7.0


def through_a_phone(track):
    track = np.tanh(filtered(track, 300, 4600) * 1.8)
    return track / np.abs(track).max()


def street(length):
    track = np.zeros(int(length * SR))
    swell = 0.7 + 0.3 * np.sin(np.arange(len(track)) / SR * 1.3)
    track += noise(length, 120, 800)[:len(track)] * swell * 0.10
    track += noise(length, 1500, 6000)[:len(track)] * 0.05  # rain
    return track


def slower(x, factor):
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def far(song):
    track = street(FAR)
    part = song[int(2 * SR):int((2 + FAR) * SR)].copy()
    part *= np.interp(np.arange(len(part)) / SR, [0, 3.3, 5.5, FAR], [1, 1, 0.35, 0.25])  # the camera turns away from her
    add(track, 0, part, 0.5)
    for at in (1.2, 3.6, 5.4, 7.0):
        add(track, at, breath(0.9, 500, 2600), 0.10)
    return through_a_phone(track) * 0.7


def near(song):
    track = street(NEAR)
    part = slower(song[:int(4 * SR)], 0.62)[:int(HEAD_FROM * SR)]
    part[-400:] *= np.linspace(1, 0, 400)  # it stops dead when her head begins to turn
    add(track, 0, part, 0.28)
    for at in (0.6, 2.7, 4.6):
        add(track, at, breath(1.1, 400, 2200), 0.14)
    for index, at in enumerate((0.10, 0.34, 0.52, 0.81, 1.02, 1.10)):  # her neck, slowly
        add(track, HEAD_FROM + at, thud(700, 5000, 0.05), 0.28 + 0.05 * index)
    for index, at in enumerate(FEET_DOWN):  # bare feet on wet asphalt
        add(track, at - 0.04, thud(90, 1300, 0.22), 0.42 + 0.06 * index)
        add(track, at - 0.30, noise(0.28, 900, 3800) * np.hanning(int(0.28 * SR)), 0.10)
    for index in range(4):
        add(track, TILT_AT + index * 0.06, thud(700, 5000, 0.06), 0.60)
    add(track, TILT_AT + 0.45, breath(0.9, 600, 4000), 0.42)
    return through_a_phone(track) * 0.75


def behind():
    track = street(BEHIND) * 0.5
    at, step = 0.5, 0
    while at < HAND_AT:  # bare feet, slowly coming closer
        add(track, at, thud(80, 1100, 0.25), 0.16 + 0.05 * step)
        at += 0.95
        step += 1
    at = 0.9
    while at < BEHIND - 0.6:  # right by the microphone
        nearer = at / BEHIND
        add(track, at, breath(1.0, 350, 1900), 0.15 + 0.45 * nearer)
        add(track, at + 1.05, breath(0.8, 250, 1300), 0.10 + 0.35 * nearer)
        at += 2.05
    add(track, HAND_AT, noise(1.8, 900, 5000) * np.linspace(0, 1, int(1.8 * SR)) ** 2, 0.16)
    return through_a_phone(track) * 0.8


def main(repo):
    song = decoded(repo / "SFX/SerbianDancingLadySFX/DancingMusic.mp3")
    with tempfile.TemporaryDirectory() as folder:
        for name, track in (("far", far(song)), ("near", near(song)), ("behind", behind())):
            wav = Path(folder) / f"{name}.wav"
            write(wav, track)
            target = repo / f"SFX/Phone/clip_{name}.ogg"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "4", str(target)], check=True)
            print(target, round(len(track) / SR, 2), "s")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
