extends GutTest
## Every battle builds new AtlasTextures over the same sheets. The figure and head caches were keyed by instance id, so each
## battle read every sprite's pixels back again, and a freed texture's id could hand its answer to a different picture.

const Aura := preload("res://src/battle/AdvanceAura.gd")
const Bubble := preload("res://src/battle/BattleSpeechBubble.gd")
const SHEET := "res://assets/sprites/jobs/mage/idle.png"
const MARK := Rect2(1, 2, 3, 4)

var _figures: Dictionary
var _heads: Dictionary


func before_each() -> void:
	_figures = Aura._figure_cache.duplicate()
	_heads = Bubble._head_cache.duplicate()
	Aura._figure_cache.clear()
	Bubble._head_cache.clear()


func after_each() -> void:
	Aura._figure_cache.assign(_figures)
	Bubble._head_cache.assign(_heads)


## A frame as the loader cuts one: a new AtlasTexture each time.
func _frame(i: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = load(SHEET)
	t.region = Rect2(i * 256, 0, 256, 256)
	return t


## A picture made in code, like the procedural sprites: no path anywhere.
func _made(at: Rect2i) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill_rect(at, Color.WHITE)
	return ImageTexture.create_from_image(img)


func test_the_next_battles_texture_uses_the_first_measurement() -> void:
	var first := Aura.figure_rect_of(_frame(0))
	assert_lt(first.get_area(), 256.0 * 256.0, "CONTROL: the sheet was read, not guessed as the whole frame")
	Aura.remember(Aura._figure_cache, _frame(0), MARK)
	assert_eq(Aura.figure_rect_of(_frame(0)), MARK, "a new texture on the same frame is answered from the cache")
	assert_ne(Aura.figure_rect_of(_frame(1)), MARK, "another frame of that sheet is measured for itself")
	assert_eq(Aura._figure_cache.size(), 2, "one entry per picture")


func test_a_speakers_head_is_found_once() -> void:
	Bubble.head_point_of(_frame(0))
	assert_eq(Bubble._head_cache.size(), 1, "the first search is remembered")
	Aura.remember(Bubble._head_cache, _frame(0), Vector2(7, 9))
	assert_eq(Bubble.head_point_of(_frame(0)), Vector2(7, 9), "a new texture on the same frame is answered from the cache")


func test_a_freed_textures_id_does_not_answer_for_a_new_one() -> void:
	var gone := _made(Rect2i(0, 0, 2, 2))
	var ref := weakref(gone)
	gone = null
	assert_null(ref.get_ref(), "CONTROL: the first texture is freed")
	var tex := _made(Rect2i(5, 6, 7, 8))
	Aura._figure_cache[tex.get_instance_id()] = [ref, MARK]
	assert_eq(Aura.figure_rect_of(tex), Rect2(5, 6, 7, 8), "the new picture is measured")


func test_two_pictures_with_no_path_never_share_an_answer() -> void:
	var a := _made(Rect2i(1, 1, 4, 4))
	var b := _made(Rect2i(9, 9, 6, 6))
	assert_eq(Aura.picture_key(a), "", "CONTROL: nothing names this picture")
	assert_eq(Aura.figure_rect_of(a), Rect2(1, 1, 4, 4))
	assert_eq(Aura.figure_rect_of(b), Rect2(9, 9, 6, 6))
	Aura.remember(Aura._figure_cache, a, MARK)
	assert_eq(Aura.figure_rect_of(a), MARK, "while it lives, it is still measured once")
