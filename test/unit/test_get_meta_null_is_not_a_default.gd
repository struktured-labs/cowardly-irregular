extends GutTest

## Source lint: `get_meta(key, null)` is banned from src/. In Godot 4 a null default is not a default:
## on a missing key the engine still logs "The object does not have any 'meta' values with the key".
## His v3.33.858 play log (2026-11-30 22:10) printed it 4x on Glacius' turns from the charge glow,
## AFTER 2a23f570c had "fixed" it by adding the null; 5f1b53a32 fixed it with has_meta. The same form
## had already been fixed by hand at three other sites (the PARTY bars' hp_tween, BattleScene, DamageRules).
## Write `x.get_meta(k) if x.has_meta(k) else d`, or give a non-null default.

const ROOT := "res://src"
## A call whose second argument is a bare null; the key may be a literal, a StringName or a variable.
const PATTERN := "get_meta\\(\\s*[^,()]+,\\s*null\\s*\\)"


func _offenders_in(code: String) -> Array:
	var re := RegEx.create_from_string(PATTERN)
	var out: Array = []
	for m in re.search_all(code):
		out.append(m.get_string())
	return out


func _gd_files(dir: String, acc: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			acc.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), acc)


func test_the_floor_names_what_this_file_drives() -> void:
	assert_eq(GdSource.strip_comments("a # b").strip_edges(), "a", "FLOOR: GdSource.strip_comments drops a # comment")
	assert_true(GdSource.code_of("res://src/battle/BattleScene.gd").contains("func "), "FLOOR: GdSource.code_of reads a source file's code")


## CONTROL: the matcher sees every spelling of the defect, and not the safe ones.
func test_the_pattern_sees_the_defect_and_only_the_defect() -> void:
	for bad in ['s.get_meta("_charge_glow_tween", null)', "n.get_meta(&\"k\", null)", "get_meta(key,null)", "o.get_meta( KEY , null )"]:
		assert_eq(_offenders_in(bad).size(), 1, "sees: %s" % bad)
	for ok in ['s.get_meta("k")', 's.get_meta("k", 0)', 's.get_meta("k", {})', 'set_meta("k", null)']:
		assert_eq(_offenders_in(ok).size(), 0, "passes: %s" % ok)
	assert_eq(_offenders_in(str(GdSource.split("## get_meta(key, null) still logs an error\nvar a = 1")["code"])).size(), 0,
		"a comment that teaches the rule is not a call")


func test_no_src_file_reads_meta_with_a_null_default() -> void:
	var files: Array = []
	_gd_files(ROOT, files)
	assert_gt(files.size(), 100, "CONTROL: the walk reached src/ (%d .gd files)" % files.size())
	var calls := 0
	var bad: Array = []
	for p in files:
		var code: String = GdSource.code_of(p)
		calls += code.count("get_meta(")
		for hit in _offenders_in(code):
			bad.append("%s: %s" % [p, hit])
	assert_gt(calls, 50, "CONTROL: the code half still holds get_meta calls (%d), so the strip did not eat them" % calls)
	assert_eq(bad, [], "get_meta(key, null) still logs an engine error on a missing key; use has_meta:\n%s" % "\n".join(PackedStringArray(bad)))
