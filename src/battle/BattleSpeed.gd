extends RefCounted
class_name BattleSpeed

## Battle speed settings. Labels are engine*4, so engine 0.25 reads "1x".
## struktured 2026-10-30 (overriding his 2026-07-11 ruling that 1x is the default): "2x I find a bit
## hard to see animations but 1x feels too slow" — so a 1.5x rung exists and IS the default.
## struktured 2026-11-15: "add the rung for now" -- 2.5x between 2x and 4x, the doubling he plays across (speed_scale_v5).
const BATTLE_SPEEDS: Array[float] = [0.25, 0.375, 0.5, 0.625, 1.0, 2.0, 4.0, 8.0, 16.0]
const BATTLE_SPEED_LABELS: Array[String] = ["1x", "1.5x", "2x", "2.5x", "4x", "8x", "16x", "32x", "64x"]
const DEFAULT_BATTLE_SPEED_INDEX: int = 1
const DEFAULT_BATTLE_SPEED: float = 0.375
## The ladder before the 1.5x rung, for reading a battle_speed_index saved before speed_scale_v4.
const LEGACY_V3_BATTLE_SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
## The ladder before the 2.5x rung, for reading a battle_speed_index saved before speed_scale_v5.
const LEGACY_V4_BATTLE_SPEEDS: Array[float] = [0.25, 0.375, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
## The chosen rung; persists across battles. Settings and saves read it at boot, so it lives outside BattleScene.
static var index: int = DEFAULT_BATTLE_SPEED_INDEX


const FIELD_SPEED_ACTION := "cycle_battle_speed"


## The field menu edits the same rung as Settings and the next battle.
## Keep BattleScene out of the field and title screen load path.
static func set_battle_speed_index(rung: int, persist: bool = true) -> void:
	index = clampi(rung, 0, BATTLE_SPEEDS.size() - 1)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var state := tree.root.get_node_or_null("GameState")
	if state:
		state.default_battle_speed = BATTLE_SPEEDS[index]
	var saves := tree.root.get_node_or_null("SaveSystem")
	if persist and saves:
		saves.save_settings()


static func cycle_battle_speed(delta: int, wrap: bool, persist: bool) -> int:
	var next := wrapi(index + delta, 0, BATTLE_SPEEDS.size()) if wrap else clampi(index + delta, 0, BATTLE_SPEEDS.size() - 1)
	if next != index:
		set_battle_speed_index(next, persist)
	return index


static func battle_speed_label() -> String:
	return BATTLE_SPEED_LABELS[index]


static func field_speed_toast_text() -> String:
	return "Battle Speed: %s" % battle_speed_label()


static func is_field_speed_key_event(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and (
			event.keycode == KEY_QUOTELEFT or event.physical_keycode == KEY_QUOTELEFT)
