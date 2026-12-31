#!/usr/bin/env bash
# deploy_web.sh — THE canonical web deploy. Every deploy goes through
# this script; ad-hoc butler pushes are how the 2026-07-03 226 MB pck
# slipped past itch.io's 200 MB HTML5-embed limit unnoticed.
#
# Size strategy: export_presets.cfg exclude_filter diets the pck
# losslessly (sprite-pipeline intermediates + W4-W6 music, which has a
# procedural fallback). The old in-place 64k/quantize mangling is gone.
#
# Usage:
#   tools/deploy_web.sh [version-tag]              build + verify only  (DEFAULT, safe)
#   tools/deploy_web.sh --publish [version-tag]    build + verify + butler push
#   (tag defaults to the newest git tag; --gates-only is kept as an alias for the default)
#
# PUBLISHING IS OPT-IN, BY CONSTRUCTION — matching deploy_desktop.sh, which has always
# worked this way. Until 2026-08-22 this script PUBLISHED BY DEFAULT and you had to
# remember --gates-only to avoid it, while its sibling refused to publish unless you
# passed --publish. Two scripts in one lane, opposite defaults, and the dangerous one was
# the one whose header said "THE canonical web deploy". Forgetting a flag must never be
# the thing that pushes to itch.io; struktured's standing rule is that a publish needs
# explicit per-deploy approval, and a default that publishes puts that rule one typo away.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/xvfb_guard.sh"  # /tmp-space + WAYLAND guard (cowardly-irregular#515)
cd "$(cd "$(dirname "$0")/.." && pwd)"

# --gates-only runs every LOCAL gate and stops before anything outward-facing. Parsed before
# anything else so it can never be mistaken for a version tag.
PUBLISH=0
ARGS=()
for a in "$@"; do
	case "$a" in
		--publish)    PUBLISH=1 ;;
		--gates-only) : ;;   # now the default; kept so existing invocations keep working
		-*) echo "usage: tools/deploy_web.sh [--publish] [version-tag]" >&2; exit 2 ;;
		*) ARGS+=("$a") ;;
	esac
done

# NO PIPE. `git tag --sort=-creatordate | head -1` under `set -o pipefail` DIES: head closes the
# pipe after one line, git tag takes SIGPIPE, pipefail propagates 141, and set -e kills the script
# before it prints anything. Measured 2026-07-30 — the documented default path exited 141 in
# silence, which reads as "the script did nothing" rather than as a failure.
# It is LOAD-DEPENDENT and was correct when written: with few tags git finishes writing before head
# exits. This repo has 507, well past the pipe buffer, so it broke as tags accumulated and nobody
# noticed because every real deploy passes an explicit tag.
if [ "${#ARGS[@]}" -gt 0 ]; then
	VERSION="${ARGS[0]}"
else
	VERSION="$(git for-each-ref --sort=-creatordate --count=1 --format='%(refname:short)' refs/tags)"
fi
[ -n "$VERSION" ] || { echo "deploy_web.sh: no version tag given and no tags in the repo" >&2; exit 2; }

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
ITCH_TARGET="struktured/cowardly-irregular:web"
# itch.io official HTML5 ZIP limits (https://itch.io/docs/creators/html5):
#   * no single extracted file greater than 200 MB
#   * all extracted content not greater than 500 MB
#   * not more than 1,000 extracted files
# PCK_LIMIT stays the per-file gate (199,000,000 B safety margin). The 500 MB
# total is what lets 96k music live in sibling index.music.N.pck files.
PCK_LIMIT=199000000   # itch refuses HTML5 embeds with any extracted file >= 200 MB
PCK_WARN=180000000    # early-warning band: plan the next diet before it bites
TOTAL_LIMIT=490000000 # 500 MB official total, 10 MB safety margin
# The threshold a returning PLAYER feels, and it is BELOW both of the above: chromium serves a
# resource of 167,772,160 B from cache on reload and re-fetches anything larger (measured
# 2026-09-11/12 at default and 2 GB disk cache; a synthetic file at the pck's exact size behaves
# identically, so it is size, not the pck). Above this line every return visit re-downloads the
# whole pack. Reported, never blocked -- what to cut is struktured's call.
PCK_CACHE_LINE=167772160
# The web music tier, in kbps. struktured's ruling 2026-09-16: 48 -> 40, because the shipped pck
# was 167.09 MiB and the line above is 160.00 MiB, so every returning player re-downloaded the
# whole pack. The lever is HERE and in make_web_stage.sh, never export_presets.cfg — the stage
# drops every music exclusion from its own copy of that file, so editing it changes nothing on web.
# A variable rather than a literal: the previous code passed 48 in one place and PRINTED "48 kbps
# tier" in another, two spellings of one number that a change updates separately.
# 2026-11-02, cowir-main 21346 (struktured: "pick whatever for web, I don't care"): 40 -> 32, measured by
# @cowir-music on all 162 masters (82.54 -> 72.56 MiB of tier, ~10 MiB back on web) to fit the W1 interiors.
# THIS LINE IS THE ONE HOME: publish_all.sh and make_web_audio.sh both READ it, neither carries its own.
# 2026-12-01 (struktured approved, cowir-main): 32 -> 24 for the WEB tier only, to fit .861 + boss voice
# lines under PCK_LIMIT (single-pck era). 2026-12-05 (struktured: pack as much quality as itch
# allows): music is split into index.music.N.pck so the 200 MB cap is per file and the ZIP can
# use the 500 MB total; the default is the 96k desktop masters (copied, not re-encoded). Desktop
# is untouched. 24k @ 22050 remains the last rung of the ladder if a future library overflows.
# 2026-12-06 (cowir-main, Tesla tab crash): back to 24 — every web pck is preloaded into tab memory, and 96k (+182 MB) killed New Game under a ~1.75 GB cap.
WEB_AUDIO_KBPS="${WEB_AUDIO_KBPS:-24}"
# The web-only VOICE tier (tools/make_web_voice.sh): party voice lines re-encoded for the web pck.
# 0 = OFF — voice ships at master quality. The encoding is @cowir-sfx's call;
# it is set HERE and nowhere else. Measured on 211 clips: 24000 Hz at 32 or 40 kbps decode clean;
# 32000/48000 Hz at 48 kbps put bad granule positions in 11-13 clips and are refused by the tool.
# 2026-09-25 @cowir-sfx: 24 kHz / 40 kbps. 2026-12-01 (struktured approved): 40 -> 32 at 24 kHz.
# 2026-12-05 (struktured: pack as much quality as itch allows): default is 0, master quality,
# now that music lives in sibling pcks and the ZIP can use itch's 500 MB total (measured
# master-voice export: 390,687,346 B / 372.59 MiB extracted, under the 490 MB gate).
# 32k @ 24000 remains the diet rung if a future library overflows the total.
# 2026-12-18 (struktured ruling 1, relayed by cowir-main, confirmed direct): web carries the SAME
# voice as desktop at lower quality, so every boss line fits. 32k @ 24000: 2,836 clips 107.45 ->
# 58.47 MB, both decode gates clean; Whisper on 62 clips heard 0.993 mean, same as master.
WEB_VOICE_KBPS="${WEB_VOICE_KBPS:-32}"
WEB_VOICE_AR="${WEB_VOICE_AR:-24000}"

# Gate 3b-voice's bands: packed .oggvorbisstr bytes / staged tier bytes, per clip and median.
# MEASURED, not borrowed from music: a real stage export of .490 with a 32 kbps / 24 kHz tier gave
# 205 clips at min 1.102 · median 1.113 · max 1.134 (music at 40k: median 1.064). The stage-vs-tier
# md5 check is the exact arm; these are the backstop. A 40k tier mislabelled 32k would read ~1.35.
VOICE_RATIO_BAND="1.00,1.30"
VOICE_MEDIAN_BAND="1.05,1.20"
# Overridable so the post-push confirmation path is testable without touching itch,
# matching deploy_desktop.sh.
BUTLER_BIN="${BUTLER_BIN:-$(command -v butler || echo ./butler-bin/butler)}"

echo "[deploy] target: $VERSION  publish=${PUBLISH}"

# IMPORT PREWARM. A fresh worktree has no .godot cache, so res://test/unit/* resolves to nothing
# and GUT runs ZERO tests while exiting 0 (cowir-sfx/cowir-ai/cowir-story, 2026-07-29). This script
# had no prewarm, so deploying from a fresh checkout made gate 1 vacuous. Cheap and idempotent.
echo "[deploy] gate 0/4: import prewarm (a fresh worktree runs NOTHING and exits 0)"
#
# ⚠️ THIS PREWARM LEAVES A .recovery_mode_lock IN HIS REAL USER DATA. Measured 2026-08-22
# under this exact command string, sandboxed XDG, pre-state recorded before each run:
#     run 1 (dir absent)   EC=0 · 13 lines · dir created · lock 0
#     run 2 (dir present)  EC=0 · 13 lines ·               lock 1
# @cowir-controller's conjunction, replicated by three lanes: an EDITOR-CLASS invocation
# plus a PRE-EXISTING project user-data dir. `--import` is editor-class — godot's own help
# marks it `E` and says "Starts the editor" — and `--headless` means no WINDOW, not
# not-the-editor. His dir has existed for months, so every deploy satisfies both halves.
#
# It is inert for the GAME (0 consumers of recovery_mode in src/; CONTROL: 139 files carry
# `func _ready`, so the scan reads the tree) and 0 bytes on disk. The cost is editor-side:
# `--recovery-mode` "disables tool scripts, editor plugins, GDExtension addons", and the
# lock is what makes the editor offer it on his next open. A deploy should not change how
# his editor starts.
#
# gate 1's snapshot net covers this file, but it runs AFTER this line — so it captures the
# lock we just made as pre-existing state and faithfully RESTORES it. The net preserves the
# debris; it cannot remove it. Hence an explicit before/after here.
#
# ONLY removed if THIS command created it. A lock he already had is his — he may have hit a
# real startup crash and want recovery mode — so an unconditional `rm` would be a different
# bug wearing a cleanup.
_UD="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Cowardly Irregular"
_LOCK="$_UD/.recovery_mode_lock"
_LOCK_PRE=0; [ -e "$_LOCK" ] && _LOCK_PRE=1
#
# ✅ PREVENTION, added after the cleanup below: sandbox XDG for THIS invocation (a gitignored
# repo-local dir, reused across deploys so the sandbox stays warm) so the lock
# is never written to his data at all. Measured in a fresh worktree (no .godot):
#     ARM A  no import         run_tests.sh EC=3 "NO TESTS RAN — no Totals block"
#     ARM B  SANDBOXED import  EC=0 · 6510 lines · project .godot created (5 entries)
#     ARM C  same test after B EC=0 · Scripts 1 · Tests 1 · Passing 1     ✅ prewarm intact
#     his real lock mtime, before and after B and C: 17:39:14.803 — BYTE-IDENTICAL, untouched
# The import cache lives in res://.godot — in the PROJECT — so relocating XDG_DATA_HOME
# costs the prewarm nothing. ARM A/C is the pair that matters: it shows the prewarm's
# PURPOSE survives, not merely that the command exits 0.
#
# ⛔ DO NOT extend this env var to gate 2. XDG_DATA_HOME relocates the WHOLE godot data
# root, and export templates live at ~/.local/share/godot/export_templates/4.4.1.stable.
# Measured: a sandboxed `--export-release "Web"` fails EC=1 "No export template found at
# the expected path"; the unsandboxed control emits no such line. Sandbox the PREWARM,
# never the EXPORT.
mkdir -p tmp/prewarm_xdg
# ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
# never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
# and it speaks on the passing arm too — see that file's header for the measurements (uutils
# timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
#
# ⚠️ THE `|| true` SURVIVES AND THE WEDGE DOES NOT, AND THAT IS THE WHOLE POINT. This prewarm is
# deliberately tolerant of a FAILED import — gate 1 re-imports and judges. It was never tolerant
# of one that does not return; it simply had no way to tell the difference, because a hang has
# no exit code to forgive. It also threw its log away, so there was nothing to read afterwards.
_PREWARM_EC=0
XDG_DATA_HOME="$PWD/tmp/prewarm_xdg" ./tools/bounded_godot.sh \
    --label "web prewarm import" --budget "${DEPLOY_IMPORT_BUDGET:-1800}" --log tmp/web_prewarm.log -- \
    godot --headless --audio-driver Dummy --import --quit || _PREWARM_EC=$?
if [ "$_PREWARM_EC" -eq 124 ]; then
  echo "[deploy] BLOCKED: no verdict on the prewarm import (see above) — it never returned." >&2
  echo "        A failed prewarm is forgiven here; one that does not finish cannot be." >&2
  echo "        Raise it with DEPLOY_IMPORT_BUDGET=<seconds> if the box is genuinely slow." >&2
  exit 2
fi
if [ "$_LOCK_PRE" -eq 0 ] && [ -e "$_LOCK" ]; then
  rm -f "$_LOCK"
  echo "[deploy] gate 0: removed the .recovery_mode_lock this prewarm created (none before)"
fi

# GATE 1 DELEGATES TO tools/gate.sh AND CONSULTS ITS EXIT CODE.
#
# It used to read `grep -cE "[Failed]"` with `|| true`, which defused the `set -euo pipefail`
# above and made this the weakest gate in the project — guarding a public butler push
# (cowir-deploy msg-3720). Measured against its own command shape with a nonexistent -gdir:
# godot exit 0, [Failed] count 0, Totals blocks 0 — THE GATE PASSED ON A RUN THAT DID NOTHING.
# It was also blind to [Risky] (a test dying in setup never scores [Failed]; 8 such tests existed
# on main this session), and the count itself is a boolean, not a cardinal — it equals 2x failing
# ASSERTS, so it could never be reported as "N failures" honestly.
#
# gate.sh already carries every instrument: exit code + Failing N agreement, a Totals-present
# floor, scripts-run == test-files-on-disk, load-failure detection, and asserted-nothing naming.
# Re-rolling a weaker version inside the deploy script is what produced the hole, so this deletes
# the check rather than hardening it.
#
# Retry once: 2026-07-14 saw test_movement_isolation.gd fail intermittently under the full suite
# (H-vs-V physics parity asserts diverge in the tens of pixels; passes solo, passes on rerun). A
# real regression fails both tries. First attempt's log kept for diff.
# Non-blocking dead-exclusion report — see deploy_desktop.sh for why it never enforces.
# This matters more on web than desktop: web is the size-capped target, so an exclusion
# that quietly stopped applying eats headroom against itch's 200 MB embed limit.
# `|| true` here discarded the audit's exit code entirely. That script exits 2 with
# "BLOCKED: parsed 0 patterns — the parse is wrong, not the config", precisely because a
# zero-pattern parse would otherwise read as "no dead patterns" — and its own comment says
# so: "the vacuous-pass shape this script exists to prevent elsewhere." The caller then
# threw that away, so the one signal meaning THE AUDIT DID NOT RUN was indistinguishable
# from a clean audit. Measured 2026-08-22: a config with every exclude_filter removed
# exits 2, and with `|| true` the deploy proceeded as if gate 0 had passed.
# EC 2 = the instrument could not measure. On a PUBLISH path that blocks: you do not ship
# when a safety check was unable to run. EC 0 with warnings on stderr stays non-blocking —
# a preset with no exclude_filter is loud but the pck size gate catches its consequence.
# `|| _PAT_EC=$?` -- see make_web_audio.sh: under `set -e` the `;` form dies on any non-zero
# and never reaches the test below, so the BLOCKED diagnostic could never print.
_PAT_EC=0
./tools/check_exclude_patterns.sh || _PAT_EC=$?
if [ "$_PAT_EC" -eq 2 ]; then
  echo "[deploy] BLOCKED: the exclude-pattern audit could not run (exit 2). Not shipping" >&2
  echo "         on an unaudited exclude_filter — fix the parse or the config first." >&2
  exit 2
fi

# TREE IDENTITY — see deploy_desktop.sh for the measured gap this closes. Web has the
# same shape: gate 1 reads src/ at T, the staged export reads it at T+minutes, and nothing
# connected them. Worse here, because make_web_stage.sh copies the tree into tmp/web_stage
# — so a mid-run edit is captured into the stage silently.
_tree_id() { printf '%s %s' "$(git rev-parse HEAD)" "$(git status --porcelain | sort | md5sum | cut -d' ' -f1)"; }
GATE_TREE_ID="$(_tree_id)"

# See tools/tag_gate_evidence.sh for why a skip demands positive proof and why an
# unrecognised verdict must fall through to RUN. Same contract as deploy_desktop.sh.
# The suite, when it runs, runs SANDBOXED: run_tests.sh's net restores settings.json and
# autobattle/ on whatever user:// it is pointed at, and pointing it at struktured's live
# profile silently reverted settings he changed mid-deploy.
# SCOPED TO THE SUITE, NEVER EXPORTED GLOBALLY. Godot's export templates live at
# ~/.local/share/godot/export_templates/4.4.1.stable — under XDG_DATA_HOME — so a global
# export here would redirect gate 2's --export-release to a sandbox holding no templates.
# Verified 2026-09-07: templates present at the real path, absent in tmp/gate_xdg.
_GATE_XDG="$PWD/tmp/gate_xdg"
mkdir -p "$_GATE_XDG"
# REAL-SAVE HYDRATION. `test_real_saves_hydrate_smoke.gd` reads `user://saves/`, so a fresh
# sandbox makes it PEND — measured 2026-09-16: empty sandbox `Passing none · Risky/Pending 2`,
# seeded sandbox `Passing 2 · Asserts 124`. Every release this lane shipped carried `failing=0`
# over a file that exercised nothing, and no cardinal in that line could say so.
# The copy is ONE-WAY: the suite mutates what it hydrates, and his originals never see it.
if [ -x tools/seed_gate_saves.sh ]; then
    ./tools/seed_gate_saves.sh "$_GATE_XDG" || {
        echo "[deploy] BLOCKED: seeding the gate sandbox was REFUSED — see above." >&2
        exit 2; }
else
    # ⛔ BLOCK, do not note. This was the ONLY warn-and-continue among 18 tool-missing
    # branches across the two deploy scripts, and it is the one whose absence is SILENT:
    # without the seed the hydration test PENDS, and a pending test reports failing=0, so the
    # deploy stays green over a file that exercised nothing. That is the exact condition the
    # comment above describes as the bug being fixed.
    # Unreachable in a coherent checkout -- the tool and both call sites landed in 3fdcebcc0,
    # so a tree with this branch and no tool is already broken. A note on stderr is not what
    # you want in a 45-minute publish log when that happens.
    echo "[deploy] BLOCKED: tools/seed_gate_saves.sh missing — the suite's real-save hydration" >&2
    echo "        would PEND, and a pending test reports failing=0. A missing guard is not a" >&2
    echo "        passing one." >&2
    exit 2
fi
# ── SUITE BUDGET ─────────────────────────────────────────────────────────────
# gate.sh adds no timeout. run_tests.sh has had its own since .791 (RUN_TESTS_TIMEOUT), which ends
# a wedge with a judged "KILLED ... not judged" verdict; this budget is the OUTER net around it.
# Without one, a suite that HANGS does not red this chain -- it stops it, with no output and no
# diagnosis, which is the quietest way for an hourly publish cadence to halt. publish_detached.sh's own --status is
# bounded for exactly this reason ("a wait that cannot time out is a hang"); that bounds the
# OBSERVER and does nothing for the run.
#
# DERIVED by tools/suite_budget.sh (2026-12-14): run_tests.sh's own budget + 600 s, so its
# timeout, which writes a verdict, always fires before this one, which can only say "HUNG". It
# was a typed 2700, BELOW run_tests.sh's 5400: the .892 publish stopped on linux at 2700 s with
# the suite still passing (its gate took 2974 s). SUITE_BUDGET_S still overrides. A legitimate
# slow run must never trip this; only a wedge should.
#
# ✅ SIGNAL REACH, MEASURED on this box rather than taken from the docs -- `timeout` here is
# uutils 0.2.2, not GNU. gate.sh carries NO trap and runs NO godot; the player-data net is
# run_tests.sh's `trap ... EXIT INT TERM`, one level DOWN. A timeout that killed only the
# direct child would strand run_tests.sh and godot with the net unfired -- the stray-process
# shape, with his settings and autobattle/ left unrestored. Probe: parent with no trap, child
# with one, timeout 3 -> EC 124, "CHILD TRAP FIRED", and zero surviving children (counted with
# `pgrep -x sleep`, because `pgrep -f 'sleep 300'` matches the probing shell's own argv and
# reported 2 phantom orphans on the first attempt).
_SUITE_BUDGET_S="$(./tools/suite_budget.sh)" || { echo "[deploy] BLOCKED: no suite budget (tools/suite_budget.sh said why above)." >&2; exit 2; }
_SUITE_STAMP="tmp/suite_ok_$(printf '%s' "$GATE_TREE_ID" | md5sum | cut -d' ' -f1)"

echo "[deploy] gate 1/4: unit suite"
_EVIDENCE="$(./tools/tag_gate_evidence.sh "${VERSION}" 2>/dev/null)"
case "${_EVIDENCE}" in
  "VERDICT=SKIP "*)
    echo "[deploy] gate 1: SKIPPED — ${_EVIDENCE#VERDICT=SKIP }"
    ;;
  *)
    if [ -f "$_SUITE_STAMP" ]; then
      echo "[deploy] gate 1: already run for this exact tree by an earlier chain ($(cat "$_SUITE_STAMP"))"
    else
      [ -n "${_EVIDENCE}" ] && echo "[deploy] gate 1: running the suite — ${_EVIDENCE#VERDICT=RUN }"
      _suite_ec=0
      XDG_DATA_HOME="$_GATE_XDG" timeout "$_SUITE_BUDGET_S" ./tools/gate.sh tmp/deploy_suite.log || _suite_ec=$?
      # A TIMEOUT IS NOT A FLAKE. The retry below exists for physics-timing noise; re-running a
      # wedge just spends the budget twice and reports the second one.
      if [ "$_suite_ec" -eq 124 ]; then
        echo "[deploy] BLOCKED: the suite did not finish within ${_SUITE_BUDGET_S}s — it HUNG, it did not fail." >&2
        echo "         Not retrying: a timeout is not a flake. tmp/deploy_suite.log holds whatever it reached." >&2
        tail -5 tmp/deploy_suite.log >&2 || true
        exit 1
      fi
      if [ "$_suite_ec" -ne 0 ]; then
        cp tmp/deploy_suite.log tmp/deploy_suite.attempt1.log
        echo "[deploy] suite attempt 1 did not pass the gate — retrying once (physics-timing flake?)"
        _suite_ec=0
        XDG_DATA_HOME="$_GATE_XDG" timeout "$_SUITE_BUDGET_S" ./tools/gate.sh tmp/deploy_suite.log || _suite_ec=$?
        if [ "$_suite_ec" -eq 124 ]; then
          echo "[deploy] BLOCKED: the suite HUNG on retry (${_SUITE_BUDGET_S}s)." >&2; exit 1
        fi
        if [ "$_suite_ec" -ne 0 ]; then
          echo "[deploy] BLOCKED: gate refused the suite on retry — see tmp/deploy_suite.log (+ attempt1)" >&2
          grep -E "^GATE:|^exit=|^scope:" tmp/deploy_suite.log >&2 || true
          ## Each failure under its OWN file and test (.947: a 12-line window also named the passing file above it).
          python3 tools/fold_gate/red_summary.py tmp/deploy_suite.log >&2 || true
          exit 1
        fi
        echo "[deploy] suite passed the gate on retry — flake confirmed"
      fi
      echo "web $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$_SUITE_STAMP"
    fi
    ;;
esac

# 1b is NOT covered by the tag marker — that vouches for the unit corpus (test/unit), and
# test/isolated is a separate, deliberately tiny suite. It stays unconditional: it costs
# seconds, and a skip here would rest on evidence that never described it.
# gate 1c: the real-save hydration test must have been EXERCISED, not self-skipped.
# ⛔ THE SEEDING ABOVE DOES NOT ACHIEVE THIS ON THE NORMAL PATH. Measured on v3.33.371-alpha's
# archived logs -- both lines from the same publish, four apart:
#     [deploy] gate 1: SKIPPED — already gated by the fold: scripts=1919 … failing=0
#     [seed]   7 save(s) copied into the gate sandbox — real-save hydration will RUN.
# `VERDICT=SKIP` is the normal case because the fold gates every tag, so gate 1 skips the suite
# that reads what gate 1's seeding just copied in. The seeder announced "will RUN" while the
# thing that runs it was being skipped. Every release since the seeder landed has shipped with
# aged-save loading unexercised, reporting failing=0 either way -- which is precisely the
# no-cardinal-can-say-so shape the seeder was written to end.
# So run that ONE file here, ALWAYS, against the seeded sandbox. ~9s, and it is the only path
# on which the coverage actually happens.
# ⛔ NAME THE FILE BEFORE RUNNING IT. run_tests.sh resolves <name> to test/unit/test_<name>.gd,
# and a name that resolves to nothing exits 3 with NO "not found" message -- indistinguishable,
# in the log, from an unimported tree or a crashed run. The checker would then block the deploy
# with "no Totals block", which sends the reader to the wrong cause. Measured while writing this:
# the first version passed `test_real_saves_hydrate_smoke`, which resolves to
# test/unit/test_TEST_real_saves_hydrate_smoke.gd and does not exist.
_HYDRA_SRC=test/unit/test_real_saves_hydrate_smoke.gd
[ -f "$_HYDRA_SRC" ] || {
  echo "[deploy] BLOCKED: ${_HYDRA_SRC} is missing — the real-save hydration guard has no" >&2
  echo "        subject. If it was renamed, update this gate rather than deleting it." >&2
  exit 2; }
_HYDRA_LOG=tmp/deploy_hydration.log
XDG_DATA_HOME="$_GATE_XDG" timeout 300 ./tools/run_tests.sh real_saves_hydrate_smoke \
    > "$_HYDRA_LOG" 2>&1 || true
_HYDRA_CHECK="$(cd "$(dirname "$0")" && pwd)/check_hydration_exercised.sh"
[ -x "$_HYDRA_CHECK" ] || {
  echo "[deploy] BLOCKED: tools/check_hydration_exercised.sh missing — nothing would check that" >&2
  echo "        aged-save loading was exercised, and it reports failing=0 either way." >&2
  exit 2; }
if ! _HY_ST="$(bash "$_HYDRA_CHECK" --selftest 2>&1)"; then
  printf '%s\n' "$_HY_ST" | tail -12 >&2
  echo "[deploy] BLOCKED: check_hydration_exercised.sh FAILED ITS OWN ARMS." >&2
  exit 2
fi
if ! bash "$_HYDRA_CHECK" "$_HYDRA_LOG"; then
  echo "[deploy] BLOCKED: real-save hydration was not exercised — see ${_HYDRA_LOG}." >&2
  exit 2
fi

echo "[deploy] gate 1b: movement-isolation suite (own process — suite-order contamination quarantine 2026-07-15)"
# Same delegation. test/isolated holds very few files, so an emptied directory would have reported
# green forever under the old [Failed] count — gate.sh's scripts-run == on-disk check catches that.
# Budgeted for the same reason as gate 1, on a much smaller corpus: test/isolated is tiny, so
# it should never approach this, and that is exactly what makes an unbounded wait here easy to
# overlook. A small suite that wedges stops the chain just as completely as a large one.
_ISO_EC=0
XDG_DATA_HOME="$_GATE_XDG" timeout "$_SUITE_BUDGET_S" ./tools/gate.sh tmp/deploy_isolated.log --isolated || _ISO_EC=$?
if [ "$_ISO_EC" -eq 124 ]; then
  echo "[deploy] BLOCKED: the isolated suite did not finish within ${_SUITE_BUDGET_S}s — it HUNG, it did not fail." >&2
  tail -5 tmp/deploy_isolated.log >&2 || true
  exit 1
fi
if [ "$_ISO_EC" -ne 0 ]; then
  echo "[deploy] BLOCKED: gate refused the isolated suite — see tmp/deploy_isolated.log" >&2
  grep -E "^GATE:|^exit=|^scope:" tmp/deploy_isolated.log >&2 || true
  exit 1
fi

GATE_TREE_ID_NOW="$(_tree_id)"
if [ "$GATE_TREE_ID_NOW" != "$GATE_TREE_ID" ]; then
  echo "[deploy] BLOCKED: the working tree CHANGED between the suite gate and the export." >&2
  echo "        at gate 1: ${GATE_TREE_ID}" >&2
  echo "        now:       ${GATE_TREE_ID_NOW}" >&2
  echo "        The stage is built FROM the working tree, so what would ship is not what" >&2
  echo "        gate 1 tested. Re-run from a quiescent tree." >&2
  exit 1
fi
echo "[deploy] gate 2/4: web export"
# STAGED EXPORT, not a direct one. struktured's ruling (2026-07-30): ship the W4-W6
# endings, compress to fit. The web preset excludes 54 ending tracks to stay under
# itch's embed cap; make_web_stage.sh builds a throwaway copy of the project with a
# $WEB_AUDIO_KBPS tier swapped in and those exclusions dropped, so the endings ship.
# Measured: the whole 161-track library at that tier is far smaller than 98 tracks at
# 96k, so the endings cost nothing — the tier is what pays for them.
#
# It is a COPY, never a swap. assets/ keeps the 96k masters for desktop and is never
# touched, so a deploy killed mid-run cannot leave lo-fi audio where the masters
# belong — there is no restore step to skip. That matters because a gate crossing a
# harness timeout dies by SIGTERM, which is the normal case here, not the edge case.
#
# WEB_STAGE=0 falls back to the direct export for a quick non-publishing check.
# Publishing on that path ships less content than was measured, so it is deliberately
# NOT the default.
#
# ⛔ THESE MESSAGES USED TO SAY "W4-W6 endings EXCLUDED". That was wrong about its own
# subject AND understated the loss by an order of magnitude (cowir-music found the naming
# error 2026-09-18; deriving it here found the scale). Matching the Web preset's 48
# exclude patterns against every music master:
#
#     42 masters, 54.1 MiB excluded, of which:
#       7  cutscene beds     3 W4 + 4 W5 — MID-GAME story, not endings
#       35 world beds        ambient/battle/boss/danger/dungeon/overworld/victory/village
#                            for *abstract*, *digital*, *industrial* — the late-game worlds
#     9  cutscene_w6_*       SHIPPED, 13 MiB — the endings, incl. epilogue + all answer_*
#
# So the endings are the one thing this path does NOT drop, while entire worlds lose their
# score. Nothing in `cutscene_w6_*` matches "abstract", so the world patterns cannot reach
# them. The endings were excluded ONCE, before struktured ruled 2026-07-30 "ship them,
# compress to fit"; the filter was updated for that ruling and the PROSE never was.
#
# ⚠️ AND THE CUTSCENE-ONLY READING IS THE TRAP: the report that prompted this was about
# cutscenes, so both of us scoped our check to `cutscene_*` and got 7 files / 8 MiB. The
# corpus came from the QUESTION. The derivation below reads every music master and is the
# only reason the 35 world beds are in this comment at all.
#
# So the description is DERIVED from export_presets.cfg now rather than written down again.
# A hand-written list is what drifted: the filter moved and the sentence stayed. If the
# derivation fails the message degrades to naming its source instead of guessing.
mkdir -p builds/web

_WEB_DROPS="$(python3 - <<'PYDROPS' 2>/dev/null || true
import re, glob, os, fnmatch, collections
txt = open('export_presets.cfg').read()
pats = []
for b in re.split(r'\n(?=\[preset\.\d+\])', txt):
    nm = re.search(r'^name="([^"]+)"', b, re.M)
    ex = re.search(r'^exclude_filter="([^"]*)"', b, re.M)
    if nm and ex and nm.group(1).strip().lower().startswith('web'):
        pats = [p.strip() for p in ex.group(1).split(',') if p.strip()]
if not pats:
    raise SystemExit(1)
dropped, by = [], collections.Counter()
for f in sorted(glob.glob('assets/audio/music/*.ogg')):
    b = os.path.basename(f)
    if any(fnmatch.fnmatch(b, p) or fnmatch.fnmatch(f, p) for p in pats):
        dropped.append(f)
        m = re.match(r'cutscene_(w\d)', b)
        by[m.group(1).upper() if m else 'other'] += 1
if not dropped:
    print("nothing — the Web preset excludes no music master")
    raise SystemExit(0)
mib = sum(os.path.getsize(f) for f in dropped) / 1048576
where = ", ".join(f"{n} {k}" for k, n in sorted(by.items()))
print(f"{len(dropped)} music master(s), {mib:.1f} MiB ({where})")
PYDROPS
)"
[ -n "$_WEB_DROPS" ] || _WEB_DROPS="the masters matched by export_presets.cfg's Web exclude_filter"
if [ "${WEB_STAGE:-1}" = "1" ]; then
  ./tools/make_web_stage.sh "$WEB_AUDIO_KBPS" "$WEB_VOICE_KBPS" "$WEB_VOICE_AR" || {
    echo "[deploy] BLOCKED: staged web build failed — see its own BLOCKED line above." >&2
    echo "        WEB_STAGE=0 exports directly, but then ships without ${_WEB_DROPS}." >&2
    exit 2; }
  # Downstream gates, both smokes and the butler push all read builds/web. Move the
  # staged artifact there rather than re-pointing five call sites.
  rm -rf builds/web && mkdir -p builds/web
  cp -a tmp/web_stage/builds/web/. builds/web/
  echo "[deploy] staged build in place (${WEB_AUDIO_KBPS} kbps tier, endings included)"
else
  echo "[deploy] WEB_STAGE=0 — direct export, EXCLUDING ${_WEB_DROPS}"
  _EXPORT_XDG="$(./tools/export_sandbox.sh "$PWD/tmp/export_xdg")" || {
    echo "[deploy] BLOCKED: could not build the export sandbox — see above." >&2
    exit 2; }
  # ⛔ KEEP THE LOG. This used to pipe straight into `tail -3`, which threw the export log away
  # and left this path with nothing to audit. make_web_stage.sh:275 runs check_pck_complete.py
  # against tmp/stage_export.log on the DEFAULT path, so a staged publish proves its payload is
  # whole — and this opt-out branch, which also publishes, proved nothing.
  # ⛔ BOUNDED via tools/bounded_godot.sh. A wedge here is not a RED, it is NO VERDICT, and it
  # never ends. The runner owns the log so its verdict lands OUTSIDE the caller's redirection,
  # and it speaks on the passing arm too — see that file's header for the measurements (uutils
  # timeout cannot deliver SIGKILL; the verdict is ELAPSED, never the exit code).
  _WEB_EXPORT_EC=0
  XDG_DATA_HOME="$_EXPORT_XDG" ./tools/bounded_godot.sh \
      --label "web export" --budget "${DEPLOY_EXPORT_BUDGET:-1800}" --log tmp/web_export.log -- \
      godot --headless --export-release "Web" builds/web/index.html || _WEB_EXPORT_EC=$?
  if [ "$_WEB_EXPORT_EC" -eq 124 ]; then
    echo "[deploy] BLOCKED: no verdict on the web export (see above) — builds/web may be PARTIAL." >&2
    echo "        Raise it with DEPLOY_EXPORT_BUDGET=<seconds> if the box is genuinely slow." >&2
    exit 2
  fi
  tail -3 tmp/web_export.log
  # ⛔ AND AUDIT IT, for the reason check_pck_complete.py's own header gives about THIS chain:
  # "make_web_stage.sh gates the pck on size, and only in one direction ... A build that LOST
  # content shrinks, so it passes with MORE headroom and reports a better number." The size
  # gates below (PCK_LIMIT / PCK_WARN) cannot tell a clean build from one that dropped content;
  # they reward the dropout. The staged path has had this check since it was written; this one
  # never did, so WEB_STAGE=0 published on the size gates alone.
  if [ ! -f tools/check_pck_complete.py ]; then
    echo "[deploy] BLOCKED: tools/check_pck_complete.py missing. Refusing to publish a pck" >&2
    echo "        whose payload nothing has checked." >&2
    exit 2
  fi
  if ! python3 tools/check_pck_complete.py . tmp/web_export.log "Web"; then
    echo "[deploy] BLOCKED: the direct web export is missing content it owed — see above." >&2
    exit 2
  fi
fi
# An export that reported success and produced nothing would otherwise reach the pck
# gate as a stat error rather than a named failure.
[ -s builds/web/index.pck ] || {
  echo "[deploy] BLOCKED: no index.pck after export — nothing to measure or push." >&2; exit 2; }

echo "[deploy] gate 3/4: pck size"
PCK=$(stat -c%s builds/web/index.pck)
# Was: `echo "[deploy] index.pck: $((PCK / 1048576)) MB"` -- a MiB division labelled MB. I read
# that line and published the wrong headroom TWICE in one day. The helper spells out every unit
# and adds the cache line, which this gate could not see at all.
_PCK_REPORT="$(cd "$(dirname "$0")" && pwd)/pck_cache_report.sh"
[ -x "$_PCK_REPORT" ] || {
  echo "[deploy] BLOCKED: ${_PCK_REPORT} missing or not executable — a size report that cannot run is not a passing one." >&2
  exit 2; }
# builds/web is passed so the report can SEE whether this build ships a service worker that
# caches the pck. Without it the report printed "re-downloads EVERY visit" unconditionally --
# including in the .334 chain, the release that stopped it being true.
"$_PCK_REPORT" "$PCK" "$PCK_CACHE_LINE" "$PCK_WARN" "$PCK_LIMIT" builds/web
## WHAT the pack is made of, on every web build (cowir-main 21082): the report above says how big and how
## much headroom; tools/pck_budget.py --summary reads the pck's own table and says where it goes (at .754:
## audio 63%, textures 26%), so a release that eats headroom names its own culprit. A REPORT, never a gate:
## PCK_LIMIT/PCK_WARN own the verdicts. Its --selftest runs in the publish corpus because this line names it.
python3 "$(cd "$(dirname "$0")" && pwd)/pck_budget.py" --summary builds/web/index.pck 2>&1 | head -18 | sed 's/^/[budget] /' || true
# Per-file cap applies to EVERY extracted file (index.pck, index.music.N.pck, wasm, …).
_OVER=""
_TOTAL=0
_NFILES=0
while IFS= read -r -d '' _f; do
  _s=$(stat -c%s "$_f")
  _TOTAL=$(( _TOTAL + _s ))
  _NFILES=$(( _NFILES + 1 ))
  if [ "$_s" -ge "${PCK_LIMIT}" ]; then
    _OVER="${_OVER}  ${_f} (${_s} B)"$'\n'
  fi
done < <(find builds/web -type f -print0)
if [ -n "${_OVER}" ]; then
  echo "[deploy] BLOCKED: an extracted file is >= 200 MB — itch will refuse the HTML5 embed." >&2
  printf '%s' "${_OVER}" >&2
  exit 2
fi
if [ "${_TOTAL}" -ge "${TOTAL_LIMIT}" ]; then
  echo "[deploy] BLOCKED: extracted total ${_TOTAL} B >= ${TOTAL_LIMIT} B (itch HTML5 total is 500 MB)." >&2
  exit 2
fi
echo "[deploy] extracted ${_NFILES} files, ${_TOTAL} B = $(( _TOTAL / 1048576 )) MiB (under ${TOTAL_LIMIT} B total, ${PCK_LIMIT} B per file)"
if [ "${PCK}" -ge "${PCK_LIMIT}" ]; then
  echo "[deploy] BLOCKED: pck >= 200 MB — itch will refuse the HTML5 embed." >&2
  echo "[deploy] check export_presets.cfg exclude_filter and recent large assets." >&2
  exit 2
fi
if [ "${PCK}" -ge "${PCK_WARN}" ]; then
  # ⛔ THE BAND IS THE CONSTANT, NOT A REMEMBERED NUMBER. This line said "within 20 MB" while
  # PCK_WARN tested a 19 MB band (PCK_LIMIT-PCK_WARN = 199e6-180e6), so a reader planning a diet
  # from the warning's own text was 1 MB out in the UNSAFE direction: there is a 1 MB window in
  # which the pck IS within 20 MB of the limit and this line stays silent. At v3.33.666-alpha the
  # pck was 178,729,264 B — 270,736 B from entering that window, so it was about to bite.
  # Everything below is DERIVED from PCK_WARN/PCK_LIMIT and cannot drift from them again; the
  # actionable number is HEADROOM, which the old text did not carry at all.
  # Two-decimal MiB in bash: scale by 100, then split. No awk — this file has none, and the
  # chain's awk users (publish_all.sh, pck_cache_report.sh) are no reason to add a first one
  # here. Integer division TRUNCATES, so headroom reads 0.01 MiB LOW at worst (18.11 where
  # rounding gives 18.12) — the safe direction for a figure you plan a diet against.
  _mib() { printf '%d.%02d' "$(( $1 * 100 / 1048576 / 100 ))" "$(( $1 * 100 / 1048576 % 100 ))"; }
  printf '[deploy] WARNING: pck %s MiB — %s MiB of headroom to the %s MiB itch embed limit (warn band %s MiB). Plan the next diet now.\n' \
    "$(_mib "${PCK}")" "$(_mib "$(( PCK_LIMIT - PCK ))")" "$(_mib "${PCK_LIMIT}")" "$(_mib "$(( PCK_LIMIT - PCK_WARN ))")"
fi
# gate 3b: the pck's own file table must show the tier this run asked for. make_web_stage.sh
# already refuses a tier with the wrong TRACK COUNT, but counting cannot tell 40k files from 48k
# ones (cowir-sfx, 2026-09-16) — a leftover directory from a previous bitrate stages clean. This
# reads the shipped artifact instead of the staging inputs, and blocks on identity. The cache
# line stays ADVISORY here, as it has always been: what to cut is struktured's call.
_TIER_DIR="tmp/web_audio/music_${WEB_AUDIO_KBPS}k"
_TIER_CHECK="$(cd "$(dirname "$0")" && pwd)/check_web_audio_tier.py"
if [ "${WEB_STAGE:-1}" = "1" ]; then
  [ -x "$_TIER_CHECK" ] || {
    echo "[deploy] BLOCKED: ${_TIER_CHECK} missing — nothing would check that the pck carries the" >&2
    echo "        ${WEB_AUDIO_KBPS}k tier rather than whatever was left in tmp/web_audio." >&2
    exit 2; }
  # --stage is what makes this exact rather than statistical: with the stage still on disk the
  # checker md5s each staged source against the tier file, and resolves each track to its
  # artifact through its own .import sidecar. Without it the tool falls back to a basename join,
  # which in THIS project is ambiguous for four tracks (music/ and sfx/ share the names).
  # --record: on a PASS, leave the two numbers a future size projection needs, measured from
  # this pck's own file table. make_web_audio.sh used to derive them by subtracting a tier
  # DIRECTORY from a hardcoded reference pck, which is how it subtracted a 40k tier from a
  # 48k-era build for thirteen releases. A record written here cannot be from another era.
  python3 "$_TIER_CHECK" builds/web/index.pck "$_TIER_DIR" \
          --stage=tmp/web_stage --cache-line="$PCK_CACHE_LINE" \
          --record="${WEB_REF_RECORD:-$HOME/.cache/cowir_web_audio/reference.txt}" || {
    echo "[deploy] BLOCKED: the shipped pck does not carry the ${WEB_AUDIO_KBPS} kbps tier." >&2
    exit 2; }
  # GATE 3b-VOICE: the same identity check for the voice tier, when it is on. The tier dir comes
  # from the marker make_web_stage.sh wrote — never re-derived here. No --record: that file is
  # the MUSIC reference and the checker refuses to let another corpus overwrite it.
  if [ "$WEB_VOICE_KBPS" != "0" ]; then
    _VOICE_TIER="$(cat tmp/web_stage.voice_tier 2>/dev/null || true)"
    [ -n "$_VOICE_TIER" ] && [ -d "$_VOICE_TIER" ] || {
      echo "[deploy] BLOCKED: WEB_VOICE_KBPS=${WEB_VOICE_KBPS} but the stage recorded no voice tier" >&2
      echo "        (tmp/web_stage.voice_tier) — nothing says which voice audio the pck should carry." >&2
      exit 2; }
    python3 "$_TIER_CHECK" builds/web/index.pck "$_VOICE_TIER" \
            --stage=tmp/web_stage --subdir=assets/audio/sfx --cache-line="$PCK_CACHE_LINE" \
            --ratio-band="$VOICE_RATIO_BAND" --median-band="$VOICE_MEDIAN_BAND" || {
      echo "[deploy] BLOCKED: the shipped pck does not carry the ${WEB_VOICE_KBPS} kbps voice tier." >&2
      exit 2; }
  fi
fi

# gate 3b-demo: a normal release must never carry the `demo` feature, which ends the game after World 1.
_DEMO_CHECK="$(cd "$(dirname "$0")" && pwd)/demo_feature.py"
_DEMO_OUT="$(python3 "$_DEMO_CHECK" --selftest 2>&1)" || {
  printf '%s\n' "$_DEMO_OUT" | tail -8 >&2
  echo "[deploy] BLOCKED: tools/demo_feature.py is missing or failed its own selftest." >&2; exit 2; }
python3 "$_DEMO_CHECK" presets && python3 "$_DEMO_CHECK" check builds/web/index.pck no || {
  echo "[deploy] BLOCKED: this is not provably a normal build — see above." >&2; exit 2; }

# gate 3c: every asset this build reads AS RAW BYTES must actually be IN the pack, raw.
# W2-W6 shipped with no overworld map for months because five map PNGs were importer="texture":
# the pack could then only carry the imported artifact, and FileAccess.get_file_as_bytes() cannot
# use one -- the read returns empty and the world draws nothing. Nothing in the repo could have
# caught it. The editor and the suite read res:// off the WORKING COPY, where the PNG is simply a
# file and file_exists() is true; the defect does not exist until the project is packed. That is
# the whole reason this check is here and not in the test suite.
#
# It also asserts the artifact rather than the declaration. An .import linter answers "does this
# say keep" -- this answers "did the bytes ship", which an exclude_filter or a stale .godot/ can
# falsify on a correctly-declared file.
_RAW_TOOLS="$(cd "$(dirname "$0")" && pwd)"
_RAW_CHECK="${_RAW_TOOLS}/check_raw_assets_shipped.py"
[ -f "$_RAW_CHECK" ] || {
  echo "[deploy] BLOCKED: ${_RAW_CHECK} missing -- nothing would check that a raw-bytes read has" >&2
  echo "        bytes to read in the shipped pack. An absent gate takes itself off the deploy." >&2
  exit 2; }
# Its OWN arms first, as a subprocess. A guard that is present but not answering correctly is
# worse than an absent one, because its silence gets published as evidence.
# ⛔ The second name here is not decoration: measured 2026-09-17, check_web_audio_tier's 22 arms
# were invoked by NOTHING in this repo -- written, committed, and never run by the pipeline whose
# verdict depends on them. Both run now.
# check_web_audio_tier_selftest.py builds its fixtures in the repo's own tmp/ rather than the
# system one. Earlier lines already create it, but a gate that depends on another line having run
# is a gate with a precondition nobody states -- so state it here.
mkdir -p tmp
for _st in check_raw_assets_shipped_selftest.py check_web_audio_tier_selftest.py; do
  [ -f "${_RAW_TOOLS}/${_st}" ] || {
    echo "[deploy] BLOCKED: tools/${_st} is missing -- a guard whose arms cannot run is not a" >&2
    echo "        guard that passed." >&2
    exit 2; }
  if ! _ST_OUT="$(python3 "${_RAW_TOOLS}/${_st}" 2>&1)"; then
    printf '%s\n' "$_ST_OUT" | tail -20 >&2
    echo "[deploy] BLOCKED: tools/${_st} FAILED ITS OWN ARMS, so its verdict on this build would" >&2
    echo "        mean nothing. A present guard is not a working one." >&2
    exit 2
  fi
done
python3 "$_RAW_CHECK" builds/web/index.pck --src=src || {
  echo "[deploy] BLOCKED: an asset this build reads as raw bytes is not in the pack." >&2
  echo "        It reads fine in the editor; in THIS artifact the call returns empty." >&2
  exit 2; }

# gate 3d: the MIRROR of 3c. 3c asks whether a raw-bytes reader has raw bytes; this asks
# whether a load() consumer has an IMPORTED ARTIFACT. The same one-word setting decides both and
# decides them OPPOSITELY -- importer="keep" is REQUIRED for the overworld maps and FATAL for a
# sprite sheet, which returns null from load() and falls back to procedural art. Silent both ways.
# It follows the pointer rather than reading the file table: an imported asset resolves through
# its packed .import, so "is the png in the pack" is the wrong question in both directions.
_LOAD_CHECK="${_RAW_TOOLS}/check_loaded_assets_resolve.py"
_LOAD_SELFTEST="${_RAW_TOOLS}/check_loaded_assets_resolve_selftest.py"
[ -f "$_LOAD_CHECK" ] && [ -f "$_LOAD_SELFTEST" ] || {
  echo "[deploy] BLOCKED: check_loaded_assets_resolve.py or its selftest is missing -- nothing" >&2
  echo "        would check that a loaded asset has an artifact to load." >&2
  exit 2; }
if ! _ST_OUT="$(python3 "$_LOAD_SELFTEST" 2>&1)"; then
  printf '%s\n' "$_ST_OUT" | tail -20 >&2
  echo "[deploy] BLOCKED: check_loaded_assets_resolve FAILED ITS OWN ARMS, so its verdict on this" >&2
  echo "        build would mean nothing. A present guard is not a working one." >&2
  exit 2
fi
if ! python3 "$_LOAD_CHECK" builds/web/index.pck --src=src; then
  echo "[deploy] BLOCKED: an asset this build LOADS has no artifact in the pack." >&2
  echo "        load() returns null and the caller silently falls back." >&2
  exit 2
fi

echo "[deploy] gate 4/4: render smoke"
mkdir -p tmp
# --audio-driver Dummy: xvfb fakes the DISPLAY but not audio — without it the
# smoke blasts game music through the user's speakers (2026-07-08 complaint).
# Retry once: Xvfb intermittently dies mid-run on this box ("X connection
# broken", 3 distinct steps 2026-07-08/09) — a REAL regression fails twice;
# first attempt's log is kept as deploy_smoke.attempt1.log for comparison.
# SANDBOXED PROFILE. Gate 3b on the desktop chain has isolated its combat smoke since it was
# written (deploy_desktop.sh: HOME="$SMOKE_HOME"); this gate never did, and the gate-1 hardening
# of 2026-09-07 fixed the suite and stopped there — so a second writer kept running against
# struktured's live user:// on every web deploy. Measured 2026-09-09: 26 smoke screenshots sitting
# in his real profile under app_userdata/Cowardly Irregular/smoke/, one batch per deploy.
#
# TWO reasons, and the second is the one that makes this a correctness fix rather than tidiness:
#
#  (a) DATA. The smoke boots the real game and fights real battles. Nothing here nets or restores
#      user://, and saves/ is not protected by the suite's exclusion because the suite is not what
#      is running. Whatever it writes, stays.
#
#  (b) DETERMINISM. Godot loads settings.json at startup, so this gate currently inherits the
#      OPERATOR'S PERSONAL SETTINGS — his live profile carries battle_speed_index=2,
#      default_battle_speed=0.25, text_speed=fast. A gate whose result depends on who is running it
#      and how they like their battle speed is not a gate; it cannot be reproduced on another box
#      or in CI. A sandboxed profile means the smoke always tests DEFAULTS, which is what a new
#      player gets.
#
# Safe by inspection, checked before changing it: the smoke READS nothing from user://.
# ⛔ THIS USED TO CITE `GameLoop.gd:414-610` AND THE CLAIM WENT FALSE WITHOUT THE CLAIM
# CHANGING. The range was a proxy for the smoke's own code; the file moved and the range
# grew to cover 2 SaveSystem references, so a reader checking it found the sentence refuted
# by its own pointer — the worst kind of rot, because it argues for editing a working gate.
# Re-verified against the SYMBOL, 2026-09-17: inside GameLoop._maybe_run_battle_smoke,
# SaveSystem|has_save|load_game occurs 0 times and the only user:// it touches is
# user://smoke — and nothing downstream in this chain reads those shots back.
#
# XDG_DATA_HOME rather than HOME: it is the minimal redirect that moves user://, verified in both
# directions 2026-09-07 (sandboxed -> resolves inside the sandbox, bare -> his real profile). Safe
# HERE because this runs the project directly; it must NEVER wrap gate 2, whose --export-release
# needs the templates that live under the real XDG_DATA_HOME (see the ⛔ note above).
_SMOKE_XDG="$PWD/tmp/smoke_xdg"
mkdir -p "$_SMOKE_XDG"
_SMOKE_XDG="$(realpath "$_SMOKE_XDG")"   # its own realpath: smoke_redirect_proof.sh compares exact values
_SMOKE_REL="godot/app_userdata/Cowardly Irregular"
# ⛔ PROVE THE REDIRECT HELD, PER RUN. The sandbox above is the FIX; this is the CHECK, and
# until now only the desktop chain had one. deploy_desktop.sh takes a signature of his real
# profile before its boot smoke and verifies it after (:737/:753); the web smoke redirected
# and then trusted the redirect on the strength of a one-time manual verification from
# 2026-09-07, recorded in the comment above. A one-time check is not a per-run check, and
# this gate boots the real game and fights real battles on every publish.
# ⚠️ NOT $_UD: that is defined with ${XDG_DATA_HOME:-...}, so it would resolve to the SANDBOX
# whenever the caller already exported XDG_DATA_HOME -- i.e. it would compare the sandbox with
# itself and pass. His real profile is the unconditional path, as deploy_desktop.sh:200 has it.
_REAL_UD="${HOME}/.local/share/godot/app_userdata/Cowardly Irregular"
if [ ! -x tools/check_profile_untouched.sh ]; then
  echo "[deploy] BLOCKED: tools/check_profile_untouched.sh missing. Refusing to boot the game" >&2
  echo "        for the render smoke without a way to prove his saves survived it." >&2
  exit 3
fi
## His LIVE game on his real profile. This used to HOLD the whole web channel (.487: his autosave inside
## the --sig window false-REDs the verify below), which on .758 left the store split for hours. Now
## (cowir-main 20906) the redirect is proven POSITIVELY by tools/smoke_redirect_proof.sh on every run;
## the real-profile signature is kept as an ADDITIONAL check only when his game is NOT up, so a quiet
## box loses nothing. `|| _HG=$?` because under set -e a bare `cmd; ec=$?` never reaches its non-zero arm.
_HG=0; _HG_OUT="$(./tools/his_game_up.sh 2>&1)" || _HG=$?
[ -x tools/smoke_redirect_proof.sh ] || {
  echo "[deploy] BLOCKED: tools/smoke_redirect_proof.sh missing -- nothing would prove the smoke ran in its sandbox." >&2
  exit 3; }
if ! ./tools/smoke_redirect_proof.sh --check-value "$_SMOKE_XDG" "$HOME/.local/share"; then
  echo "[deploy] BLOCKED: the smoke sandbox value is not safe to hand to XDG_DATA_HOME (see above)." >&2
  exit 3
fi
_REAL_SIG_BEFORE=""
if [ "$_HG" = 1 ]; then
  _REAL_SIG_BEFORE="$(./tools/check_profile_untouched.sh --sig "$_REAL_UD")"
else
  echo "[deploy] his game is up (his_game_up.sh exit $_HG): the real-profile signature is SKIPPED this run;"
  echo "         the positive redirect proof decides isolation. $(printf '%s' "$_HG_OUT" | head -1)"
fi
## COWIR_SFX_LOG_CUES: per-cue [SFX] tracing is off in normal play (it was 27-41% of struktured's own
## logs) and ON here, because this log is machine-read and archived per publish rather than scrolled.
## A cue with ONE emitter is a stack frame, not noise: @cowir-overworld located the lever/physics crash
## from a `surprised_chime` line, which is played in exactly one function. Their call, 2026-10-12.
## .746: his live pad reached the smoke and opened the field menu mid-leg; hide pads like run_tests.sh.
_SMOKE_JAIL=(); if command -v bwrap > /dev/null && bwrap --dev-bind / / --tmpfs /dev/input true 2>/dev/null; then _SMOKE_JAIL=(bwrap --dev-bind / / --tmpfs /dev/input); fi
if [ ${#_SMOKE_JAIL[@]} -gt 0 ]; then echo "[deploy] smoke pads: hidden"; else echo "[deploy] smoke pads: VISIBLE (no usable bwrap)"; fi
xvfb_guard "[deploy]" || { echo "[deploy] BLOCKED: render smoke refused (no /tmp space for Xvfb / would fall back to Wayland)" >&2; exit 3; }
SMOKE_CMD=(env "XDG_DATA_HOME=$_SMOKE_XDG" "COWIR_SFX_LOG_CUES=1" "${_SMOKE_JAIL[@]}" xvfb-run -a timeout 300 godot --rendering-driver opengl3 --audio-driver Dummy -- --render-smoke)
## One smoke attempt with its redirect PROVEN: a watcher records the XDG_DATA_HOME the smoke process
## itself carried, then the verdict requires it to equal the sandbox, the engine's own boot log to have
## landed IN the sandbox, and nothing new in his profile's smoke/ or rotated logs. Any of those = a leak,
## which blocks outright (no retry). A smoke that FAILED before any process was seen did not run, so it
## keeps its retry; the retry is proven in full.
_smoke_proven() {
  # EVERY attempt starts from an EMPTY sandbox. A smoke leaves user:// state behind (measured on a real
  # run: 46 files, among them autobattle/profiles.json, the shader cache and its own smoke/*.png), and
  # this directory persists across attempt 2 of a retry, a --web-first / --resume-web re-run in the same
  # pubNNN tree, and any gates-only run in a worktree. Determinism (b) above says the smoke tests
  # DEFAULTS, what a new player gets; a leftover profiles.json is not that. Same class as the persisted
  # save_98 that poisoned the .760 pre-gate (cowir-main 21365). Guarded: only the realpath'd sandbox
  # that --check-value just approved is ever emptied.
  case "$_SMOKE_XDG" in "$(realpath "$PWD/tmp")"/smoke_xdg) ;; *)
    echo "[deploy] BLOCKED: refusing to empty '$_SMOKE_XDG': it is not this tree's tmp/smoke_xdg." >&2; exit 3 ;; esac
  find "$_SMOKE_XDG" -mindepth 1 -delete
  [ -z "$(find "$_SMOKE_XDG" -mindepth 1 | head -1)" ] || {
    echo "[deploy] BLOCKED: the smoke sandbox could not be emptied: $_SMOKE_XDG" >&2; exit 3; }
  touch tmp/smoke_since
  "${SMOKE_CMD[@]}" > tmp/deploy_smoke.log 2>&1 &
  local sp=$! wp ec=0
  ./tools/smoke_redirect_proof.sh --watch "$sp" tmp/smoke_env_seen.txt & wp=$!
  wait "$sp" || ec=$?
  wait "$wp" || true
  if [ "$ec" -ne 0 ] && [ ! -s tmp/smoke_env_seen.txt ]; then return "$ec"; fi
  if ! ./tools/smoke_redirect_proof.sh --verdict "$_SMOKE_XDG" tmp/smoke_env_seen.txt "$_SMOKE_REL" \
         "$HOME/.local/share" tmp/smoke_since; then
    echo "[deploy] BLOCKED: the render smoke's redirect is NOT proven (see [redirect] above). Refusing to" >&2
    echo "        keep running the game while it may be writing struktured's real profile." >&2
    exit 3
  fi
  return "$ec"
}
if ! _smoke_proven; then
  cp tmp/deploy_smoke.log tmp/deploy_smoke.attempt1.log
  echo "[deploy] smoke attempt 1 failed (xvfb flake?) — retrying once"
  if ! _smoke_proven; then
    echo "[deploy] BLOCKED: render smoke failed TWICE — see tmp/deploy_smoke.log (+ attempt1)" >&2; exit 3
  fi
fi
# The real-profile signature, ADDITIONALLY, when it was taken (his game was not up). The sandbox is
# passed so a RED can tell "he was playing" from "the redirect did not work".
if [ -n "$_REAL_SIG_BEFORE" ] && ! ./tools/check_profile_untouched.sh --verify "$_REAL_UD" "$_REAL_SIG_BEFORE" "$_SMOKE_XDG"; then
  echo "[deploy] BLOCKED: the render smoke touched struktured's real profile. Refusing to" >&2
  echo "        keep running the game against his live save data." >&2
  exit 3
fi
## The verdict AND the reason, through a reader that survives a log judged binary. The line this
## replaced was `grep "VERDICT" tmp/deploy_smoke.log`: it discarded @cowir-overworld's three
## distinct wipe failures (the thing that separates "re-run it" from "fix the tree"), and on a log
## holding one NUL byte it returns EMPTY WITH EXIT 0 — a publish that reports no verdict and
## passes. See tools/smoke_report.sh for both measurements and for why the gate itself is
## unaffected (GameLoop.gd:747 quits 1 on a FAIL, so the `if !` above already blocks).
## Which cues actually fired, to a FILE rather than to this log: the set is ~40 lines and belongs in
## the archived evidence, not in the publish narrative. One summary line here so a reader knows it
## exists. Only meaningful with COWIR_SFX_LOG_CUES=1 on SMOKE_CMD above; the tool names an untraced
## log rather than reporting an empty set from it.
if [ -x tools/cue_trace.sh ]; then
  ./tools/cue_trace.sh tmp/deploy_smoke.log > tmp/cue_trace.log 2>&1 || true
  command grep -a 'distinct key(s)\|SUBSTITUTED\|WITHOUT COWIR_SFX_LOG_CUES' tmp/cue_trace.log \
    | head -3 | sed 's/^/[deploy] /' || true
fi
if [ -x tools/smoke_report.sh ]; then
  ./tools/smoke_report.sh tmp/deploy_smoke.log || true
else
  echo "[deploy] note: tools/smoke_report.sh missing — falling back to a raw extract" >&2
  command grep -a "VERDICT" tmp/deploy_smoke.log || true
fi

echo "[deploy] gate 5/5: web boot smoke (the ACTUAL WASM build in headless chromium)"
# Retry once: headless chromium occasionally dies mid-run when the box is
# busy (live playtest + export on one GPU, 2026-07-11) — a REAL break fails twice.
if ./tools/web_smoke.sh > tmp/deploy_web_smoke.log 2>&1; then
  grep "WEB-SMOKE" tmp/deploy_web_smoke.log
else
  RC=$?
  if [ "$RC" = "3" ]; then
    echo "[deploy] WARNING: web smoke SKIPPED (WEB_SMOKE_OPTIONAL=1 was set) — desktop smoke still gated"
  elif [ "$RC" = "4" ]; then
    # The gate could not RUN. Retrying cannot conjure a playwright module, and the
    # old code path turned this into a WARNING and published anyway -- which is how
    # the only gate that boots the real WASM build could leave the deploy without
    # anyone choosing that. Same shape as the EC 124 rule above: say what actually
    # happened instead of retrying a thing that cannot succeed.
    cat tmp/deploy_web_smoke.log >&2
    echo "[deploy] BLOCKED: the web boot smoke could not RUN (it did not fail to boot)." >&2
    echo "        No second attempt: a retry cannot install a missing module." >&2
    exit 5
  else
    cp tmp/deploy_web_smoke.log tmp/deploy_web_smoke.attempt1.log
    # NAME THE STAGE. Every failure used to read "failed to boot" -- .488 booted fine and failed at
    # stage 4, and the label sent diagnosis to boot first. The smoke's own log says which stage.
    echo "[deploy] web smoke attempt 1 failed: $(bash tools/web_smoke_reason.sh tmp/deploy_web_smoke.attempt1.log)"
    echo "[deploy]   retrying once (a busy box can kill headless chromium mid-run)"
    if ./tools/web_smoke.sh > tmp/deploy_web_smoke.log 2>&1; then
      grep "WEB-SMOKE" tmp/deploy_web_smoke.log
    else
      RC=$?
      if [ "$RC" = "3" ]; then
        echo "[deploy] WARNING: web smoke SKIPPED on retry (WEB_SMOKE_OPTIONAL=1) — desktop smoke still gated"
      elif [ "$RC" = "4" ]; then
        cat tmp/deploy_web_smoke.log >&2
        echo "[deploy] BLOCKED: the web boot smoke could not RUN on the retry either." >&2
        exit 5
      else
        echo "[deploy] BLOCKED: the web smoke failed TWICE." >&2
        echo "  attempt 1: $(bash tools/web_smoke_reason.sh tmp/deploy_web_smoke.attempt1.log)" >&2
        echo "  attempt 2: $(bash tools/web_smoke_reason.sh tmp/deploy_web_smoke.log)" >&2
        echo "  logs: tmp/deploy_web_smoke.log (+ .attempt1.log) and the tmp/web_smoke_*.png screenshots" >&2
        exit 5
      fi
    fi
  fi
fi

# --gates-only stops HERE, before anything outward-facing. Every gate above is local: suite,
# export, pck size, render smoke, WASM boot smoke. Verifying that main is shippable is a thing
# people legitimately want, and until now the only way to do it was to read this file to the end
# and confirm the push below wouldn't fire — or hand-roll the sequence. Making the safe path
# supported is cheaper than trusting everyone to check. Publishing still requires struktured's
# explicit per-deploy approval; this flag does not grant it, it removes the reason to skip asking.
if [ "$PUBLISH" != "1" ]; then
  echo "[deploy] gate 6/6: SKIPPED — ALL GATES PASSED for ${VERSION}. Nothing pushed."
  echo "[deploy] build is in builds/web/ — publishing needs struktured's explicit approval."
  echo "[deploy] to publish: tools/deploy_web.sh --publish ${VERSION}"
  exit 0
fi

# Same defect as deploy_desktop.sh carried, same fix — see its comment at VERSION for the
# measurement. This script exports the working tree (or a stage built FROM it), so the tag
# is a label and never the built commit. `-dirty` because a dirty export is reproducible
# from no SHA at all.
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
echo "[deploy] pushing to ${ITCH_TARGET} (userversion ${USERVERSION})"
echo "[deploy]   tag ${VERSION} is a LABEL; ${BUILD_SHA} is the tree that was exported"
"${BUTLER_BIN}" push builds/web/ "${ITCH_TARGET}" --userversion "${USERVERSION}"
# ── post-push confirmation: BOUNDED, and advisory ───────────────────────────
# This was `until … ; do sleep 8; done` — an UNBOUNDED wait. If the version never registered,
# the web chain hung forever: no timeout, no diagnosis, and publish_all blocked behind it
# indefinitely. deploy_desktop.sh's own comment recorded this ("deploy_web.sh's equivalent
# loop has no timeout"), and the asymmetry survived because the desktop side was the one that
# had recently misbehaved.
#
# An infinite hang is the worst of the three possible failures here. A RED at least says
# something; this said nothing and stopped the batch by never returning — and it is the
# quietest way for an hourly publish cadence to stop, because absence is what you notice last.
#
# Bounded to the same budget as the desktop chain, and ADVISORY for the same reason: the push
# itself is fatal and already covered by `set -euo pipefail` above; the authoritative check is
# store-wide and runs in publish_all after the last channel.
CONFIRM_BUDGET="${CONFIRM_BUDGET:-900}"
CONFIRMED=0
_waited=0
while [ "$_waited" -lt "$CONFIRM_BUDGET" ]; do
    # ⛔ NOT `butler status | grep -q`. This file's own header (line 38) records that
    # `git tag | head -1` dies under `set -o pipefail` — head closes the pipe, git takes
    # SIGPIPE, pipefail propagates 141. `grep -q` does the same thing: it exits the instant it
    # MATCHES, so a successful confirmation is exactly when the producer gets SIGPIPE.
    #
    # Measured 2026-09-17: exit 0, three for three — because butler's output is 1052 bytes and
    # fits the 64 KiB pipe buffer, so it finishes writing before grep exits. Correct by OUTPUT
    # SIZE, not by construction. Add channels or a more verbose butler and the confirmation
    # loop inverts: a successful upload reads as unconfirmed, and the loop burns its full
    # 900-second budget before reporting a failure that did not happen.
    #
    # The same hazard, one line apart in kind, already cost this file a documented fix.
    _st="$("${BUTLER_BIN}" status "${ITCH_TARGET}" 2>/dev/null)"
    # A here-string: with a pipe the miss starts well under 64 KiB (an 18 KB list missed 7-100%, 2026-12-23).
    if grep -q "${VERSION}" <<<"$_st"; then
        CONFIRMED=1; break
    fi
    sleep 8; _waited=$((_waited+8))
done

if [ "$CONFIRMED" -eq 1 ]; then
    # Witness the VERSION, not the channel name. The old line here was `status | grep web`,
    # which selects a row by CHANNEL — so the line a human reads as proof looks identical for
    # any version on that channel.
    #
    # Being precise about what that was and wasn't, because I first wrote it down as worse
    # than it is: it was NOT a false outcome. The `until` loop above it had already matched
    # the VERSION, so by the time `grep web` ran the build genuinely had landed. It was a WEAK
    # WITNESS — correct conclusion, evidence that cannot vary with it — not the
    # precondition-for-outcome substitution deploy_desktop.sh had. Measured: with a stub whose
    # status names the channel but a DIFFERENT version, the old form never reaches this line
    # at all; it hangs in the loop above (exit 124 at a 25s cutoff). The hang is the defect.
    "${BUTLER_BIN}" status "${ITCH_TARGET}" 2>&1 | grep -a "${VERSION}" || true
    echo "[deploy] LIVE: ${VERSION} — https://struktured.itch.io/cowardly-irregular"
else
    echo "[deploy] PUSHED, NOT YET CONFIRMED: ${VERSION} has not appeared in butler status" >&2
    echo "         after ${CONFIRM_BUDGET}s. butler reported the push succeeded; itch may still" >&2
    echo "         be processing. NOT failing — the authoritative check is tools/store_status.sh" >&2
    echo "         across all three channels, which publish_all asserts after the last one." >&2
    echo "         Verify before assuming it shipped: https://itch.io/dashboard" >&2
    "${BUTLER_BIN}" status "${ITCH_TARGET}" >&2 || true
fi
