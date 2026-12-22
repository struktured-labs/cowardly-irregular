extends GutTest

## A village bar's "<button> Enter" was built once, and a wandering NPC's "<button> <name>" was set
## only when you walked up — so a pad plugged in, unplugged or rebound while you stood there left
## either naming the old device's button. Headless has no pads: each arm EMITS InputProfileManager's
## signals and a planted sentinel shows the re-derive.

const STALE := "ZZZ_STALE"


func _expected(verb: String) -> String:
	var hint: String = InputProfileManager.hint_for_action("ui_accept")
	return "%s %s" % [hint, verb] if hint != "" else verb


func _follows(label: Label, verb: String, what: String) -> void:
	assert_eq(label.text, _expected(verb), "CONTROL: the %s's prompt is the button plus its words" % what)
	label.text = STALE
	await get_tree().process_frame
	assert_eq(label.text, STALE, "CONTROL: nothing rewrites the prompt on its own, so a change below is the pad's")
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, _expected(verb), "a pad arrived and the %s still names the old device's button" % what)
	label.text = STALE
	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, _expected(verb), "a rebind left the %s naming the old binding" % what)


func test_a_village_bar_follows_the_pad() -> void:
	var bar := VillageBar.new()
	add_child_autofree(bar)
	await get_tree().process_frame
	assert_not_null(bar.enter_label, "CONTROL: the bar builds its Enter prompt")
	await _follows(bar.enter_label, "Enter", "bar")


func test_a_wanderer_follows_the_pad_while_you_stand_there() -> void:
	var npc := WanderingNPC.new()
	npc.npc_name = "Odo"
	add_child_autofree(npc)
	await get_tree().process_frame
	var player := Node2D.new()
	player.add_to_group("player")
	add_child_autofree(player)
	npc._on_body_entered(player)
	assert_true(npc._label.visible, "CONTROL: walking up shows the prompt")
	await _follows(npc._label, "Odo", "wanderer")


## The helper keeps the LATEST words: a label re-prompted with new words must re-derive those.
func test_a_re_prompted_label_keeps_its_new_words() -> void:
	var label := Label.new()
	add_child_autofree(label)
	PadCaptionRefresh.accept_prompt(label, "Old")
	PadCaptionRefresh.accept_prompt(label, "New")
	label.text = STALE
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, _expected("New"), "a pad change brought back the label's FIRST words")
