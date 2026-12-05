#!/usr/bin/env bash
# Royal Flush (t337u) recorded in a REAL battle -> tmp/royal_flush_shots/f*.png + royal_flush.gif/.mp4. Headless X (xvfb-run), Dummy audio, sandboxed user://.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(dirname "$0")/.."
xvfb_guard "[flush]" || exit 3
SPEED="${1:-0.5}"
D=tmp/royal_flush_shots; rm -rf "$D"; mkdir -p "$D"
_XDG="$PWD/tmp/flushshot_xdg"; rm -rf "$_XDG"; mkdir -p "$_XDG"
JAIL=()
if command -v bwrap >/dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then JAIL=(bwrap --dev-bind / / --tmpfs /dev/input); fi
XDG_DATA_HOME="$_XDG" nice -n 10 timeout 300 "${JAIL[@]}" xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy \
  --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 --write-movie "$D/f.png" \
  -s tools/royal_flush_shots.gd -- "--speed=$SPEED" > "$D/run.log" 2>&1 || echo "exit $?"
grep -a '^\[FLUSHSHOT\]' "$D/run.log" || true
ffmpeg -v error -y -framerate 30 -i "$D/f%08d.png" -c:v libx264 -pix_fmt yuv420p -crf 20 "$D/royal_flush.mp4"
ffmpeg -v error -y -framerate 30 -i "$D/f%08d.png" -vf "fps=15,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse" "$D/royal_flush.gif"
ls "$D" | grep -c '^f' ; ls -la "$D"/royal_flush.*
