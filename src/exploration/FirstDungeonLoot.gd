extends RefCounted
class_name FirstDungeonLoot

## Early Whispering Cave loot that should beat a Harmonia starter purse (~500g).
## Shops stock the full catalog, but that purse cannot reach steel / chain mail.
## No shop sells relics; Harmonia's hidden lucky_charm is the early relic to beat.
## cowir-story owns the event-chat lines; this module only keys and fires the beat.

const STARTING_GOLD: int = 500
const COMPLAINT_CHEST_ID: String = "cave_f1"
const EVENT_FLAG: String = "event_flag_first_dungeon_loot_beats_shop"
const CHAT_ID: String = "event_chat_first_dungeon_loot"
const EARLY_RELIC_ID: String = "lucky_charm"


static func floor_chests() -> Dictionary:
	return {
		1: [
			{
				"id": COMPLAINT_CHEST_ID,
				"type": "equipment",
				"item": "steel_sword",
				"amount": 1,
				"gold": 0,
				"cell": Vector2i(16, 14),
				"complaint": true,
			},
			{
				"id": "cave_f1_relic",
				"type": "equipment",
				"item": "whisper_charm",
				"amount": 1,
				"gold": 0,
				"cell": Vector2i(8, 4),
			},
		],
		2: [
			{
				"id": "cave_f2",
				"type": "equipment",
				"item": "chain_mail",
				"amount": 1,
				"gold": 0,
				"cell": Vector2i(19, 4),
			},
		],
		3: [
			{"id": "cave_f3", "type": "item", "item": "antidote", "amount": 2, "gold": 0, "cell": Vector2i(18, 5)},
		],
		4: [
			{"id": "cave_f4", "type": "gold", "item": "", "amount": 0, "gold": 150, "cell": Vector2i(12, 1)},
		],
		5: [
			{"id": "cave_f5", "type": "item", "item": "ether", "amount": 1, "gold": 0, "cell": Vector2i(16, 10)},
		],
		7: [
			{
				"id": "cave_annex_relic",
				"type": "equipment",
				"item": "dripstone_bead",
				"amount": 1,
				"gold": 0,
				"cell": Vector2i(14, 8),
			},
		],
	}


static func complaint_spec() -> Dictionary:
	for floor_chests in floor_chests().values():
		for spec in floor_chests:
			if bool(spec.get("complaint", false)):
				return spec
	return {}


static func try_fire_complaint(chat_sys: Object = null) -> bool:
	## True only the first time this save trips the beat. Later opens stay quiet.
	var sys: Object = chat_sys
	if sys == null:
		sys = PartyChatSystem
	if sys == null or not sys.has_method("fire_event_flag"):
		return false
	if _flag_set(sys):
		return false
	if sys.has_method("mark_viewed"):
		sys.mark_viewed(CHAT_ID)  # it plays itself, so it is never NEW in the list and raises no unlock toast
	# Literal so the story-flag / event-chat audits can see the emitter (they scan for the quoted name).
	sys.fire_event_flag("event_flag_first_dungeon_loot_beats_shop")
	return true


static func _flag_set(chat_sys: Object) -> bool:
	var constants: Dictionary = {}
	if "game_state_override" in chat_sys and chat_sys.game_state_override != null:
		var override: Variant = chat_sys.game_state_override
		if override != null and "game_constants" in override and override.game_constants is Dictionary:
			constants = override.game_constants
	elif GameState != null and GameState.game_constants is Dictionary:
		constants = GameState.game_constants
	return bool(constants.get(EVENT_FLAG, false))


static func load_equipment() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
	return parsed if parsed is Dictionary else {}


static func entry(equipment: Dictionary, item_id: String) -> Dictionary:
	for group in ["weapons", "armors", "accessories"]:
		var bucket: Variant = equipment.get(group, {})
		if bucket is Dictionary and bucket.has(item_id) and bucket[item_id] is Dictionary:
			return bucket[item_id]
	return {}


static func cost_of(item: Dictionary) -> int:
	return int(item.get("cost", 0))


static func stat(item: Dictionary, key: String) -> float:
	var mods: Variant = item.get("stat_mods", {})
	if mods is Dictionary:
		return float(mods.get(key, 0))
	return 0.0


static func effect(item: Dictionary, key: String) -> float:
	var fx: Variant = item.get("special_effects", {})
	if fx is Dictionary:
		return float(fx.get(key, 0))
	return 0.0


static func best_affordable_stat(equipment: Dictionary, ids: Array, group: String, stat_key: String, budget: int = STARTING_GOLD) -> float:
	var bucket: Dictionary = equipment.get(group, {}) if equipment.get(group, {}) is Dictionary else {}
	var best: float = 0.0
	var found: bool = false
	for raw_id in ids:
		var item_id := str(raw_id)
		if not bucket.has(item_id):
			continue
		var item: Dictionary = bucket[item_id]
		if cost_of(item) > budget:
			continue
		var value := stat(item, stat_key)
		if not found or value > best:
			best = value
			found = true
	return best if found else 0.0


static func weapon_beats_shop(item_id: String, equipment: Dictionary, shop_ids: Array, budget: int = STARTING_GOLD) -> bool:
	var item := entry(equipment, item_id)
	if item.is_empty():
		return false
	return stat(item, "attack") > best_affordable_stat(equipment, shop_ids, "weapons", "attack", budget)


static func armor_beats_shop(item_id: String, equipment: Dictionary, shop_ids: Array, budget: int = STARTING_GOLD) -> bool:
	var item := entry(equipment, item_id)
	if item.is_empty():
		return false
	return stat(item, "defense") > best_affordable_stat(equipment, shop_ids, "armors", "defense", budget)


static func relic_beats_early_charm(item_id: String, equipment: Dictionary, baseline_id: String = EARLY_RELIC_ID) -> bool:
	var item := entry(equipment, item_id)
	var baseline := entry(equipment, baseline_id)
	if item.is_empty() or baseline.is_empty():
		return false
	var faster: bool = stat(item, "speed") > stat(baseline, "speed")
	var luckier_or_tied: bool = effect(item, "critical_bonus") >= effect(baseline, "critical_bonus")
	return faster and luckier_or_tied
