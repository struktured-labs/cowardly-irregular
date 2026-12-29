"""Compare live formations at paired seeds in an authorized test slot.

Run inside devjob and tools/box_hold.sh, after headless import. Example:
    python3 tools/formation_replay.py --trials 20 --weather clear
Each sample starts a new process, including its replay. This isolates inventory,
XP, singleton state and user files. No change to in-game weather or learning.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FORMATIONS = {0: "V", 3: "Diamond", 4: "Spread"}


def fight(seed, formation, args):
    command = ["godot", "--headless", "--audio-driver", "Dummy", "-s",
               "res://tools/formation_trial.gd", "--", str(seed), str(formation),
               args.weather, args.monster, str(args.level)]
    with tempfile.TemporaryDirectory(prefix="formation-") as home:
        env = dict(os.environ, XDG_DATA_HOME=home, FORMATION_TRIAL_HOME=home)
        result = subprocess.run(command, cwd=ROOT, env=env, timeout=60,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    rows = [line.removeprefix("[FORMATION] ") for line in result.stdout.splitlines()
            if line.startswith("[FORMATION] ")]
    if result.returncode or len(rows) != 1 or "SCRIPT ERROR:" in result.stdout:
        raise RuntimeError(f"Failed {command}:\n{result.stdout[-3000:]}")
    return json.loads(rows[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--trials", type=int, default=1)
    parser.add_argument("--seed", type=int, default=500)
    parser.add_argument("--monster", default="ice_dragon")
    parser.add_argument("--level", type=int, default=19)
    parser.add_argument("--weather", choices=["clear", "rain", "storm"], default="clear")
    args = parser.parse_args()
    if min(args.trials, args.level) < 1:
        parser.error("level and trials must be positive")
    print(vars(args), flush=True)
    wins = dict.fromkeys(FORMATIONS, 0)
    for seed in range(args.seed, args.seed + args.trials):
        for formation, name in FORMATIONS.items():
            first = fight(seed, formation, args)
            again = fight(seed, formation, args)
            if first != again:
                raise RuntimeError(f"Replay mismatch {seed} {name}: {first} vs {again}")
            print(seed, name, first, flush=True)
            wins[formation] += int(first["won"])
    for formation, name in FORMATIONS.items():
        print(f"{name} won {wins[formation]}/{args.trials}")


if __name__ == "__main__":
    main()
