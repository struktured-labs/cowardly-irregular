extends GutTest

## The World 1 read-through, 2026-12-23: chapter 4 plays straight after the Rat King, and it was the dying farewell of the Sandrift
## Warden, whom nobody has fought by then. Bram also gave the same shield away twice, and Theron was credited with a warning he never gives.

const DIR := "res://data/cutscenes/"
const MASTERITES := ["Warden", "Tempo", "Arbiter", "Curator"]
## Scenes that can play before any World 1 Masterite: each of them waits for the Rat King.
const BEFORE_ANY_MASTERITE := ["world1_prologue", "world1_chapter1", "world1_chapter3", "world1_bram_shield", "world1_rat_king_intro",
	"world1_rat_king_defeat", "world1_chapter4", "world1_harmonia_after_cave"]


func _spoken(id: String) -> Array:
	var out: Array = []
	_walk(JSON.parse_string(FileAccess.get_file_as_string(DIR + id + ".json")), out)
	return out


func _walk(v: Variant, out: Array) -> void:
	if v is Dictionary:
		if v.get("text") is String:
			out.append([str(v.get("speaker", "")), str(v["text"])])
		for k in v:
			_walk(v[k], out)
	elif v is Array:
		for x in v:
			_walk(x, out)


func test_no_masterite_speaks_before_he_can_be_met() -> void:
	var early: Array = []
	for id in BEFORE_ANY_MASTERITE:
		var lines := _spoken(id)
		assert_gt(lines.size(), 3, "CONTROL: %s is read" % id)
		for l in lines:
			if l[0] in MASTERITES:
				early.append("%s: %s" % [id, l[1]])
	assert_eq(early, [], "these play before any Masterite can be fought: %s" % [early])
	assert_true(_spoken("world1_warden_defeat").any(func(l): return l[0] == "Warden"), "CONTROL: his farewell still exists, in his own scene")


func test_bram_gives_the_shield_once() -> void:
	var giving := func(l): return "Take the shield" in l[1]
	assert_eq(_spoken("world1_bram_shield").filter(giving).size(), 1, "the shop scene, which grants the item, says it")
	assert_eq(_spoken("world1_chapter1").filter(giving).size(), 0, "the square only invites them to the shop")


func test_the_rat_kings_sigils_are_not_put_in_therons_mouth() -> void:
	for l in _spoken("world1_rat_king_defeat"):
		assert_false("Theron" in l[1], "Theron never mentions sigils, and he may not have been met: %s" % l[1])
