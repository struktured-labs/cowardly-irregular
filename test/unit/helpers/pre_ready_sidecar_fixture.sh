#!/usr/bin/env bash
# pre_ready_sidecar_fixture.sh bare|sidecar|ignored — run from the repo root. Builds a throwaway repo under tmp/ (removed on exit)
# holding tools/pre_ready_guards.sh, tools/check_new_assets_have_sidecars.sh and 100 walker files (the sweep's walk control),
# then one commit on `base` adding assets/x/new.png: bare = no .import, sidecar = tracked .import, ignored = .import gitignored
# on purpose (the *_sdxl/hero_reference.png case). Prints the sweep's --list output, then EC=<its exit code>.
set -u
case "${1:-}" in bare|sidecar|ignored) ;; *) echo "usage: $0 bare|sidecar|ignored"; exit 2 ;; esac
src=$(pwd); mkdir -p "$src/tmp" || exit 9
R=$(mktemp -d "$src/tmp/prg_fixture.XXXXXX") || { echo "mktemp failed under $src/tmp"; exit 9; }
trap 'rm -rf -- "$R"' EXIT
mkdir -p "$R/tools" "$R/test/unit" "$R/assets/x" && cp tools/pre_ready_guards.sh tools/check_new_assets_have_sidecars.sh "$R/tools/" || exit 9
: > "$R/project.godot"
for i in $(seq 1 100); do printf 'var d = DirAccess.open("res://test")\n' > "$R/test/unit/test_w$i.gd"; done
cd "$R" && git -c init.defaultBranch=main init -q . || exit 9
g() { git -c user.name=t -c user.email=t@t "$@"; }
g add -A && g commit -qm base && git branch -q base || exit 9
printf P > assets/x/new.png
case "$1" in
  sidecar) echo u > assets/x/new.png.import ;;
  ignored) echo 'assets/x/new.png.import' > .gitignore; echo u > assets/x/new.png.import ;;
esac
g add -A && g commit -qm add || exit 9
PRE_READY_BASE=base PRE_READY_SPINWATCH=0 timeout 30 bash tools/pre_ready_guards.sh --list 2>&1
echo "EC=$?"
