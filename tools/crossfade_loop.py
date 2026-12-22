#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy"]
# ///
"""Turn a track that ENDS into a track that LOOPS, by crossfading the wrap.

WHY THIS EXISTS
    tools/trim_loop_seams.py fixes a fade laid OVER playing music: cut it off and
    full-level material is already there. It correctly REFUSES the other kind —
    a ritardando, where the piece genuinely winds down and there is nothing at
    full level underneath. Nine beds are in that class, and they include
    overworld_medieval and dungeon_medieval, the two tracks a World 1 player
    hears more than any other music in the game. Measured 2026-09-09:
    overworld_medieval body -14.2 dB, final second -45.4 dB. It dies to silence
    and snaps back to full every 198 seconds, forever.

    "Regenerate them" was the previous answer here and it was too quick. A
    crossfade loop is the standard way a song becomes a game loop, and it fits
    a ritardando exactly BECAUSE it discards the decay rather than trying to
    trim it.

WHAT IT DOES
    1. Find where the piece stops being at full level (the ritardando onset) and
       throw the decay away. Unlike the trim tool there is no MAX_TRIM_S bound
       here — a long cut is the POINT, not a red flag, because we are not
       claiming to preserve an ending. We are deleting one on purpose.
    2. Equal-power crossfade the body's own tail over its own head. The output's
       first X seconds are (head fading in) + (tail fading out), so when the
       stream wraps, the material the player is already hearing continues
       underneath the restart instead of stopping.

    Output length is body - X. Nothing is invented; every sample is the track's.

WHY EQUAL-POWER, NOT LINEAR
    Head and tail are uncorrelated musical material. A linear (amplitude)
    crossfade of uncorrelated signals dips ~3 dB in the middle — an audible hole
    exactly at the loop point, which is the thing we came to fix. sin/cos keeps
    SUM OF SQUARES constant instead, so perceived loudness holds across the
    blend. The cost is that peaks can add, so the result is checked for clipping
    and the run is REFUSED rather than silently limited.

VERIFICATION IS ON THE SEAM, NOT THE FILE
    "Louder tail" is not the claim. The claim is that the wrap is INAUDIBLE, so
    the check compares the last second to the first second of the OUTPUT — the
    two the player actually hears back to back — and requires both to sit near
    the body mean. --preview writes the wrap itself (tail + head spliced, twice)
    for before and after, which is the only way a human can judge this in
    seconds rather than by waiting out a 3-minute track.

USAGE
    python3 tools/crossfade_loop.py --only overworld_medieval            # dry run
    python3 tools/crossfade_loop.py --only overworld_medieval --preview  # + wrap audio
    python3 tools/crossfade_loop.py --only overworld_medieval --apply
"""
import argparse
import collections
import io
import json
import os
import subprocess
import sys

import numpy as np

MANIFEST = "data/music_manifest.json"
# ⛔ "MEASURED RATHER THAN ASSUMED" MEASURED THIS TOOL'S OWN OUTPUT. `SR = 48000`
# stood here under that comment. It is a true description of most of the corpus
# TODAY and it is not a fact about the music -- it is the residue of these tools.
# Traced by smudging the LFS blobs at each commit:
#
#   2026-03-30  74a52bdf  web compression         -> corpus is 44.1 kHz mono
#   2026-07-02  663308fa  47 tracks re-encoded    -> 48k STEREO folded to mono
#   2026-08-22  e26a38d9  trim_loop_seams added   -> 55 of 87 beds RESAMPLED to 48k
#   2026-09-09  0eabe0c9  first crossfade_loop run->  5 of  5 beds RESAMPLED
#   2026-09-10  94000af3  wrap-jump pass          -> 22 of 38 beds RESAMPLED
#   2026-09-11  52e6715e  fixed tools             ->  0 of 28
#
# 83 beds upsampled from 44.1 kHz masters, all shipped, none intended. The
# constant was then written on 2026-09-09 by measuring what was left: a majority
# at 48k BECAUSE these tools had converted it. A provenance claim that samples
# the corpus AFTER your own writes is not evidence, it is an echo -- and the
# word "measured" is what stops the next reader checking.
#
# The 19 beds still at 44.1 kHz are simply the ones no 48k encoder ever touched.
#
# Why nothing caught it: this tool decoded at 48k, encoded at 48k, and re-read
# the result at 48k to verify -- every arm asked ffmpeg for the rate it expected
# instead of the rate on disk, so the file was normalised back into agreement
# before any check looked. audit_wrap_seams prints "-> run: crossfade_loop.py"
# under whatever it flags, so the corpus gate advertised it.
#
# NOT retroactively fixed: re-encoding 83 shipped beds back down would be a
# second lossy pass to undo the first. They stay; the tools stop.
#
# So the format is now read PER FILE and asserted after the encode. These are
# set by process() before anything else runs; the module is single-threaded by
# construction (it rewrites files in place, one at a time).
SR = 48000
CH = 1
ENCODE = ["-c:a", "libvorbis", "-b:a", "96k"]
# Seconds of overlap. Long enough to hide a splice in a sustained bed, short
# enough that the head is not smothered by the tail on entry.
DEFAULT_XFADE_S = 4.0
# Within this of the body mean counts as "still playing".
FULL_LEVEL_TOLERANCE_DB = 4.0
# How far back to look for the ritardando onset.
MAX_SCAN_S = 60.0
# The seam is only fixed if BOTH sides of the wrap sit this close to the body.
SEAM_TOLERANCE_DB = 4.0
# THE SEAM WINDOW. 0.3s, not 1.5s, and measured HEAD-vs-TAIL rather than
# tail-vs-body. Both of the old choices were wrong and in opposite directions:
#   1.5s AVERAGES AWAY a short steep fade. Measured on boss_tempo_industrial —
#     last 2.0s -19.9 · 1.5s -22.7 · 1.0s -47.1 · 0.5s -51.8 · 0.2s -54.5.
#     The gate read -9.2 vs body and said "not a fade, leave it alone" while the
#     final 0.2s sat 44 dB below the head.
#   tail-vs-BODY mis-reads SPARSE material, where the head is quiet too and the
#     wrap is therefore flat (the W6 procedural bed: tail 26.7 dB under body and
#     NO audible jump, because the head is 18 dB under body as well).
# The wrap is tail -> head. That is the quantity, and it is immune to both.
SEAM_S = 0.3
# ⛔ AND ONE WINDOW WAS NOT ENOUGH: the audit judges the worst of SEAM_WINDOWS_S, this judged 0.3s alone, so
# ambient_cave (+12.1 @ 100ms on the shipped 40k tier, .760) read "+7.0 dB, it already loops" here. One source now.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from audit_wrap_seams import SEAM_WINDOWS_S  # noqa: E402
# A wrap that steps up more than this is audible as a snap back to full.
WRAP_JUMP_DB = 12.0
# The web tier is a RE-ENCODE and moves a step by ~0.3-0.4 dB (ambient_cave: masters +11.8, 40k +12.1, 32k +11.7),
# so a master inside this margin of the line is folded too: the gate measures the tier, this tool can only fix masters.
REENCODE_MARGIN_DB = 1.0
# After the fold the wrap must be flatter than this.
WRAP_OK_DB = 6.0
# (retained for the ritardando scan below, which is a different question)
# A tail this far under the track's own mean is a fade; anything
# shallower is a mix choice and must be left alone. Without this the tool
# happily rebuilt tracks that already loop fine — battle_skate_punk's tail is
# -2.8 dB and it was offered a 0.5s cut. trim_loop_seams has the equivalent
# gate (classify() must say TRIM-SAFE); this one shipped without it, so a bare
# --apply would have modified good audio across the corpus.
# Same value audit_loop_seams uses to call something a fade rather than a dip.
FADE_THRESHOLD_DB = -12.0


def probe(path):
    """(sample_rate, channels) as they are ON DISK."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
         "stream=sample_rate,channels", "-of", "csv=p=0", path],
        capture_output=True, text=True).stdout.strip()
    sr, ch = out.split(",")
    return int(sr), int(ch)


def decode(path):
    """Whole file as float32 at the format process() read off this file."""
    raw = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-i", path,
         "-f", "f32le", "-ac", str(CH), "-ar", str(SR), "-"],
        capture_output=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def encode(samples, out_path):
    proc = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-y",
         "-f", "f32le", "-ac", str(CH), "-ar", str(SR), "-i", "-",
         "-ac", str(CH), "-ar", str(SR)] + ENCODE + [out_path],
        input=samples.astype("<f4").tobytes(), capture_output=True)
    return proc.returncode == 0


def db(x):
    """RMS in dBFS. Silence returns -inf rather than raising."""
    if len(x) == 0:
        return float("-inf")
    r = float(np.sqrt(np.mean(np.square(x))))
    return 20.0 * np.log10(r) if r > 0 else float("-inf")


def find_body_end(y, body_db):
    """Last moment the piece is still at full level, walking back in 0.5s steps."""
    n = len(y)
    step = SR // 2
    limit = min(int(MAX_SCAN_S * SR), n - SR)
    back = step
    while back < limit:
        w = y[n - back - SR: n - back]
        if db(w) > body_db - FULL_LEVEL_TOLERANCE_DB:
            return n - back
        back += step
    return None


def body_end_candidates(y, body_db):
    """Every cut point worth trying, shallowest first.

    The FIRST point that reads 'full level' can still sit inside the decay:
    a tolerance wide enough to survive a track's own dynamics (4 dB) also
    admits a window already 3 dB down. dungeon_medieval failed exactly there —
    the blend inherited a quiet tail and the seam landed 22 dB under the body.
    Cutting deeper is free here, because unlike the trim tool this one is not
    preserving an ending, so offer successive cut points and let the SEAM
    decide. Same shape as trim_loop_seams' deeper-cut retry.
    """
    first = find_body_end(y, body_db)
    if first is None:
        return
    n = len(y)
    step = SR // 2
    end = first
    while end > SR * 10 and (n - end) < MAX_SCAN_S * SR:
        yield end
        end -= step


## A fold whose layers sit this far apart on the beat grid plays every hit as a flam for the whole blend.
FOLD_OFFBEAT_MS = 30.0


def onset_env(y, hop):
    """Positive log-energy flux per hop: where notes and hits start."""
    frames = len(y) // hop
    if frames < 3:
        return np.zeros(0)
    trimmed = y[:frames * hop].reshape(frames, hop)
    le = 10.0 * np.log10(np.sum(trimmed * trimmed, axis=1) + 1e-10)
    d = np.diff(le, prepend=le[0])
    d[d < 0] = 0.0
    return d


def beat_period(y, sr):
    """The track's beat period in seconds, fitted to its onsets; None when it has no steady pulse.

    Autocorrelation gives a coarse period at 10 ms resolution, which is +-4 BPM at
    150 BPM and drifts several beats over a minute, so it is refined by how much
    onset energy a grid of that period captures across the whole body.
    """
    hop = max(1, sr // 500)
    env = onset_env(y, hop)
    if len(env) < 50 or not np.any(env):
        return None
    coarse_hop = 5
    c = env[: len(env) // coarse_hop * coarse_hop].reshape(-1, coarse_hop).sum(axis=1)
    ac = np.correlate(c - c.mean(), c - c.mean(), "full")[len(c) - 1:]
    lags = np.arange(len(ac))
    bpm = 60.0 * (sr / (hop * coarse_hop)) / np.maximum(lags, 1)
    mask = (bpm >= 70) & (bpm <= 190)
    if not np.any(mask):
        return None
    p0 = lags[mask][np.argmax(ac[mask])] * hop * coarse_hop / sr
    t = np.arange(len(env)) * hop / sr
    phases = np.linspace(0.0, 1.0, 64, endpoint=False)

    def score(p):
        d = (t[None, :] / p - phases[:, None]) % 1.0
        d = np.minimum(d, 1.0 - d) * p
        return float(np.max(np.sum(env[None, :] * np.exp(-(d / 0.010) ** 2), axis=1)))

    grid = np.linspace(p0 * 0.975, p0 * 1.025, 101)
    best = max(grid, key=score)
    fine = np.linspace(best - (grid[1] - grid[0]), best + (grid[1] - grid[0]), 21)
    return float(max(fine, key=score))


def fold_offset_ms(y, end, xfade_n, sr):
    """How far the fold's TAIL layer sits off the HEAD layer's beat, in ms (signed), or None.

    The fold plays tail[end-X:end] over head[0:X]. Two passages at one tempo blend
    cleanly only when their hits coincide, i.e. when (end - X) is a whole number of
    beats. battle_slime shipped 141.17 beats (about 68 ms off): every hit in the 4 s
    blend was a flam, heard as "overlaps a little too much" on every loop. Only the
    UNFOLDED master can be measured this way; the shipped mix cannot.
    """
    p = beat_period(y[:end], sr)
    if p is None:
        return None
    beats = (end - xfade_n) / sr / p
    frac = beats - round(beats)
    return frac * p * 1000.0


def crossfade_loop(body, xfade_n):
    """Equal-power fold of the body's tail over its own head."""
    n = len(body)
    t = np.linspace(0.0, 1.0, xfade_n, endpoint=False)
    fade_in = np.sin(t * np.pi / 2.0)
    fade_out = np.cos(t * np.pi / 2.0)
    blend = body[:xfade_n] * fade_in + body[n - xfade_n:] * fade_out
    return np.concatenate([blend, body[xfade_n: n - xfade_n]])


RING_FADE_S = 0.05


def ring_loop(y, end):
    """Loop at `end` and lay everything after it over the head: an ending that RINGS OUT keeps every note.

    For a piece that stops on a final hit at full level, a fold cuts the ending and blends seconds of two
    passages. Here the join is y[end - 1] -> y[end], the track's own next sample, so it cannot click.
    `end` is a beat: final hit + whole beats, less the head's own delay before its first hit.
    """
    ring = y[end:].copy()
    n = min(int(RING_FADE_S * SR), len(ring))
    if n:
        ring[-n:] *= np.linspace(1.0, 0.0, n)
    out = y[:end].copy()
    k = min(len(ring), len(out))
    out[:k] += ring[:k]
    return out


def wrap_step_ok(out):
    """Is the wrap a CLICK? Level continuity cannot answer this.

    Two segments can match in RMS and still jump in waveform, which is a tick
    every loop. Compare the single sample step the wrap creates against the
    distribution of every other step in the track — the music's own dynamics
    set the scale, so there is no threshold to tune.

    ⚠️ NOT sufficient alone, and the control proves it: the ORIGINAL fading
    files pass this too, because a fade ends near zero and a head starts near
    zero. It is the companion to the level check, never a replacement. Neither
    speaks to beat alignment or harmony across the wrap; that needs an ear, and
    is what --preview is for.
    """
    steps = np.abs(np.diff(out))
    wrap = abs(float(out[0] - out[-1]))
    return wrap <= float(np.percentile(steps, 99)), wrap


def worst_wrap_step(y):
    """Worst POSITIVE tail -> head step across the audit's own windows, as (dB, window s), or None."""
    worst = None
    for ws in SEAM_WINDOWS_S:
        n = int(ws * SR)
        if len(y) < 3 * n:
            continue
        step = db(y[:n]) - db(y[-n:])
        if worst is None or step > worst[0]:
            worst = (step, ws)
    return worst


def wrap_flat(y, limit=WRAP_OK_DB):
    """Flat at EVERY audit window, not only 0.3s: a short fade hides from any window longer than itself."""
    for ws in SEAM_WINDOWS_S:
        n = int(ws * SR)
        if len(y) >= 3 * n and abs(db(y[:n]) - db(y[-n:])) > limit:
            return False
    return True


def wrap_sample(y, seconds=3.0):
    """What the player hears ACROSS the loop point: tail then head, twice."""
    k = int(seconds * SR)
    one = np.concatenate([y[-k:], y[:k]])
    return np.concatenate([one, one])


def process(key, path, xfade_s, apply_it, preview_dir, max_trim_db=3.0, source=None, body_end_s=None, ring=False):
    ## Adopt this file's own format before any analysis: every window size below
    ## is derived from SR, so reading it wrong mis-sizes the seam as well as the
    ## output.
    global SR, CH
    ## --source re-folds from the UNFOLDED master: the manifest's file is already folded, and folding it again stacks two blends.
    src = source or path
    SR, CH = probe(src)
    y = decode(src)
    if len(y) < SR * 10:
        return key, "unreadable or too short", None
    dur = len(y) / SR
    body_db = db(y[: max(SR, len(y) - int(30 * SR))])

    worst = worst_wrap_step(y)
    if worst is None or worst[0] <= WRAP_JUMP_DB - REENCODE_MARGIN_DB:
        step, ws = worst if worst else (float("nan"), SEAM_S)
        return key, "SKIP wrap steps at most %+.1f dB (%.0fms window) - it already loops" % (step, ws * 1000), None

    xfade_n = int(xfade_s * SR)
    attempts = 0
    chosen = None
    # Track WHY candidates died. The first version reported the seam message
    # unconditionally, so a run rejected entirely by the clipping bound said
    # "no cut point gave a seam within 4 dB" — naming a failure that never
    # happened and sending the reader after the wrong problem. autogrind is
    # exactly that case: every cut point's seam PASSES and it needs 3.2 dB of
    # trim against a 3.0 bound.
    clipped = 0
    worst_gain = 0.0
    ## --body-end pins the cut (e.g. a bar line); the default search steps back 0.5 s at a time and ignores the beat.
    ends = [int(body_end_s * SR)] if body_end_s else body_end_candidates(y, body_db)
    for end in ends:
        body = y[:end]
        if len(body) < xfade_n * 3:
            break
        attempts += 1
        cand = ring_loop(y, end) if ring else crossfade_loop(body, xfade_n)
        pk = float(np.max(np.abs(cand)))
        g = 1.0
        if pk >= 1.0:
            g = 0.99 / pk
            gdb = 20.0 * np.log10(g)
            if gdb < -max_trim_db:
                clipped += 1
                worst_gain = min(worst_gain, gdb) if worst_gain else gdb
                continue
        scaled = cand * g
        level_ok = (db(scaled[-SR:]) > body_db - SEAM_TOLERANCE_DB
                    and db(scaled[:SR]) > body_db - SEAM_TOLERANCE_DB)
        click_ok, _ = wrap_step_ok(scaled)
        ## The criterion the ENTRY gate uses, applied to the result: the wrap
        ## itself must be flat. level_ok is body-relative and mis-reads sparse
        ## material; this one cannot, because it compares the two moments the
        ## player actually hears back to back.
        ## A ring joins on the track's own next sample, so what is left of the step is the head's first
        ## attack: the audit's own bound applies, less the re-encode margin.
        seam_flat = wrap_flat(scaled, WRAP_JUMP_DB - REENCODE_MARGIN_DB if ring else WRAP_OK_DB)
        if level_ok and click_ok and seam_flat:
            chosen = (end, cand)
            break
    if chosen is None:
        if attempts == 0:
            return key, "never returns to full level within %.0fs" % MAX_SCAN_S, None
        if clipped == attempts:
            return key, ("every one of %d cut points needs more than %.1f dB of trim "
                         "(best %.1f dB) - the SEAM is fine, the master is hot. "
                         "Raise --max-trim to accept a quieter track."
                         % (attempts, max_trim_db, worst_gain)), None
        return key, "no cut point in %d tries gave a seam within %.0f dB of body (%d also over the trim bound)" % (
            attempts, SEAM_TOLERANCE_DB, clipped), None
    end, out = chosen
    ## The level and click checks above pass a fold whose two layers disagree on the beat; this one does not.
    off_ms = None if ring else fold_offset_ms(y, end, xfade_n, SR)
    if off_ms is not None and abs(off_ms) > FOLD_OFFBEAT_MS:
        p = beat_period(y[:end], SR)
        suggest = end / SR - off_ms / 1000.0
        if suggest > end / SR:
            suggest -= p
        return key, ("fold is %+.0f ms off the beat (%.1f BPM): every hit in the %.1f s blend would flam. "
                     "Cut on the beat grid: --body-end %.3f" % (off_ms, 60.0 / p, xfade_s, suggest)), None
    body = y[:end]
    peak = float(np.max(np.abs(out)))
    # These beds are mastered near full scale, so summing head over tail
    # overshoots by design, not by accident. Shortening the crossfade barely
    # moves the peak (the overlap still sums two full-level signals), and
    # attenuating only the blend region digs a hole exactly at the loop point
    # this tool exists to fill. A UNIFORM trim is the honest fix: it is the
    # same everywhere, so the seam stays flat and no dynamics change. Sub-JND
    # in practice (~0.7 dB measured); a large one means something pathological,
    # so that is still a refusal.
    gain_db = 0.0
    if peak >= 1.0:
        gain = 0.99 / peak
        gain_db = 20.0 * np.log10(gain)
        # Same bound as the retry loop above. These were two separate hardcoded
        # -3.0 checks; raising one left the other refusing, so --max-trim
        # appeared not to work. Two sources for one rule, one silently winning.
        if gain_db < -max_trim_db:
            return key, "needs %.1f dB of trim to stop clipping (bound %.1f) - raise --max-trim to accept it" % (gain_db, max_trim_db), None
        out = out * gain

    # The two seconds the player actually hears back to back.
    seam_out = db(out[-SR:])
    seam_in = db(out[:SR])
    # THE OTHER SURFACE. The fold mixes the full-level tail over the intro, so
    # a piece with a deliberate quiet opening gets materially louder on FIRST
    # play — measured after the fact on village_abstract (+11.1 dB) and
    # boss_abstract (+6.1 dB), both W6 pieces that open in near-silence on
    # purpose. The wrap is what a looping player hears; the intro is what they
    # hear on ENTERING the area, and I had only ever measured the wrap.
    intro_before = db(y[: int(4.0 * SR)])
    intro_after = db(out[: int(4.0 * SR)])
    _click_ok, wrap_step = wrap_step_ok(out)
    ok = (seam_out > body_db - SEAM_TOLERANCE_DB) and (seam_in > body_db - SEAM_TOLERANCE_DB)

    info = {
        "dur_before": dur,
        "dur_after": len(out) / SR,
        "cut": dur - end / SR,
        "body_db": body_db,
        "tail_before": db(y[-SR:]),
        "seam_out": seam_out,
        "seam_in": seam_in,
        "peak": peak,
        "gain_db": gain_db,
        "wrap_step": wrap_step,
        "intro_delta": intro_after - intro_before,
        "ok": ok,
    }
    if not ok:
        return key, "seam still %.1f/%.1f dB vs body %.1f" % (seam_out, seam_in, body_db), info

    if preview_dir:
        os.makedirs(preview_dir, exist_ok=True)
        encode(wrap_sample(y), os.path.join(preview_dir, "%s_BEFORE_wrap.ogg" % key))
        encode(wrap_sample(out), os.path.join(preview_dir, "%s_AFTER_wrap.ogg" % key))

    if apply_it:
        tmp = path + ".xfade.tmp.ogg"
        if not encode(out, tmp):
            return key, "ffmpeg encode failed - source untouched", info
        # RE-READ WHAT WE ARE ABOUT TO SHIP. Everything above measured the
        # in-memory array; ffmpeg's exit code is not evidence about the FILE.
        # A truncated or gutted encode returning 0 would replace the original
        # and every number reported here would describe the array instead —
        # verified upstream, destroyed downstream, nothing errors. Sibling
        # trim_loop_seams already re-reads its temp file before replacing;
        # this one shipped without it.
        ## The format assertion must come FIRST, because decode() below asks
        ## ffmpeg for SR/CH and would resample a respecced file back into
        ## agreement before any arm beneath it looks. Every one of them would
        ## then pass on a file that had been silently converted.
        enc_sr, enc_ch = probe(tmp)
        if (enc_sr, enc_ch) != (SR, CH):
            os.remove(tmp)
            return key, ("encoder changed the format: %d Hz/%dch in, %d Hz/%dch out"
                         " - source untouched" % (SR, CH, enc_sr, enc_ch)), info

        back = decode(tmp)
        why_enc = None
        if len(back) < SR:
            why_enc = "encoded file decodes to %.2fs" % (len(back) / SR)
        elif abs(len(back) / SR - len(out) / SR) > 0.5:
            why_enc = "encoded %.1fs but built %.1fs" % (len(back) / SR, len(out) / SR)
        elif db(back) < body_db - 12.0:
            why_enc = "encoded file is %.1f dB, body was %.1f - the encode gutted it" % (db(back), body_db)
        elif not (db(back[-SR:]) > body_db - SEAM_TOLERANCE_DB
                  and db(back[:SR]) > body_db - SEAM_TOLERANCE_DB):
            why_enc = "seam does not hold in the ENCODED file (%.1f / %.1f vs body %.1f)" % (
                db(back[-SR:]), db(back[:SR]), body_db)
        if why_enc:
            os.remove(tmp)
            return key, "%s - source untouched" % why_enc, info
        os.replace(tmp, path)
    return key, None, info


def selftest():
    """Pure: click tracks synthesised in memory. No file opened, no subprocess, nothing written."""
    sr = 24000
    period = 0.5
    n = int(16.0 * sr)
    y = np.zeros(n)
    burst_n = int(0.03 * sr)
    burst = np.random.default_rng(7).standard_normal(burst_n) * np.exp(-np.linspace(0, 8, burst_n))
    t = 0.1
    while t + 0.03 < 16.0:
        i = int(t * sr)
        y[i:i + burst_n] += burst
        t += period
    y += 0.05 * np.sin(2 * np.pi * 110 * np.arange(n) / sr)
    fails = []
    p = beat_period(y, sr)
    if p is None or abs(p - period) > 0.002:
        fails.append("beat_period read %s s on a 0.500 s click track" % p)
    xf = int(2.0 * sr)
    on = fold_offset_ms(y, int(14.0 * sr), xf, sr)
    off = fold_offset_ms(y, int(14.1 * sr), xf, sr)
    if on is None or abs(on) > FOLD_OFFBEAT_MS:
        fails.append("a fold 24 beats in read %s ms off (must be on the beat)" % on)
    if off is None or abs(off) <= FOLD_OFFBEAT_MS:
        fails.append("a fold 24.2 beats in read %s ms off (must be refused: ~100 ms)" % off)
    ## An ending on a full-level hit: ring_loop must keep every sample's worth of sound and join on the next one.
    end = int(14.0 * sr)
    rung = ring_loop(y, end)
    tail = len(y) - end - int(RING_FADE_S * SR)
    if len(rung) != end or not np.allclose(rung[:tail] - y[:tail], y[end:end + tail]):
        fails.append("ring_loop lost part of the ending, or changed the length")
    if not np.array_equal(rung[len(y) - end:], y[len(y) - end:end]):
        fails.append("ring_loop touched the body past the ring")
    for f in fails:
        print("SELFTEST FAIL:", f)
    print("selftest: beat %.4f s, on-grid fold %+.1f ms, off-grid fold %+.1f ms -> %s"
          % (p or -1, on if on is not None else float("nan"), off if off is not None else float("nan"),
             "ok" if not fails else "FAILED"))
    return 0 if not fails else 1


def main():
    if "--selftest" in sys.argv:
        sys.exit(selftest())
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", action="append", default=[],
                    help="track key; repeatable. Default: every looping bed that needs it.")
    ap.add_argument("--xfade", type=float, default=DEFAULT_XFADE_S)
    ap.add_argument("--max-trim", type=float, default=3.0, metavar="DB",
                    help="largest uniform gain reduction to accept, in dB (default 3.0). "
                         "A hot master whose head and tail sum constructively can need more; "
                         "raising this makes the WHOLE track quieter, so it is a mix decision.")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--source", metavar="PATH", default=None,
                    help="decode this UNFOLDED master instead of the manifest's file (one --only)")
    ap.add_argument("--body-end", type=float, default=None, metavar="S",
                    help="cut the body exactly here, in seconds; pick a bar line so the fold is on the beat")
    ap.add_argument("--ring", action="store_true",
                    help="with --body-end: loop there and let the rest ring over the head, instead of a fold")
    ap.add_argument("--preview", metavar="DIR", nargs="?", const="tmp/loop_preview",
                    default=None, help="write before/after wrap audio for listening")
    args = ap.parse_args()

    if not os.path.exists(MANIFEST):
        sys.exit("run from the repo root: %s not found" % MANIFEST)
    doc = json.load(open(MANIFEST, encoding="utf-8"),
                    object_pairs_hook=collections.OrderedDict)
    tracks = doc["tracks"]

    keys = args.only or [k for k, v in tracks.items() if v.get("loop") and v.get("file")]
    if (args.source or args.body_end) and len(args.only) != 1:
        sys.exit("--source and --body-end describe ONE track: pass exactly one --only")
    if args.ring and not args.body_end:
        sys.exit("--ring needs --body-end: the beat to loop on is read off the track, not searched for")
    missing = [k for k in keys if k not in tracks]
    if missing:
        sys.exit("not in the manifest: %s" % ", ".join(missing))

    print("%-30s %8s %8s %7s  %s" % ("track", "before", "after", "cut", "seam out/in vs body"))
    changed, refused, skipped = [], [], []
    for key in keys:
        path = tracks[key].get("file", "")
        if not path or not os.path.exists(path):
            continue
        k, why, info = process(key, path, args.xfade, args.apply, args.preview, args.max_trim,
                               args.source, args.body_end, args.ring)
        if why:
            if why.startswith("SKIP "):
                skipped.append(key)
                if args.only:
                    print("%-30s skipped: %s" % (key, why[5:]))
                continue
            print("%-30s REFUSED: %s" % (key, why))
            refused.append(key)
            continue
        print("%-30s %7.1fs %7.1fs %6.1fs  %+.1f / %+.1f dB (was %+.1f)%s" % (
            key, info["dur_before"], info["dur_after"], info["cut"],
            info["seam_out"] - info["body_db"], info["seam_in"] - info["body_db"],
            info["tail_before"] - info["body_db"],
            "  [trim %.2f dB]" % info["gain_db"] if info["gain_db"] else ""))
        if info["intro_delta"] > 6.0:
            print("%-30s   ⚠ INTRO is %+.1f dB louder — this piece opens quietly on purpose; "
                  "the fold mixes the tail into it. Heard on entering the area, not on the loop. "
                  "A shorter --xfade bleeds in less." % ("", info["intro_delta"]))
        if args.apply:
            tracks[key]["duration"] = round(info["dur_after"], 1)
            changed.append(key)

    if args.apply and changed:
        with io.open(MANIFEST, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
        print("\n  rewrote %d file(s) and their manifest durations" % len(changed))
    elif not args.apply:
        print("\n  dry run - nothing written. Pass --apply.")
    if skipped:
        print("  skipped %d (already loop cleanly)" % len(skipped))
    if refused:
        print("  refused %d: %s" % (len(refused), ", ".join(refused)))

    # EXIT CODE. This used to be a bare `return 0`, so asking for a specific
    # track, being refused, and exiting SUCCESS were the same thing — a gate
    # built on it would read a refusal as a fix. Sibling trim_loop_seams
    # already returned 2 for the same case, which made the inconsistency a
    # trap rather than a quirk.
    #
    # SKIP and REFUSE are NOT the same and the first version of this fix
    # conflated them: with the entry gate in place a bare --apply skips ~142
    # healthy tracks, and counting those as failures reports a RED on a
    # perfectly clean corpus. A skip means "does not need work"; a refusal
    # means "needs work and I could not". Only the second is a failure.
    if args.only:
        denied = [k for k in refused if k in args.only]
        if denied:
            print("  EXIT 1: named target(s) needed work and were not fixed: %s" % ", ".join(denied))
            return 1
    if args.apply and refused:
        print("  EXIT 1: %d track(s) needed work and failed during --apply" % len(refused))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
