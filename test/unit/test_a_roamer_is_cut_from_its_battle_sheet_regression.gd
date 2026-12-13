extends GutTest

## Regression: 64 of 74 derived overworld roamers were stale on 2026-12-13, 21 still sliding round the map as the slash arc
## their battle sheet had dropped. tools/derive_overworld_roamer_sheets.py cut each once and never revisited it, so a
## regenerated battle sheet left its roamer behind. Each derived roamer now records the idle range and battle PNG hash it was
## cut from; both must still match the battle sheet. Fix a red with: uv run python tools/derive_overworld_roamer_sheets.py --refresh <id>

## Derived roamers as of 2026-12-13 (74); the floor keeps an emptied record from passing.
const MIN_DERIVED := 70


func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))


func stale_reason(id: String, field: Dictionary, battle: Dictionary, battle_sha: String) -> String:
	## "" when the roamer was cut from the battle sheet as it stands now; otherwise why not.
	var rec = field.get("derived_from_idle", null)
	if not (rec is Dictionary):
		return ""
	var idle = battle.get("animations", {}).get("idle", null)
	if not (idle is Dictionary):
		return "%s: roamer was cut from a battle idle and the battle sheet no longer declares one" % id
	var now := [int(idle.get("start", 0)), int(idle.get("end", idle.get("start", 0)))]
	var was := [int(rec.get("start", -1)), int(rec.get("end", -1))]
	if now != was:
		return "%s: roamer cut from battle idle %s, battle idle is now %s" % [id, str(was), str(now)]
	if str(rec.get("battle_sha256", "")) != battle_sha:
		return "%s: battle sheet changed since its roamer was cut" % id
	return ""


func test_every_derived_roamer_is_cut_from_its_battle_sheet_as_it_is() -> void:
	var m := _manifest()
	var battle: Dictionary = m.get("monster_sheets", {})
	var field: Dictionary = m.get("overworld_monster_sheets", {})
	var derived := 0
	var stale: Array = []
	for id in field:
		var f: Dictionary = field[id]
		if not f.has("derived_from_idle"):
			continue
		derived += 1
		assert_true(FileAccess.file_exists("res://assets/sprites/monsters/overworld/%s.png" % id), "%s: derived roamer sheet exists" % id)
		var b: Dictionary = battle.get(id, {})
		var path := str(b.get("path", ""))
		var sha := FileAccess.get_sha256(path) if path != "" and FileAccess.file_exists(path) else "missing"
		var why := stale_reason(str(id), f, b, sha)
		if why != "":
			stale.append(why)
	assert_true(derived >= MIN_DERIVED, "CONTROL: derived roamers carry their provenance (%d, floor %d)" % [derived, MIN_DERIVED])
	assert_eq(stale, [], "roamers left behind by their battle sheet: %s" % str(stale))


func test_the_check_sees_a_moved_idle_and_a_redrawn_sheet() -> void:
	var field := {"derived_from_idle": {"start": 0, "end": 1, "battle_sha256": "aa"}}
	var b := {"animations": {"idle": {"start": 0, "end": 1}}}
	assert_eq(stale_reason("x", field, b, "aa"), "", "same idle, same sheet is fresh")
	assert_ne(stale_reason("x", field, b, "bb"), "", "a redrawn battle sheet is stale")
	assert_ne(stale_reason("x", field, {"animations": {"idle": {"start": 3, "end": 4}}}, "aa"), "", "a moved idle is stale")
	assert_ne(stale_reason("x", field, {"animations": {}}, "aa"), "", "a vanished idle is stale")
	assert_eq(stale_reason("x", {}, b, "bb"), "", "a hand-made walk grid is not judged")
