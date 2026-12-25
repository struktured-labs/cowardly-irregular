extends GutTest

## A Muse was nearly made for two duel songs that only the Jukebox plays (struktured put those duels back on boss_medieval):
## a solo row, a lifted copy and its place in the download, for somebody nobody would ever meet.
## The rules here are BattleScene's own, where it starts a fight's music: a declared music_track, then the boss's own song, then battle_<monster>.

const NAMED_BOSSES := {"cave_rat_king": "boss_rat_king", "chancellor_mordaine": "boss_mordaine"}


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _met_in(pools: Variant, into: Dictionary) -> void:
	if pools is Dictionary:
		for v in (pools as Dictionary).values():
			_met_in(v, into)
	elif pools is Array:
		for v in pools:
			_met_in(v, into)
	elif pools is String:
		into[pools] = true


func _song_of(id: String, rec: Dictionary) -> String:
	var declared := str(rec.get("music_track", ""))
	if declared != "":
		return declared
	if bool(rec.get("masterite", false)):
		return id.replace("masterite_", "boss_")
	if bool(rec.get("boss", false)):
		return str(NAMED_BOSSES.get(id, ""))
	return "battle_" + id


## {stem: the monster that brings it}. An ordinary monster counts only if some place can send it.
func _songs_of_fights() -> Dictionary:
	var met := {}
	_met_in(_json("res://data/enemy_pools.json"), met)
	var songs: Dictionary = _json("res://data/music_manifest.json").get("tracks", {})
	var monsters := _json("res://data/monsters.json")
	var out := {}
	for id in monsters:
		if not monsters[id] is Dictionary:
			continue
		var rec: Dictionary = monsters[id]
		if not bool(rec.get("boss", false)) and not met.has(id):
			continue
		var song := _song_of(str(id), rec)
		if songs.has(song):
			out[str((songs[song] as Dictionary).get("file", "")).get_file().get_basename()] = id
	return out


func test_every_song_with_solos_is_played_by_a_fight() -> void:
	var played := _songs_of_fights()
	var with_solos := 0
	var unheard: Array[String] = []
	var rows: Dictionary = MusicRhythm.tracks()
	for stem in rows:
		if (rows[stem] as Dictionary).has("solos"):
			with_solos += 1
			if not played.has(stem):
				unheard.append(str(stem))
	assert_gt(with_solos, 0, "CONTROL: at least battle_slime has solos")
	assert_eq(unheard, [] as Array[String], "no fight plays these, so their Muse is never met")


func test_control_the_jukebox_songs_are_told_apart() -> void:
	var played := _songs_of_fights()
	for stem in ["battle_slime", "battle_snake", "battle_elemental", "boss_arbiter_medieval", "boss_rat_king", "boss_mordaine", "boss_dragon_shadow"]:
		assert_true(played.has(stem), "%s is played by a fight" % stem)
	for stem in ["boss_spotlight_rogue_lockward", "boss_spotlight_bard_hostile_courtier"]:
		assert_true(MusicRhythm.tracks().has(stem), "CONTROL: %s is a song we ship" % stem)
		assert_false(played.has(stem), "%s is for the Jukebox only (if a duel went back to it, take it off this list)" % stem)
