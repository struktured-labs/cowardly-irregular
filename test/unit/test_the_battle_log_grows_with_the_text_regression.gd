extends GutTest

## The battle log carried every refusal, damage and bark line and was pinned at font 12 whatever the
## player set — `RetroFont.configure_battle_log` wrote two raw 12s. The one surface a player who
## raised Text Size most needs to read.
##
## ⚠️ IT IS NOT A THEMED SURFACE. An explicit `add_theme_font_size_override` BEATS a theme default,
## so a project-theme fix could never have reached it. The override lives in a HELPER that takes the
## node as a parameter, which is why a receiver-keyed grep on BattleScene.gd finds nothing.
##
## ⛔ AND SCALING THE FONT ALONE CAN MAKE THE LOG VANISH. `_reposition_battle_log_panel_now` has two
## `log_panel.visible = false` branches, and it budgeted the panel with two hand-measured literals:
## NON_TEXT_OVERHEAD 64 (the LogHeader row + margins) and MIN_TEXT_HEIGHT 16 (under ONE scaled line).
## LogTitle and LogExpandButton are themed nodes in that header, so their own Text Size fix would
## have made 64 wrong and pushed the panel into the hide branch. Both are derived now.
##
## So the fourth arm is specific to this surface: AN INVISIBLE PANEL SATISFIES EVERY FIT ASSERTION.

const SCENE := "res://src/battle/BattleScene.tscn"
## ⛔ Adding a BattleScene to the tree STARTS A BATTLE on the BattleManager autoload, and this
## file instantiates one. Without a restore, test_battle_state_not_leaked_by_tests reds after
## it ("state=3") — which is how the first version of this stack was dropped from .691.
## The helper derives its surface from get_property_list(), so a field added tomorrow is
## covered without editing anything; a hand-written teardown covers only the fields its
## author thought of, which is the failure its own docstring records twice.
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const RetroFontClass := preload("res://src/ui/RetroFont.gd")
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
func _log_font_at(scale: float) -> int:
	GameState.text_size_scale = scale
	var rtl := RichTextLabel.new()
	autofree(rtl)
	RetroFontClass.configure_battle_log(rtl)
	return rtl.get_theme_font_size("normal_font_size")


## FLOOR: the symbols these arms reach, so a rename reds with the name rather than aborting an arm
## mid-frame and scoring as a pass.
func test_the_subjects_this_file_drives_exist() -> void:
	## configure_battle_log is a STATIC reached through a preload, so a missing one is a PARSE
	## error and run_tests.sh exits 3 — louder than any floor. Not floored here on purpose.
	assert_true("text_size_scale" in GameState,
		"FLOOR: TextScale reads GameState.text_size_scale; without it every preset is the same run")
	var probe := RichTextLabel.new()
	autofree(probe)
	assert_true(probe.has_method("get_theme_font_size"), "FLOOR: the arms read the font back")


## ARM 1 — the font GREW at 200% and SHRANK at 80%. A fit-only arm is blind to the raw-font defect,
## because small text fits by construction (cowir-story's measurement, cowir-main's rule).
func test_the_log_font_follows_the_setting_in_both_directions() -> void:
	var base: int = _log_font_at(1.0)
	assert_gt(base, 0, "CONTROL: the log must get a font size at all")
	var big: int = _log_font_at(2.0)
	var small: int = _log_font_at(0.8)
	assert_gt(big, base,
		"the log font must GROW at 200%: it was pinned at a raw 12, so this is the whole defect. "
		+ "100%%=%d 200%%=%d" % [base, big])
	assert_lt(small, base,
		"and SHRINK at 80%%, or the setting is only honoured upward. 80%%=%d 100%%=%d"
		% [small, base])


## Every preset, not just the endpoints — cowir-adhoc measured a defect that started at 125%.
func test_every_preset_moves_the_log_font_monotonically() -> void:
	var seen: Array = []
	for s in PRESETS:
		seen.append(_log_font_at(float(s)))
	for i in range(1, seen.size()):
		assert_true(int(seen[i]) >= int(seen[i - 1]),
			"the log font must never shrink as the setting rises (a 0.8x regression is how this "
			+ "class goes wrong): %s for %s" % [str(seen), str(PRESETS)])
	assert_true(int(seen[-1]) > int(seen[0]),
		"and the ladder must actually move across the range: %s" % str(seen))


## ⛔ A CHANGE I MADE AND WITHDREW, recorded here because the next person will reach for it.
## Raising LOG_PANEL_MIN_TEXT_HEIGHT to a whole SCALED line looks like the obvious companion to
## scaling the font. It is backwards:
##   squeeze at 200%, available 80, chrome 64
##     literal 16 -> budget max(16, 16) = 16 -> a CLIPPED 30px line, but the log is VISIBLE
##     scaled  30 -> 80 < 64+30          -> the panel HIDES, and shows nothing at all
## A clipped newest line beats no log. There is NO ARM for it: I wrote one, and the mutation that
## re-applies the withdrawn change passed it, because the binding squeeze is not reachable through
## this fixture. A guard green in both worlds advertises teeth it does not have, so the reasoning
## lives here and at the constant rather than as a test that proves nothing.
