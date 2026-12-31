extends GutTest

## .947 gate red: a long live pool made his "Enemies here" tip too long for any corner. The menu tip names a few and counts the rest.

const MENU := "res://src/ui/OverworldMenu.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const LISTING_TOPICS := [CompanionAsk.TOPIC_THIS_AREA, CompanionAsk.TOPIC_ENEMIES]

var _held_pool: Array[String] = []
var _held_scale := 1.0


func before_each() -> void:
	_held_pool = EncounterSystem.current_enemy_pool.duplicate()
	_held_scale = float(GameState.text_size_scale)


func after_each() -> void:
	EncounterSystem.current_enemy_pool = _held_pool
	GameState.text_size_scale = _held_scale


func _whole_catalog() -> Array[String]:
	var out: Array[String] = []
	for id in CompanionAsk._read_dict("res://data/monsters.json").keys():
		out.append(str(id))
	return out


func _presets() -> Array:
	return load(SETTINGS).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])


func _answers(brief: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out: Dictionary = {}
	for t in CompanionAsk.get_topics({"brief": brief, "rng": rng}):
		out[str(t["id"])] = str(t["answer"]).strip_edges()
	return out


func _open_menu() -> Node:
	var menu = load(MENU).new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(menu)
	menu.setup([])
	for i in 3:
		await get_tree().process_frame
	return menu


func _seats(menu: Node, line: String) -> bool:
	var probe := CompanionMenuPopup.new()
	menu.add_child(probe)
	var ok: bool = probe.present(line, menu._menu_panel.get_global_rect(), menu.companion_popup_keep_out())
	probe.queue_free()
	return ok


func test_every_text_size_step_is_judged() -> void:
	assert_gte(_presets().size(), 3, "PRECONDITION: the Text Size presets are readable")
	assert_true(_presets().has(2.0), "PRECONDITION: 200% is a Text Size step")


func test_the_whole_catalog_is_counted_not_listed_in_the_tip() -> void:
	EncounterSystem.current_enemy_pool = _whole_catalog()
	var full := _answers(false)
	var brief := _answers(true)
	assert_gt(CompanionAsk._species_ids(CompanionAsk._resolved({})).size(), CompanionAsk.BRIEF_NAMES, "PRECONDITION: the pool holds more species than the tip names")
	for id in LISTING_TOPICS:
		assert_lt(str(brief[id]).length(), str(full[id]).length(), "%s: the tip is shorter than the Ask answer" % id)
	assert_true(str(brief[CompanionAsk.TOPIC_ENEMIES]).contains("more kind"), "the enemies tip says how many it left out: %s" % brief[CompanionAsk.TOPIC_ENEMIES])
	assert_true(str(brief[CompanionAsk.TOPIC_THIS_AREA]).contains(" and %d more." % (CompanionAsk._species_names(CompanionAsk._resolved({})).size() - CompanionAsk.BRIEF_NAMES)), "the area tip ends \"and N more.\": %s" % brief[CompanionAsk.TOPIC_THIS_AREA])


func test_the_ask_menu_still_answers_in_full() -> void:
	EncounterSystem.current_enemy_pool = _whole_catalog()
	var full := _answers(false)
	assert_false(str(full[CompanionAsk.TOPIC_ENEMIES]).contains("more kind"), "the Ask menu's answer is not cut: %s" % full[CompanionAsk.TOPIC_ENEMIES])
	assert_gt(str(full[CompanionAsk.TOPIC_ENEMIES]).length(), str(_answers(true)[CompanionAsk.TOPIC_ENEMIES]).length(), "the Ask answer is the longer one")


func test_every_listing_tip_seats_at_every_text_size() -> void:
	EncounterSystem.current_enemy_pool = _whole_catalog()
	var presets := _presets()
	assert_gte(presets.size(), 3, "PRECONDITION: the Text Size presets are readable")
	GameState.text_size_scale = 1.0
	var menu = await _open_menu()
	var full := _answers(false)
	assert_false(_seats(menu, str(full[CompanionAsk.TOPIC_ENEMIES])), "CONTROL: the uncut enemies line fits no corner at 100%")
	var judged := 0
	for scale in presets:
		GameState.text_size_scale = float(scale)
		var at = await _open_menu()
		var brief := _answers(true)
		for id in LISTING_TOPICS:
			assert_true(_seats(at, str(brief[id])), "%s at %d%% seats in a corner: %s" % [id, int(round(float(scale) * 100.0)), brief[id]])
			judged += 1
	assert_eq(judged, presets.size() * LISTING_TOPICS.size(), "every step judged both listing tips")


func test_one_name_left_over_is_named_not_counted() -> void:
	var three := ["Slime", "Bat", "Goblin"]
	var five := ["Slime", "Bat", "Goblin", "Wolf", "Imp"]
	assert_eq(CompanionAsk._join_brief(three, {"brief": true}), "Slime, Bat and Goblin", "three names read all three")
	assert_eq(CompanionAsk._join_brief(five, {"brief": true}), "Slime, Bat and 3 more", "five names end with the count")
	assert_eq(CompanionAsk._join_brief(five, {}), "Slime, Bat, Goblin, Wolf, Imp", "the Ask answer lists every name")
