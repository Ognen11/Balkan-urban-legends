"""Builds the video the player is sent at the start of the Dancing Lady chapter, and the static it ends in.
First film the pictures with tests/lady_phone_video_frames.gd, then:
python lady_phone_video.py <repo> <folder with the pictures>
Needs numpy and ffmpeg. Her song and scream are the game's own files; every other sound is made here."""
import subprocess, sys, wave
from pathlib import Path
import numpy as np

SR = 44100
FPS = 30
DANCE_END = 6.7
RUN_START = 7.55
FLEE_START = 7.75
rng = np.random.default_rng(67)


def filtered(x, low, high):
    spectrum = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / np.sqrt(1 + (low / np.maximum(hz, 1)) ** 4) / np.sqrt(1 + (hz / high) ** 6)
    return np.fft.irfft(spectrum * gain, len(x))


def noise(seconds, low, high):
    x = filtered(rng.standard_normal(int(seconds * SR)), low, high)
    return x / np.abs(x).max()


def decoded(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    return x / np.abs(x).max()


def add(track, at, sound, gain):
    start = int(at * SR)
    end = min(len(track), start + len(sound))
    if end > start:
        track[start:end] += sound[:end - start] * gain


def breath(seconds, low, high):
    x = noise(seconds, low, high)
    return x * np.sin(np.linspace(0, np.pi, len(x))) ** 1.5


def thud(low, high, seconds):
    x = noise(seconds, low, high)
    return x * np.exp(-np.arange(len(x)) / SR * 26)


def soundtrack(length, sounds):
    track = np.zeros(int(length * SR))
    song = decoded(sounds / "DancingMusic.mp3")[:int((DANCE_END + 0.05) * SR)]
    song[-600:] *= np.linspace(1, 0, 600)  # it stops dead when she does
    add(track, 0.0, song, 0.62)
    add(track, 0.0, noise(length, 120, 700), 0.05)
    for at in (1.4, 3.5, 5.4):
        add(track, at, breath(0.8, 500, 2600), 0.05)
    add(track, 6.95, breath(0.45, 700, 4200), 0.30)  # a gasp as her head comes round
    add(track, RUN_START, thud(50, 900, 0.4), 0.9)
    at = RUN_START + 0.1
    while at < length:  # her bare feet, louder and louder
        near = (at - RUN_START) / (length - RUN_START)
        add(track, at, thud(90, 1600, 0.2), 0.25 + 0.6 * near)
        at += 0.17
    at = FLEE_START
    step = 0
    while at < length:  # whoever is filming, running for it
        add(track, at, thud(60, 500, 0.2), 0.45)
        add(track, at, thud(900, 5000, 0.12), 0.18)  # the hand rattling the phone
        if step % 2 == 0:
            add(track, at, breath(0.3, 500, 3400), 0.38)
        at += np.pi / 17
        step += 1
    scream = decoded(sounds / "Jumpscare.mp3")
    loud = np.abs(scream) > 0.25
    scream = scream[max(0, int(np.argmax(loud)) - int(0.03 * SR)):]
    fade = int(0.12 * SR)
    scream[:fade] *= np.linspace(0, 1, fade)
    add(track, 8.82, scream, 0.95)
    # A tiny microphone and a tiny speaker.
    track = np.tanh(filtered(track, 330, 4600) * 2.1)
    return track / np.abs(track).max() * 0.86


def static(length):
    x = noise(length, 400, 9000) * 0.8 + noise(length, 60, 9000) * 0.3
    crackle = (rng.random(len(x)) > 0.9994) * rng.standard_normal(len(x))
    x += filtered(crackle, 200, 7000) * 6
    t = np.arange(len(x)) / SR
    x *= 0.75 + 0.25 * np.sign(np.sin(2 * np.pi * 50 * t)) * (np.sin(2 * np.pi * 3.1 * t) > 0.2)
    x = np.tanh(x * 1.4)
    x[:80] *= np.linspace(0, 1, 80)
    x[-400:] *= np.linspace(1, 0, 400)
    return x / np.abs(x).max() * 0.6


def write(path, x):
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SR)
        out.writeframes((x * 32767).astype("<i2").tobytes())


def main(repo, pictures):
    length = len(list(pictures.glob("frame_*.jpg"))) / FPS
    sound = pictures / "sound.wav"
    write(sound, soundtrack(length, repo / "SFX/SerbianDancingLadySFX"))
    write(repo / "SFX/Phone/static.wav", static(2.6))
    target = repo / "Models/Phone/Videos/dancing_lady.ogv"
    target.parent.mkdir(parents=True, exist_ok=True)
    # Shot on a cheap phone: few pixels, lifted blacks, washed colors, noise in the dark.
    # (lutyuv is gamma 1.42, contrast 1.08 and saturation 0.86; some builds of ffmpeg have no eq filter.)
    look = ("scale=360:480:flags=area,format=yuv420p,"
            "lutyuv=y='255*pow(clip(1.08*(val/255-0.5)+0.5,0,1),1/1.42)':u='(val-128)*0.86+128':v='(val-128)*0.86+128',"
            "colorbalance=gs=0.02:bs=0.03:rm=-0.02,noise=alls=9:allf=t,unsharp=3:3:0.7,scale=480:640:flags=bilinear")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(FPS), "-i", str(pictures / "frame_%04d.jpg"),
                    "-i", str(sound), "-vf", look, "-pix_fmt", "yuv420p", "-c:v", "libtheora", "-q:v", "8", "-g", "15",
                    "-c:a", "libvorbis", "-q:a", "5", "-shortest", str(target)], check=True)
    print(target, round(length, 2), "s", target.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
