#!/usr/bin/env bash
# xvfb_guard — source this, then call `xvfb_guard "[tag]" || exit 3` BEFORE any xvfb-run launch.
#
# Why (blackmage /tmp incident 2026-12-05, struktured-labs/cowardly-irregular#515): /tmp is a 62 GB
# RAM-backed tmpfs. When it filled, Xvfb could not create /tmp/.X11-unix/Xn, xvfb-run failed, and Godot
# fell back to the user's live Wayland session (a window on the desktop). So:
#   1. refuse to start when the Xvfb socket dir has < XVFB_GUARD_MIN_KB free (default 1 GiB) — fail LOUDLY, rc 3;
#   2. always drop WAYLAND_DISPLAY so even a failed Xvfb can never open a window on the user's session
#      (equivalent to launching with `env -u WAYLAND_DISPLAY`; inherited by every child of the caller).
# Env: XVFB_GUARD_MIN_KB (default 1048576), XVFB_GUARD_PATH (default /tmp).
xvfb_guard() {
    local tag="${1:-[xvfb]}" path="${XVFB_GUARD_PATH:-/tmp}" min_kb="${XVFB_GUARD_MIN_KB:-1048576}" avail_kb
    unset WAYLAND_DISPLAY
    avail_kb="$(df -Pk "$path" 2>/dev/null | awk 'NR==2{print $4}')"
    case "$avail_kb" in ''|*[!0-9]*) echo "$tag BLOCKED: cannot read free space of $path" >&2; return 3;; esac
    if [ "$avail_kb" -lt "$min_kb" ]; then
        echo "$tag BLOCKED: $path has only $((avail_kb / 1024)) MiB free (< $((min_kb / 1024)) MiB). Xvfb cannot create its X11 socket there and the game would fall back to the live display. Free space (see tmp-watchdog / tmp-stale-clean) and retry." >&2
        echo "$tag largest in $path: $(xvfb_guard_holders "$path")" >&2
        return 3
    fi
    return 0
}

# Names the three biggest holders under $1 (MiB); entries differing only by a random suffix sum as one, e.g. 106 x ms_cpuvs_*.
xvfb_guard_holders() {
    local out
    out="$(timeout 20 du -sm -- "$1"/* "$1"/.[!.]* 2>/dev/null | awk '{n=$2; sub(".*/","",n); k=n; sub(/[_-][A-Za-z0-9_]{6,8}$/,"_*",k); m[k]+=$1; c[k]++; o[k]=n} END {for (k in m) print m[k], c[k], (c[k]>1 ? c[k]" x "k : o[k])}' | sort -rn | head -3 | awk '{printf "%s%s MiB %s", (NR>1?" · ":""), $1, $3 ($4!=""?" "$4" "$5:"")}')"
    echo "${out:-(could not list)}"
}

# --selftest: arms on a fixture dir under $PWD/tmp; reads and writes nothing else, no git, no godot, no /tmp.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    case "${1:-}" in
        --selftest)
            T="$(mktemp -d "$PWD/tmp/xvfb_guard_selftest.XXXXXX")" || exit 2
            trap 'rm -rf "$T"' EXIT
            mkdir -p "$T/big" "$T/small" "$T/mid"
            head -c 3145728 /dev/zero > "$T/big/f"; head -c 2097152 /dev/zero > "$T/mid/f"; head -c 1048576 /dev/zero > "$T/small/f"
            for r in a1b2c3 d4e5f6 gh_jkl j0k1l2; do mkdir -p "$T/run_$r"; head -c 1048576 /dev/zero > "$T/run_$r/f"; done
            fails=0; ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; fails=$((fails+1)); }
            out="$(XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=999999999999 xvfb_guard "[st]" 2>&1)"; rc=$?
            [ "$rc" = 3 ] && ok "a short path refuses with 3" || bad "a short path refuses with 3 (got $rc)"
            case "$out" in *"[st] BLOCKED:"*) ok "the refusal says BLOCKED";; *) bad "the refusal says BLOCKED: $out";; esac
            case "$out" in *"largest in $T: "[0-9]*" MiB 4 x run_* · "[0-9]*" MiB big · "[0-9]*" MiB mid") ok "the refusal names the holders, biggest first, a suffix family summed";;
                *) bad "the refusal names the holders, biggest first: $out";; esac
            out="$(XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=0 xvfb_guard "[st]" 2>&1)"; rc=$?
            [ "$rc" = 0 ] && [ -z "$out" ] && ok "CONTROL: room enough passes silently" || bad "CONTROL: room enough passes silently (rc $rc: $out)"
            out="$(XVFB_GUARD_PATH="$T/absent" xvfb_guard "[st]" 2>&1)"; rc=$?
            [ "$rc" = 3 ] && case "$out" in *"cannot read"*) true;; *) false;; esac && ok "an unreadable path refuses" || bad "an unreadable path refuses (rc $rc: $out)"
            ( export WAYLAND_DISPLAY=wayland-st; XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=0 xvfb_guard "[st]"; [ -z "${WAYLAND_DISPLAY:-}" ] ) && ok "WAYLAND_DISPLAY is dropped" || bad "WAYLAND_DISPLAY is dropped"
            [ "$(xvfb_guard_holders "$T/absent")" = "(could not list)" ] && ok "an empty listing says so" || bad "an empty listing says so"
            echo "xvfb_guard selftest: $((7 - fails))/7"
            [ "$fails" = 0 ]; exit $? ;;
        *) echo "usage: source tools/xvfb_guard.sh, or run it with --selftest" >&2; exit 2 ;;
    esac
fi
