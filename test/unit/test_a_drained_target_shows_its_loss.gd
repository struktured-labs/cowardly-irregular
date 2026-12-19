extends GutTest

## A drain's caster popped "+8 MP" while its victim's MP fell with nothing on screen; the victim now shows "-8 MP".

const ResultsScript = preload("res://src/battle/BattleResultsDisplay.gd")

var _saved_party: Array
var _saved_enemies: Array
var _drained: Array = []


func before_each() -> void:
	_saved_party = BattleManager.player_party.duplicate()
	_saved_enemies = BattleManager.enemy_party.duplicate()
	_drained.clear()
	BattleManager.mp_drained.connect(_on_drained)


func after_each() -> void:
	if BattleManager.mp_drained.is_connected(_on_drained):
		BattleManager.mp_drained.disconnect(_on_drained)
	BattleManager.player_party.assign(_saved_party.filter(func(c): return is_instance_valid(c)))
	BattleManager.enemy_party.assign(_saved_enemies.filter(func(c): return is_instance_valid(c)))


func _on_drained(target, amount: int) -> void:
	_drained.append([target, amount])


func _combatant(name_str: String, mp: int) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = name_str
	c.max_hp = 999999
	c.current_hp = 999999
	c.max_mp = 200
	c.current_mp = mp
	c.attack = 10
	c.magic = 10
	c.defense = 0
	c.is_alive = true
	return c


## A stand-in BattleScene carrying only the fields the popup anchor reads.
func _stub_scene() -> Node2D:
	var gd := GDScript.new()
	gd.source_code = "extends Node2D\nvar party_sprite_nodes: Array = []\nvar _party_base_positions: Array = []\nvar enemy_sprite_nodes: Array = []\nvar _enemy_base_positions: Array = []\n"
	gd.reload()
	var s: Node2D = gd.new()
	add_child_autofree(s)
	return s


func _popups(scene: Node) -> Array:
	var out: Array = []
	for c in scene.get_children():
		if c is DamageNumber:
			out.append(c)
	return out


func test_a_drain_announces_what_its_target_lost() -> void:
	var caster := _combatant("Curator", 50)
	var target := _combatant("Mage", 100)
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	BattleManager._execute_magic_ability(caster, JobSystem.get_ability("masterite_mana_drain"), [target])
	var lost: int = 100 - target.current_mp
	assert_gt(lost, 0, "CONTROL: the drain took MP from its target")
	assert_eq(_drained.size(), 1, "one drained target, one announcement")
	if _drained.size() == 1:
		assert_eq(_drained[0][0], target, "the announcement names the victim, not the caster")
		assert_eq(_drained[0][1], lost, "it announces exactly what the target lost")


func test_a_target_with_no_mp_announces_nothing() -> void:
	var caster := _combatant("Curator", 50)
	var target := _combatant("Mage", 0)
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	BattleManager._execute_magic_ability(caster, JobSystem.get_ability("masterite_mana_drain"), [target])
	assert_lt(target.current_hp, target.max_hp, "CONTROL: the spell landed, so the drain was reached")
	assert_eq(_drained.size(), 0, "nothing was taken, so no '-0 MP'")


func test_the_victim_pops_minus_mp_and_the_caster_still_pops_plus() -> void:
	var scene := _stub_scene()
	var display = ResultsScript.new(scene)
	var victim := _combatant("Mage", 92)
	var caster := _combatant("Curator", 58)
	var sprite_a := Node2D.new()
	var sprite_b := Node2D.new()
	scene.add_child(sprite_a)
	scene.add_child(sprite_b)
	scene.party_sprite_nodes = [sprite_a]
	scene._party_base_positions = [Vector2(600, 300)]
	scene.enemy_sprite_nodes = [sprite_b]
	scene._enemy_base_positions = [Vector2(200, 300)]
	BattleManager.player_party.assign([victim] as Array[Combatant])
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	display.on_mp_drained(victim, 8)
	display.on_mp_restored(caster, 8)
	var texts: Dictionary = {}
	for n in _popups(scene):
		texts[n._label.text] = n
	assert_true(texts.has("-8 MP"), "the victim shows its loss: got %s" % str(texts.keys()))
	assert_true(texts.has("8 MP"), "CONTROL: the caster's gain still reads as before: got %s" % str(texts.keys()))
	if texts.has("-8 MP"):
		assert_eq(texts["-8 MP"]._label.modulate, AccessibilityPalette.mp(), "the loss is MP-coloured, so it reads as MP and not as HP damage")
		assert_false(texts["-8 MP"].is_heal, "a loss does not get a heal's bounce")
	display.on_mp_drained(victim, 0)
	assert_eq(_popups(scene).size(), 2, "a zero drain draws no popup")


func test_the_battle_scene_routes_the_loss_to_the_popup() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_ne(src, "", "BattleScene.gd unreadable")
	assert_true(src.contains("BattleManager.mp_drained.connect(_on_mp_drained)"), "the scene listens for drained MP")
	assert_true(src.contains("BattleManager.mp_drained.disconnect(_on_mp_drained)"), "and lets go of it on exit, like its MP-restore sibling")
	var i := src.find("func _on_mp_drained(")
	assert_gt(i, -1, "the handler exists")
	var j := src.find("\nfunc ", i + 1)
	assert_true(src.substr(i, j - i).contains("_results_display.on_mp_drained("), "the handler draws the victim's popup")
