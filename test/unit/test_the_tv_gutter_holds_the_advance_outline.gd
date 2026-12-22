extends GutTest
## The TV build trims party frames to the art plus GUTTER clear pixels; at 8 the full-bank gold outline (10.6 sheet px) was cut off at the edge.

const Aura := preload("res://src/battle/AdvanceAura.gd")
const PACKER := "res://tools/android/pack_party.gd"
const SCENE := "res://src/battle/BattleScene.gd"


## The widest outline any AP bank draws, in screen px, read off a live aura.
func _widest_outline() -> float:
	var aura = Aura.new()
	add_child_autofree(aura)
	var widest := 0.0
	for n in Aura.OUTLINE_WIDTH.size():
		for is_full in [false, true]:
			aura.set_state(n, is_full, Color.WHITE, "")
			widest = maxf(widest, aura.current_outline_width())
	return widest


## The smallest scale a packed party sheet is drawn at: the tallest frame shrinks most.
func _smallest_scale() -> float:
	var consts: Dictionary = load(SCENE).get_script_constant_map()
	var tallest := 0
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["sheets"]
	for job in sheets:
		tallest = maxi(tallest, int(sheets[job].get("frame_height", 0)))
	assert_gte(tallest, 128, "FLOOR: the manifest names battle sheets the packer trims")
	return float(consts["PARTY_SPRITE_HEIGHT"]) * float(consts["SPRITE_SCALE_BUMP"]) / float(tallest)


func test_the_gutter_is_wide_enough_for_the_widest_outline() -> void:
	var widest := _widest_outline()
	assert_gt(widest, Aura.OUTLINE_WIDTH[Aura.OUTLINE_WIDTH.size() - 1], "CONTROL: the full-bank bonus was counted")
	var need := ceili(widest / _smallest_scale())
	var gutter := int(load(PACKER).get_script_constant_map().get("GUTTER", -1))
	assert_gte(gutter, need, "pack_party.gd keeps %d clear px, the outline needs %d" % [gutter, need])
