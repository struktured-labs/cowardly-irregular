#!/usr/bin/env bash
# A library field guide open on screen -> tmp/library_book/. Sandboxed through tools/shot_sandbox.sh (private Xvfb).
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
shot_sandbox_run tools/library_book_shots.gd "$@"
