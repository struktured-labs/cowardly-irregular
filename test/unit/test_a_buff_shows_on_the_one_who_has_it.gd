extends GutTest
## StatusAura drew an arrow per raised or lowered stat, but was only ever given status_effects, and Protect, Battle Hymn, Discord and
## every Muse write active_buffs: nobody in a battle had ever worn an arrow for one (2026-12-25).

const SCENE_SRC := "res://src/battle/BattleScene.gd"

var _scene = null


func before_each() -> void:
	_scene = load(SCENE_SRC).new()


func after_each() -> void:
	if _scene != null and is_instance_valid(_scene):
		_scene.free()
	_scene = null


func _worn(aura: StatusAura) -> Array:
	return aura._shown.map(func(e: Dictionary) -> String: return e["status"])


func _battler() -> Array:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cleric"
	c.is_alive = true
	var img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(8, 6, 16, 40), Color.WHITE)
	var frames := SpriteFrames.new()
	frames.add_frame(&"idle", ImageTexture.create_from_image(img))
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = frames
	add_child_autofree(sp)
	_scene._setup_status_icons(c, sp)
	return [c, sp.get_node("StatusAura")]


func test_a_buff_is_worn_until_it_goes() -> void:
	var made := _battler()
	var c: Combatant = made[0]
	var aura: StatusAura = made[1]
	assert_eq(_worn(aura), [], "CONTROL: nothing on them, nothing shown")
	c.add_buff("Praesidium", "defense", 1.5, 2)
	assert_eq(_worn(aura), ["defense_up"], "Protect shows the moment it lands")
	c.add_status("poison", 3)
	assert_eq(_worn(aura), ["poison", "defense_up"], "a status arriving keeps the arrow")
	c.update_buff_durations()
	assert_true(_worn(aura).has("defense_up"), "one turn left, still worn")
	c.update_buff_durations()
	assert_false(_worn(aura).has("defense_up"), "it goes when the buff runs out")


func test_a_stripped_buff_is_not_worn_after_the_panels_repaint() -> void:
	var made := _battler()
	made[0].add_buff("Berserk", "attack", 1.5, 5)
	assert_eq(_worn(made[1]), ["attack_up"], "CONTROL: worn")
	made[0].dispel()
	_scene._refresh_auras()
	assert_eq(_worn(made[1]), [], "dispel sends no signal, so the repaint must take the arrow")


func test_the_fallen_wear_no_arrows() -> void:
	var made := _battler()
	made[0].add_debuff("Weaken", "attack", 0.7, 5)
	assert_eq(_worn(made[1]), ["attack_down"], "CONTROL: worn while standing")
	made[0].is_alive = false
	_scene._refresh_auras()
	assert_false(_worn(made[1]).has("attack_down"), "nobody lying down has an arrow over them")


func test_one_arrow_a_stat_and_none_for_a_formation() -> void:
	var up := {"effect": "a", "stat": "defense", "modifier": 1.5}
	var down := {"effect": "b", "stat": "defense", "modifier": 0.5}
	assert_eq(StatusAura.stat_arrows([up], [down]), ["defense_down"], "1.5 x 0.5 is a loss: one arrow, down")
	assert_eq(StatusAura.stat_arrows([up, up], []), ["defense_up"], "two buffs of one stat, one arrow")
	assert_eq(StatusAura.stat_arrows([{"effect": "formation_front", "stat": "attack", "modifier": 1.1}], []), [], "a posture is not a spell")
	assert_eq(StatusAura.stat_arrows([{"effect": "enraged", "stat": "crit_rate", "modifier": 1.5}], []), [], "no colour, no arrow")


func test_every_stat_with_a_colour_draws_an_arrow_both_ways() -> void:
	for stat in StatusAura.STAT_COLOR:
		for way in ["_up", "_down"]:
			assert_eq(StatusAura.motif_for(stat + way), "arrow", stat + way)


## The real route: the panels' repaint, not the helper, is what a dispel relies on.
func test_the_panels_repaint_reads_the_arrows_again() -> void:
	var src := FileAccess.get_file_as_string(SCENE_SRC)
	var at := src.find("func _update_ui() -> void:")
	assert_gt(at, -1, "CONTROL: the repaint exists")
	assert_true(src.substr(at, src.find("\nfunc ", at + 5) - at).contains("_refresh_auras()"), "the repaint reads the arrows")
