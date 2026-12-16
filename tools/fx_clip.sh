#!/usr/bin/env bash
# Render FX sequences (data/vfx_sequences.json) to clips in tmp/fx/: <seq>.mp4 + <seq>.gif.
# Usage: tools/fx_clip.sh [seq ...] [--speed=0.375]   (default: every sequence, at the 1.5x default)
# Needs xvfb-run + a GL driver + ffmpeg. Deterministic: --write-movie at a fixed fps, seeded RNG.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(dirname "$0")/.."
command -v xvfb-run >/dev/null || { echo "[fx] xvfb-run missing"; exit 3; }
xvfb_guard "[fx]" || exit 3
command -v ffmpeg >/dev/null || { echo "[fx] ffmpeg missing"; exit 3; }
SPEED=0.375
EXTRA=()
TAG=""
SEQS=()
for a in "$@"; do
  case "$a" in
    --speed=*) SPEED="${a#--speed=}" ;;
    --power=*|--tier=*) EXTRA+=("$a"); TAG="$TAG${a#--}" ;;
    --seq-file=*) EXTRA+=("$a"); SEQS+=("$(basename "${a#--seq-file=}" .json)") ;;  # a prototype's own file
    --take=*) TAG="${TAG}take${a#--take=}" ;;
    *) SEQS+=("$a") ;;
  esac
done
if [ "${#SEQS[@]}" -eq 0 ]; then
  mapfile -t SEQS < <(python3 -c "import json;print('\n'.join(json.load(open('data/vfx_sequences.json'))['sequences']))")
fi
# Sandboxed user:// (this runs the project, so it would otherwise resolve to his live profile) and
# his pads hidden: nothing here reads input, and a stray press must not reach the run.
_XDG="$PWD/tmp/fx_xdg"; mkdir -p "$_XDG" tmp/fx
JAIL=()
if command -v bwrap >/dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then
  JAIL=(bwrap --dev-bind / / --tmpfs /dev/input)
fi
FPS=30
_FAILED=0
for S in "${SEQS[@]}"; do
  N_="$S${TAG:+_$TAG}"; N_="${N_//=/}"
  D="tmp/fx/$N_"; rm -rf "$D"; mkdir -p "$D"
  LOG="tmp/fx/$N_.log"
  EC=0
  XDG_DATA_HOME="$_XDG" timeout 300 "${JAIL[@]}" xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy \
    --rendering-driver opengl3 --resolution 1280x720 --fixed-fps "$FPS" --write-movie "$D/f.png" \
    -s tools/fx_clip.gd -- "--seq=$S" "--speed=$SPEED" "${EXTRA[@]}" > "$LOG" 2>&1 || EC=$?
  command grep -a -E '^\[FXCLIP\]|ERROR' "$LOG" || true
  N=$(find "$D" -name 'f*.png' | wc -l)
  if [ "$EC" -ne 0 ] || [ "$N" -lt 10 ]; then
    echo "[fx] $N_ FAILED (exit $EC, $N frames) — $LOG" >&2; _FAILED=1; continue
  fi
  # A clip whose frames are all one image depicts nothing; refuse it rather than ship it.
  UNIQ=$(find "$D" -name 'f*.png' -print0 | xargs -0 md5sum | awk '{print $1}' | sort -u | wc -l)
  if [ "$UNIQ" -lt 5 ]; then
    echo "[fx] $N_ BLOCKED: $N frames but only $UNIQ distinct" >&2; _FAILED=1; continue
  fi
  # Frame 0 precedes the stage (measured: grey, then the backdrop from frame 1).
  ffmpeg -loglevel error -y -framerate "$FPS" -start_number 1 -i "$D/f%08d.png" -c:v libx264 -pix_fmt yuv420p -crf 18 "tmp/fx/$N_.mp4"
  ffmpeg -loglevel error -y -framerate "$FPS" -start_number 1 -i "$D/f%08d.png" \
    -vf "fps=$FPS,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=192[p];[b][p]paletteuse=dither=sierra2_4a" "tmp/fx/$N_.gif"
  echo "[fx] $N_: $N frames ($UNIQ distinct) -> tmp/fx/$N_.mp4 tmp/fx/$N_.gif"
done
exit "$_FAILED"
