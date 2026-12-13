extends GutTest

## His 2026-11-30 log: he pressed The Second Ring on the W1 overworld, and ten seconds later the
## reaper logged "Stale lock expired: 'readable_prop' (held 10.0s)" with no battle in between.
## ReadableProp refreshes its lock every frame so a long read is never reaped. This drives that
## heartbeat on the REAL W1 map and the REAL plaque, with the lock aged to just under the limit.

const W1 := "res://src/exploration/OverworldScene.gd"
const LOCK := "readable_prop"
## A second under the limit so a slow frame at gate load cannot reap it; PAST_LIMIT_S outlasts it.
const MARGIN_MS := 1000
const PAST_LIMIT_S := 1.5

var _vp: SubViewport = null
var _w: Node2D = null


func before_each() -> void:
	InputLockManager.pop_all()


func after_each() -> void:
	InputLockManager.pop_all()


func _build() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(64, 64)
	_vp.world_2d = World2D.new()
	add_child_autofree(_vp)
	_w = load(W1).new()
	_vp.add_child(_w)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _plaque(prop_name: String) -> ReadableProp:
	var stack: Array = [_w]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is ReadableProp and str(n.name) == prop_name:
			return n
	return null


## Age the held lock to just under the reaper's limit, as ten seconds of reading would.
func _age_lock() -> void:
	InputLockManager._locks[LOCK] = Time.get_ticks_msec() - InputLockManager.STALE_TIMEOUT_MS + MARGIN_MS


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func test_the_second_ring_holds_the_player_for_as_long_as_he_reads() -> void:
	await _build()
	var p := _plaque("Lore_second_ring")
	assert_not_null(p, "CONTROL: the plaque from his log is on the W1 map")
	if p == null:
		return
	p.interact(null)
	assert_true(p.is_open(), "CONTROL: pressing it opens the panel")
	assert_true(InputLockManager.has_lock(LOCK), "CONTROL: an open panel holds the player")
	_age_lock()
	await _frames(3)
	var age: int = Time.get_ticks_msec() - int(InputLockManager._locks.get(LOCK, 0))
	assert_lt(age, 1000, "the heartbeat must refresh the lock while the panel is open (age %d ms)" % age)
	await get_tree().create_timer(PAST_LIMIT_S).timeout
	assert_true(InputLockManager.has_lock(LOCK), "a read past the reaper's limit must not free the player under the panel")
	assert_true(InputLockManager.is_locked(), "and the movement gate must agree")


func test_a_closed_plaque_lets_the_lock_go() -> void:
	await _build()
	var p := _plaque("Lore_second_ring")
	assert_not_null(p, "CONTROL: the plaque is on the map")
	if p == null:
		return
	p.interact(null)
	p._close_panel()
	await _frames(2)
	assert_false(InputLockManager.has_lock(LOCK), "closing the panel releases the player, and no heartbeat brings the lock back")


## The impossible input: with no heartbeat, the same aged lock is reaped. So the arm above can fail.
func test_an_aged_lock_with_no_heartbeat_is_reaped() -> void:
	InputLockManager.push_lock(LOCK)
	_age_lock()
	await get_tree().create_timer(PAST_LIMIT_S).timeout
	assert_false(InputLockManager.has_lock(LOCK), "CONTROL: nothing refreshing it, the reaper drops an aged lock")
