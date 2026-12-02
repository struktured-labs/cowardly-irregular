#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""Prove the web pck contains everything the export OWES, by derivation not by size.

WHY THIS EXISTS
---------------
make_web_stage.sh gates the pck on size, and only in one direction:

    [ "$SZ" -ge "$PCK_LIMIT" ] && BLOCKED        # too big
    (no lower bound)

A build that LOST content shrinks, so it passes with MORE headroom and reports a better
number: "pck 164.8 MiB · headroom 25.0 MiB · FITS" reads healthier the more has gone
missing. The failure drives the metric AWAY from the threshold.

There was a shrink guard. I wrote it, and it covers music only:

    PACKED=$(grep -c 'Storing File.*assets/audio/music/' ...)
    [ "$PACKED" -ge "$EXPECT" ] || BLOCKED

Measured on a real build: 3326 files packed, 161 guarded (4.8%), 3165 unguarded (95.2%) —
sprites, cutscenes, scripts, every imported asset. And the comment directly above that guard
already said "A shrinking pck is ALSO what dropping content looks like, so size alone cannot
tell success from regression." The hazard was named correctly and then one asset class was
guarded, because that was the class I was worried about that week. A correct comment above a
partial guard is stronger camouflage than no comment at all.

WHY A FLOOR WOULD HAVE BEEN WRONG
---------------------------------
The obvious fix is a minimum pck size or a minimum file count from the last good build. That
is residual-only calibration: a floor at the observed minimum blesses any dropout smaller than
historical churn AND goes stale the moment content lands. Wrong in two directions at once, and
both worsen with time. A bound from the CONTRACT survives the corpus changing; a bound from
the corpus does not.

WHAT THE CONTRACT IS
--------------------
Godot already writes down what it owes, per file:

  * every `<asset>.import` declares `dest_files` — the artifacts that source produces
  * every non-excluded `.gd` compiles to exactly one `.gdc`
  * every non-excluded `.tscn` exports to exactly one `.scn`

"Non-excluded" means: not matched by the preset's exclude_filter, and not under a directory
holding a .gdignore (godot never scans those at all).

So the question "did the build come out whole" has an exact answer with no dial in it, and a
missing artifact is named rather than inferred from a number moving.

Verified on v3.33.293-alpha's real exports:

    Web    1229 imported + 281 .gdc + 7 .scn = 1517 owed, 0 missing, of 3326 stored (45.6%)
    Linux  1519 owed, 0 missing, of 3329 stored
    Windows Desktop  same as Linux

⚠️ I FIRST PUBLISHED 2746 OWED AND "82.6% COVERAGE". Both were wrong, inflated almost exactly
2x, and the cause is worth keeping: an .import declares its artifact TWICE — once as `path=`
and once inside `dest_files=[...]` — so a bare `"res://…"` scan counted every asset in both
places. The tell was a control: deleting ONE line from a real export log reported "2 thing(s)
missing", the same artifact listed twice. A doubled count is invisible in the clean case,
because 0 missing is 0 either way; it only surfaces when something actually breaks.

Fixed by scoping to the dest_files block and deduping per file. Against the previous music
guard's 161 entries (4.8%) this is still a 9.4x widening — it is simply not 82.6%.

WHAT IT DOES NOT COVER, stated so the number is not read as "everything"
-----------------------------------------------------------------------
The uncovered ~54% is engine and project furniture the export synthesises rather than derives
from a source file — project.godot, exported scene bundles' own index entries, shader caches,
and the .import sidecars themselves. None has a per-file declaration to check against, so they
are OUT of scope rather than silently assumed fine.

Usage:  check_pck_complete.py <stage-dir> <export-log> [preset-name]
        check_pck_complete.py --selftest
Exit:   0 complete · 4 something the export owed is missing · 2 could not evaluate
"""
import fnmatch
import os
import re
import sys
import tempfile

class Unevaluable(Exception):
    """Cannot evaluate — distinct from 'evaluated and found incomplete'.

    Previously these paths used `raise Unevaluable(msg)`, which exits 1. The selftest caught
    the exception and MAPPED it to 2 itself, so the suite asserted an exit code the shipped
    program never produced. The test agreed with an intention rather than with the binary.
    """


STORED_RE = re.compile(r'Storing File: res://(\S+)')
# dest_files ONLY. An .import declares the same artifact in `path=` AND in `dest_files=`,
# so a bare `"res://…"` scan counts every asset TWICE — measured: one deleted log line
# reported "2 thing(s) missing", the same artifact listed twice, and the owed total was
# inflated from 1375 to 2750. dest_files is the contractual line: what this source PRODUCES.
DEST_LINE_RE = re.compile(r'dest_files\s*=\s*\[([^\]]*)\]')
DEST_RE = re.compile(r'"res://([^"]+)"')


def _exclusions(stage, preset="Web"):
    """The Web preset's exclude_filter, with the parse ASSERTED.

    str.find returns -1 on a miss and Python slices happily with it, so an unasserted parse
    yields a plausible-looking pattern list built from the file header. This is the same
    hardened parse make_web_stage.sh already uses, and for the same reason.
    """
    p = os.path.join(stage, "export_presets.cfg")
    if not os.path.isfile(p):
        raise Unevaluable(f"[pck] BLOCKED: {p} not found — cannot derive what the export owes.")
    s = open(p, encoding="utf-8", errors="replace").read()
    # EXACT preset name. "Web", "Linux" and "Windows Desktop" are distinct strings, but a
    # prefix search would be a live hazard the day someone adds "Web (debug)" — and the
    # failure would be silent, deriving the wrong preset's exclusions and then reporting a
    # confident completeness verdict against them.
    i = s.find(f'name="{preset}"')
    j = s.find('exclude_filter="', i)
    k = s.find('"', j + 16)
    if i < 0 or j < 0 or k < 0:
        raise Unevaluable(
            f'[pck] BLOCKED: could not locate the {preset} preset\'s exclude_filter in {p} '
            f'(name="{preset}" at {i}, exclude_filter at {j}, closing quote at {k}). '
            f'Fix this parse rather than letting it derive from garbage.')
    # ⛔ AND IT MUST BE THIS PRESET'S OWN. find(..., i) takes the NEXT exclude_filter after the
    # name, which belongs to `preset` only because `preset` currently HAS one. Measured
    # 2026-09-11: remove Web's and this returns ANDROID's — which carries no assets/audio
    # patterns, so every excluded track reads as shipping and the completeness verdict is
    # confidently wrong. The section boundary is the bound the parse was missing.
    nxt = s.find('[preset.', i)
    if 0 <= nxt < j:
        raise Unevaluable(
            f'[pck] BLOCKED: the {preset} preset has no exclude_filter of its own — the next '
            f'one at {j} belongs to a LATER preset (section boundary at {nxt}). Refusing to '
            f"derive {preset}'s owed content from another platform's exclusions.")
    return [x.strip() for x in s[j + 16:k].split(",") if x.strip()]


def _is_excluded(rel, pats):
    return any(fnmatch.fnmatch(rel, p) or rel.startswith(p.rstrip('*')) for p in pats)


def _desktop_only(stage, preset):
    """Music masters the manifest marks `desktop_only`: the Web pck must NOT carry them.

    make_web_stage.sh writes these into the staged Web exclude_filter, but this gate also runs
    against the repo root (deploy_web.sh), whose cfg never lists them. So the manifest is the
    one source both read; only the Web preset honours it, and desktop still owes every master.
    """
    if preset != "Web":
        return set()
    p = os.path.join(stage, "data", "music_manifest.json")
    if not os.path.isfile(p):
        return set()
    import json
    m = json.load(open(p, encoding="utf-8"))
    m = m.get("tracks", m) if isinstance(m, dict) else {}
    out = set()
    for entry in m.values():
        if isinstance(entry, dict) and entry.get("desktop_only") is True and entry.get("file"):
            out.add(str(entry["file"]).replace("res://", ""))
    return out


def _walk(stage):
    """os.walk over what godot itself scans: never .git or .godot, and never a directory that
    holds a .gdignore — godot skips it and everything under it, so it owes nothing.

    Without this, keeping itch-assets/ out of the pack with a .gdignore (25 MB of store
    screenshots, measured in the v3.33.549 builds) BLOCKED the build that fixed it: four archived
    capture scripts under itch-assets/capture-history/*/tools/ still counted as owed, and the log
    read ".gd -> .gdc: 302 on disk, 298 packed". The exclude_filter is not the only exclusion.
    """
    for root, dirs, files in os.walk(stage):
        dirs[:] = [d for d in dirs if d not in ('.git', '.godot')
                   and not os.path.exists(os.path.join(root, d, '.gdignore'))]
        yield root, files


def evaluate(stage, logpath, preset="Web"):
    pats = _exclusions(stage, preset)
    if not os.path.isfile(logpath):
        raise Unevaluable(f"[pck] BLOCKED: export log {logpath} not found — an absent log is "
                         f"not an empty one, and neither is evidence of a complete pck.")
    log = open(logpath, encoding="utf-8", errors="replace").read()
    stored = set(STORED_RE.findall(log))
    if not stored:
        raise Unevaluable("[pck] BLOCKED: the export log lists no stored files at all. That is a "
                         "broken log or a failed export, not a complete build.")

    owed, missing, leaked = 0, [], []
    desktop_only = _desktop_only(stage, preset)

    # 1. imported assets — godot's own per-source declaration
    for root, files in _walk(stage):
        for f in files:
            if not f.endswith('.import'):
                continue
            rel = os.path.relpath(os.path.join(root, f), stage)
            if _is_excluded(rel, pats) or _is_excluded(rel[:-7], pats):
                continue
            txt = open(os.path.join(root, f), encoding="utf-8", errors="replace").read()
            dests = set()
            for block in DEST_LINE_RE.findall(txt):
                for dest in DEST_RE.findall(block):
                    if dest.startswith('.godot/imported/'):
                        dests.add(dest)
            if rel[:-7] in desktop_only:
                # Not owed on web — and if it shipped anyway, the exclusion did not take.
                leaked += [f"{d}   (desktop_only {rel[:-7]})" for d in sorted(dests) if d in stored]
                continue
            for dest in sorted(dests):
                owed += 1
                if dest not in stored:
                    missing.append(f"{dest}   (owed by {rel})")

    # 2. scripts and scenes — a 1:1 mapping, so a COUNT is exact here rather than a proxy
    counts = {}
    for ext, packed_ext in (('.gd', '.gdc'), ('.tscn', '.scn')):
        on_disk = []
        for root, files in _walk(stage):
            for f in files:
                if f.endswith(ext):
                    rel = os.path.relpath(os.path.join(root, f), stage)
                    if not _is_excluded(rel, pats):
                        on_disk.append(rel)
        packed = [p for p in stored if p.endswith(packed_ext)]
        counts[ext] = (len(on_disk), len(packed))
        owed += len(on_disk)
        if len(packed) < len(on_disk):
            missing.append(f"{len(on_disk) - len(packed)} missing {packed_ext} "
                           f"({len(on_disk)} {ext} on disk, {len(packed)} packed)")

    print(f"[pck] contract: {owed} artifact(s) owed by the stage")
    print(f"[pck]   imported assets declared by .import dest_files")
    for ext, (d, p) in counts.items():
        print(f"[pck]   {ext} -> {'.gdc' if ext == '.gd' else '.scn'}: {d} on disk, {p} packed")
    print(f"[pck]   stored entries in the pck: {len(stored)}")
    if desktop_only:
        print(f"[pck]   desktop_only music not owed on web: {len(desktop_only)}")
    if leaked:
        print(f"[pck] BLOCKED: {len(leaked)} desktop_only track(s) are IN the web pck — the "
              f"exclusion did not take, and the web budget assumed they were absent.", file=sys.stderr)
        for m in leaked[:20]:
            print(f"        {m}", file=sys.stderr)
        return 4

    if missing:
        print(f"[pck] BLOCKED: {len(missing)} thing(s) the export OWED are not in the pck.",
              file=sys.stderr)
        print("      The pck did not merely shrink — these are named, and a size gate cannot",
              file=sys.stderr)
        print("      see them because a smaller pck passes with MORE headroom.", file=sys.stderr)
        for m in missing[:20]:
            print(f"        {m}", file=sys.stderr)
        if len(missing) > 20:
            print(f"        ... and {len(missing) - 20} more", file=sys.stderr)
        return 4
    print("[pck] complete: everything the stage owes is in the pck")
    return 0


# ── self-test ────────────────────────────────────────────────────────────────
# Builds a miniature stage and a synthetic export log, and runs the SHIPPED evaluate().
# Both outcomes are required: a check that has only ever returned 0 is a claim about the
# check, not about the pck.
def selftest():
    passed = failed = 0
    saw_ok = saw_block = False

    def arm(name, want, fn):
        nonlocal passed, failed, saw_ok, saw_block
        try:
            got = fn()
        except Unevaluable:
            got = 2   # the SAME mapping main() applies; see Unevaluable's docstring
        if got == 0:
            saw_ok = True
        if got == 4:
            saw_block = True
        if got == want:
            passed += 1
            print(f"  ok    {name:52} exit {got}")
        else:
            failed += 1
            print(f"  FAIL  {name:52} exit {got} (wanted {want})")

    with tempfile.TemporaryDirectory() as d:
        stage = os.path.join(d, "stage")
        os.makedirs(os.path.join(stage, "assets", "sprites"))
        os.makedirs(os.path.join(stage, "src"))
        os.makedirs(os.path.join(stage, "tools"))
        open(os.path.join(stage, "export_presets.cfg"), "w").write(
            '[preset.0]\nname="Web"\nexclude_filter="tools/*, assets/sprites/skip_*.png"\n')
        open(os.path.join(stage, "assets/sprites/hero.png"), "w").write("x")
        open(os.path.join(stage, "assets/sprites/hero.png.import"), "w").write(
            '[remap]\ndest_files=["res://.godot/imported/hero.png-aaa.ctex"]\n')
        open(os.path.join(stage, "assets/sprites/skip_me.png"), "w").write("x")
        open(os.path.join(stage, "assets/sprites/skip_me.png.import"), "w").write(
            '[remap]\ndest_files=["res://.godot/imported/skip_me.png-bbb.ctex"]\n')
        open(os.path.join(stage, "src/Game.gd"), "w").write("extends Node\n")
        open(os.path.join(stage, "tools/helper.gd"), "w").write("extends Node\n")

        def write_log(entries):
            p = os.path.join(d, "export.log")
            open(p, "w").write("".join(f"\tsavepack: step 2: Storing File: res://{e}\n" for e in entries))
            return p

        COMPLETE = [".godot/imported/hero.png-aaa.ctex", "src/Game.gdc"]
        arm("complete pck", 0, lambda: evaluate(stage, write_log(COMPLETE)))

        # THE CASE THE SIZE GATE CANNOT SEE: an artifact silently absent. The pck is SMALLER,
        # so the size gate passes with more headroom and reports a better number.
        arm("an imported asset missing", 4,
            lambda: evaluate(stage, write_log(["src/Game.gdc"])))
        arm("a compiled script missing", 4,
            lambda: evaluate(stage, write_log([".godot/imported/hero.png-aaa.ctex"])))

        # An EXCLUDED source must not be owed — otherwise the check blocks every correct
        # build, which is how a guard gets disabled.
        #
        # ASSERT ON THE OWED COUNT, NOT THE EXIT CODE. Checking exit 0 here would be a
        # duplicate of "complete pck": it passes for the same reason and would still pass if
        # exclusions were ignored in a way that happened not to change the verdict. The
        # stage contains 4 candidate sources (hero.png, skip_me.png, src/Game.gd,
        # tools/helper.gd); exactly 2 survive the filter, so 2 is the number that proves the
        # exclusion ran.
        import io as _io, contextlib as _ctx

        def _owed(log):
            buf = _io.StringIO()
            with _ctx.redirect_stdout(buf):
                evaluate(stage, log)
            m = re.search(r'contract: (\d+) artifact', buf.getvalue())
            return int(m.group(1)) if m else -1

        got = _owed(write_log(COMPLETE))
        if got == 2:
            passed += 1
            print(f"  ok    {'excluded sources are not owed (2 of 4)':52} owed {got}")
        else:
            failed += 1
            print(f"  FAIL  {'excluded sources are not owed (2 of 4)':52} owed {got} (wanted 2)")

        # ...and that arm must be able to fail: with an empty filter all 4 are owed.
        open(os.path.join(stage, "export_presets.cfg"), "w").write(
            '[preset.0]\nname="Web"\nexclude_filter=""\n')
        got_all = _owed(write_log(COMPLETE))
        open(os.path.join(stage, "export_presets.cfg"), "w").write(
            '[preset.0]\nname="Web"\nexclude_filter="tools/*, assets/sprites/skip_*.png"\n')
        if got_all == 4:
            passed += 1
            print(f"  ok    {'CONTROL: empty filter owes all 4':52} owed {got_all}")
        else:
            failed += 1
            print(f"  FAIL  {'CONTROL: empty filter owes all 4':52} owed {got_all} (wanted 4)")

        # A .gdignore'd directory owes nothing: godot never imports or compiles under it. Assert
        # the owed COUNT (same reason as above), then remove the .gdignore and require the same
        # files to be owed and to BLOCK — the control that proves the prune, not the filter,
        # is what excluded them.
        os.makedirs(os.path.join(stage, "store", "tools"))
        open(os.path.join(stage, "store/shot.png.import"), "w").write(
            '[remap]\ndest_files=["res://.godot/imported/shot.png-ccc.ctex"]\n')
        open(os.path.join(stage, "store/tools/probe.gd"), "w").write("extends Node\n")
        open(os.path.join(stage, "store/.gdignore"), "w").write("")
        got_gd = _owed(write_log(COMPLETE))
        if got_gd == 2:
            passed += 1
            print(f"  ok    {'a .gdignore dir owes nothing (2 owed)':52} owed {got_gd}")
        else:
            failed += 1
            print(f"  FAIL  {'a .gdignore dir owes nothing (2 owed)':52} owed {got_gd} (wanted 2)")
        arm("a .gdignore dir: complete pck still passes", 0,
            lambda: evaluate(stage, write_log(COMPLETE)))
        os.remove(os.path.join(stage, "store/.gdignore"))
        got_nogd = _owed(write_log(COMPLETE))
        if got_nogd == 4:
            passed += 1
            print(f"  ok    {'CONTROL: without .gdignore it owes 2 more':52} owed {got_nogd}")
        else:
            failed += 1
            print(f"  FAIL  {'CONTROL: without .gdignore it owes 2 more':52} owed {got_nogd} (wanted 4)")
        arm("CONTROL: without .gdignore the same pck BLOCKS", 4,
            lambda: evaluate(stage, write_log(COMPLETE)))
        import shutil as _sh
        _sh.rmtree(os.path.join(stage, "store"))

        # desktop_only music (data/music_manifest.json): not owed on Web, owed on desktop, and
        # a BLOCK if it shipped on Web anyway. Owed counts again, for the reason given above.
        os.makedirs(os.path.join(stage, "assets/audio/music"))
        os.makedirs(os.path.join(stage, "data"))
        open(os.path.join(stage, "assets/audio/music/boss_x.ogg.import"), "w").write(
            '[remap]\ndest_files=["res://.godot/imported/boss_x.ogg-ddd.oggvorbisstr"]\n')
        _man = os.path.join(stage, "data/music_manifest.json")
        _flag = lambda on: open(_man, "w").write(
            '{"boss_x": {"file": "res://assets/audio/music/boss_x.ogg"%s}}' % (', "desktop_only": true' if on else ""))
        BOSS = ".godot/imported/boss_x.ogg-ddd.oggvorbisstr"
        _flag(True)
        got_do = _owed(write_log(COMPLETE))
        if got_do == 2:
            passed += 1
            print(f"  ok    {'desktop_only: not owed on Web (2 owed)':52} owed {got_do}")
        else:
            failed += 1
            print(f"  FAIL  {'desktop_only: not owed on Web (2 owed)':52} owed {got_do} (wanted 2)")
        arm("desktop_only: absent from the Web pck passes", 0,
            lambda: evaluate(stage, write_log(COMPLETE)))
        arm("desktop_only: SHIPPED on Web anyway BLOCKS", 4,
            lambda: evaluate(stage, write_log(COMPLETE + [BOSS])))
        _cfg = os.path.join(stage, "export_presets.cfg"); _web_cfg = open(_cfg).read()
        open(_cfg, "w").write(_web_cfg + '[preset.1]\nname="Linux"\nexclude_filter="tools/*, assets/sprites/skip_*.png"\n')
        arm("desktop_only: desktop still owes it", 4,
            lambda: evaluate(stage, write_log(COMPLETE), "Linux"))
        arm("CONTROL: desktop with it shipped passes", 0,
            lambda: evaluate(stage, write_log(COMPLETE + [BOSS]), "Linux"))
        open(_cfg, "w").write(_web_cfg)
        _flag(False)
        arm("CONTROL: flag removed, absent BLOCKS (owed again)", 4,
            lambda: evaluate(stage, write_log(COMPLETE)))
        arm("CONTROL: flag removed, shipped passes", 0,
            lambda: evaluate(stage, write_log(COMPLETE + [BOSS])))
        _sh.rmtree(os.path.join(stage, "assets/audio"))
        _sh.rmtree(os.path.join(stage, "data"))

        arm("empty export log", 2, lambda: evaluate(stage, write_log([])))
        arm("export log missing", 2, lambda: evaluate(stage, os.path.join(d, "nope.log")))

        bad = os.path.join(d, "badstage")
        os.makedirs(bad)
        open(os.path.join(bad, "export_presets.cfg"), "w").write("[preset.0]\nname=\"Linux\"\n")
        arm("Web preset absent — parse must not guess", 2,
            lambda: evaluate(bad, write_log(COMPLETE)))

    print()
    print(f"selftest: {passed} passed, {failed} failed")
    if not (saw_ok and saw_block):
        print(f"selftest: BROKEN — outcomes seen: complete={saw_ok} blocked={saw_block}; "
              f"both required", file=sys.stderr)
        return 1
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--selftest":
        sys.exit(selftest())
    if len(sys.argv) not in (3, 4):
        print("usage: check_pck_complete.py <stage-dir> <export-log> [preset-name]",
              file=sys.stderr)
        sys.exit(2)
    try:
        sys.exit(evaluate(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else "Web"))
    except Unevaluable as e:
        print(str(e), file=sys.stderr)
        sys.exit(2)
