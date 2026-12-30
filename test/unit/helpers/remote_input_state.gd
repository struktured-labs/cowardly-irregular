extends RefCounted

## RealPads.counts remembers recognized IDs across device changes. Give
## each test a private cache so a fake pad cannot identify a later remote.
var _tv := KeyLabel.tv_remote
var _devices = RealPads.fake_devices
var _proven := RealPads._proven
var _remote := RealPads.remote_in_hand
var _touch := RealPads.touch_pad


func _init() -> void:
	RealPads.fake_devices = {}
	RealPads._proven = {}
	RealPads.remote_in_hand = false
	RealPads.touch_pad = false


func restore() -> void:
	KeyLabel.tv_remote = _tv
	RealPads.fake_devices = _devices
	RealPads._proven = _proven
	RealPads.remote_in_hand = _remote
	RealPads.touch_pad = _touch
