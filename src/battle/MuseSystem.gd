class_name MuseSystem
extends RefCounted
## Muses v1 slice (DRAFT, #502): a Bard's song is a petition its Muse may answer. OFF unless `enabled` is set.

const DATA_PATH := "res://data/muses.json"

static var enabled: bool = false
## Tests pin the roll here; a negative value means roll for real.
static var forced_roll: float = -1.0
static var _roster: Dictionary = {}


static func roster() -> Dictionary:
	if _roster.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary and parsed.get("muses") is Dictionary:
			_roster = parsed["muses"]
	return _roster


## The live Muse this song petitions, or "" when no live Muse hears it.
static func muse_for_song(ability_id: String) -> String:
	var all := roster()
	for id in all:
		var m = all[id]
		if m is Dictionary and bool(m.get("live", false)) and ability_id in m.get("petitions", []):
			return str(id)
	return ""


static func next_roll() -> float:
	return forced_roll if forced_roll >= 0.0 else randf()


## What the Muse does for this cast: empty when the feature is off, the singer is no Bard, nobody hears it, or the roll misses.
static func answer(caster: Combatant, ability: Dictionary, roll: float) -> Dictionary:
	if not enabled or caster == null or not is_instance_valid(caster) or caster.job_id_key() != "bard":
		return {}
	var muse_id := muse_for_song(str(ability.get("id", "")))
	if muse_id == "":
		return {}
	var m: Dictionary = roster()[muse_id]
	if roll >= float(m.get("answer_chance", 0.0)):
		return {}
	return {"muse": muse_id, "name": str(m.get("name", muse_id)), "status": str(m.get("status", "")), "target": str(m.get("target", "party")),
		"duration": int(m.get("duration", 1)), "line": str(m.get("line", ""))}


## Lays the answer's status on every living member of `party`; returns who received it.
static func apply(ans: Dictionary, party: Array) -> Array:
	var touched: Array = []
	for c in party:
		if c is Combatant and is_instance_valid(c) and c.is_alive:
			c.add_status(str(ans["status"]), int(ans["duration"]))
			touched.append(c)
	return touched
