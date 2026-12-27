extends GutTest

## At 200% Text Size every talk box was sized for the longest line in the game, about 490 of the screen's 720 lines, so "No." hid the boss who said it (2026-12-26).

const SIZES := [0.8, 1.0, 1.25, 1.5, 2.0]

var _saved: float = 1.0
var _d: Node


func before_each() -> void:
	_saved = float(GameState.text_size_scale)
	_d = load("res://src/cutscene/CutsceneDialogue.gd").new()
	add_child_autofree(_d)


func after_each() -> void:
	GameState.text_size_scale = _saved


## The box this conversation gets, at the Text Size set.
func _box(lines: Array) -> Control:
	_d._dialogue_queue = lines
	_d._create_dialogue_visuals(_d.resolve_theme("enemy"))
	return _d._dialogue_box


## Every conversation and narration of the scenes, at any depth.
func _collect(node: Variant, out: Array) -> void:
	if node is Array:
		for v in node:
			_collect(v, out)
	elif node is Dictionary:
		if str(node.get("type", "")) in ["dialogue", "narration", "party_pop"]:
			var lines: Array = []
			for l in node.get("lines", []) + ([node["text"]] if node.has("text") else []):
				lines.append({"text": str(l["text"] if l is Dictionary else l)})
			if not lines.is_empty():
				out.append(lines)
		for k in node:
			if k != "lines":
				_collect(node[k], out)


func test_a_short_line_leaves_the_scene_in_sight() -> void:
	GameState.text_size_scale = 2.0
	var screen: float = _d.get_viewport().get_visible_rect().size.y
	var full: float = _box([]).size.y
	assert_gt(full, screen * 0.5, "CONTROL: with nothing known about the words it takes all the room there is")
	var box := _box([{"text": "No."}])
	assert_lt(box.size.y, screen * 0.3, "a word needs a word's room")
	assert_gt(box.position.y, screen * 0.7 - 20.0, "and the box still sits at the bottom")


func test_the_box_does_not_jump_within_one_conversation() -> void:
	GameState.text_size_scale = 2.0
	var long := "This pass has been held for three hundred years. By my count, you are the thirty-seventh party to attempt it. The other thirty-six turned back."
	_d.show_dialogue([{"speaker": "Rogue", "text": "No.", "theme": "rogue"}, {"speaker": "Warden", "text": long, "theme": "enemy"}])
	var first: float = _d._dialogue_box.size.y
	_d._current_index = 1
	_d._show_current_line()
	assert_eq(_d._dialogue_box.size.y, first, "one height for the whole talk")
	assert_eq(_d._pages.size(), 1, "and the long line is still whole")


func test_no_authored_line_is_drawn_taller_than_the_smaller_box() -> void:
	var talks: Array = []
	for f in DirAccess.get_files_at("res://data/cutscenes"):
		if f.ends_with(".json"):
			_collect(JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/" + f)), talks)
	assert_gt(talks.size(), 500, "CONTROL: the talks of every world")
	for scale in SIZES:
		GameState.text_size_scale = scale
		var full: float = _box([]).size.y
		var cut: Array = []
		var smaller := 0
		var drawn := 0
		for talk in talks:
			drawn += 1
			if drawn % 20 == 0:
				await get_tree().process_frame  # each box frees the last one at the end of a frame; without one they pile up to 8 GB
			if _box(talk).size.y >= full:
				continue
			smaller += 1
			for line in talk:
				_d._text_label.text = line["text"]
				if float(_d._text_label.get_content_height()) > _d._text_label.size.y:
					cut.append(line["text"].left(40))
		if scale > 1.0:
			assert_gt(smaller, talks.size() / 2, "CONTROL: at %.2f most talks get a smaller box" % scale)
		else:
			assert_eq([smaller, full], [0, 150.0], "at %.2f the box is the one it always was" % scale)
		assert_eq(cut, [], "at %.2f these are drawn taller than their box" % scale)


## An LLM answer arrives after the box was built for a short line; choices and branches open the box anew the same way.
func test_a_long_answer_after_a_short_line_gets_its_room() -> void:
	var answer := "You ask what the road is like. I have walked it forty years, and I will tell you what I tell everyone: the road is fine. It is what stands beside the road, and what the road was before it was a road, that you want to keep an eye on."
	for scale in SIZES:
		GameState.text_size_scale = scale
		_d.show_dialogue([{"speaker": "Theron", "text": "Hm.", "theme": "elder"}], true)
		var before: float = _d._dialogue_box.size.y
		_d._finish_typing()
		_d.set_thinking(true)
		_d.set_thinking(false)
		_d.show_dialogue([{"speaker": "Theron", "text": answer, "theme": "elder"}], true)
		if scale >= 1.5:  # at 1.25 the smallest box has room for it already
			assert_gt(_d._dialogue_box.size.y, before, "at %.2f it grew for the answer" % scale)
		assert_eq(_d._pages.size(), 1, "at %.2f the answer is on one page" % scale)
		_d._text_label.text = answer
		assert_lte(float(_d._text_label.get_content_height()), _d._text_label.size.y, "at %.2f all of it is drawn inside" % scale)


func test_the_normal_size_has_not_moved() -> void:
	GameState.text_size_scale = 1.0
	assert_eq(_box([{"text": "No."}]).size.y, 150.0)
