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
  1. python3 tools/monster_facing_audit.py contact <id>      (renders the sheet's idle + attack frames AS BATTLE FLIPS THEM)
  2. LOOK at it. Idle AND the attack lunge must face right. If a frame faces the wrong way:
        python3 tools/monster_facing_audit.py mirror <id> <frame> [<frame> ...]    (bakes a per-frame mirror, once)
  3. python3 tools/monster_facing_audit.py declare <id> left|right|front     (writes drawn_facing + the review pin)
  4. git add the PNG, python3 tools/update_artist_ledger.py (the sprite ledger pins the bytes too).
Never `pin` blind: the pin is the claim that somebody looked.

  python3 tools/monster_facing_audit.py table            every sheet: declared facing, the flip battle applies, pin state
  python3 tools/monster_facing_audit.py check            exit 1 on anything the GUT test would refuse
"""
import hashlib, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "sprite_manifest.json"
FACINGS = ("left", "right", "front")
SMALL_FRAME_THRESHOLD = 128   # the engine's fallback only; a declaration always wins


def load():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def save(m):
    MANIFEST.write_text(json.dumps(m, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def png_sha(entry) -> str:
    return hashlib.sha256((ROOT / entry["path"].replace("res://", "")).read_bytes()).hexdigest()


def flip_for(entry) -> bool:
    """Exactly HybridSpriteLoader.monster_faces_party."""
    f = entry.get("drawn_facing")
    if f is not None:
        return f == "left"
    if "flip_h" in entry:
        return bool(entry["flip_h"])
    return int(entry.get("frame_height", 256)) <= SMALL_FRAME_THRESHOLD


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
    return out


def table(m):
    print(f"{'id':36} {'drawn':6} {'flip':5} {'frame_h':7} reviewed")
    for k, e in sorted(m["monster_sheets"].items()):
        rv = "yes" if e.get("facing_reviewed") == png_sha(e) else "NO"
        print(f"{k:36} {str(e.get('drawn_facing')):6} {str(flip_for(e)):5} {e.get('frame_height'):<7} {rv}")


def frames_of(e):
    from PIL import Image
    im = Image.open(ROOT / e["path"].replace("res://", "")).convert("RGBA")
    fw, fh = e["frame_width"], e["frame_height"]
    cols = max(1, im.width // fw)
    return im, fw, fh, cols


def mirror(m, sid, idx):
    from PIL import Image, ImageOps
    e = m["monster_sheets"][sid]
    done = set(e.get("facing_baked_frames", []))
    if done & set(idx):
        sys.exit(f"{sid}: frames {sorted(done & set(idx))} are already mirrored; mirroring twice puts them back")
    im, fw, fh, cols = frames_of(e)
    for i in idx:
        c, r = i % cols, i // cols
        box = (c * fw, r * fh, (c + 1) * fw, (r + 1) * fh)
        im.paste(ImageOps.mirror(im.crop(box)), box)
    im.save(ROOT / e["path"].replace("res://", ""))
    e["facing_baked_frames"] = sorted(done | set(idx))
    e.pop("facing_reviewed", None)
    save(m)
    print(f"{sid}: mirrored frames {idx}; now declare it again")


def contact(m, ids):
    from PIL import Image, ImageDraw, ImageOps
    out = ROOT / "tmp" / "facing_contact.png"
    out.parent.mkdir(exist_ok=True)
    size = 160
    c = Image.new("RGBA", (size * 4, (size + 14) * len(ids)), (70, 70, 80, 255))
    d = ImageDraw.Draw(c)
    for row, sid in enumerate(ids):
        e = m["monster_sheets"][sid]
        im, fw, fh, cols = frames_of(e)
        an = e.get("animations", {})
        pick = [an.get("idle", {}).get("start", 0), an.get("idle", {}).get("end", 0),
                an.get("attack", {}).get("start", 2), an.get("attack", {}).get("end", 3)]
        for k, i in enumerate(pick):
            f = im.crop(((i % cols) * fw, (i // cols) * fh, (i % cols + 1) * fw, (i // cols + 1) * fh))
            if flip_for(e):
                f = ImageOps.mirror(f)
            c.alpha_composite(f.resize((size, size), Image.NEAREST), (k * size, row * (size + 14) + 14))
        d.text((2, row * (size + 14)), f"{sid} as battle flips it (drawn_facing={e.get('drawn_facing')}): idle idle atk atk -- all must face RIGHT", fill=(255, 255, 0, 255))
    c.save(out)
    print(out)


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
        e["drawn_facing"] = f
        e["facing_reviewed"] = png_sha(e)
        save(m)
        print(f"{sid}: drawn_facing={f}, pinned to {e['facing_reviewed'][:12]}")
    elif cmd == "mirror":
        mirror(m, argv[2], [int(x) for x in argv[3:]])
    elif cmd == "contact":
        contact(m, argv[2:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
