extends RefCounted
class_name LibraryBooks

## The village library's field guides: one ReadableProp per book, content in
## data/library_books.json. Pages are authored with control tokens ({confirm},
## {advance}, ...) and resolved through TutorialHints at READ time, so a rebind
## or a connected pad is reflected the next time a book is opened.
##
## A page may carry "requires": a res:// path. The page is dropped when that file is
## absent. It lets a guide describe a feature (the recipe book) only in builds that have it.
##
## Describes what the game does today; if a mechanic changes, change its page here.

const PATH := "res://data/library_books.json"

static var _cache: Dictionary = {}


static func load_all() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("[LibraryBooks] %s did not parse as an object" % PATH)
		return {"shelves": [], "books": []}
	_cache = parsed
	return _cache


static func books() -> Array:
	return load_all().get("books", [])


static func shelves() -> Array:
	return load_all().get("shelves", [])


static func book(book_id: String) -> Dictionary:
	for b in books():
		if str((b as Dictionary).get("id", "")) == book_id:
			return b
	return {}


static func cell_of(b: Dictionary) -> Vector2i:
	var c: Array = b.get("cell", [])
	if c.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(c[0]), int(c[1]))


## True when a page should be shown in this build.
static func page_available(page: Dictionary) -> bool:
	var req := str(page.get("requires", ""))
	return req == "" or FileAccess.file_exists(req)


## The pages of one book, ready for ReadableProp: tokens resolved, gated pages dropped.
static func pages_for(book_id: String) -> Array:
	var out: Array = []
	for p in book(book_id).get("pages", []):
		var page: Dictionary = p
		if not page_available(page):
			continue
		out.append({
			"heading": TutorialHints.resolve_tokens(str(page.get("heading", ""))),
			"body": TutorialHints.resolve_tokens(str(page.get("body", ""))),
		})
	return out


## The little closed book drawn on the floor where a guide waits, tinted by its shelf, so a
## reader can see where the books are before the name label appears.
static func marker_texture(shelf_id: String) -> ImageTexture:
	var hex := "#c8a050"
	for sh in shelves():
		if str((sh as Dictionary).get("id", "")) == shelf_id:
			hex = str((sh as Dictionary).get("color", hex))
	var cover := Color.html(hex)
	var dark := cover.darkened(0.45)
	var img := Image.create(14, 11, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(0, 10):
		for x in range(0, 13):
			var edge: bool = x == 0 or y == 0 or x == 12 or y == 9
			img.set_pixel(x, y, dark if edge else cover)
	for y in range(1, 9):
		img.set_pixel(2, y, dark)
	for x in range(4, 11):
		img.set_pixel(x, 3, cover.lightened(0.35))
		img.set_pixel(x, 5, cover.lightened(0.2))
	for x in range(1, 13):
		img.set_pixel(x, 10, Color(0.93, 0.88, 0.74))
	return ImageTexture.create_from_image(img)
