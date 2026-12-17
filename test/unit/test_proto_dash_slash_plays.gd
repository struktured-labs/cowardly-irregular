extends GutTest

## PROTOTYPE (proto/ai-vfx-skillset): the layered dash-slash in assets/vfx_proto/ plays on the real FractalFX path.
## Played on Fire in .910; struktured ruled it less flashy than Fire's own look, so it is kept but unwired (2026-12-16).

const SEQ := "res://assets/vfx_proto/proto_dash_slash.json"
const FX_SRC := "res://src/battle/FractalFX.gd"
const BattleSceneScript := preload("res://src/battle/BattleScene.gd")
const FIRE_PALETTE := {"void": "ember", "steel": "flame", "spark": "fire"}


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


func test_fire_keeps_its_own_look_and_nothing_plays_the_prototype() -> void:
	## A VFX replaces an existing look only after beating it side by side (struktured 2026-12-16).
	var abilities = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
	assert_gt(abilities.size(), 100, "CONTROL: abilities.json was read")
	var fire: Dictionary = abilities.get("fire", {})
	assert_eq(str(fire.get("vfx", {}).get("sequence", "")), "fire_battle", "Fire plays its own look, fire_battle")
	assert_eq([int(fire.get("mp_cost", 0)), float(fire.get("damage_multiplier", 0)), str(fire.get("element", "")), str(fire.get("target_type", ""))],
		[8, 2.0, "fire", "single_enemy"], "Fire's cost, power, element and targeting are unchanged")
	for id in abilities:
		var a = abilities[id]
		if a is Dictionary and a.get("vfx") is Dictionary:
			assert_ne(str(a["vfx"].get("sequence", "")), "proto_dash_slash", "%s plays the unwired prototype" % id)


func test_the_kept_copy_matches_the_prototype_file() -> void:
	## The game reads data/vfx_sequences.json; the clip tool and the review pass read the asset file. They must not drift.
	var wired: Dictionary = FractalFX.load_sequence("proto_dash_slash")
	assert_false(wired.is_empty(), "CONTROL: the game can load the sequence by id")
	## Fire's copy (struktured 2026-12-16): no lunge; the slash (3) and afterglow (6) flourish around the caster; the hit lands on the enemy.
	var want: Array = []
	for p in _seq().get("phases", []):
		if str(p.get("kind", "")) == "lunge":
			continue
		var q: Dictionary = p.duplicate(true)
		if str(q.get("layer", "")).begins_with("3 ") or str(q.get("layer", "")).begins_with("6 "):
			q["origin"] = "caster"
		## Recoloured as fire (review take 2): the same layers on Fire's own ramps and the fire strips.
		if FIRE_PALETTE.has(str(q.get("palette", ""))):
			q["palette"] = FIRE_PALETTE[str(q["palette"])]
		if q.has("texture"):
			q["texture"] = str(q["texture"]).replace("/dash_slash_", "/fire_slash_")
		want.append(q)
	assert_eq(JSON.stringify(wired.get("phases", [])), JSON.stringify(want), "the prototype's phases, flourish moved to the caster, no lunge")
	for p in wired.get("phases", []):
		assert_ne(str(p.get("kind", "")), "lunge", "a cast never moves the caster")
		if str(p.get("layer", "")).begins_with("5 "):
			assert_eq(str(p.get("origin", "target")), "target", "the hit lands on the enemy: %s" % p.get("kind"))


func test_a_fire_cast_still_burns_and_the_kept_prototype_still_times() -> void:
	## Smoke: the live executor casts Fire as before with its own look; the kept sequence stays playable.
	var mage := Combatant.new()
	mage.initialize({"name": "Mage", "max_hp": 500, "max_mp": 99, "attack": 10, "defense": 10, "magic": 60, "speed": 10})
	add_child_autofree(mage)
	var slime := Combatant.new()
	slime.initialize({"name": "Slime", "max_hp": 9999, "max_mp": 0, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(slime)
	BattleManager.player_party.assign([mage] as Array[Combatant])
	BattleManager.enemy_party.assign([slime] as Array[Combatant])
	var hp0 := slime.current_hp
	BattleManager._execute_magic_ability(mage, JobSystem.get_ability("fire").duplicate(true), [slime])
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	assert_gt(hp0 - slime.current_hp, 0, "Fire still deals damage")
	assert_eq(str(AbilityVFX.resolve(JobSystem.get_ability("fire")).get("sequence", "")), "fire_battle", "and resolves to its own look")
	assert_gt(BattleSceneScript.sequence_total("proto_dash_slash"), 0.3, "the kept prototype can still be timed")
