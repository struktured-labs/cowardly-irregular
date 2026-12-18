extends GutTest

## The World Atlas stays open for as long as the player pans it, so a pad plugged in or pulled (or a rebind) can land
## while it is up. Its footer named the zoom/close buttons once at build and kept naming the old ones. Now the footer is
## re-derived in place, the map stays above it, and the open view is not rebuilt or closed. The World Map list behind it
## rebuilds on the same signal and used to free the open map with its cards, closing it under the player's eyes.

const W := 2
var _saved_atlas: Dictionary = {}
var _saved_world := 1
var _saved_consts: Dictionary = {}


func before_each() -> void:
	_saved_atlas = GameState.world_atlas.duplicate(true)
	_saved_world = int(GameState.current_world)
	_saved_consts = GameState.game_constants.duplicate(true)
	GameState.world_atlas = {}
	GameState.current_world = W
	GameState.game_constants["cutscene_flag_world1_mordaine_defeated"] = true


func after_each() -> void:
	GameState.world_atlas = _saved_atlas
	GameState.current_world = _saved_world
	GameState.game_constants = _saved_consts


func _open_view() -> WorldAtlasView:
	WorldAtlas.reveal(W, Vector2i(12, 10), {}, 32)
	var m := WorldMapMenu.new()
	add_child_autofree(m)
	m.open_map(W)
	for c in m.get_children():
		if c is WorldAtlasView and not c.is_queued_for_deletion():
			return c
	return null


func test_an_open_world_map_footer_follows_a_pad_or_binding_change() -> void:
	var view := _open_view()
	assert_not_null(view, "CONTROL: a walked world opens its map")
	if view == null:
		return
	await get_tree().process_frame
	var footer := view.get_node("Footer") as Label
	var frame := view.get_node("Frame") as Control
	assert_eq(footer.text, view.footer_text(), "CONTROL: the footer is derived at build")
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		footer.text = "ZZZ_STALE"
		await get_tree().process_frame
		assert_eq(footer.text, "ZZZ_STALE", "CONTROL: with nothing fired the sentinel survives")
		fire.call()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(is_instance_valid(view) and not view.is_queued_for_deletion(), "a pad change must not close the map")
		if not is_instance_valid(view):
			return
		var menu := view.get_parent()
		assert_eq(view.get_index(), menu.get_child_count() - 1, "the open map stays drawn over the rebuilt list")
		assert_eq(view.get_node_or_null("Footer"), footer, "the footer was re-derived in place, not rebuilt")
		assert_eq(footer.text, view.footer_text(), "a pad or binding change left the world map's footer naming the old buttons")
		var vp := view.get_viewport_rect().size
		assert_true(footer.position.y + footer.get_combined_minimum_size().y <= vp.y + 0.5, "the re-derived footer stays on screen")
		assert_true(frame.position.y + frame.size.y <= footer.position.y + 0.5, "and the map stays above it")
