#!/usr/bin/env bash
# check_android_audio.sh APK MUSIC_KBPS — prove an APK carries BOTH audio tiers the stage was built with.
# Run it in the tree that ran `tools/make_web_stage.sh --stage-only MUSIC_KBPS VOICE_KBPS VOICE_AR`.
# Music and voice are two runs of check_web_audio_tier.py. Both always run, so one report names every fault.
# The voice bands are read from deploy_web.sh, where they were measured, and the voice tier from the
# marker the stage wrote. An APK built from the unstaged project (96k masters) fails both.
# Arms: check_web_audio_tier_selftest.py. Exit 0 both tiers are in the APK · 5 a tier is not · 2 cannot check.
set -euo pipefail
die() { echo "[android-audio] BLOCKED: $*" >&2; exit 2; }
[ $# -eq 2 ] || die "usage: tools/check_android_audio.sh APK MUSIC_KBPS"
[ -f "$1" ] || die "no APK at $1"
APK="$(realpath "$1")"; KBPS="$2"
cd "$(cd "$(dirname "$0")/.." && pwd)"
STAGE=tmp/web_stage
MUSIC="tmp/web_audio/music_${KBPS}k"
[ -d "$STAGE" ] || die "no $STAGE here; run make_web_stage.sh --stage-only first"
[ -d "$MUSIC" ] || die "no $MUSIC here; was the stage built at ${KBPS}k?"
VOICE="$(cat tmp/web_stage.voice_tier 2>/dev/null || true)"
[ -n "$VOICE" ] && [ -d "$VOICE" ] || die "the stage recorded no voice tier (tmp/web_stage.voice_tier)"
band() { sed -n "s/^$1=\"\([0-9.,]*\)\"\$/\1/p" tools/deploy_web.sh; }
RATIO="$(band VOICE_RATIO_BAND)"; MEDIAN="$(band VOICE_MEDIAN_BAND)"
[ -n "$RATIO" ] && [ -n "$MEDIAN" ] || die "deploy_web.sh no longer states VOICE_RATIO_BAND / VOICE_MEDIAN_BAND"
WANT="$(find assets/audio/music -name '*.ogg' | wc -l)"
bad=0
run() {
    local label="$1" ec=0; shift
    echo "[android-audio] $label"
    python3 tools/check_web_audio_tier.py "$APK" "$@" --stage="$STAGE" || ec=$?
    case $ec in 0) ;; 5) bad=5 ;; *) die "the $label check could not run (exit $ec)" ;; esac
}
run "music @ ${KBPS}k" "$MUSIC" --expect-tracks="$WANT"
run "voice, $VOICE" "$VOICE" --subdir=assets/audio/sfx --ratio-band="$RATIO" --median-band="$MEDIAN"
[ $bad -eq 0 ] || { echo "[android-audio] FAIL: the APK does not carry the staged audio (see above)" >&2; exit 5; }
echo "[android-audio] ok: music ${KBPS}k and voice are both the staged tiers"
