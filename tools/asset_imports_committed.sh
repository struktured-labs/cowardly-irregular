#!/usr/bin/env bash
# asset_imports_committed.sh PATH... — every importable asset among PATHs has its .import TRACKED by git.
# A local `godot --import` writes the .import beside a new asset, so the lane's own run is green while the
# branch carries none: sfx #766 (39 .ogg) and overworld #775 (one .png) both reached READY that way. A fold
# or a store build then imports it fresh, with a new uid. Paths that do not exist (a deletion) are skipped;
# so is anything under a directory holding a .gdignore (Godot never imports there).
# Prints "NO-IMPORT <path>" per miss. Exit 0 none, 1 any, 2 usage. Run from the repo root.
# --selftest: known answers on a throwaway repo under tmp/, removed on exit.
set -u
EXT='\.(png|jpe?g|webp|svg|bmp|tga|ogg|wav|mp3|ttf|otf|woff2?|glb|gltf|obj|fbx)$'

check() {
  local miss=0 f d ig
  for f in "$@"; do
    [ -n "$f" ] || continue
    printf '%s\n' "$f" | grep -qiE "$EXT" || continue
    [ -f "$f" ] || continue
    d=$(dirname "$f"); ig=0
    while [ "$d" != "." ] && [ "$d" != "/" ]; do [ -e "$d/.gdignore" ] && { ig=1; break; }; d=$(dirname "$d"); done
    [ "$ig" = 1 ] && continue
    git ls-files --error-unmatch -- "$f.import" > /dev/null 2>&1 && continue
    echo "NO-IMPORT $f"; miss=1
  done
  return $miss
}

if [ "${1:-}" = "--selftest" ]; then
  self=$(realpath "$0"); root=$(mktemp -d "$(dirname "$self")/../tmp/asset_imports_selftest.XXXXXX") || exit 2
  trap 'rm -rf -- "$root"' EXIT
  cd "$root" && git -c init.defaultBranch=main init -q . || exit 2
  mkdir -p a/docs b; printf P > a/ok.png; echo u > a/ok.png.import; printf P > a/bare.png; printf P > a/loose.ogg
  echo u > a/loose.ogg.import; : > a/docs/.gdignore; printf P > a/docs/z.png; echo x > b/s.gd; printf P > b/C.WAV
  git add a/ok.png a/ok.png.import a/bare.png a/loose.ogg a/docs b; git -c user.name=t -c user.email=t@t commit -qm base
  bad=0; n=0
  t() { local name=$1 want=$2 pat=$3; shift 3; local out ec; out=$(check "$@"); ec=$?; n=$((n+1))
    if [ "$ec" = "$want" ] && { [ -z "$pat" ] && [ -z "$out" ] || [ -n "$pat" ] && [ "$out" = "$pat" ]; }; then echo "PASS $name"
    else echo "FAIL $name (ec=$ec want $want): $out"; bad=$((bad+1)); fi; }
  t "an asset with a tracked .import passes" 0 "" a/ok.png
  t "an asset with no .import is named" 1 "NO-IMPORT a/bare.png" a/bare.png
  t "an .import on disk but untracked still misses" 1 "NO-IMPORT a/loose.ogg" a/loose.ogg
  t "an asset under a .gdignore dir is exempt" 0 "" a/docs/z.png
  t "a script is not an asset" 0 "" b/s.gd
  t "a deleted path is skipped" 0 "" a/gone.png
  t "the extension match ignores case" 1 "NO-IMPORT b/C.WAV" b/C.WAV
  t "one miss among many is still a miss" 1 "NO-IMPORT a/bare.png" a/ok.png a/bare.png a/docs/z.png
  echo "selftest: $((n-bad))/$n pass"; [ "$bad" = 0 ]; exit $?
fi
[ "$#" -gt 0 ] || { sed -n '2,7p' "$0"; exit 2; }
check "$@"
