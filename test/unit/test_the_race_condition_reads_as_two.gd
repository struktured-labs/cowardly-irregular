extends GutTest

## cowir-sprites 2026-11-30: the Race Condition is "two processes" in every line, and walked Node Prime as ONE ordinary villager.
## struktured "you decide" (main 29394): a figure that reads as two. The face guard cannot see it: its crawl never sets chapter 2.

const NPC_ID := "race_condition_pair"
const CH2 := "cutscene_flag_world5_chapter2_complete"
const LEDGER := "res://data/npc_face_body_ledger.json"
const MANIFEST := "res://data/sprite_manifest.json"
const Dialogue := preload("res://src/cutscene/CutsceneDialogue.gd")

var _held: Dictionary = {}


func before_each() -> void:
	_held = {"consts": GameState.game_constants.duplicate(true)}


func after_each() -> void:
	GameState.game_constants = _held["consts"]


func _pair_in_node_prime() -> Node:
	GameState.game_constants[CH2] = true
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node = load("res://src/maps/villages/NodePrimeVillage.gd").new()
	vp.add_child(v)
	await get_tree().process_frame
	for n in v.npcs.get_children():
		if n.has_method("get_npc_id") and n.get_npc_id() == NPC_ID:
			return n
	return null


## Opaque columns in the first cell of a sheet: one villager is ~19 px wide in a 48 px cell.
func _opaque_width(img: Image, cell: int) -> int:
	var cols := 0
	for x in cell:
		for y in cell:
			if img.get_pixel(x, y).a > 0.0:
				cols += 1
				break
	return cols


func _sheet(id: String) -> Image:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var e: Dictionary = m["overworld_npc_sheets"].get(id, {})
	return (load(str(e.get("path", ""))) as Texture2D).get_image() if e.has("path") else null


func test_the_pair_walks_on_a_sheet_twice_as_wide_as_the_villager_it_doubles() -> void:
	var pair: Node = await _pair_in_node_prime()
	assert_not_null(pair, "CONTROL: the pair stand in Node Prime after chapter 2")
	if pair == null:
		return
	var body := str(pair.get("_archetype_id"))
	assert_true(body.begins_with("race_condition"), "the pair must load their own doubled sheet, not a lone villager's (loaded '%s')" % body)
	var sheet: Image = pair.get("_archetype_sheet")
	var base: Image = _sheet(body.replace("race_condition", "young_man"))
	assert_not_null(sheet, "CONTROL: the loaded sheet is cached on the node")
	assert_not_null(base, "CONTROL: the villager the pair was drawn from is registered")
	if sheet == null or base == null:
		return
	var one := _opaque_width(base, 48)
	var two := _opaque_width(sheet, 48)
	assert_gt(one, 10, "CONTROL: one villager is a real figure, not an empty cell")
	assert_gt(two, int(one * 1.5), "two bodies side by side are half again as wide as one (%d vs %d)" % [two, one])


func test_the_pair_speak_with_a_face_reviewed_against_their_body() -> void:
	var pair: Node = await _pair_in_node_prime()
	assert_not_null(pair, "CONTROL: the pair stand in Node Prime after chapter 2")
	if pair == null:
		return
	var face := str(pair._portrait_key())
	assert_true(Dialogue.PORTRAIT_SPRITES.has(face), "the pair's face '%s' is a drawn portrait, not the procedural fallback" % face)
	var key := "%s|race_condition" % face
	var ledger: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEDGER))
	assert_true(ledger.has(key), "the face was reviewed against the doubled body (ledger row %s)" % key)
	var row: Dictionary = ledger.get(key, {})
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	assert_eq(str(row.get("verdict", "")), "match", "the review judged them the same person")
	assert_eq(str(row.get("face_sha256", "")), FileAccess.get_sha256(str(Dialogue.PORTRAIT_SPRITES[face])), "the reviewed face is the face on disk")
	assert_eq(str(row.get("body_sha256", "")), FileAccess.get_sha256(str(m["overworld_npc_sheets"]["race_condition"]["path"])), "the reviewed body is the sheet on disk")
