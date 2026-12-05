extends GutTest

## struktured 2026-12-01, playing the moonshot build: "def missing take dmg animations ... for mage and cleric
## at minimum". Cause: mage/hit.png and cleric/hit.png were April LoRA gap-fills of the OLD designs, so every hit
## swapped the artist's figure for a different character; the five meta jobs had no hit sheet at all (the hit
## played nothing and was skipped); the bard's hit was a four-frame freeze.
##
## Derived from data/jobs.json, so a job added later is held to it. For every playable job (and Snary, the
## companion): the loaded sheet HAS a hit animation with frames, the frames are the same figure as the job's
## idle (same ground line, same palette: a swapped-in character is the regression), the figure actually moves
## (a freeze is not a flinch), and BattleAnimator.play_hit() PLAYS it, one-shot, and reports completion.

const ANIMATOR := preload("res://src/battle/BattleAnimator.gd")
const JOBS_JSON := "res://data/jobs.json"
const GROUND_TOLERANCE_PX := 24  # guardian's own flinch dips 18 px below its idle's feet; the old mage's was 44 off
const SAME_FIGURE_SHARE := 0.6   # hit frame 0 pixels found in the idle palette: composed/own art 0.91-1.0, the old mage 0.04, the old cleric 0.16


func _jobs() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(JOBS_JSON))
	assert_true(parsed is Dictionary, "VOID: jobs.json did not parse")
	return (parsed as Dictionary).keys() if parsed is Dictionary else []


func _frame_image(sf: SpriteFrames, anim: StringName, idx: int) -> Image:
	var tex: Texture2D = sf.get_frame_texture(anim, idx)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


## Bottom row of the figure (first transparent-row-free scan from the foot up), -1 for an empty frame.
func _foot(img: Image) -> int:
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > 0.8:
				return y
	return -1


func _palette(sf: SpriteFrames, anim: StringName) -> Dictionary:
	var out: Dictionary = {}
	for i in sf.get_frame_count(anim):
		var img := _frame_image(sf, anim, i)
		for y in img.get_height():  # every pixel: a sparse palette misses the small dithered colours
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.8:
					out[c.to_html(false)] = true
	return out


func _share_in(img: Image, palette: Dictionary) -> float:
	var seen := 0
	var hit := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			if c.a > 0.8:
				seen += 1
				if palette.has(c.to_html(false)):
					hit += 1
	return float(hit) / float(seen) if seen > 0 else 0.0


func _differs(a: Image, b: Image) -> bool:
	return a.get_data() != b.get_data()


func test_every_playable_job_has_a_hit_that_is_the_same_figure_and_moves() -> void:
	var jobs := _jobs()
	assert_gte(jobs.size(), 14, "VOID: only %d jobs in jobs.json" % jobs.size())
	for job in jobs:
		var sf: SpriteFrames = HybridSpriteLoader.load_sprite_frames(null, str(job))
		assert_not_null(sf, "%s: no sprite frames" % job)
		if sf == null:
			continue
		assert_true(sf.has_animation("hit"), "%s has no 'hit' animation: a hit plays nothing for it" % job)
		if not sf.has_animation("hit"):
			continue
		var n := sf.get_frame_count("hit")
		assert_gte(n, 3, "%s hit has %d frames (a flinch needs 3+)" % [job, n])
		assert_false(sf.get_animation_loop("hit"), "%s hit loops; a flinch is one-shot" % job)
		assert_true(sf.has_animation("idle"), "VOID: %s has no idle to compare against" % job)
		var idle0 := _frame_image(sf, "idle", 0)
		var idle_foot := _foot(idle0)
		var palette := _palette(sf, "idle")
		var distinct := false
		var first: Image = null
		for i in n:
			var img := _frame_image(sf, "hit", i)
			assert_not_null(img, "%s hit frame %d has no texture" % [job, i])
			if img == null:
				continue
			var foot := _foot(img)
			assert_gt(foot, -1, "%s hit frame %d is empty" % [job, i])
			assert_lte(absi(foot - idle_foot), GROUND_TOLERANCE_PX, "%s hit frame %d stands on y=%d but its idle on y=%d: a different figure" % [job, i, foot, idle_foot])
			if first == null:
				first = img
				var share := _share_in(img, palette)
				assert_gte(share, SAME_FIGURE_SHARE, "%s hit shows a different character than its idle: only %.0f%% of its pixels are the idle's colours" % [job, share * 100.0])
			elif _differs(first, img):
				distinct = true
		assert_true(distinct, "%s hit is %d identical frames: a freeze, not a flinch" % [job, n])


## The companion has no job sheet: Snary's battle sprite comes from the monster ledger.
func test_snary_has_a_hit() -> void:
	var sf: SpriteFrames = HybridSpriteLoader.load_monster_sprite_frames("prince_snary")
	assert_not_null(sf, "Snary's battle sheet did not load")
	if sf == null:
		return
	assert_true(sf.has_animation("hit"), "Snary has no hit animation")
	assert_gte(sf.get_frame_count("hit"), 1, "Snary's hit has no frames")


## It really PLAYS: play_hit() puts the 'hit' sheet on the sprite, one-shot, and fires its completion.
func test_play_hit_plays_the_hit_sheet_and_completes_for_every_job() -> void:
	var rigs: Array = []
	for job in _jobs():
		var sf: SpriteFrames = HybridSpriteLoader.load_sprite_frames(null, str(job))
		if sf == null:
			continue
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = sf
		add_child_autofree(sprite)
		sprite.play("idle")
		var animator: ANIMATOR = ANIMATOR.new()
		animator.setup(sprite)
		add_child_autofree(animator)
		var done := [false]
		animator.play_hit(func() -> void: done[0] = true)
		assert_eq(String(sprite.animation), "hit", "%s: play_hit() left the sprite on '%s'" % [job, sprite.animation])
		assert_true(sprite.is_playing(), "%s: the hit is not playing" % job)
		assert_eq(animator.current_state, ANIMATOR.AnimState.HIT, "%s: animator is not in the HIT state" % job)
		rigs.append([str(job), sprite, done])
	assert_gte(rigs.size(), 14, "VOID: only %d jobs loaded" % rigs.size())
	await get_tree().create_timer(1.2).timeout
	for rig in rigs:
		assert_true(rig[2][0], "%s: the hit never completed (a chain waiting on it would stall)" % rig[0])
