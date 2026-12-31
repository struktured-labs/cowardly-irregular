extends GutTest

## The credits roll over their world's song, which loops. Measured on .947: the longest roll at 200% is 69.0 s
## on credits_medieval's 73.4 s, so a few more credit rows would start World 1's song over under the names.
## Every roll_credits step a cutscene authors, at every text size: the scroll and its fade end inside one play of the song.

const CreditsScript = preload("res://src/ui/CreditsSequence.gd")
const PRESETS: Array = SettingsMenu.TEXT_SIZE_PRESETS
const FADE_S := 0.6  # CreditsSequence.play fades the song out for this long after the scroll

var _c: Node = null
var _orig_scale: float = 1.0


func before_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		_orig_scale = float(gs.text_size_scale)


func after_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = _orig_scale


## Every {"type": "roll_credits"} step under data/cutscenes, as [file, world, music].
func _rolls() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at("res://data/cutscenes"):
		if not f.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/" + f))
		_walk(data, f, out)
	return out


func _walk(node: Variant, f: String, out: Array) -> void:
	if node is Dictionary:
		if str(node.get("type", "")) == "roll_credits":
			out.append([f, int(node.get("world", 0)), str(node.get("music", ""))])
		for v in node.values():
			_walk(v, f, out)
	elif node is Array:
		for v in node:
			_walk(v, f, out)


func _song_length(track: String) -> float:
	var row: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/music_manifest.json")) as Dictionary).get("tracks", {}).get(track, {})
	var stream: AudioStream = load("res://" + str(row.get("file", ""))) if row.has("file") else null
	return stream.get_length() if stream != null else 0.0


## Seconds from the first row entering to the song fading out, at one text size; the same sum _scroll_and_wait tweens.
func _roll_seconds(world: int, scale: float) -> float:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = scale
	_c = CreditsScript.new()
	_c._world = world
	add_child_autofree(_c)
	await wait_frames(2)
	_c._build_ui()
	await wait_frames(2)
	var s: float = (_c._viewport_size().y + _c._scroll_root.custom_minimum_size.y) / CreditsScript.SCROLL_PX_PER_SEC + FADE_S
	_c.queue_free()
	await wait_frames(1)
	return s


func test_every_credits_roll_ends_inside_one_play_of_its_song() -> void:
	var rolls := _rolls()
	assert_gte(rolls.size(), 6, "CONTROL: every world's ending rolls the credits (found %d)" % rolls.size())
	var longest := 0.0
	for r in rolls:
		var song: float = _song_length(r[2])
		assert_gt(song, 30.0, "CONTROL: %s's song %s has a length (%.1f s)" % [r[0], r[2], song])
		for scale in PRESETS:
			var roll: float = await _roll_seconds(r[1], float(scale))
			longest = maxf(longest, roll)
			assert_lt(roll, song, "%s at %d%%: the credits take %.1f s and %s loops at %.1f s, so the song starts over under the names"
				% [r[0], int(round(float(scale) * 100.0)), roll, r[2], song])
	gut.p("longest roll %.1f s" % longest)


## The arm above can only red if a roll is long enough to measure: at the largest size it takes most of a minute.
func test_CONTROL_the_largest_roll_is_long_enough_to_judge() -> void:
	var roll: float = await _roll_seconds(1, float(PRESETS.max()))
	assert_gt(roll, 45.0, "CONTROL: World 1's roll at the largest size is %.1f s, too short for the song check to mean anything" % roll)
