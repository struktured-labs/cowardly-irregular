extends GutTest

## A boss's signature lines are authored as  Name: 'words'  and recorded as the words. The bubble stripped the wrapper
## and the voice did not, so every signature line was shown and never heard (found in sfx's play seat, 2026-12-01).

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const KINDS := ["telegraph", "hit", "counter"]

var _guard: RefCounted = null
var _saved_scale: float = 1.0
var _saved_wedged: bool = false


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()
	_saved_scale = Engine.time_scale
	_saved_wedged = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	_quiet()


func after_each() -> void:
	_quiet()
	Engine.time_scale = _saved_scale
	SoundManager._audio_mixer_wedged = _saved_wedged
	if _guard != null:
		_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _quiet() -> void:
	SoundManager.stop_voice()
	SoundManager.stop_voiced_line()
	for b in BattleSpeechBubble._live:
		if is_instance_valid(b):
			b.free()
	BattleSpeechBubble._live.clear()


func _pyrroth() -> Combatant:
	var c: Combatant = Combatant.new()
	add_child_autofree(c)
	c.initialize({"name": "Pyrroth", "max_hp": 100, "max_mp": 100, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	c.set_meta("monster_type", "fire_dragon")
	c.set_meta("is_boss", true)
	return c


## Every spoken signature line, as authored: [boss id, ability id, raw line].
func _signed_lines() -> Array:
	var out: Array = []
	var bd: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))
	if not bd is Dictionary:
		return out
	for boss_id in (bd as Dictionary):
		var entry: Variant = bd[boss_id]
		var sigs: Variant = (entry as Dictionary).get("signatures", {}) if entry is Dictionary else {}
		if not sigs is Dictionary:
			continue
		for ability_id in (sigs as Dictionary):
			for kind in KINDS:
				for l in BossDialogue.get_signature_lines(str(boss_id), str(ability_id)).get(kind, []):
					if not str(l).begins_with("*"):
						out.append([str(boss_id), str(ability_id), str(l)])
	return out


func test_the_floor_names_what_this_file_drives() -> void:
	assert_true(BossDialogue.has_method("get_signature_lines"), "BossDialogue.get_signature_lines is gone")
	assert_true(BattleManager.has_signal("boss_cadence_bark"), "BattleManager.boss_cadence_bark is gone")
	assert_true(SoundManager.has_method("play_voiced_line") and SoundManager.has_method("is_voiced_line_playing"), "the voiced-line seam is gone")
	assert_gt(_signed_lines().size(), 10, "VOID: no boss authors a spoken signature line, so nothing below is judged")


func test_every_signed_line_finds_its_recording_by_its_words() -> void:
	var silent: Array = []
	var wrapped := 0
	for row in _signed_lines():
		var raw: String = row[2]
		var words: String = DialoguePrompts.spoken_line(raw)
		if words != raw:
			wrapped += 1
		var speaker: String = raw.split(":", true, 1)[0].strip_edges() if words != raw else ""
		if speaker == "" or SoundManager.voiced_line_clip(speaker, words) == "":
			silent.append("%s.%s: %s" % [row[0], row[1], raw])
	assert_gt(wrapped, 10, "CONTROL: the signature lines are authored in the wrapped Name: '...' form this file is about")
	assert_eq(silent, [], "these signature lines have no recording under their own words (re-render, cowir-sfx): %s" % [silent])


func test_a_wrapped_line_is_voiced_by_the_battle_scene() -> void:
	var rows := _signed_lines().filter(func(r): return r[0] == "pyrroth")
	assert_gt(rows.size(), 0, "PREMISE: Pyrroth authors signature lines")
	if rows.is_empty():
		return
	var raw: String = rows[0][2]
	assert_eq(SoundManager.voiced_line_clip("Pyrroth", raw), "", "CONTROL: the line as authored, wrapper and all, matches no recording")
	assert_ne(SoundManager.voiced_line_clip("Pyrroth", DialoguePrompts.spoken_line(raw)), "", "CONTROL: its words do")
	var boss := _pyrroth()
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	Engine.time_scale = 1.0
	_quiet()
	assert_false(SoundManager.is_voiced_line_playing(), "CONTROL: nothing is speaking before the line")
	BattleManager.boss_cadence_bark.emit(boss, raw)
	assert_true(SoundManager.is_voiced_line_playing(), "a signature line sent as authored must be heard, not only shown")
