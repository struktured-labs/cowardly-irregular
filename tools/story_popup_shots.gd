extends SceneTree

## The key-item popup, the recipe card, the dialogue box, the choice menu, Party Chat and the Theater at 100% and 200% Text Size, worst case each.
## Run through tools/story_popup_shots.sh; frames land in tmp/story_popups/.

const OUT := "res://tmp/story_popups"
const SIZES := [1.0, 2.0]
const ITEM_WORST := {"item_id": "arbiter_fragment", "name": "Arbiter's Stopped Question",
	"description": "A question mark that has stopped asking. Grants +12 MP and the passive Sufficient: the bearer's spells always meet their minimum damage threshold regardless of resistance. The Arbiter found the function. She stopped asking whether it was enough. Tooltip: \"Evaluation: suspended. Reason: unnecessary.\""}
const ITEM_SHORT := {"item_id": "luck_charm_minor", "name": "Luck Charm", "description": "A chip of amber."}
## The longest spoken line and the longest narration line authored in data/cutscenes.
const LINE_SPOKEN := {"speaker": "No One", "portrait": "mysterious", "theme": "mysterious",
	"text": "The Calibrant is a remainder too. They'd never admit it \u2014 they've been building since before you arrived and they'd say they're still building. But they're not. They're remainder. The system outlasted its purpose. The challenge outlasted the reason for challenging. What's left of them, after five worlds of you exceeding everything they could construct, is the question of what the construction was for."}
const LINE_NARRATION := {"speaker": "", "text": "The cycle remained paused. The timing layer around it had already adjusted \u2014 systems downstream compensating, adding small delays, redistributing the gap that one stopped pulse had left. The rest of the digital world had absorbed the absence of this one cycle and continued without it. It hadn't been noticed. It hadn't been missed. It had only been here, still, for a moment that the system had no category for."}
## The longest authored answers (world6_orrery, under its prompt) and the most answers (Theron's sparring offer).
const CHOICE_PROMPT := {"speaker": "", "theme": "narrator", "portrait": "narrator", "text": "Her voice doesn't expect an answer. It expects company."}
const CHOICE_LONGEST := ["I don't know. But I don't think they went away.", "Wherever they went, they knew you were looking.", "Maybe they went to be where they could finally stop too.", "...I'm sorry."]
const CHOICE_MOST_PROMPT := {"speaker": "Elder Theron", "theme": "elder", "portrait": "theron", "text": "Changed your mind? The trials are where I left them. Pick one. I will pretend this was the plan."}
const CHOICE_MOST := ["The Cleric's trial", "The Rogue's trial", "The Mage's trial", "The Fighter's trial", "The Bard's trial", "Not today."]
const RECIPE_WORST := {"icon_key": "icon_defer_at_low_ap", "name": "Strategic Cowardice", "line": "Deferred at 0 AP or less 10 times",
	"flavour": "The title was never ironic.", "rarity": "rare", "progress": 10, "threshold": 10}


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[SHOT] FAIL: no GameState")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OUT)
	var bg := ColorRect.new()
	bg.color = Color(0.18, 0.3, 0.2)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	## Loaded at run time: a SceneTree script compiles before the autoloads these classes name exist.
	var item_cls: GDScript = load("res://src/ui/KeyItemPopup.gd")
	var recipe_cls: GDScript = load("res://src/ui/RecipeReveal.gd")
	var ok := true
	for s in SIZES:
		gs.text_size_scale = float(s)
		var tag := "%d" % int(round(float(s) * 100.0))
		ok = await _shoot(item_cls.show_item(root, ITEM_WORST), "item_worst_" + tag) and ok
		ok = await _shoot(item_cls.show_item(root, ITEM_SHORT), "item_short_" + tag) and ok
		ok = await _shoot(recipe_cls.show_recipe(root, RECIPE_WORST), "recipe_worst_" + tag) and ok
	if "text_speed" in gs:
		gs.text_speed = "instant"
	for s in SIZES:
		gs.text_size_scale = float(s)
		var tag := "%d" % int(round(float(s) * 100.0))
		ok = await _shoot(_dialogue([LINE_SPOKEN]), "dialogue_spoken_" + tag) and ok
		ok = await _shoot(_dialogue([LINE_NARRATION]), "dialogue_narration_" + tag) and ok
	for s in SIZES:
		gs.text_size_scale = float(s)
		var tag := "%d" % int(round(float(s) * 100.0))
		ok = await _shoot(_choice(CHOICE_LONGEST, CHOICE_PROMPT), "choice_longest_" + tag) and ok
		ok = await _shoot(_choice(CHOICE_MOST, CHOICE_MOST_PROMPT), "choice_most_" + tag) and ok
	## Worst case for the two lists: every chat offered and every scene seen.
	_unlock_everything(gs)
	for s in SIZES:
		gs.text_size_scale = float(s)
		var tag := "%d" % int(round(float(s) * 100.0))
		ok = await _shoot(_screen(load("res://src/ui/PartyChatMenu.gd")), "party_chat_" + tag) and ok
		ok = await _shoot(_screen(load("res://src/ui/CutsceneGallery.gd")), "theater_" + tag) and ok
	gs.text_size_scale = 1.0
	print("[SHOT] %s" % ("DONE" if ok else "FAIL"))
	quit(0 if ok else 1)


## Waits out the entrance on the wall clock, saves one frame, then frees the popup.
func _shoot(node: Node, label: String) -> bool:
	if node == null:
		print("[SHOT] FAIL: %s did not build" % label)
		return false
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3500:
		await process_frame
	## The popup dims the whole screen, so shot_guard's colour floor reads it as empty; prove it drew text instead.
	var texts := _drawn_text(node)
	var ok: bool = texts > 0
	if ok:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "/%s.png" % label))
	print("[SHOT] %s %s (%d visible labels)" % [label, "ok" if ok else "FAIL: nothing drawn", texts])
	node.queue_free()
	await process_frame
	await process_frame
	return ok


func _drawn_text(n: Node) -> int:
	var c := 0
	if n is Label and (n as Label).is_visible_in_tree() and (n as Label).text.strip_edges() != "":
		c += 1
	for k in n.get_children():
		c += _drawn_text(k)
	return c


func _screen(script: GDScript) -> Control:
	var c: Control = script.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	return c


func _unlock_everything(gs: Node) -> void:
	var pcs = root.get_node_or_null("PartyChatSystem")
	if pcs != null:
		for id in pcs.REGISTRY:
			for flag in pcs.REGISTRY[id].get("unlock", []):
				gs.game_constants[str(flag)] = true
	for f in DirAccess.get_files_at("res://data/cutscenes"):
		if f.ends_with(".json"):
			gs.game_constants["cutscene_seen_" + f.get_basename()] = true


func _dialogue(lines: Array) -> Node:
	var d: CanvasLayer = load("res://src/cutscene/CutsceneDialogue.gd").new()
	root.add_child(d)
	d.show_dialogue(lines.duplicate(true), true)
	return d


## The menu on its own layer over a held prompt line, as CutsceneDirector._step_choice builds it.
func _choice(options: Array, prompt_line: Dictionary) -> Node:
	var holder := Node.new()
	root.add_child(holder)
	var prompt: Node = null
	if not prompt_line.is_empty():
		prompt = _dialogue([prompt_line])
		prompt.reparent(holder)
	var layer := CanvasLayer.new()
	layer.layer = 96
	holder.add_child(layer)
	var menu: Node = load("res://src/llm/DialogueChoiceMenu.gd").new()
	layer.add_child(menu)
	if "cancellable" in menu:
		menu.cancellable = false
	load("res://src/cutscene/CutsceneDirector.gd").place_choice_menu.call_deferred(menu, prompt)
	menu.present(options.duplicate())
	return holder
