extends GutTest

## Rendered at .874: at 200% Text Size the held prompt's dialogue box reaches the choice menu's default top (40px),
## so the menu was drawn over the line the player is answering. CutsceneDirector.place_choice_menu moves the menu
## below the prompt's text when they would overlap, and lifts the prompt's box to the top when the menu cannot fit under it.
## Corpus: the longest authored answers and the most authored answers (Theron's six), each under its own prompt.

const DIRECTOR := preload("res://src/cutscene/CutsceneDirector.gd")
const PROMPT := {"speaker": "", "theme": "narrator", "portrait": "narrator", "text": "Her voice doesn't expect an answer. It expects company."}
const OPTIONS := ["I don't know. But I don't think they went away.", "Wherever they went, they knew you were looking.",
	"Maybe they went to be where they could finally stop too.", "...I'm sorry."]
const THERON := {"speaker": "Elder Theron", "theme": "elder", "portrait": "theron", "text": "Changed your mind? The trials are where I left them. Pick one. I will pretend this was the plan."}
## As long as an AI villager's answer: since the box fits its talk (2026-12-27) the authored prompts above no longer reach a menu, and this one still does.
const LONG := {"speaker": "Old Wen", "theme": "villager", "portrait": "villager", "text": "You want the long version? The mill burned, the miller blamed the river, the river blamed nobody, and the elder wrote all of it down in a book that burned with the mill. Now, which part do you want?"}
const THERON_OPTIONS := ["The Cleric's trial", "The Rogue's trial", "The Mage's trial", "The Fighter's trial", "The Bard's trial", "Not today."]

var _saved_scale: float = 1.0
var _saved_speed: String = "normal"


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	_saved_speed = str(GameState.text_speed)
	GameState.text_speed = "instant"


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	GameState.text_speed = _saved_speed


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	return p


func test_the_rule_keeps_the_default_unless_it_covers_the_text() -> void:
	var text := Rect2(20, 260, 1200, 30)
	assert_eq(DIRECTOR.choice_menu_top(40.0, 150.0, text, 720.0), 40.0, "a menu ending above the text stays where it was")
	assert_eq(DIRECTOR.choice_menu_top(40.0, 300.0, text, 720.0), 298.0, "a menu reaching the text moves just under it")
	assert_eq(DIRECTOR.choice_menu_top(40.0, 500.0, text, 720.0), 212.0, "a menu that would leave the screen is kept on it")
	assert_eq(DIRECTOR.choice_menu_top(40.0, 300.0, Rect2(), 720.0), 40.0, "with no prompt shown the menu keeps its default")


## Places a real menu over a real held prompt at every preset; returns what covered, what the default covered, and what lifted.
func _place_at_every_preset(prompt: Dictionary, options: Array) -> Dictionary:
	var out := {"covered": [], "default_overlapped": 0, "lifted": 0, "presets": 0}
	for scale in _presets():
		out["presets"] += 1
		GameState.text_size_scale = float(scale)
		var dlg = load("res://src/cutscene/CutsceneDialogue.gd").new()
		add_child_autofree(dlg)
		dlg.show_dialogue([prompt.duplicate()], true)
		var layer := CanvasLayer.new()
		layer.layer = 96
		add_child_autofree(layer)
		var menu = load("res://src/llm/DialogueChoiceMenu.gd").new()
		layer.add_child(menu)
		menu.cancellable = false
		menu.present(options.duplicate())
		for _i in 3:
			await get_tree().process_frame
		var panel: Control = menu.get("_panel")
		var before: Rect2 = dlg.held_text_rect()
		assert_gt(before.size.y, 0.0, "CONTROL: the prompt is on screen at Text Size %s" % scale)
		if panel.get_global_rect().intersects(before):
			out["default_overlapped"] += 1
		DIRECTOR.place_choice_menu(menu, dlg)
		var text: Rect2 = dlg.held_text_rect()
		if text.position.y < before.position.y:
			out["lifted"] += 1
		if panel.get_global_rect().intersects(text):
			out["covered"].append("%s: menu %s over text %s" % [scale, panel.get_global_rect(), text])
		assert_lte(panel.get_global_rect().end.y, panel.get_viewport_rect().size.y, "the moved menu stays on screen at Text Size %s" % scale)
		assert_gte(text.position.y, 0.0, "the prompt stays on screen at Text Size %s" % scale)
		menu.dismiss()
		await get_tree().process_frame
	return out


func test_the_menu_does_not_cover_the_prompt_at_any_text_size() -> void:
	var r: Dictionary = await _place_at_every_preset(PROMPT, OPTIONS)
	assert_gt(r["presets"], 1, "CONTROL: the Text Size presets were read")
	assert_eq(r["covered"], [], "the choice menu covered the line it answers: %s" % [r["covered"]])


func test_a_menu_that_would_cover_a_long_line_is_moved_off_it() -> void:
	var r: Dictionary = await _place_at_every_preset(LONG, THERON_OPTIONS)
	assert_gt(r["default_overlapped"], 0, "CONTROL: at some Text Size the default placement covered the prompt")
	assert_gt(r["lifted"], 0, "CONTROL: at some Text Size the menu could not fit under the prompt, so the prompt was lifted")
	assert_eq(r["covered"], [], "the choice menu covered the long line it answers: %s" % [r["covered"]])


## cowir-adhoc 31573: Theron's six answers under his two-line prompt did not fit below the text at 200%, so the clamp covered line two.
func test_six_answers_under_a_two_line_prompt_do_not_cover_it() -> void:
	var r: Dictionary = await _place_at_every_preset(THERON, THERON_OPTIONS)
	assert_gt(r["presets"], 1, "CONTROL: the Text Size presets were read")
	assert_eq(r["covered"], [], "Theron's trial menu covered the line it answers: %s" % [r["covered"]])


func test_the_next_line_after_a_lifted_prompt_sits_at_the_bottom_again() -> void:
	GameState.text_size_scale = 2.0
	var dlg = load("res://src/cutscene/CutsceneDialogue.gd").new()
	add_child_autofree(dlg)
	dlg.show_dialogue([THERON.duplicate()], true)
	await get_tree().process_frame
	var seated: float = dlg.held_text_rect().position.y
	dlg.lift_held_box()
	assert_lt(dlg.held_text_rect().position.y, seated, "CONTROL: lifting moved the prompt up")
	dlg.dismiss_held_line()
	dlg.show_dialogue([THERON.duplicate()], true)
	await get_tree().process_frame
	assert_almost_eq(dlg.held_text_rect().position.y, seated, 0.5, "the next line is back where a dialogue line sits")
