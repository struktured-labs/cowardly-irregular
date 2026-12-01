#!/usr/bin/env bash
# Sandboxed runner for tools/party_ap_pulse_shots.gd — see tools/shot_sandbox.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
shot_sandbox_run tools/party_ap_pulse_shots.gd "$@"
