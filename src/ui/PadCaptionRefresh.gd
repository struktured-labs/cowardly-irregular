class_name PadCaptionRefresh
extends RefCounted
## A screen whose captions are derived from the pad rebuilds when a pad comes or goes OR the bindings move.
## One watcher per screen, stored on it as metadata, so it dies with the screen and its connections with it.

const META := &"_pad_caption_refresh"
const VERB_META := &"_pad_caption_verb"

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



## Sets `label` to "<confirm button> <verb>" now, and again on every pad change while it lives. The LATEST verb wins.
static func accept_prompt(label: Label, verb: String) -> void:
	label.set_meta(VERB_META, verb)
	label.text = accept_caption(verb)
	watch(label, func(): label.text = accept_caption(str(label.get_meta(VERB_META, ""))))


static func accept_caption(verb: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var ipm: Node = tree.root.get_node_or_null(^"InputProfileManager") if tree else null
	var hint: String = str(ipm.hint_for_action("ui_accept")) if ipm else ""
	return "%s %s" % [hint, verb] if hint != "" else verb

func _on_changed(_connected = null) -> void:
	var s = _screen.get_ref()
	if s == null or not (s as Node).is_inside_tree() or (s as Node).is_queued_for_deletion():
		return
	_rebuild.call_deferred()
