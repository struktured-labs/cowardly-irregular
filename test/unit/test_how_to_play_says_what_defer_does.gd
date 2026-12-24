extends GutTest

## How to Play said Defer gives "+1 AP". It gives none: every turn brings +1 whatever you do, and Defer halves the damage and
## spends nothing. A new player read that beside the "Advance & Defer" popup, which had it right.

const CombatantScript := preload("res://src/battle/Combatant.gd")

var _was: bool


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_was = KeyLabel.tv_remote


func after_each() -> void:
	KeyLabel.tv_remote = _was


## The line of `text` that explains Defer.
func _defer_line(text: String) -> String:
	for line in text.split("\n"):
		if line.contains("Defer") and line.contains("kip your turn"):
			return line
	return ""


func test_defer_gives_no_ap() -> void:
	var c = CombatantScript.new()
	add_child_autofree(c)
	c.current_ap = 1
	c.execute_defer()
	assert_eq(c.current_ap, 1, "the rule the page has to match")
	assert_true(c.is_defending)


func test_both_versions_of_the_page_say_so() -> void:
	for remote in [false, true]:
		KeyLabel.tv_remote = remote
		var line := _defer_line(HowToPlayOverlay.build_text())
		assert_ne(line, "", "CONTROL: the page explains Defer (remote %s)" % remote)
		assert_string_contains(line, "half damage")
		assert_string_contains(line, "keep your AP")
		assert_string_contains(line, "every turn either way")
		assert_false(line.contains("Gain +1 AP"), "it does not promise AP for deferring: %s" % line)
