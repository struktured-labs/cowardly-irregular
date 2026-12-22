#!/usr/bin/env bash
# Godot 4.4.1 template export + TV resources. Requires JDK 17, ImageMagick,
# Python 3, patch, curl and tools/setup_android_sdk.sh's SDK. Configure the same SDK
# and debug keystore in Godot. Run once with --import on a fresh checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export PATH="$JAVA_HOME/bin:$PATH"
bt="${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}/build-tools/34.0.0"
key="$HOME/.local/share/godot/keystores/debug.keystore"
mkdir -p builds tmp
work=$(mktemp -d "$PWD/tmp/android-tv.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
out="$PWD/builds/cowardly-irregular-android-tv.apk"
run_godot() {
    systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0 -- \
        env -u DISPLAY -u WAYLAND_DISPLAY godot --headless --path "$PWD" "$@"
}
if [[ ${1:-} == --import || ! -f .godot/global_script_class_cache.cfg ]]; then
    run_godot --import
fi
run_godot --export-debug Android "$work/game.apk"

# Keep the pinned Java template (the surface patch targets its exact dex),
# but run the matching optimized engine without GDScript debug instrumentation.
release="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.4.1.stable/android_release.apk"
echo "f5e24726198704e02736db22526e7b0d9aa69755acce799a6e5fa2ba62265d75  $release" | sha256sum -c -
mkdir "$work/pack"
echo config_version=5 > "$work/pack/project.godot"
run_godot --path "$work/pack" --script "$PWD/tools/android/pack_party.gd" -- "$PWD"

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
"$bt/aapt2" dump badging "$work/signed.apk"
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
