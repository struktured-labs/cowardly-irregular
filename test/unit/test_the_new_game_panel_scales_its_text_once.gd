extends GutTest

## The New Game panel grows with Text Size by scaling the WHOLE panel (CharacterCreationScreen.panel_scale), because its
## rows, values and arrows sit at absolute x. On 11-30 (96911f7cf) the panel's fonts became TextScale.scaled(14), so
## they grew a second time: at 200% the 3x face drew inside a 1.52x panel while the title, still a literal 18, did not,
## and adhoc's text-fit sweep found the hint bar 1080 px wide in a 620 panel, "Fighter / Rogue" outside the preview
## box and START ADVENTURE touching SKIP; at 80% the 1x face in a 0.8x panel drew the text at half its size.
## Now every font on the panel is one size at every Text Size, and the panel's scale is the only thing that grows.

const CreationScript = preload("res://src/ui/CharacterCreationScreen.gd")
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]

var _orig_scale: float = 1.0


func before_each() -> void:
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale


func _build_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var cc = CreationScript.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(cc)
	await wait_frames(3)
	return cc


## Every visible Label on the panel in build order, as "text @ size". Not keyed by node path: unnamed nodes get fresh
## "@Label@N" names in every build, so a path key would match nothing and the arm below would compare zero pairs.
func _sizes(cc: Control) -> Array:
	var out: Array = []
	var stack: Array = [cc._panel]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		for c in n.get_children():
			stack.append(c)
			if c is Label and (c as Label).visible:
				out.append([(c as Label).text, (c as Label).get_theme_font_size("font_size")])
	return out


func test_every_panel_font_is_the_same_size_at_every_text_size() -> void:
	var base: Array = _sizes(await _build_at(1.0))
	assert_gt(base.size(), 20, "CONTROL: the panel's labels were found at 100%% (%d)" % base.size())
	for s in PRESETS:
		var got: Array = _sizes(await _build_at(s))
		assert_eq(got.size(), base.size(), "CONTROL: the same labels at %s" % s)
		var moved: Array = []
		for i in mini(got.size(), base.size()):
			if got[i][1] != base[i][1]:
				moved.append("'%s' %d->%d" % [base[i][0], base[i][1], got[i][1]])
		assert_eq(moved, [], "at Text Size %s the panel scales, so no font on it may also grow: %s" % [s, moved])


func test_control_the_panel_itself_grows_with_text_size() -> void:
	## The premise: with the fonts fixed, the panel's scale must be what carries Text Size.
	var seen: Array = []
	for s in PRESETS:
		var cc: Control = await _build_at(s)
		seen.append((cc._panel as Control).scale.x)
	for i in range(1, seen.size()):
		assert_gt(seen[i], seen[i - 1], "CONTROL: the panel grows at every Text Size step: %s" % [seen])
