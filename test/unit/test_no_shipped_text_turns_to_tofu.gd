extends GutTest

## Every non-ASCII character in a src string literal, a src scene string or a data/ JSON string is drawn by the face or its fallback chain.

const SRC_ROOT := "res://src"
const DATA_ROOT := "res://data"
## Characters a file carries that no player ever sees: tool records, not text. A stale row reds like a new miss.
const NOT_SHOWN := {
	"res://data/sprite_manifest.json": "🔴",
}
## Floors, so a walk that silently reads nothing cannot pass as "no tofu".
const MIN_GD_FILES := 300
const MIN_JSON_FILES := 250
const MIN_DISTINCT := 60
const MIN_SCENE_FILES := 5

## Double- or single-quoted; a string that opens first wins, so an apostrophe inside "it's" is not a quote.
var _literal := RegEx.create_from_string("\"((?:\\\\.|[^\"\\\\])*)\"|'((?:\\\\.|[^'\\\\])*)'")


func _files(root: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(root):
		if f.ends_with(ext):
			out.append(root.path_join(f))
	for d in DirAccess.get_directories_at(root):
		_files(root.path_join(d), ext, out)


## Marks, joiners and variation selectors draw nothing of their own, so they cannot be tofu.
func _invisible(code: int) -> bool:
	return (code >= 0x300 and code <= 0x36F) or (code >= 0xFE00 and code <= 0xFE0F) \
			or (code >= 0x200B and code <= 0x200F) or (code >= 0x2060 and code <= 0x206F) or code == 0xA0


func _drawn(ch: String) -> bool:
	if UiFont.draws(ch):
		return true
	var f: Font = UiFont.display()
	var code: int = ch.unicode_at(0)
	if f.has_char(code):
		return true
	for fb in f.fallbacks:
		if fb != null and fb.has_char(code):
			return true
	return false


func _note(text: String, where: String, seen: Dictionary) -> void:
	for i in text.length():
		var code: int = text.unicode_at(i)
		if code <= 126 or _invisible(code):
			continue
		var ch: String = String.chr(code)
		if not seen.has(ch):
			seen[ch] = {}
		seen[ch][where] = true


func _walk_json(v: Variant, where: String, seen: Dictionary) -> void:
	if v is String:
		_note(v, where, seen)
	elif v is Dictionary:
		for k in v:
			_note(str(k), where, seen)  # a key can be display text (a label table)
			_walk_json(v[k], where, seen)
	elif v is Array:
		for x in v:
			_walk_json(x, where, seen)


## { char: { file: true } } over every src literal and data string; also returns the file counts it read.
func _corpus() -> Dictionary:
	var seen := {}
	var gd: Array = []
	_files(SRC_ROOT, ".gd", gd)
	for p in gd:
		for line in FileAccess.get_file_as_string(p).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for m in _literal.search_all(line):
				_note(m.get_string(1) + m.get_string(2), p, seen)
	var js: Array = []
	_files(DATA_ROOT, ".json", js)
	var parsed := 0
	for p in js:
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if v != null:
			parsed += 1
			_walk_json(v, p, seen)
	## A scene's button and label text never passes through a .gd literal; a quoted value may span lines, so read the file whole.
	var scenes: Array = []
	_files(SRC_ROOT, ".tscn", scenes)
	_files(SRC_ROOT, ".tres", scenes)
	for p in scenes:
		for m in _literal.search_all(FileAccess.get_file_as_string(p)):
			_note(m.get_string(1) + m.get_string(2), p, seen)
	return {"seen": seen, "gd": gd.size(), "json": parsed, "scenes": scenes.size()}


func test_the_instrument_tells_drawn_from_tofu() -> void:
	assert_true(_drawn("ö") and _drawn("×") and _drawn("→"), "CONTROL: the face, an accented letter and an alias are drawn")
	assert_true(_drawn("⚡"), "CONTROL: a symbol the chain carries is drawn")
	assert_false(_drawn(String.chr(0xE000)), "CONTROL: a private-use character is tofu, so a miss can be seen")


func test_every_shipped_character_is_drawn() -> void:
	var c: Dictionary = _corpus()
	var seen: Dictionary = c["seen"]
	assert_gte(int(c["gd"]), MIN_GD_FILES, "src .gd files read (%d)" % c["gd"])
	assert_gte(int(c["json"]), MIN_JSON_FILES, "data .json files parsed (%d)" % c["json"])
	assert_gte(int(c["scenes"]), MIN_SCENE_FILES, "src .tscn/.tres files read (%d)" % c["scenes"])
	assert_gte(seen.size(), MIN_DISTINCT, "distinct non-ASCII characters checked (%d)" % seen.size())
	var tofu: Array = []
	var excused := {}
	for ch in seen:
		if _drawn(ch):
			continue
		var files: Array = (seen[ch] as Dictionary).keys()
		var shown: Array = files.filter(func(p): return NOT_SHOWN.get(p, "").find(ch) < 0)
		for p in files:
			if not shown.has(p):
				excused[p] = true
		if not shown.is_empty():
			files.sort()
			tofu.append("'%s' U+%04X in %s" % [ch, ch.unicode_at(0), ", ".join(shown.slice(0, 3))])
	tofu.sort()
	assert_eq(tofu, [], "characters no face in the chain draws: a player sees an empty box")
	var stale: Array = NOT_SHOWN.keys().filter(func(p): return not excused.has(p))
	assert_eq(stale, [], "NOT_SHOWN rows whose character is gone or now drawn: delete them")
