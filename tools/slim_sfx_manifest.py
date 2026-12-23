#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""Drop the production notes from a STAGED tree's data/sfx_manifest.json, keeping every field the game reads.

    python3 tools/slim_sfx_manifest.py STAGE      rewrite STAGE/data/sfx_manifest.json in place
    python3 tools/slim_sfx_manifest.py --selftest

The manifest is parsed at every boot (0.58 s on the TV, .928) and most of it is notes the game never reads: voice, model,
prompt, seed, what Whisper heard. The repo keeps them all; only a build's staged copy loses them (make_web_stage.sh).

THE KEEP-LIST IS DERIVED, NOT WRITTEN DOWN. A field is kept when its name appears as a quoted string in the code of any
STAGE/src file that names sfx_manifest. That matches .get("x"), e["x"] and has("x") alike, and errs towards keeping. A new
read in such a file is therefore kept the day it is written. Refused, with nothing written: the derivation losing a field
every voiced line needs, a tree that is this repo itself, a manifest it cannot read, or a result that lost anything kept.
Exit 0 written (or already slim) · 2 refused.
"""
import json
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
# Without file nothing plays; without line or speaker every voiced line goes silent, with no error anywhere.
FLOOR = {"file", "line", "speaker"}


def refuse(why):
    print(f"[slim-sfx] BLOCKED: {why}", file=sys.stderr)
    raise SystemExit(2)


def code_of(path):
    """The file without its comment lines: a field a comment mentions is not a field the game reads."""
    with open(path, encoding="utf-8") as f:
        return "".join(line for line in f if not line.lstrip().startswith("#"))


def read_fields(root, names):
    """The entry fields in names that code reading the manifest under root/src mentions as a string."""
    seen = set()
    for d, _dirs, files in os.walk(os.path.join(root, "src")):
        for f in files:
            if f.endswith(".gd"):
                code = code_of(os.path.join(d, f))
                if "sfx_manifest" in code:
                    seen |= {n for n in names if re.search(r"""["']%s["']""" % re.escape(n), code)}
    return seen


def slim(root):
    if os.path.realpath(root) == os.path.dirname(HERE):
        refuse(f"{root} is the repository itself; its manifest keeps every note. Pass a staged copy.")
    path = os.path.join(root, "data", "sfx_manifest.json")
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read()
        full = json.loads(raw)
        entries = full["sfx"]
        names = {field for e in entries.values() for field in e}
    except (OSError, ValueError, KeyError, AttributeError, TypeError) as e:
        refuse(f"cannot read {path}: {e!r}")
    keep = read_fields(root, names)
    if not FLOOR <= keep:
        refuse(f"no code under {root}/src was seen reading {sorted(FLOOR - keep)}; the derivation is broken, not the manifest")
    out = {"sfx": {k: {n: v for n, v in e.items() if n in keep} for k, e in entries.items()}}
    text = json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n"
    back = json.loads(text)["sfx"]
    if list(back) != list(entries) or any(back[k].get(n) != e[n] for k, e in entries.items() for n in keep & set(e)):
        refuse("the slimmed manifest does not match the original in the fields it keeps")
    tmp = path + ".slim"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)
    print(f"[slim-sfx] {len(entries)} entries, {len(raw.encode()):,} -> {len(text.encode()):,} B; kept {', '.join(sorted(keep))}")


def selftest():
    fails = []

    def ok(label, good):
        print(f"  {'ok  ' if good else 'FAIL'} {label}")
        if not good:
            fails.append(label)

    entry = {"file": "a.ogg", "line": "Ow — ow!", "speaker": "V", "gain_db": 3.6, "variants": ["b"], "voice": "clone", "seed": 1, "mood": "x"}
    reads = 'var m = _sfx_manifest\nvar a = e.get("file")\nif e.has("line") and e["line"] == t: speaks(e.get(\'speaker\'))\nvar g = e["gain_db"]\nvar v = e.get("variants")\n# "voice" is only a note\n'

    def tree(code, other="", sfx=None):
        root = tempfile.mkdtemp(dir=scratch)
        for d in ("src/audio", "data"):
            os.makedirs(os.path.join(root, d))
        open(os.path.join(root, "src/audio/SM.gd"), "w").write(code)
        open(os.path.join(root, "src/Other.gd"), "w").write(other)
        body = {"version": 1, "sfx": sfx if sfx is not None else {"b_key": entry, "a_key": {"file": "c.ogg", "seed": 2}}}
        json.dump(body, open(os.path.join(root, "data/sfx_manifest.json"), "w"), indent=2)
        return root

    def run(root):
        try:
            slim(root)
        except SystemExit as e:
            return e.code
        return 0

    def got(root):
        return json.load(open(os.path.join(root, "data/sfx_manifest.json"), encoding="utf-8"))

    os.makedirs(os.path.join(HERE, "..", "tmp"), exist_ok=True)
    with tempfile.TemporaryDirectory(dir=os.path.join(HERE, "..", "tmp")) as scratch:
        r = tree(reads, 'var s = {"seed": 4}\n')
        ec, d = run(r), got(r)
        ok("the fields the game reads survive with their values, in order",
           ec == 0 and list(d["sfx"]) == ["b_key", "a_key"] and d["sfx"]["b_key"] == {n: entry[n] for n in ("file", "line", "speaker", "gain_db", "variants")})
        ok("notes go, including one only a comment or an unrelated file names", not {"voice", "seed", "mood"} & set(d["sfx"]["b_key"]) and d["sfx"]["a_key"] == {"file": "c.ogg"})
        before = open(os.path.join(r, "data/sfx_manifest.json")).read()
        ok("a second run changes nothing", run(r) == 0 and open(os.path.join(r, "data/sfx_manifest.json")).read() == before)
        r = tree(reads + 'var n = e["mood"]\n')
        ok("a field the game starts reading is kept without touching this tool", run(r) == 0 and got(r)["sfx"]["b_key"].get("mood") == "x")
        r = tree(reads.replace("speaker", "teller"))
        ok("code that no longer names the speaker is REFUSED, manifest untouched", run(r) == 2 and got(r)["sfx"]["b_key"] == entry)
        r = tree(reads, sfx=[])
        ok("a manifest of another shape is REFUSED", run(r) == 2)
        ok("the repository's own manifest is REFUSED", run(os.path.join(HERE, "..")) == 2)
        real = os.path.join(HERE, "..")
        full = json.load(open(os.path.join(real, "data/sfx_manifest.json"), encoding="utf-8"))["sfx"]
        keep = read_fields(real, {n for e in full.values() for n in e})
        ok(f"this repo's game keeps what plays and matches a line: {sorted(keep)}",
           FLOOR | {"gain_db", "fallback_to", "variants", "loop", "bed_gain_db"} <= keep)
        ok("and drops the heavy notes", not {"voice", "model", "description", "whisper_heard", "spoken", "prompt", "source_sha"} & keep)
    print("selftest: all arms as expected" if not fails else f"SELFTEST FAILED: {len(fails)}")
    return 1 if fails else 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
        print("usage: python3 tools/slim_sfx_manifest.py STAGE | --selftest", file=sys.stderr)
        sys.exit(2)
    slim(sys.argv[1])
