#!/usr/bin/env bash
# Sandboxed runner for tools/autobattle_cards_shots.gd — see tools/shot_sandbox.sh for why this file exists.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
shot_sandbox_run tools/autobattle_cards_shots.gd "$@"
