extends GutTest

## Every exploration prop that floats an "<button> <verb>" prompt built it once in _ready, so a pad
## plugged in, unplugged or rebound left it naming the old device's button. The corpus is DERIVED
## (every src/exploration script that builds `_indicator = Label.new()`), so a new prop is judged
## the day it lands. Headless has no pads: each arm EMITS InputProfileManager's signals and a
## planted sentinel shows the re-derive.

const DIR := "res://src/exploration/"
const STALE := "ZZZ_STALE"


func _prop_scripts() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DIR + f).contains("_indicator = Label.new()"):
			out.append(f)
	out.sort()
	return out


func test_the_corpus_is_found() -> void:
	var props := _prop_scripts()
	assert_gt(props.size(), 10, "PRECONDITION: the derivation must find the prompt props, got %s" % [props])
	assert_true(props.has("BulletinBoard.gd"), "CONTROL: a prop this fix converted must be in the corpus")
	assert_true(props.has("SavePoint.gd"), "CONTROL: and the save crystal, already fixed")


func test_every_prop_prompt_follows_the_pad() -> void:
	var stuck: Array[String] = []
	var judged := 0
	for f in _prop_scripts():
		var prop: Node = load(DIR + f).new()
		add_child_autofree(prop)
		await get_tree().process_frame
		var label = prop.get("_indicator")
		if not (label is Label):
			stuck.append("%s built no _indicator" % f)
			continue
		var built: String = label.text
		label.text = STALE
		InputProfileManager.input_device_changed.emit(true)
		await get_tree().process_frame
		await get_tree().process_frame
		if label.text != built:
			stuck.append("%s on a pad change (shows %s)" % [f, label.text])
		label.text = STALE
		InputProfileManager.bindings_changed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		if label.text != built:
			stuck.append("%s on a rebind (shows %s)" % [f, label.text])
		judged += 1
	assert_gt(judged, 10, "PRECONDITION: the arm must judge the props, not skip them")
	assert_eq(stuck, [] as Array[String], "a prop's prompt kept the old device's button: %s" % [", ".join(stuck)])


## CONTROL: with no pad change, nothing rewrites a prompt, so a change above is the pad's.
func test_a_planted_prompt_stays_without_a_pad_change() -> void:
	var prop: Node = load(DIR + "BulletinBoard.gd").new()
	add_child_autofree(prop)
	await get_tree().process_frame
	var label: Label = prop.get("_indicator")
	label.text = STALE
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, STALE, "CONTROL: something rewrites the prompt with no pad change")


## The helper must not touch a label that is gone.
func test_a_freed_prompt_is_left_alone() -> void:
	var label := Label.new()
	add_child(label)
	PadCaptionRefresh.accept_prompt(label, "Examine")
	assert_true(label.text.ends_with("Examine"), "CONTROL: the helper writes the verb")
	label.free()
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(true, "a pad change after the prompt was freed raised nothing")
