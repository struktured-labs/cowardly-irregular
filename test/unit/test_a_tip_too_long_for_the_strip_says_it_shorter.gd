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
	## The strip may give up to a quarter of its px first (BattleLogStrip.smallest); at nominal 10 that is the 2x step, where this tip fits whole.
	var fits_whole: bool = BattleLogStrip.fits("Tip: " + long, _strip()._font(), BattleLogStrip.smallest(_px()), _room())
	var want: String = ("Tip: " + long) if fits_whole else "Tip: Tab or F6: Autobattle for all."
	assert_eq(_strip().shown_lines(), [want], "at 200%% it is said whole only where it fits at the strip's smallest px (%s at nominal %d), else shorter, never cut" % [fits_whole, UiFont.nominal()])
	assert_true("\n".join(_scene._log_history).contains(long), "the full log keeps every word")


## The short path at every face: a tip built too wide for the strip even at its smallest px says its short words.
func test_a_tip_wider_than_the_strip_at_its_smallest_says_it_shorter() -> void:
	GameState.text_size_scale = 2.0
	_scene._fit_input_hint_bar()
	_strip().refresh()
	var long := "Press Tab or F6 to enable Autobattle for all characters!"
	while BattleLogStrip.fits("Tip: " + long, _strip()._font(), BattleLogStrip.smallest(_px()), _room()):
		long += " Every one of them."
	assert_false(BattleLogStrip.fits("Tip: " + long, _strip()._font(), BattleLogStrip.smallest(_px()), _room()), "CONTROL: the planted tip is wider than the strip at %d px" % BattleLogStrip.smallest(_px()))
	_scene._show_hint("autobattle", long, "Tab or F6: Autobattle for all.")
	_strip().refresh()
	assert_eq(_strip().shown_lines(), ["Tip: Tab or F6: Autobattle for all."], "at 200% a tip that cannot fit says its short words, not cut")


func _px() -> int:
	return TextScale.scaled(BattleLogStrip.BASE_PX)


func _room() -> float:
	return _strip().rect_for(true).size.x - _strip().get_theme_stylebox("panel").get_minimum_size().x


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
	## At the strip's FULL px: its smallest is the 2x step at nominal 10, where even this tip fits, so the room is shown to bind where the strip starts.
	var full := TextScale.scaled(BattleLogStrip.BASE_PX)
	assert_false(BattleLogStrip.fits("Tip: You have 1 AP! Press W to queue extra actions.", _strip()._font(), full, NARROWEST), "CONTROL: the tip that was cut does not fit there at %d px" % full)
