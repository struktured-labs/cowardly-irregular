extends Node
class_name PartyPopWatcher

## Polls the player against the region / tile rows of data/party_pops.json for one map.
## Cheap by design: it exists only on maps that have such a row, and idles while anything else owns input.

var map_id: String = ""
var _tile_size: float = 32.0


func _ready() -> void:
	var parent := get_parent()
	if parent != null and "TILE_SIZE" in parent:
		_tile_size = float(parent.TILE_SIZE)


func _process(_delta: float) -> void:
	var player: Node = MapSystem.get_player() if MapSystem else null
	if player == null or not is_instance_valid(player) or not (player is Node2D):
		return
	var tree := get_tree()
	var director: Object = PartyPop._director()
	if director == null or bool(director.call("is_active")):
		return
	var ilm: Node = tree.root.get_node_or_null("InputLockManager")
	if ilm != null and ilm.has_method("is_locked") and bool(ilm.call("is_locked")):
		return
	var constants: Dictionary = PartyPop._constants()
	var ctx := {"map": map_id, "pos": (player as Node2D).global_position, "tile_size": _tile_size}
	for kind in ["region", "tile"]:
		var row: Dictionary = PartyPop.first_match(PartyPop.load_registry(), kind, ctx, constants)
		if not row.is_empty():
			PartyPop.notify(kind, ctx)
			return
