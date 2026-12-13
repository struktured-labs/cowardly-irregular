#!/usr/bin/env python3
"""Synthesise NES/Atari-era SFX for Cowardly Irregular.

ElevenLabs makes REALISTIC audio. struktured asked for a "rumbly atari noise similar to FF1 fire
but with our own twist" and rejected the generated fire as a "WHOOOOP" whose pitch was "not human
ear friendly" -- measured as a spectral centroid swelling 1.4k -> 4.8kHz, straight through the
band the ear is most sensitive in. Generation cannot reliably hit a chiptune target; synthesis
can, and it lets us pin the centroid by construction instead of rolling again.

FF1's fire is the NES noise channel with a falling period. Ours: that, plus a sub thump for the
rumble, bitcrushed for the era, with a short reversed pre-swell as the twist so it still reads as
magic being cast rather than an explosion.
"""
import argparse, math, subprocess, sys
from pathlib import Path
import numpy as np

SR = 44100


def _env(n, attack, decay, floor=0.0):
    a = max(1, int(attack * n))
    e = np.empty(n, dtype=np.float64)
    e[:a] = np.linspace(0.0, 1.0, a)
    e[a:] = np.linspace(1.0, floor, n - a) ** decay
    return e


def _sweep_lowpass(x, f_start, f_end, sr=SR):
    """One-pole lowpass whose cutoff glides start->end. Keeps the centroid falling, which is the
    whole point: a rising centroid is what the rejected sound did."""
    n = len(x)
    cutoff = np.linspace(f_start, f_end, n)
    alpha = 1.0 - np.exp(-2.0 * math.pi * cutoff / sr)
    y = np.empty(n)
    acc = 0.0
    for i in range(n):
        acc += alpha[i] * (x[i] - acc)
        y[i] = acc
    return y


def _bitcrush(x, bits, hold):
    """Quantise + sample-and-hold. This is the era grit; `hold` is the effective downsample."""
    levels = 2 ** bits
    q = np.round(x * (levels / 2 - 1)) / (levels / 2 - 1)
    if hold > 1:
        idx = (np.arange(len(q)) // hold) * hold
        q = q[np.clip(idx, 0, len(q) - 1)]
    return q


def fire(dur=0.90, seed=7):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR

    # Noise core: cutoff falls 1900 -> 170 Hz, so brightness DECAYS instead of swelling.
    noise = rng.uniform(-1.0, 1.0, n)
    core = _sweep_lowpass(noise, 1900.0, 170.0) * _env(n, 0.012, 2.2)

    # Sub thump: descending square, the "rumbly" half.
    f = np.linspace(96.0, 44.0, n)
    sub = np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.004, 3.4) * 0.55

    # FF1's fire stutters rather than sustaining — two extra noise hits, quieter and lower.
    body = core + sub
    for at, amp in ((0.26, 0.45), (0.46, 0.28)):
        k = int(at * n)
        seg = n - k
        h = _sweep_lowpass(rng.uniform(-1, 1, seg), 900.0, 130.0) * _env(seg, 0.006, 2.6) * amp
        body[k:] += h

    # Our twist: a short reversed swell in front, so it reads as a CAST, not a detonation.
    pre_n = int(0.16 * SR)
    pre = _sweep_lowpass(rng.uniform(-1, 1, pre_n), 700.0, 240.0)
    pre *= np.linspace(0.0, 0.5, pre_n) ** 2.0
    out = np.concatenate([pre, body])

    out = _bitcrush(out, bits=5, hold=4)          # 5-bit, ~11 kHz effective
    # Sample-and-hold aliases energy back above 4kHz -- authentic to the chip, but that band is
    # exactly what struktured rejected as "not human ear friendly". Real NES output went through an
    # analog lowpass on the way to the speaker; without one the crush undoes the falling sweep.
    out = _sweep_lowpass(out, 2600.0, 1500.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.85).astype(np.float32)


def fire_burst(dur=0.72, seed=11):
    """Rotation sibling: shorter, harder hit, no pre-swell. Same voice, different phrasing."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    core = _sweep_lowpass(rng.uniform(-1, 1, n), 2200.0, 150.0) * _env(n, 0.006, 2.8)
    f = np.linspace(110.0, 40.0, n)
    sub = np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.003, 3.8) * 0.62
    out = core + sub
    k = int(0.30 * n)
    seg = n - k
    out[k:] += _sweep_lowpass(rng.uniform(-1, 1, seg), 800.0, 120.0) * _env(seg, 0.005, 3.0) * 0.36
    out = _bitcrush(out, bits=4, hold=5)
    out = _sweep_lowpass(out, 2400.0, 1300.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.85).astype(np.float32)


def fire_roar(dur=1.15, seed=23):
    """Rotation sibling: longest, a sustained rumble with a slow crumble rather than a hit."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    core = _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 200.0) * _env(n, 0.055, 1.5)
    f = np.linspace(78.0, 48.0, n)
    sub = np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.02, 2.0) * 0.50
    out = core + sub
    for at, amp in ((0.34, 0.30), (0.58, 0.24), (0.78, 0.18)):
        k = int(at * n); seg = n - k
        out[k:] += _sweep_lowpass(rng.uniform(-1, 1, seg), 700.0, 110.0) * _env(seg, 0.008, 3.2) * amp
    out = _bitcrush(out, bits=5, hold=4)
    out = _sweep_lowpass(out, 2200.0, 1200.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.85).astype(np.float32)


# --- lightning -------------------------------------------------------------
# NES "Lit": a crack, a fast descending arc, and flicker. Brighter than fire by design, but the
# cutoff still FALLS -- the shipped ones climbed 3.0x and that climb is what reads as a whoop.

def _zap(n, rng, hi, lo, decay, arc_hi, arc_lo, amp=1.0):
    core = _sweep_lowpass(rng.uniform(-1, 1, n), hi, lo) * _env(n, 0.002, decay)
    f = np.linspace(arc_hi, arc_lo, n)
    arc = np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.001, decay * 1.4) * 0.4
    return (core + arc) * amp


def lightning(dur=0.85, seed=31):
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _zap(n, rng, 3200.0, 260.0, 2.6, 620.0, 90.0)
    for at, amp in ((0.16, 0.55), (0.27, 0.40), (0.44, 0.26)):   # flicker
        k = int(at * n); seg = n - k
        out[k:] += _zap(seg, rng, 2200.0, 200.0, 3.2, 480.0, 80.0, amp)
    out = _bitcrush(out, bits=4, hold=4)
    out = _sweep_lowpass(out, 3000.0, 1500.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


def lightning_snap(dur=0.55, seed=37):
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _zap(n, rng, 3600.0, 300.0, 3.4, 700.0, 110.0)
    k = int(0.22 * n); out[k:] += _zap(n - k, rng, 2400.0, 220.0, 3.8, 520.0, 90.0, 0.42)
    out = _bitcrush(out, bits=4, hold=5)
    out = _sweep_lowpass(out, 2800.0, 1400.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


def lightning_chain(dur=1.10, seed=41):
    """Longest: several arcs walking away, for chain_lightning."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _zap(n, rng, 2800.0, 240.0, 2.4, 560.0, 90.0)
    for at, amp in ((0.20, 0.52), (0.38, 0.42), (0.56, 0.32), (0.74, 0.22)):
        k = int(at * n); out[k:] += _zap(n - k, rng, 2000.0, 190.0, 3.4, 440.0, 80.0, amp)
    out = _bitcrush(out, bits=5, hold=4)
    out = _sweep_lowpass(out, 2600.0, 1300.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


# --- ice -------------------------------------------------------------------
# Brittle, not piercing. The shipped v3 peaked at 5401 Hz -- a sustained tone right in the ear's
# sore spot. Here the shards are SHORT and the body decays fast.

def _shard(n, rng, hi, lo, decay):
    return _sweep_lowpass(rng.uniform(-1, 1, n), hi, lo) * _env(n, 0.001, decay)


def ice(dur=0.95, seed=53):
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _shard(n, rng, 2600.0, 300.0, 2.2) * 0.8
    f = np.linspace(430.0, 150.0, n)
    out += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.006, 2.8) * 0.45
    for at, amp in ((0.22, 0.5), (0.36, 0.4), (0.52, 0.3), (0.68, 0.2)):   # cracking
        k = int(at * n); out[k:] += _shard(n - k, rng, 1900.0, 260.0, 4.0) * amp
    out = _bitcrush(out, bits=5, hold=4)
    out = _sweep_lowpass(out, 2500.0, 1300.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


def ice_shatter(dur=0.70, seed=59):
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _shard(n, rng, 3000.0, 320.0, 3.0) * 0.85
    for at, amp in ((0.10, 0.6), (0.20, 0.5), (0.32, 0.4), (0.46, 0.3), (0.62, 0.2)):
        k = int(at * n); out[k:] += _shard(n - k, rng, 2200.0, 280.0, 4.4) * amp
    out = _bitcrush(out, bits=4, hold=5)
    out = _sweep_lowpass(out, 2400.0, 1250.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


def ice_freeze(dur=1.20, seed=61):
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _shard(n, rng, 2000.0, 220.0, 1.6) * 0.8
    f = np.linspace(300.0, 110.0, n)
    out += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.05, 1.8) * 0.5
    for at, amp in ((0.40, 0.34), (0.62, 0.26), (0.80, 0.18)):
        k = int(at * n); out[k:] += _shard(n - k, rng, 1600.0, 220.0, 4.0) * amp
    out = _bitcrush(out, bits=5, hold=4)
    out = _sweep_lowpass(out, 2200.0, 1100.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


# --- dark ------------------------------------------------------------------
def dark(dur=1.25, seed=71):
    """Low and menacing. Dissonant pair walking down; body kept, unlike the hiss take."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 1100.0, 130.0) * _env(n, 0.04, 1.7) * 0.75
    for f0, f1, amp in ((150.0, 62.0, 0.5), (212.0, 88.0, 0.34)):   # tritone-ish, unresolved
        f = np.linspace(f0, f1, n)
        out += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.03, 2.2) * amp
    for at, amp in ((0.44, 0.26), (0.68, 0.18)):
        k = int(at * n); seg = n - k
        out[k:] += _sweep_lowpass(rng.uniform(-1, 1, seg), 700.0, 110.0) * _env(seg, 0.01, 3.0) * amp
    out = _bitcrush(out, bits=5, hold=5)
    out = _sweep_lowpass(out, 1800.0, 900.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.85).astype(np.float32)


def shadow_strike(dur=1.05, seed=83):
    """Formation special. struktured: dark/shadow should be WILDER — which means low and heavy,
    not bright. The shipped one ran 186 -> 6214 Hz (33.4x), i.e. it got THINNER as it landed."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    # A held breath, then the drop. Brightness falls the whole way.
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 900.0, 90.0) * _env(n, 0.10, 1.5) * 0.7
    for f0, f1, amp in ((120.0, 38.0, 0.60), (178.0, 55.0, 0.34)):
        f = np.linspace(f0, f1, n)
        out += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.06, 1.9) * amp
    k = int(0.34 * n); seg = n - k          # the strike itself: heavy, low, no glint
    out[k:] += _sweep_lowpass(rng.uniform(-1, 1, seg), 1400.0, 70.0) * _env(seg, 0.002, 2.4) * 0.95
    f = np.linspace(70.0, 30.0, seg)
    out[k:] += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(seg, 0.001, 2.8) * 0.55
    out = _bitcrush(out, bits=5, hold=5)
    out = _sweep_lowpass(out, 1600.0, 700.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.88).astype(np.float32)


def strike_dark_hit(dur=0.20, seed=97):
    """Impact voice. The shipped one swept 2670 -> 144 Hz in 170ms — a downward glide, which is a
    whoop by ear even though it FALLS. An impact should land, not slide."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    body = _sweep_lowpass(rng.uniform(-1, 1, n), 420.0, 260.0) * _env(n, 0.002, 3.0) * 0.9
    f = np.full(n, 74.0)                      # held, not glided
    body += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.001, 3.6) * 0.65
    body += _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 1100.0) * _env(n, 0.0008, 9.0) * 0.35
    out = _bitcrush(body, bits=5, hold=4)
    out = _sweep_lowpass(out, 1500.0, 1100.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.9).astype(np.float32)


def strike_lightning_hit(dur=0.16, seed=101):
    """Impact voice. Shipped: 3495 -> 947 Hz in 90ms. Same downward slide; make it a crack."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    body = _sweep_lowpass(rng.uniform(-1, 1, n), 2600.0, 1900.0) * _env(n, 0.0006, 5.0) * 0.95
    f = np.full(n, 138.0)
    body += np.sign(np.sin(2 * math.pi * np.cumsum(f) / SR)) * _env(n, 0.001, 4.2) * 0.5
    out = _bitcrush(body, bits=4, hold=4)
    out = _sweep_lowpass(out, 2400.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.9).astype(np.float32)


def _flat_tone(n, f, decay, amp=1.0, duty=0.5):
    ph = (np.cumsum(np.full(n, f)) / SR) % 1.0
    return (np.where(ph < duty, 1.0, -1.0)) * _env(n, 0.002, decay) * amp


def ui_confirm(dur=0.42, seed=113):
    """purchase_complete. Was 2756 -> 446 Hz (6.2x) — a descending glide, i.e. a whoop.
    A confirm should be two HELD steps, not a slide."""
    rng = np.random.default_rng(seed); n = int(SR * dur); h = n // 2
    out = np.zeros(n)
    out[:h] += _flat_tone(h, 523.0, 3.0, 0.7)          # C5, held
    out[h:] += _flat_tone(n - h, 784.0, 2.6, 0.75)     # G5, held — up a fifth, no glide between
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1400.0, 1200.0) * _env(n, 0.001, 6.0) * 0.18
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1900.0, 1700.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.8).astype(np.float32)


def ui_open(dur=0.55, seed=127):
    """autobattle_open. Was 3133 -> 1185 (2.6x). Held two-note open, no sweep."""
    rng = np.random.default_rng(seed); n = int(SR * dur); h = int(n * 0.45)
    out = np.zeros(n)
    out[:h] += _flat_tone(h, 392.0, 3.2, 0.65)
    out[h:] += _flat_tone(n - h, 587.0, 2.4, 0.7)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1200.0, 1000.0) * _env(n, 0.001, 7.0) * 0.15
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1800.0, 1600.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.78).astype(np.float32)


def portal_hum(dur=2.0, seed=131):
    """portal_activate. Was 4347 -> 1581 (2.7x). A portal should HOLD, not descend away."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _flat_tone(n, 196.0, 0.9, 0.55) + _flat_tone(n, 294.0, 1.0, 0.35)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 1300.0) * _env(n, 0.25, 1.1) * 0.45
    trem = 1.0 + 0.18 * np.sin(2 * math.pi * 7.0 * np.arange(n) / SR)
    out *= trem
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1900.0, 1700.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.82).astype(np.float32)


def scythe_crit(dur=1.10, seed=137):
    """attack_hit_piano_scythe_crit. Was 4357 -> 1127 over 3.5s (3.9x) — a long descending wail.
    A crit should hit and stop."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 2100.0, 1700.0) * _env(n, 0.001, 3.4) * 0.95
    out += _flat_tone(n, 147.0, 3.0, 0.55)
    k = int(0.14 * n); out[k:] += _flat_tone(n - k, 220.0, 3.4, 0.4)
    out = _bitcrush(out, bits=4, hold=4); out = _sweep_lowpass(out, 2300.0, 2000.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.9).astype(np.float32)


def ui_toggle_on(dur=0.34, seed=149):
    """autobattle_on. Was 2276 -> 593 (3.8x) — a downward glide on a toggle he hits constantly."""
    n = int(SR * dur); h = n // 2
    out = np.zeros(n)
    out[:h] += _flat_tone(h, 440.0, 3.0, 0.7)
    out[h:] += _flat_tone(n - h, 660.0, 2.6, 0.72)
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1800.0, 1650.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.78).astype(np.float32)


def staff_hit(dur=0.30, seed=151):
    """attack_hit_staff — the Mage's weapon hit. Was 2427 -> 381 (6.4x)."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 1150.0) * _env(n, 0.001, 4.0) * 0.9
    out += _flat_tone(n, 165.0, 3.4, 0.5)
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1700.0, 1400.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.86).astype(np.float32)


def _held(n, f, decay, amp=1.0, duty=0.5, vib_hz=0.0, vib_cents=0.0):
    """A held pulse note. Vibrato is depth-limited in CENTS so the fundamental never GLIDES."""
    f_inst = np.full(n, float(f))
    if vib_hz > 0.0 and vib_cents > 0.0:
        f_inst = f_inst * (2.0 ** ((vib_cents / 1200.0) * np.sin(2 * math.pi * vib_hz * np.arange(n) / SR)))
    ph = (np.cumsum(f_inst) / SR) % 1.0
    return np.where(ph < duty, 1.0, -1.0) * _env(n, 0.004, decay) * amp


def _place(out, seg, start):
    end = min(len(out), start + len(seg))
    out[start:end] += seg[:end - start]


def song(dur=0.85, seed=163):
    """ability_song — bard's four songs (battle_hymn/lullaby/discord/inspiring_melody) had NO cue
    and fell through to ability_physical, a melee thump. A song has to read as MUSIC: three held
    triad steps on a reedy 25% pulse, vibrato on the sustain. Stepped, never slid — an arpeggio is
    discrete pitch, which is why it does not register as the whoop struktured rejected."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    step = int(n * 0.17)
    _place(out, _held(step, 523.25, 3.0, 0.55, duty=0.25), 0)                      # C5
    _place(out, _held(step, 659.25, 3.0, 0.55, duty=0.25), step)                   # E5
    tail = n - 2 * step
    _place(out, _held(tail, 783.99, 1.9, 0.60, duty=0.25, vib_hz=6.5, vib_cents=28.0), 2 * step)
    _place(out, _held(tail, 392.00, 1.7, 0.30, duty=0.5), 2 * step)                # G4 body under it
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2000.0, 1500.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.80).astype(np.float32)


def summon(dur=1.30, seed=167):
    """ability_summon — 7 summons incl. Bahamut/Ifrit/Shiva/Ramuh played the melee thump. Weight
    comes from a held low root+fifth drone and a noise swell, NOT from a descending glide."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _held(n, 65.41, 0.85, 0.75) + _held(n, 98.00, 0.95, 0.42) + _held(n, 130.81, 1.2, 0.26)
    swell = _sweep_lowpass(rng.uniform(-1, 1, n), 900.0, 700.0) * _env(n, 0.35, 1.3) * 0.5
    out += swell
    thump = np.zeros(n); k = int(SR * 0.16)
    thump[:k] = _held(k, 49.0, 2.2, 1.0)
    out += thump
    out *= 1.0 + 0.12 * np.sin(2 * math.pi * 5.5 * np.arange(n) / SR)
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1500.0, 1200.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.82).astype(np.float32)


def revive(dur=1.15, seed=173):
    """ability_revive — `raise` (Anima Reddita) is the one moment a dead party member comes back
    and it played a sword hit. Two held steps resolving into a major chord: low breath, then the
    triad arriving together. Fundamentals stay 260-520 Hz so it reads warm, not as the chirp that
    got the old cure cue rejected."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n); lead = int(n * 0.26)
    _place(out, _held(lead, 261.63, 2.4, 0.45, duty=0.5), 0)                        # C4 breath
    tail = n - lead
    for f, a in ((523.25, 0.42), (659.25, 0.34), (783.99, 0.28)):                   # C5-E5-G5, together
        _place(out, _held(tail, f, 1.5, a, duty=0.35, vib_hz=5.0, vib_cents=18.0), lead)
    _place(out, _held(tail, 130.81, 1.1, 0.30, duty=0.5), lead)                     # C3 under the chord
    shimmer = _sweep_lowpass(rng.uniform(-1, 1, n), 1600.0, 1400.0) * _env(n, 0.30, 2.2) * 0.13
    out += shimmer
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2100.0, 1700.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.78).astype(np.float32)


def poison(dur=1.00, seed=191):
    """ability_poison — 5 corrosive spells (acid_splash, acid_spray, corrode, dissolve,
    toxic_cloud) played the melee thump because no poison cue existed. Irregular low blips over a
    held hiss: corrosion is intermittent, not a swing. The hiss band is HELD, not swept."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 1400.0) * _env(n, 0.06, 1.4) * 0.42
    t = 0
    while t < n - int(SR * 0.05):                      # bubbles, irregular by construction
        k = int(SR * rng.uniform(0.03, 0.07))
        f = rng.uniform(70.0, 190.0)
        _place(out, _held(min(k, n - t), f, 3.4, 0.42, duty=0.25), t)
        t += k + int(SR * rng.uniform(0.02, 0.09))
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1700.0, 1500.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.80).astype(np.float32)


def earth(dur=0.95, seed=193):
    """ability_earth — root_bind and sandstorm played a sword. Weight without a glide: a low
    struck root, a stone-grit noise body and a second thud, all at held pitch."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    for start, f, a in ((0.0, 55.0, 0.85), (0.16, 41.2, 0.55), (0.34, 61.7, 0.40)):
        k = int(SR * 0.22); off = int(SR * start)
        _place(out, _held(min(k, n - off), f, 2.4, a), off)
    grit = _sweep_lowpass(rng.uniform(-1, 1, n), 800.0, 700.0) * _env(n, 0.02, 1.9) * 0.45
    out += grit
    out = _bitcrush(out, bits=5, hold=6); out = _sweep_lowpass(out, 1300.0, 1100.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.82).astype(np.float32)


def wind(dur=1.10, seed=197):
    """ability_wind — whirlwind. Wind is the easiest cue to accidentally build as a whoop, because
    the obvious synthesis IS a swept filter. This holds the band and gets motion from tremolo
    instead, so the brightness never travels."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _sweep_lowpass(rng.uniform(-1, 1, n), 1100.0, 1050.0) * _env(n, 0.22, 1.1)
    out *= 1.0 + 0.42 * np.sin(2 * math.pi * 9.0 * np.arange(n) / SR)   # gusting, not gliding
    out += _held(n, 146.8, 1.3, 0.22) * _env(n, 0.2, 1.2)
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1500.0, 1400.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.78).astype(np.float32)


def arcane(dur=0.90, seed=199):
    """ability_arcane — 28 magic spells declare NO element (call_stack, fork_bomb, null_reference,
    fourth_wall_break, phantom_wail...) so the element lookup found nothing and they thumped. A
    neutral non-elemental pulse: a held fifth with a bitcrushed shimmer. Deliberately NOT a glitch
    effect — two thirds of the 28 are the meta/system family and would suit one, but the other
    third are spectral or organic, and inventing an element the data does not declare is how a cue
    ends up lying about the ability."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = _held(n, 174.6, 1.5, 0.50) + _held(n, 261.6, 1.6, 0.38, duty=0.35)
    out += _held(n, 349.2, 1.9, 0.22, duty=0.25, vib_hz=5.5, vib_cents=22.0)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1900.0, 1700.0) * _env(n, 0.10, 2.4) * 0.20
    out = _bitcrush(out, bits=4, hold=5); out = _sweep_lowpass(out, 2000.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.80).astype(np.float32)
def riff(dur=0.55, seed=179):
    """ability_riff — the Bard's Free Move, which IS her attack. type=physical, so it resolved to
    ability_physical: a sword unsheathing. Its own shipped description is "a sour, clashing chord
    struck like a weapon", which the sword cue directly contradicts. Root + tritone + minor 2nd
    struck together with a noise transient — dissonant by construction, no glide."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    for f, a, d in ((220.00, 0.55, 2.6), (311.13, 0.45, 2.8), (233.08, 0.38, 3.0), (110.00, 0.40, 2.2)):
        stagger = int(SR * rng.uniform(0.0, 0.012))          # a strum, not a keyboard chord
        _place(out, _held(n - stagger, f, d, a, duty=0.35), stagger)
    k = int(SR * 0.05)
    out[:k] += _sweep_lowpass(rng.uniform(-1, 1, k), 2600.0, 1800.0) * _env(k, 0.001, 5.0) * 0.55
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2200.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.84).astype(np.float32)


def mp_restore(dur=0.70, seed=211):
    """ability_mp_restore — pray (Cleric free move) and channel (Mage free move) played the SWORD.
    Deliberately not ability_heal: that cue is the angelic HP restore, and MP returning should read
    as a quieter, more inward replenish. A low intake pulse, then two held bells a fourth apart."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    k = int(SR * 0.09)
    _place(out, _held(k, 98.0, 3.0, 0.40), 0)                                    # intake
    body = n - k
    _place(out, _held(body, 523.25, 2.0, 0.36, duty=0.35, vib_hz=5.0, vib_cents=16.0), k)
    _place(out, _held(body, 698.46, 2.2, 0.28, duty=0.25, vib_hz=5.0, vib_cents=16.0), k)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1700.0, 1500.0) * _env(n, 0.14, 3.0) * 0.11
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2000.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.74).astype(np.float32)


def escape_run(dur=1.12, seed=503):
    """A SUCCESSFUL escape only (struktured via cowir-main 23483; ability_flee is the ATTEMPT, so a failed flee stays
    that alone). Timed to cowir-adhoc 23522's sprint, wall clock: member k (0-4) hops at 0.12*k s, then sprints off
    for 0.45 s. So five scampers start 0.12 s apart, each a hop plus quick light footfalls getting quieter as they
    leave, under a rising-then-falling whoosh of the party clearing out, done by ~1.1 s."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    out = np.zeros(n)
    for k in range(5):
        t0 = 0.12 * k
        hop = _held(int(SR * 0.05), 196.0 * (1.0 + 0.06 * k), 3.0, 0.45, duty=0.25)      # the startled hop
        _place(out, hop, int(SR * t0))
        for j in range(5):                                                                  # the sprint: 5 steps in 0.45 s
            tt = t0 + 0.12 + j * 0.085
            m = int(SR * 0.045)
            step = _sweep_lowpass(rng.uniform(-1, 1, m), 2400.0 - 120.0 * k, 900.0) * _env(m, 0.002, 1.8)
            step += _held(m, 110.0 - 6.0 * k, 3.0, 0.5, duty=0.5)
            step = step * (0.75 - 0.12 * j) * (1.0 if j % 2 == 0 else 0.8)
            _place(out, step, int(SR * tt))
    t = np.arange(n) / SR
    whoosh_env = np.clip(t / 0.35, 0, 1) * np.clip((1.05 - t) / 0.45, 0, 1)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 700.0, 3000.0) * whoosh_env * 0.38
    out = _bitcrush(out, bits=6, hold=2)
    ## Soft-saturate: sparse footfall peaks set the level and left the body ~6 dB under ability_flee.
    out = np.tanh(2.6 * out / max(np.max(np.abs(out)), 1e-9))
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.57).astype(np.float32)   # ~-17 dB rms: a step under the attempt cue (-14.2) it follows


def flee(dur=0.48, seed=223):
    """ability_flee — the Rogue's escape, type=escape, the last type with no arm. Three DISCRETE
    descending blips (a scamper) plus a scuff. Stepped, never slid: a descending slide is a whoop
    in the other direction, which is the blind spot that let struktured hear it a fourth time."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    step = int(n * 0.20)
    for i, f in enumerate((659.25, 493.88, 392.00)):
        _place(out, _held(step, f, 3.2, 0.50, duty=0.25), i * step)
    scuff = _sweep_lowpass(rng.uniform(-1, 1, n), 1300.0, 1200.0) * _env(n, 0.02, 3.4) * 0.30
    out += scuff
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1800.0, 1600.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.78).astype(np.float32)


def cure(dur=0.60, seed=227):
    """status_cured — using an Antidote/Eye Drops/Echo Herb was SILENT. Distinct from the status_*
    cues, which announce an affliction ARRIVING; this is one leaving. A short noise wash that
    settles onto a clean held fifth: the wash is the affliction clearing, the fifth is what is left."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    wash = _sweep_lowpass(rng.uniform(-1, 1, n), 1500.0, 1400.0) * _env(n, 0.01, 5.0) * 0.34
    out = wash
    tail = int(n * 0.62); off = n - tail
    _place(out, _held(tail, 587.33, 2.2, 0.42, duty=0.35), off)
    _place(out, _held(tail, 880.00, 2.4, 0.26, duty=0.25), off)
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2000.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.76).astype(np.float32)


def _flourish(level, seed):
    """ONE sound getting more committed — advance_flourish_2..5. Parameterised rather than five
    separate voices ON PURPOSE: cowir-battle's brief is that the family must read as escalation, and
    five hand-authored cues drift into five different sounds. Everything scales off `level`, and the
    4->5 step is the largest by construction because the visuals put their biggest jump there.
    """
    rng = np.random.default_rng(seed)
    # 5 is the discontinuity, not the next increment: longer, an octave lower root, extra voice.
    dur = {2: 0.34, 3: 0.42, 4: 0.52, 5: 0.78}[level]
    n = int(SR * dur)
    root = {2: 261.63, 3: 293.66, 4: 329.63, 5: 174.61}[level]
    voices = {2: 2, 3: 3, 4: 4, 5: 6}[level]
    out = np.zeros(n)
    # stacked HELD steps, one per queued action — you hear the bank filling
    step = int(n / (voices + 1))
    for i in range(voices):
        f = root * (1.0 + 0.25 * i)
        amp = 0.30 + 0.05 * i
        off = i * step
        _place(out, _held(n - off, f, 2.4, amp, duty=0.3 if i % 2 else 0.5), off)
    sub = {2: 0.10, 3: 0.16, 4: 0.24, 5: 0.55}[level]
    out += _held(n, root * 0.5, 1.6, sub)
    grit = {2: 0.06, 3: 0.09, 4: 0.13, 5: 0.30}[level]
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1400.0, 1200.0) * _env(n, 0.02, 2.2) * grit
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1900.0, 1600.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * {2: 0.62, 3: 0.70, 4: 0.78, 5: 0.92}[level]).astype(np.float32)


def advance_flourish_2(dur=0.0, seed=307): return _flourish(2, seed)
def advance_flourish_3(dur=0.0, seed=311): return _flourish(3, seed)
def advance_flourish_4(dur=0.0, seed=313): return _flourish(4, seed)
def advance_flourish_5(dur=0.0, seed=317): return _flourish(5, seed)


def menu_force_queue(dur=0.30, seed=443):
    """The THIRD press on an MP-short row (struktured via cowir-main 23445: "screw you computer, I'm doing it
    anyhow"). Accepted, but over an objection: a two-note accept chime pushed THROUGH a short refusal buzz, then a
    firm low stamp. Distinct from menu_select (a clean chime) and menu_error (the buzz alone)."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    out = np.zeros(n)
    _place(out, _held(int(SR * 0.09), 110.0, 1.4, 0.55, duty=0.5), 0)                  # the objection: a short buzz
    _place(out, _held(int(SR * 0.09), 116.5, 1.4, 0.45, duty=0.25), 0)
    _place(out, _held(int(SR * 0.12), 784.0, 2.2, 0.60, duty=0.25), int(SR * 0.05))     # the chime pushes through it
    _place(out, _held(int(SR * 0.20), 1046.5, 2.6, 0.70, duty=0.25), int(SR * 0.11))
    stamp = _sweep_lowpass(rng.uniform(-1, 1, int(SR * 0.08)), 900.0, 200.0) * _env(int(SR * 0.08), 0.01, 3.0)
    _place(out, stamp * 0.8, int(SR * 0.11))                                             # and lands with a stamp
    _place(out, _held(int(SR * 0.10), 98.0, 3.0, 0.5, duty=0.5), int(SR * 0.11))
    out = _bitcrush(out, bits=6, hold=2); out = _sweep_lowpass(out, 4200.0, 3000.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.42).astype(np.float32)   # menu_select sits at -19 dB rms; this lands at ~-19


def cast_fizzle(dur=0.50, seed=449):
    """An MP-short cast that reaches execution still short (cowir-battle 23447/23448): the spell gathers and
    sputters out. A rising arcane tone that stalls and droops, crackles, and a deflating hiss whose filter
    falls. NOT corruption_misfire, which means the Corruption mechanic misfired a cast."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = np.where(t < 0.16, 330.0 + 900.0 * t, 474.0 * np.exp(-(t - 0.16) * 2.6))
    ph = np.cumsum(f) / SR
    tone = np.where((ph % 1.0) < 0.3, 1.0, -1.0) * _env(n, 0.05, 1.6) * 0.55
    crack = (rng.uniform(0, 1, n) > 0.9965).astype(float) * rng.uniform(-1, 1, n) * 0.9 * (t > 0.14)
    hiss = _sweep_lowpass(rng.uniform(-1, 1, n), 2600.0, 260.0) * _env(n, 0.25, 1.4) * 0.45
    out = tone + crack + hiss
    out = _bitcrush(out, bits=5, hold=3); out = _sweep_lowpass(out, 3000.0, 900.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.36).astype(np.float32)   # attack_miss sits at -16.6 dB rms; this lands at ~-16.6



def _enemy_flourish(level, seed):
    """An ENEMY Advance, enemy_advance_2..4 (the AI queues at most 4; struktured via cowir-main 23349: monsters must read as
    powering up, "escalating sounds"). Built from the SAME skeleton as _flourish so the rising shape
    is identical and only the colour differs, which is what makes it read as "theirs" rather than a
    new kind of event: a fourth lower (an octave down measured 89% under 250 Hz, inaudible on a laptop), a MINOR-THIRD/TRITONE stack instead of the
    party's major steps, a narrow nasal pulse, a slow menacing waver, more sub and grit, darker
    filter. Every step still adds one held voice, so the bank is heard filling.
    """
    rng = np.random.default_rng(seed)
    dur = {2: 0.34, 3: 0.42, 4: 0.52}[level]
    n = int(SR * dur)
    root = {2: 261.63, 3: 293.66, 4: 329.63}[level] * 2.0 ** (-5.0 / 12.0)
    ratios = [1.0, 6.0 / 5.0, math.sqrt(2.0), 8.0 / 5.0]
    voices = {2: 2, 3: 3, 4: 4}[level]
    out = np.zeros(n)
    step = int(n / (voices + 1))
    for i in range(voices):
        amp = 0.30 + 0.05 * i
        off = i * step
        _place(out, _held(n - off, root * ratios[i], 2.0, amp, duty=0.125 if i % 2 else 0.25,
                          vib_hz=5.0, vib_cents=18.0), off)
    sub = {2: 0.10, 3: 0.14, 4: 0.20}[level]
    out += _held(n, root * 0.5, 1.4, sub)
    grit = {2: 0.10, 3: 0.15, 4: 0.21}[level]
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 1600.0, 1100.0) * _env(n, 0.03, 1.8) * grit
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 2200.0, 1500.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * {2: 0.62, 3: 0.70, 4: 0.78}[level]).astype(np.float32)


def enemy_advance_2(dur=0.0, seed=401): return _enemy_flourish(2, seed)
def enemy_advance_3(dur=0.0, seed=409): return _enemy_flourish(3, seed)
def enemy_advance_4(dur=0.0, seed=419): return _enemy_flourish(4, seed)


def enemy_defer(dur=0.55, seed=431):
    """An ENEMY Defer: it HUNKERS. A falling stone grind, a muted armoured thunk + dull clank, and a low
    semitone-rub drone that fades, so the brace sounds like a threat waiting rather than the party's
    clean shield-plant (defer.ogg)."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    out = np.zeros(n)
    grind = _sweep_lowpass(rng.uniform(-1, 1, n), 1600.0, 420.0) * _env(n, 0.02, 2.6) * 0.55
    out += grind
    ## A dull mid CLANK on the brace: without it the cue lost 10 dB through a 200 Hz laptop highpass (party defer: 4.5).
    _place(out, _held(int(SR * 0.16), 660.0, 3.2, 0.95, duty=0.125), int(SR * 0.03))
    _place(out, _held(int(SR * 0.16), 934.0, 3.6, 0.60, duty=0.25), int(SR * 0.03))
    _place(out, _held(int(SR * 0.22), 82.0, 3.0, 0.55, duty=0.5), int(SR * 0.03))
    _place(out, _held(n - int(SR * 0.10), 98.0, 1.3, 0.20, duty=0.25), int(SR * 0.10))
    _place(out, _held(n - int(SR * 0.10), 103.8, 1.3, 0.17, duty=0.125), int(SR * 0.10))
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 2000.0, 900.0)
    ## Soft-saturate: the clank peak set the level and left the body ~5 dB under the party defer on a laptop.
    out = np.tanh(3.0 * out / max(np.max(np.abs(out)), 1e-9))
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.65).astype(np.float32)


def full_bank_unleash(dur=0.85, seed=331):
    """NOT a louder advance_flourish_5 — cowir-battle was right to flag that, and it is the same
    distinction as ability_mp_restore vs ability_heal. The flourish is the character WINDING UP; this
    is the bank EMPTYING, and they fire together. So: a hard struck downbeat that DISCHARGES —
    everything arrives at once instead of stacking, and it sits an octave below the flourish's root
    so the two occupy different space rather than competing."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    k = int(SR * 0.07)
    out[:k] += _sweep_lowpass(rng.uniform(-1, 1, k), 2400.0, 1600.0) * _env(k, 0.001, 4.0) * 0.62
    for f, a, d in ((87.31, 0.85, 1.5), (130.81, 0.50, 1.8), (174.61, 0.34, 2.2), (261.63, 0.22, 2.6)):
        out += _held(n, f, d, a)                       # struck TOGETHER, no stagger — a discharge
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1600.0, 1300.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.95).astype(np.float32)


def _press(level, seed):
    """advance_generic_2..5 — the press ladder for the 9 jobs with no per-job one, which repeated ONE
    flat arcade credit at every depth (struktured 2026-09-09 asked for a new sound at the 4th press).
    Deliberately NOT advance_flourish_*: that family is the wind-up at RESOLUTION, and reusing it
    while queueing would blur two moments. This is the credit REGISTERING, so it keeps the coin tick
    and adds a note per press. Discrete notes, never a slide; the top note is held so the late third
    is not the brightest. Escalation must not rest on pitch scaling — the manifest path adds +-5%
    random pitch, which is wider than any per-press step small enough to stay musical."""
    rng = np.random.default_rng(seed)
    dur = {1: 0.24, 2: 0.30, 3: 0.36, 4: 0.44, 5: 0.54}[level]
    n = int(SR * dur)
    out = np.zeros(n)
    k = int(SR * 0.016)                                            # the coin tick
    out[:k] += _sweep_lowpass(rng.uniform(-1, 1, k), 1800.0, 1500.0) * _env(k, 0.001, 5.0) * 0.45
    notes = [523.25, 659.25, 783.99, 987.77, 1046.50][:level]      # C5 E5 G5 B5 C6, one per press
    step = int(SR * 0.055)
    for i, f in enumerate(notes[:-1]):
        _place(out, _held(step, f, 3.0, 0.42, duty=0.5), k + i * step)
    tail_at = k + (len(notes) - 1) * step
    _place(out, _held(max(n - tail_at, step), notes[-1], 2.0, 0.46, duty=0.35), tail_at)
    out += _held(n, {1: 130.81, 2: 130.81, 3: 130.81, 4: 110.00, 5: 87.31}[level], 1.8,
                 {1: 0.12, 2: 0.18, 3: 0.26, 4: 0.34, 5: 0.46}[level])   # the bank filling underneath
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2000.0, 1700.0)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * {1: 0.42, 2: 0.55, 3: 0.69, 4: 0.83, 5: 0.98}[level]).astype(np.float32)


def advance_generic_1(dur=0.0, seed=397): return _press(1, seed)
def advance_generic_2(dur=0.0, seed=401): return _press(2, seed)
def advance_generic_3(dur=0.0, seed=409): return _press(3, seed)
def advance_generic_4(dur=0.0, seed=419): return _press(4, seed)
def advance_generic_5(dur=0.0, seed=421): return _press(5, seed)


def full_bank_charged(dur=0.62, seed=347):
    """5/5 reached WHILE QUEUEING — the bank's third moment, and not either of the other two:
    advance_flourish_5 is the wind-up at resolution, full_bank_unleash the discharge. This is the
    bank LOCKING FULL, so it HOLDS instead of stacking or striking. A latch click, then an open
    fifth with no third — it plays in the same frame as the job's own fifth rung, whose key nobody
    controls, and a missing third cannot clash with it. Tremolo is the shimmer of a held charge.
    Fundamentals stay under 1.1 kHz; the band he rejected is above that."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    k = int(SR * 0.025)                                                    # the latch
    out[:k] += _sweep_lowpass(rng.uniform(-1, 1, k), 2200.0, 1600.0) * _env(k, 0.001, 5.0) * 0.50
    _place(out, _held(int(SR * 0.09), 87.31, 2.8, 0.70), 0)                # F2 thud under it
    off = int(SR * 0.03); tail = n - off
    chord = np.zeros(tail)
    for f, a, duty in ((349.23, 0.42, 0.5), (523.25, 0.34, 0.35), (698.46, 0.24, 0.25)):   # F4 C5 F5
        chord += _held(tail, f, 1.5, a, duty=duty, vib_hz=5.0, vib_cents=12.0)
    chord *= 1.0 + 0.30 * np.sin(2 * math.pi * 8.0 * np.arange(tail) / SR)
    _place(out, chord, off)
    _place(out, _held(tail, 174.61, 1.3, 0.28), off)                       # F3 body
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 2100.0, 1800.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.84).astype(np.float32)


def advance_queue_full(dur=0.17, seed=349):
    """The REFUSED Advance press, at a full queue. It will be mashed: R used to commit at the limit,
    so every momentum press past five now lands here. Two held low blips a semitone apart, DOWN —
    a "no" — short enough that repeats at the per-key interval never smear into a drone. Stepped,
    never slid, and on the bank's F so it reads as the bank refusing, not a generic menu error."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n); h = int(n * 0.42)
    _place(out, _held(h, 185.00, 3.2, 0.62), 0)                            # F#3
    _place(out, _held(n - h, 174.61, 2.6, 0.66), h)                        # F3, a discrete step down
    _place(out, _held(n, 87.31, 2.4, 0.24), 0)                             # F2 weight, the family root
    k = int(SR * 0.012)
    out[:k] += _sweep_lowpass(rng.uniform(-1, 1, k), 1400.0, 1200.0) * _env(k, 0.001, 5.0) * 0.25
    out = _bitcrush(out, bits=5, hold=4); out = _sweep_lowpass(out, 1600.0, 1400.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.72).astype(np.float32)


_LETTER_NOTES = [783.99, 880.00, 1046.50, 1174.66, 1318.51, 1567.98, 1760.00]   # G5 A5 C6 D6 E6 G6 A6, pentatonic


def _victory_letter(k, seed):
    """victory_letter_1..7: one dry chip blip per VICTORY! letter as it lands (cowir-cutscenes 23487: landings 50 ms
    apart). SEVEN files rather than one cue re-pitched: SoundManager's per-key cooldown would swallow ticks 50 ms
    apart and its play calls take no pitch. Each rises a pentatonic step so the seventh leads into the slam, which
    voices the eighth letter. 35 ms, so ticks 50 ms apart never overlap."""
    rng = np.random.default_rng(seed)
    n = int(SR * 0.035)
    out = _held(n, _LETTER_NOTES[k - 1], 2.0, 1.0, duty=0.25)
    click = rng.uniform(-1, 1, int(SR * 0.004)) * np.linspace(1, 0, int(SR * 0.004)) * 0.6
    out[:len(click)] += click
    out = _bitcrush(out, bits=6, hold=2)
    out /= max(np.max(np.abs(out)), 1e-9)
    return (out * 0.42).astype(np.float32)


def victory_letter_1(dur=0.0, seed=461): return _victory_letter(1, seed)
def victory_letter_2(dur=0.0, seed=463): return _victory_letter(2, seed)
def victory_letter_3(dur=0.0, seed=467): return _victory_letter(3, seed)
def victory_letter_4(dur=0.0, seed=479): return _victory_letter(4, seed)
def victory_letter_5(dur=0.0, seed=487): return _victory_letter(5, seed)
def victory_letter_6(dur=0.0, seed=491): return _victory_letter(6, seed)
def victory_letter_7(dur=0.0, seed=499): return _victory_letter(7, seed)


def party_ko(dur=0.52, seed=241):
    """party_ko — a party member falling. The battle LOG closed this parity at tick 176 ("X has
    fallen!", matching _on_enemy_died's line); the AUDIO parity was never closed — an enemy death
    plays enemy_death on the dedicated death voice and an ally dropping played nothing at all.
    Mid-register and short on purpose: play_death lays its own thud under this on _sub_player, and
    the moment can repeat several times in one fight. Stepped, never slid — a descending slide is
    the whoop in the other direction (see flee)."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    step = int(n * 0.17)
    for i, f in enumerate((440.00, 349.23, 261.63)):
        _place(out, _held(step, f, 2.6, 0.52, duty=0.35), i * step)
    tail_at = 3 * step
    _place(out, _held(max(n - tail_at, step), 220.00, 1.9, 0.44, duty=0.5), tail_at)
    out += _sweep_lowpass(rng.uniform(-1, 1, n), 900.0, 700.0) * _env(n, 0.03, 4.2) * 0.22
    out = _bitcrush(out, bits=5, hold=5); out = _sweep_lowpass(out, 1600.0, 1400.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.72).astype(np.float32)


def muse_cameo(dur=0.95, seed=229):
    """muse_cameo — a Muse appearing (#502), for a Bard's petition and a music cameo alike. The
    banner had no sound at all. A quick plucked climb up a D major 7 (D5 F#5 A5 C#6 D6), each note
    a short harp-like decay, then the top D held with light vibrato under a high octave shimmer:
    something arriving, not an attack. Stepped, never slid, and low-passed under 2.4 kHz so the top
    notes ring without the bright band struktured rejected. Distinct from ability_song, which is a
    slower held C major triad on a reedy pulse."""
    rng = np.random.default_rng(seed); n = int(SR * dur)
    out = np.zeros(n)
    notes = (587.33, 739.99, 880.00, 1108.73)
    gap = int(SR * 0.055)
    for i, f in enumerate(notes):
        start = i * gap + int(SR * rng.uniform(0.0, 0.004))
        _place(out, _held(int(SR * 0.22), f, 4.5, 0.50, duty=0.30), start)
    top = len(notes) * gap
    tail = n - top
    _place(out, _held(tail, 1174.66, 1.6, 0.55, duty=0.30, vib_hz=5.5, vib_cents=18.0), top)
    _place(out, _held(tail, 587.33, 1.8, 0.28, duty=0.5), top)
    _place(out, _held(tail, 2349.32, 2.4, 0.10, duty=0.5), top)
    out = _bitcrush(out, bits=6, hold=3); out = _sweep_lowpass(out, 2400.0, 1700.0)
    out /= max(np.max(np.abs(out)), 1e-9); return (out * 0.80).astype(np.float32)


VOICES = {"ui_toggle_on": ui_toggle_on, "staff_hit": staff_hit, "ui_confirm": ui_confirm, "ui_open": ui_open, "portal_hum": portal_hum,
          "scythe_crit": scythe_crit, "strike_dark_hit": strike_dark_hit, "strike_lightning_hit": strike_lightning_hit,
          "shadow_strike": shadow_strike, "fire": fire, "fire_burst": fire_burst, "fire_roar": fire_roar,
          "lightning": lightning, "lightning_snap": lightning_snap, "lightning_chain": lightning_chain,
          "ice": ice, "ice_shatter": ice_shatter, "ice_freeze": ice_freeze,
          "dark": dark,
          "song": song, "summon": summon, "revive": revive, "riff": riff, "muse_cameo": muse_cameo,
          "poison": poison, "earth": earth, "wind": wind, "arcane": arcane,
          "mp_restore": mp_restore, "flee": flee, "cure": cure,
          "escape_run": escape_run,
          "advance_flourish_2": advance_flourish_2, "advance_flourish_3": advance_flourish_3,
          "advance_flourish_4": advance_flourish_4, "advance_flourish_5": advance_flourish_5,
          "enemy_advance_2": enemy_advance_2, "enemy_advance_3": enemy_advance_3,
          "enemy_advance_4": enemy_advance_4, "enemy_defer": enemy_defer,
          "full_bank_unleash": full_bank_unleash,
          "menu_force_queue": menu_force_queue, "cast_fizzle": cast_fizzle,
          "full_bank_charged": full_bank_charged, "advance_queue_full": advance_queue_full,
          "advance_generic_1": advance_generic_1,
          "advance_generic_2": advance_generic_2, "advance_generic_3": advance_generic_3,
          "advance_generic_4": advance_generic_4, "advance_generic_5": advance_generic_5,
          "party_ko": party_ko,
          "victory_letter_1": victory_letter_1, "victory_letter_2": victory_letter_2, "victory_letter_3": victory_letter_3, "victory_letter_4": victory_letter_4, "victory_letter_5": victory_letter_5, "victory_letter_6": victory_letter_6, "victory_letter_7": victory_letter_7}


def _refuse_if_degenerate(voice, y):
    """REFUSE to write near-silence. Every voice here ends with `out /= max(abs(out))` then a ~0.8
    scale, so a correct render ALWAYS peaks near -2 dBFS. A quiet result means the voice function
    produced garbage — an envelope that never opened, a filter that ate everything, a _place() that
    wrote past the buffer — and none of that raises. The .ogg would be written, imported, pinned by
    sha256 and shipped as a cue that plays nothing, which is indistinguishable from a cue nobody
    happens to trigger. Cheap to check at the one place that can still stop it.

    Thresholds are far below any correct output rather than tuned: measured across all 11 voices
    authored 2026-09-09, peak sits at -2.0 dBFS and the live fraction at 48-100%.
    """
    peak = float(np.max(np.abs(y))) if len(y) else 0.0
    peak_db = 20.0 * math.log10(peak + 1e-12)
    live = float((np.abs(y) > 10 ** (-60.0 / 20.0)).mean()) if len(y) else 0.0
    # ⛔ THE OTHER DIRECTION. This checked only "too quiet" — a one-sided test on a two-sided
    # quantity, which cowir-music named on 2026-09-10 after a signed wrap metric scored 19 dead-air
    # loops as BEST IN CORPUS: a blind direction is not a gap in coverage, it is a FALSE CLEAN.
    # A voice that saturates produces a clipped square wall, which is just as much a broken render
    # as silence and would have sailed through. Every voice here normalises then scales by <= 0.95,
    # so a correct render never pins the rail; >1% of samples at full scale means the maths ran away.
    clipped = float(np.mean(np.abs(y) >= 0.999)) if len(y) else 0.0
    if clipped > 0.01:
        raise SystemExit(
            "REFUSED to write %s: %.1f%% of samples are at full scale — the render is CLIPPED.\n"
            "Every voice normalises then scales by <= 0.95, so a correct one never pins the rail.\n"
            "Fix the voice; do NOT add a limiter here to hide it." % (voice, clipped * 100.0))
    if peak_db < -20.0 or live < 0.05:
        raise SystemExit(
            "REFUSED to write %s: peak %.1f dBFS, %.1f%% of samples above -60 dBFS.\n"
            "A correct render peaks near -2 dBFS — this voice produced near-silence. Fix the voice;\n"
            "do NOT lower this floor. Writing it would ship a cue that plays nothing and pin its\n"
            "sha256 in the whoop baseline as if it were real." % (voice, peak_db, live * 100.0))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("voice", choices=sorted(VOICES))
    ap.add_argument("out")
    ap.add_argument("--seed", type=int, default=7)
    a = ap.parse_args()
    y = VOICES[a.voice](seed=a.seed)
    _refuse_if_degenerate(a.voice, y)
    import wave
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from repo_scratch import scratch_file
    out = Path(a.out); out.parent.mkdir(parents=True, exist_ok=True)
    with scratch_file("cue.wav") as wav:
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis",
                        "-q:a", "4", "-ac", "1", str(out)], check=True)
    print("wrote %s (%.2fs, %d bytes)" % (out, len(y) / SR, out.stat().st_size))


if __name__ == "__main__":
    main()
