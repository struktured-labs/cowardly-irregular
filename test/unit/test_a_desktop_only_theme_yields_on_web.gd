extends GutTest

## A theme kept off the web pck (manifest `desktop_only`) must hand its fight back to the bed it
## replaced. monsters.json `music_track` outranks every derived key, and music_is_available()
## answers TRUE for any absent boss*/battle_* id (the procedural-arm rule), so without this the
## web fight played the procedural chiptune instead of the .860 bed. The file's absence is
## simulated by repointing the manifest entry, which is exactly what the web export leaves behind.

const BATTLE_SCENE_SCRIPT := "res://src/battle/BattleScene.gd"
const MONSTER := "fire_dragon"
const THEME := "boss_dragon_fire"
const ABSENT := "res://assets/audio/music/__not_in_this_build__.ogg"

var _saved_file: String = ""


func before_each() -> void:
	SoundManager._load_music_manifest()
	_saved_file = str(SoundManager._music_manifest.get(THEME, {}).get("file", ""))


func after_each() -> void:
	if _saved_file != "" and SoundManager._music_manifest.has(THEME):
		SoundManager._music_manifest[THEME]["file"] = _saved_file


func _resolver() -> Node:
	var scene: Node = load(BATTLE_SCENE_SCRIPT).new()
	scene._enemy_spawner = BattleEnemySpawner.new(scene)
	return scene


func _drop_file() -> void:
	SoundManager._music_manifest[THEME]["file"] = ABSENT


func test_the_file_check_reads_the_file_not_the_prefix() -> void:
	assert_ne(_saved_file, "", "CONTROL: %s has a manifest file" % THEME)
	assert_true(SoundManager.music_file_in_build(THEME), "CONTROL: the real file is in this build")
	assert_false(SoundManager.music_file_in_build("boss_no_such_theme_zz"), "an id with no manifest file is not in the build")
	_drop_file()
	assert_false(SoundManager.music_file_in_build(THEME), "with its file gone the theme is not in this build")
	assert_true(SoundManager.music_is_available(THEME),
		"PREMISE: the old check still says available for a boss* id, which is why the fight got the procedural arm")


func test_a_present_theme_is_still_declared() -> void:
	var scene := _resolver()
	assert_eq(scene._declared_music_track(MONSTER), THEME, "CONTROL: with its file present the dragon declares its own theme")
	scene.free()


func test_an_absent_theme_yields_to_the_derivation() -> void:
	var scene := _resolver()
	_drop_file()
	assert_eq(scene._declared_music_track(MONSTER), "",
		"%s's file is not in this build, so the fight must fall through to the bed it plays without a theme, not the procedural arm" % THEME)
	scene.free()


func _flagged(tracks: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id in tracks:
		if tracks[id] is Dictionary and (tracks[id] as Dictionary).get("desktop_only", false) == true:
			out.append(str(id))
	return out


## struktured 2026-12-18: web quality may be lower, but "the amount of content stays same as desktop".
func test_web_ships_every_track_desktop_ships() -> void:
	assert_eq(_flagged({"a": {"desktop_only": true}, "b": {}}), ["a"] as Array[String], "CONTROL: the scan sees a flag")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/music_manifest.json"))
	var tracks: Dictionary = (parsed as Dictionary).get("tracks", {})
	assert_gt(tracks.size(), 100, "CONTROL: the manifest was read")
	assert_eq(_flagged(tracks), [] as Array[String],
		"these tracks would be missing from the web build; lower the web bitrate before dropping content")
