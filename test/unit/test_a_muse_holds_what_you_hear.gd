extends GutTest

## struktured, 2026-12-23: "if its a guitar solo muse then a guitar should be riffing hard in the song". Synth tracks brought Glissy with a slide whistle, string tracks Rubato at a piano:
## 43 of 100 battle tracks showed an instrument nobody was playing. A track whose lead no Muse holds yet now brings nobody.

const HELD := {"bells": "dolce", "drums": "stacc", "brass": "brava", "bass": "basso", "piano": "rubato", "choir": "tutti"}
const NOT_HELD := ["synth", "guitar", "strings", "winds"]


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicMechanics.enabled_override = 1
	MusicMechanics.force_cameo_override = 1


func after_each() -> void:
	MusicMechanics.reset_for_tests()


func _cameo_for(family: String) -> Dictionary:
	MusicMechanics._latched = {"stem": "probe", "intensity": 0.0, "instrument": family}
	assert_eq(MusicMechanics.latched_instrument(), family, "CONTROL: the track leads with %s" % family)
	return MusicMechanics.roll_cameo(5, false, 0.0)


func test_every_family_is_decided() -> void:
	var all: Array = MusicMechanics.table()["instrument_muse"].keys()
	all.sort()
	var here: Array = HELD.keys() + NOT_HELD
	here.sort()
	assert_eq(all, here, "a new instrument family needs a Muse who holds it, or a line in no_muse_holds")


func test_a_muse_comes_for_what_she_holds() -> void:
	for family in HELD:
		assert_eq(str(_cameo_for(family).get("id", "")), HELD[family], "%s brings its player" % family)


func test_nobody_comes_for_what_nobody_holds() -> void:
	for family in NOT_HELD:
		assert_eq(_cameo_for(family), {}, "%s: no Muse is holding one yet" % family)
