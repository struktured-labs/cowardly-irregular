#!/usr/bin/env python3
"""Measure tempo and first-downbeat offset of every battle/boss bed (music-driven combat intensity).

Writes assets/audio/music_rhythm.json: "tracks": {stem: {bpm, offset_ms, beats_per_bar, ...}},
keyed by the audio FILE STEM, the same key as assets/audio/battle_moods.json, because
SoundManager.playing_track_stem() is what the game can see playing.

WHY NOT data/: test_every_authored_bed_has_a_consumer walks data/*.json and reds on any
"tracks": { block (it would make every stem look consumed). battle_moods.json moved out of
data/ for the same reason (commit 884222058).

METHOD (measurement only; nothing writes to an audio file)
  1. Decode mono 22.05 kHz; onset envelope at a 128-sample hop (5.8 ms).
  2. Local tempo per 20 s window: the beat-grid comb (period + phase) whose teeth sit on the
     most onset strength, 70-210 bpm. Every window is folded to the prompt's "NNN BPM" octave
     when the prompt has one (a sparse track's comb prefers half time).
     Without a prompt bpm the octave is folded into 85-170 bpm.
  3. STEADY when the windows agree within 1% (the first window is left out of that judgement
     when there are three or more, since it is often an intro in another feel): bpm = the
     whole-file comb within +-0.5% of the median, snapped to the prompt's own number when within 0.3% of it; offset_ms is the
     downbeat PHASE (the first bar line at or after 0 ms), so a clock can use
     (pos - offset_ms) / beat_ms from the top of the file.
     One odd window is not a drift (2026-12-25: battle_goblin read 79 then 106, and is 158.5 throughout), so before a
     track is called drifting, one fixed beat is tried on all of it: it is steady if that beat stays within HOLD_S of
     its place in HOLD_SHARE of its 10 s stretches. Real drifts scatter.
     A drifting track's own odd windows (boss_dragon_shadow opened at 146 and plays 128) put every later beat out, since
     the game adds the map up from 0. follow() bridges them from their neighbours and pulls the sum onto the beats
     heard; its map is used only if it fits more of the track than the plain one.
     DRIFTING otherwise (some renders slide several bpm): bpm is the median, tempo_map lists
     [window_start_s, bpm] per window, and offset_ms is the first downbeat itself.
  4. Downbeat (bar_line): kick, chord change and bass-note change at every beat. The bar starts on the beat the three
     add up to; downbeat_agreement = the share of 8-bar sections that pick that same beat on their own;
     downbeat_confidence = that share if each witness also picks it alone, else half of it.
     2026-12-25: the old number was the winner's lead in percent, so only 3 of 100 songs passed the game's 0.5 and no
     World 1 fight ever paid "Downbeat!". 35 songs also had the bar on another beat.
  beats_per_bar is 3 when the prompt says waltz / 3/4 / 6/8, else 4.
  grid_strength = onset strength on the grid / the track's mean (1.0 = chance).
  length_s / loop_beats: the file loops back to 0 (stream.loop), so a beat clock jumps by
  loop_beats' fractional part at the wrap.

Every number is PROVISIONAL (Carmelo waived a ruling). Rows flagged "check" are where the
measured bpm disagrees with the prompt's by more than 6% (after octave folding), the tempo
drifts, or the grid / downbeat is weak: listen to those before trusting them.

Usage (needs numpy + librosa, via uv; never pip):
  OMP_NUM_THREADS=1 nice -n 19 uv run --no-project --with librosa --with numpy \
      python3 tools/measure_battle_rhythm.py             (100 beds, about a minute)
  ... --only battle_bat,boss_rat_king     measure a subset and print, write nothing
  ... --update battle_bat                 measure a subset and put just those rows in the table
  ... --bars                              keep every beat as it is, set only the bar lines (all rows)
"""
import json
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "music_manifest.json"
MOODS = ROOT / "assets" / "audio" / "battle_moods.json"
OUT = ROOT / "assets" / "audio" / "music_rhythm.json"
MUSIC = ROOT / "assets" / "audio" / "music"
SR = 22050
HOP = 512
FINE_HOP = 128
WINDOW_S = 20.0
BPM_LO, BPM_HI = 70.0, 210.0
HOLD_S, HOLD_SHARE, HOLD_STRETCH_S = 0.030, 0.9, 10.0
OUTLIER, HEARD, ON_BEAT_S, BETTER_BY = 0.05, 2.0, 0.060, 3
STEADY_SPREAD = 0.01
OCTAVE_LO = 85.0
BPM_AGREE = 0.06
WEAK_GRID = 1.5
WEAK_DOWNBEAT = 0.4
AGREE_BARS = 8
# The mix sounds sure here, but the separated drums, bass and chords put the bar on other beats (cowir-main 39477).
BAR_IN_DOUBT = {"boss_tempo_steampunk"}
ATTACK_SEARCH_S = 0.045
ATTACK_BIAS_S = 0.003


def prompt_bpm(entry: dict):
    text = " ".join(str(entry.get(k, "")) for k in ("prompt", "style", "title"))
    hits = [int(b) for b in re.findall(r"(\d{2,3})\s*-?\s*bpm", text, re.I) if 50 <= int(b) <= 240]
    return hits[0] if hits else None


def beats_per_bar(entry: dict) -> int:
    text = " ".join(str(entry.get(k, "")) for k in ("prompt", "style", "title")).lower()
    return 3 if re.search(r"waltz|\b3/4\b|\b6/8\b|triple meter", text) else 4


def fold_to(measured: float, ref):
    """Return measured folded by x2 / x0.5 toward ref (tracker octave errors)."""
    if not ref:
        return measured
    best = measured
    for f in (0.5, 2.0 / 3.0, 1.0, 1.5, 2.0):
        cand = measured * f
        if abs(cand - ref) < abs(best - ref):
            best = cand
    return best


def comb(env: np.ndarray, period: float, frames_per_s: float):
    """Best phase (s) and mean onset strength of a beat grid with this period (env frames)."""
    n = int((len(env) - 1 - period) // period)
    if n < 4:
        return 0.0, -1.0
    phases = np.arange(0.0, period, 1.0)
    idx = np.round(phases[:, None] + np.arange(n)[None, :] * period).astype(int)
    v = env[np.clip(idx, 0, len(env) - 1)].mean(axis=1)
    i = int(np.argmax(v))
    return float(phases[i] / frames_per_s), float(v[i])


def attack_shift(y, sr, grid_t) -> float:
    """Seconds to move the grid so it sits on the ATTACKS, not where a 93 ms analysis window sees them.

    onset_strength's default 2048-sample window peaks late: about 9 ms on a click, 15 on a slow brass attack, and
    a steady ~20 ms on 64 of these beds (2026-12-23). A 512-sample window reads the same clicks 3 ms late.
    """
    import librosa

    hop = 64
    env = librosa.onset.onset_strength(y=y, sr=sr, hop_length=hop, n_fft=512)
    shifts = np.arange(-ATTACK_SEARCH_S, ATTACK_SEARCH_S + 1e-9, 0.001)
    def on_grid(d):
        i = np.round((grid_t + d) * sr / hop).astype(int)
        return float(np.mean(env[i[(i >= 0) & (i < len(env))]]))
    return float(shifts[int(np.argmax([on_grid(d) for d in shifts]))]) - ATTACK_BIAS_S


def best_tempo(env, fps, lo, hi, step):
    best = (0.0, 0.0, -1.0)
    for b in np.arange(lo, hi, step):
        ph, v = comb(env, fps * 60.0 / b, fps)
        if v > best[2]:
            best = (float(b), ph, v)
    return best


def one_beat(env, fps, guesses):
    """The one tempo that keeps its place through the whole track, or None."""
    t = np.arange(len(env)) / fps
    f = env - np.convolve(env, np.ones(int(fps)) / int(fps), "same")
    pull = lambda b, m, q=slice(None): np.sum(f[q] * np.exp(-2j * np.pi * t[q] * b * m / 60.0))
    ## A comb can lock a whole stretch onto 5/4 or 9/8 of the beat, so the true one need not be near the median.
    ladder = np.concatenate([np.arange(g * 0.99, g * 1.01, 0.02) for g in guesses])
    bpm = max(ladder, key=lambda b: np.hypot(abs(pull(b, 1)), abs(pull(b, 2))))
    bpm = max(np.arange(bpm - 0.03, bpm + 0.03, 0.002), key=lambda b: np.hypot(abs(pull(b, 1)), abs(pull(b, 2))))
    n = int(t[-1] // HOLD_STRETCH_S)
    if n < 4:
        return None
    z = np.array([pull(bpm, 2, (t >= k * HOLD_STRETCH_S) & (t < (k + 1) * HOLD_STRETCH_S)) for k in range(n)])
    off = np.angle(z * np.conj(z.sum())) / (2 * np.pi) * 30.0 / bpm
    return float(bpm) if np.mean(np.abs(off) <= HOLD_S) >= HOLD_SHARE else None


def beats_at(tempo_map, offset_s, t):
    """The game's own sum (MusicRhythm._beats_at): beats since offset_s."""
    def total(x):
        x = np.asarray(x, float)
        out = np.zeros_like(x)
        for i, (a, b) in enumerate(tempo_map):
            a = 0.0 if i == 0 else a
            end = tempo_map[i + 1][0] if i + 1 < len(tempo_map) else np.inf
            out = out + np.clip(np.minimum(x, end) - a, 0.0, None) * b / 60.0
        return out
    return total(t) - total(offset_s)


def misses(env, fps, beats):
    """[(second, seconds the map is late)] for each 8 s stretch whose beat can be heard."""
    t = np.arange(len(env)) / fps
    f = env - np.convolve(env, np.ones(int(fps)) / int(fps), "same")
    f = f / (f.std() + 1e-9)
    w = int(8 * fps)
    han = np.hanning(w)
    out = []
    for a in range(0, len(env) - w, w // 2):
        c = (a + w / 2) / fps
        at, rate = np.interp(c, t, beats), np.interp(c + 0.5, t, beats) - np.interp(c - 0.5, t, beats)
        turn = -2j * np.pi * 2.0 * (t[a:a + w] - c) * rate
        zs = [np.sum(f[a:a + w] * han * np.exp(turn * (1.0 + d))) for d in np.arange(-0.03, 0.0301, 0.002)]
        z = max(zs, key=abs) / np.sqrt(np.sum(han ** 2))
        if abs(z) < HEARD:
            continue
        line = np.ceil(at * 2.0) / 2.0 - at
        out.append((c, ((line + np.angle(z) / (4.0 * np.pi) + 0.25) % 0.5 - 0.25) / rate))
    return out


def fit_of(heard) -> int:
    return sum(abs(d) <= ON_BEAT_S for _, d in heard)


def follow(env, fps, tempo_map, offset_s):
    """(tempo_map, offset_s) bridged over odd windows and pulled onto the beats heard, or None if that fits no better."""
    t = np.arange(len(env)) / fps
    plain = fit_of(misses(env, fps, beats_at(tempo_map, offset_s, t)))
    starts = np.array([a for a, _ in tempo_map])
    speeds = np.array([b for _, b in tempo_map])
    good = np.abs(speeds / np.median(speeds) - 1.0) <= OUTLIER
    if good.sum() < 3:
        return None
    beats = beats_at(list(zip(starts, np.interp(starts, starts[good], speeds[good]))), offset_s, t)
    edges = np.append(starts, t[-1])
    edges[0] = 0.0
    for _ in range(6):
        heard = misses(env, fps, beats)
        if len(heard) < 4:
            return None
        at, late = np.array(heard).T
        ## Neighbours agree on a real lag; a lone stretch on a syncopation does not.
        late = np.array([np.median(late[max(0, i - 2):i + 3]) for i in range(len(late))])
        beats = np.interp(t + np.interp(t, at, late), t, beats)
    speeds = np.diff(np.interp(edges, t, beats)) / np.diff(edges) * 60.0
    out = [[float(a), float(b)] for a, b in zip(starts, speeds)]
    ## Beat or off-beat: the half with the stronger attacks.
    score = lambda half: float(np.mean(env[np.clip(np.round(np.interp(np.arange(np.ceil(beats[0]), beats[-1] - 1.0) + half, beats, t) * fps).astype(int), 0, len(env) - 1)]))
    half = 0.5 if score(0.5) > score(0.0) * 1.1 else 0.0
    here = np.interp(offset_s, t, beats)
    offset_s = float(np.interp(np.round(here - half) + half, beats, t))
    ## One stretch more is luck where the beat is faint (boss_industrial: 3 stretches heard of 17).
    return (out, offset_s) if fit_of(misses(env, fps, beats_at(out, offset_s, t))) >= plain + BETTER_BY else None


def _spectrum(y, t, n):
    a = max(0, int(t * SR))
    x = y[a:a + n]
    return np.abs(np.fft.rfft(np.pad(x, (0, n - len(x))) * np.hanning(n)))


def _notes(y, t, n, lo, hi):
    p = _spectrum(y, t, n) ** 2
    f = np.arange(len(p)) * SR / n
    k = (f > lo) & (f < hi)
    c = np.sqrt(np.bincount((np.round(12 * np.log2(f[k] / 440.0)) % 12).astype(int), p[k], 12))
    return c / (np.linalg.norm(c) + 1e-9)


def bar_line(y, beats, bpb):
    """Which beat the bar starts on: (phase, share of 8-bar sections that say so, do all three witnesses say so).

    Kick (30-120 Hz at the beat), the chord changing INTO the beat, and the bass note changing into it. The two notes
    are heard over whole beats, so a snare or a run does not pass for a chord change.
    """
    gap = float(np.diff(beats).mean())
    n = int(gap * 0.9 * SR)
    f = np.arange(1025) * SR / 2048
    kick, chord, bass = [], [], []
    for t in beats:
        p = _spectrum(y, t - 0.02, 2048)
        kick.append(np.log(p[(f > 30) & (f < 120)].sum() + 0.05))
        for out, lo, hi in ((chord, 200, 2000), (bass, 50, 250)):
            out.append(1.0 - float(_notes(y, t - gap * 0.95, n, lo, hi) @ _notes(y, t + 0.02, n, lo, hi)))
    z = [(np.array(v) - np.mean(v)) / (np.std(v) + 1e-9) for v in (kick, chord, bass)]
    phase = np.arange(len(beats)) % bpb

    def best(v, a=0, b=None):
        return int(np.argmax([v[a:b][phase[a:b] == p].mean() for p in range(bpb)]))

    both = sum(z)
    line = best(both)
    sec = AGREE_BARS * bpb
    # Sections start on the bar line found and overlap by half, so the answer does not hang on where the file's count began.
    votes = [best(both, a, a + sec) == line for a in range(line, max(line + 1, len(beats) - sec + 1), sec // 2)]
    return line, float(np.mean(votes)) if votes else 0.0, all(best(v) == line for v in z)


def row_beats(row):
    """Every beat of the file by the row's own clock, the first bar line first."""
    length, off = row["length_s"], row["offset_ms"] / 1000.0
    if row["steady"]:
        return np.arange(off, length - 0.6, 60.0 / row["bpm"])
    t = np.arange(0.0, length, 0.001)
    b = beats_at([tuple(x) for x in row["tempo_map"]], off, t)
    return np.interp(np.arange(0, int(b[-1])), b, t)


STRETCH_SECTION_BARS, STRETCH_MIN_SECTIONS = 4, 3


def _bar_votes(drum, harmony, bass, beats, bpb):
    """The kick, chord and bass-note witnesses of bar_line, summed, one score per beat; each from its own signal."""
    gap = float(np.diff(beats).mean())
    n = int(gap * 0.9 * SR)
    f = np.arange(1025) * SR / 2048
    kick, chord, note = [], [], []
    for t in beats:
        p = _spectrum(drum, t - 0.02, 2048)
        kick.append(np.log(p[(f > 30) & (f < 120)].sum() + 0.05))
        chord.append(1.0 - float(_notes(harmony, t - gap * 0.95, n, 200, 2000) @ _notes(harmony, t + 0.02, n, 200, 2000)))
        note.append(1.0 - float(_notes(bass, t - gap * 0.95, n, 50, 250) @ _notes(bass, t + 0.02, n, 50, 250)))
    return sum((np.array(v) - np.mean(v)) / (np.std(v) + 1e-9) for v in (kick, chord, note))


def bar_stretches(y, stems, beats, bpb):
    """[[from_s, to_s, phase], ...] where the mix AND the separated stems (htdemucs_6s order: drums, bass, other, vocals,
    guitar, piano) put the bar on the same beat for STRETCH_MIN_SECTIONS sections of STRETCH_SECTION_BARS bars in a row.
    The mix alone agreed with the stems on 92% of such sections over 100 songs; both together are the evidence."""
    sec = STRETCH_SECTION_BARS * bpb
    # Each scored section needs a closing beat. Never extend the last vote into an unscored tail.
    starts = range(0, len(beats) - sec, sec)
    if len(starts) < STRETCH_MIN_SECTIONS:
        return []
    mix = _bar_votes(y, y, y, beats, bpb)
    split = _bar_votes(stems[0], stems[2] + stems[4] + stems[5], stems[1], beats, bpb)
    phase = np.arange(len(beats)) % bpb

    def best(v, a):
        scores = [v[a:a + sec][phase[a:a + sec] == p].mean() for p in range(bpb)]
        winner = int(np.argmax(scores))
        # Silence or tied accents do not vote for beat zero.
        return winner if sum(np.isclose(scores, scores[winner])) == 1 else None

    picks = [(best(mix, a), best(split, a)) for a in starts]
    out, i = [], 0
    while i < len(picks):
        j = i
        while j < len(picks) and picks[i][0] is not None and picks[j][0] == picks[j][1] == picks[i][0]:
            j += 1
        if j - i >= STRETCH_MIN_SECTIONS:
            end = float(beats[j * sec])
            out.append([round(float(beats[starts[i]]), 3), round(end, 3), picks[i][0]])
        i = max(j, i + 1)
    return out


def set_bar(row, y, stem):
    """Move the row's bar line to where the bar is heard, by whole beats, and say how sure that is."""
    beats = row_beats(row)
    beats = beats[beats < len(y) / SR - 0.5]
    line, agreement, all_three = bar_line(y, beats, row["beats_per_bar"])
    all_three = all_three and stem not in BAR_IN_DOUBT
    row["offset_ms"] = int(round(float(beats[line]) * 1000.0)) if line else row["offset_ms"]
    if row["steady"]:
        row["offset_ms"] = int(round(row["offset_ms"] % (60000.0 / row["bpm"] * row["beats_per_bar"])))
    row["downbeat_agreement"] = round(agreement, 2)
    row["downbeat_witnesses_agree"] = all_three
    # Without all three it stays at half, below any bar the game pays for: a misread bar rewards the wrong beat.
    row["downbeat_confidence"] = round(agreement if all_three else agreement / 2.0, 2)
    row.pop("downbeat_margin", None)
    row.pop("bar_stretches", None)  # counted from the old bar line; tools/measure_battle_rhythm.py --stretches makes them again
    check = [c for c in row.get("check", "").split("; ") if c and not c.startswith("weak downbeat")]
    if row["downbeat_confidence"] < WEAK_DOWNBEAT:
        check.append("weak downbeat %.2f" % row["downbeat_confidence"])
    row.pop("check", None)
    if check:
        row["check"] = "; ".join(check)
    return line


def measure(path: Path, entry: dict) -> dict:
    import librosa

    y, sr = librosa.load(str(path), sr=SR, mono=True)
    prior = prompt_bpm(entry)
    fps = sr / FINE_HOP
    env = librosa.onset.onset_strength(y=y, sr=sr, hop_length=FINE_HOP)
    env = env / (env.max() + 1e-9)
    # 1. Local tempo per window: these renders are mostly on a fixed grid, but some DRIFT
    #    (battle_new_age_retro_hippie slides 113 -> 108 over 3.5 min), and the beat tracker can
    #    lock onto 2/3 of the tempo (boss_rat_king: tracker 103, every window 155).
    w = int(WINDOW_S * fps)
    local = []
    for st in range(0, max(1, len(env) - w + 1), w):
        seg = env[st:st + w]
        coarse, _, _ = best_tempo(seg, fps, BPM_LO, BPM_HI, 0.5)
        fine, ph, _ = best_tempo(seg, fps, coarse - 0.5, coarse + 0.5, 0.02)
        local.append((st / fps, fine, ph + st / fps))
    if not local:
        return {"error": "too short"}
    tempos = np.array([t for _, t, _ in local])
    med = float(np.median(tempos))
    folded = fold_to(med, float(prior)) if prior else med
    if prior and abs(folded - prior) / prior < 0.03:
        # The prompt names the octave; the comb can prefer half time on sparse tracks.
        tempos = tempos * (folded / med)
        med = folded
    else:
        # No prompt to name the octave: fold into the range battle music is written in.
        while med < OCTAVE_LO:
            med *= 2.0
            tempos = tempos * 2.0
        while med >= OCTAVE_LO * 2.0:
            med /= 2.0
            tempos = tempos / 2.0
    # Fold every window to the median's octave before judging spread.
    tempos = np.array([fold_to(t, med) for t in tempos])
    # The first window is often an intro in another feel (boss_curator_suburban: 114, then a
    # steady 120); judge steadiness on the body when there are at least three windows.
    body = tempos[1:] if len(tempos) >= 3 else tempos
    med = float(np.median(body))
    spread = float((body.max() - body.min()) / med)
    steady = spread <= STEADY_SPREAD
    held = None if steady else one_beat(env, fps, sorted({round(med, 1)} | ({float(prior)} if prior else set())))
    if held:
        steady, spread, bpm = True, 0.0, held
        phase_s, strength = comb(env, fps * 60.0 / bpm, fps)
        beat_s = 60.0 / bpm
        grid_t = np.arange(phase_s, len(y) / sr - beat_s, beat_s)
    elif steady:
        bpm, phase_s, strength = best_tempo(env, fps, med * 0.995, med * 1.005, 0.01)
        if prior and abs(float(prior) - bpm) / bpm < 0.003:
            phase_s, strength = comb(env, fps * 60.0 / float(prior), fps)
            bpm = float(prior)
        beat_s = 60.0 / bpm
        grid_t = np.arange(phase_s, len(y) / sr - beat_s, beat_s)
    else:
        bpm = med
        # A drifting track's grid is stitched window by window from its own local tempi.
        grid = []
        for (t0, _, ph), tb in zip(local, tempos):
            bs = 60.0 / tb
            t = ph
            while t < t0 + WINDOW_S and t < len(y) / sr - bs:
                if not grid or t - grid[-1] > bs * 0.5:
                    grid.append(t)
                t += bs
        grid_t = np.array(grid)
        strength = float(np.mean(env[np.clip(np.round(grid_t * fps).astype(int), 0, len(env) - 1)]))
    # grid_strength: onset strength on the grid relative to the track's average (1 = chance).
    grid_strength = strength / (float(np.mean(env)) + 1e-9)
    bpb = beats_per_bar(entry)
    first_t = float(grid_t[0])
    bar_s = 60.0 / bpm * bpb
    first_t += attack_shift(y, sr, grid_t)
    if first_t < 0.0:
        first_t += bar_s if steady else 60.0 / float(tempos[0]) * bpb
    tempo_map = [[t0, float(tb)] for (t0, _, _), tb in zip(local, tempos)]
    if not steady:
        sharp = librosa.onset.onset_strength(y=y, sr=sr, hop_length=FINE_HOP, n_fft=512)
        followed = follow(sharp, fps, tempo_map, first_t + ATTACK_BIAS_S)
        if followed:
            tempo_map, first_t = followed[0], followed[1] - ATTACK_BIAS_S
            bpm = float(np.median([b for _, b in tempo_map]))
            spread = (max(b for _, b in tempo_map) - min(b for _, b in tempo_map)) / bpm
    row = {
        "bpm": round(bpm, 2),
        "offset_ms": int(round((first_t % bar_s) * 1000.0)) if steady else int(round(first_t * 1000.0)),
        "beats_per_bar": bpb,
        "steady": steady,
        "tempo_spread_pct": round(spread * 100.0, 2),
        "grid_strength": round(grid_strength, 2),
        "prompt_bpm": prior,
        "length_s": round(len(y) / sr, 3),
        # Beats in one pass of the file; a fractional part is the phase jump at the loop wrap.
        "loop_beats": round(len(y) / sr * bpm / 60.0, 2),
    }
    if not steady:
        row["tempo_map"] = [[round(t0, 2), round(tb, 2)] for t0, tb in tempo_map]
    check = []
    if prior:
        folded = fold_to(bpm, prior)
        if abs(folded - prior) / prior > BPM_AGREE:
            check.append("bpm %.1f vs prompt %d" % (bpm, prior))
        elif abs(bpm - prior) / prior > BPM_AGREE:
            check.append("octave: measured %.1f, prompt %d" % (bpm, prior))
    if not steady:
        check.append("tempo drifts %.1f%%" % (spread * 100.0))
    if grid_strength < WEAK_GRID:
        check.append("weak grid %.2f" % grid_strength)
    if check:
        row["check"] = "; ".join(check)
    set_bar(row, y, path.stem)
    return row


def selftest() -> int:
    """Synthetic beats with a known attack time: the shipped offset must land on it."""
    rng = np.random.default_rng(1)
    fails = 0
    for name, decay, rise in (("click", 0.004, 0.0), ("snare", 0.04, 0.002), ("slow", 0.1, 0.02)):
        y = 1e-4 * rng.standard_normal(SR * 25)
        true_t = np.arange(0.2, 24.0, 0.4)
        for t in true_t:
            x = np.arange(int(0.12 * SR)) / SR
            w = rng.standard_normal(len(x)) * np.exp(-x / decay) * (np.minimum(1.0, x / rise) if rise else 1.0)
            at = int(round(t * SR))
            y[at:at + len(w)] += 0.5 * w
        for late in (0.0, 0.02):
            left = (late + attack_shift(y, SR, true_t + late)) * 1000.0
            ok = abs(left) <= 10.0
            fails += 0 if ok else 1
            print("%-6s grid %2.0f ms late -> %+.1f ms %s" % (name, late * 1000.0, left, "ok" if ok else "FAIL"))
    fps = 172.0
    def track(gaps):
        env, at = np.zeros(int(fps * 80)), 0.3
        while at < 79.0:
            env[int(round(at * fps))] = 1.0
            at += gaps(at)
        return env + 0.05 * rng.random(len(env))
    for name, gaps, want in (("steady", lambda t: 60 / 158.46, 158.46),
            ("a stretch of other accents", lambda t: 60 / 158.46 if not 30 < t < 36 else 60 / 158.46 * 2, 158.46),
            ("slides 2%", lambda t: 60 / (157 + 3.2 * t / 80), None)):
        got = one_beat(track(gaps), fps, [120.0, 158.0])
        ok = (got is None) if want is None else (got is not None and abs(got - want) < 0.05)
        fails += 0 if ok else 1
        print("one beat, %s: %s %s" % (name, got, "ok" if ok else "FAIL"))
    ## A track sliding 128 -> 131 whose opening was read as 146: every later beat of the plain map is out.
    n = int(fps * 160)
    true = np.cumsum((128 + 3 * np.arange(n) / n) / 60.0) / fps
    env = 0.05 * rng.random(n)
    env[np.searchsorted(true, np.arange(1, true[-1]))] += 1.0
    plain = [[20.0 * k, 146.0 if k == 0 else 128 + 3 * (20.0 * k + 10) / 160] for k in range(8)]
    first = float(np.searchsorted(true, 1.0) / fps)
    got = follow(env, fps, plain, first)
    late = [abs(d) for _, d in misses(env, fps, beats_at(*(got or (plain, first)), np.arange(n) / fps))]
    was = [abs(d) for _, d in misses(env, fps, beats_at(plain, first, np.arange(n) / fps))]
    ok = got is not None and max(late) < 0.03 and np.median(was) > 0.06
    fails += 0 if ok else 1
    print("a misread opening: %.0f ms out, followed %.0f ms %s" % (1000 * np.median(was), 1000 * max(late), "ok" if ok else "FAIL"))
    ## A bar whose first beat is the third of the file; then the same beats with nothing to tell them apart.
    beats = np.arange(0.3, 60.0, 0.5)
    for name, marked in (("a bar from the third beat", True), ("no bar at all", False)):
        y = 1e-3 * rng.standard_normal(SR * 61)
        t = np.arange(len(y)) / SR
        for i, b in enumerate(beats):
            chord = ((i - 2) // 4) % 2 if marked else 0
            k = (t >= b) & (t < b + 0.5)
            for hz in ((220.0, 277.2, 82.4) if chord else (196.0, 246.9, 98.0)):
                y[k] += 0.1 * np.sin(2 * np.pi * hz * t[k])
            hit = 0.8 if marked and i % 4 == 2 else 0.3
            y[k] += hit * np.sin(2 * np.pi * 60.0 * (t[k] - b)) * np.exp(-(t[k] - b) / 0.05)
        line, agreement, all_three = bar_line(y, beats, 4)
        sure = agreement if all_three else agreement / 2.0
        ok = (line == 2 and sure >= 0.8) if marked else sure < 0.8
        fails += 0 if ok else 1
        print("%s: beat %d, confidence %.2f %s" % (name, line, sure, "ok" if ok else "FAIL"))
        if marked:
            # Three complete sections and a partial fourth. A one-beat shift makes the stems disagree.
            silent = np.zeros_like(y)
            grid = beats[:60]
            for label, mix, part, want in (
                ("agreement ends at the last scored section", y, y, [[0.3, 24.3, 2]]),
                ("stems disagree", y, np.roll(y, SR // 2), []),
                ("no accents", silent, silent, []),
            ):
                got = bar_stretches(mix, [part] * 6, grid, 4)
                fails += int(got != want)
                print(label, got, "ok" if got == want else "FAIL")
    print("selftest:", "ok" if not fails else "FAILED")
    return 1 if fails else 0


def main() -> int:
    if "--selftest" in sys.argv:
        return selftest()
    if "--bars" in sys.argv:
        import librosa
        doc = json.loads(OUT.read_text())
        for stem, row in doc["tracks"].items():
            moved = set_bar(row, librosa.load(MUSIC / (stem + ".ogg"), sr=SR, mono=True)[0], stem)
            print("%-42s moved %d beats, confidence %.2f" % (stem, moved, row["downbeat_confidence"]), flush=True)
        OUT.write_text(json.dumps(doc, indent="\t", ensure_ascii=False) + "\n")
        return 0
    if "--stretches" in sys.argv:
        # Songs unsure as a whole get the stretches where the mix and the stems agree. STEMS is a folder of <stem>.npy,
        # int16 [6, samples] at SR from htdemucs_6s; a song without one gets none, never a mix-only guess.
        import librosa
        stem_dir = Path(sys.argv[sys.argv.index("--stretches") + 1])
        doc = json.loads(OUT.read_text())
        floor = 0.8
        for stem, row in doc["tracks"].items():
            row.pop("bar_stretches", None)
            npy = stem_dir / (stem + ".npy")
            if float(row.get("downbeat_confidence", 0.0)) >= floor or stem in BAR_IN_DOUBT or not npy.exists():
                continue
            st = np.load(npy, mmap_mode="r").astype(np.float32) / 32768.0
            beats = row_beats(row)
            beats = beats[beats < st.shape[1] / SR - 0.5]
            found = bar_stretches(librosa.load(MUSIC / (stem + ".ogg"), sr=SR, mono=True)[0], st, beats, row["beats_per_bar"])
            if found:
                row["bar_stretches"] = found
            print("%-42s %s" % (stem, found), flush=True)
        OUT.write_text(json.dumps(doc, indent="\t", ensure_ascii=False) + "\n")
        return 0
    manifest = json.loads(MANIFEST.read_text())["tracks"]
    moods = json.loads(MOODS.read_text())["moods"]
    only = None
    for flag in ("--only", "--update"):
        if flag in sys.argv:
            only = set(sys.argv[sys.argv.index(flag) + 1].split(","))
    out = {}
    for stem in sorted(moods):
        if only and stem not in only:
            continue
        entry = manifest.get(moods[stem].get("id", ""), {})
        path = MUSIC / (stem + ".ogg")
        row = measure(path, entry) if path.exists() else {"error": "no file"}
        out[stem] = row
        print("%-40s %s" % (stem, json.dumps(row)), flush=True)
    if "--update" in sys.argv:
        doc = json.loads(OUT.read_text())
        for stem, row in out.items():
            if "solos" in doc["tracks"].get(stem, {}):
                row["solos"] = doc["tracks"][stem]["solos"]
            doc["tracks"][stem] = row
        OUT.write_text(json.dumps(doc, indent="\t", ensure_ascii=False) + "\n")
    if only:
        return 0
    # Solos are confirmed by ear, not measured here: a re-measure must carry them over. If the audio itself was cut,
    # test_a_solo_sits_on_the_beat_it_names reds and they need setting again.
    if OUT.exists():
        for stem, old in json.loads(OUT.read_text())["tracks"].items():
            if "solos" in old and stem in out:
                out[stem]["solos"] = old["solos"]
    doc = {
        "_comment": "Per-bed rhythm for music-driven combat intensity, keyed by audio file stem (same key as battle_moods.json). MEASURED from the oggs by tools/measure_battle_rhythm.py (per-20s-window beat-grid comb; method in its docstring). steady: bpm is exact and offset_ms is the downbeat phase from 0, so beat = (pos_ms - offset_ms) / (60000 / bpm). Not steady: bpm is the median, tempo_map lists [window_start_s, bpm], offset_ms is the first downbeat. The file loops to 0, so the clock jumps by loop_beats' fraction at the wrap. Danger raises music pitch_scale up to 1.15, so a real-time beat lasts beat_ms / pitch_scale. beats_per_bar is 3 only where the prompt says waltz/3-4/6-8. bar_stretches (songs unsure as a whole): [from_s, to_s, phase_beats] where the mix and the separated stems put the bar on the same beat for 3 or more 4-bar sections in a row; the downbeat pays there only; --stretches STEM_DIR writes them. grid_strength, downbeat_confidence, tempo_spread_pct, prompt_bpm and check are diagnostics; a row with check wants a listen. PROVISIONAL. Kept out of data/ so its tracks block is not read as bed consumers.",
        "tracks": out,
    }
    OUT.write_text(json.dumps(doc, indent="\t", ensure_ascii=False) + "\n")
    bad = sum(1 for r in out.values() if "check" in r or "error" in r)
    print("wrote %d tracks to %s (%d flagged)" % (len(out), OUT.relative_to(ROOT), bad))
    return 0


if __name__ == "__main__":
    sys.exit(main())
