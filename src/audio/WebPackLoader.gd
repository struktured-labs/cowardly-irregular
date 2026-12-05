extends Node
## First autoload on purpose: extra web packs (music) must be mounted before
## SoundManager or any scene looks up res://assets/audio/music/*.
##
## On web, the custom shell preloads index.music.N.pck into the Emscripten FS
## the same way it preloads index.pck, and this script calls load_resource_pack.
## Desktop and headless have no extra packs; this is a no-op there.
## Desktop audio quality is untouched — these packs exist only in the web export.

const _PACK_FMT := "index.music.%d.pck"
const _PACK_MAX := 8


func _init() -> void:
	if not OS.has_feature("web"):
		return
	var loaded: int = 0
	for i in range(1, _PACK_MAX + 1):
		var path := _PACK_FMT % i
		var ok: bool = ProjectSettings.load_resource_pack(path)
		if not ok:
			ok = ProjectSettings.load_resource_pack("/" + path)
		if not ok:
			if i == 1:
				push_error("[WebPackLoader] web build is missing %s — music will be silent" % path)
			break
		loaded += 1
		print("[WebPackLoader] mounted ", path)
	if loaded == 0:
		push_warning("[WebPackLoader] no index.music.N.pck mounted on web")
