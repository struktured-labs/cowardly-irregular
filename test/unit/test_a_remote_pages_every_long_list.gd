extends GutTest

## With only a TV remote, Items, Quest Log, Party Chat, Fast Travel and Teleport paged only with PgUp/PgDn or shoulders it lacks.
## Left/Right do nothing else on those screens, so on a remote they turn the page, and the hint says "←→".

const SCREENS := ["res://src/ui/ItemsMenu.gd", "res://src/ui/QuestLog.gd", "res://src/ui/PartyChatMenu.gd",
	"res://src/ui/FastTravelMenu.gd", "res://src/ui/TeleportMenu.gd", "res://src/ui/JukeboxMenu.gd"]
const PAGES := "MenuPaging.page_delta(event) + MenuPaging.remote_page(event)"

const RemoteInputState := preload("res://test/unit/helpers/remote_input_state.gd")
var _input_state: RemoteInputState


func before_each() -> void:
	_input_state = RemoteInputState.new()


func after_each() -> void:
	_input_state.restore()


func _key(k: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	return ev


func _pair() -> String:
	return "%s/%s" % [KeyLabel.first_key("battle_defer", "Q"), KeyLabel.first_key("battle_advance", "W")]


func test_left_and_right_page_only_on_a_remote() -> void:
	KeyLabel.tv_remote = false
	assert_eq(MenuPaging.remote_page(_key(KEY_RIGHT)), 0, "CONTROL: off a TV Right is not a page")
	KeyLabel.tv_remote = true
	assert_eq(MenuPaging.remote_page(_key(KEY_RIGHT)), 1, "Right on a remote turns a page on")
	assert_eq(MenuPaging.remote_page(_key(KEY_LEFT)), -1, "Left on a remote turns a page back")
	assert_eq(MenuPaging.remote_page(_key(KEY_PAGEDOWN)), 0, "a page key is page_delta's, never counted twice")
	assert_eq(MenuPaging.page_delta(_key(KEY_RIGHT)), 0, "and page_delta never reads Right, so the sum is one page")
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_eq(MenuPaging.remote_page(_key(KEY_RIGHT)), 0, "a pad on a TV pages with its shoulders")


func test_every_such_screen_pages_with_the_arrows() -> void:
	for path in SCREENS:
		var src := FileAccess.get_file_as_string(path)
		assert_string_contains(src, PAGES, "%s does not page with a remote's arrows" % path)
		assert_false(RegEx.create_from_string("\\b(ui_left|ui_right)\\b").search(src) != null,
			"%s uses Left/Right for something else now; paging with them would do two things" % path)


func test_a_paging_hint_says_arrows_on_a_remote() -> void:
	var footer := "↑↓: Select  %s: Page  X: Use" % _pair()
	KeyLabel.tv_remote = false
	assert_eq(KeyLabel.on_tv(footer, true), footer, "CONTROL: off a TV the hint is untouched")
	KeyLabel.tv_remote = true
	assert_false(KeyLabel.on_tv(footer).contains("Page"), "CONTROL: a screen that cannot page on a remote drops the hint, as before")
	var tv := KeyLabel.on_tv(footer, true)
	assert_string_contains(tv, "←→: Page")
	assert_false(tv.contains(_pair()), "a remote is still told %s: %s" % [_pair(), tv])
	assert_string_contains(KeyLabel.on_tv("[%s] Page" % _pair(), true), "←→ Page")
	assert_string_contains(KeyLabel.on_tv("(%s to page)" % _pair(), true), "←→ to page")


func test_the_screens_ask_for_the_arrow_hint() -> void:
	for path in SCREENS:
		if path.ends_with("JukeboxMenu.gd"):
			continue
		assert_string_contains(FileAccess.get_file_as_string(path), ", true)", "%s hints a page a remote cannot find" % path)


# Keep the page geometry fixed across redraws, independent of story progress.
class ShortLog extends QuestLog:
	func _build_ui() -> void:
		pass


func test_the_remote_pages_by_visible_lines_in_the_quest_log() -> void:
	KeyLabel.tv_remote = true
	var log_menu := ShortLog.new()
	add_child_autofree(log_menu)
	log_menu._max_visible_lines = 7
	log_menu._total_lines = 17
	log_menu._input(_key(KEY_RIGHT))
	assert_eq(log_menu._scroll_offset, 7)
	log_menu._input(_key(KEY_RIGHT))
	assert_eq(log_menu._scroll_offset, 10, "clamp to the last full screen")
	log_menu._input(_key(KEY_LEFT))
	assert_eq(log_menu._scroll_offset, 3)
