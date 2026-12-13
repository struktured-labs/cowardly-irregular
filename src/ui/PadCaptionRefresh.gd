class_name PadCaptionRefresh
extends RefCounted
## A screen whose captions are derived from the pad rebuilds when a pad comes or goes OR the bindings move.
## One watcher per screen, stored on it as metadata, so it dies with the screen and its connections with it.

const META := &"_pad_caption_refresh"

var _screen: WeakRef
var _rebuild: Callable


## Call from the screen's build; repeat calls are free. `rebuild` must redraw the whole screen.
static func watch(screen: Node, rebuild: Callable) -> void:
	if screen.has_meta(META):
		return
	var tree := Engine.get_main_loop() as SceneTree
	var ipm: Node = tree.root.get_node_or_null(^"InputProfileManager") if tree else null
	if ipm == null:
		return
	var w := PadCaptionRefresh.new()
	w._screen = weakref(screen)
	w._rebuild = rebuild
	screen.set_meta(META, w)
	ipm.input_device_changed.connect(w._on_changed)
	ipm.bindings_changed.connect(w._on_changed)


func _on_changed(_connected = null) -> void:
	var s = _screen.get_ref()
	if s == null or not (s as Node).is_inside_tree() or (s as Node).is_queued_for_deletion():
		return
	_rebuild.call_deferred()
