extends GutTest

## struktured, 2026-12-23: "the sound it makes when the muse appears is distracting". The muse_cameo chime rang over every arrival. She now arrives with no sound of her own but her playing.

const SfxState := preload("res://test/unit/helpers/sfx_state.gd")
const ROW := {"frame_width": 128, "frame_height": 128, "fps": 6, "animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 3}}}

var _scene: Control = null
var _speed: float


func before_each() -> void:
	_speed = Engine.time_scale
	Engine.time_scale = BattleSpeed.DEFAULT_BATTLE_SPEED
	SfxState.release_streams()
	_scene = load("res://src/battle/BattleScene.gd").new()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.size = Vector2(1280, 720)
	get_node("/root/SoundManager")._sfx_cooldowns.clear()


func after_each() -> void:
	Engine.time_scale = _speed
	MuseCameo._frames = {}
	SfxState.release_streams()


func _loaded() -> Dictionary:
	var sm := get_node("/root/SoundManager")
	var out := {}
	for n in SfxState.sfx_players(sm):
		var p = sm.get(n)
		out[n] = "" if p == null or p.stream == null else str(p.stream.resource_path)
	return out


func _staged(on: bool) -> void:
	for id in MuseSystem.roster():
		var img := Image.create(512, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		MuseCameo._frames[id] = MuseCameo.cut(ImageTexture.create_from_image(img), ROW) if on else null


func test_the_probe_hears_a_cue() -> void:
	get_node("/root/SoundManager").play_battle("ability_song")
	assert_true(_loaded().values().any(func(p): return p.contains("ability_song")), "CONTROL: a cue shows up on an SFX voice")


func test_a_banner_alone_is_silent() -> void:
	_staged(false)
	var before := _loaded()
	for id in MuseSystem.roster():
		_scene._on_muse_answered(id, [])
	assert_eq(_loaded(), before, "no voice was given anything to play")


func test_a_muse_on_the_field_makes_no_chime() -> void:
	_staged(true)
	var before := _loaded()
	_scene._on_muse_answered("dolce", [])
	var on: Array = _scene.get_children().filter(func(c): return c is MuseCameo)
	assert_eq(on.size(), 1, "CONTROL: she is on the field")
	on[0].advance(MuseCameo.ARRIVE + 0.1)
	assert_eq(on[0].beat(on[0].t)[0], "play", "CONTROL: and has landed")
	var chimes: Array = _loaded().values().filter(func(p): return p.contains("muse_cameo"))
	assert_eq(chimes, [], "neither coming on nor landing rings the old chime")
	assert_eq(before.values().filter(func(p): return p.contains("muse_cameo")), [], "CONTROL: nor was it there before")
