extends Node
class_name DungeonTraps

## Floor hazards for DragonCave subclasses (struktured 2026-12-24: "more traps where u take damage from spikes or timed traps / poison traps").
## A cave lists them in floor_traps: {floor: [{"kind": "spikes"|"vent"|"dart", "cells": [[x, y], ...], "phase": ms, "stagger": ms}]}.
## Cells stay ordinary floor in floor_layouts, so no route and no solver changes. Every trap warns before it hurts and none can kill.

const KINDS := ["spikes", "vent", "dart"]
## Every prop_art kind this layer reads (test_a_prop_is_drawn_not_painted asks). A missing one falls back to the look drawn in code.
const ART_KINDS := ["trap_spikes", "trap_dart_mouth", "trap_dart", "trap_vent"]
const ART_BEAT_MS := 120.0
## Milliseconds down, warning, up. A dart is "up" while it flies, for as long as its corridor takes.
const CYCLE := {"spikes": [1300, 450, 700], "vent": [1700, 600, 1100], "dart": [1500, 500, 0]}
const DART_MS_PER_CELL := 90
const HIT_SHARE := {"spikes": 0.08, "dart": 0.06}
const GRACE_MS := 1200
const POISON_STEPS := 20
const POISON_EVERY := 4
const POISON_SHARE := 0.02
const HIT_TEXT := {"spikes": "Spikes! The party is hurt.", "dart": "A dart! The party is hurt.", "vent": "Poison! It wears off as you walk."}
const HIT_CUE := {"spikes": "trap_hurt", "dart": "trap_hurt", "vent": "status_poison"}
## What entering a state sounds like. A vent's hiss starts with its warning and runs on into the gas.
const STATE_CUE := {"spikes": {"warn": "spike_warn", "up": "spike_up"}, "dart": {"warn": "spike_warn", "up": "dart_fire"}, "vent": {"warn": "vent_hiss"}}
const HURT_TINT := {"spikes": Color(1.8, 0.5, 0.5), "dart": Color(1.8, 0.5, 0.5), "vent": Color(0.6, 1.5, 0.5)}

var _cave: Node = null
var _container: Node2D = null
var _traps: Array = []
var _clock_ms: float = 0.0
var _grace_until_ms: float = 0.0
var _poison_left: int = 0
var _walker: Node = null


static func cycle_ms(spec: Dictionary) -> int:
	var c: Array = CYCLE[str(spec["kind"])]
	return int(c[0]) + int(c[1]) + up_ms(spec)


static func up_ms(spec: Dictionary) -> int:
	if str(spec["kind"]) == "dart":
		return (spec["cells"] as Array).size() * DART_MS_PER_CELL
	return int((CYCLE[str(spec["kind"])] as Array)[2])


## [state, ms into it] for the trap's cell `i` at `clock`; state is "down", "warn" or "up".
static func state_at(spec: Dictionary, i: int, clock: float) -> Array:
	var c: Array = CYCLE[str(spec["kind"])]
	var own := 0 if str(spec["kind"]) == "dart" else i * int(spec.get("stagger", 0))
	var t := fposmod(clock + float(spec.get("phase", 0)) - float(own), float(cycle_ms(spec)))
	if t < float(c[0]):
		return ["down", t]
	t -= float(c[0])
	return ["warn", t] if t < float(c[1]) else ["up", t - float(c[1])]


## Whether standing on `cell` hurts at `clock`.
static func bites(spec: Dictionary, cell: Vector2i, clock: float) -> bool:
	var cells: Array = spec["cells"]
	for i in cells.size():
		if Vector2i(int(cells[i][0]), int(cells[i][1])) != cell:
			continue
		var s := state_at(spec, i, clock)
		if str(s[0]) != "up":
			return false
		return str(spec["kind"]) != "dart" or int(float(s[1]) / DART_MS_PER_CELL) == i
	return false


## What a share of max HP leaves: at least 1 lost, never below 1 left, and the fallen stay as they are.
static func hurt(hp: int, max_hp: int, share: float) -> int:
	return hp if hp <= 1 else maxi(1, hp - maxi(1, int(round(max_hp * share))))


## The strip frame each look shows; trap_vent is 0 rest, 1-2 warning, 3-6 gas.
static func art_frame(kind: String, state: String, into: float) -> int:
	var beat := int(into / ART_BEAT_MS)
	match kind:
		"trap_spikes": return {"down": 0, "warn": 1, "up": 2}[state]
		"trap_vent": return {"down": 0, "warn": 1 + beat % 2, "up": 3 + beat % 4}[state]
		"trap_dart_mouth": return 1 if state == "warn" and beat % 2 == 0 else 0
	return 0


func attach(cave: Node) -> void:
	_cave = cave
	_container = Node2D.new()
	_container.name = "TrapLayerNodes"
	cave.add_child(_container)


func rebuild_floor(floor_num: int) -> void:
	if _cave == null or _container == null:
		return
	for c in _container.get_children():
		c.queue_free()
	_traps = (_cave.floor_traps as Dictionary).get(floor_num, [])
	for spec in _traps:
		var look := TrapLook.new()
		look.spec = spec
		look.layer = self
		look.tile = int(_cave.TILE_SIZE)
		look.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_container.add_child(look)


func _party() -> Array:
	var gl := get_node_or_null("/root/GameLoop")
	return gl.party if gl != null and "party" in gl else []


func _process(delta: float) -> void:
	var before := _clock_ms
	_clock_ms += delta * 1000.0
	if _cave == null or not is_instance_valid(_cave) or bool(_cave._transitioning):
		return
	var player: Node2D = _cave.player
	if player == null or not is_instance_valid(player):
		return
	if player != _walker:
		_walker = player
		player.moved.connect(_on_step)
	if not player._can_move():
		return
	var tile := float(_cave.TILE_SIZE)
	_hear(player.position / tile, before, _clock_ms)
	if _clock_ms < _grace_until_ms:
		return
	var cell := Vector2i(int(player.position.x / tile), int(player.position.y / tile))
	for spec in _traps:
		if bites(spec, cell, _clock_ms):
			spring(str(spec["kind"]))
			return


## Each trap speaks once per change of state, from its cell nearest the player, so a staggered row does not rattle.
func _hear(from: Vector2, before: float, now: float) -> void:
	for spec in _traps:
		var cells: Array = spec["cells"]
		var best := 0
		var away := INF
		for i in cells.size():
			var d := from.distance_to(Vector2(int(cells[i][0]) + 0.5, int(cells[i][1]) + 0.5))
			if d < away:
				best = i
				away = d
		var state := str(state_at(spec, best, now)[0])
		if state != str(state_at(spec, best, before)[0]) and (STATE_CUE[str(spec["kind"])] as Dictionary).has(state):
			_sound(STATE_CUE[str(spec["kind"])][state], away)


func _sound(key: String, tiles_away: float) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		sm.play_trap_cue(key, tiles_away)


func spring(kind: String) -> void:
	_grace_until_ms = _clock_ms + GRACE_MS
	if kind == "vent":
		_poison_left = POISON_STEPS
	else:
		_hurt_party(float(HIT_SHARE[kind]))
	_flash(HURT_TINT[kind])
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		if kind == "vent":
			sm.play_ui(HIT_CUE[kind])
		else:
			sm.play_trap_cue(HIT_CUE[kind])
	Toast.show_warning(_cave, HIT_TEXT[kind])


func _on_step(_count: int) -> void:
	if _poison_left <= 0:
		return
	_poison_left -= 1
	if _poison_left % POISON_EVERY == 0:
		_hurt_party(POISON_SHARE)
		_flash(HURT_TINT["vent"])


func _hurt_party(share: float) -> void:
	for m in _party():
		if not is_instance_valid(m) or not m.is_alive:
			continue
		var was: int = m.current_hp
		m.current_hp = hurt(was, int(m.max_hp), share)
		if m.current_hp != was:
			m.hp_changed.emit(was, m.current_hp)


func _flash(tint: Color) -> void:
	if not is_instance_valid(_cave.player):
		return
	_cave.player.modulate = tint
	var t := create_tween()
	t.tween_property(_cave.player, "modulate", Color.WHITE, 0.35)


## One trap drawn in the cave's own pixel size: a slotted plate, a cracked vent, or a wall mouth and its dart.
class TrapLook extends Node2D:
	const PX := 2.0
	const STONE := Color(0.30, 0.27, 0.27)
	const DARK := Color(0.10, 0.08, 0.09)
	const STEEL := Color(0.78, 0.80, 0.86)
	const GLINT := Color(1.0, 0.98, 0.9)
	const GAS := Color(0.45, 0.78, 0.25)
	var spec: Dictionary = {}
	var layer: DungeonTraps = null
	var tile: int = 32
	var _art: Dictionary = {}
	var _tells: Dictionary = {}
	var _bright: Node2D = null

	func _ready() -> void:
		## The cave's dark dimmed the warning to half, and a dart's glint went unseen: what is new in a warning frame is drawn unlit.
		_bright = Node2D.new()
		_bright.name = "Tells"
		_bright.material = CanvasItemMaterial.new()
		(_bright.material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_bright.draw.connect(_draw_tells)
		add_child(_bright)
		for k in DungeonTraps.ART_KINDS:
			var tex := DungeonMechanics.drawn_art(k)
			if tex != null:
				_art[k] = [tex, maxi(1, int(VillageProp.prop_art_entry(k, "dungeon").get("frames", 1)))]
				_tells[k] = _only_the_tell(tex, int(_art[k][1]))

	## The strip with every pixel cleared that its resting frame shows too.
	func _only_the_tell(tex: Texture2D, frames: int) -> Texture2D:
		var img := tex.get_image()
		if img == null:
			return null
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var wide := img.get_width() / frames
		for f in range(frames - 1, -1, -1):
			for y in img.get_height():
				for x in wide:
					if img.get_pixel(f * wide + x, y) == img.get_pixel(x, y):
						img.set_pixel(f * wide + x, y, Color(0, 0, 0, 0))
		return ImageTexture.create_from_image(img)

	func _draw_tells() -> void:
		if layer == null or not is_instance_valid(layer):
			return
		var kind := str(spec["kind"])
		var strip: String = {"spikes": "trap_spikes", "vent": "trap_vent", "dart": "trap_dart_mouth"}[kind]
		if _tells.get(strip) == null:
			return
		var cells: Array = spec["cells"]
		var tex: Texture2D = _tells[strip]
		var size := Vector2(tex.get_width() / int(_art[strip][1]), tex.get_height())
		for i in (1 if kind == "dart" else cells.size()):
			var s := DungeonTraps.state_at(spec, i, layer._clock_ms)
			if str(s[0]) != "warn":
				continue
			var mid := (Vector2(int(cells[i][0]), int(cells[i][1])) + Vector2(0.5, 0.5)) * tile
			if kind == "dart":
				mid -= Vector2(int(cells[1][0]) - int(cells[0][0]), int(cells[1][1]) - int(cells[0][1])) * tile * 0.5
			_bright.draw_texture_rect_region(tex, Rect2(mid - (size / 2.0).floor(), size), Rect2(Vector2(size.x * DungeonTraps.art_frame(strip, "warn", float(s[1])), 0), size))

	## Draws one frame of a strip centred on `mid`, turned to `angle`; false when the art is missing.
	func _strip(kind: String, state: String, into: float, mid: Vector2, angle: float = 0.0) -> bool:
		if not _art.has(kind):
			return false
		var tex: Texture2D = _art[kind][0]
		var size := Vector2(tex.get_width() / int(_art[kind][1]), tex.get_height())
		draw_set_transform(mid, angle)
		draw_texture_rect_region(tex, Rect2(-(size / 2.0).floor(), size), Rect2(Vector2(size.x * DungeonTraps.art_frame(kind, state, into), 0), size))
		draw_set_transform(Vector2.ZERO)
		return true

	func _process(_delta: float) -> void:
		queue_redraw()
		_bright.queue_redraw()

	func _block(at: Vector2, x: int, y: int, w: int, h: int, c: Color) -> void:
		draw_rect(Rect2(at + Vector2(x, y) * PX, Vector2(w, h) * PX), c)

	func _draw() -> void:
		if layer == null or not is_instance_valid(layer):
			return
		var cells: Array = spec["cells"]
		for i in cells.size():
			var at := Vector2(int(cells[i][0]), int(cells[i][1])) * tile
			var s := DungeonTraps.state_at(spec, i, layer._clock_ms)
			match str(spec["kind"]):
				"spikes":
					if not _strip("trap_spikes", str(s[0]), float(s[1]), at + Vector2.ONE * tile * 0.5):
						_spikes(at, str(s[0]))
				"vent":
					if not _strip("trap_vent", str(s[0]), float(s[1]), at + Vector2.ONE * tile * 0.5):
						_vent(at, str(s[0]), int(float(s[1]) / DungeonTraps.ART_BEAT_MS))
				"dart": _dart(at, i, str(s[0]), float(s[1]))

	func _spikes(at: Vector2, state: String) -> void:
		_block(at, 1, 2, 14, 13, STONE)
		var tall: int = {"down": 0, "warn": 2, "up": 7}[state]
		for row in 2:
			for col in 3:
				var x := 3 + col * 4
				var y := 7 + row * 6
				_block(at, x - 1, y, 3, 1, DARK)
				if tall > 0:
					_block(at, x, y - tall, 1, tall, STEEL)
					_block(at, x, y - tall, 1, 1, GLINT)
				if tall > 2:
					_block(at, x - 1, y - 3, 3, 3, STEEL)

	func _vent(at: Vector2, state: String, beat: int) -> void:
		for k in 3:
			_block(at, 3, 5 + k * 3, 10, 1, DARK)
		if state == "warn":
			_block(at, 5 + beat % 3 * 2, 3 - beat % 2, 2, 2, GAS)
		elif state == "up":
			for k in 5:
				_block(at, 1 + (k * 5 + beat) % 12, 1 + (k * 7 + beat * 2) % 12, 4, 3, GAS if k % 2 == 0 else GAS.darkened(0.25))

	func _dart(at: Vector2, i: int, state: String, into: float) -> void:
		var cells: Array = spec["cells"]
		var dir := Vector2(1, 0)
		if cells.size() > 1:
			dir = Vector2(int(cells[1][0]) - int(cells[0][0]), int(cells[1][1]) - int(cells[0][1]))
		if i == 0:
			var mouth := at - dir * tile * 0.5
			if not _strip("trap_dart_mouth", state, into, mouth + Vector2.ONE * tile * 0.5):
				_block(mouth, 5, 5, 6, 6, DARK)
				_block(mouth, 6, 6, 4, 4, GLINT if DungeonTraps.art_frame("trap_dart_mouth", state, into) == 1 else STONE)
		if state == "up" and int(into / DungeonTraps.DART_MS_PER_CELL) == i:
			var slide := dir * tile * (fmod(into, DungeonTraps.DART_MS_PER_CELL) / DungeonTraps.DART_MS_PER_CELL - 0.5)
			if _strip("trap_dart", state, into, at + slide + Vector2.ONE * tile * 0.5, dir.angle()):
				return
			if dir.x != 0:
				_block(at + slide, 4, 7, 8, 2, STEEL)
			else:
				_block(at + slide, 7, 4, 2, 8, STEEL)
