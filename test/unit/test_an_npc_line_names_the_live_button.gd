extends GutTest

## Dr. Temporal's World 2 portal line named the confirm button as it stood when Harmonia LOADED, so a
## pad plugged in or rebound mid-visit had him name the old device's button. Scripted NPC lines now
## carry {confirm}-style tokens that resolve as the line is SPOKEN.

const HARMONIA := "res://src/maps/villages/HarmoniaVillage.gd"


class SayStub extends Node:
	var said: Array = []
	func say_lines(lines: Array) -> void:
		said = lines


func _speak(lines: Array) -> Array:
	var npc := OverworldNPC.new()
	npc.npc_name = "Probe"
	npc.dialogue_lines = lines
	add_child_autofree(npc)
	var stub := SayStub.new()
	npc.add_child(stub)
	npc._npc_dialogue = stub
	await npc._start_dialogue()
	var out: Array = []
	for l in stub.said:
		out.append(str(l.get("text", "")))
	return out


func test_a_token_resolves_when_the_line_is_spoken() -> void:
	var said := await _speak(["Press {confirm} to go."])
	assert_eq(said.size(), 1, "CONTROL: the NPC spoke its one line")
	assert_eq(said[0], "Press %s to go." % TutorialHints.resolve_tokens("{confirm}"),
		"the spoken line still carries the raw token, or a value from before it was spoken")
	assert_false(said[0].contains("{"), "a control token reached the dialogue box unresolved")


func test_a_line_with_no_token_is_spoken_as_written() -> void:
	var said := await _speak(["Strip malls. Parking lots. The horror."])
	assert_eq(said, ["Strip malls. Parking lots. The horror."], "a plain line was changed on the way to the box")


## The authored line, read from the village and spoken through the real path.
func test_dr_temporals_portal_line_names_the_live_button() -> void:
	var src := FileAccess.get_file_as_string(HARMONIA)
	var re := RegEx.create_from_string("\"(Step on the pad[^\"]*)\"")
	var m := re.search(src)
	assert_not_null(m, "CONTROL: Dr. Temporal's portal line is authored in Harmonia")
	if m == null:
		return
	var authored := m.get_string(1)
	assert_true(authored.contains("{confirm}"),
		"the portal line freezes a button at village load instead of naming it as he speaks: '%s'" % authored)
	var said := await _speak([authored])
	assert_true(said[0].contains(TutorialHints.resolve_tokens("{confirm}")), "the portal line names no confirm control: '%s'" % said[0])
