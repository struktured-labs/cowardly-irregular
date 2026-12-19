extends Area2D
class_name LockedDoorFlavor

## LockedDoorFlavor — a lightweight "this door looks enterable but isn't"
## interactable (struktured msg 2780 item 1 general rule: any door-shaped
## visual must respond to interact). Player walking into the trigger zone
## sees the Examine indicator; confirm fires a short flavor toast through
## interact(), the same pick OverworldController uses for every other field
## target. Save-state-free by design — these are ambient jokes, not quests.
##
## First consumer: the TavernInterior "locked private quarters" staircase
## at the bottom-right (UU tiles). Reusable for any future door-shaped
## deco the player might mistake for an entry.

const TILE_SIZE: int = 32

## The line shown on interact. Author whatever tone the room calls for.
@export var flavor_line: String = "The door doesn't budge."

## Optional [A] indicator label — leave default or tune per instance.
## The words after the button; the button is derived from the pad on every pad change.
@export var indicator_verb: String = "Examine"
## A full caption with NO button in it; when set it replaces button + verb.
@export var indicator_text: String = ""

## Trigger zone radius in pixels. Default is comfortable for a 1-2 tile
## door footprint; enlarge for wider doors.
@export var trigger_radius: float = 48.0

var _indicator: Label
var _busy: bool = false


func _ready() -> void:
	add_to_group("interactables")
	_setup_collision()
	_setup_indicator()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _setup_collision() -> void:
	collision_layer = 4
	collision_mask = 2
	monitoring = true
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = trigger_radius
	cs.shape = shape
	add_child(cs)


func _setup_indicator() -> void:
	_indicator = Label.new()
	_indicator.text = _indicator_caption()
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indicator.position = Vector2(-56, -40)
	_indicator.size = Vector2(112, 14)
	_indicator.add_theme_font_size_override("font_size", 10)
	_indicator.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92))
	_indicator.visible = false
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Mode7Prompt.style_interact_prompt(_indicator)
	add_child(_indicator)
	PadCaptionRefresh.watch(self, _refresh_indicator_for_pad)



func _indicator_caption() -> String:
	if indicator_text != "":
		return indicator_text
	var hint: String = InputProfileManager.hint_for_action("ui_accept")
	return "%s %s" % [hint, indicator_verb] if hint != "" else indicator_verb


func _refresh_indicator_for_pad() -> void:
	if _indicator and is_instance_valid(_indicator):
		_indicator.text = _indicator_caption()

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("set_can_move"):
		_indicator.visible = true


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("set_can_move"):
		_indicator.visible = false


## Facing and nearest-target selection live in OverworldController. An _input handler here called set_input_as_handled() and ate confirm meant for the tavern piano, whose box overlaps this circle.
func interact(_player: Node2D) -> void:
	if _busy:
		return
	_busy = true
	_toast(flavor_line)
	if SoundManager:
		SoundManager.play_ui("menu_error")
	_busy = false


func _toast(text: String) -> void:
	WorldToast.show(self, text, 300.0, -68.0, Color(0.90, 0.88, 0.80), 40.0, 20.0, 2.0, 1.0)

