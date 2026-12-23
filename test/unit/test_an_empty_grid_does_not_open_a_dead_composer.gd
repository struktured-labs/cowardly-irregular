extends GutTest

## An empty rule grid opens the AI composer by itself. On web and the Android TV the composer can never answer,
## so there the player landed in a dead dialog, and the menu, the legend and K all kept offering it.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const BATTLE_ED := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const GRIND_ED := "res://src/ui/autogrind/AutogrindGridEditor.gd"

var _ag_state: Dictionary
var _ab_entry: Dictionary = {}
var _rc: Node
var _was: bool = true


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	_ab_entry = ABProfiles.snapshot(AutobattleSystem)
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_rc = get_tree().root.get_node_or_null("RuleComposer")
	_was = bool(_rc.can_reach_servers)


func after_each() -> void:
	_rc.can_reach_servers = _was
	AutogrindSystem._test_disable_persistence = false
	AutobattleSystem._test_disable_persistence = false
	AutogrindState.restore(_ag_state)
	ABProfiles.restore(AutobattleSystem, _ab_entry)


## Builds the real editor on an emptied active profile.
func _editor(path: String, reachable: bool) -> Node:
	_rc.can_reach_servers = reachable
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var ed: Node = load(path).new()
	vp.add_child(ed)
	await get_tree().process_frame
	if path == GRIND_ED:
		AutogrindSystem._ensure_autogrind_profiles()
		var g: Dictionary = AutogrindSystem.autogrind_profiles
		(g["profiles"][int(g.get("active", 0))] as Dictionary)["rules"] = []
		ed.setup([])
	else:
		AutobattleSystem._ensure_character_profiles("hero")
		var c: Dictionary = AutobattleSystem.character_profiles["hero"]
		(c["profiles"][int(c.get("active", 0))]["script"] as Dictionary)["rules"] = []
		ed.setup("hero", "Hero")
	await get_tree().process_frame
	await get_tree().process_frame
	return ed


func _legend(ed: Node) -> String:
	var out := ""
	for l in ed.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			out += str(l.text) + "\n"
	return out


func test_an_empty_grid_starts_editable_where_nothing_can_compose() -> void:
	for path in [BATTLE_ED, GRIND_ED]:
		var ed: Node = await _editor(path, false)
		assert_null(ed._rule_composer_overlay, "%s opened a composer that can never answer" % path.get_file())
		assert_eq(ed.rules.size(), 1, "%s must start from the default rule instead" % path.get_file())
		assert_true(_legend(ed).contains("Sh+Tab"), "CONTROL: %s must have built its legend" % path.get_file())
		assert_false(_legend(ed).contains("Compose"), "%s must not advertise Compose" % path.get_file())
		ed._open_rule_composer_overlay()
		assert_null(ed._rule_composer_overlay, "%s: K must not open it either" % path.get_file())


func test_control_desktop_still_invites_the_player_to_compose() -> void:
	for path in [BATTLE_ED, GRIND_ED]:
		var ed: Node = await _editor(path, true)
		assert_not_null(ed._rule_composer_overlay, "%s: an empty grid on desktop still opens the composer" % path.get_file())


func test_more_actions_offers_compose_only_where_it_works() -> void:
	for reachable in [true, false]:
		var ed: Node = await _editor(BATTLE_ED, false)
		_rc.can_reach_servers = reachable
		ed._open_more_actions()
		assert_not_null(ed._option_picker, "CONTROL: More Actions must open")
		if ed._option_picker == null:
			continue
		var ids: Array = (ed._option_picker.get_meta("spec")["options"] as Array).map(func(o): return str(o["id"]))
		assert_true(ids.has("export"), "CONTROL: the other rows stay")
		assert_eq(ids.has("compose"), reachable, "the Compose row must be there only where it can work (reachable=%s): %s" % [reachable, ids])
