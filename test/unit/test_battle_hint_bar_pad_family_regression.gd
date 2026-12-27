extends GutTest

## The permanent battle hint bar read "[L] Defer · [R] Advance · [X] Speed · [Select] Auto" as a
## hardcoded const, on screen for the entire game.
##
## Speed is bound to raw JOY_BUTTON_Y — index 3, the NORTH face. The glyph printed on index 3 is
## Ⓧ only on Nintendo-layout pads. It is Ⓨ on Xbox and △ on PlayStation, and on PlayStation the
## button actually labelled ✕ is index 0 — Cancel. So a PS player following the bar pressed Cancel.
## The file's own comment acknowledged targeting "the Nintendo-layout pads this game targets",
## while FACE_GLYPHS and face_family_for_device support all three families.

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

## ⛔ THE CENTRING ARM INSTANTIATES THE REAL BattleScene.tscn, WHICH STARTS A BATTLE — and a battle
## left running in the autoload outlives this FILE. cowir-main's pre-fold sweep caught it:
## test_battle_state_not_leaked_by_tests red right after us with state=3. My own 3/3 stability check
## ran this file ALONE, which is the one arrangement that cannot see a leak into the next file —
## the same blind spot I fixed in someone else's fixture this morning, reproduced in my own hours
## later. The established cure is the shared helper, as test_the_results_screen_drops_the_battle_
## shortcuts already uses it: snapshot per test, restore per test.
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")

var _bm: RefCounted = null


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()


func after_each() -> void:
	if _bm != null:
		_bm.restore()
	_bm = null


func before_all() -> void:
	_saved_profile = InputProfileManager.active_profile
	InputProfileManager.apply_profile("Standard")


func after_all() -> void:
	if _saved_profile != "":
		InputProfileManager.apply_profile(_saved_profile)


const SPEED_INDEX := JOY_BUTTON_Y  # 3, north face — what BattleScene actually binds
const REPEAT_INDEX := JOY_BUTTON_X  # 2, WEST face — what BattleScene binds for Repeat


## The three families genuinely differ at the index Speed uses. If this ever collapses to one
## glyph the bug is unreproducible and the rest of the file proves nothing.
func test_the_families_disagree_at_the_speed_index() -> void:
	var g := {}
	for fam in ["nintendo", "xbox", "playstation"]:
		g[fam] = str(InputProfileManager.FACE_GLYPHS[fam][SPEED_INDEX])
	assert_ne(g["nintendo"], g["xbox"], "index 3 must differ Nintendo vs Xbox, else there is no bug")
	assert_ne(g["nintendo"], g["playstation"], "and Nintendo vs PlayStation")
	gut.p("index %d -> nintendo %s · xbox %s · playstation %s" % [SPEED_INDEX, g["nintendo"], g["xbox"], g["playstation"]])


## Behavioural: the accessor must return the PHYSICAL glyph for each family, not one hardcoded set.
func test_face_glyph_for_index_is_family_aware() -> void:
	assert_true(InputProfileManager.has_method("face_glyph_for_index"),
		"a raw-index accessor must exist — glyph_for_action only resolves ACTIONS, and Speed is a raw binding")
	var nin: String = InputProfileManager.face_glyph_for_index(SPEED_INDEX, "Nintendo Switch Pro Controller")
	var xb: String = InputProfileManager.face_glyph_for_index(SPEED_INDEX, "Xbox 360 Controller")
	var ps: String = InputProfileManager.face_glyph_for_index(SPEED_INDEX, "Sony DualSense Wireless Controller")
	assert_eq(nin, str(InputProfileManager.FACE_GLYPHS["nintendo"][SPEED_INDEX]), "Nintendo pad gets the Nintendo glyph")
	assert_eq(xb, str(InputProfileManager.FACE_GLYPHS["xbox"][SPEED_INDEX]), "Xbox pad gets the Xbox glyph")
	assert_eq(ps, str(InputProfileManager.FACE_GLYPHS["playstation"][SPEED_INDEX]), "PlayStation pad gets the PlayStation glyph")
	assert_ne(xb, nin, "CONTROL: the accessor must actually vary, not return one constant")


## The bar must be DERIVED, not the frozen const. A source pin would pass on a dead helper.
func test_the_hint_bar_is_derived_not_frozen() -> void:
	var bar: String = Win98Menu.hint_text()
	assert_gt(bar.length(), 0, "the bar must render something")
	assert_true(bar.contains("Defer") and bar.contains("Advance") and bar.contains("Speed"),
		"it must still name the verbs it always named: %s" % bar)
	# PAD vs KEYBOARD, corrected 2026-09-11. This arm used to require a pad glyph unconditionally,
	# which is what let the no-pad bar ship "Ⓨ Speed · [Select] Auto" to keyboard players — a glyph
	# and a button that do not exist on a keyboard. The contract is now conditional on a pad.
	if Input.get_connected_joypads().is_empty():
		assert_true(bar.contains("[`]") and bar.contains("[Tab]"),
			"with NO pad the bar must name KEYBOARD keys — ` for speed, Tab for auto: %s" % bar)
		assert_false(bar.contains("[Select]"),
			"and must not say [Select], which is a pad button a keyboard player cannot press: %s" % bar)
	else:
		var expected: String = InputProfileManager.face_glyph_for_index(SPEED_INDEX)
		if expected != "?":
			assert_true(bar.contains(expected),
				"with a pad the bar must print the live family's Speed glyph (%s), got: %s" % [expected, bar])


## ⛔ REPEAT WAS A SECRET UNTIL 2026-10-12. One button replays last turn's entire queue — the
## cheapest control in the battle — and it was advertised ONLY on the How to Play screen, so a
## player who never opened that screen never learned it existed. It is in the bar now, which makes
## it the SECOND raw claim there and gives it Speed's exact problem: the WEST face is Ⓨ on
## Nintendo, Ⓧ on Xbox and □ on PlayStation, so one frozen letter is wrong for two families.
func test_the_bar_advertises_repeat() -> void:
	var bar: String = Win98Menu.hint_text()
	assert_true(bar.contains("Repeat"),
		"the bar must name Repeat, or the control stays undiscoverable to anyone who skips How to Play: %s" % bar)
	# Unobservable headless (run_tests.sh hides the host's pads), so conditional like the Speed arm.
	if Input.get_connected_joypads().is_empty():
		assert_eq(Win98Menu.repeat_hint(), "Y",
			"with no pad Repeat must name the Y KEY, not a pad glyph")
		assert_true(bar.contains("[Y]"), "and the bar must print it bracketed like its neighbours: %s" % bar)
	else:
		var expected: String = InputProfileManager.face_glyph_for_index(REPEAT_INDEX)
		if expected != "?":
			assert_true(bar.contains(expected),
				"with a pad Repeat must print the live family's west-face glyph (%s), got: %s" % [expected, bar])


## POSITIVE CONTROL for the arm above: if the families ever agreed at the west face there would be
## nothing to derive, and repeat_hint could be a frozen letter without anyone noticing.
func test_the_families_disagree_at_the_repeat_index() -> void:
	var g := {}
	for fam in ["nintendo", "xbox", "playstation"]:
		g[fam] = str(InputProfileManager.FACE_GLYPHS[fam][REPEAT_INDEX])
	assert_ne(g["nintendo"], g["xbox"], "the west face must differ Nintendo vs Xbox, else Repeat needs no derivation")
	assert_ne(g["nintendo"], g["playstation"], "and Nintendo vs PlayStation")
	assert_ne(REPEAT_INDEX, SPEED_INDEX, "CONTROL: Repeat and Speed must be different buttons")
	gut.p("index %d -> nintendo %s · xbox %s · playstation %s" % [REPEAT_INDEX, g["nintendo"], g["xbox"], g["playstation"]])


## ⛔ THE FALLBACK BAR RENDERED OFF-CENTRE, AND ONLY UNRECOGNISED PADS EVER SAW IT. A
## PanelContainer EXPANDS past its offsets when the label needs more room, and the default grow
## direction is END — rightward only — so the LONGEST bar drifts right of a preset whose own name is
## CENTER_BOTTOM. The fallback is the longest because it hedges every family at once
## ("[Select/Back/Share]", "[Start/Plus/Options]"). Measured on rendered 1280x720 frames:
##     derived keyboard   599 px   centred 640.0   (frame centre 640)
##     fallback const     726 px   centred 703.5   -> 63.5 px RIGHT
##     fallback, fixed    728 px   centred 640.5
## Behavioural on the REAL panel: a source pin could not see a layout property stop taking effect.
func test_the_bar_stays_centred_when_its_text_outgrows_the_panel() -> void:
	var scene: Node = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	var bar := scene.get_node_or_null("UI/InputHintBar") as Control
	assert_not_null(bar, "PRECONDITION: the hint bar must exist, or this arm proves nothing")
	if bar == null:
		return
	var label := bar.get_node_or_null("HintLabel") as Label
	assert_not_null(label, "PRECONDITION: the bar must carry its label")
	if label == null:
		return
	var configured := bar.size.x
	label.text = Win98Menu.HINT_DEFAULT_TEXT + "  ·  [Start/Plus/Options] Rules  ·  [L3/L-Stick] Log"
	await get_tree().process_frame
	await get_tree().process_frame
	## POSITIVE CONTROL: if the panel did not actually outgrow its offsets there is no bug to catch
	## here, and a centred reading would be about a bar that never moved.
	assert_gt(bar.size.x, configured,
		"CONTROL: the panel must have GROWN past its configured width (%d), else this arm is vacuous" % int(configured))
	var centre: float = bar.position.x + bar.size.x / 2.0
	var want: float = bar.get_parent_area_size().x / 2.0
	assert_almost_eq(centre, want, 2.0,
		"a grown hint bar must stay centred — grow_horizontal must be GROW_DIRECTION_BOTH, or the "
		+ "longest bar (the unrecognised-pad fallback) drifts right of a CENTER_BOTTOM preset")


## The literal that caused it must not come back. "[X] Speed" is correct for exactly one family.
func test_the_hardcoded_nintendo_letter_is_gone_from_the_render_path() -> void:
	for path in ["res://src/ui/Win98Menu.gd", "res://src/battle/BattleScene.gd"]:
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.contains("label.text = HINT_DEFAULT_TEXT"),
			"%s must render via hint_text(), not the frozen const" % path)
		assert_false(src.contains("Win98Menu.HINT_DEFAULT_TEXT"),
			"%s must not reach past the accessor to the const" % path)


## ⛔ THE ARM ABOVE IS ALL NEGATIVES, AND A NEGATIVE SOURCE ASSERTION CANNOT TELL "FIXED" FROM
## "SPELLED DIFFERENTLY". Both of its checks forbid a literal; neither requires the live call, so the
## defect this whole file exists for walks past it under any third spelling. MEASURED 2026-10-12:
## `label.text = Win98Menu.HINT_KEYBOARD_TEXT` in the render path — a frozen const reaching every
## player, the shape that shipped "[X] Speed" to PlayStation players — passed BOTH hint-bar files
## 19/19.
##
## ⚠️ DERIVED FROM THE FILE, NOT A HAND LIST, because my first two attempts each covered less than
## they read as covering. (1) `src.contains("Win98Menu.hint_text()")` PASSED under the mutation:
## BattleScene calls the deriver again at :2052 in _refresh_input_hint_bar, so the file MENTIONS it
## while the BUILD path uses a const — a pattern matching the wrong occurrence. (2) Pinning the one
## BUILD assignment then left :2052 — the REFRESH path, which re-derives when a pad is plugged in
## mid-battle — with the identical exposure. There are TWO assignment sites and a hand list covers
## whichever I happened to read. This rule covers any number: the only Win98Menu value allowed into
## a .text assignment is the deriver.
func test_every_hint_assignment_in_the_render_path_derives() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_ne(src, "", "PRECONDITION: BattleScene source must be readable")
	var sites: Array[String] = []
	for line in src.split("\n"):
		var t := line.strip_edges()
		if t.begins_with("#") or not t.contains(".text = Win98Menu."):
			continue
		sites.append(t)
	## POSITIVE CONTROL: both the BUILD and the REFRESH assignment must be FOUND, or an empty scan
	## reports a clean sweep of nothing — the exact shape of a guard aimed at a path nobody uses.
	assert_gt(sites.size(), 1,
		"CONTROL: BattleScene must carry at least the BUILD and REFRESH hint assignments; found %d" % sites.size())
	var frozen: Array[String] = []
	for site in sites:
		## idle_hint_text falls back to hint_text and names Back through KeyLabel (a remote in an Auto fight).
		if not (site.contains("Win98Menu.hint_text()") or site.ends_with("Win98Menu.idle_hint_text()")):
			frozen.append(site)
	assert_eq(frozen, [] as Array[String],
		"a hint assignment takes a FROZEN Win98Menu const instead of the deriver — that bar ignores "
		+ "the player's pad family and their bindings for the rest of the battle: %s" % str(frozen))


## CONTROL: the const survives as a fallback, so an unplugged/unknown pad still gets a bar.
func test_the_const_remains_as_a_fallback() -> void:
	var src := FileAccess.get_file_as_string("res://src/ui/Win98Menu.gd")
	assert_true(src.contains("const HINT_DEFAULT_TEXT"),
		"the fallback must still exist — no pad connected must not mean no hint bar")
	assert_true(src.contains("return HINT_DEFAULT_TEXT"),
		"and hint_text() must actually fall back to it")

## The keyboard labels must be REAL. A corrected bar that names the wrong keys is the same defect
## with different letters — and ` is a raw keycode handler, not an action, so only the source says so.
func test_the_keyboard_labels_name_real_bindings() -> void:
	var bs := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_true(bs.contains("event.keycode == KEY_QUOTELEFT"),
		"the bar advertises ` for Speed, so BattleScene must handle KEY_QUOTELEFT")
	assert_true(InputMap.has_action("battle_toggle_auto"), "battle_toggle_auto must exist")
	var tab_fires := false
	var e := InputEventKey.new()
	e.keycode = KEY_TAB
	e.pressed = true
	tab_fires = InputMap.event_is_action(e, "battle_toggle_auto")
	assert_true(tab_fires, "the bar advertises Tab for Auto, so Tab must fire battle_toggle_auto")
	var x := InputEventKey.new()
	x.keycode = KEY_X
	x.pressed = true
	assert_false(InputMap.event_is_action(x, "battle_toggle_auto"),
		"CONTROL: a key the bar does NOT advertise must not fire it — X is ui_cancel")
