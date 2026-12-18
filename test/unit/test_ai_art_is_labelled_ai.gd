extends GutTest
## AI pixels must carry tier T1. 2026-12-18: eight gpt-image-1 monster sheets (the five spotlight-duel minibosses,
## imp, spider, wolf) were labelled T2 "artist draft", although their own `source` says a model drew them.
## tools/audit_sprite_tiers.py guards the OTHER direction (artist pixels labelled T1, checked against git);
## this guard covers the opposite lie, artist-tier labels on machine output. The test is the manifest's
## own claim: a `source` that STARTS with a generator name says who drew the pixels, while an artist row
## that mentions a gpt-image gap-fill starts with "artist" and is not judged here.

const MANIFEST := "res://data/sprite_manifest.json"
const GENERATORS := ["gpt-image", "dall-e", "dalle", "sdxl", "stable diffusion", "pixellab", "flux", "midjourney"]


static func _machine_drawn(entry: Dictionary) -> bool:
	var src := str(entry.get("source", "")).strip_edges().to_lower()
	for g in GENERATORS:
		if src.begins_with(g):
			return true
	return false


func _rows() -> Array:
	var f := FileAccess.open(MANIFEST, FileAccess.READ)
	assert_not_null(f, "the sprite manifest must open")
	if f == null:
		return []
	var data = JSON.parse_string(f.get_as_text())
	assert_true(data is Dictionary, "the sprite manifest must parse")
	var out: Array = []
	if not (data is Dictionary):
		return out
	for section in data:
		var entries = data[section]
		if not (entries is Dictionary):
			continue
		for id in entries:
			var e = entries[id]
			if e is Dictionary and e.has("tier"):
				out.append({"key": "%s/%s" % [section, id], "entry": e})
	return out


func test_the_predicate_tells_a_model_from_the_artist() -> void:
	# Controls: without them a predicate that matches nothing would make the next test green.
	assert_true(_machine_drawn({"source": "gpt-image-1 4-pose contact-sheet anchored to artist goblin reference"}))
	assert_true(_machine_drawn({"source": "  SDXL LoRA pass"}))
	assert_false(_machine_drawn({"source": "artist aseprite drop 2026-11-29 (Leo); walk is a gpt-image gap-fill"}))
	assert_false(_machine_drawn({"source": "Drawn T1 in code (no API spend)"}))
	assert_false(_machine_drawn({}))


func test_machine_drawn_pixels_are_tier_t1() -> void:
	var machine := 0
	var mislabelled: Array = []
	for row in _rows():
		if not _machine_drawn(row["entry"]):
			continue
		machine += 1
		var tier := str(row["entry"]["tier"])
		if tier != "T1":
			mislabelled.append("%s (%s)" % [row["key"], tier])
	# Population floor: there were 251 machine-drawn rows on 2026-12-18. A parse or schema change that hides them
	# must not read as "no lies found".
	assert_gt(machine, 100, "too few machine-drawn rows found (%d): did the manifest's shape change?" % machine)
	assert_eq(mislabelled, [],
		"%d sheet(s) say a model drew them but claim an artist tier. AI output is T1 until the artist redraws or approves it; a T2/T3 label also makes the regen tools treat machine art as artist work: %s" % [mislabelled.size(), str(mislabelled)])
