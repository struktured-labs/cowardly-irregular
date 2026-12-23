extends RefCounted
class_name BattleFormation

## The party's formation, kept across battles. Every save and load reads it, so it lives outside BattleScene, which would bring the whole battle with it.

const NAMES := ["V-Formation", "Front Line", "Back Row", "Diamond", "Spread"]
## An index into NAMES, and into BattleScene.PartyFormation.
static var current: int = 0
