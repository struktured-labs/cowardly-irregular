extends GutTest

## Every fragment reveal must sound and look like the world its boss falls in. W5 and W6 named the PREVIOUS world's bed and backdrop.

const CUTSCENE_DIR := "res://data/cutscenes"
const MUSIC_MANIFEST := "res://data/music_manifest.json"
const GAMELOOP := "res://src/GameLoop.gd"
## A gate flag's theme names its world; W1's flags are w1_-prefixed.
const THEME_WORLD := {"suburban": 2, "steampunk": 3, "industrial": 4, "futuristic": 5, "abstract": 6}

## A fragment shows where it happened: its authored `location`, on the still that is that place (nothing reads the field).
const PLACE_BACKDROP := {
	"world1_fragment_arbiter": "cave_entrance",         # grimhollow_mine_gate
	"world1_fragment_warden": "prologue_village",       # sandrift_closed_road
	"world1_fragment_tempo": "prologue_forest",         # eldertree_clearing
	"world1_fragment_curator": "throne_room",           # ironhaven_temple_hearth
	"world2_fragment_arbiter": "suburban_school",       # maple_heights_room_204, a classroom
	"world2_fragment_curator": "community_center",      # hoa_community_center
	"world2_fragment_tempo": "maple_heights_street",    # maple_heights_outroad
	"world3_fragment_warden": "industrial_factory",     # ironhaven assembly floor station seven, the conveyor line
	"world3_fragment_arbiter": "director_office",       # ironhaven control room log shelf, the filing cabinets
	"world3_fragment_curator": "industrial_furnace",    # ironhaven pipeline junction four, "The Warm Zero"
	"world3_fragment_tempo": "rivet_row_factory",       # ironhaven timekeeping post, the yard at shift change
	"world3_fragment_standing_order": "brasston_square",   # brasston_concrete_street_pale_ring
	"world3_fragment_tolerance_limit": "brasston_square",  # brasston_run_past_the_inn
	"world3_fragment_requisition": "brasston_square",      # brasston_top_street_crates
	"world3_fragment_grand_schedule": "mechanism_interior",  # steampunk_mechanism_gear_train
}


## Each world's backdrops, derived from what its non-fragment overlay scenes actually show.
## Songs written for one fragment, whose names carry no world.
const OWN_SONG := {"world1_fragment_warden": "cutscene_alt_witness_lament"}


func _world_backdrops() -> Dictionary:
	var out: Dictionary = {}
	var dir := DirAccess.open(CUTSCENE_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json") or f.contains("_fragment_"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [CUTSCENE_DIR, f]))
		if not (parsed is Dictionary) or str((parsed as Dictionary).get("presentation", "")) == "staged":
			continue
		var bg := str((parsed as Dictionary).get("background", ""))
		if bg == "":
			continue
		var w := int((parsed as Dictionary).get("world", 0))
		if not out.has(w):
			out[w] = {}
		out[w][bg] = true
	return out


func _fragment_scenes() -> Dictionary:
	var out: Dictionary = {}
	var dir := DirAccess.open(CUTSCENE_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json") or not f.contains("_fragment_"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [CUTSCENE_DIR, f]))
		if parsed is Dictionary:
			out[f.replace(".json", "")] = parsed
	return out


## The world a scene declares, which the director colours its backdrop by and the gallery files it under; the file's worldN prefix is not it (world3_fragment_<archetype> is W4's industrial set).
func _world_of(scene: Dictionary) -> int:
	return int(scene.get("world", 0))


## The world a gate flag's boss falls in, or 0 when the flag names none.
func _flag_world(flag: String) -> int:
	if flag.begins_with("w1_"):
		return 1
	for theme in THEME_WORLD:
		if flag.ends_with("_%s_defeated" % theme):
			return THEME_WORLD[theme]
	return 0


func _bed(scene: Dictionary) -> String:
	for step in scene.get("steps", []):
		if step is Dictionary and (step as Dictionary).get("type") == "play_music":
			return str((step as Dictionary).get("track", ""))
	return ""


func test_the_fragment_scan_finds_the_whole_set() -> void:
	var s := _fragment_scenes()
	assert_eq(s.size(), 24, "CONTROL: one fragment per masterite, 4 archetypes x 6 themes (W3 steampunk's four are named for the boss); found %d" % s.size())
	assert_true(s.has("world1_fragment_warden"), "CONTROL: a known fragment scene must be found")
	assert_false(s.has("world4_fragment_warden"),
		"there is no world4 fragment set — if one was authored, raise this count")


func test_every_fragment_bed_belongs_to_its_own_world() -> void:
	var offenders: Array = []
	var scenes_once := _fragment_scenes()
	for id in scenes_once:
		var w := _world_of(scenes_once[id])
		var bed := _bed(scenes_once[id])
		assert_ne(bed, "", "%s must name a music bed" % id)
		if not bed.begins_with("cutscene_w%d_" % w) and OWN_SONG.get(id, "") != bed:
			offenders.append("%s (world %d) plays %s, expected a cutscene_w%d_* bed" % [id, w, bed, w])
	offenders.sort()
	assert_eq(offenders, [],
		("a fragment reveal must play its OWN world's bed. W1-W3 each did; W5 played "
		+ "cutscene_w4_foreman_confession and W6 played cutscene_w5_cached_memory — the previous world's, "
		+ "on both counts, with no world4 fragment set existing at all. That is a slide, not a scheme: if "
		+ "recalling the previous world were the design, W2 would use W1's bed and it does not. Offenders: %s") % str(offenders))


func test_every_fragment_backdrop_belongs_to_its_own_world() -> void:
	var worlds := _world_backdrops()
	assert_true(worlds.get(5, {}).has("node_prime") and not worlds.get(5, {}).has("industrial_factory"),
		"CONTROL: W5's derived set holds its own backdrop and not W4's: %s" % str(worlds.get(5, {}).keys()))
	var offenders: Array = []
	var scenes_once := _fragment_scenes()
	for id in scenes_once:
		var w := _world_of(scenes_once[id])
		var bg := str(scenes_once[id].get("background", ""))
		if not worlds.get(w, {}).has(bg):
			offenders.append("%s (world %d) shows %s, not one of world %d's %s" % [id, w, bg, w, str(worlds.get(w, {}).keys())])
	offenders.sort()
	assert_eq(offenders, [],
		("the backdrop slid with the bed and is the half that is actually visible: W5's digital-perimeter "
		+ "fragments rendered industrial_factory (W4) and W6's abstract-threshold fragments rendered "
		+ "node_prime (W5). Both resolve to real assets, so this was on screen, not inert. Offenders: %s") % str(offenders))


func test_a_fragment_declares_the_world_its_boss_falls_in() -> void:
	var s: GDScript = load(GAMELOOP)
	assert_not_null(s, "GameLoop.gd must load")
	var gates: Dictionary = s.get_script_constant_map().get("_FRAGMENT_GATES", {}) if s else {}
	var scenes := _fragment_scenes()
	assert_eq(gates.size(), scenes.size(), "CONTROL: one gate per fragment scene (%d gates, %d scenes)" % [gates.size(), scenes.size()])
	assert_eq(_flag_world(str(gates.get("world3_fragment_warden", {}).get("flag", ""))), 4,
		"CONTROL: the industrial Warden's gate reads as world 4: %s" % str(gates.get("world3_fragment_warden", {})))
	var offenders: Array = []
	for id in gates:
		var boss_world := _flag_world(str(gates[id].get("flag", "")))
		assert_gt(boss_world, 0, "%s's gate flag %s must name its world" % [id, gates[id].get("flag", "")])
		var declared := _world_of(scenes.get(id, {}))
		if declared != boss_world:
			offenders.append("%s declares world %d, its boss falls in world %d" % [id, declared, boss_world])
	offenders.sort()
	assert_eq(offenders, [],
		("a fragment is the world its boss falls in: the director tints its backdrop by `world` and the gallery files it "
		+ "there. The four industrial reveals said world 3, so a W4 boss's fragment played a steampunk room to W3's bed. "
		+ "Offenders: %s") % str(offenders))


func test_every_fragment_bed_resolves_in_the_music_manifest() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MUSIC_MANIFEST))
	var tracks: Dictionary = {}
	if raw is Dictionary:
		tracks = (raw as Dictionary).get("tracks", raw)
	assert_gt(tracks.size(), 50, "CONTROL: the music manifest should hold many tracks, got %d" % tracks.size())
	var missing: Array = []
	var scenes_once := _fragment_scenes()
	for id in scenes_once:
		var bed := _bed(scenes_once[id])
		if bed != "" and not tracks.has(bed):
			missing.append("%s -> %s" % [id, bed])
	assert_eq(missing, [],
		("a fragment bed names a track absent from the manifest, which plays as silence — add the track to "
		+ "data/music_manifest.json or correct the spelling in the scene's play_music step: %s") % str(missing))


func test_a_fragment_shows_the_place_it_names() -> void:
	var scenes := _fragment_scenes()
	for id in PLACE_BACKDROP:
		assert_true(scenes.has(id), "CONTROL: %s exists" % id)
		var scene: Dictionary = scenes.get(id, {})
		assert_ne(str(scene.get("location", "")), "", "CONTROL: %s names a location" % id)
		assert_eq(str(scene.get("background", "")), PLACE_BACKDROP[id],
			"%s happens at %s, so it shows %s, not its world's generic still" % [id, scene.get("location", ""), PLACE_BACKDROP[id]])
		assert_true(ResourceLoader.exists("res://assets/cutscene_backdrops/%s.png" % PLACE_BACKDROP[id]),
			"%s's still %s is on disk" % [id, PLACE_BACKDROP[id]])
