extends RefCounted
## A real Confirm press on an overworld, through its SubViewport, judged by which doors fire.


## The world's own doors: the AreaTransitions under its `transitions` node.
static func doors(world: Node) -> Array:
	var out: Array = []
	for n in world.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.get_parent() == world.get("transitions"):
			out.append(n)
	return out


static func stand(t: GutTest, world: Node, at: Vector2) -> Node2D:
	var player: Node2D = world.get("player")
	player.global_position = Vector2(-9000, -9000)
	for _i in range(3):
		await t.get_tree().physics_frame
	player.global_position = at
	for _i in range(4):
		await t.get_tree().physics_frame
	return player


## The overworld's first-visit hints swallow a Confirm press (it closes them), which a player would see; close them so the press judges the door.
static func close_hints(t: GutTest) -> void:
	TutorialHints._pending.clear()
	for h in t.get_tree().root.find_children("*", "", true, false):
		if is_instance_valid(h) and h is TutorialHint:
			h.free()


## A portal press holds "world_transition" through its dissolve, which in the game ends on a scene change; wait it out, bounded.
static func settle_locks(t: GutTest) -> void:
	var ilm = t.get_tree().root.get_node_or_null("InputLockManager")
	var waited := 0
	while ilm != null and ilm.is_locked() and waited < 600:
		await t.get_tree().process_frame
		waited += 1
	t.assert_false(ilm != null and ilm.is_locked(), "CONTROL: no input lock is left up to swallow the next press: %s" % [ilm.get("_locks") if ilm else {}])


## Stands the player at `at`, presses Confirm and releases it; returns the target_map of every door that fired.
static func press_at(t: GutTest, vp: SubViewport, world: Node, at: Vector2) -> Array:
	var fired: Array = []
	var cbs: Array = []
	for d in doors(world):
		var cb := func(m: String, _s: String): fired.append(m)
		d.transition_triggered.connect(cb)
		cbs.append([d, cb])
	await settle_locks(t)
	await stand(t, world, at)
	close_hints(t)
	t.assert_false(TutorialHint.is_any_active(), "CONTROL: no tutorial hint is up to swallow the press at %s" % at)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	vp.push_input(ev)
	await t.get_tree().process_frame
	var up := InputEventAction.new()
	up.action = "ui_accept"
	up.pressed = false
	vp.push_input(up)
	await t.get_tree().process_frame
	for pair in cbs:
		pair[0].transition_triggered.disconnect(pair[1])
	return fired
