extends GutTest

## The BYOK row said "Use a custom HTTPBackend (OpenAI / Ollama)": a class name the player never sees,
## and two providers when Set Up Your AI Server offers six presets. The text now says what it is in the
## player's words, every provider it names must be a real preset, and the row it points at must exist below.

const SETTINGS := "res://src/ui/SettingsMenu.gd"
const PANEL := "res://src/ui/BYOKConfigPanel.gd"

## Provider words a description might name; each one named must match a preset label.
const PROVIDER_WORDS := ["OpenAI", "OpenRouter", "Groq", "DeepSeek", "Together", "Ollama", "Anthropic", "Gemini", "Mistral", "LM Studio"]


func _desc() -> String:
	return str(load(SETTINGS).get_script_constant_map().get("BYOK_DESCRIPTION", ""))


func test_the_description_names_no_code() -> void:
	var desc: String = _desc()
	assert_ne(desc, "", "SettingsMenu.BYOK_DESCRIPTION is gone, so the row's text is no longer the one judged")
	for code_word in ["HTTPBackend", "LLMService", "api_format", "base_url"]:
		assert_false(desc.contains(code_word), "the player reads a code name '%s': '%s'" % [code_word, desc])


func test_every_provider_it_names_is_a_preset() -> void:
	var labels: Array = []
	for p in load(PANEL).PROVIDER_PRESETS:
		labels.append(str(p["label"]))
	assert_gte(labels.size(), 3, "CONTROL: BYOKConfigPanel.PROVIDER_PRESETS must be read")
	var desc: String = _desc()
	var named: int = 0
	for word in PROVIDER_WORDS:
		if not desc.contains(word):
			continue
		named += 1
		var offered: bool = false
		for l in labels:
			offered = offered or str(l).contains(word)
		assert_true(offered, "the setting promises %s, which Set Up Your AI Server does not offer: %s" % [word, str(labels)])
	assert_gte(named, 2, "CONTROL: the description must name at least two providers for this arm to judge anything")


func test_configure_byok_is_where_it_says() -> void:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var toggle_at: int = src.find("\"Use Your Own AI Server (experimental)\"")
	var config_at: int = src.find("\"Set Up Your AI Server\"")
	assert_gt(toggle_at, -1, "CONTROL: the BYOK toggle row must be found")
	assert_gt(config_at, toggle_at, "the text says 'Set Up Your AI Server' is below the toggle; it must be built after it")
	assert_true(_desc().contains("'Set Up Your AI Server'"), "the text must name the row it sends the player to")
	assert_true(src.substr(toggle_at, 200).contains("BYOK_DESCRIPTION"),
		"the row must show the const this file judges, not a second copy of the text")
