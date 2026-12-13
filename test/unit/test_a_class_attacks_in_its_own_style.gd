extends GutTest

## struktured 2026-12-07 (via grokbot-cowir-sprites): make the attack animations cooler — more VFX on the plain
## attack, and each class's attack its own. data/attack_fx_profiles.json keys a signature per job (the Fighter's
## held heavy arc, the Rogue's crossing streaks, the Mage's glyph, the Cleric's radiant ring, the Bard's ripple),
## drawn by AttackSignatureFx ON TOP of the weapon spark. These arms pin the four promises that make it safe:
## every class resolves its OWN profile; the overlay never touches an actor's sprite (the party's frames are the
## artist's own work); Screen Shake / Reduce Flashes switch it down; and it moves no timer the turn waits on.

const SCENE := preload("res://src/battle/BattleScene.gd")
const ANIMATOR := preload("res://src/battle/BattleAnimator.gd")
const FULL := 0
const REDUCED := 1
const MINIMAL := 2
const OFF := 3

var _battle = preload("res://test/unit/helpers/battle_state.gd").new()
var _fx_before: Array = []
var _saved_scale := 1.0
var _saved_rig = null
var _saved_shake := true
var _saved_flashes := false
var _saved_flags: Dictionary = {}
var _host: Node2D = null


func before_each() -> void:
	_battle.snapshot()
	_fx_before = EffectSystem._effects_container.get_children()
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	_saved_scale = Engine.time_scale
	_saved_rig = BattleJuice.camera_rig
	_saved_shake = bool(GameState.screen_shake_enabled)
	_saved_flashes = bool(GameState.reduce_flashes)
	_saved_flags = GameState.battle_fx_flags.duplicate()
	AttackFxProfiles.clear_cache()
	_host = Node2D.new()
	add_child_autofree(_host)


func after_each() -> void:
	_battle.restore()
	for child in EffectSystem._effects_container.get_children():
		if not (child in _fx_before):
			child.free()
	Engine.time_scale = _saved_scale
	BattleJuice.camera_rig = _saved_rig
	GameState.screen_shake_enabled = _saved_shake
	GameState.reduce_flashes = _saved_flashes
	GameState.battle_fx_flags = _saved_flags
	AttackFxProfiles.clear_cache()


func _frames() -> SpriteFrames:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.4, 0.6, 1.0))
	img.set_pixel(3, 3, Color.RED)
	var frames := SpriteFrames.new()
	for anim in ["idle", "hit", "attack"]:
		if not frames.has_animation(anim):
			frames.add_animation(anim)
		frames.set_animation_loop(anim, anim == "idle")
		frames.set_animation_speed(anim, 30.0)
		frames.add_frame(anim, ImageTexture.create_from_image(img))
	return frames


## [scene, monster, its sprite, its animator, a hero of `job`]
func _fixture(job: String) -> Array:
	var scene = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var foe := Combatant.new()
	autofree(foe)
	foe.combatant_name = "Bat"
	foe.max_hp = 100
	foe.current_hp = 100
	var es := AnimatedSprite2D.new()
	es.sprite_frames = _frames()
	es.position = Vector2(300, 200)
	es.set_meta("home_position", Vector2(300, 200))
	scene.add_child(es)
	es.play("idle")
	scene.test_enemies.append(foe)
	scene.enemy_sprite_nodes.append(es)
	BattleManager.enemy_party.append(foe)
	var animator: ANIMATOR = ANIMATOR.new()
	animator.setup(es)
	scene.add_child(animator)
	scene.enemy_animators.append(animator)
	var hero := Combatant.new()
	autofree(hero)
	hero.combatant_name = job.capitalize()
	hero.job = {"id": job}
	scene._last_acting_combatant = hero
	scene._current_ability_id = ""
	return [scene, foe, es, animator, hero]


## ---- 1. every class resolves its OWN profile ----

func test_each_starter_class_resolves_a_distinct_profile() -> void:
	var table: Dictionary = AttackFxProfiles.load_profiles()
	assert_false(table.is_empty(), "data/attack_fx_profiles.json did not load")
	var problems: Array[String] = AttackFxProfiles.problems(table)
	assert_eq(problems.size(), 0, "the shipped profile table has problems: %s" % str(problems))
	var sigs: Dictionary = {}
	for job in AttackFxProfiles.STARTER_CLASSES:
		var p: Dictionary = AttackFxProfiles.profile_for(job)
		assert_eq(str(p.get("id", "")), job, "%s fell back to '%s' instead of its own profile" % [job, p.get("id", "")])
		assert_ne(str(p.get("signature", "plain")), "plain", "%s has no signature" % job)
		sigs[str(p["signature"])] = job
	assert_eq(sigs.size(), AttackFxProfiles.STARTER_CLASSES.size(), "two starter classes share a signature: %s" % str(sigs))
	## Every job in the game resolves to something drawable, and none silently to default.
	var jobs: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/jobs.json"))
	assert_true(jobs is Dictionary, "VOID: jobs.json did not parse")
	for job_id in (jobs as Dictionary).keys():
		assert_true(table.has(str(job_id)), "job '%s' has no attack profile (it would draw the default)" % job_id)
	assert_eq(AttackFxProfiles.profile_for("no_such_job")["id"], "default", "an unknown job doesn't fall back to default")
	assert_eq(AttackFxProfiles.job_id_of(null), "", "a null attacker named a job")


func test_the_problem_check_reds_on_a_removed_or_cloned_class() -> void:
	## The check above is only worth its green if it can go red: remove a class, clone one, smuggle a pacing knob.
	var table: Dictionary = AttackFxProfiles.load_profiles().duplicate(true)
	var without: Dictionary = table.duplicate(true)
	without.erase("rogue")
	var p1: Array[String] = AttackFxProfiles.problems(without)
	assert_eq(p1.size(), 1, "removing the Rogue's profile was not caught exactly once: %s" % str(p1))
	assert_true(p1.size() > 0 and p1[0].begins_with("rogue"), "the problem didn't name the Rogue: %s" % str(p1))
	assert_eq(AttackFxProfiles.profile_for("rogue", without)["id"], "default", "CONTROL: a removed class must fall back")
	var cloned: Dictionary = table.duplicate(true)
	cloned["cleric"] = (cloned["mage"] as Dictionary).duplicate(true)
	assert_gt(AttackFxProfiles.problems(cloned).size(), 0, "a Cleric drawing exactly the Mage's attack was not caught")
	var slow: Dictionary = table.duplicate(true)
	(slow["fighter"] as Dictionary)["hitstop"] = 0.3
	assert_gt(AttackFxProfiles.problems(slow).size(), 0, "a profile carrying a hit-stop (pacing) was not caught")
	var long: Dictionary = table.duplicate(true)
	(long["bard"] as Dictionary)["life"] = 0.9
	assert_gt(AttackFxProfiles.problems(long).size(), 0, "an overlay past the budget was not caught")


## ---- 2. the overlay never touches an actor's sprite ----

func _sprite_state(s: AnimatedSprite2D) -> Dictionary:
	var tex: Texture2D = s.sprite_frames.get_frame_texture("idle", 0)
	return {"frames": s.sprite_frames, "tex": tex, "bytes": tex.get_image().get_data(), "material": s.material,
		"children": s.get_child_count(), "count": s.sprite_frames.get_frame_count("idle"), "anim": s.animation}


func test_the_overlay_never_touches_the_actors_sprite() -> void:
	Engine.time_scale = 0.5
	for job in AttackFxProfiles.STARTER_CLASSES:
		var f := _fixture(job)
		var scene = f[0]; var es: AnimatedSprite2D = f[2]; var hero: Combatant = f[4]
		var hero_sprite := AnimatedSprite2D.new()
		hero_sprite.sprite_frames = _frames()
		scene.add_child(hero_sprite)
		hero_sprite.play("idle")
		var before_t: Dictionary = _sprite_state(es)
		var before_h: Dictionary = _sprite_state(hero_sprite)
		var node: Node2D = scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL)
		assert_not_null(node, "CONTROL: the %s's signature must draw at FULL" % job)
		if node == null:
			continue
		assert_false(es.is_ancestor_of(node) or hero_sprite.is_ancestor_of(node), "the %s overlay was parented INTO an actor's sprite" % job)
		var tex_nodes := 0
		for d in node.find_children("*", "", true, false):
			if d is Sprite2D or d is AnimatedSprite2D or d is TextureRect:
				tex_nodes += 1
		assert_eq(tex_nodes, 0, "the %s overlay draws textures — it must be code-drawn, never character frames" % job)
		await wait_seconds(0.2)
		for pair in [[es, before_t, "target"], [hero_sprite, before_h, "attacker"]]:
			var s: AnimatedSprite2D = pair[0]
			var was: Dictionary = pair[1]
			var now: Dictionary = _sprite_state(s)
			assert_same(now["frames"], was["frames"], "the %s's attack swapped the %s's SpriteFrames" % [job, pair[2]])
			assert_same(now["tex"], was["tex"], "the %s's attack swapped the %s's frame texture" % [job, pair[2]])
			assert_eq(now["bytes"], was["bytes"], "the %s's attack changed the %s's pixels" % [job, pair[2]])
			assert_eq(now["count"], was["count"], "the %s's attack changed the %s's frame count" % [job, pair[2]])
			assert_eq(now["children"], was["children"], "the %s's attack added nodes inside the %s's sprite" % [job, pair[2]])


## ---- 3. accessibility: Screen Shake and Reduce Flashes ----

func test_shake_is_off_under_the_screen_shake_setting() -> void:
	var fighter: Dictionary = AttackFxProfiles.profile_for("fighter")
	assert_gt(AttackFxProfiles.shake_amount(fighter, 1.0, FULL, true), 0.0, "CONTROL: a heavy Fighter hit must shake with the setting on")
	assert_eq(AttackFxProfiles.shake_amount(fighter, 1.0, FULL, false), 0.0, "the Fighter's shake ignored Screen Shake OFF")
	assert_eq(AttackFxProfiles.shake_amount(fighter, 1.0, REDUCED, true), 0.0, "the class shake ran below the FULL tier")
	assert_eq(AttackFxProfiles.shake_amount(fighter, 0.05, FULL, true, SCENE.HIT_TRAUMA_FROM), 0.0, "a chip hit shook (chip hits stay quiet)")
	for job in AttackFxProfiles.STARTER_CLASSES:
		assert_lte(AttackFxProfiles.shake_amount(AttackFxProfiles.profile_for(job), 1.0, FULL, true), AttackFxProfiles.MAX_SHAKE_BONUS, "%s shakes past the ceiling" % job)
	assert_gt(AttackFxProfiles.shake_amount(fighter, 1.0, FULL, true), AttackFxProfiles.shake_amount(AttackFxProfiles.profile_for("rogue"), 1.0, FULL, true), "the Fighter doesn't hit harder than the Rogue")
	## Through the real call site, on a real camera rig.
	Engine.time_scale = 0.5
	var f := _fixture("fighter")
	var scene = f[0]; var es: AnimatedSprite2D = f[2]; var hero: Combatant = f[4]
	var rig := BattleCameraRig.new()
	add_child_autofree(rig)
	BattleJuice.camera_rig = rig
	assert_eq(BattleJuice.battle_tier(), BattleJuice.Tier.FULL, "VOID: this arm needs the FULL tier at 0.5x")
	GameState.screen_shake_enabled = true
	rig._trauma = 0.0
	scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL)
	assert_gt(rig._trauma, 0.0, "CONTROL: the Fighter's class shake must reach the rig with the setting on")
	rig._trauma = 0.0
	GameState.screen_shake_enabled = false
	scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL)
	assert_eq(rig._trauma, 0.0, "the Fighter's class shake reached the camera with Screen Shake OFF")


func test_reduce_flashes_takes_the_flare_and_the_white_out_down() -> void:
	var fighter: Dictionary = AttackFxProfiles.profile_for("fighter")
	var cleric: Dictionary = AttackFxProfiles.profile_for("cleric")
	assert_gt(AttackFxProfiles.flash_hold(fighter, false), 0.0, "CONTROL: the Fighter's white-out must hold with flashes on")
	assert_eq(AttackFxProfiles.flash_hold(fighter, true), 0.0, "the Fighter's white-out held under Reduce Flashes")
	assert_gt(AttackFxProfiles.screen_tint(cleric, FULL, false), 0.0, "CONTROL: the Cleric's radiant tint must show with flashes on")
	assert_eq(AttackFxProfiles.screen_tint(cleric, FULL, true), 0.0, "the Cleric's screen tint flashed under Reduce Flashes")
	assert_lte(AttackFxProfiles.burst_count(fighter, FULL, true), 8, "the burst stayed full-size under Reduce Flashes")
	## Through the scene: no full-screen ColorRect from the Cleric under Reduce Flashes.
	Engine.time_scale = 0.5
	var f := _fixture("cleric")
	var scene = f[0]; var es: AnimatedSprite2D = f[2]; var hero: Combatant = f[4]
	GameState.reduce_flashes = false
	var before := _rects(scene)
	scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL)
	assert_gt(_rects(scene), before, "CONTROL: the Cleric's radiant tint must draw with flashes on")
	GameState.reduce_flashes = true
	before = _rects(scene)
	scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL)
	assert_eq(_rects(scene), before, "the Cleric's tint flashed the screen under Reduce Flashes")


func _rects(scene: Node) -> int:
	var n := 0
	for c in scene.get_children():
		if c is ColorRect and not c.is_queued_for_deletion():
			n += 1
	return n


## ---- 4. pacing: the overlay is gone inside the turn, and nothing the turn waits on moves ----

func test_timings_stay_inside_the_turn_and_move_no_timer() -> void:
	## An attack holds the stage >= 0.62 s and lands ~0.17 s in (0.12 approach + 0.05 anticipation).
	assert_lte(AttackFxProfiles.OVERLAY_BUDGET_SEC + 0.17, 0.62, "the overlay budget outlasts the shortest attack's stage hold")
	for job in AttackFxProfiles.load_profiles().keys():
		var p: Dictionary = AttackFxProfiles.profile_for(str(job))
		assert_lte(AttackFxProfiles.overlay_seconds(p), AttackFxProfiles.OVERLAY_BUDGET_SEC, "%s's overlay outlasts the budget" % job)
		var node: Node2D = AttackSignatureFx.play(_host, p, Vector2(100, 100), -1.0, 1.0)
		if str(p.get("signature", "plain")) == "plain":
			assert_null(node, "a plain profile drew something")
			continue
		assert_not_null(node, "CONTROL: %s must draw" % job)
		assert_almost_eq(float(node.get_meta("lifetime", -1.0)), AttackFxProfiles.overlay_seconds(p), 0.0001, "%s's drawn lifetime isn't its profile's" % job)
	## Every node is gone by the budget (+ frame slack).
	await wait_seconds(AttackFxProfiles.OVERLAY_BUDGET_SEC + 0.1)
	assert_eq(_host.get_child_count(), 0, "an attack overlay outlived the budget: %s" % str(_host.get_children()))
	## Through the scene: the hit's stop, the stage hold and the lunge length are exactly what they were.
	Engine.time_scale = 0.5
	var f := _fixture("fighter")
	var scene = f[0]; var es: AnimatedSprite2D = f[2]; var hero: Combatant = f[4]
	var saved_hold: float = BattleManager.presentation_hold
	BattleManager.presentation_hold = 0.62
	scene._hitstop_seconds = 0.07
	scene._last_lunge_length = 0.57
	assert_not_null(scene._play_class_attack_fx(hero, es, 1.0, -1.0, FULL), "CONTROL: the Fighter's signature must draw")
	assert_eq(BattleManager.presentation_hold, 0.62, "a class attack style moved the stage hold (turn pacing)")
	assert_eq(scene._hitstop_seconds, 0.07, "a class attack style moved the hit-stop")
	assert_eq(scene._last_lunge_length, 0.57, "a class attack style moved the lunge")
	BattleManager.presentation_hold = saved_hold
	for path in ["res://src/battle/AttackFxProfiles.gd", "res://src/battle/AttackSignatureFx.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for word in ["BattleManager", "time_scale =", "_hitstop_seconds", "speed_scale", "take_damage", "current_hp", "sprite_frames"]:
			assert_false(src.contains(word), "%s touches '%s' — the style must not reach pacing or damage" % [path, word])


## ---- 5. where it stays out ----

func test_monsters_abilities_the_toggle_and_the_off_tier_draw_nothing() -> void:
	Engine.time_scale = 0.5
	var f := _fixture("rogue")
	var scene = f[0]; var es: AnimatedSprite2D = f[2]; var hero: Combatant = f[4]
	assert_not_null(scene._play_class_attack_fx(hero, es, 0.5, -1.0, FULL), "CONTROL: the Rogue's plain attack must draw")
	assert_null(scene._play_class_attack_fx(hero, es, 0.5, -1.0, OFF), "the class style drew at the OFF tier (4x+, turbo, console)")
	scene._current_ability_id = "steal"
	assert_null(scene._play_class_attack_fx(hero, es, 0.5, -1.0, FULL), "the class style drew over an ability's own picture")
	scene._current_ability_id = ""
	GameState.battle_fx_flags["class_attack_fx"] = false
	assert_null(scene._play_class_attack_fx(hero, es, 0.5, -1.0, FULL), "FX: Class Attack Style OFF still drew")
	GameState.battle_fx_flags.erase("class_attack_fx")
	var monster := Combatant.new()
	autofree(monster)
	monster.set_meta("monster_type", "goblin")
	monster.job = {"id": "fighter"}
	assert_null(scene._play_class_attack_fx(monster, es, 0.5, -1.0, FULL), "a monster's swing drew a hero class's style")
	## The real contact path calls it: the hook is in _delayed_play_hit_fx, after the weapon spark.
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	var at := src.find("func _delayed_play_hit_fx(")
	var body := src.substr(at, src.find("\nfunc ", at + 1) - at)
	assert_true(body.contains("_play_class_attack_fx(by, target_sprite, w, kb_dir, jt)"), "the contact no longer draws the class style")
