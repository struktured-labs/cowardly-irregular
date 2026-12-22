extends "res://src/battle/BattleScene.gd"
## BattleScene with a stopwatch on each part of its _ready, for tools/battle_frame_cost.gd --starts. Never used by the game.

var spent: Dictionary = {}


func _clock(label: String, work: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	work.call()
	spent[label] = float(spent.get(label, 0.0)) + float(Time.get_ticks_usec() - t0) / 1000.0


func _ready() -> void:
	_clock("_ready, all of it", func(): super._ready())


func _create_battle_background() -> void:
	_clock("backdrop", func(): super._create_battle_background())


func _spawn_enemies() -> void:
	_clock("spawn enemies (data)", func(): super._spawn_enemies())


func _create_battle_sprites() -> void:
	_clock("battle sprites", func(): super._create_battle_sprites())


func _create_dialogue_system() -> void:
	_clock("dialogue panel", func(): super._create_dialogue_system())


func _build_input_hint_bar() -> void:
	_clock("hint bar", func(): super._build_input_hint_bar())


func _start_test_battle() -> void:
	_clock("start battle (sprites, enemies and the first turn)", func(): super._start_test_battle())
