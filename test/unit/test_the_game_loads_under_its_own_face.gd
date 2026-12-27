extends GutTest

## While the web build downloads (about 300 MB) the page shows application/boot_splash/image, and the desktop and
## TV builds show it at start. Unset, that is the Godot logo; the icon was a placeholder blue square until .940.
## assets/boot/ has a .gdignore: the exporter stores these two files raw and nothing loads them as textures.

const TITLE := "res://assets/sprites/ui/title_screen.png"
const START_WORDS := Rect2i(377, 465, 208, 23)   # "PRESS START", painted into the title picture


func _setting_image(key: String) -> Image:
	var path := str(ProjectSettings.get_setting(key, ""))
	assert_true(path.begins_with("res://assets/boot/"), "%s is our own picture, got '%s'" % [key, path])
	var img := Image.new()
	assert_eq(img.load(ProjectSettings.globalize_path(path)), OK, "%s opens" % path)
	return img


## Mean difference per colour channel, 0..1, sampled every other pixel.
func _difference(a: Image, b: Image, area: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			sum += absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
			n += 3
	return sum / n


func test_the_loading_picture_is_the_title_picture_without_press_start() -> void:
	var loading := _setting_image("application/boot_splash/image")
	var title := (load(TITLE) as Texture2D).get_image()
	assert_eq(loading.get_size(), title.get_size(), "same size, so the title screen takes over without a jump")
	if loading.get_size() != title.get_size():
		return
	var name_area := Rect2i(240, 50, 480, 140)
	assert_lt(_difference(loading, title, name_area), 0.04, "the game's name stands where the title screen has it")
	assert_gt(_difference(loading, title, START_WORDS), 0.1, "no PRESS START while nothing can be pressed yet")


func test_the_icon_is_square_and_big_enough() -> void:
	var icon := _setting_image("application/config/icon")
	assert_eq(icon.get_width(), icon.get_height(), "square")
	assert_gte(icon.get_width(), 512, "the web app's largest icon is 512 px")
