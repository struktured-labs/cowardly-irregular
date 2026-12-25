class_name BrightWords
extends Node

## Words over doors and heads are signs for the player, not things standing in the dark. A scene that dims itself with a CanvasModulate
## dimmed them too; an unshaded item is left out of that tint. Names that arrive later (the night watch) are caught as they come.

static var _look: CanvasItemMaterial = null

var _root: Node = null


## Keep every word under `root` bright, now and from here on. `keeper` holds the watcher, so it goes when the keeper goes.
static func watch(root: Node, keeper: Node) -> void:
	for l in root.find_children("*", "Label", true, false):
		keep(l)
	var w := BrightWords.new()
	w.name = "BrightWords"
	w._root = root
	keeper.add_child(w)


static func keep(label: Label) -> void:
	if label.material != null:
		return
	if _look == null:
		_look = CanvasItemMaterial.new()
		_look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	label.material = _look


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is Label and is_instance_valid(_root) and _root.is_ancestor_of(node):
		keep(node)
