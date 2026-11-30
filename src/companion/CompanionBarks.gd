class_name CompanionBarks
extends RefCounted
## Unprompted companion lines: a scout report on first entry to an area, or now and then an idle bark. Non-modal; the caller shows the returned line as a toast.
# TODO(engine lane): persist heard_areas() in GameState.companion.scout_heard (and ask_heard) and call restore_heard() on load / reset() on New Game.

const COOLDOWN_SEC := 90.0
## Share of first entries to a place with no spawns that get an idle bark.
const IDLE_CHANCE := 0.35
const TOAST_COLOR := Color(1.0, 0.78, 0.4)
const TOAST_HOLD_SEC := 3.5

## Injectable for tests: the dice, and a clock returning seconds.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0

var _heard: Dictionary = {}
var _last_bark_sec: float = -INF


func _init() -> void:
	rng.randomize()


## The line to toast for entering `map_id`, or "" for silence. `context` is CompanionAsk's (omitted keys are read live).
func on_area_entered(map_id: String, context: Dictionary = {}) -> String:
	if map_id == "" or not CompanionAsk.is_available():
		return ""
	var ctx := context.duplicate()
	ctx["rng"] = rng
	if not ctx.has("map_id") and context.has("pool"):
		ctx["map_id"] = map_id
	var key := area_key(map_id, ctx)
	if _heard.has(key):
		return ""
	var now: float = float(clock.call())
	if now - _last_bark_sec < COOLDOWN_SEC:
		return ""
	_heard[key] = true
	var line := CompanionAsk.scout_line(ctx)
	if line == "":
		if rng.randf() >= IDLE_CHANCE:
			return ""
		line = CompanionData.format_line(CompanionAsk.pick_line(_lines(ctx), "idle_barks", rng))
	_last_bark_sec = now
	return "%s: %s" % [CompanionData.DISPLAY_NAME, line]


## One entry per map AND what spawns there, so a cave floor with new monsters earns a new report.
static func area_key(map_id: String, context: Dictionary = {}) -> String:
	var pool: Variant = context.get("pool", null)
	if not (pool is Array):
		pool = CompanionAsk._live_pool(map_id, false)
	var species: Array = CompanionAsk._species_ids({"pool": pool})
	species.sort()
	return "%s|%s" % [map_id, ",".join(PackedStringArray(species))]


func heard_areas() -> Array:
	return _heard.keys()


func restore_heard(keys: Array) -> void:
	_heard.clear()
	for key in keys:
		_heard[str(key)] = true


func reset() -> void:
	_heard.clear()
	_last_bark_sec = -INF


func _lines(ctx: Dictionary) -> Dictionary:
	var given: Variant = ctx.get("lines", null)
	return given if given is Dictionary else CompanionAsk.load_lines()
