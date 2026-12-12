extends Area2D
class_name MasteriteEncounter

## MasteriteEncounter — once-per-save W1 mini-boss trigger placed on the
## four W1 outer villages (Sandrift/Eldertree/Grimhollow/Ironhaven) per
## docs/design/w1-progression-expansion.md. Uses the BossTrigger shape
## the dragon caves ship with — collision_layer=4/mask=2, "interactables"
## group membership — but fires on body_entered (not require_interaction)
## and stakes `pending_boss_defeat` before emitting battle_triggered so
## GameLoop._apply_pending_boss_defeat sets the flag on victory. Once
## defeated, the trigger hides itself and stops monitoring.
##
## Design contract per the doc:
##  - Fires ONCE per save (gated on `w1_<archetype>_defeated` story flag).
##  - Drops that flag on victory via `pending_boss_defeat.story_flags`.
##  - Optional prereq_flag lets Sandrift's Warden wait for the Rat King
##    defeat before appearing on the trade road ("legitimate business").
##  - Framework compat: the trigger owns a small AABB (2×2 tiles) tuned
##    so `test_overworld_reachability_framework` sees no eclipsed sibling.

const TILE_SIZE: int = 32

## Overworld sheet frame size — same convention RoamingMonster._setup_sprite reads.
const FRAME_W: int = 32
const FRAME_H: int = 32

## The archetype id — used to compose the defeat flag `w1_<id>_defeated`.
## E.g. "warden", "tempo", "arbiter", "curator".
@export var archetype: String = ""

## Full monster id in data/monsters.json (e.g. "masterite_warden_medieval").
@export var monster_id: String = ""

## Optional story-flag gate. Empty = always active; non-empty = only
## renders once GameState.is_story_flag_set(prereq_flag) is true (all 4 namespaces).
## Design v1: Sandrift's Warden uses "cave_rat_king_defeated" here.
@export var prereq_flag: String = ""

## Display label above the pre-fight silhouette (design flavor).
@export var display_name: String = ""

## Optional custom objective this fight RESOLVES — the step's `required_flag`.
## Setting a flag never advances a quest; only notify_flag does.
@export var quest_flag: String = ""

## Cutscene JSON id played immediately before the fight. Empty = straight to battle.
## Same contract as DragonCave.boss_cutscene_id, including the replay-on-reapproach behaviour.
@export var cutscene_id: String = ""

## The flag this victory writes. Empty keeps W1's composed `w1_<archetype>_defeated`.
## W2-W6 set it to the `cutscene_flag_*_defeated` name their world's story gates already read,
## so a placement needs no new gate — only the flag the gate was already waiting for.
@export var defeat_flag_name: String = ""

var _fired: bool = false
var _active: bool = false


func _ready() -> void:
	add_to_group("interactables")
	collision_layer = 4
	collision_mask = 2
	monitoring = true
	monitorable = true
	# _ready's catch-up has already fired by the time the player accepts. Listen for the step.
	_listen_for_the_step()

	if _defeat_flag_set() or not _prereq_met():
		# Catch-up: killed BEFORE the quest reached this step, so the victory
		# notify found no active objective. Idempotent — a no-op once past it.
		if _defeat_flag_set():
			_notify_quest()
		visible = false
		monitoring = false
		return

	_activate()


## Live because a quest-step prereq can open while the player stands in the village (#406: Tempo waits for the search).
func _activate() -> void:
	if _active:
		return
	_active = true
	visible = true
	set_deferred("monitoring", true)
	_build_collision()
	_build_silhouette()
	body_entered.connect(_on_body_entered)


func defeat_flag() -> String:
	return defeat_flag_name if defeat_flag_name != "" else "w1_%s_defeated" % archetype


## Re-notify when the quest moves onto this step. The load catch-up already ran, and a one-shot fight will not.
func _listen_for_the_step() -> void:
	if quest_flag == "" and prereq_flag == "":
		return
	var qs = get_node_or_null("/root/QuestSystem")
	if qs == null:
		return
	if not qs.quest_state_changed.is_connected(_on_quest_progress):
		qs.quest_state_changed.connect(_on_quest_progress)
	if not qs.objective_advanced.is_connected(_on_quest_progress):
		qs.objective_advanced.connect(_on_quest_progress)


func _on_quest_progress(_a = null, _b = null) -> void:
	if _defeat_flag_set():
		_notify_quest()
	elif not _active and not _fired and _prereq_met():
		_activate()


## notify_flag advances only a CURRENT custom objective whose required_flag
## matches, so this is safe to call whenever the fight is already resolved.
func _notify_quest() -> void:
	if quest_flag == "":
		return
	var qs = get_node_or_null("/root/QuestSystem")
	if qs:
		qs.notify_flag(quest_flag)


func _defeat_flag_set() -> bool:
	if GameState == null:
		return false
	return GameState.is_story_flag_set(defeat_flag())


func _prereq_met() -> bool:
	if prereq_flag == "":
		return true
	if GameState == null:
		return true
	# Canonical helper: rat-king prereq lives in dungeon_flags — bare get_story_flag left ALL W1 Masterites invisible (struktured 2026-07-18)
	return GameState.is_story_flag_set(prereq_flag)


func _build_collision() -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	# 2×2 tiles — small enough that no dragon-cave / village-shop AABB
	# eclipses it, wide enough that a Mode 7-stretched sprite still lands
	# a hit at the center. Framework check: `test_overworld_reachability_framework`.
	shape.size = Vector2(TILE_SIZE * 2, TILE_SIZE * 2)
	cs.shape = shape
	add_child(cs)


## The frame this portrait can be CUT and SCALED at, or ZERO to refuse the sheet.
##
## ⛔ A DECLARED FRAME OF 0 DIVIDES TO `inf`, NOT TO AN ERROR. `_build_silhouette` scales by
## `TILE_SIZE * 2 / frame.x`, so a zero renders the masterite at infinite scale and nothing
## reports it — a wrong NUMBER, which is the costume this class wears (cowir-sfx, 2026-09-17:
## a `.size()` reaching a divisor is the same hazard as one reaching an index, and no
## clamp-keyed sweep finds it). RoamingMonster refuses the same geometry at its own :163;
## this site did the identical division and refused nothing until 2026-09-17.
##
## 🔑 A PURE FUNCTION SO A CONTROL CAN DRIVE IT. No shipped sheet declares a zero frame, so the
## refusing branch is unreachable end-to-end — same limit as this lane's other geometry guards,
## where the proof is a PAIR: this arm for the RULE, a source pin for the CONSUMER using it.
static func usable_frame(geo: Dictionary) -> Vector2i:
	var f = geo.get("frame", Vector2i(FRAME_W, FRAME_H))
	if not (f is Vector2i):
		return Vector2i.ZERO
	return f if (f as Vector2i).x > 0 and (f as Vector2i).y > 0 else Vector2i.ZERO


## Artist sheet if one exists, procedural figure otherwise. Same path convention
## RoamingMonster._setup_sprite consumes, so masterite art drops in without a code change.
func _build_silhouette() -> void:
	var art := "res://assets/sprites/monsters/overworld/%s.png" % monster_id
	# The FRONT-facing frame, asked for by name. Row 0 was hardcoded here: correct for every
	# shipped sheet and an assumption all the same — a sheet declaring walk_down elsewhere
	# would show the masterite from BEHIND, with nothing failing.
	var geo: Dictionary = HybridSpriteLoader.overworld_monster_geometry(monster_id)
	var frame: Vector2i = usable_frame(geo)
	if frame == Vector2i.ZERO and monster_id != "":
		push_warning("[MASTERITE] '%s' declares an unusable frame — falling back to the procedural figure rather than scaling by zero" % monster_id)
	if monster_id != "" and frame != Vector2i.ZERO and ResourceLoader.exists(art):
		var art_sprite := Sprite2D.new()
		art_sprite.name = "MasteriteSilhouette"
		art_sprite.texture = load(art)
		art_sprite.centered = true
		# Overworld sheets are frame grids; without a region the WHOLE sheet draws as a block of figures
		art_sprite.region_enabled = true
		var down_row: int = int((geo.get("rows", {}) as Dictionary).get("walk_down", 0))
		art_sprite.region_rect = Rect2(0, down_row * frame.y, frame.x, frame.y)
		# One frame is mob-sized; a masterite fills its own 2x2 trigger so what you see is what you touch
		art_sprite.scale = Vector2(float(TILE_SIZE * 2) / float(frame.x), float(TILE_SIZE * 2) / float(frame.y))
		add_child(art_sprite)
		return
	# The procedural fallback reads as "someone is standing in your way" at
	# overworld scale. 32x64 — a sheet of the same size replaces it directly.
	var sprite := Sprite2D.new()
	sprite.name = "MasteriteSilhouette"
	var img := Image.create(TILE_SIZE, TILE_SIZE * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var body := Color(0.14, 0.13, 0.18)
	var body_lt := Color(0.22, 0.20, 0.26)
	var trim := Color(0.55, 0.42, 0.20)
	# head
	for y in range(4, 14):
		for x in range(10, 22):
			var dx := float(x - 16) / 6.0
			var dy := float(y - 9) / 5.0
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, body if x < 16 else body_lt)
	# shoulders → torso
	for y in range(14, 42):
		for x in range(8, 24):
			img.set_pixel(x, y, body if x < 16 else body_lt)
	# trim (sash / belt)
	for x in range(8, 24):
		img.set_pixel(x, 30, trim)
	# legs
	for y in range(42, 60):
		for x in range(10, 15):
			img.set_pixel(x, y, body)
		for x in range(17, 22):
			img.set_pixel(x, y, body_lt)
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.centered = true
	sprite.position = Vector2(0, -TILE_SIZE / 2)
	add_child(sprite)

	if display_name != "":
		var label := Label.new()
		label.text = display_name
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(-64, -TILE_SIZE * 2 - 8)
		label.size = Vector2(128, 14)
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		## The fixed box was set before the font, so a longer title grew it to the RIGHT, off the masterite.
		Mode7Prompt.centre_on_owner(label)
		add_child(label)


func _on_body_entered(body: Node2D) -> void:
	if _fired:
		return
	# Belt-and-suspenders vs _ready's monitoring=false: if the flag flips
	# after _ready (defeat lands late-frame) or an external caller invokes
	# _on_body_entered on a hidden trigger, still refuse to re-stake.
	if _defeat_flag_set():
		return
	if not (body.is_in_group("player") or body.has_method("set_can_move")):
		return
	if monster_id == "" or archetype == "":
		push_warning("[MasteriteEncounter] missing archetype/monster_id — skipping fire")
		return
	_fired = true
	# Stake pending_boss_defeat so GameLoop._apply_pending_boss_defeat writes
	# the w1_<archetype>_defeated flag on victory — matches the DragonCave
	# contract, minus dungeon_flag/unlock_world (masterites are mid-arc, they
	# don't gate world unlock).
	if GameState:
		## A cutscene_flag_* name belongs in `constants`: _apply_pending_boss_defeat routes those
		## through _set_cutscene_flag_and_mirror (game_constants AND the bare story_flags mirror),
		## while a bare W1 name set as a constant would never reach the gates that read it.
		var df: String = defeat_flag()
		var as_constant: bool = df.begins_with("cutscene_flag_")
		GameState.pending_boss_defeat = {
			"story_flags": [] if as_constant else [df],
			"constants": [df] if as_constant else [],
			"dungeon_flag": "",
			"quest_flags": [quest_flag] if quest_flag != "" else [],
		}
	# Deferred: this runs inside body_entered, where the engine refuses a direct write.
	set_deferred("monitoring", false)
	await _play_encounter_beat()
	_fire_battle()


## The authored pre-fight beat. Every failure path falls through to the fight — a missing
## scene must never cost the player the encounter.
func _play_encounter_beat() -> void:
	if cutscene_id == "":
		return
	var path := "res://data/cutscenes/%s.json" % cutscene_id
	if not FileAccess.file_exists(path):
		push_warning("[MasteriteEncounter] cutscene_id='%s' but %s does not exist — going straight to the fight" % [cutscene_id, path])
		return
	# CutsceneDirector is GameLoop-owned, NOT an autoload — a /root/ lookup silently falls back (DragonCave:676).
	var game_loop = get_node_or_null("/root/GameLoop")
	var director = null
	if game_loop != null and game_loop.has_method("get_cutscene_director"):
		director = game_loop.get_cutscene_director()
	if director == null:
		push_warning("[MasteriteEncounter] cutscene_id='%s' configured but GameLoop.get_cutscene_director() returned null — going straight to the fight" % cutscene_id)
		return
	if not director.has_method("play_cutscene"):
		push_warning("[MasteriteEncounter] cutscene_id='%s' configured but CutsceneDirector lacks play_cutscene — going straight to the fight" % cutscene_id)
		return
	## The note means a cutscene SPOKE: play_cutscene returns silently when it refuses (one already playing) or cannot load.
	var started := {"id": ""}
	var on_start := func(id: String) -> void: started["id"] = id
	if director.has_signal("cutscene_started"):
		director.cutscene_started.connect(on_start)
	await director.play_cutscene(cutscene_id)
	if director.has_signal("cutscene_started") and director.cutscene_started.is_connected(on_start):
		director.cutscene_started.disconnect(on_start)
	if started["id"] == cutscene_id:
		GameState.boss_intro_cutscene_for = monster_id


func _fire_battle() -> void:
	# Parent-walk to the scene that owns the battle relay (village
	# scenes have _on_battle_triggered from BaseVillage's signal chain).
	var node = get_parent()
	while node:
		if node.has_method("_on_battle_triggered"):
			node._on_battle_triggered([monster_id])
			return
		node = node.get_parent()
	push_warning("[MasteriteEncounter] no ancestor exposes _on_battle_triggered — battle not fired")
