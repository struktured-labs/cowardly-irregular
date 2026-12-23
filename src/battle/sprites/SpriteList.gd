class_name SpriteList
extends RefCounted
## data/sprite_manifest.json parsed once and shared. Eight readers each parsed all 420 KB for their own section: entering
## Harmonia did it six times, and every prop a cutscene showed did it again. Read-only: every reader gets the same dictionary.

static var _parsed: Dictionary = {}
static var parses: int = 0


## `path` stays at the call site so the guards that find readers by the file's name still find them.
static func at(path: String) -> Dictionary:
	if _parsed.has(path):
		return _parsed[path]
	if not FileAccess.file_exists(path):
		return {}
	parses += 1
	var whole: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (whole is Dictionary):
		push_warning("[SPRITES] %s did not parse; its art is not drawn" % path)
		return {}
	_parsed[path] = whole
	return whole
