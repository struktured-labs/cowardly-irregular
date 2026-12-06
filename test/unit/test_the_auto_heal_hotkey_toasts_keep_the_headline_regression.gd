extends GutTest

## #525: the H hotkey reports through AutoHeal.announce, one toast per result line. Toast keeps at most
## Toast.MAX_STACK and hides the OLDEST at once when one more arrives, so a six-line result hid its own
## headline (MP spent) the frame it was shown. Now the headline and the last line (who is still hurt) always
## survive and the detail between fills the remaining rows, at every Text Size the game offers.

const TEXT_SCALES := [0.8, 1.0, 1.25, 1.5, 2.0]
const WORST := [
	"Auto-Heal: 142 MP spent",
	"Revived Rogue (250/1000 HP), Bard (250/1000 HP)",
	"Fighter +812, Cleric +377, Mage +640",
	"Cured Mage (poison, blind), Fighter (silence)",
	"Used Phoenix Down x2, Hi-Potion x1, Antidote x1",
	"Out of MP and items: 1 still hurt, 1 still ailing",
]

var _host: Control


func before_each() -> void:
	_clear_toasts()
	_host = Control.new()
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(_host)


func after_each() -> void:
	_clear_toasts()
	if GameState:
		GameState.text_size_scale = 1.0


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


## The text of every toast still on screen, in stack order.
func _shown() -> Array:
	var out: Array = []
	for l in Toast._active_layers:
		if is_instance_valid(l) and (l as CanvasLayer).visible:
			var lbl := l.get_node_or_null("Text") as Label
			if lbl != null:
				out.append(lbl.text)
	return out


func test_the_sweep_matches_the_shipped_presets() -> void:
	var presets: Array = load("res://src/ui/SettingsMenu.gd").TEXT_SIZE_PRESETS
	assert_eq(TEXT_SCALES, presets, "this file sweeps %s but SettingsMenu offers %s" % [str(TEXT_SCALES), str(presets)])


## CONTROL: the stack really is smaller than the worst result, or this file guards nothing.
func test_the_worst_result_is_longer_than_the_toast_stack() -> void:
	assert_gt(WORST.size(), Toast.MAX_STACK, "PRECONDITION: six lines against a stack of %d" % Toast.MAX_STACK)


## CONTROL: the reader can see toasts at all — a short result shows every line.
func test_a_short_result_shows_every_line() -> void:
	AutoHeal.announce(_host, {"ok": true, "lines": ["Auto-Heal: 12 MP spent", "Fighter +300"]})
	assert_eq(_shown(), ["Auto-Heal: 12 MP spent", "Fighter +300"])


func test_the_headline_and_who_is_still_hurt_survive_at_every_text_size() -> void:
	var bad: Array[String] = []
	for scale in TEXT_SCALES:
		_clear_toasts()
		if GameState:
			GameState.text_size_scale = scale
		AutoHeal.announce(_host, {"ok": true, "lines": WORST})
		var shown := _shown()
		for must in [WORST[0], WORST[WORST.size() - 1]]:
			if not shown.has(must):
				bad.append("%.2fx: '%s' not on screen (shown: %s)" % [scale, must, str(shown)])
		if not shown.is_empty() and shown[0] != WORST[0]:
			bad.append("%.2fx: the headline is not first: %s" % [scale, str(shown)])
	assert_eq(bad, [] as Array[String], "the hotkey's result lost a line it must keep: %s" % [" | ".join(bad)])


## Lines kept beyond those two are the result's own, in its order: nothing reordered or invented.
func test_the_detail_kept_stays_in_order() -> void:
	AutoHeal.announce(_host, {"ok": true, "lines": WORST})
	var shown := _shown()
	var last := -1
	for s in shown:
		var at := WORST.find(s)
		assert_gt(at, last, "toast '%s' is out of the result's order: %s" % [s, str(shown)])
		last = at
	assert_eq(shown.size(), Toast.MAX_STACK, "every row the stack allows is used: %s" % str(shown))
