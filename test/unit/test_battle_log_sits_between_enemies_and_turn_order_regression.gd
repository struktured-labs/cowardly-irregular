extends GutTest

## The battle HUD's panels keep apart (struktured 2026-10-03, room to breathe). Since 2026-12-23 the log is a strip along the bottom
## (test_the_battle_log_runs_along_the_bottom) and the turn order sits right under the enemy list.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _bm: RefCounted = null
var _scene: Node = null


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()


func after_each() -> void:
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	if _bm != null:
		_bm.restore()


func after_all() -> void:
	SoundState.restore()


func _spawn_battle() -> Node:
	var scene: Node = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child(scene)
	return scene


# ===========================================================================
# Source-level position pins (fast, no live battle needed)
# ===========================================================================

# ===========================================================================
# Live-scene geometry: no two HUD panels overlap at 1280x720
# ===========================================================================

func test_no_two_hud_panels_overlap() -> void:
	_scene = _spawn_battle()
	await get_tree().process_frame
	# EnemyStatusPanel's Container minimum can keep growing across several frames (per-enemy
	# intel/status rows settling asynchronously), and the log-panel repositioning + clearance
	# enforcement are each one more deferred tick behind THAT — so poll until the enemy panel's
	# height stops changing instead of guessing a fixed frame count.
	var enemy_panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var last_h := -1.0
	var stable_frames := 0
	for _i in range(40):
		_scene._update_turn_info()
		await get_tree().process_frame
		var h: float = enemy_panel.size.y if enemy_panel else -1.0
		if is_equal_approx(h, last_h):
			stable_frames += 1
			if stable_frames >= 3:
				break
		else:
			stable_frames = 0
		last_h = h
	await get_tree().process_frame
	await get_tree().process_frame  # one more for the deferred reposition + clearance pair

	var names := ["EnemyStatusPanel", "PartyStatusPanel", "BattleLogPanel", "BattleLogStrip", "ActionMenuPanel", "TurnInfoPanel"]
	var rects: Dictionary = {}
	for n in names:
		var node := _scene.get_node_or_null("UI/%s" % n) as Control
		if node and node.is_visible_in_tree():
			rects[n] = node.get_global_rect()
	var ctb := _scene.get_node_or_null("UI/CTBTimeline") as Control
	if ctb and ctb.is_visible_in_tree():
		rects["CTBTimeline"] = ctb.get_global_rect()

	assert_true(rects.has("CTBTimeline"), "CONTROL: the turn-order panel must be present to check against")
	assert_true(rects.has("BattleLogStrip"), "CONTROL: the log strip is up")
	assert_false(rects.has("BattleLogPanel"), "the old log box is gone")

	var checked := []
	for a in rects:
		for b in rects:
			if a == b:
				continue
			var pair := [a, b]
			pair.sort()
			if pair in checked:
				continue
			checked.append(pair)
			assert_false(rects[a].intersects(rects[b]),
				"%s overlaps %s at 1280x720 (%s vs %s)" % [a, b, rects[a], rects[b]])


# ===========================================================================
# Condensed log: capped line count, oldest fades, full history survives in the overlay
# ===========================================================================

func test_expand_button_opens_and_closes_the_full_log_overlay() -> void:
	_scene = _spawn_battle()
	await get_tree().process_frame
	for i in range(8):
		_scene._on_battle_log_message("history line %d" % i)

	assert_null(_scene.get_node_or_null("UI/FullLogOverlay"), "CONTROL: overlay starts closed")
	_scene._toggle_log_overlay()
	await get_tree().process_frame
	var overlay := _scene.get_node_or_null("UI/FullLogOverlay")
	assert_not_null(overlay, "toggling must open the full-log overlay")
	var full_text: RichTextLabel = overlay.find_child("FullLogText", true, false)
	assert_not_null(full_text, "overlay must contain the full scrollback label")
	assert_string_contains(full_text.text, "history line 0",
		"the expanded view must carry FULL history, not just the condensed tail")
	assert_string_contains(full_text.text, "history line 7")

	_scene._toggle_log_overlay()
	await get_tree().process_frame
	assert_null(_scene.get_node_or_null("UI/FullLogOverlay"), "toggling again must close the overlay")


# ===========================================================================
# MUTATION: reverting BattleLogPanel to the old bottom-center ticker must red
# ===========================================================================

## .558 gate red: a tall roster grew the enemy panel to y=515, under the turn-order card's new y=490 top.
func test_a_tall_enemy_panel_pushes_the_turn_order_card_down() -> void:
	_scene = _spawn_battle()
	await get_tree().process_frame
	_scene._update_turn_info()
	await get_tree().process_frame
	var enemy_panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var ctb := _scene.get_node_or_null("UI/CTBTimeline") as Control
	assert_not_null(ctb, "CONTROL: the turn-order card exists")
	enemy_panel.custom_minimum_size.y = 455.0
	await get_tree().process_frame
	_scene._reposition_battle_log_panel_now()
	await get_tree().process_frame
	var e := enemy_panel.get_global_rect()
	var c := ctb.get_global_rect()
	assert_gt(e.end.y, 490.0, "SCOPE: the enemy panel really reaches past the card's default top")
	assert_false(e.intersects(c), "the turn-order card must start below a tall enemy panel (%s vs %s)" % [e, c])


## struktured 2026-10-05: the left column was "a bit too wide" and "some are different widths than others" (Enemies 175px,
## Log and Turn Order 255px). One shared right edge now: BattleUIManager.LEFT_COLUMN_RIGHT.
func test_the_left_column_panels_share_one_right_edge() -> void:
	_scene = _spawn_battle()
	for i in 6:
		_scene._update_turn_info()
		await get_tree().process_frame
	var edges: Dictionary = {}
	for pname in ["EnemyStatusPanel", "BattleLogPanel", "CTBTimeline"]:
		var p := _scene.get_node_or_null("UI/%s" % pname) as Control
		if p and p.is_visible_in_tree():
			edges[pname] = p.get_global_rect().end.x
	## The log may be legitimately hidden by the clearance guard on a tall roster; Enemies and Turn Order are always up.
	assert_true(edges.has("EnemyStatusPanel") and edges.has("CTBTimeline"), "SCOPE: Enemies and Turn Order are showing (%s)" % [edges])
	for pname in edges:
		assert_almost_eq(float(edges[pname]), BattleUIManager.LEFT_COLUMN_RIGHT, 0.5, "%s must end at the shared column edge (%s)" % [pname, edges])
