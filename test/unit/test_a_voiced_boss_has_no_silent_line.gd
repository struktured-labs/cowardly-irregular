extends GutTest

## A boss with a recorded voice speaks every panel line in it; an unrecorded new line plays as blips between voiced ones.
## On 2026-11-24 the Cartographer's new low_hp line landed unrecorded and nothing went red; this names such a line.

const MONSTERS := "res://data/monsters.json"
const BOSS_DIALOGUE := "res://data/boss_dialogue.json"
## The boss_dialogue pools that reach the battle panel as last words (BattleManager's scripted fallback).
const PANEL_POOLS := ["victory_lines", "defeat_lines", "victory_lines_stolen_key"]
## The pools a fight speaks aloud as taunts and barks (boss_taunt, BossBarks, the cadence bark); keys under "_" are notes.
const BATTLE_POOLS := ["scripted_intents", "automation_lines", "phase_transition_lines", "steal_success_lines", "opening_lines", "counter_first_line", "phase_barks", "p3_mirror_barks", "charge_barks"]


func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _voiced_speakers() -> Array:
	SoundManager.voiced_line_clip("", "")
	var out: Array = []
	for key in SoundManager._sfx_manifest:
		var e = SoundManager._sfx_manifest[key]
		if str(key).begins_with("boss_line_") and e is Dictionary and e.has("line"):
			var s := str(e.get("speaker", ""))
			if s != "" and not out.has(s):
				out.append(s)
	return out


func _has_voice(speaker: String, voices: Array) -> bool:
	for v in voices:
		if SoundManager.speaks_as(str(v), speaker):
			return true
	return false


## [speaker, text, where] for every line a panel would speak in a voiced boss's name.
func _panel_lines(voices: Array) -> Array:
	var out: Array = []
	var mon: Dictionary = _json(MONSTERS)
	if mon.has("monsters") and mon["monsters"] is Dictionary:
		mon = mon["monsters"]
	for mid in mon:
		var m = mon[mid]
		if not (m is Dictionary) or not (m.get("dialogue") is Dictionary):
			continue
		for trig in m["dialogue"]:
			var lines = m["dialogue"][trig]
			if not (lines is Array):
				continue
			for line in lines:
				var s := str(line)
				if (s.begins_with("*") and s.ends_with("*")) or not (":" in s):
					continue
				var parts := s.split(":", true, 1)
				var spk := parts[0].strip_edges()
				if _has_voice(spk, voices):
					out.append([spk, parts[1].strip_edges(), "monsters.json %s.dialogue.%s" % [mid, trig]])
	var bd: Dictionary = _json(BOSS_DIALOGUE)
	if bd.has("bosses") and bd["bosses"] is Dictionary:
		bd = bd["bosses"]
	for bid in bd:
		var b = bd[bid]
		if not (b is Dictionary):
			continue
		for pool in PANEL_POOLS:
			if not (b.get(pool) is Array):
				continue
			for line in b[pool]:
				var s := str(line).strip_edges()
				if s.begins_with("*") and s.ends_with("*"):
					continue
				var colon := s.find(": ")
				## A line with no "Name: " is spoken under the boss's own name (every Masterite's last words).
				var spk := s.substr(0, colon).strip_edges() if colon > 0 and colon <= 40 else str(b.get("display_name", ""))
				if spk == "":
					continue
				if _has_voice(spk, voices):
					out.append([spk, DialoguePrompts.spoken_line(s), "boss_dialogue.json %s.%s" % [bid, pool]])
	return out


func _strings(node: Variant, out: Array) -> void:
	if node is String:
		out.append(node)
	elif node is Array:
		for v in node:
			_strings(v, out)
	elif node is Dictionary:
		for k in node:
			if not str(k).begins_with("_") and str(k) not in ["id", "name", "bias", "description"]:
				_strings(node[k], out)


## [speaker, text, where] for every taunt and bark a fight speaks in a voiced boss's name.
func _battle_lines(voices: Array) -> Array:
	var out: Array = []
	var bd: Dictionary = _json(BOSS_DIALOGUE)
	for bid in bd:
		var b = bd[bid]
		if not (b is Dictionary):
			continue
		for pool in BATTLE_POOLS:
			var src = b.get(pool)
			if pool == "scripted_intents" and src is Array:
				src = src.map(func(i): return i.get("taunt_lines", []) if i is Dictionary else [])
			var lines: Array = []
			_strings(src, lines)
			for line in lines:
				var s := str(line).strip_edges()
				if s == "" or s.begins_with("*"):
					continue
				var colon := s.find(": ")
				var spk := s.substr(0, colon).strip_edges() if colon > 0 and colon <= 40 else str(b.get("display_name", ""))
				if spk != "" and _has_voice(spk, voices):
					out.append([spk, DialoguePrompts.spoken_line(s), "boss_dialogue.json %s.%s" % [bid, pool]])
	return out


func test_every_battle_taunt_of_a_voiced_boss_has_a_recording() -> void:
	var voices := _voiced_speakers()
	var lines := _battle_lines(voices)
	assert_gt(lines.size(), 250, "CONTROL: the voiced bosses' taunts and barks were read (%d)" % lines.size())
	var silent: Array = []
	for l in lines:
		if SoundManager.voiced_line_clip(l[0], l[1]) == "":
			silent.append("%s — %s: \"%s\"" % [l[2], l[0], l[1]])
	assert_eq(silent, [], "a voiced boss says these in battle with no recording (boss_taunt speaks them since sfx 2026-11-30); record them or make them stage directions: %s" % [silent])


func test_every_panel_line_of_a_voiced_boss_has_a_recording() -> void:
	var voices := _voiced_speakers()
	assert_gt(voices.size(), 5, "CONTROL: several bosses have recorded voices")
	var lines := _panel_lines(voices)
	assert_gt(lines.size(), 60, "CONTROL: the voiced bosses' panel lines were read")
	var silent: Array = []
	for l in lines:
		if SoundManager.voiced_line_clip(l[0], l[1]) == "":
			silent.append("%s — %s: \"%s\"" % [l[2], l[0], l[1]])
	assert_eq(silent, [], "these lines would play as blips between voiced ones; record them (cowir-sfx) or make them stage directions: %s" % [silent])


func test_a_line_from_an_unvoiced_speaker_is_not_judged() -> void:
	var voices := _voiced_speakers()
	assert_false(_has_voice("Hero", voices), "CONTROL: the party's interjections are not a boss voice")
	assert_true(_has_voice("Pyrroth, the Ember Wyrm", voices), "a titled panel name reaches the recorded voice")


func test_a_recorded_boss_line_stores_the_words_the_game_looks_up() -> void:
	SoundManager.voiced_line_clip("", "")
	var re := RegEx.new()
	re.compile("^[^:'\"]{1,40}: ['\"].*['\"]$")
	var lines := 0
	var wrapped: Array = []
	for key in SoundManager._sfx_manifest:
		var e = SoundManager._sfx_manifest[key]
		if str(key).begins_with("boss_line_") and e is Dictionary and e.has("line"):
			lines += 1
			if re.search(str(e["line"]).strip_edges()) != null:
				wrapped.append("%s: %s" % [key, e["line"]])
	assert_gt(lines, 500, "CONTROL: the recorded boss lines were read (%d)" % lines)
	assert_eq(wrapped, [], "a boss_line stores its authored 'Name: ...' wrapper, but boss_taunt looks clips up by the spoken words (DialoguePrompts.spoken_line), so it never plays: %s" % [wrapped])
