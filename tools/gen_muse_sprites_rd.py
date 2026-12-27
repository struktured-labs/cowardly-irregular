"""The eight Muses (docs/lore/muses.md section 5) from RetroDiffusion: T1 art, one 128 px strip each.

Usage (RD_API_KEY from setenv.sh):
  uv run --no-project --with requests --with pillow python tools/gen_muse_sprites_rd.py --check [--only=glissy,dolce]
  ... --stills [--only=...]     candidates -> tmp/muses/<id>_still_<n>.png
  ... --edit --only=sforza --from=still_1    changes a still -> tmp/muses/<id>_edit_<n>.png
  ... --animate [--only=...]    `play` strips from the picked stills -> tmp/muses/<id>_play_0.png

  ... --splice [--manifest]     writes assets/sprites/muses/<id>.png (and its muse_sheets rows)

Every paid call appends its price to tmp/muses/spend.jsonl. Not deterministic: picks are made by eye.
"""
from __future__ import annotations

import base64
import io
import json
import os
import sys
import time
import uuid
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "tmp" / "muses"
API = "https://api.retrodiffusion.ai/v2/inferences"
FRAME = 128
BUDGET = 15.0  # dollars, over everything in spend.jsonl. Raised to 100 from 2026-12-23 to 2026-12-25 on struktured's word; more needs a new yes.

STYLE = ("16-bit SNES JRPG battle sprite, single small character, full body, side view facing right, "
         "clean dark outline, limited palette, medieval fantasy, plain empty background, no text, no musical notes")
MUSES = {
    "glissy": "a sly ribbon-eel spirit, long slender blue and yellow ribbon body coiled upright to stand on its tail, wearing a gold monocle, mischievous grin, playing a brass flute held sideways to its mouth",
    "dolce": "a drowsy plump round moon-shaped steamed bun creature with a sleepy face, tiny arms and feet, wearing a long blue nightcap with a star on the tip, playing a small wooden celesta music box keyboard standing in front of it",
    "brava": "a tiny pompous songbird diva with a tall feather plume on her head and a wide white Elizabethan ruff collar, puffed crimson chest, playing a golden herald trumpet raised proudly to her beak",
    "basso": "a grumpy fat old toad with thick clumps of bright green moss and tiny ferns growing on his head and shoulders, wearing a buttoned brown waistcoat, scowling, cheeks puffed out, blowing into the mouthpiece of a big brass tuba held upright in his arms",
    "stacc": "a wide-eyed startled cricket creature standing on two legs, antennae sticking straight up, jumpy, playing a small snare drum strapped at its waist with two drumsticks",
    "rubato": "a wistful fluffy grey moth creature with soft folded wings, wearing a knitted lavender shawl, eyes half closed, seated playing a small upright piano",
    "tutti": "three little choirboy sprites in matching red and white robes standing shoulder to shoulder singing with open mouths, two identical and one a little too tall with messy hair, the front one shaking a tambourine",
    "caesura": "a prim smug owl librarian with small round spectacles and a grey vest, one wing tip raised to its beak in a hush gesture, the other wing holding up one large silver triangle percussion instrument on a string",
    # the players the songs still lacked: guitar, synth, bowed strings (muses.md, "The solo is hers")
    "sforza": "a small shaggy goat standing on two legs with one boot up on a rock, curved horns, long fringe covering the eyes, playing a battered steel-strung lute guitar that is too big for it, head down, strumming hard, guitar neck pointing up and right",
    "ostina": "a calm snail with a large round spiral shell whose coils glow with coloured light, a curved row of small piano keys along the rim of the shell, long eye stalks, serene face",
    "rubato_cello": "a wistful fluffy grey moth creature with soft folded wings, wearing a knitted lavender shawl, eyes half closed, sitting on a stool hugging and playing a big cello taller than itself with a bow, the cello scroll above its head",
}


def b64(im: Image.Image) -> str:
    buf = io.BytesIO()
    im.save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode()


def spent() -> float:
    log = OUT / "spend.jsonl"
    return sum(json.loads(l)["usd"] for l in log.read_text().splitlines()) if log.exists() else 0.0


def call(payload: dict, check: bool) -> tuple[float, list[bytes]]:
    import requests

    headers = {"X-RD-Token": os.environ["RD_API_KEY"]}
    cost = requests.post(API, headers=headers, json={**payload, "check_cost": True}, timeout=60)
    if cost.status_code >= 400:
        raise SystemExit(f"HTTP {cost.status_code}: {cost.text[:400]}")
    usd = float(cost.json().get("balance_cost") or 0)
    if check:
        return usd, []
    if spent() + usd > BUDGET:
        raise SystemExit(f"over the ${BUDGET:.0f} budget: spent {spent():.2f}, this call {usd:.2f}. Raise BUDGET only on struktured's own word.")
    r = requests.post(API, headers={**headers, "Idempotency-Key": str(uuid.uuid4())}, json=payload, timeout=60)
    if r.status_code >= 400:
        raise SystemExit(f"HTTP {r.status_code}: {r.text[:400]}")
    task = r.json()["task_id"]
    while True:
        t = requests.get(f"{API}/tasks/{task}", headers=headers, timeout=60).json()
        if t["status"] not in ("pending", "running", "queued", "accepted"):
            break
        time.sleep(3)
    if "result" not in t:
        print("FAILED", json.dumps(t)[:300])
        return 0.0, []
    res = t["result"]
    usd = float(res.get("balance_cost") or usd)
    OUT.mkdir(parents=True, exist_ok=True)
    with (OUT / "spend.jsonl").open("a") as f:
        f.write(json.dumps({"usd": usd, "style": payload["prompt_style"], "prompt": payload["prompt"][:80]}) + "\n")
    print(f"  ${usd:.2f}, spent {spent():.2f}, remaining ${res.get('remaining_balance')}")
    return usd, [base64.b64decode(x) for x in res.get("base64_images", [])]


PICKS = {  # chosen by eye 2026-12-23: still, mirrored (she must face RIGHT)
    "glissy": ("still_0", False), "dolce": ("still_1", False), "brava": ("still_0", False), "basso": ("still2_0", False),
    "stacc": ("still_1", True), "rubato": ("still_0", False), "tutti": ("still_0", False), "caesura": ("still_0", False),
    "sforza": ("edit_0", False), "ostina": ("still_0", False), "rubato_cello": ("still_1", False),
    "glissy_suburban": ("edit_1", False), "dolce_suburban": ("edit_1", False), "brava_suburban": ("edit_1", False),
    "basso_suburban": ("edit_0", False), "stacc_suburban": ("edit_0", False),
    "rubato_suburban": ("edit_0", False), "tutti_suburban": ("edit_0", False), "caesura_suburban": ("edit_1", False),
}
STAY = ", feet and lower body perfectly still, same character, same colours, no musical notes, no motion lines, no effects"
MOVES = {
    "glissy": "plays the flute, small fingers moving on the keys while blowing, head swaying a little",
    "dolce": "drowsily presses the little keyboard with one small hand and then the other, nodding off, the nightcap star swinging",
    "brava": "puffs her chest and lifts the trumpet high for a fanfare, then lowers it a little, feathers bouncing",
    "basso": "puffs his cheeks and throat up big and blows the tuba, then his cheeks go flat, scowling all the time",
    "stacc": "drums fast on the snare, left stick then right stick, antennae twitching, eyes wide",
    "rubato": "plays the piano slowly, hands lifting from the keys and falling, head bowing with the phrase",
    "tutti": "the three choristers sing with mouths opening and closing and heads bobbing, the tall messy-haired one half a beat late, the front one shaking the tambourine",
    "caesura": "strikes the triangle once so it swings, then holds completely still with one wing tip at the beak for silence",
    "sforza": "strums the guitar: only the strumming hand and forearm move down across the strings and back up, the guitar stays in place, head nodding hard with the fringe bouncing",
    "ostina": "the coils of the spiral shell light up one after another from the centre outwards in cyan and pink, the snail hardly moves, eye stalks swaying a little",
    "rubato_cello": "draws the bow across the cello strings all the way one way and then all the way back, head bowing slowly",
}


def picked(m: str) -> Image.Image:
    name, flip = PICKS[m]
    im = Image.open(OUT / f"{m}_{name}.png").convert("RGBA")
    return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if flip else im


def flat(im: Image.Image, bg=(74, 96, 84)) -> Image.Image:
    base = Image.new("RGB", im.size, bg)
    base.paste(im, mask=im.split()[3])
    return base


KEEP = "; keep exactly the same body, pose, silhouette, size, face and colours of the animal, facing right, no text, no musical notes"
EDITS = {
    # World 2, suburban (muses.md, "Wardrobe, by world"): clothes and materials change, she does not
    "glissy_suburban": "dress the eel in a loud orange and teal Hawaiian holiday shirt collar with flowers around its neck, turn the monocle into one "
                       "round lens of bright pink novelty glasses, and make the flute bright red and yellow plastic" + KEEP,
    "dolce_suburban": "dress the bun in a pink quilted dressing gown and put a fluffy white pom-pom on the end of the blue nightcap instead of the star, "
                      "and make the little keyboard a pastel mint and pink toy piano" + KEEP,
    "brava_suburban": "replace the white ruff with a fluffy hot pink feather boa, replace the cape with a glittering gold sequin jacket, "
                      "and make the trumpet a shiny silver school-band trumpet" + KEEP,
    "basso_suburban": "dress the toad in an open beige knitted cardigan over the brown waistcoat and put plaid tartan slippers on its feet, "
                      "and make the tuba a dented dull school-band sousaphone tuba with a sticker on it" + KEEP,
    "stacc_suburban": "dress the cricket in a bright teal and white 1980s tracksuit top with a stripe, a red terry sweatband around its forehead "
                      "and wristbands, and make the drum a shiny white and red marching-band snare on a strap" + KEEP,
    "rubato_suburban": "replace the shawl with a big soft lavender knitted cardigan with wooden buttons and a small porch-light "
                       "brooch, and make the piano a small upright living-room piano with a framed photo and a doily on top" + KEEP,
    "tutti_suburban": "replace the choir robes of all three with matching bright red and gold 1980s school show-choir sweaters with white "
                      "collars, and keep the odd one of the three just as odd, their sweater on backwards" + KEEP,
    "caesura_suburban": "dress the owl in a plain grey wool cardigan with a cardigan chain and cat-eye glasses, a school library badge "
                        "on the chest, and keep the small metal triangle exactly the same" + KEEP,
    "sforza": "replace the lute with an acoustic guitar that has a narrow waist and a figure-eight body, keep it held the same way; "
              "remove the rock, the goat stands on the ground with both boots flat, knees bent in a wide rocker stance; keep the goat, "
              "horns, fringe over the eyes, clothes and colours the same, facing right",
}


def edit(check: bool) -> None:
    for m in arg("only").split(","):
        base = m if m in MUSES else m.rsplit("_", 1)[0]
        im = Image.open(OUT / f"{m}_{arg('from')}.png").convert("RGBA") if arg("from") else cut_out(flat(picked(base)))
        if base == "glissy":
            im = monocle(im, (55, 23))
        usd, ims = call({"prompt_style": "rd_pro__edit", "width": FRAME, "height": FRAME, "num_images": int(arg("n", "2")),
                         "remove_bg": True, "input_image": b64(flat(im)), "prompt": EDITS[m]}, check)
        for i, b in enumerate(ims):
            (OUT / f"{m}_edit_{i}.png").write_bytes(b)
        print(m, "edit", f"${usd:.2f}")


BACK = {"caesura_suburban": (38, 52, 110)}  # the grey cardigan dissolved into the usual grey-green


def animate(check: bool) -> None:
    ids = [i for i in arg("only").split(",") if i] or list(MUSES)
    style, frames = arg("style", "rd_advanced_animation__custom_action"), int(arg("frames", "8"))
    total = 0.0
    for m in ids:
        usd, ims = call({"prompt_style": style, "width": FRAME, "height": FRAME, "num_images": 1, "input_image": b64(flat(picked(m), BACK.get(m, (74, 96, 84)))),
                         "frames_duration": frames, "return_spritesheet": True, "prompt": MOVES[m if m in MOVES else m.rsplit("_", 1)[0]] + STAY}, check)
        total += usd
        for i, b in enumerate(ims):
            (OUT / f"{m}_{arg('tag', 'play')}_{i}.png").write_bytes(b)
        print(m, style, frames, f"${usd:.2f}")
    print(f"TOTAL ${total:.2f}")


def arg(name: str, default: str = "") -> str:
    return next((a.split("=", 1)[1] for a in sys.argv if a.startswith(f"--{name}=")), default)


def stills(check: bool) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    ids = [i for i in arg("only").split(",") if i] or list(MUSES)
    style, n = arg("style", "rd_pro__default"), int(arg("n", "2"))
    total = 0.0
    for m in ids:
        usd, ims = call({"prompt_style": style, "width": FRAME, "height": FRAME, "num_images": n, "remove_bg": True,
                         "prompt": f"{MUSES[m]}, {STYLE}"}, check)
        total += usd
        for i, b in enumerate(ims):
            (OUT / f"{m}_{arg('tag', 'still')}_{i}.png").write_bytes(b)
        print(m, style, f"${usd:.2f}")
    print(f"TOTAL ${total:.2f}")


# Frames kept, by eye 2026-12-23: strip, then its frame numbers. play[0] is the strike or the blow: it lands ON the beat, one
# time through `play` per beat, so the rest is the recovery (struktured: a Muse "ABSOLUTELY must correlate with the song").
PLAY = {
    "glissy": ("play_0", [2, 3, 0, 1]), "dolce": ("play4_0", [0, 1, 2, 3]), "brava": ("play4_0", [2, 3, 0, 1]),
    "basso": ("play8_0", [2, 5, 6, 7]), "stacc": ("playg_0", [1, 3, 4, 5]), "rubato": ("play4_0", [0, 1, 2, 3]),
    "tutti": ("playg4_0", [0, 1, 3, 3]),
    "glissy_suburban": ("play4_0", [0, 1, 2, 3]), "dolce_suburban": ("play4_0", [2, 1, 0, 1]),
    "brava_suburban": ("play4_0", [2, 3, 0, 1]), "basso_suburban": ("play4_0", [1, 2, 3, 3]),
    "stacc_suburban": ("play4_0", [1, 2, 3, 0]),
    "rubato_suburban": ("play4_0", [0, 1, 2, 3]), "tutti_suburban": ("play4_0", [0, 1, 2, 3]),
    "caesura_suburban": ("playb_0", [3, 3, 2, 3]),
    "sforza": ("playb_0", [0, 1, 2, 3]), "ostina": ("still_0", []), "rubato_cello": ("play4_0", [0, 1, 3, 1]),
    "caesura": ("play4_0", [1, 2, 3, 3]),  # one strike, then wing to the beak: played once, last frame held
}
JOIN = {"stacc": 2, "stacc_suburban": 2}  # how far apart two bits may be and still be her: only the cricket's antennae need a gap
SHEETS = ROOT / "assets" / "sprites" / "muses"
MANIFEST = ROOT / "data" / "sprite_manifest.json"


def cut_out(im: Image.Image, join: int = 1) -> Image.Image:
    """Clear the flat colour the model put behind her, then any stray speck that touches nothing."""
    im = im.convert("RGBA")
    px, bg = im.load(), im.getpixel((0, 0))
    solid = set()
    for y in range(im.height):
        for x in range(im.width):
            p = px[x, y]
            if p[3] < 128 or max(abs(p[i] - bg[i]) for i in range(3)) <= 10:
                px[x, y] = (0, 0, 0, 0)
            else:
                solid.add((x, y))
    groups = []
    while solid:
        todo, group = [solid.pop()], []
        while todo:
            x, y = todo.pop()
            group.append((x, y))
            for dx in range(-join, join + 1):
                for dy in range(-join, join + 1):
                    q = (x + dx, y + dy)
                    if q in solid:
                        solid.remove(q)
                        todo.append(q)
        groups.append(group)
    biggest = max(groups, key=len)
    for group in groups:
        if group is not biggest and len(group) < 60:
            for x, y in group:
                px[x, y] = (0, 0, 0, 0)
    return im


def frames_of(name: str, keep: list[int], join: int) -> list[Image.Image]:
    im = Image.open(OUT / f"{name}.png").convert("RGBA")
    cells = [im.crop((x, y, x + FRAME, y + FRAME)) for y in range(0, im.height, FRAME) for x in range(0, im.width, FRAME)]
    return [cut_out(cells[i], join) for i in keep]


def late_singer(frames: list[Image.Image]) -> list[Image.Image]:
    """Tutti: the tall messy-haired one is half a beat behind. Only his mouth is swapped, open for shut."""
    sung, both, shut = frames[0], frames[1], frames[3]

    def mouth(body: Image.Image, at: tuple[int, int], source: Image.Image, src: tuple[int, int]) -> Image.Image:
        out = body.copy()
        w, h = 9, 9
        out.paste(source.crop((src[0], src[1], src[0] + w, src[1] + h)), at)
        return out
    return [mouth(sung, (41, 39), shut, (36, 34)), both, mouth(shut, (36, 34), both, (39, 36)), shut]


def late_singer_w2(f: list[Image.Image]) -> list[Image.Image]:
    """The same joke in the school jumpers: his mouth is shut on the beat and open once the others have stopped."""
    out = [x.copy() for x in f]
    out[0].paste(f[3].crop((37, 36, 48, 47)), (41, 39))
    out[2].paste(f[1].crop((41, 39, 52, 50)), (40, 38))
    return out


def strike_w2(still: Image.Image) -> Image.Image:
    """Caesura's wing coming up, from the first take; its cardigan had holes, so the still shows through them."""
    out = still.copy()
    box = (62, 34, 88, 76)  # beak, chest and the wing; the rest of that take is ragged
    out.alpha_composite(frames_of("caesura_suburban_play4_0", [1], 1)[0].crop(box), box[:2])
    return out


def hang_w2(im: Image.Image, degrees: float) -> Image.Image:
    """Clear the generated triangle without touching the grey sleeve above it, then draw hers."""
    px = im.load()
    for y in range(58, 100):
        for x in range(82, FRAME):
            if y >= 66 and x >= max(83, 96 - (y - 66) * 13 // 18):  # her triangle's slope: the sleeve ends just left of it
                px[x, y] = (0, 0, 0, 0)
    return triangle(im, degrees, sweep=False)


def monocle(im: Image.Image, centre: tuple[int, int]) -> Image.Image:
    """The generated lens is gold on gold and is lost at 1:1. Same place, a dark rim, a bright ring and a pale glass."""
    from PIL import ImageDraw

    d, (x, y) = ImageDraw.Draw(im), centre
    d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(43, 27, 20, 255))
    d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(255, 217, 84, 255))
    d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(214, 240, 248, 255), outline=(122, 78, 32, 255))
    d.rectangle((x - 1, y - 1, x + 1, y + 2), fill=(24, 26, 38, 255))
    d.point([(x - 2, y - 3), (x - 1, y - 3), (x - 3, y - 2)], fill=(255, 255, 255, 255))
    return im


def triangle(im: Image.Image, degrees: float, sweep: bool = True) -> Image.Image:
    """Caesura's triangle, drawn: the generated one breaks up into dashes as it swings."""
    import math

    from PIL import ImageDraw
    px = im.load()
    for y in range(58, 100 if sweep else 58):
        for x in range(78, FRAME):
            r, g, b, a = px[x, y]
            if a and max(r, g, b) - min(r, g, b) < 26 and (x > 86 or min(r, g, b) > 120):
                px[x, y] = (0, 0, 0, 0)
    im = cut_out(im)
    d, turn = ImageDraw.Draw(im), math.radians(degrees)

    def at(x: float, y: float) -> tuple[int, int]:  # hung from the wing tip
        return (round(104 + x * math.cos(turn) - y * math.sin(turn)), round(51 + x * math.sin(turn) + y * math.cos(turn)))
    top, left, right = at(0, 13), at(-13, 36), at(13, 36)
    d.line((at(0, 0), top), fill=(58, 44, 40, 255))
    gap = at(10, 36)
    for colour, width in (((40, 40, 50, 255), 4), ((222, 228, 236, 255), 2)):
        d.line((gap, left, top, right), fill=colour, width=width, joint="curve")
    return im


def shell_lights(still: Image.Image) -> list[Image.Image]:
    """Ostina hardly moves: her shell plays. On the beat every coil is lit, then the light runs outwards and is gone."""
    lit = [((255, 238, 120), 0, 9), ((90, 240, 235), 9, 18), ((255, 110, 215), 18, 27)]
    out = []
    for rings in ((0, 1, 2), (1, 2), (2,), ()):
        im = still.copy()
        px = im.load()
        for y in range(FRAME):
            for x in range(FRAME):
                r, g, b, a = px[x, y]
                far = ((x - 35) ** 2 + (y - 68) ** 2) ** 0.5
                for i in rings:
                    c, lo, hi = lit[i]
                    if a and lo <= far < hi and r > 110:  # the dark spiral line stays dark
                        k = 0.75 if len(rings) == 3 else 0.55
                        px[x, y] = (*(round(v * (1 - k) + w * k * (0.6 + 0.4 * r / 255)) for v, w in zip((r, g, b), c)), 255)
        out.append(im)
    return out


def breathe(im: Image.Image) -> Image.Image:
    """The second idle frame: everything above her middle sinks one pixel. Her feet do not move."""
    top, _, bottom = im.getbbox()[1], 0, im.getbbox()[3]
    cut = top + (bottom - top) * 6 // 10
    out = im.copy()
    out.paste((0, 0, 0, 0), (0, 0, FRAME, cut + 1))
    out.paste(im.crop((0, 0, FRAME, cut)), (0, 1))
    return out


HELD = ("ostina", "rubato_cello")  # no song has been shown to need them yet: assembled in tmp/, not in assets/


def splice() -> None:
    SHEETS.mkdir(parents=True, exist_ok=True)
    rows = {}
    for m in PLAY:
        join = JOIN.get(m, 1)
        still = cut_out(flat(picked(m)), 3)
        play = [] if not PLAY[m][1] else frames_of(f"{m}_{PLAY[m][0]}", PLAY[m][1], join)
        if m == "tutti":
            play = late_singer(play)
        if m == "glissy_suburban":  # a red scribble on the tail in the first three: her tail does not move, so take the clean one
            for f in play[:3]:
                f.paste((0, 0, 0, 0), (0, 78, FRAME, FRAME))
                f.alpha_composite(play[3].crop((0, 78, FRAME, FRAME)), (0, 78))
        if m == "ostina":
            play = shell_lights(still)
        if m == "caesura":
            play = [triangle(f, a) for f, a in zip([x.copy() for x in play], (16, -11, 6, 0))]
            still = triangle(still, 0)
        if m == "tutti_suburban":
            play = late_singer_w2(play)
        if m == "caesura_suburban":
            play = [hang_w2(f, a) for f, a in zip([strike_w2(still)] + [x.copy() for x in play[1:]], (16, -11, 6, 0))]
            still = hang_w2(still, 0)
        frames = [still, breathe(still)] + play
        if m == "glissy":
            frames = [monocle(f, c) for f, c in zip(frames, ((55, 23), (55, 24), (47, 21), (49, 22), (55, 23), (51, 22)))]
        boxes = [f.getbbox() for f in frames]
        x0, x1 = min(b[0] for b in boxes), max(b[2] for b in boxes)
        dx, dy = (FRAME - x0 - x1) // 2, FRAME - max(b[3] for b in boxes)
        sheet = Image.new("RGBA", (FRAME * len(frames), FRAME), (0, 0, 0, 0))
        for i, f in enumerate(frames):
            moved = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
            moved.paste(f, (dx, dy))
            sheet.paste(moved, (i * FRAME, 0))
        sheet.save((OUT / f"held_{m}.png") if m in HELD else SHEETS / f"{m}.png")
        if m in HELD:
            print(m, "held")
            continue
        y0 = min(b[1] for b in boxes)
        rows[m] = {"path": f"res://assets/sprites/muses/{m}.png", "frame_width": FRAME, "frame_height": FRAME, "fps": 6,
                   "animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 1 + len(play)}},
                   "body": [x0 + dx, y0 + dy, x1 - x0, FRAME - y0 - dy], "tier": "T1",
                   "source": "AI (T1), RetroDiffusion rd_pro__default still + rd_advanced_animation__custom_action, "
                             "tools/gen_muse_sprites_rd.py, 2026-12-23. The artist may replace it at any time."}
        print(m, sheet.size, "body", rows[m]["body"], "feet spread", {b[3] for b in boxes})
    if "--manifest" in sys.argv:
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        data["muse_sheets"] = rows
        MANIFEST.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    if "--splice" in sys.argv:
        splice()
        raise SystemExit
    if "--edit" in sys.argv or "--check-edit" in sys.argv:
        edit(check="--check-edit" in sys.argv or "--check" in sys.argv)  # "--check --edit" once paid for real
    elif "--animate" in sys.argv or "--check-animate" in sys.argv:
        animate(check="--check-animate" in sys.argv or "--check" in sys.argv)  # "--check --animate" once paid for real
    elif "--check" in sys.argv or "--stills" in sys.argv:
        stills(check="--check" in sys.argv)
    else:
        print(__doc__)
