extends GutTest

## struktured 2026-11-30 via cowir-main 29781: Pyrroth's signature kit. Each move gets a telegraph, a counter that
## works, and damage that lands when the counter is not played. Magma Eruption: a glow turn, then a party-wide
## eruption that Defer halves and a stun chokes off. Ember Brand: the marked hero's next fire lands double; Purgatio
## or an ice hit on Pyrroth clears it. Inferno Rage: below 50% HP he takes a new face and acts faster.

const PYRROTH := "fire_dragon"
const MAGMA := "magma_eruption"
const BRAND := "ember_brand"

var _bm: Node = null
var _saved_players: Array = []
var _saved_enemies: Array = []


func before_each() -> void:
	seed(20261130)
	_bm = get_node("/root/BattleManager")
	_saved_players = _bm.player_party.duplicate()
	_saved_enemies = _bm.enemy_party.duplicate()


func after_each() -> void:
	_bm.player_party.assign(_saved_players)
	_bm.enemy_party.assign(_saved_enemies)


func _row() -> Dictionary:
	return EncounterSystem.monster_database.get(PYRROTH, {})


func _pyrroth(hp_ratio: float) -> Combatant:
	var st: Dictionary = _row().get("stats", {})
	var c := Combatant.new()
	c.initialize({"name": "Pyrroth", "max_hp": int(st.get("max_hp", 5000)), "max_mp": int(st.get("max_mp", 120)),
		"attack": int(st.get("attack", 300)), "defense": int(st.get("defense", 150)), "magic": int(st.get("magic", 250)),
		"magic_defense": int(st.get("magic_defense", 90)), "speed": int(st.get("speed", 16))})
	add_child_autofree(c)
	c.job = {"abilities": (_row().get("abilities", []) as Array).duplicate()}
	c.set_meta("monster_type", PYRROTH)
	c.current_hp = int(c.max_hp * hp_ratio)
	c.current_mp = c.max_mp
	return c


func _hero(name_str: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": name_str, "max_hp": 99999, "max_mp": 0, "attack": 30, "defense": 60, "magic": 10,
		"magic_defense": 60, "speed": 10})
	add_child_autofree(c)
	return c


func _seat(boss: Combatant, heroes: Array) -> void:
	_bm.enemy_party.assign([boss])
	_bm.player_party.assign(heroes)


## HP a hero lost to one cast of `aid` by `boss`; reseeded so paired casts roll the same 0.9-1.1 variance.
func _cast_loss(boss: Combatant, hero: Combatant, aid: String) -> int:
	var before := hero.current_hp
	seed(4242)
	_bm._execute_magic_ability(boss, JobSystem.get_ability(aid), [hero])
	return before - hero.current_hp


func test_floor_every_symbol_this_file_reaches() -> void:
	for m in ["_ultimate_action", "_ultimate_ability_of", "_ultimate_is_charging", "_on_ultimate_status",
			"_execute_magic_ability", "_douse_ember_brands", "_poll_boss_phase_triggers", "_apply_face_stat_scale"]:
		assert_true(_bm.has_method(m), "BattleManager.%s exists" % m)
	var hero := _hero("probe")
	assert_true(hero.has_method("spend_ember_brand"), "Combatant.spend_ember_brand exists")
	assert_true(BattleManager.ESUNA_AILMENTS.has(BRAND), "Purgatio's list names the brand")


func test_the_kit_is_his() -> void:
	var kit: Array = _row().get("abilities", [])
	for aid in [MAGMA, BRAND, "inferno_rage"]:
		assert_true(aid in kit, "%s is in Pyrroth's kit" % aid)
	var sigs: Dictionary = _row().get("fx_signatures", {})
	var seqs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vfx_sequences.json"))["sequences"]
	for aid in [MAGMA, BRAND]:
		var s: Dictionary = sigs.get(aid, {})
		assert_ne(str(s.get("card", {}).get("title", "")), "", "%s has a title card" % aid)
		assert_true(seqs.has(str(s.get("sequence", ""))), "%s's sequence %s exists" % [aid, s.get("sequence", "")])


func test_magma_telegraphs_a_turn_then_hits_the_whole_party() -> void:
	var boss := _pyrroth(1.0)
	var heroes := [_hero("A"), _hero("B"), _hero("C")]
	assert_eq(str(_bm._ultimate_ability_of(boss).get("id", "")), MAGMA, "Magma Eruption is his telegraphed signature")
	var pick: Dictionary = {}
	var turns := 0
	while pick.is_empty() and turns < 200:
		pick = _bm._ultimate_action(boss, heroes, true)
		turns += 1
	assert_eq(str(pick.get("type", "")), "charge", "at full HP the first thing it does is glow, a turn the party sees")
	var release: Dictionary = _bm._ultimate_action(boss, heroes, true)
	assert_eq(str(release.get("ability_id", "")), MAGMA, "the next turn releases it")
	assert_eq((release.get("targets", []) as Array).size(), heroes.size(), "on every hero")


func test_the_ladder_never_erupts_without_the_glow() -> void:
	var boss := _pyrroth(1.0)
	var heroes := [_hero("A"), _hero("B")]
	var unannounced := 0
	var brand_seen := 0
	for i in 300:
		boss.set_meta("_ult", {"phase": "build", "uses": 3, "turns": 0, "ready_turn": 0})
		boss.current_mp = boss.max_mp
		var pick: Dictionary = _bm.enemy_choice(boss, [boss], heroes)
		var aid := str(pick.get("ability_id", ""))
		if aid == MAGMA and str(pick.get("type", "")) != "charge":
			unannounced += 1
		if aid == BRAND:
			brand_seen += 1
	assert_eq(unannounced, 0, "the ladder never casts Magma Eruption unannounced")
	assert_gt(brand_seen, 0, "CONTROL: the ladder does pick his other new move")


func test_defer_halves_the_eruption() -> void:
	var boss := _pyrroth(1.0)
	var braced := _hero("Braced")
	var open := _hero("Open")
	_seat(boss, [braced, open])
	braced.is_defending = true
	var braced_loss := _cast_loss(boss, braced, MAGMA)
	var open_loss := _cast_loss(boss, open, MAGMA)
	assert_gt(open_loss, 0, "CONTROL: an unbraced hero takes the eruption")
	assert_almost_eq(float(braced_loss) / float(open_loss), 0.5, 0.05, "Defer takes half (braced %d, open %d)" % [braced_loss, open_loss])


func test_a_stun_chokes_the_glow() -> void:
	var boss := _pyrroth(1.0)
	var heroes := [_hero("A")]
	boss.set_meta("_ult", {"phase": "charging", "uses": 0, "turns": 3, "ready_turn": 0})
	assert_true(_bm._ultimate_is_charging(boss), "CONTROL: glowing before the stun")
	_bm._on_ultimate_status("stun", boss)
	assert_false(_bm._ultimate_is_charging(boss), "a stun breaks the glow")
	assert_ne(str(_bm._ultimate_action(boss, heroes, true).get("type", "")), "ability", "no eruption after the break")


func test_the_brand_doubles_the_next_fire_then_is_spent() -> void:
	var boss := _pyrroth(1.0)
	var marked := _hero("Marked")
	var control := _hero("Control")
	_seat(boss, [marked, control])
	_bm._execute_magic_ability(boss, JobSystem.get_ability(BRAND), [marked])
	assert_true(marked.has_status(BRAND), "Ember Brand lands on its target")
	var control_loss := _cast_loss(boss, control, "fire_breath")
	var marked_loss := _cast_loss(boss, marked, "fire_breath")
	assert_gt(control_loss, 0, "CONTROL: fire lands on the unmarked hero")
	## The doubling is applied before defence, and the damage curve is convex, so the landed ratio sits a little above 2.
	var ratio: float = float(marked_loss) / float(control_loss)
	assert_between(ratio, 1.9, 2.3, "the brand doubles it (%d vs %d)" % [marked_loss, control_loss])
	assert_false(marked.has_status(BRAND), "and is spent by that hit")
	var after := _cast_loss(boss, marked, "fire_breath")
	assert_almost_eq(float(after) / float(control_loss), 1.0, 0.1, "the next fire is ordinary again")


func test_non_fire_does_not_spend_the_brand() -> void:
	var hero := _hero("Marked")
	hero.add_status(BRAND, 3)
	assert_almost_eq(hero.calculate_elemental_modifier("ice"), 1.0, 0.001, "ice is untouched by the brand")
	hero.take_elemental_damage(100, "ice")
	assert_true(hero.has_status(BRAND), "and does not spend it")
	assert_almost_eq(hero.calculate_elemental_modifier("fire"), 2.0, 0.001, "CONTROL: fire still reads double")


func test_purgatio_scrubs_the_brand() -> void:
	var boss := _pyrroth(1.0)
	var cleric := _hero("Cleric")
	var marked := _hero("Marked")
	_seat(boss, [cleric, marked])
	marked.add_status(BRAND, 3)
	assert_true(marked.has_status(BRAND), "CONTROL: branded before the cleanse")
	_bm._execute_support_ability(cleric, JobSystem.get_ability("esuna"), [marked])
	assert_false(marked.has_status(BRAND), "Purgatio removes it")


func test_ice_on_pyrroth_douses_every_brand() -> void:
	var boss := _pyrroth(1.0)
	var a := _hero("A")
	var b := _hero("B")
	_seat(boss, [a, b])
	a.add_status(BRAND, 3)
	b.add_status(BRAND, 3)
	_bm._douse_ember_brands(boss, 50, false, "fire", 1.0)
	assert_true(a.has_status(BRAND), "CONTROL: fire on him douses nothing")
	_bm._douse_ember_brands(a, 50, false, "ice", 1.0)
	assert_true(a.has_status(BRAND), "CONTROL: ice on a hero is not ice on him")
	_bm.damage_dealt.emit(boss, 50, false, "ice", 1.5)
	assert_false(a.has_status(BRAND), "an ice hit on Pyrroth douses A's brand")
	assert_false(b.has_status(BRAND), "and B's")


func test_inferno_rage_takes_over_below_half() -> void:
	var boss := _pyrroth(0.6)
	_seat(boss, [_hero("A")])
	var speed0 := boss.speed
	_bm._poll_boss_phase_triggers()
	assert_eq(boss.speed, speed0, "CONTROL: nothing changes above half")
	boss.current_hp = int(boss.max_hp * 0.45)
	_bm._poll_boss_phase_triggers()
	assert_eq(boss.speed, int(round(speed0 * 1.5)), "below half he acts faster (%d -> %d)" % [speed0, boss.speed])
	assert_false("tail_sweep" in (boss.job["abilities"] as Array), "the enraged kit drops the tail for fire")
	assert_true(MAGMA in (boss.job["abilities"] as Array), "and keeps the eruption")
	_bm._poll_boss_phase_triggers()
	assert_eq(boss.speed, int(round(speed0 * 1.5)), "the face lands once, not every poll")


## --- story's lines are read, not copied (cowir-story 29801): each beat says a line from boss_dialogue's own pool ---

var _said: Array = []


func _hear(_boss, line) -> void:
	_said.append(str(line))


func _listen() -> void:
	_said.clear()
	if not _bm.boss_taunt.is_connected(_hear):
		_bm.boss_taunt.connect(_hear)


func _pool(aid: String, kind: String) -> Array:
	var sigs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))["pyrroth"].get("signatures", {})
	return (sigs.get(aid, {}) as Dictionary).get(kind + "_lines", [])


func _said_from(aid: String, kind: String) -> bool:
	var pool := _pool(aid, kind)
	for l in _said:
		if l in pool:
			return true
	return false


func after_all() -> void:
	if _bm != null and _bm.boss_taunt.is_connected(_hear):
		_bm.boss_taunt.disconnect(_hear)
	if _bm != null and _bm.battle_log_message.is_connected(_log):
		_bm.battle_log_message.disconnect(_log)


func test_floor_the_line_wiring() -> void:
	for m in ["_signature_line", "_signature_say", "_signature_speaker", "_say_signature_cast", "_execute_ultimate_charge", "_apply_boss_face"]:
		assert_true(_bm.has_method(m), "BattleManager.%s exists" % m)
	assert_true(get_node("/root/BossDialogue").has_method("get_signature_lines"), "BossDialogue.get_signature_lines exists")
	assert_false(JobSystem.get_ability(MAGMA)["boss_ultimate"].has("charge_bark"), "no copied bark: the glow line is story's pool")


func test_every_signature_has_spoken_lines_and_a_miss_says_nothing() -> void:
	var boss := _pyrroth(1.0)
	for aid in [MAGMA, BRAND, "inferno_rage"]:
		for kind in ["telegraph", "hit"]:
			var line: String = _bm._signature_line(boss, aid, kind)
			assert_ne(line, "", "%s has a spoken %s line" % [aid, kind])
			assert_false(line.begins_with("*"), "narration is never voiced (%s %s)" % [aid, kind])
	assert_ne(_bm._signature_line(boss, MAGMA, "counter"), "", "Magma has counter lines")
	assert_ne(_bm._signature_line(boss, BRAND, "counter"), "", "Brand has counter lines")
	assert_eq(_bm._signature_line(boss, "fire_breath", "hit"), "", "CONTROL: a move with no signature says nothing")


func test_the_glow_and_the_choke_say_their_lines() -> void:
	var boss := _pyrroth(1.0)
	_seat(boss, [_hero("A")])
	_listen()
	_bm._execute_ultimate_charge(boss, MAGMA, _bm._ultimate_config(JobSystem.get_ability(MAGMA)))
	assert_true(_said_from(MAGMA, "telegraph"), "the glow turn says a telegraph line: %s" % [_said])
	_listen()
	boss.set_meta("_ult", {"phase": "charging", "uses": 0, "turns": 3, "ready_turn": 0})
	_bm._on_ultimate_status("stun", boss)
	assert_true(_said_from(MAGMA, "counter"), "a choked eruption says a counter line: %s" % [_said])


func test_braced_says_counter_and_unbraced_says_hit() -> void:
	var boss := _pyrroth(1.0)
	var a := _hero("A")
	_seat(boss, [a])
	_listen()
	_bm._execute_magic_ability(boss, JobSystem.get_ability(MAGMA), [a])
	assert_true(_said_from(MAGMA, "hit"), "unbraced: a hit line")
	assert_false(_said_from(MAGMA, "counter"), "and not a counter line")
	a.is_defending = true
	_listen()
	_bm._execute_magic_ability(boss, JobSystem.get_ability(MAGMA), [a])
	assert_true(_said_from(MAGMA, "counter"), "braced: a counter line, the payoff for playing it by hand")


func test_the_brand_lands_detonates_and_is_answered_out_loud() -> void:
	var boss := _pyrroth(1.0)
	var cleric := _hero("Cleric")
	var a := _hero("A")
	_seat(boss, [cleric, a])
	_listen()
	_bm._execute_magic_ability(boss, JobSystem.get_ability(BRAND), [a])
	assert_true(_said_from(BRAND, "telegraph"), "the brand landing says a telegraph line")
	_listen()
	_bm._execute_magic_ability(boss, JobSystem.get_ability("fire_breath"), [a])
	assert_true(_said_from(BRAND, "hit"), "the brand detonating says a hit line")
	a.add_status(BRAND, 3)
	_listen()
	_bm._execute_support_ability(cleric, JobSystem.get_ability("esuna"), [a])
	assert_true(_said_from(BRAND, "counter"), "Purgatio on a brand: a counter line")
	a.add_status(BRAND, 3)
	_listen()
	_bm._douse_ember_brands(boss, 40, false, "ice", 1.5)
	assert_true(_said_from(BRAND, "counter"), "an ice douse: a counter line")


func test_the_enraged_face_speaks_then_rages() -> void:
	var boss := _pyrroth(0.4)
	_seat(boss, [_hero("A")])
	_listen()
	_bm._poll_boss_phase_triggers()
	assert_true(_said_from("inferno_rage", "telegraph"), "the face lands with a telegraph line")
	_listen()
	_bm._execute_support_ability(boss, JobSystem.get_ability("inferno_rage"), [boss])
	assert_true(_said_from("inferno_rage", "hit"), "Inferno Rage cast under the enrage says a hit line")
	var calm := _pyrroth(1.0)
	_seat(calm, [_hero("B")])
	_listen()
	_bm._execute_support_ability(calm, JobSystem.get_ability("inferno_rage"), [calm])
	assert_false(_said_from("inferno_rage", "hit"), "CONTROL: before the face, the buff says nothing")


## --- the phase change is logged in story's own narration, not as "takes the face of Inferno Rage" ---

var _logged: Array = []


func _log(line) -> void:
	_logged.append(str(line))


func test_the_enrage_is_logged_as_story_wrote_it() -> void:
	assert_true(_bm.has_method("_signature_narration"), "FLOOR: BattleManager._signature_narration exists")
	var boss := _pyrroth(0.4)
	_seat(boss, [_hero("A")])
	var narration: String = _bm._signature_narration(boss, "inferno_rage", "telegraph")
	assert_ne(narration, "", "story wrote a narration line for the enrage")
	assert_false(narration.contains("*"), "the asterisks are markup, not text")
	assert_eq(_bm._signature_narration(boss, "fire_breath", "telegraph"), "", "CONTROL: a move with no signature has none")
	_logged.clear()
	_bm.battle_log_message.connect(_log)
	_bm._poll_boss_phase_triggers()
	_bm.battle_log_message.disconnect(_log)
	var joined: String = "\n".join(_logged)
	assert_true(joined.contains(narration), "the log carries it: %s" % [_logged])
	assert_false(joined.contains("takes the face of"), "and not the Calibrant's wording")
