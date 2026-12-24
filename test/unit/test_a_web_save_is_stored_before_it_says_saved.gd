extends GutTest

## 2026-12-24: on web "Game saved" came some 26-30 frames before the browser had the file; closing the tab in between lost it, on .932 and .933.

const SLOT := 7


## Stands in for window.cowirSaves; it answers only when told to.
class Page extends RefCounted:
	var stored: Array = []
	var forgotten: Array = []

	func store(id, path, text) -> void:
		stored.append([id, path, text])

	func forget(path) -> void:
		forgotten.append(path)


var _ss: Node
var _page: Page
var _said: Array = []


func before_each() -> void:
	_said = []
	_page = Page.new()
	_ss = load("res://src/save/SaveSystem.gd").new()
	_ss.timer_held = true
	add_child_autofree(_ss)
	assert_null(_ss.web_saves, "CONTROL: a build with a real disk has no browser store")
	_ss.web_saves = WebSaveStore.new()
	_ss.web_saves._js = _page
	_ss.save_completed.connect(func(slot): _said.append(["saved", slot]))
	_ss.save_failed.connect(func(why): _said.append(["failed", why]))


func after_each() -> void:
	DirAccess.remove_absolute(_ss._get_save_path(SLOT))


func _write(text_key: String) -> void:
	assert_true(_ss._write_save_file(SLOT, {"key": text_key}), "FLOOR: the file is written")
	_ss._announce_saved(SLOT)


func test_saved_is_said_only_when_the_browser_has_it() -> void:
	_write("a")
	assert_eq(_page.stored.size(), 1, "the file is handed to the browser at once")
	assert_eq(_said, [], "and nothing is claimed yet")
	_ss.web_saves._on_answer([_page.stored[0][0], true, ""])
	assert_eq(_said, [["saved", SLOT]], "now it is")
	_ss.web_saves.expire(int(_page.stored[0][0]))
	assert_eq(_said.size(), 1, "the late timer says nothing more")


func test_the_browser_gets_the_file_the_disk_has() -> void:
	_write("Ünïcode ✓")
	assert_eq(_page.stored[0][2], FileAccess.get_file_as_string(_ss._get_save_path(SLOT)), "same text")
	assert_eq(_page.stored[0][1], ProjectSettings.globalize_path(_ss._get_save_path(SLOT)), "under the path the engine keys its own row with")


func test_a_refusal_is_told_to_the_player() -> void:
	for why in ["QuotaExceededError", "InvalidStateError"]:
		_said = []
		_page.stored.clear()
		_write("b")
		_ss.web_saves._on_answer([_page.stored[0][0], false, why])
		assert_eq(_said.size(), 1, "one message for %s" % why)
		assert_eq(_said[0][0], "failed", "and it is not 'saved'")
		assert_true(str(_said[0][1]).contains("when you close the tab"), "it says what the player loses: %s" % str(_said[0][1]))


func test_silence_is_not_success() -> void:
	_write("c")
	_ss.web_saves.expire(int(_page.stored[0][0]))
	assert_eq(_said.size(), 1, "the player hears about it")
	assert_eq(_said[0][0], "failed", "an unanswered save is not called saved")
	_ss.web_saves._on_answer([_page.stored[0][0], true, ""])
	assert_eq(_said.size(), 2, "a late yes is still told, or the player would save for ever")
	assert_eq(_said[1], ["saved", SLOT])


func test_a_late_no_is_not_told_twice() -> void:
	_write("c")
	_ss.web_saves.expire(int(_page.stored[0][0]))
	_ss.web_saves._on_answer([_page.stored[0][0], false, "AbortError"])
	assert_eq(_said.size(), 1, "one warning is enough")


func test_the_jingle_waits_for_the_browser() -> void:
	var rung: Array = []
	_write("j")
	_ss.after_saved(SLOT, func(): rung.append("refused"))
	assert_eq(rung, [], "no jingle before the answer")
	_ss.web_saves._on_answer([_page.stored[0][0], false, "QuotaExceededError"])
	assert_eq(rung, [], "none for a refused save")
	_write("k")
	_ss.after_saved(SLOT, func(): rung.append("stored"))
	_ss.web_saves._on_answer([_page.stored[1][0], true, ""])
	assert_eq(rung, ["stored"], "one when it is safe")
	_ss.web_saves = null
	_write("l")
	_ss.after_saved(SLOT, func(): rung.append("disk"))
	assert_eq(rung, ["stored", "disk"], "at once on a real disk")
	assert_true(FileAccess.get_file_as_string("res://src/ui/SaveScreen.gd").contains("SaveSystem.after_saved(slot, SoundManager.play_ui_payoff"), "and the save screen asks for it that way")


func test_two_saves_get_their_own_answers() -> void:
	_write("d")
	_write("e")
	_ss.web_saves._on_answer([_page.stored[1][0], true, ""])
	assert_eq(_said, [["saved", SLOT]], "the second is stored")
	_ss.web_saves._on_answer([_page.stored[0][0], false, "AbortError"])
	assert_eq(_said.size(), 2, "the first still gets its own answer")
	assert_eq(_said[1][0], "failed")


func test_a_deleted_save_leaves_the_browser() -> void:
	_write("f")
	assert_true(_ss.delete_save(SLOT), "FLOOR: the save is deleted")
	assert_eq(_page.forgotten, [ProjectSettings.globalize_path(_ss._get_save_path(SLOT))], "its row goes too")


func test_a_real_disk_says_saved_at_once() -> void:
	_ss.web_saves = null
	_write("g")
	assert_eq(_said, [["saved", SLOT]], "desktop and TV are unchanged")
	assert_eq(_page.stored.size(), 0)
