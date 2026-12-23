extends GutTest

## On struktured's TV the footers read "Enter/Click" and "X/RClick" (grokbot, v3.33.928): a TV has no mouse, and a remote no
## Enter, Esc, Q or W. KeyLabel.on_tv cleans a finished prompt there; the sentences stay as written, so a desktop is unchanged.

const GdSource := preload("res://test/unit/helpers/gd_source.gd")
const TCL := {0: {"name": "virtual-remote", "known": false}}
const PAD := {0: {"name": "virtual-remote", "known": false}, 1: {"name": "8Bitdo SNES30 GamePad", "known": true}}
## [as written, with only a remote, with a pad beside it]; the pad column's hints are already the pad's.
const LINES := [
	["↑↓: Select  Q/W: Page  OK/Click: Use  Back/RClick: Back", "↑↓: Select  OK: Use  Back: Back", ""],
	["↑↓←→ / Wheel: Select   Ⓐ / Click: Open Map   Ⓑ / RClick: Close", "", "↑↓←→: Select   Ⓐ: Open Map   Ⓑ: Close"],
	["[OK/Enter/Click] Play   [Q/W] Page   [Back/Esc/RClick] Close", "[OK] Play   [Back] Close", ""],
	["[Ⓐ/Enter/Click] Play   [L/R] Page   [Ⓑ/Esc/RClick] Close", "", "[Ⓐ] Play   [L/R] Page   [Ⓑ] Close"],
	["[Enter/Click] Confirm    [Esc/RClick] Cancel    (↑↓/D-pad)", "[OK] Confirm    [Back] Cancel    (↑↓/D-pad)", ""],
	["↑↓←→ Pan   L / R / Wheel: Zoom   Ⓑ / RClick: Close", "", "↑↓←→ Pan   L/R: Zoom   Ⓑ: Close"],
	["↑↓ / Wheel: Select    Q/W: Page    Back / RClick: Close    (hover to preview)", "↑↓: Select    Back: Close", ""],
	["↑/↓ or Mouse-wheel/Click,  Q/W to page,  Enter/OK/Click to warp", "↑/↓,  OK to warp", ""],
	["OK:Edit  Back/Esc:Back  Click:Edit  RClick:Close", "OK:Edit  Back:Back", ""],
	["↑↓: Select  OK/Click: Equip/Unequip  ←/→: World", "↑↓: Select  OK: Equip/Unequip  ←/→: World", ""],
]

var _was: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	KeyLabel.tv_remote = true
	RealPads._proven.clear()
	RealPads.fake_devices = TCL


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null
	RealPads._proven.clear()


func test_a_prompt_keeps_only_what_the_player_holds() -> void:
	for row in LINES:
		RealPads.fake_devices = TCL
		if row[1] != "":
			assert_eq(KeyLabel.on_tv(row[0]), row[1], "with only a remote")
		RealPads.fake_devices = PAD
		if row[2] != "":
			assert_eq(KeyLabel.on_tv(row[0]), row[2], "with a pad")


func test_a_desktop_prompt_is_untouched() -> void:
	KeyLabel.tv_remote = false
	for row in LINES:
		assert_eq(KeyLabel.on_tv(row[0]), row[0])


## The real builders, not copies of their sentences.
func _built() -> Dictionary:
	var gallery = load("res://src/ui/CutsceneGallery.gd")
	var out := {
		"Theater": "  ".join(gallery.footer_entries()),
		"choice": load("res://src/llm/DialogueChoiceMenu.gd").hint_text(true),
	}
	for spec in [["Bestiary", "BestiaryMenu", "_footer_base_text"], ["Settings", "SettingsMenu", "_footer_text"],
			["field menu", "OverworldMenu", "_footer_text"], ["atlas", "WorldAtlasView", "footer_text"],
			["party chat", "PartyChatMenu", "_hint_text"], ["pad test", "ControlsMenu", "_test_close_hint"]]:
		var screen = load("res://src/ui/%s.gd" % spec[1]).new()
		out[spec[0]] = str(screen.call(spec[2]))
		screen.free()
	return out


func test_the_screens_themselves_say_ok_and_back() -> void:
	var built := _built()
	assert_eq(built.size(), 8, "FLOOR: every builder answered")
	for screen in built:
		for word in ["Click", "Wheel", "Enter", "Esc", "Q/W", "hover"]:
			assert_false(built[screen].contains(word), "%s: '%s' in \"%s\"" % [screen, word, built[screen]])
		assert_true(built[screen].contains("Back"), "%s still says how to leave: \"%s\"" % [screen, built[screen]])
	KeyLabel.tv_remote = false
	assert_string_contains(str(_built()["Settings"]), "RClick", "CONTROL: a desktop still names its mouse")


func _gd_files(dir_path: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for d in DirAccess.get_directories_at(dir_path):
		out.append_array(_gd_files(dir_path.path_join(d)))
	return out


## How to Play has its own page for a remote; KeyLabel holds the words themselves.
func test_every_file_that_names_a_mouse_in_a_prompt_cleans_it() -> void:
	var names := RegEx.create_from_string("\"[^\"\\n]*(RClick|/ ?Click|/ ?Wheel)[^\"\\n]*\"")
	var found := 0
	var missing: Array = []
	for path in _gd_files("res://src"):
		if path.get_file() in ["KeyLabel.gd", "HowToPlayOverlay.gd"]:
			continue
		var code: String = GdSource.code_of(path)
		if names.search(code) == null:
			continue
		found += 1
		if not code.contains("KeyLabel.on_tv"):
			missing.append(path)
	assert_gt(found, 12, "PRECONDITION: the scan finds the footers")
	assert_eq(missing, [], "pass the finished prompt through KeyLabel.on_tv; a TV has no mouse")
