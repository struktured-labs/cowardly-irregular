extends GutTest

## struktured 2026-11-30 (t376u): "quips should be disabled in autogrind btw,
## thats a bug that they are enabled". Autogrind is a long watch-or-walk-away
## loop; battle quips, barks, and their voice must stay off for the whole run
## even when engine speed is below the bubble's 4x suppress.


func after_each() -> void:
	AutogrindSystem.is_grinding = false
	BattleSpeechBubble._live.clear()


func test_a_bubble_does_not_spawn_while_autogrind_is_active() -> void:
	AutogrindSystem.is_grinding = true
	var host := Node2D.new()
	add_child_autofree(host)
	var b = BattleSpeechBubble.spawn(host, Vector2(320, 240), "Mage", "this should stay quiet")
	assert_null(b, "autogrind must not show battle quips, including their voice")


func test_a_bubble_still_spawns_when_autogrind_is_off() -> void:
	AutogrindSystem.is_grinding = false
	var scale := Engine.time_scale
	# 1x is the label; the engine ladder starts at 0.25 (BattleScene.BATTLE_SPEEDS[0]).
	# Engine 1.0 is the 4x label, which is the bubble-suppress threshold.
	Engine.time_scale = 0.25
	var host := Node2D.new()
	add_child_autofree(host)
	var b = BattleSpeechBubble.spawn(host, Vector2(320, 240), "Mage", "this may be said")
	Engine.time_scale = scale
	assert_not_null(b, "with autogrind off, a bubble at 1x still spawns")
	if b:
		b.queue_free()


func test_boss_barks_are_blocked_while_autogrind_is_active() -> void:
	AutogrindSystem.is_grinding = true
	assert_false(BossBarks.allowed(1.0, false, false),
		"boss barks (and their voice) must stay off during autogrind, even at 1x and not turbo")
	AutogrindSystem.is_grinding = false
	assert_true(BossBarks.allowed(1.0, false, false),
		"with autogrind off, a bark at 1x is still allowed")
