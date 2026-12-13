#!/usr/bin/env python3
"""The Cave Rat King's counter, "Royal Spite" (struktured via cowir-main 25439/25451: make it "more obvious it's
devastating"; named for wounded-pride spite from a tiny king).

    python3 tools/gen_royal_spite.py <out.ogg>
    python3 tools/gen_royal_spite.py --selftest

The CONTACT cue, transient at sample 0: battle plays it on the hitstop callback (cowir-battle 25459), so the freeze
and the bite start together. The BITE: an incisor clack, a wet crunch over a falling 110 -> 45 Hz body and a 38 Hz
sub, the weight the shared `counter` thump lacks. The SPITE, entering under its tail: a sour royal brass blat, two
saws a minor second apart falling a fifth, under a short regalia jangle, the fanfare a king plays for himself when
he has been insulted. `windup()` is the tell (hiss, climbing chitters, an indignant squeal), kept here and NOT
shipped as a cue: it would need a wind-up call to play it. Levelled to a crit's loudness
(attack_hit_dagger_crit, -11.1 LUFS), not to the abilities (~-15.7): the heaviest single hit in the fight.
numpy synthesis at 44.1 kHz mono, one deterministic seed.

--selftest renders in memory and checks the shape. It opens no file and writes nothing.
"""
import re
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_sequence_beats import SR, N, at, env, hp, lp, mix, sweep, t  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402

SEED = 6011
TARGET_LUFS = -11.1
WINDUP_S = 0.18         # the optional tell's length
SPITE_AT = 0.06         # the blat enters under the bite's tail
PEAK_CEILING = 10 ** (-6.0 / 20)   # gen_bolt_cues' measured encode overshoot margin for a dense short cue


def windup(rng):
    """The tell, NOT shipped as a cue yet: breath hiss under three climbing chitters bending into an indignant squeal.
    battle plays the contact cue at contact (cowir-battle 25459), so this exists for a wind-up call if one is wired."""
    n_in = N(WINDUP_S)
    rise = np.linspace(0, 1, n_in)
    hiss = hp(lp(rng.standard_normal(n_in), 2500 + 5000 * rise), 1200) * rise ** 2 * .25
    chit = np.zeros(n_in)
    for i, (when, f) in enumerate(((.02, 2600), (.07, 3100), (.115, 3700))):
        d = .035
        c = np.sin(2 * np.pi * np.cumsum(np.full(N(d), f) * (1 + .25 * np.sin(2 * np.pi * 70 * t(d)))) / SR)
        c *= env(N(d), .002, 6) * (.22 + .06 * i)
        chit[N(when):N(when) + len(c)] += c[:n_in - N(when)]
    sq = sweep(3700, 7400, .05) * env(N(.05), .003, 3) * .3
    return mix(hiss + chit, at(sq, WINDUP_S - .055))[:n_in]


def royal_spite(rng):
    """The contact cue. The bite's transient is sample 0: battle starts it on the hitstop callback, freeze and sound together."""
    ## The bite: incisors clack (two bright clicks 12 ms apart), the crunch, the body.
    clack = mix(hp(rng.standard_normal(N(.006)), 4000) * env(N(.006), .0002, 12) * 1.4,
                at(hp(rng.standard_normal(N(.006)), 3500) * env(N(.006), .0002, 12) * 1.1, .012))
    crunch_n = N(.22)
    grit = lp(rng.standard_normal(crunch_n), 3200) * (rng.random(crunch_n) < .35)
    crunch = grit * env(crunch_n, .001, 5) * 1.1
    body = sweep(110, 45, .45) * env(N(.45), .001, 5) * 1.3
    sub = np.sin(2 * np.pi * 38 * t(.3)) * env(N(.3), .004, 6) * .8
    bite = mix(clack, at(crunch, .004), at(body, .002), at(sub, .002))
    ## The spite: a sour brass blat (saws a minor second apart, falling a fifth), then the regalia jangling.
    d = .55
    tt = t(d)
    fall = 2 ** (-(7 / 12) * np.clip(tt / .4, 0, 1))

    def saw(f0):
        ph = np.cumsum(f0 * fall) / SR
        return 2 * (ph % 1) - 1
    blat = lp(saw(196) + saw(196 * 2 ** (1 / 12)) * .9, 1800) * env(N(d), .015, 3.5) * .55
    jangle = np.zeros(N(.5))
    for k in range(6):
        when = .03 + .06 * k + rng.uniform(0, .02)
        f = rng.uniform(5200, 7600)
        r = t(.12)
        ring = (np.sin(2 * np.pi * f * r) + .4 * np.sin(2 * np.pi * f * 1.37 * r)) * np.exp(-r * 30) * .07
        s0 = N(when)
        jangle[s0:s0 + len(ring)] += ring[:len(jangle) - s0]
    return mix(bite, at(mix(blat, jangle), SPITE_AT))


def _wav(y, path):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())


def lufs(path):
    out = subprocess.run(["ffmpeg", "-nostdin", "-v", "info", "-i", str(path), "-filter_complex",
                          "ebur128=framelog=quiet", "-f", "null", "-"], capture_output=True, text=True).stderr
    m = re.search(r"I:\s*(-?[0-9.]+)\s*LUFS", out)
    return float(m.group(1)) if m else None


def render():
    y = royal_spite(np.random.default_rng(SEED)).astype(float)
    fade = N(.03)
    y[-fade:] *= np.linspace(1, 0, fade)
    y *= PEAK_CEILING / float(np.max(np.abs(y)))
    with scratch_file("probe.wav") as tmp:
        for _ in range(10):
            _wav(y, tmp)
            got = lufs(tmp)
            if got is None:
                raise SystemExit("REFUSING: the cue would not measure, so its level would be a guess")
            y *= 10 ** ((TARGET_LUFS - got) / 20)
            if np.max(np.abs(y)) > PEAK_CEILING:
                y = np.tanh(y / PEAK_CEILING) * PEAK_CEILING
    return y


def write(out):
    y = render()
    with scratch_file("cue.wav") as wav:
        _wav(y, wav)
        Path(out).parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
    print("wrote %s (%.2fs)" % (out, len(y) / SR))


def selftest():
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    y = royal_spite(np.random.default_rng(SEED))
    a = np.abs(y)
    chk("the transient is at the start: the loudest moment is within 15 ms of sample 0 (battle plays it AT contact)",
        np.argmax(a) < N(.015))
    chk("CONTROL: the cue is not a click, it rings past 0.5 s", a[N(.5):].max() > a.max() * 10 ** (-40 / 20))
    f = np.fft.rfftfreq(len(y), 1 / SR)
    spec = np.abs(np.fft.rfft(y))
    chk("the bite carries sub weight (< 120 Hz)", spec[(f > 30) & (f < 120)].sum() > .1 * spec.sum())
    tail = y[N(.25):N(.55)]
    tf = np.fft.rfftfreq(len(tail), 1 / SR)
    ts = np.abs(np.fft.rfft(tail)) ** 2   # POWER: magnitude sums overweight the broadband crunch/jangle floor
    chk("after the bite the blat carries the cue (energy mostly 120-1500 Hz)", ts[(tf > 120) & (tf < 1500)].sum() > .5 * ts.sum())
    peak = tf[np.argmax(ts * ((tf > 120) & (tf < 400)))]
    chk("the blat has fallen below its 196 Hz start by then (the deflation)", 120 < peak < 190)
    w = windup(np.random.default_rng(SEED))
    wf = np.fft.rfftfreq(len(w), 1 / SR)
    ws = np.abs(np.fft.rfft(w)) ** 2
    chk("CONTROL: the windup tell is NOT in the blat band (the blat arm measures the blat)", ws[(wf > 120) & (wf < 1500)].sum() < .5 * ws.sum())
    chk("short enough to sit under one hit (< 1.4 s)", len(y) < N(1.4))
    chk("deterministic: the same seed renders the same samples", np.array_equal(y, royal_spite(np.random.default_rng(SEED))))
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    if argv[:1] == ["--selftest"]:
        return selftest()
    if len(argv) == 1:
        write(argv[0])
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
