#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""`producer | grep -q PATTERN` under pipefail can say NOT FOUND about a match. Refuse new ones.

grep exits at the match, the producer takes SIGPIPE on the rest, and pipefail makes that the pipeline's
status. bash's printf writes a line at a time, so no size is safe: with the match on line 1, 768 B missed
4 of 2000 and 11 KB missed 726 (2026-12-23). It blocked the first .930 publish, and in gd_check.sh a miss
printed "ok" over a script error. Write `grep -q PATTERN <<<"$text"` instead.

Every tools/ shell script that turns pipefail on is read. KNOWN holds the sites that were there when this
guard landed, mostly selftest matchers, none in the publish chain: a file may have FEWER than its number, never more.

    python3 tools/check_quiet_grep.py [FILE...]     exit 0 none new · 1 a new one · 2 nothing could be read
    python3 tools/check_quiet_grep.py --selftest
"""
import contextlib
import io
import re
import subprocess
import sys
import tempfile

# Without ".sh": derive_selftest_corpus.py reads a tool's full name here as a call, and would make every publish run its selftest.
KNOWN = {
    "tools/capture_is_live": 4,
    "tools/check_audio_decodes_selftest": 1,
    "tools/check_fold_train": 8,
    "tools/check_store_assets": 1,
    "tools/cue_trace": 1,
    "tools/cut_tag": 1,
    "tools/fold_gate/chain_when_quiet": 3,
    "tools/fold_gate/fold": 1,  # -m1 captured with `|| true`: the text is used, the status is not
    "tools/fold_gate/fold_selftest": 1,
    "tools/fold_gate/queue_tip": 3,
    "tools/gd_code_lines": 1,
    "tools/pre_ready_guards": 1,
    "tools/quartus_guard": 8,
    "tools/reap_probe": 1,
    "tools/report_split_store_selftest": 2,
    "tools/smoke_report": 1,
    "tools/verify_symbols_in_tree": 1,
}

PIPEFAIL = re.compile(r"^\s*set\s+[^#\n]*pipefail", re.M)
# -m N stops reading at its Nth match, so its producer takes the same SIGPIPE as -q's.
QUIET = re.compile(r"\|\s*(?:command\s+)?[ef]?grep(?:\s+-[-\w=]+)*?\s+(?:-[a-zA-Z]*q[a-zA-Z]*|--quiet|--silent|-[a-zA-Z]*m\s*\d+|--max-count[= ]\d+)(?!\w)")


def logical(text):
    """(line number, command) with continuations joined, comments and heredoc bodies left out."""
    out, buf, start, end = [], "", 0, None
    for i, line in enumerate(text.split("\n"), 1):
        if end is not None:
            if line.strip() == end:
                end = None
            continue
        if not buf:
            start = i
            if line.lstrip().startswith("#"):
                continue
        # A line that ends in | goes on, exactly as one that ends in a backslash does.
        if line.endswith("\\") or line.rstrip().endswith("|"):
            buf += line.rstrip("\\") + " "
            continue
        out.append((start, buf + line))
        buf = ""
        m = re.search(r"(?<!<)<<-?\s*['\"]?(\w+)['\"]?", line)
        if m:
            end = m[1]
    if buf:
        out.append((start, buf))
    return out


def sites(text):
    if not PIPEFAIL.search(text):
        return []
    found = []
    for n, cmd in logical(text):
        cmd = re.sub(r"\s#\s.*$", "", cmd)
        for m in QUIET.finditer(cmd):
            # `bash -c "a | grep -q b"` is another shell, without this one's pipefail.
            if re.search(r"""\b(?:ba)?sh\s+-c\s+(?:"[^"]*|'[^']*)$""", cmd[:m.start()]):
                continue
            found.append((n, cmd.strip()))
    return found


def main(argv):
    paths = argv
    if not paths:
        got = subprocess.run(["git", "ls-files", "tools/*.sh", "tools/**/*.sh", "tools/*.tmpl", "tools/**/*.tmpl"], capture_output=True, text=True)
        paths = sorted(set(got.stdout.split()))
    read = new = 0
    for p in paths:
        try:
            found = sites(open(p, encoding="utf-8", errors="replace").read())
        except OSError as e:
            print(f"[quiet-grep] cannot read {p}: {e}", file=sys.stderr)
            continue
        read += 1
        allowed = KNOWN.get(p.removesuffix(".sh"), 0)
        if len(found) > allowed:
            new += len(found) - allowed
            print(f"[quiet-grep] {p}: {len(found)} pipe(s) into a quiet grep under pipefail, {allowed} allowed:", file=sys.stderr)
            for n, cmd in found:
                print(f"    {p}:{n}: {cmd[:150]}", file=sys.stderr)
        elif len(found) < allowed:
            print(f"[quiet-grep] {p} is down to {len(found)}; lower its number in KNOWN from {allowed}")
    if not read:
        print("[quiet-grep] BLOCKED: read no scripts, so this says nothing", file=sys.stderr)
        return 2
    if new:
        print("[quiet-grep] a match can read as missing there; write: grep -q PATTERN <<<\"$text\"", file=sys.stderr)
        return 1
    print(f"[quiet-grep] {read} script(s), 0 new ({sum(KNOWN.values())} known, none in the publish chain)")
    return 0


def selftest():
    P, fails = "set -uo pipefail\n", []

    def ok(label, text, want):
        got = len(sites(text))
        print(f"  {'ok  ' if got == want else 'FAIL'} {label}" + ("" if got == want else f" (got {got}, want {want})"))
        if got != want:
            fails.append(label)

    ok("printf into grep -q", P + 'if printf "%s" "$x" | grep -q pat; then :; fi', 1)
    ok("...with command, more flags and -q among others", P + "a | command grep -a -Fxq -- b", 1)
    ok("...--quiet", P + "a | grep --quiet b", 1)
    ok("egrep and fgrep (cowir-adhoc 38218)", P + "a | egrep --quiet b\na | fgrep -q b", 2)
    ok("-m1, -m 1 and --max-count: the same early exit", P + "a | grep -m1 b\na | grep -am 1 b\na | grep --max-count=1 b", 3)
    ok("two on one line", P + "a | grep -q b && c | grep -qi d", 2)
    ok("across a backslash", P + "a \\\n  | grep -q b", 1)
    ok("the flag alone on the next line", P + "a | grep \\\n  -q b", 1)
    ok("across a trailing pipe", P + "a |\n  grep -q b", 1)
    ok("pipefail set later in the file", "x\nset -o pipefail\na | grep -q b", 1)
    ok("no pipefail: safe", "set -eu\na | grep -q b", 0)
    ok("a here-string: safe", P + 'grep -q b <<<"$x"', 0)
    ok("a counting grep: safe", P + "a | grep -c b", 0)
    ok("a word holding a q: safe", P + "a | grep -E quick", 0)
    ok("a comment", P + "# a | grep -q b\nx  # a | grep -q b", 0)
    ok("another shell's -c string: no pipefail there", P + 'bash -c "a | grep -q b"', 0)
    ok("...with the other quote inside it", P + """bash -c "a '/x' | grep -q b\"""", 0)
    ok("a heredoc's text", P + "cat <<'EOF'\na | grep -q b\nEOF\ny", 0)
    ok("...and the code after it is read again", P + "cat <<EOF\nz\nEOF\na | grep -q b", 1)
    # The verdict, not only the detector: what main() returns for files holding 0, 1 and 2 sites.
    def verdict(label, want, n, known):
        with tempfile.NamedTemporaryFile("w", suffix=".sh") as f:
            f.write(P + "a | grep -q b\n" * n)
            f.flush()
            if known:
                KNOWN[f.name.removesuffix(".sh")] = known
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                got = main([f.name] if n >= 0 else ["/nonexistent"])
            KNOWN.pop(f.name.removesuffix(".sh"), None)
        print(f"  {'ok  ' if got == want else 'FAIL'} {label}" + ("" if got == want else f" (exit {got}, want {want})"))
        if got != want:
            fails.append(label)

    verdict("a clean script passes", 0, 0, 0)
    verdict("one site in a file nobody listed is refused", 1, 1, 0)
    verdict("a listed file at its number passes", 0, 1, 1)
    verdict("a listed file with one more is refused", 1, 2, 1)
    verdict("a listed file with fewer passes", 0, 1, 2)
    verdict("reading nothing is not a pass", 2, -1, 0)
    named = [k for k in KNOWN if k.endswith((".sh", ".py"))]
    print(f"  {'ok  ' if not named else 'FAIL'} no KNOWN entry reads as a call to that tool {named or ''}")
    fails += named
    print("selftest: all arms as expected" if not fails else f"SELFTEST FAILED: {len(fails)}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(selftest() if sys.argv[1:] == ["--selftest"] else main(sys.argv[1:]))
