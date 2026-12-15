extends GutTest

## tick 216: AutobattleSystem now push_warns on three previously-
## silent failure paths.
##
## Pre-fix _evaluate_condition, _compare, _compare_str all fell
## through their match statements with `return false` when an
## unknown enum value or operator arrived. Autobattle rules with
## corrupted JSON (save drift, deprecated enum values, Scriptweaver
## custom conditions, typo'd ops like "=" or ">>") silently never
## matched. Players saw "my carefully-tuned autobattle script
## doesn't do anything" with no diagnostic.
##
## Same silent-failure class as the cutscene flag audits in ticks
## 212-214. Autobattle scripting is described in CLAUDE.md as
## "first-class game mechanic, not a convenience feature" — silent
## rule misbehavior would kill the experience.
##
## Fix: each fall-through path now push_warns with the offending
## value AND a hint at the likely cause (rule JSON drift). The
## return-false behavior is preserved (defensive fallback) so a
## bad rule still doesn't crash the battle.

const AUTOBATTLE_SYSTEM := "res://src/autobattle/AutobattleSystem.gd"


func _read(p: String) -> String:
	var t: String = FileAccess.get_file_as_string(p)
	assert_ne(t, "", "Expected %s to be readable" % p)
	return t


func test_the_dead_enum_evaluator_stays_retired() -> void:
	## Its warnings were pinned here while nothing called it; the live evaluator's own warnings are pinned below.
	var src := _read(AUTOBATTLE_SYSTEM)
	for dead in ["func _evaluate_rule(", "func _evaluate_condition(", "func _compare("]:
		assert_false(src.contains(dead), "%s had no caller since c9b57d6f6 and is retired; extend _evaluate_grid_condition instead" % dead)
	assert_true(src.contains("func _evaluate_grid_rule(") and src.contains("func _evaluate_grid_condition("), "CONTROL: the live evaluator is still here")


# ── _compare_str: unknown op string ───────────────────────────────────

func test_compare_str_warns_on_unknown_op() -> void:
	var src := _read(AUTOBATTLE_SYSTEM)
	var fn_idx: int = src.find("func _compare_str(a: float, op: String, b: float) -> bool:")
	assert_gt(fn_idx, -1)
	var next_fn: int = src.find("\nfunc ", fn_idx + 1)
	var body: String = src.substr(fn_idx, next_fn - fn_idx)
	assert_true(body.contains("[AutobattleSystem] _compare_str: unknown op="),
		"_compare_str must push_warning on unknown op string")
	# Pin the list of valid ops in the warning so devs know what was expected.
	assert_true(body.contains("expected <, <=, ==, >=, >, !="),
		"warning must enumerate valid op strings for diagnostic ease")


# ── Symmetry: pre-existing grid-condition warning still present ──────

func test_existing_grid_condition_warning_preserved() -> void:
	# Pin: tick 216's three new warnings join the existing
	# _evaluate_grid_condition unknown-type warning that's been
	# there since the grid format landed. Verify it survives.
	var src := _read(AUTOBATTLE_SYSTEM)
	assert_true(src.contains("AutobattleSystem: Unknown condition type"),
		"existing _evaluate_grid_condition unknown-type warning preserved")


# ── Cross-pin: prior cutscene silent-failure work preserved ───────────

func test_tick_214_defeat_flag_audit_present() -> void:
	# Same silent-fail audit philosophy across multiple subsystems.
	assert_true(FileAccess.file_exists("res://test/unit/test_defeat_cutscene_flag_audit.gd"),
		"tick 214 defeat flag audit must still exist")
