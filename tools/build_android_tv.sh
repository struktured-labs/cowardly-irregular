#!/usr/bin/env bash
# Godot 4.4.1 template export + TV resources. Requires JDK 17, ImageMagick,
# Python 3, patch, curl and tools/setup_android_sdk.sh's SDK. Configure the same SDK
# and debug keystore in Godot. Run once with --import on a fresh checkout.
# --selftest: the version rule and the godot wrapper, with godot and systemd-run stubbed.
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export PATH="$JAVA_HOME/bin:$PATH"
bt="${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}/build-tools/34.0.0"
key="$HOME/.local/share/godot/keystores/debug.keystore"
# The real templates and key, whatever data root godot is given below.
templates="${EXPORT_TEMPLATES_DIR:-$HOME/.local/share/godot/export_templates}"

# Android refuses an update whose versionCode is lower than the installed one, so the code comes from
# Version.gd and only grows with it: 3.33.924 -> 333924, the build already on the TV. A part that would
# spill into the next one is refused, not wrapped. Rebuilding one version keeps its code, which installs.
installed_code=333924
semver() { sed -n 's/^const SEMVER := "\(.*\)"$/\1/p' "${1:-src/meta/Version.gd}"; }
version_code() {
    [[ $1 =~ ^([0-9]{1,4})\.([0-9]{1,2})\.([0-9]{1,3})(-[a-z]+)?$ ]] || {
        echo "[android] REFUSED: no version code for SEMVER '$1'" >&2; return 1; }
    local code=$((10#${BASH_REMATCH[1]} * 100000 + 10#${BASH_REMATCH[2]} * 1000 + 10#${BASH_REMATCH[3]}))
    ((code >= installed_code)) || {
        echo "[android] REFUSED: $1 gives code $code, below the installed $installed_code" >&2; return 1; }
    echo "$code"
}

# godot runs on a data root under tmp/ (user:// must never be the player's own profile), at low
# priority, under a memory cap and a clock. $1 names the step; its output goes to a log.
run_godot() {
    local step="$1" log="$PWD/tmp/android_logs/$1.log" xdg; shift
    # make_web_stage.sh's copy has no tmp/, so no tmp/.gdignore: godot would scan the build's own scratch.
    mkdir -p tmp; [[ -e tmp/.gdignore ]] || : > tmp/.gdignore
    xdg="$(./tools/export_sandbox.sh "$PWD/tmp/android_xdg")" || return
    ./tools/bounded_godot.sh --label "android $step" --budget "${ANDROID_GODOT_BUDGET:-3600}" --log "$log" -- \
        systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0 -- nice -n 19 \
        env -u DISPLAY -u WAYLAND_DISPLAY XDG_DATA_HOME="$xdg" godot --headless --path "$PWD" "$@" || {
        local ec=$?; echo "[android] $step failed (exit $ec); end of $log:" >&2; tail -n 20 "$log" >&2; return "$ec"; }
}

if [[ ${1:-} == --selftest ]]; then
    mkdir -p tmp; T=$(mktemp -d "$PWD/tmp/android_selftest.XXXXXX"); trap 'rm -rf -- "$T"' EXIT
    fails=0
    ok() { if [[ $2 == "$3" ]]; then echo "  ok   $1"; else echo "  FAIL $1 (got '$2', want '$3')"; fails=$((fails + 1)); fi; }
    code() { version_code "$1" 2>/dev/null || echo refused; }
    ok "3.33.924 is the installed code" "$(code 3.33.924-alpha)" 333924
    ok "a leading zero is decimal" "$(code 4.08.009)" 408009
    ok "the last patch is below the next minor" "$(( $(code 3.33.999-alpha) < $(code 3.34.0-alpha) ))" 1
    ok "the last minor is below the next major" "$(( $(code 3.99.999) < $(code 4.0.0) ))" 1
    ok "a four-digit patch is refused" "$(code 3.33.1000-alpha)" refused
    ok "a version below the installed one is refused" "$(code 3.33.923-alpha)" refused
    ok "an empty version is refused" "$(code '')" refused
    ok "this tree's Version.gd gives a code" "$([[ $(code "$(semver)") =~ ^[0-9]+$ ]] && echo yes)" yes

    mkdir -p "$T/bin" "$T/tpl/4.4.1.stable" "$T/proj/tools"
    cp tools/export_sandbox.sh tools/bounded_godot.sh "$T/proj/tools/"
    printf '#!/usr/bin/env bash\nwhile [[ $1 != -- ]]; do shift; done; shift; exec "$@"\n' > "$T/bin/systemd-run"
    printf '#!/usr/bin/env bash\necho "xdg=$XDG_DATA_HOME nice=$(nice) args=$*"\nexit "${STUB_EC:-0}"\n' > "$T/bin/godot"
    chmod +x "$T/bin/"*
    go() { (cd "$T/proj" && PATH="$T/bin:$PATH" EXPORT_TEMPLATES_DIR="$T/tpl" run_godot "$@" 2>"$T/err"); }
    ec=0; go import --import || ec=$?
    ok "the wrapper returns godot's success" "$ec" 0
    # `nice` adds to the caller's own level and stops at 19.
    ok "godot gets the sandbox, nice 19 and its arguments" "$(cat "$T/proj/tmp/android_logs/import.log")" \
        "xdg=$T/proj/tmp/android_xdg nice=19 args=--headless --path $T/proj --import"
    ok "the sandbox resolves the export templates" "$([[ -d $T/proj/tmp/android_xdg/godot/export_templates/4.4.1.stable ]] && echo yes)" yes
    ok "a tree without tmp/.gdignore gets one" "$([[ -e $T/proj/tmp/.gdignore ]] && echo yes)" yes
    ec=0; STUB_EC=7 go export --export-debug || ec=$?
    ok "the wrapper returns godot's failure" "$ec" 7
    ec=0; (cd "$T/proj" && PATH="$T/bin:$PATH" EXPORT_TEMPLATES_DIR="$T/none" run_godot notpl --import) 2>/dev/null || ec=$?
    ok "no templates: refused, and godot never ran" "$ec $([[ -e $T/proj/tmp/android_logs/notpl.log ]] && echo ran)" "2 "
    ((fails == 0)) || { echo "SELFTEST FAILED: $fails"; exit 1; }
    echo "selftest: all arms as expected"; exit 0
fi

name="$(semver)"
code="$(version_code "$name")"
echo "[android] building $name, version code $code"
mkdir -p builds tmp
work=$(mktemp -d "$PWD/tmp/android-tv.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
out="$PWD/builds/cowardly-irregular-android-tv.apk"
if [[ ${1:-} == --import || ! -f .godot/global_script_class_cache.cfg ]]; then
    run_godot import --import
fi
run_godot export --export-debug Android "$work/game.apk"

# Keep the pinned Java template (the surface patch targets its exact dex),
# but run the matching optimized engine without GDScript debug instrumentation.
release="$templates/4.4.1.stable/android_release.apk"
echo "f5e24726198704e02736db22526e7b0d9aa69755acce799a6e5fa2ba62265d75  $release" | sha256sum -c -
mkdir "$work/pack"
echo config_version=5 > "$work/pack/project.godot"
run_godot pack --path "$work/pack" --script "$PWD/tools/android/pack_party.gd" -- "$PWD"

jar=${APKTOOL_JAR:-$work/apktool.jar}
if [[ ! -f "$jar" ]]; then
    curl --http1.1 --retry 3 -fsSL -o "$work/apktool.jar" \
        https://github.com/iBotPeaches/Apktool/releases/download/v2.11.1/apktool_2.11.1.jar
    jar=$work/apktool.jar
fi
echo "56d59c524fc764263ba8d345754d8daf55b1887818b15cd3b594f555d249e2db  $jar" | sha256sum -c -
apktool=(java -Xmx2g -jar "$jar")
app="$work/app"
"${apktool[@]}" d -s -p "$work/framework" -o "$app" "$work/game.apk"
mv "$work/pack/tv_frames" "$app/assets/"
# The preset's version/code and version/name are not used: apktool rebuilds the manifest from these two.
python3 - "$app/apktool.yml" "$code" "$name" <<'PYVER'
import re
import sys
from pathlib import Path

path, code, name = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text()
for field, value in (("versionCode", code), ("versionName", name)):
    text, n = re.subn(rf"(?m)^(\s*{field}:).*$", rf"\g<1> {value}", text)
    if n != 1:
        sys.exit(f"apktool.yml has {n} {field} lines, expected 1")
path.write_text(text)
PYVER
python3 - "$release" "$app" <<'PYLIB'
import sys
from pathlib import Path
from zipfile import ZipFile

with ZipFile(sys.argv[1]) as release:
    for abi in ("arm64-v8a", "armeabi-v7a"):
        name = f"lib/{abi}/libgodot_android.so"
        (Path(sys.argv[2]) / name).write_bytes(release.read(name))
PYLIB
# Godot 4.4.1 can miss surfaceDestroyed + surfaceCreated during a long
# frame. Latch destruction until GLThread consumes it under its lock,
# skipping stale swaps and using the existing EGL release/recreate path.
# Decode only the pinned template's engine dex, leaving other dexes intact.
echo "d19621e189bef877c7bd11583a26d5f403b3e44e113d39147c1372024e14494c  $app/classes2.dex" | sha256sum -c -
python3 - "$app/classes2.dex" "$work/engine.apk" <<'PYDEX'
import sys
from zipfile import ZipFile

with ZipFile(sys.argv[2], "w") as engine:
    engine.write(sys.argv[1], "classes.dex")
PYDEX
"${apktool[@]}" d -r -p "$work/framework" -o "$work/engine" "$work/engine.apk"
mv "$work/engine/smali" "$app/smali_classes2"
mv "$app/classes2.dex" "$work/original.dex"
thread="$app/smali_classes2/org/godotengine/godot/gl/GLSurfaceView\$GLThread.smali"
patch --batch --fuzz=0 "$thread" < tools/android/godot-4.4.1-surface.patch

# Compile against a signature stub. The template supplies the real GodotApp
# at runtime. Only the TV subclass goes into the additional dex.
platform="${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}/platforms/android-34/android.jar"
echo 'package com.godot.game; public class GodotApp extends android.app.Activity {}' > "$work/GodotApp.java"
javac --release 8 -cp "$platform" -d "$work/classes" "$work/GodotApp.java" tools/android/TvActivity.java
"$bt/d8" --min-api 21 --lib "$platform" --classpath "$work/classes" --output "$work" \
    "$work/classes/com/strukturedlabs/cowardlyirregular/TvActivity.class"
test ! -e "$app/classes5.dex"
mv "$work/classes.dex" "$app/classes5.dex"
mkdir -p "$app/res/drawable-xhdpi"
convert itch-assets/screenshots/title_screen.png -resize 320x180! "$app/res/drawable-xhdpi/tv_banner.png"
python3 - "$app/AndroidManifest.xml" <<'PY'
import sys
from pathlib import Path
import xml.etree.ElementTree as ET

# The non-themed export omits themed_icon.xml but leaves its table
# entry behind. Apktool represents the missing mipmap as a boolean.
icons = Path(sys.argv[1]).parent / "res/values-anydpi-v26/mipmaps.xml"
if icons.exists():
    resources = ET.parse(icons)
    for item in resources.getroot():
        if item.get("name") == "themed_icon":
            item.text = "@mipmap/icon"
    resources.write(icons)

uri = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", uri)
a = "{" + uri + "}"
tree = ET.parse(sys.argv[1])
root = tree.getroot()
app = root.find("application")
app.set(a + "banner", "@drawable/tv_banner")
app.set(a + "appCategory", "game")
app.set(a + "isGame", "true")
activity, = [x for x in app.findall("activity") if x.get(a + "name") == "com.godot.game.GodotApp"]
activity.set(a + "name", "com.strukturedlabs.cowardlyirregular.TvActivity")
# Godot exports Vulkan requirements using the desktop renderer even
# though project.godot selects Compatibility for Android.
for feature in root.findall("uses-feature"):
    if feature.get(a + "name", "").startswith("android.hardware.vulkan."):
        feature.set(a + "required", "false")
for meta in app.findall("meta-data"):
    if meta.get(a + "name") == "org.godotengine.rendering.method":
        meta.set(a + "value", "gl_compatibility")
launcher, = [f for f in app.findall("activity/intent-filter")
             if any(c.get(a + "name") == "android.intent.category.LAUNCHER"
                    for c in f.findall("category"))]
ET.SubElement(launcher, "category", {a + "name": "android.intent.category.LEANBACK_LAUNCHER"})
for feature in ("android.hardware.touchscreen", "android.software.leanback", "android.hardware.gamepad"):
    root.insert(0, ET.Element("uses-feature", {a + "name": feature, a + "required": "false"}))
tree.write(sys.argv[1], encoding="utf-8", xml_declaration=True)
PY
"${apktool[@]}" b -p "$work/framework" --aapt "$bt/aapt2" -o "$work/tv.apk" "$app"
"$bt/zipalign" -f -p 4 "$work/tv.apk" "$work/aligned.apk"
"$bt/apksigner" sign --ks "$key" --ks-key-alias androiddebugkey --ks-pass pass:android \
    --v4-signing-enabled false --out "$work/signed.apk" "$work/aligned.apk"
"$bt/apksigner" verify --verbose --print-certs "$work/signed.apk"
"$bt/zipalign" -c -p 4 "$work/signed.apk"
badging="$("$bt/aapt2" dump badging "$work/signed.apk")"
printf '%s\n' "$badging"
[[ $badging == *"versionCode='$code' versionName='$name'"* ]] || {
    echo "[android] REFUSED: the APK does not carry version code $code / $name" >&2; exit 1; }
python3 - "$work/game.apk" "$work/signed.apk" "$release" "$app" <<'PY'
import sys
from zipfile import ZipFile

with ZipFile(sys.argv[1]) as source, ZipFile(sys.argv[2]) as final, ZipFile(sys.argv[3]) as release:
    from pathlib import Path
    packs = Path(sys.argv[4]) / "assets/tv_frames"
    for path in packs.rglob("*.res"):
        if final.read(str(path.relative_to(sys.argv[4]))) != path.read_bytes():
            sys.exit(f"Changed party strip: {path}")
    final.getinfo("assets/tv_frames/assets/sprites/jobs/mage/victory.png.res")
    for entry in source.infolist():
        if entry.filename == "classes2.dex":
            if b"mSurfaceLost" not in final.read(entry.filename):
                sys.exit("Missing GLThread surface fix")
            continue
        if entry.filename.startswith(("assets/", "lib/", "classes")):
            expected = release.getinfo(entry.filename) if entry.filename.endswith("/libgodot_android.so") else entry
            if final.getinfo(entry.filename).CRC != expected.CRC:
                sys.exit("Changed payload: " + entry.filename)
    for abi in ("arm64-v8a", "armeabi-v7a"):
        final.getinfo(f"lib/{abi}/libgodot_android.so")
    final.getinfo("assets/data/jobs.json")
    final.getinfo("classes5.dex")
PY
mv "$work/signed.apk" "$out"
sha256sum "$out"
