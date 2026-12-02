extends GutTest

## His 2026-11-30 log: "Stale lock expired: 'readable_prop' (held 10.0s)" while he read the second-ring lore.
## ReadableProp pushed its lock once at open, so any page read for more than ten seconds had the lock reaped
## and the player walked off with the panel still up. Holders that wait on the player heartbeat the lock.

const READABLE := "res://src/exploration/ReadableProp.gd"


func _ilm() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("InputLockManager")


func _drain(ilm: Node) -> void:
	for i in range(6):
		ilm.pop_lock(ReadableProp.LOCK_NAME)


func _open_prop() -> Node:
	var prop = load(READABLE).new()
	add_child_autofree(prop)
	await get_tree().process_frame
	prop.setup("probe", func(): return ["page one", "page two"])
	prop.interact(null)
	await get_tree().process_frame
	return prop


## Ages the held lock past the reaper's limit, as ten seconds of reading would.
func _age_past_stale(ilm: Node) -> void:
	ilm._locks[ReadableProp.LOCK_NAME] = Time.get_ticks_msec() - ilm.STALE_TIMEOUT_MS - 1000


func test_control_an_aged_lock_is_reaped_when_nothing_refreshes_it() -> void:
	var ilm := _ilm()
	assert_not_null(ilm, "InputLockManager autoload")
	_drain(ilm)
	var prop = await _open_prop()
	assert_true(prop.is_open(), "PRECONDITION: the panel opened")
	_age_past_stale(ilm)
	assert_false(ilm.has_lock(ReadableProp.LOCK_NAME), "CONTROL: the backdate is past the reaper's limit, so the arm below can fail")
	prop._close_panel()
	_drain(ilm)


func test_a_long_read_keeps_the_player_held() -> void:
	var ilm := _ilm()
	assert_not_null(ilm, "InputLockManager autoload")
	_drain(ilm)
	var prop = await _open_prop()
	assert_true(prop.is_open(), "PRECONDITION: the panel opened")
	_age_past_stale(ilm)
	prop._process(0.016)
	var held: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	prop._close_panel()
	_drain(ilm)
	assert_true(held, "after ten seconds on a page the reading lock was reaped, so the player can walk away from an open panel")


func test_a_closed_panel_does_not_take_the_lock_back() -> void:
	var ilm := _ilm()
	assert_not_null(ilm, "InputLockManager autoload")
	_drain(ilm)
	var prop = await _open_prop()
	prop._close_panel()
	assert_false(prop.is_open(), "PRECONDITION: the panel closed")
	prop._process(0.016)
	var held: bool = ilm.has_lock(ReadableProp.LOCK_NAME)
	_drain(ilm)
	assert_false(held, "a closed plaque re-pushed its lock from _process and froze the player")
