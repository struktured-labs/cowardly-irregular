#!/usr/bin/env python3
"""Render prerendered hero dialogue clips from cutscene (or any) dialogue JSON.

Looks up speakers the game already knows: the five party jobs and every
per-world name in data/job_world_names.json. The Fighter stays on
ElevenLabs Harry (struktured, 2026-10-29) — this tool never calls a paid
API and skips his lines, printing a count instead.

A later batch is the same command with more files:

  tools/render_dialogue_voice.py data/cutscenes/world1_prologue.json
  tools/render_dialogue_voice.py --list data/cutscenes/world1_prologue.json
  tools/render_dialogue_voice.py --apply data/cutscenes/world1_prologue.json \\
      data/cutscenes/world1_chapter1.json

Requires a running local Chatterbox server at http://127.0.0.1:8004
(~/projects/cowir-sfx/tmp/tts-server). This script does not start or
stop the server. Seed-sweeps, Whisper-checks, and levels to -16 LUFS,
matching the party-talks / Cheese It! recipe.

Missing clip at runtime is silent text; this tool only writes clips for
the lines it could render cleanly.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import shutil
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
TTS_URL = os.environ.get("COWIR_TTS_URL", "http://127.0.0.1:8004/v1/audio/speech")
WHISPER_PY = os.environ.get(
    "COWIR_WHISPER_PY",
    "/home/struktured/projects/cowir-sfx/tmp/bakeoff/chatterbox/.venv/bin/python",
)

# Per-voice delivery from cowir-sfx voice_tuning.json / data/voice_cast.json.
VOICE_META = {
    "cleric": {
        "voice": "cleric.wav",
        "speaker": "Cleric",
        "gender": "female",
        "exag": 0.5,
        "cfg": 0.5,
        "voice_attr": "Chatterbox clone of VCTK speaker p240 (Southern England, CC BY 4.0), voice_refs/cleric.wav",
    },
    "mage": {
        "voice": "mage.wav",
        "speaker": "Mage",
        "gender": "male",
        "exag": 0.8,
        "cfg": 0.3,
        "voice_attr": "Chatterbox clone of VCTK speaker p254 (Surrey, CC BY 4.0), voice_refs/mage.wav",
    },
    "rogue": {
        "voice": "rogue.wav",
        "speaker": "Rogue",
        "gender": "ambiguous",
        "exag": 0.55,
        "cfg": 0.4,
        "voice_attr": "Chatterbox clone of LibriTTS-R speaker 8224 (CC BY 4.0), reference +1.5 st, voice_refs/rogue.wav",
    },
    "bard": {
        "voice": "bard.wav",
        "speaker": "Bard",
        "gender": "female",
        "exag": 0.9,
        "cfg": 0.3,
        "voice_attr": "Chatterbox clone of LibriTTS-R speakers 3575 (+2.5 st) + 4507 blend (CC BY 4.0), voice_refs/bard.wav",
    },
}

# Fighter is intentionally absent: ElevenLabs Harry, no paid calls.
FIGHTER_JOB = "fighter"
PARTY_JOBS = ("fighter", "cleric", "mage", "rogue", "bard")
SEEDS = [42, 10, 7, 21, 100, 123, 3, 17, 99, 256, 1, 77, 8, 11, 2026]
# After the first take that passes, how many more seeds to try for a better one before keeping the best.
EXTRA_SEEDS_AFTER_PASS = 4
TARGET_LUFS = -16.0
# A party bark (no `line` field) sits at the party packs' level, which voice_level_trim keeps one class below the lines.
BARK_TARGET_LUFS = -18.0
BASE_DB = -4.0
PEAK_CEILING_DB = -1.0
# The game refuses a voice line whose per-line gain exceeds this (test_every_voice_line_lands_at_one_level).
MAX_GAIN_DB = 6.0
LEVEL_GUARD = "test/unit/test_every_voice_line_lands_at_one_level.gd"
# A take may play at most this far below TARGET_LUFS after the gain cap AND the peak ceiling (the boss lines' 1 LU bar).
LOUD_TOLERANCE_DB = 1.0
# Dialogue is longer than battle barks. Bounds scale with word count;
# these are hard caps so a runaway render cannot slip through.
MIN_SEC = 0.45
MAX_SEC = 18.0

_whisper_model = None


def load_party_speakers(repo: Path) -> dict[str, str]:
    """Lowercased speaker label -> job id (fighter/cleric/mage/rogue/bard)."""
    names: dict[str, str] = {}
    for job in PARTY_JOBS:
        names[job] = job
        names[job.replace("_", " ")] = job
    jobs_path = repo / "data" / "jobs.json"
    if jobs_path.exists():
        jobs = json.loads(jobs_path.read_text())
        for job, meta in jobs.items():
            if job in PARTY_JOBS and isinstance(meta, dict) and meta.get("name"):
                names[str(meta["name"]).strip().lower()] = job
    world_path = repo / "data" / "job_world_names.json"
    if world_path.exists():
        data = json.loads(world_path.read_text())
        for job, per in (data.get("jobs") or {}).items():
            if job not in PARTY_JOBS or not isinstance(per, dict):
                continue
            for _theme, label in per.items():
                if isinstance(label, str) and label.strip():
                    names[label.strip().lower()] = job
    return names


def party_job_for(speaker: str, names: dict[str, str]) -> str | None:
    s = (speaker or "").strip().lower()
    if not s:
        return None
    if s in names:
        return names[s]
    # "Cleric, something" / titled forms
    head = s.split(",", 1)[0].strip()
    return names.get(head)


def walk_speaker_text(obj, acc: list[tuple[str, str]]) -> None:
    if isinstance(obj, dict):
        if "speaker" in obj and "text" in obj and isinstance(obj.get("text"), str):
            acc.append((str(obj.get("speaker") or ""), obj["text"]))
        for v in obj.values():
            walk_speaker_text(v, acc)
    elif isinstance(obj, list):
        for v in obj:
            walk_speaker_text(v, acc)


def scene_slug(path: Path, repo: Path) -> str:
    try:
        rel = path.resolve().relative_to(repo.resolve())
    except ValueError:
        rel = path
    stem = Path(rel).stem
    slug = re.sub(r"[^a-z0-9]+", "_", stem.lower()).strip("_")
    return slug or "dialogue"


def _existing_max(sfx: dict, job: str) -> int:
    mx = 0
    prefix = f"hero_line_{job}_"
    for k in sfx:
        if k.startswith(prefix):
            try:
                mx = max(mx, int(k.rsplit("_", 1)[-1]))
            except ValueError:
                pass
    return mx


# --reword KEY=TEXT: a recorded hero line whose dialogue now says TEXT, re-taken under its own key.
REWORDS: dict = {}


def reworded(sfx: dict, rewords: dict) -> dict:
    """The manifest as a --reword run reads it: each reworded key's line and spoken are its new TEXT, so the dialogue saying TEXT resolves to that key."""
    return {**sfx, **{k: {**sfx[k], "line": t, "spoken": t} for k, t in rewords.items() if isinstance(sfx.get(k), dict)}}


def _manifest_sfx(repo: Path) -> dict:
    path = repo / "data" / "sfx_manifest.json"
    return reworded(json.loads(path.read_text()).get("sfx", {}) if path.exists() else {}, REWORDS)


# A re-cast replaces only the take; the line, its respelling and its description stay as recorded.
RECAST_FIELDS = ("source_sha", "seed", "whisper_heard", "whisper_score", "gain_db", "voice", "voice_gender", "model")


def recast_record(rec: dict, existing: str, sfx: dict, say: str = "") -> dict:
    """A line already recorded, set up to render again under its own key: its recorded respelling, or a new one from --say."""
    out = dict(rec)
    out["existing_key"] = existing
    out["recast"] = True
    out["index"] = int(existing.rsplit("_", 1)[-1])
    recorded = sfx.get(existing, {})
    if say:
        out["spoken"] = say
        out["respelled"] = True
    elif recorded.get("spoken"):
        out["spoken"] = recorded["spoken"]
    return out


def recast_entry(old: dict, new: dict, respelled: bool = False, reworded: bool = False) -> dict:
    """The recorded entry with only the take's own fields replaced, plus its respelling when --say gave a new one."""
    entry = dict(old)
    entry.update({k: new[k] for k in RECAST_FIELDS if k in new})
    if respelled or reworded:
        entry["spoken"] = new["spoken"]
    if reworded:
        entry["line"] = new["line"]
    return entry


def parse_say(items: list) -> dict:
    """--say KEY=TEXT, repeatable: the respelling the engine reads for a re-cast key. The line itself never changes."""
    out = {}
    for item in items or []:
        key, sep, text = item.partition("=")
        if not sep or not key.strip() or not text.strip():
            raise SystemExit(f"--say wants KEY=TEXT, got {item!r}")
        out[key.strip()] = text.strip()
    return out


def reword_keys(rewords: dict, recast: frozenset, sfx: dict) -> dict:
    """--reword's KEY=TEXT, refused unless KEY is a recorded hero line being re-cast."""
    bad = sorted(k for k in rewords if k not in recast or not k.startswith("hero_line_") or not isinstance(sfx.get(k), dict))
    if bad:
        raise SystemExit(f"--reword names keys that are not recorded hero lines being re-cast: {', '.join(bad)}")
    return rewords


def say_for_dialogue(say: dict, recast: frozenset, routed: set) -> dict:
    """Refuses a --say for a key not being re-cast; returns the ones left for the dialogue files (barks and boss lines took theirs)."""
    stray = sorted(set(say) - set(recast))
    if stray:
        raise SystemExit(f"--say names keys not being re-cast: {', '.join(stray)}")
    return {k: v for k, v in say.items() if k not in routed}


def _speaker_line(speaker: str, text: str) -> tuple[str, str]:
    return speaker.strip().lower(), _line_key(text)


def _recorded_lines(sfx: dict) -> dict:
    """Index once per batch, preserving manifest order and any rewording for this run."""
    lines = {}
    for k, e in sfx.items():
        if isinstance(e, dict) and "line" in e:
            lines.setdefault(_speaker_line(str(e.get("speaker", "")), str(e["line"])), k)
    return lines


def unvoiced_speakers(files: list, repo: Path) -> dict:
    """Speaker -> line count for every non-party speaker in these files: this tool voices only the party (bosses go by --boss-scenes)."""
    names = load_party_speakers(repo)
    out: dict = {}
    for path in files:
        lines: list = []
        walk_speaker_text(json.loads(Path(path).read_text()), lines)
        for speaker, text in lines:
            if speaker.strip() and not party_job_for(speaker, names) and not is_ellipsis_only(text):
                out[speaker.strip()] = out.get(speaker.strip(), 0) + 1
    return out


def unvoiced_note(who: dict) -> str:
    return (f"not voiced here: {sum(who.values())} line(s) from {', '.join(f'{k} x{n}' for k, n in sorted(who.items()))}"
            " (a boss goes by --boss-scenes; any other speaker stays text)") if who else ""


def _unvoiced_case() -> bool:
    """A Mage line, two Mail Carrier lines, a Busker (the steampunk Bard) and an Elder ellipsis: only the Mail Carrier is unvoiced."""
    with tempfile.TemporaryDirectory() as d:
        f = Path(d, "c.json")
        f.write_text(json.dumps({"steps": [{"speaker": "Mage", "text": "Hi."}, {"speaker": "Mail Carrier", "text": "Was that you?"},
                                           {"speaker": "Mail Carrier", "text": "Nothing."}, {"speaker": "Busker", "text": "La."},
                                           {"speaker": "Elder", "text": "..."}]}))
        return (unvoiced_speakers([f], REPO) == {"Mail Carrier": 2}
                and unvoiced_note({"Mail Carrier": 2}).startswith("not voiced here: 2 line(s) from Mail Carrier x2") and unvoiced_note({}) == "")


def extract_jobs(files: list[Path], repo: Path, recast: frozenset = frozenset(), say: dict = None) -> tuple[list[dict], list[dict]]:
    say = say or {}
    if set(say) - set(recast):
        raise SystemExit(f"--say names keys not being re-cast: {', '.join(sorted(set(say) - set(recast)))}")
    names = load_party_speakers(repo)
    sfx = _manifest_sfx(repo)
    recorded = _recorded_lines(sfx)
    seen: set[tuple[str, str]] = set()
    renderable: list[dict] = []
    skipped_fighter: list[dict] = []
    for path in files:
        data = json.loads(path.read_text())
        lines: list[tuple[str, str]] = []
        walk_speaker_text(data, lines)
        slug = scene_slug(path, repo)
        counts: dict[str, int] = {j: 0 for j in PARTY_JOBS}
        for speaker, text in lines:
            job = party_job_for(speaker, names)
            if not job:
                continue
            key = _speaker_line(speaker, text)
            if key in seen:
                continue
            seen.add(key)
            if is_ellipsis_only(text):
                continue
            # Unique by authored speaker tag + normalized text. speaks_as does
            # not alias Fighter↔Steamknight, so a different tag is a new entry.
            rec = {
                "job": job,
                "speaker": speaker.strip() or VOICE_META.get(job, {}).get("speaker", job),
                "text": text,
                "spoken": spoken_form(text),
                "file": str(path),
                "scene": slug,
                "cutscene_id": (data.get("id") if isinstance(data, dict) else None) or slug,
                "index": counts[job],  # 0-based appearance; key uses 1-based nnnn
            }
            counts[job] += 1
            if job == FIGHTER_JOB:
                if key not in recorded:
                    skipped_fighter.append(rec)
            else:
                renderable.append(rec)
    # Continue per-job nnnn from keys already in data/sfx_manifest.json so a
    # later batch (Phase 1b, etc.) does not collide with hero_line_<job>_0001.
    job_n = {j: _existing_max(sfx, j) for j in PARTY_JOBS}
    kept = []
    recasts = []
    for rec in renderable:
        existing = recorded.get(_speaker_line(rec["speaker"], rec["text"]))
        if existing and existing in recast:
            recasts.append(recast_record(rec, existing, sfx, say.get(existing, "")))
            continue
        if existing:
            rec["existing_key"] = existing
            rec["index"] = 0
            print(f"  skip existing {existing}: {rec['speaker']} {rec['text']!r}", flush=True)
            continue
        job_n[rec["job"]] += 1
        rec["index"] = job_n[rec["job"]]
        kept.append(rec)
    for rec in skipped_fighter:
        job_n[rec["job"]] += 1
        rec["index"] = job_n[rec["job"]]
    if recast:
        unknown = sorted(recast - {r["existing_key"] for r in recasts})
        if unknown:
            raise SystemExit(f"--recast names keys no given file speaks: {', '.join(unknown)}")
        return recasts, skipped_fighter
    return kept, skipped_fighter


def norm(s: str) -> str:
    s = s.lower()
    s = s.replace("...", " ").replace("…", " ")
    s = re.sub(r"[^a-z0-9\s]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


_ONES = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()


def int_words(n: int) -> str:
    """A whole number as Whisper's spelled form would read it ("forty seven"), without "and"."""
    if n < 20:
        return _ONES[n]
    if n < 100:
        return _TENS[n // 10] + ("" if n % 10 == 0 else " " + _ONES[n % 10])
    for size, name in ((10**9, "billion"), (10**6, "million"), (1000, "thousand"), (100, "hundred")):
        if n >= size:
            rest = n % size
            return int_words(n // size) + " " + name + ("" if rest == 0 else " " + int_words(rest))
    return str(n)


_ORDINAL_WORDS = {"one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth", "nine": "ninth", "twelve": "twelfth"}


def ordinal_words(n: int) -> str:
    """An ordinal as Whisper's spelled form would read it ("seven hundred forty third")."""
    *head, last = int_words(n).split()
    last = _ORDINAL_WORDS.get(last) or (last[:-1] + "ieth" if last.endswith("y") else last + "th")
    return " ".join(head + [last])


def _ordinal_suffix(n: int) -> str:
    return "th" if 10 <= n % 100 <= 20 else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")


def _spell_ordinal(m: "re.Match") -> str:
    n = int(m.group(1).replace(",", ""))
    return ordinal_words(n) if m.group(2).lower() == _ordinal_suffix(n) else m.group(0)


def _spell_decimal(m: "re.Match") -> str:
    return int_words(int(m.group(1))) + " point " + " ".join(_ONES[int(d)] for d in m.group(2))


def spell_numbers(text: str) -> str:
    """Whole numbers ("47", "11,697"), ordinals ("743rd") and decimals ("0.00014", read digit by digit) spelled out; codes ("22-B", "3x") left as written.

    "25%" is said "twenty five percent", and a number joined to a word ("3-frame") is said as one; a capital or digit after the hyphen stays a code."""
    text = re.sub(r"(?<=\d)%", " percent", text)
    text = re.sub(r"(?<![\w.-])(\d{1,3}(?:,\d{3})+|\d+)-(?=[a-z]{2})", lambda m: int_words(int(m.group(1).replace(",", ""))) + "-", text)
    text = re.sub(r"(?<![\w.-])(\d+)\.(\d+)(?![\w-]|\.\d)", _spell_decimal, text)
    text = re.sub(r"(?<![\w.-])(\d{1,3}(?:,\d{3})+|\d+)(st|nd|rd|th)(?![\w-])", _spell_ordinal, text, flags=re.I)
    return re.sub(r"(?<![\w.-])(\d{1,3}(?:,\d{3})+|\d+)(?![\w-]|\.\d)", lambda m: int_words(int(m.group(1).replace(",", ""))), text)


def seed_search_done(score: float, ok_len: bool, ok_loud: bool, extra_tried) -> bool:
    """Stop at a perfect in-range take; else, once one take has passed, after EXTRA_SEEDS_AFTER_PASS more seeds.

    extra_tried is None until a take passes, 0 on that take, and counts the seeds tried after it.
    The first passing take used to win outright, and two shipped at 0.985/0.987 saying "breeds"/"marts"
    where seed 10, the very next one, said "breathes"/"marks" at 1.000.
    """
    if score >= 1.0 and ok_len and ok_loud:
        return True
    return extra_tried is not None and extra_tried >= EXTRA_SEEDS_AFTER_PASS


_NUMBER_AND = re.compile(r"\b(hundred|thousand|million|billion) and (?=(?:" + "|".join(_ONES[1:] + _TENS[2:]) + r")\b)", re.I)


def _number_and(text: str) -> str:
    """ "seven hundred and forty-third" -> "seven hundred forty-third": the "and" is spoken style, not a word Whisper's digits carry."""
    return _NUMBER_AND.sub(r"\1 ", text)


def take_rank(c: dict, line: str) -> tuple:
    """Seed order: passing, length, loudness, then a clean ending before score, so a stray trailing syllable never wins on a closer spelling."""
    return (c["score"] >= 0.95, c["ok_len"], c["ok_loud"], c.get("clean_end", True), c["score"], -abs(c["dur"] - max(1.0, word_count(line) / 3.0)))


def score_heard(expected: str, heard: str) -> float:
    # A number heard as digits is not a different word: also score with both sides spelled, and keep the better.
    se, sh = _number_and(spell_numbers(expected)), _number_and(spell_numbers(heard))
    # Drops are judged on the originals, and also on the spelled forms: a respelling ("zero point zero one") heard as digits drops nothing.
    best = max(_score_as_written(expected, heard, expected, heard),
               _score_as_written(se, sh, expected, heard),
               _score_as_written(se, sh, se, sh))
    # A missing digit is a dropped word too, but as written "00014" and "0014" look alike, so count the digits.
    return min(best, 0.94) if digits_dropped(expected, heard) else best


def score_take(line: str, spoken: str, heard: str) -> float:
    """How well a take says its line: a respelling only steers the engine, so a take heard as the line itself ("Yesss." heard "Yes.") is clean."""
    return max(score_heard(spoken or line, heard), score_heard(line, heard))


def digits_dropped(expected: str, heard: str) -> bool:
    """True when the take writes digits yet lacks one the line has: "Page 144" heard "Page 104", "0.00014" heard "0.014".

    Only digits are counted, so Whisper's punctuation ("4/4" as "4-4", "World 1" as "World1") is not a drop; a take
    that spells its numbers out has no digits to count and is judged by the spelled comparison instead.
    """
    from collections import Counter
    if not any(ch.isdigit() for ch in heard):
        return False
    return bool(Counter(ch for ch in expected if ch.isdigit()) - Counter(ch for ch in heard if ch.isdigit()))


def _score_as_written(expected: str, heard: str, orig_expected: str, orig_heard: str) -> float:
    """One comparison of two renderings. Drops are always judged on the originals, so spelling cannot hide one."""
    from collections import Counter
    a, b = norm(expected), norm(heard)
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0 if not dropped_words(Counter(norm(orig_expected).split()), Counter(norm(orig_heard).split()), number_glue(norm(orig_expected).split()), fused_pairs(norm(orig_expected).split())) else 0.94
    aw, bw = a.split(), b.split()
    ow = norm(orig_expected).split()
    oc, hc = Counter(ow), Counter(norm(orig_heard).split())
    dropped = dropped_words(oc, hc, number_glue(ow), fused_pairs(ow))
    # Counts, not sets: as sets, "The same hand as the chart" minus its first "The" still recalled every word.
    ac, bc = Counter(aw), Counter(bw)
    inter = sum((ac & bc).values())
    rec = inter / len(aw)
    prec = inter / len(bw)
    if rec == 1.0 and prec >= 0.7:
        return 0.94 if dropped else 0.95
    import difflib
    # autojunk off: from 200 chars difflib drops frequent chars (spaces, "e"), and a 293-char take with one misheard name scored 0.69.
    ratio = difflib.SequenceMatcher(None, a, b, autojunk=False).ratio()
    # A DROPPED word is never good enough (one missing "The" scored exactly the 0.95 bar); a re-spelled one is fine.
    return min(ratio, 0.94) if dropped else ratio


NUMBER_WORDS = set(
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen "
    "seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred thousand percent "
    "first second third fourth fifth sixth seventh eighth ninth tenth thirtieth fortieth ninetieth".split()
)


def number_glue(words: list) -> "Counter":
    """The "and"/"a" inside a spelled number ("a hundred and forty-four"), which a numeral carries."""
    from collections import Counter
    glue = Counter()
    for i, w in enumerate(words):
        nxt = words[i + 1] if i + 1 < len(words) else ""
        prv = words[i - 1] if i > 0 else ""
        if w == "and" and prv in NUMBER_WORDS and nxt in NUMBER_WORDS:
            glue[w] += 1
        elif w == "a" and nxt in ("hundred", "thousand"):
            glue[w] += 1
    return glue


def fused_pairs(words: list) -> dict:
    """Each expected word -> (one-word spelling with a neighbour, side): "all right" -> "allright"/"alright"."""
    out = {}
    for w, v in zip(words, words[1:]):
        forms = {w + v}
        if len(w) > 1 and w[-1] == w[-2]:
            forms.add(w[:-1] + v)
        if w[-1:] == v[:1]:
            forms.add(w + v[1:])
        out.setdefault(w, set()).update((f, 0) for f in forms)
        out.setdefault(v, set()).update((f, 1) for f in forms)
    return out


def dropped_words(expected: "Counter", heard: "Counter", glue: "Counter" = None, pairs: dict = None, credited: list = None) -> list:
    """Expected words Whisper did not hear in ANY form; a variant spelling, a numeral or a split compound is not a drop."""
    import difflib
    from collections import Counter
    glue = Counter(glue or {})
    credit = Counter()
    missing = list((expected - heard).elements())
    extra = list((heard - expected).elements())
    heard_digits = any(any(ch.isdigit() for ch in w) for w in extra)
    out = []
    fused = {"gonna", "wanna", "gotta"} & set(heard)
    for w in missing:
        if len(w) <= 2 and w in ("s", "t", "d", "m", "ll", "re", "ve") or (w == "to" and fused):
            continue
        if w.isdigit() and any(x in NUMBER_WORDS for x in extra):
            continue
        hit = next((fs for fs in (pairs or {}).get(w, ()) if heard[fs[0]] > credit[fs]), None)
        if hit:
            credit[hit] += 1
            continue
        if heard_digits and glue[w] > 0:
            glue[w] -= 1
            continue
        if any(x.startswith(w) and len(x) > len(w) for x in extra):
            continue
        if heard_digits and (w in NUMBER_WORDS or w.rstrip("th") in NUMBER_WORDS or w.endswith("ty") or w.endswith("tieth")):
            continue
        best = max(extra, key=lambda x: difflib.SequenceMatcher(None, w, x).ratio(), default=None)
        ratio = difflib.SequenceMatcher(None, w, best).ratio() if best is not None else 0.0
        if ratio >= 0.5:
            extra.remove(best)
            if credited is not None:
                credited.append((w, best, round(ratio, 2)))
            continue
        out.append(w)
    return out


def word_count(text: str) -> int:
    return max(1, len(re.findall(r"[A-Za-z0-9']+", text)))


def is_ellipsis_only(text: str) -> bool:
    """Bare '...' (or ellipsis) lines stay silent — no clip."""
    t = (text or "").strip()
    stripped = re.sub(r"[\.…" + r"\s]+", "", t)
    return stripped == "" and any(c in t for c in ".…")


def spoken_form(text: str) -> str:
    """TTS text: exact line, minus markdown emphasis markers that should not be read aloud."""
    s = text.replace("*", "")
    return s


BARK_MAX_SEC = 1.75  # test_a_boss_barks_in_battle's cap on a boss bark; a selftest arm holds the two together


def bark_too_long(key: str, dur: float) -> bool:
    return bool(re.match(r"boss_line_.+_bark_", key)) and dur > BARK_MAX_SEC


def duration_ok(text: str, dur: float, key: str = "") -> bool:
    if bark_too_long(key, dur):
        return False
    words = word_count(text)
    # Comfortable spoken rate is ~2.5–4.5 words/sec, plus a little tail.
    lo = max(MIN_SEC, words * 0.16)
    hi = min(MAX_SEC, max(2.0, words * 0.85 + 1.5))
    return lo <= dur <= hi


def tts_request(text: str, voice: str, seed: int, delivery: dict | None = None) -> tuple:
    """(url, body): the player route, delivered by the server's own tuning, or with delivery given the dev-only /tts route."""
    if not delivery:
        return TTS_URL, {"model": "chatterbox", "input": text, "voice": voice, "response_format": "wav", "seed": seed}
    url = TTS_URL.split("/v1/", 1)[0] + "/tts"
    return url, {"text": text, "voice_mode": "predefined", "predefined_voice_id": voice, "output_format": "wav",
                 "split_text": True, "chunk_size": 120, "seed": seed,
                 "exaggeration": delivery["exaggeration"], "cfg_weight": delivery["cfg_weight"]}


def explain_404(voice: str, detail: str, have_ref: bool) -> str:
    """Why the server 404'd a take: a server without COWIR_TTS_DEV answers every dev route "not found", while a dev server
    names the voice file it lacks. The two need different fixes, and one message for both sent a missing ref to a restart."""
    if "voice file" in detail or "audio file" in detail:
        src = f"copy voice_refs/{voice} (tracked in this repo)" if have_ref else f"voice_refs/{voice} is not in this repo either; record or restore it, then copy it"
        return f"the TTS server has no {voice} (it said: {detail}): {src} into the server's voices/ folder (the /tts route reads it per request; no restart)."
    return (f"{voice} needs the dev-only /tts route, which cowir_tts.py start never opens (it drops COWIR_TTS_DEV): "
            f"run the install's server.py yourself with COWIR_TTS_DEV=1, with {voice} in its voices/ (server said: {detail or 'nothing'})")


def synthesize(text: str, voice: str, seed: int, delivery: dict | None = None) -> bytes:
    url, payload = tts_request(text, voice, seed, delivery)
    body = json.dumps(payload).encode()
    req = urllib.request.Request(
        url,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        resp = urllib.request.urlopen(req, timeout=120)
    except urllib.error.HTTPError as e:
        if delivery and e.code == 404:
            try:
                detail = str(json.loads(e.read() or b"{}").get("detail", ""))
            except (ValueError, AttributeError):
                detail = ""
            raise SystemExit(explain_404(voice, detail, (REPO / "voice_refs" / voice).is_file())) from e
        raise
    with resp:
        data = resp.read()
    if not data.startswith(b"RIFF"):
        raise RuntimeError(f"not a wav (seed {seed}): {data[:40]!r}")
    return data


def synthesize_take(meta: dict, text: str, seed: int, synth=None) -> bytes:
    """One take in this voice: through the server's own tuning, or in the delivery the voice's meta carries."""
    return (synth or synthesize)(text, meta["voice"], seed, meta.get("delivery"))


def take_cache_name(key: str, seed: int, meta: dict, spoken: str) -> str:
    """A cached take's file name: everything synthesize_take reads, so an edited line or a re-voiced speaker never reuses old audio."""
    what = json.dumps([meta.get("voice"), meta.get("delivery"), spoken], sort_keys=True, default=str)
    return f"{key}_s{seed}_{hashlib.sha256(what.encode()).hexdigest()[:12]}.wav"


def wav_duration(path: Path) -> float:
    out = subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(path),
    ], text=True)
    return float(out.strip())


def loudness(path: Path):
    p = subprocess.run(
        ["ffmpeg", "-v", "info", "-i", str(path), "-filter_complex",
         "ebur128=peak=true:framelog=quiet", "-f", "null", "-"],
        capture_output=True, text=True,
    )
    err = p.stderr
    integ = peak = None
    for line in err.splitlines():
        if "I:" in line and "LUFS" in line and integ is None:
            m = re.search(r"I:\s*([+-]?\d+(?:\.\d+)?)\s*LUFS", line)
            if m:
                integ = float(m.group(1))
        if "True peak:" in line or "Peak:" in line:
            m = re.search(r"True peak:\s*([+-]?\d+(?:\.\d+)?)\s*dB", line)
            if not m:
                m = re.search(r"Peak:\s*([+-]?\d+(?:\.\d+)?)\s*dBFS", line)
            if m:
                peak = float(m.group(1))
    if peak is None:
        peaks = re.findall(r"Peak:\s*([+-]?\d+(?:\.\d+)?)", err)
        if peaks:
            peak = float(peaks[-1])
    return integ, peak


def guard_max_gain(repo: Path) -> float:
    """MAX_ABS_GAIN as the game's level guard declares it, read from its source."""
    m = re.search(r"const MAX_ABS_GAIN\s*:=\s*([0-9.]+)", (repo / LEVEL_GUARD).read_text(encoding="utf-8"))
    return float(m.group(1)) if m else float("nan")


def _trim_agrees() -> bool:
    """voice_level_trim re-levels these same lines as its line class, so its numbers must be ours."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("_vlt", Path(__file__).resolve().parent / "voice_level_trim.py")
    t = importlib.util.module_from_spec(spec); spec.loader.exec_module(t)
    return (t.LINE_TARGET_LUFS, t.TARGET_LUFS, t.BASE_DB, t.PEAK_CEILING_DB, t.MAX_GAIN_DB) == (TARGET_LUFS, BARK_TARGET_LUFS, BASE_DB, PEAK_CEILING_DB, MAX_GAIN_DB)


def game_voice_base_db(repo: Path) -> float:
    """SoundManager.VOICE_PLAYER_BASE_DB as the game declares it, read from its source."""
    m = re.search(r"const VOICE_PLAYER_BASE_DB\s*:\s*float\s*=\s*(-?[0-9.]+)", (repo / "src/audio/SoundManager.gd").read_text(encoding="utf-8"))
    return float(m.group(1)) if m else float("nan")


def level_target(rec: dict) -> float:
    """The loudness a take is levelled to: a bark at the party level, a dialogue line at the lines' own."""
    return BARK_TARGET_LUFS if rec.get("scene") == "party_barks" else TARGET_LUFS


def gain_db(lufs, peak, target: float = TARGET_LUFS) -> float:
    if lufs is None:
        return 0.0
    want = target - lufs
    if peak is not None:
        max_gain = PEAK_CEILING_DB - BASE_DB - peak
        if want > max_gain:
            want = max_gain
    return max(-MAX_GAIN_DB, min(MAX_GAIN_DB, round(want, 1)))


def take_level(rec: dict, lufs, peak) -> tuple:
    """(gain_db, short_of_target_db) for a finished take, against the target its kind is levelled to."""
    target = level_target(rec)
    return gain_db(lufs, peak, target), short_of_target(lufs, peak, target)


def short_of_target(lufs, peak, target: float = TARGET_LUFS) -> float:
    """dB a take still plays below its target once its capped gain is applied: 0.0 when it reaches it."""
    if lufs is None:
        return 0.0
    return max(0.0, round(target - lufs - gain_db(lufs, peak, target), 1))


def load_16k(path: Path):
    import numpy as np
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path),
        "-ac", "1", "-ar", "16000", "-f", "f32le", "-",
    ])
    return np.frombuffer(raw, dtype="float32")


def whisper(path: Path) -> str:
    global _whisper_model
    from faster_whisper import WhisperModel  # type: ignore
    if _whisper_model is None:
        _whisper_model = WhisperModel("large-v3", device="cuda", compute_type="float16")
    audio = load_16k(path)
    segs, _info = _whisper_model.transcribe(audio, language="en", beam_size=5, vad_filter=False)
    return "".join(s.text for s in segs).strip()


def encode_ogg(wav: Path, ogg: Path) -> None:
    ogg.parent.mkdir(parents=True, exist_ok=True)
    subprocess.check_call([
        "ffmpeg", "-y", "-loglevel", "error", "-i", str(wav),
        "-ac", "1", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5",
        str(ogg),
    ])


def variant_key(job: str, n: int) -> str:
    """Stable per-job key. n is 1-based; do not reuse voice_<job>_<trigger> bark keys."""
    return f"hero_line_{job}_{n:04d}"


def _nvidia_lib_path(python_exe: str) -> str:
    """site-packages/nvidia/*/lib + torch/lib, so libcublas.so.12 is findable."""
    # Do not Path.resolve() the interpreter: uv/venv bin/python is a symlink to
    # the base CPython, and resolving it walks out of the venv (missing nvidia/*).
    py = Path(python_exe)
    if py.parent.name == "bin":
        root = py.parent.parent
    else:
        resolved = py.resolve()
        root = resolved.parent.parent if resolved.parent.name == "bin" else resolved.parents[1]
    candidates = list(root.glob("lib/python*/site-packages"))
    paths: list[str] = []
    for site in candidates:
        paths.extend(str(p) for p in site.glob("nvidia/*/lib") if p.is_dir())
        torch_lib = site / "torch" / "lib"
        if torch_lib.is_dir():
            paths.append(str(torch_lib))
    return ":".join(paths)


# ctranslate2 dlopens these by soname; each carries RUNPATH $ORIGIN, so loading it by full path brings its siblings.
CUDA_PRELOAD = ("libcublas.so.12", "libcudnn.so.9")


def _preload_cuda_libs(lib_path: str, load=None) -> list[str]:
    """Load cuBLAS/cuDNN by full path into THIS process: the loader read LD_LIBRARY_PATH at start, so setting it now finds nothing."""
    if load is None:
        import ctypes
        load = lambda p: ctypes.CDLL(p, mode=ctypes.RTLD_GLOBAL)  # noqa: E731
    loaded: list[str] = []
    for name in CUDA_PRELOAD:
        for d in (x for x in lib_path.split(":") if x):
            path = Path(d) / name
            if not path.is_file():
                continue
            try:
                load(str(path))
            except OSError as e:
                print(f"  cuda preload: {path} would not load: {e}", flush=True)
                continue
            loaded.append(name)
            break
    return loaded


def _ensure_cublas_on_path() -> None:
    if os.environ.get("COWIR_SKIP_CUBLAS_PATH"):
        return
    extra = _nvidia_lib_path(sys.executable)
    if not extra:
        return
    cur = os.environ.get("LD_LIBRARY_PATH", "")
    if extra not in cur:
        os.environ["LD_LIBRARY_PATH"] = extra + ((":" + cur) if cur else "")
    _preload_cuda_libs(extra)


def _tts_get(url: str):
    try:
        with urllib.request.urlopen(url, timeout=5) as r:
            return r.status, json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, None


def tts_preflight(jobs: list, get=None) -> str:
    """Why these jobs cannot record on the server as it stands ("" if they can): asked before the first take, not discovered at it."""
    get = get or _tts_get
    base = TTS_URL.split("/v1/", 1)[0]
    metas = [rec.get("meta") or VOICE_META[rec["job"]] for rec in jobs]
    try:
        code, body = get(base + "/v1/audio/voices")
    except (OSError, ValueError) as e:
        return (f"no TTS server answers at {base} ({e}): start the install's server.py"
                + (" with COWIR_TTS_DEV=1" if any(m.get("delivery") for m in metas) else "")
                + " and wait for its log to say 'Found N predefined voices'; nothing was recorded")
    if code != 200 or not isinstance(body, dict):
        return f"the TTS server at {base} answered /v1/audio/voices with {code}; nothing was recorded"
    missing = sorted({m["voice"] for m in metas} - set(body.get("voices") or []))
    if missing:
        return (f"the TTS server has no {', '.join(missing)}: copy them from voice_refs/ into its voices/ folder "
                f"(or pass --voices-dir); nothing was recorded")
    if any(m.get("delivery") for m in metas):
        try:
            code, _b = get(base + "/get_predefined_voices")
        except (OSError, ValueError) as e:
            code = str(e)
        if code != 200:
            return (f"these takes carry their own delivery, which needs the dev-only /tts route, and the server at {base} "
                    f"keeps it closed ({code}): restart server.py with COWIR_TTS_DEV=1; nothing was recorded")
    return ""


def ensure_whisper_runtime() -> None:
    if "faster_whisper" in sys.modules:
        _ensure_cublas_on_path()
        return
    try:
        import faster_whisper  # noqa: F401
        _ensure_cublas_on_path()
    except ImportError:
        if not Path(WHISPER_PY).exists():
            raise SystemExit(
                f"faster-whisper is not importable and {WHISPER_PY} is missing"
            )
        env = os.environ.copy()
        extra = _nvidia_lib_path(WHISPER_PY)
        if extra:
            cur = env.get("LD_LIBRARY_PATH", "")
            env["LD_LIBRARY_PATH"] = extra + ((":" + cur) if cur else "")
        # Re-exec the *entry* script (sys.argv[0]), not this module. Using
        # __file__ would rerun the Chatterbox tool when a sibling importer
        # (the Harry renderer) calls ensure_whisper_runtime().
        entry = Path(sys.argv[0])
        if not entry.is_absolute():
            entry = Path.cwd() / entry
        os.execve(WHISPER_PY, [WHISPER_PY, str(entry), *sys.argv[1:]], env)


def job_key(rec: dict) -> str:
    """The manifest key a render lands under: a re-cast bark keeps its own, a dialogue line takes the next hero_line number."""
    return rec.get("key") or variant_key(rec["job"], rec["index"])


def take_source_sha(rec: dict, line: str, ogg: Path) -> str:
    """A bark's or boss line's source_sha hashes the TEXT it shows (test_party_voice_pack_regression compares it); a cutscene line's hashes its audio."""
    if rec.get("scene") in ("party_barks", "boss_lines"):
        return hashlib.sha256(line.encode("utf-8")).hexdigest()[:16]
    return hashlib.sha256(ogg.read_bytes()).hexdigest()[:16]


def stage_voices(jobs: list, voices_dir: Path, refs: Path) -> tuple:
    """(copied, absent): put each voice these jobs need into the TTS server's voices/ from the repo's tracked refs, before
    the first take. The installer ships only the tuned player voices, so a boss recorded for the first time was missing
    (#766). A file already there is never overwritten; a voice the repo has no ref for is returned, not guessed."""
    copied, absent = [], []
    for voice in sorted({(r.get("meta") or VOICE_META.get(r["job"], {})).get("voice", "") for r in jobs} - {""}):
        dest, src = voices_dir / voice, refs / voice
        if dest.is_file():
            continue
        if not src.is_file():
            absent.append(voice)
            continue
        shutil.copy2(src, dest)
        copied.append(voice)
    return copied, absent


# The fleet's box protocol: no TTS or Whisper while a fold chain/gate or a publish holds the box.
BOX_BUSY = Path(os.environ.get("COWIR_BOX_BUSY", str(Path.home() / "projects" / "cowir-main" / "tools" / "box_busy.sh")))


def box_closed_reason(script: Path = BOX_BUSY) -> str:
    """Why a fold or a publish holds the box ("" when neither does); a missing script is a warning, not a stop."""
    if not script.exists():
        print(f"  WARNING: {script} is missing, so a fold cannot be seen; set COWIR_BOX_BUSY", flush=True)
        return ""
    path = subprocess.run([str(script), "--marker"], capture_output=True, text=True, timeout=30).stdout.strip()
    if not path:
        print(f"  WARNING: {script} --marker printed no path, so a fold cannot be seen", flush=True)
    marker = Path(path or "/nonexistent")
    if marker.is_file():
        info = dict(l.split("=", 1) for l in marker.read_text().splitlines() if "=" in l)
        pid = info.get("pid", "")
        if pid.isdigit() and Path(f"/proc/{pid}").exists():
            return f"a fold holds the box ({info.get('what', '?')}, pid {pid}, since {info.get('since', '?')})"
    pub = subprocess.run([str(script), "--publish"], capture_output=True, text=True, timeout=60)
    if pub.returncode == 0:
        return "a publish holds the box (" + " ".join(pub.stdout.split()) + ")"
    if pub.returncode != 1:
        print(f"  WARNING: {script} --publish exited {pub.returncode}, so a publish cannot be seen", flush=True)
    return ""


def refuse_if_the_box_is_closed(script: Path = BOX_BUSY, step: str = "take", kept: str = "takes already made") -> None:
    why = box_closed_reason(script)
    if why:
        raise SystemExit(f"stopped before the next {step}: {why}. Re-run after END; {kept} are cached and reused.")


def render_jobs(jobs: list[dict], out: Path) -> list[dict]:
    refuse_if_the_box_is_closed()
    ensure_whisper_runtime()
    wav_dir = out / "wav"
    seed_dir = out / "seeds"
    wav_dir.mkdir(parents=True, exist_ok=True)
    seed_dir.mkdir(parents=True, exist_ok=True)
    results: list[dict] = []
    for rec in jobs:
        refuse_if_the_box_is_closed()
        job = rec["job"]
        meta = rec.get("meta") or VOICE_META[job]
        n = rec["index"]
        line = rec["text"]
        spoken = rec.get("spoken") or spoken_form(line)
        key = job_key(rec)
        target = level_target(rec)
        print(f"\n=== {job} {rec['scene']} [{n}] {line!r} ===", flush=True)
        best = None
        seeds_heard: list = []
        extra_tried = None
        for seed in SEEDS:
            wav_path = seed_dir / take_cache_name(key, seed, meta, spoken)
            if wav_path.exists() and wav_path.stat().st_size > 1000:
                print(f"  seed {seed}: reuse {wav_path.name}", flush=True)
            else:
                try:
                    data = synthesize_take(meta, spoken, seed)
                except Exception as e:
                    print(f"  seed {seed}: SYNTH FAIL {e}", flush=True)
                    continue
                wav_path.write_bytes(data)
            dur = wav_duration(wav_path)
            try:
                heard = whisper(wav_path)
            except Exception as e:
                print(f"  seed {seed}: WHISPER FAIL {e}", flush=True)
                continue
            sc = score_take(line, spoken, heard)
            seeds_heard.append(heard)
            ok_len = duration_ok(line, dur, key)
            t_lufs, t_peak = loudness(wav_path)
            need = 99.0 if t_lufs is None else target - t_lufs
            ok_loud = t_lufs is not None and short_of_target(t_lufs, t_peak, target) <= LOUD_TOLERANCE_DB
            print(
                f"  seed {seed}: {dur:.2f}s heard={heard!r} score={sc:.3f} len_ok={ok_len} needs {need:+.1f} dB",
                flush=True,
            )
            cand = {
                "seed": seed, "dur": dur, "heard": heard, "score": sc,
                "wav": wav_path, "ok_len": ok_len, "ok_loud": ok_loud,
            }
            cand["clean_end"] = not runs_on(spoken, heard)
            if best is None or take_rank(cand, line) > take_rank(best, line):
                best = cand
            if extra_tried is not None:
                extra_tried += 1
            elif sc >= 0.95 and ok_len and ok_loud:
                extra_tried = 0
            if seed_search_done(sc, ok_len, ok_loud, extra_tried):
                break
        if best is None:
            raise SystemExit(f"no render for {key}")
        if best["score"] < 0.8:
            print(f"  WARNING: best score only {best['score']:.3f}", flush=True)
        wav_final = wav_dir / f"{key}.wav"
        ogg_final = out / "ogg" / f"{key}.ogg"
        wav_final.write_bytes(best["wav"].read_bytes())
        encode_ogg(wav_final, ogg_final)
        lufs, peak = loudness(ogg_final)
        g, short = take_level(rec, lufs, peak)
        if short > 0:
            print(f"  WARNING: plays {short} dB below {target} LUFS even at gain {g:+}; no seed was loud enough", flush=True)
        sha = take_source_sha(rec, line, ogg_final)
        row = {
            "job": job,
            "index": n,
            "key": key,
            "speaker": rec["speaker"],
            "scene": rec["scene"],
            "cutscene_id": rec.get("cutscene_id") or rec["scene"],
            "source_file": rec["file"],
            "line": line,
            "spoken": rec.get("spoken") or spoken_form(line),
            "recast": bool(rec.get("recast")),
            "respelled": bool(rec.get("respelled")),
            "seed": best["seed"],
            "duration": round(best["dur"], 3),
            "whisper_heard": best["heard"],
            "seeds_heard": list(seeds_heard),
            "whisper_score": round(best["score"], 3),
            "len_ok": bool(best["ok_len"]),
            "passes": bool(best["score"] >= 0.95 and best["ok_len"]),
            "lufs": lufs,
            "peak": peak,
            "gain_db": g,
            "short_of_target_db": short,
            "source_sha": sha,
            "ogg": str(ogg_final),
            "voice": meta["voice_attr"],
            "voice_gender": meta["gender"],
            "model": f"chatterbox 0.1.7 (resemble-ai) local · exaggeration {meta['exag']} cfg {meta['cfg']}",
        }
        results.append(row)
        print(
            f"  PICK seed={best['seed']} {best['dur']:.2f}s LUFS={lufs} peak={peak} gain={g} sha={sha}",
            flush=True,
        )
    return results


QUIET_PICK_DB = 3.0  # a pick this far under its level target even at full gain is audibly quiet; the per-seed 1 dB warning is not


def weak_picks(results: list[dict]) -> list:
    """The picks a listener should hear before shipping: under the 0.95 bar, too short or long for the line, or audibly quiet."""
    out = []
    for r in results:
        short = float(r.get("short_of_target_db") or 0)
        if r.get("passes", True) and short <= QUIET_PICK_DB:
            continue
        why = [] if r.get("len_ok", True) else [f"length {r['duration']:.2f}s"]
        if int(r.get("whisper_score", 1.0) * 1000) < 950:
            why.insert(0, f"heard {int(r['whisper_score'] * 100) / 100:.2f}")  # truncate: a 0.949 must not print as the bar
        if short > QUIET_PICK_DB:
            why.append(f"plays {short:.1f} dB quiet")
        out.append((r["key"], ", ".join(why) or "under the bar", r.get("whisper_heard", "")))
    return out


def render_verdict(results: list[dict]) -> str:
    weak = weak_picks(results)
    if not weak:
        return f"VERDICT    all {len(results)} picks pass (heard >= 0.95, length ok)"
    rows = {r["key"]: r for r in results}
    ears = {k: mishearing_verdict(str(rows[k].get("spoken") or rows[k].get("line") or ""), heard, rows[k].get("seeds_heard") or [], of_shipped=False)
            for k, _w, heard in weak}
    return (f"VERDICT    {len(weak)} of {len(results)} picks are weak; hear them first: " + "; ".join(f"{k} ({why})" for k, why, _h in weak)
            + "".join(f"\n           {k}: {ears[k]}" for k, _w, _h in weak if ears.get(k)))


def write_report(results: list[dict], skipped: list[dict], out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    (out / "results.json").write_text(json.dumps(results, indent=2) + "\n")
    lines = [
        "job\tindex\tkey\tcutscene_id\tspeaker\ttext\tduration\tseed\twhisper_heard\twhisper_score\tgain_db\tsource_sha"
    ]
    for r in results:
        lines.append("\t".join(str(r[k]) for k in [
            "job", "index", "key", "cutscene_id", "speaker", "line", "duration",
            "seed", "whisper_heard", "whisper_score", "gain_db", "source_sha",
        ]))
    quiet = [r for r in results if r.get("short_of_target_db", 0) > 0]
    if quiet:
        lines.append("")
        lines.append(f"# below target: these play quieter than {TARGET_LUFS} LUFS even at the capped gain; re-cast or accept")
        for r in quiet:
            lines.append(f"{r['key']}\t{r['line']}\tgain {r['gain_db']:+}\tshort {r['short_of_target_db']} dB")
    weak = weak_picks(results)
    if weak:
        lines.append("")
        lines.append("# weak picks: no seed reached 0.95 at a fitting length; hear these before shipping")
        for k, why, heard in weak:
            lines.append(f"{k}\t{why}\theard {heard!r}")
    if skipped:
        lines.append("")
        lines.append("# unrecorded Fighter lines skipped (ElevenLabs Harry; no paid calls)")
        for rec in skipped:
            lines.append(
                "\t".join([
                    "fighter", str(rec["index"]), "", rec["scene"], rec["speaker"],
                    " ".join(rec["text"].split()), "", "", "", "", "", "SKIPPED",
                ])
            )
    (out / "lines.txt").write_text("\n".join(lines) + "\n")


def manifest_entry(r: dict) -> dict:
    rel = f"assets/audio/sfx/{r['key']}.ogg"
    return {
        "description": f"{r['speaker']} voiced dialogue ({r.get('cutscene_id') or r.get('scene')})",
        "file": rel,
        "speaker": r["speaker"],
        "line": r["line"],
        "spoken": r.get("spoken") or spoken_form(r["line"]),
        "source_sha": r["source_sha"],
        "voice": r["voice"],
        "voice_gender": r["voice_gender"],
        "model": r["model"],
        "seed": r["seed"],
        "whisper_heard": r["whisper_heard"],
        "gain_db": r["gain_db"],
    } | ({"whisper_score": round(float(r["whisper_score"]), 3)} if "whisper_score" in r else {})


def current_heard(repo: Path, entry: dict, cached: dict) -> str | None:
    """What Whisper heard in the take the manifest ships now: the bark audit's transcript of these very bytes, else the render's whisper_heard."""
    if cached and cached.get("sha") == bark_take(repo, entry):
        return str(cached.get("heard") or "")
    if entry.get("whisper_heard"):
        return str(entry["whisper_heard"])
    return None


def recast_keeps(results: list, olds: dict, old_secs: dict | None = None) -> tuple:
    """(keep, held): a re-recorded take replaces the shipped one when it ends clean where the shipped one ran on, or Whisper scores it higher.

    olds maps a key to what the shipped take was heard saying (None when unknown). A respelled take (--say) is
    scored against new text, so it is kept; so is any new line, and any take whose old one was never heard.
    old_secs maps a key to the shipped clip's length. A boss bark over the battle test's cap cannot ship, so an over-long
    re-take is always held, and one that fits and passes replaces an over-long clip however well that was heard."""
    keep, held = [], []
    for r in results:
        if r.get("recast") and bark_too_long(r["key"], float(r.get("duration") or 0)):
            held.append(r)
            continue
        if r.get("recast") and bark_too_long(r["key"], (old_secs or {}).get(r["key"], 0)) and r["whisper_score"] >= 0.95:
            keep.append(r)
            continue
        heard = olds.get(r["key"])
        if not r.get("recast") or r.get("respelled") or heard is None:
            keep.append(r)
            continue
        said = str(r.get("spoken") or r["line"])
        old = round(score_take(str(r["line"]), said, heard), 3)
        (keep if (not runs_on(said, r.get("whisper_heard") or ""), r["whisper_score"]) > (not runs_on(said, heard), old) else held).append(r)
    return keep, held


def mishearing_verdict(spoken: str, shipped_heard: str, seeds_heard: list, of_shipped: bool = True) -> str:
    """Why a held re-take could not beat the shipped one: per look-alike word, one substitute on >= 3/4 of seeds is an ear (Whisper's, or the voice's accent); a scatter is the delivery."""
    out = []
    for w in sorted({a for a, _, _ in look_alikes(spoken, shipped_heard)}):
        subs = [{a: b for a, b, _ in look_alikes(spoken, h)}.get(w) for h in seeds_heard]
        if not subs or any(x is None for x in subs):
            continue
        if len(subs) < 3:
            out.append(f"{w!r}: too few seeds ({len(subs)}) to say whose ear failed (listen)")
            continue
        from collections import Counter
        top, n = Counter(x.rstrip("s") for x in subs).most_common(1)[0]
        if n * 4 >= len(subs) * 3:
            said = Counter(x for x in subs if x.rstrip("s") == top).most_common(1)[0][0]
            same = ({a: b for a, b, _ in look_alikes(spoken, shipped_heard)}.get(w) or "").rstrip("s") == top
            out.append(f"{n} of {len(subs)} seeds heard {w!r} as {said!r}{', as the shipped take does' if same and of_shipped else ''}: "
                       "likely Whisper's ear or the voice's accent, not the take (listen, then --cleared KEY)")
        else:
            out.append(f"no seed ({len(subs)}) said {w!r}; the seeds heard it {len(set(subs))} ways ({', '.join(sorted(set(subs)))}): likely the delivery (try --say KEY=<respelling>)")
    return "; ".join(out)


def keep_better_takes(results: list, repo: Path) -> list:
    """The results worth applying: prints each re-record that did not beat the take it would replace, and leaves that take alone."""
    sfx = _manifest_sfx(repo)
    cache_path = repo / "tmp" / "bark_heard.json"
    cache = json.loads(cache_path.read_text()) if cache_path.exists() else {}
    olds = {r["key"]: current_heard(repo, sfx[r["key"]], cache.get(r["key"])) for r in results
            if r.get("recast") and isinstance(sfx.get(r["key"]), dict)}
    clips = {k: repo / str(sfx[k].get("file") or "") for k in olds if re.match(r"boss_line_.+_bark_", k)}
    keep, held = recast_keeps(results, olds, {k: wav_duration(f) for k, f in clips.items() if f.is_file()})
    ears = {}
    for r in held:
        if bark_too_long(r["key"], float(r.get("duration") or 0)):
            print(f"  HELD {r['key']}: {r['duration']:.2f}s is over the {BARK_MAX_SEC}s a boss bark may run; left as it is", flush=True)
            continue
        why = mishearing_verdict(str(r.get("spoken") or r["line"]), olds.get(r["key"]) or "", r.get("seeds_heard") or [])
        print(f"  HELD {r['key']}: new take scores {r['whisper_score']:.2f}, no better than the shipped one; left as it is"
              + (f"\n       {why}" if why else ""), flush=True)
        ears[r["key"]] = {"take": take_of(sfx[r["key"]]), "verdict": why}
    if ears:
        held_path = repo / "tmp" / "recast_held.json"
        held_path.parent.mkdir(parents=True, exist_ok=True)
        prior = json.loads(held_path.read_text()) if held_path.exists() else {}
        held_path.write_text(json.dumps({**prior, **ears}, indent=1, sort_keys=True))
    return keep


def held_ears(rows: list, sfx: dict, held: dict) -> list:
    """Audit keys a --recast already held on an ear (Whisper's or the accent) for the take still shipped: re-recording them repeats the same verdict."""
    return [r["key"] for r in rows if not r["homophones_only"] and not r["cleared"]
            and isinstance(held.get(r["key"]), dict) and all("likely Whisper's ear" in v for v in str(held[r["key"]].get("verdict") or "-").split("; "))
            and held[r["key"]].get("take") == take_of(sfx.get(r["key"]) or {})]


def insert_beside(sfx: dict, key: str, entry) -> dict:
    stem = re.sub(r"_\d+$", "", key)
    keys = list(sfx)
    at = max((i for i, k in enumerate(keys) if re.sub(r"_\d+$", "", k) == stem), default=None)
    if key in sfx or at is None:
        return {**sfx, key: entry}
    return {k: sfx[k] for k in keys[:at + 1]} | {key: entry} | {k: sfx[k] for k in keys[at + 1:]}


def apply_to_repo(results: list[dict], repo: Path) -> None:
    sfx_dir = repo / "assets" / "audio" / "sfx"
    sfx_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = repo / "data" / "sfx_manifest.json"
    manifest = json.loads(manifest_path.read_text())
    sfx = manifest.setdefault("sfx", {})
    for r in results:
        dest = sfx_dir / f"{r['key']}.ogg"
        src = Path(r["ogg"])
        dest.write_bytes(src.read_bytes())
        new = manifest_entry(r)
        if r.get("recast") and r["key"] in sfx:
            sfx[r["key"]] = recast_entry(sfx[r["key"]], new, bool(r.get("respelled")), r["key"] in REWORDS)
        else:
            sfx = manifest["sfx"] = insert_beside(sfx, r["key"], new)
        print(f"  wrote {dest.relative_to(repo)}  manifest key {r['key']}", flush=True)
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print(f"  updated {manifest_path.relative_to(repo)}", flush=True)


def work_dir(out, repo: Path, name: str) -> Path:
    """--out if given, else <repo>/tmp/<name>: the repo's gitignored tmp, never /tmp."""
    return Path(out) if out is not None else Path(repo) / "tmp" / name


_NO_FLAGS = {"playlist": None, "listen_page": None, "audit": False, "audit_barks": False, "audit_base": "", "say": [], "reword": [], "recast": "", "runway": None}


def orphan_flags(args: argparse.Namespace) -> list:
    """Options that only mean something beside a mode that was not given; each would be dropped and the run go on to render."""
    out = []
    if args.playlist and not (args.audit or args.audit_barks):
        out.append("--playlist needs --audit or --audit-barks")
    if args.listen_page and not (args.audit or args.audit_barks):
        out.append("--listen-page needs --audit or --audit-barks")
    if args.audit_base and not args.audit:
        out.append("--audit-base needs --audit")
    if getattr(args, "drop_anyway", False) and not (getattr(args, "drop_unreached", False) and getattr(args, "apply", False)):
        out.append("--drop-anyway needs --drop-unreached --apply")
    if args.say and not args.recast:
        out.append("--say needs --recast")
    if args.reword and not args.recast:
        out.append("--reword needs --recast")
    if args.runway is not None and not (args.audit or "next" in (getattr(args, "boss_scenes", None) or [])):
        out.append("--runway needs --audit or --boss-scenes next")
    return out


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("files", nargs="*", type=Path, help="Dialogue JSON files (cutscenes, etc.)")
    p.add_argument("--audit-base", default="", metavar="REF", help="With --audit: mark each line shipped (REF holds this take), replaced or new, e.g. origin/main")
    p.add_argument("--runway", type=int, default=None, metavar="BYTES",
                   help="With --audit: mark which silent bosses fit in this much web pck headroom, recorded in story order. With --boss-scenes next: skip a boss larger than this")
    p.add_argument("--unspoken-on", default="", metavar="REF", help="List recorded lines BASE's dialogue speaks that REF's no longer does (exit 1 if any, 2 if a side cannot be read), e.g. a story branch before it folds")
    p.add_argument("--unspoken-base", default="origin/main", metavar="BASE", help="With --unspoken-on: the ref whose recordings and dialogue are judged (default origin/main; '.' = this working tree)")
    p.add_argument("--audit", action="store_true", help="List recorded lines whose take was passed on a look-alike word (the listening list), and exit")
    p.add_argument("--drop-unreached", action="store_true",
                   help="List recordings no authored dialogue reaches (a rewrite orphaned them); with --apply delete them. ElevenLabs takes are never deleted")
    p.add_argument("--drop-anyway", action="store_true", help="With --drop-unreached --apply: allow more than DROP_CAP (25) deletions")
    p.add_argument("--list", action="store_true", help="Print extractable lines and exit")
    p.add_argument("--apply", action="store_true", help="Copy oggs into assets/audio/sfx and merge data/sfx_manifest.json")
    p.add_argument("--apply-only", action="store_true", help="Merge already-rendered --out results into the repo without synthesizing again")
    p.add_argument("--out", type=Path, default=None, help="Working directory for wav/ogg/reports (default: tmp/dialogue-voice-out in --repo)")
    p.add_argument("--repo", type=Path, default=REPO, help="Repo root (defaults to the tree this tool lives in)")
    p.add_argument("--recast", default="", metavar="KEY[,KEY...]", help="Render these already-recorded keys again under their own keys (and only these); --apply replaces the take, keeping the line and its respelling")
    p.add_argument("--reword", action="append", default=[], metavar="KEY=TEXT", help="With --recast, for a hero line whose dialogue now says TEXT: re-take it under its own key, and --apply records TEXT as its line and spoken")
    p.add_argument("--say", action="append", default=[], metavar="KEY=TEXT", help="With --recast: the engine reads TEXT for KEY instead of its recorded respelling (the take is scored against TEXT; --apply records it as the key's spoken)")
    p.add_argument("--audit-barks", action="store_true", help="Transcribe every party bark (cached in tmp/bark_heard.json by take) and list those that do not say the text their key shows")
    p.add_argument("--listen-page", type=Path, default=None, metavar="FILE.html", help="With --audit: also write one page of every take only an ear can judge, with its audio; ticks build the --cleared command")
    p.add_argument("--playlist", type=Path, default=None, metavar="FILE.m3u", help="With --audit: also write the lines still to listen to as a playlist, in audit order, titled with what each should say")
    p.add_argument("--cleared", default="", metavar="KEY[,KEY...]", help="Record that you listened to these keys' current takes and they say the line; --audit stops listing them until the take changes")
    p.add_argument("--boss-scenes", action="append", default=[], metavar="SPEAKER", help="Record the cutscene lines this voiced boss speaks with no recording, in the voice its recorded lines share (repeatable; the audit's SILENT list names them)")
    p.add_argument("--boss-as", action="append", default=[], metavar="SHOWN=RECORDED", help="Record the lines SHOWN speaks in the named files, in the voice of the boss recorded as RECORDED, e.g. \"Warden=Warden of the Old Guard\" (repeatable)")
    p.add_argument("--voices-dir", type=Path, metavar="DIR", help="The TTS server's voices/ folder: copy in, from voice_refs/, any voice these clips need that it lacks (never overwrites), before rendering")
    p.add_argument("--cap", type=int, default=150, help="Refuse to render more than this many clips (Phase 1 budget is 107)")
    args = p.parse_args()
    orphans = orphan_flags(args)
    if orphans:
        p.error("; ".join(orphans))
    return args


# A word credited as heard because a look-alike was close enough. Above this it is a spelling variant.
AUDIT_BELOW = 0.85


# A heard contraction and the full word it stands for ("I have" heard "I've") are one word, not a swap.
CONTRACTION_OF = {"m": {"am"}, "ve": {"have"}, "ll": {"will", "shall"}, "re": {"are"}, "d": {"would", "had", "did"},
                  "s": {"is", "has", "us"}, "t": {"not"}, "gonna": {"going"}, "wanna": {"want"}, "gotta": {"got"}}


def look_alikes(expected: str, heard: str) -> list:
    """(script word, heard word, similarity) pairs the drop check accepted as the same word, below AUDIT_BELOW.

    Each is either a re-spelling Whisper chose (wyrm/worm, court/caught) or a different word the take
    really says (breathes/breeds, bread/brain); only a listen tells them apart, so the audit lists them.
    """
    from collections import Counter
    aw = norm(spell_numbers(expected)).split()
    credited: list = []
    hw = norm(spell_numbers(heard)).split()
    dropped_words(Counter(aw), Counter(hw), number_glue(aw), fused_pairs(aw), credited)
    # A compound heard as two words ("birdsong" as "bird song") is Whisper's spacing, not a swap.
    split = {(x + y).rstrip("s") for x, y in zip(hw, hw[1:])}
    return [c for c in credited if c[2] < AUDIT_BELOW and c[0].rstrip("s") not in split
            and c[0] not in CONTRACTION_OF.get(c[1], ())]


# VCTK regions in our voices' credits whose speech drops an r before a consonant or a pause; any other voice is judged rhotic.
NON_RHOTIC_PLACES = ("Southern England", "Surrey", "London", "Oxford", "Essex")


def is_non_rhotic(voice: str) -> bool:
    """True when the voice's credit names an English region that drops its r (court sounds like caught)."""
    m = re.search(r"\(([^)]*)\)", str(voice))
    return bool(m) and any(p in m.group(1) for p in NON_RHOTIC_PLACES)


def without_r(phones: str) -> str:
    """A CMU pronunciation as a non-rhotic speaker says it: R before a consonant or the end goes, unstressed ER becomes AH."""
    ps = phones.split()
    out = []
    for i, ph in enumerate(ps):
        if ph == "R" and (i + 1 == len(ps) or not ps[i + 1][-1].isdigit()):
            continue
        out.append("AH0" if ph == "ER0" else ph)
    return " ".join(out)


def sound_of_pair(a: str, b: str, pron: dict, non_rhotic: bool = False) -> str:
    """"same" when the two words share a pronunciation (queue/cue), "same without r" when they share one only as a
    non-rhotic voice says them (court/caught), "differs" when both are known and none match (bread/brain), "?" when
    either is unknown. pron maps a word to its pronunciations."""
    pa, pb = pron.get(a), pron.get(b)
    if not pa or not pb:
        return "?"
    if set(pa) & set(pb):
        return "same"
    if non_rhotic and {without_r(x) for x in pa} & {without_r(x) for x in pb}:
        return "same without r"
    return "differs"


def _flat_phones(phones: str) -> str:
    """Phones without stress, an R straight after ER folded into it (the linking r of "master rights")."""
    return re.sub(r"\bER R\b", "ER", re.sub(r"\d", "", phones))


def split_sound(word: str, heard: str, nexts: set, pron: dict) -> str:
    """The heard word plus the one after it, when together they say the script word ("masterites" as "master rights"); else ""."""
    mine = {_flat_phones(x) for x in pron.get(word) or []}
    for n in sorted(nexts):
        if mine & {_flat_phones(f"{a} {b}") for a in pron.get(heard) or [] for b in pron.get(n) or []}:
            return n
    return ""


def heard_after(heard: str, word: str) -> set:
    """Every word Whisper heard straight after this one."""
    hw = norm(spell_numbers(heard)).split()
    return {b for a, b in zip(hw, hw[1:]) if a == word}


_CMU_SCRIPT = "import cmudict,json,sys;d=cmudict.dict();w=json.load(sys.stdin);json.dump({x:[' '.join(p) for p in d.get(x,[])] for x in w},sys.stdout)"


# Words our lines use that CMU lacks, in CMU's phones: real words only where the reading is not in doubt; coined ones (masterite) are our authored reading.
EXTRA_PRON = {"wyrm": ["W ER1 M"], "wains": ["W EY1 N Z"], "masterite": ["M AE1 S T ER0 AY2 T"], "masterites": ["M AE1 S T ER0 AY2 T S"]}


def with_extra_pron(found: dict, words: set) -> dict:
    """found, with EXTRA_PRON filling each asked-for word CMU had no entry for; CMU's own entry always wins."""
    return {**found, **{w: EXTRA_PRON[w] for w in words if w in EXTRA_PRON and not found.get(w)}}


def cmu_pronunciations(words: set) -> dict:
    """CMU pronouncing dictionary entries for these words: imported if installed, else through uv; {} if neither."""
    try:
        import cmudict
        d = cmudict.dict()
        return with_extra_pron({w: [" ".join(p) for p in d.get(w, [])] for w in words}, words)
    except ImportError:
        pass
    try:
        out = subprocess.run(["uv", "run", "--no-project", "--with", "cmudict", "python", "-c", _CMU_SCRIPT],
                             input=json.dumps(sorted(words)), capture_output=True, text=True, timeout=300, check=True)
        return with_extra_pron(json.loads(out.stdout), words)
    except (OSError, subprocess.SubprocessError, ValueError):
        return {}


def take_status(key: str, sfx: dict, base: dict) -> str:
    """"shipped" when base holds this exact take, "replaced" when base holds another take of the key, "new" when base lacks it."""
    if key not in base:
        return "new"
    return "shipped" if base[key] == sfx.get(key) else "replaced"


def manifest_at(repo: Path, ref: str) -> dict:
    """data/sfx_manifest.json's sfx table at a git ref. An unknown ref is refused, never read as an empty manifest."""
    import subprocess
    got = subprocess.run(["git", "-C", str(repo), "show", f"{ref}:data/sfx_manifest.json"], capture_output=True, text=True)
    if got.returncode != 0:
        raise SystemExit(f"--audit-base {ref}: cannot read data/sfx_manifest.json there ({got.stderr.strip()})")
    return json.loads(got.stdout).get("sfx", {})


def _panel_text(t: str) -> str:
    """Spaces collapsed, as SoundManager.voiced_line_key does (its quote strip applies to both sides, so it changes no match)."""
    return " ".join(x for x in t.strip().split(" ") if x)


def authored_texts(repo: Path) -> set:
    """Every string in data/**/*.json except the manifest itself, in the form the game matches a recording by."""
    out: set = set()
    for f in sorted((repo / "data").rglob("*.json")):
        if f.name != "sfx_manifest.json":
            out |= authored_from(json.loads(f.read_text()))
    return out


def _spoken_line(s: str) -> str:
    """DialoguePrompts.spoken_line: a `Name: '...'` signature line is voiced as its quoted words."""
    s = s.strip()
    colon = s.find(": ")
    if colon <= 0 or colon > 40:
        return s
    body = s[colon + 2:].strip()
    return body[1:-1] if len(body) >= 2 and body[0] == body[-1] and body[0] in "'\"" else s


def _shown_forms(s: str) -> set:
    """Every text a string can reach the voice as: whole, BattleDialogue.show_boss_intro's split on the first colon, and spoken_line."""
    out = {_panel_text(s), _panel_text(_spoken_line(s))}
    if ":" in s:
        out.add(_panel_text(s.split(":", 1)[1]))
    return out


def authored_from(doc) -> set:
    out: set = set()

    def walk(o):
        if isinstance(o, str):
            out.update(_shown_forms(o))
        elif isinstance(o, dict):
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    walk(doc)
    return out


def _line_key(text: str) -> str:
    """SoundManager.voiced_line_key's text half: whitespace collapsed, one pair of wrapping quotes dropped."""
    t = " ".join(text.split())
    return t[1:-1].strip() if len(t) >= 2 and t[0] == t[-1] and t[0] in "'\"" else t


def _speaks_as(recorded: str, shown: str) -> bool:
    """SoundManager.speaks_as: the recorded speaker, or a shown name that starts "<it>," or ends " <it>"."""
    r, s = recorded.strip().lower(), shown.strip().lower()
    return r != "" and (s == r or s.startswith(r + ",") or s.endswith(" " + r))


def silent_boss_scene_lines(sfx: dict, scenes: dict) -> dict:
    """{recorded boss speaker: [(scene, text)]}: cutscene lines a voiced boss speaks that have no recording, so they play as blips."""
    voiced: dict = {}
    for key, e in sfx.items():
        if key.startswith("boss_line_") and isinstance(e, dict) and e.get("line"):
            voiced.setdefault(str(e.get("speaker", "")), set()).add(_line_key(str(e["line"])))
    out: dict = {}

    def walk(o, name):
        if isinstance(o, dict):
            sp, text = o.get("speaker"), o.get("text")
            if isinstance(sp, str) and isinstance(text, str) and text.strip().strip("."):
                who = next((r for r in voiced if _speaks_as(r, sp)), None)
                if who is not None and _line_key(text) not in voiced[who]:
                    out.setdefault(who, []).append((name, text))
            for v in o.values():
                walk(v, name)
        elif isinstance(o, list):
            for v in o:
                walk(v, name)
    for name, doc in scenes.items():
        walk(doc, name)
    return out


def web_ship_terms(deploy_sh: str) -> str:
    cap = re.search(r"^PCK_LIMIT=(\d+)", deploy_sh, re.M)
    kbps = re.search(r'^WEB_VOICE_KBPS="\$\{WEB_VOICE_KBPS:-(\w+)\}"', deploy_sh, re.M)
    tier = ("voice ships at master" if kbps and kbps[1] == "0" else
            f"voice ships at {kbps[1]} kbps, so this master-size estimate runs high" if kbps else
            "voice tier unknown: no WEB_VOICE_KBPS default in tools/deploy_web.sh")
    return f"{tier}, " + (f"{int(cap[1]):,} B cap" if cap else "cap unknown: no PCK_LIMIT in tools/deploy_web.sh")


def packed_clip_sizes(repo: Path, sfx: dict) -> tuple:
    raw, packed = {}, {}
    for e in sfx.values():
        f = repo / e["file"] if isinstance(e, dict) and e.get("file") else None
        if not f or not f.is_file():
            continue
        raw[e["file"]] = f.stat().st_size
        imp = Path(str(f) + ".import")
        res = re.search(r'^path="res://(.+?)"', imp.read_text(), re.M) if imp.is_file() else None
        if res and (repo / res[1]).is_file():
            packed[e["file"]] = (repo / res[1]).stat().st_size + imp.stat().st_size
    return (packed, "imported copies, as the web pck packs them") if packed else (raw, "raw oggs, so it runs low: no import cache here, and the pck packs Godot's larger imported copies")


def art_worlds(repo: Path) -> list:
    src = repo / "src" / "exploration" / "Signpost.gd"
    m = re.search(r"const ART_WORLDS := \[([^\]]*)\]", src.read_text()) if src.is_file() else None
    return re.findall(r'"(\w+)"', m[1]) if m else []


def no_worlds_warning(worlds: list) -> str:
    return "" if worlds else "WARNING    no `const ART_WORLDS := [...]` in src/exploration/Signpost.gd: every boss's world below is a guess from its scene filename"


def boss_worlds(sfx: dict, worlds: list) -> dict:
    out: dict = {}
    for k, e in sfx.items():
        ref = re.search(r"voice_refs/\S*?_([a-z]+)\.wav", str(e.get("voice", ""))) if k.startswith("boss_line_") and isinstance(e, dict) else None
        if ref and ref[1] in worlds:
            out.setdefault(str(e.get("speaker", "")), worlds.index(ref[1]) + 1)
    return out


def recording_plan(silent: dict, cost: dict, runway=None, voice_world=None) -> list:
    voice_world = voice_world or {}
    world = lambda w: voice_world.get(w) or min((int(m[1]) for s, _t in silent[w] if (m := re.match(r"world(\d+)_", s))), default=99)
    plan, total = [], 0
    for who in sorted(silent, key=lambda w: (world(w), cost[w], w)):
        total += cost[who]
        plan.append((world(who) if who in voice_world else f"{world(who)}? (scene file)", who, cost[who], total, runway is None or total <= runway))
    return plan


def silent_web_cost(sfx: dict, silent: dict, sizes: dict) -> dict:
    """{boss: bytes}: what recording its distinct silent lines would add to the web pck (voice ships at master). A clip is a
    fixed overhead plus a rate per spoken character, fitted over every recorded boss line on disk: held out one boss at a
    time it lands within -10%..+17% (median +6%), where its own bytes per character ran 26% high on short battle barks."""
    pts = [(len(_line_key(e["line"])), sizes[e["file"]]) for k, e in sfx.items()
           if k.startswith("boss_line_") and isinstance(e, dict) and e.get("line") and e.get("file") in sizes]
    n, sx, sy = len(pts), sum(c for c, _ in pts), sum(b for _, b in pts)
    den = n * sum(c * c for c, _ in pts) - sx * sx
    rate = (n * sum(c * b for c, b in pts) - sx * sy) / den if den else sy / max(1, sx)
    over = (sy - rate * sx) / n if den else 0.0
    return {who: round(sum(over + rate * len(t) for t in {_line_key(t) for _s, t in rows})) for who, rows in silent.items()}


def next_boss(sfx: dict, scenes: dict, tuning: dict, cost: dict, voice_world=None, runway=None) -> tuple:
    """(boss, world, bytes, skipped): the first boss in the audit's recording plan that --boss-scenes can cast within runway bytes, and why each one before it cannot."""
    skipped = []
    for w, who, c, _total, _fits in recording_plan(silent_boss_scene_lines(sfx, scenes), cost, None, voice_world):
        try:
            boss_scene_jobs([who], sfx, scenes, tuning)
        except SystemExit as e:
            skipped.append((who, str(e)))
            continue
        if runway is not None and c > runway:
            skipped.append((who, f"~{c} B on the web pck is OVER the --runway {runway} B by {c - runway} B"))
            continue
        return who, w, c, skipped
    raise SystemExit("--boss-scenes next: no silent boss can be cast" + (f" within --runway {runway} B" if runway is not None else "") + "".join(f"\n  {who}: {why}" for who, why in skipped))


def near_name_speakers(sfx: dict, scenes: dict, cutoff: float = 0.9) -> dict:
    """{shown speaker: (recorded boss, line count)}: a cutscene speaker no recording answers to, spelled almost like a voiced boss, so its lines play as blips."""
    import difflib
    voiced = {str(e.get("speaker", "")) for k, e in sfx.items() if k.startswith("boss_line_") and isinstance(e, dict) and e.get("line")}
    voiced.discard("")
    loose = lambda n: " ".join(w for w in re.findall(r"[a-z0-9]+", n.lower()) if w not in ("the", "a", "an"))
    counts: dict = {}

    def walk(o):
        if isinstance(o, dict):
            sp, text = o.get("speaker"), o.get("text")
            if isinstance(sp, str) and sp.strip() and isinstance(text, str):
                counts[sp] = counts.get(sp, 0) + 1
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    for doc in scenes.values():
        walk(doc)
    out: dict = {}
    for sp, n in counts.items():
        if any(_speaks_as(r, sp) for r in voiced):
            continue
        best = max(voiced, key=lambda r: (loose(r) == loose(sp), difflib.SequenceMatcher(None, r.lower(), sp.lower()).ratio()), default=None)
        if best is not None and (loose(best) == loose(sp) or difflib.SequenceMatcher(None, best.lower(), sp.lower()).ratio() >= cutoff):
            out[sp] = (best, n)
    return out


def wordless(text: str) -> bool:
    """A line with no letter or digit ("...", "—"): a transcript has no word to compare, so its score is always 0 and judges nothing."""
    return not re.search(r"[^\W_]", str(text))


def wordless_lines(sfx: dict) -> list:
    """Keys of recorded, uncleared takes of a wordless line: only an ear can judge them, so they are listed apart from BELOW BAR."""
    return sorted(k for k, e in sfx.items() if isinstance(e, dict) and e.get("line") and e.get("whisper_heard")
                  and not heard_ok(e) and wordless(str(e.get("spoken") or e["line"])))


NUMERIC_FIELDS = ("seed", "whisper_score", "gain_db")


def numeric_field_errors(sfx: dict) -> list:
    """(key, field, value) for a recorded number stored as anything but a number: the 26 Pyrroth takes of 9997c9f56 held "1.0" and "7" as text, so a numeric read would have broken on them. None stays legal: an ElevenLabs take has no seed."""
    return sorted((k, f, e[f]) for k, e in sfx.items() if isinstance(e, dict) for f in NUMERIC_FIELDS
                  if f in e and e[f] is not None and (isinstance(e[f], bool) or not isinstance(e[f], (int, float))))


_NONVERBAL_TRIM = ".,!?;:~-()[]{}<>\"'* "


def plays_as_sfx(line: str) -> bool:
    """A line that is only squeaks ("SQUEAK.", "Squeeeak!", "*squeak*"): the game plays rat_king_squeak for it and never its clip (DialoguePrompts.vocal_sfx_plan, sfx_at "only")."""
    s = str(line).strip().replace("*", "")
    if len(s) >= 2 and s[0] == s[-1] and s[0] in "'\"":
        s = s[1:-1].strip()
    head, sep, body = s.partition(": ")
    if sep and 0 < len(head) <= 40:
        s = body.strip()
    cores = [t.strip(_NONVERBAL_TRIM).lower() for t in s.split()]
    cores = [c for c in cores if c]
    return bool(cores) and all(c.startswith("sque") and c.endswith("ak") and len(c) >= 6 and not c[4:-2].replace("e", "") for c in cores)


def refuse_sfx_recast(recast, sfx: dict) -> None:
    """--recast of a line the game plays as rat_king_squeak would re-take a clip no player hears (the .923 red)."""
    hit = sorted(k for k in recast if isinstance(sfx.get(k), dict) and plays_as_sfx(str(sfx[k].get("line", ""))))
    if hit:
        raise SystemExit(f"refusing --recast {', '.join(hit)}: the line plays rat_king_squeak (DialoguePrompts.vocal_sfx_plan, sfx_at \"only\"), so the game never plays its clip")


def below_bar_lines(sfx: dict, bar: float = 0.95) -> list:
    """[(key, score)] for recorded lines whose stored transcript scores under the bar and nobody has cleared: a repeat or a restart swaps no word, so --audit's look-alike list never shows them. Wordless lines are wordless_lines', not these."""
    out = []
    for key, e in sfx.items():
        if isinstance(e, dict) and e.get("line") and e.get("whisper_heard") and not heard_ok(e) and not wordless(str(e.get("spoken") or e["line"])) and not plays_as_sfx(str(e["line"])):
            sc = score_take(str(e["line"]), str(e.get("spoken") or ""), str(e["whisper_heard"]))
            if sc < bar:
                out.append((key, sc))
    return sorted(out, key=lambda x: (x[1], x[0]))


def line_only_lines(sfx: dict, bar: float = 0.95) -> list:
    """Uncleared respelled takes that pass only because they were heard as the line, not as their respelling: the score no longer flags them, so an ear still should."""
    return sorted(k for k, e in sfx.items() if isinstance(e, dict) and e.get("line") and e.get("spoken") and e.get("whisper_heard") and not heard_ok(e) and not plays_as_sfx(str(e["line"]))
                  and score_heard(str(e["spoken"]), str(e["whisper_heard"])) < bar <= score_heard(str(e["line"]), str(e["whisper_heard"])))


def shadowed_lines(sfx: dict) -> list:
    """(key, winner): recordings whose own speaker and line resolve to an EARLIER entry, so SoundManager.voiced_line_clip never plays them."""
    seen: list = []
    out = []
    for key, e in sfx.items():
        if not (isinstance(e, dict) and e.get("line")):
            continue
        want, who = _line_key(str(e["line"])), str(e.get("speaker", ""))
        winner = next((k for k, t, sp in seen if t == want and _speaks_as(sp, who)), None)
        if winner is not None:
            out.append((key, winner))
        seen.append((key, want, who))
    return out


def _unreadable(msg: str):
    """A read --unspoken-on cannot trust exits 2, never 1: 1 means orphans were found."""
    print(f"--unspoken-on: {msg}", file=sys.stderr, flush=True)
    raise SystemExit(2)


def data_at_ref(repo: Path, ref: str) -> tuple:
    """(authored_texts, manifest sfx) of data/ at a git ref, read with git archive, never checked out; "." is the working tree."""
    if ref == ".":
        return authored_texts(repo), _manifest_sfx(repo)
    import io, tarfile
    got = subprocess.run(["git", "-C", str(repo), "archive", ref, "data"], capture_output=True)
    if got.returncode != 0:
        _unreadable(f"git cannot read data/ at {ref!r}: {got.stderr.decode().strip()[:200]}")
    with tempfile.TemporaryDirectory(dir=repo / "tmp") as d:
        with tarfile.open(fileobj=io.BytesIO(got.stdout)) as tar:
            tar.extractall(d, filter="data")
        m = Path(d) / "data" / "sfx_manifest.json"
        return authored_texts(Path(d)), (json.loads(m.read_text()).get("sfx", {}) if m.is_file() else {})


def texts_at_ref(repo: Path, ref: str) -> set:
    """authored_texts of the data/ tree at a git ref."""
    return data_at_ref(repo, ref)[0]


def newer_recordings(base_sfx: dict, ref_sfx: dict) -> list:
    """hero/boss lines REF's manifest records and BASE's does not: BASE is behind, so those takes go unjudged."""
    return sorted(k for k in ref_sfx if k.startswith(("hero_line_", "boss_line_")) and k not in base_sfx)


def unspoken_sides(repo: Path, base: str, ref: str) -> tuple:
    """(sfx, here, there) for --unspoken-on, both sides read from refs; an empty side is refused, since it would report a false clean."""
    here, sfx = data_at_ref(repo, base)
    there, ref_sfx = data_at_ref(repo, ref)
    ahead = newer_recordings(sfx, ref_sfx)
    if ahead:
        print(f"  WARNING: {ref} records {len(ahead)} line(s) {base} does not (e.g. {ahead[0]}), so {base} is behind "
              "and those takes are not judged: fetch, or pass a newer --unspoken-base", flush=True)
    if not any(k.startswith(("hero_line_", "boss_line_")) for k in sfx):
        _unreadable(f"{base!r} has no recorded hero_line/boss_line in its manifest, so nothing could be judged")
    for name, side in ((base, here), (ref, there)):
        if not side:
            _unreadable(f"{name!r} has no authored dialogue under data/, so a 0 would be a false clean")
    return sfx, here, there


def unspoken_on(sfx: dict, here: set, there: set) -> list:
    """Recorded lines this tree's dialogue still speaks and `there` no longer does: what a dialogue branch would leave unplayed."""
    return sorted(set(unreached_lines(sfx, there)) - set(unreached_lines(sfx, here)))


def _a_ref_is_read_without_a_checkout() -> bool:
    """Both sides and the manifest come from committed refs, never the working tree; an unreadable or empty side exits 2."""
    def code(fn):
        try:
            fn()
            return 0
        except SystemExit as e:
            return e.code
        except Exception:
            return -1
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        r = Path(d)
        (r / "data").mkdir()
        (r / "tmp").mkdir()
        g = ["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"]
        subprocess.run(g + ["init", "-q"], check=True, capture_output=True)
        def commit(steps, sfx):
            (r / "data" / "x.json").write_text(json.dumps({"steps": [{"text": t} for t in steps]}))
            if sfx is None:
                (r / "data" / "sfx_manifest.json").unlink(missing_ok=True)
            else:
                (r / "data" / "sfx_manifest.json").write_text(json.dumps({"sfx": sfx}))
            for cmd in (["add", "-A", "data"], ["commit", "-q", "-m", "c"]):
                subprocess.run(g + cmd, check=True, capture_output=True)
        rec = {"hero_line_a_0001": {"line": "Kept line."}, "boss_line_b_01": {"line": "Edited away line."}}
        commit(["Kept line.", "Edited away line."], rec)
        commit(["Kept line."], rec)
        commit([], None)
        commit(["Kept line."], None)
        (r / "data" / "x.json").write_text(json.dumps({"steps": [{"text": "Kept line."}, {"text": "Edited away line."}]}))
        try:
            judged = unspoken_on(*unspoken_sides(r, "HEAD~3", "HEAD~2")) == ["boss_line_b_01"]
            tree_unused = unspoken_on(*unspoken_sides(r, "HEAD~2", "HEAD~2")) == []
        except SystemExit:
            return False
        return (judged and tree_unused
                and code(lambda: data_at_ref(r, "no-such-ref")) == 2
                and code(lambda: unspoken_sides(r, "HEAD~3", "HEAD~1")) == 2
                and code(lambda: unspoken_sides(r, "HEAD~1", "HEAD~3")) == 2
                and code(lambda: unspoken_sides(r, "HEAD", "HEAD~3")) == 2)


def elevenlabs_take(e: dict) -> bool:
    """A take made with ElevenLabs (prompt_influence is its sound-generation parameter): struktured keeps those files on disk."""
    return "prompt_influence" in e or any("eleven" in str(e.get(f, "")).lower() for f in ("model", "voice", "source"))


def keep_note(e: dict) -> str:
    return "  (ElevenLabs take: keep the file, never a clone reference)" if elevenlabs_take(e) else ""


DROP_CAP = 25


def drop_unreached(repo: Path, apply: bool, anyway: bool = False) -> tuple:
    """Recordings no dialogue reaches, minus ElevenLabs takes (kept on disk); with apply, delete their entries, OGGs and sidecars.
    --apply refuses on an empty authored set (wrong --repo, partial data/) or more than DROP_CAP drops, unless anyway."""
    mp = repo / "data" / "sfx_manifest.json"
    manifest = json.loads(mp.read_text())
    sfx = manifest["sfx"]
    texts = authored_texts(repo)
    if apply and not texts:
        raise SystemExit(f"--drop-unreached --apply refused: {repo / 'data'} holds no authored dialogue, so every recording would read as unreached")
    gone = unreached_lines(sfx, texts)
    kept = [k for k in gone if elevenlabs_take(sfx[k])]
    drop = [k for k in gone if k not in kept]
    if apply and len(drop) > DROP_CAP and not anyway:
        raise SystemExit(f"--drop-unreached --apply refused: {len(drop)} recordings would be deleted, over the cap of {DROP_CAP}"
                         " (a partial data/ or the wrong --repo reads as mass orphaning); check the dry run, then add --drop-anyway")
    if apply and drop:
        for k in drop:
            f = sfx.pop(k)["file"]
            if not any(isinstance(e, dict) and e.get("file") == f for e in sfx.values()):
                for q in (repo / f, repo / (f + ".import")):
                    q.unlink(missing_ok=True)
        mp.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    return drop, kept


def _drop_unreached_case() -> dict:
    """A fixture repo: one reached take, one orphan, one ElevenLabs orphan, one orphan sharing its file with a reached key."""
    with tempfile.TemporaryDirectory() as d:
        r = Path(d)
        (r / "data" / "cutscenes").mkdir(parents=True)
        (r / "assets" / "audio" / "sfx").mkdir(parents=True)
        (r / "data" / "cutscenes" / "c.json").write_text(json.dumps({"steps": [{"speaker": "Mage", "text": "Still said."}]}))
        sfx = {"hero_line_mage_0001": {"speaker": "Mage", "line": "Still said.", "file": "assets/audio/sfx/a.ogg"},
               "hero_line_mage_0002": {"speaker": "Mage", "line": "Cut line.", "file": "assets/audio/sfx/b.ogg"},
               "hero_line_fighter_0001": {"speaker": "Fighter", "line": "Cut too.", "model": "eleven_multilingual_v2", "file": "assets/audio/sfx/c.ogg"},
               "hero_line_mage_0003": {"speaker": "Mage", "line": "Old twin.", "file": "assets/audio/sfx/a.ogg"}}
        (r / "data" / "sfx_manifest.json").write_text(json.dumps({"version": 3, "sfx": sfx}))
        for n in "abc":
            (r / "assets" / "audio" / "sfx" / f"{n}.ogg").write_bytes(b"OggS")
            (r / "assets" / "audio" / "sfx" / f"{n}.ogg.import").write_text("x")
        many = dict(sfx, **{f"hero_line_mage_{n:04}": {"speaker": "Mage", "line": f"Gone {n}.", "file": "assets/audio/sfx/b.ogg"} for n in range(10, 10 + DROP_CAP)})
        (r / "data" / "sfx_manifest.json").write_text(json.dumps({"version": 3, "sfx": many}))
        over = _exits(lambda: drop_unreached(r, True)) and len(json.loads((r / "data" / "sfx_manifest.json").read_text())["sfx"]) == len(many)
        let: list = []
        over = (over and not _exits(lambda: let.append(drop_unreached(r, True, anyway=True))) and len(let[0][0]) == DROP_CAP + 2
                and len(json.loads((r / "data" / "sfx_manifest.json").read_text())["sfx"]) == 2)
        for n in "abc":
            (r / "assets" / "audio" / "sfx" / f"{n}.ogg").write_bytes(b"OggS")
            (r / "assets" / "audio" / "sfx" / f"{n}.ogg.import").write_text("x")
        (r / "data" / "cutscenes" / "c.json").rename(r / "c.json")
        (r / "data" / "sfx_manifest.json").write_text(json.dumps({"version": 3, "sfx": sfx}))
        empty = _exits(lambda: drop_unreached(r, True, anyway=True)) and (r / "assets" / "audio" / "sfx" / "b.ogg").exists()
        (r / "c.json").rename(r / "data" / "cutscenes" / "c.json")
        dry = drop_unreached(r, False)
        untouched = sorted(p.name for p in (r / "assets" / "audio" / "sfx").iterdir()) == ["a.ogg", "a.ogg.import", "b.ogg", "b.ogg.import", "c.ogg", "c.ogg.import"]
        done = drop_unreached(r, True)
        left = json.loads((r / "data" / "sfx_manifest.json").read_text())
        files = sorted(p.name for p in (r / "assets" / "audio" / "sfx").iterdir())
        return {"cap": over, "empty": empty,
                "drop": (dry == (["hero_line_mage_0002", "hero_line_mage_0003"], ["hero_line_fighter_0001"]) and untouched and done == dry
                         and sorted(left["sfx"]) == ["hero_line_fighter_0001", "hero_line_mage_0001"] and left["version"] == 3
                         and files == ["a.ogg", "a.ogg.import", "c.ogg", "c.ogg.import"])}


def unreached_lines(sfx: dict, texts: set) -> list:
    """hero_line and boss_line keys whose recorded line no authored text matches: the game finds a clip by its text, so an edit leaves it unplayed."""
    return sorted(k for k, e in sfx.items() if k.startswith(("hero_line_", "boss_line_")) and isinstance(e, dict) and e.get("line")
                  and _panel_text(e["line"]) not in texts)


def bark_texts(personas: dict) -> dict:
    """voice_<job>_<trigger>[_n] -> the text the bubble shows, from job_personas.json's trigger_voices (VoiceLines.variant_key)."""
    out = {}
    for job, d in (personas.get("jobs") or {}).items():
        for event, raw in (d.get("trigger_voices") or {}).items():
            for n, e in enumerate(raw if isinstance(raw, list) else [raw]):
                text = str(e.get("line", "")) if isinstance(e, dict) else ("" if e is None else str(e))
                if text:
                    out[f"voice_{job}_{event if n == 0 else f'{event}_{n}'}"] = text
    return out


def _strings(node, out: list) -> list:
    if isinstance(node, str):
        out.append(" ".join(node.split()))
    elif isinstance(node, dict):
        for v in node.values():
            _strings(v, out)
    elif isinstance(node, list):
        for v in node:
            _strings(v, out)
    return out


def recast_sources(keys: list, sfx: dict, data: Path) -> list:
    """The cutscene and quest files that speak each hero_line key's line, so --recast needs no file named; refuses a key spoken nowhere."""
    files = sorted(f for sub in ("cutscenes", "quests") for f in (data / sub).glob("*.json"))
    said = {f: _strings(json.loads(f.read_text(encoding="utf-8")), []) for f in files}
    found, lost = set(), []
    for key in keys:
        want = " ".join(str((sfx.get(key) or {}).get("line", "")).split())
        hits = [f for f in files if want and any(want in t for t in said[f])]
        found.update(hits)
        if not hits:
            lost.append(key)
    if lost:
        raise SystemExit(f"--recast names hero lines no cutscene or quest speaks: {', '.join(sorted(lost))}")
    return sorted(found)


def bark_recast_jobs(keys: list, texts: dict, sfx: dict, say: dict | None = None) -> list:
    """Render jobs for already-recorded party barks, under their own keys, saying the text their bubble shows."""
    jobs = []
    for key in keys:
        if key not in texts or not isinstance(sfx.get(key), dict):
            raise SystemExit(f"--recast names a bark with no text or no recording: {key}")
        job = key.split("_")[1]
        if job not in VOICE_META:
            raise SystemExit(f"--recast cannot render {key}: no free-engine voice for the {job} (Fighter waits on the Harry ruling)")
        text = texts[key]
        jobs.append({"job": job, "key": key, "existing_key": key, "recast": True, "speaker": VOICE_META[job]["speaker"],
                     "text": text, "spoken": (say or {}).get(key) or sfx[key].get("spoken") or spoken_form(text), "respelled": bool((say or {}).get(key)),
                     "file": "data/job_personas.json",
                     "scene": "party_barks", "cutscene_id": "party_barks", "index": 0})
    return jobs


TUNING = Path("tools") / "tts_server" / "voice_tuning.json"
# Glacius is not to be recorded (struktured); his clips keep the ice_dragon voice file.
BOSS_RECAST_BARRED = ("glacius", "ice_dragon")


_NARRATION = re.compile(r"^(.+?[.!?])\s+(['\"‘“])(?=[A-Z])(.*)$", re.S)


def stage_narration(line: str, speaker: str) -> tuple:
    """(narration, speech) when a line opens with a sentence ABOUT its speaker before the quoted speech, else ("", line).

    "The Lockward locks mid-stance. 'You did not attack.'" -> the first sentence is a stage direction, not something said."""
    got = _NARRATION.match(line or "")
    names = [w for w in re.findall(r"[a-z]+", re.sub(r"[_\s]+", " ", speaker or "").lower()) if w not in ("the", "of")]
    if not got or not any(w in got[1].lower() for w in names):
        return "", line
    speech = got[3].strip()
    close = {"'": "'", '"': '"', "‘": "’", "“": "”"}[got[2]]
    return got[1], speech[:-1] if speech.endswith(close) else speech


def _words(t: str) -> list:
    return re.findall(r"[a-z0-9]+", (t or "").lower())


def runs_on(expected: str, heard: str) -> bool:
    """The take carries on past the script's last word (a stray "DAH!" or "You."): words after its last match, or more words than written."""
    ws, wh = _words(spell_numbers(expected)), _words(spell_numbers(heard))
    if not ws or not wh:
        return False
    if ws[-1] in wh:
        return len(wh) - 1 - wh[::-1].index(ws[-1]) < len(wh) - 1
    return len(wh) > len(ws)


def is_speaker_label(label: str, speaker: str) -> bool:
    """True when every word of an opening "X:" is a word of the speaker's name: "Shadow Knight" is, "Clock cycle allocation" is not."""
    words = [w for w in _words(label) if w not in ("the", "of")]
    name = re.sub(r"_", " ", speaker or "")
    head = re.split(r"\bof\b", name, maxsplit=1, flags=re.I)[0]
    # "X of the Y": a label drawn only from Y ("Clock cycle: terminated.") is a status readout, not the speaker naming itself.
    return bool(words) and set(words) <= set(_words(name)) and (head == name or bool(set(words) & set(_words(head))))


def spoken_label(speech: str, spoken: str, speaker: str) -> str:
    """The speaker's own "Name:" a take says aloud before its speech; "" when it does not. Read off the take, so an unsigned line still catches it."""
    i = spoken.find(":")
    return spoken[:i + 1] if i >= 0 and is_speaker_label(spoken[:i], speaker) else ""


def dropped_label(speech: str, spoken: str, speaker: str) -> str:
    """The opening "X:" a take leaves unsaid when X is words of the line, not its speaker's name; "" when nothing is dropped or X names them.

    "Shadow Knight: Now you know the road." may be spoken without its label; "Purpose: unclear." may not."""
    i = speech.find(":")
    if i < 0 or not _words(spoken) or _words(spoken) != _words(speech[i + 1:]):
        return ""
    return "" if is_speaker_label(speech[:i], speaker) else speech[:i + 1]


def boss_recast_jobs(keys: list, sfx: dict, tuning: dict, say: dict | None = None) -> list:
    """Render jobs for recorded boss lines, under their own keys, in the voice and delivery each was recorded with."""
    jobs = []
    for key in keys:
        e = sfx.get(key)
        if not isinstance(e, dict) or not e.get("line"):
            raise SystemExit(f"--recast names a boss line with no recording: {key}")
        ref = re.search(r"voice_refs/(\S+?\.wav)", str(e.get("voice", "")))
        if any(b in key or (ref and b in ref.group(1)) for b in BOSS_RECAST_BARRED):
            raise SystemExit(f"--recast will not render {key}: Glacius is not to be recorded")
        got = re.search(r"exaggeration ([\d.]+) cfg ([\d.]+)", str(e.get("model", "")))
        if not ref or not got:
            raise SystemExit(f"--recast cannot render {key}: its entry names no voice_refs/ file or no exaggeration/cfg")
        tune = tuning.get(ref.group(1), {})
        meta = {"voice": ref.group(1), "voice_attr": e["voice"], "gender": e.get("voice_gender", ""), "exag": got[1], "cfg": got[2]}
        if (tune.get("exaggeration"), tune.get("cfg_weight")) != (float(got[1]), float(got[2])):
            meta["delivery"] = {"exaggeration": float(got[1]), "cfg_weight": float(got[2])}
        spoken = (say or {}).get(key) or e.get("spoken") or e["line"]
        narration, speech = stage_narration(e["line"], e.get("speaker", ""))
        if narration and spoken.startswith(narration):
            raise SystemExit(f"--recast will not render {key}: it would say its stage direction aloud ({narration!r}); "
                             f"give the speech alone with --say \"{key}={speech}\"")
        said = spoken_label(speech, spoken, e.get("speaker", ""))
        if said:
            rest = speech[len(said):] if speech.startswith(said) else speech
            rest = rest.strip().strip("'\"‘’“”")
            raise SystemExit(f"--recast will not render {key}: it would say its speaker's label {said!r} aloud; "
                             f"give the speech alone with --say \"{key}={rest}\"")
        label = dropped_label(speech, spoken, e.get("speaker", ""))
        if label:
            raise SystemExit(f"--recast will not render {key}: it would leave {label!r} unsaid, which is part of the line, "
                             f"not its speaker; give the whole speech with --say \"{key}={speech}\"")
        jobs.append({"job": key[len("boss_line_"):].rsplit("_", 1)[0], "key": key, "existing_key": key, "recast": True,
                     "speaker": e.get("speaker", ""), "text": e["line"], "spoken": spoken, "respelled": bool((say or {}).get(key)),
                     "file": "data/sfx_manifest.json", "scene": "boss_lines", "cutscene_id": "boss_lines", "index": 0, "meta": meta})
    return jobs


def boss_scene_jobs(speakers: list, sfx: dict, scenes: dict, tuning: dict) -> tuple:
    """(jobs, held): new recordings for a voiced boss's silent cutscene lines, in the one voice and delivery its recorded
    lines share, numbered after its last key. A line that opens with a stage direction or its speaker's label is held."""
    silent = silent_boss_scene_lines(sfx, scenes)
    jobs, held = [], []
    for who in speakers:
        if who not in silent:
            raise SystemExit(f"--boss-scenes: {who!r} has no silent cutscene line; voiced bosses with some: {', '.join(sorted(silent))}")
        cast: dict = {}
        for k, e in sorted(sfx.items()):
            if k.startswith("boss_line_") and isinstance(e, dict) and e.get("line") and str(e.get("speaker", "")) == who:
                ref = re.search(r"voice_refs/(\S+?\.wav)", str(e.get("voice", "")))
                got = re.search(r"exaggeration ([\d.]+) cfg ([\d.]+)", str(e.get("model", "")))
                cast.setdefault((ref.group(1), got[1], got[2]) if ref and got else None, []).append((k, e))
        if None in cast:
            raise SystemExit(f"--boss-scenes cannot cast {who!r}: a recorded line names no voice_refs/ file or no exaggeration/cfg")
        if len({w for w, _ex, _cfg in cast}) != 1:
            raise SystemExit(f"--boss-scenes cannot cast {who!r}: its recorded lines use {len({w for w, _ex, _cfg in cast})} voices, not one")
        everyone = sorted(r for v in cast.values() for r in v)
        (wav, ex, cfg), recs = max(cast.items(), key=lambda x: len(x[1]))
        if len(recs) * 2 <= len(everyone):
            raise SystemExit(f"--boss-scenes cannot cast {who!r}: no delivery is used by most of its {len(everyone)} recorded lines")
        recs = everyone
        if any(b in wav or any(b in k for k, _ in recs) for b in BOSS_RECAST_BARRED):
            raise SystemExit(f"--boss-scenes will not render {who!r}: Glacius is not to be recorded")
        ## A battle bark's key sorts first ("lightning_dragon_bark_..."), and a scene line filed under it is held to a bark's 1.5 s.
        stem = re.sub(r"(_bark_.*|_\d+)$", "", next((k for k, _ in recs if "_bark_" not in k), recs[0][0]))
        n = 1 + max((int(m.group(1)) for k in sfx if (m := re.fullmatch(re.escape(stem) + r"_(\d+)", k))), default=-1)
        tune = tuning.get(wav, {})
        meta = {"voice": wav, "voice_attr": recs[0][1]["voice"], "gender": recs[0][1].get("voice_gender", ""), "exag": ex, "cfg": cfg}
        if (tune.get("exaggeration"), tune.get("cfg_weight")) != (float(ex), float(cfg)):
            meta["delivery"] = {"exaggeration": float(ex), "cfg_weight": float(cfg)}
        seen: set = set()
        for scene, text in silent[who]:
            line = _line_key(text)
            if line in seen:
                continue
            seen.add(line)
            narration, speech = stage_narration(line, who)
            if narration or spoken_label(speech, speech, who):
                held.append((who, scene, line))
                continue
            key = f"{stem}_{n:02d}"
            n += 1
            jobs.append({"job": stem[len("boss_line_"):], "key": key, "existing_key": key, "recast": False, "speaker": who,
                         "text": line, "spoken": spoken_form(line), "respelled": False, "file": f"data/cutscenes/{scene}.json",
                         "scene": scene, "cutscene_id": scene, "index": n - 1, "meta": meta})
    return jobs, held


def boss_as_jobs(pairs: list, sfx: dict, scenes: dict, tuning: dict) -> tuple:
    """(jobs, held) for a boss a scene shows by another name than its recordings carry: SHOWN's silent lines in these scenes,
    in RECORDED's voice and numbering, stored under SHOWN, which is the name the game looks a line up by."""
    jobs, held = [], []
    for pair in pairs:
        shown, _, recorded = (x.strip() for x in pair.partition("="))
        if not shown or not recorded:
            raise SystemExit(f"--boss-as wants SHOWN=RECORDED, got {pair!r}")
        view = {k: dict(e, speaker=shown) for k, e in sfx.items()
                if k.startswith("boss_line_") and isinstance(e, dict) and str(e.get("speaker", "")) in (shown, recorded)}
        if not any(str(sfx[k].get("speaker", "")) == recorded for k in view):
            raise SystemExit(f"--boss-as: no boss is recorded as {recorded!r}")
        got, kept = boss_scene_jobs([shown], view, scenes, tuning)
        jobs += got
        held += kept
    return jobs, held


def audit_barks(sfx: dict, texts: dict, heard: dict) -> tuple:
    """(low, voiceless): barks whose take scores under the bar against the text their key shows, worst first, and texts with no clip.

    A bark carrying its own `line` is left to --audit, which already judges it; a take someone --cleared is left out until it changes."""
    low = []
    for key, want in texts.items():
        e = sfx.get(key)
        if isinstance(e, dict) and not e.get("line") and key in heard and not heard_ok(e):
            got = score_heard(want, heard[key])
            if got < 0.95:
                low.append((int(got * 100) / 100, key, want, heard[key]))  # truncate: a 0.949 must not print as the 0.95 bar
    return sorted(low), sorted(k for k in texts if k not in sfx)


def bark_take(repo: Path, entry: dict) -> str:
    """A hash of the take's audio bytes, or its source_sha when the clip is not on disk."""
    f = repo / str(entry.get("file") or "")
    if entry.get("file") and f.is_file():
        return hashlib.sha256(f.read_bytes()).hexdigest()[:16]
    return str(entry.get("source_sha") or "")


BOX_CHECK_EVERY = 25  # transcriptions between two looks at the box: a fold that starts mid-audit waits seconds, not for all of it


def bark_heard(repo: Path, sfx: dict, keys: list, cache: Path) -> dict:
    """What Whisper hears in each bark, cached by the take's audio so a re-record is transcribed again (source_sha is the TEXT).

    Transcribing hundreds of clips is as heavy as recording them, so it stops while a fold or publish holds the box; a full cache needs no box."""
    fresh = 0
    old = json.loads(cache.read_text()) if cache.exists() else {}
    if any(old.get(k, {}).get("sha") != bark_take(repo, sfx[k]) for k in keys):
        refuse_if_the_box_is_closed(step="transcription", kept="barks already heard")
        ensure_whisper_runtime()
    out = {}
    cache.parent.mkdir(parents=True, exist_ok=True)
    for k in keys:
        sha = bark_take(repo, sfx[k])
        hit = old.get(k)
        if hit and hit.get("sha") == sha:
            out[k] = hit["heard"]
            continue
        if fresh % BOX_CHECK_EVERY == 0:
            refuse_if_the_box_is_closed(step="transcription", kept="barks already heard")
        fresh += 1
        out[k] = whisper(repo / sfx[k]["file"])
        old[k] = {"sha": sha, "heard": out[k]}
        cache.write_text(json.dumps(old, indent=1, ensure_ascii=False) + "\n")
    return out


def _exits(fn) -> bool:
    """True when fn refuses with SystemExit."""
    try:
        fn()
    except SystemExit:
        return True
    return False


def _world_speakers_keep_their_lines() -> bool:
    """Bard and Busker share a job, but a clip for one cannot play for the other."""
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        repo = Path(d)
        data = repo / "data"
        (data / "cutscenes").mkdir(parents=True)
        (data / "job_world_names.json").write_text(json.dumps({"jobs": {"bard": {"steampunk": "Busker"}}}))
        scene = data / "cutscenes" / "s.json"
        scene.write_text(json.dumps({"steps": [{"speaker": sp, "text": t} for sp, t in
            [("Bard", "Come here."), ("Busker", "Come here."), ("busker", "'Come  here.'")]]}))
        jobs, _ = extract_jobs([scene], repo)
        if [(r["speaker"], r["index"]) for r in jobs] != [("Bard", 1), ("Busker", 2)]:
            return False
        key = "hero_line_bard_0007"
        (data / "sfx_manifest.json").write_text(json.dumps({"sfx": {key: {"speaker": "BUSKER", "line": "'Come here.'"}}}))
        jobs, _ = extract_jobs([scene], repo, frozenset({key}))
        if [(r["speaker"], r["existing_key"]) for r in jobs] != [("Busker", key)]:
            return False
        scene.write_text(json.dumps({"steps": [{"speaker": "Fighter", "text": t} for t in ("Done.", "Waiting.")]}))
        (data / "sfx_manifest.json").write_text(json.dumps({"sfx": {"hero_line_fighter_0003": {"speaker": "Fighter", "line": "Done."}}}))
        jobs, skipped = extract_jobs([scene], repo)
        return not jobs and [(r["text"], r["index"]) for r in skipped] == [("Waiting.", 4)]


def _a_reworded_line_keeps_its_key() -> bool:
    """A cutscene now saying NEW for a recorded OLD line: without --reword the key is lost, with it the key is re-taken saying NEW and found."""
    k, old, new = "hero_line_mage_0005", "After the Warden of the Mainspring fight.", "After the Standing Order fight."
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        repo = Path(d)
        (repo / "data" / "cutscenes").mkdir(parents=True)
        (repo / "data" / "sfx_manifest.json").write_text(json.dumps({"sfx": {k: {"speaker": "Mage", "line": old, "spoken": old, "seed": 7}}}))
        scene = repo / "data" / "cutscenes" / "s.json"
        scene.write_text(json.dumps({"id": "s", "steps": [{"speaker": "Mage", "text": new}]}))
        saved = dict(REWORDS)
        REWORDS.clear()
        try:
            try:
                extract_jobs([scene], repo, frozenset({k}))
                lost = False
            except SystemExit:
                lost = True
            REWORDS[k] = new
            got, _ = extract_jobs([scene], repo, frozenset({k}))
            found = recast_sources([k], _manifest_sfx(repo), repo / "data") == [scene]
        except SystemExit:
            return False
        finally:
            REWORDS.clear()
            REWORDS.update(saved)
        return lost and found and [(r["existing_key"], r.get("spoken")) for r in got] == [(k, new)]


def _cuda_preload_by_path() -> bool:
    """cuBLAS and cuDNN are loaded by FULL path from the first lib dir holding each; a dir without them is skipped."""
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        empty, cublas, cudnn = (Path(d) / n for n in ("empty", "cublas", "cudnn"))
        for x in (empty, cublas, cudnn):
            x.mkdir()
        (cublas / "libcublas.so.12").write_bytes(b"")
        (cudnn / "libcudnn.so.9").write_bytes(b"")
        seen: list[str] = []
        got = _preload_cuda_libs(f"{empty}:{cublas}:{cudnn}", load=seen.append)
        return got == list(CUDA_PRELOAD) and seen == [str(cublas / "libcublas.so.12"), str(cudnn / "libcudnn.so.9")]


def _the_box_is_read_like_box_busy() -> bool:
    """A stand-in box_busy.sh: a live fold marker or a publish stops the recorder; a dead marker, a free box or no script does not."""
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        d = Path(d)
        marker, stub = d / "BOX_BUSY", d / "box_busy.sh"
        stub.write_text(f'#!/usr/bin/env bash\n[ "$1" = --marker ] && {{ echo {marker}; exit 0; }}\n'
                        f'[ "$1" = --publish ] && [ -f {d}/pub ] && {{ echo v3.33.1-alpha cowir-deploy; exit 0; }}\nexit 1\n')
        stub.chmod(0o755)
        dead = next(p for p in range(4194303, 4000000, -1) if not Path(f"/proc/{p}").exists())
        free = box_closed_reason(stub) == ""
        marker.write_text(f"pid={os.getpid()}\nwhat=chain999\nsince=00:00:00Z\n")
        fold = box_closed_reason(stub)
        try:
            refuse_if_the_box_is_closed(stub)
            stops = False
        except SystemExit:
            stops = True
        marker.write_text(f"pid={dead}\nwhat=chain999\n")
        stale = box_closed_reason(stub) == ""
        (d / "pub").write_text("")
        pub = box_closed_reason(stub)
        gone = box_closed_reason(d / "absent.sh") == ""
        import contextlib, io
        broke = d / "broken.sh"
        broke.write_text('#!/usr/bin/env bash\n[ "$1" = --marker ] && exit 0\nexit 2\n')
        broke.chmod(0o755)
        heard = io.StringIO()
        with contextlib.redirect_stdout(heard):
            silent = box_closed_reason(broke)
        loud = "--marker printed no path" in heard.getvalue() and "--publish exited 2" in heard.getvalue()
        return (free and "a fold holds the box (chain999" in fold and stops and stale
                and pub.startswith("a publish holds the box (v3.33.1-alpha") and gone and silent == "" and loud)


def _bark_cache_survives_a_cut() -> bool:
    """A run cut off after one transcription keeps that one: the next run does not hear it again."""
    g, heard = globals(), []
    saved = g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"]
    g["refuse_if_the_box_is_closed"] = lambda *a, **k: None
    g["ensure_whisper_runtime"] = lambda: None

    def cut(path):
        if heard:
            raise KeyboardInterrupt
        heard.append(path.name)
        return "Hi."
    g["whisper"] = cut
    try:
        with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
            cache = Path(d) / "heard.json"
            sfx = {"voice_a_b": {"file": "b.ogg", "source_sha": "s1"}, "voice_a_c": {"file": "c.ogg", "source_sha": "s2"}}
            try:
                bark_heard(Path(d), sfx, ["voice_a_b", "voice_a_c"], cache)
            except KeyboardInterrupt:
                pass
            return cache.exists() and "voice_a_b" in json.loads(cache.read_text())
    finally:
        g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"] = saved


def _bark_rerecord_is_heard_again() -> bool:
    """A re-recorded bark keeps its text source_sha, so only its audio can tell the cache it is a new take."""
    g, heard = globals(), []
    saved = g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"]
    g["refuse_if_the_box_is_closed"] = lambda *a, **k: None
    g["ensure_whisper_runtime"] = lambda: None
    g["whisper"] = lambda path: heard.append(path.read_bytes()) or path.read_bytes().decode()
    try:
        with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
            cache, clip = Path(d) / "heard.json", Path(d) / "b.ogg"
            sfx = {"voice_a_b": {"file": "b.ogg", "source_sha": "text-hash"}}
            clip.write_bytes(b"Hi. Hi.")
            first = bark_heard(Path(d), sfx, ["voice_a_b"], cache)["voice_a_b"]
            clip.write_bytes(b"Hi.")
            second = bark_heard(Path(d), sfx, ["voice_a_b"], cache)["voice_a_b"]
            third = bark_heard(Path(d), sfx, ["voice_a_b"], cache)["voice_a_b"]
            return (first, second, third, len(heard)) == ("Hi. Hi.", "Hi.", "Hi.", 2)
    finally:
        g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"] = saved


def _bark_audit_waits_for_the_box() -> tuple:
    """(a closed box stops it before Whisper loads, a fold starting mid-audit stops it with the heard barks kept, a full cache runs regardless)."""
    g, calls = globals(), []
    saved = g["ensure_whisper_runtime"], g["whisper"], g["box_closed_reason"]
    g["ensure_whisper_runtime"] = lambda: calls.append("runtime")
    g["whisper"] = lambda path: calls.append("whisper") or "Hi."
    try:
        with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
            keys = [f"voice_a_{i:03d}" for i in range(60)]
            sfx, cache = {k: {"file": k, "source_sha": k} for k in keys}, Path(d) / "heard.json"
            hear = lambda ks: bark_heard(Path(d), sfx, ks, cache)
            g["box_closed_reason"] = lambda *a: "a fold holds the box"
            shut = _exits(lambda: hear(keys)) and calls == []
            g["box_closed_reason"] = lambda *a: "a fold holds the box" if len(calls) > 5 else ""
            mid = _exits(lambda: hear(keys)) and calls.count("whisper") == BOX_CHECK_EVERY == len(json.loads(cache.read_text()))
            g["box_closed_reason"] = lambda *a: "a fold holds the box"
            return shut, mid, len(hear(keys[:BOX_CHECK_EVERY])) == BOX_CHECK_EVERY
    finally:
        g["ensure_whisper_runtime"], g["whisper"], g["box_closed_reason"] = saved


def _bark_heard_runtime() -> tuple:
    """(a cache miss sets up the Whisper runtime before transcribing, a full cache hit sets up nothing)."""
    g, calls = globals(), []
    saved = g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"]
    g["refuse_if_the_box_is_closed"] = lambda *a, **k: None
    g["ensure_whisper_runtime"] = lambda: calls.append("runtime")
    g["whisper"] = lambda path: calls.append("whisper") or "Hi."
    try:
        with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
            cache, sfx = Path(d) / "heard.json", {"voice_a_b": {"file": "f.ogg", "source_sha": "s1"}}
            bark_heard(Path(d), sfx, ["voice_a_b"], cache)
            miss, calls[:] = calls[:], []
            bark_heard(Path(d), sfx, ["voice_a_b"], cache)
            return miss == ["runtime", "whisper"], calls == []
    finally:
        g["ensure_whisper_runtime"], g["whisper"], g["refuse_if_the_box_is_closed"] = saved


TAKE_ROOT = REPO


def take_of(entry: dict) -> str:
    """The take's own id: a hash of its audio bytes. source_sha hashes the TEXT for boss lines and barks, so a re-record keeps it."""
    f = TAKE_ROOT / str(entry.get("file") or "")
    if entry.get("file") and f.is_file():
        return hashlib.sha256(f.read_bytes()).hexdigest()[:16]
    return str(entry.get("source_sha") or "")


def heard_ok(entry: dict) -> bool:
    """True when someone listened to THIS take and cleared it: the clearance names the take's audio, so a re-record reopens it."""
    return bool(entry.get("listened_ok")) and entry.get("listened_ok") == take_of(entry)


def bark_look_alike_words(low: list) -> set:
    """Every script word and heard word that an under-the-bar bark swapped, for one pronouncing-dictionary lookup."""
    return {w for _got, _key, want, h in low for p in look_alikes(want, h) for w in p[:2]}


def split_homophones(low: list, pron: dict, sfx: dict = None) -> tuple:
    """(listen, homophones): a bark goes to homophones when writing each dictionary homophone Whisper chose (lute heard
    as loot, or court as caught from a voice that drops its r) as the script's word brings it up to the bar; anything
    else, or no dictionary, stays to listen to."""
    listen, homophones = [], []
    for row in low:
        _got, key, want, h = row
        nr = is_non_rhotic(((sfx or {}).get(key) or {}).get("voice", ""))
        hw = norm(spell_numbers(h)).split()
        swapped = False
        for w, hh, _x in look_alikes(want, h):
            if sound_of_pair(w, hh, pron, nr) in ("same", "same without r"):
                hw, swapped = [w if x == hh else x for x in hw], True
        (homophones if swapped and score_heard(want, " ".join(hw)) >= 0.95 else listen).append(row)
    return listen, homophones


def recast_arg(low: list) -> str:
    """The --recast value that re-records every under-the-bar bark this tool can voice, worst first; a Fighter bark is left out."""
    return ",".join(key for _got, key, _want, _h in low if key.split("_")[1] in VOICE_META)


def audit_recast_arg(rows: list, sfx: dict, skip: tuple = ()) -> str:
    """The --recast value for the audit's lines still to listen to that this tool can re-record: free-engine heroes and barks, and boss lines but Glacius."""
    keys = []
    for r in rows:
        k = r["key"]
        if r["homophones_only"] or r["cleared"] or k in skip:
            continue
        if k.startswith(("hero_line_", "voice_")):
            if k.split("_")[2 if k.startswith("hero_line_") else 1] in VOICE_META:
                keys.append(k)
        elif k.startswith("boss_line_"):
            ref = re.search(r"voice_refs/(\S+?\.wav)", str((sfx.get(k) or {}).get("voice", "")))
            if not any(b in k or (ref and b in ref.group(1)) for b in BOSS_RECAST_BARRED):
                keys.append(k)
    return ",".join(keys)


def split_voiceless(voiceless: list) -> tuple:
    """(to_record, waiting): barks with no clip that this tool can record, and those whose job has no free-engine voice (the Fighter waits on the Harry ruling)."""
    waits = [k for k in voiceless if k.split("_")[1] not in VOICE_META]
    return [k for k in voiceless if k not in waits], waits


def clear_listened(sfx: dict, keys: list) -> list:
    """Mark each key's current take as listened to. Refuses a key with no recorded take rather than clearing nothing."""
    missing = [k for k in keys if not (isinstance(sfx.get(k), dict) and sfx[k].get("source_sha"))]
    if missing:
        raise SystemExit(f"--cleared: no recorded take for {', '.join(missing)}")
    for k in keys:
        sfx[k]["listened_ok"] = take_of(sfx[k])
    return keys


def bark_playlist(low: list, sfx: dict, repo: Path) -> str:
    """The barks still to listen to as an extended M3U, worst first, titled like audit_playlist's."""
    out = ["#EXTM3U"]
    for _got, key, want, h in low:
        out.append(f"#EXTINF:-1,{key} | says: {' '.join(want.split())} | heard: {' '.join(h.split())}")
        out.append(str((repo / sfx[key]["file"]).resolve()))
    return "\n".join(out) + "\n"


def audit_playlist(rows: list, sfx: dict, repo: Path) -> str:
    """An extended M3U of the lines still to listen to, in audit order: each title is the key, the line and what Whisper heard."""
    out = ["#EXTM3U"]
    for r in rows:
        if r["homophones_only"] or r["cleared"]:
            continue
        e = sfx[r["key"]]
        line = " ".join((e.get("spoken") or e["line"]).split())
        out.append(f"#EXTINF:-1,{r['key']} | says: {line} | heard: {' '.join(r['heard'].split())}")
        out.append(str((repo / e["file"]).resolve()))
    return "\n".join(out) + "\n"

def listen_page(items: list, repo: Path) -> str:
    """One self-contained HTML page of the takes only an ear can judge: each with its text, what Whisper heard, why it is listed and its audio; ticks build the --cleared command."""
    import base64
    import html as H
    groups = {"listen": "A word may sound different", "below": "Transcript under the bar", "wordless": "No word to score", "bark": "Party bark under the bar"}
    rows = []
    for it in items:
        f = repo / str(it["file"])
        raw = f.read_bytes() if f.is_file() else b""
        audio = (f'<audio controls preload="none" src="data:audio/ogg;base64,{base64.b64encode(raw).decode()}"></audio>' if raw[:4] == b"OggS"
                 else f'<p class="missing">{"an LFS pointer, not audio: git lfs pull" if raw.startswith(b"version https://git-lfs") else "no audio file on disk"}</p>')
        rows.append(f'<li class="take" data-key="{H.escape(it["key"], quote=True)}"><div class="head"><label><input type="checkbox"> sounds right</label>'
                    f'<code>{H.escape(it["key"])}</code><span class="group">{H.escape(groups.get(it["group"], it["group"]))}</span></div>'
                    f'<p class="says">{H.escape(it["says"])}</p><p class="heard">Whisper heard: {H.escape(it["heard"])}</p>'
                    f'<p class="why">{H.escape(it["why"])}</p>{audio}</li>')
    body = "\n".join(rows) if rows else '<p class="empty">Nothing to listen to: every recorded take is scored, a homophone, or cleared.</p>'
    return f"""<!DOCTYPE html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Voice Listening List</title>
<meta name="claude:search" content="A listening list of recorded game voice lines that a speech recogniser could not confirm. Each card shows the line, what was heard, why it is listed and an audio player; ticking the ones that sound right builds a command to mark them cleared.">
<style>
:root {{ --bg:#f6f4ef; --card:#fffdf8; --fg:#24211c; --dim:#6b655b; --line:#ddd6c8; --accent:#8a4b16; }}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{ --bg:#1b1916; --card:#24211d; --fg:#ece6da; --dim:#a39b8d; --line:#3a352e; --accent:#e0a46a; color-scheme:dark }} }}
:root[data-theme="dark"] {{ --bg:#1b1916; --card:#24211d; --fg:#ece6da; --dim:#a39b8d; --line:#3a352e; --accent:#e0a46a; color-scheme:dark }}
body {{ background:var(--bg); color:var(--fg); font:15px/1.5 system-ui,sans-serif; padding-left:max(16px,env(safe-area-inset-left,0px)); padding-right:max(16px,env(safe-area-inset-right,0px)); padding-block:16px 120px; }}
main {{ max-width:46rem; margin:0 auto; }} h1 {{ font-size:1.4rem; text-wrap:balance; }}
ol {{ list-style:none; padding:0; display:grid; gap:12px; }}
.take {{ background:var(--card); border:1px solid var(--line); border-radius:8px; padding:12px; min-width:0; }}
.head {{ display:flex; flex-wrap:wrap; gap:8px 12px; align-items:center; }} code {{ overflow-wrap:anywhere; color:var(--dim); }}
.group {{ font-size:.75rem; letter-spacing:.04em; text-transform:uppercase; color:var(--accent); }}
.says {{ font-size:1.05rem; margin:.5em 0 .2em; }} .heard,.why {{ color:var(--dim); margin:.2em 0; }} audio {{ width:100%; margin-top:6px; }}
footer {{ position:fixed; left:0; right:0; bottom:0; background:var(--card); border-top:1px solid var(--line); padding:10px max(16px,env(safe-area-inset-right,0px)) calc(10px + env(safe-area-inset-bottom,0px)) max(16px,env(safe-area-inset-left,0px)); }}
#cmd {{ display:block; overflow-x:auto; white-space:pre; padding:6px; border:1px solid var(--line); border-radius:4px; }} button {{ margin-top:6px; }}
</style>
<main><h1>Voice Listening List</h1>
<p>{len(items)} take(s) only an ear can judge. Play each one; tick the ones that say their line right. The footer builds the command that records it.</p>
<ol>
{body}
</ol></main>
<footer><code id="cmd"></code><button type="button" id="copy">Copy command</button></footer>
<script>
const BASE = "uv run --no-project python3 tools/render_dialogue_voice.py --cleared ";
function keys() {{ return [...document.querySelectorAll(".take")].filter(li => li.querySelector("input").checked).map(li => li.dataset.key); }}
function draw() {{ const k = keys(); document.getElementById("cmd").textContent = k.length ? BASE + k.join(",") : "Tick a take that sounds right."; }}
document.addEventListener("change", draw); draw();
document.getElementById("copy").addEventListener("click", () => {{
  const t = document.getElementById("cmd").textContent;
  navigator.clipboard.writeText(t).catch(() => {{ const r = document.createRange(); r.selectNodeContents(document.getElementById("cmd")); const s = getSelection(); s.removeAllRanges(); s.addRange(r); }});
}});
</script>
"""


def bark_listen_items(low: list, sfx: dict) -> list:
    """--audit-barks' barks under the bar, worst first, as listen_page items."""
    return [{"key": key, "group": "bark", "says": want, "heard": h, "why": f"transcript scores {got:.2f}", "file": sfx[key]["file"]}
            for got, key, want, h in low]


def listen_items(rows: list, sfx: dict, held: dict) -> list:
    """The audit's look-alike lines still to listen to, then its below-bar and wordless lines, as listen_page items."""
    out = []
    for r in rows:
        if r["homophones_only"] or r["cleared"]:
            continue
        e = sfx[r["key"]]
        why = ", ".join(f"{w} heard as {h} ({snd})" for (w, h, _x), snd in zip(r["pairs"], r["sounds"]))
        v = (held.get(r["key"]) or {}) if isinstance(held.get(r["key"]), dict) else {}
        if v.get("verdict") and v.get("take") == take_of(e):
            why += f". A re-take was held: {v['verdict']}"
        out.append({"key": r["key"], "group": "listen", "says": str(e.get("spoken") or e["line"]), "heard": r["heard"], "why": why, "file": e["file"]})
    for k, sc in below_bar_lines(sfx):
        out.append({"key": k, "group": "below", "says": str(sfx[k].get("spoken") or sfx[k]["line"]), "heard": sfx[k]["whisper_heard"],
                    "why": f"transcript scores {sc:.2f} (a repeat or a restart swaps no word)", "file": sfx[k]["file"]})
    for k in line_only_lines(sfx):
        out.append({"key": k, "group": "below", "says": str(sfx[k]["spoken"]), "heard": sfx[k]["whisper_heard"],
                    "why": "heard as its line, not its respelling", "file": sfx[k]["file"]})
    for k in wordless_lines(sfx):
        out.append({"key": k, "group": "wordless", "says": str(sfx[k].get("spoken") or sfx[k]["line"]), "heard": sfx[k]["whisper_heard"],
                    "why": "no word to score", "file": sfx[k]["file"]})
    seen: set = set()
    return [it for it in out if not (it["key"] in seen or seen.add(it["key"]))]


def _listen_page_case() -> bool:
    """listen_page/listen_items on a temp repo: a key in two groups appears once, text is escaped, each take embeds its own bytes."""
    import base64
    with tempfile.TemporaryDirectory() as d:
        r = Path(d)
        (r / "a.ogg").write_bytes(b"OggS-aaa")
        (r / "b.ogg").write_bytes(b"version https://git-lfs.github.com/spec/v1\noid sha256:x\n")
        sfx = {"a": {"line": "Bread & <butter>", "whisper_heard": "Brain and butter", "file": "a.ogg"},
               "b": {"line": "Ow ow ow!", "whisper_heard": "Ow. Ow.", "file": "b.ogg"},
               "c": {"line": "...", "whisper_heard": "Mm-hmm", "file": "gone.ogg"}}
        rows = [{"key": "a", "pairs": [("bread", "brain", 0.5)], "sounds": ["differs"], "homophones_only": False, "cleared": False, "heard": "Brain and butter"},
                {"key": "z", "pairs": [("q", "cue", 0.5)], "sounds": ["same"], "homophones_only": True, "cleared": False, "heard": "cue"}]
        items = listen_items(rows, {**sfx, "z": {"line": "Queue it.", "whisper_heard": "Queue it.", "file": "a.ogg"}},
                             {"a": {"take": take_of(sfx["a"]), "verdict": "5 of 5 seeds heard 'bread' as 'brain'"}})
        page = listen_page(items, r)
        return ([i["key"] for i in items] == ["a", "b", "c"] and [i["group"] for i in items] == ["listen", "below", "wordless"]
                and "Bread &amp; &lt;butter&gt;" in page and "<butter>" not in page and "A re-take was held: 5 of 5" in page
                and page.count("data:audio/ogg;base64,") == 1 and base64.b64encode(b"OggS-aaa").decode() in page
                and "an LFS pointer, not audio" in page and "no audio file on disk" in page and page.count('class="take"') == 3
                and "--cleared " in page and "Nothing to listen to" in listen_page([], r)
                and page.startswith("<!DOCTYPE html>") and '<meta charset="utf-8">' in page[:200])


def audit_text(e: dict) -> str:
    """The rendering a take is judged against, as score_take does: a respelled take heard as its line ("Yesss." heard "Yes.") is audited against the line; LINE ONLY lists it for an ear instead."""
    spoken, line, heard = str(e.get("spoken") or ""), str(e["line"]), str(e["whisper_heard"])
    return line if not spoken or score_heard(line, heard) > score_heard(spoken, heard) else spoken


def audit_manifest(sfx: dict, pron: dict = None, base: dict = None) -> list:
    """Every recorded line with a look-alike credit: lines with a different-sounding word first, homophone-only lines last."""
    rows = []
    for key, e in sfx.items():
        if not (isinstance(e, dict) and e.get("whisper_heard") and e.get("line")):
            continue
        pairs = look_alikes(audit_text(e), e["whisper_heard"])
        if pairs:
            rows.append({"key": key, "pairs": pairs, "weakest": min(p[2] for p in pairs), "heard": e["whisper_heard"]})
    for r in rows:
        nr = is_non_rhotic(sfx[r["key"]].get("voice", ""))
        r["sounds"] = [sound_of_pair(w, h, pron or {}, nr) for w, h, _ in r["pairs"]]
        for i, (w, h, _) in enumerate(r["pairs"]):
            n = "" if r["sounds"][i] in ("same", "same without r") else split_sound(w, h, heard_after(r["heard"], h), pron or {})
            if n:
                r["sounds"][i] = f"same as '{h} {n}'"
        r["homophones_only"] = all(x in ("same", "same without r") or x.startswith("same as '") for x in r["sounds"])
        r["cleared"] = heard_ok(sfx[r["key"]])
        if base is not None:
            r["status"] = take_status(r["key"], sfx, base)
    return sorted(rows, key=lambda r: (r["cleared"], r["homophones_only"], r["weakest"], r["key"]))


def _drops(expected: str, heard: str) -> list:
    from collections import Counter
    aw = norm(expected).split()
    return dropped_words(Counter(aw), Counter(norm(heard).split()), number_glue(aw), fused_pairs(aw))


def _audit_after_clear() -> tuple:
    sfx = {"k": {"line": "Bread for the road.", "whisper_heard": "Brain for the road.", "source_sha": "aaaa"}}
    before = audit_manifest(sfx, {})[0]["cleared"]
    clear_listened(sfx, ["k"])
    after = audit_manifest(sfx, {})[0]["cleared"]
    sfx["k"] = recast_entry(sfx["k"], {"source_sha": "bbbb", "whisper_heard": "Brain for the road."})
    return (not before and after, not audit_manifest(sfx, {})[0]["cleared"])


def _playlist_holds_the_listen_list() -> bool:
    sfx = {"swap": {"line": "Bread for the road.", "whisper_heard": "Brain for the road.", "source_sha": "a", "file": "a.ogg"},
           "done": {"line": "Bread for the road.", "whisper_heard": "Brain for the road.", "source_sha": "b", "file": "b.ogg", "listened_ok": "b"},
           "homo": {"line": "The queue is yours.", "whisper_heard": "The cue is yours.", "source_sha": "c", "file": "c.ogg"}}
    pron = {"queue": ["K Y UW1"], "cue": ["K Y UW1"], "bread": ["B R EH1 D"], "brain": ["B R EY1 N"]}
    paths = [x for x in audit_playlist(audit_manifest(sfx, pron), sfx, Path("/r")).splitlines() if not x.startswith("#")]
    return paths == [str(Path("/r/a.ogg").resolve())]


_OW = "boss_line_lightning_dragon_bark_big_hit_0"


def _ow_take(**kw) -> dict:
    return {"key": _OW, "recast": True, "line": "Ow-ow-ow!", "whisper_heard": "Ow, ow, ow.", "whisper_score": 1.0, "duration": 1.48, **kw}


def _overlong_bark_gives_way() -> bool:
    olds = {_OW: "Ow, ow, ow."}
    return (len(recast_keeps([_ow_take()], olds, {_OW: 2.08})[0]) == 1 and recast_keeps([_ow_take()], olds, {_OW: 1.41})[0] == []
            and recast_keeps([_ow_take(whisper_heard="Ow.", whisper_score=0.5)], olds, {_OW: 2.08})[0] == [])


def _overlong_bark_is_held() -> bool:
    long = {"duration": 2.08}
    return (recast_keeps([_ow_take(**long)], {_OW: "Ow. Ow."}, {_OW: 1.41})[0] == []
            and recast_keeps([_ow_take(respelled=True, **long)], {_OW: "Ow. Ow."}, {_OW: 1.41})[0] == []
            and len(recast_keeps([_ow_take(key="boss_line_voltharion_3", **long)], {"boss_line_voltharion_3": "Ow. Ow."})[0]) == 1)


def _shipped_bark_is_measured() -> bool:
    import contextlib, io
    with tempfile.TemporaryDirectory() as d:
        repo = Path(d)
        (repo / "data").mkdir()
        got = []
        for secs in (2.08, 1.41):
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "lavfi", "-i", f"sine=duration={secs}", str(repo / "ow.ogg")], check=True)
            entry = {"file": "ow.ogg", "line": "Ow-ow-ow!", "whisper_heard": "Ow, ow, ow.", "source_sha": "x"}
            (repo / "data/sfx_manifest.json").write_text(json.dumps({"sfx": {_OW: entry}}))
            with contextlib.redirect_stdout(io.StringIO()):
                got.append(len(keep_better_takes([_ow_take()], repo)))
        return got == [1, 0]


def _bark_sha_is_its_text() -> bool:
    with tempfile.TemporaryDirectory() as d:
        ogg = Path(d) / "a.ogg"
        ogg.write_bytes(b"take audio")
        line = "Mercy, delivered firmly."
        bark = take_source_sha({"scene": "party_barks"}, line, ogg)
        scene = take_source_sha({"scene": "w1_intro"}, line, ogg)
        return bark == hashlib.sha256(line.encode()).hexdigest()[:16] == "78c46fc3844f7d8f" and scene == hashlib.sha256(b"take audio").hexdigest()[:16]


_BOSS_TUNE = {"pyrroth.wav": {"exaggeration": 0.6, "cfg_weight": 0.4}, "glacius.wav": {"exaggeration": 0.5, "cfg_weight": 0.5}}
_BOSS_SFX = {
    "boss_line_pyrroth_31": {"line": "Burn.", "speaker": "Pyrroth", "voice": "Chatterbox clone, voice_refs/pyrroth.wav (CC BY 4.0)",
                             "voice_gender": "male", "model": "chatterbox 0.1.7 (resemble-ai) local · exaggeration 0.6 cfg 0.4"},
    "boss_line_glacius_02": {"line": "Freeze.", "voice": "voice_refs/glacius.wav", "model": "local · exaggeration 0.5 cfg 0.5"},
    "boss_line_frost_03": {"line": "Freeze.", "voice": "voice_refs/glacius.wav", "model": "local · exaggeration 0.5 cfg 0.5"},
}


_LOCK = {"line": "The Lockward locks mid-stance. 'You did not attack. You took.'", "speaker": "Lockward",
         "voice": "voice_refs/lockward.wav", "model": "local · exaggeration 0.4 cfg 0.5"}


def _narrated_refusal(spoken=None, say=None) -> str:
    e = dict(_LOCK, **({"spoken": spoken} if spoken else {}))
    try:
        boss_recast_jobs(["boss_line_lockward_20"], {"boss_line_lockward_20": e}, {}, say)
    except SystemExit as x:
        return str(x)
    return ""


def _sources_probe() -> tuple:
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        (root / "cutscenes").mkdir()
        (root / "quests").mkdir()
        (root / "cutscenes" / "a.json").write_text(json.dumps({"steps": [{"speaker": "Mage", "text": "One.  Two."}]}))
        (root / "quests" / "q.json").write_text(json.dumps({"stages": [{"lines": ["Mage: The Guild \u2014 waits."]}]}))
        (root / "cutscenes" / "b.json").write_text(json.dumps({"steps": [{"speaker": "Bard", "text": "Elsewhere."}]}))
        sfx = {"hero_line_mage_0001": {"line": "One. Two."}, "hero_line_mage_0002": {"line": "The Guild — waits."},
               "hero_line_mage_0003": {"line": "Never written."}}
        try:
            got = [f.relative_to(root).as_posix() for f in recast_sources(["hero_line_mage_0001", "hero_line_mage_0002"], sfx, root)]
        except SystemExit as x:
            got = [str(x)]
        try:
            recast_sources(["hero_line_mage_0003"], sfx, root)
            lost = ""
        except SystemExit as x:
            lost = str(x)
    return got, lost


def _label_refusal(say=None, line="Purpose: unclear.", spoken="Unclear.", speaker="Calibrant") -> str:
    e = {"line": line, "spoken": spoken, "speaker": speaker,
         "voice": "voice_refs/the_calibrant.wav", "model": "local · exaggeration 0.35 cfg 0.5"}
    try:
        boss_recast_jobs(["boss_line_x_1"], {"boss_line_x_1": e}, {}, say)
    except SystemExit as x:
        return str(x)
    return ""


def _boss_take_sha() -> str:
    """take_source_sha for a boss take whose audio is NOT its line, so hashing the wrong one shows."""
    with tempfile.TemporaryDirectory() as d:
        ogg = Path(d) / "t.ogg"
        ogg.write_bytes(b"not the line")
        return take_source_sha({"scene": "boss_lines"}, "Burn.", ogg)


def _refuses(fn) -> bool:
    try:
        fn()
    except SystemExit:
        return True
    return False


def _scene_key_beside_barks() -> list:
    sfx = dict([_boss_rec("boss_line_a_dragon_bark_big_hit_0", "Ow.", "Volt", "volt.wav"), _boss_rec("boss_line_volt_00", "Hello.", "Volt", "volt.wav")])
    scenes = {"s": {"steps": [{"speaker": "Volt", "text": "When I pull the storm in, duck."}]}}
    return [j["key"] for j in boss_scene_jobs(["Volt"], sfx, scenes, {})[0]]


def _bark_after_clear() -> bool:
    sfx = {"voice_a_b": {"file": "f", "source_sha": "aa"}}
    texts, heard = {"voice_a_b": "Hi. Bye."}, {"voice_a_b": "Bye."}
    before = audit_barks(sfx, texts, heard)[0]
    clear_listened(sfx, ["voice_a_b"])
    after = audit_barks(sfx, texts, heard)[0]
    sfx["voice_a_b"]["source_sha"] = "bb"
    return len(before) == 1 and after == [] and len(audit_barks(sfx, texts, heard)[0]) == 1


def _bark_playlist_order() -> bool:
    sfx = {"voice_a_b": {"file": "a.ogg"}, "voice_a_c": {"file": "c.ogg"}}
    low, _ = audit_barks(sfx, {"voice_a_b": "Hi. Bye.", "voice_a_c": "Surprise."}, {"voice_a_b": "Bye.", "voice_a_c": "Guzz."})
    paths = [x for x in bark_playlist(low, sfx, Path("/r")).splitlines() if not x.startswith("#")]
    return paths == [str(Path("/r/c.ogg").resolve()), str(Path("/r/a.ogg").resolve())]


def _rerecord_same_text_reopens() -> bool:
    global TAKE_ROOT
    keep, root = TAKE_ROOT, REPO / "tmp" / "selftest_take"
    root.mkdir(parents=True, exist_ok=True)
    try:
        TAKE_ROOT = root
        (root / "t.ogg").write_bytes(b"take one")
        sfx = {"k": {"line": "Burn.", "whisper_heard": "Bird.", "source_sha": "text-hash", "file": "t.ogg"}}
        clear_listened(sfx, ["k"])
        first = heard_ok(sfx["k"])
        (root / "t.ogg").write_bytes(b"take two")
        return first and not heard_ok(sfx["k"])
    finally:
        TAKE_ROOT = keep
        (root / "t.ogg").unlink(missing_ok=True)


def _clear_refuses() -> bool:
    try:
        clear_listened({"k": {"line": "x"}}, ["k"])
    except SystemExit:
        return True
    return False


def _boss_rec(key: str, line: str, who: str, wav: str, ex: str = "0.4") -> tuple:
    return key, {"line": line, "speaker": who, "voice": f"clone, voice_refs/{wav} (CC BY 4.0)", "model": f"cb · exaggeration {ex} cfg 0.5"}


_SCENE_FIX = (dict([_boss_rec("boss_line_arb_00", "Pop quiz.", "Arbiter", "arb.wav"), _boss_rec("boss_line_arb_01", "Wrong.", "Arbiter", "arb.wav"),
                    _boss_rec("boss_line_two_00", "A.", "Two", "t1.wav"), _boss_rec("boss_line_two_01", "B.", "Two", "t2.wav"), _boss_rec("boss_line_two_02", "E.", "Two", "t1.wav"),
                    _boss_rec("boss_line_ice_dragon_00", "Cold.", "Glacius", "ice_dragon.wav")]),
              {"w2_a": {"steps": [{"speaker": "Arbiter", "text": "Order."}, {"speaker": "Arbiter", "text": "Wrong."},
                                  {"speaker": "Arbiter", "text": "The Arbiter sighs. 'Again.'"}, {"speaker": "Two", "text": "C."},
                                  {"speaker": "Glacius", "text": "Colder."}]},
               "w2_b": {"steps": [{"speaker": "Arbiter", "text": "Grade: F."}, {"speaker": "Arbiter", "text": "Order."}]}},
              {})


def _cast_exags(who: list, sfx: dict, scenes: dict) -> list:
    try:
        return [j["meta"]["exag"] for j in boss_scene_jobs(who, sfx, scenes, {})[0]]
    except SystemExit as e:
        return [str(e)]


def _scene_refusal_in(who: str, sfx: dict) -> str:
    try:
        boss_scene_jobs([who], sfx, {"s": {"steps": [{"speaker": who, "text": "Z."}]}}, {})
    except SystemExit as e:
        return str(e)
    return ""


def _refusal_text(fn) -> str:
    try:
        fn()
    except SystemExit as e:
        return str(e)
    return ""


def _scene_refusal(who: str) -> str:
    try:
        boss_scene_jobs([who], *_SCENE_FIX)
    except SystemExit as e:
        return str(e)
    return ""


def _say_probe() -> tuple:
    say = {"boss_line_pyrroth_31": "Burrn.", "hero_line_mage_0010": "Court magic."}
    kept = say_for_dialogue(say, frozenset({"boss_line_pyrroth_31", "hero_line_mage_0010"}), {"boss_line_pyrroth_31"})
    try:
        say_for_dialogue({"boss_line_x_9": "Hi."}, frozenset({"boss_line_pyrroth_31"}), {"boss_line_pyrroth_31"})
        stray = ""
    except SystemExit as e:
        stray = str(e)
    return kept, stray


_RHO = {"court": ["K AO1 R T"], "caught": ["K AA1 T", "K AO1 T"], "mana": ["M AA1 N AH0"], "manor": ["M AE1 N ER0"],
        "manna": ["M AE1 N AH0"], "rights": ["R AY1 T S"], "writes": ["R AY1 T S"], "magic": ["M AE1 JH IH0 K"],
        "is": ["IH1 Z"], "in": ["IH0 N"], "session": ["S EH1 SH AH0 N"]}


def _packed_probe() -> tuple:
    import tempfile
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        r = Path(d)
        (r / "a.ogg").write_bytes(b"x" * 100)
        (r / "b.ogg").write_bytes(b"x" * 50)
        (r / ".godot").mkdir()
        (r / ".godot" / "a.res").write_bytes(b"y" * 130)
        (r / "a.ogg.import").write_text('[remap]\npath="res://.godot/a.res"\n')
        (r / "b.ogg.import").write_text('[remap]\npath="res://.godot/gone.res"\n')
        sfx = {"a": {"file": "a.ogg"}, "b": {"file": "b.ogg"}, "c": {"file": "missing.ogg"}}
        try:
            both = packed_clip_sizes(r, sfx)
            (r / "a.ogg.import").unlink()
            return both, packed_clip_sizes(r, sfx)
        except OSError as e:
            return ({}, f"raised {e}"), ({}, "")


def _stage_probe() -> tuple:
    with tempfile.TemporaryDirectory(dir=REPO / "tmp") as d:
        refs, voices = Path(d) / "refs", Path(d) / "voices"
        refs.mkdir(), voices.mkdir()
        (refs / "new.wav").write_bytes(b"ref"), (refs / "have.wav").write_bytes(b"ref")
        (voices / "have.wav").write_bytes(b"server's own")
        jobs = [{"job": "x", "meta": {"voice": v}} for v in ("new.wav", "have.wav", "gone.wav", "new.wav")]
        copied, absent = stage_voices(jobs, voices, refs)
        return copied, absent, (voices / "have.wav").read_bytes() if (voices / "new.wav").is_file() and (voices / "new.wav").read_bytes() == b"ref" else b"not copied"


def selftest() -> int:
    """Arms for score_heard: each must hold, or a take that drops words can be accepted."""
    arms = [
        ("a fold or a publish holding the box stops the recorder before a take; a dead marker or a free box does not; a broken box_busy warns", _the_box_is_read_like_box_busy()),
        ("the recorder asks the box before loading Whisper, and again before every take", (lambda src: -1 < src.find("refuse_if_the_box_is_closed()") < src.find("ensure_whisper_runtime()") and "        refuse_if_the_box_is_closed()\n        job = " in src)(__import__("inspect").getsource(render_jobs))),
        ("exact", score_heard("The same hand as the chart.", "the same hand as the chart,") == 1.0),
        ("dropped word stays under the bar", score_heard("The same hand as the chart.", "Same hand as the chart. Ha!") < 0.95),
        ("dropped word, nothing added, stays under", score_heard("The same hand as the chart.", "Same hand as the chart.") < 0.95),
        ("a long line missing one short word stays under", score_heard("They wanted to see how we handled being disoriented. There's a difference between lost and observed.", "They wanted to see how we handled being disoriented. There's difference between lost and observed.") < 0.95),
        ("a British spelling is not a drop", score_heard("You shuffle your favorite to the back.", "You shuffle your favourite to the back.") >= 0.95),
        ("a numeral is not a drop", _drops("We've had about forty percent of each, so far.", "We've had about 40% of each, so far.") == []),
        ("a misheard name is not a drop", score_heard("Mordaine wrote a guide to defeating her?", "Mordain wrote a guide to defeating her?") >= 0.95),
        ("a fused possessive is not a drop", _drops("Square's that way.", "Squares that way.") == []),
        ("a held re-take says whose ear failed: one substitute on most seeds is an ear (Whisper's or the accent), a scatter is the delivery; a seed that said it says nothing, and under 3 seeds says too few",
         "Whisper's ear" in mishearing_verdict("The mana here is under pressure.", "The manor here is under pressure.", ["The manor here is under pressure."] * 5)
         and "the delivery" in mishearing_verdict("MEASURING. Hold still.", "MEA assuring hold still",
                                                  ["MEA assuring hold still", "Emmy assuring. Hold still.", "Mashering. Hold still.", "Maturing. Hold still."])
         and mishearing_verdict("The mana here is under pressure.", "The manor here is under pressure.",
                                ["The manor here is under pressure.", "The mana here is under pressure."]) == ""
         and mishearing_verdict("Bread for the road.", "Bread for the road.", ["Brain for the road."]) == ""
         and (lambda v: "accent" in v and "'vaults'" in v and "as the shipped take does" not in v)(mishearing_verdict(
             "You throw volts at a volt dragon!", "You throw bolts at a Volt Dragon,",
             ["You throw vaults at a vault dragon."] * 6 + ["You throw vault to the vault dragon.", "You throw bolts at a Volt Dragon,"]))
         and "as the shipped take does" in mishearing_verdict("The mana here is under pressure.", "The manor here is under pressure.", ["The manor here is under pressure."] * 5)
         and mishearing_verdict("The mana here is under pressure.", "The manor here is under pressure.", ["The manor here is under pressure."] * 2) == "'mana': too few seeds (2) to say whose ear failed (listen)"
         and mishearing_verdict("The mana here is under pressure.", "The manor here is under pressure.", ["The manor here is under pressure."] * 3).startswith("3 of 3 seeds")),
        ("every seed's hearing reaches the held-take verdict", (lambda body: -1 < body("render_jobs").find("seeds_heard.append(heard)")
         < body("render_jobs").find('"seeds_heard": list(seeds_heard)') and "why = mishearing_verdict(" in body("keep_better_takes"))(
            lambda fn: (lambda src: src[src.find(f"\ndef {fn}("):src.find("\ndef ", src.find(f"\ndef {fn}(") + 1)])(Path(__file__).read_text()))),
        ("the audit does not re-suggest a take a --recast held on an ear, until that take changes or the verdict was the delivery",
         (lambda rows, sfx: held_ears(rows, sfx, {
             "hero_line_mage_a": {"take": "t1", "verdict": "5 of 5 seeds heard 'x' as 'y': likely Whisper's ear or the voice's accent, not the take"},
             "hero_line_mage_b": {"take": "old", "verdict": "5 of 5 seeds heard 'x' as 'y': likely Whisper's ear or the voice's accent, not the take"},
             "hero_line_mage_c": {"take": "t3", "verdict": "no seed (5) said 'x'; the seeds heard it 3 ways (p, q, r): likely the delivery (try --say KEY=<respelling>)"},
             "hero_line_mage_e": {"take": "t5", "verdict": "5 of 5 seeds heard 'x' as 'y': likely Whisper's ear or the voice's accent, not the take; no seed (5) said 'z'; the seeds heard it 3 ways (p, q, r): likely the delivery (try --say KEY=<respelling>)"},
             "hero_line_mage_f": {"take": "t6", "verdict": ""},
             "hero_line_mage_d": {"take": "t4", "verdict": "5 of 5 seeds heard 'x' as 'y': likely Whisper's ear or the voice's accent, not the take"}}) == ["hero_line_mage_a"]
          and audit_recast_arg(rows, sfx, ("hero_line_mage_a",)).split(",") == ["hero_line_mage_b", "hero_line_mage_c", "hero_line_mage_e", "hero_line_mage_f"])(
             [{"key": f"hero_line_mage_{k}", "homophones_only": False, "cleared": k == "d"} for k in "abcdef"],
             {f"hero_line_mage_{k}": {"source_sha": f"t{i}"} for i, k in enumerate("abcdef", 1)})),
        ("a held --recast leaves its verdict and take where the audit reads it", (lambda body: 'repo / "tmp" / "recast_held.json"' in body("keep_better_takes")
         and '"take": take_of(sfx[r["key"]])' in body("keep_better_takes") and 'held_ears(rows, sfx, json.loads(held_path.read_text())' in body("main") and "audit_recast_arg(rows, sfx, tuple(ears))" in body("main"))(
            lambda fn: (lambda src: src[src.find(f"\ndef {fn}("):src.find("\ndef ", src.find(f"\ndef {fn}(") + 1)])(Path(__file__).read_text()))),
        ("the listening page lists each take once, escaped, with its own audio; a missing file or an LFS pointer is said, not played",
         _listen_page_case()),
        ("the audit writes the listening page from the same rows it prints, and --listen-page needs --audit",
         (lambda src: "listen_items(rows, sfx, json.loads(held_path.read_text())" in src and "args.listen_page.write_text(listen_page(items, repo))" in src)(
             (lambda t: t[t.find("\ndef main("):])(Path(__file__).read_text()))
         and orphan_flags(argparse.Namespace(**{**_NO_FLAGS, "listen_page": Path("x.html")})) == ["--listen-page needs --audit or --audit-barks"]
         and orphan_flags(argparse.Namespace(**{**_NO_FLAGS, "listen_page": Path("x.html"), "audit": True})) == []
         and orphan_flags(argparse.Namespace(**{**_NO_FLAGS, "listen_page": Path("x.html"), "audit_barks": True})) == []),
        ("--audit-barks writes its barks under the bar to the listening page, worst first, each with its score",
         (lambda items: [i["key"] for i in items] == ["voice_a_b", "voice_a_c"] and {i["group"] for i in items} == {"bark"}
          and items[0]["why"] == "transcript scores 0.40" and items[0]["file"] == "b.ogg"
          and "Party bark under the bar" in listen_page(items, Path(tempfile.gettempdir())))(
             bark_listen_items([(0.4, "voice_a_b", "Ow!", "Oh"), (0.7, "voice_a_c", "Go!", "No")], {"voice_a_b": {"file": "b.ogg"}, "voice_a_c": {"file": "c.ogg"}}))
         and (lambda t: "args.listen_page.write_text(listen_page(bark_listen_items(low, sfx), repo))" in t[t.find("    if args.audit_barks:"):t.find("    if args.audit:\n")])(
             (lambda u: u[u.find("\ndef main("):])(Path(__file__).read_text()))),
        ("a take that runs on past the script's last word is marked, and loses to a clean ending that spells a word worse",
         [runs_on(e, h) for e, h in (("Unacceptable variance.", "UNACCEPTABLE VARIANCE DAH!"), ("Unacceptable variance.", "Unacceptable variants."),
                                      ("Unacceptable variance.", "Unacceptable variants. You."), ("The sprinklers are off schedule.", "Sprinklers are off schedule. Day!"),
                                      ("The sprinklers are off schedule.", "The sprinklers are off schedule."), ("Level 5 it is.", "Level five it is."), ("", "Hm."))]
         == [True, False, True, True, False, False, False]
         and (lambda d, c: take_rank(c, "Unacceptable variance.") > take_rank(d, "Unacceptable variance."))(
             {"score": 0.913, "ok_len": True, "ok_loud": True, "clean_end": False, "dur": 2.52},
             {"score": 0.905, "ok_len": True, "ok_loud": True, "clean_end": True, "dur": 2.04})
         and (lambda d, c: take_rank(d, "Hi there.") > take_rank(c, "Hi there."))(
             {"score": 0.96, "ok_len": True, "ok_loud": True, "clean_end": False, "dur": 1.0},
             {"score": 0.90, "ok_len": True, "ok_loud": True, "clean_end": True, "dur": 1.0})
         and recast_keeps([{"key": "k", "recast": True, "line": "Unacceptable variance.", "whisper_heard": "Unacceptable variants.", "whisper_score": 0.905}],
                          {"k": "UNACCEPTABLE VARIANCE DAH!"})[0] != []
         and recast_keeps([{"key": "k", "recast": True, "line": "Unacceptable variance.", "whisper_heard": "Variance! DAH", "whisper_score": 0.6}],
                          {"k": "Unacceptable variance. Hm."})[1] != []
         and (lambda t: "cand[\"clean_end\"] = not runs_on(spoken, heard)" in t and "take_rank(cand, line) > take_rank(best, line)" in t)(
             (lambda u: u[u.find("\ndef render_jobs("):u.find("\ndef ", u.find("\ndef render_jobs(") + 1)])(Path(__file__).read_text()))),
        ("a title's own domain before a colon is a status readout, not its label; its name or whole title still is",
         [is_speaker_label(l, w) for l, w in (("Clock cycle", "Tempo of the Clock Cycle"), ("Memory pool", "Curator of the Memory Pool"),
                                              ("Function", "Arbiter of Function"), ("Tempo", "Tempo of the Clock Cycle"),
                                              ("Tempo of the Clock Cycle", "Tempo of the Clock Cycle"), ("Arbiter", "arbiter_of_function"),
                                              ("Shadow Knight", "shadow_knight"))]
         == [False, False, False, True, True, True, True]
         and spoken_label("Function: undefined.", "Function: undefined.", "Arbiter of Function") == ""
         and spoken_label("Arbiter: undefined.", "Arbiter: undefined.", "Arbiter of Function") == "Arbiter:"),
        ("a misheard word is not a drop", _drops("Court magic.", "Caught magic!") == []),
        ("an unrelated extra word does not excuse a drop", _drops("The same hand as the chart.", "Same hand as the chart. Ha!") == ["the"]),
        ("an ordinal heard as digits scores as the words it is", score_heard("We're the seven hundred and forty-third.", "We're the 743rd.") == 1.0),
        ("the right ordinal outscores a misheard word beside it", score_heard("We're the seven hundred and forty-third.", "We're the 743rd.") > score_heard("We're the seven hundred and forty-third.", "where the seven hundred and forty third")),
        ("ordinals spell by their own rule", spell_numbers("1st 2nd 3rd 12th 21st 90th 111th") == "first second third twelfth twenty first ninetieth one hundred eleventh"),
        ("a suffix that does not fit its number stays as written", spell_numbers("1th 2st 3x 22-B") == "1th 2st 3x 22-B"),
        ("a decimal is read digit by digit", spell_numbers("version 0.3, being 0.00014, 12.5 percent") == "version zero point three, being zero point zero zero zero one four, twelve point five percent"),
        ("a version or dotted code is not a decimal", spell_numbers("v1.2.3 and 1.2.3") == "v1.2.3 and 1.2.3"),
        ("a number heard with a digit swapped is a drop", score_heard("Page 144 of the civic appendix.", "Page 104 of the civic appendix.") < 0.95),
        ("a number's punctuation is not a drop", score_heard("This one's in 4/4 and I like it.", "This one's in 4-4 and I like it.") >= 0.95 and score_heard("When I built World 1.", "When I built World1.") >= 0.95),
        ("a decimal heard with a zero missing is a drop", score_heard("Does it hurt. Being 0.00014.", "Does it hurt? Being 0.0014.") < 0.95),
        ("a decimal heard as digits or as words scores the same", score_heard("Does it hurt. Being 0.00014.", "Does it hurt? Being 0.00014.") == 1.0 == score_heard("Does it hurt. Being 0.00014.", "Does it hurt? Being zero point zero zero zero one four.")),
        ("only a number's own 'and' is dropped", _number_and("bread and butter, a hundred and one, a hundred and the rest") == "bread and butter, a hundred one, a hundred and the rest"),
        ("--say gives a re-cast a new respelling",
         recast_record({"job": "cleric", "text": "Being 0.00014.", "spoken": "Being 0.00014."}, "hero_line_cleric_0170", {"hero_line_cleric_0170": {"spoken": "Being 0.00014."}}, "Being zero point zero zero zero one four.")["spoken"] == "Being zero point zero zero zero one four."),
        ("a respelled re-cast records its new spoken and keeps its line",
         recast_entry({"line": "L", "spoken": "S", "seed": 42}, {"line": "X", "spoken": "NEW", "seed": 10}, True) == {"line": "L", "spoken": "NEW", "seed": 10}),
        ("a number respelled in words and heard as digits is clean", score_heard("Being zero point zero zero zero one four.", "Being 0.00014.") == 1.0),
        ("a respelled number heard with a zero missing is not", score_heard("Being zero point zero zero zero one four.", "Being 0.0014.") < 0.95),
        ("a respelled take heard as its line is clean, as its respelling too, as neither is not",
         score_take("Yes.", "Yesss.", "Yes.") == 1.0 and score_take("Yes.", "Yesss.", "Yesss.") == 1.0 and score_take("No.", "Nooo.", "Plop!") < 0.95),
        ("audit's BELOW BAR judges a respelled take by its line, not its respelling",
         below_bar_lines({"y": {"line": "Yes.", "spoken": "Yesss.", "whisper_heard": "Yes."},
                          "n": {"line": "No.", "spoken": "Nooo.", "whisper_heard": "Plop!"}}) == [("n", score_take("No.", "Nooo.", "Plop!"))]),
        ("a take that passes only as its line still asks for an ear, until cleared",
         line_only_lines({"y": {"line": "Yes.", "spoken": "Yesss.", "whisper_heard": "Yes."},
                          "s": {"line": "Yes.", "spoken": "Yes!", "whisper_heard": "Yes."},
                          "n": {"line": "No.", "spoken": "Nooo.", "whisper_heard": "Plop!"},
                          "c": {"line": "Yes.", "spoken": "Yesss.", "whisper_heard": "Yes.", "source_sha": "ab", "listened_ok": "ab"}}) == ["y"]),
        ("a compound heard as two words is not a look-alike",
         look_alikes("The birdsong loops. The Scriptweavers guild.", "The bird song loops. The script weavers guild.") == []),
        ("a compound heard as two DIFFERENT words still is",
         [c[0] for c in look_alikes("The Masterites are here.", "The master rights are here.")] == ["masterites"]),
        ("a contraction of the script word is not a look-alike",
         look_alikes("I have been here. I am going to stay.", "I've been here. I'm gonna stay.") == []),
        ("a contraction of a DIFFERENT word still is",
         [c[0] for c in look_alikes("That little save file.", "That'll save file.")] == ["little"]),
        ("a take the base holds is shipped, another take replaced, an absent key new",
         [take_status(k, {"a": {"seed": 1}, "b": {"seed": 2}, "c": {"seed": 3}}, {"a": {"seed": 1}, "b": {"seed": 42}})
          for k in "abc"] == ["shipped", "replaced", "new"]),
        ("--say parses KEY=TEXT, splitting on the first =", parse_say(["k=a = b"]) == {"k": "a = b"}),
        ("a re-cast keeps its own key and its recorded respelling",
         (lambda r: r["index"] == 167 and r["recast"] and r["spoken"] == "Squeak!" and r["existing_key"] == "hero_line_mage_0167")(
             recast_record({"job": "mage", "text": "SQUEAK!", "spoken": "SQUEAK!"}, "hero_line_mage_0167", {"hero_line_mage_0167": {"spoken": "Squeak!"}}))),
        ("a re-cast replaces the take and nothing else",
         recast_entry({"line": "L", "spoken": "S", "description": "D", "seed": 42, "gain_db": 3.9, "whisper_heard": "old"},
                      {"line": "X", "spoken": "Y", "description": "Z", "seed": 10, "gain_db": 0.1, "whisper_heard": "new"})
         == {"line": "L", "spoken": "S", "description": "D", "seed": 10, "gain_db": 0.1, "whisper_heard": "new"}),
        ("the audit lists a word the take really swapped", look_alikes("The construction breathes differently.", "The construction breeds differently.") == [("breathes", "breeds", 0.71)]),
        ("the audit leaves a spelling variant off the list", look_alikes("The neighborhood is quiet.", "The neighbourhood is quiet.") == []),
        ("the audit leaves an exact take off the list", look_alikes("Trace first, judge later.", "Trace first, judge later.") == []),
        ("auditing does not change what counts as dropped", _drops("The construction breathes differently.", "The construction breeds differently.") == []),
        ("a shared pronunciation is a homophone", sound_of_pair("queue", "cue", {"queue": ["K Y UW1"], "cue": ["K Y UW1"]}) == "same"),
        ("two known words that sound apart differ", sound_of_pair("bread", "brain", {"bread": ["B R EH1 D"], "brain": ["B R EY1 N"]}) == "differs"),
        ("an English voice that drops its r says court as caught; a rhotic voice does not, and mana is never manor",
         [sound_of_pair("court", "caught", _RHO, True), sound_of_pair("court", "caught", _RHO, False),
          sound_of_pair("mana", "manor", _RHO, True), sound_of_pair("manor", "manna", _RHO, True),
          sound_of_pair("rights", "writes", _RHO, True), without_r("M AE1 S T ER0"), without_r("K AO1 R T"), without_r("R AY1 T S")]
         == ["same without r", "differs", "differs", "same without r", "same", "M AE1 S T AH0", "K AO1 T", "R AY1 T S"]),
        ("a voice is non-rhotic only when its credit names an English region; Edinburgh, LibriTTS and no region stay rhotic",
         [is_non_rhotic(v) for v in ("Chatterbox clone of VCTK speaker p254 (Surrey, CC BY 4.0), voice_refs/mage.wav",
                                     "Chatterbox clone of VCTK p252 (Edinburgh), reference -3 st",
                                     "Chatterbox clone of LibriTTS-R speaker 8224 (CC BY 4.0), voice_refs/rogue.wav",
                                     "Chatterbox clone of VCTK p227 (CC BY 4.0), reference +7 st", "")]
         == [True, False, False, False, False]),
        ("the audit sets aside a court/caught line from an English voice and keeps it from a rhotic one",
         [r["homophones_only"] for v in ("VCTK p254 (Surrey)", "LibriTTS-R 8224 (CC BY 4.0)")
          for r in audit_manifest({"a": {"line": "Court magic.", "whisper_heard": "Caught magic.", "voice": v}}, _RHO)]
         == [True, False]),
        ("a bark from a voice that drops its r is set aside for court/caught; the same bark from a rhotic voice is listened to",
         [len(split_homophones([(0.9, "voice_mage_x", "Court is in session.", "Caught is in session.")], _RHO,
                               {"voice_mage_x": {"voice": v}})[1]) for v in ("VCTK p254 (Surrey)", "LibriTTS-R 8224 (CC BY 4.0)")]
         + [len(split_homophones([(0.9, "voice_mage_x", "Court is in session.", "Caught is in session.")], _RHO)[1])]
         == [1, 0, 0]),
        ("an unknown word is never called a homophone", sound_of_pair("wyrm", "worm", {"worm": ["W ER1 M"]}) == "?"),
        ("a line with any different-sounding swap is listed before homophone-only lines",
         [r["key"] for r in audit_manifest({"a": {"line": "The queue is yours.", "whisper_heard": "The cue is yours."},
                                            "b": {"line": "Bread maker.", "whisper_heard": "Brain maker."}},
                                           {"queue": ["K Y UW1"], "cue": ["K Y UW1"], "bread": ["B R EH1 D"], "brain": ["B R EY1 N"]})] == ["b", "a"]),
        ("without a dictionary no line is marked homophones-only",
         not any(r["homophones_only"] for r in audit_manifest({"a": {"line": "The queue is yours.", "whisper_heard": "The cue is yours."}}, {}))),
        ("a respelled take heard as its line is audited against the line, as score_take judges it; one heard as its respelling still is not",
         sorted(r["key"] for r in audit_manifest({"y": {"line": "Yes.", "spoken": "Yesss.", "whisper_heard": "Yes."},
                                             "s": {"line": "Sincere.", "spoken": "Swayed.", "whisper_heard": "Suede."},
                                             "p": {"line": "An ember wyrm.", "whisper_heard": "An ember worm."}}, {})) == ["p", "s"]
         and audit_text({"line": "Yes.", "spoken": "Yesss.", "whisper_heard": "Yes."}) == "Yes."
         and audit_text({"line": "Sincere.", "spoken": "Swayed.", "whisper_heard": "Suede."}) == "Swayed."),
        ("a 404 naming a missing voice file says copy the tracked ref, and only a bare 404 blames the closed dev route",
         explain_404("x.wav", "Predefined voice file 'x.wav' not found.", True).startswith("the TTS server has no x.wav")
         and "copy voice_refs/x.wav (tracked" in explain_404("x.wav", "Predefined voice file 'x.wav' not found.", True)
         and "not in this repo either" in explain_404("x.wav", "Predefined voice file 'x.wav' not found.", False)
         and "COWIR_TTS_DEV=1" in explain_404("x.wav", "not found", True)
         and "COWIR_TTS_DEV" not in explain_404("x.wav", "Predefined voice file 'x.wav' not found.", True)),
        ("the audit's web cap and voice tier are read from deploy_web.sh, a missing or changed one is said, and the real script still spells both",
         web_ship_terms('PCK_LIMIT=199000000   # x\nWEB_VOICE_KBPS="${WEB_VOICE_KBPS:-0}"\n') == "voice ships at master, 199,000,000 B cap"
         and web_ship_terms('PCK_LIMIT=150000000\nWEB_VOICE_KBPS="${WEB_VOICE_KBPS:-40}"\n') == "voice ships at 40 kbps, so this master-size estimate runs high, 150,000,000 B cap"
         and web_ship_terms("") == "voice tier unknown: no WEB_VOICE_KBPS default in tools/deploy_web.sh, cap unknown: no PCK_LIMIT in tools/deploy_web.sh"
         and "unknown" not in web_ship_terms((REPO / "tools" / "deploy_web.sh").read_text())),
        ("the audit prices a clip by what the pck packs, its imported copy plus its .import, and says so when only raw oggs are on disk",
         (lambda got: got[0] == ({"a.ogg": 130 + len('[remap]\npath="res://.godot/a.res"\n')}, "imported copies, as the web pck packs them")
          and got[1][0] == {"a.ogg": 100, "b.ogg": 50} and got[1][1].startswith("raw oggs"))(_packed_probe())),
        ("the audit's silent bosses are a recording plan: earliest world first, cheapest first within it, a running total, and a runway that marks where the budget ends",
         recording_plan({"Late": [("world5_x", "A.")], "Big": [("world2_x", "B.")], "Small": [("world2_y", "C."), ("world4_z", "D.")], "Odd": [("intro", "E.")]},
                        {"Late": 100, "Big": 300, "Small": 200, "Odd": 1}, 500)
         == [("2? (scene file)", "Small", 200, 200, True), ("2? (scene file)", "Big", 300, 500, True), ("5? (scene file)", "Late", 100, 600, False), ("99? (scene file)", "Odd", 1, 601, False)]
         and all(f for *_x, f in recording_plan({"A": [("world3_q", "Z.")]}, {"A": 10**9}))),
        ("a masterite takes its world from its voice, since its scenes are filed one world below it; a filename guess is marked, and an unreadable world list warns",
         boss_worlds({"boss_line_a_00": {"speaker": "Ind", "voice": "clone, voice_refs/masterite_arbiter_industrial.wav"},
                      "boss_line_b_00": {"speaker": "Odd", "voice": "voice_refs/someone_else.wav"}, "sfx_x": {"speaker": "Ind", "voice": "voice_refs/x_suburban.wav"}},
                     ["medieval", "suburban", "steampunk", "industrial"]) == {"Ind": 4}
         and [w for w, *_r in recording_plan({"Ind": [("world3_x", "A.")], "Odd": [("world3_y", "B.")]}, {"Ind": 1, "Odd": 2}, None, {"Ind": 4})] == ["3? (scene file)", 4]
         and art_worlds(REPO)[:2] == ["medieval", "suburban"] and len(art_worlds(REPO)) == 6
         and no_worlds_warning([]).startswith("WARNING") and no_worlds_warning(["medieval"]) == ""),
        ("a perfect in-range take ends the search", seed_search_done(1.0, True, True, None)),
        ("a perfect take out of range does not end it", not seed_search_done(1.0, False, True, None) and not seed_search_done(1.0, True, False, None)),
        ("the first passing take does not end the search", not seed_search_done(0.985, True, True, 0)),
        ("the recorder stages each missing voice from voice_refs once, never overwrites one, and names a voice it has no ref for",
         _stage_probe() == (["new.wav"], ["gone.wav"], b"server's own")),
        ("a new line lands right after its own speaker's numbered keys, so two bosses' recordings touch different parts of the manifest",
         list(insert_beside(insert_beside({"a_00": 1, "b_00": 2, "b_01": 3, "c": 4}, "b_02", 5), "b_03", 6)) == ["a_00", "b_00", "b_01", "b_02", "b_03", "c"]
         and list(insert_beside({"a_00": 1, "c": 4}, "z_00", 9)) == ["a_00", "c", "z_00"]
         and insert_beside({"b_00": 1, "c": 4}, "b_00", 7) == {"b_00": 7, "c": 4}
         and list(insert_beside({"b_00": 1, "c": 4}, "b_00", 7)) == ["b_00", "c"]),
        ("a render names its weak picks, and only those: under the bar (truncated, so 0.949 is not 0.95) or a misfit length",
         [(k, why) for k, why, _h in weak_picks([
             {"key": "a", "passes": True, "len_ok": True, "whisper_score": 1.0, "duration": 2.0, "whisper_heard": "x"},
             {"key": "b", "passes": False, "len_ok": True, "whisper_score": 0.949, "duration": 2.0, "whisper_heard": "x"},
             {"key": "c", "passes": False, "len_ok": False, "whisper_score": 0.97, "duration": 9.5, "whisper_heard": "x"},
             {"key": "d", "passes": False, "len_ok": False, "whisper_score": 0.5, "duration": 0.4, "whisper_heard": "x"}])]
         == [("b", "heard 0.94"), ("c", "length 9.50s"), ("d", "heard 0.50, length 0.40s")]
         and render_verdict([{"key": "a", "passes": True}]).startswith("VERDICT    all 1 picks pass")
         and "2 of 3 picks are weak" in render_verdict([{"key": "a", "passes": True},
             {"key": "b", "passes": False, "len_ok": True, "whisper_score": 0.9, "duration": 1.0, "whisper_heard": "x"},
             {"key": "c", "passes": False, "len_ok": False, "whisper_score": 1.0, "duration": 1.0, "whisper_heard": "x"}])),
        ("a weak pick whose seeds all mishear one word the same way is named as an ear, under the verdict; a scatter is named as the delivery",
         (lambda v: "voice_c: 4 of 4 seeds heard 'loot' as 'lut'" in v and "not the take" in v
          and "shipped" not in v and "voice_d: no seed (4) said 'tell'" in v and "voice_e:" not in v)(render_verdict([
             {"key": "voice_c", "passes": False, "len_ok": True, "whisper_score": 0.88, "duration": 1.8, "line": "Amen. And loot.",
              "whisper_heard": "Amen and Lut.", "seeds_heard": ["Amen and Lut."] * 4},
             {"key": "voice_d", "passes": False, "len_ok": True, "whisper_score": 0.9, "duration": 1.8, "line": "Got a tell.",
              "whisper_heard": "Got a fell.", "seeds_heard": ["Got a fell.", "Got a bell.", "Got a well.", "Got a cell."]},
             {"key": "voice_e", "passes": False, "len_ok": True, "whisper_score": 0.9, "duration": 1.8, "line": "Hi there.",
              "whisper_heard": "Hi their.", "seeds_heard": []}]))),
        ("a passing pick that plays audibly quiet is weak and says by how much; one inside QUIET_PICK_DB is not",
         [(k, why) for k, why, _h in weak_picks([
             {"key": "yes", "passes": True, "len_ok": True, "whisper_score": 1.0, "duration": 1.16, "whisper_heard": "Yes.", "short_of_target_db": 12.6},
             {"key": "ok", "passes": True, "len_ok": True, "whisper_score": 1.0, "duration": 2.0, "whisper_heard": "x", "short_of_target_db": 1.1},
             {"key": "both", "passes": False, "len_ok": True, "whisper_score": 0.9, "duration": 2.0, "whisper_heard": "x", "short_of_target_db": 4.0}])]
         == [("yes", "plays 12.6 dB quiet"), ("both", "heard 0.90, plays 4.0 dB quiet")]
         and "1 of 1 picks are weak" in render_verdict([{"key": "yes", "passes": True, "len_ok": True, "whisper_score": 1.0, "duration": 1.16,
                                                         "whisper_heard": "Yes.", "short_of_target_db": 12.6, "line": "Yes."}])),
        ("a passing take keeps looking for EXTRA_SEEDS_AFTER_PASS more", not seed_search_done(0.97, True, True, EXTRA_SEEDS_AFTER_PASS - 1) and seed_search_done(0.97, True, True, EXTRA_SEEDS_AFTER_PASS)),
        ("with nothing passed yet, the search goes on", not seed_search_done(0.9, True, True, None)),
        ("a number heard as digits scores as the words it is", score_heard("Forty-seven complaints. Seven flagged red.", "47 complaints. 7 flagged red.") == 1.0),
        ("a numeral written on both sides still matches", score_heard("You called yourself Unit 7.", "You called yourself Unit 7.") == 1.0),
        ("a decimal is no longer left as written", spell_numbers("0.3") == "zero point three"),
        ("a percent sign is said", spell_numbers("25% and 12.5%") == "twenty five percent and twelve point five percent"),
        ("a number joined to a word is said", spell_numbers("3-frame, 22-b4, 22-B") == "three-frame, 22-b4, 22-B"),
        ("a spelled-out take of a figure scores whole", score_heard("Twenty-five percent. Three-frame window.", "25%. 3-frame window.") >= 0.99),
        ("a fused digit or a hyphenated code is left as written", spell_numbers("World1 22-B 13-101 1st-class") == "World1 22-B 13-101 1st-class"),
        ("spelling numbers does not hide a dropped word", score_heard("Forty-seven complaints today.", "47 complaints.") < 0.95),
        ("a digit heard as a word is not a drop", _drops("Since day 1.", "Since day one.") == []),
        ("the 'and' of a spelled number heard as digits is not a drop", _drops("My HP is eleven thousand, six hundred and ninety-seven because someone typed it.", "My HP is 11,697 because someone typed it.") == []),
        ("the 'a' and 'and' of 'a hundred and forty-four' heard as 144 are not drops", _drops("A hundred and forty-four individual challenge events.", "144 Individual Challenge Events") == []),
        ("a digit fused to its word is not a drop", _drops("When I built World 1, they were function calls.", "When I built World1, they were function calls.") == []),
        ("an 'a' outside a number is still a drop, digits or not", _drops("I have 3 cats and a dog.", "I have 3 cats and dog.") == ["a"]),
        ("an 'and' outside a number is still a drop, digits or not", _drops("Bread and butter, 2 loaves.", "Bread butter, 2 loaves.") == ["and"]),
        ("with no digits heard, a number's 'and' is still a drop", _drops("Six hundred and ninety.", "Six hundred ninety.") == ["and"]),
        ("two words heard as one ('all right' -> 'alright') are not a drop", _drops("Are you going to be all right here?", "Are you going to be alright here?") == []),
        ("a word that is simply gone is still a drop, fusion or not", _drops("We all agree, all right?", "We agree, alright?") == ["all"]),
        ("a fused prefix is not a drop", _drops("I un-name the light.", "I unname the light.") == []),
        ("BASE_DB is the game's voice-player level", game_voice_base_db(Path(__file__).resolve().parent.parent) == BASE_DB),
        ("target, base, ceiling and cap agree with voice_level_trim's line and party classes", _trim_agrees()),
        ("a re-cast bark is levelled to the party target, a dialogue line to the lines' own",
         (level_target({"scene": "party_barks"}), level_target({"scene": "world1_x"})) == (BARK_TARGET_LUFS, TARGET_LUFS) and BARK_TARGET_LUFS < TARGET_LUFS),
        ("a bark take already at the party level needs no gain; the same take as a line is lifted to the lines' level",
         (take_level({"scene": "party_barks"}, -18.0, -10.0), take_level({"scene": "world1_x"}, -18.0, -10.0)) == ((0.0, 0.0), (2.0, 0.0))),
        ("the tool's gain cap is the game's level guard", guard_max_gain(Path(__file__).resolve().parent.parent) == MAX_GAIN_DB),
        ("a gain is never past the cap, however quiet the take", gain_db(-40.0, -30.0) == MAX_GAIN_DB),
        ("a take the cap cannot lift says how far short it plays", short_of_target(-40.0, -30.0) == 18.0),
        ("a take that reaches the target is not short", short_of_target(-18.0, -8.0) == 0.0),
        ("a too-loud take turned down is not short", short_of_target(-12.0, -2.0) == 0.0),
        ("a take too loud for the cap to tame is not called short", short_of_target(-5.0, -0.5) == 0.0),
        ("a peaky take the ceiling holds 1.6 dB short is not loud enough", short_of_target(-21.5, -0.9) > LOUD_TOLERANCE_DB),
        ("a take the ceiling holds 0.4 dB short is within tolerance", 0 < short_of_target(-20.3, -0.9) <= LOUD_TOLERANCE_DB),
        ("one extra word still accepted", score_heard("I'm aware.", "I'm aware, yes.") >= 0.95),
        ("the default work dir is the repo's tmp, not /tmp", work_dir(None, Path("/r"), "x") == Path("/r/tmp/x")),
        ("an explicit --out is kept", work_dir(Path("/w/o"), Path("/r"), "x") == Path("/w/o")),
        ("silence scores 0", score_heard("Yes.", "") == 0.0),
        ("a recording whose line was split is unreached", unreached_lines({"hero_line_a_0001": {"line": "One. Two."}}, {"One.", "Two."}) == ["hero_line_a_0001"]),
        ("a boss line authored as `Name: text` reaches its recording", unreached_lines({"boss_line_a_00": {"line": "...Another group."}}, authored_from({"d": ["Pyrroth: ...Another group."]})) == []),
        ("a boss signature line `Name: 'text'` reaches its recording", unreached_lines({"boss_line_a_01": {"line": "Burn."}}, authored_from({"d": ["Pyrroth: 'Burn.'"]})) == []),
        ("a second take of the same speaker and line is shadowed", shadowed_lines({"a": {"speaker": "Mage", "line": "Go."}, "b": {"speaker": "Mage", "line": " 'Go.' "}}) == [("b", "a")]),
        ("a voiced boss's unrecorded scene line is silent", silent_boss_scene_lines({"boss_line_w_00": {"speaker": "Warden", "line": "Halt."}}, {"s": {"steps": [{"speaker": "Warden", "text": "Halt."}, {"speaker": "Warden", "text": "Pass."}]}}) == {"Warden": [("s", "Pass.")]}),
        ("a silent boss's web cost is a fitted per-clip overhead plus a rate per character, over its distinct silent lines",
         silent_web_cost({"boss_line_w_00": {"speaker": "W", "line": "Halt.", "file": "a"}, "boss_line_v_00": {"speaker": "V", "line": "Go now.", "file": "b"},
                          "boss_line_u_00": {"speaker": "U", "line": "Hm.", "file": "gone"}},
                         {"W": [("s", "Pass."), ("t", "Pass."), ("s", "Go.")], "U": [("s", "Yes.")]}, {"a": 1000, "b": 1200})
         == {"W": 1800, "U": 900}),
        ("--boss-scenes next is the recording plan's first boss it can cast; each one it passes over is named with the refusal",
         (lambda r: (r[0], [w for w, _y in r[3]], all(y for _w, y in r[3])))(next_boss(*_SCENE_FIX, {"Glacius": 1, "Two": 2, "Arbiter": 3}))
         == ("Arbiter", ["Glacius", "Two"], True)
         and next_boss(*_SCENE_FIX, {"Glacius": 3, "Two": 2, "Arbiter": 1})[3] == []
         and next_boss(*_SCENE_FIX, {"Glacius": 1, "Two": 2, "Arbiter": 3}, {"Two": 1})[0] == "Arbiter"
         and "no silent boss can be cast" in _refusal_text(lambda: next_boss(
             {k: v for k, v in _SCENE_FIX[0].items() if "arb" not in k}, _SCENE_FIX[1], {}, {"Glacius": 1, "Two": 2}))),
        ("--boss-scenes next skips a boss larger than --runway with its size, takes one that fits exactly, and says when none fits",
         _refusal_text(lambda: next_boss(*_SCENE_FIX, {"Glacius": 1, "Two": 2, "Arbiter": 3}, None, 3)) == ""
         and next_boss(*_SCENE_FIX, {"Glacius": 1, "Two": 2, "Arbiter": 3}, None, 3)[0] == "Arbiter"
         and (lambda t: "within --runway 2 B" in t and "Arbiter: ~3 B on the web pck is OVER the --runway 2 B by 1 B" in t)(
             _refusal_text(lambda: next_boss(*_SCENE_FIX, {"Glacius": 1, "Two": 2, "Arbiter": 3}, None, 2)))),
        ("an unvoiced speaker and an ellipsis are not counted", silent_boss_scene_lines({"boss_line_w_00": {"speaker": "Warden", "line": "Halt."}}, {"s": [{"speaker": "Guard", "text": "Pass."}, {"speaker": "Warden", "text": "..."}]}) == {}),
        ("a take that repeats its line is below the bar", below_bar_lines({"a": {"line": "That happens.", "whisper_heard": "That happens. That happens."}, "b": {"line": "Go.", "whisper_heard": "Go."}}) == [("a", score_heard("That happens.", "That happens. That happens."))]),
        ("a wordless line is listed apart, not below the bar; one with a word in it still is",
         (lambda sfx: below_bar_lines(sfx) == [("w", score_heard("Hm.", "Ha ha."))] and wordless_lines(sfx) == ["e"])(
             {"e": {"line": "...", "whisper_heard": "Mm-hmm"}, "d": {"line": "\u2014", "whisper_heard": "Uh", "source_sha": "x1", "listened_ok": "x1"},
              "w": {"line": "Hm.", "whisper_heard": "Ha ha."}})
         and wordless("...") and wordless(" \u2014 ") and not wordless("Hm.") and not wordless("44") and not wordless("Ça")),
        ("a seed, score or gain stored as text (or as a bool) is NOT A NUMBER; real numbers, a null seed and absent fields pass",
         numeric_field_errors({"t": {"seed": "7", "whisper_score": "1.0", "gain_db": -2.0}, "b": {"whisper_score": True},
                               "n": {"seed": 42, "whisper_score": 1.0, "gain_db": 0}, "e": {"seed": None}, "a": {"line": "Go."}, "x": "not an entry"})
         == [("b", "whisper_score", True), ("t", "seed", "7"), ("t", "whisper_score", "1.0")]),
        ("the shipped manifest stores every recorded seed, score and gain as a number",
         numeric_field_errors(_manifest_sfx(REPO)) == []),
        ("a pure squeak plays as the SFX; a squeak with words, or a squeak-like word, does not",
         all(plays_as_sfx(t) for t in ("SQUEAK.", "Squeeeak!", "*squeak*", "SQUEAK SQUEAK!", "Squeak?!", "'SQUEAK.'", "Cave Rat King: SQUEAK."))
         and not any(plays_as_sfx(t) for t in ("Squeak! Mine!", "Cheese it!", "Squeaky.", "Squawk!", "Speak.", "...", ""))),
        ("--recast refuses a key whose line plays as the SFX, naming it; a spoken line, an unknown key and no key pass",
         (lambda sfx: "boss_line_rk_09" in _refusal_text(lambda: refuse_sfx_recast(frozenset({"boss_line_rk_09", "boss_line_rk_01"}), sfx))
          and "boss_line_rk_01" not in _refusal_text(lambda: refuse_sfx_recast(frozenset({"boss_line_rk_09", "boss_line_rk_01"}), sfx))
          and not _refuses(lambda: refuse_sfx_recast(frozenset({"boss_line_rk_01", "nope"}), sfx))
          and not _refuses(lambda: refuse_sfx_recast(frozenset(), sfx)))(
             {"boss_line_rk_09": {"line": "SQUEAK."}, "boss_line_rk_01": {"line": "Squeak! Mine!"}})),
        ("main refuses an SFX-routed --recast before it reads, renders or applies anything",
         (lambda t: 'recast = frozenset(k for k in args.recast.split(",") if k)\n    refuse_sfx_recast(recast, _manifest_sfx(repo))\n' in t)((lambda u: u[u.find("\ndef main("):])(Path(__file__).read_text()))),
        ("a line that plays as the SFX is judged by no list: its clip never plays",
         (lambda sfx: below_bar_lines(sfx) == [("w", score_heard("Hm.", "Ha ha."))] and line_only_lines(sfx) == [])(
             {"q": {"line": "SQUEAK.", "whisper_heard": "Cake Eek"}, "r": {"line": "Squeeeak!", "spoken": "Skweek!", "whisper_heard": "Squeeeak."},
              "w": {"line": "Hm.", "whisper_heard": "Ha ha."}})),
        ("a cleared take is not listed again", below_bar_lines({"a": {"line": "That happens.", "whisper_heard": "That happens. That happens.", "source_sha": "ab12", "listened_ok": "ab12"}}) == []),
        ("a long take with one misheard name still passes", score_heard('I built everything. Every world, every system, every npc with their small lives and their small purposes. I built the goblin with two behaviors. I built the Warden who waited three hundred years. I built Mordaine, who ran the numbers, who believed in the numbers, who dissolved when the numbers ran out.', 'I built everything. Every world, every system, every npc with their small lives and their small purposes. I built the goblin with two behaviors. I built the Warden who waited three hundred years. I built Mordane, who ran the numbers, who believed in the numbers, who dissolved when the numbers ran out.') >= 0.95),
        ("a dropped article is a near name", near_name_speakers({"boss_line_t_00": {"speaker": "Tempo of the Rush Hour", "line": "Go."}}, {"s": [{"speaker": "Tempo of Rush Hour", "text": "Hurry."}, {"speaker": "Tempo of Rush Hour", "text": "Now."}]}) == {"Tempo of Rush Hour": ("Tempo of the Rush Hour", 2)}),
        ("a short name missing its article is a near name", near_name_speakers({"boss_line_w_00": {"speaker": "The Warden", "line": "Go."}}, {"s": [{"speaker": "Warden", "text": "Halt."}]}) == {"Warden": ("The Warden", 1)}),
        ("the exact name, a titled name and a stranger are not near names", near_name_speakers({"boss_line_t_00": {"speaker": "Tempo", "line": "Go."}}, {"s": [{"speaker": "Tempo", "text": "a"}, {"speaker": "Old Tempo", "text": "b"}, {"speaker": "Milo", "text": "c"}]}) == {}),
        ("the same line from another speaker is not shadowed", shadowed_lines({"a": {"speaker": "Mage", "line": "Go."}, "b": {"speaker": "Bard", "line": "Go."}}) == []),
        ("a rewritten boss line is unreached", unreached_lines({"boss_line_a_02": {"line": "Burn."}}, authored_from({"d": ["Pyrroth: Freeze."]})) == ["boss_line_a_02"]),
        ("the extract names every speaker it does not voice, with a count, and none of the party's",
         _unvoiced_case() and (lambda t: "print(unvoiced_note(unvoiced_speakers(files, repo)), flush=True)" in t)((lambda u: u[u.find("\ndef main("):])(Path(__file__).read_text()))),
        ("--drop-unreached deletes only what no dialogue reaches, never an ElevenLabs take, and keeps a file another key still names",
         _drop_unreached_case()["drop"]),
        ("--drop-unreached --apply refuses more than DROP_CAP deletions and deletes nothing; --drop-anyway lets them through", _drop_unreached_case()["cap"]),
        ("--drop-unreached --apply refuses a repo with no authored dialogue, even with --drop-anyway, and deletes nothing", _drop_unreached_case()["empty"]),
        ("--drop-anyway is refused beside anything but --drop-unreached --apply",
         orphan_flags(argparse.Namespace(**{**_NO_FLAGS, "drop_anyway": True, "drop_unreached": True})) == ["--drop-anyway needs --drop-unreached --apply"]
         and orphan_flags(argparse.Namespace(**{**_NO_FLAGS, "drop_anyway": True, "drop_unreached": True, "apply": True})) == []),
        ("a doubled space does not unreach a recording", unreached_lines({"hero_line_a_0001": {"line": "One  two."}}, authored_from({"x": ["One two."]})) == []),
        ("an orphan list marks an ElevenLabs take to keep, by model, voice or source, and never a free-engine one",
         [elevenlabs_take(e) for e in ({"model": "eleven_multilingual_v2 · stability 0.5"}, {"source": "elevenlabs_foley"}, {"voice": "ElevenLabs Harry"},
                                       {"model": "chatterbox 0.1.7 (resemble-ai) local"}, {}, {"prompt": "a thud", "prompt_influence": 0.3})] == [True, True, True, False, False, True]
         and "keep the file" in keep_note({"model": "eleven_multilingual_v2"}) and keep_note({"model": "chatterbox"}) == ""
         and (lambda u: all(t in u for t in ("{sfx[k]['line'][:90]}{keep_note(sfx[k])}\")\n        print(f\"{len(lost)}",
                                              "{sfx[k]['line'][:90]}{keep_note(sfx[k])}\")\n        print(f\"{len(gone)}")))(
             (lambda t: t[t.find("\ndef main("):])(Path(__file__).read_text()))),
        ("a cleared take leaves the listen list", _audit_after_clear()[0]),
        ("a re-recorded take is listed again though its old take was cleared", _audit_after_clear()[1]),
        ("a re-recorded take whose source_sha hashes the text is listed again", _rerecord_same_text_reopens()),
        ("clearing a key with no take is refused, not ignored", _clear_refuses()),
        ("the playlist holds exactly the lines still to listen to", _playlist_holds_the_listen_list()),
        ("a bark's key is its trigger and index, the first without a suffix", bark_texts({"jobs": {"rogue": {"trigger_voices": {"victory": ["Yes.", "", {"line": "Mine.", "when": "x"}]}}}}) == {"voice_rogue_victory": "Yes.", "voice_rogue_victory_2": "Mine."}),
        ("a Fighter bark with no clip waits, a Rogue one is to record", split_voiceless(["voice_fighter_x", "voice_rogue_y"]) == (["voice_rogue_y"], ["voice_fighter_x"])),
        ("a bark just under the bar never prints as the bar", audit_barks({"voice_a_b": {"file": "f"}}, {"voice_a_b": "That ran well past the projected duration. Noted."}, {"voice_a_b": "That ran well past the projected duration. Loaded."})[0][0][0] < 0.95),
        ("the audit's --recast names the voiced barks under the bar, worst first, and leaves the Fighter out",
         recast_arg([(0.4, "voice_rogue_hit_1", "", ""), (0.5, "voice_fighter_hit", "", ""), (0.9, "voice_bard_hit", "", "")]) == "voice_rogue_hit_1,voice_bard_hit"),
        ("a bark that says its line twice is listed", [x[1] for x in audit_barks({"voice_a_b": {"file": "f"}}, {"voice_a_b": "That hit a sour note."}, {"voice_a_b": "That hit a sour note that hit a sour note"})[0]] == ["voice_a_b"]),
        ("a bark that says its line is not listed", audit_barks({"voice_a_b": {"file": "f"}}, {"voice_a_b": "That hit a sour note."}, {"voice_a_b": "That hit a sour note!"})[0] == []),
        ("a bark text with no clip is named", audit_barks({}, {"voice_a_b": "Hi."}, {})[1] == ["voice_a_b"]),
        ("a bark under the bar only by a dictionary homophone is not sent to re-record",
         split_homophones([(0.93, "voice_a_b", "Morale boost, fresh from the lute.", "Morale boost fresh from the loot")],
                          {"lute": ["L UW1 T"], "loot": ["L UW1 T"]}) == ([], [(0.93, "voice_a_b", "Morale boost, fresh from the lute.", "Morale boost fresh from the loot")])),
        ("a bark whose swap is not a known homophone stays to listen to",
         split_homophones([(0.88, "voice_a_b", "Amen. And loot.", "Amen. And Lut.")], {"loot": ["L UW1 T"]})[1] == []),
        ("a homophone does not excuse another miss in the same bark",
         split_homophones([(0.6, "voice_a_b", "Queue's mine. Try to keep up.", "Cue's mine.")], {"queue": ["K Y UW1"], "cue": ["K Y UW1"]})[1] == []),
        ("without a dictionary no bark is marked homophones-only",
         split_homophones([(0.93, "voice_a_b", "Morale boost, fresh from the lute.", "Morale boost fresh from the loot")], {})[1] == []),
        ("a re-take that does not beat the shipped one is held back",
         recast_keeps([{"key": "k", "line": "Amen. And loot.", "recast": True, "whisper_score": 0.88}], {"k": "Amen. And Lut."})[0] == []),
        ("a re-take that beats the shipped one is applied",
         len(recast_keeps([{"key": "k", "line": "Amen. And loot.", "recast": True, "whisper_score": 1.0}], {"k": "Amen. And Lut."})[0]) == 1),
        ("a respelled re-take is applied however it scores, since it is judged on new text",
         len(recast_keeps([{"key": "k", "line": "Amen. And loot.", "recast": True, "respelled": True, "whisper_score": 0.5}], {"k": "Amen. And loot."})[0]) == 1),
        ("a re-take whose shipped take was never heard is applied",
         len(recast_keeps([{"key": "k", "line": "Hi.", "recast": True, "whisper_score": 0.5}], {"k": None})[0]) == 1),
        ("a new line is applied even when the key already exists in olds",
         len(recast_keeps([{"key": "k", "line": "Hi.", "whisper_score": 0.5}], {"k": "Hi."})[0]) == 1),
        ("a bark that fits replaces an over-long one heard just as well, but not one that fits too", _overlong_bark_gives_way()),
        ("an over-long bark never replaces the shipped take, however well it was heard or respelled", _overlong_bark_is_held()),
        ("--apply measures the shipped bark on disk before judging its re-take", _shipped_bark_is_measured()),
        ("a boss bark over the battle test's cap is too long, though the same line spoken elsewhere is not",
         not duration_ok("Ow-ow-ow!", 2.08, "boss_line_lightning_dragon_bark_big_hit_0") and duration_ok("Ow-ow-ow!", 1.41, "boss_line_lightning_dragon_bark_big_hit_0")
         and duration_ok("Ow-ow-ow!", 2.08, "boss_line_lightning_dragon_3") and duration_ok("Ow-ow-ow!", 2.08)),
        ("the bark cap is the battle test's own number",
         re.findall(r"get_length\(\) > ([0-9.]+)", (REPO / "test/unit/test_a_boss_barks_in_battle.gd").read_text()) == [str(BARK_MAX_SEC)]),
        ("the renderer judges a take's length by its key",
         (lambda u: "duration_ok(line, dur, key)" in u[u.find("\ndef render_jobs("):u.find("\ndef ", u.find("\ndef render_jobs(") + 1)])(Path(__file__).read_text())),
        ("a bark audit does not start transcribing while a fold holds the box", _bark_audit_waits_for_the_box()[0]),
        ("a fold that starts mid-audit stops it, keeping the barks already heard", _bark_audit_waits_for_the_box()[1]),
        ("a bark audit served from its cache runs whatever holds the box", _bark_audit_waits_for_the_box()[2]),
        ("a bark audit with a take to transcribe finds Whisper first", _bark_heard_runtime()[0]),
        ("a bark audit served from its cache needs no Whisper", _bark_heard_runtime()[1]),
        ("a bark audit cut off keeps what it already heard", _bark_cache_survives_a_cut()),
        ("Whisper's CUDA libraries are loaded by path, since LD_LIBRARY_PATH set in-process is never read", _cuda_preload_by_path()),
        ("a re-recorded bark is heard again though its text sha is unchanged", _bark_rerecord_is_heard_again()),
        ("a cleared bark leaves the list until its take changes", _bark_after_clear()),
        ("the bark playlist holds the barks under the bar, worst first", _bark_playlist_order()),
        ("a re-cast bark keeps its own key and says its bubble's text", [(j["key"], j["job"], j["text"]) for j in bark_recast_jobs(["voice_rogue_victory_2"], {"voice_rogue_victory_2": "Mine."}, {"voice_rogue_victory_2": {"file": "f"}})] == [("voice_rogue_victory_2", "rogue", "Mine.")]),
        ("a --say on a re-cast bark is what the engine reads, marked respelled; the bubble's text is unchanged; without one the bark is not respelled",
         [(j["text"], j["spoken"], j["respelled"]) for j in bark_recast_jobs(["voice_cleric_victory_12"], {"voice_cleric_victory_12": "Amen. And loot."},
                                                                              {"voice_cleric_victory_12": {"file": "f"}}, {"voice_cleric_victory_12": "Amen. And loot!"})]
         == [("Amen. And loot.", "Amen. And loot!", True)]
         and [j["respelled"] for j in bark_recast_jobs(["voice_rogue_victory_2"], {"voice_rogue_victory_2": "Mine."}, {"voice_rogue_victory_2": {"file": "f"}})] == [False]
         and "texts, _manifest_sfx(repo), say)" in __import__("inspect").getsource(main)),
        ("a bark with no recording is refused, not rendered new", _refuses(lambda: bark_recast_jobs(["voice_rogue_x"], {"voice_rogue_x": "Hi."}, {}))),
        ("a re-cast bark renders under its own key, a line under its hero_line number", [job_key(j) for j in bark_recast_jobs(["voice_rogue_victory_2"], {"voice_rogue_victory_2": "Mine."}, {"voice_rogue_victory_2": {"file": "f"}})] + [job_key({"job": "rogue", "index": 7})] == ["voice_rogue_victory_2", variant_key("rogue", 7)]),
        ("a re-recorded bark keeps the text sha the game compares, not its audio's", _bark_sha_is_its_text()),
        ("a Fighter bark is refused", _refuses(lambda: bark_recast_jobs(["voice_fighter_x"], {"voice_fighter_x": "Hi."}, {"voice_fighter_x": {"file": "f"}}))),
        ("a re-cast boss line keeps its key, line and voice file, and asks for the delivery it was recorded with",
         [(j["key"], j["text"], j["meta"]["voice"], j["meta"]["exag"], j["meta"]["cfg"], job_key(j)) for j in boss_recast_jobs(["boss_line_pyrroth_31"], _BOSS_SFX, _BOSS_TUNE)]
         == [("boss_line_pyrroth_31", "Burn.", "pyrroth.wav", "0.6", "0.4", "boss_line_pyrroth_31")]),
        ("a boss line whose voice the server tunes as recorded takes the player route, with no delivery of its own",
         [j["meta"].get("delivery") for j in boss_recast_jobs(["boss_line_pyrroth_31"], _BOSS_SFX, _BOSS_TUNE)] == [None]),
        ("a boss line the server would deliver differently carries the delivery it was recorded with",
         [j["meta"].get("delivery") for j in boss_recast_jobs(["boss_line_pyrroth_31"], _BOSS_SFX, {"pyrroth.wav": {"exaggeration": 0.5, "cfg_weight": 0.4}})]
         == [{"exaggeration": 0.6, "cfg_weight": 0.4}]),
        ("a boss voice the server has no tuning for carries its recorded delivery too",
         [j["meta"].get("delivery") for j in boss_recast_jobs(["boss_line_pyrroth_31"], _BOSS_SFX, {})] == [{"exaggeration": 0.6, "cfg_weight": 0.4}]),
        ("with no delivery the request is the player route; with one, /tts names the voice, the delivery and the seed",
         tts_request("Hi.", "v.wav", 7) == (TTS_URL, {"model": "chatterbox", "input": "Hi.", "voice": "v.wav", "response_format": "wav", "seed": 7})
         and (lambda u, b: u.endswith("/tts") and (b["predefined_voice_id"], b["exaggeration"], b["cfg_weight"], b["seed"], b["voice_mode"]) == ("v.wav", 0.35, 0.5, 7, "predefined"))(
             *tts_request("Hi.", "v.wav", 7, {"exaggeration": 0.35, "cfg_weight": 0.5}))),
        ("a take is asked for in the delivery its voice carries, and with none when the server's tuning is the recording's",
         [synthesize_take(m, "Hi.", 3, lambda *a: a) for m in ({"voice": "v.wav"}, {"voice": "v.wav", "delivery": {"exaggeration": 0.4, "cfg_weight": 0.5}})]
         == [("Hi.", "v.wav", 3, None), ("Hi.", "v.wav", 3, {"exaggeration": 0.4, "cfg_weight": 0.5})]),
        ("--say gives a boss line its new respelling, marked so the take is kept on its own score; without it the recorded one stands",
         [(j["spoken"], j["respelled"]) for k in ({"boss_line_pyrroth_31": "Burrn."}, {}) for j in boss_recast_jobs(["boss_line_pyrroth_31"], _BOSS_SFX, _BOSS_TUNE, k)]
         == [("Burrn.", True), ("Burn.", False)]),
        ("a silent boss line is cast in the voice its recorded lines share, numbered after its last key; a duplicate is cast once",
         [(j["key"], j["text"], j["meta"]["voice"], j["meta"]["exag"], j["scene"]) for j in boss_scene_jobs(["Arbiter"], *_SCENE_FIX)[0]]
         == [("boss_line_arb_02", "Order.", "arb.wav", "0.4", "w2_a"), ("boss_line_arb_03", "Grade: F.", "arb.wav", "0.4", "w2_b")]),
        ("a boss shown by a short name is cast in its recorded voice and numbering, under the shown name, in the named scenes only",
         [(j["key"], j["speaker"], j["text"], j["meta"]["voice"]) for j in boss_as_jobs(["Arb = Arbiter"], _SCENE_FIX[0], {"x": {"steps": [{"speaker": "Arb", "text": "Kneel."}, {"speaker": "Other", "text": "No."}]}}, {})[0]]
         == [("boss_line_arb_02", "Arb", "Kneel.", "arb.wav")]),
        ("one voice with a line retaken at another delivery casts in the delivery most lines use; a tie is refused",
         _cast_exags(["Cur"], dict([_boss_rec("boss_line_cur_00", "A.", "Cur", "c.wav"), _boss_rec("boss_line_cur_01", "B.", "Cur", "c.wav"),
                                                                      _boss_rec("boss_line_cur_02", "C.", "Cur", "c.wav", "0.35")]),
                                                 {"s": {"steps": [{"speaker": "Cur", "text": "D."}]}}) == ["0.4"]
         and "no delivery is used by most" in _scene_refusal_in("Tie", dict([_boss_rec("boss_line_tie_00", "A.", "Tie", "t.wav"), _boss_rec("boss_line_tie_01", "B.", "Tie", "t.wav", "0.35")]))),
        ("a silent boss line that opens with a stage direction is held, not recorded",
         [(w, l) for w, _s, l in boss_scene_jobs(["Arbiter"], *_SCENE_FIX)[1]] == [("Arbiter", "The Arbiter sighs. 'Again.'")]),
        ("a scene line is not filed as one of the boss's battle barks", _scene_key_beside_barks() == ["boss_line_volt_01"]),
        ("a boss recorded in two voices, Glacius, or one with nothing silent is refused rather than guessed",
         "use 2 voices" in _scene_refusal("Two") and "Glacius" in _scene_refusal("Glacius")
         and "no silent cutscene line" in _scene_refusal("Nobody")),
        ("a boss line's opening stage direction is told from its speech, possessive included; a quote inside speech is not one",
         [stage_narration(_LOCK["line"], "Lockward"),
          stage_narration("The Lockward's sigil dims. 'A thief does not fight.'", "Lockward")[0],
          stage_narration("The same words. 'Order.' 'Purpose.'", "Mage")[0],
          stage_narration("Burn.", "Pyrroth")]
         == [("The Lockward locks mid-stance.", "You did not attack. You took."), "The Lockward's sigil dims.", "", ("", "Burn.")]),
        ("a --say for a boss line rides a recast that also names hero lines; a --say for a key not being re-cast is refused",
         _say_probe() == ({"hero_line_mage_0010": "Court magic."}, "--say names keys not being re-cast: boss_line_x_9")),
        ("a recast that would speak a stage direction is refused with the --say that drops it; the speech alone renders",
         "stage direction aloud" in _narrated_refusal() and '--say "boss_line_lockward_20=You did not attack. You took."' in _narrated_refusal()
         and "stage direction" in _narrated_refusal(spoken=_LOCK["line"])
         and _narrated_refusal(say={"boss_line_lockward_20": "You did not attack. You took."}) == ""
         and _narrated_refusal(spoken="You did not attack. You took.") == ""),
        ("an opening label is dropped only when it names the speaker; a readout's own words are not a label",
         [dropped_label("Purpose: unclear. Output: consistent.", "Unclear. Output: consistent.", "Calibrant"),
          dropped_label("Four queued. Assessed: reckless.", "Reckless.", "Calibrant"),
          dropped_label("Shadow Knight: Now you know the road.", "Now you know the road.", "shadow_knight"),
          dropped_label("Purpose: unclear.", "Purpose: unclear.", "Calibrant"),
          dropped_label("Burn.", "Burn.", "Pyrroth")]
         == ["Purpose:", "Four queued. Assessed:", "", "", ""]),
        ("a speaker's own name is a label; a readout sharing a word with the speaker is not",
         [is_speaker_label("Shadow Knight", "shadow_knight"), is_speaker_label("Meta Knight", "Meta Knight"),
          is_speaker_label("CLOCK_CYCLE_ALLOCATION", "Tempo of the Clock Cycle"), is_speaker_label("Purpose", "Calibrant")]
         == [True, True, False, False]),
        ("a recast that would say its speaker's label aloud is refused with the --say that drops it; a spoken readout label is not",
         [spoken_label("Meta Knight: Game over.", "Meta Knight: Game over.", "Meta Knight"),
          spoken_label("Meta Knight: Game over.", "Game over.", "Meta Knight"),
          spoken_label("CLOCK_CYCLE_ALLOCATION: priority=MAXIMUM.", "Clock cycle allocation. Priority: maximum.", "Tempo of the Clock Cycle")]
         == ["Meta Knight:", "", ""]
         and '--say "boss_line_x_1=Game over."' in _label_refusal(line="Meta Knight: 'Game over.'", spoken="Meta Knight: Game over.", speaker="Meta Knight")
         and '--say "boss_line_x_1=Game over."' in _label_refusal(line="Game over.", spoken="Meta Knight: Game over.", speaker="Meta Knight")),
        ("a recast that would drop a readout's label is refused with the --say that keeps it; the whole speech renders",
         "'Purpose:' unsaid" in _label_refusal() and '--say "boss_line_x_1=Purpose: unclear."' in _label_refusal()
         and _label_refusal(say={"boss_line_x_1": "Purpose: unclear."}) == ""),
        ("a hero recast finds the cutscene AND quest files that speak its lines (escaped dash, folded spaces), and only those",
         _sources_probe()[0] == ["cutscenes/a.json", "quests/q.json"]),
        ("a hero line no cutscene or quest speaks is refused by name, not rendered from nothing",
         "hero_line_mage_0003" in _sources_probe()[1]),
        ("the audit's re-record line names the free-engine hero, bark and boss lines to listen to, and nothing cleared, homophone-only, Fighter or Glacius",
         audit_recast_arg([{"key": k, "homophones_only": h, "cleared": c} for k, h, c in (
             ("hero_line_mage_0010", False, False), ("voice_bard_victory_1", False, False), ("boss_line_pyrroth_31", False, False),
             ("hero_line_fighter_0001", False, False), ("voice_fighter_x", False, False), ("boss_line_glacius_02", False, False),
             ("boss_line_frost_03", False, False), ("hero_line_mage_0020", True, False), ("hero_line_mage_0030", False, True))], _BOSS_SFX)
         == "hero_line_mage_0010,voice_bard_victory_1,boss_line_pyrroth_31"),
        ("a Glacius line is refused, by key or by voice file", _refuses(lambda: boss_recast_jobs(["boss_line_glacius_02"], _BOSS_SFX, _BOSS_TUNE))
         and _refuses(lambda: boss_recast_jobs(["boss_line_frost_03"], _BOSS_SFX, _BOSS_TUNE))),
        ("a recording asks the server before the first take: down, missing a voice, or closed to a delivery are each refused by name",
         (lambda jobs, ok: [
             "no TTS server answers" in tts_preflight(jobs, lambda u: (_ for _ in ()).throw(ConnectionRefusedError("refused"))),
             "COWIR_TTS_DEV=1" in tts_preflight(jobs, lambda u: (_ for _ in ()).throw(ConnectionRefusedError("refused"))),
             "with 500" in tts_preflight(jobs, lambda u: (500, None)),
             "with 503" in tts_preflight(jobs, lambda u: (503, ok)),
             "no b.wav" in tts_preflight(jobs, lambda u: (200, {"voices": ["a.wav"]}) if u.endswith("/v1/audio/voices") else (200, [])),
             "dev-only /tts" in tts_preflight(jobs, lambda u: (200, ok) if u.endswith("/v1/audio/voices") else (404, None)),
             tts_preflight(jobs, lambda u: (200, ok) if u.endswith("/v1/audio/voices") else (200, [])) == "",
             tts_preflight(jobs[:1], lambda u: (200, ok) if u.endswith("/v1/audio/voices") else (404, None)) == ""])(
             [{"job": "x", "meta": {"voice": "a.wav"}}, {"job": "y", "meta": {"voice": "b.wav", "delivery": {"exaggeration": 0.5, "cfg_weight": 0.5}}}],
             {"voices": ["a.wav", "b.wav"]}) == [True] * 8),
        ("two names for one job keep distinct recordings of the same words", _world_speakers_keep_their_lines()),
        ("a reworded line is re-taken under its own key, saying its new words", _a_reworded_line_keeps_its_key()),
        ("--apply of a reworded take records its new line and spoken; a plain re-cast keeps the line",
         recast_entry({"line": "L", "spoken": "S", "seed": 42}, {"line": "X", "spoken": "Y", "seed": 10}, False, True) == {"line": "X", "spoken": "Y", "seed": 10}
         and recast_entry({"line": "L", "spoken": "S", "seed": 42}, {"line": "X", "spoken": "Y", "seed": 10}) == {"line": "L", "spoken": "S", "seed": 10}),
        ("--apply hands a reworded key's rewording to recast_entry",
         'recast_entry(sfx[r["key"]], new, bool(r.get("respelled")), r["key"] in REWORDS)' in __import__("inspect").getsource(apply_to_repo)),
        ("--reword refuses a key not being re-cast, not a hero line, or not recorded",
         all(_exits(lambda r=r: reword_keys(r, frozenset({"hero_line_mage_0005", "boss_line_x_01", "hero_line_mage_0009"}), {"hero_line_mage_0005": {}, "hero_line_mage_0006": {}, "boss_line_x_01": {}}))
             for r in ({"hero_line_mage_0006": "t"}, {"boss_line_x_01": "t"}, {"hero_line_mage_0009": "t"}))
         and reword_keys({"hero_line_mage_0005": "t"}, frozenset({"hero_line_mage_0005"}), {"hero_line_mage_0005": {}}) == {"hero_line_mage_0005": "t"}),
        ("a branch that records lines its base does not names them, so a stale base cannot pass for clean",
         newer_recordings({"hero_line_a_0001": {}, "voice_x_hit": {}}, {"hero_line_a_0001": {}, "boss_line_b_02": {}, "hero_line_c_0003": {},
                                                                    "voice_y_hit": {}}) == ["boss_line_b_02", "hero_line_c_0003"]),
        ("a dialogue branch is asked which recorded lines it would leave unplayed; one already unplayed here is not its doing",
         unspoken_on({"hero_line_a_0001": {"line": "Kept."}, "boss_line_b_01": {"line": "Edited away."}, "hero_line_c_0002": {"line": "Gone already."},
                      "voice_d_hit": {"line": "Not a scene line."}},
                     {_panel_text("Kept."), _panel_text("Edited away.")}, {_panel_text("Kept.")}) == ["boss_line_b_01"]),
        ("--unspoken-on reads both sides and the manifest from refs, not the working tree; an unreadable or empty side exits 2, never a false clean", _a_ref_is_read_without_a_checkout()),
        ("a word CMU lacks is filled from EXTRA_PRON, so wyrm->worm is a homophone; CMU's own entry still wins",
         sound_of_pair("wyrm", "worm", with_extra_pron({"wyrm": [], "worm": ["W ER1 M"]}, {"wyrm", "worm"})) == "same"
         and sound_of_pair("wains", "wanes", with_extra_pron({"wanes": ["W EY1 N Z"]}, {"wains", "wanes"})) == "same"
         and with_extra_pron({"wyrm": ["X"]}, {"wyrm"})["wyrm"] == ["X"] and "wyrm" not in with_extra_pron({}, {"worm"})
         and (lambda src: src.count("with_extra_pron(") == 2)(Path(__file__).read_text()[Path(__file__).read_text().find("\ndef cmu_pronunciations("):
                                                                   Path(__file__).read_text().find("\ndef take_status(")])),
        ("a script word heard split in two is a homophone only when the two heard words together say it",
         (lambda pron: split_sound("masterites", "master", {"rights"}, pron) == "rights"
          and split_sound("masterites", "master", {"writes"}, pron) == "" and split_sound("masterites", "master", set(), pron) == ""
          and split_sound("bread", "brain", {"rights"}, pron) == ""
          and heard_after("The master rights? The master plan.", "master") == {"rights", "plan"}
          and (lambda rows: rows["a"]["homophones_only"] and rows["a"]["sounds"] == ["same as 'master rights'"]
               and not rows["b"]["homophones_only"] and rows["b"]["sounds"] == ["differs"])({r["key"]: r for r in audit_manifest({
              "a": {"line": "The memos, the Masterites? Because", "whisper_heard": "The memos? The master rights? Because", "voice": ""},
              "b": {"line": "The memos, the Masterites? Because", "whisper_heard": "The memos? The master writes? Because", "voice": ""}}, pron)}))(
             {"masterites": ["M AE1 S T ER0 AY2 T S"], "master": ["M AE1 S T ER0"], "rights": ["R AY1 T S"], "writes": ["R AY1 T S Z"],
              "bread": ["B R EH1 D"], "brain": ["B R EY1 N"]})),
        ("the audit looks up the word Whisper heard after each look-alike, so a split can be sounded out",
         (lambda src: 'for w in (p[0], p[1], *heard_after(e["whisper_heard"], p[1]))}' in src[src.find("\ndef main("):])(Path(__file__).read_text())),
        ("a boss line with no recording is refused", _refuses(lambda: boss_recast_jobs(["boss_line_nobody_00"], _BOSS_SFX, _BOSS_TUNE))),
        ("an audit-only or recast-only option without its mode is refused rather than dropped on the way to a render",
         [orphan_flags(argparse.Namespace(**{**_NO_FLAGS, **f})) for f in
          ({"playlist": Path("p.m3u")}, {"playlist": Path("p.m3u"), "audit": True}, {"playlist": Path("p.m3u"), "audit_barks": True},
           {"audit_base": "origin/main"}, {"audit_base": "origin/main", "audit": True}, {"say": ["k=v"]}, {"say": ["k=v"], "recast": "k"}, {},
           {"runway": 5}, {"runway": 5, "audit": True}, {"runway": 0}, {"runway": 5, "boss_scenes": ["next"]}, {"runway": 5, "boss_scenes": ["Arbiter"]}, {"reword": ["k=v"]}, {"reword": ["k=v"], "recast": "k"})]
         == [["--playlist needs --audit or --audit-barks"], [], [], ["--audit-base needs --audit"], [], ["--say needs --recast"], [], [],
             ["--runway needs --audit or --boss-scenes next"], [], ["--runway needs --audit or --boss-scenes next"], [], ["--runway needs --audit or --boss-scenes next"], ["--reword needs --recast"], []]),
        ("a cached take is reused only for the same words, voice and delivery under its key and seed",
         (lambda m: take_cache_name("k", 7, m, "twenty") == take_cache_name("k", 7, dict(m), "twenty")
          and len({take_cache_name("k", 7, m, "twenty"), take_cache_name("k", 7, m, "twenty-four"),
                   take_cache_name("k", 7, {**m, "voice": "other.wav"}, "twenty"),
                   take_cache_name("k", 7, {**m, "delivery": {"exaggeration": 0.5}}, "twenty"),
                   take_cache_name("k", 42, m, "twenty"), take_cache_name("j", 7, m, "twenty")}) == 6)(
             {"voice": "the_calibrant.wav", "delivery": {"exaggeration": 0.35}})),
        ("a re-take writes its own whisper_score over the old take's, and a take without one leaves no score behind",
         recast_entry({"line": "L", "whisper_heard": "Ow. Ow.", "whisper_score": 0.8}, manifest_entry(
             {"key": "k", "speaker": "S", "scene": "x", "line": "L", "source_sha": "a", "voice": "v", "voice_gender": "male", "model": "m",
              "seed": 42, "whisper_heard": "OW! OW! OW!", "whisper_score": 0.99987, "gain_db": -2.0}))["whisper_score"] == 1.0
         and "whisper_score" not in manifest_entry({"key": "k", "speaker": "S", "scene": "x", "line": "L", "source_sha": "a", "voice": "v",
                                                    "voice_gender": "male", "model": "m", "seed": 42, "whisper_heard": "L", "gain_db": 0.0})),
        ("render_jobs names every cached take through take_cache_name, never by key and seed alone",
         (lambda src: "take_cache_name(key, seed, meta, spoken)" in src and "_s{seed}" not in src)(__import__("inspect").getsource(render_jobs))),
        ("a boss take's source_sha hashes its line, as the recorded ones do",
         _boss_take_sha() == hashlib.sha256(b"Burn.").hexdigest()[:16]),
    ]
    for name, ok in arms:
        print(f"  {'ok  ' if ok else 'FAIL'} {name}")
    return 0 if all(ok for _, ok in arms) else 1


def main() -> int:
    if sys.argv[1:] == ["--selftest"]:
        return selftest()
    global TAKE_ROOT
    args = parse_args()
    repo = args.repo.resolve()
    TAKE_ROOT = repo
    args.out = work_dir(args.out, repo, "dialogue-voice-out")
    if args.cleared:
        path = repo / "data" / "sfx_manifest.json"
        manifest = json.loads(path.read_text())
        done = clear_listened(manifest.get("sfx", {}), [k.strip() for k in args.cleared.split(",") if k.strip()])
        path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
        print(f"cleared {len(done)} take(s) as listened to: {', '.join(done)}")
        return 0
    if args.unspoken_on:
        sfx, here, there = unspoken_sides(repo, args.unspoken_base, args.unspoken_on)
        at = subprocess.run(["git", "-C", str(repo), "rev-parse", "--short", "HEAD" if args.unspoken_base == "." else args.unspoken_base],
                            capture_output=True, text=True).stdout.strip()
        print(f"judging the recordings of {args.unspoken_base} ({at}) against {args.unspoken_on}", flush=True)
        lost = unspoken_on(sfx, here, there)
        for k in lost:
            print(f"UNSPOKEN-ON  {k:44}  {sfx[k].get('speaker', '')}: {sfx[k]['line'][:90]}{keep_note(sfx[k])}")
        print(f"{len(lost)} recorded line(s) {args.unspoken_base} speaks that {args.unspoken_on} would leave unplayed "
              "(re-take each with --recast KEY --reword KEY=TEXT, as a pair of that branch)"
              f"; {sum(elevenlabs_take(sfx[k]) for k in lost)} of them ElevenLabs takes to keep on disk.")
        return 1 if lost else 0
    if args.audit_barks:
        sfx = _manifest_sfx(repo)
        texts = bark_texts(json.loads((repo / "data" / "job_personas.json").read_text()))
        keys = sorted(k for k in texts if isinstance(sfx.get(k), dict) and not sfx[k].get("line"))
        low, voiceless = audit_barks(sfx, texts, bark_heard(repo, sfx, keys, repo / "tmp" / "bark_heard.json"))
        pron = cmu_pronunciations(bark_look_alike_words(low)) if low else {}
        if low and not pron:
            print("WARNING: no pronouncing dictionary (cmudict not importable and uv failed); no bark is marked as homophones-only", flush=True)
        low, homophones = split_homophones(low, pron, sfx)
        for got, key, want, h in low:
            print(f"{got:.2f}  {key:42}  says: {want}  | heard: {h}")
        for got, key, want, h in homophones:
            print(f"homophones  {key:42}  says: {want}  | heard: {h}")
        to_record, waiting = split_voiceless(voiceless)
        for key in to_record:
            print(f"NO CLIP  {key:42}  says: {texts[key]}")
        for key in waiting:
            print(f"WAITS    {key:42}  says: {texts[key]}  (no free-engine voice for this job; do not record it here)")
        cleared = sum(heard_ok(sfx[k]) for k in keys)
        print(f"{len(keys)} bark(s) heard: {len(low)} under the bar (listen to these), {len(homophones)} under it only by a dictionary homophone, {cleared} already listened to, {len(to_record)} line(s) with no clip, {len(waiting)} waiting on a voice ruling.")
        if args.playlist:
            args.playlist.write_text(bark_playlist(low, sfx, repo))
            print(f"wrote {len(low)} bark(s) to listen to into {args.playlist}; clear each with --cleared KEY")
        if args.listen_page:
            args.listen_page.write_text(listen_page(bark_listen_items(low, sfx), repo))
            print(f"wrote {len(low)} bark(s) to listen to into {args.listen_page}; tick the right ones and paste the command it builds")
        if recast_arg(low):
            print(f"re-record the ones that are wrong (drop a key you cleared by ear): --recast {recast_arg(low)}")
        return 0
    if args.drop_unreached:
        drop, kept = drop_unreached(repo, args.apply, args.drop_anyway)
        m = json.loads((repo / "data" / "sfx_manifest.json").read_text())["sfx"] if not args.apply else {}
        for k in drop:
            print(f"{'DROPPED' if args.apply else 'WOULD DROP'}  {k}" + (f"  {m[k].get('speaker', '')}: {m[k]['line'][:80]}" if k in m else ""))
        for k in kept:
            print(f"KEPT  {k}  (ElevenLabs take: never deleted)")
        print(f"{len(drop)} unreached recording(s) {'dropped' if args.apply else 'to drop (rerun with --apply)'}; {len(kept)} ElevenLabs take(s) kept on disk.")
        return 0
    if args.audit:
        sfx = _manifest_sfx(repo)
        words = {w for e in sfx.values() if isinstance(e, dict) and e.get("whisper_heard") and e.get("line")
                 for p in look_alikes(e.get("spoken") or e["line"], e["whisper_heard"])
                 for w in (p[0], p[1], *heard_after(e["whisper_heard"], p[1]))}
        pron = cmu_pronunciations(words)
        if not pron:
            print("WARNING: no pronouncing dictionary (cmudict not importable and uv failed); no line is marked as homophones-only", flush=True)
        base = manifest_at(repo, args.audit_base) if args.audit_base else None
        rows = audit_manifest(sfx, pron, base)
        for r in rows:
            pairs = ", ".join(f"{w}->{h} {x:.2f} {snd}" for (w, h, x), snd in zip(r["pairs"], r["sounds"]))
            status = f"{r['status']:9} " if base is not None else ""
            label = "cleared   " if r["cleared"] else ("homophones" if r["homophones_only"] else "LISTEN    ")
            print(f"{label}  {status}{r['key']:44}  {pairs}  | heard: {r['heard']}")
        listen = sum(not r["homophones_only"] and not r["cleared"] for r in rows)
        cleared = sum(r["cleared"] for r in rows)
        print(f"{len(rows)} line(s) passed on a look-alike word: {listen} with a word that may sound different (listen to these), "
              f"{len(rows) - listen - cleared} where every swap is a dictionary homophone, {cleared} already listened to.")
        if args.playlist:
            args.playlist.write_text(audit_playlist(rows, sfx, repo))
            print(f"wrote {listen} line(s) to listen to into {args.playlist}; clear each with --cleared KEY")
        held_path = repo / "tmp" / "recast_held.json"
        ears = held_ears(rows, sfx, json.loads(held_path.read_text()) if held_path.exists() else {})
        if ears:
            print(f"{len(ears)} already re-taken and held on an ear, not the take (listen, then --cleared KEY): {', '.join(ears)}")
        if audit_recast_arg(rows, sfx, tuple(ears)):
            print(f"re-record the ones that are wrong (drop a key you cleared by ear): --recast {audit_recast_arg(rows, sfx, tuple(ears))}")
        if base is not None:
            from collections import Counter
            by = Counter(r["status"] for r in rows if not r["homophones_only"] and not r["cleared"])
            print(f"of the {listen} to listen to, against {args.audit_base}: {by['shipped']} shipped (this take is there), "
                  f"{by['replaced']} replaced (another take is there), {by['new']} new (not there).")
        if args.listen_page:
            items = listen_items(rows, sfx, json.loads(held_path.read_text()) if held_path.exists() else {})
            args.listen_page.write_text(listen_page(items, repo))
            print(f"wrote {len(items)} take(s) to listen to into {args.listen_page}; tick the right ones and paste the command it builds")
        under = below_bar_lines(sfx)
        for k, sc in under:
            print(f"BELOW BAR  {k:44}  {sc:.2f}  {sfx[k].get('spoken') or sfx[k]['line']!r:.60}  | heard: {sfx[k]['whisper_heard'][:60]}")
        print(f"{len(under)} recorded line(s) whose transcript scores under 0.95 (a repeat or restart swaps no word; listen, then --cleared KEY).")
        sfx_only = sorted(k for k, e in sfx.items() if isinstance(e, dict) and e.get("line") and e.get("whisper_heard") and plays_as_sfx(str(e["line"])))
        if sfx_only:
            print(f"{len(sfx_only)} recorded line(s) play rat_king_squeak instead of their clip, so no take of theirs is judged: {', '.join(sfx_only)}")
        for k, f, v in numeric_field_errors(sfx):
            print(f"NOT A NUMBER  {k:41}  {f}={v!r}  (a recorded {f} must be a number, not text)")
        for k in wordless_lines(sfx):
            print(f"WORDLESS   {k:44}  {sfx[k].get('spoken') or sfx[k]['line']!r:.60}  | heard: {sfx[k]['whisper_heard'][:60]}  (no word to score; listen, then --cleared KEY)")
        for k in line_only_lines(sfx):
            print(f"LINE ONLY  {k:44}  {sfx[k]['spoken']!r:.60}  | heard: {sfx[k]['whisper_heard'][:60]}  (heard as its line, not its respelling; listen, then --cleared KEY)")
        gone = unreached_lines(sfx, authored_texts(repo))
        for k in gone:
            print(f"UNREACHED  {k:44}  no dialogue says: {sfx[k]['line'][:90]}{keep_note(sfx[k])}")
        print(f"{len(gone)} recorded line(s) no authored dialogue reaches (the text was edited or split after recording)"
              f"; {sum(elevenlabs_take(sfx[k]) for k in gone)} of them ElevenLabs takes to keep on disk.")
        shadowed = shadowed_lines(sfx)
        for k, w in shadowed:
            print(f"SHADOWED   {k:44}  never plays: {w} has the same speaker and line and comes first")
        print(f"{len(shadowed)} recording(s) shadowed by an earlier one.")
        scenes = {p.stem: json.loads(p.read_text()) for p in sorted((repo / "data" / "cutscenes").glob("*.json"))}
        silent = silent_boss_scene_lines(sfx, scenes)
        deploy_sh = (repo / "tools" / "deploy_web.sh").read_text() if (repo / "tools" / "deploy_web.sh").is_file() else ""
        sizes, basis = packed_clip_sizes(repo, sfx)
        cost = silent_web_cost(sfx, silent, sizes)
        worlds = art_worlds(repo)
        if no_worlds_warning(worlds):
            print(no_worlds_warning(worlds))
        for w, who, c, total, fits in recording_plan(silent, cost, args.runway, boss_worlds(sfx, worlds)):
            rows = silent[who]
            mark = "" if args.runway is None else ("  fits" if fits else "  OVER")
            print(f"SILENT     {len(rows):4}  {who:32}  ~{c / 1e6:4.2f} MB  W{w}  then ~{total / 1e6:5.2f} MB{mark}  e.g. {rows[0][0]}: {rows[0][1][:50]}")
        print(f"{sum(len(v) for v in silent.values())} cutscene line(s) from {len(silent)} voiced boss(es) with no recording (they play as blips);"
              f" recording them all would add ~{sum(cost.values()) / 1e6:.1f} MB to the web pck ({web_ship_terms(deploy_sh)}); priced on {len(sizes)} clips' {basis}.")
        near = near_name_speakers(sfx, scenes)
        for sp, (who, n) in sorted(near.items()):
            print(f"NEAR-NAME  {n:4}  {sp!r} is spelled almost like the voiced {who!r}")
        print(f"{len(near)} cutscene speaker(s) one spelling away from a voiced boss ({sum(n for _, n in near.values())} line(s) play as blips).")
        return 0
    recast = frozenset(k for k in args.recast.split(",") if k)
    refuse_sfx_recast(recast, _manifest_sfx(repo))
    REWORDS.update(reword_keys(parse_say(args.reword), recast, _manifest_sfx(repo)))
    say = parse_say(args.say)
    texts = bark_texts(json.loads((repo / "data" / "job_personas.json").read_text()))
    barks = bark_recast_jobs(sorted(k for k in recast if k.startswith("voice_")), texts, _manifest_sfx(repo), say)
    tuning = json.loads((repo / TUNING).read_text()).get("voices", {}) if (repo / TUNING).exists() else {}
    barks += boss_recast_jobs(sorted(k for k in recast if k.startswith("boss_line_")), _manifest_sfx(repo), tuning, say)
    say = say_for_dialogue(say, recast, {b["key"] for b in barks})
    recast -= {b["key"] for b in barks}
    if args.boss_scenes:
        scenes = {p.stem: json.loads(p.read_text()) for p in sorted((repo / "data" / "cutscenes").glob("*.json"))}
        if "next" in args.boss_scenes:
            sfx = _manifest_sfx(repo)
            cost = silent_web_cost(sfx, silent_boss_scene_lines(sfx, scenes), packed_clip_sizes(repo, sfx)[0])
            who, w, c, skipped = next_boss(sfx, scenes, tuning, cost, boss_worlds(sfx, art_worlds(repo)), args.runway)
            for s_who, why in skipped:
                print(f"  SKIP {s_who}: {why}", flush=True)
            print(f"  NEXT {who} (W{w}, ~{c / 1e6:.2f} MB on the web pck)", flush=True)
            args.boss_scenes = [who if b == "next" else b for b in args.boss_scenes]
        found, held = boss_scene_jobs(args.boss_scenes, _manifest_sfx(repo), scenes, tuning)
        for who, scene, line in held:
            print(f"  HELD {who} {scene}: opens with a stage direction or its own label, not recorded: {line[:80]}", flush=True)
        barks += found
    if args.boss_as:
        if not args.files:
            raise SystemExit("--boss-as needs the scene files to read: a short name like 'Warden' is another boss in another world")
        found, held = boss_as_jobs(args.boss_as, _manifest_sfx(repo), {p.stem: json.loads(p.read_text()) for p in args.files}, tuning)
        for who, scene, line in held:
            print(f"  HELD {who} {scene}: opens with a stage direction or its own label, not recorded: {line[:80]}", flush=True)
        barks += found
    if recast and not args.files:
        args.files = recast_sources(sorted(recast), _manifest_sfx(repo), repo / "data")
    if not args.files and not barks:
        raise SystemExit("name the dialogue files to read (or pass --audit)")
    files = []
    for raw in args.files:
        path = raw if raw.is_absolute() else (Path.cwd() / raw)
        if not path.exists():
            raise SystemExit(f"missing dialogue file: {raw}")
        files.append(path.resolve())
    renderable, skipped = extract_jobs(files, repo, recast, say) if files or recast else ([], [])
    renderable += barks
    print(
        f"extract: {len(renderable)} chatterbox clips, {len(skipped)} unrecorded Fighter lines skipped, "
        f"from {len(files)} file(s)",
        flush=True,
    )
    if unvoiced_note(unvoiced_speakers(files, repo)):
        print(unvoiced_note(unvoiced_speakers(files, repo)), flush=True)
    if args.list:
        for rec in renderable:
            print(f"  {rec['job']:7} {rec['scene']:28} [{rec['index']}] {rec['text']}")
        if skipped:
            print("  -- Fighter (unrecorded, skipped) --")
            for rec in skipped:
                print(f"  fighter {rec['scene']:28} [{rec['index']}] {rec['text']}")
        return 0
    if len(renderable) > args.cap:
        raise SystemExit(
            f"{len(renderable)} clips exceeds --cap {args.cap}; pass fewer files or raise --cap"
        )
    if args.apply_only:
        results_path = args.out / "results.json"
        if not results_path.exists():
            raise SystemExit(f"no {results_path}; render first")
        results = json.loads(results_path.read_text())
        apply_to_repo(keep_better_takes(results, repo), repo)
        return 0
    if not renderable:
        print("nothing to render", flush=True)
        return 0
    if args.voices_dir:
        if not args.voices_dir.is_dir():
            raise SystemExit(f"--voices-dir {args.voices_dir} is not a folder (the server's voices/, e.g. <install>/voices)")
        copied, absent = stage_voices(renderable, args.voices_dir, REPO / "voice_refs")
        for v in copied:
            print(f"  staged {v} into {args.voices_dir}", flush=True)
        if absent:
            raise SystemExit(f"--voices-dir: no voice_refs/ copy of {', '.join(absent)}; nothing rendered")
    problem = tts_preflight(renderable)
    if problem:
        raise SystemExit(problem)
    results = render_jobs(renderable, args.out)
    write_report(results, skipped, args.out)
    print(f"\nDONE {len(results)} clips -> {args.out}", flush=True)
    print(render_verdict(results), flush=True)
    if args.apply:
        apply_to_repo(keep_better_takes(results, repo), repo)
    return 0


if __name__ == "__main__":
    sys.exit(main())
