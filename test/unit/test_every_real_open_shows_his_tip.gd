extends GutTest

## .948 measure (cowir-ai 41516): the real field menu seated his tip on 3 of 10 opens at 200%; a per-topic guard passed. Count real opens.

const MENU := "res://src/ui/OverworldMenu.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const FLAG := CompanionData.FLAG_WITH_PARTY
const OPENS_PER_POOL := 8
const SAMPLE_POOLS := 6

var _held_pool: Array[String] = []
var _held_scale := 1.0
var _held_flags: Dictionary = {}
var _held_rng: RandomNumberGenerator = null


func before_each() -> void:
	_held_pool = EncounterSystem.current_enemy_pool.duplicate()
	_held_scale = float(GameState.text_size_scale)
	_held_flags = GameState.story_flags.duplicate(true)
	_held_rng = CompanionMenuPopup.rng
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	CompanionMenuPopup.rng = rng
	CompanionMenuPopup.reset_rotation()
	GameState.set_story_flag(FLAG, true)


func after_each() -> void:
	EncounterSystem.current_enemy_pool = _held_pool
	GameState.text_size_scale = _held_scale
	GameState.story_flags = _held_flags
	CompanionMenuPopup.rng = _held_rng
	CompanionMenuPopup.reset_rotation()


func _presets() -> Array:
	return load(SETTINGS).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])


## The longest pools first: the more names, the longer his brief lines.
func _pools() -> Array:
	var out: Array = []
	var pools: Dictionary = CompanionAsk._read_dict("res://data/enemy_pools.json")
	for key in pools.keys():
		var pool: Array[String] = []
		for p in pools[key]:
			pool.append(str(p))
		out.append(pool)
	out.sort_custom(func(a, b): return a.size() > b.size())
	return out.slice(0, SAMPLE_POOLS)


## Opens the real menu and reports whether his tip is on screen.
func _open_shows_tip() -> bool:
	var menu = load(MENU).new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	menu.setup([])
	for i in 3:
		await get_tree().process_frame
	var pop = menu._companion_popup
	var shown: bool = pop != null and is_instance_valid(pop) and pop.is_visible_in_tree()
	menu.free()
	return shown


func test_every_real_open_shows_a_tip_at_every_text_size() -> void:
	var presets := _presets()
	var pools := _pools()
	assert_gte(presets.size(), 3, "PRECONDITION: the Text Size presets are readable")
	assert_true(presets.has(2.0), "PRECONDITION: 200% is a Text Size step")
	assert_eq(pools.size(), SAMPLE_POOLS, "PRECONDITION: the encounter pools are readable")
	assert_gt((pools[0] as Array).size(), CompanionAsk.BRIEF_NAMES, "PRECONDITION: the longest pool is long enough to be counted, not listed")
	var silent: Array = []
	var opens := 0
	for scale in presets:
		GameState.text_size_scale = float(scale)
		for pool in pools:
			EncounterSystem.current_enemy_pool.assign(pool)
			for n in OPENS_PER_POOL:
				opens += 1
				if not await _open_shows_tip():
					silent.append("%d%% pool=%d #%d" % [int(round(float(scale) * 100.0)), (pool as Array).size(), n])
	assert_eq(opens, presets.size() * SAMPLE_POOLS * OPENS_PER_POOL, "every open was made")
	assert_eq(silent.size(), 0, "%d of %d real opens showed no tip: %s" % [silent.size(), opens, str(silent.slice(0, 8))])


func test_the_bare_fact_drops_only_his_opener() -> void:
	EncounterSystem.current_enemy_pool.assign(_pools()[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var dressed: Dictionary = {}
	for t in CompanionAsk.get_topics({"brief": true, "rng": rng, "objective": "Speak with Elder Theron in Harmonia."}):
		dressed[str(t["id"])] = str(t["answer"])
	var bare: Dictionary = {}
	for t in CompanionAsk.get_topics({"brief": true, "bare": true, "rng": rng, "objective": "Speak with Elder Theron in Harmonia."}):
		bare[str(t["id"])] = str(t["answer"])
	assert_eq(bare[CompanionAsk.TOPIC_WHERE_NEXT], "Speak with Elder Theron in Harmonia.", "the bare objective is the objective alone")
	assert_true(str(bare[CompanionAsk.TOPIC_THIS_AREA]).begins_with("What spawns here:"), "the bare area tip is the spawn list alone: %s" % bare[CompanionAsk.TOPIC_THIS_AREA])
	for id in [CompanionAsk.TOPIC_WHERE_NEXT, CompanionAsk.TOPIC_THIS_AREA, CompanionAsk.TOPIC_ENEMIES]:
		assert_lt(str(bare[id]).length(), str(dressed[id]).length(), "%s: bare is shorter than dressed: %s / %s" % [id, bare[id], dressed[id]])
	assert_true(str(dressed[CompanionAsk.TOPIC_THIS_AREA]).ends_with(str(bare[CompanionAsk.TOPIC_THIS_AREA])), "the area facts are unchanged")
	assert_true(str(dressed[CompanionAsk.TOPIC_ENEMIES]).ends_with(str(bare[CompanionAsk.TOPIC_ENEMIES])), "the enemy facts are unchanged")
