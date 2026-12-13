extends GutTest

## Regression: 64 of 74 derived overworld roamers were stale on 2026-12-13, 21 still sliding round the map as the slash arc
## their battle sheet had dropped, and 22 left-drawn ones walked left facing right (the tool guessed facing from frame size).
## data/overworld_roamer_provenance.json records the idle range, battle PNG hash and declared facing each roamer was cut
## from; all three must still match the battle sheet. Fix a red with: uv run python tools/derive_overworld_roamer_sheets.py --refresh <id>

const PROVENANCE := "res://data/overworld_roamer_provenance.json"
## Derived roamers as of 2026-12-13 (74); the floor keeps an emptied record from passing.
const MIN_DERIVED := 70


func _json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func stale_reason(id: String, rec: Dictionary, battle: Dictionary, battle_sha: String) -> String:
	## "" when the roamer was cut from the battle sheet as it stands now; otherwise why not.
	var idle = battle.get("animations", {}).get("idle", null)
	if not (idle is Dictionary):
		return "%s: roamer was cut from a battle idle and the battle sheet no longer declares one" % id
	var now := [int(idle.get("start", 0)), int(idle.get("end", idle.get("start", 0)))]
	var was := [int(rec.get("start", -1)), int(rec.get("end", -1))]
	if now != was:
		return "%s: roamer cut from battle idle %s, battle idle is now %s" % [id, str(was), str(now)]
	if str(rec.get("battle_sha256", "")) != battle_sha:
		return "%s: battle sheet changed since its roamer was cut" % id
	if str(rec.get("drawn_facing", "")) != str(battle.get("drawn_facing", "")):
		return "%s: roamer cut as facing '%s', battle sheet declares '%s'" % [id, rec.get("drawn_facing", ""), battle.get("drawn_facing", "")]
	return ""


func test_every_derived_roamer_is_cut_from_its_battle_sheet_as_it_is() -> void:
	var man := _json("res://data/sprite_manifest.json")
	var battle: Dictionary = man.get("monster_sheets", {})
	var hand_made: Dictionary = man.get("overworld_monster_sheets", {})
	var roamers: Dictionary = _json(PROVENANCE).get("roamers", {})
	assert_true(roamers.size() >= MIN_DERIVED, "CONTROL: derived roamers carry their provenance (%d, floor %d)" % [roamers.size(), MIN_DERIVED])
	var stale: Array = []
	for id in roamers:
		assert_false(hand_made.has(id), "%s: a derived roamer is not one of the hand-made walk grids" % id)
		assert_true(FileAccess.file_exists("res://assets/sprites/monsters/overworld/%s.png" % id), "%s: derived roamer sheet exists" % id)
		var b: Dictionary = battle.get(id, {})
		var path := str(b.get("path", ""))
		var sha := FileAccess.get_sha256(path) if path != "" and FileAccess.file_exists(path) else "missing"
		var why := stale_reason(str(id), roamers[id], b, sha)
		if why != "":
			stale.append(why)
	assert_eq(stale, [], "roamers left behind by their battle sheet: %s" % str(stale))


func test_the_check_sees_a_moved_idle_a_redrawn_sheet_and_a_turned_facing() -> void:
	var rec := {"start": 0, "end": 1, "battle_sha256": "aa", "drawn_facing": "left"}
	var b := {"animations": {"idle": {"start": 0, "end": 1}}, "drawn_facing": "left"}
	assert_eq(stale_reason("x", rec, b, "aa"), "", "same idle, sheet and facing is fresh")
	assert_ne(stale_reason("x", rec, b, "bb"), "", "a redrawn battle sheet is stale")
	assert_ne(stale_reason("x", rec, {"animations": {"idle": {"start": 3, "end": 4}}, "drawn_facing": "left"}, "aa"), "", "a moved idle is stale")
	assert_ne(stale_reason("x", rec, {"animations": {}, "drawn_facing": "left"}, "aa"), "", "a vanished idle is stale")
	assert_ne(stale_reason("x", rec, {"animations": {"idle": {"start": 0, "end": 1}}, "drawn_facing": "right"}, "aa"), "", "a re-declared facing is stale")
