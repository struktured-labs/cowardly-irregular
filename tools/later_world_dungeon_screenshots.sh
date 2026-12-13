#!/usr/bin/env bash
# Render every floor of the five W2-W6 dungeons into tmp/screens/. Needs xvfb-run + a GL driver.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(dirname "$0")/.."
command -v xvfb-run >/dev/null || { echo "xvfb-run missing — launch the game instead and take a cap (F12)"; exit 3; }
xvfb_guard "[xvfb]" || exit 3
mkdir -p tmp/screens
# ⛔ SANDBOXED user://. These scripts run the GAME, not a headless export, so godot resolves
# user:// by APPLICATION NAME and lands in ~/.local/share/godot/app_userdata/Cowardly Irregular
# -- struktured's LIVE save directory -- no matter which worktree you run from. Measured
# 2026-09-12: one sandboxed run created app_userdata/Cowardly Irregular/{logs,shader_cache},
# so unsandboxed it writes there. The fleet rule after the 2026-08-22 incident is that every
# godot invocation sets XDG_DATA_HOME inside its own worktree.
#
# Unlike the deploy chain's --export-release (deploy_web.sh:127), relocating the data root is
# SAFE here: these run the project and need no export_templates, which is the only thing that
# breaks when XDG_DATA_HOME moves.
_RENDER_FAILED=0
_SHOT_XDG="$PWD/tmp/shot_xdg"; mkdir -p "$_SHOT_XDG"
# A screenshot run reads a live pad like any game; hide host pads as run_tests.sh does (.746 smoke).
SHOT_JAIL=(); if command -v bwrap > /dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then SHOT_JAIL=(bwrap --dev-bind / / --tmpfs /dev/input); fi

render() {
  local script="$1" floor="$2" x="$3" y="$4"
  # ⛔ THE EXIT CODE USED TO BE DISCARDED TWICE HERE: `$?` after a pipeline is the LAST
  # stage's status (grep succeeds whenever it matches), and `|| true` swallowed what was
  # left. So godot could fail to load the scene, render an empty node, and this returned 0.
  # Log first, read the log second, decide on the captured code.
  local log="tmp/screens/$(basename "$script" .gd)_${floor}.log"
  local ec=0
  XDG_DATA_HOME="$_SHOT_XDG" timeout 600 "${SHOT_JAIL[@]}" xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --resolution 1280x720 \
    -s tools/later_world_dungeon_screenshot.gd -- "--script=$script" "--floor=$floor" "--x=$x" "--y=$y" \
    > "$log" 2>&1 || ec=$?
  command grep -a -E "SCREEN|ERROR|shot-guard" "$log" || true
  if [ "$ec" -ne 0 ]; then
    echo "[shot] BLOCKED: $script floor $floor exited $ec — see $log" >&2
    _RENDER_FAILED=1
  fi
}

render res://src/maps/dungeons/SuburbanUnderground.gd 1 10 7
render res://src/maps/dungeons/SuburbanUnderground.gd 2 10 7
render res://src/maps/dungeons/SuburbanUnderground.gd 3 9 8
render res://src/maps/dungeons/SuburbanUnderground.gd 4 10 7

render res://src/maps/dungeons/SteampunkMechanism.gd 1 10 7
render res://src/maps/dungeons/SteampunkMechanism.gd 2 9 7
render res://src/maps/dungeons/SteampunkMechanism.gd 3 10 7
render res://src/maps/dungeons/SteampunkMechanism.gd 4 10 7

render res://src/maps/dungeons/AssemblyCore.gd 1 10 7
render res://src/maps/dungeons/AssemblyCore.gd 2 9 8
render res://src/maps/dungeons/AssemblyCore.gd 3 10 7
render res://src/maps/dungeons/AssemblyCore.gd 4 10 7

render res://src/maps/dungeons/RootProcess.gd 1 10 7
render res://src/maps/dungeons/RootProcess.gd 2 10 7
render res://src/maps/dungeons/RootProcess.gd 3 9 8
render res://src/maps/dungeons/RootProcess.gd 4 10 7

render res://src/maps/dungeons/NullChamber.gd 1 10 7
render res://src/maps/dungeons/NullChamber.gd 2 9 8
render res://src/maps/dungeons/NullChamber.gd 3 10 7

ls -la tmp/screens/

if [ "$_RENDER_FAILED" -ne 0 ]; then
  echo "[shot] BLOCKED: at least one dungeon frame was refused or failed to render." >&2
  exit 4
fi
