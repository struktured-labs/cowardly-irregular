extends GutTest

## The Skeleton Knight's oath lines (cowir-battle's #1222) came in without a voice, in a duel where everything else he says is recorded.


func test_every_oath_line_has_his_recording() -> void:
	var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))["fighter_skeleton_knight"]
	var lines: Dictionary = entry["oath_lines"]
	assert_eq(lines.size(), 3, "CONTROL: hold, warning, struck")
	for kind in lines:
		var said: String = DialoguePrompts.spoken_line(str(lines[kind]))
		var clip: String = SoundManager.voiced_line_clip("Skeleton Knight", said)
		assert_ne(clip, "", "%s is silent: %s" % [kind, said])
		if clip != "":
			assert_true(ResourceLoader.exists("res://" + str(SoundManager._sfx_manifest[clip]["file"])), "%s names a file that is not there" % kind)
