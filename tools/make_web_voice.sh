#!/usr/bin/env bash
# make_web_voice.sh — the WEB-ONLY voice tier: party voice lines re-encoded smaller for the web pck.
#
# WHY: struktured chose a 725-line party voice corpus (145 per job, 2026-09-25). At the masters'
# ~35 KB/clip that is ~25 MB of pck against 13.45 MB of headroom under deploy_web.sh's PCK_LIMIT
# (the .490 web pck measured 185,554,768 bytes). Desktop keeps the masters; only the web STAGE
# gets this tier (make_web_stage.sh). The encoding itself is @cowir-sfx's decision — this tool
# takes it as arguments and never picks one. deploy_web.sh's WEB_VOICE_KBPS=0 means "no tier":
# voice ships at master quality, exactly as before this tool existed.
#
# THE CORPUS: every assets/audio/sfx/voice_*.ogg EXCEPT voice_blip_* — those are 6 synthesised
# UI typing blips (44.1 kHz STEREO, 45-90 ms, loaded by path from CutsceneDialogue.gd), not
# speech, and not the growth problem. Everything else is a party line keyed voice_<job>_<trigger>.
# PLUS every boss_line_*.ogg (2026-11-01, cowir-main 20798): recorded boss/NPC lines, keyed
# boss_line_<speaker>_NN because the party pack's guards own `voice_` (cowir-sfx). Same format as
# the party lines (44.1 kHz mono speech). .757 ships 37 (the Rat King, 1.40 MB of masters); the W1
# bosses add ~271 (~11.7 MB). They shipped at master quality on web until this line.
# ONE definition: _corpus() below. make_web_stage.sh counts `make_web_voice.sh --list` rather
# than re-spelling the globs, so the tier and the stage's count check can never disagree.
#
# Usage: tools/make_web_voice.sh --list     print the corpus, one path per line, sorted; exit 0
#
# Measured on the 211 clips of v3.33.490-alpha (all ffmpeg libvorbis, mono):
#     24 kHz 32 kbps  3.49 MB   0/211 dts warnings
#     24 kHz 40 kbps  4.22 MB   0/211
#     32 kHz 48 kbps  4.62 MB  13/211   <- "non monotonically increasing dts" on decode
#     48 kHz 48 kbps  4.55 MB  11/211
#     masters         7.23 MB   0/211
# The warning is a bad granule position in the ENCODED stream (the masters have none), and the
# voice bubble's hold time is the clip's get_length() (BattleSpeechBubble.gd), so this tool
# refuses any output that does not decode with an EMPTY stderr — see the gate below.
#
# Usage: tools/make_web_voice.sh --selftest  the cache and its record, on three real clips
# Usage: tools/make_web_voice.sh <kbps> <sample_rate_hz>
#   Prints the tier dir on its LAST stdout line, so a caller never re-derives the path.
set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

SRC_DIR="assets/audio/sfx"
# Sorted: this box's find (bfs) returns a different order every run.
_corpus() {
    find "$SRC_DIR" -maxdepth 1 \( -name 'voice_*.ogg' ! -name 'voice_blip_*' -o -name 'boss_line_*.ogg' -o -name 'hero_line_*.ogg' \) | sort
}
if [ "${1:-}" = "--list" ]; then
    [ -d "$SRC_DIR" ] || { echo "[web-voice] no $SRC_DIR — wrong cwd?" >&2; exit 2; }
    _corpus; exit 0
fi

if [ "${1:-}" = "--selftest" ]; then
    # A COPY of this script in a fake project with three real clips, real ffmpeg and its own cache.
    # Gate 1 is the real check behind a wrapper that leaves a mark, so "was it decoded?" is counted.
    mkdir -p tmp; T="$(mktemp -d "$PWD/tmp/voice_selftest.XXXXXX")"; trap 'rm -rf "$T"' EXIT
    fails=0
    ok() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (got '$2', want '$3')"; fails=$((fails+1)); fi; }
    mkdir -p "$T/p/tools" "$T/p/$SRC_DIR"
    cp tools/make_web_voice.sh "$T/p/tools/"; cp tools/check_audio_decodes.sh "$T/p/tools/real_gate.sh"
    printf '#!/usr/bin/env bash\necho x >> "%s/decoded"\nexec "$(dirname "$0")/real_gate.sh" "$@"\n' "$T" > "$T/p/tools/check_audio_decodes.sh"
    chmod +x "$T"/p/tools/*.sh
    for n in voice_a voice_b boss_line_c; do
        ffmpeg -nostdin -v error -f lavfi -i "sine=frequency=300:duration=1" -ac 1 -ar 44100 -c:a libvorbis -b:a 96k "$T/p/$SRC_DIR/$n.ogg"
    done
    go() { rm -f "$T/decoded"; r=0; WEB_AUDIO_CACHE="$T/cache" bash "$T/p/tools/make_web_voice.sh" 32 24000 > "$T/out" 2>&1 || r=$?; }
    said() { if command grep -q "$1" "$T/out"; then echo yes; else echo no; fi; }
    marks() { if [ -f "$T/decoded" ]; then echo decoded; else echo "not decoded"; fi; }
    cached() { ls -d "$T"/cache/voice_32k_24000_*; }
    go; ok "a first run encodes and decodes" "$r $(said 'cache miss') $(marks)" "0 yes decoded"
    ok "...and records one checksum per clip" "$(cat "$(cached)"/VERIFIED_* | wc -l)" 3
    go; ok "an untouched cached tier is not decoded again" "$r $(said 'restored 3') $(marks)" "0 yes not decoded"
    ok "...says so, in the line a publish log is read for" "$(said '\[audio-decode\] not repeated: 3 clip')" yes
    ok "...ends on the tier dir, which holds only clips" "$(tail -1 "$T/out") $(find "$T/p/tmp/web_audio/voice_32k_24000" -type f ! -name '*.ogg' | wc -l)" "tmp/web_audio/voice_32k_24000 0"
    f="$(cached)/voice_b.ogg"; head -c 2000 "$f" > "$T/short"; cp "$T/short" "$f"
    go; ok "a clip cut short in the cache is re-encoded and decoded" "$r $(said 'no longer matches') $(said 'cache miss') $(marks)" "0 yes yes decoded"
    ok "...and the cache is whole again" "$(cmp -s "$T/short" "$(cached)/voice_b.ogg" && echo short || echo whole)" whole
    v="$(ls "$(cached)"/VERIFIED_*)"; head -2 "$v" > "$T/two"; cp "$T/two" "$v"
    go; ok "a record that misses a clip is not believed" "$r $(marks)" "0 decoded"
    # The two cowir-deploy built (38027): a damaged record beside a damaged clip.
    for how in garbled doubled; do
        d="$(cached)"; v="$(ls "$d"/VERIFIED_*)"; cp "$T/short" "$d/voice_b.ogg"
        if [ "$how" = garbled ]; then sed 's/^.*voice_b\.ogg$/@@ not a checksum @@/' "$v" > "$T/bad"
        else { command grep -v 'voice_b\.ogg$' "$v"; command grep 'voice_a\.ogg$' "$v"; } > "$T/bad"; fi
        ok "CONTROL: the $how record still has three lines" "$(wc -l < "$T/bad")" 3
        cp "$T/bad" "$v"
        go; ok "a $how record beside a cut-short clip is not believed" "$r $(marks) $(cmp -s "$T/short" "$T/p/tmp/web_audio/voice_32k_24000/voice_b.ogg" && echo short || echo whole)" "0 decoded whole"
    done
    # voice_Z sorts before voice_a in C and after it in en_US, so an unpinned order would differ.
    ffmpeg -nostdin -v error -f lavfi -i "sine=frequency=500:duration=1" -ac 1 -ar 44100 -c:a libvorbis -b:a 96k "$T/p/$SRC_DIR/voice_Z.ogg"
    # No pipe into grep -q: under pipefail a found name can read as missing (cowir-deploy 38059).
    if [[ "$(locale -a 2>/dev/null)" == *en_US.[uU][tT][fF]* ]]; then
        LC_ALL=en_US.UTF-8 go; LC_ALL=C go; ok "a record made under another locale still counts" "$r $(marks)" "0 not decoded"
    else echo "  skip a record made under another locale (no en_US here)"; fi
    rm "$T/p/$SRC_DIR/voice_Z.ogg"; rm -rf "$T/cache"; go
    rm -f "$(cached)"/VERIFIED_*; cp "$T/short" "$(cached)/voice_b.ogg"
    go; ok "a damaged copy with no record is refused, and thrown away" "$r $(ls -d "$T"/cache/voice_* 2>/dev/null | wc -l)" "4 0"
    go; ok "...so the next run is clean" "$r $(marks)" "0 decoded"
    AUDIO_DECODE_TOL_S=9 go; ok "a looser tolerance is another gate" "$r $(marks)" "0 decoded"
    rm -f "$(cached)"/VERIFIED_*; AUDIO_DECODE_TOL_S=9 go; go; ok "...and its record does not vouch for a normal run" "$r $(marks)" "0 decoded"
    echo '# a stricter gate' >> "$T/p/tools/check_audio_decodes.sh"
    go; ok "a changed gate judges a cached tier afresh" "$r $(said 'restored 3') $(marks)" "0 yes decoded"
    go; ok "...once" "$r $(marks)" "0 not decoded"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$T/p/tools/check_audio_decodes.sh"; rm -rf "$T/cache"
    go; ok "a tier that fails a gate is refused and leaves no record" "$r $(find "$T/cache" -name 'VERIFIED_*' 2>/dev/null | wc -l)" "4 0"
    [ "$fails" -eq 0 ] || { echo "SELFTEST FAILED: $fails"; exit 1; }
    echo "selftest: all arms as expected"; exit 0
fi

KBPS="${1:-}"
AR="${2:-}"
# A flag must not become a tier name (make_web_audio.sh learned this at EC=234): validate first.
case "$KBPS" in ''|*[!0-9]*) echo "[web-voice] REFUSED: kbps must be a plain integer, got '${KBPS}'." >&2; exit 2 ;; esac
case "$AR" in ''|*[!0-9]*) echo "[web-voice] REFUSED: sample rate must be a plain integer in Hz, got '${AR}'." >&2; exit 2 ;; esac
if [ "$KBPS" -lt 16 ] || [ "$KBPS" -gt 128 ]; then
    echo "[web-voice] REFUSED: ${KBPS} kbps is outside 16-128 for speech — a typo, not a tier." >&2; exit 2
fi
case "$AR" in 16000|22050|24000|32000|44100|48000) ;; *)
    echo "[web-voice] REFUSED: ${AR} Hz is not one of 16000 22050 24000 32000 44100 48000." >&2; exit 2 ;;
esac

# Scoped by BOTH parameters: two encodings must never share a directory (make_web_audio.sh:53-61).
OUT_DIR="tmp/web_audio/voice_${KBPS}k_${AR}"
command -v ffmpeg >/dev/null || { echo "[web-voice] ffmpeg not found" >&2; exit 2; }
[ -d "$SRC_DIR" ] || { echo "[web-voice] no $SRC_DIR — wrong cwd?" >&2; exit 2; }

mapfile -t SRCS < <(_corpus)
TOTAL=${#SRCS[@]}
[ "$TOTAL" -gt 0 ] || { echo "[web-voice] found 0 voice masters — refusing to build an empty tier" >&2; exit 2; }

# A fresh directory every run: a restore that does not clear first keeps strays, and the
# stage's count check would then compare against a tier that is not this one.
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
echo "[web-voice] ${TOTAL} voice masters -> ${KBPS} kbps mono @ ${AR} Hz, staging in ${OUT_DIR}"

# ── CACHE, keyed on the INPUT AND THE ENCODE ─────────────────────────────────────────────────
# A cache key certifies what it hashes and nothing else. The music key omits the ffmpeg
# arguments (only the bitrate is in the dir name); this one carries them, so changing the
# encode can never be served an old tier. Prefix `voice_` keeps these out of the music prune
# glob `${BITRATE}k_*`, which would otherwise evict music tiers.
_ENCODE_SIG="libvorbis b=${KBPS}k ac=1 ar=${AR} map_metadata=-1"
_CACHE_ROOT="${WEB_AUDIO_CACHE:-$HOME/.cache/cowir_web_audio}"
_key="$( { echo "$_ENCODE_SIG"; printf '%s\n' "${SRCS[@]}" \
        | while read -r _f; do printf '%s %s\n' "$(basename "$_f")" "$(md5sum < "$_f" | cut -d' ' -f1)"; done; } \
        | md5sum | cut -d' ' -f1)"
_CACHE_DIR="${_CACHE_ROOT}/voice_${KBPS}k_${AR}_${_key}"
# ── A TIER THAT PASSED BOTH GATES IS VOUCHED FOR BY CHECKSUM, not decoded again ──────────────
# Both gates decode all ~3,200 clips, minutes on a busy box, on every publish and every APK, though
# a cached tier is the same bytes that already passed. The vouch is the sha256 of every clip AS
# CHECKED, written only after both gates pass; a restore is believed only when every byte still
# matches. Its name carries a hash of both gates' code, so a changed gate judges every tier afresh.
# The tolerance gate 1 is run with is part of the gate: a loose run's record must not vouch for a normal one.
_GATES="$( { cat "$0" "$(dirname "$0")/check_audio_decodes.sh"; echo "tol=${AUDIO_DECODE_TOL_S:-}"; } | sha256sum | cut -c1-16)"
_VOUCH="$_CACHE_DIR/VERIFIED_${_GATES}"
# LC_ALL=C: the glob's order follows the locale, and the two lists are compared whole.
_sums() { ( export LC_ALL=C; cd "$OUT_DIR" && sha256sum -- *.ogg ) > "$1"; }
# A cached copy that fails a gate is thrown away: left there, every later run restores it and stops too.
_drop_cached() { if [ -d "$_CACHE_DIR" ]; then rm -rf "$_CACHE_DIR"; echo "[web-voice] discarded the cached copy; the next run encodes afresh" >&2; fi; }
_VERIFIED=0
if [ -d "$_CACHE_DIR" ] && [ "$(find "$_CACHE_DIR" -name '*.ogg' | wc -l)" -eq "$TOTAL" ]; then
    cp -a "$_CACHE_DIR"/*.ogg "$OUT_DIR/"
    if [ -s "$_VOUCH" ]; then
        # Sums taken again and compared whole, never `sha256sum -c`: -c skips a garbled line and exits 0,
        # and a line counted twice hides a missing one (cowir-deploy 38027).
        if _sums "$OUT_DIR.sums" && cmp -s "$OUT_DIR.sums" "$_VOUCH"; then
            _VERIFIED=1
        else
            echo "[web-voice] the cached tier no longer matches what was checked — discarding it" >&2
            rm -rf "$_CACHE_DIR" "$OUT_DIR"; mkdir -p "$OUT_DIR"
        fi
        rm -f "$OUT_DIR.sums"
    fi
fi
if [ -d "$_CACHE_DIR" ] && [ "$(find "$OUT_DIR" -name '*.ogg' | wc -l)" -eq "$TOTAL" ]; then
    echo "[web-voice] restored ${TOTAL} clip(s) from the cache — no re-encode"
else
    echo "[web-voice] cache miss (voice_${KBPS}k_${AR}_${_key:0:8}) — encoding"
    for src in "${SRCS[@]}"; do
        ffmpeg -nostdin -v error -y -i "$src" -c:a libvorbis -b:a "${KBPS}k" -ac 1 -ar "$AR" \
               -map_metadata -1 "$OUT_DIR/$(basename "$src")"
    done
fi

src_bytes=0; out_bytes=0
for src in "${SRCS[@]}"; do
    out="$OUT_DIR/$(basename "$src")"
    [ -s "$out" ] || { echo "[web-voice] MISSING or EMPTY output for $src — aborting" >&2; exit 3; }
    src_bytes=$(( src_bytes + $(stat -c%s "$src") ))
    out_bytes=$(( out_bytes + $(stat -c%s "$out") ))
done
OUT_N=$(find "$OUT_DIR" -name '*.ogg' | wc -l)
[ "$OUT_N" -eq "$TOTAL" ] || { echo "[web-voice] tier holds ${OUT_N} clips, masters ${TOTAL} — aborting" >&2; exit 3; }

run_gates() {
    # ── GATE 1: DECODED LENGTH MATCHES THE MASTER (the music tier's gate, reused) ─────────────────
    # A truncated ogg decodes with exit 0 and no stderr; this compares full decoded length against
    # the master's, and it runs on the cache-restore path too, above the cache write.
    "$(dirname "$0")/check_audio_decodes.sh" "$OUT_DIR" "$SRC_DIR" || {
        echo "[web-voice] tier failed the decode gate — NOT caching, NOT publishing" >&2
        _drop_cached
        exit 4
    }

    # ── GATE 2: EVERY CLIP DECODES WITH AN EMPTY STDERR ──────────────────────────────────────────
    # Stricter than gate 1, and specific to what this encode was measured to do: 11-13 of 211 clips
    # at 32k/48 kbps and 48k/48 kbps carry non-monotonic granule positions that decode "fine" (exit 0,
    # length within tolerance) while ffmpeg complains. The masters and both 24 kHz settings have zero.
    # A clean master that encodes dirty is this tool's defect, so it refuses the tier rather than ship it.
    _dirty=0
    for out in "$OUT_DIR"/*.ogg; do
        _err="$(ffmpeg -nostdin -v error -i "$out" -f null - 2>&1 || echo "EXIT $?")"
        if [ -n "$_err" ]; then
            _dirty=$(( _dirty + 1 ))
            if [ "$_dirty" -le 5 ]; then
                echo "[web-voice]   dirty decode: $(basename "$out") :: ${_err:0:140}" >&2
            fi
        fi
    done
    if [ "$_dirty" -gt 0 ]; then
        echo "[web-voice] ⛔ BLOCKED: ${_dirty}/${TOTAL} clip(s) decode with warnings at ${KBPS}k/${AR} Hz." >&2
        echo "[web-voice]   The masters decode clean, so the ENCODE introduced it. Pick another setting" >&2
        echo "[web-voice]   (both 24 kHz settings measured 0/211) — NOT caching, NOT publishing." >&2
        _drop_cached
        exit 4
    fi
}

if [ "$_VERIFIED" -eq 1 ]; then
    echo "[audio-decode] not repeated: ${TOTAL} clip(s) match the sha256 recorded when this tier passed both gates ($(date -r "$_VOUCH" +%F))"
else
    run_gates
fi

if [ ! -d "$_CACHE_DIR" ]; then
    mkdir -p "$_CACHE_DIR" && cp -a "$OUT_DIR/." "$_CACHE_DIR/" \
        && echo "[web-voice] cached this tier for the next build" \
        || echo "[web-voice] note: could not write the cache — this run is unaffected" >&2
    # Bound the disk: three newest VOICE tiers, never touching music's `<N>k_*` entries.
    ls -1dt "${_CACHE_ROOT}/voice_"* 2>/dev/null | tail -n +4 | while read -r _old; do
        rm -rf "$_old" && echo "[web-voice] pruned an older cached voice tier: $(basename "$_old")"
    done
fi
# From OUT_DIR, the bytes the gates judged: a short copy into the cache then fails its next restore.
if [ "$_VERIFIED" -eq 0 ] && [ -d "$_CACHE_DIR" ]; then
    _sums "$_VOUCH.part" && mv "$_VOUCH.part" "$_VOUCH" \
        || { rm -f "$_VOUCH.part"; echo "[web-voice] note: could not record the check — the next run decodes again" >&2; }
fi

python3 - "$src_bytes" "$out_bytes" "$TOTAL" <<'EOF'
import sys
s, o, n = (int(x) for x in sys.argv[1:4])
print(f"[web-voice] {n} clips: masters {s/1e6:.2f} MB -> tier {o/1e6:.2f} MB "
      f"({o/n/1e3:.1f} KB/clip, saves {(s-o)/1e6:.2f} MB)")
EOF
echo "$OUT_DIR"
