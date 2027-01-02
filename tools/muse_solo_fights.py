#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
USAGE = """For each song with solos, the foes of a fight that plays it, by the rules BattleScene picks a song with.

usage: python3 tools/muse_solo_fights.py [stem...]     one line per song: <stem> <foe> [foe...]  (or <stem> with nothing: no fight found)
A boss or miniboss plays its monsters.json music_track, else its Masterite key (boss_<role>_<world>), else a theme BattleScene names for its id.
A normal fight plays its dominant foe's music_track, else battle_<id>. It is a first guess the listen then proves: muse_solo_listen
refuses a fight that plays another song. Exit 0 when every song has a fight, 1 when not, 2 when unreadable."""
import json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
PACK = 2  # a normal fight's foes, so the fight outlasts a song


def is_boss(m):
    return isinstance(m, dict) and bool(m.get("boss") or m.get("miniboss"))


def tables():
    mons = json.loads((ROOT / "data/monsters.json").read_text())
    mons = mons.get("monsters", mons)
    rhythm = json.loads((ROOT / "assets/audio/music_rhythm.json").read_text())
    rhythm = rhythm.get("tracks", rhythm)
    scene = (ROOT / "src/battle/BattleScene.gd").read_text()
    named = dict((stem, mid) for mid, stem in re.findall(r'boss_type == "(\w+)":\s*\n(?:\s*#.*\n)*\s*_base_music_track = "(\w+)"', scene))
    return mons, rhythm, named


def fight_for(stem, mons, named):
    if stem in named and named[stem] in mons:
        return [named[stem]]
    for mid, m in sorted(mons.items()):
        if is_boss(m) and m.get("music_track") == stem:
            return [mid]
    if stem.startswith("boss_") and ("masterite_" + stem[5:]) in mons:
        return ["masterite_" + stem[5:]]
    if stem.startswith("battle_"):
        own = stem[7:]
        if own in mons and not is_boss(mons[own]) and mons[own].get("music_track", stem) == stem:
            return [own] * PACK
        for mid, m in sorted(mons.items()):
            if isinstance(m, dict) and not is_boss(m) and m.get("music_track") == stem:
                return [mid] * PACK
    return []


def main():
    if sys.argv[1:2] in (["-h"], ["--help"]):
        print(USAGE)
        sys.exit(0)
    try:
        mons, rhythm, named = tables()
    except (OSError, ValueError):
        sys.exit(2)
    stems = sys.argv[1:] or sorted(k for k, v in rhythm.items() if isinstance(v, dict) and v.get("solos"))
    bad = 0
    for s in stems:
        foes = fight_for(s, mons, named)
        bad += not foes
        print(" ".join([s] + foes))
    sys.exit(1 if bad or not stems else 0)


if __name__ == "__main__":
    main()
