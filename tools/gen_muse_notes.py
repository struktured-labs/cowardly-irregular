#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3 (uv run --with numpy), not bash" >&2; exit 2
":"""
"""Record each Muse's notes (#502): single notes on her own instrument, for a phrase that is played, not baked.

    uv run --with numpy python3 tools/gen_muse_notes.py OUT_DIR

struktured, 2026-12-23: "the muse ABSOLUTELY must correlate with the song". A finished phrase fits one tempo and one key;
the battle songs run from 78 to 190 bpm in any key. So the phrase is a score (data/muse_phrases.json) and these are its notes.

EVERY FILE OPENS WITH LEAD_S OF SILENCE. The player starts it early by up to that much and skips the difference, so the
note sounds ON the beat even when a frame is late, instead of up to a frame after it.

Instruments: FluidR3_GM (MIT) through fluidsynth, no reverb, one note per file every 4 semitones, so no note is bent by more
than 2. The slide whistle is not in GM: a sine glide with breath, made here. No paid service, no network.
"""
import os
import struct
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
LEAD_S = 0.12
SF2 = os.environ.get("COWIR_SF2", "/usr/share/sounds/sf2/FluidR3_GM.sf2")
# name: (GM program or None for the drum kit, midi notes, held seconds, tail seconds)
INSTRUMENTS = {
    "celesta": (8, range(60, 89, 4), 0.9, 0.5),
    "trumpet": (56, range(56, 85, 4), 0.42, 0.18),
    "tuba": (58, range(28, 53, 4), 0.6, 0.2),
    "piano": (0, range(52, 85, 4), 0.9, 0.5),
    "choir": (52, range(52, 77, 4), 1.1, 0.35),
    "snare": (None, [38], 0.2, 0.15),
    "clap": (None, [39], 0.2, 0.15),
    "triangle": (None, [81], 1.4, 0.6),
}


def midi(program, note, held, vel=104):
    ch = 9 if program is None else 0
    ticks = int(held * 960)  # 480 ppq at 120 bpm
    vlq = lambda n: bytes([n]) if n < 128 else bytes([0x80 | (n >> 7), n & 0x7F])
    ev = b"" if program is None else b"\x00" + bytes([0xC0, program])
    ev += b"\x00" + bytes([0x90 | ch, note, vel]) + vlq(ticks) + bytes([0x80 | ch, note, 0]) + vlq(1920) + b"\xff\x2f\x00"
    return b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(ev)) + ev


def sampled(program, note, held, tail):
    with tempfile.TemporaryDirectory() as d:
        open(f"{d}/n.mid", "wb").write(midi(program, note, held))
        subprocess.run(["fluidsynth", "-ni", "-q", "-R", "0", "-C", "0", "-g", "0.8", "-r", str(SR), "-F", f"{d}/n.wav", SF2, f"{d}/n.mid"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        w = wave.open(f"{d}/n.wav")
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels()).mean(axis=1) / 32768
    on = int(np.argmax(np.abs(x) > np.abs(x).max() * 0.06))  # the attack, not the synth's own latency
    x = x[on:on + int((held + tail) * SR)].copy()
    n = int(tail * SR)
    x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    return x


def whistle(semitones_from, semitones_to, secs, root_hz=440.0):
    """One slide: a near-pure tone with a little second harmonic, breath, and a wobble as it arrives."""
    n = int(secs * SR)
    u = np.linspace(0, 1, n)
    bend = semitones_from + (semitones_to - semitones_from) * (u ** 1.4 if semitones_to > semitones_from else u ** 0.8)
    wob = 0.35 * np.sin(2 * np.pi * 7 * u * secs) * np.clip((u - 0.6) / 0.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(root_hz * 2 ** ((bend + wob) / 12)) / SR
    breath = np.random.default_rng(502).normal(0, 1, n)
    breath = np.convolve(breath, np.ones(6) / 6, "same") * 0.05
    x = np.sin(ph) + 0.12 * np.sin(2 * ph) + breath
    a, r = int(0.02 * SR), int(0.07 * SR)
    env = np.ones(n)
    env[:a] = np.linspace(0, 1, a)
    env[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return x * env


def save(x, path, peak_db=-3.0):
    x = x / np.abs(x).max() * 10 ** (peak_db / 20)
    x = np.concatenate([np.zeros(int(LEAD_S * SR)), x])
    with tempfile.TemporaryDirectory() as d:
        with wave.open(f"{d}/x.wav", "wb") as w:
            w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
            w.writeframes((x * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", f"{d}/x.wav", "-c:a", "libvorbis", "-b:a", "96k", "-map_metadata", "-1", path], check=True)


def main(out):
    os.makedirs(out, exist_ok=True)
    made = []
    for name, (program, notes, held, tail) in INSTRUMENTS.items():
        for n in notes:
            f = f"{out}/muse_{name}_{n}.ogg" if program is not None else f"{out}/muse_{name}.ogg"
            save(sampled(program, n, held, tail), f)
            made.append(f)
    # Up from the root and just short of the octave ("misses"), then back down to it. A4 = the root as recorded.
    for name, a, b in (("up", 0, 11), ("down", 11, 0)):
        f = f"{out}/muse_whistle_{name}.ogg"
        save(whistle(a, b, 0.46), f)
        made.append(f)
    # Her plain notes: the same whistle, each scooped up into from two semitones under.
    for n in range(64, 93, 4):
        f = f"{out}/muse_whistle_{n}.ogg"
        k = int(0.34 * SR)
        u = np.arange(k) / SR
        ph = 2 * np.pi * np.cumsum(440 * 2 ** ((n - 69 - 2 * np.exp(-u / 0.018)) / 12)) / SR
        x = np.sin(ph) + 0.12 * np.sin(2 * ph) + np.convolve(np.random.default_rng(n).normal(0, 1, k), np.ones(6) / 6, "same") * 0.05
        x *= np.clip(u / 0.012, 0, 1) * np.clip((u[-1] - u) / 0.12, 0, 1)
        save(x, f)
        made.append(f)
    print(f"{len(made)} files, {sum(os.path.getsize(f) for f in made):,} B -> {out}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: gen_muse_notes.py OUT_DIR")
    main(sys.argv[1])
