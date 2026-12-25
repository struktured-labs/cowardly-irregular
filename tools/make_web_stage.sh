#!/usr/bin/env bash
# make_web_stage.sh — build a staged project tree whose web export ships EVERY
# music track at a reduced bitrate, and export it.
#
# WHAT THIS SOLVES
#   The web build excluded 54 tracks — all of W4-W6's endings — to stay under
#   itch's HTML5 embed cap. struktured ruled (2026-07-30): ship them, compress to
#   fit. Measured outcome at 48 kbps:
#       before  156,329,808 B   98 tracks @96k
#       after   156,010,192 B  154 tracks @48k     MORE content, slightly SMALLER
#   154 tracks at 48k is less than 98 at 96k was, so the endings are free.
#
# WHY A STAGED COPY AND NOT A SWAP
#   The export must read compressed audio while assets/ keeps the 96k masters for
#   desktop. The fast way is to swap the files, export, and restore. This does
#   NOT do that, deliberately: a deploy killed mid-run is the NORMAL case here (a
#   gate crossing a harness timeout dies by SIGTERM — that is how the export-dir
#   restore was skipped and orphaned four snapshots in one hour), and a swap that
#   fails to restore leaves lo-fi audio where the irreplaceable masters belong.
#   A copy has no restore step to skip. Killed at any instant, assets/ is
#   byte-identical. It costs ~280 MB of disk and one slow first import.
#
#   Hardlinks were the obvious optimisation and are WRONG here: Godot rewrites
#   .import sidecars and the import cache in place, and through a hardlink that
#   corrupts the originals.
#
# Usage:  tools/make_web_stage.sh [bitrate]     deploy_web.sh always passes one
#
# ⛔ THE FALLBACK BELOW IS NOT THE SHIPPED BITRATE and this line used to say it was
# ("default 48 (struktured's ruling)"). It was his ruling in August; his 40k ruling
# shipped in .357 and this comment did not move. The shipped value lives in ONE place —
# deploy_web.sh's WEB_AUDIO_KBPS default — and that is what reaches this script as $1 on
# every publish. A reader who takes the fallback for the shipped value gets a number that
# is true about this function and false about every real invocation: one lane did exactly
# that tonight, and tools/make_web_audio.sh had been doing it in code since .357.
#         tools/make_web_stage.sh --clean       delete the stage, free the disk
#         tools/make_web_stage.sh --stage-only BITRATE [VOICE_KBPS [VOICE_AR]]
#             build the staged tree and STOP before the import and the Web export. For a build that
#             exports another preset from the same audio (the Android TV APK). The caller imports.
#             Accepted in any position: a flag that was ignored would run the export it meant to skip.
#         tools/make_web_stage.sh --selftest    both paths, in a fake project with a stub exporter
set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

STAGE="tmp/web_stage"
[ "${1:-}" = "--clean" ] && { rm -rf "$STAGE" tmp/web_stage.id; echo "[stage] removed $STAGE (+ its reuse marker)"; exit 0; }

if [ "${1:-}" = "--selftest" ]; then
    # A COPY of this script runs in a fake project: the tier builders and the exporter are stubs,
    # the copy, the audio swap, the preset edit and the masters check are the shipped code.
    T="$(mktemp -d "$PWD/tmp/stage_selftest.XXXXXX")"; trap 'rm -rf "$T"' EXIT
    fails=0
    ok() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (got '$2', want '$3')"; fails=$((fails+1)); fi; }
    mk() {
        mkdir -p "$1/tools" "$1/tmp" "$1/data" "$1/assets/audio/music" "$1/assets/audio/sfx"
        cp tools/make_web_stage.sh tools/check_masters_untouched.sh tools/slim_sfx_manifest.py "$1/tools/"
        mkdir -p "$1/src"; echo '_sfx_manifest e["file"] e["line"] e["speaker"]' > "$1/src/SM.gd"
        echo '{"sfx":{"voice_x":{"file":"v.ogg","line":"Ow.","speaker":"V","prompt":"a note"}}}' > "$1/data/sfx_manifest.json"
        echo x > "$1/project.godot"; echo '{"tracks":{}}' > "$1/data/music_manifest.json"
        printf '[preset.0]\nname="Web"\nexclude_filter="docs/*, assets/audio/music/b*.ogg"\n' > "$1/export_presets.cfg"
        echo master-a > "$1/assets/audio/music/a.ogg"; echo master-b > "$1/assets/audio/music/b.ogg"
        echo master-v > "$1/assets/audio/sfx/voice_x.ogg"; echo cue > "$1/assets/audio/sfx/hit.ogg"
        printf '#!/usr/bin/env bash\nd=tmp/web_audio/music_${1}k; mkdir -p $d; for f in a b; do echo tier-$f > $d/$f.ogg; done\n' > "$1/tools/make_web_audio.sh"
        printf '#!/usr/bin/env bash\n[ "$1" = --list ] && { echo assets/audio/sfx/voice_x.ogg; exit 0; }\nd=tmp/web_audio/voice_${1}k_$2; mkdir -p $d; echo tier-v > $d/voice_x.ogg; echo $d\n' > "$1/tools/make_web_voice.sh"
        # The stub exporter: records which step called it, and writes the pck and the log a real export would.
        printf '#!/usr/bin/env bash\necho "$2" >> ../calls\ncase "$2" in *import*) mkdir -p .godot/imported ;; *export*) mkdir -p builds/web; echo pck > builds/web/index.pck; for f in a b; do echo "Storing File: res://assets/audio/music/$f.ogg"; done > ../stage_export.log ;; esac\n' > "$1/tools/bounded_godot.sh"
        printf '#!/usr/bin/env bash\nexit 0\n' > "$1/tools/check_import_ok.sh"
        printf '#!/usr/bin/env bash\necho "$1"\n' > "$1/tools/export_sandbox.sh"
        echo 'pass' > "$1/tools/pck_split_web_music.py"; echo 'pass' > "$1/tools/check_pck_complete.py"
        chmod +x "$1"/tools/*.sh
    }
    go() { local d="$1"; shift; ( cd "$d" && rm -f tmp/calls && bash tools/make_web_stage.sh "$@" > tmp/out 2>&1 ); }
    calls() { if [ -f "$1/tmp/calls" ]; then paste -sd, "$1/tmp/calls"; else echo none; fi; }
    tree() { ( cd "$1/tmp/web_stage" && find . -type f ! -path './builds/*' ! -path './.godot/*' | sort | xargs md5sum ); }
    mk "$T/plain"; go "$T/plain" 24 32 24000 && r=0 || r=$?
    ok "a plain call succeeds" "$r" 0
    ok "a plain call still imports AND exports" "$(calls "$T/plain")" "stage import,stage export"
    ok "a plain call leaves the pck" "$(cat "$T/plain/tmp/web_stage/builds/web/index.pck" 2>/dev/null)" pck
    mk "$T/only"; go "$T/only" --stage-only 24 32 24000 && r=0 || r=$?
    ok "--stage-only succeeds" "$r" 0
    ok "--stage-only never calls the engine" "$(calls "$T/only")" none
    ok "--stage-only leaves no pck" "$(find "$T/only/tmp/web_stage" -name '*.pck' | wc -l)" 0
    ok "--stage-only stages the music tier" "$(cat "$T/only/tmp/web_stage/assets/audio/music/a.ogg")" tier-a
    ok "--stage-only stages the voice tier" "$(cat "$T/only/tmp/web_stage/assets/audio/sfx/voice_x.ogg")" tier-v
    ok "--stage-only leaves the other sfx at master" "$(cat "$T/only/tmp/web_stage/assets/audio/sfx/hit.ogg")" cue
    ok "the staged sfx manifest keeps what plays and loses its notes" "$(cat "$T/only/tmp/web_stage/data/sfx_manifest.json")" '{"sfx":{"voice_x":{"file":"v.ogg","line":"Ow.","speaker":"V"}}}'
    ok "the project's own sfx manifest keeps its notes" "$(command grep -c '"prompt":"a note"' "$T/only/data/sfx_manifest.json")" 1
    ok "both paths stage the same tree" "$(tree "$T/only")" "$(tree "$T/plain")"
    mk "$T/last"; go "$T/last" 24 32 24000 --stage-only && r=0 || r=$?
    ok "--stage-only is honoured in the last position" "$r $(calls "$T/last")" "0 none"
    go "$T/only" 24 32 24000 && r=0 || r=$?
    ok "a plain call after --stage-only still exports" "$r $(calls "$T/only")" "0 stage import,stage export"
    mk "$T/noread"; echo 'nothing here' > "$T/noread/src/SM.gd"; go "$T/noread" 24 32 24000 && r=0 || r=$?
    ok "a manifest that cannot be slimmed safely blocks, before any export" "$r $(calls "$T/noread")" "4 none"
    # The masters are damaged after the baseline: the tier copy is the last write before the check.
    mk "$T/again"; go "$T/again" 24 32 24000 && r=0 || r=$?
    echo old > "$T/again/tmp/web_stage/builds/web/index.icon.png"; echo kept > "$T/again/tmp/web_stage/.godot/imported/x.ctex"
    # An engine that, like the real one, gives every picture it finds a sidecar.
    sed -i 's|\*import\*) mkdir -p .godot/imported|*import*) mkdir -p .godot/imported; for p in $(find . -name "*.png"); do echo side > $p.import; done|' "$T/again/tools/bounded_godot.sh"
    go "$T/again" 24 32 24000 && r=0 || r=$?
    ok "a second run reuses the stage" "$r $(command grep -c REUSING "$T/again/tmp/out")" "0 1"
    ok "...without the last build's files in the new one" "$(find "$T/again/tmp/web_stage/builds/web" -name 'index.icon*' | wc -l)" 0
    ok "...and with the import cache kept" "$(cat "$T/again/tmp/web_stage/.godot/imported/x.ctex" 2>/dev/null)" kept
    ok "a project without solos never calls the solo encoder" "$(command grep -c solo "$T/plain/tmp/out")" 0
    solo() {
        mk "$1"; mkdir -p "$1/assets/audio/music_solo"; echo master-s > "$1/assets/audio/music_solo/a.ogg"
        printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1/tools/make_web_solo.sh"; chmod +x "$1/tools/make_web_solo.sh"
    }
    solo "$T/solo" 'echo "solo-at-$1" > "$2/assets/audio/music_solo/a.ogg"'; go "$T/solo" --stage-only 24 32 24000 && r=0 || r=$?
    ok "a solo is staged at the bed's bitrate" "$r $(cat "$T/solo/tmp/web_stage/assets/audio/music_solo/a.ogg")" "0 solo-at-24"
    solo "$T/solobad" 'exit 4'; go "$T/solobad" 24 32 24000 && r=0 || r=$?
    ok "a solo that is not fit to ship blocks, before any export" "$r $(calls "$T/solobad")" "4 none"
    solo "$T/solohurt" 'echo hurt > assets/audio/music_solo/a.ogg'; go "$T/solohurt" --stage-only 24 32 24000 && r=0 || r=$?
    ok "a damaged solo master blocks" "$r" 4
    for m in plain only; do
        mk "$T/hurt_$m"; sed -i 's|^cp "$TIER"/\*.ogg.*|&; echo hurt > assets/audio/music/a.ogg|' "$T/hurt_$m/tools/make_web_stage.sh"
        f=(); [ "$m" = plain ] || f=(--stage-only)
        go "$T/hurt_$m" "${f[@]}" 24 32 24000 && r=0 || r=$?
        ok "a damaged master blocks the $m path" "$r" 4
    done
    [ "$fails" -eq 0 ] || { echo "SELFTEST FAILED: $fails"; exit 1; }
    echo "selftest: all arms as expected"; exit 0
fi

STAGE_ONLY=0
_ARGS=()
for _a in "$@"; do
    if [ "$_a" = "--stage-only" ]; then STAGE_ONLY=1; else _ARGS+=("$_a"); fi
done
set -- "${_ARGS[@]}"

BITRATE="${1:-48}"
TIER="tmp/web_audio/music_${BITRATE}k"
# VOICE: $2 = kbps, $3 = sample rate (deploy_web.sh's WEB_VOICE_KBPS / WEB_VOICE_AR). 0 = no voice
# tier: the stage keeps the voice masters, byte-for-byte what shipped before this existed.
VOICE_KBPS="${2:-0}"
VOICE_AR="${3:-24000}"
case "$VOICE_KBPS" in ''|*[!0-9]*) echo "[stage] REFUSED: voice kbps must be an integer (0 = off), got '${VOICE_KBPS}'." >&2; exit 2 ;; esac
PCK_LIMIT=199000000   # itch refuses an HTML5 embed containing any file >= 200 MB

# ── 1. the compressed tier ──────────────────────────────────────────────────
echo "[stage] 1/4 audio tier @ ${BITRATE} kbps"
./tools/make_web_audio.sh "$BITRATE" >/dev/null
TIER_N=$(find "$TIER" -name '*.ogg' | wc -l)
SRC_N=$(find assets/audio/music -name '*.ogg' | wc -l)
# Every master must have a transcode. A short tier silently ships fewer tracks
# than the masters have, which looks like a size win.
#
# ⚠️ WHAT THIS GUARD CANNOT SEE, both measured 2026-09-16 and both handled elsewhere:
#   * THE BITRATE. It counts files. A leftover tmp/web_audio/music_40k built at some other
#     setting, or hand-copied from another tree, has 161 files and stages clean (cowir-sfx).
#     deploy_web.sh gate 3b answers this from the SHIPPED pck's own file table —
#     tools/check_web_audio_tier.py — because the staging inputs cannot testify about
#     themselves. That is a real check, not a note: it blocks the deploy.
#   * A SUPERSET. `-eq` fires on a tier with MORE tracks than the masters too, which is not
#     a hypothetical: cowir-main's tree carries a 163-track 48k tier (two `sfx_ability_*`
#     left from when those lived under assets/audio/music/) and would be BLOCKED here today.
#     Left as-is deliberately — an unexplained extra track is a reason to look, not to stage.
#
# And the tier is built in THIS tree (step 1 above runs make_web_audio.sh), so a tier that
# exists in some other lane's checkout is not one this stage can use (cowir-adhoc).
[ "$TIER_N" -eq "$SRC_N" ] || {
    echo "[stage] BLOCKED: tier has ${TIER_N} tracks, masters have ${SRC_N}." >&2
    echo "        Refusing to stage a tier that does not cover the masters." >&2; exit 2; }
echo "[stage]     ${TIER_N}/${SRC_N} tracks"

# ── 1b. the voice tier (web only; tools/make_web_voice.sh has the why) ─────────
VOICE_TIER=""
# The tier dir deploy_web.sh's gate 3b checks the pck against. Written by THIS script from the
# path make_web_voice.sh printed, so no second spelling of the path exists to drift. Removed
# first, so a run with the tier OFF can never leave a previous run's dir for the gate to find.
VOICE_TIER_FILE="tmp/web_stage.voice_tier"
rm -f "$VOICE_TIER_FILE"
if [ "$VOICE_KBPS" -ne 0 ]; then
    echo "[stage] 1b voice tier @ ${VOICE_KBPS} kbps / ${VOICE_AR} Hz"
    # ⛔ PRINT THE TOOL'S LINES, KEEP ONLY THE LAST AS THE PATH. This was `$(… | tail -1)`, which
    # threw away every other stdout line, including make_web_voice.sh's own decode gate verdict
    # `[audio-decode] N track(s) decoded and matched their master`. The gate ran on every publish
    # and no publish log ever showed it, so on 2026-11-13 deploy concluded the shipped web voice
    # was never decoded and main built on that (25112/25116, both withdrawn). A gate FAIL still
    # stops here: under `set -euo pipefail` a failing substitution in a plain assignment exits.
    _VOICE_OUT="$(./tools/make_web_voice.sh "$VOICE_KBPS" "$VOICE_AR")"
    printf '%s\n' "$_VOICE_OUT" | sed '$d'
    VOICE_TIER="$(printf '%s\n' "$_VOICE_OUT" | tail -1)"
    V_TIER_N=$(find "$VOICE_TIER" -name '*.ogg' | wc -l)
    # The corpus is make_web_voice.sh's own --list: one definition, so this count cannot drift
    # from the tier when the corpus grows (it did: boss_line_* joined voice_* on 2026-11-01).
    V_SRC_N=$(./tools/make_web_voice.sh --list | wc -l)
    [ "$V_TIER_N" -gt 0 ] && [ "$V_TIER_N" -eq "$V_SRC_N" ] || {
        echo "[stage] BLOCKED: voice tier ${VOICE_TIER:-<none>} has ${V_TIER_N} clips, masters have ${V_SRC_N}." >&2
        exit 2; }
    echo "[stage]     ${V_TIER_N}/${V_SRC_N} voice clips"
    printf '%s' "$VOICE_TIER" > "$VOICE_TIER_FILE"
else
    echo "[stage] 1b voice tier: OFF (WEB_VOICE_KBPS=0) — voice ships at master quality"
fi

# ── 2. the copy ─────────────────────────────────────────────────────────────
# RESUMABLE. The copy plus the stage's first import is ~15 minutes, and the whole of it
# used to be discarded by any interruption. Measured 2026-09-09: five consecutive memory
# kills of the web chain threw away a completed 163-track transcode and a full project
# copy every time, and the deploy only landed once both were rebuilt by hand outside the
# killer. `make_web_audio.sh` already reuses an up-to-date tier; this gives the stage the
# same property, and it also preserves $STAGE/.godot so the slow first import survives.
#
# ⚠️ THE FAILURE DIRECTION IS THE DESIGN. Reusing a STALE stage would export the wrong
# source and ship it — silently, because a stale stage builds and packs perfectly well.
# So reuse demands POSITIVE PROOF and every other outcome rebuilds:
#   * the id file must exist, be readable, and match HEAD + working-tree hash + bitrate;
#   * the stage must still look like a project (project.godot present);
#   * its music directory must already hold the tier's track count.
# A missing, empty, unreadable or mismatched id rebuilds. There is no "assume fresh" path.
#
# The id is written only AFTER step 3 finishes, so a stage killed mid-copy or mid-swap has
# no id and is rebuilt. That is the whole reason the marker lives at the END of the work it
# vouches for rather than the start.
#
# It lives OUTSIDE $STAGE (tmp/web_stage.id, which the tar excludes anyway) so it can never
# be packed into the exported project.
STAGE_ID_FILE="tmp/web_stage.id"
_stage_id() {
    # The voice encode is IN the id: a reused stage keeps whatever voice files it was built with,
    # so switching the tier off or changing it must force a fresh copy from the masters.
    printf '%s %s %s %s' \
        "$(git rev-parse HEAD 2>/dev/null || echo nogit)" \
        "$(git status --porcelain 2>/dev/null | sort | md5sum | cut -d' ' -f1)" \
        "$BITRATE" "voice=${VOICE_KBPS}k@${VOICE_AR}"
}
WANT_ID="$(_stage_id)"
REUSE=0
if [ -s "$STAGE_ID_FILE" ] && [ "$(cat "$STAGE_ID_FILE" 2>/dev/null)" = "$WANT_ID" ] \
   && [ -f "$STAGE/project.godot" ] \
   && [ "$(find "$STAGE/assets/audio/music" -name '*.ogg' 2>/dev/null | wc -l)" -eq "$TIER_N" ]; then
    REUSE=1
fi

if [ "$REUSE" -eq 1 ]; then
    echo "[stage] 2/4 REUSING the existing stage — tree, working copy and bitrate all unchanged"
    echo "[stage]     (${STAGE}/.godot preserved, so the slow first import does not repeat)"
    # The last attempt's build is still here; the import below would give its icons .import files and they would ship (web .933).
    rm -rf "$STAGE/builds/web"
else
    echo "[stage] 2/4 copying project (real copy — see header on why not hardlinks)"
    rm -f "$STAGE_ID_FILE"
    rm -rf "$STAGE"; mkdir -p "$STAGE"
    tar -cf - --exclude=.git --exclude=tmp --exclude=build --exclude=builds --exclude=.godot . \
      | ( cd "$STAGE" && tar -xf - )
fi

# ── 3. swap the audio and drop the music exclusions, IN THE STAGE ONLY ──────
# Baseline the REAL masters before anything touches audio, so the claim at the end of this
# script is a comparison and not an assertion. See tools/check_masters_untouched.sh for what
# the old count-based line could not see.
if [ -x tools/check_masters_untouched.sh ]; then
    MASTERS_BASELINE="$(./tools/check_masters_untouched.sh --sig assets/audio/music)"
else
    echo "[stage] BLOCKED: tools/check_masters_untouched.sh missing. Refusing to stage without" >&2
    echo "        a way to prove the desktop masters survived it." >&2
    exit 4
fi

echo "[stage] 3/4 swapping audio + deriving the exclusion list"
rm -f "$STAGE"/assets/audio/music/*.ogg
cp "$TIER"/*.ogg "$STAGE/assets/audio/music/"
# A song's solo version is crossfaded with its bed on one clock, so it takes the bed's encoding and must match its length.
if [ -d assets/audio/music_solo ]; then
    SOLO_BASELINE="$(./tools/check_masters_untouched.sh --sig assets/audio/music_solo)"
    ./tools/make_web_solo.sh "$BITRATE" "$STAGE" || { echo "[stage] BLOCKED: a solo file is not fit to ship — see above." >&2; exit 4; }
fi
if [ -n "$VOICE_TIER" ]; then
    # Baselined the same way as music, and verified at the end: the voice masters live beside
    # every other sfx, so the WHOLE sfx dir is signed. No rm here — sfx holds 300+ files that are
    # not voice; each tier clip overwrites its same-named master IN THE STAGE only.
    SFX_BASELINE="$(./tools/check_masters_untouched.sh --sig assets/audio/sfx)"
    cp "$VOICE_TIER"/*.ogg "$STAGE/assets/audio/sfx/"
fi
# The manifest is parsed at every boot and is mostly production notes; only the staged copy loses them.
python3 tools/slim_sfx_manifest.py "$STAGE" || {
    echo "[stage] BLOCKED: could not slim the staged sfx manifest — see above." >&2; exit 4; }

python3 - "$STAGE" <<'PY'
import sys, glob, os
stage = sys.argv[1]
p = os.path.join(stage, "export_presets.cfg"); s = open(p).read()
i = s.find('name="Web"'); j = s.find('exclude_filter="', i); k = s.find('"', j+16)
# ⛔ AND THE FILTER MUST BE INSIDE WEB'S OWN BLOCK. `find(..., i)` takes the NEXT
# exclude_filter after name="Web", which is only Web's because Web currently HAS one.
# Measured 2026-09-11: delete Web's exclude_filter and this parser silently picks up
# ANDROID's -- and Android's carries no assets/audio patterns, so every excluded track
# reads as shipping. That is the same false-green that gave @cowir-overworld six-for-six
# from the Linux filter. Correct today because of a fact about the DATA, not a bound in
# the code; the section boundary is the bound.
_nxt = s.find('[preset.', i)
if 0 <= _nxt < j:
    sys.exit(f"[stage] BLOCKED: the Web preset has no exclude_filter of its own -- the next "
             f"one at {j} belongs to a LATER preset (section boundary at {_nxt}). Refusing to "
             f"diet the pck with another platform's filter.")
# ASSERT THE PARSE FOUND ITS TARGET. str.find returns -1 on a miss and Python happily
# slices with it: i=-1 makes the next find start at the LAST character, j=-1 makes the
# slice s[15:k] read the file HEADER, and the write at the bottom then emits
# s[:15] + kept + s[k:] -- a silently CORRUPTED export_presets.cfg in the staged copy.
# Nothing about that raises. The pipeline does catch the consequence downstream (the
# packed-vs-expected gate, exit 4), but that gate exists to detect DROPPED CONTENT and
# would report a content regression for what is actually a broken parse -- the wrong
# cause, which is the expensive kind of failure to debug at deploy time.
# Rename the preset, reorder the keys, or add a preset before Web, and this fires.
if i < 0 or j < 0 or k < 0:
    sys.exit(f"[stage] BLOCKED: could not locate the Web preset's exclude_filter in "
             f"{p} (name=\"Web\" at {i}, exclude_filter at {j}, closing quote at {k}). "
             f"The cfg format changed -- fix this parse rather than letting it write.")
pats = [x.strip() for x in s[j+16:k].split(",")]

# DERIVED, not a hand-list: drop every music pattern that actually matches a
# master. Anything else in the filter (art, docs, the dead sfx_ability sources)
# is left alone. A hardcoded list of seven would rot the moment a pattern moved.
kept, dropped = [], []
for x in pats:
    if x.startswith("assets/audio/music/") and not x.startswith("assets/audio/music/sfx_ability"):
        if glob.glob(x):          # matches a real master -> it was hiding tracks
            dropped.append(x); continue
        # matches nothing: a dead pattern. Keep it; removing it is not this
        # script's job and its presence costs nothing.
    kept.append(x)
print(f"[stage]     dropped {len(dropped)} live music exclusion(s), kept {len(kept)}")
for d in dropped: print(f"[stage]       - {d}")
# desktop_only (data/music_manifest.json) is the ONE music exclusion the stage adds rather than
# drops: tracks struktured keeps off web for size. check_pck_complete.py reads the same flag.
import json as _json
_m = _json.load(open("data/music_manifest.json")); _m = _m.get("tracks", _m)
_do = sorted({str(v["file"]).replace("res://", "") for v in _m.values()
              if isinstance(v, dict) and v.get("desktop_only") is True and v.get("file")})
for f in _do:
    if not os.path.isfile(f):
        sys.exit(f"[stage] BLOCKED: desktop_only names {f}, which is not on disk.")
kept += _do
print(f"[stage]     desktop_only: {len(_do)} music master(s) kept off web")
open(p, "w").write(s[:j+16] + ", ".join(kept) + s[k:])

# DERIVE how many masters should survive the SURVIVING filters. Comparing against
# the raw master count is wrong: some exclusions are deliberately kept (the dead
# sfx_ability_* sources), so a correct build packs FEWER than the master count.
# I asserted the raw count first and it blocked a good build -- the assertion was
# wrong, not the artifact, and a hand-picked constant here would rot the moment
# another exclusion is added or removed.
import glob as _g
masters = set(_g.glob("assets/audio/music/*.ogg"))
excluded = set()
for x in kept:
    if x.startswith("assets/audio/music/"):
        # .ogg ONLY. A bare glob also matches the .ogg.import sidecars, which
        # doubled the excluded count (2 -> 4) and understated `expected` by 2 --
        # a weaker assertion that still passes, which is the direction that hides.
        excluded.update(f for f in _g.glob(x) if f.endswith(".ogg"))
expected = len(masters - excluded)
print(f"[stage]     expect {expected} of {len(masters)} masters packed "
      f"({len(excluded)} deliberately excluded)")
open(os.path.join(stage, ".expected_music"), "w").write(str(expected))
PY

# The stage is now fully prepared: copied, audio swapped, exclusions derived. Only now is
# it safe to vouch for it. Written here rather than after the export because the EXPORT is
# the part we want to be able to re-run cheaply after an interruption.
printf '%s' "$WANT_ID" > "$STAGE_ID_FILE"

# VERIFIED, NOT ASSERTED. This line used to count files and claim "untouched ... still at
# 96k" — two things it never measured. It printed the same sentence whatever had happened to
# the masters, which is the one event it existed to rule out. Demonstrated: a real master
# transcoded to 48k in place leaves the COUNT identical.
verify_masters() {
    if ! ./tools/check_masters_untouched.sh --verify assets/audio/music "$MASTERS_BASELINE"; then
        echo "[stage] BLOCKED: desktop masters did not survive staging — see above." >&2
        exit 4
    fi
    if [ -n "$VOICE_TIER" ] && ! ./tools/check_masters_untouched.sh --verify assets/audio/sfx "$SFX_BASELINE"; then
        echo "[stage] BLOCKED: the sfx/voice masters did not survive staging — see above." >&2
        exit 4
    fi
    if [ -n "${SOLO_BASELINE:-}" ] && ! ./tools/check_masters_untouched.sh --verify assets/audio/music_solo "$SOLO_BASELINE"; then
        echo "[stage] BLOCKED: the solo masters did not survive staging — see above." >&2
        exit 4
    fi
}

if [ "$STAGE_ONLY" -eq 1 ]; then
    verify_masters
    echo "[stage] staged: ${STAGE}/ — NOT imported, NOT exported (--stage-only)."
    exit 0
fi

# ── 4. import + export + measure the REAL artifact ─────────────────────────
echo "[stage] 4/4 import + export (first run builds a fresh cache, ~minutes)"
# SANDBOXED. `--import` is editor-class: it resolves user:// by application name and writes
# .recovery_mode_lock into whichever profile is active — struktured's, from any worktree. This
# runs on EVERY web publish. The stage's import CACHE lives in $STAGE/.godot (res://), so
# relocating the data root costs it nothing. The export below CAN carry it too, once the
# templates are symlinked into the sandbox — see tools/export_sandbox.sh. It could not before
# 2026-09-16, and this comment used to say so as if it were permanent.
# Found 2026-09-16 by widening check_user_data_sandboxed.py's corpus from tools/deploy_*.sh to
# tools/*.sh — the hand-shaped glob covered 4 files and this one was not among them.
_REPO="$PWD"   # the subshells below `cd "$STAGE"`, so the runner needs an absolute path
_STAGE_XDG="$PWD/tmp/stage_xdg"
mkdir -p "$_STAGE_XDG"
# ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
# never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
# and it speaks on the passing arm too — see that file's header for the measurements (uutils
# timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
# The log path is unchanged (../stage_import.log relative to $STAGE) because check_import_ok.sh
# and the arms below read it by that name.
( cd "$STAGE" && mkdir -p builds/web \
  && XDG_DATA_HOME="$_STAGE_XDG" "$_REPO/tools/bounded_godot.sh" \
       --label "stage import" --budget "${STAGE_IMPORT_BUDGET:-1800}" --log ../stage_import.log -- \
       godot --headless --audio-driver Dummy --import ) &
IEC=0; wait $! || IEC=$?
test $IEC -ne 124 || { echo "[stage] BLOCKED: no verdict on the staged import (see above)." >&2
                       echo "        Raise it with STAGE_IMPORT_BUDGET=<seconds> if the box is genuinely slow." >&2; exit 3; }

# ── IS A NON-ZERO IMPORT EXIT ACTUALLY AN IMPORT FAILURE? ────────────────────────────────────
# It was not on 2026-09-18. `v3.33.422-alpha` red HERE and blocked the web channel while linux
# and windows were already live, splitting the store. The log said:
#
#     reimport: begin: (Re)Importing Assets steps: 1434
#     reimport: end                                  <- the import COMPLETED
#     loading_editor_layout: begin … end
#     handle_crash: Program crashed with signal 11   <- godot died in editor TEARDOWN
#
# A sandboxed rebuild of the same stage, same command, came back clean — so nothing was wrong
# with the tree and `test $IEC -eq 0` had reported a crash-after-success as an import failure.
#
# tools/check_import_ok.sh was written for exactly this (observed .254 and .276; .422 is the
# third), and publish_all.sh:824 has delegated to it since 2026-09-09. THIS SITE NEVER GOT THE
# REPAIR — the sibling had the answer one file over, which is the shape this repo keeps finding.
# It is NOT a blanket tolerance: the tool refuses a crash that landed DURING import, and refuses
# an absent or unreadable log, so a real failure still blocks. Downstream, check_pck_complete.py
# is unchanged and still gates what the pck actually owes.
_STAGE_IMPORTED="$(find "$STAGE/.godot/imported" -type f 2>/dev/null | wc -l)"
if [ -x tools/check_import_ok.sh ]; then
    ./tools/check_import_ok.sh tmp/stage_import.log "$IEC" 100 "$_STAGE_IMPORTED" || {
        echo "[stage] BLOCKED: refusing to build the web pck on this import cache — see above." >&2
        exit 3; }
else
    echo "[stage] BLOCKED: tools/check_import_ok.sh missing. Refusing to judge a non-zero import" >&2
    echo "        exit by its code alone — that is what held the web channel back at .422." >&2
    exit 3
fi

# SANDBOXED, with the export templates symlinked in. This was the LAST deploy invocation writing
# struktured's real profile: v3.33.360-alpha shipped with the boot gate and both imports sandboxed
# and his .recovery_mode_lock still moved 10:40:04 -> 12:22:04, stamped by an export.
# Measured both directions on a real Linux export, 2026-09-16:
#   bare sandbox      "No export template found at <sandbox>/godot/export_templates/4.4.1.stable/..."
#   sandbox + symlink 318,140,832 bytes exported, exit 0, his lock UNCHANGED
# The templates are read-only to an export, so a link is all it takes.
_EXPORT_XDG="$(./tools/export_sandbox.sh "$PWD/tmp/export_xdg")" || {
    echo "[stage] BLOCKED: could not build the export sandbox — see above." >&2
    exit 3; }
# ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
# never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
# and it speaks on the passing arm too — see that file's header for the measurements (uutils
# timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
( cd "$STAGE" && XDG_DATA_HOME="$_EXPORT_XDG" "$_REPO/tools/bounded_godot.sh" \
    --label "stage export" --budget "${STAGE_EXPORT_BUDGET:-1800}" --log ../stage_export.log -- \
    godot --headless --audio-driver Dummy --export-release "Web" builds/web/index.html ) &
EEC=0; wait $! || EEC=$?
test $EEC -ne 124 || { echo "[stage] BLOCKED: no verdict on the staged export (see above) — the pck may be PARTIAL." >&2
                       echo "        Raise it with STAGE_EXPORT_BUDGET=<seconds> if the box is genuinely slow." >&2; exit 3; }
test $EEC -eq 0 || { echo "[stage] BLOCKED: staged export failed — tmp/stage_export.log" >&2; exit 3; }

PCK="$STAGE/builds/web/index.pck"
[ -s "$PCK" ] || { echo "[stage] BLOCKED: export reported success but produced no pck" >&2; exit 3; }

# itch.io HTML5 limits (https://itch.io/docs/creators/html5): 200 MB per
# extracted file, 500 MB total, 1,000 files. The 200 MB cap is why a SINGLE
# index.pck of 96k music plus the rest would fail; the official total is higher.
# Split music into sibling packs first, THEN enforce PCK_LIMIT on every file
# (still 199,000,000 B — this gate is not bypassed) and the 490 MB total.
if [ ! -f tools/pck_split_web_music.py ]; then
    echo "[stage] BLOCKED: tools/pck_split_web_music.py missing — refusing to ship a single" >&2
    echo "        pck that may overflow itch's per-file cap, or to skip the split." >&2
    exit 4
fi
python3 tools/pck_split_web_music.py "$PCK" --limit="$PCK_LIMIT" --patch-shell || {
    echo "[stage] BLOCKED: could not split music out of the web pck or the extracted tree" >&2
    echo "        does not fit itch's HTML5 limits — see above." >&2
    exit 4
}
SZ=$(stat -c%s "$PCK")
python3 -c "
sz=$SZ; cap=$PCK_LIMIT
print(f'[stage] index.pck {sz:,} B = {sz/1048576:.1f} MiB · headroom {(cap-sz)/1048576:.1f} MiB · FITS')"

# Assert the endings actually arrived. A shrinking pck is ALSO what dropping
# content looks like, so size alone cannot tell success from regression.
PACKED=$(command grep -ac 'Storing File.*assets/audio/music/' tmp/stage_export.log || true)
EXPECT=$(cat "$STAGE/.expected_music")
echo "[stage] music files packed: ${PACKED} (expected ${EXPECT})"
[ "$PACKED" -ge "$EXPECT" ] || {
    echo "[stage] BLOCKED: only ${PACKED} music files packed, expected >= ${EXPECT}." >&2
    echo "        The pck shrank because content was DROPPED, not compressed." >&2; exit 4; }

# ── the pck must contain everything the export OWES ─────────────────────────
# The size gate above is one-sided: it blocks a pck that is too BIG. A pck that LOST content
# shrinks, so it passes with MORE headroom and prints a better number. The music assert just
# above covers 161 of 3326 stored entries (4.8%); sprites, cutscenes, scripts and every
# imported asset were unguarded.
#
# This is not a floor. A floor from the last good build is residual-only calibration — it
# blesses any dropout smaller than historical churn and goes stale the moment content lands.
# Godot already declares what it owes per file (.import dest_files, .gd -> .gdc, .tscn ->
# .scn), so the check derives the obligation and NAMES what is missing.
if [ -f tools/check_pck_complete.py ]; then
    if ! python3 tools/check_pck_complete.py "$STAGE" tmp/stage_export.log; then
        echo "[stage] BLOCKED: the pck is missing content the export owed — see above." >&2
        exit 4
    fi
else
    echo "[stage] BLOCKED: tools/check_pck_complete.py missing. Refusing to ship a pck whose" >&2
    echo "        completeness nothing has checked beyond its size." >&2
    exit 4
fi

verify_masters
echo "[stage] artifact: ${STAGE}/builds/web/  — nothing published."
