extends "res://test/unit/helpers/feet_collider_passages.gd"


func test_every_dungeon_floor_passage_admits_the_body() -> void:
	await _check_dungeon_passages(1)
