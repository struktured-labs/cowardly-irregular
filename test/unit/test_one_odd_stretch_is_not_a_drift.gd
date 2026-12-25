extends GutTest

## battle_goblin was stored as drifting from 79 to 106 bpm and keeps 158.45 throughout, so 4 of 5 presses on its beat earned nothing.
## A comb can lock one 20 s stretch onto 9/8 or 5/4 of the beat; tools/measure_battle_rhythm.py now tries one beat on the whole song first.


func test_the_goblins_are_judged_on_the_beat_they_play() -> void:
	var row: Dictionary = MusicRhythm.tracks()["battle_goblin"]
	assert_true(bool(row.get("steady", false)), "the song never changes speed")
	assert_almost_eq(float(row["bpm"]), 158.45, 0.1)
	## Near the end of the song: an error of 0.5 bpm would be 170 ms out by here.
	var beat := 60.0 / 158.45
	var late := 0.724 + 140.0 * beat
	assert_eq(str(MusicRhythm.judge("battle_goblin", late)["kind"]), "beat", "%.3f s is its 141st beat" % late)
	assert_eq(str(MusicRhythm.judge("battle_goblin", late + beat / 2.0)["kind"]), "", "CONTROL: halfway to the next is no beat")

