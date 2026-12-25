extends GutTest

## 2026-12-24: the web game now plays on phones. Settings there still offered Dynamic Dialogue and three more LLM switches; a web build can only ask a server on the player's own machine, and a phone runs none.

const CONTEXT := "res://src/llm/LLMContext.gd"


func _body(fn: String) -> String:
	var src: String = FileAccess.get_file_as_string(CONTEXT)
	var at := src.find("static func %s() -> bool:" % fn)
	assert_gt(at, -1, "FLOOR: LLMContext.%s is found" % fn)
	return src.substr(at, src.find("\n\n", at) - at)


## No test run is a phone's browser, so the platform's own answer is read at its source: both names the engine gives a phone, and the one place that decides.
func test_both_phone_systems_are_asked_for() -> void:
	var body := _body("is_phone_browser")
	for feature in ["web_android", "web_ios"]:
		assert_true(body.contains("OS.has_feature(\"%s\")" % feature), "%s is a phone's browser" % feature)
	assert_true(_body("llm_possible").contains("is_phone_browser()"), "and the switches and the service both follow it")


func test_this_machine_is_no_phone() -> void:
	assert_false(LLMContext.is_phone_browser(), "CONTROL: a desktop run")
	assert_true(LLMContext.llm_possible(), "so desktop keeps its switches")


## What a phone then sees: the same as the TV, with its four switches and server rows gone and nothing else.
func test_the_switches_go_and_the_rest_stays() -> void:
	var rows := {}
	for shown in [true, false]:
		var menu = load("res://src/ui/SettingsMenu.gd").new()
		menu.set("can_reach_servers", false)
		menu.set("show_llm_rows", shown)
		add_child_autofree(menu)
		rows[shown] = menu._settings_items.map(func(i): return str(i.get("id", "")))
	var gone: Array = rows[true].filter(func(id): return not rows[false].has(id))
	gone.sort()
	assert_eq(gone, ["boss_llm_strategy_enabled", "llm_enabled", "llm_rebalance_enabled", "party_llm_dialogue_enabled"], "exactly the four LLM switches")
	assert_true(rows[false].has("voiced_dialogue"), "CONTROL: recorded voices are not an AI feature and stay")
