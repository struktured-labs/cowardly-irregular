extends GutTest

## "On beat!" has stood over the hero since 2026-12-10 and nothing in the game said what it was or what it gave.
## The tip comes with the third beat hit by hand, once, and what it claims is checked against the rules here.

const HINT := "on_the_beat"
const Scene := preload("res://src/battle/BattleScene.gd")

var _held_active: int = 0
var _held_pending: Array = []
var _held_beats: int = 0
var _held_shown: Variant = null
var _host: Node


func before_each() -> void:
	_held_active = TutorialHint._active_count
	_held_pending = TutorialHints._pending.duplicate()
	_held_beats = Scene._beats_hit
	_held_shown = GameState.game_constants.get("tutorial_" + HINT)
	TutorialHint._active_count = 0
	TutorialHints._pending.clear()
	Scene._beats_hit = 0
	_forget()
	_host = Node.new()
	add_child_autofree(_host)


func after_each() -> void:
	_forget()
	if _held_shown != null:
		GameState.game_constants["tutorial_" + HINT] = _held_shown
	Scene._beats_hit = _held_beats
	TutorialHint._active_count = _held_active
	TutorialHints._pending.clear()
	TutorialHints._pending.append_array(_held_pending)


func _forget() -> void:
	TutorialHint._shown_hints.erase(HINT)
	GameState.game_constants.erase("tutorial_" + HINT)


func _tips() -> Array:
	return _host.get_children().filter(func(c): return c is TutorialHint and not c.is_queued_for_deletion())


func test_the_tip_comes_with_the_third_beat() -> void:
	Scene._explain_the_beat(_host)
	Scene._explain_the_beat(_host)
	assert_eq(_tips().size(), 0, "two beats can be luck, and the first turns bring tips of their own")
	Scene._explain_the_beat(_host)
	assert_eq(_tips().size(), 1, "the third one is explained")
	if _tips().is_empty():
		return
	assert_eq((_tips()[0] as TutorialHint)._title_label.text, str(TutorialHints.HINTS[HINT]["title"]))


func test_the_tip_comes_once() -> void:
	for i in 3:
		Scene._explain_the_beat(_host)
	assert_eq(_tips().size(), 1, "CONTROL: it came")
	for t in _tips():
		t.free()
	TutorialHint._active_count = 0
	for i in 5:
		Scene._explain_the_beat(_host)
	assert_eq(_tips().size(), 0, "and never again")


func test_what_it_says_is_what_the_rules_do() -> void:
	var beat := float(MusicMechanics.balance("rhythm_beat_bonus", 0.0))
	assert_gt(beat, 0.0, "a beat gives a better chance of a critical hit")
	assert_gt(float(MusicMechanics.balance("rhythm_downbeat_bonus", 0.0)), beat, "and the first beat of a bar gives more")
	assert_false(bool(MusicMechanics.balance("rhythm_autobattle", true)), "Auto does not count")
	assert_true(BattleManager._is_beat_eligible({"type": "attack"}), "CONTROL: an attack counts")
	assert_false(BattleManager._is_beat_eligible({"type": "ability", "ability_id": "fire"}), "a spell does not")


func test_the_popup_is_what_brings_it() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	var from := src.find("func _on_beat_hit(")
	var body := src.substr(from, src.find("\nfunc ", from + 1) - from)
	assert_gt(from, 0, "CONTROL: the popup's function is there")
	assert_gt(body.find("_explain_the_beat(self)"), body.find("if turbo_mode or autogrind_console_mode"), "turbo and the grind show no popup, so no tip")
