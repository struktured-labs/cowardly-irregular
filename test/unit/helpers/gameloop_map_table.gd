extends RefCounted
## GameLoop's own map dispatch, read from source: {"table": {map_id: res path}, "unresolved": [map ids whose arm names no scene]}.

const GAMELOOP := "res://src/GameLoop.gd"


static func read() -> Dictionary:
	var src := FileAccess.get_file_as_string(GAMELOOP)
	var consts := {}
	for m in RegEx.create_from_string('(?m)^const (\\w+)\\s*=\\s*preload\\("([^"]+)"\\)').search_all(src):
		consts[m.get_string(1)] = m.get_string(2)
	# Maps load through GameLoop.MAP_PATHS, so its rows name them too.
	for m in RegEx.create_from_string('(?m)^\\t"(\\w+)":\\s*"(res://[^"]+)"').search_all(src):
		consts[m.get_string(1)] = m.get_string(2)
	var lines := src.split("\n")
	var start := -1
	for i in lines.size():
		if lines[i] == "\tmatch _current_map_id:" and i + 2 < lines.size() and lines[i + 2].contains("exploration_scene ="):
			start = i
			break
	var table := {}
	var unresolved: Array = []
	var arm := RegEx.create_from_string('^\\t\\t"([a-z0-9_]+)":\\s*$')
	var ref := RegEx.create_from_string("\\b(\\w+(?:Script|Res))\\b")
	var helper := RegEx.create_from_string("\\b(_create_\\w+)\\(")
	var i := start + 1
	while start >= 0 and i < lines.size() and not lines[i].begins_with("\t\t_:"):
		var a := arm.search(lines[i])
		if a != null:
			var body: String = lines[i + 1]
			var h := helper.search(body)
			if h != null and not body.contains("_from_script"):
				var at := src.find("\nfunc %s(" % h.get_string(1))
				var stop := src.find("\nfunc ", at + 1)
				body = src.substr(at, stop - at) if at >= 0 else ""
			var path := ""
			for r in ref.search_all(body):
				if consts.has(r.get_string(1)):
					path = consts[r.get_string(1)]
					break
			if path == "":
				unresolved.append(a.get_string(1))
			else:
				table[a.get_string(1)] = path
		i += 1
	return {"table": table, "unresolved": unresolved}
