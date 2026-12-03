extends GutTest

## Playtest 2026-07-12: after a spotlight-duel death the game paused silently
## for 0.9s then restarted the same fight — read as a glitch or loop, not a
## retry. Fix: on defeat retry, play a proper sting (defeat SFX + screen shake
## + red flash → black on the director's own _effects_rect) before the next
## _start_battle_async spins up a fresh battle.


func test_retry_branch_calls_the_sting_helper() -> void:
	var src := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	var i := src.find("func _step_battle")
	assert_gt(i, -1)
	# Scan the retry branch specifically, not the whole file.
	var body := src.substr(i, src.find("\nfunc ", i + 1) - i)
	var retry_idx := body.find("\"retry\":")
	assert_gt(retry_idx, -1, "retry branch must exist")
	var retry_block := body.substr(retry_idx, body.find("fail_forward") - retry_idx if body.find("fail_forward") > retry_idx else 2000)
	assert_true("offer_spotlight_loss_choice" in retry_block,
		"a spotlight loss must offer Retry or Return to last save before relaunching")
	assert_true("choice != \"retry\"" in retry_block or "choice != 'retry'" in retry_block,
		"the duel must not relaunch unless the player picked Retry")
	assert_true("_play_spotlight_retry_sting()" in retry_block,
		"when the player does retry, the defeat sting still owns the pacing")
	assert_false("create_timer(0.9)" in retry_block,
		"the old silent 0.9s pause must be gone — the sting owns the pacing now")
	# The sting and the continue must come after the choice, not before it.
	assert_gt(retry_block.find("_play_spotlight_retry_sting()"), retry_block.find("offer_spotlight_loss_choice"),
		"the sting is the retry beat, not a forced launch into the next attempt")


func test_sting_helper_wires_all_three_channels() -> void:
	var src := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	var i := src.find("func _play_spotlight_retry_sting")
	assert_gt(i, -1, "sting helper must exist")
	var next: int = src.find("\nfunc ", i + 1)
	var body := src.substr(i, (next - i) if next > -1 else 1200)
	# SFX + shake + red flash on the shared effects rect.
	## WHICH cue, not WHICH ROUTE. This pinned `play_battle("defeat")` and went red on
	## 2026-09-11 when the sting moved to play_flourish — a correct fix, because round_ap_gain
	## on the shared battle player was cutting this 3.00s cue ~0.7s in, which is the silent-retry
	## bug this test defends, restored one layer down. Pinning the helper taxed its own repair.
	assert_true("play_flourish(\"defeat\")" in body or "play_battle(\"defeat\")" in body,
		"sting must play the defeat SFX through some route")
	assert_false("play_battle(\"defeat\")" in body,
		"the sting is on the shared battle player again — the retry battle's round cue cuts it, which is this test's own bug one layer down")
	assert_true("EffectSystem._trigger_screen_shake" in body,
		"sting must shake the screen (the physical 'you lost' beat)")
	assert_true("_effects_rect" in body and "tween" in body,
		"sting must flash the shared _effects_rect via a tween, not a raw sleep")
	# End-of-sting reset: leftover opaque black would cover the aftermath the
	# next iteration (visible=true after the retry battle ends).
	assert_true("_effects_rect.visible = false" in body,
		"sting must reset _effects_rect at the end so the retry battle's aftermath isn't covered by leftover black")
	assert_true("Color(1, 1, 1, 0)" in body,
		"sting must reset _effects_rect.color so the next fade-to-black starts from transparent, not opaque")
