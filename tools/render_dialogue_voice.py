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
TARGET_LUFS = -16.0
BASE_DB = -4.0
PEAK_CEILING_DB = -1.0
MAX_GAIN_DB = 8.0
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


def _existing_max(repo: Path, job: str) -> int:
    path = repo / "data" / "sfx_manifest.json"
    if not path.exists():
        return 0
    sfx = json.loads(path.read_text()).get("sfx", {})
    mx = 0
    prefix = f"hero_line_{job}_"
    for k in sfx:
        if k.startswith(prefix):
            try:
                mx = max(mx, int(k.rsplit("_", 1)[-1]))
            except ValueError:
                pass
    return mx


def _already_recorded(repo: Path, speaker: str, text: str) -> str:
    path = repo / "data" / "sfx_manifest.json"
    if not path.exists():
        return ""
    sfx = json.loads(path.read_text()).get("sfx", {})
    want = " ".join(text.strip().split())
    sp = speaker.strip()
    for k, e in sfx.items():
        if not isinstance(e, dict) or "line" not in e:
            continue
        if " ".join(str(e["line"]).split()) == want and str(e.get("speaker", "")).strip() == sp:
            return str(k)
    return ""


def extract_jobs(files: list[Path], repo: Path) -> tuple[list[dict], list[dict]]:
    names = load_party_speakers(repo)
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
            key = (job, " ".join(text.strip().split()))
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
                skipped_fighter.append(rec)
            else:
                renderable.append(rec)
    # Continue per-job nnnn from keys already in data/sfx_manifest.json so a
    # later batch (Phase 1b, etc.) does not collide with hero_line_<job>_0001.
    job_n = {j: _existing_max(repo, j) for j in PARTY_JOBS}
    kept = []
    for rec in renderable:
        existing = _already_recorded(repo, rec["speaker"], rec["text"])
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
    return kept, skipped_fighter


def norm(s: str) -> str:
    s = s.lower()
    s = s.replace("...", " ").replace("…", " ")
    s = re.sub(r"[^a-z0-9\s]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def score_heard(expected: str, heard: str) -> float:
    a, b = norm(expected), norm(heard)
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0
    aw, bw = a.split(), b.split()
    if not aw or not bw:
        return 0.0
    aset, bset = set(aw), set(bw)
    inter = len(aset & bset)
    rec = inter / len(aset)
    prec = inter / len(bset)
    if rec == 1.0 and prec >= 0.7:
        return 0.95
    import difflib
    return difflib.SequenceMatcher(None, a, b).ratio()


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


def duration_ok(text: str, dur: float) -> bool:
    words = word_count(text)
    # Comfortable spoken rate is ~2.5–4.5 words/sec, plus a little tail.
    lo = max(MIN_SEC, words * 0.16)
    hi = min(MAX_SEC, max(2.0, words * 0.85 + 1.5))
    return lo <= dur <= hi


def synthesize(text: str, voice: str, seed: int) -> bytes:
    body = json.dumps({
        "model": "chatterbox",
        "input": text,
        "voice": voice,
        "response_format": "wav",
        "seed": seed,
    }).encode()
    req = urllib.request.Request(
        TTS_URL,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        data = resp.read()
    if not data.startswith(b"RIFF"):
        raise RuntimeError(f"not a wav (seed {seed}): {data[:40]!r}")
    return data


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


def gain_db(lufs, peak) -> float:
    if lufs is None:
        return 0.0
    want = TARGET_LUFS - lufs
    if peak is not None:
        max_gain = PEAK_CEILING_DB - BASE_DB - peak
        if want > max_gain:
            want = max_gain
    return max(-MAX_GAIN_DB, min(MAX_GAIN_DB, round(want, 1)))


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


def _ensure_cublas_on_path() -> None:
    if os.environ.get("COWIR_SKIP_CUBLAS_PATH"):
        return
    extra = _nvidia_lib_path(sys.executable)
    if not extra:
        return
    cur = os.environ.get("LD_LIBRARY_PATH", "")
    if extra not in cur:
        os.environ["LD_LIBRARY_PATH"] = extra + ((":" + cur) if cur else "")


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


def render_jobs(jobs: list[dict], out: Path) -> list[dict]:
    ensure_whisper_runtime()
    wav_dir = out / "wav"
    seed_dir = out / "seeds"
    wav_dir.mkdir(parents=True, exist_ok=True)
    seed_dir.mkdir(parents=True, exist_ok=True)
    results: list[dict] = []
    for rec in jobs:
        job = rec["job"]
        meta = VOICE_META[job]
        n = rec["index"]
        line = rec["text"]
        spoken = rec.get("spoken") or spoken_form(line)
        key = variant_key(job, n)
        print(f"\n=== {job} {rec['scene']} [{n}] {line!r} ===", flush=True)
        best = None
        for seed in SEEDS:
            wav_path = seed_dir / f"{key}_s{seed}.wav"
            if wav_path.exists() and wav_path.stat().st_size > 1000:
                print(f"  seed {seed}: reuse {wav_path.name}", flush=True)
            else:
                try:
                    data = synthesize(spoken, meta["voice"], seed)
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
            sc = score_heard(spoken, heard)
            ok_len = duration_ok(line, dur)
            print(
                f"  seed {seed}: {dur:.2f}s heard={heard!r} score={sc:.3f} len_ok={ok_len}",
                flush=True,
            )
            cand = {
                "seed": seed, "dur": dur, "heard": heard, "score": sc,
                "wav": wav_path, "ok_len": ok_len,
            }
            if best is None or (sc, ok_len, -abs(dur - max(1.0, word_count(line) / 3.0))) > (
                best["score"], best["ok_len"], -abs(best["dur"] - max(1.0, word_count(line) / 3.0))
            ):
                best = cand
            if sc >= 0.95 and ok_len:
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
        g = gain_db(lufs, peak)
        sha = hashlib.sha256(ogg_final.read_bytes()).hexdigest()[:16]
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
            "seed": best["seed"],
            "duration": round(best["dur"], 3),
            "whisper_heard": best["heard"],
            "whisper_score": round(best["score"], 3),
            "lufs": lufs,
            "peak": peak,
            "gain_db": g,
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
    if skipped:
        lines.append("")
        lines.append("# fighter lines skipped (ElevenLabs Harry; no paid calls)")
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
    }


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
        sfx[r["key"]] = manifest_entry(r)
        print(f"  wrote {dest.relative_to(repo)}  manifest key {r['key']}", flush=True)
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print(f"  updated {manifest_path.relative_to(repo)}", flush=True)


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("files", nargs="+", type=Path, help="Dialogue JSON files (cutscenes, etc.)")
    p.add_argument("--list", action="store_true", help="Print extractable lines and exit")
    p.add_argument("--apply", action="store_true", help="Copy oggs into assets/audio/sfx and merge data/sfx_manifest.json")
    p.add_argument("--apply-only", action="store_true", help="Merge already-rendered --out results into the repo without synthesizing again")
    p.add_argument("--out", type=Path, default=Path("/tmp/dialogue-voice-out"), help="Working directory for wav/ogg/reports")
    p.add_argument("--repo", type=Path, default=REPO, help="Repo root (defaults to the tree this tool lives in)")
    p.add_argument("--cap", type=int, default=150, help="Refuse to render more than this many clips (Phase 1 budget is 107)")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    repo = args.repo.resolve()
    files = []
    for raw in args.files:
        path = raw if raw.is_absolute() else (Path.cwd() / raw)
        if not path.exists():
            raise SystemExit(f"missing dialogue file: {raw}")
        files.append(path.resolve())
    renderable, skipped = extract_jobs(files, repo)
    print(
        f"extract: {len(renderable)} chatterbox clips, {len(skipped)} fighter lines skipped, "
        f"from {len(files)} file(s)",
        flush=True,
    )
    if args.list:
        for rec in renderable:
            print(f"  {rec['job']:7} {rec['scene']:28} [{rec['index']}] {rec['text']}")
        if skipped:
            print("  -- fighter (skipped) --")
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
        apply_to_repo(results, repo)
        return 0
    if not renderable:
        print("nothing to render", flush=True)
        return 0
    results = render_jobs(renderable, args.out)
    write_report(results, skipped, args.out)
    print(f"\nDONE {len(results)} clips -> {args.out}", flush=True)
    if args.apply:
        apply_to_repo(results, repo)
    return 0


if __name__ == "__main__":
    sys.exit(main())
