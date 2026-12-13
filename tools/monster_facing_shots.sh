#!/usr/bin/env bash
# Every enemy as the battle renders it -> tmp/facing_shots/<id>.png, then tmp/facing_shots/contact_sheet.png.
# Sandboxed through tools/shot_sandbox.sh (private Xvfb, redirected profile); 3 enemies per real battle.
#   tools/monster_facing_shots.sh [id ...]      default: every monsters.json id + the sheets a face swap wears
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=tools/shot_sandbox.sh
. tools/shot_sandbox.sh
if [ "$#" -gt 0 ]; then IDS=("$@"); else
  mapfile -t IDS < <(python3 -c "
import json
m=json.load(open('data/monsters.json')); s=json.load(open('data/sprite_manifest.json'))['monster_sheets']
print('\n'.join(sorted(m)+sorted(k for k in s if k not in m)))")
fi
mkdir -p tmp/facing_shots
_FAILED=0
spawn=(); swap=()
for id in "${IDS[@]}"; do
  if python3 -c "import json,sys; sys.exit(0 if '$id' in json.load(open('data/monsters.json')) else 1)"; then spawn+=("$id"); else swap+=("$id"); fi
done
batch=()
run_batch() { [ "${#batch[@]}" -gt 0 ] || return 0
  local joined; joined=$(IFS=,; echo "${batch[*]}")
  shot_sandbox_run tools/monster_facing_shots.gd "--ids=$joined" || { echo "[facing] batch $joined FAILED" >&2; _FAILED=1; }
  command grep -a '^\[FACING\]' tmp/monster_facing_shots.log || true
  batch=()
}
for id in "${spawn[@]}"; do batch+=("$id"); [ "${#batch[@]}" -ge 3 ] && run_batch; done
run_batch
for id in "${swap[@]}"; do batch+=("$id"); [ "${#batch[@]}" -ge 4 ] && run_batch; done
run_batch
exit "$_FAILED"
