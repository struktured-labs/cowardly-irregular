#!/usr/bin/env bash
# deploy_desktop.sh — build, verify and (only when explicitly told) publish a
# native DESKTOP build. Platform comes from $PLAT; tools/deploy_linux.sh and
# tools/deploy_windows.sh are thin wrappers that set it.
#
# WHY LINUX IS FIRST-CLASS HERE
#   It is struktured's own platform and his dev cycle. Not a market tier — the
#   build he actually plays. Web stays the portability/collaboration channel
#   (phone, laptops, friends, and the artist's sprite review). Windows is a real
#   target because most players are on it; macOS is NOT wired in here because it
#   cannot be boot-gated from this box (see docs/DEPLOYMENT_PLATFORMS.md).
#
# HOW THIS DIFFERS FROM deploy_web.sh
#   * No pck size gate. That limit is itch's HTML5 *embed* cap; a downloadable
#     build is not subject to it. A 300+ MB desktop binary is unremarkable.
#   * A BOOT gate instead of a render/WASM smoke. The exported binary is run
#     headless and must reach the title screen. Web cannot do this; desktop can,
#     and it is the cheapest possible proof the artifact is not merely large.
#     Windows gets the identical assertion via wine, so it is not a blind ship.
#   * Gating is delegated to tools/gate.sh rather than re-rolled. deploy_web.sh
#     used to decide "did the suite pass?" by counting lines containing
#     [Failed], which is 2x failing ASSERTS — a quantity GUT never prints — and
#     which reads 0 for a suite that CRASHED or ran nothing. Measured: point that
#     command at a nonexistent -gdir and you get exit 0, zero [Failed], zero
#     Totals blocks, and the gate passes straight into a publish. Never re-roll a
#     weaker copy of a checker that already exists.
#
# PUBLISHING IS OPT-IN, BY CONSTRUCTION
#   Standing rule: never push to itch.io without explicit per-deploy approval
#   from struktured. This script therefore BUILDS AND VERIFIES by default and
#   refuses to publish unless --publish is passed. Forgetting the flag cannot
#   ship anything; that is the intended asymmetry.
#
# Usage:
#   tools/deploy_linux.sh                      build + verify only  (default)
#   tools/deploy_linux.sh --publish [version]  build + verify + butler push
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(cd "$(dirname "$0")/.." && pwd)"

PUBLISH=0
[ "${1:-}" = "--publish" ] && { PUBLISH=1; shift; }

# ── platform table ───────────────────────────────────────────────────────────
# One implementation, N platforms. deploy_linux.sh and deploy_windows.sh are
# thin wrappers over this file. NOT a copy each: gate 0b alone has taken four
# correctness fixes (overwrite coverage, a duplicate `trap` that silently
# disarmed the drift report, one-sided enumeration blind to file creation, and a
# partial-snapshot control). A forked copy would have to re-earn every one, and
# would not — that is how deploy_web.sh's gate 1 stayed vacuous while this file
# was being hardened.
#
# BOOT_RUNNER is the whole reason Windows is shippable from a Linux box: wine
# runs the exported .exe headless, so Windows gets the SAME positive-marker boot
# assertion Linux does. A platform with no runner has no boot gate and must not
# be published from here — see macOS in docs/DEPLOYMENT_PLATFORMS.md.
PLAT="${PLAT:-linux}"
case "$PLAT" in
  linux)
    PRESET="Linux";           OUT_DIR="build/linux"
    ARTIFACT="cowardly-irregular.x86_64"; CHANNEL="linux";  BOOT_RUNNER=() ;;
  windows)
    PRESET="Windows Desktop"; OUT_DIR="build/windows"
    ARTIFACT="cowardly-irregular.exe";    CHANNEL="windows"; BOOT_RUNNER=(wine) ;;
  *)
    echo "[deploy] unknown platform '$PLAT' (linux|windows)" >&2; exit 2 ;;
esac
# NO PIPE, deliberately. `git tag --sort=-creatordate | head -1` dies here:
# `head` closes the pipe after one line, `git tag` keeps writing into it and takes
# SIGPIPE, and `set -o pipefail` makes 141 the status of the whole pipeline — fatal
# under `set -e`, at the very first statement, BEFORE any echo. The symptom is an
# empty log and exit 141, which reads like nothing ran, because nothing did.
# Measured here: 507 tags emit 7453 bytes and it failed 20/20. It is buffer-bound,
# so it was silent while the repo had fewer tags and became reliable as they piled
# up — the same producer-speed pipe class the fleet hit in `comm` tonight.
# deploy_web.sh already carries this fix; I copied its pre-fix shape.
VERSION="${1:-$(git for-each-ref --sort=-creatordate --count=1 --format='%(refname:short)' refs/tags)}"

# ── version identity ─────────────────────────────────────────────────────────
# The label this build publishes under and the version it will SHOW A PLAYER must agree.
# v3.33.247-alpha shipped to all three channels on 2026-09-09 with Version.gd still reading
# 3.33.246-alpha — a tools-only re-cut whose semver bump was missed. Nothing in this chain
# looked, so it published three times. The fold's test_version_display_regression protects
# the REPOSITORY at merge time; this protects the PUBLISH, and a tag can be cut and pushed
# between those two moments — which is exactly what happened.
#
# First gate deliberately: it costs milliseconds and the alternative is finding out after a
# 15-minute build, or not at all. Blocks on mismatch AND on any failure to read the version;
# an unreadable version is never a matching one.
if [ -x tools/check_version_matches_tag.sh ]; then
    ./tools/check_version_matches_tag.sh "$VERSION" || exit 5
else
    echo "BLOCKED: tools/check_version_matches_tag.sh missing — refusing to publish a label" >&2
    echo "        nothing has checked against the build's own version string." >&2
    exit 5
fi

# THE VERSION LABEL DOES NOT IDENTIFY THE BUILD, AND UNTIL NOW NOTHING DID.
# This script EXPORTS THE WORKING TREE. The tag is a string passed to --userversion; it
# is never checked out. So the tag and the bits can be arbitrarily far apart, and the
# published label reads as if it were the built commit.
#
# Measured on the 2026-08-05 Linux publish, which is live right now:
#   userversion shown on itch   v3.33.205-alpha   -> a 2026-07-25 commit, 740 behind main
#   the tree actually exported  6dd69779          -> 2026-08-05 06:43, 146 behind main
# The label overstates the build's age by 594 commits. Nobody could have told which
# number was real from anything itch displays, and I quoted the wrong one to struktured
# for a day — from the tag, because that is what the deploy prints.
#
# So publish the built SHA alongside the tag. `+` is semver build metadata and butler
# takes the string verbatim. `-dirty` when the tree has uncommitted changes, because an
# export of a dirty tree is not reproducible from any SHA and saying so is the point.
# Was two lines computing this locally. `git rev-parse --short` picks the shortest length
# unambiguous AT THAT MOMENT, so two channels of ONE publish disagreed (v3.33.312-alpha:
# +befbe408 vs +befbe4083). publish_all fixes the label once and exports it; standalone runs
# still derive their own, which is what keeps the recovery path in publish_all.sh:281 working.
_BUILD_SHA_TOOL="$(cd "$(dirname "$0")" && pwd)/build_sha.sh"
[ -x "$_BUILD_SHA_TOOL" ] || {
    echo "BLOCKED: ${_BUILD_SHA_TOOL} missing or not executable — refusing to guess a version label." >&2
    exit 2; }
BUILD_SHA="$("$_BUILD_SHA_TOOL")" || {
    echo "BLOCKED: could not determine a build label." >&2; exit 2; }
USERVERSION="${VERSION}+${BUILD_SHA}"

ITCH_TARGET="struktured/cowardly-irregular:${CHANNEL}"
BIN="${OUT_DIR}/${ARTIFACT}"
# Overridable so the post-push confirmation path is testable without touching itch.
BUTLER_BIN="${BUTLER_BIN:-$(command -v butler || echo ./butler-bin/butler)}"

mkdir -p tmp "$OUT_DIR"
echo "[${PLAT}] target ${VERSION}  publish=${PUBLISH}"

# ⚠️ WHY THESE RUN BACKGROUNDED + `wait` RATHER THAN IN THE FOREGROUND.
# bash DEFERS a signal trap until the current foreground command finishes.
# Measured: TERM during a foreground `sleep 8` -> handler ran 8s later; the same
# work backgrounded with `wait` -> handler ran in 1s. Gate 1 is a 9-11 minute
# suite, so a foreground kill would leave the export dir clobbered for the whole
# remaining run. Trapping the signal is only half the fix; being interruptible is
# the other half.
#
# `EC=0; wait $! || EC=$?` and not `cmd; EC=$?`: under `set -e` a failing command
# exits the script BEFORE its status can be read, so every "BLOCKED: ..." message
# below was unreachable on the exact failure it describes. The deploy still failed
# safely (non-zero), it just never said why.

# ── marker staleness guard ──────────────────────────────────────────────────
# Gates 3 and 3b assert a literal log line. That is a positive marker, which is
# right — but it is also a coincidental-value pin: change the log line and the
# gate goes RED on a correct build, and whoever hits it edits the string. That
# is how the WEB gate spent three days blocked on a hardcoded menu row index
# (2026-07-27 -> 2026-07-30) while reporting "failed to boot in chromium" for a
# build that booted perfectly.
#
# So before believing a missing marker means a broken build, check the marker
# still EXISTS in src/. If it doesn't, the gate is stale and says so, rather
# than blaming the artifact. This is the expiry condition a comment can't be.
_require_marker_live() {
    grep -rqF "$1" src/ && return 0
    echo "[${PLAT}] BLOCKED: gate marker '$1' no longer exists in src/." >&2
    echo "        This gate is STALE — the game changed its log line. The build is" >&2
    echo "        NOT necessarily broken. Re-derive the marker before touching it," >&2
    echo "        and do not simply edit the string until it passes." >&2
    exit 3
}

# ── gate 0: import prewarm ───────────────────────────────────────────────────
# A fresh worktree has no .godot cache, so res:// paths resolve to nothing while
# the files sit right there on disk. A test run in that state exits 0 having run
# NOTHING, which is indistinguishable from success. Cheap and idempotent once warm.
echo "[${PLAT}] gate 0/4: import prewarm"
# SANDBOXED. `--import` is EDITOR-CLASS: it resolves user:// by application name and writes
# .recovery_mode_lock into whichever profile is active. Measured 2026-09-16 on struktured's live
# profile — a lock stamped 10:40, the minute this line ran during the .358 publish.
# The import CACHE lives in res://.godot, in the project, so relocating the data root costs the
# prewarm nothing; deploy_web.sh:140 has done exactly this since 2026-09-07 with the arms to
# prove the prewarm's purpose survives.
mkdir -p tmp/prewarm_xdg
# ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
# never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
# and it speaks on the passing arm too — see that file's header for the measurements (uutils
# timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
XDG_DATA_HOME="$PWD/tmp/prewarm_xdg" ./tools/bounded_godot.sh \
    --label "${PLAT} import" --budget "${DEPLOY_IMPORT_BUDGET:-1800}" --log "tmp/${PLAT}_import.log" -- \
    godot --headless --audio-driver Dummy --import --quit &
EC=0; wait $! || EC=$?
test $EC -ne 124 || { echo "[${PLAT}] BLOCKED: no verdict on the import (see above). Nothing was judged." >&2
                      echo "        Raise it with DEPLOY_IMPORT_BUDGET=<seconds> if the box is genuinely slow." >&2
                      echo "        The import cache is now PARTIAL — the next run re-imports, but do not" >&2
                      echo "        treat this tree as gated until one finishes." >&2; exit 1; }
test $EC -eq 0 || { echo "[${PLAT}] BLOCKED: asset import failed — see tmp/${PLAT}_import.log" >&2; exit 1; }

# ── gate 0b: protect the player's exported scripts ──────────────────────────
# The suite DELETES user://script_exports/. Verified with a canary against
# origin/main: plant a file no test knows about, run the share suite, it is gone.
# Since gate 1 runs the suite, a deploy destroys any autobattle script struktured
# has exported from the grid editor — the storage for a shipped pillar.
#
# The upstream fix (a per-process export dir) exists on a branch and is not merged.
# This does NOT wait for it: a publish path must not be able to eat player data
# regardless of what another lane has folded.
#
# Snapshot/restore rather than refuse-to-run, because refusing would make the
# deploy un-runnable whenever the directory is non-empty, and the directory is
# non-empty precisely when there is something worth protecting.
#
# Why a snapshot is the only safe option and not merely the tidy one: tests and
# players write the SAME FILENAMES to this directory — a test writes
# autogrind_rules.json, and so does the game. So a clobbered export cannot be
# detected after the fact, let alone recovered. There is no "is this mine?" check
# available, which is why the answer is to copy first and ask nothing.
USERDATA="${HOME}/.local/share/godot/app_userdata/Cowardly Irregular"
# SNAPSHOT BROAD, RESTORE NARROW, REPORT THE REST.
#
# The census predicate that settled the fleet's audit asked "does any test write
# to the EXPORT dir" — so it could not see user://autogrind/, which is 13 days
# older than script_exports/ and had all three of its files rewritten during a
# test window. Content there turned out intact (an internal 07-14 timestamp
# inside a file written at 23:05 proves re-serialization, not replacement), but
# the check never covered it and neither did this gate.
#
# Widening the SNAPSHOT is free insurance: the whole profile is well under a MiB.
# Widening the RESTORE is NOT free and is deliberately not done. struktured may
# be playing while a deploy runs — a .recovery_mode_lock appeared mid-window
# tonight — and blanket-restoring user:// would revert live progress made during
# the deploy. That trades a silent overwrite for a silent rollback, which is
# worse: the overwrite hits data a test also writes, the rollback hits anything.
#
# So: copy everything, put back only the paths TESTS write and the player does
# not continuously write, and for the remainder report what changed so a loss is
# detectable rather than either silently kept or silently reverted.
#
# user://autogrind/ IS NOT RESTORED — but NOT for the reason I first wrote here.
#
# ⚠️ MY ORIGINAL JUSTIFICATION WAS FALSE. It read: "tests CANNOT write there —
# every save path in AutogrindSystem.gd opens with `if _test_disable_persistence:
# return`, set by 24 test files." Every clause is individually true and the
# conclusion does not follow. The guard is present in every WRITER; that says
# nothing about whether every CALLER sets the flag. cowir-autogrind measured it
# (2026-08-06): 48 tests touch AutogrindSystem, 19 do not set the flag, and 4 of
# those reach a write path. I counted the files that DO set it and generalised to
# the ones that don't — a correct count of the wrong predicate, again.
#
# THE DECISION IS UNCHANGED; ONLY ITS BASIS IS. Both writers are real:
#   * the GAME writes here live — restoring would revert an in-progress session
#   * the SUITE writes here too, and gate 1 above runs the full suite, so THIS
#     SCRIPT is one of the writers it is reporting drift for
# Neither restore nor keep is safe, so we do the third thing: report it, name
# both possible authors, and keep the pre-image. The snapshot is taken at gate 0b
# BEFORE gate 1, so it is a genuine pre-suite copy — which is why it can serve as
# an independent restore source (verified 2026-08-06: my Aug-5 snapshot and
# cowir-autogrind's separate restore agree at b5bfef1c).
#
# The generalisable rule survives intact and is what I got wrong: a path may be
# put back only if ONLY tests write it. That must be established by driving the
# tests, not inferred from a guard's presence in the writer.
FULL_SNAP="tmp/userdata_snapshot"
# ⛔ EMPTY SINCE 2026-10-31 — script_exports is REPORTED now, like everything else, never restored.
# It was restored because gate 1 ran the suite against his live user://, and two tests delete or
# overwrite user://script_exports (see the note that used to sit in _restore_exports). That premise
# is gone: gate 1 now SKIPS on a gated tag, or runs SANDBOXED under XDG_DATA_HOME=tmp/gate_xdg, so no
# test reaches his profile. The restore had become an unconditional `cp -a` INTO his live profile
# at the end of every desktop deploy, protecting against nothing — and rolling back any autobattle
# script he exported while the deploy ran (cowir-adhoc 20440: .747's postlive counted those 4 ctime
# hits as expected). Detection, never reversion, now holds for every path.
RESTORE_PATHS=()
# Paths excluded from the DRIFT REPORT (not from the snapshot — they are still
# copied, they just don't get reported). Engine logs only.
#
# user://logs/ gets a fresh file on EVERY native godot invocation, and a deploy
# makes three (import, suite, export). So it would drift on every single run,
# unconditionally. A report that always fires is a report nobody reads, and the
# whole point of this one is that "drift: none" carries information. Excluding a
# guaranteed-noisy path is what keeps the remaining lines meaningful.
#
# Deliberately narrow: ONLY logs. Anything under saves/ or autogrind/ still
# reports, because those are the paths where a change might be his.
DRIFT_IGNORE=(logs)
# _restore_exports() is gone (2026-10-31): see RESTORE_PATHS. Nothing this script runs can write his
# script_exports any more, so restoring it could only overwrite HIS changes. The pre-deploy copy of
# the whole profile is still taken (FULL_SNAP), and a change to script_exports is now reported below.
# Report-only drift check over everything OUTSIDE RESTORE_PATHS. Detection, never
# reversion — see the RESTORE_PATHS note above for why reverting here is worse.
_report_userdata_drift() {
    [ -d "$FULL_SNAP" ] || return 0
    local rel top a b changed=0
    while IFS= read -r a; do
        rel="${a#"$FULL_SNAP"/}"
        top="${rel%%/*}"
        case " ${RESTORE_PATHS[*]} " in *" $top "*) continue ;; esac
        case " ${DRIFT_IGNORE[*]} " in *" $top "*) continue ;; esac
        b="$USERDATA/$rel"
        if [ ! -e "$b" ] || ! cmp -s "$a" "$b"; then
            changed=$(( changed + 1 ))
            echo "[${PLAT}]   drift: $rel"
        fi
    done < <(find "$FULL_SNAP" -type f | sort)
    # Second pass, from the OTHER side. The loop above walks the SNAPSHOT, so it
    # sees modifications and deletions and is structurally blind to CREATIONS — a
    # file a test invents was never in the snapshot to be iterated over. That is
    # the enumerate-from-one-side hole: a sweep's silence is only as wide as its
    # shape, and this one's shape was "things that already existed."
    while IFS= read -r b; do
        rel="${b#"$USERDATA"/}"
        top="${rel%%/*}"
        case " ${RESTORE_PATHS[*]} " in *" $top "*) continue ;; esac
        case " ${DRIFT_IGNORE[*]} " in *" $top "*) continue ;; esac
        [ -e "$FULL_SNAP/$rel" ] && continue
        changed=$(( changed + 1 ))
        echo "[${PLAT}]   new: $rel"
    done < <(find "$USERDATA" -type f | sort)
    case $changed in
        0) echo "[${PLAT}] userdata drift: none (script_exports included)" ;;
        *) echo "[${PLAT}] NOTE: ${changed} user:// file(s) changed during this deploy." >&2
           # This used to read "if you were playing, that is your own save" — which
           # named the wrong author for autogrind/. Gate 1 runs the full suite and the
           # suite writes user://autogrind/ (cowir-autogrind, 2026-08-06), so THIS
           # SCRIPT is a writer. Attributing its own drift to the player is worse than
           # saying nothing: it invites him to keep a test fixture as if it were a save.
           # Post-C1 (main 4dda6dfb) run_tests.sh carries its own net over
           # script_exports/autogrind/autobattle/input/ + root *.json, restoring them on
           # EXIT INT TERM — verified, including the signal cases this script had to learn.
           # So for a NETTED path (b) now means the suite ALSO died by SIGKILL or its
           # restore failed, which is worth knowing rather than assuming (a).
           # For saves/ and screenshots/ nothing is netted by anyone, deliberately.
           echo "        NOT reverted. TWO possible authors and this report cannot tell" >&2
           echo "        them apart: (a) your live session, or (b) gate 1's test suite —" >&2
           echo "        user:// is ONE path shared by every cowir-* checkout on this" >&2
           echo "        machine. For netted dirs (autogrind/ autobattle/ input/" >&2
           echo "        script_exports/ root *.json) the suite restores its own writes," >&2
           echo "        so drift there points at (a) or at a net that did not run." >&2
           echo "        Pre-deploy copy at ${FULL_SNAP}/ is from BEFORE gate 1, so it is" >&2
           echo "        a true pre-suite pre-image — diff against it before keeping either." >&2 ;;
    esac
}
# ONE trap, both handlers. `trap X EXIT` followed by `trap Y EXIT` does not add a
# second handler — the second REPLACES the first, silently. I wrote both and the
# restore would have won, leaving the drift report defined and never called: a
# handler that looks installed and isn't, which is this evening's whole theme.
# ⚠️ AN EXIT TRAP DOES NOT RUN WHEN THE SHELL IS KILLED. bash runs EXIT on a
# normal exit, on `set -e`, and on `exit N` — but a SIGTERM/SIGINT kills the shell
# outright and the handler never fires. @cowir-story found this in tools/gate.sh
# with physical evidence: FOUR orphaned snapshot dirs in /tmp, three of them 13
# hours old, from gates that were killed and silently never restored. Nobody
# noticed, because a net that fails open is invisible exactly when it matters.
#
# This script had the identical hole. Ctrl-C on a long deploy — or any lane
# killing a stuck gate — would skip both the restore and the drift report, which
# is the worst moment to lose them: an interrupted run is when the suite is most
# likely to have left the export dir mid-write.
#
# _EXIT_DONE makes it idempotent: the signal handler exits, which re-fires the
# EXIT trap, and without the guard the drift report would print twice.
_EXIT_DONE=0
_on_exit() {
    [ "$_EXIT_DONE" = "1" ] && return 0
    _EXIT_DONE=1
    _report_userdata_drift
}
# 128+signo, the conventional status for a signal death.
_on_signal() { echo "[${PLAT}] interrupted — running restore before exiting" >&2; _on_exit; exit $((128 + $1)); }
trap _on_exit EXIT
trap '_on_signal 2'  INT
trap '_on_signal 15' TERM
trap '_on_signal 1'  HUP
if [ -d "$USERDATA" ]; then
    rm -rf "$FULL_SNAP"; mkdir -p "$FULL_SNAP"
    cp -a "$USERDATA/." "$FULL_SNAP/" 2>/dev/null || true
    # POSITIVE CONTROL on the snapshot itself. The cp above suppresses its errors
    # (some godot userdata is unreadable sockets/locks), so a PARTIAL copy would be
    # silent — and every later "drift: none" would inherit that silence and read as
    # a clean deploy. Counting both sides makes the snapshot a measurement rather
    # than a claim: a sweep reporting 0 problems is only meaningful if you have
    # shown the sweep can see anything at all.
    SNAP_N=$(find "$FULL_SNAP" -type f | wc -l)
    LIVE_N=$(find "$USERDATA" -type f | wc -l)
    echo "[${PLAT}] gate 0b: userdata snapshot ${SNAP_N}/${LIVE_N} file(s), $(du -sh "$FULL_SNAP" 2>/dev/null | cut -f1)"
    if [ "$SNAP_N" -ne "$LIVE_N" ]; then
        echo "[${PLAT}] BLOCKED: snapshot captured ${SNAP_N} of ${LIVE_N} user:// files." >&2
        echo "        Refusing to run the suite behind a partial backup — an" >&2
        echo "        uncaptured file cannot be restored and its loss would not" >&2
        echo "        even be reported. Fix the copy, or move the unreadable file." >&2
        exit 1
    fi
fi
# gate 0b used to snapshot script_exports here for _restore_exports; both are gone (see RESTORE_PATHS).
# The EXIT trap is still installed ONCE, above, as _on_exit — do not re-arm it here: a second
# `trap ... EXIT` REPLACES the first and silently disarms the drift report.

# ── gate 1: test suite ───────────────────────────────────────────────────────
# gate.sh checks Totals-present, scripts-run == test files on disk, reports
# tests that asserted NOTHING, and returns a real exit code. Consult it; do not
# parse its output.
# NON-BLOCKING. A pattern that matches nothing means an exclusion silently stopped
# happening — the direction that SHIPS content you meant to drop, and pck size cannot
# see it (bigger reads as "we added content"). Reported, never enforced: a prophylactic
# *.jpg legitimately matches nothing and refusing over it would be worse than the bug.
# ⛔ `|| true` DISCARDED EC 2, AND EC 2 MEANS THE AUDIT COULD NOT RUN. deploy_web.sh fixed
# this on 2026-08-22 and its comment explains why; the same line sat unfixed here. The tool
# exits 2 from SEVEN distinct "the instrument could not measure" conditions -- a missing or
# empty export_presets.cfg, a zero-pattern parse, a partial read -- each of which its own
# source calls "the vacuous-pass shape this script exists to prevent elsewhere". Swallowed by
# `|| true`, the one signal meaning THE AUDIT DID NOT RUN was indistinguishable from a clean
# audit, on the chain that ships linux and windows.
# The NON-BLOCKING part above is correct and stays: EC 0 with findings on stderr does not
# block, because a prophylactic *.jpg legitimately matches nothing. Only EC 2 blocks.
# `|| _PAT_EC=$?` -- see make_web_audio.sh: under `set -e` the `;` form dies on any non-zero
# and never reaches the test below, so the BLOCKED diagnostic could never print.
_PAT_EC=0
./tools/check_exclude_patterns.sh || _PAT_EC=$?
if [ "$_PAT_EC" -eq 2 ]; then
    echo "[${PLAT}] BLOCKED: the exclude-pattern audit could not run (exit 2). Not shipping" >&2
    echo "          on an unaudited exclude_filter — fix the parse or the config first." >&2
    exit 2
fi

# TREE IDENTITY — bind the gate's evidence to the bits that get exported.
#
# THE GAP THIS CLOSES, measured on a real attempt (cowir-main, 2026-08-08, 3 tries):
# this script EXPORTS THE WORKING TREE. Gate 1 reads src/ at time T; gate 2 exports src/
# at T+8min. NOTHING connected the two. A concurrent edit — another lane, a rebase, a fold
# landing, or the same operator editing GameLoop.gd while their own publish chain ran —
# silently changes WHAT SHIPS after the evidence for shipping it was collected.
# "The gate was green" is a claim with no subject unless the subject is recorded.
#
# This is the label-vs-build defect one turn worse. There, the published label failed to
# identify the bits; here the GATE failed to identify them, and the gate is what authorises
# a public push.
#
# Discipline ("publish from a quiescent tree") is what failed three times today with
# `git checkout --`. A mechanism does not need anyone to remember.
_tree_id() { printf '%s %s' "$(git rev-parse HEAD)" "$(git status --porcelain | sort | md5sum | cut -d' ' -f1)"; }
GATE_TREE_ID="$(_tree_id)"

# GATE 1 RUNS AT MOST ONCE PER TAG, AND NEVER AGAINST HIS LIVE user://.
#
# Two changes, both agreed with cowir-main (msgs 8510/8512/8513/8514):
#
#  (a) SKIP when the fold already gated this exact tree. The tag's annotation carries
#      `gated: <40-hex> scripts=N tests=N passing=N failing=0`, and tools/tag_gate_evidence.sh
#      demands POSITIVE PROOF before it will authorise a skip — annotated tag, full-length
#      sha, sha == the tag's own commit, HEAD at the tag, clean tree, corpus count matching
#      disk. Silence, malformation, or a lightweight tag all mean RUN. Read that script's
#      header for why the failure direction is the entire design.
#
#  (b) When it does run, it runs SANDBOXED. Previously each chain re-ran the full
#      1319-script suite against the shared user://, and run_tests.sh's net restores
#      settings.json and autobattle/ there — so a deploy silently reverted any setting or
#      keybind struktured changed while it ran. Measured 2026-09-07: he played 20 minutes
#      (save_98 playtime +1200s) straight through a linux chain. saves/ is excluded from the
#      net so his progress was safe; his SETTINGS were not.
#
# The suite is NOT weakened — it is the same tools/gate.sh with the same exit code. Only its
# user:// moves. Tests that read his real saves self-skip under the sandbox; per cowir-main
# that is the fold's problem to cover, not a reason to keep writing to a live profile.
_SUITE_STAMP="tmp/suite_ok_$(printf '%s' "$GATE_TREE_ID" | md5sum | cut -d' ' -f1)"

echo "[${PLAT}] gate 1/4: test suite"
_EVIDENCE="$(./tools/tag_gate_evidence.sh "${VERSION}" 2>/dev/null)"
# The literal token is required. An empty or unrecognised value falls through to the RUN
# branch, which is why this is a prefix match on SKIP and not a test for a mismatch.
case "${_EVIDENCE}" in
    "VERDICT=SKIP "*)
        echo "[${PLAT}] gate 1: SKIPPED — ${_EVIDENCE#VERDICT=SKIP }"
        ;;
    *)
        if [ -f "$_SUITE_STAMP" ]; then
            # Same tag, same tree, earlier chain in this batch already ran it. The three
            # chains export ONE tree, so a second full run is redundant by construction —
            # this needs no marker and no trust in anyone's claim.
            echo "[${PLAT}] gate 1: already run for this exact tree by an earlier chain ($(cat "$_SUITE_STAMP"))"
        elif [ -x tools/gate.sh ]; then
            [ -n "${_EVIDENCE}" ] && echo "[${PLAT}] gate 1: running the suite — ${_EVIDENCE#VERDICT=RUN }"
            mkdir -p tmp/gate_xdg
            # REAL-SAVE HYDRATION. test_real_saves_hydrate_smoke.gd reads user://saves/, so a
            # fresh sandbox makes it PEND — measured 2026-09-16: empty sandbox
            # "Passing none · Risky/Pending 2", seeded sandbox "Passing 2 · Asserts 124".
            # Every release this lane shipped carried failing=0 over a file that exercised
            # nothing, and no cardinal in that line could say so.
            # The copy is ONE-WAY: the suite mutates what it hydrates; his originals never see it.
            if [ -x tools/seed_gate_saves.sh ]; then
                ./tools/seed_gate_saves.sh "$PWD/tmp/gate_xdg" || {
                    echo "[${PLAT}] BLOCKED: seeding the gate sandbox was REFUSED — see above." >&2
                    exit 2; }
            else
                # ⛔ BLOCK, do not note — see deploy_web.sh for the full reasoning. The desktop
                # chain has no downstream hydration assertion (gate 1c is web-only), so a missing
                # seeder here loses the coverage with nothing else to catch it.
                echo "[${PLAT}] BLOCKED: tools/seed_gate_saves.sh missing — real-save hydration" >&2
                echo "          would PEND, and a pending test reports failing=0." >&2
                exit 2
            fi
            # Budgeted: gate.sh adds no timeout, so without this outer net a WEDGE stops
            # this chain silently instead of redding it. tools/suite_budget.sh derives it from
            # run_tests.sh's own budget + 600 s (a typed 2700 sat below run_tests.sh's 5400 and
            # stopped the .892 publish mid-suite). See deploy_web.sh's _SUITE_BUDGET_S note
            # for the derivation and for the measured proof that the signal reaches
            # run_tests.sh's `trap ... EXIT INT TERM` -- the player-data net lives one level
            # below gate.sh, and a timeout that stranded it would leave his settings and
            # autobattle/ unrestored.
            _SUITE_BUDGET_S="$(./tools/suite_budget.sh)" || { echo "[${PLAT}] BLOCKED: no suite budget (tools/suite_budget.sh said why above)." >&2; exit 2; }
            XDG_DATA_HOME="$PWD/tmp/gate_xdg" timeout "$_SUITE_BUDGET_S" ./tools/gate.sh > tmp/${PLAT}_gate.log 2>&1 &
            EC=0; wait $! || EC=$?
            tail -12 tmp/${PLAT}_gate.log
            if [ "$EC" -eq 124 ]; then
                echo "[${PLAT}] BLOCKED: the suite did not finish within ${_SUITE_BUDGET_S}s — it HUNG, it did not fail." >&2
                echo "          tmp/${PLAT}_gate.log holds whatever it reached before the budget expired." >&2
                exit 1
            fi
            test $EC -eq 0 || { echo "[${PLAT}] BLOCKED: suite gate failed (exit ${EC}) — tmp/${PLAT}_gate.log" >&2; exit 1; }
            echo "${PLAT} $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$_SUITE_STAMP"
        else
            echo "[${PLAT}] BLOCKED: tools/gate.sh missing. Refusing to substitute a weaker check —" >&2
            echo "        a hand-rolled [Failed] count is what let a vacuous run reach a publish." >&2
            exit 1
        fi
        ;;
esac

# ── gate 2: export ───────────────────────────────────────────────────────────
# TREE IDENTITY RE-CHECK — the gate's evidence must describe the bits about to be exported.
# Deliberately BEFORE the export, not before the push: an export from a changed tree has
# already produced an artifact nothing vouches for, and the useful place to stop is before
# the expensive step rather than after it.
GATE_TREE_ID_NOW="$(_tree_id)"
if [ "$GATE_TREE_ID_NOW" != "$GATE_TREE_ID" ]; then
    echo "[${PLAT}] BLOCKED: the working tree CHANGED between the suite gate and the export." >&2
    echo "        at gate 1: ${GATE_TREE_ID}" >&2
    echo "        now:       ${GATE_TREE_ID_NOW}" >&2
    echo "        This script exports the WORKING TREE, so what would ship is not what" >&2
    echo "        gate 1 tested. The suite result is void — it describes a tree that no" >&2
    echo "        longer exists. Causes seen in practice: another lane editing a shared" >&2
    echo "        file, a fold landing on this checkout, a rebase, or concurrent work by" >&2
    echo "        the same operator who launched the deploy." >&2
    echo "        Re-run from a quiescent tree." >&2
    exit 1
fi
echo "[${PLAT}] gate 2/4: export (tree unchanged since gate 1)"
# SANDBOXED, with the export templates symlinked in. This was the LAST deploy invocation writing
# struktured's real profile: v3.33.360-alpha shipped with the boot gate and both imports sandboxed
# and his .recovery_mode_lock still moved 10:40:04 -> 12:22:04, stamped by an export.
# Measured both directions on a real Linux export, 2026-09-16:
#   bare sandbox      "No export template found at <sandbox>/godot/export_templates/4.4.1.stable/..."
#   sandbox + symlink 318,140,832 bytes exported, exit 0, his lock UNCHANGED
# The templates are read-only to an export, so a link is all it takes.
_EXPORT_XDG="$(./tools/export_sandbox.sh "$PWD/tmp/export_xdg")" || {
    echo "[${PLAT}] BLOCKED: could not build the export sandbox — see above." >&2
    exit 2; }
# ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
# never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
# and it speaks on the passing arm too — see that file's header for the measurements (uutils
# timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
XDG_DATA_HOME="$_EXPORT_XDG" ./tools/bounded_godot.sh \
    --label "${PLAT} export" --budget "${DEPLOY_EXPORT_BUDGET:-1800}" --log "tmp/${PLAT}_export.log" -- \
    godot --headless --audio-driver Dummy --export-release "$PRESET" "$BIN" &
EC=0; wait $! || EC=$?
test $EC -ne 124 || { echo "[${PLAT}] BLOCKED: no verdict on the export (see above). ${BIN} may be PARTIAL." >&2
                      echo "        Raise it with DEPLOY_EXPORT_BUDGET=<seconds> if the box is genuinely slow." >&2; exit 2; }
test $EC -eq 0 || { echo "[${PLAT}] BLOCKED: export failed — see tmp/${PLAT}_export.log" >&2; exit 2; }
[ -s "$BIN" ] || { echo "[${PLAT}] BLOCKED: export reported success but produced no binary" >&2; exit 2; }
echo "[${PLAT}] binary: $(( $(stat -c%s "$BIN") / 1048576 )) MiB"

# ── does the binary CONTAIN what the export owed? ───────────────────────────
# Until now this gate checked the exit code and that the binary is non-empty. Neither can see
# content silently dropped: a desktop build that lost every sprite still exits 0 and still has
# a non-empty binary, and there is deliberately no pck size gate here (that limit is itch's
# HTML5 embed cap, irrelevant to a download) — so nothing looked at the payload at all.
# check_exclude_patterns.sh above guards the opposite direction, an exclusion that silently
# stopped matching. This one guards the dropout direction, and the two second each other.
if [ -f tools/check_pck_complete.py ]; then
    if ! python3 tools/check_pck_complete.py . "tmp/${PLAT}_export.log" "$PRESET"; then
        echo "[${PLAT}] BLOCKED: the export is missing content it owed — see above." >&2
        exit 2
    fi
else
    echo "[${PLAT}] BLOCKED: tools/check_pck_complete.py missing. Refusing to ship a binary" >&2
    echo "        whose payload nothing has checked." >&2
    exit 2
fi

# ── does every RAW-BYTES read have bytes to read? ────────────────────────────
# check_pck_complete.py above asks whether the export dropped content it owed. This asks a
# different question of the same payload: an asset can be PRESENT as its imported artifact and
# still be unreadable, because FileAccess.get_file_as_bytes() needs the ORIGINAL file. That is
# how Worlds 2-6 shipped with no overworld map for months while every count looked right.
#
# ⛔ AND THE DESKTOP CHANNELS SHIP NO .pck AT ALL. export_presets.cfg sets
# binary_format/embed_pck=true for Linux and Windows, so the pack is appended to the executable
# and the only .pck on disk belongs to web. The web gate covered ONE of the three channels this
# lane publishes and said nothing about two; this reads the pack out of the binary itself.
# Measured on both real artifacts: 2758 entries in the .x86_64, 2956 in the .exe.
# ⛔ _RAW_TOOLS IS DEFINED HERE BECAUSE GATE 3d BELOW USES IT AND THIS FILE NEVER DEFINED IT.
# Measured on the v3.33.409-alpha publish, the first time either gate ran in a real chain:
#   ./tools/deploy_desktop.sh: line 599: _RAW_TOOLS: unbound variable
# Gate 3c passed (29/29 raw assets, all six overworld maps present) and the chain then died
# under `set -u` on the very next gate, taking the whole publish with it -- 38 tags behind.
# Cause: one block template applied to two files with different preludes. deploy_web.sh defines
# _RAW_TOOLS; this file defined _RAW_CHECK inline and nothing else.
_RAW_TOOLS="$(cd "$(dirname "$0")" && pwd)"
_RAW_CHECK="${_RAW_TOOLS}/check_raw_assets_shipped.py"
_RAW_SELFTEST="${_RAW_TOOLS}/check_raw_assets_shipped_selftest.py"
[ -f "$_RAW_CHECK" ] && [ -f "$_RAW_SELFTEST" ] || {
    echo "[${PLAT}] BLOCKED: check_raw_assets_shipped.py or its selftest is missing -- nothing" >&2
    echo "        would check that a raw-bytes read has bytes to read in this binary." >&2
    exit 2; }
mkdir -p tmp
if ! _ST_OUT="$(python3 "$_RAW_SELFTEST" 2>&1)"; then
    printf '%s\n' "$_ST_OUT" | tail -20 >&2
    echo "[${PLAT}] BLOCKED: check_raw_assets_shipped FAILED ITS OWN ARMS, so its verdict on" >&2
    echo "        this binary would mean nothing. A present guard is not a working one." >&2
    exit 2
fi
if ! python3 "$_RAW_CHECK" "$BIN" --src=src; then
    echo "[${PLAT}] BLOCKED: an asset this build reads as raw bytes is not in the embedded pack." >&2
    echo "        It reads fine in the editor; in THIS binary the call returns empty." >&2
    exit 2
fi

# gate 3b-demo: a normal release must never carry the `demo` feature, which ends the game after World 1.
_DEMO_CHECK="$(cd "$(dirname "$0")" && pwd)/demo_feature.py"
_DEMO_OUT="$(python3 "$_DEMO_CHECK" --selftest 2>&1)" || {
  printf '%s\n' "$_DEMO_OUT" | tail -8 >&2
  echo "[${PLAT}] BLOCKED: tools/demo_feature.py is missing or failed its own selftest." >&2; exit 2; }
python3 "$_DEMO_CHECK" presets && python3 "$_DEMO_CHECK" check "$BIN" no || {
  echo "[${PLAT}] BLOCKED: this is not provably a normal build — see above." >&2; exit 2; }

# gate 3d: the MIRROR of 3c. 3c asks whether a raw-bytes reader has raw bytes; this asks
# whether a load() consumer has an IMPORTED ARTIFACT. The same one-word setting decides both and
# decides them OPPOSITELY -- importer="keep" is REQUIRED for the overworld maps and FATAL for a
# sprite sheet, which returns null from load() and falls back to procedural art. Silent both ways.
# It follows the pointer rather than reading the file table: an imported asset resolves through
# its packed .import, so "is the png in the pack" is the wrong question in both directions.
_LOAD_CHECK="${_RAW_TOOLS}/check_loaded_assets_resolve.py"
_LOAD_SELFTEST="${_RAW_TOOLS}/check_loaded_assets_resolve_selftest.py"
[ -f "$_LOAD_CHECK" ] && [ -f "$_LOAD_SELFTEST" ] || {
  echo "[${PLAT}] BLOCKED: check_loaded_assets_resolve.py or its selftest is missing -- nothing" >&2
  echo "        would check that a loaded asset has an artifact to load." >&2
  exit 2; }
if ! _ST_OUT="$(python3 "$_LOAD_SELFTEST" 2>&1)"; then
  printf '%s\n' "$_ST_OUT" | tail -20 >&2
  echo "[${PLAT}] BLOCKED: check_loaded_assets_resolve FAILED ITS OWN ARMS, so its verdict on this" >&2
  echo "        build would mean nothing. A present guard is not a working one." >&2
  exit 2
fi
if ! python3 "$_LOAD_CHECK" "$BIN" --src=src; then
  echo "[${PLAT}] BLOCKED: an asset this build LOADS has no artifact in the pack." >&2
  echo "        load() returns null and the caller silently falls back." >&2
  exit 2
fi

# ── gate 3: does it actually boot? ───────────────────────────────────────────
# The gate web cannot have. An export can succeed and still produce something
# that dies on startup — a missing autoload, an unresolved class_name, a broken
# manifest entry. Asserting a POSITIVE marker rather than the absence of errors:
# "no errors" is also what an empty log looks like.
echo "[${PLAT}] gate 3/4: boot smoke"
# ⛔ THE TWO BOOT LOGS WERE INDISTINGUISHABLE BY CONTENT. Measured on v3.33.316-alpha's archive:
# both carry "[GAME] Started", both carry a byte-identical "Godot Engine v4.4.1.stable..." banner,
# and neither carries a wine/drive-letter path. The platform identity of this evidence lived
# ENTIRELY IN THE FILENAME. The chain is correct -- `cd build/windows` and the Linux binary is
# not in that directory -- but the Windows boot smoke is the ONLY thing proving the .exe runs at
# all, and if BOOT_RUNNER or ARTIFACT were ever mis-wired the logs would look exactly the same.
# So record the subject INSIDE the log: what was run, and the magic bytes of the thing run.
_ARTID="$(cd "$(dirname "$0")" && pwd)/artifact_identity.sh"
[ -x "$_ARTID" ] || {
    echo "[${PLAT}] BLOCKED: ${_ARTID} missing or not executable — refusing to record an unidentified boot." >&2
    exit 2; }
_RUNNER="${BOOT_RUNNER[*]+${BOOT_RUNNER[*]}}"
[ -n "$_RUNNER" ] || _RUNNER="<native>"
# ⛔ THE BOOT SMOKE RUNS THE GAME. It is the one invocation in this file that boots the whole
# thing against a real profile, and until 2026-09-16 it did so against STRUKTURED'S.
#
# Measured that day, after four desktop publishes: his user://logs/ held five rotations stamped
# 08:53 · 09:11 · 10:00 · 10:35, each three seconds before this gate's own archived boot log for
# .355 · .356 · .357 · .358. Godot keeps exactly five, so every slot held one of these boots and
# none of his own play survived in the ring. That is CLAUDE.md's 2026-07-15 hazard verbatim: a
# crash trace is the one log you cannot regenerate.
#
# WHY NO GREP WOULD HAVE FOUND IT: there is no `godot` on that line. It runs the EXPORTED BINARY
# by path, so every sandbox rule written as `godot <flags>` is blind to it. The axis is what the
# process does to user://, never what the command line looks like.
#
# XDG_DATA_HOME is safe HERE and is NOT safe on the export two gates up: it relocates the whole
# godot data root including ~/.local/share/godot/export_templates, which --export-release needs
# and an exported binary does not. Verified 2026-09-16 with pub358's own linux build: the log
# landed in the sandbox, his five rotations were byte-identical before and after, and the binary
# still reached "[GAME] Started" so the gate's assertion survives the redirect.
_BOOT_XDG="$PWD/tmp/boot_xdg"
mkdir -p "$_BOOT_XDG"
{
    echo "[${PLAT}] boot subject: runner=${_RUNNER} path=${OUT_DIR}/${ARTIFACT}"
    echo "[${PLAT}] boot subject: $("$_ARTID" "${OUT_DIR}/${ARTIFACT}" 2>&1)"
    ( cd "$OUT_DIR" && XDG_DATA_HOME="$_BOOT_XDG" timeout 240 \
        ${BOOT_RUNNER[@]+"${BOOT_RUNNER[@]}"} "./${ARTIFACT}" --headless --quit )
} > "tmp/${PLAT}_boot.log" 2>&1 || true
_require_marker_live "[GAME] Started"
if ! grep -q "\[GAME\] Started" tmp/${PLAT}_boot.log; then
    echo "[${PLAT}] BLOCKED: exported binary did not reach '[GAME] Started'" >&2
    # `|| true` is load-bearing: a diagnostic grep that finds NOTHING exits 1,
    # and under `set -e` that pre-empts the `exit 3` below — so the gate would
    # report 1 instead of 3 exactly when there is no error to print. Caught by a
    # control that asserted the exit CODE, not merely that the gate failed.
    grep -iE "SCRIPT ERROR|Failed to load|Parse Error" tmp/${PLAT}_boot.log | head -5 >&2 || true
    exit 3
fi
BOOT_ERRS=$(grep -icE "SCRIPT ERROR|Failed to load script" tmp/${PLAT}_boot.log || true)
echo "[${PLAT}] booted to title screen · script errors during boot: ${BOOT_ERRS}"
[ "$BOOT_ERRS" = "0" ] || echo "[${PLAT}] WARNING: booted, but with ${BOOT_ERRS} script error(s) — see tmp/${PLAT}_boot.log"

# ── gate 3b: COMBAT smoke, in an isolated profile (linux only) ──────────────
# Gate 3 proves the binary reaches the title screen. It says nothing about the
# battle system — and on 2026-07-30 four BattleManager fixes landed (burn damage,
# blocked-Defer, an empty-party victory guard and a selection guard, the last two
# running on every action of every turn) with no execution in a booted build on
# any platform.
#
# GameLoop._maybe_run_battle_smoke has accepted `--battle-smoke` all along and NOTHING used it
# (the flag is read inside that function; the old `GameLoop.gd:382` pointer drifted onto an
# unrelated line):
# 0 references in tools/, .github/ or CLAUDE.md. It fights a real battle in the
# exported build and writes screenshots.
#
# WHY THIS IS SAFE TO RUN AND GATE 3 IS NOT EXTENDED INSTEAD:
# a desktop binary resolves user:// from $HOME, so redirecting HOME relocates the
# ENTIRE profile. The smoke then plays a real battle against a throwaway
# directory and cannot reach struktured's saves — which is the only reason this
# is allowed to do more than boot. Measured on the first run: his profile held
# 141 files before and 141 after, and all 63 writes landed in the sandbox.
#
# That isolation is ASSERTED below, not trusted. If it ever stops holding, this
# gate must fail rather than quietly play the game against real save data.
if [ "$PLAT" = "linux" ] || [ "$PLAT" = "windows" ]; then
    if ! command -v xvfb-run >/dev/null; then
        # Loudly skipped, never silently: a smoke that does not run must not look
        # like a smoke that passed.
        echo "[${PLAT}] gate 3b: SKIPPED — xvfb-run absent, combat is UNVERIFIED" >&2
    elif [ "$PLAT" = "windows" ] && ! command -v wine >/dev/null; then
        echo "[${PLAT}] gate 3b: SKIPPED — wine absent, combat is UNVERIFIED" >&2
    else
        echo "[${PLAT}] gate 3b: combat smoke (isolated profile)"
        xvfb_guard "[${PLAT}]" || exit 3
        # THE ISOLATOR DIFFERS BY PLATFORM, and that is the whole reason windows was skipped.
        # A linux build resolves user:// from $HOME, so redirecting HOME relocates the profile.
        # A wine build resolves it through %APPDATA% INSIDE THE WINEPREFIX, so HOME redirection
        # is the wrong lever there — a throwaway prefix is the right one, and it is stricter:
        # the sandbox is a whole fake Windows, not just a relocated directory.
        SMOKE_HOME="$(pwd)/tmp/smoke_home"
        rm -rf "$SMOKE_HOME"; mkdir -p "$SMOKE_HOME"
        SMOKE_HOME="$(realpath "$SMOKE_HOME")"   # its own realpath: smoke_redirect_proof.sh compares exact values
        # CONTENT, not a count. The previous baseline was `find | wc -l`, which cannot see a
        # save OVERWRITTEN IN PLACE — the exact shape of a partially-failed HOME redirect,
        # where the game finds an existing profile and rewrites slot files already there.
        # Measured: a slot overwritten in place leaves the count at 2 -> 2, so the old check
        # printed "profile untouched" and published.
        if [ ! -x tools/check_profile_untouched.sh ]; then
            echo "[${PLAT}] BLOCKED: tools/check_profile_untouched.sh missing. Refusing to run" >&2
            echo "        the game against a redirected HOME without a way to prove his saves" >&2
            echo "        survived it." >&2
            exit 3
        fi
        # His LIVE game on his real profile. This used to HOLD the whole desktop channel (.487: his
        # autosave inside the --sig window false-REDs the verify below), which kept linux/windows on
        # .759 for hours while web shipped .760. Now the redirect is proven POSITIVELY by
        # tools/smoke_redirect_proof.sh on every run, exactly as deploy_web.sh does: what the smoke
        # PROCESS carried, that the engine's own log landed in the sandbox, nothing new in his profile.
        # The real-profile signature stays as an ADDITIONAL check whenever his game is NOT up.
        # The relocating variable differs by platform: XDG_DATA_HOME for linux (set explicitly beside
        # HOME, so the proof watches the variable Godot reads first), WINEPREFIX for windows, whose
        # user:// lives inside the prefix. `|| HG=$?` because under set -e a bare `cmd; ec=$?` never
        # reaches its non-zero arm.
        HG=0; HG_OUT="$(./tools/his_game_up.sh 2>&1)" || HG=$?
        if [ ! -x tools/smoke_redirect_proof.sh ]; then
            echo "[${PLAT}] BLOCKED: tools/smoke_redirect_proof.sh missing -- nothing would prove the smoke ran in its sandbox." >&2
            exit 3
        fi
        PROFILE_REL="godot/app_userdata/Cowardly Irregular"
        if [ "$PLAT" = "windows" ]; then SRP_VAR=WINEPREFIX; SRP_SB="$SMOKE_HOME"
        else SRP_VAR=XDG_DATA_HOME; SRP_SB="$SMOKE_HOME/.local/share"; mkdir -p "$SRP_SB"; fi
        export SRP_VAR SRP_MATCH=battle-smoke SRP_WATCH_MAX=960 SRP_REAL_REL="$PROFILE_REL"
        if ! ./tools/smoke_redirect_proof.sh --check-value "$SRP_SB" "$HOME/.local/share"; then
            echo "[${PLAT}] BLOCKED: the smoke sandbox value is not safe to hand to ${SRP_VAR} (see above)." >&2
            exit 3
        fi
        REAL_SIG_BEFORE=""; REAL_N_BEFORE=""
        if [ "$HG" = 1 ]; then
            REAL_SIG_BEFORE="$(./tools/check_profile_untouched.sh --sig "$USERDATA")"
            REAL_N_BEFORE=$(find "$USERDATA" -type f 2>/dev/null | wc -l)
        else
            echo "[${PLAT}] his game is up (his_game_up.sh exit $HG): the real-profile signature is SKIPPED this run;"
            echo "[${PLAT}]   the positive redirect proof decides isolation. $(printf '%s' "$HG_OUT" | head -1)"
        fi
        # .746: his live pad drove a smoke beside his own game; hide host pads like run_tests.sh.
        SMOKE_JAIL=(); if command -v bwrap > /dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then SMOKE_JAIL=(bwrap --dev-bind / / --tmpfs /dev/input); fi
        if [ ${#SMOKE_JAIL[@]} -gt 0 ]; then echo "[${PLAT}] smoke pads: hidden"; else echo "[${PLAT}] smoke pads: VISIBLE (no usable bwrap)"; fi
        # A marker FILE, not $SMOKE_HOME: the engine creating anything in that dir moves its mtime past its own log.
        touch "tmp/${PLAT}_smoke_since"
        if [ "$PLAT" = "windows" ]; then
            # 900s, not 600: creating a fresh WINEPREFIX dominates the first minutes and is
            # not the game being slow. Measured 2026-09-10 — prefix creation, then engine
            # banner, [GAME] Started, Battle commenced, and a clean exit 0.
            ( cd "$OUT_DIR" && WINEPREFIX="$SMOKE_HOME" timeout 900 "${SMOKE_JAIL[@]}" xvfb-run -a \
                wine "./${ARTIFACT}" -- --battle-smoke ) > "tmp/${PLAT}_battle.log" 2>&1 &
        else
            HOME="$SMOKE_HOME" XDG_DATA_HOME="$SRP_SB" timeout 600 "${SMOKE_JAIL[@]}" xvfb-run -a "$BIN" -- --battle-smoke \
                > "tmp/${PLAT}_battle.log" 2>&1 &
        fi
        SP=$!
        ./tools/smoke_redirect_proof.sh --watch "$SP" "tmp/${PLAT}_smoke_env_seen.txt" & WP=$!
        SEC=0; wait "$SP" || SEC=$?
        wait "$WP" || true
        # The sandbox's own profile path: linux mirrors his; wine's is under drive_c/users/<user>/, so it is
        # read back from what the engine created. None found -> a path that cannot exist, so (b) REDs.
        # Measured on the .759 publish's prefix: users/struktured/AppData/Roaming/Godot/app_userdata/
        # Cowardly Irregular sits at depth 6 exactly (5 misses it), so 8 is the margin, not a guess.
        if [ "$PLAT" = "windows" ]; then
            _wd="$(find "$SMOKE_HOME/drive_c/users" -maxdepth 8 -type d -path "*/app_userdata/Cowardly Irregular" -print -quit 2>/dev/null || true)"
            SB_REL="${_wd#"$SMOKE_HOME"/}"; [ -n "$_wd" ] || SB_REL="drive_c/users/NOT-FOUND/$PROFILE_REL"
        else SB_REL="$PROFILE_REL"; fi
        if ! ./tools/smoke_redirect_proof.sh --verdict "$SRP_SB" "tmp/${PLAT}_smoke_env_seen.txt" "$SB_REL" \
               "$HOME/.local/share" "tmp/${PLAT}_smoke_since"; then
            echo "[${PLAT}] BLOCKED: the battle smoke's redirect is NOT proven (see [redirect] above). Refusing" >&2
            echo "        to keep running the game while it may be writing struktured's real profile." >&2
            exit 3
        fi
        # Isolation first: a leak matters more than a failed battle. The sandbox is passed so
        # the RED can distinguish "he was playing during the deploy" from "the redirect did
        # not work" — a battle that ran and left an EMPTY sandbox did not have a working HOME.
        if [ -n "$REAL_SIG_BEFORE" ] && ! ./tools/check_profile_untouched.sh --verify "$USERDATA" "$REAL_SIG_BEFORE" "$SMOKE_HOME"; then
            echo "[${PLAT}] BLOCKED: refusing to keep running the game against real save data." >&2
            exit 3
        fi
        # Positive marker, not absence-of-error: an empty log has no errors either.
        _require_marker_live "Battle commenced"
        if ! grep -aq "Battle commenced" "tmp/${PLAT}_battle.log"; then
            echo "[${PLAT}] BLOCKED: combat smoke never reached a battle (exit ${SEC})" >&2
            grep -aiE "SCRIPT ERROR|Failed to load|Parse Error" "tmp/${PLAT}_battle.log" | head -5 >&2 || true
            exit 3
        fi
        # Scoped to the game's own user:// tree so the number means the same thing on both
        # platforms: screenshots THIS RUN wrote. An unscoped find over a WINEPREFIX counts
        # whatever wine ships as well — measured 0 on wine-10.0, which is a fact about this
        # wine build and not a property to rely on.
        SHOTS=$(find "$SMOKE_HOME" -ipath '*app_userdata*' -name '*.png' 2>/dev/null | wc -l)
        # SAY WHAT WAS CHECKED. "fought a real battle" overstated a marker test: the gate
        # greps for "Battle commenced", which proves combat STARTED, not that it ran to a
        # conclusion. And "profile untouched" is now a signature comparison rather than a
        # count, so it is finally the claim it always read as.
        # The count and the verified set are NOT the same set, so do not print one and claim
        # the other. ${REAL_N_BEFORE} counts every file including user://logs/; the signature
        # covers the profile MINUS logs, which is what was actually compared. Printing "176
        # files, signature matched" attaches a verified verb to an unverified number — the
        # same substitution this whole gate was rewritten to remove.
        echo "[${PLAT}] reached a battle ('Battle commenced') · ${SHOTS} screenshot(s) in the sandbox"
        if [ -n "$REAL_SIG_BEFORE" ]; then
            echo "[${PLAT}] his profile: ${REAL_N_BEFORE} files total; signature verified unchanged over all of them except user://logs/ (see [profile] line above for the covered count)"
        else
            echo "[${PLAT}] his profile: signature NOT taken (his game was up); isolation rests on the [redirect] GREEN above"
        fi
    fi
else
    echo "[${PLAT}] gate 3b: SKIPPED — no combat smoke defined for platform '${PLAT}'"
fi

# ── gate 4: publish, only if explicitly asked ───────────────────────────────
if [ "$PUBLISH" != "1" ]; then
    echo "[${PLAT}] gate 4/4: SKIPPED — build verified, nothing published."
    echo "[${PLAT}] run it: ${BIN}"
    echo "[${PLAT}] to publish: tools/deploy_${PLAT}.sh --publish ${VERSION}"
    exit 0
fi

echo "[${PLAT}] gate 4/4: pushing to ${ITCH_TARGET} (userversion ${USERVERSION})"
echo "[${PLAT}]   tag ${VERSION} is a LABEL; ${BUILD_SHA} is the tree that was exported"
"${BUTLER_BIN}" push "$OUT_DIR" "$ITCH_TARGET" --userversion "$USERVERSION"
# Bounded wait. deploy_web.sh's equivalent loop has no timeout, so a version that
# never registers hangs the deploy forever instead of reporting anything.
CONFIRM_BUDGET="${CONFIRM_BUDGET:-900}"   # seconds; itch's processing queue is not ours
CONFIRMED=0
_waited=0
while [ "$_waited" -lt "$CONFIRM_BUDGET" ]; do
    if grep -q "$VERSION" <<<"$("${BUTLER_BIN}" status "$ITCH_TARGET" 2>/dev/null)"; then
        CONFIRMED=1; break
    fi
    sleep 8; _waited=$((_waited+8))
done
# Assert the OUTCOME (this version registered), not a precondition (the word
# "linux" appears somewhere in a table). Two bugs in the original one-liner:
#   * it was hardcoded `grep -i linux`, so after parameterization a successful
#     Windows push would report failure and exit 4 — a false alarm on a real ship
#   * even on Linux it proved the wrong thing. The channel name is in the table
#     whether or not the new build landed, so it could pass on a push that never
#     registered. The loop above already waits for VERSION; this must check it.
# THE CONFIRMATION IS NOT THE PUSH, AND IT USED TO FAIL THE BATCH AS THOUGH IT WERE.
#
# On v3.33.294-alpha this exited 4 after ~5 minutes because itch was still processing. The
# push had SUCCEEDED — the status table printed by this very block already showed
# `#1966981 v3.33.294-alpha+5aef5287` — and publish_all stopped the batch, leaving web
# unattempted and the STORE SPLIT across two versions for half an hour. A split store is a
# worse state than an unconfirmed channel, and the stop produced it.
#
# The severities were inverted. `butler push` failing IS fatal and is already covered: this
# script runs under `set -euo pipefail`, so a non-zero push aborts before reaching here. What
# follows is a CONFIRMATION that the push registered — advisory, because the authoritative
# check is store-wide and happens after every channel (publish_all asserts store_status.sh).
#
# A fixed wall-clock budget is also a guess about someone else's queue, which is the same
# shape as the flat sleeps replaced with polling in the web smoke. Budget raised to 15 min and
# made overridable; exceeding it is REPORTED, not fatal.
if [ "$CONFIRMED" -eq 1 ]; then
    echo "[${PLAT}] LIVE: ${VERSION} — https://struktured.itch.io/cowardly-irregular"
else
    echo "[${PLAT}] PUSHED, NOT YET CONFIRMED: ${VERSION} has not appeared in butler status" >&2
    echo "        after ${CONFIRM_BUDGET}s. butler reported the push succeeded; itch may still" >&2
    echo "        be processing. NOT failing the batch — the authoritative check is" >&2
    echo "        tools/store_status.sh across all three channels, which publish_all asserts" >&2
    echo "        after the last one. Verify before assuming it shipped:" >&2
    echo "        https://itch.io/dashboard" >&2
    "${BUTLER_BIN}" status "$ITCH_TARGET" >&2 || true
fi
