extends GutTest
## tools/fx_clip.gd never wired FractalFX.on_element_phase, so its clips dropped half of fire_battle (struktured 2026-12-17: "U are skipping the entire seq of the og one").

const Clip := preload("res://tools/fx_clip.gd")
const ELEMENT_KINDS := ["eruption", "pillar", "gather", "fall", "rise"]


func test_the_clip_counts_the_phases_effect_system_draws() -> void:
	var fire: Dictionary = FractalFX.load_sequence("fire_battle")
	assert_false(fire.is_empty(), "FLOOR: fire_battle exists")
	var kinds: Array = []
	for p in fire.get("phases", []):
		kinds.append(str(p.get("kind", "")))
	var want := 0
	for k in kinds:
		if k in ELEMENT_KINDS:
			want += 1
	assert_gt(want, 0, "CONTROL: fire_battle has element phases (%s)" % str(kinds))
	assert_eq(Clip._element_phase_count(fire, 3), want, "every element phase of fire_battle is expected at tier 3")
	var gated := {"phases": [{"kind": "eruption", "at": 0.0}, {"kind": "fall", "at": 0.0, "min_tier": 3}, {"kind": "ring", "at": 0.0}]}
	assert_eq(Clip._element_phase_count(gated, 1), 1, "a phase waiting for tier 3 is not expected at tier 1, and a ring is not an element phase")
	assert_eq(Clip._element_phase_count(gated, 3), 2, "both are expected at tier 3")


func test_the_clip_hands_element_phases_to_effect_system() -> void:
	## The mechanism: fx_clip.gd hooks on_element_phase and refuses a clip where fewer drew than the sequence holds.
	var src := FileAccess.get_file_as_string("res://tools/fx_clip.gd")
	assert_true(src.contains("fx.on_element_phase = _run_element"), "fx_clip.gd hooks FractalFX's element phases")
	assert_true(src.contains("_element_runs < expected"), "and refuses a clip that drew fewer than the sequence holds")


var _seen: Array = []


func _note_kind(kind: String, _at: Vector2, _from: Vector2, _power: float, _phase: Dictionary) -> void:
	_seen.append(kind)


func test_fractal_fx_hands_every_element_kind_to_its_hook() -> void:
	## A member hook, cleared after, and the release timer waited out: as test_fire_erupts_in_phases does (a lambda here corrupted the heap at exit).
	_seen.clear()
	var host := Node2D.new()
	add_child_autofree(host)
	var fx := FractalFX.new(host)
	fx.on_element_phase = _note_kind
	var phases: Array = []
	for k in ELEMENT_KINDS:
		phases.append({"kind": k, "at": 0.0})
	var total: float = fx.play({"phases": phases}, Vector2(600, 300), Vector2(200, 300))
	fx.on_element_phase = Callable()
	var seen := _seen.duplicate()
	seen.sort()
	var want := ELEMENT_KINDS.duplicate()
	want.sort()
	assert_eq(seen, want, "every element kind reaches the hook, none is drawn or dropped inside FractalFX")
	await get_tree().create_timer(total + 0.6).timeout
