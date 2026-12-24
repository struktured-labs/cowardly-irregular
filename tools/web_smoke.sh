#!/usr/bin/env bash
# Web-boot smoke: executes the ACTUAL WASM build in headless chromium.
# Finds a playwright module on the machine (no project-local install needed).
#   tools/web_smoke.sh [port]
#   tools/web_smoke.sh --selftest
#   tools/web_smoke.sh --blind-save-wait MS   CONTROL ONLY: reload MS after saving without looking for the file
set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

# The module is found by globbing a SIBLING project's node_modules, so it goes
# missing whenever some other lane cleans its tree. That used to be a bare
# `exit 3`, which deploy_web.sh turns into a WARNING and then publishes anyway
# -- so an unrelated tidy-up in an unrelated checkout could take the only gate
# that boots the real WASM build off the deploy, with nobody deciding to. The
# web export, its custom shell and its service worker are covered by NOTHING
# else. Skipping is still supported; it now has to be asked for out loud.
# Never fired in 116 archived publishes as of 2026-09-13 -- this closes the
# path before it does, it is not an incident report.
find_playwright() {
    local cand
    for cand in "$HOME"/projects/*/node_modules/playwright; do
        [ -d "$cand" ] && { dirname "$cand"; return 0; }
    done
    return 1
}

# 0 = found (prints the dir) · 3 = deliberate skip · 4 = blocked
resolve_playwright() {
    local dir
    if dir="$(find_playwright)"; then
        printf '%s\n' "$dir"
        return 0
    fi
    if [ "${WEB_SMOKE_OPTIONAL:-0}" = "1" ]; then
        echo "[WEB-SMOKE] SKIPPED: no playwright module found, and WEB_SMOKE_OPTIONAL=1 asked for that" >&2
        return 3
    fi
    echo "[WEB-SMOKE] BLOCKED: no playwright module under \$HOME/projects/*/node_modules/playwright" >&2
    echo "[WEB-SMOKE]   This is the only gate that boots the real WASM build. The web export, the" >&2
    echo "[WEB-SMOKE]   custom shell and the service worker are gated by nothing else, so a web" >&2
    echo "[WEB-SMOKE]   release without it is unverified." >&2
    echo "[WEB-SMOKE]   Install playwright, or set WEB_SMOKE_OPTIONAL=1 to deploy without this gate." >&2
    return 4
}

# The MODULE is found above; the BROWSERS are a second lookup, and Playwright does it itself:
# PLAYWRIGHT_BROWSERS_PATH, else ${XDG_CACHE_HOME:-$HOME/.cache}/ms-playwright. A caller that
# sandboxes XDG_CACHE_HOME (the lane rule for every gate run) hid the real install, and gate 5 died
# "Executable doesn't exist at <sandbox>/ms-playwright/..." -- twice on #913's export (cowir-deploy,
# 2026-12-18), a red about the sandbox, not the build. Prints a dir to export, or nothing.
#   nothing: PLAYWRIGHT_BROWSERS_PATH already set (the caller's word wins), or the default exists,
#            or no fallback exists either (Playwright then fails with its own message, as before).
#   $HOME/.cache/ms-playwright: the default is missing only because XDG_CACHE_HOME moved it.
resolve_browsers() {
    [ -n "${PLAYWRIGHT_BROWSERS_PATH:-}" ] && return 0
    local def="${XDG_CACHE_HOME:-$HOME/.cache}/ms-playwright" real="$HOME/.cache/ms-playwright"
    [ -d "$def" ] && return 0
    if [ "$def" != "$real" ] && [ -d "$real" ]; then
        echo "[WEB-SMOKE] browsers: $def is absent (XDG_CACHE_HOME is sandboxed); using $real" >&2
        printf '%s\n' "$real"
    fi
    return 0
}

# start_server PORT DIR -> sets SERVER (pid) and BOUND (port). 0 = THIS process listens on BOUND · 4 = it
# never did. It used to be `server & sleep 1` and then load the page: when the port was already held, the
# server died on EADDRINUSE, the other listener answered, and the smoke booted SOMEONE ELSE'S build
# (cowir-main, 2026-12-11: 8474-8477 held by other servers; two mutation runs silently tested theirs).
# The server writes the port only after its own bind succeeds, so the file is proof of ownership.
# PORT 0 (the default) lets the OS pick a free port, so the collision cannot happen in the first place.
start_server() {
    local pf="$PWD/tmp/web_smoke_port.$$.$RANDOM" i
    rm -f "$pf" "$pf.log"
    WEB_SMOKE_PORT_FILE="$pf" python3 tools/web_smoke_server.py "$1" "$2" > "$pf.log" 2>&1 &
    SERVER=$!
    for i in $(seq 1 100); do
        [ -s "$pf" ] && break
        kill -0 "$SERVER" 2>/dev/null || break
        sleep 0.1
    done
    if [ -s "$pf" ] && kill -0 "$SERVER" 2>/dev/null; then
        BOUND="$(cat "$pf")"; rm -f "$pf" "$pf.log"; return 0
    fi
    echo "[WEB-SMOKE] BLOCKED: the smoke's own server never listened on port $1 ($(tail -1 "$pf.log" 2>/dev/null || echo 'no output'))" >&2
    echo "[WEB-SMOKE]   If another process holds that port, the page it serves is NOT this build; not smoking it." >&2
    kill "$SERVER" 2>/dev/null || true
    rm -f "$pf" "$pf.log"; SERVER=""
    return 4
}

# The check that a save really reached the browser can only be turned off by hand, on the command line: a value left in
# the environment would switch it off for a publish without anyone reading so. 0 = set or cleared · 2 = bad argument
blind_wait() {
    unset WEB_SMOKE_BLIND_SAVE_WAIT_MS
    [ "${1:-}" = "--blind-save-wait" ] || return 0
    [[ "${2:-}" =~ ^[0-9]+$ ]] || { echo "[WEB-SMOKE] --blind-save-wait needs milliseconds" >&2; return 2; }
    export WEB_SMOKE_BLIND_SAVE_WAIT_MS="$2"
    echo "[WEB-SMOKE] CONTROL RUN: reloads ${2}ms after saving without checking the file; its PASS says nothing about a build"
}

selftest() {
    local pass=0 fail=0 saw_found=0 saw_skip=0 saw_block=0
    local tmp; tmp="$(mktemp -d "$PWD/tmp/web_smoke_selftest.XXXXXX")"
    mkdir -p "$tmp/haspw/projects/sibling/node_modules/playwright" "$tmp/nopw/projects/other"

    check() { # label expected_rc actual_rc extra_desc
        local label="$1" want="$2" got="$3" extra="${4:-}"
        if [ "$want" = "$got" ]; then
            pass=$((pass + 1)); echo "  ok    ${label} -> rc ${got} ${extra}"
        else
            fail=$((fail + 1)); echo "  FAIL  ${label} -> rc ${got}, expected ${want} ${extra}" >&2
        fi
    }

    local out rc
    # 1. present: resolves, and names a real directory (not just any rc 0)
    out="$(HOME="$tmp/haspw" WEB_SMOKE_OPTIONAL=0 resolve_playwright 2>/dev/null)" && rc=0 || rc=$?
    check "playwright present" 0 "$rc"
    [ "$rc" = 0 ] && saw_found=1
    if [ "$rc" = 0 ] && [ -d "$out/playwright" ]; then
        pass=$((pass + 1)); echo "  ok    present: returned a dir that really holds playwright"
    else
        fail=$((fail + 1)); echo "  FAIL  present: returned '${out}', which has no playwright/ in it" >&2
    fi

    # 2. absent, no opt-out: BLOCKS. This is the arm the change exists for.
    out="$(HOME="$tmp/nopw" resolve_playwright 2>&1)" && rc=0 || rc=$?
    check "absent, no opt-out" 4 "$rc"
    [ "$rc" = 4 ] && saw_block=1
    case "$out" in
        *BLOCKED*WEB_SMOKE_OPTIONAL*) pass=$((pass + 1)); echo "  ok    blocked message names the opt-out" ;;
        *) fail=$((fail + 1)); echo "  FAIL  blocked message does not say how to proceed: ${out}" >&2 ;;
    esac

    # 3. absent, opted out: skips, exactly as before the change
    out="$(HOME="$tmp/nopw" WEB_SMOKE_OPTIONAL=1 resolve_playwright 2>&1)" && rc=0 || rc=$?
    check "absent, WEB_SMOKE_OPTIONAL=1" 3 "$rc"
    [ "$rc" = 3 ] && saw_skip=1

    # 4. the opt-out must not be able to CREATE a skip where the module exists
    out="$(HOME="$tmp/haspw" WEB_SMOKE_OPTIONAL=1 resolve_playwright 2>/dev/null)" && rc=0 || rc=$?
    check "present + opt-out (opt-out must not skip a working gate)" 0 "$rc"

    # 5. the real box: if this reds, the glob itself broke, not the policy
    out="$(resolve_playwright 2>/dev/null)" && rc=0 || rc=$?
    check "this machine" 0 "$rc" "(${out:-none})"

    # 5b. THE BROWSERS LOOKUP. Exact expected output per arm (a dir, or nothing), so an arm that
    #     prints the wrong dir reds as loudly as one that prints none. Arm "sandboxed" is the one the
    #     change exists for; the other four pin that it never overrides a lookup that already works.
    mkdir -p "$tmp/bh/.cache/ms-playwright" "$tmp/bh_none" "$tmp/xc_empty" "$tmp/xc_has/ms-playwright"
    bcheck() { # label expected actual
        if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "  ok    browsers ${1} -> '${3}'"
        else fail=$((fail + 1)); echo "  FAIL  browsers ${1} -> '${3}', expected '${2}'" >&2; fi
    }
    bcheck "sandboxed cache, real install" "$tmp/bh/.cache/ms-playwright" \
        "$(env -u PLAYWRIGHT_BROWSERS_PATH HOME="$tmp/bh" XDG_CACHE_HOME="$tmp/xc_empty" bash -c "$(declare -f resolve_browsers); resolve_browsers" 2>/dev/null)"
    bcheck "caller's PLAYWRIGHT_BROWSERS_PATH wins" "" \
        "$(PLAYWRIGHT_BROWSERS_PATH=/x HOME="$tmp/bh" XDG_CACHE_HOME="$tmp/xc_empty" bash -c "$(declare -f resolve_browsers); resolve_browsers" 2>/dev/null)"
    bcheck "sandbox that holds its own browsers" "" \
        "$(env -u PLAYWRIGHT_BROWSERS_PATH HOME="$tmp/bh" XDG_CACHE_HOME="$tmp/xc_has" bash -c "$(declare -f resolve_browsers); resolve_browsers" 2>/dev/null)"
    bcheck "XDG_CACHE_HOME unset" "" \
        "$(env -u PLAYWRIGHT_BROWSERS_PATH -u XDG_CACHE_HOME HOME="$tmp/bh" bash -c "$(declare -f resolve_browsers); resolve_browsers" 2>/dev/null)"
    bcheck "sandboxed, no real install either" "" \
        "$(env -u PLAYWRIGHT_BROWSERS_PATH HOME="$tmp/bh_none" XDG_CACHE_HOME="$tmp/xc_empty" bash -c "$(declare -f resolve_browsers); resolve_browsers" 2>/dev/null)"

    # 5c. PRIVATE-NETWORK REQUESTS: the address rules, and that the smoke really watches and really fails on one.
    node tools/web_private_requests.mjs --selftest > "$tmp/priv.out" 2>&1 && rc=0 || rc=$?
    command grep -q ' ok / 0 FAIL$' "$tmp/priv.out" || rc=9  # exit 0 with no verdict means it never ran
    check "private-network address rules" 0 "$rc" "($(tail -1 "$tmp/priv.out"))"
    command grep -q '^const strays = watchPrivateRequests(page, url);' tools/web_smoke.mjs \
        && command grep -q '^if (strays.size) errors.push(' tools/web_smoke.mjs && rc=0 || rc=$?
    check "the smoke watches its page and fails on a stray" 0 "$rc"

    # 5e. THE GAME'S OWN WEB SAVE CODE, run against a stand-in for the browser's storage.
    node tools/web_save_store_check.mjs --selftest > "$tmp/store.out" 2>&1 && rc=0 || rc=$?
    command grep -q ' ok / 0 FAIL$' "$tmp/store.out" || rc=9
    check "a web save is stored before it is called saved" 0 "$rc" "($(tail -1 "$tmp/store.out"))"

    # 5d. THE SAVE CHECK CANNOT BE LEFT OFF: an inherited value is cleared, only the argument sets one.
    out="$(WEB_SMOKE_BLIND_SAVE_WAIT_MS=4000 bash -c "$(declare -f blind_wait); blind_wait; echo \"[\${WEB_SMOKE_BLIND_SAVE_WAIT_MS-unset}]\"")"
    bcheck "blind save wait inherited from the environment" "[unset]" "$out"
    out="$(bash -c "$(declare -f blind_wait); blind_wait --blind-save-wait 400 >/dev/null; echo \"[\${WEB_SMOKE_BLIND_SAVE_WAIT_MS-unset}]\"")"
    bcheck "blind save wait asked for by hand" "[400]" "$out"
    blind_wait --blind-save-wait soon 2>/dev/null && rc=0 || rc=$?
    check "blind save wait without a number" 2 "$rc"

    # 6. THE SERVER OWNS ITS PORT. Port 0: it binds a free port and serves OUR directory (a marker file
    #    read back over HTTP, so "something answered" cannot pass for "our server answered").
    mkdir -p "$tmp/www"; echo "smoke-$$-marker" > "$tmp/www/marker.txt"
    SERVER=""; BOUND=""
    start_server 0 "$tmp/www" 2>/dev/null && rc=0 || rc=$?
    local got=""
    [ "$rc" = 0 ] && got="$(python3 -c 'import sys,urllib.request; print(urllib.request.urlopen(sys.argv[1], timeout=5).read().decode().strip())' "http://127.0.0.1:$BOUND/marker.txt" 2>&1)"
    check "server on port 0 binds and serves our dir" 0 "$rc" "(port ${BOUND:-none}, read '${got}')"
    if [ "$got" = "smoke-$$-marker" ]; then pass=$((pass + 1)); echo "  ok    the page came from OUR directory"
    else fail=$((fail + 1)); echo "  FAIL  marker read back as '${got}', not ours" >&2; fi
    # 7. a port ANOTHER process holds: BLOCKED (4), never a smoke of that process's page. The holder is
    #    the same server binary on port 0, so the busy port is real and nothing else is assumed free.
    local held="$BOUND" first="$SERVER"
    start_server "$held" "$tmp/www" 2> "$tmp/busy.err" && rc=0 || rc=$?
    check "port already held by another listener" 4 "$rc"
    if command grep -a -q 'never listened on port' "$tmp/busy.err"; then pass=$((pass + 1)); echo "  ok    the refusal names the port"
    else fail=$((fail + 1)); echo "  FAIL  refusal text: $(cat "$tmp/busy.err")" >&2; fi
    kill "$first" 2>/dev/null || true; wait "$first" 2>/dev/null || true

    rm -rf "$tmp"
    echo "selftest: ${pass} passed, ${fail} failed"
    if [ "$saw_found$saw_skip$saw_block" != "111" ]; then
        echo "selftest: BROKEN — outcomes seen: found=${saw_found} skip=${saw_skip} blocked=${saw_block};" >&2
        echo "          all three required, or the table is not exercising the policy" >&2
        return 1
    fi
    [ "$fail" -eq 0 ]
}

case "${1:-}" in
    --selftest) selftest; exit $? ;;
esac
blind_wait "$@" || exit $?
[ "${1:-}" = "--blind-save-wait" ] && shift 2

PORT="${1:-0}"   # 0 = a free port the OS picks (was a fixed 8371)
PW_DIR="$(resolve_playwright)" || exit $?
_PW_BROWSERS="$(resolve_browsers)"
[ -n "$_PW_BROWSERS" ] && export PLAYWRIGHT_BROWSERS_PATH="$_PW_BROWSERS"
mkdir -p tmp
SERVER=""; BOUND=""
trap '[ -n "$SERVER" ] && kill "$SERVER" 2>/dev/null || true' EXIT
start_server "$PORT" builds/web || exit $?
echo "[WEB-SMOKE] server pid $SERVER serving builds/web on 127.0.0.1:$BOUND"
PW_MODULE="file://$PW_DIR/playwright/index.mjs" node tools/web_smoke.mjs "http://127.0.0.1:$BOUND"
