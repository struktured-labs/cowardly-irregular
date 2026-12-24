class_name MuseCameo
extends Node2D

## #502: a Muse on the battlefield. She arrives, plays for her side, and leaves because she has decided to (docs/lore/muses.md, "Stage business").
## BattleScene._on_muse_answered makes one beside its banner; with no sheet there is only the banner. She is never a fighter: not in the sprite lists, never hit, never a hold.
## Everything is a function of wall-clock seconds, like the banner, so battle speed and hitlag cannot rush or freeze her.

const MANIFEST := "res://data/sprite_manifest.json"
const SECTION := "muse_sheets"
const ARRIVE := 0.45
const PLAY := 1.5
const LEAVE := 0.75
## 4x and faster: the arrival and the play beat stay, the leaving business goes (cowir-story).
const SHORT_ARRIVE := 0.12
const SHORT_PLAY := 0.6
const SHORT_LEAVE := 0.15
## On a song she plays two bars, or one when two would pass this (struktured: a solo Muse should be "riffing hard in the song").
const TWO_BARS_MAX := 4.0
const SHORT_BEATS := 2
## Beats she can keep: outside this a tempo reads as a tremble or a stall, and she keeps her own time.
const BEAT_SEC_MIN := 0.25
const BEAT_SEC_MAX := 1.2
const SPOT_STEP := 16.0
## Overlap a spot may have and still count as clear: a cape or a staff tip, not a body.
const CLEAR_ENOUGH := 0.08
const NOTES := 5
const NOTE_LIFE := 0.9
const PARTY_INK := Color(1.0, 0.86, 0.42)
const FOE_INK := Color(0.78, 0.6, 1.0)
const REACT_PX := 5.0

## She has arrived: on the beat when there is one. Her sound starts here, for `beats` of `beat_sec` each; 0 beats = no song to follow.
signal landed(beats: int, beat_sec: float)
## Her tune is done or cut short (called off, or the battle ended): anything still sounding stops here.
signal tune_over

static var _frames: Dictionary = {}

var muse_id: String = ""
var for_party: bool = true
var short: bool = false
var figure: AnimatedSprite2D = null
var t: float = 0.0
## Returns the open command menu's rect, or an empty one.
var menu_rect: Callable = Callable()
## Returns the [{rect, weight}] she should not stand on.
var avoid: Callable = Callable()
## The bottom edge she stands on: from between the panels' inner sides, feet at `y`.
var _left: float = 0.0
var _right: float = 1280.0
var _floor: float = 628.0
var _audience: Array = []
var _spot: Vector2 = Vector2.ZERO
var _facing: float = 1.0
## Her three beats in seconds, after an unseen wait. On the music's beat when it has one (struktured: "so I can see if it lines up right"), else her own time.
var _wait: float = 0.0
var _arrive: float = ARRIVE
var _play: float = PLAY
var _leave: float = LEAVE
var _beat_sec: float = 0.0
var _beat_at_start: float = 0.0
var _has_landed: bool = false
var _is_over: bool = false
var _menu_seen: Rect2 = Rect2()
## The solo she came for (MusicRhythm.acts_ahead), set before setup; empty for a Muse with only the beat to follow.
var act: Dictionary = {}
var _pitch: float = 1.0
var _stem: String = ""
## Seconds from her first note to her first beat: a pick-up.
var _pickup: float = 0.0
var _song_left: bool = false


## Her idle and play frames, dressed for the world she is in: the `<id>_<suffix>` row (dolce_suburban) when there is one, else her own. Null when neither can be used.
static func frames_for(id: String, world: int = -1) -> SpriteFrames:
	var suffix := HybridSpriteLoader.world_suffix(world)
	if suffix != "":
		var dressed := _sheet("%s_%s" % [id, suffix])
		if dressed != null:
			return dressed
	return _sheet(id)


static func _sheet(row_id: String) -> SpriteFrames:
	if _frames.has(row_id):
		return _frames[row_id]
	var out: SpriteFrames = null
	var row: Variant = (SpriteList.at(MANIFEST).get(SECTION, {}) as Dictionary).get(row_id, null)
	if row is Dictionary:
		var path: String = str((row as Dictionary).get("path", ""))
		if ResourceLoader.exists(path):
			out = cut(load(path) as Texture2D, row)
		if out == null:
			push_warning("[MUSE] %s's sheet is unusable: %s" % [row_id, path])
	_frames[row_id] = out
	return out


## Cuts one row of frames by the same start/end shape monster_sheets uses. Null unless both idle and play are there.
static func cut(tex: Texture2D, row: Dictionary) -> SpriteFrames:
	var w := int(row.get("frame_width", 128))
	var h := int(row.get("frame_height", 128))
	if tex == null or w <= 0 or h <= 0:
		return null
	var anims: Dictionary = row.get("animations", {})
	var sf := SpriteFrames.new()
	var told: Array = row.get("body", [])
	var img: Image = tex.get_image() if told.size() != 4 else null  # a readback mid-fight, so only when the row does not say
	var body := Rect2()
	for anim in ["idle", "play"]:
		if not (anims.get(anim, null) is Dictionary):
			return null
		var first := int(anims[anim].get("start", 0))
		var last := int(anims[anim].get("end", first))
		if first < 0 or last < first or (last + 1) * w > tex.get_width() or h > tex.get_height():
			return null
		sf.add_animation(anim)
		sf.set_animation_speed(anim, float(row.get("fps", 6)))
		for i in range(first, last + 1):
			var cell := AtlasTexture.new()
			cell.atlas = tex
			cell.region = Rect2(i * w, 0, w, h)
			sf.add_frame(anim, cell)
			var used := Rect2(img.get_region(Rect2i(i * w, 0, w, h)).get_used_rect()) if img != null else Rect2()
			if used.has_area():
				body = body.merge(used) if body.has_area() else used
	# What she really fills of her frame: the left corner is narrow, and an empty margin would push her out of it. A row may state it as "body": [x, y, w, h].
	if told.size() == 4:
		body = Rect2(float(told[0]), float(told[1]), float(told[2]), float(told[3]))
	sf.set_meta("body", body if body.has_area() else Rect2(0, 0, w, h))
	return sf


## Is there room for her between the panels at all? At a large Text Size there may not be; then she keeps to her banner.
static func fits(sheet: SpriteFrames, left: float, right: float) -> bool:
	return right - left >= (sheet.get_meta("body", Rect2(0, 0, 128, 128)) as Rect2).size.x


## How much of a body with its feet at `feet` is covered by the blocks, each by its weight: 0 is clear.
static func overlap(feet: Vector2, box: Vector2, blocks: Array) -> float:
	var r := Rect2(feet.x - box.x * 0.5, feet.y - box.y, box.x, box.y)
	var cost := 0.0
	for b in blocks:
		var over: Rect2 = r.intersection(b["rect"])
		if over.has_area():
			cost += float(b.get("weight", 1.0)) * over.get_area() / (box.x * box.y)
	return cost


## Her feet, starting in her own corner and sliding along the bottom edge towards the middle until she is clear; never up into the fight (struktured: "more like the corners").
static func choose_spot(corner_x: float, middle_x: float, feet_y: float, box: Vector2, blocks: Array) -> Vector2:
	var best := Vector2(corner_x, feet_y)
	var best_cost := INF
	var way := signf(middle_x - corner_x)
	# Counted, not "until past the middle": a field exactly as wide as she is has no way to go, and that loop never ended.
	for i in int(absf(middle_x - corner_x) / SPOT_STEP) + 1:
		var x := corner_x + way * SPOT_STEP * float(i)
		var cost := overlap(Vector2(x, feet_y), box, blocks)
		if cost <= CLEAR_ENOUGH:
			return Vector2(x, feet_y)
		if cost < best_cost:
			best_cost = cost
			best = Vector2(x, feet_y)
	return best


## `audience`: [{sprite, animator, fighter}] of those she touched. `after`: seconds the corner is still taken. `left`..`right` is the field between the panels; the party's Muse takes its right corner, the foes' its left, and both face in.
func setup(id: String, sheet: SpriteFrames, helps_party: bool, quick: bool, left: float, right: float, feet_y: float, audience: Array, after: float = 0.0) -> void:
	muse_id = id
	for_party = helps_party
	short = quick
	_left = left
	_right = right
	_floor = feet_y
	_facing = -1.0 if helps_party else 1.0
	_audience = audience
	z_index = 6  # front of house: before the fighters and their name plates, under popups, banner and menu
	figure = AnimatedSprite2D.new()
	figure.sprite_frames = sheet
	figure.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	figure.animation = &"idle"
	figure.offset = Vector2(0, -_box().y * 0.5)
	add_child(figure)
	_take_spot()
	position = _spot
	if not _keep_the_solo(MusicRhythm.heard_now()):
		act = {}
		_keep_time(MusicRhythm.beats_now(), after)
	advance(0.0)


## `now`: (beats since the grid's first, seconds a beat takes). Her arrival ends on a beat, she plays a whole number of them, and leaving starts on one.
func _keep_time(now: Vector2, after: float = 0.0) -> void:
	_wait = after
	_arrive = SHORT_ARRIVE if short else ARRIVE
	_play = SHORT_PLAY if short else PLAY
	_leave = SHORT_LEAVE if short else LEAVE
	_beat_sec = now.y if now.y >= BEAT_SEC_MIN and now.y <= BEAT_SEC_MAX else 0.0
	if _beat_sec <= 0.0:
		return
	_beat_at_start = now.x
	var to_beat := (1.0 - fposmod(now.x, 1.0)) * _beat_sec
	_wait = fposmod(to_beat - _arrive, _beat_sec)  # under one beat, unless the corner is taken
	_wait += ceilf(maxf(0.0, after - _wait) / _beat_sec) * _beat_sec
	_play = float(_tune_beats()) * _beat_sec


## Her arrival ends on the solo's first note and she leaves on its last. False when the song is not the one she was called for.
func _keep_the_solo(now: Dictionary) -> bool:
	if act.is_empty() or now.is_empty() or float(act["entry"]) < float(now["position_s"]):
		return false
	_stem = str(now["stem"])
	_pitch = float(now["pitch_scale"])
	var until := (float(act["entry"]) - float(now["position_s"])) / _pitch
	_arrive = minf(SHORT_ARRIVE if short else ARRIVE, until)
	_wait = until - _arrive
	_play = (float(act["end"]) - float(act["entry"])) / _pitch
	_leave = SHORT_LEAVE if short else LEAVE
	_pickup = (float(act["start"]) - float(act["entry"])) / _pitch
	var beat_sec := MusicRhythm.beats_now().y
	_beat_sec = beat_sec if beat_sec >= BEAT_SEC_MIN and beat_sec <= BEAT_SEC_MAX else 0.0
	return true


## Where the song says she is. If it changed or leapt, the solo is gone: she finishes the beat and goes.
func _with_the_solo(at: float) -> float:
	if _song_left or t >= _wait + _arrive + _play:
		return at
	var now := MusicRhythm.heard_now()
	var want: float = _wait + _arrive + (float(now["position_s"]) - float(act["entry"])) / _pitch if not now.is_empty() else INF
	if now.is_empty() or str(now["stem"]) != _stem or absf(want - at) > MuseCue.JUMP_SEC:
		_song_left = true
		bow_out()
		return at
	return maxf(t, want)


## Is her instrument the one sounding at second `at`? Between two solos of hers it is not, and she rests.
func _sounding(at: float) -> bool:
	if act.is_empty():
		return true
	var pos := float(act["entry"]) + (at - _wait - _arrive) * _pitch
	for p in act["parts"]:
		if pos >= float(p[0]) - 0.02 and pos < float(p[1]):
			return true
	return false


## Those her playing touched, known only once it lands.
func meet(audience: Array) -> void:
	_settle_audience()
	_audience = audience


## The one place that says how long a tune is; the sound is handed the same number.
func _tune_beats() -> int:
	if short:
		return SHORT_BEATS
	var bar := MusicRhythm.bar_now()
	var beats := bar * 2 if bar * 2 * _beat_sec <= TWO_BARS_MAX + 0.001 else bar
	return beats + int({"stacc": -1, "rubato": 1}.get(muse_id, 0))  # he is off a beat early, she cannot quite go


## Another Muse is called: she finishes on the next beat, or never comes on if nobody has seen her yet. Returns the seconds she still needs.
func bow_out() -> float:
	if beat(t)[0] == "wait":
		queue_free()
		return 0.0
	if beat(t)[0] != "leave":
		var done := maxf(0.0, t - _wait - _arrive)
		# Still on her way in, she plays one beat: a tune of none reads as "no song" to her sound.
		_play = minf(_play, maxf(1.0, ceilf(done / _beat_sec)) * _beat_sec if _beat_sec > 0.0 else maxf(done, 0.3))
	return maxf(0.0, total() - t)


func total() -> float:
	return _wait + _arrive + _play + _leave


## "wait", "arrive", "play", "leave" or "gone" at second `at`, with how far through it is.
func beat(at: float) -> Array:
	var x := at - _wait
	if x < 0.0:
		return ["wait", 0.0]
	if x < _arrive:
		return ["arrive", x / _arrive]
	if x < _arrive + _play:
		return ["play", (x - _arrive) / _play]
	if x < _arrive + _play + _leave:
		return ["leave", (x - _arrive - _play) / _leave]
	return ["gone", 1.0]


## Beats since the tune began, whole numbers being the strikes; without music, her own 3.2 bobs a second.
func _pulse() -> float:
	return (t - _wait - _arrive - _pickup) / (_beat_sec if _beat_sec > 0.0 else 0.3125)


func _process(delta: float) -> void:
	advance(delta / maxf(Engine.time_scale, 0.01))


func advance(sec: float) -> void:
	t = _with_the_music(t + sec) if act.is_empty() else _with_the_solo(t + sec)
	var now := beat(t)
	if now[0] == "play" and not _sounding(t):
		now[0] = "rest"
	if not _has_landed and not _song_left and not now[0] in ["wait", "arrive"] and t >= _wait + _arrive + _pickup:
		_has_landed = true
		landed.emit(int(act["beats"]) if not act.is_empty() else roundi(_play / _beat_sec) if _beat_sec > 0.0 else 0, _beat_sec)
	if now[0] in ["leave", "gone"]:
		_end_tune()
	if now[0] == "gone":
		_settle_audience()
		queue_free()
		return
	_step_clear_of_the_menu()
	position = position.lerp(_spot, clampf(sec * 8.0, 0.0, 1.0))
	_pose(str(now[0]), float(now[1]))
	_react(str(now[0]), float(now[1]))
	queue_redraw()


## The song is the truth. A slow frame stops her clock and not the song, so when she is behind she takes the whole gap at once; ahead, she waits for it.
## Whole beats of gap (a long frame, a loop) are let go: she may play one more or less, but never between beats.
func _with_the_music(at: float) -> float:
	if _beat_sec <= 0.0 or t <= 0.0:
		return at
	var now := MusicRhythm.beats_now()
	if now.y <= 0.0:
		return at
	var off := wrapf((now.x - _beat_at_start) * _beat_sec - at, -_beat_sec * 0.5, _beat_sec * 0.5)
	return at + off if off > 0.0 else maxf(t, at + off)


## A cameo can roll just before the command menu opens; she walks clear of it rather than play behind it.
func _step_clear_of_the_menu() -> void:
	if not menu_rect.is_valid():
		return
	var m: Rect2 = menu_rect.call()
	if m == _menu_seen:
		return
	_menu_seen = m
	if m.has_area() and m.intersects(body_rect()):
		_take_spot()


## Her side's corner. The foes' is often taken, and among them she reads as one more to target (cowir-story), so then she plays at them from the party's side; only there does anyone slide.
func _take_spot() -> void:
	var blocks: Array = avoid.call() if avoid.is_valid() else []
	var body := _body()
	var half := body.size.x * 0.5
	var left := Vector2(_left + half, _floor)
	var right := Vector2(_right - half, _floor)
	var at := left
	if for_party or overlap(left, body.size, blocks) > CLEAR_ENOUGH:
		at = choose_spot(right.x, (_left + _right) * 0.5, _floor, body.size, blocks)
	_facing = 1.0 if at == left else -1.0
	_spot = at - Vector2((body.get_center().x - _box().x * 0.5) * _facing, 0.0)


func _body() -> Rect2:
	return figure.sprite_frames.get_meta("body", Rect2(Vector2.ZERO, _box()))


## Where her body stands on the field once she has taken `_spot`.
func body_rect() -> Rect2:
	var body := _body()
	var mid := _spot.x + (body.get_center().x - _box().x * 0.5) * _facing
	return Rect2(mid - body.size.x * 0.5, _spot.y - _box().y + body.position.y, body.size.x, body.size.y)


func _box() -> Vector2:
	var sf := figure.sprite_frames
	return sf.get_frame_texture(&"idle", 0).get_size() if sf != null else Vector2(128, 128)


## The three beats, each in her own manner. Sheets face right; `back` is the outer edge she comes from, behind her.
func _pose(what: String, k: float) -> void:
	var back := -_facing
	var off := Vector2.ZERO
	var tilt := 0.0
	var alpha := 1.0
	var face := _facing
	if what == "wait":
		alpha = 0.0
	elif what == "arrive":
		var e := ease(k, 0.4)
		alpha = clampf(k * 3.0, 0.0, 1.0)
		if not short:
			match muse_id:
				"dolce":
					off.y = -70.0 * (1.0 - e)
				"rubato":
					off = Vector2(back * 40.0 * (1.0 - e), -50.0 * (1.0 - e) + sin(k * TAU * 2.0) * 5.0)
				"brava":
					var h := clampf((k - 0.35) / 0.65, 0.0, 1.0)  # she waits until everyone is looking
					alpha = 1.0 if h > 0.0 else 0.0
					off = Vector2(back * 60.0 * (1.0 - h), -sin(h * PI) * 46.0)
				"basso":
					off = Vector2(back * 54.0 * (1.0 - k), -absf(sin(k * PI * 2.0)) * 4.0)
				"glissy":
					off.x = back * 110.0 * (1.0 - e) + _facing * sin(k * PI) * 26.0
				"tutti":
					off = Vector2(back * 64.0 * (1.0 - k), -absf(sin(k * PI * 3.0)) * 8.0)
				"stacc", "caesura":
					pass  # suddenly, or simply, there
				_:
					off = Vector2(back * 50.0 * (1.0 - e), -sin(k * PI) * 26.0)
	elif what == "leave":
		alpha = 1.0 - clampf((k - 0.6) / 0.4, 0.0, 1.0)
		if not short:
			var go := clampf((k - 0.45) / 0.55, 0.0, 1.0)
			var bow := sin(clampf(k / 0.45, 0.0, 1.0) * PI)
			match muse_id:
				"dolce":
					off.y = -60.0 * go
					tilt = bow * 0.18
				"stacc":
					alpha = 1.0 if k < 0.3 else 0.0  # gone a beat too early, mid-bow
					tilt = bow * 0.3
				"brava":
					tilt = absf(sin(clampf(k / 0.8, 0.0, 1.0) * TAU)) * 0.32  # and a second bow nobody asked for
				"basso":
					tilt = bow * 0.1
					face = _facing if go <= 0.0 else back
					off = Vector2(back * 50.0 * go, -absf(sin(go * PI * 2.0)) * 4.0)
				"glissy":
					tilt = -go * 0.5
					off.x = back * 120.0 * go
				"rubato":
					face = back if k < 0.25 or k > 0.5 else _facing  # turns to go, turns back, then goes
					off = Vector2(back * 40.0 * go, -40.0 * go)
				"caesura":
					pass
				_:
					tilt = bow * 0.25
					off.x = back * 50.0 * go
	figure.position = off
	figure.rotation = tilt * _facing
	figure.modulate.a = alpha
	figure.flip_h = face < 0.0
	var anim: StringName = &"play" if what == "play" else &"idle"
	figure.animation = anim
	var n := figure.sprite_frames.get_frame_count(anim)
	var step := int(t * figure.sprite_frames.get_animation_speed(anim))
	# Caesura strikes once and lets it ring; everyone else keeps playing. On the beat, one time through `play` is one beat, its first frame the strike.
	if muse_id == "caesura" and what == "play":
		step = mini(int(_pulse() * n) if _beat_sec > 0.0 else int(k * n * 2.0), n - 1)
	elif what == "play" and _beat_sec > 0.0:
		step = int(fposmod(_pulse(), 1.0) * n)
	figure.frame = step % n


## Those she plays for bob to it; the foes she plays at sag. Only the picture's `offset` moves: a tilt or a shift of the sprite would carry its name and HP bar along.
func _react(what: String, k: float) -> void:
	var much := clampf(minf(k, 1.0 - k) * 5.0, 0.0, 1.0) if what == "play" else 0.0
	# Down on the beat, both sides: the party springs up between beats, the foes are pressed lower on each.
	var px := -absf(sin(_pulse() * PI)) * REACT_PX if for_party else REACT_PX * (0.75 + 0.25 * cos(_pulse() * TAU) if _beat_sec > 0.0 else 1.0)
	for a in _audience:
		var f: Variant = a.get("fighter")
		var an: Variant = a.get("animator")
		var busy: bool = is_instance_valid(an) and an.one_shot_running()
		var down: bool = f != null and (not is_instance_valid(f) or not f.is_alive)
		_nudge(a, 0.0 if busy or down else much * px)


## Moves one picture, and lets go for good once anything else (a level-up hop, a death) has written its offset.
func _nudge(a: Dictionary, px: float) -> void:
	var s: Variant = a.get("sprite")
	if a.get("released", false) or not is_instance_valid(s):
		return
	if not a.has("rest"):
		a["rest"] = s.offset
		a["last"] = s.offset
	if s.offset != a["last"]:
		a["released"] = true
		return
	s.offset = a["rest"] + Vector2(0.0, px / maxf(absf(s.scale.y), 0.01))
	a["last"] = s.offset


func _settle_audience() -> void:
	for a in _audience:
		if a.has("rest"):
			_nudge(a, 0.0)
	_audience = []


func _end_tune() -> void:
	if _has_landed and not _is_over:
		_is_over = true
		tune_over.emit()


func _exit_tree() -> void:
	_end_tune()
	_settle_audience()


## Notes rise from the instrument and fade above her. None travels to a target: a Muse never strikes.
func _draw() -> void:
	var now := beat(t)
	if figure == null or now[0] in ["wait", "arrive", "gone"]:
		return
	var ink := PARTY_INK if for_party else FOE_INK
	var gap := _beat_sec if _beat_sec > 0.0 else _play / float(2 if short else NOTES)
	var count := 1 if muse_id == "caesura" else roundi(_play / gap)
	for i in count:
		var struck := _wait + _arrive + _pickup + gap * float(i)
		var age := (t - struck) / NOTE_LIFE
		if age <= 0.0 or age >= 1.0 or not _sounding(struck):
			continue
		var at := Vector2(_facing * 22.0 + sin(age * 5.0 + i * 1.9) * 10.0 + (i % 3 - 1) * 14.0, -_box().y * 0.62 - age * 56.0)
		var c := Color(ink, minf(1.0, (1.0 - age) * 2.0))
		draw_circle(at, 4.5, c)
		draw_line(at + Vector2(4, 0), at + Vector2(4, -15), c, 2.0)
		draw_line(at + Vector2(4, -15), at + Vector2(10, -10), c, 2.0)
