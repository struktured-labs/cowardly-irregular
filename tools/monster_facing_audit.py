#!/usr/bin/env python3
"""ONE owner for which way each enemy sheet is DRAWN, and the only door to change it.

WHY THIS EXISTS (struktured 2026-12-01: "specter facing wrong way in battle and ive seen other monsters too. WHY DOES
THIS KEEP HAPPENING"). The battle flips a sheet so the monster faces the party (screen right). That flip used to come from
a hand-reviewed list in one test plus a frame-size guess; every new or redrawn sheet arrived outside the list, and the
image model draws "the same direction as the reference" however it likes. So the same bug came back after each batch:
  2026-07-25 cave_rat_king, 07-26 chancellor_mordaine, 08-08 75 generated sheets, 09-06 dragons, 10-12 eleven monsters,
  11-19 brass_golem / pipe_phantom, 12-01 sixteen more and the attack frames of four.

THE CONVENTION. The party stands on the RIGHT, so a monster must FACE RIGHT on screen. Each monster sheet in
data/sprite_manifest.json -> monster_sheets declares what its pixels show:
    "drawn_facing": "left"   the idle/attack frames face left; the engine flips the sheet (flip_h) to face the party
    "drawn_facing": "right"  already faces the party; no flip
    "drawn_facing": "front"  no side (a drum, a clock, a hooded front view); no flip
    "facing_reviewed": <sha256 of the PNG>  the bytes a human or lane LOOKED at when it declared that.
New art should be drawn / generated facing RIGHT. HybridSpriteLoader.monster_faces_party reads drawn_facing; the GUT test
test_every_monster_sheet_declares_the_way_it_faces fails on a missing declaration, a disagreeing flip_h, or a PNG whose bytes
changed since its facing was reviewed -- which is exactly what a regen or redraw does.

WORKFLOW when that test goes red for a sheet you drew:
  1. python3 tools/monster_facing_audit.py contact <id>      (renders EVERY animation frame -- idle, attack, hit, dead -- AS BATTLE FLIPS IT)
  2. LOOK at it. Every frame must face right, the death frames too. If a frame faces the wrong way:
        python3 tools/monster_facing_audit.py mirror <id> <frame> [<frame> ...]    (bakes a per-frame mirror, once)
     Say <animation>:<frame> (hit:0) when the monster has a second file; artist (T2/T3) files are refused.
  3. python3 tools/monster_facing_audit.py declare <id> left|right|front idle=rr attack=rr hit=rr dead=rr
     (writes drawn_facing, frame_facing and the review pin.) ONE LETTER PER FRAME, as it looks ON SCREEN in the contact render:
     r right, toward the party; f front, no side; l left, away. EVERY animation must be named. One word for a whole sheet let
     seven World 1 monsters strike away from the party with a green test (2026-12-24: the Rat King's blow among them).
     An l is refused in idle, attack and every special. In hit and dead a body may turn or fall away: dead=ll:"fell on his back".
  4. git add the PNG, python3 tools/update_artist_ledger.py (the sprite ledger pins the bytes too).
Never `pin` blind: the pin is the claim that somebody looked.

  python3 tools/monster_facing_audit.py table            every sheet: declared facing, the flip battle applies, pin state
  python3 tools/monster_facing_audit.py check            exit 1 on anything the GUT test would refuse
  python3 tools/monster_facing_audit.py selftest         the contact render draws every frame battle can play
"""
import hashlib, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "sprite_manifest.json"
FACINGS = ("left", "right", "front")
MAY_TURN_AWAY = ("hit", "dead")
SMALL_FRAME_THRESHOLD = 128   # the engine's fallback only; a declaration always wins


def load():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def save(m):
    MANIFEST.write_text(json.dumps(m, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def png_sha(entry) -> str:
    return file_sha(entry["path"])


def file_sha(res_path: str) -> str:
    return hashlib.sha256((ROOT / res_path.replace("res://", "")).read_bytes()).hexdigest()


def anim_path(entry, anim) -> str:
    """Exactly HybridSpriteLoader.animation_sheet_path: an animation's own "path" wins over the row's."""
    own = str(entry.get("animations", {}).get(anim, {}).get("path", ""))
    return own or entry.get("path", "")


def own_sheet_anims(entry) -> list:
    """Animations cut from a file other than the row's (goblin hit/dead live in goblin_reactions.png)."""
    return sorted(a for a in entry.get("animations", {}) if anim_path(entry, a) != entry.get("path", ""))


def flip_for(entry) -> bool:
    """Exactly HybridSpriteLoader.monster_faces_party."""
    f = entry.get("drawn_facing")
    if f is not None:
        return f == "left"
    if "flip_h" in entry:
        return bool(entry["flip_h"])
    return int(entry.get("frame_height", 256)) <= SMALL_FRAME_THRESHOLD


def frame_count(rng) -> int:
    return int(rng.get("end", rng.get("start", 0))) - int(rng.get("start", 0)) + 1


def letter_problems(sid, e) -> list:
    """Every frame battle can play says which way it looks on screen; only hit and dead may look away, and must say why."""
    out, said, why = [], e.get("frame_facing", {}), e.get("faces_away_because", {})
    for a, rng in e.get("animations", {}).items():
        w = str(said.get(a, ""))
        if len(w) != frame_count(rng) or set(w) - set("rfl"):
            out.append(f"{sid}/{a}: frame_facing says {w!r}, but it plays {frame_count(rng)} frame(s): one letter each, r f or l")
        elif "l" in w and a not in MAY_TURN_AWAY:
            out.append(f"{sid}/{a}: frame {w.index('l') + 1} of {len(w)} looks AWAY from the party; mirror it")
        elif "l" in w and not str(why.get(a, "")).strip():
            out.append(f"{sid}/{a}: looks away and faces_away_because gives no reason")
    out += [f"{sid}: frame_facing names {a!r}, which it does not play" for a in said if a not in e.get("animations", {})]
    return out


def read_letters(sid, e, words) -> None:
    said, why = {}, {}
    for w in words:
        a, eq, v = w.partition("=")
        if not eq:
            sys.exit(f"{sid}: {w!r} is not <animation>=<letters>")
        said[a], _, reason = v.partition(":")
        if reason:
            why[a] = reason
    trial = {**e, "frame_facing": said, "faces_away_because": why}
    bad = letter_problems(sid, trial)
    if bad:
        sys.exit("\n".join(bad))
    e["frame_facing"] = {a: said[a] for a in e["animations"]}
    e.pop("faces_away_because", None)
    if why:
        e["faces_away_because"] = why


def problems(m) -> list:
    out = []
    sheets = m["monster_sheets"]
    for k, e in sorted(sheets.items()):
        f = e.get("drawn_facing")
        if f not in FACINGS:
            out.append(f"{k}: no drawn_facing (one of {FACINGS})")
            continue
        if "flip_h" in e and bool(e["flip_h"]) != (f == "left"):
            out.append(f"{k}: flip_h={e['flip_h']} disagrees with drawn_facing={f}")
        if e.get("facing_reviewed") != png_sha(e):
            out.append(f"{k}: its PNG changed since facing was reviewed (or was never reviewed)")
        for a in own_sheet_anims(e):
            if e["animations"][a].get("facing_reviewed") != file_sha(anim_path(e, a)):
                out.append(f"{k}/{a}: its own PNG changed since facing was reviewed (or was never reviewed)")
        out += letter_problems(k, e)
    return out


def table(m):
    print(f"{'id':36} {'drawn':6} {'flip':5} {'frame_h':7} reviewed")
    for k, e in sorted(m["monster_sheets"].items()):
        stale = [a for a in own_sheet_anims(e) if e["animations"][a].get("facing_reviewed") != file_sha(anim_path(e, a))]
        rv = "yes" if e.get("facing_reviewed") == png_sha(e) and not stale else "NO"
        print(f"{k:36} {str(e.get('drawn_facing')):6} {str(flip_for(e)):5} {e.get('frame_height'):<7} {rv}")


def frames_of(e, res_path=None):
    from PIL import Image
    im = Image.open(ROOT / (res_path or e["path"]).replace("res://", "")).convert("RGBA")
    fw, fh = e["frame_width"], e["frame_height"]
    cols = max(1, im.width // fw)
    return im, fw, fh, cols


def mirror_target(sid, e, spec) -> tuple:
    """"hit:0" or "3" -> (sheet res path, frame). Exits rather than guess which file a frame number means.

    goblin's hit frame 0 is in goblin_reactions.png and its idle frame 0 is in Leo's goblin.png, so a bare "0" is two
    different pictures. Before 2026-12-22 it always meant the row's sheet: it would have rewritten the artist's file."""
    anim, _, num = spec.rpartition(":")
    if not num.isdigit() or (":" in spec and anim not in e.get("animations", {})):
        sys.exit(f"{sid}: {spec!r} is not <frame> or <animation>:<frame>; animations: {', '.join(e.get('animations', {}))}")
    i = int(num)
    cells = [(p, l.split("+")) for p, f, l in contact_cells(e) if f == i and (not anim or anim in l.split("+"))]
    cells = [c for c in cells if not anim or c[0] == anim_path(e, anim)]
    if not cells:
        sys.exit(f"{sid}: no animation plays frame {spec}")
    if len(cells) > 1:
        sys.exit(f"{sid}: frame {i} is in more than one file; say which: "
                 + ", ".join(f"{l[0]}:{i} ({Path(p).name})" for p, l in cells))
    return cells[0][0], i


def mirror(m, sid, specs):
    from PIL import ImageOps
    e = m["monster_sheets"][sid]
    if not specs:
        sys.exit(f"{sid}: name at least one frame to mirror")
    want = {}
    for spec in specs:
        path, i = mirror_target(sid, e, spec)
        want.setdefault(path, set()).add(i)
    # Every refusal comes before the first write, so a refused call changes nothing.
    holders = {}   # the manifest dicts that carry a file's review pin and its list of mirrored frames
    for path, idx in want.items():
        on_row = path == e["path"]
        holders[path] = [e] if on_row else [e["animations"][a] for a in own_sheet_anims(e) if anim_path(e, a) == path]
        tiers = {h.get("tier", e.get("tier")) for h in holders[path]}
        if tiers & {"T2", "T3"}:
            sys.exit(f"{sid}: {Path(path).name} is artist art ({'/'.join(sorted(map(str, tiers)))}); it is never edited here. "
                     "Ask the artist, or change drawn_facing if the whole sheet faces the other way")
        done = {i for h in holders[path] for i in h.get("facing_baked_frames", [])}
        if done & idx:
            sys.exit(f"{sid}: frames {sorted(done & idx)} of {Path(path).name} are already mirrored; "
                     "mirroring twice puts them back")
    for path, idx in want.items():
        im, fw, fh, cols = frames_of(e, path)
        for i in idx:
            c, r = i % cols, i // cols
            box = (c * fw, r * fh, (c + 1) * fw, (r + 1) * fh)
            im.paste(ImageOps.mirror(im.crop(box)), box)
        im.save(ROOT / path.replace("res://", ""))
        for h in holders[path]:
            h["facing_baked_frames"] = sorted(set(h.get("facing_baked_frames", [])) | idx)
            h.pop("facing_reviewed", None)
        e.pop("frame_facing", None)   # the letters describe the picture as it was
        print(f"{sid}: mirrored frames {sorted(idx)} of {Path(path).name}; now declare it again")
    save(m)


def contact_cells(e) -> list:
    """[(sheet res path, frame, "idle+hit"), ...]: every frame any animation names, cut from THAT animation's sheet.

    Row-sheet frames come first, then each own-sheet file's. Before this, an animation with its own "path" was cut from
    the row's PNG, so `contact goblin` showed Leo's idle where the AI hit and dead frames are (2026-12-20)."""
    named = {}
    for anim, rng in e.get("animations", {}).items():
        lo = int(rng.get("start", 0))
        hi = int(rng.get("end", lo))
        for i in range(lo, hi + 1):
            named.setdefault((anim_path(e, anim), i), []).append(anim)
    order = lambda key: (key[0] != e.get("path", ""), key[0], key[1])
    return [(p, i, "+".join(named[(p, i)])) for p, i in sorted(named, key=order)]


def contact_frames(e) -> list:
    """[(frame, "idle+hit"), ...] for EVERY frame any animation names, in frame order.

    It used to render idle start/end + attack start/end only. Death and hit frames were never on the sheet, so a pass
    that looked at every contact render still left Glacius, Umbraxis and Voltharion dying facing AWAY from the party
    (main's 12-01 facing pass; fixed on #456). Whatever battle can play is what a reviewer has to see."""
    return [(i, label) for p, i, label in contact_cells(e) if p == e.get("path", "")]


def contact(m, ids):
    from PIL import Image, ImageDraw, ImageOps
    out = ROOT / "tmp" / "facing_contact.png"
    out.parent.mkdir(exist_ok=True)
    size, head, label = 128, 14, 12
    rows = [(sid, contact_cells(m["monster_sheets"][sid])) for sid in ids]
    width = max(4, max((len(fr) for _, fr in rows), default=4))
    row_h = head + size + label
    c = Image.new("RGBA", (size * width, row_h * len(rows)), (70, 70, 80, 255))
    d = ImageDraw.Draw(c)
    for row, (sid, picks) in enumerate(rows):
        e = m["monster_sheets"][sid]
        sheets = {p: frames_of(e, p) for p in {p for p, _, _ in picks}}
        y = row * row_h
        for k, (p, i, anims) in enumerate(picks):
            im, fw, fh, cols = sheets[p]
            tag = f"{i} {anims}"
            if p != e["path"]:
                tag = f"{anims.split('+')[0]}:{i} own file"   # what `mirror` takes
            f = im.crop(((i % cols) * fw, (i // cols) * fh, (i % cols + 1) * fw, (i // cols + 1) * fh))
            if flip_for(e):
                f = ImageOps.mirror(f)
            c.alpha_composite(f.resize((size, size), Image.NEAREST), (k * size, y + head))
            d.text((k * size + 2, y + head + size), tag[:20], fill=(200, 220, 255, 255))
        d.text((2, y), f"{sid} as battle flips it (drawn_facing={e.get('drawn_facing')}): EVERY frame must face RIGHT, dead too",
               fill=(255, 255, 0, 255))
    c.save(out)
    print(out)


def selftest():
    fails = []
    def check(name, ok):
        print(("  ok   " if ok else "  FAIL ") + name)
        if not ok:
            fails.append(name)
    shipped = {"animations": {"idle": {"start": 0, "end": 1}, "attack": {"start": 2, "end": 3},
                              "hit": {"start": 4, "end": 5}, "dead": {"start": 6, "end": 7}}}
    got = [i for i, _ in contact_frames(shipped)]
    check("the dragon layout renders all 8 frames, dead 6-7 included", got == list(range(8)))
    shared = {"animations": {"idle": {"start": 0, "end": 3}, "attack": {"start": 4, "end": 10},
                             "hit": {"start": 8, "end": 10}, "dead": {"start": 10, "end": 10}}}
    lab = dict(contact_frames(shared))
    check("a frame shared by attack, hit and dead is drawn once and says so", lab.get(10) == "attack+hit+dead")
    check("a one-frame animation (no end) is still drawn", [i for i, _ in contact_frames({"animations": {"dead": {"start": 5}}})] == [5])
    own = {"path": "res://row.png", "animations": {"idle": {"start": 0, "end": 1},
           "hit": {"start": 0, "end": 0, "path": "res://own.png"}, "dead": {"start": 1, "path": "res://own.png"}}}
    cells = contact_cells(own)
    check("an animation with its own path is cut from that file, not from the row's",
          [(p, i) for p, i, _ in cells] == [("res://row.png", 0), ("res://row.png", 1), ("res://own.png", 0), ("res://own.png", 1)])
    check("a row frame and an own-file frame with the same index are two cells, not one shared label",
          dict(((p, i), l) for p, i, l in cells)[("res://row.png", 0)] == "idle")
    check("contact_frames stays the row sheet's frames only", [i for i, _ in contact_frames(own)] == [0, 1])
    m = load()
    users = [(sid, a) for sid, e in m["monster_sheets"].items() for a in own_sheet_anims(e)]
    check(f"CONTROL: the real manifest has {len(users)} animation(s) on their own sheet, so the own-file path is exercised",
          len(users) > 0)
    check("on the real manifest every own-sheet animation renders from its own file",
          all(anim_path(m["monster_sheets"][sid], a) in {p for p, _, l in contact_cells(m["monster_sheets"][sid]) if a in l.split("+")}
              for sid, a in users))
    old_pick_misses = [sid for sid, e in m["monster_sheets"].items()
                       if {i for i, a in contact_frames(e) if "dead" in a.split("+")} -
                       {int(e["animations"].get(k, {}).get(x, -1)) for k in ("idle", "attack") for x in ("start", "end")}]
    check(f"CONTROL: on the real manifest the old 4-frame pick hid a death frame on {len(old_pick_misses)} of "
          f"{len(m['monster_sheets'])} sheets (so this render matters)", len(old_pick_misses) > 0)
    two = {"animations": {"idle": {"start": 0, "end": 1}, "attack": {"start": 2, "end": 3}, "dead": {"start": 4}}}
    say = lambda why=None, **w: letter_problems("m", {**two, "frame_facing": w, "faces_away_because": why or {}})
    check("letters for every frame pass", not say(idle="rr", attack="rf", dead="r"))
    check("ONE attack frame that looks away is refused by name", any("m/attack: frame 2 of 2 looks AWAY" in x for x in say(idle="rr", attack="rl", dead="r")))
    check("a missing animation, a missing letter and an unknown one are refused",
          len(say(idle="r", attack="xx")) == 3)
    check("a death may look away, but only with a reason",
          bool(say(idle="rr", attack="rr", dead="l")) and not say({"dead": "fell on his back"}, idle="rr", attack="rr", dead="l"))
    selftest_mirror(check)
    sys.exit(1 if fails else 0)


def selftest_mirror(check):
    """Runs the real mirror() on a scratch project, never on the repo's own art."""
    global ROOT, MANIFEST
    import copy, tempfile
    from PIL import Image
    real = (ROOT, MANIFEST)
    (ROOT / "tmp").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT / "tmp") as d:
        try:
            ROOT = Path(d)
            MANIFEST = ROOT / "data" / "sprite_manifest.json"
            MANIFEST.parent.mkdir()

            def fresh(row_tier="T1"):
                for name in ("row", "own"):
                    im = Image.new("RGBA", (8, 4))
                    im.putpixel((0, 0), (255, 0, 0, 255))   # frame 0, left edge
                    im.putpixel((4, 0), (0, 255, 0, 255))   # frame 1, left edge
                    im.save(ROOT / f"{name}.png")
                own = lambda i: {"start": i, "end": i, "path": "res://own.png", "tier": "T1", "facing_reviewed": "x"}
                e = {"path": "res://row.png", "frame_width": 4, "frame_height": 4, "tier": row_tier, "facing_reviewed": "x",
                     "frame_facing": {"idle": "r", "attack": "r", "hit": "r", "dead": "r"},
                     "animations": {"idle": {"start": 0, "end": 0}, "attack": {"start": 1, "end": 1}, "hit": own(0), "dead": own(1)}}
                return {"monster_sheets": {"m": e}}

            def run(m, *specs):
                before = {n: file_sha(f"res://{n}.png") for n in ("row", "own")}
                try:
                    mirror(m, "m", list(specs))
                    said = ""
                except SystemExit as ex:
                    said = str(ex.code)
                return said, {n for n in before if file_sha(f"res://{n}.png") != before[n]}

            m = fresh()
            said, moved = run(m, "0")
            check("mirror refuses a bare frame number that two files share, and touches neither", bool(said) and not moved)
            check("  and its refusal names both ways to say it", "idle:0" in said and "hit:0" in said)

            m = fresh("T2")
            said, moved = run(m, "hit:0")
            check("mirror hit:0 flips the animation's own file and leaves an artist's row sheet alone", not said and moved == {"own"})
            im = Image.open(ROOT / "own.png")
            check("  only that frame moved", im.getpixel((3, 0))[0] == 255 and im.getpixel((4, 0))[1] == 255)
            a = m["monster_sheets"]["m"]["animations"]
            check("  every animation on that file loses its review pin; the row keeps its own",
                  "facing_reviewed" not in a["hit"] and "facing_reviewed" not in a["dead"]
                  and m["monster_sheets"]["m"].get("facing_reviewed") == "x")
            said, moved = run(m, "hit:0")
            check("  and the letters are gone: they described the old picture", "frame_facing" not in m["monster_sheets"]["m"])
            check("  mirroring it a second time is refused", "already mirrored" in said and not moved)

            said, moved = run(fresh("T2"), "idle:0")
            check("mirror refuses an artist (T2) sheet", "artist" in said and not moved)
            said, moved = run(fresh("T3"), "hit:0", "idle:0")
            check("a refusal on one frame leaves the others unmirrored too", bool(said) and not moved)
            said, moved = run(fresh(), "hit:1")
            check("a frame the animation does not play is refused", bool(said) and not moved)

            m = fresh()
            said, moved = run(m, "idle:0", "attack:1")
            check("row frames still mirror by name, and are recorded on the row",
                  not said and moved == {"row"} and m["monster_sheets"]["m"].get("facing_baked_frames") == [0, 1])
            m = fresh()
            for k in ("hit", "dead"):
                del m["monster_sheets"]["m"]["animations"][k]
            said, moved = run(m, "0")
            check("a bare number still works on a monster with one sheet", not said and moved == {"row"})
        finally:
            ROOT, MANIFEST = real


def main(argv):
    m = load()
    cmd = argv[1] if len(argv) > 1 else "table"
    if cmd == "table":
        table(m)
    elif cmd == "check":
        p = problems(m)
        print("\n".join(p) if p else "ok")
        sys.exit(1 if p else 0)
    elif cmd == "declare":
        sid, f = argv[2], argv[3]
        if f not in FACINGS:
            sys.exit(f"facing must be one of {FACINGS}")
        e = m["monster_sheets"][sid]
        read_letters(sid, e, argv[4:])
        e["drawn_facing"] = f
        e["facing_reviewed"] = png_sha(e)
        for a in own_sheet_anims(e):
            e["animations"][a]["facing_reviewed"] = file_sha(anim_path(e, a))
            print(f"{sid}/{a}: own sheet pinned to {e['animations'][a]['facing_reviewed'][:12]}")
        save(m)
        print(f"{sid}: drawn_facing={f}, pinned to {e['facing_reviewed'][:12]}")
    elif cmd == "mirror":
        mirror(m, argv[2], argv[3:])
    elif cmd == "contact":
        contact(m, argv[2:])
    elif cmd in ("selftest", "--selftest"):
        selftest()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
