extends SceneTree

## Proves a bed and its lifted copy stay on one clock (#502): past the loop, at danger's pitch, after a seek. Mixes offline, so it needs no audio device and takes no real time.
## godot --headless --audio-driver Dummy -s tools/probe_solo_stream.gd [-- stem]

const CHUNK := 4096
var _bad := 0
var _measured := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var stem: String = args[0] if args.size() > 0 else "battle_slime"
	var bed: AudioStreamOggVorbis = load("res://assets/audio/music/%s.ogg" % stem)
	bed.loop = true
	var before := OS.get_static_memory_usage()
	var length := bed.get_length()
	print("PROBE %s %.6f s, mix rate %d" % [stem, length, AudioServer.get_mix_rate()])
	var copy: AudioStreamOggVorbis = bed.duplicate()
	for c in [["plain", 0.0, 1.0, 4.0], ["over the loop", length - 2.0, 1.0, 5.0], ["over the loop at 1.15", length - 2.0, 1.15, 5.0], ["three loops", 3.19, 1.0, length * 3.0], ["seek", 27.0, 1.0, 3.0]]:
		var one := _mix(bed, bed, copy, 0.0, c)
		var two := _mix(bed, bed, copy, 1.0, c)
		var alone := _mix(bed, null, null, 0.0, c)
		_say(c[0], "copy against bed", one, two)
		_say(c[0], "pair against bed alone", alone, one)
	print("MEMORY %.2f MB more after all of it" % ((OS.get_static_memory_usage() - before) / 1048576.0))
	var path := "res://assets/audio/music_solo/%s.ogg" % stem
	if ResourceLoader.exists(path):
		var lifted: AudioStreamOggVorbis = load(path)
		print("LIFTED %.6f s against %.6f s" % [lifted.get_length(), length])
		_bad += 0 if absf(lifted.get_length() - length) < 0.0005 else 1
	else:
		print("LIFTED not here yet")
	print("CONTROL a copy 2 ms late reads %.4f (must not be near 0)" % _off(_mix(bed, null, null, 0.0, ["", 10.0, 1.0, 1.0]), _mix(bed, null, null, 0.0, ["", 10.002, 1.0, 1.0])))
	print("VERDICT %s" % ("in step" if _bad == 0 and _measured == 10 else "%d FAILED, %d of 10 measured" % [_bad, _measured]))
	quit(0 if _bad == 0 and _measured == 10 else 1)


func _say(what: String, which: String, a: Dictionary, b: Dictionary) -> void:
	var off := _off(a, b)
	var apart := absf(float(a["at"]) - float(b["at"]))
	var ok := off < 0.001 and apart < 0.0005 and float(a["loud"]) > 0.01
	_bad += 0 if ok else 1
	_measured += 1
	print("%s  %s, %s: difference %.6f, positions %.6f s apart, level %.3f" % ["ok  " if ok else "FAIL", what, which, off, apart, a["loud"]])


## Largest sample difference between two mixes.
func _off(a: Dictionary, b: Dictionary) -> float:
	var x: PackedVector2Array = a["samples"]
	var y: PackedVector2Array = b["samples"]
	if x.size() != y.size() or x.is_empty():
		return INF
	var worst := 0.0
	for i in x.size():
		worst = maxf(worst, absf(x[i].x - y[i].x))
	return worst


func _mix(bed: AudioStream, first: AudioStream, second: AudioStream, mix: float, c: Array) -> Dictionary:
	var stream: AudioStream = bed
	if first != null:
		var pair := AudioStreamSynchronized.new()
		pair.stream_count = 2
		pair.set_sync_stream(0, first)
		pair.set_sync_stream(1, second)
		pair.set_sync_stream_volume(0, linear_to_db(1.0 - mix) if mix < 1.0 else -80.0)  # SoloLift.set_mix, which a -s script cannot load
		pair.set_sync_stream_volume(1, linear_to_db(mix) if mix > 0.0 else -80.0)
		stream = pair
	var p := stream.instantiate_playback()
	p.start(float(c[1]))
	var out := PackedVector2Array()
	var want := int(float(c[3]) * AudioServer.get_mix_rate())
	while out.size() < want:
		var got := p.mix_audio(float(c[2]), CHUNK)
		if got.is_empty():
			break
		out.append_array(got)
	var loud := 0.0
	for i in range(0, out.size(), 7):
		loud = maxf(loud, absf(out[i].x))
	return {"samples": out, "at": p.get_playback_position(), "loud": loud}
