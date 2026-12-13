extends Node
## First autoload on purpose: extra web packs (music) must be mounted before
## SoundManager or any scene looks up res://assets/audio/music/*.
##
## On web, the custom shell preloads index.music.N.pck into the Emscripten FS
## the same way it preloads index.pck, and this script calls load_resource_pack.
## Desktop and headless have no extra packs; this is a no-op there.
## Desktop audio quality is untouched — these packs exist only in the web export.
##
## A pack that is PRESENT but will not mount is an error, whichever number it
## has. The loop used to stop quietly at the first pack that failed, so a bad
## index.music.2.pck silenced every track in it with no error, and the web smoke
## (which counts console errors) still passed. Absence still ends the scan.

const _PACK_FMT := "index.music.%d.pck"
const _PACK_MAX := 8


func _init() -> void:
	if not OS.has_feature("web"):
		return
	## A streaming build ships no music pck at all; WebMusicStreamer fetches each track instead.
	if FileAccess.file_exists("res://data/web_music_stream.json"):
		print("[WebPackLoader] music is streamed per track — no music pck to mount")
		return
	var r := mount_all(
		func(p: String) -> bool: return FileAccess.file_exists(p),
		func(p: String) -> bool: return ProjectSettings.load_resource_pack(p))
	for path in r["mounted"]:
		print("[WebPackLoader] mounted ", path)
	for path in r["failed"]:
		push_error("[WebPackLoader] %s is present but did not mount — its music will be silent" % path)
	if r["mounted"].is_empty() and r["failed"].is_empty():
		push_error("[WebPackLoader] web build is missing %s — music will be silent" % (_PACK_FMT % 1))
	print("[WebPackLoader] %d music pack(s) mounted, %d failed" % [r["mounted"].size(), r["failed"].size()])


## Pure, so headless tests can drive it with fakes. Tries each pack at its
## relative and its root path. A pack that loads is mounted. One that does not
## load but exists is FAILED, and the scan goes on to the next number. One that
## neither loads nor exists ends the scan (that is where the packs stop).
static func mount_all(exists: Callable, load_pack: Callable) -> Dictionary:
	var mounted: Array[String] = []
	var failed: Array[String] = []
	for i in range(1, _PACK_MAX + 1):
		var path := _PACK_FMT % i
		if load_pack.call(path) or load_pack.call("/" + path):
			mounted.append(path)
		elif exists.call(path) or exists.call("/" + path):
			failed.append(path)
		else:
			break
	return {"mounted": mounted, "failed": failed}
