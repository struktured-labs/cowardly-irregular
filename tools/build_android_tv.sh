#!/usr/bin/env bash
# Godot 4.4.1 template export + TV resources. Requires JDK 17, ImageMagick,
# Python 3, curl and tools/setup_android_sdk.sh's SDK. Configure the same SDK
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
python3 - "$work/game.apk" "$work/signed.apk" <<'PY'
import sys
from zipfile import ZipFile

with ZipFile(sys.argv[1]) as source, ZipFile(sys.argv[2]) as final:
    for entry in source.infolist():
        if entry.filename.startswith(("assets/", "lib/", "classes")):
            if final.getinfo(entry.filename).CRC != entry.CRC:
                sys.exit("Changed payload: " + entry.filename)
    for abi in ("arm64-v8a", "armeabi-v7a"):
        final.getinfo(f"lib/{abi}/libgodot_android.so")
    final.getinfo("assets/data/jobs.json")
    final.getinfo("classes5.dex")
PY
mv "$work/signed.apk" "$out"
sha256sum "$out"
