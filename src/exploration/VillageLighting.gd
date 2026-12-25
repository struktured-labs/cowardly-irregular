class_name VillageLighting
extends CanvasModulate
## Per-scene day/night modulate (same curve as DayNightOverlay) so PointLight2D lamps pierce the dusk instead of being multiplied into it.

const LAMP_FADE_START := 0.95
const LAMP_FADE_SPAN := 0.30

var _lamps: Array = []
## Lit panes laid over a drawn house, one sprite each; on when the lamps are.
var _windows: Array = []
var _light_tex: ImageTexture
## The light the hero carries. A child of this node like every lamp, moved to them each frame; out of _lamps, which a cave clears per floor.
var _player_light: PointLight2D = null
var _player_light_target: Node2D = null
static var _text_material: CanvasItemMaterial = null
## Tooling hook (screenshots): >= 0 pins the phase instead of reading GameState
var phase_override: float = -1.0


static func tint_for(phase: float) -> Color:
	return DayNightOverlay.tint_for_phase(fposmod(phase, 1.0))


## Lamps come up as the tint loses luminance: off in daylight, full by deep dusk.
static func lamp_energy_for(tint: Color, max_energy: float) -> float:
	return max_energy * clampf((LAMP_FADE_START - tint.get_luminance()) / LAMP_FADE_SPAN, 0.0, 1.0)


func _ready() -> void:
	color = Color.WHITE
	_light_tex = _make_light_texture(96)
	for l in get_parent().find_children("*", "Label", true, false):
		keep_text_bright(l)


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is Label and get_parent() != null and get_parent().is_ancestor_of(node):
		keep_text_bright(node)


## Words over doors and heads are signs for the player, not things standing in the dark: an unshaded item is left out of the night's tint.
static func keep_text_bright(label: Label) -> void:
	if label.material != null:
		return
	if _text_material == null:
		_text_material = CanvasItemMaterial.new()
		_text_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	label.material = _text_material


func _process(_delta: float) -> void:
	color = tint_now()
	for l in _lamps:
		if is_instance_valid(l):
			l.energy = lamp_energy_for(color, float(l.get_meta("max_energy", 0.9)))
	for w in _windows:
		if is_instance_valid(w):
			_light_window(w)
	if is_instance_valid(_player_light) and is_instance_valid(_player_light_target):
		_player_light.position = _player_light_target.position
		_player_light.energy = _carried_energy(float(_player_light.get_meta("max_energy", 0.85)))


## How bright the hero's light burns now: outdoors it comes up with the lamps.
func _carried_energy(max_energy: float) -> float:
	return lamp_energy_for(color, max_energy)


## A soft light that goes where the player goes, so they and what they stand beside can be seen.
func add_player_light(target: Node2D, lamp_color: Color = Color(1.0, 0.93, 0.80), radius: int = 150, energy: float = 0.85) -> PointLight2D:
	var l := PointLight2D.new()
	l.position = target.position
	l.color = lamp_color
	l.texture = _make_light_texture(radius)
	l.set_meta("max_energy", energy)
	l.energy = _carried_energy(energy)
	add_child(l)
	_player_light = l
	_player_light_target = target
	return l


func add_window_lights(sprite: Sprite2D) -> void:
	_windows.append(sprite)
	_light_window(sprite)


## This node multiplies the whole scene by `color`; a pane divided by it first comes out at its own brightness, for the cost of one plain sprite.
func _light_window(w: Sprite2D) -> void:
	var on: float = lamp_energy_for(color, 1.0)
	w.visible = on > 0.0
	if w.visible:
		w.modulate = Color(1.0 / maxf(color.r, 0.05), 1.0 / maxf(color.g, 0.05), 1.0 / maxf(color.b, 0.05), on)


func tint_now() -> Color:
	if phase_override >= 0.0:
		return tint_for(phase_override)
	var gs = get_node_or_null("/root/GameState")
	if gs == null or not ("day_phase" in gs):
		return Color.WHITE
	return tint_for(float(gs.day_phase))


func add_lamp(pos: Vector2, lamp_color: Color = Color(1.0, 0.85, 0.55), radius: int = 96, energy: float = 0.9) -> PointLight2D:
	var l := PointLight2D.new()
	l.position = pos
	l.color = lamp_color
	l.texture = _light_tex if radius == 96 else _make_light_texture(radius)
	l.energy = lamp_energy_for(color, energy)
	l.set_meta("max_energy", energy)
	add_child(l)
	_lamps.append(l)
	return l


static func _make_light_texture(radius: int) -> ImageTexture:
	var size := radius * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := size / 2
	for y in range(size):
		for x in range(size):
			var dist := Vector2(x - center, y - center).length()
			var alpha := clampf(1.0 - dist / float(center), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, alpha * alpha))
	return ImageTexture.create_from_image(img)
