class_name CompanionAsk
extends RefCounted
## "Ask <companion>" topics, logic only (the screen is CompanionAskMenu). Spawns, drops and the objective are generated from game data; flavor pools may be missing.
# TODO(engine lane): scope is W1 join through W4 pre-flip; flip / boss / rejoin / W5 voices hook in here.

const TOPIC_WHERE_NEXT := "where_next"
const TOPIC_THIS_AREA := "this_area"
const TOPIC_ENEMIES := "enemies"
const TOPIC_RULES_TIPS := "rules_tips"
const TOPIC_ABOUT_YOU := "about_you"

const TOPIC_LABELS := {
	TOPIC_WHERE_NEXT: "Where next?",
	TOPIC_THIS_AREA: "This area",
	TOPIC_ENEMIES: "Enemies here",
	TOPIC_RULES_TIPS: "Rules tips",
	TOPIC_ABOUT_YOU: "About you",
}
const TOPIC_ORDER := [TOPIC_WHERE_NEXT, TOPIC_THIS_AREA, TOPIC_ENEMIES, TOPIC_RULES_TIPS, TOPIC_ABOUT_YOU]

## Spoken when an authored pool is missing or empty; placeholders like the pools themselves.
## They are HIS words, so he names himself with {self}, his titled name, never {name}: struktured's naming rule.
const FALLBACKS := {
	"greet": "You may ask {self} one thing.",
	"objective_prefix": "The next step:",
	"area_prefix": "{self} knows this place.",
	"enemy_prefix": "{self} has counted them.",
	"rules_tips": "Rules are read top to bottom. The first match wins.",
	"idle_barks": "{self} is fine. Carry on.",
	"scout_intro": "{self} smells spawns.",
	"lore_wrong": "I am {full_title}. The rest is detail.",
}
const NO_OBJECTIVE := "Nothing is on the list. I arranged that."
const NO_SPAWNS := "Nothing spawns here. I checked from behind something sturdy."
const NO_ENEMIES := "There is nobody here to gossip about."

## How many species one answer names before it stops; the box is small.
const MAX_SPECIES := 4
## The menu tip (context "brief") names this many and counts the rest, so no answer outgrows a corner.
const BRIEF_NAMES := 2
const MAX_DROPS := 2

const ENEMY_POOLS_PATH := "res://data/enemy_pools.json"
const MONSTERS_PATH := "res://data/monsters.json"
const ITEMS_PATH := "res://data/items.json"
const JOBS_PATH := "res://data/jobs.json"

static var _json_cache: Dictionary = {}


## True once the companion walks with the party; every Ask surface and bark asks this.
static func is_available() -> bool:
	return GameState != null and GameState.is_story_flag_set(CompanionData.FLAG_WITH_PARTY)


## Keys left out are read live: map_id, world, area_name, pool, objective, party_jobs, lines/monsters/items/jobs (data), rng.
static func get_topics(context: Dictionary = {}) -> Array:
	var ctx := _resolved(context)
	var topics: Array = []
	for id in TOPIC_ORDER:
		var answer := ""
		match id:
			TOPIC_WHERE_NEXT:
				answer = _answer_where_next(ctx)
			TOPIC_THIS_AREA:
				answer = _answer_this_area(ctx)
			TOPIC_ENEMIES:
				answer = _answer_enemies(ctx)
			TOPIC_RULES_TIPS:
				answer = _answer_rules_tips(ctx)
			TOPIC_ABOUT_YOU:
				answer = _answer_about_you(ctx)
		answer = CompanionData.format_line(answer).strip_edges()
		if answer == "":
			answer = CompanionData.format_line(str(FALLBACKS["greet"]))
		topics.append({"id": id, "label": str(TOPIC_LABELS[id]), "answer": answer})
	return topics


## What he opens with when the picker appears.
static func greeting(context: Dictionary = {}) -> String:
	var ctx := _resolved(context, false)
	return CompanionData.format_line(pick_line(ctx["lines"], "greet", ctx["rng"]))


## The scout line for an area: an intro from the pool plus the generated spawn list ("" when nothing spawns).
static func scout_line(context: Dictionary = {}) -> String:
	var ctx := _resolved(context, false)
	var names := _species_names(ctx)
	if names.is_empty():
		return ""
	return CompanionData.format_line("%s %s." % [pick_line(ctx["lines"], "scout_intro", ctx["rng"]), _join_names(names)])


## One line from an authored pool, or that pool's fallback. `world` picks inside a per-world pool.
static func pick_line(lines: Dictionary, pool: String, rng: RandomNumberGenerator = null, world: int = 0) -> String:
	var raw: Variant = lines.get(pool, null)
	if raw is Dictionary:
		raw = (raw as Dictionary).get(str(world), null)
	var usable: Array = []
	if raw is Array:
		for entry in raw:
			if entry is String and (entry as String).strip_edges() != "":
				usable.append(entry)
	if usable.is_empty():
		return str(FALLBACKS.get(pool, FALLBACKS["greet"]))
	var at: int = rng.randi_range(0, usable.size() - 1) if rng != null else 0
	return str(usable[at])


## The authored pools, or {} when the file is missing or malformed.
static func load_lines(path: String = CompanionData.LINES_PATH) -> Dictionary:
	return _read_dict(path)


## The objective the Quest Log names as "Next", else the tracker's banner line.
static func active_objective() -> String:
	var text := ""
	var quest_log := QuestLog.new()
	if quest_log.has_method("_find_active_objective_text"):
		text = str(quest_log.call("_find_active_objective_text"))
	quest_log.free()
	if text != "":
		return text
	var tracker := QuestTracker.new()
	if tracker.has_method("_entry_reached"):
		for entry in QuestTracker.OBJECTIVES:
			if bool(tracker.call("_entry_reached", entry)):
				text = str((entry as Dictionary).get("text", ""))
	tracker.free()
	return text


## `full` false skips the objective and party reads, which only the topic list needs.
static func _resolved(context: Dictionary, full: bool = true) -> Dictionary:
	var ctx := context.duplicate()
	if not (ctx.get("lines") is Dictionary):
		ctx["lines"] = load_lines()
	for pair in [["monsters", MONSTERS_PATH], ["items", ITEMS_PATH], ["jobs", JOBS_PATH]]:
		if not (ctx.get(pair[0]) is Dictionary):
			ctx[pair[0]] = _read_dict(str(pair[1]))
	if not (ctx.get("rng") is RandomNumberGenerator):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		ctx["rng"] = rng
	if not ctx.has("map_id"):
		ctx["map_id"] = str(MapSystem.current_map_id) if MapSystem != null else ""
	ctx["map_id"] = str(ctx["map_id"])
	if not ctx.has("world"):
		ctx["world"] = int(GameState.current_world) if GameState != null else 1
	if not ctx.has("area_name"):
		ctx["area_name"] = SaveSystem.location_display_name(ctx["map_id"]) if ctx["map_id"] != "" else ""
	if not (ctx.get("pool") is Array):
		ctx["pool"] = _live_pool(ctx["map_id"], context.has("map_id"))
	if full and not ctx.has("objective"):
		ctx["objective"] = active_objective()
	if full and not (ctx.get("party_jobs") is Array):
		ctx["party_jobs"] = _live_party_jobs()
	return ctx


## The pool the encounter system is spawning from; a caller that names a map gets that map's authored pool.
static func _live_pool(map_id: String, map_was_given: bool) -> Array:
	if map_was_given:
		var pools := _read_dict(ENEMY_POOLS_PATH)
		var authored: Variant = pools.get(map_id, [])
		return (authored as Array).duplicate() if authored is Array else []
	var out: Array = []
	if EncounterSystem != null:
		for id in EncounterSystem.current_enemy_pool:
			out.append(str(id))
	return out


static func _live_party_jobs() -> Array:
	var out: Array = []
	if GameState == null or not ("player_party" in GameState):
		return out
	for member in GameState.player_party:
		if not (member is Dictionary):
			continue
		var id := str((member as Dictionary).get("job_id", ""))
		var job: Variant = (member as Dictionary).get("job", null)
		if id == "" and job is Dictionary:
			id = str((job as Dictionary).get("id", ""))
		if id != "" and not out.has(id):
			out.append(id)
	return out


## Job ids of live party members (Combatants), for callers that hold the party.
static func jobs_of(party: Array) -> Array:
	var out: Array = []
	for member in party:
		if member == null or not is_instance_valid(member) or not ("job" in member):
			continue
		var job: Variant = member.job
		var id := str((job as Dictionary).get("id", "")) if job is Dictionary else ""
		if id != "" and not out.has(id):
			out.append(id)
	return out


static func _answer_where_next(ctx: Dictionary) -> String:
	var objective := str(ctx.get("objective", "")).strip_edges()
	if objective == "":
		return NO_OBJECTIVE
	return join_prefix(_opener(ctx, "objective_prefix"), objective.trim_suffix(".") + ".")


static func _answer_this_area(ctx: Dictionary) -> String:
	var prefix := _opener(ctx, "area_prefix")
	var area := "" if bool(ctx.get("bare", false)) else str(ctx.get("area_name", "")).strip_edges()
	var head := prefix.strip_edges()
	if area != "":
		# "It is called " / "Behold, " run straight into the name; a whole sentence gets its own.
		head = join_prefix(prefix, area + ".") if _ends_mid_sentence(prefix) else join_prefix(prefix, "This is %s." % area)
	elif _ends_mid_sentence(prefix):
		head = prefix.strip_edges().trim_suffix(",") + "."
	var parts: Array = [] if head == "" else [head]
	var names := _species_names(ctx)
	parts.append(NO_SPAWNS if names.is_empty() else "What spawns here: %s." % _join_brief(names, ctx))
	return " ".join(parts)


static func _answer_enemies(ctx: Dictionary) -> String:
	var facts: Array = []
	var ids := _species_ids(ctx)
	var cap: int = BRIEF_NAMES if bool(ctx.get("brief", false)) else MAX_SPECIES
	for id in ids:
		if facts.size() >= cap:
			break
		facts.append(_species_fact(id, ctx))
	if facts.is_empty():
		return NO_ENEMIES
	if bool(ctx.get("brief", false)) and ids.size() > cap:
		facts.append(_more_kinds(ids.size() - cap))
	return join_prefix(_opener(ctx, "enemy_prefix"), " ".join(facts))


## His flavour opener for an answer, or nothing when the context asks for the bare fact.
static func _opener(ctx: Dictionary, pool: String) -> String:
	return "" if bool(ctx.get("bare", false)) else pick_line(ctx["lines"], pool, ctx["rng"])


static func _answer_rules_tips(ctx: Dictionary) -> String:
	var tip := pick_line(ctx["lines"], "rules_tips", ctx["rng"])
	var generated := _job_tip(ctx)
	return tip if generated == "" else "%s %s" % [tip, generated]


static func _answer_about_you(ctx: Dictionary) -> String:
	return pick_line(ctx["lines"], "lore_wrong", ctx["rng"], int(ctx.get("world", 1)))


## One generated fact from the party's own jobs: the 0-AP free move, read from jobs.json.
static func _job_tip(ctx: Dictionary) -> String:
	var jobs: Dictionary = ctx["jobs"]
	var known: Array = []
	for id in ctx["party_jobs"]:
		var job: Variant = jobs.get(str(id), null)
		if not (job is Dictionary):
			continue
		var free_move: Variant = (job as Dictionary).get("free_move", null)
		var label := str((free_move as Dictionary).get("label", "")) if free_move is Dictionary else ""
		if label != "":
			known.append("%s: %s" % [str((job as Dictionary).get("name", id)), label])
	if known.is_empty():
		return ""
	var rng: RandomNumberGenerator = ctx["rng"]
	return "Costs no AP, so it suits a last rule. %s." % str(known[rng.randi_range(0, known.size() - 1)])


## Catalog species in the pool, level marks stripped, first seen first, no repeats.
static func _species_ids(ctx: Dictionary) -> Array:
	var out: Array = []
	for raw in ctx["pool"]:
		var id := _base_id(str(raw))
		if id != "" and not out.has(id):
			out.append(id)
	return out


static func _species_names(ctx: Dictionary) -> Array:
	var out: Array = []
	for id in _species_ids(ctx):
		var shown := _monster_name(id, ctx["monsters"])
		if not out.has(shown):
			out.append(shown)
	return out


## "slime@3" asks for a level-3 slime; the catalog species is the part before the mark.
static func _base_id(spawn_id: String) -> String:
	return str(EncounterSystem.spawn_base_id(spawn_id)) if EncounterSystem != null else spawn_id


static func _monster_name(id: String, monsters: Dictionary) -> String:
	var row: Variant = monsters.get(id, null)
	var fallback := id.replace("_", " ").capitalize()
	return str((row as Dictionary).get("name", fallback)) if row is Dictionary else fallback


static func _species_fact(id: String, ctx: Dictionary) -> String:
	var monsters: Dictionary = ctx["monsters"]
	var shown := _monster_name(id, monsters)
	var row: Variant = monsters.get(id, null)
	if not (row is Dictionary):
		return "%s: no record." % shown
	var bits: Array = []
	var weak: Variant = (row as Dictionary).get("weaknesses", [])
	if weak is Array and not (weak as Array).is_empty():
		var words: Array = []
		for w in weak:
			words.append(str(w))
		bits.append("weak to %s" % _join_names(words))
	var drops := _notable_drops(row as Dictionary, ctx["items"])
	if not drops.is_empty():
		bits.append("drops %s" % _join_names(drops))
	if bits.is_empty():
		return "%s: no weakness, no drops." % shown
	return "%s: %s." % [shown, "; ".join(bits)]


## The likeliest drops first, as "Potion (30%)".
static func _notable_drops(row: Dictionary, items: Dictionary) -> Array:
	var table: Variant = row.get("drop_table", [])
	var rows: Array = []
	if table is Array:
		for entry in table:
			if entry is Dictionary and str((entry as Dictionary).get("item", "")) != "":
				rows.append(entry)
	rows.sort_custom(func(a, b): return float(a.get("chance", 0.0)) > float(b.get("chance", 0.0)))
	var out: Array = []
	for entry in rows:
		if out.size() >= MAX_DROPS:
			break
		var item_id := str(entry.get("item", ""))
		var item: Variant = items.get(item_id, null)
		var item_name := str((item as Dictionary).get("name", item_id)) if item is Dictionary else item_id.replace("_", " ").capitalize()
		out.append("%s (%d%%)" % [item_name, int(round(float(entry.get("chance", 0.0)) * 100.0))])
	return out


## Joins an authored lead-in to a generated fact as one clean sentence: one space, and when the
## lead-in stops mid-sentence ("...we must ", "We ") an imperative fact's verb is lowercased
## ("We speak with Elder Theron"), while a proper noun ("Elder Theron awaits") keeps its capital.
static func join_prefix(prefix: String, fact: String) -> String:
	var p := prefix.strip_edges()
	var f := fact.strip_edges()
	if p == "":
		return _squash_spaces(f)
	if f == "":
		return _squash_spaces(p)
	if _ends_mid_sentence(p):
		var words := f.split(" ", false)
		var first: String = words[0]
		var next: String = words[1] if words.size() > 1 else ""
		var verb_like := first.length() > 1 and first.substr(0, 1) == first.substr(0, 1).to_upper() and first.substr(1) == first.substr(1).to_lower()
		var next_is_name := next != "" and next.substr(0, 1) != next.substr(0, 1).to_lower()
		if verb_like and next != "" and not next_is_name:
			f = first.substr(0, 1).to_lower() + f.substr(1)
	return _squash_spaces(p + " " + f)


static func _ends_mid_sentence(prefix: String) -> bool:
	var p := prefix.strip_edges()
	return p != "" and not (p.right(1) in [".", "!", "?", ":", ";"])


static func _squash_spaces(text: String) -> String:
	var out := text
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out


## In a brief answer, the first BRIEF_NAMES names and a count of the rest; one left over is named, not counted.
static func _join_brief(names: Array, ctx: Dictionary) -> String:
	if not bool(ctx.get("brief", false)):
		return _join_names(names)
	var shown: Array = names if names.size() <= BRIEF_NAMES + 1 else names.slice(0, BRIEF_NAMES)
	var tail := "%d more" % (names.size() - BRIEF_NAMES) if shown.size() < names.size() else ""
	if tail == "":
		if shown.size() < 2:
			return _join_names(shown)
		tail = str(shown[shown.size() - 1])
		shown = shown.slice(0, shown.size() - 1)
	return "%s and %s" % [_join_names(shown), tail]


static func _more_kinds(n: int) -> String:
	return "And %d more kind%s." % [n, "" if n == 1 else "s"]


static func _join_names(names: Array) -> String:
	var words: Array = []
	for n in names:
		words.append(str(n))
	return ", ".join(words)


static func _read_dict(path: String) -> Dictionary:
	if _json_cache.has(path):
		return _json_cache[path]
	var out: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			out = parsed
		else:
			push_warning("[CompanionAsk] %s is not a JSON object; its lines fall back to defaults" % path)
	_json_cache[path] = out
	return out
