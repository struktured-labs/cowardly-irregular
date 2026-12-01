#!/usr/bin/env bash
# Sandboxed runner for tools/first_dungeon_loot_shots.gd — see tools/shot_sandbox.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
shot_sandbox_run tools/first_dungeon_loot_shots.gd "$@"
