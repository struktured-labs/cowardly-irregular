extends GutTest

## struktured 2026-12-25, on a TV with only its remote: no hint may name L/R/X/Y. The tip cards still said F5, Tab, F6, F, Q, W and
## "either shoulder or the O key". A remote has a D-pad, OK and Back.

const LACKS := "\\b(F\\d+|Tab|Enter|Esc|Escape|Start|Select|[lL]eft stick|arrow keys|shoulders?|O key|on a pad|[LRXYQWZFO]|LB|RB)\\b"
var _was: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	RealPads.fake_devices = {}


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null


func _said(hint: Dictionary) -> String:
	return TutorialHints.words_of(str(hint["body"]), str(hint.get("touch_body", "")), str(hint.get("remote_body", "")))


func _names_missing(text: String) -> Array:
	return RegEx.create_from_string(LACKS).search_all(text).map(func(m): return m.get_string())


func test_no_tip_names_a_button_the_remote_lacks() -> void:
	KeyLabel.tv_remote = false
	assert_gt(TutorialHints.HINTS.values().filter(func(h): return not _names_missing(_said(h)).is_empty()).size(), 5, "CONTROL: on a keyboard the scan finds such names")
	KeyLabel.tv_remote = true
	for id in TutorialHints.HINTS:
		var said := _said(TutorialHints.HINTS[id])
		assert_eq(_names_missing(said), [], "%s: %s" % [id, said])
		assert_false(said.contains("{"), id + " leaves no token")


func test_the_battle_tips_point_at_the_rows() -> void:
	KeyLabel.tv_remote = true
	for id in ["first_battle", "advance_defer"]:
		var said := _said(TutorialHints.HINTS[id])
		for word in ["Choose Advance", "Send", "Choose Defer"]:
			assert_string_contains(said, word)
	assert_string_contains(Win98Menu.ADVANCE_ROW_OFF, "Advance", "and the row is called that")


func test_a_pad_or_a_keyboard_keeps_its_own_words() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_false(_said(TutorialHints.HINTS["first_battle"]).contains("Choose Advance"), "a pad on the TV")
	KeyLabel.tv_remote = false
	RealPads.fake_devices = {}
	assert_string_contains(_said(TutorialHints.HINTS["autobattle_intro"]), "F5")


func test_the_keyboard_and_party_screens_name_what_is_there() -> void:
	KeyLabel.tv_remote = true
	var keys := VirtualKeyboard.new()
	add_child_autofree(keys)
	assert_eq(keys._case_hint(), "⇧ key")
	assert_has(VirtualKeyboard.LAYOUTS[3], "⇧", "and that key is on the grid")
	var hero := Combatant.new()
	add_child_autofree(hero)
	hero.initialize({"name": "Hero", "max_hp": 50, "max_mp": 10, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
	var screen = load("res://src/ui/PartyStatusScreen.gd").new()
	screen.size = Vector2(1280, 720)
	add_child_autofree(screen)
	screen.setup([hero] as Array[Combatant])
	await get_tree().process_frame
	var footer := screen.find_child("ScreenFooter", true, false) as Label
	assert_not_null(footer)
	if footer:
		assert_eq(footer.text, "←→: Switch member  OK: Make Leader  Back: Back")
