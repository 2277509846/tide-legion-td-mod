"""Mix local stereo PCM sources to the title, placement and combat cues."""
import wave

import numpy as np

RATE = 48000
SECONDS = 85


def pcm(path, minimum):
    with wave.open(str(path), "rb") as src:
        if (src.getnchannels(), src.getsampwidth(), src.getframerate()) != (2, 2, RATE):
            raise ValueError(f"Expected 48 kHz stereo PCM16 in {path}")
        if src.getnframes() < RATE * minimum:
            raise ValueError(f"Expected at least {minimum} seconds in {path}")
        return np.frombuffer(src.readframes(src.getnframes()), dtype="<i2").reshape(-1,2) / 32768


def soundtrack(out, score, effects, burst):
    music = pcm(score, 83)
    fx = pcm(effects, 12)
    crystal = pcm(burst, 3)
    # Put the last orchestral accent on the logo reveal.
    target = np.arange(SECONDS * RATE) / 1.027
    samples = np.arange(len(music))
    mix = np.column_stack([np.interp(target, samples, ch, right=0) for ch in music.T])

    def cues(source, start, end, offset, gain, events):
        clip = source[round(start*RATE):round(end*RATE)].copy()
        clip *= gain / max(.0001, np.abs(clip).max())
        clip[:180] *= np.linspace(0, 1, 180)[:,None]
        clip[-2400:] *= np.linspace(1, 0, 2400)[:,None]
        for i, t in enumerate(events):
            a = round((t-offset)*RATE)
            pan = .12*(-1)**i
            mix[a:a+len(clip)] += clip * [1-pan, 1+pan]

    cues(fx, .24, 1.91, .76, .19, [6,13,23,35,47,57,63,79])
    cues(fx, 1.97, 2.52, .05, .31, [24.2,26.4,28.65,48.16,54.1])
    cues(fx, 5.92, 6.55, .09, .24, [3.3,36.56,40.56,44.56,57.2,59.7,66.8,68.2])
    cues(fx, 9.84, 11.15, .12, .18, [16.1,49.45,54.23,76.1])
    cues(crystal, 0, 3.3, 0, .33, [.72,6.1,36.56,44.56,57,63,76.02,79])
    mix[-RATE:] *= np.linspace(1,0,RATE)[:,None]
    mix *= .86 / max(.001, np.abs(mix).max())
    with wave.open(str(out), "wb") as dst:
        dst.setparams((2, 2, RATE, 0, "NONE", ""))
        dst.writeframes(np.rint(mix*32767).astype("<i2").tobytes())
