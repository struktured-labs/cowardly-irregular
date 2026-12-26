class_name DungeonLighting
extends VillageLighting
## A cave has no sky. Same lamp machinery as the village rig, but the ambient is fixed
## per-dungeon instead of tracking the day clock — walking into a cave at noon must not
## light it like a meadow.

## Brightened from (0.30, 0.29, 0.42) -- struktured 2026-10-06: the dungeon pass read as
## too dark to track the player or interactables. Still underground-dark, now legible.
const CAVE_AMBIENT := Color(0.36, 0.35, 0.48)
## The W1 flame. Later worlds light themselves with their own fixtures -- see DragonCave._get_torch_tint.
const TORCH_TINT := Color(1.0, 0.80, 0.45)

var ambient: Color = CAVE_AMBIENT
var _flicker_t: float = 0.0


## Deliberately ignores day_phase AND phase_override: underground is underground. The
## screenshot tool pins a phase on every scene it loads, and a cave must not answer to it.
func tint_now() -> Color:
	return ambient


## Torch/crystal flicker, layered on top of VillageLighting's base energy curve. Two sine
## terms per lamp, phased by its own instance id so torches don't flicker in lockstep.
func _process(delta: float) -> void:
	super._process(delta)
	_flicker_t += delta
	for l in _lamps:
		if is_instance_valid(l):
			var ph: float = float(l.get_instance_id() % 997) * 0.01
			l.energy *= 1.0 + 0.07 * sin(_flicker_t * 9.0 + ph * 30.0) + 0.04 * sin(_flicker_t * 23.0 + ph * 50.0)


## Underground it always burns: a later world's paler ambient must not dim it.
func _carried_energy(max_energy: float) -> float:
	return max_energy
