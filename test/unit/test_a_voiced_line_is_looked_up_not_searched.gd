extends GutTest

## Each spoken line used to walk and normalise every recorded text; the index must answer exactly as that walk did, first match included.

const Manager := preload("res://src/audio/SoundManager.gd")
const PROBE := "zz_probe_voiced_line"

var _saved_index: Dictionary = {}
var _saved_size: int = -1


func before_each() -> void:
	Manager._load_sfx_manifest()
	_saved_index = Manager._voiced_line_index
	_saved_size = Manager._voiced_line_index_size


func after_each() -> void:
	Manager._sfx_manifest.erase(PROBE)
	Manager._voiced_line_index = _saved_index
	Manager._voiced_line_index_size = _saved_size


## The search the index replaced, kept as the reference: same order, same first match, its text normalised once.
func _rows() -> Array:
	var rows: Array = []
	for key in Manager._sfx_manifest:
		var e = Manager._sfx_manifest[key]
		if e is Dictionary and e.has("line"):
			rows.append([str(key), Manager.voiced_line_key("", str(e["line"])), str(e.get("speaker", "")), str(e["line"])])
	return rows


func _walk(rows: Array, speaker: String, text: String) -> String:
	var want: String = Manager.voiced_line_key("", text)
	for r in rows:
		if r[1] == want and Manager.speaks_as(r[2], speaker):
			return r[0]
	return ""


func test_every_recorded_line_gets_the_clip_the_walk_found() -> void:
	var rows := _rows()
	assert_gt(rows.size(), 2000, "PREMISE: the recorded lines loaded")
	var bad: Array = []
	var found := 0
	for r in rows:
		var want := _walk(rows, r[2], r[3])
		found += int(want != "")
		var got: String = Manager.voiced_line_clip(r[2], r[3])
		if got != want:
			bad.append("%s: '%s' instead of '%s'" % [r[0], got, want])
	assert_eq(found, rows.size(), "CONTROL: the walk finds a clip for every recorded line")
	assert_eq(bad, [], "lines whose clip changed: %s" % [bad.slice(0, 5)])


func test_titled_quoted_and_unrecorded_lines_answer_as_the_walk_did() -> void:
	var rows := _rows()
	var asked: Array = [["Nobody", "No one ever recorded this."], ["Pyrroth", "No one ever recorded this."]]
	for i in range(0, rows.size(), 25):
		asked.append(["Chancellor " + rows[i][2], "\"" + rows[i][3] + "\""])
		asked.append([rows[i][2] + ", the Tester", "  " + rows[i][3]])
		asked.append(["Someone Else", rows[i][3]])
	var hits := 0
	for a in asked:
		var want := _walk(rows, a[0], a[1])
		hits += int(want != "")
		assert_eq(Manager.voiced_line_clip(a[0], a[1]), want, "%s: %s" % a)
	assert_between(hits, 100, asked.size() - 50, "CONTROL: the sample holds both hits and misses")
	assert_eq(Manager.voiced_line_clip("", rows[0][3]), "", "a line with no speaker has no clip")


func test_a_lookup_reads_the_index_and_builds_it_once() -> void:
	var r: Array = _rows()[0]
	assert_ne(Manager.voiced_line_clip(r[2], r[3]), "", "CONTROL: the line is found")
	Manager._voiced_line_index = {}
	assert_eq(Manager.voiced_line_clip(r[2], r[3]), "", "an emptied index must miss: a hit here means the lookup rebuilt it or walked the manifest again")


func test_a_line_added_later_is_found() -> void:
	assert_eq(Manager.voiced_line_clip("Probe", "A line added later."), "", "CONTROL: not there yet")
	Manager._sfx_manifest[PROBE] = {"file": "x.ogg", "speaker": "Probe", "line": "A line added later."}
	assert_eq(Manager.voiced_line_clip("Probe, the Tester", "A line  added later."), PROBE, "a new entry rebuilds the index")
	Manager._sfx_manifest.erase(PROBE)
	assert_eq(Manager.voiced_line_clip("Probe", "A line added later."), "", "and a removed one is gone")


## No speaker has the same text recorded twice today, so no shipped line can tell first from last.
func test_the_first_recording_of_a_repeated_line_wins() -> void:
	var r: Array = _rows()[0]
	Manager._sfx_manifest[PROBE] = {"file": "x.ogg", "speaker": r[2], "line": r[3]}
	assert_eq(Manager.voiced_line_clip(r[2], r[3]), r[0], "a later recording of the same line took over")
