extends GutTest

## "Downbeat!" (+15% crit) needs a song whose bar is known. Until 2026-12-25 the measured confidence was a lead in percent,
## 3 of 100 songs passed the bar and none was a World 1 fight, so the demo could never pay it.
## Bar times below come from the measured table; the separated stems (chord, bass note, kick) pick the same beat.

## song: [a bar line well into the song (s), one beat of it (s)]
const BARS := {
	"battle_slime": [8.770, 0.531],
	"battle_wolf": [16.078, 0.400],
	"boss_arbiter_medieval": [15.137, 0.368],
	"boss_warden_medieval": [16.634, 0.411],
}
const UNSURE: Array[String] = ["battle_goblin", "boss_dragon_lightning", "boss_medieval", "boss_tempo_steampunk", "boss_mordaine"]


func test_the_bar_line_pays_the_downbeat() -> void:
	for stem: String in BARS:
		assert_eq(_kind(stem, BARS[stem][0]), "downbeat", "%s: the bar starts here" % stem)


func test_the_other_beats_of_the_bar_pay_a_plain_beat() -> void:
	for stem: String in BARS:
		for k in [1, 2, 3]:
			assert_eq(_kind(stem, BARS[stem][0] + k * BARS[stem][1]), "beat", "%s: beat %d of the bar" % [stem, k + 1])


## Outside its clear stretches (test_the_downbeat_pays_where_it_is_clear) a song with no sure bar never claims one.
func test_a_song_with_no_clear_bar_never_claims_one() -> void:
	var judged := 0
	for stem in UNSURE:
		var row: Dictionary = MusicRhythm.tracks()[stem]
		var kinds := {}
		var t := 0.5
		while t < float(row["length_s"]) - 1.0:
			if MusicRhythm._stretch_phase(row, t + 0.2) < 0.0 and MusicRhythm._stretch_phase(row, t - 0.2) < 0.0:
				kinds[_kind(stem, t)] = true
			t += 0.01
		if kinds.is_empty():
			continue  ## clear stretches cover the whole song (boss_medieval), so no part of it is unsure
		judged += 1
		assert_true(kinds.has("beat"), "CONTROL: %s still pays its beats" % stem)
		assert_false(kinds.has("downbeat"), "%s: nobody can say where its bar starts" % stem)
	assert_gte(judged, 3, "CONTROL: most unsure songs still have an unsure stretch to judge")


func test_most_world_1_fights_can_pay_a_downbeat() -> void:
	var fights := ["slime", "bat", "snake", "ghost", "wolf", "skeleton", "golem", "elemental", "mushroom", "crawler", "goblin", "imp", "rat"]
	var paid := 0
	for id: String in fights:
		var row: Variant = MusicRhythm.tracks().get("battle_" + id)
		assert_true(row is Dictionary, "CONTROL: battle_%s has a row" % id)
		if row is Dictionary and _kind("battle_" + id, float(row["offset_ms"]) / 1000.0) == "downbeat":
			paid += 1
	assert_gt(paid, fights.size() / 2, "the first beat of the bar pays in most World 1 fights")


func _kind(stem: String, at: float) -> String:
	return str(MusicRhythm.judge(stem, at)["kind"])
