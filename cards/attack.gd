extends "res://cards/card.gd"


func _init() -> void:
	title = "Attack"
	description = "Drop on a neighbour to invade."


func Check(world, actor: int, target: int) -> String:
	if target == world.EMPTY or target == actor:
		return "Drop Attack on another nation."
	if not world.ShareBorder(actor, target):
		return "You don't share a border."
	return ""


func Resolve(world, actor: int, target: int) -> void:
	world.SendTroops(actor, target, 0.4)
