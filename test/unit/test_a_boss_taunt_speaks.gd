extends GutTest

## A boss's phase taunt, automation line and steal line reached the player only as a bubble while the charge bark beside them spoke
## its recording. A taunt now asks the same voice gate, before its bubble (a live bubble blocks the voice) (sfx, 2026-11-30).


## BattleScene with the bubble captured and the voice gate recorded (it says no, so nothing plays in a unit test).
class ProbeScene extends "res://src/battle/BattleScene.gd":
	var asked: Array = []
	var bubbles: Array = []
	func _boss_bark_allowed() -> bool:
		asked.append(bubbles.size())
		return false
	func _spawn_quip_bubble(_sprite: Node2D, _speaker_name: String, line: String, _border_color: Color = Color(1.0, 0.85, 0.2), _hold_time: float = 1.5, _audio_key: String = "", _voice_stream: AudioStream = null) -> void:
		bubbles.append(line)


func _scene() -> Array:
	var scene = ProbeScene.new()
	var boss := Combatant.new()
	autofree(boss)
	boss.combatant_name = "Pyrroth, the Ember Wyrm"
	var sprite := AnimatedSprite2D.new()
	autofree(sprite)
	scene.test_enemies.assign([boss])
	scene.enemy_sprite_nodes.assign([sprite])
	return [scene, boss]


func test_a_taunt_asks_for_its_voice_before_its_bubble() -> void:
	var p := _scene()
	var scene = p[0]
	scene._on_boss_taunt(p[1], "Pyrroth: 'Stand in the heat.'")
	assert_eq(scene.bubbles, ["Stand in the heat."], "CONTROL: the taunt still shows its bubble, even when the voice is refused")
	assert_eq(scene.asked, [0], "the taunt must ask the voice gate once, BEFORE its bubble exists (a live bubble blocks the voice)")
	scene.free()


func test_turbo_shows_and_says_nothing() -> void:
	var p := _scene()
	var scene = p[0]
	scene.turbo_mode = true
	scene._on_boss_taunt(p[1], "Pyrroth: 'Stand in the heat.'")
	assert_eq(scene.bubbles.size() + scene.asked.size(), 0, "turbo must stay silent and bubble-free, as before")
	scene.free()


func test_the_charge_bark_still_asks_the_same_gate() -> void:
	var p := _scene()
	var scene = p[0]
	scene._on_boss_cadence_bark(p[1], "Pyrroth: 'Breathe in.'")
	assert_eq(scene.asked.size(), 1, "the cadence bark must go through the one voice gate")
	assert_eq(scene.bubbles.size(), 0, "a cadence bark draws no bubble of its own (boss_taunt does)")
	scene.free()
