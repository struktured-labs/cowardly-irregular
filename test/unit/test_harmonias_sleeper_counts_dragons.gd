extends GutTest

## Every dragon's own village noticed it fall, and Harmonia never did. Its sleeper now counts the beaten dragons instead of sheep.

const Harmonia := preload("res://src/maps/villages/HarmoniaVillage.gd")
var _kept: Dictionary


func before_each() -> void:
	_kept = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _kept


func _beat(n: int) -> void:
	var flags := {}
	for i in n:
		flags[Harmonia.DRAGON_FLAGS[i]] = true
	GameState.game_constants["dungeon_flags"] = flags


func test_the_count_follows_the_dragons() -> void:
	for n in 5:
		_beat(n)
		assert_eq(Harmonia.dragons_beaten(GameState), n, "%d beaten" % n)


func test_the_flags_are_the_caves_own() -> void:
	var caves := ["FireDragonCave", "IceDragonCave", "LightningDragonCave", "ShadowDragonCave"]
	for i in caves.size():
		var cave = load("res://src/maps/dungeons/%s.gd" % caves[i]).new()
		assert_eq(cave.boss_flag_key, Harmonia.DRAGON_FLAGS[i], caves[i])
		cave.free()


func test_the_sleeper_dreams_the_count() -> void:
	for n in [0, 2, 4]:
		_beat(n)
		var v: Node = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
		add_child(v)
		await get_tree().process_frame
		var lines: Array = []
		for npc in v.find_children("*", "", true, false):
			if "npc_name" in npc and npc.npc_name == "Zzz...":
				lines = npc.dialogue_lines
		assert_false(lines.is_empty(), "CONTROL: the sleeper was found")
		if n == 0:
			for c in Harmonia.SLEEPER_COUNTS:
				assert_false(lines.has(c), "no dragon dreamt before any is beaten")
		else:
			assert_true(lines.has(Harmonia.SLEEPER_COUNTS[n - 1]), "%d beaten: %s" % [n, Harmonia.SLEEPER_COUNTS[n - 1]])
		v.free()


## "Cluck Norris" was a man shouting about SEVENTEEN chickens, named after one of Aldwick's SEVEN hens (cowir-story 2026-12-29).
func test_aldwicks_neighbour_is_not_named_after_a_hen() -> void:
	var v: Node = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	add_child(v)
	await get_tree().process_frame
	var ned: Node = null
	for npc in v.find_children("*", "", true, false):
		assert_ne(str(npc.get("npc_name")), "Cluck Norris", "the hen keeps her own name")
		if str(npc.get("npc_name")) == "Excitable Ned":
			ned = npc
	assert_not_null(ned, "CONTROL: Ned stands in Harmonia")
	if ned != null:
		assert_true(ned.dialogue_lines.has("Aldwick says seven. I counted SEVENTEEN."), "the two counts explain each other")
		assert_eq(ned._resolve_archetype(), "young_man", "he keeps the look he had")
	v.free()
