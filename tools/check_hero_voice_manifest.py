#!/usr/bin/env python3
"""Verify docs/voice/hero_lines_manifest.json against current cutscene text.

Reports stale hashes, speaker drift, missing step paths, and unmanifested W1 hero lines.
Does not renumber or rewrite the manifest.

Usage: python3 tools/check_hero_voice_manifest.py
Exit 0 if clean; 1 if any stale/missing/unmanifested lines.
"""
import hashlib, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))

# Import path of the extractor if we ship it; otherwise inline a thin loader.
# This check walks the manifest's recorded step_path rather than depending on
# a private extractor module.
def sha1_text(text: str) -> str:
    return hashlib.sha1(text.encode("utf-8")).hexdigest()

def resolve_path(root, path: str):
    """Resolve a step_path like steps[9].cases.fighter[1].lines[0] against a JSON object."""
    # Tokenize: name | [index] | .name
    cur = {"steps": root["steps"]} if "steps" in root and not path.startswith("steps") else root
    # Our paths start with "steps"
    i = 0
    node = root
    # If root has steps and path starts with steps, start at root
    s = path
    import re
    tokens = re.findall(r"\.?([A-Za-z_][A-Za-z0-9_]*)|\[(\d+)\]", s)
    # First token should be 'steps'
    cur = root
    for name, idx in tokens:
        if name:
            if not isinstance(cur, dict) or name not in cur:
                return None
            cur = cur[name]
        else:
            k = int(idx)
            if not isinstance(cur, list) or k >= len(cur):
                return None
            cur = cur[k]
    return cur

def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else ROOT
    os.chdir(repo)
    man_path = "docs/voice/hero_lines_manifest.json"
    with open(man_path) as f:
        man = json.load(f)

    stale, missing, speaker_drift, ok = [], [], [], 0
    seen = set()  # (source_file, step_path)

    def check_source(key, expected_speaker, expected_text, expected_sha, src):
        path = src["source_file"]
        step = src["step_path"]
        seen.add((path, step))
        if not os.path.isfile(path):
            missing.append((key, path, step, "file missing"))
            return
        with open(path) as f:
            data = json.load(f)
        node = resolve_path(data, step)
        if node is None:
            missing.append((key, path, step, "step_path not found"))
            return
        text = node.get("text") if isinstance(node, dict) else None
        speaker = node.get("speaker") if isinstance(node, dict) else None
        if text != expected_text:
            stale.append((key, path, step, expected_sha, sha1_text(text) if isinstance(text, str) else None, text))
            return
        if sha1_text(text) != expected_sha:
            stale.append((key, path, step, expected_sha, sha1_text(text), text))
            return
        if speaker != expected_speaker:
            speaker_drift.append((key, path, step, expected_speaker, speaker))
            return

    for e in man["lines"]:
        srcs = [{"source_file": e["source_file"], "step_path": e["step_path"]}] + list(e.get("additional_sources") or [])
        for src in srcs:
            before = len(stale) + len(missing) + len(speaker_drift)
            check_source(e["key"], e["speaker"], e["text"], e["frozen_text_sha1"], src)
            after = len(stale) + len(missing) + len(speaker_drift)
            if after == before:
                ok += 1

    # Unmanifested W1 hero lines: use the same extractor as the builder if present.
    unmanifested = []
    ext = "/tmp/extract_w1_hero_lines.py"
    # Prefer a copy next to this script if we later vendor it; for now import from /tmp or tools
    extractor = None
    for cand in (os.path.join(repo, "tools", "extract_w1_hero_lines.py"), "/tmp/extract_w1_hero_lines.py"):
        if os.path.isfile(cand):
            import importlib.util
            spec = importlib.util.spec_from_file_location("extract_w1_hero_lines", cand)
            extractor = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(extractor)
            break
    if extractor:
        rows = []
        name_to_id = extractor.load_name_map()
        cut = extractor.CUT_DIR
        for name in sorted(os.listdir(cut)):
            if not name.endswith(".json"):
                continue
            path = os.path.join(cut, name)
            _cid, _w, extracted = extractor.extract_file(path, name_to_id)
            for r in extracted:
                base = os.path.basename(r["source_file"])
                if r.get("world") == 1 or extractor.is_event_chat(r["cutscene_id"], r["source_file"]) or base.startswith("world1_"):
                    if (r["source_file"], r["step_path"]) not in seen:
                        unmanifested.append(r)

    print("ok sources", ok)
    print("stale", len(stale))
    for row in stale:
        print("  STALE", row[0], row[1], row[2])
    print("missing", len(missing))
    for row in missing:
        print("  MISSING", row)
    print("speaker_drift", len(speaker_drift))
    for row in speaker_drift:
        print("  SPEAKER", row)
    print("unmanifested", len(unmanifested))
    for r in unmanifested[:30]:
        print("  NEW", r["source_file"], r["step_path"], r["speaker"], r["text"][:80])

    if stale or missing or speaker_drift or unmanifested:
        sys.exit(1)

if __name__ == "__main__":
    main()
