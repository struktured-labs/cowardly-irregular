extends GutTest

## Castle F3 [shadow_knight, shadow_knight, meta_knight]: the scene names and voices the lead (Meta Knight),
## so the gloat's words must be his too; first-wins gave Shadow Knight's lines under Meta Knight's name.

var _saved_enemies: Array = []


func before_each() -> void:
	_saved_enemies = BattleManager.enemy_party.duplicate()


func after_each() -> void:
	BattleManager.enemy_party.assign(_saved_enemies.filter(func(c): return is_instance_valid(c)))


func _knight(id: String) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = id
	c.is_alive = true
	c.set_meta("monster_type", id)
	c.set_meta("is_boss", true)
	c.set_meta("is_miniboss", true)
	return c


func _speaker(ids: Array) -> String:
	BattleManager.enemy_party.assign(ids.map(func(i): return _knight(i)))
	return BattleManager._resolve_gloat_boss_persona()


func test_the_lead_boss_speaks_even_third_in_line() -> void:
	assert_true(BossDialogue.has_entry("shadow_knight") and BossDialogue.has_entry("meta_knight"), "CONTROL: both knights have lines of their own")
	var db: Dictionary = EncounterSystem.monster_database
	assert_true(bool(db.get("meta_knight", {}).get("boss", false)) and not bool(db.get("shadow_knight", {}).get("boss", false)), "CONTROL: the catalog ranks Meta Knight the boss")
	assert_eq(_speaker(["shadow_knight", "shadow_knight", "meta_knight"]), "meta_knight", "the lead speaks")


func test_with_no_boss_row_the_first_still_speaks() -> void:
	assert_eq(_speaker(["shadow_knight", "shadow_knight"]), "shadow_knight", "CONTROL: two knights, the first one's lines")
