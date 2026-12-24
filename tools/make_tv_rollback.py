#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""Make an older TV build installable over a newer one, so a bad release can be undone without losing saves.

Android refuses an APK whose versionCode is lower than the installed one, and uninstalling wipes the saves.
This copies the good APK with a higher versionCode and changes nothing else.

    make_tv_rollback.py GOOD.apk OUT.apk --above CODE    CODE = the versionCode that must be undone, e.g. 333932
    make_tv_rollback.py --selftest

The new code is CODE + 1. A real release of that number still installs over it (Android allows an equal code).
OUT is written only if every check passes: same package, same signer, same files. Exit 0 made · 1 refused · 2 cannot.
No device is touched: installing it is a person's decision.
"""
import os
import re
import struct
import subprocess
import sys
import tempfile
import zipfile

MANIFEST = "AndroidManifest.xml"
TOOLS = os.path.expanduser("~/Android/Sdk/build-tools/34.0.0")
KEY = os.path.expanduser("~/.local/share/godot/keystores/debug.keystore")   # as build_android_tv.sh


class Refused(Exception):
    pass


def typed_int(n):
    """A compiled manifest's integer value: size 8, type 0x10 (decimal int), then the number."""
    return b"\x08\0\0\x10" + struct.pack("<I", n)


def signature(name):
    return name.startswith("META-INF/") and name.rsplit(".", 1)[-1] in ("SF", "RSA", "DSA", "EC", "MF")


def recode(src, dst, old, new):
    """Copy an APK with versionCode old -> new and its old signature dropped."""
    if new <= old:
        raise Refused(f"the new code {new} is not above this build's own {old}")
    with zipfile.ZipFile(src) as a, zipfile.ZipFile(dst, "w") as b:
        for i in a.infolist():
            if signature(i.filename):
                continue
            data = a.read(i)
            if i.filename == MANIFEST:
                n = data.count(typed_int(old))
                if n != 1:
                    raise Refused(f"versionCode {old} is in the manifest {n} times, want exactly 1")
                data = data.replace(typed_int(old), typed_int(new))
            o = zipfile.ZipInfo(i.filename, i.date_time)
            o.compress_type, o.external_attr = i.compress_type, i.external_attr
            b.writestr(o, data, compresslevel=6)


def differences(a, b):
    """Names whose content or compression differs between two APKs, signatures aside."""
    def table(p):
        with zipfile.ZipFile(p) as z:
            return {i.filename: (i.CRC, i.file_size, i.compress_type) for i in z.infolist() if not signature(i.filename)}
    x, y = table(a), table(b)
    return sorted(n for n in x.keys() | y.keys() if x.get(n) != y.get(n))


def run(*argv):
    r = subprocess.run(argv, capture_output=True, text=True)
    if r.returncode:
        raise Refused(f"{os.path.basename(argv[0])} failed: {(r.stderr or r.stdout).strip()[-300:]}")
    return r.stdout


def identity(apk):
    m = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'", run(TOOLS + "/aapt2", "dump", "badging", apk))
    s = re.findall(r"certificate SHA-256 digest: ([0-9a-f]{64})", run(TOOLS + "/apksigner", "verify", "--print-certs", apk))
    if not m or len(s) != 1:
        raise Refused(f"{apk}: cannot read one package and one signer")
    return m[1], int(m[2]), m[3], s[0]


def make(good, out, above):
    for need in (TOOLS + "/aapt2", TOOLS + "/apksigner", TOOLS + "/zipalign", KEY, good):
        if not os.path.exists(need):
            print(f"[tv-rollback] BLOCKED: {need} is missing", file=sys.stderr)
            return 2
    if os.path.exists(out):
        raise Refused(f"{out} exists already")
    package, old, name, signer = identity(good)
    if above <= old:
        raise Refused(f"{name} is {old}, already not below {above}: install it as it is")
    new = above + 1
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(out))) as d:
        raw, aligned, signed = (os.path.join(d, n) for n in ("raw.apk", "aligned.apk", "signed.apk"))
        recode(good, raw, old, new)
        run(TOOLS + "/zipalign", "-f", "-p", "4", raw, aligned)
        run(TOOLS + "/apksigner", "sign", "--ks", KEY, "--ks-key-alias", "androiddebugkey", "--ks-pass", "pass:android",
            "--v4-signing-enabled", "false", "--out", signed, aligned)
        run(TOOLS + "/zipalign", "-c", "-p", "4", signed)
        if identity(signed) != (package, new, name, signer):
            raise Refused(f"the result is {identity(signed)}, want {(package, new, name, signer)}")
        if differences(good, signed) != [MANIFEST]:
            raise Refused(f"more than the manifest changed: {differences(good, signed)[:5]}")
        os.rename(signed, out)
    print(f"[tv-rollback] {out}: {name} as versionCode {new} (was {old}), signer {signer[:12]}, every other file unchanged")
    return 0


def selftest():
    fails = []

    def ok(label, got, want):
        print(f"  {'ok  ' if got == want else 'FAIL'} {label}" + ("" if got == want else f" (got {got!r}, want {want!r})"))
        if got != want:
            fails.append(label)

    def refused(f, *a):
        try:
            f(*a)
        except Refused:
            return True
        return False

    with tempfile.TemporaryDirectory(dir="tmp" if os.path.isdir("tmp") else None) as d:
        src, dst = os.path.join(d, "a.apk"), os.path.join(d, "b.apk")

        def apk(manifest, path=src):
            with zipfile.ZipFile(path, "w") as z:
                z.writestr(MANIFEST, manifest)
                z.writestr("assets/game.bin", b"game" * 100, zipfile.ZIP_DEFLATED)
                z.writestr("lib/arm64/x.so", b"\x7fELF" * 9)
                z.writestr("META-INF/CERT.RSA", b"old signature")
                z.writestr("META-INF/services/keep.me", b"not a signature")

        apk(b"head" + typed_int(333931) + b"tail")
        recode(src, dst, 333931, 333933)
        with zipfile.ZipFile(dst) as z:
            ok("the code is raised, and only the code", z.read(MANIFEST), b"head" + typed_int(333933) + b"tail")
            ok("the old signature is gone, other META-INF files stay", [n for n in z.namelist() if n.startswith("META-INF/")], ["META-INF/services/keep.me"])
            ok("stored files stay stored, as Android wants for libraries", z.getinfo("lib/arm64/x.so").compress_type, zipfile.ZIP_STORED)
        ok("nothing but the manifest differs", differences(src, dst), [MANIFEST])
        with zipfile.ZipFile(dst, "a") as z:
            z.writestr("assets/extra", b"x")
        ok("...and an added file is seen", differences(src, dst), [MANIFEST, "assets/extra"])
        ok("an equal code is refused", refused(recode, src, dst, 333931, 333931), True)
        ok("a lower code is refused", refused(recode, src, dst, 333931, 333930), True)
        ok("a code the manifest does not hold is refused", refused(recode, src, dst, 333930, 333933), True)
        apk(typed_int(333931) * 2)
        ok("a code that is there twice is refused", refused(recode, src, dst, 333931, 333933), True)
    print("selftest: all arms as expected" if not fails else f"SELFTEST FAILED: {len(fails)}")
    return 1 if fails else 0


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    if len(argv) != 4 or argv[2] != "--above" or not argv[3].isdigit():
        print(__doc__, file=sys.stderr)
        return 2
    try:
        return make(argv[0], argv[1], int(argv[3]))
    except (Refused, OSError, zipfile.BadZipFile) as e:
        print(f"[tv-rollback] REFUSED: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
