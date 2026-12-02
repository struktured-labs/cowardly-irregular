extends GutTest

## First Whispering Cave gear chests must beat a Harmonia starter purse (~500g),
## the cave relic must beat the village's hidden lucky_charm, and the shop
## complaint auto-plays only once per save.

const LOOT := "res://src/exploration/FirstDungeonLoot.gd"
const PARTY_CHAT := "res://src/cutscene/PartyChatSystem.gd"
const SHOP_DIALOGUE := "res://src/exploration/ShopDialogue.gd"
const VILLAGE_SHOP := "res://src/exploration/VillageShop.gd"
const CAVE := "res://src/maps/dungeons/WhisperingCave.gd"
const CHAT_JSON := "res://data/cutscenes/event_chat_first_dungeon_loot.json"

const ROGUE_FIRST := "The first chest. And it is already better than the shop."
const FIGHTER_LINE := "The shop charged more for less."
const ROGUE_POLICY := "That is not a surprise. That is a policy."
const BRUTUS_LINE := "Found something in the cave, did you. Funny how the first box down there always undercuts me."
const BRUTUS_DEFAULT := "You look like you've been in a scrape. Need steel?"


func _loot():
	return load(LOOT)


func _equipment() -> Dictionary:
	return load(LOOT).load_equipment()


func _shop_ids(which: String) -> Array:
	var shop: GDScript = load(VILLAGE_SHOP)
	return shop.get(which)


func _make_chat():
	var holder_script := GDScript.new()
	holder_script.source_code = "extends Node\nvar game_constants: Dictionary = {}\n"
	holder_script.reload()
	var holder: Node = holder_script.new()
	add_child_autofree(holder)
	var sys: Object = load(PARTY_CHAT).new()
	sys.game_state_override = holder
	return sys


func test_steel_sword_beats_the_500g_shop_weapon() -> void:
	var Loot = _loot()
	var ok: bool = Loot.weapon_beats_shop("steel_sword", _equipment(), _shop_ids("BLACKSMITH_WEAPONS"))
	assert_true(ok, "steel_sword attack must beat the best Harmonia weapon a 500g purse can buy")
	var best: float = Loot.best_affordable_stat(_equipment(), _shop_ids("BLACKSMITH_WEAPONS"), "weapons", "attack")
	var steel: float = Loot.stat(Loot.entry(_equipment(), "steel_sword"), "attack")
	assert_gt(steel, best, "steel_sword attack %.0f should exceed affordable shop best %.0f" % [steel, best])


func test_chain_mail_beats_the_500g_shop_armor() -> void:
	var Loot = _loot()
	var ok: bool = Loot.armor_beats_shop("chain_mail", _equipment(), _shop_ids("BLACKSMITH_ARMOR"))
	assert_true(ok, "chain_mail defense must beat the best Harmonia armor a 500g purse can buy")


func test_whisper_charm_beats_harmonia_lucky_charm() -> void:
	var Loot = _loot()
	assert_true(Loot.relic_beats_early_charm("whisper_charm", _equipment()),
		"whisper_charm must beat lucky_charm on speed and match or beat its critical bonus")
	var charm = Loot.entry(_equipment(), "whisper_charm")
	var lucky = Loot.entry(_equipment(), "lucky_charm")
	assert_gt(Loot.stat(charm, "speed"), Loot.stat(lucky, "speed"), "whisper_charm speed must exceed lucky_charm")
	assert_gte(Loot.effect(charm, "critical_bonus"), Loot.effect(lucky, "critical_bonus"),
		"whisper_charm crit must meet or beat lucky_charm")


func test_first_good_chest_is_cave_f1_steel_sword() -> void:
	var Loot = _loot()
	var spec: Dictionary = Loot.complaint_spec()
	assert_eq(str(spec.get("id", "")), "cave_f1", "the complaint hooks the first new-gear chest")
	assert_eq(str(spec.get("item", "")), "steel_sword")
	assert_eq(str(spec.get("type", "")), "equipment")
	assert_true(bool(spec.get("complaint", false)))
	assert_eq(spec.get("cell"), Vector2i(16, 14), "first chest sits east of the floor 1 entrance, not on a stair")


func test_floor_two_and_relic_chests_are_authored() -> void:
	var chests: Dictionary = _loot().floor_chests()
	var f1: Array = chests[1]
	assert_eq(f1.size(), 2, "floor 1 has the entrance gear chest and the west-room relic")
	assert_eq(str(f1[1]["item"]), "whisper_charm")
	assert_eq(f1[1]["cell"], Vector2i(8, 4))
	var f2: Array = chests[2]
	assert_eq(str(f2[0]["item"]), "chain_mail")
	assert_eq(f2[0]["cell"], Vector2i(19, 4))
	assert_eq(str(chests[3][0]["item"]), "antidote")
	assert_eq(int(chests[4][0]["gold"]), 150)
	assert_eq(str(chests[5][0]["item"]), "ether")


func test_complaint_cells_are_standable_floor() -> void:
	var cave: Node = load(CAVE).new()
	var layouts: Dictionary = cave.floor_layouts
	cave.free()
	var checks := [
		[1, Vector2i(16, 14)],
		[1, Vector2i(8, 4)],
		[2, Vector2i(19, 4)],
		[3, Vector2i(18, 5)],
		[4, Vector2i(12, 1)],
		[5, Vector2i(16, 10)],
		[7, Vector2i(14, 8)],
	]
	for row in checks:
		var floor_num: int = row[0]
		var cell: Vector2i = row[1]
		var lines: Array = layouts[floor_num]
		assert_true(cell.y < lines.size(), "floor %d missing row %d" % [floor_num, cell.y])
		var line := str(lines[cell.y])
		assert_true(cell.x < line.length(), "floor %d row %d too short" % [floor_num, cell.y])
		var ch := line[cell.x]
		assert_true(ch == "." or ch == "T",
			"chest cell (%d,%d) on floor %d must be standable, got '%s'" % [cell.x, cell.y, floor_num, ch])
		assert_ne(ch, "U")
		assert_ne(ch, "D")


func test_complaint_fires_once_per_save() -> void:
	var Loot = _loot()
	var sys = _make_chat()
	assert_true(Loot.try_fire_complaint(sys), "first open should fire the complaint flag")
	assert_true(bool(sys.game_state_override.game_constants.get(Loot.EVENT_FLAG, false)),
		"event_flag_first_dungeon_loot_beats_shop must persist on the save")
	assert_false(Loot.try_fire_complaint(sys), "a second open on the same save must stay quiet")
	assert_false(Loot.try_fire_complaint(sys), "later opens stay quiet too")


func test_event_chat_uses_the_ruled_lines() -> void:
	var raw := FileAccess.get_file_as_string(CHAT_JSON)
	var parsed = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "event chat must parse")
	var texts: Array[String] = []
	for step in parsed.get("steps", []):
		if not (step is Dictionary):
			continue
		# The beat plays IN PLACE as a party_pop (the party steps out where it stands); same ruled lines as the old dialogue step.
		if not (str(step.get("type", "")) in ["dialogue", "party_pop"]):
			continue
		for line in step.get("lines", []):
			if line is Dictionary:
				texts.append(str(line.get("text", "")))
	assert_eq(texts, [ROGUE_FIRST, FIGHTER_LINE, ROGUE_POLICY],
		"cutscene dialogue must be struktured's ruled lines, in order")
	assert_eq(str(parsed.get("id", "")), "event_chat_first_dungeon_loot")
	var flags: Array[String] = []
	for step in parsed.get("steps", []):
		if step is Dictionary and str(step.get("type", "")) == "set_flag":
			flags.append(str(step.get("flag", "")))
	assert_true("party_chat_viewed_event_chat_first_dungeon_loot" in flags)


func test_brutus_greeting_swaps_after_the_flag() -> void:
	var ShopDialogueScript: GDScript = load(SHOP_DIALOGUE)
	# Restore whatever the autoload held so this test cannot leak into later shop tests.
	var gs = GameState
	var had_key := false
	var previous = null
	if gs and gs.game_constants is Dictionary:
		had_key = gs.game_constants.has(FirstDungeonLoot.EVENT_FLAG)
		previous = gs.game_constants.get(FirstDungeonLoot.EVENT_FLAG, null)
		gs.game_constants.erase(FirstDungeonLoot.EVENT_FLAG)
	var before: Dictionary = ShopDialogueScript.lines_for("harmonia_village", 3)
	assert_eq(str(before.get("greeting", "")), BRUTUS_DEFAULT,
		"Brutus keeps his usual greeting until the chest beat fires")
	if gs and gs.game_constants is Dictionary:
		gs.game_constants[FirstDungeonLoot.EVENT_FLAG] = true
	var after: Dictionary = ShopDialogueScript.lines_for("harmonia_village", 3)
	assert_eq(str(after.get("greeting", "")), BRUTUS_LINE,
		"Ironclad Arms greeting must become the ruled Brutus line after the flag")
	var lines: Array = ShopDialogueScript.ambient_lines("harmonia_village", 3, "Brutus")
	assert_true(("Brutus: " + BRUTUS_LINE) in lines, "ambient greeting should carry the flagged Brutus line")
	# Restore
	if gs and gs.game_constants is Dictionary:
		if had_key:
			gs.game_constants[FirstDungeonLoot.EVENT_FLAG] = previous
		else:
			gs.game_constants.erase(FirstDungeonLoot.EVENT_FLAG)
