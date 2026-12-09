#!/usr/bin/env python3
"""Render Fighter dialogue clips with ElevenLabs Harry (Fierce Warrior).

struktured ruled 2026-10-29 that the Fighter stays on ElevenLabs Harry
(SOYHLrjzK2X1ezoPC6cr). This script is the paid path: it reads
ELEVENLABS_API_KEY from the environment (documented: `source setenv.sh`).
It never prints the key.

Casting and voice_settings match cowir-sfx tmp/voice/gen_samples.py and
gen_bulk.py (the pack struktured heard): multilingual v2, stability 0.60,
style 0.30, similarity_boost 0.75, speaker boost on.

THIS SCRIPT ONLY RENDERS LINES YOU PASS. Approval 2026-11-30 (updated 12:31 AM ET):
37 unique Phase 1 forced-path Fighter lines plus 19 unique Phase 1b event-chat
Fighter lines. Later-world files are not approved. Keep this job under $10.

Usage:
  source /path/to/setenv.sh   # sets ELEVENLABS_API_KEY
  tools/render_fighter_harry_dialogue.py --list data/cutscenes/world1_prologue.json ...
  tools/render_fighter_harry_dialogue.py --out tmp/dialogue-voice-fighter-out DATA...
  tools/render_fighter_harry_dialogue.py --apply-only --out tmp/dialogue-voice-fighter-out DATA...
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

# Reuse Chatterbox tool helpers when present (same repo).
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_dialogue_voice as base  # noqa: E402

VOICE_NAME = "Harry - Fierce Warrior"
VOICE_ID = "SOYHLrjzK2X1ezoPC6cr"
MODEL_ID = "eleven_multilingual_v2"
STABILITY = 0.60
STYLE = 0.30
SIMILARITY = 0.75
SPEAKER_BOOST = True
API_URL = f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE_ID}"
# List price checked 2026-11-16 on elevenlabs.io/pricing/api
LIST_USD_PER_1K = 0.08


def api_key() -> str:
    key = os.environ.get("ELEVENLABS_API_KEY", "")
    if not key:
        raise SystemExit(
            "ERROR: ELEVENLABS_API_KEY is not set. Documented path: source setenv.sh"
        )
    return key


def request(method: str, url: str, data: bytes | None = None, headers: dict | None = None, timeout: int = 90):
    hdrs = {"xi-api-key": api_key()}
    if headers:
        hdrs.update(headers)
    req = urllib.request.Request(url, data=data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read(), dict(resp.headers)
    except urllib.error.HTTPError as e:
        body = e.read()
        raise SystemExit(f"ElevenLabs HTTP {e.code} on {url}: {body[:300]!r}") from None


def subscription_summary() -> dict:
    _status, raw, _hdrs = request("GET", "https://api.elevenlabs.io/v1/user/subscription")
    data = json.loads(raw.decode())
    # Keep only non-sensitive billing fields
    keep = {}
    for k in (
        "tier", "status", "character_count", "character_limit",
        "next_character_count_reset_unix", "currency", "has_open_invoices",
        "next_invoice", "voice_limit",
    ):
        if k in data:
            keep[k] = data[k]
    return keep


def synthesize_mp3(text: str) -> bytes:
    body = json.dumps({
        "text": text,
        "model_id": MODEL_ID,
        "voice_settings": {
            "stability": STABILITY,
            "similarity_boost": SIMILARITY,
            "style": STYLE,
            "use_speaker_boost": SPEAKER_BOOST,
        },
    }).encode()
    _status, raw, _hdrs = request(
        "POST",
        API_URL + "?output_format=mp3_44100_128",
        data=body,
        headers={"Content-Type": "application/json"},
    )
    if not raw or len(raw) < 100:
        raise RuntimeError(f"tiny or empty audio ({len(raw)} bytes)")
    return raw


def existing_max(repo: Path, job: str) -> int:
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


def already_recorded(repo: Path, speaker: str, text: str) -> str:
    path = repo / "data" / "sfx_manifest.json"
    if not path.exists():
        return ""
    sfx = json.loads(path.read_text()).get("sfx", {})
    want = " ".join(text.strip().split())
    for k, e in sfx.items():
        if not isinstance(e, dict) or "line" not in e:
            continue
        if " ".join(str(e["line"]).split()) == want and str(e.get("speaker", "")).strip() == speaker.strip():
            return str(k)
    return ""


def extract_fighter(files: list[Path], repo: Path) -> list[dict]:
    names = base.load_party_speakers(repo)
    seen: set[tuple[str, str]] = set()
    rows: list[dict] = []
    n = existing_max(repo, "fighter")
    for path in files:
        data = json.loads(path.read_text())
        lines: list[tuple[str, str]] = []
        base.walk_speaker_text(data, lines)
        slug = base.scene_slug(path, repo)
        cid = (data.get("id") if isinstance(data, dict) else None) or slug
        for speaker, text in lines:
            job = base.party_job_for(speaker, names)
            if job != "fighter":
                continue
            if base.is_ellipsis_only(text):
                continue
            key = (speaker.strip(), " ".join(text.strip().split()))
            if key in seen:
                continue
            seen.add(key)
            existing = already_recorded(repo, speaker.strip(), text)
            n_next = n + 1 if not existing else 0
            if not existing:
                n += 1
            rows.append({
                "job": "fighter",
                "speaker": speaker.strip() or "Fighter",
                "text": text,
                "spoken": base.spoken_form(text),
                "file": str(path),
                "scene": slug,
                "cutscene_id": cid,
                "index": n_next,
                "existing_key": existing,
            })
    return rows


def render(rows: list[dict], out: Path) -> list[dict]:
    base.ensure_whisper_runtime()
    wav_dir = out / "wav"
    raw_dir = out / "mp3"
    wav_dir.mkdir(parents=True, exist_ok=True)
    raw_dir.mkdir(parents=True, exist_ok=True)
    (out / "ogg").mkdir(parents=True, exist_ok=True)
    results = []
    for rec in rows:
        if rec.get("existing_key"):
            print(f"  skip existing {rec['existing_key']}: {rec['text']!r}", flush=True)
            continue
        key = base.variant_key("fighter", rec["index"])
        spoken = rec["spoken"]
        print(f"\n=== fighter {rec['cutscene_id']} [{rec['index']}] {rec['text']!r} ({len(spoken)} chars) ===", flush=True)
        mp3_path = raw_dir / f"{key}.mp3"
        if mp3_path.exists() and mp3_path.stat().st_size > 500:
            print(f"  reuse {mp3_path.name}", flush=True)
            mp3 = mp3_path.read_bytes()
        else:
            try:
                mp3 = synthesize_mp3(spoken)
            except Exception as e:
                raise SystemExit(f"synth failed for {key}: {e}") from e
            mp3_path.write_bytes(mp3)
            time.sleep(0.4)
        wav_path = wav_dir / f"{key}.wav"
        subprocess.check_call([
            "ffmpeg", "-y", "-loglevel", "error", "-i", str(mp3_path),
            "-ac", "1", str(wav_path),
        ])
        dur = base.wav_duration(wav_path)
        try:
            heard = base.whisper(wav_path)
        except Exception as e:
            raise SystemExit(f"whisper failed for {key}: {e}") from e
        sc = base.score_heard(spoken, heard)
        ok_len = base.duration_ok(spoken, dur)
        print(f"  {dur:.2f}s heard={heard!r} score={sc:.3f} len_ok={ok_len}", flush=True)
        if sc < 0.8:
            print(f"  WARNING: whisper score only {sc:.3f}", flush=True)
        ogg_final = out / "ogg" / f"{key}.ogg"
        base.encode_ogg(wav_path, ogg_final)
        lufs, peak = base.loudness(ogg_final)
        g = base.gain_db(lufs, peak)
        sha = hashlib.sha256(ogg_final.read_bytes()).hexdigest()[:16]
        row = {
            "job": "fighter",
            "index": rec["index"],
            "key": key,
            "speaker": rec["speaker"],
            "scene": rec["scene"],
            "cutscene_id": rec["cutscene_id"],
            "source_file": rec["file"],
            "line": rec["text"],
            "spoken": spoken,
            "seed": None,
            "duration": round(dur, 3),
            "whisper_heard": heard,
            "whisper_score": round(sc, 3),
            "lufs": lufs,
            "peak": peak,
            "gain_db": g,
            "source_sha": sha,
            "ogg": str(ogg_final),
            "voice": f"{VOICE_NAME} ({VOICE_ID})",
            "voice_gender": "male",
            "model": f"eleven_multilingual_v2 · stability {STABILITY} style {STYLE} similarity {SIMILARITY} speaker_boost",
            "chars": len(spoken),
        }
        results.append(row)
        print(f"  PICK {dur:.2f}s LUFS={lufs} peak={peak} gain={g} sha={sha}", flush=True)
    return results


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("files", nargs="+", type=Path)
    p.add_argument("--list", action="store_true")
    p.add_argument("--apply-only", action="store_true")
    p.add_argument("--out", type=Path, default=None, help="default: the repo's tmp/dialogue-voice-fighter-out")
    p.add_argument("--repo", type=Path, default=REPO)
    p.add_argument("--cap", type=int, default=56, help="Refuse to call ElevenLabs for more than this many new clips")
    p.add_argument("--synth-only", action="store_true",
                   help="Download mp3s only; skip Whisper, loudness, and apply")
    args = p.parse_args()
    args.out = args.out or base.default_out(args.repo, "dialogue-voice-fighter-out")
    return args


def main() -> int:
    args = parse_args()
    repo = args.repo.resolve()
    files = []
    for raw in args.files:
        path = raw if raw.is_absolute() else (Path.cwd() / raw)
        if not path.exists():
            raise SystemExit(f"missing dialogue file: {raw}")
        files.append(path.resolve())
    rows = extract_fighter(files, repo)
    new_rows = [r for r in rows if not r.get("existing_key")]
    chars = sum(len(r["spoken"]) for r in new_rows)
    est = chars * LIST_USD_PER_1K / 1000.0
    print(
        f"extract: {len(rows)} unique Fighter lines, {len(new_rows)} new, "
        f"{chars} characters, list-price estimate ${est:.4f} at ${LIST_USD_PER_1K:.2f}/1k ({MODEL_ID})",
        flush=True,
    )
    if args.list:
        for rec in rows:
            flag = f" EXISTING {rec['existing_key']}" if rec.get("existing_key") else ""
            print(f"  fighter {rec['cutscene_id']:36} [{rec['index'] or '-'}] {len(rec['spoken']):3d}c {rec['text']}{flag}")
        return 0
    if args.apply_only:
        results = json.loads((args.out / "results.json").read_text())
        base.apply_to_repo(results, repo)
        return 0
    if len(new_rows) > args.cap:
        raise SystemExit(f"{len(new_rows)} new clips exceeds --cap {args.cap}")
    if not new_rows:
        print("nothing new to render", flush=True)
        return 0
    # Subscription snapshot before spend (no secrets)
    try:
        sub = subscription_summary()
        print("subscription before:", json.dumps(sub, default=str), flush=True)
        (args.out).mkdir(parents=True, exist_ok=True)
        (args.out / "subscription_before.json").write_text(json.dumps(sub, indent=2, default=str) + "\n")
    except Exception as e:
        print(f"WARNING: could not read subscription ({type(e).__name__})", flush=True)
        sub = {}
    if args.synth_only:
        # Paid API only; Whisper/level later when the GPU is free.
        raw_dir = args.out / "mp3"
        raw_dir.mkdir(parents=True, exist_ok=True)
        done = 0
        for rec in new_rows:
            key = __import__("render_dialogue_voice").variant_key("fighter", rec["index"])
            mp3_path = raw_dir / f"{key}.mp3"
            if mp3_path.exists() and mp3_path.stat().st_size > 500:
                print(f"  reuse {mp3_path.name}", flush=True)
                continue
            print(f"  synth {key} [{rec['cutscene_id']}] {rec['spoken']!r} ({len(rec['spoken'])}c)", flush=True)
            mp3 = synthesize_mp3(rec["spoken"])
            mp3_path.write_bytes(mp3)
            done += 1
            time.sleep(0.4)
        print(f"SYNTH-ONLY wrote/reused {len(new_rows)} mp3s ({done} new) -> {raw_dir}", flush=True)
        try:
            after = subscription_summary()
            cost = {
                "clips_requested": len(new_rows),
                "characters": chars,
                "model": MODEL_ID,
                "list_usd_per_1k": LIST_USD_PER_1K,
                "list_usd_estimate": round(est, 4),
                "subscription_before": sub,
                "subscription_after": after,
                "synth_only": True,
            }
            before_c = sub.get("character_count")
            after_c = after.get("character_count")
            if isinstance(before_c, int) and isinstance(after_c, int):
                cost["characters_billed"] = after_c - before_c
                cost["list_usd_billed"] = round((after_c - before_c) * LIST_USD_PER_1K / 1000.0, 4)
            (args.out / "cost.json").write_text(json.dumps(cost, indent=2, default=str) + "\n")
            print("subscription after:", json.dumps(after, default=str), flush=True)
        except Exception as e:
            print(f"WARNING: could not re-read subscription ({type(e).__name__})", flush=True)
        return 0
    results = render(new_rows, args.out)
    skipped = []
    base.write_report(results, skipped, args.out)
    cost = {
        "clips": len(results),
        "characters": chars,
        "model": MODEL_ID,
        "voice": f"{VOICE_NAME} ({VOICE_ID})",
        "list_usd_per_1k": LIST_USD_PER_1K,
        "list_usd_estimate": round(est, 4),
        "subscription_before": sub,
    }
    try:
        after = subscription_summary()
        cost["subscription_after"] = after
        before_c = sub.get("character_count")
        after_c = after.get("character_count")
        if isinstance(before_c, int) and isinstance(after_c, int):
            cost["characters_billed"] = after_c - before_c
            cost["list_usd_billed"] = round((after_c - before_c) * LIST_USD_PER_1K / 1000.0, 4)
        print("subscription after:", json.dumps(after, default=str), flush=True)
    except Exception as e:
        print(f"WARNING: could not re-read subscription ({type(e).__name__})", flush=True)
    (args.out / "cost.json").write_text(json.dumps(cost, indent=2, default=str) + "\n")
    print(f"\nDONE {len(results)} Fighter clips -> {args.out}", flush=True)
    print(f"COST {chars} characters, list estimate ${est:.4f}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
