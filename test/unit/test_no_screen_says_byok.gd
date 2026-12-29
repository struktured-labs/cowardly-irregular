extends GutTest

## "Configure BYOK" meant nothing to a player, and every AI failure sent them to it. The row is "Set Up Your AI Server",
## and every message that sends somebody there uses its name.

const ROW := "Set Up Your AI Server"
const SCREENS := ["res://src/ui/SettingsMenu.gd", "res://src/ui/BYOKConfigPanel.gd", "res://src/ui/LiveVoicePanel.gd",
	"res://src/ui/autobattle/RuleComposerOverlay.gd", "res://src/llm/RuleComposer.gd", "res://src/llm/HTTPBackend.gd"]
const OverlayScene := preload("res://src/ui/autobattle/RuleComposerOverlay.tscn")


## The string literals of a file that hold `word`, without comments, log prints, file names and constants no one reads on screen.
func _shown(path: String, word: String) -> Array:
	var whole := RegEx.create_from_string("\\b%s\\b" % word)
	var literal := RegEx.create_from_string("\"([^\"]*)\"")
	var out: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var code: String = line.strip_edges()
		if code.begins_with("#") or code.begins_with("print(") or code.contains(".gd\"") or code.contains("PROBE_FALLBACK"):
			continue
		for m in literal.search_all(line):
			if whole.search(m.get_string(1)) != null:
				out.append(m.get_string(1))
	return out


func test_no_line_a_player_reads_says_byok() -> void:
	for path in SCREENS:
		assert_eq(_shown(path, "BYOK"), [], path)


## The same thing was "LLM" on one row and "AI" on the next.
func test_no_line_a_player_reads_says_llm() -> void:
	for path in SCREENS:
		assert_eq(_shown(path, "LLM"), [], path)


func test_the_scan_sees_what_it_looks_for() -> void:
	assert_gt(_shown(SCREENS[0], ROW).size(), 1, "CONTROL: the row and at least one message naming it")
	assert_gt(_shown(SCREENS[4], ROW).size(), 2, "CONTROL: the composer's own messages name it")


## After a failure the next "Thinking..." stayed in the failure's red.
func test_thinking_is_not_drawn_in_the_last_failures_red() -> void:
	var o: Control = OverlayScene.instantiate()
	add_child_autofree(o)
	o.open("autobattle", "fighter", [])
	o._show_error(["nothing came back"])
	assert_eq(o._status_label.get_theme_color("font_color"), Color.ORANGE_RED, "CONTROL: a failure is red")
	o._set_thinking(true)
	assert_ne(o._status_label.get_theme_color("font_color"), Color.ORANGE_RED)
