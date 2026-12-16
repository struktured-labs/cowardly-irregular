extends GutTest

## PROTOTYPE (proto/ai-vfx-skillset): the layered dash-slash in assets/vfx_proto/ plays on the real FractalFX path.
## It is not wired to any ability; this proves the sequence file, its strips and its layers are sound.

const SEQ := "res://assets/vfx_proto/proto_dash_slash.json"
const FX_SRC := "res://src/battle/FractalFX.gd"


func _seq() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SEQ))
	return parsed if parsed is Dictionary else {}


func _handled_kinds() -> Array:
	## Derived from FractalFX._run's match arms, so a kind the engine drops is caught here.
	var src := FileAccess.get_file_as_string(FX_SRC)
	var body := src.substr(src.find("func _run("), src.find("# ── the recursive emitter") - src.find("func _run("))
	var out: Array = []
	## An arm may name several kinds ("eruption", "pillar", ...): take every quoted name on a match line.
	var line_re := RegEx.create_from_string("\\n\\t\\t(\"[a-z_]+\"(?:, \"[a-z_]+\")*):")
	var name_re := RegEx.create_from_string("\"([a-z_]+)\"")
	for m in line_re.search_all(body):
		for k in name_re.search_all(m.get_string(1)):
			out.append(k.get_string(1))
	return out


func test_every_phase_is_a_kind_the_engine_plays() -> void:
	var kinds := _handled_kinds()
	assert_gt(kinds.size(), 20, "CONTROL: _run's arms were read (%d)" % kinds.size())
	var phases: Array = _seq().get("phases", [])
	assert_gt(phases.size(), 10, "CONTROL: the prototype sequence loaded")
	for p in phases:
		assert_true(kinds.has(str(p.get("kind", ""))), "%s: kind '%s' has no arm in FractalFX._run" % [p.get("layer", "?"), p.get("kind")])


func test_it_covers_all_six_layers_and_each_phase_names_its_layer() -> void:
	var layers := {}
	for p in _seq().get("phases", []):
		assert_true(p.has("layer"), "every phase names its layer (the review pass directs by layer): %s" % str(p))
		layers[str(p.get("layer", "")).get_slice(" ", 0)] = true
	assert_eq(layers.keys().size(), 6, "anticipation, dash, slash, sparks, impact, afterglow: %s" % str(layers.keys()))


func test_every_strip_loads_and_slices_into_whole_cells() -> void:
	var strips := 0
	for p in _seq().get("phases", []):
		if str(p.get("kind", "")) != "frames":
			continue
		strips += 1
		var tex = load(str(p["texture"]))
		assert_true(tex is Texture2D, "%s: %s loads" % [p["layer"], p["texture"]])
		if tex is Texture2D:
			assert_eq(int(tex.get_width()) % int(p["hframes"]), 0, "%s: %d px wide splits into %d cells" % [p["layer"], tex.get_width(), p["hframes"]])
		assert_eq(float(p.get("scale", 0.0)), floorf(float(p.get("scale", 0.0))), "%s: pixel art scales by a whole number" % p["layer"])
	assert_eq(strips, 3, "CONTROL: the arc, burst and afterglow strips")


func test_the_hit_lands_on_impact_and_the_impact_layer_is_one_moment() -> void:
	var seq := _seq()
	assert_almost_eq(FractalFX.impact_time(seq), 0.22, 0.001, "damage numbers wait for the declared impact")
	var at := {}
	for p in seq.get("phases", []):
		if str(p.get("kind", "")) in ["impact_frame", "hitstop", "flash", "shake"] and str(p.get("layer", "")).begins_with("5"):
			at[snappedf(float(p["at"]), 0.001)] = true
	assert_eq(at.keys(), [0.22], "impact_frame, hitstop, flash and shake share one moment")


func test_it_plays_headless_and_draws_every_strip() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	## Counted by ARRIVAL: each strip frees itself when it fades, so the end state holds none of them.
	var drawn := {}
	host.child_entered_tree.connect(func(c: Node) -> void:
		if c is Sprite2D and (c as Sprite2D).texture != null:
			drawn[(c as Sprite2D).texture.resource_path.get_file().get_basename()] = true)
	var fx := FractalFX.new(host, 7)
	var total: float = fx.play(_seq(), Vector2(900, 430), Vector2(360, 435), 1.0)
	assert_gt(total, 0.6, "CONTROL: the sequence has a timeline (%.2f battle s)" % total)
	await wait_seconds(total + 0.1)
	assert_gt(fx.spawned, 10, "the layers spawned nodes (%d)" % fx.spawned)
	for n in ["dash_slash_arc", "dash_slash_burst", "dash_slash_fade"]:
		assert_true(drawn.has(n), "%s was drawn (drew: %s)" % [n, str(drawn.keys())])
