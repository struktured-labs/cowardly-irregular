extends GutTest

## Regression (#193, second half): after "Autogrind Sessions" became a per-run count, the two rows beside it still read
## AutogrindSystem.session_history, the machine-global file New Game never clears. So a New Game read "Autogrind
## Sessions 0" above "Best Grind 40 battles" and "Time Automated 1h 00m" from another save. Both rows now read
## GameState.autogrind_best / autogrind_seconds, kept by AutogrindSystem.fold_session_into_run, saved with the run
## and reset on New Game. The history file is left alone: AutogrindHistoryScreen browses it across saves.

const RecordsMenuScript := preload("res://src/ui/RecordsMenu.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

var _ag: Dictionary
var _saved_history: Array = []
var _saved_count: int = 0
var _saved_seconds: float = 0.0
var _saved_best: Dictionary = {}


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_saved_history = AutogrindSystem.session_history.duplicate(true)
	_saved_count = GameState.autogrind_sessions
	_saved_seconds = GameState.autogrind_seconds
	_saved_best = GameState.autogrind_best.duplicate()


func after_each() -> void:
	AutogrindSystem.session_history = _saved_history
	GameState.autogrind_sessions = _saved_count
	GameState.autogrind_seconds = _saved_seconds
	GameState.autogrind_best = _saved_best
	AutogrindState.restore(_ag)


func _rows() -> Dictionary:
	var m = RecordsMenuScript.new()
	autofree(m)
	var out := {}
	for r in m._collect_records():
		if r is Array and r.size() >= 3:
			out[str(r[0])] = str(r[1])
	return out


## Another save's grinds, as autogrind_history.json holds them.
func _other_saves_history() -> Array:
	return [{"battles": 40, "total_exp": 9000, "exp_per_min": 1500.0, "duration_sec": 3600.0, "reason": "Manual stop"}]


func test_a_new_game_shows_no_other_saves_best_or_time() -> void:
	AutogrindSystem.session_history = _other_saves_history()
	GameState.autogrind_seconds = 3600.0
	GameState.autogrind_best = {"battles": 40, "total_exp": 9000, "exp_per_min": 1500.0, "reason": "Manual stop"}
	assert_eq(_rows().get("Best Grind", ""), "40 battles · 1500 EXP/min", "CONTROL: before New Game the run's best grind shows")
	GameState.reset_game_state()
	var rows := _rows()
	assert_eq(rows.get("Autogrind Sessions", ""), "0", "SCOPE: a New Game has run no sessions")
	assert_eq(rows.get("Best Grind", ""), "—", "and no best grind, whatever the machine history holds")
	assert_eq(rows.get("Time Automated", ""), "—", "and no time automated")
	assert_eq(AutogrindSystem.session_history.size(), 1, "CONTROL: New Game does not delete the cross-save history")


func test_a_finished_session_fills_both_rows() -> void:
	AutogrindSystem.session_history = _other_saves_history()
	GameState.autogrind_sessions = 0
	GameState.autogrind_seconds = 0.0
	GameState.autogrind_best = {}
	AutogrindSystem._record_session({"battles_completed": 6, "total_exp_gained": 480, "stop_reason": "Max battles reached (6)"},
		{"elapsed_seconds": 125.0, "exp_per_min": 230.4})
	var rows := _rows()
	assert_eq(rows.get("Best Grind", ""), "6 battles · 230 EXP/min", "this run's session, not the 40-battle grind from the history")
	assert_eq(rows.get("Time Automated", ""), "2m 05s", "this run's time, not the history's hour")


func test_an_aborted_start_counts_time_but_is_never_the_best() -> void:
	GameState.autogrind_seconds = 0.0
	GameState.autogrind_best = {}
	AutogrindSystem.fold_session_into_run({"battles": 0, "total_exp": 0, "duration_sec": 4.0, "reason": "Manual stop"})
	assert_true(GameState.autogrind_best.is_empty(), "a start that fought nothing is not a grind")
	assert_almost_eq(GameState.autogrind_seconds, 4.0, 0.001, "but the player did leave it running")
	AutogrindSystem.fold_session_into_run({"battles": 2, "total_exp": 913, "exp_per_min": 48737.4, "duration_sec": 1.1, "reason": "a"})
	AutogrindSystem.fold_session_into_run({"battles": 15, "total_exp": 5539, "exp_per_min": 35676.8, "duration_sec": 9.3, "reason": "b"})
	AutogrindSystem.fold_session_into_run({"battles": 3, "total_exp": 100, "exp_per_min": 99999.0, "duration_sec": 0.1, "reason": "c"})
	assert_eq(int(GameState.autogrind_best.get("battles", 0)), 15, "the most EXP wins, not the fastest rate or the latest")


func test_both_survive_save_and_load_and_old_saves_read_empty() -> void:
	GameState.autogrind_seconds = 77.5
	GameState.autogrind_best = {"battles": 9, "total_exp": 300, "exp_per_min": 232.0, "reason": "Manual stop"}
	var data: Dictionary = GameState.to_dict()
	assert_true(data.has("autogrind_seconds") and data.has("autogrind_best"), "both are written to the save")
	GameState.autogrind_seconds = 0.0
	GameState.autogrind_best = {}
	GameState.from_dict(data)
	assert_almost_eq(GameState.autogrind_seconds, 77.5, 0.001, "time is restored on load")
	assert_eq(int(GameState.autogrind_best.get("battles", 0)), 9, "and so is the best grind")
	data.erase("autogrind_seconds")
	data.erase("autogrind_best")
	GameState.from_dict(data)
	assert_eq(GameState.autogrind_seconds, 0.0, "a save from before this loads no time, not the global history's")
	assert_true(GameState.autogrind_best.is_empty(), "and no best grind")
	data["autogrind_best"] = "junk"
	GameState.from_dict(data)
	assert_true(GameState.autogrind_best.is_empty(), "a best that is not a dictionary loads as none")
