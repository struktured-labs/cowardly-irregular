extends GutTest
## 2026-12-30 (cowir-story): a quest gated on a flag nothing sets never appears and nothing complains; today all 84 waited flags have a writer (counted 2026-12-30).

const WAIT_KEYS := ["prereq_flag", "spawn_flag", "required_flag", "requires_flag", "unless_flag"]
const WRITE_KEYS := ["flag_on_complete"]

var _waits := {}
var _writes := {}
var _src_literals := {}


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
	var re := RegEx.create_from_string('"([A-Za-z0-9_]+)"')
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
				_src_literals[m.get_string(1)] = true
	for d in DirAccess.get_directories_at(dir):
		_scan_src(dir + "/" + d)


func _written(flag: String) -> bool:
	if _writes.has(flag) or _src_literals.has(flag):
		return true
	# GameLoop and TallyWall build "cutscene_flag_" + NAME, and cutscene set_flag steps are read back under that prefix too.
	if flag.begins_with("cutscene_flag_"):
		var bare := flag.trim_prefix("cutscene_flag_")
		return _writes.has(bare) or _src_literals.has(bare)
	return false


func test_the_corpus_was_read() -> void:
	assert_gt(_waits.size(), 50, "CONTROL: quests wait on many flags")
	assert_gt(_src_literals.size(), 1000, "CONTROL: src was scanned")


func test_the_resolver_knows_its_known_answers_and_refuses_an_invented_flag() -> void:
	assert_true(_written("cutscene_flag_world1_warden_encounter_complete"), "TallyWall builds it as \"cutscene_flag_\" + ENCOUNTER_FLAG")
	assert_true(_written("world1_orrery_complete"), "world1_orrery.json sets it in a set_flag step")
	assert_false(_written("world7_orrery_complete"), "CONTROL: a flag nobody sets must not resolve")


func test_every_flag_a_quest_waits_on_has_a_writer() -> void:
	for flag in _waits:
		assert_true(_written(flag), "%s waits on '%s' and nothing sets it, so it can never be offered or advance" % [_waits[flag], flag])
