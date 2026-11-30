#!/usr/bin/env python3
"""Extract W1 hero dialogue with stable step paths from cutscene JSON."""
import json, os, re, sys
from collections import Counter, defaultdict

CUT_DIR = "data/cutscenes"
HERO_IDS = ["fighter", "mage", "cleric", "bard", "rogue"]

# Exact speaker-tag match only (case-insensitive). World display names included.
# Do NOT substring-match: "Warden of the Firewall" is a boss.
def load_name_map(path="data/job_world_names.json"):
    with open(path) as f:
        wn = json.load(f)
    name_to_id = {}
    for hid, worlds in (wn.get("jobs") or {}).items():
        name_to_id[hid.lower()] = hid
        if isinstance(worlds, dict):
            for _w, nm in worlds.items():
                name_to_id[str(nm).strip().lower()] = hid
    for hid in HERO_IDS:
        name_to_id[hid] = hid
    return name_to_id

def hero_of(speaker, name_to_id):
    if not speaker:
        return None
    return name_to_id.get(str(speaker).strip().lower())

SKIP_IDS = {
    "world1_chapter5", "world1_chapter5_forest",
    "world1_chapter7", "world1_chapter8", "world1_chapter9",
    "world1_spotlight_bard_ch7",
    "world1_arbiter_intro", "world1_arbiter_encounter", "world1_arbiter_defeat",
    "world1_tempo_intro", "world1_tempo_encounter", "world1_tempo_defeat",
    "world1_curator_intro", "world1_curator_encounter", "world1_curator_defeat",
    "world1_guidance_forest", "world1_guidance_capital",
    "world1_scriptura_rogue_door", "world1_throne_room_approach",
    "world1_eldertree_npcs",
}

def is_event_chat(cid, path):
    base = os.path.basename(path)
    return base.startswith("event_chat") or cid.startswith("event_chat")

def classify_kind(cid, path):
    base = os.path.basename(path)
    if "spotlight" in base:
        return "spotlight"
    if is_event_chat(cid, path):
        return "event_chat"
    if "chapter" in base:
        return "chapter"
    if any(x in base for x in ("prologue", "epilogue", "transition", "ending", "demo_end")):
        return "frame"
    if "fragment" in base:
        return "fragment"
    if "_npc" in base or base.endswith("_npcs.json") or "harmonia_after" in base:
        return "npc_town"
    if "guidance" in base:
        return "guidance"
    return "story_beat"

def is_ellipsis_only(text):
    t = (text or "").strip()
    return t in {"...", "…", "....", ". . ."}

def walk_lines(node, path, acc, ctx):
    """Walk a cutscene node; record speaker+text under dialogue/line objects."""
    if isinstance(node, dict):
        typ = node.get("type")
        # Branch cases first so we record context
        if typ == "branch" and isinstance(node.get("cases"), dict):
            cond = node.get("condition")
            for case_name, case_steps in node["cases"].items():  # file order
                sub_ctx = dict(ctx)
                sub_ctx["condition"] = cond
                sub_ctx["branch_case"] = case_name
                walk_lines(case_steps, f"{path}.cases.{case_name}", acc, sub_ctx)
            return
        if typ == "branch" and isinstance(node.get("cases"), list):
            cond = node.get("condition")
            for i, case in enumerate(node["cases"]):
                sub_ctx = dict(ctx)
                sub_ctx["condition"] = cond
                if isinstance(case, dict):
                    sub_ctx["branch_case"] = str(case.get("when") or case.get("case") or case.get("id") or i)
                    inner = case.get("steps") or case.get("then") or case
                    walk_lines(inner, f"{path}.cases[{i}]", acc, sub_ctx)
                else:
                    walk_lines(case, f"{path}.cases[{i}]", acc, sub_ctx)
            return
        # A spoken line object
        sp = node.get("speaker") or node.get("who")
        tx = node.get("text") if "text" in node else node.get("line") if "line" in node else None
        if sp is not None and isinstance(tx, str) and typ != "narration":
            # narration with a speaker would still count if typ is narration and has speaker;
            # skip pure narration (no speaker usually). If typ is narration and has speaker, include.
            acc.append({
                "speaker": str(sp),
                "text": tx,  # exact, not stripped, for freeze
                "step_path": path,
                "condition": ctx.get("condition"),
                "branch_case": ctx.get("branch_case"),
                "type": typ,
            })
        # Recurse into list-like children that can hold more steps/lines
        for key in ("steps", "lines", "then", "else", "sequence"):
            if key in node and key != "cases":
                walk_lines(node[key], f"{path}.{key}", acc, ctx)
        # Any other nested lists/dicts except already handled
        for k, v in node.items():
            if k in ("steps", "lines", "then", "else", "sequence", "cases", "text", "line", "speaker", "who"):
                continue
            if isinstance(v, (dict, list)):
                walk_lines(v, f"{path}.{k}", acc, ctx)
    elif isinstance(node, list):
        for i, child in enumerate(node):
            walk_lines(child, f"{path}[{i}]", acc, ctx)

def extract_file(path, name_to_id):
    with open(path) as f:
        data = json.load(f)
    cid = str(data.get("id") or os.path.basename(path).replace(".json", ""))
    world = data.get("world")
    acc = []
    walk_lines(data.get("steps") or data, "steps", acc, {})
    # If the file has no "steps" but we passed data, paths start with steps — fix if we walked the root
    rows = []
    for rec in acc:
        hid = hero_of(rec["speaker"], name_to_id)
        if not hid:
            continue
        rows.append({
            **rec,
            "hero": hid,
            "source_file": path.replace("\\", "/"),
            "cutscene_id": cid,
            "world": world,
            "kind": classify_kind(cid, path),
        })
    return cid, world, rows

def phase_of(row):
    cid = row["cutscene_id"]
    if is_event_chat(cid, row["source_file"]):
        return "1b"
    if cid in SKIP_IDS:
        return "hold"
    return "1"

def main():
    os.chdir(sys.argv[1] if len(sys.argv) > 1 else ".")
    name_to_id = load_name_map()
    files = sorted(
        os.path.join(CUT_DIR, n) for n in os.listdir(CUT_DIR) if n.endswith(".json")
    )
    all_rows = []
    for path in files:
        cid, world, rows = extract_file(path, name_to_id)
        # W1 only: world==1, or event_chat, or world1_ prefix
        keep = []
        for r in rows:
            w = r["world"]
            base = os.path.basename(r["source_file"])
            if w == 1 or is_event_chat(r["cutscene_id"], r["source_file"]) or base.startswith("world1_"):
                keep.append(r)
        all_rows.extend(keep)

    # Sort stable: world, file, step_path
    all_rows.sort(key=lambda r: (
        r.get("world") if r.get("world") is not None else 99,
        r["source_file"],
        r["step_path"],
    ))

    # Annotate
    for r in all_rows:
        r["phase"] = phase_of(r)
        r["ellipsis"] = is_ellipsis_only(r["text"])
        r["status"] = "retired" if r["ellipsis"] else "active"

    def count(pred):
        xs = [r for r in all_rows if pred(r)]
        by = Counter(r["hero"] for r in xs)
        return len(xs), by

    print("TOTAL W1 hero occurrences", len(all_rows))
    n, by = count(lambda r: True)
    print("  by", dict(by), "sum", sum(by.values()))
    n, by = count(lambda r: r["phase"] == "1b")
    print("EVENT 1b", n, dict(by))
    n, by = count(lambda r: r["phase"] != "1b")
    print("OUTSIDE EVENT CHATS", n, dict(by))
    n, by = count(lambda r: r["ellipsis"])
    print("ELLIPSIS", n, dict(by))
    n, by = count(lambda r: r["phase"] != "1b" and not r["ellipsis"])
    print("OUTSIDE EVENT minus ellipsis (music 205?)", n, dict(by))
    n, by = count(lambda r: r["phase"] == "1")
    print("PHASE 1 incl ellipsis (our 149?)", n, dict(by))
    n, by = count(lambda r: r["phase"] == "1" and not r["ellipsis"])
    print("PHASE 1 active (minus ellipsis)", n, dict(by))
    n, by = count(lambda r: r["phase"] == "hold")
    print("HOLD skipped-path", n, dict(by))
    n, by = count(lambda r: r["kind"] == "spotlight")
    print("SPOTLIGHTS all", n, dict(by))
    n, by = count(lambda r: r["kind"] == "spotlight" and r["phase"] == "1")
    print("SPOTLIGHTS phase 1", n, dict(by))
    n, by = count(lambda r: r.get("condition") == "lead_job")
    print("LEAD_JOB branch lines", n, dict(by))

    # unique
    uniq = {(r["speaker"], r["text"]) for r in all_rows}
    print("UNIQUE (speaker,text)", len(uniq), "of", len(all_rows))

    # per cutscene
    print("\n======= PER CUTSCENE =======")
    by_c = defaultdict(lambda: Counter())
    for r in all_rows:
        by_c[r["cutscene_id"]][r["hero"]] += 1
        by_c[r["cutscene_id"]]["_phase"] = r["phase"]
        by_c[r["cutscene_id"]]["_kind"] = r["kind"]
    for cid in sorted(by_c, key=lambda c: (by_c[c]["_phase"], c)):
        c = by_c[cid]
        total = sum(c[h] for h in HERO_IDS)
        print("  %-12s %-16s %-45s %s total=%d" % (
            c["_phase"], c["_kind"], cid,
            " ".join("%s=%d" % (h[0].upper(), c[h]) for h in HERO_IDS),
            total,
        ))

    out = "/tmp/w1_hero_lines_extracted.json"
    with open(out, "w") as f:
        json.dump(all_rows, f, ensure_ascii=False, indent=2)
    print("\nWrote", out, "rows", len(all_rows))

if __name__ == "__main__":
    main()
