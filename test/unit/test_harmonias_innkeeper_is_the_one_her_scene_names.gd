extends GutTest
## Harmonia's inn desk was staffed by "Mira" (the generic W1 keeper, a man's sprite) while the village scene introduces Marta as the Sleepy Slime's keeper.

const INN_PATH := "res://src/maps/interiors/InnInterior.gd"
const SCENE_PATH := "res://data/cutscenes/world1_harmonia_npcs.json"
const HARMONIA := "harmonia_village"
const INN_WORD := "Sleepy Slime"


class HarmoniaInn extends "res://src/maps/interiors/InnInterior.gd":
	func _origin_map_id() -> String:
		return "harmonia_village"


func _scene_keepers() -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SCENE_PATH))
	var out: Array = []
	_walk(d, out)
	return out


func _walk(o, out: Array) -> void:
	if o is Dictionary:
		var who := str(o.get("speaker", ""))
		if who != "" and who != "Narrator" and INN_WORD in str(o.get("text", "")) and not out.has(who):
			out.append(who)
		for v in o.values():
			_walk(v, out)
	elif o is Array:
		for v in o:
			_walk(v, out)


func test_the_desk_keeper_is_the_one_the_village_scene_names() -> void:
	var keepers := _scene_keepers()
	assert_eq(keepers.size(), 1, "exactly one non-narrator speaks of the %s in %s: %s" % [INN_WORD, SCENE_PATH, keepers])
	var inn = load(INN_PATH).new()
	autofree(inn)
	var keeper: Dictionary = inn._innkeeper_for(HARMONIA)
	assert_eq(str(keeper.get("name", "")), str(keepers[0]) if keepers.size() == 1 else "<none>", "Harmonia's desk keeper must be the scene's Sleepy Slime keeper")
	assert_ne(str(inn._innkeeper_for("")["name"]), str(keeper.get("name", "")), "CONTROL: with no village the world's own keeper stands, so the override is what moved the name")
	for l in inn._keeper_lines_for(HARMONIA, keeper):
		assert_true(str(l).begins_with(str(keeper["name"]) + ": "), "a desk line speaks under another name: %s" % l)


func test_the_desk_keeper_walks_on_her_own_sheet() -> void:
	var inn := HarmoniaInn.new()
	autofree(inn)
	inn._setup_npcs()
	var keeper_name := str(inn._innkeeper()["name"])
	var found: Node = null
	for child in inn.npcs.get_children():
		if str(child.get("npc_name")) == keeper_name:
			found = child
	assert_not_null(found, "no desk NPC named %s was built" % keeper_name)
	if found:
		var sheet := str(InnDialogue.keeper_override(HARMONIA).get("sprite", ""))
		assert_ne(sheet, "", "Harmonia names no sheet for its keeper")
		assert_eq(str(found.get("sprite_archetype")), sheet, "the desk keeper borrows the generic innkeeper's body")


func test_a_village_that_names_its_keeper_authors_what_she_says() -> void:
	# A named keeper with no authored lines would fall back to lines prefixed with the world keeper's name.
	var named := 0
	for key in InnDialogue.village_keys():
		var over: Dictionary = InnDialogue.keeper_override(str(key))
		if over.is_empty():
			continue
		named += 1
		var lines: Dictionary = InnDialogue.lines_for(str(key))
		for kind in InnDialogue.AMBIENT_KINDS:
			assert_ne(str(lines.get(kind, "")), "", "%s names its keeper but authors no '%s'" % [key, kind])
		if over.has("sprite"):
			var path := "res://assets/sprites/npcs/%s/overworld.png" % over["sprite"]
			assert_true(ResourceLoader.exists(path), "%s's keeper sheet is missing: %s" % [key, path])
	assert_gt(named, 0, "no village names its keeper; a parse or key slip would pass vacuously")
