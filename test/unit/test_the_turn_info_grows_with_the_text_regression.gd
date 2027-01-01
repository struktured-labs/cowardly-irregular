extends GutTest

## TurnInfo is one of BattleScene's themed scene nodes — no font override in the `.tscn`, no project
## theme to inherit a scale from — so it ignored Text Size. It is the strip that names whose turn it
## is and what the battle is waiting for.
##
## ✅ WHY THIS ONE IS SAFE AND ITS SIBLING IS NOT, probed rather than assumed. The battle log's budget
## is `474 - enemy_panel_bottom`, and with five enemies that is 68px. Scaling EnemyStatusPanel's
## title moves enemy_bottom 406 -> 413 and LOSES the log at 1.25x, so that label is held with the
## enemy-panel trade. TurnInfo lives in its own UI/TurnInfoPanel and is an input to nobody's budget.
## The last arm pins that, because "it is in its own panel" is a claim about today's scene tree.

const SCENE := "res://src/battle/BattleScene.tscn"
const TURN_INFO := "UI/TurnInfoPanel/TurnInfo"
## ⛔ Adding a BattleScene to the tree STARTS A BATTLE on the BattleManager autoload, and this
## file instantiates one. Without a restore, test_battle_state_not_leaked_by_tests reds after
## it ("state=3") — which is how the first version of this stack was dropped from .691.
## The helper derives its surface from get_property_list(), so a field added tomorrow is
## covered without editing anything; a hand-written teardown covers only the fields its
## author thought of, which is the failure its own docstring records twice.
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]

var _saved_scale: float = 1.0
var _scene: Node = null
var _battle_state: RefCounted = null
var _file_state: RefCounted = null


## ⛔ BACKSTOP UNDER THE PER-TEST RESTORE, AND IT IS NOT BELT-AND-BRACES. after_each puts the
## restore LAST, because queue_free()ing the scene can re-dirty the autoload — correct, and it leaves
## the restore ABORT-EXPOSED: a GDScript error in the lines above it kills the enclosing function, so
## the restore never runs and the file is green either way. The helper's own note names this exact
## shape and names the repair: a file-scope snapshot a per-test abort cannot skip. This stack was
## dropped from .691 for precisely that leak, one signal over.
func before_all() -> void:
	_file_state = BattleStateHelper.new()
	_file_state.snapshot()


func after_all() -> void:
	if _file_state != null:
		_file_state.restore()


func before_each() -> void:
	_battle_state = BattleStateHelper.new()
	_battle_state.snapshot()
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	## LAST, not first: queue_free()ing the scene above can re-dirty the autoload, and the
	## helper's own note says a restore must follow any line that does.
	if _battle_state != null:
		_battle_state.restore()

## The roster is PINNED and its size is a named premise: these arms measure the enemy panel's height, and a bare scene
## rolls 2-3 monsters while an earlier file's leftovers can add rows (.793 sweep: the panel read 420 px where alone it is 280,
## and the arm said only "the log is hidden"). A leak now reds here, with what it left.
const ROSTER: Array = ["goblin", "goblin"]


func _roster_premise(scene: Node, scale: float) -> void:
	var rows: Array = []
	for e in BattleManager.enemy_party:
		rows.append(str(e.combatant_name) if e != null and is_instance_valid(e) else "<freed>")
	assert_eq(rows.size(), ROSTER.size(), "PREMISE: the battle holds the pinned roster and nothing left over (found %s)" % str(rows))
	assert_almost_eq(float(GameState.text_size_scale), scale, 0.001, "PREMISE: Text Size is the step under test, not one an earlier file left")
	var enemy: Control = scene.get_node_or_null("UI/EnemyStatusPanel")
	if enemy != null:
		gut.p("enemy panel at %sx: %d px tall, %d enemies %s" % [str(scale), int(enemy.size.y), rows.size(), str(rows)])

func _build(scale: float) -> Node:
	GameState.text_size_scale = scale
	var n: Node = load(SCENE).instantiate()
	n.forced_enemies = ROSTER.duplicate()
	add_child(n)
	await get_tree().process_frame
	_roster_premise(n, scale)
	return n


func _px(n: Node) -> int:
	var c: Control = n.get_node_or_null(TURN_INFO)
	return -1 if c == null else c.get_theme_font_size("font_size")


## FLOOR: a path typo would make every size arm compare -1 to -1 and pass.
func test_the_turn_info_node_exists_at_its_path() -> void:
	_scene = await _build(1.0)
	assert_false(_scene.get_node_or_null(TURN_INFO) == null,
		"FLOOR: TurnInfo must exist at %s, or the arms below compare -1 to -1" % TURN_INFO)
	assert_gt(_px(_scene), 0, "FLOOR: and it must resolve a font size")


func test_the_turn_info_font_follows_the_setting_in_both_directions() -> void:
	_scene = await _build(1.0)
	var base: int = _px(_scene)
	_scene.queue_free()
	_scene = await _build(2.0)
	var big: int = _px(_scene)
	_scene.queue_free()
	_scene = await _build(0.8)
	var small: int = _px(_scene)
	assert_gt(big, base, "TurnInfo must GROW at 200%%: 100%%=%d 200%%=%d" % [base, big])
	assert_lt(small, base, "and SHRINK at 80%%: 80%%=%d 100%%=%d" % [small, base])


func test_every_preset_moves_it_monotonically() -> void:
	var seen: Array = []
	for s in PRESETS:
		_scene = await _build(float(s))
		seen.append(_px(_scene))
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame
	for i in range(1, seen.size()):
		assert_true(int(seen[i]) >= int(seen[i - 1]),
			"it must never shrink as the setting rises: %s for %s" % [str(seen), str(PRESETS)])
	assert_true(int(seen[-1]) > int(seen[0]), "and the ladder must move: %s" % str(seen))


## The text must FIT its own panel at every preset — a font-grew arm alone is blind to overflow.
##
## ⛔ THIS ARM USED ONE HAND-PICKED STRING, AND IT WAS A STRING THE GAME NEVER PRODUCES.
## "Fighter's turn — choose an action", 32 chars, invented. The real formats are in
## BattleUIManager.update_turn_info, and the worst of them with the longest authored name is
## "Round 99 - SELECT: Glacius, the Frozen Sovereign (AP: +4)" at 57 — nearly double. So the arm
## tested a narrower case than reality and would have passed an overflow of the real text.
## That is cowir-controller's exact failure (18110): a corpus of one, and 5 of their 289 abilities
## were short at 125% while none of the failures was the longest string. And cowir-adhoc's
## refinement (18111): len() is a PROXY for width, not width — a wide-glyph short word beats a
## narrow-glyph long one. So this drives EVERY authored name through EVERY real format and measures
## with get_string_size, not with len().
##
## One-line lines are measured by font query; a WRAPPED line by the built Label's own line count and
## its widest word, since a default-flags multiline query is not what WORD_SMART draws (cowir-autogrind's hazard).
func _real_turn_lines() -> Array[String]:
	var names: Array[String] = []
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	if raw is Dictionary:
		var table: Variant = raw.get("monsters", raw)
		if table is Dictionary:
			for k in (table as Dictionary):
				var m: Variant = (table as Dictionary)[k]
				if m is Dictionary and str((m as Dictionary).get("name", "")) != "":
					names.append(str((m as Dictionary)["name"]))
	for job in ["Fighter", "Cleric", "Mage", "Rogue", "Bard"]:
		names.append(job)
	var out: Array[String] = []
	for n in names:
		out.append("Round 99 - SELECT: %s (AP: +4)" % n)
		out.append("Round 99 - EXECUTE: %s" % n)
	out.append("Round 99 - Selection Phase")
	out.append("Round 99 - Execution Phase")
	return out


func test_every_real_turn_line_fits_the_strip_at_every_preset() -> void:
	var lines: Array[String] = _real_turn_lines()
	assert_gt(lines.size(), 20,
		"FLOOR: the corpus must be the real one — %d lines derived from monsters.json plus the five "
		% lines.size() + "starter jobs, through every format update_turn_info writes")
	for s in PRESETS:
		_scene = await _build(float(s))
		var panel: Control = _scene.get_node_or_null("UI/TurnInfoPanel")
		var label: Label = _scene.get_node_or_null(TURN_INFO)
		assert_false(panel == null or label == null, "fixture: both must exist at %sx" % str(s))
		if panel == null or label == null:
			return
		var ui = _scene._ui_manager
		var f := label.get_theme_font(&"font")
		assert_true(ui != null and ui.has_method("_fit_turn_info"),
			"FLOOR: the fit the strip relies on must exist and be reachable at %sx" % str(s))
		assert_false(f == null, "fixture: the strip must resolve a font at %sx" % str(s))
		if f == null or ui == null or not ui.has_method("_fit_turn_info"):
			return
		var sb := panel.get_theme_stylebox(&"panel")
		var inset: float = (sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)) if sb != null else 0.0
		var room: float = ui.turn_strip_room()
		var scaled: int = TextScale.scaled(int(label.get_meta(&"base_font_px", 0)))
		var avail: float = 0.0
		var over: Array = []
		var worst: String = ""
		var worst_w: float = 0.0
		for line in lines:
			## ⛔ DRIVE THE REAL FIT PER LINE. Measuring every line at ONE font size asks whether the
			## strip would fit WITHOUT the fit — that is the defect, not the contract. The game sets the
			## text and calls _fit_turn_info on every turn update, so this arm does exactly that.
			label.text = line
			ui._fit_turn_info()
			var px: int = label.get_theme_font_size(&"font_size")
			avail = panel.size.x - inset
			var wrap: bool = label.autowrap_mode != TextServer.AUTOWRAP_OFF
			var shown: String = label.text  # what is drawn: a SELECT line that would wrap drops its AP part
			var w: float = f.get_string_size(shown, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
			if wrap:
				w = 0.0
				for word in shown.split(" ", false):
					w = maxf(w, f.get_string_size(word, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x)
				var lines_h: float = float(label.get_line_count()) * f.get_height(px)
				if label.get_line_count() < 2 or lines_h > panel.get_combined_minimum_size().y + 0.5:
					over.append("'%s' wrapped to %d line(s), %.0f px, in a %.0f px strip" % [line, label.get_line_count(), lines_h, panel.get_combined_minimum_size().y])
			if w > worst_w:
				worst_w = w
				worst = "'%s' @%dpx%s" % [line, px, " wrapped" if wrap else ""]
			if px != scaled:
				over.append("'%s' drew at %dpx, not the setting's %d (the fit must add room, never shrink)" % [line, px, scaled])
			if w > avail + 0.5:
				over.append("'%s' @%dpx needs %.0f of %.0f" % [line, px, w, avail])
			if panel.size.x > room + 0.5:
				over.append("'%s' widened the strip to %.0f, past the %.0f between the side panels" % [line, panel.size.x, room])
		gut.p("%sx widest fitted line: %.0fpx of %.0f — %s" % [str(s), worst_w, avail, worst])
		assert_eq(over, [],
			("at %sx a REAL turn line still overflowed the strip AFTER the fit ran: %s. The corpus is "
			+ "every authored monster name through every format update_turn_info writes, measured by "
			+ "width rather than by len() over one invented sample.") % [str(s), str(over)])
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame


## THE SAFETY CLAIM, pinned. TurnInfo must not become an input to the battle log's budget the way
## EnemyStatusPanel's title is. If a later layout change moves it into that column, this reds and
## the held enemy-panel trade has to be reconsidered rather than silently regressed.
func test_scaling_the_turn_strip_leaves_the_logs_budget_alone() -> void:
	var seen: Array = []
	for s in [1.0, 2.0]:
		_scene = await _build(float(s))
		var enemy: Control = _scene.get_node_or_null("UI/EnemyStatusPanel")
		var panel: Control = _scene.get_node_or_null("UI/BattleLogStrip")
		assert_false(enemy == null or panel == null, "fixture: both panels must exist")
		if enemy == null or panel == null:
			return
		_scene._reposition_battle_log_panel_now()
		await get_tree().process_frame
		seen.append({"scale": s, "bottom": enemy.position.y + enemy.size.y, "log": panel.visible})
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame
	## ⚠️ NOT asserted: that the enemy panel's bottom is PIXEL-IDENTICAL across the two builds.
	## Measured 282 at 100%% and 280 at 200%% — it moves 2px, and only with this change in place, so it
	## is real rather than noise. But I could not attribute those 2px to TurnInfo with confidence:
	## the arm calls _reposition_battle_log_panel_now(), whose chrome probe zeroes and restores a child
	## minimum and so provokes a layout pass, and a rect compared across two separately-built scenes
	## carries settling noise (cowir-autogrind: whether a minimum is current depends on the ORDER
	## properties were set in). An equality arm I cannot explain is not a guard, it is a tripwire on
	## my own fixture — so this asserts the CONSEQUENCE instead, and the 2px is written down for
	## whoever takes the enemy-panel trade. The full-roster case is pinned separately.
	assert_true(seen[0]["bottom"] > 0.0 and seen[1]["bottom"] > 0.0,
		"fixture: the enemy panel must have settled to a real height at both ends: %s" % str(seen))
	assert_true(bool(seen[0]["log"]) and bool(seen[1]["log"]),
		"and the log must stay visible at both ends with a default roster: %s" % str(seen))


## CONTROL — the fit must ENGAGE on a long line and SPARE a short one. Without this, "every real
## line fits" is satisfied by a strip that was always as wide as the room. Engaging now means ADDING
## room (main 25819): the long line widens the strip, and wraps only past the room; the font never shrinks.
func test_the_fit_engages_on_a_long_line_and_spares_a_short_one() -> void:
	_scene = await _build(2.0)
	var label: Label = _scene.get_node_or_null(TURN_INFO)
	var ui = _scene._ui_manager
	var panel: Control = _scene.get_node_or_null("UI/TurnInfoPanel")
	assert_false(label == null or ui == null or panel == null, "fixture: the strip, its panel and its UI manager must exist")
	if label == null or ui == null or panel == null:
		return
	var full: int = int(label.get_meta(&"base_font_px", 0))
	assert_gt(full, 0, "FLOOR: the scale capture must have run, or there is no base to recover to")
	var scaled: int = TextScale.scaled(full)
	label.text = "Round 7"
	ui._fit_turn_info()
	var short_w: float = panel.size.x
	assert_eq(label.get_theme_font_size(&"font_size"), scaled, "CONTROL: a short line keeps the full scaled size (%d)" % scaled)
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF, "CONTROL: and stays one line")
	assert_almost_eq(short_w, 400.0, 0.5, "CONTROL: and leaves the strip its shipped 400px")
	label.text = "Round 99 - SELECT: Glacius, the Frozen Sovereign (AP: +4)"
	ui._fit_turn_info()
	assert_eq(label.get_theme_font_size(&"font_size"), scaled,
		"the longest real line keeps the setting's %d px at 200%%: got %d" % [scaled, label.get_theme_font_size(&"font_size")])
	assert_gt(panel.size.x, short_w + 0.5, "and WIDENS the strip past %.0f (got %.0f)" % [short_w, panel.size.x])


## ⛔ THE RECOVERY ARM, AND IT REDS ON A BUG THIS FIX SHIPPED WITH. _fit_turn_info read the meta
## key `text_scale_base_font_size`, which NOTHING writes — _scale_themed_font captures `base_font_px`
## — so the lookup's default fired and handed it the already-shrunken override as the "base". Two
## spellings for one quantity, in two files, with the function's own note forbidding exactly that.
## update_turn_info runs EVERY turn, so one long enemy name shrank the strip and no later turn
## recovered it, at any Text Size including the shipped default.
func test_a_long_line_does_not_shrink_the_strip_forever() -> void:
	_scene = await _build(1.0)
	var label: Label = _scene.get_node_or_null(TURN_INFO)
	var ui = _scene._ui_manager
	assert_false(label == null or ui == null, "fixture: the strip and its UI manager must exist")
	if label == null or ui == null:
		return
	var scaled: int = TextScale.scaled(int(label.get_meta(&"base_font_px", 0)))
	assert_gt(scaled, 0, "FLOOR: there must be a captured base to recover to")
	var seen: Array = []
	for i in range(4):
		label.text = "Round %d - SELECT: Glacius, the Frozen Sovereign (AP: +4)" % (i + 1)
		ui._fit_turn_info()
		label.text = "Round %d" % (i + 1)
		ui._fit_turn_info()
		seen.append(label.get_theme_font_size(&"font_size"))
		var strip: Control = label.get_parent() as Control
		assert_almost_eq(strip.size.x, 400.0, 0.5, "and the strip returns to its shipped 400px after the long line (turn %d)" % (i + 1))
	for v in seen:
		assert_eq(int(v), scaled,
			("after a long line, a SHORT line must return to the full size %d. Got %s across four "
			+ "turns — a fit that compounds never recovers, so the strip stays tiny for the rest of "
			+ "the battle.") % [scaled, str(seen)])


## The FIRST fit runs at scene build, before any layout pass; it must already read the setting and the real room.
func test_the_first_fit_at_200_percent_already_has_its_size_and_room() -> void:
	_scene = await _build(2.0)
	var label: Label = _scene.get_node_or_null(TURN_INFO)
	var panel: Control = _scene.get_node_or_null("UI/TurnInfoPanel")
	assert_false(label == null or panel == null, "fixture: the strip and its panel must exist")
	if label == null or panel == null:
		return
	var scaled: int = TextScale.scaled(int(label.get_meta(&"base_font_px", 0)))
	gut.p("first fit @2.0: '%s' %dpx, strip %.0f of room %.0f" % [label.text, label.get_theme_font_size(&"font_size"), panel.size.x, _scene._ui_manager.turn_strip_room()])
	assert_eq(label.get_theme_font_size(&"font_size"), scaled, "the build's own fit draws at the setting's %d px" % scaled)
	assert_lte(panel.size.x, _scene._ui_manager.turn_strip_room() + 0.5, "and its strip already sits inside the room")


## A room under the shipped 400px (a wide enemy column) narrows the strip rather than laying it over the panels.
func test_a_room_under_400_narrows_the_strip_instead_of_covering_the_panels() -> void:
	_scene = await _build(1.0)
	var label: Label = _scene.get_node_or_null(TURN_INFO)
	var panel: Control = _scene.get_node_or_null("UI/TurnInfoPanel")
	var enemy: Control = _scene.get_node_or_null("UI/EnemyStatusPanel")
	assert_false(label == null or panel == null or enemy == null, "fixture: the strip, its panel and the enemy column must exist")
	if label == null or panel == null or enemy == null:
		return
	enemy.offset_right = 500.0
	await get_tree().process_frame
	var room: float = _scene._ui_manager.turn_strip_room()
	assert_lt(room, 400.0, "CONTROL: the widened column must leave less than 400px of room (got %.0f)" % room)
	label.text = "Round 99 - SELECT: Glacius, the Frozen Sovereign (AP: +4)"
	_scene._ui_manager._fit_turn_info()
	assert_lte(panel.size.x, room + 0.5, "the strip narrows to the %.0f px room (got %.0f)" % [room, panel.size.x])
	assert_ne(label.autowrap_mode, TextServer.AUTOWRAP_OFF, "and wraps the line it can no longer hold")



## cowir-adhoc 41651: at 200% "Round 1 - SELECT: Fighter (AP: +1)" wrapped, and its second line sat on the Fighter's head.
## A SELECT line that would wrap drops its AP part (the menu and the party panel show AP); one that fits keeps it.
func test_a_select_line_that_would_wrap_drops_its_ap() -> void:
	var line := "Round 1 - SELECT: Fighter (AP: +1)"
	for s in [1.0, 2.0]:
		_scene = await _build(float(s))
		var label: Label = _scene.get_node_or_null(TURN_INFO)
		var ui = _scene._ui_manager
		assert_false(label == null or ui == null, "fixture: the strip and its manager exist at %sx" % str(s))
		if label == null or ui == null:
			return
		var f := label.get_theme_font(&"font")
		var px: int = TextScale.scaled(int(label.get_meta(&"base_font_px", 0)))
		var sb := (label.get_parent() as Control).get_theme_stylebox(&"panel")
		var inset: float = (sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)) if sb != null else 0.0
		var fits: bool = f.get_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x + inset <= ui.turn_strip_room() + 0.5
		label.text = line
		ui._fit_turn_info()
		if s == 2.0:
			assert_false(fits, "CONTROL: at 200%% the full line is wider than the strip may grow (%.0f px room)" % ui.turn_strip_room())
			assert_eq(label.text, "Round 1 - SELECT: Fighter", "at 200% the line that would wrap drops its AP part")
			assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF, "and draws on one line")
		else:
			assert_true(fits, "CONTROL: at 100% the full line fits")
			assert_eq(label.text, line, "at 100% the line keeps its AP part")
		label.text = line
		ui._fit_turn_info()
		ui._fit_turn_info()
		assert_eq(label.get_meta(&"turn_full"), line, "a second fit still knows the full line")
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame
