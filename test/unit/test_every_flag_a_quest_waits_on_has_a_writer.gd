extends GutTest
## 2026-12-30 (cowir-story): a quest gated on a flag nothing sets never appears and nothing complains; today all 84 waited flags have a writer (counted 2026-12-30).

const WAIT_KEYS := ["prereq_flag", "spawn_flag", "required_flag", "requires_flag", "unless_flag"]
const WRITE_KEYS := ["flag_on_complete"]

var _waits := {}
var _writes := {}
var _src_writes := {}


func before_all() -> void:
	for f in DirAccess.get_files_at("res://data/quests"):
		if f.ends_with(".json"):
			_walk(JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/" + f)), f)
	for f in DirAccess.get_files_at("res://data/cutscenes"):
		if f.ends_with(".json"):
			_walk_cutscene(JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/" + f)))
	_scan_src("res://src")


func _walk(o: Variant, file: String) -> void:
	if o is Dictionary:
		for k in o:
			var v: Variant = o[k]
			if v is String and v != "":
				if k in WAIT_KEYS:
					_waits[v] = file
				if k in WRITE_KEYS:
					_writes[v] = true
			_walk(v, file)
	elif o is Array:
		for x in o:
			_walk(x, file)


func _walk_cutscene(o: Variant) -> void:
	if o is Dictionary:
		if str(o.get("type", "")) == "set_flag" and o.get("flag", "") is String:
			_writes[str(o["flag"])] = true
		for v in o.values():
			_walk_cutscene(v)
	elif o is Array:
		for x in o:
			_walk_cutscene(x)


func _scan_src(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			for w in src_writes(FileAccess.get_file_as_string(dir + "/" + f)):
				_src_writes[w] = true
	for d in DirAccess.get_directories_at(dir):
		_scan_src(dir + "/" + d)


## The flags a source file WRITES (comment lines skipped), never ones it only reads: set_story_flag("x"|CONST), d["x"] = …, d["cutscene_flag_" + CONST] = …, GameLoop's completion map.
static func src_writes(text: String) -> Dictionary:
	var out := {}
	var kept := PackedStringArray()
	for line in text.split("\n"):
		if not line.strip_edges().begins_with("#"):
			kept.append(line)
	var src := "\n".join(kept)
	var consts := {}
	for m in RegEx.create_from_string('const\\s+([A-Z_][A-Z0-9_]*)\\s*:?=\\s*"([A-Za-z0-9_]+)"').search_all(src):
		consts[m.get_string(1)] = m.get_string(2)
	for m in RegEx.create_from_string('set_story_flag\\(\\s*"([A-Za-z0-9_]+)"').search_all(src):
		out[m.get_string(1)] = true
	for m in RegEx.create_from_string('set_story_flag\\(\\s*([A-Z_][A-Z0-9_]*)\\b').search_all(src):
		if consts.has(m.get_string(1)):
			out[consts[m.get_string(1)]] = true
	for m in RegEx.create_from_string('\\[\\s*"([A-Za-z0-9_]+)"\\s*\\]\\s*=(?!=)').search_all(src):
		out[m.get_string(1)] = true
	for m in RegEx.create_from_string('\\[\\s*"cutscene_flag_"\\s*\\+\\s*([A-Z_][A-Z0-9_]*)\\s*\\]\\s*=(?!=)').search_all(src):
		if consts.has(m.get_string(1)):
			out["cutscene_flag_" + consts[m.get_string(1)]] = true
	var block := RegEx.create_from_string('(?s)_CUTSCENE_COMPLETION_FLAGS[^{\\n]*\\{(.*?)\\n\\}').search(src)
	if block:
		for m in RegEx.create_from_string(':\\s*"(cutscene_flag_[A-Za-z0-9_]+)"').search_all(block.get_string(1)):
			out[m.get_string(1)] = true
	return out


func _written(flag: String) -> bool:
	if _writes.has(flag) or _src_writes.has(flag):
		return true
	# GameLoop and TallyWall build "cutscene_flag_" + NAME, and cutscene set_flag steps are read back under that prefix too.
	if flag.begins_with("cutscene_flag_"):
		var bare := flag.trim_prefix("cutscene_flag_")
		return _writes.has(bare) or _src_writes.has(bare)
	return false


func test_the_corpus_was_read() -> void:
	assert_gt(_waits.size(), 50, "CONTROL: quests wait on many flags")
	assert_gt(_src_writes.size(), 100, "CONTROL: src writes were found")


func test_the_resolver_knows_its_known_answers_and_refuses_an_invented_flag() -> void:
	assert_true(_written("cutscene_flag_world1_warden_encounter_complete"), "TallyWall builds it as \"cutscene_flag_\" + ENCOUNTER_FLAG")
	assert_true(_written("world1_orrery_complete"), "world1_orrery.json sets it in a set_flag step")
	assert_false(_written("world7_orrery_complete"), "CONTROL: a flag nobody sets must not resolve")


func test_a_flag_src_only_reads_is_not_a_writer() -> void:
	var reads := src_writes('if GameState.is_story_flag_set("only_read"):\n\tvar a = flags.get("only_read", false)\n\tif d["only_read"] == true:\n\t\tpass\n# set_story_flag only_read\n# GameState.set_story_flag("only_read")\n\t## d["only_read"] = true\n')
	assert_false(reads.has("only_read"), "a read, a comparison or a commented-out write is not a write")
	var writes := src_writes('const F := "w"\nGameState.set_story_flag(F)\ngc["cutscene_flag_" + F] = true\nGameState.set_story_flag("lit")\nd["dict"] = true\n')
	for f in ["w", "cutscene_flag_w", "lit", "dict"]:
		assert_true(writes.has(f), "CONTROL: the write form for '%s' is read as a write" % f)


func test_every_flag_a_quest_waits_on_has_a_writer() -> void:
	for flag in _waits:
		assert_true(_written(flag), "%s waits on '%s' and nothing sets it, so it can never be offered or advance" % [_waits[flag], flag])
