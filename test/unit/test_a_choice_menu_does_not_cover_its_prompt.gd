extends GutTest

## Rendered at .874: at 200% Text Size the held prompt's dialogue box reaches the choice menu's default top (40px),
## so the menu was drawn over the line the player is answering. CutsceneDirector.place_choice_menu moves the menu
## below the prompt's text when they would overlap. Corpus: the longest authored answers, under their own prompt.

const DIRECTOR := preload("res://src/cutscene/CutsceneDirector.gd")
const PROMPT := {"speaker": "", "theme": "narrator", "portrait": "narrator", "text": "Her voice doesn't expect an answer. It expects company."}
const OPTIONS := ["I don't know. But I don't think they went away.", "Wherever they went, they knew you were looking.",
	"Maybe they went to be where they could finally stop too.", "...I'm sorry."]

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


func test_the_menu_does_not_cover_the_prompt_at_any_text_size() -> void:
	var presets := _presets()
	assert_gt(presets.size(), 1, "CONTROL: the Text Size presets were read")
	var covered: Array = []
	var default_overlapped := 0
	for scale in presets:
		GameState.text_size_scale = float(scale)
		var dlg = load("res://src/cutscene/CutsceneDialogue.gd").new()
		add_child_autofree(dlg)
		dlg.show_dialogue([PROMPT.duplicate()], true)
		var layer := CanvasLayer.new()
		layer.layer = 96
		add_child_autofree(layer)
		var menu = load("res://src/llm/DialogueChoiceMenu.gd").new()
		layer.add_child(menu)
		menu.cancellable = false
		menu.present(OPTIONS.duplicate())
		for _i in 3:
			await get_tree().process_frame
		var text: Rect2 = dlg.held_text_rect()
		var panel: Control = menu.get("_panel")
		assert_gt(text.size.y, 0.0, "CONTROL: the prompt is on screen at Text Size %s" % scale)
		if panel.get_global_rect().intersects(text):
			default_overlapped += 1
		DIRECTOR.place_choice_menu(menu, dlg)
		if panel.get_global_rect().intersects(text):
			covered.append("%s: menu %s over text %s" % [scale, panel.get_global_rect(), text])
		var bottom: float = panel.get_global_rect().end.y
		assert_lte(bottom, panel.get_viewport_rect().size.y, "the moved menu stays on screen at Text Size %s" % scale)
		menu.dismiss()
		await get_tree().process_frame
	assert_gt(default_overlapped, 0, "CONTROL: at some Text Size the default placement covered the prompt")
	assert_eq(covered, [], "the choice menu covered the line it answers: %s" % [covered])
