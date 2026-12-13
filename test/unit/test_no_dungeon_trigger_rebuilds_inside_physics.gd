extends GutTest

## Source guard for the defect fixed five times across three files (puzzle plate and lever in October; timed plate, key door,
## mirror and brazier on 2026-12-01 from struktured's 11-30 play log, "area_set_shape_disabled" while flushing queries).
## Every body_entered handler and every interact() in the dungeon layers runs inside the physics flush, so none may reach a
## floor rebuild synchronously. The analyzer follows calls by name through the layers, stops at a frame-yielding await, and
## skips call_deferred lines and lambda bodies (a tween's finished runs in the idle step).
## Its controls are derived: every call_deferred in the corpus that defers a rebuild is made synchronous in memory and must
## be flagged, so the analyzer is proven able to see each fix it is guarding.

const LAYER_DIR := "res://src/exploration"
const SINK := "(\\brebuild_floor(_round2)?|_generate_map_for_floor|tile_map\\.clear)\\s*\\("


func _corpus() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(LAYER_DIR):
		var name := str(f)
		if name.begins_with("Dungeon") and name.ends_with(".gd"):
			out[LAYER_DIR + "/" + name] = GdSource.code_of(LAYER_DIR + "/" + name)
	return out


func _indent(line: String) -> int:
	return line.length() - line.strip_edges(true, false).length()


## {name: [live lines]} plus the handler names, for one or more sources.
func _parse(sources: Dictionary) -> Dictionary:
	var funcs := {}
	var handlers: Array = []
	var def_re := RegEx.create_from_string("^(\\s*)func\\s+(\\w+)\\s*\\(")
	var conn_re := RegEx.create_from_string("(?:body|area)_entered\\.connect\\(\\s*(?:self\\.)?(\\w+)")
	var lambda_re := RegEx.create_from_string("\\bfunc\\s*\\(")
	var yield_re := RegEx.create_from_string("\\bawait\\b.*(process_frame|finished|timeout)")
	for path in sources:
		var src: String = sources[path]
		var connected := {"interact": true}
		for m in conn_re.search_all(src):
			connected[m.get_string(1)] = true
		var lines: PackedStringArray = src.split("\n")
		var i := 0
		while i < lines.size():
			var m := def_re.search(lines[i])
			if m == null:
				i += 1
				continue
			var ind := m.get_string(1).length()
			var fname := m.get_string(2)
			var live: Array = []
			var lambda_ind := -1
			var stopped := false
			var j := i + 1
			while j < lines.size() and (lines[j].strip_edges() == "" or _indent(lines[j]) > ind):
				var l: String = lines[j]
				j += 1
				if stopped or l.strip_edges() == "":
					continue
				if lambda_ind >= 0 and _indent(l) > lambda_ind:
					continue
				lambda_ind = -1
				if yield_re.search(l) != null:
					stopped = true
					continue
				var lm := lambda_re.search(l)
				if lm != null:
					lambda_ind = _indent(l)
					l = l.substr(0, lm.get_start())
				if l.contains("call_deferred"):
					continue
				live.append(l)
			if not funcs.has(fname):
				funcs[fname] = []
			funcs[fname].append_array(live)
			if connected.has(fname):
				handlers.append({"name": fname, "at": "%s:%d" % [path.get_file(), i + 1], "live": live})
			i = j
	return {"funcs": funcs, "handlers": handlers}


## The call chain from `fname` to a rebuild, or [] if none.
func _reach(funcs: Dictionary, fname: String, seen: Dictionary) -> Array:
	if seen.has(fname) or not funcs.has(fname):
		return []
	seen[fname] = true
	return _reach_lines(funcs, funcs[fname], fname, seen)


## [from_name, ...chain] if these lines reach a rebuild, else [].
func _reach_lines(funcs: Dictionary, lines: Array, from_name: String, seen: Dictionary) -> Array:
	var sink := RegEx.create_from_string(SINK)
	var call_re := RegEx.create_from_string("(\\w+)\\s*\\(")
	for l in lines:
		if sink.search(l) != null:
			return [from_name]
		for m in call_re.search_all(l):
			var c := m.get_string(1)
			if c != from_name and funcs.has(c):
				var rest := _reach(funcs, c, seen)
				if not rest.is_empty():
					return [from_name] + rest
	return []


func _offenders(sources: Dictionary) -> Array:
	var p := _parse(sources)
	var out: Array = []
	for h in p["handlers"]:
		var chain := _reach_lines(p["funcs"], h["live"], str(h["name"]), {h["name"]: true})
		if not chain.is_empty():
			out.append("%s %s" % [h["at"], " -> ".join(chain)])
	return out


func test_the_analyzer_sees_the_dungeon_layers() -> void:
	var corpus := _corpus()
	assert_gte(corpus.size(), 3, "CONTROL: the walk reaches the dungeon layer scripts")
	var p := _parse(corpus)
	var names: Array = p["handlers"].map(func(h): return h["name"])
	for h in ["interact", "_on_timed_plate_entered", "_on_plate_entered", "_on_pickup_entered"]:
		assert_true(names.has(h), "CONTROL: %s is found as a physics-side handler" % h)
	assert_gte(names.count("interact"), 4, "CONTROL: each trigger's interact() is its own handler (lock, mirror, lever, brazier)")
	assert_false(_reach(p["funcs"], "mark_block_on_target", {}).is_empty(), "CONTROL: a rebuild is visible to the analyzer where it is called directly")


func test_no_physics_handler_reaches_a_floor_rebuild() -> void:
	var off := _offenders(_corpus())
	assert_eq(off, [], "a body_entered or interact() handler rebuilds the floor inside the physics flush; defer it at the trigger")


func test_each_deferred_rebuild_is_caught_when_made_synchronous() -> void:
	var corpus := _corpus()
	var funcs: Dictionary = _parse(corpus)["funcs"]
	var deferred := RegEx.create_from_string("([\\w.]*?)(\\w+)\\.call_deferred\\(")
	var arms := 0
	for path in corpus:
		var src: String = corpus[path]
		for m in deferred.search_all(src):
			var callee := m.get_string(2)
			if _reach(funcs, callee, {}).is_empty():
				continue
			var mutated := {}
			for q in corpus:
				mutated[q] = corpus[q]
			mutated[path] = src.substr(0, m.get_start()) + m.get_string(1) + callee + "(" + src.substr(m.get_end())
			if _offenders(mutated).size() > _offenders(corpus).size():
				arms += 1
			else:
				fail_test("%s: making %s.call_deferred synchronous was not flagged" % [path.get_file(), callee])
	assert_gte(arms, 5, "CONTROL: every deferred rebuild in the layers is caught when undone (plate, lock, mirror, puzzle plate, brazier, ...)")


func test_a_tween_callback_is_not_a_physics_handler() -> void:
	var src := "func _on_body_entered(b):\n\tvar t := create_tween()\n\tt.finished.connect(func():\n\t\trebuild_floor(1)\n\t)\nfunc rebuild_floor(n):\n\tpass\nfunc _setup():\n\tarea.body_entered.connect(_on_body_entered)\n"
	assert_eq(_offenders({"a": src}), [], "a rebuild inside a lambda runs when the tween finishes, in the idle step")
	assert_eq(_offenders({"a": src.replace("t.finished.connect(func():\n\t\trebuild_floor(1)\n\t)", "rebuild_floor(1)")}).size(), 1, "CONTROL: the same rebuild called directly is flagged")
