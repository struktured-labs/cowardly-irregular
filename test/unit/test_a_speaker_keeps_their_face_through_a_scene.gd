extends GutTest

## The Calibrant revealed itself in world6_chapter3, then spoke all 13 playstyle-branch lines under the hood; Bram turned
## into a stranger for two lines in his own shop (cowir-cutscenes 2026-11-06). Rule, ORDERED: once a speaker has worn
## their own face in a scene, no later line of theirs wears a stock face. A hood-then-face reveal passes by construction.
## "Stock" is derived: a key that many different speakers wear is nobody's own face.

const CUTSCENES := "res://data/cutscenes/"
const GENERIC_SPEAKERS := 4


func _collect(o, out: Array) -> void:
	if o is Dictionary:
		if o.has("speaker") and o.has("portrait"):
			out.append({"speaker": str(o["speaker"]).strip_edges().to_lower(), "portrait": str(o["portrait"])})
		for v in o.values():
			_collect(v, out)
	elif o is Array:
		for v in o:
			_collect(v, out)


## {file: [lines in authored order]}, branch-nested lines included.
func _scenes() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(CUTSCENES):
		if f.ends_with(".json"):
			var found: Array = []
			_collect(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES + f)), found)
			out[f] = found
	return out


func _stock(scenes: Dictionary) -> Dictionary:
	var who := {}
	for f in scenes:
		for l in scenes[f]:
			if not who.has(l["portrait"]):
				who[l["portrait"]] = {}
			who[l["portrait"]][l["speaker"]] = true
	var out := {}
	for p in who:
		if (who[p] as Dictionary).size() >= GENERIC_SPEAKERS:
			out[p] = true
	return out


## A mood key is its base character, the way CutsceneDialogue resolves it: fighter_determined is the Fighter.
func _is_stock(key: String, stock: Dictionary) -> bool:
	return stock.has(key) or stock.has(key.get_slice("_", 0))


## "file: speaker loses <own> for <stock>" for every line that drops back to a stock face after its own.
func _lapses(scenes: Dictionary) -> Array:
	return _lapses_with(scenes, _stock(scenes))


func test_the_corpus_was_read() -> void:
	var scenes := _scenes()
	var n := 0
	for f in scenes:
		n += (scenes[f] as Array).size()
	assert_gt(n, 1000, "floor: every cutscene line was read (%d)" % n)
	var stock := _stock(scenes)
	assert_true(stock.has("mysterious") and stock.has("villager"), "CONTROL: the stock faces derive as stock")
	assert_false(_is_stock("calibrant", stock), "CONTROL: the Calibrant's own face is not stock")


func test_no_speaker_falls_back_to_a_stock_face() -> void:
	assert_eq(_lapses(_scenes()), [], "a speaker who has shown their own face keeps it for the rest of the scene")


## The rule must still SEE a lapse, and must let a reveal and a mood through.
func test_the_rule_tells_a_lapse_from_a_reveal() -> void:
	var stock := {"mysterious": true, "villager": true, "fighter": true}
	var lapse := {"t.json": [{"speaker": "bram", "portrait": "bram"}, {"speaker": "bram", "portrait": "villager"}]}
	var reveal := {"t.json": [{"speaker": "warden", "portrait": "mysterious"}, {"speaker": "warden", "portrait": "masterite_warden_medieval"}]}
	var mood := {"t.json": [{"speaker": "fighter", "portrait": "fighter_determined"}, {"speaker": "fighter", "portrait": "fighter"}]}
	assert_eq(_lapses_with(lapse, stock).size(), 1, "own face then a stock face is a lapse")
	assert_eq(_lapses_with(reveal, stock).size(), 0, "a hood then the own face is a reveal")
	assert_eq(_lapses_with(mood, stock).size(), 0, "a mood and its base are one character")


func _lapses_with(scenes: Dictionary, stock: Dictionary) -> Array:
	var out: Array = []
	for f in scenes:
		var own := {}
		for l in scenes[f]:
			var s: String = l["speaker"]
			var p: String = l["portrait"]
			if not _is_stock(p, stock):
				own[s] = p
			elif own.has(s) and stock.has(p) and p.get_slice("_", 0) != str(own[s]).get_slice("_", 0):
				out.append("%s: %s loses %s for %s" % [f, s, own[s], p])
	return out


## The box's colours are the other half of a face. 2026-12-01 (cowir-story): the Bram fix above restored his portrait on those two
## lines in world1_bram_shield, but they still drew the grey "villager" box while his other five lines there are the gold "shopkeeper".
## Rule: in one scene a named speaker draws one theme. A hood first ("mysterious", then their own) is a reveal, not a change.
const HOOD_THEME := "mysterious"


func _theme_changes(scenes: Dictionary) -> Array:
	var out: Array = []
	for f in scenes:
		var seen := {}
		for l in scenes[f]:
			var s: String = l["speaker"]
			var t: String = l["theme"]
			if s == "" or t == "" or t == HOOD_THEME:
				continue
			if seen.has(s) and seen[s] != t:
				out.append("%s: %s draws %s, then %s" % [f, s, seen[s], t])
			seen[s] = t
	return out


func _themed(o, out: Array) -> void:
	if o is Dictionary:
		if o.has("speaker") and o.has("theme"):
			out.append({"speaker": str(o["speaker"]).strip_edges().to_lower(), "theme": str(o["theme"])})
		for v in o.values():
			_themed(v, out)
	elif o is Array:
		for v in o:
			_themed(v, out)


func test_a_speaker_keeps_their_box_colours_through_a_scene() -> void:
	var scenes := {}
	var n := 0
	for f in DirAccess.get_files_at(CUTSCENES):
		if f.ends_with(".json"):
			var found: Array = []
			_themed(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES + f)), found)
			scenes[f] = found
			n += found.size()
	assert_gt(n, 1000, "floor: every themed cutscene line was read (%d)" % n)
	assert_true((scenes.get("world1_bram_shield.json", []) as Array).any(func(l): return l["speaker"] == "bram"), "CONTROL: Bram's scene is in the corpus")
	assert_eq(_theme_changes(scenes), [], "a speaker's dialogue box keeps its colours for the whole scene")


func test_the_colour_rule_tells_a_change_from_a_reveal() -> void:
	var change := {"t.json": [{"speaker": "bram", "theme": "shopkeeper"}, {"speaker": "bram", "theme": "villager"}]}
	var reveal := {"t.json": [{"speaker": "warden", "theme": "mysterious"}, {"speaker": "warden", "theme": "enemy"}]}
	var two := {"t.json": [{"speaker": "bram", "theme": "shopkeeper"}, {"speaker": "rowan", "theme": "villager"}]}
	assert_eq(_theme_changes(change).size(), 1, "one speaker in two box colours is a change")
	assert_eq(_theme_changes(reveal).size(), 0, "a hood then their own colours is a reveal")
	assert_eq(_theme_changes(two).size(), 0, "two speakers in two colours is not a change")


## Across scenes. 2026-12-01 (cowir-story): Brigadier Flux has his own face (scholar) in world3_chapter2, but at Orrery's turn-in
## (world3_orrery) he spoke all three of his lines under the stock hood "mysterious", as a stranger, after you had walked his letter to him.
## The per-scene rule above can't see it, because his face and his hood are in different files, and there he's "Flux".
## Rule: a speaker who wears their own face in any scene never wears the hood in another. A bare name that ends exactly one titled
## speaker's name ("Flux" in "Brigadier Flux") is that speaker; the corpus writes short names on purpose ("Orrery").
const HOOD_FACE := "mysterious"


func _identity(speaker: String, names: Dictionary) -> String:
	var titled: Array = []
	for n in names:
		if n != speaker and (n as String).ends_with(" " + speaker):
			titled.append(n)
	return titled[0] if titled.size() == 1 else speaker


func _hooded_elsewhere(scenes: Dictionary, stock: Dictionary) -> Array:
	var names := {}
	for f in scenes:
		for l in scenes[f]:
			names[l["speaker"]] = true
	var own := {}
	var hood := {}
	for f in scenes:
		for l in scenes[f]:
			var who := _identity(l["speaker"], names)
			if l["portrait"] == HOOD_FACE:
				if not hood.has(who):
					hood[who] = {}
				hood[who][f] = true
			elif not _is_stock(l["portrait"], stock):
				if not own.has(who):
					own[who] = {}
				own[who][f] = true
	var out: Array = []
	for who in hood:
		if own.has(who):
			for f in hood[who]:
				if not (own[who] as Dictionary).has(f):
					out.append("%s: %s wears the hood, but has their own face in %s" % [f, who, (own[who] as Dictionary).keys()])
	out.sort()
	return out


func test_a_known_speaker_is_not_hooded_in_another_scene() -> void:
	var scenes := _scenes()
	var stock := _stock(scenes)
	assert_true(stock.has(HOOD_FACE), "CONTROL: the hood derives as a stock face")
	assert_eq(_hooded_elsewhere(scenes, stock), [], "a speaker who has shown their own face is never a hooded stranger in another scene")


func test_the_hood_rule_tells_a_stranger_from_a_known_face() -> void:
	var stock := {"mysterious": true}
	var known := {"a.json": [{"speaker": "brigadier flux", "portrait": "scholar"}], "b.json": [{"speaker": "flux", "portrait": "mysterious"}]}
	var reveal := {"a.json": [{"speaker": "warden", "portrait": "mysterious"}, {"speaker": "warden", "portrait": "masterite_warden_medieval"}]}
	var stranger := {"a.json": [{"speaker": "stranger", "portrait": "mysterious"}]}
	var two := {"a.json": [{"speaker": "brigadier flux", "portrait": "scholar"}, {"speaker": "lady flux", "portrait": "scholar"}], "b.json": [{"speaker": "flux", "portrait": "mysterious"}]}
	assert_eq(_hooded_elsewhere(known, stock).size(), 1, "a short name hooded in another scene is the titled speaker, hooded")
	assert_eq(_hooded_elsewhere(reveal, stock).size(), 0, "a hood then the own face in ONE scene is a reveal, not this rule's")
	assert_eq(_hooded_elsewhere(stranger, stock).size(), 0, "a speaker with no face of their own may stay hooded")
	assert_eq(_hooded_elsewhere(two, stock).size(), 0, "a short name two titled speakers share stays its own speaker")
