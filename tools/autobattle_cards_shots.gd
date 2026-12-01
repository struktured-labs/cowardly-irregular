extends SceneTree

## Frames of the autobattle recipe book and the Install flow in the real grid editor.
## Run through tools/autobattle_cards_shots.sh (sandboxed xvfb). Writes tmp/autobattle_cards/*.png.

const OUT := "res://tmp/autobattle_cards"
const ACTOR := "mira"


func _init() -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	var gs = root.get_node("GameState")
	gs.recipe_ledger.reset()
	for i in 10:
		gs.recipe_ledger.record(ACTOR, ["heal_ally_under_50"], true)
		gs.recipe_ledger.record(ACTOR, ["finish_under_25"], true)
	for i in 6:
		gs.recipe_ledger.record(ACTOR, ["steal_first"], true)
	for i in 3:
		gs.recipe_ledger.record(ACTOR, ["cure_status"], true)
	var abs_sys = root.get_node("AutobattleSystem")
	abs_sys._test_disable_persistence = true
	var ed: Control = load("res://src/ui/autobattle/AutobattleGridEditor.gd").new()
	ed.size = Vector2(1280, 720)
	root.add_child(ed)
	ed.size = Vector2(1280, 720)
	var cb = load("res://src/battle/Combatant.gd").new()
	cb.combatant_name = "Mira"
	root.add_child(cb)
	ed.setup(ACTOR, "Mira", null)
	for i in 5:
		await process_frame
	ed.rules = [
		{"conditions": [{"type": "hp_percent", "op": "<", "value": 30}], "actions": [{"type": "defer"}], "enabled": true},
		{"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true},
	]
	ed._refresh_grid()
	await create_timer(0.3).timeout
	await _save("%s/01_grid_before.png" % OUT)
	ed._open_recipe_book("finish_under_25")
	await create_timer(0.3).timeout
	await _save("%s/02_recipe_list_earned_card.png" % OUT)
	ed._recipe_book._move(1)
	ed._recipe_book._move(1)
	ed._recipe_book._move(1)
	await create_timer(0.3).timeout
	await _save("%s/03_recipe_list_locked_card.png" % OUT)
	ed._recipe_book._select(0)
	await create_timer(0.3).timeout
	ed._recipe_book._select(3)
	ed._recipe_book._move(1)
	ed._recipe_book._move(-1)
	ed._recipe_book._select(3)
	await create_timer(0.2).timeout
	ed._recipe_book.refresh(ed._recipe_entries())
	await create_timer(0.3).timeout
	await _save("%s/04_recipe_list_earned_ready.png" % OUT)
	# Install through the real Accept press
	var acc := InputEventAction.new()
	acc.action = "ui_accept"
	acc.pressed = true
	ed._input(acc)
	await create_timer(0.4).timeout
	await _save("%s/05_after_install_book.png" % OUT)
	var bk := InputEventAction.new()
	bk.action = "ui_cancel"
	bk.pressed = true
	ed._input(bk)
	await create_timer(0.4).timeout
	await _save("%s/06_after_install_grid.png" % OUT)
	ed._open_recipe_book("finish_under_25")
	await create_timer(0.3).timeout
	await _save("%s/07_book_shows_installed.png" % OUT)
	print("[SHOT] rules now: %s" % str(ed.rules))
	quit(0)


func _save(path: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] SCREEN %s %dx%d" % [path, img.get_width(), img.get_height()])
