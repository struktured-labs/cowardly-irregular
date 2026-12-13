extends GutTest

## Regression (struktured's 2026-11-30 22:10 play log): "[InputLockManager] Stale lock expired: 'readable_prop' (held 10.0s)"
## right after he opened Lore_second_ring. A ReadableProp took the input lock on open and never refreshed it, so reading
## for more than ten seconds let the reaper free the player with the panel still up. Dialogue, cutscenes and the autogrind
## summary already heartbeat for this reason. The reaper is driven here by back-dating the lock rather than by waiting.

const READABLE := "res://src/exploration/ReadableProp.gd"


func _ilm() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("InputLockManager")


func _drain(ilm: Node) -> void:
	for i in range(6):
		ilm.pop_lock(ReadableProp.LOCK_NAME)


func _age_past_reaper(ilm: Node) -> void:
	ilm._locks[ReadableProp.LOCK_NAME] = Time.get_ticks_msec() - _stale_ms(ilm) - 1000


func _stale_ms(ilm: Node) -> int:
	return int(ilm.get_script().get_script_constant_map().get("STALE_TIMEOUT_MS", 0))


func _open_prop() -> Node:
	var prop = load(READABLE).new()
	add_child_autofree(prop)
	await get_tree().process_frame
	prop.setup("probe", func(): return ["a long page"])
	prop.interact(null)
	await get_tree().process_frame
	return prop


func test_the_floor_names_what_this_file_drives() -> void:
	var ilm := _ilm()
	assert_not_null(ilm, "InputLockManager is an autoload")
	if ilm == null:
		return
	assert_true(ilm.has_method("has_lock"), "InputLockManager.has_lock must exist")
	assert_true("_locks" in ilm, "InputLockManager._locks must exist (the test back-dates a lock through it)")
	assert_gt(_stale_ms(ilm), 0, "InputLockManager.STALE_TIMEOUT_MS must exist (the reaper's limit)")


func test_a_back_dated_lock_is_reaped() -> void:
	var ilm := _ilm()
	if ilm == null:
		return
	_drain(ilm)
	ilm.push_lock(ReadableProp.LOCK_NAME)
	_age_past_reaper(ilm)
	var locked: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	_drain(ilm)
	assert_false(locked, "CONTROL: a lock older than the reaper's limit is freed, so the arms below can see a missing heartbeat")


func test_reading_past_the_reaper_still_holds_the_player() -> void:
	var ilm := _ilm()
	if ilm == null:
		return
	_drain(ilm)
	var prop = await _open_prop()
	assert_true(prop.is_open(), "PRECONDITION: the panel opened")
	_age_past_reaper(ilm)
	await get_tree().process_frame
	var locked: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	prop._close_panel()
	_drain(ilm)
	assert_true(locked, "a ReadableProp read for over ten seconds lost its input lock with the panel still up; the player walks away from an open panel")


func test_a_closed_panel_stops_holding() -> void:
	var ilm := _ilm()
	if ilm == null:
		return
	_drain(ilm)
	var prop = await _open_prop()
	prop._close_panel()
	await get_tree().process_frame
	await get_tree().process_frame
	var locked: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	_drain(ilm)
	assert_false(locked, "the heartbeat must stop on close, or a closed sign freezes the player for good")


func test_a_bystander_does_not_hold_a_readers_lock() -> void:
	var ilm := _ilm()
	if ilm == null:
		return
	_drain(ilm)
	var bystander = load(READABLE).new()
	add_child_autofree(bystander)
	await get_tree().process_frame
	ilm.push_lock(ReadableProp.LOCK_NAME)
	_age_past_reaper(ilm)
	await get_tree().process_frame
	var locked: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	_drain(ilm)
	assert_false(locked, "a prop that never opened refreshed a lock it does not hold")
