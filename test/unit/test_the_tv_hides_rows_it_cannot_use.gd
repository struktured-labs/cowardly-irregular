extends GutTest

## The Android TV app has no internet permission, but Settings still offered it a server URL, an API key and a voice server.

const MENU := "res://src/ui/SettingsMenu.gd"
const COMPOSER := "res://src/llm/RuleComposer.gd"
const LLM_SWITCHES := ["llm_enabled", "boss_llm_strategy_enabled", "party_llm_dialogue_enabled", "llm_rebalance_enabled"]
const SERVER_ROWS := ["llm_custom_backend_enabled", "llm_connection", "byok_config", "live_voice_config"]


func test_only_desktop_can_reach_a_server() -> void:
	assert_true(LLMContext.can_reach_a_server_for(false, false), "desktop can reach a server")
	assert_false(LLMContext.can_reach_a_server_for(true, false), "a browser cannot")
	assert_false(LLMContext.can_reach_a_server_for(false, true), "the Android TV app has no internet permission")
	assert_eq(LLMContext.can_reach_a_server(), LLMContext.can_reach_a_server_for(OS.has_feature("web"), OS.has_feature("android")),
		"the runtime answer must be the platform's row of that table")


## The rows go only while the app has no permission; granting it must bring them back, not leave them hidden.
func test_the_android_preset_still_has_no_internet_permission() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK, "CONTROL: export_presets.cfg must load")
	var seen := 0
	for section in cfg.get_sections():
		if str(cfg.get_value(section, "platform", "")) != "Android":
			continue
		seen += 1
		assert_false(bool(cfg.get_value(section + ".options", "permissions/internet", false)),
			"%s now has internet: let can_reach_a_server_for return true on Android and re-decide its Dynamic Dialogue default" % section)
	gut.p("Android presets read: %d" % seen)
	assert_gt(seen, 0, "CONTROL: an Android preset must be found")


func test_only_android_hides_the_llm_switches() -> void:
	assert_true(LLMContext.llm_possible_for(false), "desktop and web keep the LLM switches")
	assert_false(LLMContext.llm_possible_for(true), "nothing can ever answer them on the TV")


func _row_ids(servers: bool, switches: bool) -> Array:
	var menu = load(MENU).new()
	for field in ["can_reach_servers", "show_llm_rows"]:
		assert_true(field in menu, "SettingsMenu.%s is gone, so this cannot stand on another platform's side" % field)
	menu.set("can_reach_servers", servers)
	menu.set("show_llm_rows", switches)
	add_child_autofree(menu)
	return menu._settings_items.map(func(i): return str(i.get("id", "")))


func test_settings_drops_only_what_the_platform_cannot_use() -> void:
	var desktop: Array = _row_ids(true, true)
	for id in SERVER_ROWS + LLM_SWITCHES:
		assert_true(desktop.has(id), "CONTROL: desktop must offer '%s'" % id)
	assert_eq(_row_ids(false, true), desktop.filter(func(id): return not SERVER_ROWS.has(id)),
		"web loses the server rows and nothing else, in order")
	assert_eq(_row_ids(false, false), desktop.filter(func(id): return not (SERVER_ROWS + LLM_SWITCHES).has(id)),
		"the TV loses the server rows and the LLM switches and nothing else, in order")


func test_the_composer_does_not_send_the_tv_to_a_hidden_row() -> void:
	var rc = load(COMPOSER).new()
	assert_true("can_reach_servers" in rc, "RuleComposer.can_reach_servers is gone, so this cannot stand on the TV's side")
	rc.set("can_reach_servers", false)
	add_child_autofree(rc)
	assert_false(rc.has_llm(), "Compose must fall back where no server can be reached")
	var why: String = rc.llm_unavailable_reason()
	assert_true(why.contains("rule grid"), "it must still say what does work: %s" % why)
	for dead in ["BYOK", "AI Server", "Ollama", "Settings"]:
		assert_false(why.contains(dead), "'%s' is not something the TV can use: %s" % [dead, why])


## The TV ran .924, which saved Dynamic Dialogue ON; with its row hidden, nothing on the TV could turn it off again.
func test_a_saved_on_does_not_switch_the_llm_on_where_nothing_answers() -> void:
	for possible in [true, false]:
		var svc = load("res://src/llm/LLMService.gd").new()
		assert_true("llm_possible" in svc, "LLMService.llm_possible is gone, so this cannot stand on the TV's side")
		svc.set("llm_possible", possible)
		svc.llm_enabled = false
		svc.llm_enabled = true
		assert_eq(svc.llm_enabled, possible, "a saved ON must take effect only where something can answer (possible=%s)" % possible)
		svc.free()


## The guard sits on the service, so each load site must keep handing its saved value to it.
func test_every_load_of_the_saved_switch_goes_through_the_service() -> void:
	for path in ["res://src/meta/GameState.gd", "res://src/save/SaveSystem.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		var loads: int = src.count("llm_enabled = bool(")
		assert_gt(loads, 0, "CONTROL: %s must load the saved switch" % path)
		assert_eq(src.count("svc.llm_enabled = "), loads, "%s loads the switch without handing it to LLMService" % path)
