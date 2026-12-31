extends GutTest

## Castle Harmonia F3 draws 1-3 from [shadow_knight (miniboss), meta_knight (boss)], and the battle used the FIRST boss-or-miniboss
## in line: a shadow knight drawn first took the Meta Knight's song, last words and name (~1 in 5 of his fights, cowir-music 2026-12-30).
## The spawner stamps is_boss AND is_miniboss on both, so the rank reads the catalog (cowir-battle's read).

const SceneScript := preload("res://src/battle/BattleScene.gd")
const Preloader := preload("res://src/battle/BattlePreloader.gd")
const F3 := ["shadow_knight@L22", "meta_knight@L23"]

var _pool: Array[String] = []
var _prefix := ""


func before_each() -> void:
	_pool = EncounterSystem.current_enemy_pool.duplicate()
	_prefix = EncounterSystem.current_area_prefix


func after_each() -> void:
	EncounterSystem.current_enemy_pool = _pool
	EncounterSystem.current_area_prefix = _prefix


func test_the_catalog_still_says_who_is_the_boss() -> void:
	var db: Dictionary = EncounterSystem.monster_database
	assert_true(bool(db.get("meta_knight", {}).get("boss", false)), "CONTROL: the Meta Knight is boss:true")
	assert_false(bool(db.get("shadow_knight", {}).get("boss", false)), "CONTROL: the shadow knight is not boss:true")
	assert_true(bool(db.get("shadow_knight", {}).get("miniboss", false)), "CONTROL: the shadow knight is a miniboss")


func test_a_boss_outranks_a_miniboss_then_line_order() -> void:
	var db: Dictionary = EncounterSystem.monster_database
	assert_eq(BattleEnemySpawner.lead_boss_index(["shadow_knight", "meta_knight"], [true, true], db), 1)
	assert_eq(BattleEnemySpawner.lead_boss_index(["shadow_knight", "shadow_knight", "meta_knight"], [true, true, true], db), 2)
	assert_eq(BattleEnemySpawner.lead_boss_index(["meta_knight", "shadow_knight"], [true, true], db), 0)
	assert_eq(BattleEnemySpawner.lead_boss_index(["shadow_knight", "shadow_knight"], [true, true], db), 0, "CONTROL: two minibosses, the first leads")
	assert_eq(BattleEnemySpawner.lead_boss_index(["slime", "shadow_knight"], [false, true], db), 1, "CONTROL: an unflagged enemy never leads")
	assert_eq(BattleEnemySpawner.lead_boss_index(["slime", "bat"], [false, false], db), -1, "CONTROL: no boss, no lead")
	assert_eq(BattleEnemySpawner.lead_boss_index(["shadow_knight@L22", "meta_knight@L23"], [true, true], db), 1, "a floor-levelled id is still its species")


func test_the_song_the_last_words_and_the_name_follow_the_boss() -> void:
	var scene: Node = autofree(SceneScript.new())
	var shadow := _enemy("shadow_knight", "Shadow Knight")
	var meta := _enemy("meta_knight", "Meta Knight")
	scene.test_enemies.clear()
	scene.test_enemies.append(shadow)
	scene.test_enemies.append(meta)
	assert_eq(scene._get_boss_type(), "meta_knight", "the song: a shadow knight drawn first took the Meta Knight's theme")
	assert_eq(scene._boss_combatant(), meta, "the last words and voice")
	assert_eq(scene._boss_monster_id(), "meta_knight")
	assert_eq(scene._gloat_speaker_name(true), "Meta Knight", "the name on those words")
	var other := _enemy("shadow_knight", "Shadow Knight B")
	scene.test_enemies.clear()
	scene.test_enemies.append(shadow)
	scene.test_enemies.append(other)
	assert_eq(scene._get_boss_type(), "shadow_knight", "CONTROL: without the boss, the first miniboss leads")
	assert_eq(scene._gloat_speaker_name(true), "Shadow Knight", "CONTROL: and speaks")


func test_every_f3_draw_with_him_plays_his_song() -> void:
	EncounterSystem.current_enemy_pool.assign(F3)
	seed(946)
	var with_him := 0
	var his_song := 0
	var first_in_line := 0
	for n in 2000:
		var ids: Array = []
		for d in EncounterSystem.generate_enemy_party():
			ids.append(EncounterSystem.spawn_base_id(str((d as Dictionary).get("id", ""))))
		if not ids.has("meta_knight"):
			continue
		with_him += 1
		if ids[0] == "meta_knight":
			first_in_line += 1
		if Preloader.boss_track(ids, "medieval") == "boss_meta_knight":
			his_song += 1
	gut.p("F3, 2000 seeded draws: he fights in %d; he was first in line (the old rule's song) in %d; his song now plays in %d" % [with_him, first_in_line, his_song])
	assert_gt(with_him, 800, "CONTROL: he is drawn on F3")
	assert_lt(first_in_line, with_him, "CONTROL: some draws put a shadow knight ahead of him")
	assert_eq(his_song, with_him, "every fight he is in plays his song")


func test_the_preload_reads_a_floor_levelled_id_as_its_species() -> void:
	assert_eq(Preloader.boss_track(["shadow_knight@L22", "meta_knight@L23"], "medieval"), "boss_meta_knight")
	assert_eq(Preloader.boss_track(["shadow_knight@L22"], "medieval"), "battle_dark_knight", "CONTROL: a levelled miniboss still brings its own song")


func _enemy(id: String, shown: String) -> Combatant:
	var e := Combatant.new()
	e.combatant_name = shown
	e.set_meta("monster_type", id)
	e.set_meta("is_boss", true)
	e.set_meta("is_miniboss", true)
	return autofree(e)
