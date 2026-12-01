#!/usr/bin/env bash
# Sandboxed runner for tools/battle_menu_folder_shots.gd — see tools/shot_sandbox.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
shot_sandbox_run tools/battle_menu_folder_shots.gd "$@"
