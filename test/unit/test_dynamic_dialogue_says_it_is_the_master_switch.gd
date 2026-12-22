extends GutTest

## Dynamic Dialogue's row said "Let an LLM steer NPC conversation lines", but it is the master switch:
## LLMService.is_available() is false while it is off, so boss lines, party lines, Boss Strategy,
## Auto-Rebalance and the Rule Composer all go scripted with it. A player turning it off to skip NPC
## talk lost every one of them without being told. The description now says so, and "below" is
## checked against the rows that say they need it.

const SETTINGS := "res://src/ui/SettingsMenu.gd"
const NEEDS := "needs Dynamic Dialogue ON"


func _consts() -> Dictionary:
	return load(SETTINGS).get_script_constant_map()


## Each toggle row in build order: its title and its description, literal or const.
func _rows() -> Array:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var consts: Dictionary = _consts()
	var re := RegEx.new()
	re.compile("_create_toggle_setting\\(\\s*(\"[^\"]*\"|[^,]+),\\s*(\"[^\"]*\"|[A-Z_]+)")
	var out: Array = []
	for m in re.search_all(src):
		var desc_tok: String = m.get_string(2)
		var desc: String = desc_tok.substr(1, desc_tok.length() - 2) if desc_tok.begins_with("\"") else str(consts.get(desc_tok, ""))
		out.append({"title": m.get_string(1).strip_edges(), "desc": desc})
	return out


func test_the_description_says_it_gates_every_llm_feature() -> void:
	var desc: String = str(_consts().get("DYNAMIC_DIALOGUE_DESCRIPTION", ""))
	assert_ne(desc, "", "SettingsMenu.DYNAMIC_DIALOGUE_DESCRIPTION is gone, so the row's text is no longer the one judged")
	assert_string_contains(desc.to_lower(), "every llm feature", "the row must say it is the master switch: '%s'" % desc)
	assert_string_contains(desc, "below", "the row must point at the options that need it: '%s'" % desc)


func test_every_row_that_needs_it_is_below_it() -> void:
	var rows: Array = _rows()
	var dd_at: int = -1
	for i in rows.size():
		if str(rows[i]["title"]).contains("Dynamic Dialogue (experimental)"):
			dd_at = i
	assert_gt(dd_at, -1, "CONTROL: the Dynamic Dialogue row must be found among %d rows" % rows.size())
	var needing: Array = []
	for i in rows.size():
		if str(rows[i]["desc"]).contains(NEEDS):
			needing.append(rows[i]["title"])
			assert_gt(i, dd_at, "%s says it needs Dynamic Dialogue but is built ABOVE it, so 'below' is false" % rows[i]["title"])
	gut.p("rows that need it: %s" % str(needing))
	assert_gte(needing.size(), 3, "CONTROL: Boss Strategy, Party Dialogue and Auto-Rebalance all say they need it; found %s" % str(needing))


func test_the_row_shows_that_description() -> void:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var i: int = src.find("\"Dynamic Dialogue (experimental)\"")
	assert_gt(i, -1, "CONTROL: the Dynamic Dialogue row's title must be found")
	assert_true(src.substr(i, 200).contains("DYNAMIC_DIALOGUE_DESCRIPTION"),
		"the row must show the const this file judges, not a second copy of the text")


## cowir-main 37314: an Android TV has no backend, so Dynamic Dialogue starts OFF there as on web.
func test_dynamic_dialogue_starts_off_where_no_backend_can_answer() -> void:
	assert_true(LLMContext.dynamic_dialogue_default_for(false, false), "desktop keeps Dynamic Dialogue on by default")
	assert_false(LLMContext.dynamic_dialogue_default_for(true, false), "web starts with Dynamic Dialogue off")
	assert_false(LLMContext.dynamic_dialogue_default_for(false, true), "Android starts with Dynamic Dialogue off")
	assert_eq(LLMContext.dynamic_dialogue_default(), LLMContext.dynamic_dialogue_default_for(OS.has_feature("web"), OS.has_feature("android")),
		"the runtime default must be the platform's row of that table")


## Three fields hold the switch; each must start from the one default, or Android drifts on one of them.
func test_every_dynamic_dialogue_initialiser_reads_the_one_default() -> void:
	var re := RegEx.new()
	re.compile("(?m)^var llm_enabled\\s*:\\s*bool\\s*=\\s*(.+?)(\\s*#.*)?$")
	for path in ["res://src/meta/GameState.gd", "res://src/ui/SettingsMenu.gd", "res://src/llm/LLMService.gd"]:
		var m := re.search(FileAccess.get_file_as_string(path))
		assert_not_null(m, "CONTROL: %s must still declare var llm_enabled: bool" % path)
		if m != null:
			assert_eq(m.get_string(1).strip_edges().trim_suffix(":"), "LLMContext.dynamic_dialogue_default()",
				"%s starts llm_enabled from its own expression, so a platform rule there can drift: %s" % [path, m.get_string(1)])
