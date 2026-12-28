extends "res://cards/card.gd"


func _init() -> void:
	title = "Expand"
	description = "Drop on the map to settle."


func Check(_world, _actor: int, _target: int) -> String:
	return ""


func Resolve(world, actor: int, _target: int) -> void:
	world.SendTroops(actor, world.EMPTY, 0.4)
