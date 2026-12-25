#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
"""Split music resources out of a Godot 4.4 web index.pck into index.music.N.pck.

WHY THIS EXISTS
---------------
itch.io's official HTML5 ZIP limits (https://itch.io/docs/creators/html5):

  * at most 1,000 extracted files
  * at most 500 MB extracted in total
  * no single extracted file greater than 200 MB

The 200 MB cap is PER FILE, not for the whole game. One index.pck that holds the
whole project plus 96 kbps music overflows 200 MB; the same audio in a sibling
pack keeps every file under 199,000,000 B and the ZIP under the 500 MB total.
Loose .ogg files would blow the 1,000-file cap (201 music tracks + thousands of
SFX). Extra pcks are the only shape that uses the higher total.

This tool is a BYTE RELOCATION, not a re-encode. It reads the pck Godot just
exported, moves every assets/audio/music/* and music_solo/* sidecar and the .godot/imported
oggvorbisstr it names into one or more music packs, and rewrites index.pck
with the rest. The union of the outputs is the original file set.

Usage:
  pck_split_web_music.py <index.pck> [--limit=BYTES] [--split-at=BYTES]
                         [--patch-shell] [--selftest]
Exit: 0 split (or already-split no-op) · 4 a resulting file is over the cap or
the union does not match · 2 usage / unreadable input.
"""

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile

# Official itch cap is 200 MB per extracted file; this is the existing stage gate.
PCK_LIMIT = 199000000
# Official total is 500 MB extracted. 490 MB leaves a 10 MB margin, same spirit as 199/200.
TOTAL_LIMIT = 490000000
FILE_COUNT_LIMIT = 1000
# Chromium HTTP cache line (advisory split target so a returning visit can cache each file).
PCK_CACHE_LINE = 167772160

GDPC = b"GDPC"


class Error(Exception):
    pass


def _die(msg, code=2):
    print(f"[pck-split] BLOCKED: {msg}", file=sys.stderr)
    sys.exit(code)


# ── GDPC v2 reader / writer (Godot 4.4) ─────────────────────────────────────

def read_pck(path):
    with open(path, "rb") as f:
        magic, fmt, maj, mn, pat, flags = struct.unpack("<4sIIIII", f.read(24))
        if magic != GDPC:
            raise Error(f"{path} is not a Godot pck (magic {magic!r})")
        if fmt != 2:
            raise Error(f"{path} is pack format {fmt}, this tool only writes v2 (Godot 4.x)")
        file_base, = struct.unpack("<Q", f.read(8))
        reserved = f.read(64)
        if len(reserved) != 64:
            raise Error(f"{path}: truncated reserved header")
        n, = struct.unpack("<I", f.read(4))
        files = []
        for _ in range(n):
            sl, = struct.unpack("<I", f.read(4))
            raw = f.read(sl)
            if len(raw) != sl:
                raise Error(f"{path}: truncated path")
            name = raw.split(b"\x00", 1)[0].decode("utf-8")
            ofs, size = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16)
            fl, = struct.unpack("<I", f.read(4))
            files.append({
                "name": name, "ofs": ofs, "size": size, "md5": md5,
                "flags": fl, "raw": raw,
            })
        header = {
            "fmt": fmt, "ver": (maj, mn, pat), "flags": flags,
            "file_base": file_base, "reserved": reserved, "path": path,
        }
    return header, files


def payload_of(header, entry):
    with open(header["path"], "rb") as f:
        f.seek(header["file_base"] + entry["ofs"])
        data = f.read(entry["size"])
    if len(data) != entry["size"]:
        raise Error(f"truncated payload for {entry['name']}")
    return data


def _pad4(n):
    return (4 - (n % 4)) % 4


def write_pck(path, header, entries_with_data, alignment=32):
    """Write a GDPC v2 pack. entry is (meta dict, bytes). flags=0, absolute file_base."""
    maj, mn, pat = header["ver"]
    # Build the index first so we know file_base.
    index = bytearray()
    blobs = []
    cursor = 0  # offset from file_base

    def align(n, a=alignment):
        return (a - (n % a)) % a if a else 0

    for meta, data in entries_with_data:
        raw = meta["raw"]
        sl = len(raw)
        index += struct.pack("<I", sl)
        index += raw
        index += struct.pack("<QQ", cursor, meta["size"])
        index += meta["md5"]
        index += struct.pack("<I", meta["flags"])
        pad = align(len(data))
        blobs.append(data + (b"\x00" * pad))
        cursor += len(data) + pad

    # header: magic + fmt + ver*3 + flags(0) + file_base + reserved*16 + count + index + align
    prelude_len = 4 + 4 + 12 + 4 + 8 + 64 + 4 + len(index)
    header_pad = align(prelude_len)
    file_base = prelude_len + header_pad

    with open(path, "wb") as f:
        f.write(struct.pack("<4sIIIII", GDPC, 2, maj, mn, pat, 0))
        f.write(struct.pack("<Q", file_base))
        f.write(b"\x00" * 64)
        f.write(struct.pack("<I", len(entries_with_data)))
        f.write(index)
        f.write(b"\x00" * header_pad)
        if f.tell() != file_base:
            raise Error(f"internal: file_base mismatch ({f.tell()} != {file_base})")
        for blob in blobs:
            f.write(blob)
    return os.path.getsize(path)


# ── Classification ──────────────────────────────────────────────────────────

IMPORT_PATH_RE = re.compile(r'path="res://(\.godot/imported/[^"]+)"')
DEST_RE = re.compile(r'"res://(\.godot/imported/[^"]+)"')


# music_solo/ holds a second take of a song with its solos lifted, about as big as the song itself. The game
# plays the two as one pair, so they travel in the same pack(s) and stay out of index.pck.
MUSIC_DIRS = ("assets/audio/music/", "assets/audio/music_solo/")


def music_names(header, files):
    """Return the set of packed paths that belong in the music pack(s).

    That's every MUSIC_DIRS entry (the .import sidecars) plus every
    .godot/imported dest those sidecars name. Basename matching is NOT used:
    assets/audio/sfx shares names like ambient_cave.ogg with music.
    """
    names = set()
    dests = set()
    for e in files:
        if e["name"].startswith(MUSIC_DIRS):
            names.add(e["name"])
            text = payload_of(header, e).decode("utf-8", "replace")
            dests.update(IMPORT_PATH_RE.findall(text))
            dests.update(DEST_RE.findall(text))
    names.update(dests)
    missing = [d for d in dests if all(e["name"] != d for e in files)]
    if missing:
        raise Error(f"{len(missing)} music dest_files are not in the pck, e.g. {missing[:3]}")
    return names


def pack_bins(items, limit):
    """Sequential fill into bins whose packed size (data + generous header budget) stays under limit."""
    # Header budget: prelude ~100 B + ~(4+path+16+16+4) per file + 32-byte align.
    def packed_size(group):
        idx = 0
        data = 0
        for meta, blob in group:
            idx += 4 + len(meta["raw"]) + 8 + 8 + 16 + 4
            data += len(blob) + ((32 - (len(blob) % 32)) % 32)
        prelude = 4 + 4 + 12 + 4 + 8 + 64 + 4 + idx
        prelude += (32 - (prelude % 32)) % 32
        return prelude + data

    bins, cur = [], []
    for item in items:
        trial = cur + [item]
        if cur and packed_size(trial) >= limit:
            bins.append(cur)
            cur = [item]
            if packed_size(cur) >= limit:
                raise Error(
                    f"{item[0]['name']} alone would pack at {packed_size(cur):,} B, "
                    f"over the {limit:,} B per-file cap")
        else:
            cur = trial
    if cur:
        bins.append(cur)
    return bins


# ── Shell / service worker patch ────────────────────────────────────────────

def patch_web_shell(build_dir, music_packs):
    """Point the custom shell and the PWA worker at the extra packs."""
    names = [os.path.basename(p) for p in music_packs]
    html_path = os.path.join(build_dir, "index.html")
    html = open(html_path, encoding="utf-8").read()
    # 1. GODOT_EXTRA_PACKS array
    if "GODOT_EXTRA_PACKS" not in html:
        raise Error("index.html has no GODOT_EXTRA_PACKS placeholder — is web/shell.html stale?")
    html, n = re.subn(
        r"const GODOT_EXTRA_PACKS = \[[^\]]*\];",
        "const GODOT_EXTRA_PACKS = " + json.dumps(names) + ";",
        html, count=1)
    if n != 1:
        raise Error("failed to rewrite GODOT_EXTRA_PACKS")
    # 2. fileSizes — insert each pack's size next to index.pck
    sizes = {n: os.path.getsize(os.path.join(build_dir, n)) for n in names}
    index_pck = os.path.join(build_dir, "index.pck")
    if os.path.isfile(index_pck):
        # Progress uses fileSizes[index.pck]. Write the post-split size or
        # the bar still thinks the main pack is ~300 MB.
        sizes["index.pck"] = os.path.getsize(index_pck)
    m = re.search(r'"fileSizes":(\{[^}]*\})', html)
    if not m:
        raise Error("GODOT_CONFIG has no fileSizes object to extend")
    fs = json.loads(m.group(1))
    fs.update(sizes)
    html = html[:m.start(1)] + json.dumps(fs, separators=(",", ":")) + html[m.end(1):]
    open(html_path, "w", encoding="utf-8").write(html)
    print(f"[pck-split] patched {html_path} extra packs {names} fileSizes {sizes}")

    patch_release_packs(build_dir)

    sw_path = os.path.join(build_dir, "index.service.worker.js")
    if os.path.isfile(sw_path):
        sw = open(sw_path, encoding="utf-8").read()
        m = re.search(r"const CACHEABLE_FILES = \[([^\]]*)\];", sw)
        if not m:
            raise Error("service worker has no CACHEABLE_FILES list")
        listed = re.findall(r'"([^"]+)"', m.group(1))
        for n in names:
            if n not in listed:
                listed.append(n)
        new = "const CACHEABLE_FILES = " + json.dumps(listed) + ";"
        sw = sw[:m.start()] + new + sw[m.end():]
        sw = patch_worker_low_memory(sw)
        # Bump CACHE_VERSION so a tab with the old worker refetchs.
        def _bump(mm):
            v = mm.group(1)
            if v.endswith("|music-packs"):
                return mm.group(0)
            return "const CACHE_VERSION = '" + v + "|music-packs';"
        sw, nsub = re.subn(r"const CACHE_VERSION = '([^']*)';", _bump, sw, count=1)
        open(sw_path, "w", encoding="utf-8").write(sw)
        print(f"[pck-split] patched {sw_path} CACHEABLE_FILES {listed}")


# #578 Option B (struktured 2026-12-08): web/shell.html registers the worker as
# index.service.worker.js?lowmem=1 only when the page URL has ?lowmem=1 (opt-in since .879). There the worker
# must not hold the big files (pck, music packs, wasm): served out of Cache Storage
# they killed the first reload on a 1950 MB tab. Desktop keeps the cache.
LOW_MEMORY_MARK = "COWIR_LOW_MEMORY"
LOW_MEMORY_JS = ("const COWIR_LOW_MEMORY = new URL(self.location.href).searchParams.get('lowmem') === '1';\n"
                 "if (COWIR_LOW_MEMORY) { CACHEABLE_FILES.length = 0; } // #578: a low-memory tab streams the big files\n")


def patch_worker_low_memory(sw):
    """Make CACHEABLE_FILES empty when the worker was registered with ?lowmem=1 (idempotent)."""
    if LOW_MEMORY_MARK in sw:
        return sw
    m = re.search(r"const CACHEABLE_FILES = \[[^\]]*\];\n", sw)
    if not m:
        raise Error("service worker has no CACHEABLE_FILES line to gate for low-memory devices (#578)")
    if sw.find("FULL_CACHE", m.end()) < 0:
        raise Error("service worker has no FULL_CACHE after CACHEABLE_FILES -- the low-memory gate "
                    "(#578) must run before FULL_CACHE is built")
    return sw[:m.end()] + LOW_MEMORY_JS + sw[m.end():]


# #578: the shell frees the packs' MEMFS copies on pagehide; FS is not exported,
# so give Module one function that can. Measured on .873 under a 1950 MB cap:
# reload x2 then New Game 3 survived 3/3 with it, 1/3 without.
RELEASE_ANCHOR = 'Module["copyToFS"]=GodotFS.copy_to_fs;'
RELEASE_FN = ('Module["releasePacks"]=function(paths){let n=0;for(const p of paths){try{'
              'const nd=FS.lookupPath(p).node;if(nd&&nd.contents){n+=nd.usedBytes||nd.contents.length;'
              'nd.contents=null;nd.usedBytes=0}}catch(e){}}return n};')


def patch_release_packs(build_dir):
    """Add Module.releasePacks to the exported index.js (idempotent)."""
    js_path = os.path.join(build_dir, "index.js")
    if not os.path.isfile(js_path):
        return False
    js = open(js_path, encoding="utf-8").read()
    if RELEASE_FN in js:
        return True
    if js.count(RELEASE_ANCHOR) != 1:
        raise Error(f"index.js has {js.count(RELEASE_ANCHOR)} copies of {RELEASE_ANCHOR!r}, "
                    "expected 1 -- did the Godot web runtime change? The pagehide pack "
                    "release (#578) cannot be installed.")
    js = js.replace(RELEASE_ANCHOR, RELEASE_ANCHOR + RELEASE_FN)
    open(js_path, "w", encoding="utf-8").write(js)
    print(f"[pck-split] patched {js_path} Module.releasePacks (#578)")
    return True


def extracted_budget(build_dir, file_limit=PCK_LIMIT, total_limit=TOTAL_LIMIT,
                     file_count_limit=FILE_COUNT_LIMIT):
    """Enforce itch HTML5 ZIP limits on the exported folder (extracted = as-shipped)."""
    files = []
    for root, _, names in os.walk(build_dir):
        for n in names:
            p = os.path.join(root, n)
            files.append((p, os.path.getsize(p)))
    total = sum(s for _, s in files)
    over = [(p, s) for p, s in files if s >= file_limit]
    print(f"[itch-budget] {len(files)} files, {total:,} B = {total/1048576:.2f} MiB extracted "
          f"(limits: {file_count_limit} files, {total_limit:,} B total, {file_limit:,} B per file)")
    for p, s in sorted(files, key=lambda t: -t[1])[:12]:
        flag = "  OVER" if s >= file_limit else ""
        print(f"    {s:12,d}  {os.path.relpath(p, build_dir)}{flag}")
    if len(files) > file_count_limit:
        raise Error(f"{len(files)} extracted files > {file_count_limit} itch cap")
    if over:
        raise Error("extracted file(s) at or over the per-file cap: " +
                    ", ".join(f"{os.path.basename(p)}={s:,}" for p, s in over))
    if total >= total_limit:
        raise Error(f"extracted total {total:,} B >= {total_limit:,} B itch cap")
    return total, files


# ── Main split ──────────────────────────────────────────────────────────────

def split(index_pck, limit=PCK_LIMIT, split_at=None, patch_shell=False):
    if split_at is None:
        split_at = min(limit, PCK_CACHE_LINE)
    # Never use a split target at or above the hard cap.
    if split_at >= limit:
        split_at = limit
    header, files = read_pck(index_pck)
    by_name = {e["name"]: e for e in files}
    music = music_names(header, files)
    if not any(n.startswith(MUSIC_DIRS[0]) for n in music):
        raise Error("no assets/audio/music entries in this pck — refusing to invent a pack")
    music_items = []
    rest_items = []
    for e in files:
        data = payload_of(header, e)
        item = (e, data)
        (music_items if e["name"] in music else rest_items).append(item)
    print(f"[pck-split] {index_pck}: {len(files)} entries, "
          f"{len(music_items)} music ({sum(e['size'] for e,_ in music_items):,} B), "
          f"{len(rest_items)} stay in index.pck ({sum(e['size'] for e,_ in rest_items):,} B)")

    bins = pack_bins(sorted(music_items, key=lambda it: it[0]["name"]), split_at)
    build_dir = os.path.dirname(os.path.abspath(index_pck)) or "."
    tmp_index = index_pck + ".rest.tmp"
    write_pck(tmp_index, header, rest_items)
    music_paths = []
    try:
        for i, group in enumerate(bins, start=1):
            dest = os.path.join(build_dir, f"index.music.{i}.pck")
            write_pck(dest, header, group)
            sz = os.path.getsize(dest)
            print(f"[pck-split] wrote {dest}  {sz:,} B  ({len(group)} files)")
            if sz >= limit:
                raise Error(f"{dest} is {sz:,} B, at or over {limit:,}")
            music_paths.append(dest)
        # Atomic replace of index.pck only after music packs landed.
        os.replace(tmp_index, index_pck)
        tmp_index = None
    finally:
        if tmp_index and os.path.exists(tmp_index):
            os.remove(tmp_index)

    # Union check: every original path present exactly once.
    union = {}
    for pck in [index_pck] + music_paths:
        _, ents = read_pck(pck)
        for e in ents:
            if e["name"] in union:
                raise Error(f"{e['name']} appears in more than one pck after the split")
            union[e["name"]] = e
    original = {e["name"] for e in files}
    if set(union) != original:
        missing = original - set(union)
        extra = set(union) - original
        raise Error(f"union mismatch after split: missing {list(missing)[:5]} extra {list(extra)[:5]}")
    # md5 identity
    for e in files:
        if union[e["name"]]["md5"] != e["md5"] or union[e["name"]]["size"] != e["size"]:
            raise Error(f"{e['name']} changed in the split (md5 or size)")
    print(f"[pck-split] union ok: {len(union)} files across {1 + len(music_paths)} pcks")
    idx_sz = os.path.getsize(index_pck)
    print(f"[pck-split] index.pck now {idx_sz:,} B")
    if idx_sz >= limit:
        raise Error(f"index.pck is still {idx_sz:,} B, at or over {limit:,}")
    if patch_shell:
        patch_shell_dir = build_dir
        patch_web_shell(patch_shell_dir, music_paths)
        extracted_budget(patch_shell_dir, file_limit=limit)
    return music_paths


# ── Self-test ───────────────────────────────────────────────────────────────

def _synthetic_entry(name, data):
    raw = name.encode("utf-8")
    raw = raw + (b"\x00" * _pad4(len(raw)))
    import hashlib
    return ({
        "name": name, "ofs": 0, "size": len(data),
        "md5": hashlib.md5(data).digest(), "flags": 0, "raw": raw,
    }, data)


def selftest():
    passed = failed = 0

    def arm(name, fn):
        nonlocal passed, failed
        try:
            fn()
        except Exception as e:
            failed += 1
            print(f"  FAIL  {name}: {e}")
        else:
            passed += 1
            print(f"  ok    {name}")

    with tempfile.TemporaryDirectory() as d:
        # A tiny pck: two music tracks (sidecar + dest) and one other file.
        cave_import = b'[remap]\npath="res://.godot/imported/cave.ogg-aaa.oggvorbisstr"\n'
        cave_dest = b"FAKEVORBIS-CAVE" + os.urandom(1024)
        sfx_dest = b"FAKEVORBIS-SFX" + os.urandom(512)
        other = b"not-audio" + os.urandom(256)
        items = [
            _synthetic_entry("assets/audio/music/cave.ogg.import", cave_import),
            _synthetic_entry(".godot/imported/cave.ogg-aaa.oggvorbisstr", cave_dest),
            _synthetic_entry(".godot/imported/slash.ogg-bbb.oggvorbisstr", sfx_dest),
            _synthetic_entry("src/Game.gdc", other),
        ]
        header = {"fmt": 2, "ver": (4, 4, 1), "flags": 0, "file_base": 0, "reserved": b"\x00" * 64}
        src = os.path.join(d, "index.pck")
        write_pck(src, header, items)
        h, ents = read_pck(src)
        assert len(ents) == 4
        names = music_names(h, ents)
        assert names == {
            "assets/audio/music/cave.ogg.import",
            ".godot/imported/cave.ogg-aaa.oggvorbisstr",
        }, names

        def _split_ok():
            packs = split(src, limit=PCK_LIMIT, split_at=PCK_LIMIT, patch_shell=False)
            assert len(packs) == 1, packs
            _, music_ents = read_pck(packs[0])
            _, rest_ents = read_pck(src)
            mnames = {e["name"] for e in music_ents}
            rnames = {e["name"] for e in rest_ents}
            assert mnames == names, mnames
            assert rnames == {".godot/imported/slash.ogg-bbb.oggvorbisstr", "src/Game.gdc"}, rnames
            # sfx stayed in index.pck — the shared-basename trap
            assert any(e["name"].endswith("slash.ogg-bbb.oggvorbisstr") for e in rest_ents)

        arm("split moves only music, leaves sfx in index.pck", _split_ok)

        def _solo_travels():
            # The pair shares its basename; only the sidecar's path tells the two dests apart.
            solo_import = b'[remap]\npath="res://.godot/imported/cave.ogg-ccc.oggvorbisstr"\n'
            solo_dest = b"FAKEVORBIS-SOLO" + os.urandom(1024)
            sd = os.path.join(d, "solo")
            os.mkdir(sd)
            pck = os.path.join(sd, "index.pck")
            write_pck(pck, header, items + [
                _synthetic_entry("assets/audio/music_solo/cave.ogg.import", solo_import),
                _synthetic_entry(".godot/imported/cave.ogg-ccc.oggvorbisstr", solo_dest),
                _synthetic_entry("assets/audio/music_solo_notes.txt", b"not a song"),
            ])
            packs = split(pck, limit=PCK_LIMIT, split_at=PCK_LIMIT)
            mh, me = read_pck(packs[0])
            assert {e["name"] for e in me} == names | {
                "assets/audio/music_solo/cave.ogg.import",
                ".godot/imported/cave.ogg-ccc.oggvorbisstr"}, me
            by = {e["name"]: payload_of(mh, e) for e in me}
            assert by[".godot/imported/cave.ogg-ccc.oggvorbisstr"] == solo_dest
            assert by[".godot/imported/cave.ogg-aaa.oggvorbisstr"] == cave_dest

        arm("a lifted solo travels in the music pack beside its song", _solo_travels)

        def _solo_alone():
            sd = os.path.join(d, "alone")
            os.mkdir(sd)
            pck = os.path.join(sd, "index.pck")
            write_pck(pck, header, [
                _synthetic_entry("assets/audio/music_solo/cave.ogg.import",
                                 b'path="res://.godot/imported/cave.ogg-ccc.oggvorbisstr"\n'),
                _synthetic_entry(".godot/imported/cave.ogg-ccc.oggvorbisstr", b"solo"),
            ])
            try:
                split(pck, limit=PCK_LIMIT, split_at=PCK_LIMIT)
            except Error as e:
                if "no assets/audio/music entries" in str(e):
                    return
                raise
            raise AssertionError("solos without a single song passed as the game's music")

        arm("solos alone do not count as the game's music", _solo_alone)

        # pack_bins: a tiny limit forces two packs
        def _bins():
            # recreate
            src2 = os.path.join(d, "two.pck")
            write_pck(src2, header, items)
            h2, e2 = read_pck(src2)
            names2 = music_names(h2, e2)
            music_items = [(_synthetic_entry(n, payload_of(h2, next(x for x in e2 if x["name"]==n)))[0],
                            payload_of(h2, next(x for x in e2 if x["name"]==n))) for n in sorted(names2)]
            # actually easier:
            music_items = []
            for e in e2:
                if e["name"] in names2:
                    music_items.append((e, payload_of(h2, e)))
            # each music file ~1KB, force split_at just above one file
            bins = pack_bins(sorted(music_items, key=lambda it: it[0]["name"]), 900)
            # 900 B is less than sidecar+dest together (~1.1KB dest + import), so 2 bins
            assert len(bins) == 2, len(bins)

        arm("pack_bins splits when the target is tight", _bins)

        def _filesizes():
            # Godot's progress bar reads fileSizes[index.pck]. After a split the
            # main pack shrinks; the patch must write the new size, not leave the
            # pre-split byte count sitting next to the added music packs.
            html = (
                "const GODOT_EXTRA_PACKS = [];\n"
                "const GODOT_CONFIG = {\"fileSizes\":{\"index.pck\":999999,\"index.wasm\":1}};\n"
            )
            html_path = os.path.join(d, "index.html")
            open(html_path, "w", encoding="utf-8").write(html)
            music = os.path.join(d, "index.music.1.pck")
            if not os.path.isfile(music):
                open(music, "wb").write(b"x" * 50)
            # index.pck already exists from the split test (post-split size)
            idx_sz = os.path.getsize(os.path.join(d, "index.pck"))
            mus_sz = os.path.getsize(music)
            patch_web_shell(d, [music])
            out = open(html_path, encoding="utf-8").read()
            import json, re
            m = re.search(r'"fileSizes":(\{[^}]*\})', out)
            fs = json.loads(m.group(1))
            assert fs["index.pck"] == idx_sz, fs
            assert fs["index.music.1.pck"] == mus_sz, fs
            assert fs["index.wasm"] == 1, fs
            assert "index.music.1.pck" in out

        arm("patch_web_shell updates index.pck fileSizes to the post-split size", _filesizes)

        def _budget():
            # files well under caps
            extracted_budget(d, file_limit=PCK_LIMIT, total_limit=TOTAL_LIMIT)

        arm("extracted_budget accepts a small folder", _budget)

        def _budget_blocks():
            big = os.path.join(d, "huge.bin")
            # don't actually write 199MB; monkey the size check by a tiny limit
            try:
                extracted_budget(d, file_limit=1, total_limit=TOTAL_LIMIT)
            except Error as e:
                if "per-file cap" in str(e):
                    return
                raise
            raise AssertionError("expected per-file cap error")

        arm("extracted_budget blocks a file at/over the cap", _budget_blocks)

        def _release_patch():
            js = os.path.join(d, "index.js")
            open(js, "w").write('a;' + RELEASE_ANCHOR + 'b;')
            assert patch_release_packs(d) is True
            out = open(js).read()
            assert out.count(RELEASE_FN) == 1, out
            assert out.index(RELEASE_ANCHOR) < out.index(RELEASE_FN)
            patch_release_packs(d)
            assert open(js).read().count(RELEASE_FN) == 1, "not idempotent"

        arm("patch_release_packs installs Module.releasePacks once", _release_patch)

        def _release_refuses():
            js = os.path.join(d, "index.js")
            open(js, "w").write('runtime without the anchor;')
            try:
                patch_release_packs(d)
            except Error as e:
                if "copyToFS" in str(e):
                    return
                raise
            raise AssertionError("a runtime without the anchor was accepted")

        arm("patch_release_packs refuses a runtime it cannot patch", _release_refuses)

        def _shell_calls_release():
            shell = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "web", "shell.html")
            src = open(shell, encoding="utf-8").read()
            i = src.find("addEventListener('pagehide'")
            assert i >= 0, "web/shell.html has no pagehide handler"
            assert "releasePacks(" in src[i:i + 1200], "the pagehide handler does not call releasePacks"
            assert "GODOT_EXTRA_PACKS" in src[i:i + 1200], "the pagehide handler skips the music packs"

        arm("web/shell.html releases the packs on pagehide", _shell_calls_release)

        def _release_frees():
            node_bin = shutil.which("node")
            if node_bin is None:
                return
            js = ("const FS={files:{'/index.pck':{contents:new Uint8Array(10),usedBytes:10},"
                  "'/m.pck':{contents:new Uint8Array(4),usedBytes:4}},lookupPath(p){"
                  "const nd=this.files[p];if(!nd)throw new Error('ENOENT');return {node:nd};}};"
                  "const Module={};" + RELEASE_FN +
                  "const n=Module.releasePacks(['index.pck','/index.pck','/m.pck','/nope']);"
                  "if(n!==14||FS.files['/index.pck'].contents!==null)process.exit(1);")
            r = subprocess.run([node_bin, "-e", js], capture_output=True, text=True, timeout=30)
            assert r.returncode == 0, f"releasePacks did not free 14 B: {r.stderr[:300]}"

        arm("Module.releasePacks frees what it finds and skips what it cannot", _release_frees)

        worker_head = (
            "const CACHED_FILES = [\"index.html\",\"index.js\"];\n"
            "const CACHEABLE_FILES = [\"index.wasm\",\"index.pck\"];\n"
            "const FULL_CACHE = CACHED_FILES.concat(CACHEABLE_FILES);\n")

        def _worker_gate():
            sw = patch_worker_low_memory(worker_head)
            assert sw.count(LOW_MEMORY_MARK) == 2, sw
            assert patch_worker_low_memory(sw) == sw, "not idempotent"
            assert sw.index("COWIR_LOW_MEMORY") < sw.index("const FULL_CACHE"), \
                "the gate runs after FULL_CACHE is built, so it changes nothing"
            node_bin = shutil.which("node")
            if node_bin is None:
                return
            for query, want in (("?lowmem=1", "index.html,index.js"),
                                ("", "index.html,index.js,index.wasm,index.pck")):
                js = ("const self={location:{href:'https://x.test/index.service.worker.js" + query + "'}};"
                      + sw + "process.stdout.write(FULL_CACHE.join(','));")
                r = subprocess.run([node_bin, "-e", js], capture_output=True, text=True, timeout=30)
                assert r.returncode == 0, r.stderr[:300]
                assert r.stdout == want, f"query {query!r}: FULL_CACHE={r.stdout!r}, want {want!r}"

        arm("the worker drops the big files only when registered with ?lowmem=1", _worker_gate)

        def _worker_gate_refuses():
            try:
                patch_worker_low_memory("const CACHED_FILES = [];\n")
            except Error as e:
                if "CACHEABLE_FILES" in str(e):
                    return
                raise
            raise AssertionError("a worker without CACHEABLE_FILES was accepted")

        arm("the low-memory gate refuses a worker it cannot patch", _worker_gate_refuses)

        def _shell_low_memory_rule():
            shell = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "web", "shell.html")
            src = open(shell, encoding="utf-8").read()
            i = src.find("function cowirLowMemoryDevice()")
            j = src.find("const engine = new Engine(GODOT_CONFIG);")
            assert 0 <= i < j, "web/shell.html does not decide low memory before the Engine is built"
            node_bin = shutil.which("node")
            if node_bin is None:
                return
            block = src[i:j]
            tesla = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
                     "Chrome/140.0.7339.207 Safari/537.36 Tesla/2026.26.100.1")
            desk = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/140.0 Safari/537.36"
            cases = ((tesla, "undefined", "", False), (tesla, "2", "", False), (desk, "2", "", False),
                     (desk, "8", "", False), (tesla, "undefined", "?lowmem=1", True), (desk, "8", "?x=1&lowmem=1", True),
                     (desk, "8", "?lowmem=0", False))
            for ua, dm, search, want in cases:
                js = ("const navigator={userAgent:" + json.dumps(ua) + ",deviceMemory:" + dm + "};"
                      "const location={search:" + json.dumps(search) + "};"
                      "const GODOT_CONFIG={serviceWorker:'index.service.worker.js'};" + block +
                      "process.stdout.write(GODOT_CONFIG.serviceWorker);")
                r = subprocess.run([node_bin, "-e", js], capture_output=True, text=True, timeout=30)
                assert r.returncode == 0, r.stderr[:300]
                got = r.stdout.endswith("?lowmem=1")
                assert got == want, f"ua={ua[-24:]!r} deviceMemory={dm} search={search!r}: lowmem={got}, want {want}"

        arm("web/shell.html asks for the low-memory worker only on a ?lowmem=1 page URL", _shell_low_memory_rule)

    print(f"[pck-split] selftest {passed} passed, {failed} failed")
    return 0 if failed == 0 else 4


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pck", nargs="?")
    ap.add_argument("--limit", type=int, default=PCK_LIMIT)
    ap.add_argument("--split-at", type=int, default=None,
                    help="soft per-pack target (default: min(limit, chromium cache line))")
    ap.add_argument("--patch-shell", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--budget-dir", help="only run the extracted-size gate on a folder")
    args = ap.parse_args()
    try:
        if args.selftest:
            sys.exit(selftest())
        if args.budget_dir:
            extracted_budget(args.budget_dir, file_limit=args.limit)
            return
        if not args.pck:
            _die("usage: pck_split_web_music.py <index.pck> [--patch-shell] | --selftest")
        split(args.pck, limit=args.limit, split_at=args.split_at, patch_shell=args.patch_shell)
    except Error as e:
        _die(str(e), 4)


if __name__ == "__main__":
    main()
