extends GutTest

## A village Masterite's floating title is the name its battle shows.
## 2026-12-12 cowir-story: Maple Heights floated "Masterite Arbiter/Curator/Tempo" over bosses that fight as the Arbiter of the Grade, Curator of the Budget and Tempo of the Rush Hour.

const MAP_DIR := "res://src/maps/"
const MONSTERS := "res://data/monsters.json"


func _files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)


## [file, title, monster_id] for every `<var>.display_name = "..."` whose var also gets a monster_id in the same function.
func _encounters(sources: Dictionary) -> Array:
	var out: Array = []
	var title_re := RegEx.create_from_string("(\\w+)\\.display_name\\s*=\\s*\"([^\"]+)\"")
	for path in sources:
		var src: String = sources[path]
		for m in title_re.search_all(src):
			var fn_start := maxi(src.rfind("\nfunc ", m.get_start()), 0)
			var fn_end := src.find("\nfunc ", m.get_end())
			var body := src.substr(fn_start, (fn_end - fn_start) if fn_end > 0 else -1)
			var id_re := RegEx.create_from_string(m.get_string(1) + "\\.monster_id\\s*=\\s*\"([^\"]+)\"")
			var id := id_re.search(body)
			if id != null:
				out.append([str(path).get_file(), m.get_string(2), id.get_string(1)])
	return out


## One message per title that is not its monster's battle name.
func _off_name(encounters: Array, monsters: Dictionary) -> Array:
	var out: Array = []
	for e in encounters:
		var real: String = str((monsters.get(e[2], {}) as Dictionary).get("name", ""))
		if real != "" and e[1] != real:
			out.append("%s floats '%s' over %s, which fights as '%s'" % [e[0], e[1], e[2], real])
	return out


func test_every_village_masterite_wears_its_battle_name() -> void:
	var monsters = JSON.parse_string(FileAccess.get_file_as_string(MONSTERS))
	assert_true(monsters is Dictionary, "monsters.json parses")
	var paths: Array = []
	_files(MAP_DIR, paths)
	var sources := {}
	for p in paths:
		sources[p] = FileAccess.get_file_as_string(p)
	var enc := _encounters(sources)
	var known := 0
	for e in enc:
		if (monsters as Dictionary).has(e[2]):
			known += 1
	assert_gte(known, 15, "FLOOR: titled Masterites with a monster_id are found (%d of %d)" % [known, enc.size()])
	assert_eq(_off_name(enc, monsters), [], "a village Masterite's title is the name its battle shows")


func test_the_rule_sees_a_generic_title() -> void:
	var mon := {"m": {"name": "Arbiter of the Grade"}}
	var src := func(title: String) -> Dictionary:
		return {"V.gd": "\nfunc _place() -> void:\n\ta.monster_id = \"m\"\n\ta.display_name = \"%s\"\n" % title}
	assert_eq(_off_name(_encounters(src.call("Masterite Arbiter")), mon).size(), 1, "a generic title is caught")
	assert_eq(_off_name(_encounters(src.call("Arbiter of the Grade")), mon).size(), 0, "the battle name passes")
	var other := {"V.gd": "\nfunc _a() -> void:\n\ta.monster_id = \"m\"\n\nfunc _b() -> void:\n\ta.display_name = \"Masterite Arbiter\"\n"}
	assert_eq(_encounters(other).size(), 0, "a title and a monster_id in different functions are not paired")
