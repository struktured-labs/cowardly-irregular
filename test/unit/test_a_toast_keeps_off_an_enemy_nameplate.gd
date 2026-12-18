extends GutTest
## cowir-main 35994: a "learned" toast row can land on an enemy's nameplate. A toast keeps off a shown plate when
## some row allows it, and never drops or hides a toast for one: a plate is a preference, the HUD is a block.

const SCENE := "res://src/battle/BattleScene.tscn"
const LINE := "Fighter learned Shield Bash and Slash!"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")

var _host: Control = null
var _guard: RefCounted = null


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()
	_clear_toasts()
	_host = Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)


func after_each() -> void:
	_clear_toasts()
	if is_instance_valid(_host):
		_host.free()
	if _guard != null:
		_guard.restore()


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


## A plate centred on the toast column, across toast row `row`.
func _plate(row: int) -> Panel:
	var p := Panel.new()
	p.position = Vector2(560, Toast.BASE_Y + row * Toast.STACK_ROW_HEIGHT + 8.0)
	p.size = Vector2(160, 24)
	p.add_to_group(Toast.NAMEPLATE_GROUP)
	_host.add_child(p)
	return p


func _rects() -> Array:
	return Toast.live_rects(get_viewport())


func test_a_real_battle_nameplate_is_one_a_toast_sees() -> void:
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", ImageTexture.create_from_image(img))
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = frames
	spr.animation = &"idle"
	add_child_autofree(spr)
	scene._add_sprite_label(spr, "GOBLIN", 40.0)
	var plate := spr.get_node_or_null("NamePlate") as Control
	assert_not_null(plate, "CONTROL: BattleScene gives the name a plate")
	if plate:
		assert_true(plate.is_in_group(Toast.NAMEPLATE_GROUP), "and the plate is one a toast keeps off")


func test_a_toast_takes_a_row_clear_of_a_plate() -> void:
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	var free_row: Rect2 = _rects()[0]
	assert_eq(free_row.position.y, Toast.BASE_Y, "CONTROL: with no plate up the toast takes the first row")
	_clear_toasts()
	var plate := _plate(0)
	var on_it := Rect2(plate.global_position, plate.size)
	assert_true(free_row.intersects(on_it), "CONTROL: that first row runs across the plate")
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	var r: Rect2 = _rects()[0]
	assert_false(r.intersects(on_it.grow(Toast.HUD_GAP)), "the toast at %s keeps off the plate at %s" % [r, on_it])


func test_a_plate_on_every_row_never_costs_a_toast() -> void:
	var row := 0
	while Toast.BASE_Y + row * Toast.STACK_ROW_HEIGHT < _host.size.y:  # every row down to the screen's foot, so no row is plate-free
		_plate(row)
		row += 1
	var lines := ["Fighter learned Shield Bash!", "Mage learned Glacies!", "Bard learned Inspiring Melody!"]
	for l in lines:
		Toast.show(_host, l, Toast.SUCCESS_COLOR)
	var rects := _rects()
	assert_eq(rects.size(), lines.size(), "every toast is still up with plates on every row")
	for i in rects.size():
		assert_eq((rects[i] as Rect2).position.y, Toast.BASE_Y + i * Toast.STACK_ROW_HEIGHT, "and they stack as they would with no plates (toast %d)" % i)


func test_a_faded_plate_is_not_in_the_way() -> void:
	var plate := _plate(0)
	plate.modulate.a = 0.0
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	assert_eq((_rects()[0] as Rect2).position.y, Toast.BASE_Y, "a dead monster's faded plate does not push the toast down")
