#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""A demo build is the normal build plus the export feature `demo`, which GameLoop._demo_mode() reads.

    demo_feature.py set STAGE              add `demo` to every preset of a STAGED export_presets.cfg
    demo_feature.py check ARTIFACT yes|no  does this .pck, executable or .apk carry the feature?
    demo_feature.py presets                the project's own presets must not carry it
    demo_feature.py --selftest

The feature is read back from the artifact's project.binary, where Godot writes a preset's custom features.
Exit 0 as asked · 1 not as asked · 2 cannot tell.
"""
import os
import re
import struct
import subprocess
import sys
import tempfile
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_raw_assets_shipped import pck_read, pck_table  # noqa: E402

FEATURE = "demo"
LINE = re.compile(r'^custom_features="([^"\n]*)"$', re.M)


def split(value):
    return [x.strip() for x in value.split(",") if x.strip()]


def die(msg):
    print(f"[demo] BLOCKED: {msg}", file=sys.stderr)
    return 2


def features(binary):
    """The custom features in a project.binary; [] when the preset had none."""
    if binary[:4] != b"ECFG":
        raise ValueError("project.binary does not start with ECFG")
    count, at = struct.unpack("<I", binary[4:8])[0], 8
    for _ in range(count):
        n = struct.unpack("<I", binary[at:at + 4])[0]
        key, at = binary[at + 4:at + 4 + n].rstrip(b"\0"), at + 4 + n
        n = struct.unpack("<I", binary[at:at + 4])[0]
        value, at = binary[at + 4:at + 4 + n], at + 4 + n
        if at > len(binary):
            raise ValueError("project.binary is cut short")
        if key == b"_custom_features":
            kind, size = struct.unpack("<II", value[:8])
            if kind != 4:
                raise ValueError(f"_custom_features is not a string (variant type {kind})")
            return split(value[8:8 + size].decode("utf-8"))
    return []


def project_binary(path):
    if zipfile.is_zipfile(path) and path.endswith(".apk"):
        with zipfile.ZipFile(path) as z:
            return z.read("assets/project.binary")
    f, base, table = pck_table(path)
    with f:
        for name in ("project.binary", "res://project.binary"):
            if name in table:
                return pck_read(f, base, table[name])
    raise ValueError("no project.binary in the pack")


def check(path, want):
    try:
        got = features(project_binary(path))
    except (OSError, ValueError, KeyError, struct.error, zipfile.BadZipFile) as e:
        return die(f"{path}: {e}")
    has = FEATURE in got
    print(f"[demo] {path}: features {got or 'none'} -> {'a DEMO build' if has else 'a normal build'}")
    if has != want:
        print(f"[demo] BLOCKED: wanted {'a demo' if want else 'a normal'} build", file=sys.stderr)
        return 1
    return 0


def set_demo(stage):
    path = os.path.join(stage, "export_presets.cfg")
    # The project's own file is tracked; a demo switched on there would reach every release.
    if subprocess.run(["git", "ls-files", "--error-unmatch", os.path.abspath(path)], capture_output=True).returncode == 0:
        return die(f"{path} is the project's own file, not a stage's")
    try:
        text = open(path, encoding="utf-8").read()
    except OSError as e:
        return die(str(e))
    presets = len(re.findall(r"^\[preset\.\d+\]$", text, re.M))
    if not presets or len(LINE.findall(text)) != presets:
        return die(f"{path}: {presets} preset(s) but {len(LINE.findall(text))} custom_features line(s)")
    text = LINE.sub(lambda m: 'custom_features="%s"' % ",".join([x for x in split(m[1]) if x != FEATURE] + [FEATURE]), text)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"[demo] {path}: `{FEATURE}` set on {presets} preset(s)")
    return 0


def presets_clean(path="export_presets.cfg"):
    try:
        found = LINE.findall(open(path, encoding="utf-8").read())
    except OSError as e:
        return die(str(e))
    if not found:
        return die(f"{path} states no custom_features at all")
    if any(FEATURE in split(v) for v in found):
        print(f"[demo] BLOCKED: {path} carries `{FEATURE}`: every normal release would be a demo", file=sys.stderr)
        return 1
    print(f"[demo] {path}: {len(found)} preset(s), none a demo")
    return 0


def selftest():
    fails = []

    def ok(label, got, want):
        print(f"  {'ok  ' if got == want else 'FAIL'} {label}" + ("" if got == want else f" (got {got}, want {want})"))
        if got != want:
            fails.append(label)

    def binary(value):
        def pair(k, v):
            v = struct.pack("<II", 4, len(v)) + v + b"\0" * (-len(v) % 4)
            return struct.pack("<I", len(k)) + k + struct.pack("<I", len(v)) + v
        rows = [pair(b"application/config/name", b"demo game")] + ([] if value is None else [pair(b"_custom_features", value)])
        return b"ECFG" + struct.pack("<I", len(rows)) + b"".join(rows)

    def pack(body, name=b"project.binary\0\0"):
        head = b"GDPC" + struct.pack("<IIIII", 2, 4, 4, 1, 0)
        table = struct.pack("<I", 1) + struct.pack("<I", len(name)) + name + struct.pack("<QQ", 0, len(body)) + b"\0" * 20
        return head + struct.pack("<Q", len(head) + 8 + 64 + len(table)) + b"\0" * 64 + table + body

    with tempfile.TemporaryDirectory(dir="tmp" if os.path.isdir("tmp") else None) as d:
        def put(name, data):
            p = os.path.join(d, name)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as f:
                f.write(data)
            return p

        demo, tv, none = pack(binary(b"android_tv,demo")), pack(binary(b"android_tv")), pack(binary(None))
        ok("a demo pck is one", check(put("a.pck", demo), True), 0)
        ok("...and is refused as a normal build", check(put("a.pck", demo), False), 1)
        ok("another feature is not a demo", check(put("b.pck", tv), False), 0)
        ok("...and is refused as one", check(put("b.pck", tv), True), 1)
        ok("no features at all is a normal build, whatever the game is called", check(put("c.pck", none), False), 0)
        ok("`demo_reel` is not `demo`", check(put("d.pck", pack(binary(b"demo_reel"))), False), 0)
        exe = b"\x7fELF" + b"\0" * 500 + demo + struct.pack("<Q", len(demo)) + b"GDPC"
        ok("a pack inside an executable is read", check(put("game.x86_64", exe), True), 0)
        with zipfile.ZipFile(os.path.join(d, "g.apk"), "w") as z:
            z.writestr("assets/project.binary", binary(b"android_tv,demo"))
        ok("an apk is read", check(os.path.join(d, "g.apk"), True), 0)
        ok("a pack without project.binary is no answer", check(put("e.pck", pack(b"x", b"other\0\0\0")), False), 2)
        ok("a cut project.binary is no answer", check(put("f.pck", pack(binary(b"demo")[:-9])), False), 2)
        ok("...nor one cut inside the word, which would read as normal", check(put("h.pck", pack(binary(b"android_tv,demo")[:-2])), False), 2)
        ok("junk is no answer", check(put("junk", b"junk" * 9), False), 2)
        ok("a missing file is no answer", check(os.path.join(d, "nope.pck"), False), 2)

        cfg = b'[preset.0]\nname="Web"\ncustom_features=""\n[preset.0.options]\n[preset.1]\nname="Android"\ncustom_features="android_tv"\n'
        p = put("stage/export_presets.cfg", cfg)
        ok("a clean project passes", presets_clean(p), 0)
        ok("a stage is switched to demo", set_demo(os.path.dirname(p)), 0)
        ok("...on every preset, beside what it had", LINE.findall(open(p).read()), ["demo", "android_tv,demo"])
        set_demo(os.path.dirname(p))
        ok("...once, however often", LINE.findall(open(p).read()), ["demo", "android_tv,demo"])
        ok("a project left as a demo is refused", presets_clean(p), 1)
        ok("a preset without the line stops it", set_demo(os.path.dirname(put("odd/export_presets.cfg", cfg.replace(b'custom_features=""\n', b"")))), 2)
        subprocess.run(["git", "init", "-q", d], check=True)
        subprocess.run(["git", "-C", d, "add", "stage/export_presets.cfg"], check=True)
        here = os.getcwd()
        os.chdir(d)
        ok("a tracked file is never edited", set_demo("stage"), 2)
        os.chdir(here)
    print("selftest: all arms as expected" if not fails else f"SELFTEST FAILED: {len(fails)}")
    return 1 if fails else 0


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    if argv == ["presets"]:
        return presets_clean()
    if len(argv) == 2 and argv[0] == "set":
        return set_demo(argv[1])
    if len(argv) == 3 and argv[0] == "check" and argv[2] in ("yes", "no"):
        return check(argv[1], argv[2] == "yes")
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
