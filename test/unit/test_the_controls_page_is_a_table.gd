extends GutTest

## The F1 controls page lined its columns up with spaces, in a font whose letters are not one width,
## so every row started its Keyboard, Mouse and description columns somewhere else (picture: .947 at 100%).
## The page now draws those rows as a [table]; build_text() still pads the same cells for the text guards.

const Overlay := preload("res://src/ui/HowToPlayOverlay.gd")

var _saved_remote = null


func before_each() -> void:
	_saved_remote = KeyLabel.tv_remote
	KeyLabel.tv_remote = false


func after_each() -> void:
	KeyLabel.tv_remote = _saved_remote


func _page_text() -> String:
	var o: Control = Overlay.new()
	add_child_autofree(o)
	for c in o.get_children():
		if c is RichTextLabel:
			return (c as RichTextLabel).text
	return ""


## Visible words only: tags, table markup and the cell gap carry no words.
func _words(text: String) -> Array:
	var tags := RegEx.create_from_string("\\[/?(b|color|table|cell)(=[^\\]]*)?( [^\\]]*)?\\]")
	var out: Array = []
	for w in tags.sub(text.replace(Overlay.CELL_GAP, " "), " ", true).replace("\t", " ").replace("\n", " ").split(" ", false):
		out.append(w)
	out.sort()
	return out


func test_the_page_draws_its_columns_as_a_table() -> void:
	var page := _page_text()
	assert_ne(page, "", "PRECONDITION: the overlay built its RichTextLabel")
	assert_string_contains(page, "[table=4]", "the controls rows are a four-column table")
	assert_string_contains(page, "[table=3]", "and the autogrind rows a three-column one")
	var gap := RegEx.create_from_string("\\S {3,}\\S")
	var padded: Array = []
	for line in page.split("\n"):
		if gap.search(line) != null:
			padded.append(line)
	assert_eq(padded, [], "no line on the page lines its columns up with runs of spaces")


func test_every_row_fills_its_table() -> void:
	var t: String = Overlay.build_table_text()
	var rx := RegEx.create_from_string("\\[table=(\\d+)\\](.*?)\\[/table\\]")
	var found := rx.search_all(t)
	assert_eq(found.size(), 2, "CONTROL: the body holds the controls table and the autogrind table")
	for m in found:
		var n := int(m.get_string(1))
		var cells: int = m.get_string(2).count("[cell")
		assert_eq(cells % n, 0, "a %d-column table holds %d cells: a row is short, so every cell after it shifts a column" % [n, cells])
		assert_gt(cells, n * 2, "CONTROL: the table holds rows beyond its header")


func test_the_table_and_the_padded_text_say_the_same_words() -> void:
	var padded := _words(Overlay.build_text())
	var table := _words(Overlay.build_table_text())
	assert_gt(padded.size(), 200, "CONTROL: the body has its full word count")
	assert_eq(table, padded, "the page and build_text() render the same cells")


## Gamepad / Keyboard / Mouse sat over a fourth column with no name (cowir-main's read of the .960 pictures).
func test_every_column_has_a_header() -> void:
	var rx := RegEx.create_from_string("\\[table=(\\d+)\\](.*?)\\[/table\\]")
	var cell := RegEx.create_from_string("\\[cell[^\\]]*\\](.*?)\\[/cell\\]")
	var found := rx.search_all(Overlay.build_table_text())
	assert_eq(found.size(), 2, "CONTROL: the body holds the controls table and the autogrind table")
	for m in found:
		var n := int(m.get_string(1))
		var cells := cell.search_all(m.get_string(2))
		var blank: Array = []
		for i in mini(n, cells.size()):
			if _words(cells[i].get_string(1)).is_empty():
				blank.append(i + 1)
		assert_eq(blank, [], "a %d-column table's header names every column; blank: %s" % [n, blank])
