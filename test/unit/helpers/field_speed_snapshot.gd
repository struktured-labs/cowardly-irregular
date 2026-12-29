extends RefCounted

## The Battle Speed row writes immediately. Put both the live speed and
## the sandbox's settings file back, even when the menu test runs alone.
var _index: int
var _default: float
var _had_file: bool
var _backup: PackedByteArray


func _init() -> void:
	_index = BattleSpeed.index
	_default = GameState.default_battle_speed
	_had_file = FileAccess.file_exists(SaveSystem.SETTINGS_PATH)
	if _had_file:
		_backup = FileAccess.get_file_as_bytes(SaveSystem.SETTINGS_PATH)


func restore() -> void:
	BattleSpeed.index = _index
	GameState.default_battle_speed = _default
	var path := SaveSystem.SETTINGS_PATH
	if not _had_file:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	elif not FileAccess.file_exists(path) or FileAccess.get_file_as_bytes(path) != _backup:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_buffer(_backup)
			f.close()
