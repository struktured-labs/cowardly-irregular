extends GutTest

## Every music .ogg carries exactly ONE logical stream, and it is Vorbis audio.
##
## 2026-11-30: 20 of the new themes shipped with a Theora VIDEO stream (the Suno mp3's
## embedded cover art) beside the Vorbis audio, because the mastering ffmpeg call had no
## -map 0:a / -vn. Godot's Ogg Vorbis importer and the web build can choke on a
## multiplexed Ogg, and the art is dead weight in the pck. The files were remuxed with
## -map 0:a:0 -c:a copy (decoded PCM bit-identical, same sample count); this pins it.
##
## How: the Ogg spec puts every logical stream's beginning-of-stream (BOS) page before any
## data page, and the first packet on a BOS page names the codec ("\x01vorbis",
## "\x80theora", "OpusHead", "\x7fFLAC"). So reading the leading BOS pages lists every
## stream in the file without decoding anything.

const MUSIC_DIR := "res://assets/audio/music"
const HEAD_BYTES := 65536

func _codec_of(packet: PackedByteArray) -> String:
	if packet.size() >= 7 and packet[0] == 0x01 and packet.slice(1, 7).get_string_from_ascii() == "vorbis":
		return "vorbis"
	if packet.size() >= 7 and packet[0] == 0x80 and packet.slice(1, 7).get_string_from_ascii() == "theora":
		return "theora"
	if packet.size() >= 8 and packet.slice(0, 8).get_string_from_ascii() == "OpusHead":
		return "opus"
	if packet.size() >= 5 and packet[0] == 0x7f and packet.slice(1, 5).get_string_from_ascii() == "FLAC":
		return "flac"
	return "unknown"

## The codecs of every logical stream, from the BOS pages at the head of the bytes.
## Returns ["not-ogg"] when the bytes do not start with an Ogg page.
func _streams_in(bytes: PackedByteArray) -> Array:
	var out := []
	var pos := 0
	while pos + 27 <= bytes.size():
		if bytes.slice(pos, pos + 4).get_string_from_ascii() != "OggS":
			return out if not out.is_empty() else ["not-ogg"]
		var header_type: int = bytes[pos + 5]
		var nsegs: int = bytes[pos + 26]
		if pos + 27 + nsegs > bytes.size():
			break
		var body_len := 0
		for i in nsegs:
			body_len += bytes[pos + 27 + i]
		var body_start := pos + 27 + nsegs
		if (header_type & 0x02) == 0:
			break  # first non-BOS page: every stream has been announced
		out.append(_codec_of(bytes.slice(body_start, mini(body_start + 8, bytes.size()))))
		pos = body_start + body_len
	return out if not out.is_empty() else ["not-ogg"]

func _ogg_page(bos: bool, packet: PackedByteArray) -> PackedByteArray:
	var p := PackedByteArray()
	p.append_array("OggS".to_ascii_buffer())
	p.append(0)
	p.append(0x02 if bos else 0x00)
	p.resize(p.size() + 20)  # granule(8) serial(4) seq(4) crc(4): not read here
	p.append(1)
	p.append(packet.size())
	p.append_array(packet)
	return p

func _music_files() -> Array:
	var files := []
	for f in DirAccess.get_files_at(MUSIC_DIR):
		if f.ends_with(".ogg"):
			files.append(MUSIC_DIR + "/" + f)
	return files

func test_every_music_ogg_is_one_vorbis_stream_and_nothing_else() -> void:
	var files := _music_files()
	assert_gt(files.size(), 150, "the music folder is populated (%d .ogg)" % files.size())
	var bad := []
	for path in files:
		var fa := FileAccess.open(path, FileAccess.READ)
		if fa == null:
			bad.append("%s: unreadable" % path)
			continue
		var streams := _streams_in(fa.get_buffer(mini(HEAD_BYTES, fa.get_length())))
		fa.close()
		if streams != ["vorbis"]:
			bad.append("%s: %s" % [path.get_file(), streams])
	assert_eq(bad, [], "music .ogg files must hold exactly one Vorbis audio stream and no video/cover art " +
		"— remux with: ffmpeg -i in.ogg -map 0:a:0 -c:a copy out.ogg (lossless). Offenders: %s" % [bad])

## The reader must be able to SEE the defect, or the test above passes vacuously.
func test_the_stream_reader_catches_cover_art() -> void:
	var vorbis_id := PackedByteArray([0x01]); vorbis_id.append_array("vorbis".to_ascii_buffer()); vorbis_id.append(0)
	var theora_id := PackedByteArray([0x80]); theora_id.append_array("theora".to_ascii_buffer()); theora_id.append(0)
	var clean := _ogg_page(true, vorbis_id); clean.append_array(_ogg_page(false, PackedByteArray([5, 5, 5])))
	assert_eq(_streams_in(clean), ["vorbis"], "a plain Vorbis file reads as one vorbis stream")
	var art := _ogg_page(true, theora_id); art.append_array(_ogg_page(true, vorbis_id))
	art.append_array(_ogg_page(false, PackedByteArray([5])))
	assert_eq(_streams_in(art), ["theora", "vorbis"], "a Theora cover-art stream is listed, so it fails the guard")
	assert_eq(_streams_in("ID3\u0003junkjunkjunkjunkjunkjunkjunk".to_ascii_buffer()), ["not-ogg"], "an mp3 renamed .ogg is caught")
