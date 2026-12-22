extends RefCounted
class_name ScreenTint

## Godot culls a CanvasItem by its modulate, not by a ColorRect's own colour, so a full-screen rect at alpha 0 still blends every pixel.

const UNSEEN_ALPHA := 0.002  ## under half of one 8-bit step: the screen cannot show it


## Hides a tint nobody can see and shows it again when its alpha comes back. Call after the frame's colour is set.
static func skip_unseen(rect: ColorRect) -> void:
	if rect != null and is_instance_valid(rect):
		rect.visible = rect.color.a > UNSEEN_ALPHA
