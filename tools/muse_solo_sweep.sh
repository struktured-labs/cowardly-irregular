#!/usr/bin/env bash
# Every song with solos, in a real fight that plays it, with a Muse booked: did each solo step forward on time? One line per song, exit 1 if any did not.
# usage: tools/muse_solo_sweep.sh [stem...]   (default: every solos row in assets/audio/music_rhythm.json). Needs /tmp >= 1 GiB (Xvfb, via muse_solo_listen.sh).
set -uo pipefail
cd "$(dirname "$0")/.."
# The foes whose fight plays each song, by the code path that picks it (BattleScene: declared music_track, Masterite key, boss_type, battle_<id>).
declare -A FOES=(
	[battle_slime]="slime slime slime" [battle_ghost]="ghost ghost" [battle_imp]="imp imp" [battle_elemental]="elemental elemental"
	[battle_snake]="viper viper" [boss_dragon_shadow]="shadow_dragon" [boss_meta_knight]="meta_knight" [boss_mordaine]="chancellor_mordaine"
	[boss_mushroom]="elder_mushroom" [boss_rat_king]="cave_rat_king" [boss_arbiter_medieval]="masterite_arbiter_medieval"
	[boss_warden_medieval]="masterite_warden_medieval"
)
mapfile -t ROWS < <(python3 -c "import json;d=json.load(open('assets/audio/music_rhythm.json'));t=d.get('tracks',d);print('\n'.join(sorted(k for k,v in t.items() if isinstance(v,dict) and v.get('solos'))))")
STEMS=("$@"); [ ${#STEMS[@]} -eq 0 ] && STEMS=("${ROWS[@]}")
[ ${#STEMS[@]} -gt 0 ] || { echo "SWEEP: no solos rows read"; exit 2; }
mkdir -p tmp/muse_solo_sweep
bad=0
for stem in "${STEMS[@]}"; do
	foes="${FOES[$stem]:-}"
	if [ -z "$foes" ]; then echo "NO FOES  $stem: add the fight that plays it to FOES"; bad=1; continue; fi
	rm -f tmp/muse_solo/fight.wav  # a failed listen must not leave the last song's tape to be judged
	# shellcheck disable=SC2086
	tools/muse_solo_listen.sh "$stem" $foes >"tmp/muse_solo_sweep/$stem.wrapper.log" 2>&1
	lec=$?
	cp -f tmp/muse_solo_listen.log "tmp/muse_solo_sweep/$stem.listen.log" 2>/dev/null  # the wrapper keeps godot's own output there, LANDS included
	lands=$(command grep -a "\[LISTEN\] \(LANDS\|FAIL\)" "tmp/muse_solo_sweep/$stem.listen.log" | head -1)
	cp -f tmp/muse_solo/fight.wav "tmp/muse_solo_sweep/$stem.wav" 2>/dev/null
	python3 tools/check_muse_solo.py "tmp/muse_solo_sweep/$stem.wav" "$stem" >"tmp/muse_solo_sweep/$stem.check.txt" 2>&1
	cec=$?
	verdict=$(command grep -a "^VERDICT" "tmp/muse_solo_sweep/$stem.check.txt" | head -1)
	# The game's own view, blind to pitch: when check= fails and lift= passes, the tape is off (a sped-up song), not the solo.
	python3 tools/check_muse_lift_log.py "tmp/muse_solo_sweep/$stem.listen.log" "$stem" >"tmp/muse_solo_sweep/$stem.lift.txt" 2>&1
	fec=$?
	if [ $lec -eq 0 ] && [ $cec -eq 0 ] && [ $fec -eq 0 ]; then st="ok"; else st="FAIL"; bad=1; fi
	printf '%-5s %-24s listen=%s check=%s lift=%s  %s  %s\n' "$st" "$stem" "$lec" "$cec" "$fec" "${lands:-no LANDS line}" "${verdict:-no VERDICT}"
done
exit $bad
