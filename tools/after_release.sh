#!/usr/bin/env bash
# after_release.sh — wait for the lane ahead of you to post its RELEASE, then for a free box, then run your command.
#
#   tools/after_release.sh <lane-ahead> [--since ISO] -- <command> [args...]
#   tools/after_release.sh --selftest
#
# WHY. 2026-12-02, one hour: cowir-sfx's waiter matched '%RELEASE%' anywhere, so story's CLAIM ("I'll RELEASE with
# totals") fired it; cowir-main's waiter looped `while box_busy` (exit 0 = FREE) and started a gate beside story's hold;
# and two re-keys crossed into a deadlock. Every lane hand-rolls this. Here it is once, with the two rules that bit:
#   1. the post must BEGIN "<lane-ahead> RELEASE" and come FROM <lane-ahead>, newer than --since (default: now);
#   2. then the box must read FREE (tools/box_busy.sh exit 0), and only then does <command> run.
# The command is not run under box_hold; wrap it yourself (`-- tools/box_hold.sh <you> -- ...`) if it is a lane seat.
# Env: INTERCOM_DB (default ~/.local/share/session-intercom/intercom.db), AFTER_RELEASE_POLL (seconds, default 30),
#      AFTER_RELEASE_BUSY (the free-box check, default tools/box_busy.sh), AFTER_RELEASE_MAX (seconds both waits may
#      take together, default 43200 = 12 h; publish_all's check_polling_bounded refuses an unbounded wait).
# Exit: the command's exit code · 2 usage · 124 gave up waiting (the command did not run).
set -u
DB="${INTERCOM_DB:-$HOME/.local/share/session-intercom/intercom.db}"
POLL="${AFTER_RELEASE_POLL:-30}"
BUSY="${AFTER_RELEASE_BUSY:-tools/box_busy.sh}"
MAX="${AFTER_RELEASE_MAX:-43200}"

released() {  # <lane> <since>: prints the count of matching posts
  local lane="$1" since="$2"
  case "$lane" in *[!a-z0-9_-]*|'') echo 0; return ;; esac
  sqlite3 "$DB" "select count(*) from messages m join sessions s on s.id=m.sender_id where s.name='$lane' and m.body like '$lane RELEASE%' and m.created_at > '$since'" 2>/dev/null || echo 0
}

wait_then_run() {
  local lane="$1" since="$2" n=0 cap; shift 2
  cap="$(awk -v m="$MAX" -v p="$POLL" 'BEGIN { c = (p > 0) ? int(m / p) : int(m); print (c < 1) ? 1 : c }')"
  echo "after_release: waiting for a post beginning '$lane RELEASE' from $lane after $since"
  while [ "$n" -lt "$cap" ] && ! [ "$(released "$lane" "$since")" -gt 0 ] 2>/dev/null; do sleep "$POLL"; n=$((n + 1)); done
  echo "after_release: $lane released; waiting for a free box"
  while [ "$n" -lt "$cap" ] && ! $BUSY >/dev/null 2>&1; do sleep "$POLL"; n=$((n + 1)); done
  [ "$n" -lt "$cap" ] || { echo "after_release: gave up after ${MAX}s without a RELEASE and a free box; NOT running: $*"; exit 124; }
  echo "after_release: box free at $(date -u +%H:%M:%SZ); running: $*"
  "$@"
}

selftest() {
  local T; T="$(mktemp -d "${TMPDIR:-tmp}/after_release.XXXXXX")" || exit 1
  local fails=0 db="$T/i.db" out
  sqlite3 "$db" "create table sessions(id text, name text); create table messages(id integer, sender_id text, body text, created_at text);
    insert into sessions values('a','cowir-sfx'),('b','cowir-story');"
  printf '#!/bin/sh\nexit 0\n' > "$T/free"; printf '#!/bin/sh\nexit 1\n' > "$T/busy"; chmod +x "$T/free" "$T/busy"
  run() { INTERCOM_DB="$db" AFTER_RELEASE_POLL=0.2 AFTER_RELEASE_BUSY="$1" timeout 3 bash "$0" cowir-sfx --since 2026-12-02T10:00:00 -- touch "$T/ran"; }
  check() { local label="$1" want="$2" got=held; [ -e "$T/ran" ] && got=ran; if [ "$got" = "$want" ]; then echo "ok   $label"; else echo "FAIL $label (wanted $want)"; fails=1; fi; rm -f "$T/ran"; }
  sqlite3 "$db" "insert into messages values(1,'b','cowir-sfx RELEASE is what story will wait for','2026-12-02T11:00:00Z')"
  run "$T/free" >/dev/null; check "another lane quoting the key does not fire it" held
  sqlite3 "$db" "insert into messages values(2,'a','I''ll RELEASE with totals','2026-12-02T11:01:00Z')"
  run "$T/free" >/dev/null; check "the lane's own CLAIM mentioning RELEASE does not fire it" held
  sqlite3 "$db" "insert into messages values(3,'a','cowir-sfx RELEASE 09:00Z, box free','2026-12-02T09:00:00Z')"
  run "$T/free" >/dev/null; check "a RELEASE older than --since does not fire it" held
  sqlite3 "$db" "insert into messages values(4,'a','cowir-sfx RELEASE 12:00Z, box free','2026-12-02T12:00:00Z')"
  run "$T/busy" >/dev/null; check "a real RELEASE on a BUSY box still waits" held
  run "$T/free" >/dev/null; check "a real RELEASE on a FREE box runs the command" ran
  out="$(AFTER_RELEASE_MAX=1 run "$T/busy")"; e=$?; check "a wait past AFTER_RELEASE_MAX gives up" held
  case "$e:$out" in 124:*"gave up after 1s"*) echo "ok   giving up says so and exits 124 (timeout 3 also exits 124, hence the message)" ;; *) echo "FAIL giving up: exit $e, output: $out"; fails=1 ;; esac
  out="$(bash "$0" 'x;drop' -- true 2>&1)"; [ $? = 2 ] && echo "ok   a lane name outside [a-z0-9_-] is refused" || { echo "FAIL bad lane name: $out"; fails=1; }
  rm -rf "$T"
  [ "$fails" = 0 ] && { echo "after_release selftest: every arm as expected"; exit 0; }
  echo "after_release selftest: an arm FAILED"; exit 1
}

[ "${1:-}" = --selftest ] && selftest
lane="${1:-}"; shift || true
since="$(date -u +%Y-%m-%dT%H:%M:%S)"
[ "${1:-}" = --since ] && { since="${2:-}"; shift 2; }
[ "${1:-}" = -- ] && shift || { sed -n 3,5p "$0" >&2; exit 2; }
case "$lane" in ''|*[!a-z0-9_-]*) echo "after_release: bad lane name '$lane'" >&2; exit 2 ;; esac
[ "$#" -gt 0 ] || { sed -n 3,5p "$0" >&2; exit 2; }
wait_then_run "$lane" "$since" "$@"
