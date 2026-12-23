extends GutTest
## Each grind battle is a new scene, and the party's sheets were freed with the old one: five sheets read again per battle.

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const Scene := preload("res://src/battle/BattleScene.gd")

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

var _world: int
var _ag_state: Dictionary


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_world = GameState.current_world
	GameState.current_world = 1
	AutogrindSystem.is_grinding = false
	Loader._on_grind_stopped()


func after_each() -> void:
	AutogrindState.restore(_ag_state)
	Loader._on_grind_stopped()
	GameState.current_world = _world


func _frames(job: String) -> SpriteFrames:
	return Loader.load_sprite_frames(null, job)


func test_a_grind_gets_the_same_frames_back() -> void:
	AutogrindSystem.is_grinding = true
	var first := _frames("mage")
	assert_not_null(first, "CONTROL: the mage has a sheet")
	assert_same(_frames("mage"), first, "the next battle reuses them")
	assert_not_same(_frames("cleric"), first, "another job gets its own")


func test_outside_a_grind_nothing_is_kept() -> void:
	assert_not_same(_frames("mage"), _frames("mage"))
	assert_eq(Loader._kept_party.size(), 0)


func test_another_world_is_another_costume() -> void:
	AutogrindSystem.is_grinding = true
	var home := _frames("mage")
	GameState.current_world = 2
	var dressed := _frames("mage")
	assert_not_same(dressed, home, "World 2's costume is loaded, not World 1's kept frames")
	var a := home.get_frame_texture(&"idle", 0) as AtlasTexture
	var b := dressed.get_frame_texture(&"idle", 0) as AtlasTexture
	assert_ne(a.atlas.resource_path, b.atlas.resource_path, "CONTROL: the two worlds use different sheets")


func test_no_more_than_one_party_is_kept() -> void:
	AutogrindSystem.is_grinding = true
	for job in ["fighter", "cleric", "mage", "rogue", "bard"]:
		_frames(job)
	assert_eq(Loader._kept_party.size(), 5, "CONTROL: the whole party is kept")
	GameState.current_world = 2
	_frames("mage")
	assert_eq(Loader._kept_party.size(), Loader.KEPT_PARTY, "a sixth sheet pushes one out")


func test_stopping_the_grind_lets_them_go() -> void:
	AutogrindSystem.is_grinding = true
	var held: WeakRef = weakref(_frames("mage"))
	assert_not_null(held.get_ref(), "CONTROL: kept with no battle holding them")
	AutogrindSystem.grind_stopped.emit({})
	assert_null(held.get_ref(), "freed when the grind stops")


func test_a_memory_warning_lets_them_go_and_keeps_none_until_the_grind_ends() -> void:
	AutogrindSystem.is_grinding = true
	var held: WeakRef = weakref(_frames("mage"))
	assert_not_null(held.get_ref(), "CONTROL: kept")
	var scene = autofree(Scene.new())
	scene.notification(MainLoop.NOTIFICATION_OS_MEMORY_WARNING)
	assert_null(held.get_ref(), "freed on the warning")
	_frames("mage")
	assert_eq(Loader._kept_party.size(), 0, "and not kept again during this grind")
	Loader._on_grind_stopped()
	AutogrindSystem.is_grinding = true
	_frames("mage")
	assert_eq(Loader._kept_party.size(), 1, "the next grind may")
