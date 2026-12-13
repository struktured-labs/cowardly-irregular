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
        return 3
    fi
    return 0
}
