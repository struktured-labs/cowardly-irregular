extends RefCounted

## The left half of each town's south exit, reflected about the road.
## Two screen pixels per dot. Keep the centre open for the party and
## the pulsing arrow, and leave the label above the original 60px arch.
const GATES := {
	"suburban_overworld": [
		# Maple Heights — enamel highway sign with a white route arrow.
		["162835", "456174", "94afba", "e1f4ef", "126052", "248261"],
		[
			"  1111111111111",
			" 12222222222222",
			"123333333333333",
			"133444444444444",
			"134555555555554",
			"134566666666664",
			"134566666666664",
			"134566666664464",
			"134566666666444",
			"134566666666644",
			"134566666666664",
			"133444444444444",
			"122222222222222",
			" 11111111111111",
			"  1321",
			"  1421",
			"  1421",
			"  1321",
			"  1421",
			"  1421",
			"  1321",
			"  1421",
			"  1421",
			" 122221",
			" 134321",
			" 132221",
			" 111111",
		]
	],
	"steampunk_overworld": [
		# Brasston — copper steam pipes and a toothed brass wheel.
		["301d29", "733e30", "bd6937", "f6b854", "fff0aa", "40887c"],
		[
			"             11",
			"         11  14",
			"        1441144",
			"        1444443",
			"      111434322",
			"      144443266",
			"  1111143332655",
			" 14333333432654",
			"143322244443266",
			"132111111434322",
			"1321    1444443",
			"1321    1441144",
			"14441    11  14",
			"12221        11",
			"1321",
			"1431",
			"1431",
			"1431",
			"14441",
			"12221",
			"1431",
			"1431",
			"1431",
			"14441",
			"12221",
			"145431",
			"132231",
			"111111",
		]
	],
	"industrial_overworld": [
		# Rivet Row — a low steel gantry with amber warning lights.
		["191d29", "394554", "718092", "b3c4ca", "ee8a26", "ffdf58"],
		[
			"  11",
			" 1551",
			" 1661",
			" 1551",
			"111111111111111",
			"144444444444444",
			"132222222222222",
			"134233333333333",
			"132222222222222",
			"111111111111111",
			" 1366111331",
			" 166511331",
			" 16511331",
			" 1516131",
			" 116611",
			" 16651",
			" 16511",
			" 15161",
			" 11661",
			" 16651",
			" 16511",
			" 15161",
			" 11661",
			" 12221",
			"1333331",
			"1242421",
			"1111111",
		]
	],
	"futuristic_overworld": [
		# Node Prime — split transit scanner with a cyan light strip.
		["10162b", "2a3758", "517299", "95bdef", "29deec", "dcffff"],
		[
			"      11111111",
			"     144444441",
			"    1433333321",
			"   14321115551",
			"  14321555111",
			" 143215111",
			"1432151",
			"132151",
			"132151",
			"132151",
			"132151",
			"132151",
			"132161",
			"132161",
			"132151",
			"132151",
			"132151",
			"132151",
			"132151",
			"132151",
			"122211",
			" 1551",
			" 1661",
			"122221",
			"1344321",
			"1233321",
			"1111111",
		]
	],
	"abstract_overworld": [
		# Vertex — floating facets framing a suspended diamond.
		["291847", "683ea1", "a460e7", "f890dd", "ffebfb", "7af6ed"],
		[
			"              1",
			"             14",
			"            145",
			"           1456",
			"   1      14562",
			"  161      1362",
			" 16661      132",
			"  161        13",
			"   1          1",
			"",
			"   1",
			"  141",
			"  1431",
			" 145331",
			" 1453321",
			"145533221",
			"143332221",
			" 1333221",
			" 133221",
			"  1321",
			"  131",
			"   1",
			"",
			"   1",
			"  161",
			"   1",
		]
	],
}


static func texture_for(destination: String) -> Texture2D:
	if not GATES.has(destination):
		return null
	var palette: Array[Color] = []
	for hex in GATES[destination][0]:
		palette.append(Color.from_string(hex, Color.MAGENTA))
	var rows: Array = GATES[destination][1]
	var image := Image.create(30, rows.size(), false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == " ":
				continue
			var ink := palette[int(row[x]) - 1]
			image.set_pixel(x, y, ink)
			image.set_pixel(29 - x, y, ink)
	return ImageTexture.create_from_image(image)
