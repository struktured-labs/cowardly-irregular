class_name CompanionData
extends RefCounted
## Single source of truth for the field companion's identity.
## PLACEHOLDER NAME: struktured has not ruled on the name yet
## (was "Cinderhorn"; alts "Sir Wyrmsworth", "Grandscale"). Change DISPLAY_NAME / FULL_TITLE
## here only; every UI string and line pool reads these constants
## (authored text uses the {name} token, see format_line()).

## Stable id: rules, saves and sprites key off this, never the display name.
const ID := "grut_2"
const DISPLAY_NAME := "Grand Duke Giblet"
## Short form for menus ("Ask Giblet") and casual lines ({short}).
const SHORT_NAME := "Giblet"
const FULL_TITLE := "Grand Duke Giblet, Last Ember of the Sky Lords"
const REAL_NAME := "Grut (2)"
const PRONOUN_SUBJECT := "he"

## Story flags (see docs/design/companion-engine-needs.md section 7)
const FLAG_JOIN_COMPLETE := "cutscene_flag_world1_companion_join_complete"
const FLAG_WITH_PARTY := "companion_with_party"
const FLAG_ARC_SKIPPED := "companion_arc_skipped"

const SPRITE_OVERWORLD := "res://assets/sprites/monsters/overworld/grut_2.png"
const SPRITE_BATTLE := "res://assets/sprites/monsters/grut_2.png"
const PORTRAIT := "res://assets/portraits/grut_2.png"
const LINES_PATH := "res://data/companion_lines.json"

static func ask_label() -> String:
	return "Ask %s" % SHORT_NAME

## Replace {name}/{full_title}/{real_name} tokens in authored text.
static func format_line(text: String) -> String:
	return text.replace("{short}", SHORT_NAME).replace("{name}", DISPLAY_NAME).replace("{full_title}", FULL_TITLE).replace("{real_name}", REAL_NAME)
