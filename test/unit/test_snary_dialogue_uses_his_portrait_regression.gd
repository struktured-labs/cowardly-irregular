extends GutTest

## After #505, Prince Snary has a dragon-goblin bust at portraits/prince_snary.png
## (CompanionData.PORTRAIT). His authored join and party-chat lines still asked
## for portrait "goblin", so the dialogue box showed the regular goblin monster
## face (the monster-sheet bust rung). Found 2026-12-05 on moonshot.

const Dialogue := preload("res://src/cutscene/CutsceneDialogue.gd")

const SNARY_CUTSCENES := [
	"res://data/cutscenes/world1_companion_join.json",
	"res://data/cutscenes/world1_chat_companion_stitches.json",
	"res://data/cutscenes/world1_chat_companion_loyal.json",
]

var _art: Node = null


func before_all() -> void:
	_art = Dialogue.new()


func after_all() -> void:
	if _art:
		_art.free()


func test_snary_portrait_keys_load_his_bust_not_the_goblin() -> void:
	var want := CompanionData.PORTRAIT
	assert_true(ResourceLoader.exists(want), "CONTROL: his portrait file is on disk (%s)" % want)
	for key in ["prince_snary", "snary", "cinderhorn"]:
		assert_eq(str(Dialogue.PORTRAIT_SPRITES.get(key, "")), want,
			"portrait key '%s' must point at his bust" % key)
		var face: Texture2D = _art.portrait_texture(key)
		assert_not_null(face, "key '%s' must resolve to a texture" % key)
		assert_eq(face.resource_path, want,
			"key '%s' showed %s, not his bust" % [key, face.resource_path if face else "nothing"])
		assert_false(face is ImageTexture, "key '%s' must be the authored PNG, not a drawn face" % key)
		assert_false("goblin" in face.resource_path.get_file(),
			"key '%s' must not be the regular goblin face (%s)" % [key, face.resource_path])


func test_a_snary_speaker_uses_his_bust_even_when_the_line_says_goblin() -> void:
	var want := CompanionData.PORTRAIT
	for speaker in ["Snary", "Prince Snary", "prince_snary", "Cinderhorn"]:
		var key := Dialogue.resolve_portrait_type(speaker, "goblin", "enemy")
		assert_eq(key, CompanionData.ID, "speaker '%s' must resolve to his portrait id, got '%s'" % [speaker, key])
		var face: Texture2D = _art.portrait_texture(key)
		assert_not_null(face, "speaker '%s' must resolve to a texture" % speaker)
		assert_eq(face.resource_path, want,
			"speaker '%s' showed %s, not his bust" % [speaker, face.resource_path if face else "nothing"])


## Swapping in his face must not drop the line's authored mood: every other speaker keeps "_angry".
func test_a_snary_line_keeps_its_authored_expression() -> void:
	assert_gt(Dialogue.EXPRESSION_TINTS.size(), 3, "CONTROL: the expression table is read")
	for expr in Dialogue.EXPRESSION_TINTS.keys():
		for authored in ["goblin_" + str(expr), CompanionData.ID + "_" + str(expr)]:
			var key := Dialogue.resolve_portrait_type("Snary", authored, "enemy")
			assert_eq(key, CompanionData.ID + "_" + str(expr), "'%s' on a Snary line must keep its mood, got '%s'" % [authored, key])
	assert_eq(Dialogue.resolve_portrait_type("Snary", "goblin", "enemy"), CompanionData.ID, "CONTROL: no suffix, plain face")
	assert_eq(Dialogue.resolve_portrait_type("Fighter", "fighter_angry", "fighter"), "fighter_angry", "CONTROL: other speakers are untouched")



## Battle dialogue has no tint, so it must strip the mood before it looks up a face, or a "_angry" line loses his bust.
func test_battle_dialogue_finds_his_face_under_a_mood() -> void:
	var key := Dialogue.resolve_portrait_type("Snary", "goblin_angry", "enemy")
	assert_eq(BattleDialogue.face_key(key), CompanionData.ID, "battle must load his face for '%s'" % key)
	assert_eq(BattleDialogue.face_key("fighter_sad"), "fighter", "a party mood strips the same way")
	assert_eq(BattleDialogue.face_key("prince_snary"), "prince_snary", "CONTROL: a key with no mood is left whole")


func test_a_goblin_speaker_keeps_the_goblin_face() -> void:
	assert_eq(Dialogue.resolve_portrait_type("Goblin", "goblin", "villager"), "goblin")
	assert_eq(Dialogue.resolve_portrait_type("Grut", "goblin", "goblin"), "goblin")
	var face: Texture2D = _art.portrait_texture("goblin")
	assert_not_null(face, "CONTROL: the goblin still has a face")
	assert_ne(face.resource_path if face.resource_path != "" else _atlas_path(face), CompanionData.PORTRAIT,
		"a regular goblin must not wear Snary's bust")
	var path := _atlas_path(face)
	assert_string_contains(path, "goblin", "a goblin speaker must keep the goblin face, got %s" % path)


func test_authored_snary_lines_resolve_to_his_bust() -> void:
	var want := CompanionData.PORTRAIT
	var seen := 0
	var bad: Array = []
	for path in SNARY_CUTSCENES:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		_collect_snary_faces(parsed, path.get_file(), want, bad)
		seen += _count_snary_lines(parsed)
	assert_gte(seen, 16, "CONTROL: the three Snary cutscenes still have his lines (%d)" % seen)
	assert_eq(bad, [], "a Snary line resolved to the wrong face: %s" % str(bad))


func _collect_snary_faces(obj, where: String, want: String, bad: Array) -> void:
	if obj is Dictionary:
		var speaker := str(obj.get("speaker", ""))
		if Dialogue.is_snary_speaker(speaker):
			var key := Dialogue.resolve_portrait_type(speaker, str(obj.get("portrait", "")), str(obj.get("theme", "")))
			var face: Texture2D = _art.portrait_texture(key)
			var got := face.resource_path if face else "nothing"
			if got != want:
				bad.append("%s speaker='%s' portrait='%s' -> %s" % [where, speaker, obj.get("portrait", ""), got.get_file() if got != "nothing" else got])
		for v in obj.values():
			_collect_snary_faces(v, where, want, bad)
	elif obj is Array:
		for v in obj:
			_collect_snary_faces(v, where, want, bad)


func _count_snary_lines(obj) -> int:
	var n := 0
	if obj is Dictionary:
		if Dialogue.is_snary_speaker(str(obj.get("speaker", ""))):
			n += 1
		for v in obj.values():
			n += _count_snary_lines(v)
	elif obj is Array:
		for v in obj:
			n += _count_snary_lines(v)
	return n


func _atlas_path(tex: Texture2D) -> String:
	if tex == null:
		return ""
	if tex.resource_path != "":
		return tex.resource_path
	if tex is AtlasTexture:
		var atlas: Texture2D = (tex as AtlasTexture).atlas
		return atlas.resource_path if atlas else ""
	return ""
