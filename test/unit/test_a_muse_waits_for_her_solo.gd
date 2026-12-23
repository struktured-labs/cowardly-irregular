extends GutTest

## struktured, 2026-12-23: "if its a guitar solo muse then a guitar should be riffing hard in the song". A booked Muse lands on her instrument's solo and leaves with it.

const ROW := {"frame_width": 128, "frame_height": 128, "fps": 6, "animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 5}}}
## battle_slime's own shape, at round numbers: two flutes, a guitar with a pick-up hard on the second, and one alone much later.
const SOLOS := [
	{"start": 27.0, "end": 30.0, "beats": 6, "instrument": "flute"},
	{"start": 32.0, "end": 34.0, "beats": 4, "instrument": "flute"},
	{"start": 34.5, "end": 39.0, "beats": 9, "instrument": "brass", "pickup": 34.1},
	{"start": 45.0, "end": 48.0, "beats": 6, "instrument": "kazoo"},
	{"start": 47.0, "end": 49.0, "beats": 4, "instrument": "piano"}]

var _pos: float = 0.0
var _pitch: float = 1.0
var _stem: String = "probe"
var _heard: Array = []


func before_each() -> void:
	MusicRhythm.reset_for_tests()
	MusicRhythm._tracks = {"probe": {"bpm": 120.0, "offset_ms": 0.0, "solos": SOLOS}, "plain": {"bpm": 120.0, "offset_ms": 0.0}}
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": _stem, "position_s": _pos, "pitch_scale": _pitch, "length_s": 51.0})
	_pos = 0.0
	_pitch = 1.0
	_stem = "probe"
	_heard = []
	var img := Image.create(128 * 6, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	MuseCameo._frames = {}
	for id in MuseSystem.roster():
		MuseCameo._frames[id] = MuseCameo.cut(ImageTexture.create_from_image(img), ROW)


func after_each() -> void:
	MusicRhythm.reset_for_tests()
	MuseCameo._frames = {}


func _cue() -> MuseCue:
	var c := MuseCue.new()
	add_child_autofree(c)
	c.set_process(false)
	c.solo_chosen.connect(func(track, i): _heard.append(["chosen", _pos, track, i]))
	c.solo_dropped.connect(func(): _heard.append(["dropped", _pos]))
	c.due.connect(func(act): _heard.append(["due", _pos, act["instrument"]]))
	c.lands.connect(func(act): _heard.append(["lands", _pos, act["instrument"]]))
	return c


## Plays the bed from `from` to `to`, the cue looking every 20 ms.
func _play(c: MuseCue, from: float, to: float) -> void:
	_pos = from
	while _pos < to:
		c.look(MusicRhythm.heard_now())
		_pos += 0.02 * _pitch


func _of(kind: String) -> Array:
	return _heard.filter(func(h): return h[0] == kind)


func test_the_roster_holds_the_instruments_these_arms_use() -> void:
	for family in ["flute", "brass", "piano"]:
		assert_false(MusicMechanics.muse_for_instrument(family).is_empty(), "CONTROL: %s has its Muse" % family)
	assert_true(MusicMechanics.muse_for_instrument("kazoo").is_empty(), "CONTROL: nobody holds a kazoo")


func test_nobody_comes_unbooked_or_on_a_song_without_solos() -> void:
	var c := _cue()
	_play(c, 0.0, 50.0)
	assert_eq(_heard, [], "no booking, nobody")
	_stem = "plain"
	c.book()
	_play(c, 0.0, 50.0)
	assert_eq(_heard, [], "a song that names no solo brings nobody")


func test_she_lands_on_the_first_beat_and_a_run_is_one_appearance() -> void:
	for pitch in [1.0, 1.15]:
		_heard = []
		_pitch = pitch
		var c := _cue()
		c.book()
		_play(c, 5.0, 50.9)
		var lands := _of("lands")
		assert_eq(lands.map(func(h): return h[2]), ["flute", "brass"], "x%s: flute once, then the brass, and nobody later" % pitch)
		if lands.size() == 2:
			assert_almost_eq(lands[0][1], 27.0, 0.03, "on the solo's first beat")
			assert_almost_eq(lands[1][1], 34.5, 0.03, "on hers, not on the pick-up")
			assert_almost_eq((27.0 - _of("due")[0][1]) / pitch, MuseCameo.ARRIVE, 0.03, "called just as long before as she takes to arrive")
		assert_eq(_of("dropped"), [], "nothing was dropped")
		c.look(MusicRhythm.heard_now())
		assert_false(c.on_a_solo(), "and it is over")


func test_the_sound_hears_of_every_solo_in_time() -> void:
	var c := _cue()
	c.book()
	_play(c, 5.0, 40.0)
	var chosen := _of("chosen")
	assert_eq(chosen.map(func(h): return [h[2], h[3]]), [["probe", 0], ["probe", 1], ["probe", 2]])
	for i in chosen.size():
		var first: float = SOLOS[i].get("pickup", SOLOS[i]["start"])
		assert_gte(first - chosen[i][1], 0.5, "solo %d is named at least half a second before its first note" % i)


func test_a_late_booking_takes_the_next_solo() -> void:
	var c := _cue()
	c.book()
	_play(c, 26.7, 33.0)
	assert_eq(_of("lands").map(func(h): return snappedf(h[1], 0.1)), [32.0], "too late for the first, on time for the second")
	_heard = []
	c = _cue()
	c.book()
	_play(c, 28.0, 31.0)
	assert_eq(_heard, [], "nobody walks on in the middle of a solo")


func test_a_change_of_music_or_the_end_drops_it_once() -> void:
	var c := _cue()
	c.book()
	_play(c, 25.0, 26.8)
	assert_eq(_of("chosen").size(), 1, "CONTROL: a solo was chosen")
	_stem = "plain"
	c.look(MusicRhythm.heard_now())
	assert_eq(_of("dropped").size(), 1, "the boss's own bed took over")
	c.cancel()
	assert_eq(_of("dropped").size(), 1, "and it is said once")
	_stem = "probe"
	c = _cue()
	c.book()
	c.cancel()
	_play(c, 25.0, 40.0)
	assert_eq(_of("lands"), [], "the fight ended first: she does not come")
	assert_eq(_of("dropped").size(), 1, "and with nothing chosen nothing is dropped")


func _cameo(act: Dictionary) -> MuseCameo:
	var m := MuseCameo.new()
	add_child_autofree(m)
	m.set_process(false)
	m.act = act
	m.setup("glissy", MuseCameo._frames["glissy"], false, false, 213.0, 1072.0, 628.0, [])
	return m


## Runs her beside the bed; returns her beat's name at each asked second of the song.
func _watch(m: MuseCameo, asked: Array) -> Dictionary:
	var out := {}
	for at in asked:
		while _pos < at:
			_pos += 0.02 * _pitch
			m.advance(0.02)
		out[at] = "%s/%s" % [m.beat(m.t)[0], m.figure.animation]
	return out


func test_she_plays_with_the_solo_and_rests_between_two() -> void:
	for pitch in [1.0, 1.15]:
		_pitch = pitch
		_pos = 27.0 - MuseCameo.ARRIVE * pitch
		var m := _cameo(MusicRhythm.acts_ahead("probe", 20.0)[0])
		var landed := []
		m.landed.connect(func(beats, sec): landed.append([_pos, beats, sec]))
		var seen := _watch(m, [26.8, 28.5, 31.0, 33.0, 34.2])
		assert_eq(seen, {26.8: "arrive/idle", 28.5: "play/play", 31.0: "play/idle", 33.0: "play/play", 34.2: "leave/idle"}, "x%s" % pitch)
		assert_eq(landed.size(), 1, "she lands once")
		if landed.size() == 1:
			assert_almost_eq(landed[0][0], 27.0, 0.05, "on the solo's first beat")
			assert_eq(landed[0][1], 6, "for as many beats as the row says")


func test_a_pickup_is_played_before_she_lands() -> void:
	_pos = 34.1 - MuseCameo.ARRIVE
	var m := _cameo(MusicRhythm.acts_ahead("probe", 33.0)[0])
	var landed := []
	m.landed.connect(func(_b, _s): landed.append(_pos))
	assert_eq(_watch(m, [34.3])[34.3], "play/play", "already playing in the pick-up")
	assert_eq(landed, [], "and not landed yet")
	_watch(m, [34.7])
	assert_eq(landed.size(), 1)
	assert_almost_eq(_off_beat(m._pulse() - (_pos - 34.5) * 2.0), 0.0, 0.1, "her strikes count from the landing beat")


func _off_beat(b: float) -> float:
	return absf(b - roundf(b))


func test_a_song_that_leaves_takes_her_along() -> void:
	_pos = 27.0 - MuseCameo.ARRIVE
	var m := _cameo(MusicRhythm.acts_ahead("probe", 20.0)[0])
	_watch(m, [28.1])
	_stem = "plain"
	for i in 100:
		if m.is_queued_for_deletion():
			break
		m.advance(0.02)
	assert_true(m.is_queued_for_deletion(), "within two seconds she has finished the beat and gone")


## The whole chain in a battle scene: booked, on stage in time, caption on the beat, one hand-over, never two of anyone.
func test_a_booking_in_battle_brings_her_on_with_her_caption_on_the_beat() -> void:
	var scene = load("res://src/battle/BattleScene.gd").new()
	add_child_autofree(scene)
	await get_tree().process_frame
	scene.size = Vector2(1280, 720)
	var state = BattleManager.current_state
	var how: String = BattleManager._booked_how
	BattleManager.current_state = BattleManager.BattleState.EXECUTION_PHASE
	BattleManager._booked_how = ""
	scene._muse_cue.set_process(false)
	var on := func() -> Array: return scene.get_children().filter(func(c): return c is MuseCameo and not c.is_queued_for_deletion()).map(func(c): return c.muse_id)
	var captions := func() -> int: return scene.get_children().filter(func(c): return str(c.name).contains("MusicCameoBanner")).size()
	BattleManager._book_muse("cameo")
	assert_eq(on.call(), [], "booked, and not a sign of her yet")
	_play(scene._muse_cue, 25.0, 26.9)
	assert_eq(on.call(), ["glissy"], "on her way in before the solo")
	assert_eq(captions.call(), 0, "unannounced until she plays")
	_play(scene._muse_cue, 26.9, 27.1)
	assert_eq(captions.call(), 1, "her caption comes with her first beat")
	_play(scene._muse_cue, 27.1, 34.6)
	assert_eq(on.call(), ["glissy", "brava"], "the brass solo brings Brava on")
	assert_eq(captions.call(), 2, "and hers with hers; Glissy's second phrase is not a second entrance")
	BattleManager.current_state = state
	BattleManager._booked_how = how


## struktured, 2026-12-23: "people wont see the muses unless they play at a slower speed and thats fine". The two arms differ only in turbo.
func test_nobody_comes_when_nobody_is_listening() -> void:
	var came := {}
	for how in ["by hand", "turbo from the start", "turbo as she comes on"]:
		var scene = load("res://src/battle/BattleScene.gd").new()
		add_child_autofree(scene)
		await get_tree().process_frame
		scene.size = Vector2(1280, 720)
		scene._muse_cue.set_process(false)
		var state = BattleManager.current_state
		BattleManager.current_state = BattleManager.BattleState.EXECUTION_PHASE
		BattleManager._booked_how = ""
		scene.turbo_mode = how == "turbo from the start"
		watch_signals(BattleManager)
		BattleManager._book_muse("cameo")
		_play(scene._muse_cue, 25.0, 26.3)
		scene.turbo_mode = how != "by hand"
		_play(scene._muse_cue, 26.3, 27.2)
		came[how] = get_signal_emit_count(BattleManager, "muse_answered")
		clear_signal_watcher()
		BattleManager.current_state = state
		BattleManager._booked_how = ""
	assert_eq(came, {"by hand": 1, "turbo from the start": 0, "turbo as she comes on": 0})
