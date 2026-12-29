extends GutTest

## With AI boss strategy on and a server that failed, timed out or named no real plan, the boss dropped the plan it had
## just announced for a fresh random one and spoke a second line for it. The fallback was rolled anew and came back
## looking like the model's pick.

const FakeBackendScript := preload("res://test/unit/test_llm_fake_backend.gd")
const HELD := "the_plan_in_place"

var _svc = null
var _dlg = null
var _be: FakeBackendScript.FakeBackend = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true
var _orig_state: int = 0
var _taunts: Array = []


func before_each() -> void:
	_svc = get_tree().root.get_node_or_null("LLMService")
	_dlg = get_tree().root.get_node_or_null("BossDialogue")
	assert_not_null(_svc, "CONTROL: LLMService autoload must exist")
	assert_not_null(_dlg, "CONTROL: BossDialogue autoload must exist")
	_orig_enabled = _svc.llm_enabled
	_orig_backends = _svc._backends.duplicate()
	_orig_active = _svc._active_backend
	_svc.llm_enabled = true
	_svc.cancel_all("boss-pick fixture isolation")
	_be = FakeBackendScript.FakeBackend.new()
	_svc.add_child(_be)
	_svc._backends.clear()
	_svc._backends.append(_be)
	_be.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _be
	_orig_state = BattleManager.current_state
	BattleManager.current_state = BattleManager.BattleState.PLAYER_SELECTING
	_taunts.clear()
	BattleManager.boss_taunt.connect(_on_taunt)


func after_each() -> void:
	BattleManager.boss_taunt.disconnect(_on_taunt)
	BattleManager.current_state = _orig_state
	_svc.cancel_all("boss-pick fixture teardown")
	_be.request_finished.disconnect(_svc._on_backend_finished)
	_svc.remove_child(_be)
	_be.free()
	_svc._backends.clear()
	_svc._backends.append_array(_orig_backends)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled


func _on_taunt(_boss, line) -> void:
	_taunts.append(str(line))


## Asks for Pyrroth's plan while HELD is in place, and returns the plan the boss ends up with.
func _plan_after_asking() -> String:
	var boss := Combatant.new()
	autofree(boss)
	boss.combatant_name = "Pyrroth"
	boss.is_alive = true
	boss.max_hp = 100
	boss.current_hp = 100
	boss.set_meta("llm_intent", HELD)
	var before: int = _be.submit_count
	await BattleManager._refine_boss_intent_async(boss, "pyrroth", 1, _dlg)
	assert_eq(_be.submit_count, before + 1, "CONTROL: the model was really asked")
	return str(boss.get_meta("llm_intent"))


func test_a_failed_request_changes_nothing() -> void:
	_be.prime_next_error("request timed out")
	assert_eq(await _plan_after_asking(), HELD)
	assert_eq(_taunts, [], "and the boss does not speak a second time")


func test_an_answer_that_names_no_real_plan_changes_nothing() -> void:
	for reply in ["I am a teapot", '{"intent_id": "summon_the_moon", "reason": "r", "taunt": "t"}']:
		_be.prime_next(reply)
		assert_eq(await _plan_after_asking(), HELD, reply)
	assert_eq(_taunts, [])


## CONTROL: a real pick still takes over, or the two arms above would pass with the feature dead.
func test_a_real_pick_still_takes_over() -> void:
	_be.prime_next('{"intent_id": "guard_scales", "reason": "r", "taunt": "Closer."}')
	assert_eq(await _plan_after_asking(), "guard_scales")
	assert_eq(_taunts.size(), 1)
