extends GutTest

## The grind's controller legend hung "Turbo" on the WEST face circle, but GameLoop toggles turbo on
## raw JOY_BUTTON_Y, which Godot defines as the NORTH face. A player pressing the button the legend
## pointed at got nothing; the one that worked was unlabelled. The overlay now says which joypad
## button each circle IS (FACE_BUTTON), and the context places Turbo through that map.

const GAMELOOP := "res://src/GameLoop.gd"


## Godot's own face layout, measured off the constants rather than assumed.
func test_godot_puts_y_on_the_north_face() -> void:
	assert_eq(JOY_BUTTON_Y, 3, "PRECONDITION: JOY_BUTTON_Y is index 3")
	assert_eq(ControllerOverlay.FACE_BUTTON["x"], JOY_BUTTON_Y,
		"the overlay's TOP circle (POS_X, north) must be JOY_BUTTON_Y")


## The handler this label promises, read from the grind branch so a moved turbo key is noticed.
func test_turbo_is_still_raw_joy_button_y() -> void:
	var src := FileAccess.get_file_as_string(GAMELOOP)
	assert_true(src.contains("event.button_index == JOY_BUTTON_Y") and src.contains("turbo_mode = not current_scene.turbo_mode"),
		"PRECONDITION: GameLoop's grind branch toggles turbo on raw JOY_BUTTON_Y")


func test_the_turbo_label_sits_on_the_north_circle() -> void:
	var ctx: Dictionary = ControllerOverlay.autogrind_context()
	var on: Array = []
	for id in ctx:
		if str(ctx[id]) == "Turbo":
			on.append(id)
	assert_eq(on.size(), 1, "CONTROL: the tier-0 legend labels Turbo exactly once, got %s" % [on])
	if on.is_empty():
		return
	assert_eq(int(ControllerOverlay.FACE_BUTTON.get(on[0], -1)), JOY_BUTTON_Y,
		"Turbo is drawn on the '%s' circle, which is not the button GameLoop toggles turbo on" % on[0])
	var consts: Dictionary = (load("res://src/ui/ControllerOverlay.gd") as Script).get_script_constant_map()
	var top: String = ""
	var best := INF
	for id in ["a", "b", "x", "y"]:
		var y: float = (consts["POS_" + id.to_upper()] as Vector2).y
		if y < best:
			best = y
			top = id
	assert_eq(on[0], top, "Turbo must label the TOP circle (north), got '%s'" % on[0])


## Exit is ui_cancel; its circle must be the face ui_cancel is bound to in the standard profile.
func test_the_exit_label_sits_on_the_cancel_button() -> void:
	var ctx: Dictionary = ControllerOverlay.autogrind_context()
	var cancel: int = int(InputProfileManager.PROFILE_STANDARD["ui_cancel"][0])
	assert_eq(str(ctx.get(ControllerOverlay.face_id_for(cancel), "")), "Exit",
		"Exit is not on the circle ui_cancel is bound to (button %d)" % cancel)
