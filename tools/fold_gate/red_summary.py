#!/usr/bin/env python3
"""red_summary.py — name every failing assert in a GUT log once: file :: test :: message.

    tools/fold_gate/red_summary.py <log> [<log> ...]
    tools/fold_gate/red_summary.py --selftest

The chain printed a red pre-gate with `grep -B6 '[Failed]' | head -20`. On .861 (2026-12-01) that showed
2 of 5 failing guards and no test names, because GUT prints each failure twice (in the run and in the
summary) and a long assert message pushed three files past the 20-line cut. Five lanes read the log by
hand. This prints every distinct failure, with its script and test, however many there are.
Exit 0 always for a readable log (it reports, the caller's exit code judges) · 2 = no log / unreadable.
"""
import re
import sys

ANSI = re.compile(r"\x1b\[[0-9;]*m")
TEST = re.compile(r"^\s*[-*] (test_\w+)")


def failures(text):
    """Distinct (script, test, message) for each [Failed] line, in first-seen order."""
    out, seen, script, test = [], set(), "?", "?"
    for raw in text.splitlines():
        line = ANSI.sub("", raw)
        if line.startswith("res://"):
            script, test = line.strip().rsplit("/", 1)[-1], "?"
            continue
        m = TEST.match(line)
        if m:
            test = m.group(1)
            continue
        if "[Failed]:" in line:
            msg = line.split("[Failed]:", 1)[-1].strip()
            key = (script, test, msg)
            if key not in seen:
                seen.add(key)
                out.append(key)
    return out


def render(rows, width=300):
    lines = ["%d distinct failing assert(s) in %d script(s):" % (len(rows), len({r[0] for r in rows}))]
    for script, test, msg in rows:
        lines.append("  %s :: %s" % (script, test))
        lines.append("      %s" % (msg[:width] + ("…" if len(msg) > width else "")))
    return "\n".join(lines)


def selftest():
    esc = "\x1b[31m"
    log = "\n".join([
        "res://test/unit/test_a.gd", "* test_one", esc + "    [Failed]:  \x1b[0m[1] expected [0]:  first", "      at line 3",
        "res://test/unit/test_b.gd", "* test_two", "    [Failed]:  " + "x" * 400, "* test_three", "    [Failed]:  third",
        "Run Summary", "res://test/unit/test_a.gd", "- test_one", esc + "    [Failed]:  \x1b[0m[1] expected [0]:  first",
        "res://test/unit/test_b.gd", "- test_two", "    [Failed]:  " + "x" * 400, "- test_three", "    [Failed]:  third",
        "Tests 7 of the ward fired", "[Failed] count is prose here",
    ])
    rows = failures(log)
    arms = [
        ("each failure is listed once though GUT prints it twice", len(rows) == 3),
        ("prose that mentions the word is not a failure", all("prose" not in r[2] for r in rows)),
        ("the script and the test are named", rows[0][:2] == ("test_a.gd", "test_one")),
        ("the ANSI colour before the message is gone", rows[0][2] == "[1] expected [0]:  first"),
        ("two failures in one script keep their own tests", [r[1] for r in rows[1:3]] == ["test_two", "test_three"]),
        ("a long message is cut in the rendering, not dropped", "…" in render(rows) and "test_three" in render(rows)),
        ("CONTROL a log with no failure lists none", failures("res://test/unit/test_a.gd\n* test_one\n1/1 passed.") == []),
        ("the header counts scripts", render(rows).startswith("3 distinct failing assert(s) in 2 script(s)")),
    ]
    bad = [name for name, ok in arms if not ok]
    for name, ok in arms:
        print(("ok   " if ok else "FAIL ") + name)
    print("red_summary selftest: %d/%d arms as expected" % (len(arms) - len(bad), len(arms)))
    return 1 if bad else 0


def main(argv):
    if argv[1:] == ["--selftest"]:
        return selftest()
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    for path in argv[1:]:
        try:
            text = open(path, "rb").read().decode("utf8", "replace")
        except OSError as e:
            print("red_summary: cannot read %s: %s" % (path, e), file=sys.stderr)
            return 2
        print(render(failures(text)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
