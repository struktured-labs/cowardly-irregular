extends GutTest

## 2,000+ recorded lines are cloned from CC BY 4.0 speech corpora, and no shipped file said so: the credit sat in voice_refs/, which no export carries.

const Credits := preload("res://src/ui/CreditsSequence.gd")
const LICENSES := "res://data/third_party_licenses.json"
## What an sfx_manifest entry says about its origin -> the work owed a credit, and the words the roll must hold.
const OWED := {
	"VCTK": ["vctk", ["CSTR VCTK Corpus", "Yamagishi", "10.7488/ds/2645"]],
	"LibriTTS-R": ["libritts_r", ["LibriTTS-R", "Koizumi", "openslr.org/141"]],
	"fluidr3": ["fluid_r3", ["FluidR3", "Frank Wen", "MIT"]],
}


func _roll(world: int) -> String:
	var c = Credits.new()
	var text := "\n".join(c._credits_content(world).map(func(r): return str(r["text"])))
	c.free()
	return text


func _works() -> Dictionary:
	var out := {}
	for w in (JSON.parse_string(FileAccess.get_file_as_string(LICENSES)) as Dictionary)["works"]:
		out[w["id"]] = w
	return out


func _manifest() -> Dictionary:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://data/sfx_manifest.json")) as Dictionary)["sfx"]


func test_every_borrowed_recording_is_credited_in_the_roll_and_in_a_shipped_file() -> void:
	var used := {}
	for e in _manifest().values():
		# The whole row, any case: some cues name their soundfont only in the prompt (cowir-deploy 38242).
		var origin := str(e)
		for mark in OWED:
			used[mark] = int(used.get(mark, 0)) + int(origin.containsn(mark))
	var works := _works()
	for world in [0, 1, 6]:
		var roll := _roll(world)
		for mark in OWED:
			assert_gt(used[mark], 0, "PREMISE: something still comes from %s; if not, drop its row here" % mark)
			for words in OWED[mark][1]:
				assert_true(roll.contains(words), "world %d credits do not say '%s', and %d sounds come from %s" % [world, words, used[mark], mark])
	for mark in OWED:
		var w: Dictionary = works.get(OWED[mark][0], {})
		assert_true(str(w.get("by", "")) != "" and str(w.get("url", "")) != "" and str(w.get("license", "")) != "", "%s has no full row in %s" % [mark, LICENSES])


func test_a_new_cc_by_source_cannot_ship_uncredited() -> void:
	var unknown := {}
	_cached = _manifest()
	for key in _cached:
		var voice := str(_manifest_entry(key).get("voice", ""))
		if voice.contains("CC BY") and not OWED.keys().any(func(m): return voice.contains(m)):
			unknown[voice.left(80)] = key
	assert_eq(unknown, {}, "CC BY voices from a work the credits do not name: %s" % [unknown])


func test_the_terms_themselves_ship() -> void:
	var works := _works()
	for id in ["vctk", "libritts_r"]:
		assert_eq(works[id]["license_url"], "https://creativecommons.org/licenses/by/4.0/")
		assert_true(str(works[id]["changes"]).length() > 20, "CC BY asks us to say the work was changed: %s" % id)
	assert_true(_roll(0).contains("CC BY 4.0") and _roll(0).contains("adapted"), "the roll names the licence and says the recordings were adapted")
	var mit := str(works["fluid_r3"].get("license_text", ""))
	assert_true(mit.begins_with("Permission is hereby granted") and mit.contains("WITHOUT WARRANTY OF ANY KIND"), "MIT asks for its notice in every copy")


## The boot screen shows our own picture instead of the Godot logo (#1188), so the engine is named where a player can read it.
func test_the_engine_is_credited_with_its_own_notice() -> void:
	var row: Dictionary = _works().get("godot", {})
	var spaces := RegEx.create_from_string("\\s+")
	var shipped := spaces.sub(str(row.get("license_text", "")), " ", true)
	assert_true(shipped.length() > 900 and spaces.sub(Engine.get_license_text(), " ", true).contains(shipped), "the notice is the engine's own text")
	for world in [0, 1, 6]:
		assert_true(_roll(world).contains("Juan Linietsky, Ariel Manzur") and _roll(world).contains("godotengine.org/license"), "world %d credits name the engine's authors" % world)


var _cached: Dictionary = {}


func _manifest_entry(key: String) -> Dictionary:
	if _cached.is_empty():
		_cached = _manifest()
	return _cached.get(key, {})
