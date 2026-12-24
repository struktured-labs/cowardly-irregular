extends GutTest

## The demo's last minute: the song starts as the Fighter steps through and runs on into World 2, not handed back to the map and started again (2026-12-23).

const SONG := "cutscene_w2_portal_arrival"
const BED := "title"

var _heard: Array = []


func before_each() -> void:
	SoundManager.stop_music()
	SoundManager.play_music(BED)
	_heard = []


func after_each() -> void:
	SoundManager.stop_music()


func _scene(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))


func _director() -> Node:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	return d


## Plays `first`, then `second` chained the way GameLoop chains, noting every song heard on the way.
func _play(d: Node, first: Dictionary, second: Dictionary) -> void:
	var over := [false]
	d.cutscene_finished.connect(func(id: String) -> void:
		if id == "first" and not second.is_empty():
			d.play_cutscene_from_data("second", second)
		else:
			over[0] = true)
	d.play_cutscene_from_data("first", first)
	for i in 600:
		var now := str(SoundManager._current_music) if SoundManager._music_playing else ""
		if _heard.is_empty() or _heard[-1] != now:
			_heard.append(now)
		if over[0]:
			break
		await get_tree().process_frame
	assert_true(over[0], "CONTROL: both scenes ran to their end")
	var last := str(SoundManager._current_music) if SoundManager._music_playing else ""
	if _heard[-1] != last:
		_heard.append(last)

func _a(carries: bool) -> Dictionary:
	return {"background": "throne_room", "music_carries_on": carries, "steps": [{"type": "stop_music"}, {"type": "wait", "duration": 0.02}, {"type": "play_music", "track": SONG}, {"type": "wait", "duration": 0.05}]}


func _b() -> Dictionary:
	return {"background": "throne_room", "steps": [{"type": "play_music", "track": SONG}, {"type": "wait", "duration": 0.05}]}


func test_the_song_is_not_interrupted_and_the_map_gets_its_own_back() -> void:
	await _play(_director(), _a(true), _b())
	var from := _heard.find(SONG)
	assert_gt(from, -1, "CONTROL: the song played")
	var after := _heard.slice(from).filter(func(h): return h != SONG)
	assert_eq(after, [BED], "one song from the step to the end of the second scene, then the map's: %s" % [_heard])


func test_without_the_hand_over_the_map_cuts_in() -> void:
	await _play(_director(), _a(false), {})
	assert_eq(_heard[-1], BED, "CONTROL: an ordinary scene gives the bed back at its own end")


func test_with_nothing_chained_the_map_still_gets_its_song() -> void:
	await _play(_director(), _a(true), {})
	await get_tree().process_frame
	assert_eq(str(SoundManager._current_music), BED, "nobody took the song over, so nothing is owed any more")


func test_the_portal_scene_asks_for_it_at_the_step() -> void:
	var scene := _scene("world1_transition")
	assert_true(bool(scene.get("music_carries_on", false)))
	var steps: Array = scene["steps"]
	var cue := -1
	for i in steps.size():
		if steps[i]["type"] == "play_music" and steps[i]["track"] == SONG:
			cue = i
	assert_gt(cue, 0, "the crossing has its song")
	assert_true(str(steps[cue - 1]).contains("The Fighter stepped through first"), "it starts as he steps through: silence before it")
	var next: Array = _scene("world2_prologue")["steps"].filter(func(s): return s["type"] == "play_music")
	assert_eq(next.map(func(s): return s["track"]), [SONG], "and World 2 opens on the same one")
	assert_false(_scene("world2_prologue")["steps"].any(func(s): return s["type"] == "stop_music"))
