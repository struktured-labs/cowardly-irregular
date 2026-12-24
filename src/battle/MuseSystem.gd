class_name MuseSystem
extends RefCounted
## THE Muse system (#502). One roster (data/muses.json), one way to apply a Muse, one event
## (BattleManager.muse_answered). A Muse shows up two ways:
##   - PETITION: a player Bard's petition (Lullaby, Battle Hymn, Discord, Riff) may be answered (answer()).
##     The song playing picks who answers; the spell only calls (struktured 2026-12-23).
##   - CAMEO: the battle music's lead instrument may bring its Muse on its own (MusicMechanics.roll_cameo()).
## Both go through apply(), so a Muse's effect is never applied by two code paths.
##
## Merged 2026-12-09 from lane/main-muses (Claude Muses v1 slice: answer(), petitions, Riff hearing fix,
## story lines) and lane/music-mechanics (cowir-music: cameo, stat buffs, boss rule, kill switches).
## On/off follows the music mechanics switch (MusicMechanics.is_enabled: table "enabled",
## COWIR_MUSIC_MECHANICS=0, and OFF under GUT); enabled_override forces it for tests.

const DATA_PATH := "res://data/muses.json"

## -1 follow MusicMechanics.is_enabled(), 0 force off, 1 force on.
static var enabled_override: int = -1
## Tests pin the roll here; a negative value means roll for real.
static var forced_roll: float = -1.0
static var _roster: Dictionary = {}
static var _petition: Dictionary = {}

## Statuses that are really stat changes, applied as buffs/debuffs so they do something.
const PARTY_BUFFS := {"attack_up": "attack", "magic_up": "magic"}
const FOE_DEBUFFS := {"defense_down": "defense", "attack_down": "attack", "speed_down": "speed"}


static func is_enabled(autobattle: bool = false) -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return MusicMechanics.is_enabled(autobattle)


static func roster() -> Dictionary:
	if _roster.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary and parsed.get("muses") is Dictionary:
			_roster = parsed["muses"]
			_petition = parsed.get("petition", {})
	return _roster


## The muse row plus its id, or {}.
static func muse(muse_id: String) -> Dictionary:
	var row: Variant = roster().get(muse_id, null)
	if not (row is Dictionary):
		return {}
	var out: Dictionary = (row as Dictionary).duplicate()
	out["id"] = muse_id
	return out


## The petition row: which Bard songs call a Muse, and how often one answers.
static func petition() -> Dictionary:
	roster()
	return _petition


static func next_roll() -> float:
	return forced_roll if forced_roll >= 0.0 else randf()


## The Muse row answering this cast: non-empty when the song playing has a solo a Muse holds, whichever Bard song called. She comes on for it (BattleManager.muse_lands).
## Empty when off, the singer is no Bard, one has already come this battle, the song has no solo a Muse holds, or the roll misses.
static func answer(caster: Combatant, ability: Dictionary, roll: float, autobattle: bool = false) -> Dictionary:
	if not is_enabled(autobattle) or caster == null or not is_instance_valid(caster) or caster.job_id_key() != "bard":
		return {}
	if not str(ability.get("id", "")) in petition().get("songs", []) or roll >= float(petition().get("chance", 0.0)):
		return {}
	return {} if MusicMechanics.a_muse_has_come() else MusicMechanics.muse_of_the_song()


## Text for the battle log, with any [PLACEHOLDER] marker stripped.
static func line_of(m: Dictionary) -> String:
	return str(m.get("line", "")).replace("[PLACEHOLDER] ", "")


## Lays a Muse's effect on its side. Returns who received it.
static func apply(m: Dictionary, party: Array, foes: Array, heal_pct: float = 0.10) -> Array:
	var side: Array = foes if str(m.get("target", "party")) == "enemies" else party
	var status := str(m.get("status", ""))
	var turns := maxi(1, int(m.get("duration", 2)))
	var buff_mod := float(MusicMechanics.balance("cameo_buff_modifier", 1.15))
	var debuff_mod := float(MusicMechanics.balance("cameo_debuff_modifier", 0.85))
	var touched: Array = []
	for c in side:
		if not is_instance_valid(c) or not (c is Combatant) or not c.is_alive:
			continue
		if status == "heal":
			c.heal(maxi(1, int(c.max_hp * heal_pct)))
		elif PARTY_BUFFS.has(status):
			c.add_buff("muse_" + status, PARTY_BUFFS[status], buff_mod, turns)
		elif FOE_DEBUFFS.has(status):
			c.add_debuff("muse_" + status, FOE_DEBUFFS[status], debuff_mod, turns)
		elif side == foes and bool(c.get_meta("is_boss", false)):
			c.add_debuff("muse_defense_down", "defense", debuff_mod, turns)  # bosses shrug statuses; their guard drops instead
		else:
			c.add_status(status, turns)
		touched.append(c)
	return touched


static func reset_for_tests() -> void:
	enabled_override = -1
	forced_roll = -1.0
	_roster = {}
	_petition = {}
