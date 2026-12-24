extends GutTest

## The four World 1 Masterites opened their own scene with the hooded stranger's face and changed into themselves a line later; the demo's Lawn Guy wore it too (2026-12-23).

const DIR := "res://data/cutscenes"
const STRANGER := "mysterious"


## "world|speaker" -> {portrait: [scene ids]}
func _faces() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/" + f))
			if d is Dictionary:
				_collect(d.get("steps", []), "%d|" % int(d.get("world", 0)), f.get_basename(), out)
	return out


func _collect(v: Variant, world: String, scene: String, out: Dictionary) -> void:
	if v is Array:
		for x in v:
			_collect(x, world, scene, out)
	elif v is Dictionary:
		if v.has("text") and str(v.get("speaker", "")) != "":
			var who: Dictionary = out.get_or_add(world + str(v["speaker"]), {})
			(who.get_or_add(str(v.get("portrait", "")), []) as Array).append(scene)
		for x in v.values():
			_collect(x, world, scene, out)


func test_nobody_with_a_face_of_their_own_speaks_as_a_stranger() -> void:
	var faces := _faces()
	assert_gt(faces.size(), 80, "CONTROL: the speakers were read")
	var strangers := 0
	for who in faces:
		if not faces[who].has(STRANGER):
			continue
		strangers += 1
		assert_eq(faces[who].size(), 1, "%s has a face, and still speaks as the hooded stranger in %s" % [who, faces[who][STRANGER]])
	assert_gt(strangers, 0, "CONTROL: someone is really meant to be a stranger")


func test_the_lawn_guy_is_the_one_who_mows_in_maple_heights() -> void:
	assert_eq(_faces()["2|Lawn Guy"].keys(), ["farmer"], "the straw hat he wears on the street")
	assert_true(FileAccess.get_file_as_string("res://src/maps/villages/MapleHeightsVillage.gd").contains("\"name\": \"Lawn Guy Randy\", \"archetype\": \"farmer\""), "CONTROL: Randy still wears it")
