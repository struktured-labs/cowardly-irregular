extends GutTest

## LLMService runs one request at a time. A battle's party lines and boss-intent asks outlived the fight: their replies
## were dropped on arrival, but the requests kept the slot until the 6 s client timeout, so an NPC spoken to right
## after a battle queued behind them and could time out into its scripted line. end_battle now cancels the asks whose
## replies cannot land (free-text and authored-line choice alike); a victory line keeps its request until the next battle starts.
## The gloat outlives end_battle, so it carries its own token, cancelled when its scripted line speaks at GLOAT_WAIT_SEC.

const FakeBackendScript := preload("res://test/unit/test_llm_fake_backend.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const BossIntentContextScript := preload("res://src/battle/BossIntentContext.gd")
const FALLBACK: Dictionary = {"line": "FALLBACK"}
const SCHEMA: Dictionary = {"line": "String"}
## Well under CLIENT_TIMEOUT_SEC, so a release inside it is the token and not the timeout.
const QUICK_MS: int = 1000

var _svc = null
var _be: FakeBackendScript.FakeBackend = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true
var _results: Dictionary = {}
var _bm_guard = BattleStateGuard.new()


func before_each() -> void:
	_results = {}
	_bm_guard.snapshot()
	_svc = get_tree().root.get_node_or_null("LLMService")
	assert_not_null(_svc, "CONTROL: LLMService autoload must exist")
	if _svc == null:
		return
	_orig_enabled = _svc.llm_enabled
	_orig_backends = _svc._backends.duplicate()
	_orig_active = _svc._active_backend
	_svc.llm_enabled = true
	_svc.cancel_all("finished-battle fixture isolation")
	_be = FakeBackendScript.FakeBackend.new()
	_be.name = "FinishedBattleFakeBE"
	_svc.add_child(_be)
	_svc._backends.clear()
	_svc._backends.append(_be)
	_be.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _be
	_be.hang()


func after_each() -> void:
	if _svc != null:
		_svc.cancel_all("finished-battle fixture teardown")
		if _be and is_instance_valid(_be):
			_be.request_finished.disconnect(_svc._on_backend_finished)
			_svc.remove_child(_be)
			_be.free()
		_svc._backends.clear()
		_svc._backends.append_array(_orig_backends)
		_svc._active_backend = _orig_active
		_svc.llm_enabled = _orig_enabled
	_bm_guard.restore()


## Writes into the dict of the arm that asked: a request a teardown resolves late must not answer the next arm.
func _ask(key: String, event_kind: String) -> void:
	var into: Dictionary = _results
	var opts := {_svc.CANCEL_TOKEN: BattleManager._llm_token_for(event_kind, true)}
	into[key] = await _svc.complete_json("prompt " + key, SCHEMA, FALLBACK, opts)


func _frames_until(cond: Callable, max_ms: int = 2000) -> int:
	var t0: int = Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < max_ms:
		await get_tree().process_frame
	return Time.get_ticks_msec() - t0


## The real end_battle, shaped like test_over_levelling_pays_less_regression's win: one hero, one fallen foe, payout deferred.
func _end_a_won_battle() -> void:
	var hero := Combatant.new()
	hero.combatant_name = "Fighter"
	hero.is_alive = true
	add_child_autofree(hero)
	var foe := Combatant.new()
	foe.combatant_name = "goblin"
	foe.max_hp = 10
	foe.current_hp = 0
	foe.is_alive = false
	foe.set_meta("monster_type", "goblin")
	add_child_autofree(foe)
	var party: Array[Combatant] = [hero]
	var foes: Array[Combatant] = [foe]
	var everyone: Array[Combatant] = [hero, foe]
	BattleManager.player_party = party
	BattleManager.enemy_party = foes
	BattleManager.all_combatants = everyone
	BattleManager.defer_victory_payout = true
	BattleManager.end_battle(true)
	BattleManager.defer_victory_payout = false


func test_without_a_release_a_battle_ask_keeps_the_queue() -> void:
	_ask("a", "big_hit")
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	await _frames_until(func() -> bool: return _results.has("a"), 400)
	assert_false(_results.has("a"), "CONTROL: a battle ask on a hung backend waits, so the arms below measure the release")
	assert_ne(_svc._inflight_id, "", "CONTROL: and holds the one slot")


func test_end_battle_frees_a_live_ask_and_the_npc_behind_it_runs() -> void:
	_ask("line", "big_hit")
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	var into: Dictionary = _results
	var npc := func() -> void: into["npc"] = await _svc.complete_json("prompt npc", SCHEMA, FALLBACK, {})
	npc.call()
	await get_tree().process_frame
	assert_false(_be.prompt_history.has("prompt npc"), "PRECONDITION: the NPC's request waits behind the battle's")
	_end_a_won_battle()
	var waited: int = await _frames_until(func() -> bool: return _be.prompt_history.has("prompt npc"))
	assert_eq(_results.get("line"), FALLBACK, "the battle's line is answered with its fallback")
	assert_true(_be.prompt_history.has("prompt npc"), "the NPC's request is sent once the battle ends")
	assert_lt(waited, QUICK_MS, "at once, not after the 6 s client timeout (%d ms)" % waited)


func test_a_victory_ask_outlives_end_battle_until_the_next_battle() -> void:
	_ask("victory", "victory")
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	_end_a_won_battle()
	await _frames_until(func() -> bool: return _results.has("victory"), 400)
	assert_false(_results.has("victory"), "a victory line may still speak after end_battle, so its request is kept")
	BattleManager._release_llm_asks(false)
	var waited: int = await _frames_until(func() -> bool: return _results.has("victory"))
	assert_eq(_results.get("victory"), FALLBACK, "the next battle's release answers it")
	assert_lt(waited, QUICK_MS, "at once (%d ms)" % waited)


func test_end_battle_frees_an_authored_line_choice() -> void:
	var into: Dictionary = _results
	var labels: Array[String] = ["1", "2"]
	var opts := {"cache": false, _svc.CANCEL_TOKEN: BattleManager._llm_token_for("big_hit", true)}
	var ask := func() -> void: into["choice"] = await _svc.choose("prompt choice", labels, "1", opts)
	ask.call()
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	assert_ne(_svc._inflight_id, "", "PRECONDITION: the choice ask holds the slot")
	_end_a_won_battle()
	var waited: int = await _frames_until(func() -> bool: return _results.has("choice"))
	assert_eq(_results.get("choice"), "1", "choose() honours the battle token and answers with its fallback")
	assert_lt(waited, QUICK_MS, "at once (%d ms)" % waited)


func test_a_late_gloat_frees_the_slot_once_its_scripted_line_speaks() -> void:
	var said: Array = []
	var hear := func(text: String, _victory: bool) -> void: said.append(text)
	BattleManager.boss_gloat_line.connect(hear)
	BattleManager._produce_boss_gloat_async("prompt gloat", "SCRIPTED GLOAT", true)
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	assert_ne(_svc._inflight_id, "", "PRECONDITION: the gloat's ask holds the slot on a hung backend")
	var waited: int = await _frames_until(func() -> bool: return _svc._inflight_id == "", 4000)
	BattleManager.boss_gloat_line.disconnect(hear)
	assert_eq(said, ["SCRIPTED GLOAT"], "CONTROL: the scripted line spoke at the gloat's own deadline")
	assert_eq(_svc._inflight_id, "", "and the late ask let the slot go with it")
	var budget: int = int(BattleManager.GLOAT_WAIT_SEC * 1000.0) + QUICK_MS
	assert_lt(waited, budget, "at the %d ms gloat deadline, not the 6 s client timeout (%d ms)" % [int(BattleManager.GLOAT_WAIT_SEC * 1000.0), waited])


func test_a_boss_intent_ask_honours_the_token_it_is_given() -> void:
	var dlg: Node = get_tree().root.get_node_or_null("BossDialogue")
	assert_not_null(dlg, "CONTROL: BossDialogue autoload must exist")
	var ctx = BossIntentContextScript.new()
	ctx.boss_id = "chancellor_mordaine"
	ctx.phase = 1
	ctx.available_intents = ["turtle"]
	var token := {"cancelled": false}
	var into: Dictionary = _results
	var ask := func() -> void: into["intent"] = await dlg.pick_intent_async(ctx, {_svc.CANCEL_TOKEN: token})
	ask.call()
	await _frames_until(func() -> bool: return _svc._inflight_id != "")
	assert_ne(_svc._inflight_id, "", "PRECONDITION: the boss's ask reached the queue")
	token["cancelled"] = true
	var waited: int = await _frames_until(func() -> bool: return _results.has("intent"))
	assert_true(_results.has("intent"), "pick_intent_async hands its opts to the request, so the token answers it")
	assert_lt(waited, QUICK_MS, "at once (%d ms)" % waited)
	assert_eq(_svc._inflight_id, "", "and the slot is free")


func test_every_battle_ask_carries_a_token_and_both_ends_release_them() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_gt(src.length(), 0, "CONTROL: read BattleManager.gd")
	var calls := 0
	var at := src.find("await llm.complete_json(")
	while at != -1:
		calls += 1
		var close := src.find("\n\t)", at)
		assert_true(src.substr(at, close - at).contains("_llm_token_for("), "a complete_json ask at offset %d carries no battle token" % at)
		at = src.find("await llm.complete_json(", at + 1)
	assert_gt(calls, 0, "CONTROL: the party-line ask was found")
	var chose := src.find("await llm.choose(")
	assert_ne(chose, -1, "CONTROL: the authored-line choice ask was found")
	assert_true(src.substr(chose, src.find("\n", chose) - chose).contains("_llm_token_for("), "the authored-line choice ask carries a battle token")
	assert_true(src.contains("boss_dlg.pick_intent_async(ctx, {\"cancel_token\": _llm_token_for("), "the boss-intent ask carries a battle token")
	var end_at := src.find("func end_battle(")
	assert_true(src.substr(end_at, src.find("\nfunc ", end_at + 1) - end_at).contains("_release_llm_asks(true)"), "end_battle releases the live asks")
	var start_at := src.find("func start_battle(")
	assert_true(src.substr(start_at, src.find("\nfunc ", start_at + 1) - start_at).contains("_release_llm_asks(false)"), "start_battle releases every ask of the last battle")
