#!/usr/bin/env bash
# Each hero's plain attack, FX: Class Attack Style OFF then ON, in a REAL battle -> tmp/attack_fx/<job>_{before,after}.mp4
# + <job>_compare.mp4 (side by side) + <job>_{before,after}.gif. Sandboxed user://, pads hidden, Xvfb only.
# Usage: tools/attack_fx_shots.sh [--jobs=fighter,cleric,rogue,mage,bard] [--assign] [--enemy=goblin] [--speed=0.375] [--tag=a]
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(dirname "$0")/.."
command -v xvfb-run >/dev/null || { echo "[atkfx] xvfb-run missing"; exit 3; }
xvfb_guard "[atkfx]" || exit 3
command -v ffmpeg >/dev/null || { echo "[atkfx] ffmpeg missing"; exit 3; }
ARGS=(); TAG="a"
for a in "$@"; do case "$a" in --tag=*) TAG="${a#--tag=}" ;; *) ARGS+=("$a") ;; esac; done
_XDG="$PWD/tmp/atkfx_xdg_$TAG"; rm -rf "$_XDG"; mkdir -p "$_XDG" tmp/attack_fx
JAIL=()
if command -v bwrap >/dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then
  JAIL=(bwrap --dev-bind / / --tmpfs /dev/input)
fi
FPS=30
MARKS=()
for PASS in before after; do
  D="tmp/attack_fx/raw_${TAG}_$PASS"; rm -rf "$D"; mkdir -p "$D"
  LOG="tmp/attack_fx/run_${TAG}_$PASS.log"
  EC=0
  XDG_DATA_HOME="$_XDG" timeout 900 nice -n 19 "${JAIL[@]}" xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy \
    --rendering-driver opengl3 --resolution 1280x720 --fixed-fps "$FPS" --write-movie "$D/f.png" \
    -s tools/attack_fx_shots.gd -- "--pass=$PASS" "${ARGS[@]}" > "$LOG" 2>&1 || EC=$?
  command grep -a -E '^\[ATKFX\]' "$LOG" || true
  N=$(find "$D" -name 'f*.png' | wc -l)
  if [ "$EC" -ne 0 ] || [ "$N" -lt 60 ]; then echo "[atkfx] $PASS FAILED (exit $EC, $N frames) — $LOG" >&2; exit 1; fi
  mapfile -t -O "${#MARKS[@]}" MARKS < <(command grep -a -E '^\[ATKFX\] (before|after) ' "$LOG")
done
## One clip per class and pass: from its swing's frame for 2.2 s of movie time.
for line in "${MARKS[@]}"; do
  read -r _ pass job fr <<<"$line"; fr="${fr#frame=}"
  ffmpeg -loglevel error -y -framerate "$FPS" -start_number "$((fr > 3 ? fr - 3 : 1))" -i "tmp/attack_fx/raw_${TAG}_$pass/f%08d.png" -frames:v 66 \
    -vf "crop=1280:560:0:40" -c:v libx264 -pix_fmt yuv420p -crf 18 "tmp/attack_fx/${job}_${pass}.mp4"
  ffmpeg -loglevel error -y -i "tmp/attack_fx/${job}_${pass}.mp4" -vf "fps=15,scale=640:-1:flags=neighbor,split[a][b];[a]palettegen[p];[b][p]paletteuse" "tmp/attack_fx/${job}_${pass}.gif"
done
for job in $(printf '%s\n' "${MARKS[@]}" | awk '{print $3}' | sort -u); do
  if [ -f "tmp/attack_fx/${job}_before.mp4" ] && [ -f "tmp/attack_fx/${job}_after.mp4" ]; then
    ffmpeg -loglevel error -y -i "tmp/attack_fx/${job}_before.mp4" -i "tmp/attack_fx/${job}_after.mp4" \
      -filter_complex "[0]drawtext=text='BEFORE':x=20:y=20:fontsize=36:fontcolor=white:box=1:boxcolor=black@0.6[a];[1]drawtext=text='AFTER (class style)':x=20:y=20:fontsize=36:fontcolor=white:box=1:boxcolor=black@0.6[b];[a][b]vstack" \
      -c:v libx264 -pix_fmt yuv420p -crf 20 "tmp/attack_fx/${job}_compare.mp4" || \
    ffmpeg -loglevel error -y -i "tmp/attack_fx/${job}_before.mp4" -i "tmp/attack_fx/${job}_after.mp4" -filter_complex "vstack" -c:v libx264 -pix_fmt yuv420p -crf 20 "tmp/attack_fx/${job}_compare.mp4"
    echo "[atkfx] $job -> tmp/attack_fx/${job}_compare.mp4"
  fi
done
rm -rf "tmp/attack_fx/raw_${TAG}_before" "tmp/attack_fx/raw_${TAG}_after"
exit 0
