#!/usr/bin/env python3
"""Render a song with its solos pushed forward: assets/audio/music_solo/<stem>.ogg.

The battle plays the bed and this file on ONE clock (AudioStreamSynchronized) and crossfades to it while a Muse plays,
so both must be the same length and identical outside the solos. The solo is the song's own recording, raised.

  1. Split the ORIGINAL take (not the shipped ogg, which would be a second lossy pass) with demucs htdemucs_6s.
  2. In each solo's window, from its pick-up until it has rung out or the next one enters, take the melodic stems.
  3. out = bed, with the take's own audio + (gain - 1) x that voice inside the windows.

Solo times come from music_rhythm.json. Local, free. Needs torch + demucs: run it with ~/projects/suno-ai/.venv/bin/python.
  tools/render_lifted_solos.py battle_slime ORIGINAL_TAKE [--lift-db 4] [--voices other]
No original kept? Give the shipped ogg as the take. --voices raises only those stems, when another one holds a harmony.
"""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
## Which stem a voice lands in changes from one separation to the next, so a solo takes every melodic stem in its window:
## the passages are solos because nothing else melodic plays there.
MELODIC = ("other", "vocals", "guitar", "piano")
ENTER_S = 0.025
RING_S = 0.5
FADE_S = 0.012
PEAK = 0.985


def run(args):
    return subprocess.run(args, check=True, capture_output=True).stdout


def decode(path, sr, ch):
    raw = run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", str(ch), "-ar", str(sr), "-f", "f32le", "-"])
    return np.frombuffer(raw, np.float32).reshape(-1, ch).T.copy()


def window(n, sr, a, b):
    t = np.arange(n) / sr
    return np.sin(np.clip((t - a) / FADE_S, 0, 1) * np.clip((b - t) / FADE_S, 0, 1) * np.pi / 2) ** 2


def windows(solos):
    enters = [float(s.get("pickup", s["start"])) - ENTER_S for s in solos] + [1e9]
    return [(enters[i], min(float(s["end"]) + RING_S, enters[i + 1])) for i, s in enumerate(solos)]


def main() -> int:
    stem, take_path = sys.argv[1], sys.argv[2]
    lift_db = float(sys.argv[sys.argv.index("--lift-db") + 1]) if "--lift-db" in sys.argv else 4.0
    voices = tuple(sys.argv[sys.argv.index("--voices") + 1].split(",")) if "--voices" in sys.argv else MELODIC
    if not set(voices) <= set(MELODIC):
        sys.exit("--voices takes any of " + ",".join(MELODIC))
    import torch
    import torchaudio
    from demucs.apply import apply_model
    from demucs.pretrained import get_model

    bed_path = ROOT / "assets/audio/music" / (stem + ".ogg")
    rate = int(run(["ffprobe", "-v", "error", "-show_entries", "stream=sample_rate", "-of", "csv=p=0", str(bed_path)]).split()[0])
    solos = json.loads((ROOT / "assets/audio/music_rhythm.json").read_text())["tracks"][stem]["solos"]
    spans = windows(solos)
    bed = decode(bed_path, rate, 1)[0]
    n = len(bed)
    take = decode(take_path, rate, 1)[0]
    if len(take) < n:
        sys.exit("the take is shorter than the bed")
    take = take[:n]
    first, last = int(spans[0][0] * rate), int(min(spans[-1][1], n / rate - 0.7) * rate)
    a, b = take[first:last], bed[first:last]
    corr, gain = float(np.corrcoef(a, b)[0, 1]), float(a @ b / (a @ a))
    print("take against bed in the passage: corr %.4f, gain %+.2f dB" % (corr, 20 * np.log10(gain)))
    if corr < 0.98:
        sys.exit("this take does not line up with the bed")

    model = get_model("htdemucs_6s").cuda().eval()
    x = torch.from_numpy(decode(take_path, model.samplerate, 2))
    mu, sd = x.mean(), x.std()
    with torch.no_grad():
        y = apply_model(model, ((x - mu) / sd)[None], device="cuda", split=True, overlap=0.25, shifts=2)[0] * sd + mu
    y = torchaudio.functional.resample(y.mean(1).cpu(), model.samplerate, rate)[:, :n].numpy()
    parts = dict(zip(model.sources if hasattr(model, "sources") else model.models[0].sources, y))

    lead = np.zeros(n)
    for start, end in spans:
        lead += sum(parts[name] for name in voices) * window(n, rate, start, end)
    ## The take replaces the bed only around the solos, so they are not compressed twice; a slow blend hides the joins.
    edge = window(n, rate, 0, 1e9) * np.clip((np.arange(n) / rate - (first / rate - 0.6)) / 0.5, 0, 1) * np.clip(((last / rate + 0.6) - np.arange(n) / rate) / 0.5, 0, 1)
    base = bed * (1 - edge) + take * gain * edge
    extra = (10 ** (lift_db / 20) - 1) * lead * gain
    out = base + extra
    over = np.abs(out) > PEAK
    print("peak: bed %.3f, lifted %.3f, %d samples over %.3f" % (np.abs(bed).max(), np.abs(out).max(), over.sum(), PEAK))
    if over.any():  ## ease the LIFT at the peaks, never the song: outside the solos the two streams must be equally loud
        import scipy.ndimage as nd
        room = np.where(np.abs(extra) > 1e-6, np.clip((PEAK - np.abs(base)) / np.maximum(np.abs(extra), 1e-6), 0, 1), 1.0)
        ease = nd.uniform_filter1d(nd.minimum_filter1d(np.where(over, room, 1.0), int(0.012 * rate)), int(0.006 * rate))
        out = base + extra * ease
        print("eased: peak %.3f, mean lift kept %.1f%%" % (np.abs(out).max(), 100 * float((np.abs(extra) * ease).sum() / np.abs(extra).sum())))
    dest = ROOT / "assets/audio/music_solo" / (stem + ".ogg")
    dest.parent.mkdir(exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-", "-c:a", "libvorbis",
                    "-b:a", "96k", "-map_metadata", "-1", str(dest)], input=out.astype(np.float32).tobytes(), check=True)
    back = decode(dest, rate, 1)[0]
    print("samples: bed %d, solo file %d %s" % (n, len(back), "SAME" if len(back) == n else "DIFFERENT"))
    db = lambda v: 20 * np.log10(np.sqrt(np.mean(v ** 2)) + 1e-9)
    ok = len(back) == n
    want = 10 ** (lift_db / 20) - 1
    for s in solos:  ## judged on the finished FILE: how much of the voice was added (a projection, so codec noise doesn't count)
        i, j = int(s["start"] * rate), int(s["end"] * rate)
        added, voice = back[i:j] - bed[i:j], lead[i:j]
        share = float(added @ voice / (voice @ voice))
        fine = abs(share / want - 1) < 0.15
        ok = ok and fine
        print("%-7s %.2f-%.2f: the voice is up %.1f dB (asked %.1f), the song %+.1f dB %s" % (
            s["instrument"], s["start"], s["end"], 20 * np.log10(1 + share), lift_db, db(back[i:j]) - db(bed[i:j]), "ok" if fine else "WRONG"))
    keep = np.ones(n, bool)
    for start, end in spans:
        keep[max(0, int((start - 0.7) * rate)):int((end + 0.7) * rate)] = False
    keep = keep[:len(back)]
    print("outside the solos: level %+.2f dB, corr %.4f" % (db(back[:n][keep]) - db(bed[:len(back)][keep]), np.corrcoef(back[:n][keep], bed[:len(back)][keep])[0, 1]))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
