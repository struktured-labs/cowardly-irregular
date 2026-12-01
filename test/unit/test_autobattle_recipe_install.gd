extends GutTest

## Autobattle recipe cards can be INSTALLED: an earned card puts its rule on the character's grid,
## and the recipe book lists earned and locked cards (struktured 2026-12-01, "commit to the auto
## battle card improvements"). Before this the cards were earned and revealed and nothing used them.

const ED := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const ACTOR := "install_tester"

var _ledger: RecipeLedger = null
var _ab_profiles_entry: Dictionary = {}
var _ledger_backup: Dictionary = {}


func before_all() -> void:
	_ab_profiles_entry = ABProfiles.snapshot(get_tree().root.get_node_or_null("AutobattleSystem"))
	_ledger_backup = GameState.recipe_ledger.to_dict()


func after_all() -> void:
	ABProfiles.restore(get_tree().root.get_node_or_null("AutobattleSystem"), _ab_profiles_entry)
	GameState.recipe_ledger.from_dict(_ledger_backup)


func before_each() -> void:
	_ledger = RecipeLedger.new()


func _earn(id: String) -> void:
	var need := RecipeCatalog.threshold(id)
	for i in need:
		_ledger.record(ACTOR, [id], true)
	assert_true(_ledger.is_earned(ACTOR, id), "precondition: %s earned" % id)


func _catch_all() -> Dictionary:
	return {"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}]}


# ---- the installer ----

func test_an_earned_card_installs_its_rule_above_the_catch_all() -> void:
	_earn("finish_under_25")
	var mine := [{"conditions": [{"type": "hp_percent", "op": "<", "value": 30}], "actions": [{"type": "defer"}]}, _catch_all()]
	var res := RecipeInstaller.install(_ledger, ACTOR, mine, "finish_under_25")
	assert_true(res["ok"], str(res["reason"]))
	assert_eq(res["row"], 1, "above the catch-all, which would otherwise shadow it")
	var rules: Array = res["rules"]
	assert_eq(rules.size(), 3)
	assert_eq(rules[1]["conditions"][0]["type"], "enemy_hp_percent")
	assert_eq(rules[2]["conditions"][0]["type"], "always", "the catch-all stays last")
	assert_eq(mine.size(), 2, "the input array is not mutated")
	assert_true(RecipeInstaller.is_installed(rules, "finish_under_25"))


func test_a_card_with_no_catch_all_goes_to_the_bottom() -> void:
	_earn("finish_under_25")
	var res := RecipeInstaller.install(_ledger, ACTOR, [], "finish_under_25")
	assert_true(res["ok"])
	assert_eq(res["row"], 0)
	assert_eq((res["rules"] as Array).size(), 1)


func test_a_locked_card_does_not_install() -> void:
	var res := RecipeInstaller.install(_ledger, ACTOR, [_catch_all()], "finish_under_25")
	assert_false(res["ok"], "a card the character has not earned must refuse")
	assert_eq((res["rules"] as Array).size(), 1)
	assert_eq(res["row"], -1)


func test_one_characters_card_is_not_anothers() -> void:
	_earn("finish_under_25")
	var res := RecipeInstaller.install(_ledger, "someone_else", [], "finish_under_25")
	assert_false(res["ok"])


func test_installing_twice_refuses_and_names_the_row() -> void:
	_earn("finish_under_25")
	var once := RecipeInstaller.install(_ledger, ACTOR, [_catch_all()], "finish_under_25")
	var twice := RecipeInstaller.install(_ledger, ACTOR, once["rules"], "finish_under_25")
	assert_false(twice["ok"])
	assert_string_contains(str(twice["reason"]), "Already installed")
	assert_eq((twice["rules"] as Array).size(), 2, "no duplicate row")


func test_a_saved_rule_with_float_numbers_still_counts_as_installed() -> void:
	_earn("finish_under_25")
	var once := RecipeInstaller.install(_ledger, ACTOR, [], "finish_under_25")
	var roundtrip: Array = JSON.parse_string(JSON.stringify(once["rules"]))
	assert_true(RecipeInstaller.is_installed(roundtrip, "finish_under_25"),
		"a JSON save turns 25 into 25.0; that must not read as a different rule")


func test_a_full_grid_refuses() -> void:
	_earn("finish_under_25")
	var full: Array = []
	for i in 3:
		full.append(_catch_all())
	var res := RecipeInstaller.install(_ledger, ACTOR, full, "finish_under_25", null, 3)
	assert_false(res["ok"])
	assert_string_contains(str(res["reason"]), "full")


func test_a_card_needing_an_unlearned_ability_refuses_and_names_it() -> void:
	_earn("hit_known_weakness")
	var res := RecipeInstaller.install(_ledger, ACTOR, [], "hit_known_weakness", ["attack"])
	assert_false(res["ok"])
	assert_string_contains(str(res["reason"]), "fire")
	var ok := RecipeInstaller.install(_ledger, ACTOR, [], "hit_known_weakness", ["fire"])
	assert_true(ok["ok"], str(ok["reason"]))
	var unknown_kit := RecipeInstaller.install(_ledger, ACTOR, [], "hit_known_weakness", null)
	assert_true(unknown_kit["ok"], "with no combatant to ask the kit is not checked")


func test_every_catalog_card_installs_a_valid_rule() -> void:
	for rid in RecipeCatalog.ids():
		_earn(rid)
		var res := RecipeInstaller.install(_ledger, ACTOR, [], rid)
		assert_true(res["ok"], "%s: %s" % [rid, str(res["reason"])])
		assert_eq(AutobattleSystem.validate_rule((res["rules"] as Array)[0]).size(), 0, rid)


func test_entries_list_every_card_earned_or_not() -> void:
	_earn("finish_under_25")
	_ledger.record(ACTOR, ["steal_first"], true)
	var list := RecipeInstaller.entries(_ledger, ACTOR, [])
	assert_eq(list.size(), RecipeCatalog.ids().size())
	assert_eq(RecipeInstaller.earned_count(list), 1)
	for e in list:
		if e["id"] == "steal_first":
			assert_false(e["earned"])
			assert_eq(e["progress"], 1)
		if e["id"] == "finish_under_25":
			assert_true(e["earned"])
			assert_false(e["installed"])


# ---- the editor ----

func _editor() -> Node:
	var ed: Node = load(ED).new()
	add_child_autofree(ed)
	ed.size = Vector2(1280, 720)
	ed.setup("install_tester", "Tester")
	return ed


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


func _action(name: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = name
	e.pressed = true
	return e


func _earn_in_game(id: String) -> void:
	GameState.recipe_ledger.reset()
	for i in RecipeCatalog.threshold(id):
		GameState.recipe_ledger.record(ACTOR, [id], true)


func test_g_opens_the_recipe_book_and_it_blocks_the_grid() -> void:
	var ed := _editor()
	await get_tree().process_frame
	ed._input(_key(KEY_G))
	assert_not_null(ed._recipe_book, "G must open the recipe book")
	assert_true(ed._modal_open(), "the book is a modal: a pad change must not rebuild under it")
	var before: int = ed.cursor_row
	ed._input(_action("ui_down"))
	assert_eq(ed.cursor_row, before, "grid does not move under the book")


func test_more_actions_offers_the_book() -> void:
	var ed := _editor()
	await get_tree().process_frame
	ed._open_more_actions()
	var ids: Array = []
	for o in ed._option_picker.get_meta("spec")["options"]:
		ids.append(o["id"])
	assert_true(ids.has("recipes"), "a pad reaches the book through More Actions")
	ed._close_option_picker()
	ed._commit_more_action("recipes")
	assert_not_null(ed._recipe_book)


func test_install_from_the_book_lands_on_the_grid_and_saves() -> void:
	_earn_in_game("finish_under_25")
	var ed := _editor()
	await get_tree().process_frame
	ed.rules = [ed._create_default_rule()]
	ed._open_recipe_book("finish_under_25")
	assert_eq(ed._recipe_book.selected_id(), "finish_under_25")
	assert_false(ed._recipe_book.install_button().disabled, "an earned, uninstalled card offers Install")
	ed._recipe_book.install_button().pressed.emit()
	assert_eq(ed.rules.size(), 2)
	assert_eq(ed.rules[0]["conditions"][0]["type"], "enemy_hp_percent", "installed above the catch-all")
	assert_eq(ed.cursor_row, 0, "the cursor lands on the new rule")
	var saved: Array = AutobattleSystem.get_character_script("install_tester")["rules"]
	assert_eq(saved.size(), 2, "installing saves, it does not wait for the editor to close")
	assert_true(ed._recipe_book.install_button().disabled, "now it reads Installed")
	assert_string_contains(ed._recipe_book.install_button().text, "Installed")
	assert_string_contains(ed._recipe_book.message_text(), "Installed Mercy Rule")


func test_accept_installs_and_cancel_closes() -> void:
	_earn_in_game("finish_under_25")
	var ed := _editor()
	await get_tree().process_frame
	ed._open_recipe_book("finish_under_25")
	ed._input(_action("ui_accept"))
	assert_true(RecipeInstaller.is_installed(ed.rules, "finish_under_25"))
	ed._input(_action("ui_cancel"))
	assert_null(ed._recipe_book, "B closes the book")


func test_a_locked_card_cannot_be_installed_from_the_book() -> void:
	GameState.recipe_ledger.reset()
	var ed := _editor()
	await get_tree().process_frame
	var n: int = ed.rules.size()
	ed._open_recipe_book("steal_first")
	assert_true(ed._recipe_book.install_button().disabled)
	ed._input(_action("ui_accept"))
	assert_eq(ed.rules.size(), n, "Accept on a locked card changes nothing")
	assert_string_contains(ed._recipe_book.message_text(), "Not earned")


func test_a_locked_card_hides_its_name_in_the_list() -> void:
	GameState.recipe_ledger.reset()
	var ed := _editor()
	await get_tree().process_frame
	ed._open_recipe_book()
	for lbl in ed._recipe_book.find_children("*", "Label", true, false):
		assert_ne((lbl as Label).text.strip_edges(), "Triage", "a locked card's name is not shown")
