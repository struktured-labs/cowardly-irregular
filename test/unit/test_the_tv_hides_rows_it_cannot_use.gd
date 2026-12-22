extends GutTest

## The Android TV app has no internet permission, but Settings still offered it a server URL, an API key and a voice server.

const MENU := "res://src/ui/SettingsMenu.gd"
const COMPOSER := "res://src/llm/RuleComposer.gd"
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


func _row_ids(reachable: bool) -> Array:
	var menu = load(MENU).new()
	assert_true("can_reach_servers" in menu, "SettingsMenu.can_reach_servers is gone, so this cannot stand on the TV's side")
	menu.set("can_reach_servers", reachable)
	add_child_autofree(menu)
	return menu._settings_items.map(func(i): return str(i.get("id", "")))


func test_settings_drops_only_the_server_rows() -> void:
	var desktop: Array = _row_ids(true)
	var tv: Array = _row_ids(false)
	for id in SERVER_ROWS:
		assert_true(desktop.has(id), "CONTROL: desktop must offer '%s'" % id)
		assert_false(tv.has(id), "'%s' leads nowhere without a network, but the TV still shows it" % id)
	assert_eq(tv, desktop.filter(func(id): return not SERVER_ROWS.has(id)), "every other row must stay, in order")


func test_the_composer_does_not_send_the_tv_to_a_hidden_row() -> void:
	var rc = load(COMPOSER).new()
	assert_true("can_reach_servers" in rc, "RuleComposer.can_reach_servers is gone, so this cannot stand on the TV's side")
	rc.set("can_reach_servers", false)
	add_child_autofree(rc)
	assert_false(rc.has_llm(), "Compose must fall back where no server can be reached")
	var why: String = rc.llm_unavailable_reason()
	assert_true(why.contains("rule grid"), "it must still say what does work: %s" % why)
	for dead in ["BYOK", "Ollama", "Settings"]:
		assert_false(why.contains(dead), "'%s' is not something the TV can use: %s" % [dead, why])
