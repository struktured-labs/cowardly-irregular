extends GutTest

## The village library's field guides (data/library_books.json). Every book must resolve: parse,
## stand on a walkable cell nobody else is using, survive the placement sweep where it was authored,
## and hand ReadableProp pages with their control tokens resolved. The page-fit guard
## (test_every_readable_page_fits_its_panel) measures these props too, because they are ReadableProps
## in the built room.

const LIBRARY := "res://src/maps/interiors/HarmoniaLibraryInterior.gd"
const TOKEN_RE := "\\{[a-z_]+\\}"

var _vp: SubViewport = null


func _build_library() -> Node2D:
	var scr = load(LIBRARY)
	_vp = SubViewport.new()
	_vp.size = Vector2i(64, 64)
	_vp.world_2d = World2D.new()
	add_child_autofree(_vp)
	var n: Node2D = scr.new()
	_vp.add_child(n)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return n


func test_the_book_file_parses_and_ids_are_unique() -> void:
	var books: Array = LibraryBooks.books()
	assert_gt(books.size(), 10, "the library should hold a real shelf of guides, found %d" % books.size())
	var seen := {}
	for b in books:
		var id := str((b as Dictionary).get("id", ""))
		assert_ne(id, "", "a book has no id")
		assert_false(seen.has(id), "duplicate book id '%s'" % id)
		seen[id] = true


func test_every_book_belongs_to_a_shelf_and_has_pages() -> void:
	var shelf_ids := {}
	for s in LibraryBooks.shelves():
		shelf_ids[str((s as Dictionary).get("id", ""))] = true
		assert_true(Color.html_is_valid(str((s as Dictionary).get("color", ""))), "shelf %s has no valid marker colour" % s.get("id", ""))
		assert_not_null(LibraryBooks.marker_texture(str(s.get("id", ""))), "shelf %s draws a floor marker" % s.get("id", ""))
	for b in LibraryBooks.books():
		var id := str(b.get("id", ""))
		assert_true(shelf_ids.has(str(b.get("shelf", ""))), "%s names an unknown shelf" % id)
		assert_ne(str(b.get("title", "")).strip_edges(), "", "%s has no title" % id)
		var pages: Array = b.get("pages", [])
		assert_gt(pages.size(), 0, "%s has no pages" % id)
		for p in pages:
			assert_ne(str((p as Dictionary).get("heading", "")).strip_edges(), "", "%s has a page with no heading" % id)
			assert_ne(str((p as Dictionary).get("body", "")).strip_edges(), "", "%s has a page with no body" % id)


func test_every_book_resolves_to_pages_with_no_raw_tokens() -> void:
	var re := RegEx.create_from_string(TOKEN_RE)
	for b in LibraryBooks.books():
		var id := str(b.get("id", ""))
		var pages: Array = LibraryBooks.pages_for(id)
		assert_gt(pages.size(), 0, "%s resolves to no pages" % id)
		for p in pages:
			for key in ["heading", "body"]:
				var txt := str((p as Dictionary)[key])
				assert_null(re.search(txt), "%s: an unresolved {token} is left in a %s: %s" % [id, key, txt.left(60)])


func test_a_gated_page_follows_its_file() -> void:
	var gated := 0
	for b in LibraryBooks.books():
		var all_pages: Array = b.get("pages", [])
		var kept: int = LibraryBooks.pages_for(str(b.get("id", ""))).size()
		var want := 0
		for p in all_pages:
			if FileAccess.file_exists(str((p as Dictionary).get("requires", ""))) or str((p as Dictionary).get("requires", "")) == "":
				want += 1
			else:
				gated += 1
		assert_eq(kept, want, "%s keeps the pages whose required file exists" % b.get("id", ""))
	assert_true(LibraryBooks.page_available({}), "an ungated page is always shown")
	assert_false(LibraryBooks.page_available({"requires": "res://nope/not_a_file.gd"}), "a page whose file is absent is dropped")
	assert_true(LibraryBooks.page_available({"requires": LIBRARY}), "a page whose file exists is kept")


func test_book_cells_are_walkable_unique_and_clear_of_the_cast() -> void:
	var layout: Array = HarmoniaLibraryInterior.LIBRARY_LAYOUT
	var seen := {}
	for b in LibraryBooks.books():
		var id := str(b.get("id", ""))
		var cell := LibraryBooks.cell_of(b)
		assert_true(cell.x >= 0 and cell.y >= 0, "%s has no cell" % id)
		assert_true(InteriorPlacementSweep._is_cell_walkable(cell, layout), "%s stands on a wall or shelf at %s" % [id, str(cell)])
		assert_false(seen.has(cell), "%s shares %s with %s" % [id, str(cell), str(seen.get(cell, ""))])
		seen[cell] = id


func test_every_book_is_in_the_built_room_where_it_was_authored() -> void:
	var lib: Node2D = await _build_library()
	assert_not_null(lib, "the library built")
	var by_name := {}
	for n in lib.npcs.get_children():
		by_name[str(n.name)] = n
	for b in LibraryBooks.books():
		var id := str(b.get("id", ""))
		assert_true(by_name.has("Guide_" + id), "%s is not in the room" % id)
		if not by_name.has("Guide_" + id):
			continue
		var prop: ReadableProp = by_name["Guide_" + id]
		var want: Vector2 = lib._examine_px(LibraryBooks.cell_of(b))
		assert_eq(prop.position, want, "%s was moved by the placement sweep (now %s, authored %s): pick a clearer cell" % [id, str(prop.position), str(want)])
		var entries: Array = prop._fetch_entries()
		assert_eq(entries, LibraryBooks.pages_for(id), "%s opens with its pages" % id)
	lib.queue_free()
	await get_tree().process_frame


func test_the_existing_cast_and_examines_are_still_in_the_room() -> void:
	var lib: Node2D = await _build_library()
	var names: Array = []
	for n in lib.npcs.get_children():
		names.append(str(n.name))
	for must in ["Examine_harmonia_library_catalog", "Examine_harmonia_library_returns"]:
		assert_true(names.has(must), "%s is still placed" % must)
	lib.queue_free()
	await get_tree().process_frame


func test_a_guide_yields_to_an_existing_examine() -> void:
	var lib := HarmoniaLibraryInterior.new()
	autofree(lib)
	lib.npcs = Node2D.new()
	lib.add_child(lib.npcs)
	var index := LibraryBooks.book("guide_index")
	assert_false(index.is_empty())
	if index.is_empty():
		return
	var plaque := ReadableProp.new()
	plaque.position = lib._examine_px(LibraryBooks.cell_of(index))
	lib.npcs.add_child(plaque)
	assert_eq(lib._place_field_guides(), LibraryBooks.books().size())
	var seen := {}
	for n in lib.npcs.get_children():
		assert_false(seen.has(n.position), "two prompts share %s" % str(n.position))
		seen[n.position] = true
