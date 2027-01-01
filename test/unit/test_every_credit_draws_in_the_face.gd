extends GutTest

## Every credit row is drawn by the pixel face itself. A character the face lacks falls to the fallback chain,
## which draws it at its own smaller size: the "©" in the FluidR3 and Godot rows stood half the height of the
## letters beside it at every Text Size (deploy's .947 credits pictures, 41492). adhoc tried a © glyph: the
## face's cells hold 5 columns and a 5-wide © reads as a boxed E or 8 (41567), so the rows say "(c)", the MIT
## licence's own spelling ("Copyright (c)").
##
## Rows come from _credits_content itself, for every world whose row set differs (0 = neither world row,
## 1 = both, 6 = End only), so a row added later is judged without this file changing.

const CreditsScript = preload("res://src/ui/CreditsSequence.gd")
const WORLDS: Array = [0, 1, 6]


func _rows(world: int) -> Array:
	var c: Node = CreditsScript.new()
	var rows: Array = c._credits_content(world)
	c.free()
	return rows


func test_control_the_rows_are_real_and_the_probe_can_refuse() -> void:
	var n := 0
	for w in WORLDS:
		n += _rows(w).size()
	assert_gt(n, 60, "CONTROL: the credits hand back their real rows (got %d), or every arm below passes on nothing" % n)
	assert_false(UiFont.draws("©"), "CONTROL: the face has no ©, so the probe can say no (if it ever gains one, this file's reason is gone)")
	assert_true(UiFont.draws("·") and UiFont.draws("—") and UiFont.draws("("), "CONTROL: the row separators and parentheses are the face's own")


func test_every_credit_character_is_drawn_by_the_face() -> void:
	var misses: Array = []
	for w in WORLDS:
		for row in _rows(w):
			var text: String = str(row.get("text", ""))
			for i in text.length():
				var ch := text[i]
				if not UiFont.draws(ch):
					var m := "world %d: '%s' (U+%04X) in \"%s\"" % [w, ch, ch.unicode_at(0), text]
					if not misses.has(m):
						misses.append(m)
	assert_eq(misses, [], "every credit character is the pixel face's own, or it draws smaller from the fallback: %s" % "; ".join(misses))


func test_the_licence_rows_keep_their_copyright_mark() -> void:
	var found := 0
	for row in _rows(0):
		var text: String = str(row.get("text", ""))
		if text.begins_with("Some instrument sounds") or text.begins_with("Godot Engine"):
			found += 1
			assert_true(text.contains("(c) "), "the licence row still credits its holders with a copyright mark: \"%s\"" % text)
	assert_eq(found, 2, "both licence rows (FluidR3, Godot) are in the roll")
