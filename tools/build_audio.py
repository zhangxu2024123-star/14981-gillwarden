#!/usr/bin/env python3
"""GILLWARDEN (order 14981) procedural audio builder.

Generates every sound in reference/audio/ from pure maths (numpy sine/noise synthesis).
No samples, no recordings, no third-party assets.  Deterministic: RNG seed 14981.
Usage:  python tools/build_audio.py [out_dir]
"""
import os
import sys
import wave
import hashlib
import numpy as np

SR = 44100
SEED = 14981
rng = np.random.RandomState(SEED)


def t_axis(dur):
    return np.arange(int(round(dur * SR))) / SR


def env_ad(t, attack, decay):
    a = np.clip(t / max(attack, 1e-6), 0.0, 1.0)
    d = np.exp(-t / max(decay, 1e-6))
    return a * d


def fade(t, dur, fin=0.005, fout=0.03):
    e = np.ones_like(t)
    e = np.minimum(e, np.clip(t / max(fin, 1e-6), 0, 1))
    e = np.minimum(e, np.clip((dur - t) / max(fout, 1e-6), 0, 1))
    return e


def tone(t, freq, harm=1.0, phase=0.0):
    return np.sin(2 * np.pi * freq * t + phase) * harm


def add_note(buf, start, dur, freq, amp, decay, attack=0.008, partials=((1, 1.0), (2, 0.25))):
    t = t_axis(dur)
    s = np.zeros_like(t)
    for k, a in partials:
        s += a * np.sin(2 * np.pi * freq * k * t)
    s *= env_ad(t, attack, decay) * amp
    i0 = int(round(start * SR))
    i1 = min(len(buf), i0 + len(t))
    if i0 >= len(buf):
        return
    buf[i0:i1] += s[: i1 - i0]


def finish(x, peak=0.82, dur=None):
    if dur is not None:
        n = int(round(dur * SR))
        if len(x) < n:
            x = np.concatenate([x, np.zeros(n - len(x))])
        x = x[:n]
    m = float(np.max(np.abs(x))) or 1.0
    return x / m * peak


def write_wav(path, x):
    data = np.clip(x, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def sfx_place():
    dur = 0.24
    t = t_axis(dur)
    x = 0.9 * np.sin(2 * np.pi * (130 + 60 * np.exp(-t * 28)) * t) * np.exp(-t / 0.045)
    x += 0.25 * np.sin(2 * np.pi * 784 * t) * np.exp(-t / 0.05) * np.clip((t - 0.01) / 0.01, 0, 1)
    x += 0.15 * np.sin(2 * np.pi * 1175 * t) * np.exp(-t / 0.035) * np.clip((t - 0.02) / 0.01, 0, 1)
    return finish(x * fade(t, dur), 0.75)


def sfx_upgrade():
    dur = 0.55
    x = np.zeros(int(dur * SR) + 1)
    for i, f in enumerate((523.25, 659.25, 783.99, 1046.5)):
        add_note(x, i * 0.075, 0.34, f, 0.32, 0.11, partials=((1, 1.0), (2, 0.3), (3, 0.12)))
    t = t_axis(dur)
    x = x[: len(t)] + 0.1 * np.sin(2 * np.pi * 261.6 * t) * env_ad(t, 0.02, 0.3)
    return finish(x * fade(t, dur), 0.78)


def sfx_sell():
    dur = 0.3
    t = t_axis(dur)
    x = 0.4 * np.sin(2 * np.pi * (520 - 180 * t / dur) * t) * np.exp(-t / 0.09)
    x += 0.2 * np.sin(2 * np.pi * (780 - 300 * t / dur) * t) * np.exp(-t / 0.07)
    return finish(x * fade(t, dur), 0.6)


def sfx_kill():
    dur = 0.16
    t = t_axis(dur)
    noise = rng.randn(len(t)) * 0.25
    x = noise * np.exp(-t / 0.018) + 0.8 * np.sin(2 * np.pi * (420 * np.exp(-t * 8) + 120) * t) * np.exp(-t / 0.04)
    return finish(x * fade(t, dur), 0.62)


def sfx_leak():
    dur = 0.5
    t = t_axis(dur)
    x = 0.9 * np.sin(2 * np.pi * (72 - 22 * t / dur) * t) * np.exp(-t / 0.13)
    x += 0.3 * np.sin(2 * np.pi * (144 - 40 * t / dur) * t) * np.exp(-t / 0.08)
    rum = rng.randn(len(t))
    # crude low-pass: cumulative moving average
    rum = np.convolve(rum, np.ones(48) / 48.0, mode="same")
    x += 0.6 * rum * np.exp(-t / 0.1)
    return finish(x * fade(t, dur, 0.002, 0.06), 0.86)


def sfx_wave():
    dur = 1.2
    t = t_axis(dur)
    x = np.zeros(len(t))
    f1 = 110.0
    f2 = 164.81
    for f, a in ((f1, 0.5), (f2, 0.35), (f1 * 2, 0.15)):
        ph = 2 * np.pi * f * t
        saw = sum(np.sin(k * ph) / k for k in range(1, 6)) * (2 / np.pi)
        x += a * saw * env_ad(t, 0.16, 0.5)
    x += 0.35 * np.sin(2 * np.pi * 659.25 * t) * env_ad(t, 0.05, 0.12) * (t < 0.45)
    return finish(x * fade(t, dur, 0.01, 0.18), 0.72)


def sfx_burst():
    dur = 1.0
    t = t_axis(dur)
    n = rng.randn(len(t))
    n = np.convolve(n, np.ones(10) / 10.0, mode="same")
    sw = n * np.exp(-t / 0.3) * (0.4 + 0.6 * (t < 0.42))
    x = 0.65 * sw
    for f, a in ((220.0, 0.25), (329.63, 0.2), (659.25, 0.15), (1318.5, 0.08)):
        x += a * np.sin(2 * np.pi * f * t) * np.exp(-t / 0.35)
    x += 0.25 * np.sin(2 * np.pi * 55 * t) * np.exp(-t / 0.25)
    return finish(x * fade(t, dur, 0.004, 0.2), 0.8)


def sfx_mend():
    dur = 0.95
    x = np.zeros(int(dur * SR) + 1)
    for i, f in enumerate((392.0, 523.25, 659.25, 783.99, 1046.5)):
        add_note(x, i * 0.085, 0.6, f, 0.24, 0.16, partials=((1, 1.0), (2, 0.22), (4, 0.06)))
    t = t_axis(dur)
    x = x[: len(t)] + 0.08 * np.sin(2 * np.pi * 196 * t) * env_ad(t, 0.1, 0.4)
    return finish(x * fade(t, dur, 0.004, 0.2), 0.7)


def sfx_click():
    dur = 0.08
    t = t_axis(dur)
    x = (np.sin(2 * np.pi * 1320 * t) * 0.6 + np.sin(2 * np.pi * 880 * t) * 0.4) * np.exp(-t / 0.012)
    return finish(x * fade(t, dur), 0.45)


def sfx_victory():
    dur = 3.2
    x = np.zeros(int(dur * SR) + 1)
    melody = (523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98, 2093.0)
    for i, f in enumerate(melody):
        add_note(x, 0.12 + i * 0.16, 1.1, f, 0.24, 0.42, partials=((1, 1.0), (2, 0.3), (3, 0.1)))
    for f, a in ((261.63, 0.16), (392.0, 0.12), (523.25, 0.12), (659.25, 0.08)):
        add_note(x, 1.2, 1.9, f, a, 0.9, attack=0.25, partials=((1, 1.0), (2, 0.15)))
    t = t_axis(dur)
    x = x[: len(t)]
    return finish(x * fade(t, dur, 0.01, 0.4), 0.82)


def sfx_defeat():
    dur = 2.8
    x = np.zeros(int(dur * SR) + 1)
    for i, f in enumerate((440.0, 349.23, 293.66, 220.0, 174.61)):
        add_note(x, 0.1 + i * 0.3, 1.0, f, 0.26, 0.45, partials=((1, 1.0), (2, 0.2), (3, 0.08)))
    add_note(x, 1.3, 1.45, 73.42, 0.30, 0.9, attack=0.3, partials=((1, 1.0), (2, 0.5), (3, 0.2)))
    add_note(x, 1.3, 1.45, 110.0, 0.18, 0.9, attack=0.4, partials=((1, 1.0), (2, 0.3)))
    t = t_axis(dur)
    x = x[: len(t)]
    return finish(x * fade(t, dur, 0.01, 0.4), 0.8)


def music_loop():
    """16 s seamless ambient loop in D Dorian: drones + soft mallet motif."""
    dur = 16.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    # drones - all frequencies are integer multiples of 1/16 Hz envelope periods
    drone = [(36.71, 0.20), (73.42, 0.20), (110.0, 0.13), (146.83, 0.10), (220.0, 0.06)]
    for f, a in drone:
        lfo = 0.62 + 0.38 * np.sin(2 * np.pi * (0.125 * (1 + int(f) % 3)) * t + f * 0.01)
        x += a * lfo * (np.sin(2 * np.pi * f * t) + 0.18 * np.sin(2 * np.pi * 2 * f * t))
    # airy noise pad, slowly breathing (circular so loop is seamless)
    noise = rng.randn(n)
    noise = np.convolve(noise, np.ones(64) / 64.0, mode="same")
    x += 0.055 * noise * (0.55 + 0.45 * np.sin(2 * np.pi * 0.0625 * t))
    # mallet motif, loop-safe (last note ends before 16 s)
    motif = [(0.0, 293.66), (0.75, 440.0), (1.5, 349.23), (2.25, 392.0),
             (4.0, 293.66), (4.75, 440.0), (5.5, 523.25), (6.25, 440.0),
             (8.0, 349.23), (8.75, 440.0), (9.5, 293.66), (10.25, 392.0),
             (12.0, 293.66), (12.75, 440.0), (13.5, 523.25), (14.25, 349.23)]
    for i, (st, f) in enumerate(motif):
        add_note(x, st, 1.25, f, 0.115 if i % 2 == 0 else 0.085, 0.38,
                 partials=((1, 1.0), (2.01, 0.25), (3.0, 0.07)))
    # circular fade guards at the very edges (10 ms) so the loop point never clicks
    edge = int(0.01 * SR)
    ramp = np.linspace(0.0, 1.0, edge)
    x[:edge] *= ramp
    x[-edge:] *= ramp[::-1]
    m = float(np.max(np.abs(x)))
    return x / m * 0.62


SOUNDS = [
    ("sfx_place.wav", sfx_place, "wooden stomp + two chime partials"),
    ("sfx_upgrade.wav", sfx_upgrade, "rising four-note bell arpeggio"),
    ("sfx_sell.wav", sfx_sell, "falling two-tone blip"),
    ("sfx_kill.wav", sfx_kill, "noise pop + chirp"),
    ("sfx_leak.wav", sfx_leak, "low thud + filtered rumble"),
    ("sfx_wave.wav", sfx_wave, "detuned saw horn + bell accent"),
    ("sfx_burst.wav", sfx_burst, "caustic noise whoosh + chord shimmer"),
    ("sfx_mend.wav", sfx_mend, "ascending five-note chime"),
    ("sfx_click.wav", sfx_click, "short UI tick"),
    ("sfx_victory.wav", sfx_victory, "major arpeggio fanfare + chord"),
    ("sfx_defeat.wav", sfx_defeat, "falling minor motif + sub drone"),
    ("music_loop.wav", music_loop, "16 s D-Dorian ambient drone + mallet motif"),
]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "reference", "audio")
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    lines = ["GILLWARDEN procedural audio - generated by tools/build_audio.py",
             "Synthesis: numpy %s, sample rate %d Hz, mono, 16-bit PCM, seed %d." % (np.__version__, SR, SEED),
             "No samples, recordings, third-party sounds or AI audio are used. License: original work, order 14981.",
             ""]
    for name, fn, desc in SOUNDS:
        x = fn()
        path = os.path.join(out, name)
        write_wav(path, x)
        h = hashlib.sha256(open(path, "rb").read()).hexdigest()
        lines.append("%-18s %7.2fs  %s  sha256=%s" % (name, len(x) / SR, desc, h))
        print("%-18s %7.2fs  %s" % (name, len(x) / SR, h[:16]))
    with open(os.path.join(out, "PROVENANCE.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
