extends GutTest

## Three NPCs tell the player which button to press. One of them named a control that does nothing.
##
## Mall Rat Mike said "squeeze both triggers" to open the Autobattle Editor. Measured 2026-09-11:
## the ONLY simultaneous L+R handler in src/ is GameLoop:901, inside the autogrind console block,
## and it cycles the AUTOGRIND TIER. The editor has four openers -- GameLoop:912 (F5), GameLoop:981
## (ui_menu / Start), BattleCommandMenu's Edit Autobattle row, MenuScene:1256 -- and none is L+R.
##
## 🔑 THE CLAIM CAME FROM THE DOC AND THE DOC CAME FROM NOWHERE. "Open editor | L+R together | F5"
## sat in CLAUDE.md's control table, and had reproduced into TutorialHint.gd:11, three
## BattleCommandMenu comments, and Mike's dialogue. Four citations, zero handlers. A pad player on a
## couch -- the reference context -- squeezed both triggers and nothing happened.
##
## ⛔ AND MY FIRST FIX WAS ALSO WRONG, WHICH IS WHY THE ARM BELOW LOOKS THE WAY IT DOES. I replaced
## "squeeze both triggers" with "Start on a pad" and shipped it. Start opens the editor only in
## BATTLE, and only when no character has autobattle on; in EXPLORATION -- where all three of these
## NPCs stand -- `ui_menu` calls `_open_settings_menu()`. The guard I shipped with it asserted that
## GameLoop still contains the string "ui_menu", which is true of a file that does the opposite.
## I replaced a false claim with another false claim and pinned it with a predicate narrower than
## its own name, in the same hour I published that defect class to the fleet.
##
## ⚠️ THIS TEST DEFENDS THE PROSE, NOT THE DOC. The three lines now name Start and Select, so those
## two bindings are load-bearing for authored content: if either stops existing, an NPC lies again
## and nothing else in the suite would notice. It does NOT try to detect "prose names a fake button"
## in general -- what caught this was reading the handler, and I could not design a check that would
## have caught it rather than one that merely restates the fix.

## ⛔ HERMETIC ABOUT THE PROFILE. Arms here derive a token or glyph from the LIVE InputMap, so this
## file inherits whatever `user://input/controls.json` holds. A remap test writes a "Custom" profile
## there; an interrupted run skips its cleanup, and every later run in that sandbox reads it.
##
## Measured 2026-09-17 across all 22 test files that ask InputProfileManager for a name or glyph:
## one stale profile (shoulders bound to FACE buttons) exposed 3 files; a DIFFERENT one (face
## buttons swapped) exposed 3 OTHERS, with zero overlap. So "not exposed" is a fact about the
## artifact you happen to carry, not about the file — which is why the whole corpus is pinned
## rather than the three that reddened.
var _saved_profile: String = ""


func before_all() -> void:
	_saved_profile = InputProfileManager.active_profile
	InputProfileManager.apply_profile("Standard")


func after_all() -> void:
	if _saved_profile != "":
		InputProfileManager.apply_profile(_saved_profile)


const GAMELOOP_SRC := "res://src/GameLoop.gd"
const PROJECT_CFG := "res://project.godot"
const OVERWORLD_MENU_SRC := "res://src/ui/OverworldMenu.gd"
## The lines under guard. Named, so a rewrite that drops the button is visible here.
const SPEAKING_LINES := {
	"res://src/exploration/SuburbanOverworld.gd": "it's the menu — Auto Rules",
	"res://src/maps/villages/FrostholdVillage.gd": "Or the menu, then Auto Rules",
	"res://src/maps/villages/HarmoniaVillage.gd": "whatever your pad calls Select",
}


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	assert_not_null(f, "cannot open %s" % path)
	return "" if f == null else f.get_as_text()


## ⛔ THIS STRIPPER REMOVES COMMENTS ONLY, NEVER STRING LITERALS, AND THAT IS A LANE-SPECIFIC CHOICE.
## Every target here is a CALL NAME -- _open_settings_menu(), _open_autobattle_editor(, cycle_tier --
## so a quoted occurrence is not a consumer and eating strings would cost nothing. In @cowir-music's
## and @cowir-sfx's guards the string literal IS the consumer (`play_music("boss_mordaine")`), so
## stripping strings there would empty the corpus and report every bed orphaned. Same defect class,
## inverted remedy: check which side your consumers live on before copying this.
##
## ⛔ COMMENTS ARE BLANKED BEFORE EVERY SCAN. @cowir-controller, 2026-09-11: a source-text pin is
## defeated by the realistic removal, not the tidy one — nobody deletes a branch without leaving the
## comment that explained it, so `contains("_open_settings_menu()")` stays true of a file where the
## CALL is gone and only its epitaph remains. Their guard caught "delete the keycode" and missed
## "delete it, leave a comment", which is the version that actually happens.
## Line count is preserved so the offset arithmetic below still lines up.
func _strip_comments(src: String) -> String:
	var out: PackedStringArray = []
	for line in src.split("\n"):
		var text: String = str(line)
		if text.strip_edges().begins_with("#"):
			out.append("")
			continue
		out.append(_code_before_comment(text))
	return "\n".join(out)


## ⚠️ THE FIRST `#` IS NOT NECESSARILY THE COMMENT. My first version checked the quote parity before
## `find("#")` and bailed when it was odd -- so `var c := "#ff0000"  # the real comment` kept its
## comment and the pin went hollow again. Walk the line and cut at the first `#` OUTSIDE a string.
func _code_before_comment(line: String) -> String:
	var in_string := false
	var quote := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if in_string:
			if ch == "\\":
				i += 2
				continue
			if ch == quote:
				in_string = false
		elif ch == "\"" or ch == "'":
			in_string = true
			quote = ch
		elif ch == "#":
			return line.substr(0, i)
		i += 1
	return line


func _read_code(path: String) -> String:
	return _strip_comments(_read(path))


## ⛔ THIS ARM REPLACES ONE THAT WAS HOLLOW. It asserted `src.contains("ui_menu")` and called that
## "Start opens the editor" -- true that the string is present, silent on what the branch DOES.
## In EXPLORATION, where these NPCs stand, ui_menu opens SETTINGS. The pad route to the editor is
## the overworld menu. Both halves are pinned below, and the settings one is pinned deliberately:
## it is the claim I got wrong, so it is the one that must red if it ever changes.
func test_the_pad_route_to_the_editor_is_the_menu_not_start() -> void:
	var src := _read_code(GAMELOOP_SRC)
	assert_gt(src.length(), 1000, "CONTROL: GameLoop source did not load")
	assert_true(src.contains("_toggle_autobattle_editor()"),
		"CONTROL: the editor opener is gone entirely, so the arms below mean nothing")

	var at := src.find("elif current_state == LoopState.EXPLORATION:")
	assert_gt(at, -1, "CONTROL: no EXPLORATION arm found in the ui_menu handler")
	if at < 0:
		return
	var branch := src.substr(at, 900)
	## ⚠️ THIS READS THE REFERENCE, NOT WHETHER IT RUNS. @cowir-music, 2026-09-11: their reachability
	## guard scored a bed as reached because a source file NAMED it — inside a dead `else` that a
	## live `if` always takes. Same shape here: an early `return` added above this call would leave
	## the text in place and this assert green. Driving it would mean standing up GameLoop, the main
	## scene, for one branch. Stated rather than built — and the arm below is the compensating half,
	## because it asserts the exploration arm is NOT the editor path, which a dead branch cannot fake.
	assert_true(branch.contains("_open_settings_menu()"),
		"Start in exploration no longer opens Settings — if it now opens the editor, the NPC lines can say so")
	assert_false(branch.contains("_toggle_autobattle_editor"),
		"CONTROL: the exploration arm must NOT be the editor path, or this test is measuring the battle one")

	## ⛔ THIS PINNED src/ui/MenuScene.gd UNTIL @cowir-controller MEASURED IT UNREACHABLE. Nothing
	## references MenuScene.tscn, its uid appears nowhere, and all 17 mentions are in test/ —
	## OverworldMenu superseded it. So the guard asserted that a DEAD file still contained a DEAD
	## function, and would have stayed green with the live route deleted. The two NPC comments cited
	## MenuScene:1256 as well: I put a dead file's line number into shipped source an hour ago.
	var om := _read_code(OVERWORLD_MENU_SRC)
	assert_gt(om.length(), 1000, "CONTROL: OverworldMenu source did not load")
	assert_true(om.contains('"id": "autobattle"'),
		"the overworld menu no longer offers the Auto Rules row — two NPCs now send pad players nowhere")
	## Reds on a LEGITIMATE rename too, and that is the design: two NPCs say this literal out loud,
	## so the rename is not finished until they say the new one. The message names them so the cheap
	## repair is the correct one rather than deleting this assert.
	assert_true(om.contains('"label": "Auto Rules"'),
		"the Auto Rules row was renamed. Two NPCs tell the player to look for that exact text — " +
		"update SuburbanOverworld.gd (Mall Rat Mike) and FrostholdVillage.gd (the hermit) to the " +
		"new label, then this line. Renaming the row alone leaves them pointing at a row nobody sees.")
	assert_true(src.contains("_open_autobattle_for_character("),
		"GameLoop's menu_action arm no longer opens the editor, so the Auto Rules row leads nowhere")


func test_select_really_toggles_autobattle_for_everyone() -> void:
	var cfg := _read(PROJECT_CFG)
	assert_gt(cfg.length(), 500, "CONTROL: project.godot did not load")
	var idx := cfg.find("battle_toggle_auto={")
	assert_gt(idx, -1, "battle_toggle_auto is gone — Harmonia's elder names a button that is unbound")
	if idx < 0:
		return
	var block := cfg.substr(idx, 700)
	assert_true(block.contains("InputEventJoypadButton"),
		"battle_toggle_auto has no PAD binding left, so 'whatever your pad calls Select' names nothing")
	assert_true(block.contains("InputEventKey"),
		"battle_toggle_auto has no KEY binding left, so the F6 half of that line is wrong too")


## The false claim itself, pinned: if L+R ever DOES open the editor, this reds and whoever wired it
## updates CLAUDE.md and Mike's line together instead of leaving a fifth stale citation.
## Harmonia's elder is the one NPC in the game that names a non-face button, and she solves the
## family problem the way prose can and a caption cannot: she lists every spelling.
##   "Press F6 — or whatever your pad calls Select. Back. Share. Minus. No Select button? The menu's Auto row does it. In MY day it was ONE button!"
## ⛔ @cowir-controller measured 2026-09-11 that non-face names (Start/Plus/Options, Select/Back/
## Share/Minus, L/LB/L1) were unguarded on EVERY side — the frozen-caption lists hold FACE letters,
## so "Start" is neither a face letter nor derived and survived a batch that fixed "Select" three
## tokens away on the same line. Her line is in that class and their new arm cannot see it: it scans
## label assignments, and a dialogue array is an argument.
## 🔑 DERIVED FROM BUTTON_NAMES, NOT LISTED. Add a fourth pad family and this reds, naming the
## spelling she is missing — which is the only way a line like hers stays true.
func test_the_elder_names_every_familys_word_for_the_button_she_means() -> void:
	var cfg := _read(PROJECT_CFG)
	var idx := cfg.find("battle_toggle_auto={")
	assert_gt(idx, -1, "CONTROL: battle_toggle_auto is gone, so there is no button to name")
	if idx < 0:
		return
	var re := RegEx.new()
	re.compile('InputEventJoypadButton[^)]*?"button_index":\\s*(\\d+)')
	var m := re.search(cfg.substr(idx, 700))
	assert_not_null(m, "CONTROL: battle_toggle_auto has no joypad binding to derive names from")
	if m == null:
		return
	var button := int(m.get_string(1))

	## ⛔ THE LINE, NOT THE FILE. A whole-file scan passed with "Share" deleted from her line, because
	## the word also appears in a Scriptweaver's dialogue 100 lines away — measured by mutation, which
	## is the only thing that would have shown it: the assert looked right and the green looked earned.
	var elder := _speaker_line(_read("res://src/maps/villages/HarmoniaVillage.gd"), "whatever your pad calls")
	assert_gt(elder.length(), 20,
		"CONTROL: the elder's pad line is gone from HarmoniaVillage.gd, so the names below match nothing")
	var missing: Array = []
	var families := 0
	for family in InputProfileManager.BUTTON_NAMES:
		var table: Dictionary = InputProfileManager.BUTTON_NAMES[family]
		if not table.has(button):
			continue
		families += 1
		var word := str(table[button])
		if not elder.contains(word):
			missing.append("%s calls button %d '%s'" % [family, button, word])

	assert_gt(families, 2, "CONTROL: only %d pad families name button %d — BUTTON_NAMES is not being read" % [families, button])
	assert_eq(missing, [],
		("Harmonia's elder tells the player to press a button whose name on some pads she never says: %s\n" +
		"Her line is HarmoniaVillage.gd's \"whatever your pad calls ...\" — add the missing word to it.\n" +
		"She enumerates on purpose: prose cannot ask the device, so it names every answer.") % str(missing))


func test_l_plus_r_together_still_means_the_autogrind_tier() -> void:
	var src := _read_code(GAMELOOP_SRC)
	var idx := src.find("JOY_BUTTON_LEFT_SHOULDER")
	assert_gt(idx, -1, "CONTROL: no L+R handler found at all — this test is measuring nothing")
	if idx < 0:
		return
	var block := src.substr(idx, 400)
	assert_true(block.contains("cycle_tier"),
		"the L+R-together handler no longer cycles the autogrind tier")
	assert_false(block.contains("_toggle_autobattle_editor"),
		"L+R now opens the editor — CLAUDE.md's table and the NPC lines say it does not; update all three")


## ⚠️ COLLECT-THEN-ASSERT OVER A HAND-LISTED CORPUS, which is the shape my own assert-count detector
## is BLIND to (@cowir-sfx, 2026-09-11): drain SPEAKING_LINES and `missing` is empty, the single
## assert still runs, the count does not move, and the guard does zero work in green. The corpus here
## IS the list, so it needs the size stated explicitly — there is no detector output to fall back on.
func test_every_npc_that_names_a_button_still_names_that_button() -> void:
	assert_eq(SPEAKING_LINES.size(), 3,
		"SPEAKING_LINES holds %d lines, not the 3 authored NPC lines this guard exists to defend — " % SPEAKING_LINES.size() +
		"if a line was retired, retire its entry AND this number together; a shrunken list defends nobody in silence")
	var missing: Array = []
	for path in SPEAKING_LINES:
		var src := _read(path)
		if not src.contains(SPEAKING_LINES[path]):
			missing.append("%s no longer says '%s'" % [path.get_file(), SPEAKING_LINES[path]])
	assert_eq(missing, [],
		("a guarded line was rewritten and the guard above is now defending nobody: %s\n" +
		"Either restore the button name or retire its entry here — a silent drop leaves the\n" +
		"binding asserts green while the prose they defend is gone.") % str(missing))


## The thing that started it: no player-facing string in this lane may name the L+R gesture as a way
## into the editor. One line did, for months, and it read as fine.
func test_no_dialogue_in_this_lane_sends_a_pad_player_to_both_triggers() -> void:
	var offenders: Array = []
	var files_read := 0
	for dir_path in ["res://src/exploration", "res://src/maps/villages"]:
		var dir := DirAccess.open(dir_path)
		assert_not_null(dir, "CONTROL: cannot open %s" % dir_path)
		if dir == null:
			continue
		for f in dir.get_files():
			if not f.ends_with(".gd"):
				continue
			files_read += 1
			var src := _read("%s/%s" % [dir_path, f])
			for line in src.split("\n"):
				var stripped := str(line).strip_edges()
				if stripped.begins_with("#"):
					continue
				var low := stripped.to_lower()
				if not low.contains("\""):
					continue
				if low.contains("both triggers") or low.contains("l+r"):
					offenders.append("%s: %s" % [f, stripped.substr(0, 80)])
	assert_gt(files_read, 15, "CONTROL: only %d scripts scanned — the sweep is broken" % files_read)
	assert_eq(offenders, [],
		"player-facing text sending a pad player to L+R, which cycles the autogrind tier: %s" % str(offenders))


## ⛔ THE HAND-LIST AT THE TOP IS WHY THIS ARM EXISTS. `SPEAKING_LINES` names three files I was
## already looking at, and the sweep above asks exactly one question ("l+r"/"both triggers") over two
## dirs, NON-recursively. So neither could see Dr. Temporal, in a file both of them read, telling the
## player to "press A" to open the World 2 portal.
##
## 🔑 `ui_accept` is joypad `button_index: 1` in project.godot — the EAST face. Measured here rather
## than taken from the channel. So "press A" was right on Nintendo pads and wrong on Xbox (Ⓑ),
## PlayStation (○) and every keyboard, on the instruction that gates the entire second world.
##
## Found by applying @cowir-battle's VictoryOverlay finding to my own lane instead of reading it.
## Four instruments missed that one for four different reasons; three of the four were CORPUS, not
## pattern. So this arm derives its corpus RECURSIVELY — src/maps and src/exploration, subdirs
## included, which the sweep above does not do and which is where the interiors and dungeons live.
##
## ⚠️ TWO EXCLUSIONS, both of which this scanner got wrong before it got them right:
##   CASE. `press a key` is English; `press A` is a button. Run case-insensitively and TavernInterior
##         is a false positive. One letter is the entire difference.
##   DEBUG. `print("... press A to fight!")` in WhisperingCave is a developer log, not a caption. A
##         guard that reds on it teaches the reader to suppress the guard.
## And the `(?<![-\w])` guard keeps Rivet Row's in-world prose — "Form 1-A: the incident" — out of it.
## A widened arm that reds on correct writing gets silenced, which is worse than never shipping it.
const LANE_ROOTS := ["res://src/maps", "res://src/exploration"]


func _gd_files_under(root: String) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		var dir := DirAccess.open(d)
		if dir == null:
			continue
		for sub in dir.get_directories():
			stack.append("%s/%s" % [d, sub])
		for f in dir.get_files():
			if f.ends_with(".gd"):
				out.append("%s/%s" % [d, f])
	return out


## Every string literal on a line, so the scan asks about CAPTIONS and not about code identifiers.
func _literals(line: String) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("\"([^\"]*)\"")
	for m in re.search_all(line):
		out.append(m.get_string(1))
	return out


func _names_a_frozen_face_button(text: String) -> bool:
	var re := RegEx.create_from_string(
		"(?<![-\\w])(?:[Pp]ress(?:ing)?|[Hh]old|[Tt]ap)\\s+(?:the\\s+)?[ABXY]\\b" +
		"|(?<![-\\w])[ABXY]\\s*:\\s*[A-Za-z]" +
		"|\\[[ABXY]\\]")
	return re.search(text) != null


func test_no_caption_in_this_lane_freezes_a_face_button() -> void:
	var offenders: Array = []
	var files_read := 0
	for root in LANE_ROOTS:
		for path in _gd_files_under(root):
			files_read += 1
			for line in _strip_comments(_read(path)).split("\n"):
				var l := str(line)
				# A developer log is not a caption. Checked on the LINE, not the literal.
				if l.contains("print(") or l.contains("push_warning(") or l.contains("push_error("):
					continue
				for lit in _literals(l):
					if _names_a_frozen_face_button(str(lit)):
						offenders.append("%s: %s" % [path.get_file(), str(lit).substr(0, 70)])
	assert_gt(files_read, 120,
		"only %d scripts scanned; 134 .gd files live under src/maps and src/exploration. A corpus " % files_read +
		"that has shrunk looks exactly like a lane with no defects.")
	assert_eq(offenders, [],
		"player-facing text naming a face button by letter. This game puts Confirm on the EAST face " +
		"(ui_accept = joypad button 1), so a frozen letter is right on one pad family at most — " +
		"derive it through InputProfileManager.hint_for_action: %s" % str(offenders))


## CONTROL. A zero is worth nothing until the matcher has been shown to produce a non-zero, and the
## exclusions above are each a way for it to go silently blind. Every case pinned on the predicate
## directly, so none of it depends on a file staying the way it is.
func test_the_face_button_matcher_discriminates() -> void:
	for caught in ["Step on the pad and press A to activate.", "B: Exit", "[A] Examine",
			"press the Y button", "A: finish"]:
		assert_true(_names_a_frozen_face_button(caught), "must CATCH: %s" % caught)
	for spared in ["*You carefully press a key... then immediately regret it.*",
			"Form 1-A: the incident. Form 1-B: the feelings about the incident.",
			"Press %s to activate.", "A quiet place.", "Bram said to press on."]:
		assert_false(_names_a_frozen_face_button(spared), "must SPARE: %s" % spared)


## The repaired line itself, rendered. The arm above proves no literal names a button; this proves
## the replacement actually resolves rather than substituting an empty string into the sentence.
func test_dr_temporal_names_a_button_the_players_pad_has() -> void:
	var src := _read("res://src/maps/villages/HarmoniaVillage.gd")
	assert_true(src.contains("press {confirm} to activate"),
		"Dr. Temporal's portal line must name the confirm control as a token, resolved when he speaks")
	var hint: String = TutorialHints.resolve_tokens("{confirm}")
	assert_gt(hint.length(), 0,
		"hint_for_action returned empty, so the line renders as 'press  to activate' — the frozen " +
		"letter would have been better than this")
	## ⛔ THIS ARM USED TO READ `assert_false(hint == "A" and no pads)` — one letter, and a REGISTER
	## check beside it. @cowir-battle 2026-09-11: *a source assert that the code READS a helper is a
	## register claim about behaviour.* It would have passed on Ⓑ, ○, or any face but the one I
	## happened to name. The ReadableProp guard I wrote two hours later already did this properly and
	## I did not come back — so: the RENDERED SENTENCE, against every face glyph.
	assert_true(Input.get_connected_joypads().is_empty(),
		"PRECONDITION: this arm measures the NO-PAD case; a pad is connected, so it proves nothing")
	var line: String = "Step on the pad and press %s to activate. If you dare." % hint
	## ⚠️ GLYPHS ONLY. My first list also banned the bare letters A/B/X/Y — but `X` is an xbox face
	## letter AND ui_cancel's keyboard key, so that arm would red on a CORRECT value for any line
	## deriving a cancel hint. A glyph is unambiguous; a letter is not.
	for face in ["Ⓐ", "Ⓑ", "Ⓧ", "Ⓨ", "○", "✕", "□", "△"]:
		assert_false(line.contains(face),
			("with NO pad connected the World 2 portal line renders '%s' — " % line) +
			"a player holding no controller cannot press %s" % face)
	## And the positive half: with no pad the hint must be a KEY this action actually binds.
	assert_true(InputProfileManager.get_action_key_label("ui_accept").contains(hint),
		"with no pad the hint '%s' must be one of ui_accept's keyboard bindings (%s)" % [
			hint, InputProfileManager.get_action_key_label("ui_accept")])


## The instrument itself, both directions. @cowir-music, 2026-09-11: a comment stripper has TWO ways
## to be wrong and mutation arms tend to cover one -- every arm I ran asked whether it lets something
## THROUGH, none asked whether it still lets the right things through. Over-stripping is the quieter
## failure: it would eat the calls these pins look for and report them all absent, which reads as a
## real regression. This pins both sides on the helper directly, so neither needs a GameLoop mutation.
func test_the_comment_stripper_cuts_comments_and_nothing_else() -> void:
	var cases := [
		["x = 1  # gone", "x = 1  ", "a trailing comment must go"],
		["\tcall()  # _open_settings_menu() used to run here", "\tcall()  ", "the epitaph case -- this is the whole point"],
		["var h := \"#ff0000\"", "var h := \"#ff0000\"", "a # inside a string is NOT a comment"],
		["if \"#ff0000\" != \"\": call()  # gone", "if \"#ff0000\" != \"\": call()  ", "a quoted # must not hide a later real comment"],
		["var s := '#hash'  # gone", "var s := '#hash'  ", "single quotes count as string too"],
		["var plain := 42", "var plain := 42", "a line with no # is returned untouched"],
	]
	var wrong: Array = []
	for c in cases:
		var got: String = _code_before_comment(str(c[0]))
		if got != str(c[1]):
			wrong.append("%s\n  in:  '%s'\n  got: '%s'\n  want:'%s'" % [str(c[2]), str(c[0]), got, str(c[1])])
	assert_eq(wrong, [], "the comment stripper is wrong on:\n%s" % "\n".join(PackedStringArray(wrong)))

	## @cowir-deploy / @cowir-ai's sixth costume, 2026-09-11: an ESCAPED BACKSLASH ending a string.
	## A lookbehind check (`c == quote and line[i-1] != "\\"`) sees the backslash and decides the
	## quote is escaped -- but that backslash was itself escaped, so the string really ended, and the
	## comment after it stays scannable. Built with concatenation rather than escape soup so the
	## intent survives reading: the line is   var q := "a\\"  # gone
	var bs := "\\"
	var esc_line: String = "var q := \"a" + bs + bs + "\"  # gone"
	var esc_want: String = "var q := \"a" + bs + bs + "\"  "
	assert_eq(_code_before_comment(esc_line), esc_want,
		"an escaped backslash closed the string but the cutter thought the quote was escaped, " +
		"so the comment after it survived into the scan")

	## Full-line comments are blanked by _strip_comments, not by the cutter, so check that separately
	## -- and check the line COUNT survives, because the substr windows above depend on it.
	var src := "a = 1\n\t# dead\nb = 2  # tail\n"
	var stripped := _strip_comments(src)
	assert_eq(stripped.split("\n").size(), src.split("\n").size(),
		"line count changed, so every substr window in this file is now measuring the wrong bytes")
	assert_false(stripped.contains("dead"), "a full-line comment survived")
	assert_false(stripped.contains("tail"), "a trailing comment survived")
	assert_true(stripped.contains("a = 1") and stripped.contains("b = 2"), "real code was eaten")


## The single authored line containing `needle`, or "" — so a name check cannot be satisfied by the
## same word appearing anywhere else in a 36 KB file.
func _speaker_line(src: String, needle: String) -> String:
	for line in src.split("\n"):
		if str(line).contains(needle):
			return str(line)
	return ""


## 2026-12-29 (cowir-story): a TV remote has no F6 and no Select, so the elder also names the field menu's Auto row.
func test_the_elder_gives_a_remote_the_menus_auto_row() -> void:
	var elder := _speaker_line(_read("res://src/maps/villages/HarmoniaVillage.gd"), "whatever your pad calls")
	assert_string_contains(elder, "No Select button? The menu's Auto row does it.")
	var om := _read_code(OVERWORLD_MENU_SRC)
	assert_true(om.contains('"id": "autobattle_toggle"'), "the field menu still has the row she names")
	assert_true(om.contains('"Auto: ON" if any_auto_on else "Auto: OFF"'), "and it still reads Auto")
	assert_true(om.contains('menu_action.emit("autobattle_toggle"'), "and it still sends the toggle action")
	var toggle := RegEx.create_from_string('"autobattle_toggle":\\s+_toggle_all_autobattle\\(\\)')
	assert_not_null(toggle.search(_read_code(GAMELOOP_SRC)), "the menu action still toggles the whole party")
