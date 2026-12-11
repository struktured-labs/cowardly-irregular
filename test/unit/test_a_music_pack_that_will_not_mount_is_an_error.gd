extends GutTest
## WebPackLoader.mount_all, driven with fakes (this suite never runs on web).
## The live arm: a present pack that will not mount must be reported FAILED,
## not mistaken for the end of the packs. .867 shipped with 2 music packs, and
## a quiet stop at pack 2 would have silenced 198 tracks with no error.

const Loader := preload("res://src/audio/WebPackLoader.gd")


func _run(present: Array, loadable: Array) -> Dictionary:
	var exists := func(p: String) -> bool: return p.trim_prefix("/") in present
	var load_pack := func(p: String) -> bool: return p.trim_prefix("/") in loadable
	return Loader.mount_all(exists, load_pack)


func test_both_packs_mount() -> void:
	var r := _run(["index.music.1.pck", "index.music.2.pck"],
		["index.music.1.pck", "index.music.2.pck"])
	assert_eq(r["mounted"], ["index.music.1.pck", "index.music.2.pck"])
	assert_eq(r["failed"], [])


func test_a_present_second_pack_that_will_not_mount_is_failed() -> void:
	var r := _run(["index.music.1.pck", "index.music.2.pck"], ["index.music.1.pck"])
	assert_eq(r["mounted"], ["index.music.1.pck"])
	assert_eq(r["failed"], ["index.music.2.pck"],
		"pack 2 is present and did not mount: that is an error, not the end of the packs")


func test_a_failed_pack_does_not_stop_the_next_one() -> void:
	var r := _run(["index.music.1.pck", "index.music.2.pck", "index.music.3.pck"],
		["index.music.1.pck", "index.music.3.pck"])
	assert_eq(r["mounted"], ["index.music.1.pck", "index.music.3.pck"])
	assert_eq(r["failed"], ["index.music.2.pck"])


func test_absence_ends_the_scan() -> void:
	var r := _run(["index.music.1.pck"], ["index.music.1.pck"])
	assert_eq(r["mounted"], ["index.music.1.pck"])
	assert_eq(r["failed"], [], "a pack that is simply not there is the end, not a failure")


func test_no_packs_at_all_is_empty() -> void:
	var r := _run([], [])
	assert_eq(r["mounted"], [])
	assert_eq(r["failed"], [])


func test_a_pack_at_the_root_path_counts() -> void:
	var exists := func(p: String) -> bool: return p == "/index.music.1.pck"
	var load_pack := func(p: String) -> bool: return p == "/index.music.1.pck"
	var r: Dictionary = Loader.mount_all(exists, load_pack)
	assert_eq(r["mounted"], ["index.music.1.pck"])
