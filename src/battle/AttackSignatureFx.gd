class_name AttackSignatureFx
extends RefCounted
## Draws a class's attack signature (AttackFxProfiles) as its OWN nodes under `host`, at `at`.
## Code-drawn — Line2D and Polygon2D, no textures, no assets — and it never reads or writes an actor's
## sprite: the overlay sits above the struck figure, the artist's frames stay exactly as authored.
## Every node frees itself by AttackFxProfiles.overlay_seconds(profile) (+ a frame of slack).

## The shapes are authored at the weapon spark's scale; the battle draws 256 px figures, so the class mark is
## drawn this much bigger to read as the hit's headline rather than a detail of it (measured on the render).
const BASE_SCALE := 1.6


## `dir` = the way the target is knocked (-1 left, +1 right). `w` = the hit's weight (0-1).
## `reduced` = Reduce Flashes (smaller, dimmer, no core flare). `brief` = the MINIMAL tier's short read.
static func play(host: Node, profile: Dictionary, at: Vector2, dir: float, w: float, reduced: bool = false, brief: bool = false) -> Node2D:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var sig: String = str(profile.get("signature", "plain"))
	if sig == "plain" or not AttackFxProfiles.SIGNATURES.has(sig):
		return null
	var root := Node2D.new()
	root.name = "AttackSig_" + sig
	root.position = at
	root.set_meta("signature", sig)
	root.set_meta("profile_id", str(profile.get("id", "")))
	host.add_child(root)
	w = clampf(w, 0.0, 1.0)
	var c: Color = AttackFxProfiles.color_of(profile, "color")
	var a: Color = AttackFxProfiles.color_of(profile, "accent", Color.WHITE)
	var alpha: float = 0.7 if reduced else 1.0
	c.a = alpha
	a.a = alpha
	var k: float = BASE_SCALE * float(profile.get("size", 1.0)) * (1.0 + 0.35 * w) * (0.75 if reduced else 1.0)
	var life: float = float(profile.get("life", 0.2)) * (0.7 if brief else 1.0)
	var freeze: float = 0.0 if brief else float(profile.get("freeze", 0.0))
	var strokes: int = 1 if brief else maxi(1, int(profile.get("strokes", 1)))
	var stagger: float = float(profile.get("stagger", 0.0))
	var f: float = -1.0 if dir < 0.0 else 1.0
	match sig:
		"heavy_slash":
			_heavy_slash(root, c, a, k, life, freeze, f, reduced)
		"twin_streak":
			_twin_streak(root, c, a, k, life, strokes, stagger, f)
		"arcane_glyph":
			_arcane_glyph(root, c, a, k, life, reduced)
		"holy_ring":
			_holy_ring(root, c, a, k, life, reduced)
		"sound_ripple":
			_sound_ripple(root, c, a, k, life, strokes, stagger, f)
	var total: float = (stagger * float(strokes - 1)) + freeze + life
	root.set_meta("lifetime", total)
	var t := root.create_tween()
	t.tween_interval(total + 0.02)
	t.tween_callback(root.queue_free)
	return root


## A thick, held arc of the class colour with a white-hot core, and an eight-ray impact star.
## The `freeze` is the arc's own: it hangs at full strength before fading (a visual hit-stop that
## pauses nothing — the turn's timers never see it).
static func _heavy_slash(root: Node2D, c: Color, a: Color, k: float, life: float, freeze: float, f: float, reduced: bool) -> void:
	_stroke(root, _arc(Vector2(-46, -42) * k, Vector2(44, 40) * k, 26.0 * k, f), 16.0 * k, c, life, 0.0, freeze)
	if not reduced:
		_stroke(root, _arc(Vector2(-40, -36) * k, Vector2(38, 34) * k, 22.0 * k, f), 5.0 * k, a, life * 0.8, 0.0, freeze)
	for i in 8:
		var ang: float = TAU * float(i) / 8.0 + 0.2
		var d := Vector2(cos(ang), sin(ang))
		_stroke(root, PackedVector2Array([d * 10.0 * k, d * (30.0 + 8.0 * float(i % 2)) * k]), 5.0 * k, a if i % 2 == 0 else c, life * 0.7, 0.02, freeze)


## Fast diagonal streaks, one per stroke, crossing in an X, each with a thin trailing speed line.
static func _twin_streak(root: Node2D, c: Color, a: Color, k: float, life: float, strokes: int, stagger: float, f: float) -> void:
	for i in strokes:
		var s: float = 1.0 if i % 2 == 0 else -1.0
		var off := Vector2(0, -6.0 + 8.0 * float(i)) * k
		var from := Vector2(-34 * f, -30 * s) * k + off
		var to := Vector2(34 * f, 26 * s) * k + off
		_stroke(root, PackedVector2Array([from, to]), 7.0 * k, c, life, stagger * float(i), 0.0)
		_stroke(root, PackedVector2Array([from * 0.9, to * 0.9]), 2.0 * k, a, life * 0.9, stagger * float(i), 0.0)
		_stroke(root, PackedVector2Array([from + Vector2(-10 * f, 4) * k, from + Vector2(-34 * f, 10) * k]), 2.0 * k, a, life * 0.7, stagger * float(i) + 0.01, 0.0)


## A turning hexagram inside a ring, at the staff's point, with sparks flung off its corners.
static func _arcane_glyph(root: Node2D, c: Color, a: Color, k: float, life: float, reduced: bool) -> void:
	var glyph := Node2D.new()
	root.add_child(glyph)
	_stroke(glyph, _ellipse(Vector2.ZERO, Vector2(30, 30) * k, 24), 3.0 * k, c, life, 0.0, 0.0, false)
	for tri in 2:
		var pts := PackedVector2Array()
		for i in 4:
			var ang: float = -PI * 0.5 + TAU * float(i) / 3.0 + PI * float(tri)
			pts.append(Vector2(cos(ang), sin(ang)) * 24.0 * k)
		_stroke(glyph, pts, 2.5 * k, a if tri == 0 else c, life, 0.02, 0.0, false)
	glyph.scale = Vector2(0.4, 0.4)
	var gt := glyph.create_tween()
	gt.tween_property(glyph, "scale", Vector2.ONE, life * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	gt.parallel().tween_property(glyph, "rotation", PI / 3.0, life)
	if not reduced:
		for i in 6:
			var ang2: float = -PI * 0.5 + TAU * float(i) / 6.0
			var d := Vector2(cos(ang2), sin(ang2))
			_stroke(root, PackedVector2Array([d * 30.0 * k, d * 44.0 * k]), 3.0 * k, a, life * 0.6, life * 0.25, 0.0)


## A radiant ring that opens flat on the target's footing, a tall cross of light, and a halo above.
static func _holy_ring(root: Node2D, c: Color, a: Color, k: float, life: float, reduced: bool) -> void:
	var ring := _stroke(root, _ellipse(Vector2(0, 18) * k, Vector2(40, 12) * k, 28), 4.0 * k, c, life, 0.0, 0.0, false)
	ring.scale = Vector2(0.3, 0.3)
	ring.create_tween().tween_property(ring, "scale", Vector2(1.3, 1.3), life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_stroke(root, PackedVector2Array([Vector2(0, -52) * k, Vector2(0, 30) * k]), 6.0 * k, a, life * 0.8, 0.0, 0.0)
	_stroke(root, PackedVector2Array([Vector2(-22, -16) * k, Vector2(22, -16) * k]), 5.0 * k, a, life * 0.8, 0.02, 0.0)
	if not reduced:
		var halo := _stroke(root, _ellipse(Vector2(0, -50) * k, Vector2(16, 5) * k, 20), 2.5 * k, c, life * 0.85, 0.04, 0.0, false)
		halo.create_tween().tween_property(halo, "position:y", -10.0 * k, life)


## Sound made visible: concentric arcs rolling off the strike in the knock's direction, and notes rising.
static func _sound_ripple(root: Node2D, c: Color, a: Color, k: float, life: float, strokes: int, stagger: float, f: float) -> void:
	for i in strokes:
		var r: float = (16.0 + 12.0 * float(i)) * k
		var pts := PackedVector2Array()
		for j in 9:
			var ang: float = lerpf(-0.9, 0.9, float(j) / 8.0)
			pts.append(Vector2(cos(ang) * r * f, sin(ang) * r))
		var arc := _stroke(root, pts, 3.0 * k, c, life, stagger * float(i), 0.0, false)
		arc.create_tween().tween_property(arc, "position:x", 18.0 * k * f, life + stagger * float(i))
	for n in 2:
		var note := _note(a, k)
		note.position = Vector2((-14.0 + 22.0 * float(n)) * k, -18.0 * k)
		note.modulate.a = 0.0
		root.add_child(note)
		var nt := note.create_tween()
		nt.tween_interval(0.03 + 0.05 * float(n))
		nt.tween_property(note, "modulate:a", 1.0, 0.03)
		nt.parallel().tween_property(note, "position:y", note.position.y - 26.0 * k, life * 0.8)
		nt.tween_property(note, "modulate:a", 0.0, maxf(0.01, life * 0.2 - 0.06))


## An eighth note: a filled oval head and a stem with a flag.
static func _note(col: Color, k: float) -> Node2D:
	var n := Node2D.new()
	var head := Polygon2D.new()
	head.polygon = _ellipse(Vector2.ZERO, Vector2(5, 4) * k, 10)
	head.color = col
	n.add_child(head)
	var stem := Line2D.new()
	stem.points = PackedVector2Array([Vector2(4, 0) * k, Vector2(4, -14) * k, Vector2(10, -9) * k])
	stem.width = 2.0 * k
	stem.default_color = col
	stem.antialiased = false
	n.add_child(stem)
	return n


static func _arc(from: Vector2, to: Vector2, bulge: float, f: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var normal: Vector2 = (to - from).orthogonal().normalized()
	for i in 11:
		var t: float = float(i) / 10.0
		var p: Vector2 = from.lerp(to, t) + normal * bulge * sin(PI * t)
		pts.append(Vector2(p.x * f, p.y))
	return pts


static func _ellipse(center: Vector2, r: Vector2, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var ang: float = TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(ang) * r.x, sin(ang) * r.y))
	return pts


## One stroke: in over 0.02 s after `delay`, held at full for `hold`, then thins and fades over the rest of `life`.
static func _stroke(parent: Node, pts: PackedVector2Array, width: float, col: Color, life: float, delay: float, hold: float, taper: bool = true) -> Line2D:
	var line := Line2D.new()
	line.points = pts
	line.width = width
	line.default_color = Color(col.r, col.g, col.b, 0.0)
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = false
	if taper:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.2))
		curve.add_point(Vector2(0.5, 1.0))
		curve.add_point(Vector2(1.0, 0.2))
		line.width_curve = curve
	parent.add_child(line)
	var t := line.create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(line, "default_color:a", col.a, 0.02)
	if hold > 0.0:
		t.tween_interval(hold)
	var fade: float = maxf(0.01, life - 0.02)
	t.tween_property(line, "default_color:a", 0.0, fade).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(line, "width", width * 0.25, fade)
	return line
