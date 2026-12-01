class_name CompanionBattle
extends RefCounted
## Builds the companion's battle guest from GameState.companion and adds him to a battle's player side.
## He is appended to the players handed to BattleManager.start_battle, never to GameLoop.party or
## GameState.player_party: the roster stays a strict five.

const STATS := {"max_mp": CompanionData.MAX_MP, "attack": 6, "defense": 4, "magic": 6, "magic_defense": 4, "speed": 9}


## A fresh guest at full HP, or null when the save says he is not on the party's side.
static func build_guest(state: Dictionary) -> Combatant:
	if str(state.get("state", "absent")) not in ["with_party", "rejoined"] or not CompanionData.on_party_side(state):
		return null
	var guest := Combatant.new()
	guest.name = "CompanionGuest"
	var stats: Dictionary = STATS.duplicate()
	stats["name"] = CompanionData.DISPLAY_NAME
	stats["max_hp"] = CompanionData.MAX_HP
	guest.initialize(stats)
	# The base_* copies are what recalculate_stats rebuilds from: nine stays nine.
	guest.base_max_hp = CompanionData.MAX_HP
	guest.base_max_mp = int(STATS["max_mp"])
	guest.base_attack = int(STATS["attack"])
	guest.base_defense = int(STATS["defense"])
	guest.base_magic = int(STATS["magic"])
	guest.base_magic_defense = int(STATS["magic_defense"])
	guest.base_speed = int(STATS["speed"])
	guest.is_guest = true
	guest.autobattle_locked = true
	guest.character_id_override = CompanionData.ID
	for ability_id in CompanionData.KIT:
		guest.learned_abilities.append(ability_id)
	guest.set_meta("companion_faction", str(state.get("faction", "enemy")))
	guest.set_meta("companion_faction_override", str(state.get("faction_override", "")))
	return guest


## `players` plus the guest when he is with the party. A solo duel stays solo, and so does any battle
## while ENABLE_BATTLE_GUEST is off. `owner` parents the guest so he is freed with the battle scene.
static func with_guest(players: Array[Combatant], owner: Node, enabled: bool = CompanionData.ENABLE_BATTLE_GUEST) -> Array[Combatant]:
	var out: Array[Combatant] = players.duplicate()
	if not enabled or players.size() <= 1 or GameState == null or not GameState.companion_joined():
		return out
	for p in players:
		if is_instance_valid(p) and p.is_guest:
			return out
	# A restarted battle reuses the scene: one guest per scene, back at full HP, not one more per retry.
	var kept: Node = owner.get_node_or_null("CompanionGuest") if owner != null and is_instance_valid(owner) else null
	if kept is Combatant and (kept as Combatant).is_guest:
		(kept as Combatant).status_effects.clear()
		(kept as Combatant).respawn_at_full_hp()
		out.append(kept)
		return out
	var guest: Combatant = build_guest(GameState.companion)
	if guest == null:
		return out
	if owner != null and is_instance_valid(owner):
		owner.add_child(guest)
	out.append(guest)
	return out
