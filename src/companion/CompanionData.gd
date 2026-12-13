class_name CompanionData
extends RefCounted
## Single source of truth for the field companion's identity.
## FINAL NAME (struktured, 2026-11-30): Prince Snary.
## (Earlier working names: Cinderhorn, Grand Duke Giblet.)
## Rename here only; every UI string and line pool reads these constants
## (tokens: {name}/{short} = Snary, {self} = Prince Snary; see format_line()).

## Stable id: rules, saves and sprites key off this, never the display name.
const ID := "prince_snary"
## Naming rule (struktured): narration, UI, speaker tags and other
## characters call him DISPLAY_NAME ("Snary"). His OWN lines always call
## himself SELF_NAME ("Prince Snary") -- use the {self} token there.
const DISPLAY_NAME := "Snary"
const SELF_NAME := "Prince Snary"
const SHORT_NAME := DISPLAY_NAME  # legacy alias, same as DISPLAY_NAME
const FULL_TITLE := "Prince Snary, Last Ember of the Sky Lords"
const REAL_NAME := "goblin (2)"  # W4 readout label: cowir-story proposal, NEEDS struktured ruling (alts encounter_guide_tmp, unnamed_ally_01)
const PRONOUN_SUBJECT := "he"

## Story flags (see docs/design/companion-engine-needs.md section 7)
const FLAG_JOIN_COMPLETE := "cutscene_flag_world1_companion_join_complete"
const FLAG_WITH_PARTY := "companion_with_party"
const FLAG_ARC_SKIPPED := "companion_arc_skipped"
## Old save in W2-W4 with no join yet: the late-join scene (not authored yet) reads this.
const FLAG_LATE_JOIN_PENDING := "companion_late_join_pending"
const JOIN_CUTSCENE_ID := "world1_companion_join"
const JOIN_CUTSCENE_PATH := "res://data/cutscenes/world1_companion_join.json"
## A join file carrying this key is an engine stub, not the authored scene: the gate will not play it.
const PLACEHOLDER_KEY := "_placeholder"

## The battle guest is engine-complete and unit-tested, but BattleScene has no sprite, HP row or
## target cursor for a sixth player-side combatant yet. Off until that is built and seen on screen.
const ENABLE_BATTLE_GUEST := false
const MAX_HP := 9
const MAX_MP := 20
const KIT: Array[String] = ["ember_cough", "cower", "slash", "steal"]
const STATES: Array[String] = ["absent", "with_party", "hostile", "rejoined"]

## His own walk sheet lives outside the roaming-monster root: that root is loaded by monster id, and he has none.
const SPRITE_OVERWORLD := "res://assets/sprites/companion/prince_snary_overworld.png"
const SPRITE_OVERWORLD_FALLBACK_ID := "goblin"
const SPRITE_BATTLE := "res://assets/sprites/monsters/prince_snary.png"
const PORTRAIT := "res://assets/sprites/portraits/prince_snary.png"
const LINES_PATH := "res://data/companion_lines.json"

## The stand-in walk sheet when his own is missing: the goblin's, at the path the manifest declares for it.
static func overworld_fallback_sheet() -> String:
	return HybridSpriteLoader.overworld_sheet_path("overworld_monster_sheets", SPRITE_OVERWORLD_FALLBACK_ID)


static func ask_label() -> String:
	return "Ask %s" % DISPLAY_NAME

## Replace {name}/{full_title}/{real_name} tokens in authored text.
static func format_line(text: String) -> String:
	return text.replace("{self}", SELF_NAME).replace("{short}", SHORT_NAME).replace("{name}", DISPLAY_NAME).replace("{full_title}", FULL_TITLE).replace("{real_name}", REAL_NAME)


## The GameState.companion block of a save that has never met him.
static func default_state() -> Dictionary:
	return {
		"state": "absent",
		"faction": "enemy",
		"faction_override": "",
		"script": {},
		"rules_snapshot": {},
		"snapshot_meta": {},
		"scout_heard": {},
		"ask_heard": {},
	}


## A loaded block, typed and with every key present. Anything missing or malformed takes its default.
static func sanitize_state(raw: Variant) -> Dictionary:
	var out: Dictionary = default_state()
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw
	var state: String = str(src.get("state", "absent"))
	out["state"] = state if STATES.has(state) else "absent"
	var faction: String = str(src.get("faction", "enemy"))
	out["faction"] = faction if faction in ["enemy", "unspecified"] else "enemy"
	out["faction_override"] = "party" if str(src.get("faction_override", "")) == "party" else ""
	for key in ["script", "rules_snapshot", "snapshot_meta"]:
		if src.get(key) is Dictionary:
			out[key] = (src[key] as Dictionary).duplicate(true)
	for key in ["scout_heard", "ask_heard"]:
		if src.get(key) is Dictionary:
			var heard: Dictionary = {}
			for id in (src[key] as Dictionary):
				if bool(src[key][id]):
					heard[str(id)] = true
			out[key] = heard
	return out


## He fights beside the party only under the Calibrant's override, or once nobody owns the field (spec section 6).
static func on_party_side(state: Dictionary) -> bool:
	return str(state.get("faction_override", "")) == "party" or str(state.get("faction", "")) == "unspecified"


## The rules he runs if the player never writes any: cower when hurt, otherwise cough at the weakest enemy.
## The spec's "not yet used this battle" has no condition type, so the first rule waits out the cower instead.
static func default_script() -> Dictionary:
	return {
		"character_id": ID,
		"name": "Default",
		"rules": [
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 100},
					{"type": "not_has_status", "status": "invisible"},
				],
				"actions": [{"type": "ability", "id": "cower", "target": "self"}],
				"enabled": true,
			},
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "ability", "id": "ember_cough", "target": "lowest_hp_enemy"}],
				"enabled": true,
			},
		],
	}
