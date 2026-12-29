#!/usr/bin/env bash
# make_web_solo.sh KBPS STAGE — encode assets/audio/music_solo/*.ogg into STAGE exactly like make_web_audio.sh does the beds.
#
# A solo file is its song again, whole, with the solos lifted. The game plays both on one clock and crossfades,
# so the pair must have the same length and loop, in the masters AND after encoding, or they part at the first wrap.
# make_web_stage.sh runs this after swapping the beds; web and Android both build from that stage.
#
# Exit 0 every solo is staged and matches its bed · 4 a pair does not match, or a solo has no bed · 2 cannot check.
#   tools/make_web_solo.sh --masters     every committed pair, nothing encoded; the fold gate runs this before a tag
#   tools/make_web_solo.sh --encoded     the same, then each pair encoded once at the web rate deploy_web.sh names, into a folder it removes
#   tools/make_web_solo.sh --selftest
set -euo pipefail
die() { local c="$1"; shift; echo "[solo] BLOCKED: $*" >&2; exit "$c"; }

# Samples in the stream, its rate and its channels, as ffprobe reads them. Empty means unreadable.
shape() { ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate,channels,duration_ts -of csv=p=0 "$1" || true; }
# Godot reads 0 and 0.0 as one number and writes either; as text they differ, which held .939's web build back.
loop_of() { command grep -E '^(loop|loop_offset|bpm|beat_count|bar_beats)=' "$1" | sed -E 's/^([a-z_]+=-?[0-9]+)\.0+$/\1/' || true; }

if [ "${1:-}" = "--selftest" ]; then
    cd "$(cd "$(dirname "$0")/.." && pwd)"
    ME="$PWD/tools/make_web_solo.sh"; mkdir -p tmp
    T="$(mktemp -d "$PWD/tmp/solo_selftest.XXXXXX")"; trap 'rm -rf "$T"' EXIT
    fails=0
    ok() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (got '$2', want '$3')"; fails=$((fails+1)); fi; }
    tone() { ffmpeg -v error -y -f lavfi -i "sine=frequency=$2:sample_rate=44100:duration=$3" -ac 1 -c:a libvorbis -b:a 96k "$1"; }
    params() { printf '[params]\n\nloop=%s\nloop_offset=%s\n' "$2" "$3" > "$1.import"; }
    # A project with one bed, its solo, and a stage whose bed is already the encoded one.
    mk() {
        mkdir -p "$1/tools" "$1/assets/audio/music" "$1/assets/audio/music_solo" "$1/stage/assets/audio/music" "$1/stage/assets/audio/music_solo"
        cp "$ME" "$1/tools/"
        tone "$1/assets/audio/music/a.ogg" 440 3.3; tone "$1/assets/audio/music_solo/a.ogg" 660 3.3
        params "$1/assets/audio/music/a.ogg" true 0; params "$1/assets/audio/music_solo/a.ogg" true 0
        cp "$1/assets/audio/music_solo/a.ogg" "$1/stage/assets/audio/music_solo/"
        ffmpeg -v error -y -i "$1/assets/audio/music/a.ogg" -c:a libvorbis -b:a 48k -ac 1 "$1/stage/assets/audio/music/a.ogg"
    }
    go() { ( cd "$1" && bash tools/make_web_solo.sh "${2:-48}" stage > out 2>&1 ) && echo 0 || echo $?; }
    masters() { ( cd "$1" && bash tools/make_web_solo.sh --masters > out 2>&1 ) && echo 0 || echo $?; }
    says() { if command grep -q "$2" "$1/out"; then echo yes; else echo no; fi; }
    mk "$T/good"; before="$(md5sum < "$T/good/assets/audio/music_solo/a.ogg")"
    ok "a matching pair is staged" "$(go "$T/good")" 0
    ok "...smaller than its master" "$([ "$(stat -c%s "$T/good/stage/assets/audio/music_solo/a.ogg")" -lt "$(stat -c%s "$T/good/assets/audio/music_solo/a.ogg")" ] && echo yes)" yes
    ok "...as long as the staged bed" "$(shape "$T/good/stage/assets/audio/music_solo/a.ogg")" "$(shape "$T/good/stage/assets/audio/music/a.ogg")"
    ok "...and the master is untouched" "$(md5sum < "$T/good/assets/audio/music_solo/a.ogg")" "$before"
    mk "$T/len"; tone "$T/len/assets/audio/music_solo/a.ogg" 660 3.301
    ok "a solo 1 ms longer than its song is refused" "$(go "$T/len") $(says "$T/len" 'do not match')" "4 yes"
    mk "$T/loop"; params "$T/loop/assets/audio/music_solo/a.ogg" false 0
    ok "a solo that loops differently is refused" "$(go "$T/loop") $(says "$T/loop" 'loop differently')" "4 yes"
    mk "$T/off"; params "$T/off/assets/audio/music_solo/a.ogg" true 1.5
    ok "...or from another point" "$(go "$T/off")" 4
    mk "$T/zero"; params "$T/zero/assets/audio/music/a.ogg" true 0.0
    ok "0 and 0.0 are the same loop point" "$(go "$T/zero")" 0
    mk "$T/half"; params "$T/half/assets/audio/music/a.ogg" true 1; params "$T/half/assets/audio/music_solo/a.ogg" true 1.05
    ok "...but 1 and 1.05 are not" "$(go "$T/half")" 4
    mk "$T/mast"; ok "--masters passes a good pair" "$(masters "$T/mast")" 0
    ok "...and stages nothing" "$(cmp -s "$T/mast/assets/audio/music_solo/a.ogg" "$T/mast/stage/assets/audio/music_solo/a.ogg" && echo same)" same
    params "$T/mast/assets/audio/music_solo/a.ogg" false 0; ok "--masters refuses a bad one" "$(masters "$T/mast")" 4
    mk "$T/noimp"; rm "$T/noimp/assets/audio/music_solo/a.ogg.import"
    ok "a solo with no import settings is refused" "$(go "$T/noimp") $(says "$T/noimp" 'no .import')" "4 yes"
    mk "$T/orphan"; mv "$T/orphan/assets/audio/music_solo/a.ogg" "$T/orphan/assets/audio/music_solo/b.ogg"
    ok "a solo with no song is refused" "$(go "$T/orphan") $(says "$T/orphan" 'no song')" "4 yes"
    mk "$T/bed"; tone "$T/bed/stage/assets/audio/music/a.ogg" 440 3.2
    ok "a staged bed of another length is refused" "$(go "$T/bed") $(says "$T/bed" 'after encoding')" "4 yes"
    mk "$T/junk"; echo junk > "$T/junk/assets/audio/music_solo/a.ogg"
    ok "an unreadable solo is refused" "$(go "$T/junk")" 4
    mk "$T/empty"; rm "$T/empty/assets/audio/music_solo/"*
    ok "a solo folder with nothing in it is refused" "$(go "$T/empty")" 2
    if [ "$(stat -c%s assets/audio/music_solo/battle_imp.ogg 2>/dev/null || echo 0)" -gt 10000 ]; then  # absent or an LFS pointer: nothing to encode
        mk "$T/jit"; for d in music music_solo; do cp "assets/audio/$d/battle_imp.ogg" "$T/jit/assets/audio/$d/a.ogg"; done
        ffmpeg -v error -y -i "$T/jit/assets/audio/music/a.ogg" -map 0:a:0 -vn -c:a libvorbis -b:a 32k -ac 1 -map_metadata -1 "$T/jit/stage/assets/audio/music/a.ogg"
        ok "a master with jittery page times still matches its song" "$(go "$T/jit" 32)" 0
    fi
    enc() { ( cd "$1" && bash tools/make_web_solo.sh --encoded > out 2>&1 ) && echo 0 || echo $?; }
    mk "$T/enc"; echo 'WEB_AUDIO_KBPS="${WEB_AUDIO_KBPS:-24}"' > "$T/enc/tools/deploy_web.sh"
    ok "--encoded passes a good pair at the rate deploy_web.sh names" "$(enc "$T/enc") $(says "$T/enc" 'encoded at 24 kbps')" "0 yes"
    ok "...and leaves nothing behind" "$(ls "$T/enc/tmp" | wc -l)" 0
    mk "$T/enl"; echo 'WEB_AUDIO_KBPS="${WEB_AUDIO_KBPS:-24}"' > "$T/enl/tools/deploy_web.sh"; tone "$T/enl/assets/audio/music_solo/a.ogg" 660 3.301
    ok "--encoded refuses a pair of two lengths" "$(enc "$T/enl")" 4
    mk "$T/enr"; ok "--encoded refuses to guess the rate" "$(enc "$T/enr")" 2
    mk "$T/hi"; ok "at 96k the master is copied" "$(go "$T/hi" 96) $(cmp -s "$T/hi/assets/audio/music_solo/a.ogg" "$T/hi/stage/assets/audio/music_solo/a.ogg" && echo same)" "0 same"
    [ "$fails" -eq 0 ] || { echo "SELFTEST FAILED: $fails"; exit 1; }
    echo "selftest: all arms as expected"; exit 0
fi

MASTERS=0; [ "${1:-}" != "--masters" ] || { MASTERS=1; set -- 96 -; }
TRIAL=0
if [ "${1:-}" = "--encoded" ]; then
    # The imp's masters matched and their 32k encodes did not (24k, the web rate, was fine). --masters cannot see that; the staged build says it an hour in.
    RATE="${2:-$(sed -nE 's/^WEB_AUDIO_KBPS="\$\{WEB_AUDIO_KBPS:-([0-9]+)\}".*/\1/p' tools/deploy_web.sh 2>/dev/null | head -1)}"
    [ -n "$RATE" ] || die 2 "tools/deploy_web.sh names no WEB_AUDIO_KBPS"
    mkdir -p tmp; TRIAL=1; T="$(mktemp -d "$PWD/tmp/solo_encoded.XXXXXX")"; trap 'rm -rf "$T"' EXIT; set -- "$RATE" "$T"
fi
[ $# -eq 2 ] || die 2 "usage: tools/make_web_solo.sh KBPS STAGE | --masters | --encoded [KBPS]"
KBPS="$1"; STAGE="$2"; SRC=assets/audio/music_solo; BEDS=assets/audio/music
case "$KBPS" in ''|*[!0-9]*) die 2 "kbps must be an integer, got '$KBPS'" ;; esac
for t in ffmpeg ffprobe; do command -v "$t" >/dev/null || die 2 "$t not found"; done
mapfile -t SOLOS < <(find "$SRC" -name '*.ogg' | sort)
[ ${#SOLOS[@]} -gt 0 ] || die 2 "$SRC holds no .ogg; remove the folder if no song has solos"
AR=(); [ "$KBPS" -ge 32 ] || AR=(-ar 22050)   # as make_web_audio.sh: libvorbis has no 24k encoder at 44.1 kHz
[ "$MASTERS" -eq 1 ] || mkdir -p "$STAGE/$SRC"
for f in "${SOLOS[@]}"; do
    n="$(basename "$f")"; bed="$BEDS/$n"; out="$STAGE/$SRC/$n"
    [ -f "$bed" ] || die 4 "$f has no song at $bed"
    a="$(shape "$f")"; b="$(shape "$bed")"
    [ -n "$a" ] && [ "$a" = "$b" ] || die 4 "$n: solo and song do not match (rate,channels,samples: '$a' against '$b')"
    [ -f "$f.import" ] && [ -f "$bed.import" ] || die 4 "$n: no .import beside the solo or its song"
    [ "$(loop_of "$f.import")" = "$(loop_of "$bed.import")" ] || die 4 "$n: solo and song loop differently (.import)"
    [ "$MASTERS" -eq 0 ] || continue
    if [ "$TRIAL" -eq 1 ]; then  # the song as make_web_audio.sh encodes it
        mkdir -p "$STAGE/$BEDS"
        if [ "$KBPS" -ge 96 ]; then cp -f -- "$bed" "$STAGE/$bed"
        else ffmpeg -v error -y -i "$bed" -map 0:a:0 -vn -c:a libvorbis -b:a "${KBPS}k" -ac 1 "${AR[@]}" -map_metadata -1 "$STAGE/$bed" </dev/null; fi
    fi
    # asetpts=N counts the samples afresh: an ogg's own page times jitter, and the imp's solo came out 192 samples longer than its song.
    if [ "$KBPS" -ge 96 ]; then cp -f -- "$f" "$out"
    else ffmpeg -v error -y -i "$f" -map 0:a:0 -vn -af "asettb=1/sr,asetpts=N" -c:a libvorbis -b:a "${KBPS}k" -ac 1 "${AR[@]}" -map_metadata -1 "$out" </dev/null; fi
    a="$(shape "$out")"; b="$(shape "$STAGE/$bed")"
    [ -n "$a" ] && [ "$a" = "$b" ] || die 4 "$n: solo and song do not match after encoding ('$a' against '$b')"
    echo "[solo]     $n @ ${KBPS} kbps, $(stat -c%s "$out") B, same shape as its song ($a)"
done
[ "$MASTERS" -eq 0 ] || { echo "[solo] ${#SOLOS[@]} solo master(s) match their songs"; exit 0; }
[ "$TRIAL" -eq 0 ] || { echo "[solo] ${#SOLOS[@]} pair(s) still match when encoded at ${KBPS} kbps"; exit 0; }
echo "[solo] ${#SOLOS[@]} solo file(s) staged"
