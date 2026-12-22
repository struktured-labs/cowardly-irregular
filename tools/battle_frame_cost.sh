#!/usr/bin/env bash
# What one battle frame costs: canvas draw calls, screens of fill by item, and script time by _process. Prints "[COST]" lines.
# Sandboxed through tools/shot_sandbox.sh (private Xvfb, redirected profile).
#   tools/battle_frame_cost.sh [--grind | --field | --starts] [--ids=a,b,c]
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
_ec=0
shot_sandbox_run tools/battle_frame_cost.gd "$@" || _ec=$?
command grep -a '^\[COST\]' tmp/battle_frame_cost.log || { echo "[cost] no figures; see tmp/battle_frame_cost.log" >&2; exit 1; }
exit "$_ec"
