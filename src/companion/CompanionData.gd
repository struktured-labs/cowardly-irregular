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

const SPRITE_OVERWORLD := "res://assets/sprites/monsters/overworld/prince_snary.png"
const SPRITE_BATTLE := "res://assets/sprites/monsters/prince_snary.png"
const PORTRAIT := "res://assets/sprites/portraits/prince_snary.png"
const LINES_PATH := "res://data/companion_lines.json"

static func ask_label() -> String:
	return "Ask %s" % DISPLAY_NAME

## Replace {name}/{full_title}/{real_name} tokens in authored text.
static func format_line(text: String) -> String:
	return text.replace("{self}", SELF_NAME).replace("{short}", SHORT_NAME).replace("{name}", DISPLAY_NAME).replace("{full_title}", FULL_TITLE).replace("{real_name}", REAL_NAME)
