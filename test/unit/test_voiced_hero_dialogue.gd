extends GutTest

## Voiced dialogue is an opt-in setting. Hero lines in a dialogue box speak only
## when it is on and a prerendered clip exists; a missing clip stays silent text.
## Boss and NPC clips already in the manifest keep playing either way. The
## Fighter has no free-engine clips (ElevenLabs Harry; no paid calls this pass).

const SETTINGS_PATH := "user://settings.json"
## Phase 1: World 1 forced path (cowir-story). 149 hero lines; bare "..." stays silent.
const PHASE1 := [
	"res://data/cutscenes/world1_prologue.json",
	"res://data/cutscenes/world1_chapter1.json",
	"res://data/cutscenes/world1_chapter2.json",
	"res://data/cutscenes/world1_chapter3.json",
	"res://data/cutscenes/world1_briefing_skipped.json",
	"res://data/cutscenes/world1_spotlight_cleric_ch1.json",
	"res://data/cutscenes/world1_spotlight_fighter_ch2.json",
	"res://data/cutscenes/world1_spotlight_mage_ch3.json",
	"res://data/cutscenes/world1_spotlight_rogue_ch3.json",
	"res://data/cutscenes/world1_rat_king_intro.json",
	"res://data/cutscenes/world1_rat_king_defeat.json",
	"res://data/cutscenes/world1_harmonia_after_cave.json",
	"res://data/cutscenes/world1_bram_shield.json",
	"res://data/cutscenes/world1_cartographer_wraith_intro.json",
	"res://data/cutscenes/world1_warden_intro.json",
	"res://data/cutscenes/world1_warden_defeat.json",
	"res://data/cutscenes/world1_mordaine_intro.json",
	"res://data/cutscenes/world1_mordaine_speaks.json",
	"res://data/cutscenes/world1_mordaine_defeat.json",
	"res://data/cutscenes/world1_pyrroth_intro.json",
	"res://data/cutscenes/world1_glacius_intro.json",
	"res://data/cutscenes/world1_voltharion_intro.json",
	"res://data/cutscenes/world1_umbraxis_intro.json",
	"res://data/cutscenes/world1_orrery.json",
	"res://data/cutscenes/world1_epilogue.json",
	"res://data/cutscenes/world1_transition.json",
	"res://data/cutscenes/world1_tempo_intro.json",
	"res://data/cutscenes/world1_tempo_defeat.json",
	"res://data/cutscenes/world1_scriptura_rogue_door.json",
]

## Phase 1c: 12 more World 1 scenes, every non-Fighter line; their 18 Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE1C := [
	"res://data/cutscenes/world1_arbiter_defeat.json",
	"res://data/cutscenes/world1_arbiter_intro.json",
	"res://data/cutscenes/world1_chapter5.json",
	"res://data/cutscenes/world1_chapter5_forest.json",
	"res://data/cutscenes/world1_chapter7.json",
	"res://data/cutscenes/world1_chapter8.json",
	"res://data/cutscenes/world1_chapter9.json",
	"res://data/cutscenes/world1_chat_companion_loyal.json",
	"res://data/cutscenes/world1_chat_companion_stitches.json",
	"res://data/cutscenes/world1_companion_join.json",
	"res://data/cutscenes/world1_curator_intro.json",
	"res://data/cutscenes/world1_spotlight_bard_ch7.json",
]

## Phase 2a: World 2's opening scenes, every non-Fighter line; their 14 Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE2A := [
	"res://data/cutscenes/world2_chapter1.json",
	"res://data/cutscenes/world2_chapter2.json",
	"res://data/cutscenes/world2_chapter3.json",
	"res://data/cutscenes/world2_chapter4.json",
	"res://data/cutscenes/world2_chapter4_garage.json",
	"res://data/cutscenes/world2_chapter5.json",
	"res://data/cutscenes/world2_tempo_intro.json",
	"res://data/cutscenes/world2_transition.json",
]

## Phase 2b: World 2 chapters 7-8, every non-Fighter line; their 6 Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE2B := [
	"res://data/cutscenes/world2_chapter7_infrastructure.json",
	"res://data/cutscenes/world2_chapter8_memos.json",
]

## Phase 2c: the rest of World 2, every non-Fighter line; their 16 Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE2C := [
	"res://data/cutscenes/world2_arbiter_defeat.json",
	"res://data/cutscenes/world2_arbiter_intro.json",
	"res://data/cutscenes/world2_chapter11.json",
	"res://data/cutscenes/world2_curator_defeat.json",
	"res://data/cutscenes/world2_curator_intro.json",
	"res://data/cutscenes/world2_epilogue.json",
	"res://data/cutscenes/world2_fragment_arbiter.json",
	"res://data/cutscenes/world2_fragment_curator.json",
	"res://data/cutscenes/world2_fragment_tempo.json",
	"res://data/cutscenes/world2_fragment_warden.json",
	"res://data/cutscenes/world2_guidance_explore.json",
	"res://data/cutscenes/world2_maple_heights_npcs.json",
	"res://data/cutscenes/world2_oak_street_npcs.json",
	"res://data/cutscenes/world2_orrery.json",
	"res://data/cutscenes/world2_pc_association.json",
	"res://data/cutscenes/world2_pc_maintenance.json",
	"res://data/cutscenes/world2_pc_zoning.json",
	"res://data/cutscenes/world2_prologue.json",
	"res://data/cutscenes/world2_tempo_defeat.json",
	"res://data/cutscenes/world2_warden_defeat.json",
	"res://data/cutscenes/world2_warden_routine.json",
]

## Phase 3: every World 3 scene, every non-Fighter line; their Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE3 := [
	"res://data/cutscenes/world3_arbiter_defeat.json",
	"res://data/cutscenes/world3_arbiter_intro.json",
	"res://data/cutscenes/world3_brasston_npcs.json",
	"res://data/cutscenes/world3_chapter1.json",
	"res://data/cutscenes/world3_chapter2.json",
	"res://data/cutscenes/world3_chapter3.json",
	"res://data/cutscenes/world3_chapter4.json",
	"res://data/cutscenes/world3_chapter5.json",
	"res://data/cutscenes/world3_chat_clockwork_bard.json",
	"res://data/cutscenes/world3_chat_sprocket_drift.json",
	"res://data/cutscenes/world3_chat_teatime_brasston.json",
	"res://data/cutscenes/world3_curator_defeat.json",
	"res://data/cutscenes/world3_curator_intro.json",
	"res://data/cutscenes/world3_epilogue.json",
	"res://data/cutscenes/world3_fragment_arbiter.json",
	"res://data/cutscenes/world3_fragment_curator.json",
	"res://data/cutscenes/world3_fragment_tempo.json",
	"res://data/cutscenes/world3_fragment_warden.json",
	"res://data/cutscenes/world3_grand_schedule_defeat.json",
	"res://data/cutscenes/world3_grand_schedule_intro.json",
	"res://data/cutscenes/world3_guidance_mechanism.json",
	"res://data/cutscenes/world3_orrery.json",
	"res://data/cutscenes/world3_pc_calibration.json",
	"res://data/cutscenes/world3_prologue.json",
	"res://data/cutscenes/world3_requisition_defeat.json",
	"res://data/cutscenes/world3_requisition_intro.json",
	"res://data/cutscenes/world3_standing_order_defeat.json",
	"res://data/cutscenes/world3_standing_order_intro.json",
	"res://data/cutscenes/world3_tempo_defeat.json",
	"res://data/cutscenes/world3_tempo_intro.json",
	"res://data/cutscenes/world3_tolerance_limit_defeat.json",
	"res://data/cutscenes/world3_tolerance_limit_intro.json",
	"res://data/cutscenes/world3_transition.json",
	"res://data/cutscenes/world3_warden_defeat.json",
	"res://data/cutscenes/world3_warden_intro.json",
]

## Phase 4: every World 4 scene, every non-Fighter line; their Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE4 := [
	"res://data/cutscenes/world4_arbiter_defeat.json",
	"res://data/cutscenes/world4_arbiter_intro.json",
	"res://data/cutscenes/world4_assembly_boss.json",
	"res://data/cutscenes/world4_chapter1.json",
	"res://data/cutscenes/world4_chapter2.json",
	"res://data/cutscenes/world4_chapter3.json",
	"res://data/cutscenes/world4_chapter4.json",
	"res://data/cutscenes/world4_chapter5.json",
	"res://data/cutscenes/world4_chat_manifest_denial.json",
	"res://data/cutscenes/world4_chat_signal_tender.json",
	"res://data/cutscenes/world4_chat_union_pamphlet.json",
	"res://data/cutscenes/world4_curator_defeat.json",
	"res://data/cutscenes/world4_curator_intro.json",
	"res://data/cutscenes/world4_epilogue.json",
	"res://data/cutscenes/world4_guidance_director.json",
	"res://data/cutscenes/world4_orrery.json",
	"res://data/cutscenes/world4_pc_shift_change.json",
	"res://data/cutscenes/world4_prologue.json",
	"res://data/cutscenes/world4_rivet_row_npcs.json",
	"res://data/cutscenes/world4_tempo_defeat.json",
	"res://data/cutscenes/world4_tempo_intro.json",
	"res://data/cutscenes/world4_transition.json",
	"res://data/cutscenes/world4_warden_defeat.json",
	"res://data/cutscenes/world4_warden_intro.json",
]

## Phase 5: every World 5 scene, every non-Fighter line; their Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE5 := [
	"res://data/cutscenes/world5_arbiter_defeat.json",
	"res://data/cutscenes/world5_arbiter_intro.json",
	"res://data/cutscenes/world5_chapter1.json",
	"res://data/cutscenes/world5_chapter2.json",
	"res://data/cutscenes/world5_chapter3.json",
	"res://data/cutscenes/world5_chapter4.json",
	"res://data/cutscenes/world5_chapter5.json",
	"res://data/cutscenes/world5_chat_memory_leak_npc.json",
	"res://data/cutscenes/world5_chat_packet_pharmacy.json",
	"res://data/cutscenes/world5_chat_root_access.json",
	"res://data/cutscenes/world5_curator_defeat.json",
	"res://data/cutscenes/world5_curator_intro.json",
	"res://data/cutscenes/world5_epilogue.json",
	"res://data/cutscenes/world5_fragment_arbiter.json",
	"res://data/cutscenes/world5_fragment_curator.json",
	"res://data/cutscenes/world5_fragment_tempo.json",
	"res://data/cutscenes/world5_fragment_warden.json",
	"res://data/cutscenes/world5_guidance_core.json",
	"res://data/cutscenes/world5_node_prime_npcs.json",
	"res://data/cutscenes/world5_orrery.json",
	"res://data/cutscenes/world5_pc_login.json",
	"res://data/cutscenes/world5_prologue.json",
	"res://data/cutscenes/world5_root_process_boss.json",
	"res://data/cutscenes/world5_tempo_defeat.json",
	"res://data/cutscenes/world5_tempo_intro.json",
	"res://data/cutscenes/world5_transition.json",
	"res://data/cutscenes/world5_warden_defeat.json",
	"res://data/cutscenes/world5_warden_intro.json",
]

## Phase 6: every World 6 scene, every non-Fighter line; their Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE6 := [
	"res://data/cutscenes/world6_calibrant_defeat.json",
	"res://data/cutscenes/world6_calibrant_intro.json",
	"res://data/cutscenes/world6_chapter1.json",
	"res://data/cutscenes/world6_chapter2.json",
	"res://data/cutscenes/world6_chapter3.json",
	"res://data/cutscenes/world6_chat_the_color.json",
	"res://data/cutscenes/world6_chat_the_player.json",
	"res://data/cutscenes/world6_chat_the_remainder.json",
	"res://data/cutscenes/world6_ending.json",
	"res://data/cutscenes/world6_fragment_arbiter.json",
	"res://data/cutscenes/world6_fragment_curator.json",
	"res://data/cutscenes/world6_fragment_tempo.json",
	"res://data/cutscenes/world6_fragment_warden.json",
	"res://data/cutscenes/world6_guidance_question.json",
	"res://data/cutscenes/world6_null_chamber_boss.json",
	"res://data/cutscenes/world6_orrery.json",
	"res://data/cutscenes/world6_pc_negative_space.json",
	"res://data/cutscenes/world6_prologue.json",
	"res://data/cutscenes/world6_vertex_npcs.json",
]

## Phase 1d: the two event chats #425 added, every non-Fighter line; their Fighter lines wait on Harry (sfx 2026-12-02).
const PHASE1D := [
	"res://data/cutscenes/event_chat_cave_stair_trope.json",
	"res://data/cutscenes/event_chat_first_dungeon_loot.json",
]

## Phase 1b: 11 World 1 event chats (83 hero lines). Fighter Harry approved 2026-11-30.
const PHASE1B := [
	"res://data/cutscenes/event_chat_dragon_cave.json",
	"res://data/cutscenes/event_chat_first_autobattle.json",
	"res://data/cutscenes/event_chat_first_group_attack.json",
	"res://data/cutscenes/event_chat_one_hp_victory.json",
	"res://data/cutscenes/event_chat_level_10.json",
	"res://data/cutscenes/event_chat_rare_drop.json",
	"res://data/cutscenes/event_chat_first_magic_shop.json",
	"res://data/cutscenes/event_chat_first_party_wipe.json",
	"res://data/cutscenes/event_chat_share_code.json",
	"res://data/cutscenes/event_chat_fool_marks_three.json",
	"res://data/cutscenes/event_chat_tent_rules.json",
]

var _backup: PackedByteArray = PackedByteArray()
var _had_file := false
var _saved_flag := false


func before_each() -> void:
	_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_file = not _backup.is_empty()
	_saved_flag = bool(GameState.voiced_dialogue_enabled) if GameState and "voiced_dialogue_enabled" in GameState else false
	if GameState and "voiced_dialogue_enabled" in GameState:
		GameState.voiced_dialogue_enabled = false
	if SoundManager:
		SoundManager.stop_voiced_line()


func after_each() -> void:
	if SoundManager:
		SoundManager.stop_voiced_line()
	if GameState and "voiced_dialogue_enabled" in GameState:
		GameState.voiced_dialogue_enabled = _saved_flag
	if _had_file:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


func _lines_in(path: String) -> Array:
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	var acc: Array = []
	_walk(data, acc)
	return acc


func _walk(obj, acc: Array) -> void:
	if obj is Dictionary:
		if obj.has("speaker") and obj.has("text") and typeof(obj["text"]) == TYPE_STRING:
			acc.append({"speaker": str(obj.get("speaker", "")), "text": str(obj["text"])})
		for k in obj.keys():
			_walk(obj[k], acc)
	elif obj is Array:
		for v in obj:
			_walk(v, acc)


func test_default_is_off() -> void:
	var fresh = load("res://src/meta/GameState.gd").new()
	add_child_autofree(fresh)
	assert_true("voiced_dialogue_enabled" in fresh, "GameState must carry voiced_dialogue_enabled")
	assert_false(bool(fresh.voiced_dialogue_enabled), "Voiced dialogue defaults Off, like left/right confirm")


func test_absent_settings_key_stays_off() -> void:
	# An older settings.json has no key. It must not inherit On from a dirty GameState.
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	assert_not_null(f, "can write a legacy settings.json")
	f.store_string('{"version": 2, "text_speed": "normal"}')
	f.close()
	GameState.voiced_dialogue_enabled = true
	var ss = get_tree().root.get_node_or_null("SaveSystem")
	assert_not_null(ss, "SaveSystem autoload")
	ss.load_settings()
	assert_false(bool(GameState.voiced_dialogue_enabled), "an old settings.json must not turn voices on")


func test_setting_survives_save_and_load() -> void:
	GameState.voiced_dialogue_enabled = true
	var ss = get_tree().root.get_node_or_null("SaveSystem")
	assert_not_null(ss, "SaveSystem autoload")
	ss.save_settings()
	GameState.voiced_dialogue_enabled = false
	ss.load_settings()
	assert_true(bool(GameState.voiced_dialogue_enabled), "the toggle must reload with the other settings")


func test_settings_menu_has_the_row() -> void:
	var menu = load("res://src/ui/SettingsMenu.gd").new()
	add_child_autofree(menu)
	await get_tree().process_frame
	var found := false
	for item in menu._settings_items:
		if item is Dictionary and str(item.get("id", "")) == "voiced_dialogue":
			found = true
			break
	assert_true(found, "Settings must list a Voiced Dialogue toggle")
	assert_false(bool(menu.voiced_dialogue_enabled), "the menu must seed Off from GameState")


func test_phase1_non_fighter_lines_have_clips() -> void:
	var missing: PackedStringArray = []
	var seen := 0
	for path in PHASE1:
		for entry in _lines_in(path):
			var speaker := str(entry["speaker"])
			if not SoundManager.is_party_speaker(speaker):
				continue
			if SoundManager.party_job_id(speaker) == "fighter":
				continue
			if SoundManager.is_ellipsis_only_line(str(entry["text"])):
				assert_eq(
					SoundManager.voiced_line_clip(speaker, str(entry["text"])),
					"",
					"bare '...' lines stay silent: %s" % entry["text"]
				)
				continue
			seen += 1
			if SoundManager.voiced_line_clip(speaker, str(entry["text"])) == "":
				missing.append("%s: %s" % [speaker, entry["text"]])
	assert_gt(seen, 0, "Phase 1 must contain party lines")
	assert_eq(missing.size(), 0, "every non-Fighter Phase 1 hero line needs a clip (missing: %s)" % ", ".join(missing))


func test_fighter_phase1_lines_have_clips() -> void:
	var missing: PackedStringArray = []
	var fighter_lines := 0
	for path in PHASE1:
		for entry in _lines_in(path):
			if SoundManager.party_job_id(str(entry["speaker"])) != "fighter":
				continue
			if SoundManager.is_ellipsis_only_line(str(entry["text"])):
				assert_eq(
					SoundManager.voiced_line_clip(str(entry["speaker"]), str(entry["text"])),
					"",
					"bare '...' lines stay silent: %s" % entry["text"]
				)
				continue
			fighter_lines += 1
			if SoundManager.voiced_line_clip(str(entry["speaker"]), str(entry["text"])) == "":
				missing.append("%s: %s" % [entry["speaker"], entry["text"]])
	assert_gt(fighter_lines, 0, "Phase 1 includes Fighter lines")
	assert_eq(missing.size(), 0, "every Phase 1 Fighter line needs a Harry clip (missing: %s)" % ", ".join(missing))


func test_phase1b_non_fighter_lines_have_clips() -> void:
	var missing: PackedStringArray = []
	var seen := 0
	for path in PHASE1B:
		for entry in _lines_in(path):
			var speaker := str(entry["speaker"])
			if not SoundManager.is_party_speaker(speaker):
				continue
			if SoundManager.party_job_id(speaker) == "fighter":
				continue
			if SoundManager.is_ellipsis_only_line(str(entry["text"])):
				assert_eq(
					SoundManager.voiced_line_clip(speaker, str(entry["text"])),
					"",
					"bare '...' lines stay silent: %s" % entry["text"]
				)
				continue
			seen += 1
			if SoundManager.voiced_line_clip(speaker, str(entry["text"])) == "":
				missing.append("%s: %s" % [speaker, entry["text"]])
	assert_gt(seen, 0, "Phase 1b must contain party lines")
	assert_eq(missing.size(), 0, "every non-Fighter Phase 1b hero line needs a clip (missing: %s)" % ", ".join(missing))


## [lines seen, missing] for every non-Fighter, non-"..." party line in the given scenes.
func _non_fighter_gaps(paths: Array) -> Array:
	var missing: PackedStringArray = []
	var seen := 0
	for path in paths:
		for entry in _lines_in(path):
			var speaker := str(entry["speaker"])
			if not SoundManager.is_party_speaker(speaker) or SoundManager.party_job_id(speaker) == "fighter":
				continue
			if SoundManager.is_ellipsis_only_line(str(entry["text"])):
				continue
			seen += 1
			if SoundManager.voiced_line_clip(speaker, str(entry["text"])) == "":
				missing.append("%s: %s" % [speaker, entry["text"]])
	return [seen, missing]


func test_phase1c_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE1C)
	assert_gt(r[0], 50, "CONTROL: Phase 1c's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 1c hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase2a_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE2A)
	assert_gt(r[0], 60, "CONTROL: Phase 2a's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 2a hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase2b_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE2B)
	assert_gt(r[0], 30, "CONTROL: Phase 2b's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 2b hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase2c_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE2C)
	assert_gt(r[0], 60, "CONTROL: Phase 2c's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 2c hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase3_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE3)
	assert_gt(r[0], 150, "CONTROL: Phase 3's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 3 hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase4_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE4)
	assert_gt(r[0], 120, "CONTROL: Phase 4's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 4 hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase5_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE5)
	assert_gt(r[0], 90, "CONTROL: Phase 5's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 5 hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase6_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE6)
	assert_gt(r[0], 65, "CONTROL: Phase 6's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 6 hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_phase1d_non_fighter_lines_have_clips() -> void:
	var r := _non_fighter_gaps(PHASE1D)
	assert_gt(r[0], 4, "CONTROL: Phase 1d's party lines were read (%d)" % r[0])
	assert_eq(r[1].size(), 0, "every non-Fighter Phase 1d hero line needs a clip (missing: %s)" % ", ".join(r[1]))


func test_fighter_phase1b_lines_have_clips() -> void:
	var missing: PackedStringArray = []
	var fighter_lines := 0
	for path in PHASE1B:
		for entry in _lines_in(path):
			if SoundManager.party_job_id(str(entry["speaker"])) != "fighter":
				continue
			if SoundManager.is_ellipsis_only_line(str(entry["text"])):
				assert_eq(
					SoundManager.voiced_line_clip(str(entry["speaker"]), str(entry["text"])),
					"",
					"bare '...' lines stay silent: %s" % entry["text"]
				)
				continue
			fighter_lines += 1
			if SoundManager.voiced_line_clip(str(entry["speaker"]), str(entry["text"])) == "":
				missing.append("%s: %s" % [entry["speaker"], entry["text"]])
	assert_gt(fighter_lines, 0, "Phase 1b includes Fighter lines")
	assert_eq(missing.size(), 0, "every Phase 1b Fighter line needs a Harry clip (missing: %s)" % ", ".join(missing))


func test_hero_line_is_silent_when_the_toggle_is_off() -> void:
	GameState.voiced_dialogue_enabled = false
	var clip := SoundManager.voiced_line_clip("Cleric", "A calling is a calling. You don't second-guess it.")
	assert_ne(clip, "", "CONTROL: the Cleric's prologue line is recorded")
	var sec: float = SoundManager.play_dialogue_box_line("Cleric", "A calling is a calling. You don't second-guess it.", self)
	assert_eq(sec, 0.0, "a hero line must stay silent while Voiced dialogue is Off")
	assert_false(SoundManager.is_voiced_line_playing(), "no clip plays while the toggle is Off")


func test_hero_line_speaks_when_the_toggle_is_on() -> void:
	GameState.voiced_dialogue_enabled = true
	var sec: float = SoundManager.play_dialogue_box_line("Cleric", "A calling is a calling. You don't second-guess it.", self)
	assert_gt(sec, 0.0, "a recorded hero line must speak when Voiced dialogue is On")
	assert_true(SoundManager.is_voiced_line_playing(), "the dialogue-box hook must actually start the clip")
	SoundManager.stop_voiced_line(self)
	assert_false(SoundManager.is_voiced_line_playing(), "advance/skip must stop the clip")


func test_missing_clip_stays_silent_with_the_toggle_on() -> void:
	GameState.voiced_dialogue_enabled = true
	var sec: float = SoundManager.play_dialogue_box_line("Mage", "This line was never recorded.", self)
	assert_eq(sec, 0.0, "a hero line without a clip stays silent text")
	assert_false(SoundManager.is_voiced_line_playing(), "a miss must not start a previous clip")


func test_boss_clip_still_speaks_when_the_toggle_is_off() -> void:
	GameState.voiced_dialogue_enabled = false
	var line := "SQUEAK! (How DARE you mock the royal lineage!)"
	assert_ne(SoundManager.voiced_line_clip("Cave Rat King", line), "", "CONTROL: the Rat King intro line is recorded")
	var sec: float = SoundManager.play_dialogue_box_line("Cave Rat King", line, self)
	assert_gt(sec, 0.0, "boss/NPC clips already in the pack must still speak with the toggle Off")
	assert_true(SoundManager.is_voiced_line_playing(), "the Rat King must actually speak")
	SoundManager.stop_voiced_line(self)


func test_world_names_still_count_as_the_party() -> void:
	assert_eq(SoundManager.party_job_id("Cleric"), "cleric")
	assert_eq(SoundManager.party_job_id("School Nurse"), "cleric")
	assert_eq(SoundManager.party_job_id("Compiler"), "mage")
	assert_eq(SoundManager.party_job_id("Fighter"), "fighter")
	assert_false(SoundManager.is_party_speaker("Cave Rat King"))
	assert_false(SoundManager.is_party_speaker("Elder Theron"))


func test_dialogue_hooks_go_through_the_toggle() -> void:
	var cut := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDialogue.gd")
	assert_true(cut.contains("play_dialogue_box_line"), "CutsceneDialogue must use the toggle-aware hook")
	var battle := FileAccess.get_file_as_string("res://src/ui/BattleDialogue.gd")
	assert_true(battle.contains("play_dialogue_box_line"), "BattleDialogue must use the toggle-aware hook")
