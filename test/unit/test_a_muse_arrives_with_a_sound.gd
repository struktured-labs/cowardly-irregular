extends GutTest

## A Muse appearing (#502, a Bard's petition or a music cameo) drew its banner in silence.
## It now plays muse_cameo on the flourish voice, so it cannot cut the song cue that summoned it.

const SfxState := preload("res://test/unit/helpers/sfx_state.gd")
const CUE := "muse_cameo"

var _scene: Control = null


func _sm() -> Node:
	return get_node_or_null("/root/SoundManager")


func before_each() -> void:
	for id in MuseSystem.roster():
		MuseCameo._frames[id] = null  # the banner alone; with a sheet the cue waits for her landing (test_a_muse_takes_the_stage)
	SfxState.release_streams()
	_scene = load("res://src/battle/BattleScene.gd").new()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.size = Vector2(1280, 720)
	var sm := _sm()
	if sm != null:
		sm._sfx_cooldowns.clear()


func after_each() -> void:
	MuseCameo._frames = {}
	SfxState.release_streams()


func _first_muse() -> String:
	var ids: Array = MuseSystem.roster().keys()
	assert_gt(ids.size(), 0, "CONTROL: the Muse roster is not empty")
	return str(ids[0]) if ids.size() > 0 else ""


func _path(player) -> String:
	if player == null or player.stream == null:
		return ""
	return str(player.stream.resource_path)


func test_a_muse_appearing_plays_its_cue_on_the_flourish_voice() -> void:
	var sm := _sm()
	assert_not_null(sm, "CONTROL: SoundManager autoload is present")
	if sm == null:
		return
	assert_true(sm._sfx_manifest.has(CUE), "CONTROL: %s is in the SFX manifest" % CUE)
	assert_eq(_path(sm._flourish_player), "", "CONTROL: the flourish voice starts empty, so a hit below is this banner's")
	var id := _first_muse()
	_scene._on_muse_answered(id, [])
	assert_string_contains(_path(sm._flourish_player), CUE, "%s appeared without a sound: the flourish voice holds '%s'" % [id, _path(sm._flourish_player)])


func test_the_cue_touches_no_other_voice() -> void:
	## Derived over every SFX player: the song that summoned the Muse must keep sounding.
	var sm := _sm()
	if sm == null:
		return
	sm.play_battle("ability_song")
	var names: Array = SfxState.sfx_players(sm)
	assert_gt(names.size(), 5, "CONTROL: the SFX voices were found (%d)" % names.size())
	var before := {}
	for n in names:
		if n != "_flourish_player":
			before[n] = _path(sm.get(n))
	assert_string_contains(str(before.get("_battle_player", "")), "ability_song", "CONTROL: the song cue loaded on the battle voice")
	_scene._on_muse_answered(_first_muse(), [])
	var cut: Array = []
	for n in before:
		if _path(sm.get(n)) != before[n]:
			cut.append("%s: %s -> %s" % [n, before[n], _path(sm.get(n))])
	assert_eq(cut, [], "the Muse cue replaced another voice's stream: %s" % [cut])
	assert_string_contains(_path(sm._flourish_player), CUE, "CONTROL: the cue did play, on its own voice")


func test_an_unknown_muse_plays_nothing() -> void:
	var sm := _sm()
	if sm == null:
		return
	_scene._on_muse_answered("no_such_muse", [])
	assert_eq(_path(sm._flourish_player), "", "a Muse id with no roster entry still played a cue")
