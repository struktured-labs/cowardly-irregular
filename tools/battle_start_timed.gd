extends "res://src/battle/BattleScene.gd"
## BattleScene with a stopwatch on each part of its _ready, for tools/battle_frame_cost.gd --starts. Never used by the game.

var spent: Dictionary = {}


func _spend(label: String, since_usec: int) -> void:
	spent[label] = float(spent.get(label, 0.0)) + float(Time.get_ticks_usec() - since_usec) / 1000.0


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	super._ready()
	_spend("_ready, all of it", t0)


func _create_battle_background() -> void:
	var t0 := Time.get_ticks_usec()
	super._create_battle_background()
	_spend("backdrop", t0)


func _spawn_enemies() -> void:
	var t0 := Time.get_ticks_usec()
	super._spawn_enemies()
	_spend("spawn enemies (data)", t0)


func _create_battle_sprites() -> void:
	var t0 := Time.get_ticks_usec()
	super._create_battle_sprites()
	_spend("battle sprites", t0)


func _create_dialogue_system() -> void:
	var t0 := Time.get_ticks_usec()
	super._create_dialogue_system()
	_spend("dialogue panel", t0)


func _build_input_hint_bar() -> void:
	var t0 := Time.get_ticks_usec()
	super._build_input_hint_bar()
	_spend("hint bar", t0)


func _start_test_battle() -> void:
	var t0 := Time.get_ticks_usec()
	super._start_test_battle()
	_spend("start battle (sprites, enemies and the first turn)", t0)
