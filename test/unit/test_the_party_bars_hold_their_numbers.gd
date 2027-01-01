extends GutTest

## The PARTY panel drew each HP number on the seam between the HP and MP bars and each MP number below the
## MP bar, over bars the default theme painted grey on grey (a full bar looked empty). A 5-member party
## used 16/12px bars for a 15/13px label anchored INSIDE them, so the label outgrew its bar downward.
## The number is centred on its bar, and the bar is styled (dark track, green / blue fill) and clipped.
## .862: the ruled 12 px MP bar still cut the 14 px of digits the pixel face draws, so a bar is now at least its drawn digits + 2.

const UIM := preload("res://src/battle/BattleUIManager.gd")

var _saved: Array = []


func before_each() -> void:
	_saved = BattleManager.player_party.duplicate()


func after_each() -> void:
	BattleManager.player_party.assign(_saved.filter(func(x): return is_instance_valid(x)))


func _party(n: int) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for i in n:
		var c := Combatant.new()
		c.initialize({"name": "PC%d" % i, "max_hp": 1948, "max_mp": 132, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
		add_child_autofree(c)
		out.append(c)
	return out


func _box(party: Array[Combatant]) -> VBoxContainer:
	BattleManager.player_party.assign(party)
	var holder := Control.new()
	holder.size = Vector2(200, 400)
	add_child_autofree(holder)
	var box: VBoxContainer = UIM.new(null)._create_character_status_box(0, party[0])
	box.custom_minimum_size = Vector2(190, 0)
	holder.add_child(box)
	return box


func test_each_number_fits_inside_its_bar_for_a_full_party() -> void:
	var box := _box(_party(5))
	await wait_physics_frames(2)
	var bad: Array[String] = []
	for pair in [["HP", "HPLabel"], ["MP", "MPLabel"]]:
		var bar: ProgressBar = box.get_node_or_null(pair[0])
		var label: Label = bar.get_node_or_null(pair[1]) if bar else null
		if bar == null or label == null:
			bad.append("%s/%s missing (BattleScene and two tests resolve this exact path)" % pair)
			continue
		## The label's line box is ~2x the digits (the fallback chain); it must be centred ON the bar and
		## grow both ways. Anchored full-rect it grew down from the bar's top, onto the next bar.
		if not (is_equal_approx(label.anchor_top, 0.5) and is_equal_approx(label.anchor_bottom, 0.5) \
				and label.grow_vertical == Control.GROW_DIRECTION_BOTH):
			bad.append("%s number is not centred on its bar (anchors %.1f/%.1f), so its oversized line box drops below it" % [pair[0], label.anchor_top, label.anchor_bottom])
		if not bar.clip_contents:
			bad.append("%s does not clip, so an overflow lands on the next bar" % pair[0])
	assert_eq(bad, [] as Array[String], "the HP/MP numbers must sit inside their own bars: %s" % str(bad))


func test_each_bar_has_a_fill_that_reads_as_a_bar() -> void:
	var box := _box(_party(5))
	for name_ in ["HP", "MP"]:
		var bar: ProgressBar = box.get_node(name_)
		assert_true(bar.has_theme_stylebox_override("fill") and bar.has_theme_stylebox_override("background"),
			"%s must not use the default grey-on-grey theme, where a full bar looks empty" % name_)
	var hp_fill: StyleBoxFlat = (box.get_node("HP") as ProgressBar).get_theme_stylebox("fill")
	var mp_fill: StyleBoxFlat = (box.get_node("MP") as ProgressBar).get_theme_stylebox("fill")
	assert_ne(hp_fill.bg_color, mp_fill.bg_color, "HP and MP read apart at a glance")


## controller 26234: at 200% the battle PARTY panel cut its "HP: 90/90" glyphs, because the bars kept the ruled 22/18 (16/12)
## while their numbers scaled. Each bar now grows with its number; at 100% it is still the ruled bar.
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const SLACK := 0.5


func _presets() -> Array:
	var p: Array = (load(SETTINGS) as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	return p


func _measure(s: float, members: int) -> Dictionary:
	var saved := float(GameState.text_size_scale)
	GameState.text_size_scale = s
	var box := _box(_party(members))
	GameState.text_size_scale = saved
	await wait_physics_frames(2)
	var out := {}
	for pair in [["HP", "HPLabel"], ["MP", "MPLabel"]]:
		var bar: ProgressBar = box.get_node(pair[0])
		var label: Label = bar.get_node(pair[1])
		var px: int = label.get_theme_font_size("font_size")
		out[pair[0]] = {"bar": bar.size.y, "px": px, "pixel_face": UiFont.is_installed() and UiFont.of(label) in [UiFont.display(), UiFont.display(true)]}
	return out


func test_the_floor_names_what_this_file_drives() -> void:
	assert_true(UIM.new(null).has_method("_create_character_status_box"), "BattleUIManager._create_character_status_box must exist")
	assert_true(UIM.new(null).has_method("bar_height_for_text"), "BattleUIManager.bar_height_for_text must exist")
	assert_true(UIM.new(null).has_method("digits_ink_height"), "BattleUIManager.digits_ink_height must exist")


## Arm 1: the numbers' font really grows with Text Size, or the fit arm below judges nothing.
func test_the_numbers_grow_with_the_text() -> void:
	for members in [4, 5]:
		var base: Dictionary = await _measure(1.0, members)
		var grew := 0
		for s in _presets():
			if float(s) <= 1.0:
				continue
			var m: Dictionary = await _measure(float(s), members)
			for k in ["HP", "MP"]:
				assert_gt(int(m[k]["px"]), int(base[k]["px"]), "@%s x%d the %s number's font grew" % [s, members, k])
				grew += 1
		assert_gt(grew, 0, "CONTROL x%d: a preset above 100%% was judged" % members)


## Arm 2 (THE DEFECT, .862): the digits the pixel face DRAWS fit their built bar with a pixel above and below, at every Text Size.
## At 100% a 5-member MP number drew 14 px of digits (7 rows at 2x) in a 12 px bar, cut on every member.
func test_each_bar_holds_the_digits_it_draws_at_every_text_size() -> void:
	var bad: Array = []
	var judged := 0
	for members in [4, 5]:
		for s in _presets():
			var m: Dictionary = await _measure(float(s), members)
			for k in ["HP", "MP"]:
				if not bool(m[k]["pixel_face"]):
					bad.append("@%s x%d the %s number is not drawn by the pixel face, so its drawn height is not 7 rows" % [s, members, k])
					continue
				var ink: int = UiFont.ROWS * UiFont.scale_for(int(m[k]["px"]))
				judged += 1
				if float(m[k]["bar"]) < float(ink + 2) - SLACK:
					bad.append("@%s x%d %s bar %.0f px holds %d px of drawn digits (%d px number) + 2" % [s, members, k, m[k]["bar"], ink, m[k]["px"]])
	assert_gt(judged, 3, "CONTROL: bars were judged")
	assert_eq(bad, [], "a party bar holds the digits it draws at every Text Size:\n%s" % "\n".join(PackedStringArray(bad)))


## The ruled growth still holds: a bar never takes a smaller share of its grown number than its ruled height gave it at 100%.
func test_each_bar_still_grows_with_its_number() -> void:
	var bad: Array = []
	for members in [4, 5]:
		for s in _presets():
			var m: Dictionary = await _measure(float(s), members)
			for k in ["HP", "MP"]:
				var ruled: float = {"HP": 22.0, "MP": 18.0}[k] if members <= 4 else {"HP": 16.0, "MP": 12.0}[k]
				var base_px: float = float(UIM.HP_NUMBER_PX if k == "HP" else UIM.MP_NUMBER_PX)
				var need: float = ruled * maxf(1.0, float(m[k]["px"]) / base_px)
				if float(m[k]["bar"]) < need - SLACK:
					bad.append("@%s x%d %s bar %.0f px, the ruled growth needs %.1f" % [s, members, k, m[k]["bar"], need])
	assert_eq(bad, [], "a party bar grows with its number:\n%s" % "\n".join(PackedStringArray(bad)))


## CONTROL: at 100% the bars are the ruled 22/18 and 16, with the 5-member MP bar raised to hold its digits.
func test_at_100_percent_the_bars_are_the_ruled_bars() -> void:
	var four: Dictionary = await _measure(1.0, 4)
	var five: Dictionary = await _measure(1.0, 5)
	assert_almost_eq(float(four["HP"]["bar"]), 22.0, 0.01, "4-party HP bar")
	assert_almost_eq(float(four["MP"]["bar"]), 18.0, 0.01, "4-party MP bar")
	assert_almost_eq(float(five["HP"]["bar"]), 16.0, 0.01, "5-party HP bar")
	## Derived: at nominal 9 the 14 px number draws 14 px of digits and needs 16; at 10 it draws 7 and the ruled 12 holds it.
	var mp_ink: int = UiFont.ROWS * UiFont.scale_for(int(five["MP"]["px"]))
	assert_almost_eq(float(five["MP"]["bar"]), maxf(12.0, float(mp_ink + 2)), 0.01, "5-party MP bar: the ruled 12, raised to hold %d px of drawn digits (.862)" % mp_ink)
	var small: Dictionary = await _measure(0.8, 5)
	assert_almost_eq(float(small["HP"]["bar"]), 16.0, 0.01, "80% never shrinks a bar under its ruled height")
