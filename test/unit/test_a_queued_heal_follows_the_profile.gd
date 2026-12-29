extends GutTest

## #397. Change a rule with the same target and party in place, then resolve again.
const Profiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const Manager := preload("res://src/battle/BattleManager.gd")
const Resolver := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const Editor := preload("res://src/ui/autobattle/AutobattleGridEditor.gd")

var _saved_profiles: Dictionary
var _saved_persistence: bool
var _saved_corruption: Array
var _live
var _grind
var _caster: Combatant
var _full: Combatant
var _hurt: Combatant
var _down: Combatant


func before_each() -> void:
	_saved_profiles = Profiles.snapshot(AutobattleSystem)
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_saved_persistence = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_live = Manager.new()
	add_child_autofree(_live)
	_grind = Resolver.new()
	_grind.use_live_enemy_ladder = false
	_caster = _member("Fallback Caster", 400)
	_full = _member("Fallback Full", 400)
	_hurt = _member("Fallback Hurt", 100)
	_down = _member("Fallback Down", 0)
	_live.player_party.assign([_caster, _full, _hurt, _down])
	_grind._player_party = [_caster, _full, _hurt, _down]


func after_each() -> void:
	Profiles.restore(AutobattleSystem, _saved_profiles)
	GameState.corruption_effects.assign(_saved_corruption)
	AutobattleSystem._test_disable_persistence = _saved_persistence


func _member(who: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 400, "max_mp": 100, "attack": 10, "defense": 10, "magic": 30, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = c.max_mp
	c.is_alive = hp > 0
	return c


func test_an_old_profile_keeps_the_default_rules_until_a_row_is_removed() -> void:
	var script := AutobattleSystem.get_character_script(_caster.rules_id()).duplicate(true)
	script.erase("fallback_rules")
	AutobattleSystem.set_character_script(_caster.rules_id(), script)
	assert_eq(_live._smart_retarget_heal(_caster, _full), _hurt)
	assert_eq(_live._smart_retarget_heal(_caster, _down), _hurt)
	assert_eq(_live._smart_retarget_revive(_caster, _full), _down)
	AutobattleSystem.toggle_fallback(script, "heal")
	assert_eq(script["fallback_rules"].size(), 1)
	assert_null(_live._smart_retarget_heal(_caster, _full))
	assert_eq(_live._smart_retarget_heal(_caster, _hurt), _hurt, "a valid target always wins")
	assert_eq(_live._smart_retarget_revive(_caster, _full), _down, "revival is independent")
	assert_eq(_live._smart_retarget_heal(_full, _caster), _hurt, "another caster still redirects")
	AutobattleSystem.toggle_fallback(script, "revive")
	assert_eq(script["fallback_rules"], [])
	assert_null(_live._smart_retarget_revive(_caster, _full))
	assert_eq(_live._smart_retarget_revive(_caster, _down), _down)
	assert_eq(_grind._retarget_ability_targets(_caster, "raise", [_full]), [])
	assert_null(_grind._retarget_item_target(_caster, "phoenix_down", _full))


func test_a_held_heal_costs_nothing_in_both_battles() -> void:
	_caster.learned_abilities.append("cure")
	_caster.add_item("potion", 1)
	_caster.current_ap = 2
	assert_eq(_grind._retarget_item_target(_caster, "potion", _full), _hurt)
	AutobattleSystem.set_character_script(_caster.rules_id(), {"rules": [], "fallback_rules": []})
	_live._execute_ability(_caster, "cure", [_full])
	_live._execute_item(_caster, "potion", [_full])
	assert_eq(_hurt.current_hp, 100)
	assert_eq(_caster.current_mp, _caster.max_mp)
	assert_eq(_caster.get_item_count("potion"), 1)
	assert_eq(_caster.current_ap, 2)
	_grind._execute_action({"type": "ability", "combatant": _caster, "ability_id": "cure", "targets": [_full], "ap_bill": 1})
	_grind._execute_action({"type": "item", "combatant": _caster, "item_id": "potion", "targets": [_full], "ap_bill": 1})
	assert_eq(_hurt.current_hp, 100)
	assert_eq(_caster.current_mp, _caster.max_mp)
	assert_eq(_caster.get_item_count("potion"), 1)
	assert_eq(_caster.current_ap, 2)


func test_opt_out_skips_only_redirected_heals_and_only_on_the_party_side() -> void:
	_caster.current_hp = 300
	assert_eq(_live._smart_retarget_heal(_caster, _full), _hurt)
	AutobattleSystem.set_character_script(_hurt.rules_id(), {"rules": [], "skip_redirected_heals": true})
	assert_eq(_live._smart_retarget_heal(_caster, _full), _caster)
	assert_eq(_grind._retarget_ability_targets(_caster, "cure", [_full]), [_caster])
	assert_eq(_grind._retarget_item_target(_caster, "potion", _full), _caster)
	assert_eq(_live._smart_retarget_heal(_caster, _hurt), _hurt)
	_live.enemy_party.assign(_live.player_party)
	_live.player_party.clear()
	assert_eq(_live._smart_retarget_heal(_caster, _full), _hurt, "monsters ignore player preferences")


func test_editor_can_hold_and_restore_a_redirect_without_replacing_selection_rules() -> void:
	var editor := Editor.new()
	add_child_autofree(editor)
	editor.setup(_caster.rules_id(), _caster.combatant_name)
	var original: Array = editor.rules.duplicate(true)
	editor._commit_more_action("fallback")
	var spec: Dictionary = editor._option_picker.get_meta("spec")
	assert_eq(spec["kind"], "fallback_rules")
	assert_string_contains(spec["options"][0]["label"], "Lowest HP%")
	editor._apply_option_picker_selection()
	editor._save_script()
	assert_null(_live._smart_retarget_heal(_caster, _full))
	assert_eq(AutobattleSystem.get_character_script(_caster.rules_id())["rules"], original)
	spec = editor._option_picker.get_meta("spec")
	assert_string_contains(spec["options"][0]["label"], "Hold")
	editor._apply_option_picker_selection()
	editor._save_script()
	assert_eq(_live._smart_retarget_heal(_caster, _full), _hurt)

func test_rules_follow_the_active_profile_and_leave_mp_items_alone() -> void:
	var id := _caster.rules_id()
	var original := AutobattleSystem.get_active_profile_index(id)
	AutobattleSystem.set_character_script(id, {"rules": [], "fallback_rules": []})
	assert_null(_live._smart_retarget_heal(_caster, _full, "potion"))
	_hurt.current_mp = 1
	assert_eq(_live._smart_retarget_heal(_caster, _full, "ether"), _hurt)
	AutobattleSystem.set_active_profile(id, (original + 1) % 3)
	assert_eq(_live._smart_retarget_heal(_caster, _full, "potion"), _hurt)
	AutobattleSystem.set_active_profile(id, original)
	assert_null(_live._smart_retarget_heal(_caster, _full, "potion"))
