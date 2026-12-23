extends GutTest

## Lightning, glitch, weather and danger tints sat at alpha 0 over the whole screen. Godot culls by modulate, not by a rect's colour, so every overworld blended each of them every frame to show nothing.

const SCREEN := Vector2(1280, 720)
## world number -> its scene, and whether a tint must be found there (W6 has no weather by design)
const WORLDS := {
	"res://src/exploration/OverworldScene.gd": 1,
	"res://src/exploration/SuburbanOverworld.gd": 2,
	"res://src/exploration/SteampunkOverworld.gd": 3,
	"res://src/exploration/IndustrialOverworld.gd": 4,
	"res://src/exploration/FuturisticOverworld.gd": 5,
	"res://src/exploration/AbstractOverworld.gd": 6,
	"res://src/maps/villages/HarmoniaVillage.gd": 1,
}

var _constants: Dictionary
var _world: int
var _weather: Array
var _flashes: bool


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	_world = GameState.current_world
	_weather = [GameState.weather_condition, GameState.weather_timer, GameState._weather_world]
	_flashes = GameState.reduce_flashes
	GameState.reduce_flashes = false


func after_each() -> void:
	GameState.game_constants = _constants
	GameState.current_world = _world
	GameState.weather_condition = _weather[0]
	GameState.weather_timer = _weather[1]
	GameState._weather_world = _weather[2]
	GameState.reduce_flashes = _flashes
	Mode7Overlay.is_active = false


func _place(path: String) -> Node:
	GameState.current_world = WORLDS[path]
	GameState.set_weather("clear", 999.0)
	var vp := SubViewport.new()
	vp.size = Vector2i(SCREEN)
	add_child_autofree(vp)
	var scene: Node = load(path).new()
	vp.add_child(scene)
	return scene


## Every plain rect that covers the screen and whose colour nobody can see.
func _unseen_tints(scene: Node) -> Array:
	var out: Array = []
	for n in scene.find_children("*", "ColorRect", true, false):
		var rect := n as ColorRect
		if rect.material == null and rect.color.a <= ScreenTint.UNSEEN_ALPHA and rect.size.x >= SCREEN.x and rect.size.y >= SCREEN.y:
			out.append(rect)
	return out


func test_no_world_paints_a_tint_nobody_can_see() -> void:
	for path in WORLDS:
		var scene := _place(path)
		for i in 3:
			await get_tree().process_frame
		var unseen := _unseen_tints(scene)
		if WORLDS[path] != 6:
			assert_gt(unseen.size(), 1, "CONTROL: %s has tints waiting at alpha 0" % path.get_file())
		for rect in unseen:
			assert_false(rect.is_visible_in_tree(), "%s paints %s over the whole screen at alpha 0" % [path.get_file(), rect.name])


func test_a_storm_still_flashes_then_stops_painting() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var w := WeatherSystem.new()
	host.add_child(w)
	w.setup(host, host, "medieval")
	GameState.set_weather("storm", 999.0)
	w.process(0.05)
	assert_false(w._lightning_flash.visible, "CONTROL: no lightning yet")
	w._lightning_timer = 0.0
	w.process(0.05)
	assert_true(w._lightning_flash.visible, "lightning lights the screen")
	assert_true(w._overlay.visible, "the storm darkens the field")
	w._lightning_flash.color.a = 0.0
	w.process(0.05)
	assert_false(w._lightning_flash.visible, "a finished flash is not painted")


func test_the_danger_glow_comes_and_goes() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var player := Node2D.new()
	host.add_child(player)
	var zone := DangerZone.new()
	host.add_child(zone)
	zone.setup(host, player, [Vector2.ZERO] as Array[Vector2])
	assert_false(zone._vignette.visible, "no glow before the first frame")
	for i in 20:
		zone.process(0.05)
	assert_true(zone._vignette.visible, "the glow shows beside a boss")
	player.position = Vector2(5000, 0)
	for i in 60:
		zone.process(0.05)
	assert_false(zone._vignette.visible, "and is not painted once it has faded")


func test_the_world_5_glitch_still_flashes() -> void:
	var scene := _place("res://src/exploration/FuturisticOverworld.gd")
	scene.set_process(false)
	scene._glitch_phase = 0
	scene._glitch_timer = scene._glitch_interval
	scene._process(0.001)
	assert_true(scene._glitch_overlay.visible, "the glitch lights the screen")
	for step in 3:
		scene._process(0.07)
	assert_eq(scene._glitch_phase, 0, "CONTROL: the glitch ran out")
	assert_false(scene._glitch_overlay.visible, "a finished glitch is not painted")
