extends GutTest

## 2026-12-24: a public demo offered a first-time player "Dynamic Dialogue (experimental)", an API key and a voice server, and on a PC with Ollama it would have let the LLM write Theron's lines with no scripted way back.

const SERVICE := "res://src/llm/LLMService.gd"


## A service standing in a demo (or not), readied as the autoload is.
func _service(possible: bool) -> Node:
	var svc = load(SERVICE).new()
	assert_true("llm_possible" in svc, "FLOOR: LLMService.llm_possible is what the demo turns off")
	svc.set("llm_possible", possible)
	add_child_autofree(svc)
	return svc


func test_a_demo_offers_no_llm_on_any_platform() -> void:
	assert_true(LLMContext.llm_possible_for(false, false), "CONTROL: a full desktop game does")
	for android in [false, true]:
		assert_false(LLMContext.llm_possible_for(android, true), "a demo never does (android=%s)" % android)


## The runtime answers, through the engine: this test run is a normal build.
func test_a_normal_build_is_not_a_demo() -> void:
	assert_false(Version.is_demo(), "the suite runs without the demo feature")
	assert_eq(LLMContext.llm_possible(), LLMContext.llm_possible_for(OS.has_feature("android"), false), "so nothing changes for the full game")


## Both platform answers must ask is_demo(), or a demo hides half the rows.
func test_both_answers_ask_whether_this_is_a_demo() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/llm/LLMContext.gd")
	for fn in ["static func can_reach_a_server() -> bool:", "static func llm_possible() -> bool:"]:
		var at := src.find(fn)
		assert_gt(at, -1, "FLOOR: %s is found" % fn)
		var body := src.substr(at, src.find("\n\n", at) - at)
		assert_true(body.contains("Version.is_demo()"), "%s does not ask is_demo()" % fn)


func test_the_service_starts_switched_off_where_nothing_may_answer() -> void:
	var svc := _service(false)
	assert_false(svc.llm_enabled, "a demo's default is ON, as the full game's is, so the service must switch itself off")
	assert_false(svc.is_available(), "and answer every call from the script")
	assert_null(svc._local_model, "and start no model of the player's")


## The demo and the full game share settings.json: switching the service off must not write over the player's choice.
func test_the_players_saved_choice_survives_the_demo() -> void:
	var before: bool = GameState.llm_enabled
	GameState.llm_enabled = true
	var svc := _service(false)
	svc.llm_enabled = GameState.llm_enabled
	assert_false(svc.llm_enabled, "CONTROL: the service refuses it")
	assert_true(GameState.llm_enabled, "the saved choice, which is what settings.json stores, is untouched")
	GameState.llm_enabled = before
	var src: String = FileAccess.get_file_as_string("res://src/llm/LLMContext.gd")
	var at := src.find("static func dynamic_dialogue_default() -> bool:")
	assert_gt(at, -1, "FLOOR: the default is found")
	assert_false(src.substr(at, src.find("\n\n", at) - at).contains("is_demo"), "a demo saving its own OFF default would switch the feature off in the full game")
