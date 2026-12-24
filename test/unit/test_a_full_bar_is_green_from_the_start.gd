extends GutTest
## An enemy's bar was born red and turned green at the first UI update, which waits for the opening line: a healthy boss talked over a bar that read "almost dead"
## (seen in cowir-sprites' battle shots, 2026-12-23).

const BattleScene := preload("res://src/battle/BattleScene.gd")


func _bar(hp: int, max_hp: int) -> Color:
	var scene = BattleScene.new()
	autofree(scene)
	var foe := Combatant.new()
	add_child_autofree(foe)
	foe.initialize({"name": "Cursed Armor", "max_hp": max_hp, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	foe.current_hp = hp
	var sprite := AnimatedSprite2D.new()
	add_child_autofree(sprite)
	scene._create_enemy_hp_bar(foe, sprite)
	return (scene._enemy_hp_bars[foe]["bar_fill"] as ColorRect).color


func test_a_new_bar_says_how_the_enemy_is() -> void:
	assert_eq(_bar(100, 100), AccessibilityPalette.hp_high(), "a healthy enemy's bar, before any update")
	assert_eq(_bar(40, 100), AccessibilityPalette.hp_mid(), "one who joins hurt")
	assert_eq(_bar(10, 100), AccessibilityPalette.hp_low(), "one who joins nearly down")
	assert_ne(AccessibilityPalette.hp_high(), AccessibilityPalette.hp_low(), "CONTROL: the palette tells them apart")
