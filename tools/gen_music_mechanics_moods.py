#!/usr/bin/env python3
"""Derive the per-track battle mood table for music-driven mechanics (#502).

Reads data/music_manifest.json (each track's Suno prompt/style/title) and writes the
"moods" section of assets/audio/battle_moods.json, keyed by the audio FILE STEM because
SoundManager.playing_track_stem() is what the game can see actually playing.

- intensity: -1.0 (mellow) .. +1.0 (intense), from mood keywords in prompt/style/title.
- instrument: the most-mentioned lead instrument family (drives which Muse cameos).

Rows with "manual": true are kept as-is, so hand tuning survives a re-run.
Balance numbers and muses live in data/music_mechanics.json and are never touched by this tool.
The table lives outside data/ on purpose: data/*.json is the bed-consumer corpus, and a mood row is not a consumer.

Usage: python3 tools/gen_music_mechanics_moods.py [--check]
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "music_manifest.json"
TABLE = ROOT / "assets" / "audio" / "battle_moods.json"

INTENSE = ["intense", "urgent", "driving", "aggressive", "frantic", "heavy", "metal", "rock",
           "pounding", "fierce", "menacing", "epic", "energetic", "chaotic", "furious", "relentless",
           "explosive", "thrash", "punk", "fast", "high-energy", "high energy", "powerful", "dramatic",
           "tense", "dark", "ominous", "savage"]
MELLOW = ["calm", "gentle", "peaceful", "soft", "mellow", "relaxed", "quiet", "lullaby", "ambient",
          "serene", "tranquil", "slow", "lazy", "chill", "wistful", "melancholy", "laid-back",
          "laid back", "dreamy", "cozy", "whimsical", "playful", "goofy", "silly", "bouncy", "lounge",
          "smooth", "jazzy", "lo-fi", "lofi", "sleepy", "funny", "comedic", "quirky", "cute"]

INSTRUMENTS = {
    "brass": ["brass", "trumpet", "horn", "fanfare", "trombone", "tuba"],
    "guitar": ["guitar", "shred", "riff"],
    "synth": ["synth", "chiptune", "8-bit", "8 bit", "electronic", "glitch", "arpeggi", "digital", "fm "],
    "drums": ["drum", "percussion", "taiko", "snare", "timpani", "beat"],
    "strings": ["string", "violin", "orchestra", "cello", "pizzicato"],
    "piano": ["piano", "harpsichord", "organ"],
    "choir": ["choir", "chant", "vocal", "choral"],
    "winds": ["flute", "woodwind", "oboe", "clarinet", "bassoon", "ocarina", "pipe"],
    "bass": ["bass", "contrabass", "low drone", "drone"],
    "bells": ["bell", "celesta", "music box", "glockenspiel", "harp", "chime", "marimba", "xylophone"],
}
## Tie-break order when two families are mentioned equally often.
INSTRUMENT_ORDER = ["brass", "guitar", "synth", "strings", "piano", "choir", "winds", "bells", "bass", "drums"]


def _count(text: str, words) -> int:
    return sum(len(re.findall(r"(?<![a-z])" + re.escape(w), text)) for w in words)


def classify(entry: dict) -> dict:
    text = " ".join(str(entry.get(k, "")) for k in ("title", "prompt", "style")).lower()
    pos, neg = _count(text, INTENSE), _count(text, MELLOW)
    total = pos + neg
    intensity = 0.0 if total == 0 else (pos - neg) / float(total)
    intensity = round(max(-1.0, min(1.0, intensity)), 2)
    best, best_n = "strings", 0
    for fam in INSTRUMENT_ORDER:
        n = _count(text, INSTRUMENTS[fam])
        if n > best_n:
            best, best_n = fam, n
    return {"intensity": intensity, "instrument": best}


def is_battle_track(track_id: str) -> bool:
    return track_id.startswith(("battle_", "boss_", "danger"))


def build(manifest: dict, table: dict) -> dict:
    old = table.get("moods", {})
    out = {}
    for track_id, entry in sorted(manifest.get("tracks", {}).items()):
        if not isinstance(entry, dict) or not is_battle_track(track_id) or entry.get("stinger"):
            continue
        stem = Path(str(entry.get("file", ""))).stem
        if not stem:
            continue
        if isinstance(old.get(stem), dict) and old[stem].get("manual"):
            out[stem] = old[stem]
            continue
        row = classify(entry)
        row["id"] = track_id
        out[stem] = row
    table["moods"] = out
    return table


def main() -> int:
    manifest = json.loads(MANIFEST.read_text())
    table = json.loads(TABLE.read_text())
    new = build(manifest, json.loads(json.dumps(table)))
    text = json.dumps(new, indent="\t", ensure_ascii=False) + "\n"
    if "--check" in sys.argv:
        if text != TABLE.read_text():
            print("assets/audio/battle_moods.json is stale; run tools/gen_music_mechanics_moods.py")
            return 1
        return 0
    TABLE.write_text(text)
    print("wrote %d battle tracks" % len(new["moods"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
