extends GutTest

## At 200% text with a full party the battle strip said "Tip: You have 1 AP! Press W to que…" (cowir-battle's pictures, 2026-12-27).
## A tip that does not fit now says its short form; the full log keeps the long one.

const BATTLE := "res://src/battle/BattleScene.gd"
const Stage := preload("res://src/battle/BattleScene.gd")
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
## The strip's text room at 200% beside five heroes: 212 to 940, less its margins.
const NARROWEST := 708.0

var _scene: Control
var _saved_scale: float
var _was: Dictionary
var _won: int
var _guard: RefCounted = null


func before_each() -> void:
	_guard = BattleState.new()  # the scene opens a real fight
	_guard.snapshot()
	_saved_scale = float(GameState.text_size_scale)
	_was = GameState.game_constants.duplicate()
	_won = GameState.battles_won
	GameState.text_size_scale = 1.0
	_scene = load("res://src/battle/BattleScene.tscn").instantiate()
	_scene.managed_by_game_loop = true
	add_child(_scene)
	await get_tree().process_frame
	await get_tree().process_frame
	for k in GameState.game_constants.keys():
		if str(k).begins_with(Stage.LOG_TIP_KEY):
			GameState.game_constants.erase(k)
	GameState.battles_won = 0
	_strip().is_choosing = func() -> bool: return true
	_strip()._events.clear()


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	GameState.battles_won = _won
	for k in GameState.game_constants.keys():
		if str(k).begins_with(Stage.LOG_TIP_KEY) and not _was.has(k):
			GameState.game_constants.erase(k)
	for k in _was:
		GameState.game_constants[k] = _was[k]
	if _scene != null and is_instance_valid(_scene):
		_scene.free()  # before the restore: a scene still leaving can dirty the autoload again
	_scene = null
	if _guard != null:
		_guard.restore()


func _strip() -> BattleLogStrip:
	return _scene._log_strip


func test_the_short_words_show_only_when_the_long_ones_do_not_fit() -> void:
	var long := "Press Tab or F6 to enable Autobattle for all characters!"
	_scene._show_hint("autobattle", long, "Tab or F6: Autobattle for all.")
	_strip().refresh()
	assert_eq(_strip().shown_lines(), ["Tip: " + long], "at 100% the whole tip fits and shows")
	GameState.text_size_scale = 2.0
	_scene._fit_input_hint_bar()
	_strip().refresh()
	assert_eq(_strip().shown_lines(), ["Tip: Tab or F6: Autobattle for all."], "at 200% it is said shorter, not cut")
	assert_true("\n".join(_scene._log_history).contains(long), "the full log keeps every word")


func test_a_tip_with_no_short_form_is_still_cut() -> void:
	GameState.text_size_scale = 2.0
	_scene._fit_input_hint_bar()
	_scene._show_hint("speed_toggle", "a tip nobody has written any shorter words for, which goes on far past the end of the strip")
	_strip().refresh()
	assert_eq(_strip().shown_lines().size(), 1, "CONTROL: one line shows")
	assert_true(str(_strip().shown_lines().back()).ends_with("…"), "and it is cut as before")


## The short words of every tip the scene gives, with the longest names filled in.
func _short_words() -> Dictionary:
	var out: Dictionary = {}
	var words := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var src := FileAccess.get_file_as_string(BATTLE)
	for m in RegEx.create_from_string("(?m)^\\t+_show_hint\\(\"(\\w+)\"[^\\n]*(?:\\n\\t+(?:%|\\w+Manager\\.|\")[^\\n]*)*").search_all(src):
		var said: Array = []
		for w in words.search_all(m.get_string()):
			if w.get_string(1).contains(" "):
				said.append(w.get_string(1))
		var last: String = str(said.back()) if said.size() >= 2 else ""
		out["%s@%d" % [m.get_string(1), m.get_start()]] = last.replace("%s", "Lightning").replace("%d", "4")
	return out


func test_every_tip_has_short_words_that_fit_at_the_largest_text() -> void:
	var tips := _short_words()
	assert_gte(tips.size(), 10, "CONTROL: every tip in the scene is read: %s" % [tips.keys()])
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: the Text Size steps resolve")
	GameState.text_size_scale = float(presets.max())
	var px := BattleLogStrip.smallest(TextScale.scaled(BattleLogStrip.BASE_PX))
	for id in tips:
		assert_ne(tips[id], "", "%s has a short form" % id)
		assert_true(BattleLogStrip.fits("Tip: " + tips[id], _strip()._font(), px, NARROWEST), "%s fits at %d px: '%s'" % [id, px, tips[id]])
	assert_false(BattleLogStrip.fits("Tip: You have 1 AP! Press W to queue extra actions.", _strip()._font(), px, NARROWEST), "CONTROL: the tip that was cut does not fit there")
