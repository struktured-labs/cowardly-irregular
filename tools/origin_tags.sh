#!/usr/bin/env bash
# The ONE place that asks origin for its newest v3.33.* tag. Sourced by publish_all.sh,
# store_status.sh and reap_release_worktrees.sh; run directly only for --selftest.
#
# WHY THIS EXISTS
# ---------------
# `git ls-remote --tags origin 'refs/tags/v3.33.*'` can answer SHORT with exit code 0.
# Measured 2026-10-23: 978 lines instead of 1160, every tag after .616 (or .674) missing, same
# last line, nothing on stderr. It is bursty, not a steady rate. That one mechanism had three
# separate resolvers, and each was patched apart by whoever was standing there:
#
#   publish_all.sh  .699's first publish aborted "SUPERSEDED ... by v3.33.616-alpha" and the
#                   second split the store. Fixed in .700 by re-asking until $TAG is listed.
#   store_status.sh .701's publish ended ec 1, "BEHIND (v3.33.674-alpha)" on all three channels
#                   while all three were SERVING .701. Not fixed until this file.
#   reap_*.sh       protects the worktree at the newest tag. A short reply moves that guard
#                   onto an older tree, which is the direction a tool that deletes must not go.
#
# Three sites of one mechanism means the fourth gets written next. So the reply is judged
# here, once, against two invariants, and every caller gets the same verdict.
#
# THE TWO INVARIANTS (a reply that breaks either is STALE: re-asked, then UNKNOWN)
#   WANT   a tag the caller knows exists must be listed. Only publish_all has one (its $TAG,
#          which the evidence gate already found on origin), so this covers that caller alone.
#   FLOOR  the newest tag cannot be OLDER than a version the caller has seen shipped. We only
#          publish tags, so a store serving .701 rules out a newest tag of .674. This is the
#          ONLY cover for a standalone store_status run, which has no WANT to pass. It is
#          load-bearing, not belt-and-braces.
#   The FLOOR is why .701's false red was visible at all: the resolver failed silently and the
#   only clue was a verdict contradicting a second, independently obtained fact. A resolver
#   that fails silently is caught by checking it against another source, not by more logging.
#
# ⚠️ KNOWN EDGE, written down so nobody debugs it twice: a tag DELETED from origin while its
#    build is still served makes the FLOOR contradiction PERMANENT (the store legitimately
#    serves a version newer than every tag). It fails toward UNKNOWN, never BEHIND, which is
#    the right direction. We do re-cut tags here (.699's was force-pushed, target unchanged);
#    a re-cut keeps the name, so only an outright delete hits this.
#
# ⛔ THE COMPARATOR IS A HAZARD ON ITS OWN. Versions compare per component, numerically
#    (`sort -V`). A string compare puts v3.33.99 above v3.33.701 and passes every test built
#    from tags that happen to sort both ways alike, so the selftest has arms where lexical and
#    numeric order DISAGREE.
#
# API:   origin_newest_tag LABEL [WANT] [FLOOR]
#        stdout  the newest v3.33.* tag on the success path, nothing otherwise
#        return  0 resolved · 1 origin unreachable · 2 answered, no v3.33.* tag parsed
#                3 STALE: broke an invariant on every one of OT_RETRIES replies (UNKNOWN)
#        The reason goes to STDERR, prefixed "[LABEL]": every caller runs this inside $(...),
#        so a global set here would die with the subshell, and stderr is what reaches the log.
# Env:   OT_GIT (git) · OT_REMOTE (origin) · OT_RETRIES (6)
#        OT_TERMINUS: the ref-order-LAST tag a complete reply must contain. Unset = derived
#        from this repo's local tags; "-" = off (the selftest's existing arms).
#        OT_RETRY_DELAY (falls back to PUB_STALE_RETRY_DELAY, then 2s): the FIRST wait. Each later
#        wait doubles, capped at OT_RETRY_CAP (30s), so the default budget is 2+4+8+16+30 = 60s.
#        ⛔ WHY NOT 3 x 2s: short replies come in BURSTS. .823 (reap, pre-upload) and .824 (store,
#        post-upload) each got THREE short replies in a row 2s apart (1262/1201/1201 and
#        1204/1203/1264 lines vs a true ~1386) and went UNKNOWN; sampled after .824, 1 reply in
#        12 was short (964 lines) and the next, 5s later, was whole. A burst outlasts 6s. The
#        longer wait costs nothing on a whole reply: it is only spent on a short one.
#
# Usage: tools/origin_tags.sh --selftest

# Is $1 strictly older than $2? Per-component numeric, never a string compare.
_ot_older() {
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]
}

origin_newest_tag() {
    local label="${1:-tags}" want="${2:-}" floor="${3:-}"
    local tries="${OT_RETRIES:-6}" delay="${OT_RETRY_DELAY:-${PUB_STALE_RETRY_DELAY:-2}}"
    local cap="${OT_RETRY_CAP:-30}"
    local raw refs ec t try why term errf err
    # ⛔ TERMINUS — WANT and FLOOR both ask "is a tag I KNOW listed / not undercut", and a
    # truncated reply passes both whenever the cut falls AFTER the known tag. ls-remote prints
    # refs in BYTE order, so ".745" sorts before ".75"/".8"/".9": measured 2026-10-31 on the live
    # reply, refs/tags/v3.33.745-alpha was line 1198 of 1228 and .746 — the next tag — sorts in
    # the first of the 30 lines after it. A cut there keeps WANT/FLOOR, drops the newer tag, and
    # store_status reads CURRENT while the store is BEHIND. Short replies are real and bursty
    # (5 of 39 polls in one hour that night, 1046 and 986 lines vs a true 1228, all ec 0).
    # A COMPLETE reply always reaches the ref-order-last tag, so require it. Taken from this
    # repo's local tags (byte order, LC_ALL=C, as git prints), the same source reap's FLOOR
    # uses; a stale local list only makes the anchor earlier, never wrong. Outside a repo there
    # is no anchor and the resolver behaves exactly as before.
    # ⛔ ONLY WHEN OT_GIT IS UNSET. The anchor must come from the same universe as the reply. A
    # caller that fakes the remote through OT_GIT (store_status's selftest) is answered from a
    # fixture, and this repo's real tags are not that fixture's tags: the first version derived
    # v3.33.99-alpha there and turned 4 of its 25 arms STALE. reap fakes it the other way
    # (OT_REMOTE = a fixture repo, real git), where local tags ARE the remote's, so it keeps one.
    term="${OT_TERMINUS-}"
    if [ -z "$term" ] && [ -z "${OT_GIT:-}" ]; then
        term="$(git tag -l 'v3.33.*' 2>/dev/null | grep -E '^v3\.33\.[0-9]+-alpha$' | LC_ALL=C sort | tail -1)"
    fi
    [ "$term" = "-" ] && term=""
    for try in $(seq 1 "$tries"); do
        # ⛔ NEVER `2>&1` HERE (2026-12-11, measured). ssh dup()s its stderr and sets O_NONBLOCK on it, and
        # O_NONBLOCK lives on the SHARED open file description. With 2>&1 into this $(...) pipe, ssh's
        # stderr IS git's stdout, so once the 64 KiB pipe fills git's writes get EAGAIN and the reply is
        # cut short: exit 0, no error text, a PREFIX of the list. This exact line with 2>&1, run in a
        # script: 5/5 short (388-744 of 1472 lines). With stderr anywhere else: 1472 lines, 5/5.
        # strace: ssh `dup(2) = 6`, `fcntl(6, F_SETFL, O_WRONLY|O_NONBLOCK)`. That is the "bursty
        # short reply" this file was written for, and why it was worse under load (a slower reader
        # fills the pipe). stderr goes to a FILE (a file never fills), read back for the messages.
        errf="$(mktemp "${TMPDIR:-/tmp}/ot_lsr.XXXXXX")" || { echo "[${label}] origin UNREACHABLE: cannot make a temp file for ls-remote's stderr" >&2; return 1; }
        raw="$("${OT_GIT:-git}" ls-remote --tags "${OT_REMOTE:-origin}" 'refs/tags/v3.33.*' 2>"$errf")"; ec=$?
        err="$(head -c 4000 "$errf")"; rm -f "$errf"
        if [ "$ec" -ne 0 ]; then
            echo "[${label}] origin UNREACHABLE: git ls-remote exited ${ec}: $(printf '%s\n%s' "$err" "$raw" | grep -v '^$' | head -2 | tr '\n' ' ')" >&2
            return 1
        fi
        # ⛔ SHAPE BEFORE ORDER. `raw` WAS captured with 2>&1 (until 2026-12-11, see above), so a `remote:
        # warning ...` line sat in it beside the refs. The filter stays: a fake or a wrapper can still
        # print junk on stdout, and the old parse (`awk '{print $2}' | sort -V | tail -1`) took
        # ANY second field. "warning" sorts above every v3.33 tag, so it came back as the newest
        # with ec 0 -- and neither invariant could see it: WANT found its tag elsewhere in the
        # reply, and FLOOR can only catch junk that sorts BELOW it. Measured by @cowir-main on
        # 5e60cd640, all five WANT/FLOOR combinations. Both invariants judge ORDER and
        # COMPLETENESS (the truncation's axis); this judges SHAPE, a different axis.
        # A ref line is a 40-hex sha and refs/tags/v3.33.<N>-alpha -- every one of origin's
        # 672 tags on 2026-10-24, and the only form butler's versions are read in. The anchored
        # `$` also drops the peeled ^{} lines. WANT is checked against THESE lines, not the raw
        # reply, so a `remote:` line quoting the wanted ref cannot vouch for a short list.
        # ⚠️ THAT COUNT IS 672, NOT 1164/2 = 582 (@cowir-main, re-measured live at the fold). Only
        # 492 of origin's v3.33 tags are ANNOTATED and carry a second ^{} line; the other 180 are
        # lightweight and carry one. 492*2 + 180 = 1164, so halving the line count is wrong by 90.
        # Derive a tag count from DISTINCT NAMES (`sed 's#\^{}$##' | sort -u`), never from lines.
        # The shape claim itself re-verified: 0 exceptions across all 672 names.
        refs="$(printf '%s\n' "$raw" | awk 'length($1) == 40 && $1 ~ /^[0-9a-f]+$/ && $2 ~ /^refs\/tags\/v3\.33\.[0-9]+-alpha$/ { print $2 }')"
        # Split assignment: `local t=$(...)` would discard the status, and the -z test below is
        # what classifies "answered but unparseable" rather than the pipeline's own code.
        t="$(printf '%s\n' "$refs" | sed 's#refs/tags/##' | sort -V | tail -1)"
        if [ -z "$t" ]; then
            echo "[${label}] origin ANSWERED but no line of its reply is a v3.33.<N>-alpha tag ref: $(printf '%s\n%s' "$raw" "$err" | grep -v '^$' | head -2 | tr '\n' ' ')" >&2
            return 2
        fi
        why=""
        # Exact field match: a grep pattern would read the tag's dots as wildcards.
        if [ -n "$want" ] && ! printf '%s\n' "$refs" | awk -v w="refs/tags/${want}" '$1 == w { f = 1 } END { exit !f }'; then
            why="${want} not among them"
        elif [ -n "$floor" ] && _ot_older "$t" "$floor"; then
            why="its newest ${t} is OLDER than ${floor}, which has already shipped"
        elif [ -n "$term" ] && ! printf '%s\n' "$refs" | awk -v w="refs/tags/${term}" '$1 == w { f = 1 } END { exit !f }'; then
            why="it stops before ${term}, the last tag in ref order, so it was cut short (a newer tag sorts in that gap)"
        fi
        if [ -z "$why" ]; then
            printf '%s' "$t"
            return 0
        fi
        echo "[${label}] origin reply ${try}/${tries} is STALE: $(printf '%s\n' "$raw" | wc -l) line(s), ${why}." >&2
        if [ "$try" -lt "$tries" ]; then
            sleep "$delay"
            delay=$(( delay * 2 )); [ "$delay" -gt "$cap" ] && delay="$cap"
        fi
    done
    echo "[${label}] origin never gave a consistent tag list in ${tries} replies -- newest tag UNKNOWN." >&2
    echo "[${label}]   An inconsistent reply is not a newer tag and not an older store; nothing is concluded from it." >&2
    return 3
}

_ot_selftest() {
    local dir pass=0 fail=0 seen0=0 seen1=0 seen2=0 seen3=0
    dir="$(mktemp -d "${TMPDIR:-/tmp}/origintags.XXXXXX")"
    # shellcheck disable=SC2064
    trap "rm -rf '$dir'" EXIT

    # Replies are built from tag lists the way origin prints them: an annotated tag line plus
    # its peeled ^{} line, so the ^{} filter is exercised and not just the happy shape.
    _reply() { local n; for n in "$@"; do
        printf '%040d\trefs/tags/v3.33.%s-alpha\n%040d\trefs/tags/v3.33.%s-alpha^{}\n' 0 "$n" 1 "$n"
    done; }
    _reply 615 616 673 674 699 700 701 > "$dir/full"
    _reply 615 616 673 674                > "$dir/short674"
    _reply 98 99                          > "$dir/top99"
    _reply 99 674                         > "$dir/mixed"
    _reply 615 616 673 674 700            > "$dir/top700"
    : > "$dir/empty"

    local fake="$dir/git" ctr="$dir/calls"
    _mkgit() {   # each arg: a reply file name, or "fail"; the LAST one repeats forever
        : > "$ctr"
        printf '%s\n' "$@" > "$dir/seq"
        cat > "$fake" <<FAKE
#!/usr/bin/env bash
n=\$(( \$(cat "$ctr" 2>/dev/null || echo 0) + 1 )); echo "\$n" > "$ctr"
k=\$(wc -l < "$dir/seq"); [ "\$n" -lt "\$k" ] && k=\$n
r=\$(sed -n "\${k}p" "$dir/seq")
[ "\$r" = fail ] && { echo "fatal: Could not read from remote repository." >&2; exit 128; }
cat "$dir/\$r"
FAKE
        chmod +x "$fake"
    }
    # name · want-ec · want-stdout · want-calls · WANT · FLOOR · reply sequence...
    _arm() {
        local name="$1" wec="$2" wout="$3" wcalls="$4" want="$5" floor="$6"; shift 6
        _mkgit "$@"
        local out ec calls bad=""
        # ARM_PATHGIT: real git with only ls-remote faked (a PATH wrapper), OT_GIT unset — the
        # only honest way to test the derived anchor, which is off whenever OT_GIT is set.
        out="$(cd "${ARM_CWD:-.}" && if [ -n "${ARM_PATHGIT:-}" ]; then
                   PATH="$dir/pathgit:$PATH" OT_TERMINUS="${ARM_TERM--}" OT_RETRIES=3 OT_RETRY_DELAY=0 origin_newest_tag selftest "$want" "$floor"
               else
                   OT_TERMINUS="${ARM_TERM--}" OT_GIT="$fake" OT_RETRIES=3 OT_RETRY_DELAY=0 origin_newest_tag selftest "$want" "$floor"
               fi 2>"$dir/err")"; ec=$?
        calls="$(cat "$ctr")"
        [ "$ec" -eq "$wec" ]       || bad="exit $ec (wanted $wec)"
        [ "$out" = "$wout" ]       || bad="${bad}${bad:+; }stdout '$out' (wanted '$wout')"
        [ "$calls" -eq "$wcalls" ] || bad="${bad}${bad:+; }ls-remote called $calls (wanted $wcalls)"
        # Every non-zero verdict must say why, on stderr, or the operator reads a bare exit code.
        if [ "$ec" -ne 0 ] && ! [ -s "$dir/err" ]; then bad="${bad}${bad:+; }no reason on stderr"; fi
        case "$ec" in 0) seen0=1 ;; 1) seen1=1 ;; 2) seen2=1 ;; 3) seen3=1 ;; esac
        if [ -z "$bad" ]; then pass=$((pass+1)); printf '  ok    %-46s exit %s, %s call(s)\n' "$name" "$ec" "$calls"
        else fail=$((fail+1)); printf '  FAIL  %-46s %s\n' "$name" "$bad"; fi
    }
    local T=v3.33.701-alpha

    _arm "full reply, no invariants"                 0 "$T" 1 ""  ""                full
    _arm "unreachable origin"                        1 ""   1 ""  ""                fail
    _arm "answered, no v3.33 tag"                    2 ""   1 ""  ""                empty
    # WANT, the publish_all invariant
    _arm "WANT: short then full -> re-asked"         0 "$T" 2 "$T" ""               short674 full
    _arm "WANT: short x3 -> UNKNOWN"                 3 ""   3 "$T" ""               short674
    # FLOOR, the only cover for a standalone store_status run
    _arm "FLOOR: short then full -> re-asked"        0 "$T" 2 ""  "$T"              short674 full
    _arm "FLOOR: short x3 -> UNKNOWN"                3 ""   3 ""  "$T"              short674
    _arm "FLOOR equal to newest is consistent"       0 "$T" 1 ""  "$T"              full
    # THE TWIN THAT KEEPS A TRUE 'BEHIND' POSSIBLE: a genuinely newer tag over an older floor
    # is the ordinary case store_status exists to report. An eager FLOOR would re-ask it.
    _arm "FLOOR below newest: no re-ask"             0 "$T" 1 ""  v3.33.700-alpha   full
    # LEXICAL vs NUMERIC DISAGREE: as strings ".99" > ".674"; as versions it is far older.
    _arm "FLOOR .674 vs top .99 -> STALE (numeric)"  3 ""   3 ""  v3.33.674-alpha   top99
    _arm "FLOOR .99 vs top .674 -> consistent"       0 v3.33.674-alpha 1 "" v3.33.99-alpha short674
    _arm "newest of {.99,.674} is .674"              0 v3.33.674-alpha 1 "" ""      mixed
    # WANT is checked by exact field match, not by the reply's top: a reply topping out ABOVE
    # the floor but missing the wanted tag is still stale.
    _arm "WANT missing though top >= FLOOR"          3 ""   3 "$T" v3.33.673-alpha  short674
    _arm "WANT present, FLOOR satisfied"             0 v3.33.700-alpha 1 v3.33.700-alpha v3.33.674-alpha top700
    # SHAPE: junk that sorts ABOVE every tag, in the merged 2>&1 capture. The old parse returned
    # "warning" / "zzz" / a quoted ref as the newest with ec 0, past both invariants.
    { echo "remote: warning: the remote end hung up on a slow client"; cat "$dir/full"; } > "$dir/warnfull"
    # SECOND fields: the old parse read only $2, so single-word junk lines never reached it and
    # an arm built from them passes with the filter removed (measured: it did).
    { cat "$dir/full"; echo "hint: zzz"; echo "remote: v9.9.9-alpha"; } > "$dir/zzzfull"
    { echo "remote: refs/tags/v3.33.999-alpha is being mirrored"; cat "$dir/full"; } > "$dir/quoted999"
    { echo "remote: refs/tags/v3.33.701-alpha is being mirrored"; cat "$dir/short674"; } > "$dir/quotedwant"
    { echo "remote: warning: nothing to see"; } > "$dir/onlyjunk"
    _arm "junk 'warning' above every tag is ignored"   0 "$T" 1 ""  ""              warnfull
    _arm "  ...with WANT and FLOOR set"                0 "$T" 1 "$T" v3.33.700-alpha warnfull
    _arm "'zzz' and 'v9.9.9-alpha' are ignored"        0 "$T" 1 ""  ""              zzzfull
    _arm "a remote: line quoting a ref is no tag"      0 "$T" 1 ""  ""              quoted999
    # ...and it cannot VOUCH for a short list by naming the wanted tag.
    _arm "quoted WANT does not vouch for a short list" 3 ""   3 "$T" ""             quotedwant
    _arm "only junk -> no tag (2), not a junk tag"     2 ""   1 ""  ""              onlyjunk
    # TERMINUS. In ref order 701 < 702 < 98 < 99, so a PREFIX cut right after 701 keeps WANT=701
    # and FLOOR=701 and loses 702: before the anchor this returned .701 with ec 0.
    _reply 615 616 673 674 699 700 701 702 98 99 > "$dir/fullt"
    _reply 615 616 673 674 699 700 701             > "$dir/cut701"
    ARM_TERM=v3.33.99-alpha _arm "TERMINUS: cut after WANT -> STALE, not .701" 3 "" 3 "$T" "$T" cut701
    ARM_TERM=v3.33.99-alpha _arm "TERMINUS: cut then full -> re-asked, .702"   0 v3.33.702-alpha 2 "$T" "$T" cut701 fullt
    ARM_TERM=v3.33.99-alpha _arm "TERMINUS: full reply resolves at once"       0 v3.33.702-alpha 1 "$T" "$T" fullt
    # DERIVED (OT_TERMINUS unset) from a throwaway repo's local tags, byte order: {5, 98, 615}
    # -> 98. So the arm judges the derivation, not whatever tags the selftest's own repo holds.
    git init -q "$dir/repo" && git -C "$dir/repo" -c user.email=t@t -c user.name=t commit -q --allow-empty -m t \
        && for n in 5 98 615; do git -C "$dir/repo" tag "v3.33.${n}-alpha"; done
    _reply 5 615 616 98 > "$dir/has98"; _reply 5 615 616 > "$dir/no98"
    mkdir -p "$dir/pathgit"; local realgit; realgit="$(command -v git)"
    printf '#!/usr/bin/env bash\n[ "$1" = ls-remote ] && exec "%s" "$@"\nexec "%s" "$@"\n' "$fake" "$realgit" > "$dir/pathgit/git"
    chmod +x "$dir/pathgit/git"
    ARM_PATHGIT=1 ARM_TERM="" ARM_CWD="$dir/repo" _arm "TERMINUS derived from local tags: present" 0 v3.33.616-alpha 1 "" "" has98
    ARM_PATHGIT=1 ARM_TERM="" ARM_CWD="$dir/repo" _arm "TERMINUS derived from local tags: cut"     3 "" 3 "" "" no98
    # THE store_status REGRESSION: a faked remote (OT_GIT) inside a repo WITH tags derives no
    # anchor, so a fixture reply that lacks the repo's last tag is not called short.
    ARM_TERM="" ARM_CWD="$dir/repo" _arm "OT_GIT fake in a tagged repo -> no anchor" 0 v3.33.616-alpha 1 "" "" no98
    # Outside any repo there is no anchor: exactly the old behaviour, by design.
    mkdir -p "$dir/norepo"
    ARM_PATHGIT=1 ARM_TERM="" ARM_CWD="$dir/norepo" GIT_CEILING_DIRECTORIES="$dir" _arm "no repo -> no anchor, old behaviour" 0 v3.33.616-alpha 1 "" "" no98
    # The retry budget is the env's, not a constant.
    _mkgit short674
    OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=0 OT_RETRIES=5 origin_newest_tag selftest "$T" "" >/dev/null 2>&1
    if [ "$(cat "$ctr")" -eq 5 ]; then pass=$((pass+1)); printf '  ok    %-46s 5 call(s)\n' "OT_RETRIES=5 is honoured"
    else fail=$((fail+1)); printf '  FAIL  %-46s %s call(s)\n' "OT_RETRIES=5 is honoured" "$(cat "$ctr")"; fi

    # THE BURST (.823/.824): three short replies in a row, then a whole one. Under the old default
    # budget (3 asks) this was UNKNOWN; the default must now reach the fourth reply and resolve.
    _mkgit short674 short674 short674 full
    local bout bec
    bout="$(OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=0 origin_newest_tag selftest "$T" "" 2>/dev/null)"; bec=$?
    if [ "$bec" -eq 0 ] && [ "$bout" = "$T" ] && [ "$(cat "$ctr")" -eq 4 ]; then pass=$((pass+1)); printf '  ok    %-46s 4 call(s), %s\n' "default budget outlasts a 3-reply burst" "$bout"
    else fail=$((fail+1)); printf '  FAIL  %-46s ec %s, out %s, %s call(s)\n' "default budget outlasts a 3-reply burst" "$bec" "$bout" "$(cat "$ctr")"; fi
    # CONTROL: the default is still finite -- a burst that never ends is UNKNOWN after 6 asks.
    _mkgit short674
    OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=0 origin_newest_tag selftest "$T" "" >/dev/null 2>&1; bec=$?
    if [ "$bec" -eq 3 ] && [ "$(cat "$ctr")" -eq 6 ]; then pass=$((pass+1)); printf '  ok    %-46s 6 call(s), exit 3\n' "default budget is finite: 6 asks"
    else fail=$((fail+1)); printf '  FAIL  %-46s ec %s, %s call(s)\n' "default budget is finite: 6 asks" "$bec" "$(cat "$ctr")"; fi
    # BACKOFF: the waits double from OT_RETRY_DELAY and stop at OT_RETRY_CAP. `sleep` is shadowed
    # by a function that records its argument, so the schedule is read, not slept.
    _mkgit short674
    local waits
    waits="$( sleep() { printf '%s ' "$1"; }
              OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=2 origin_newest_tag selftest "$T" "" 2>/dev/null )"
    if [ "$waits" = "2 4 8 16 30 " ]; then pass=$((pass+1)); printf '  ok    %-46s %s\n' "waits double from 2s, capped at 30s" "$waits"
    else fail=$((fail+1)); printf '  FAIL  %-46s waits were "%s" (wanted "2 4 8 16 30 ")\n' "waits double from 2s, capped at 30s" "$waits"; fi

    # SHARED STREAM (2026-12-11): the fake answers like the real ssh transport does. When its stdout and
    # stderr are ONE open file (the caller used 2>&1), the reply is cut short; otherwise it is whole. The
    # old capture (2>&1) read 6 short replies and gave up (exit 3); stderr to a file resolves on the 1st ask.
    : > "$ctr"
    cat > "$fake" <<FAKE
#!/usr/bin/env bash
n=\$(( \$(cat "$ctr" 2>/dev/null || echo 0) + 1 )); echo "\$n" > "$ctr"
echo "remote: a line on stderr" >&2
if [ "\$(readlink /proc/\$\$/fd/1)" = "\$(readlink /proc/\$\$/fd/2)" ]; then cat "$dir/short674"; else cat "$dir/full"; fi
FAKE
    chmod +x "$fake"
    bout="$(OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=0 origin_newest_tag selftest "$T" "" 2>/dev/null)"; bec=$?
    if [ "$bec" -eq 0 ] && [ "$bout" = "$T" ] && [ "$(cat "$ctr")" -eq 1 ]; then pass=$((pass+1)); printf '  ok    %-46s 1 call(s), %s\n' "stderr kept off stdout: whole reply" "$bout"
    else fail=$((fail+1)); printf '  FAIL  %-46s ec %s, out %s, %s call(s) (2>&1 is back?)\n' "stderr kept off stdout: whole reply" "$bec" "$bout" "$(cat "$ctr")"; fi
    # and the UNREACHABLE message still quotes ls-remote's own stderr, now read from the file
    _mkgit fail
    bout="$(OT_TERMINUS=- OT_GIT="$fake" OT_RETRY_DELAY=0 origin_newest_tag selftest "$T" "" 2>&1 >/dev/null)"
    case "$bout" in *"exited 128: fatal: Could not read from remote repository."*) pass=$((pass+1)); printf '  ok    %-46s\n' "UNREACHABLE quotes ls-remote's stderr" ;;
         *) fail=$((fail+1)); printf '  FAIL  %-46s got: %s\n' "UNREACHABLE quotes ls-remote's stderr" "$bout" ;; esac

    echo
    echo "selftest: ${pass} passed, ${fail} failed"
    if [ "$seen0" -ne 1 ] || [ "$seen1" -ne 1 ] || [ "$seen2" -ne 1 ] || [ "$seen3" -ne 1 ]; then
        echo "selftest: BROKEN — verdicts seen: resolved=${seen0} unreachable=${seen1} none=${seen2} stale=${seen3}; all four required" >&2
        return 1
    fi
    [ "$fail" -eq 0 ]
}

# Sourced: define the functions and stop. Executed: the only supported entry is --selftest.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    case "${1:-}" in
        --selftest) _ot_selftest; exit $? ;;
        *)          echo "usage: $0 --selftest   (otherwise source it and call origin_newest_tag)" >&2; exit 2 ;;
    esac
fi
