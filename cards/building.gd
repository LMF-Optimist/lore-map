extends "res://cards/card.gd"


const Buildings := preload("res://buildings.gd")

var kind := ""


func _init(buildingKind: String) -> void:
	kind = buildingKind
	title = Buildings.BUILDINGS[kind].title
	description = Buildings.BUILDINGS[kind].description


func Check(world, actor: int, target: int) -> String:
	if target != actor:
		return "Build on your own land."
	if world.buildings.has(tile):
		return "Something is already built there."
	if kind == "port" and not world.IsCoast(tile):
		return "A port needs a coast."
	return ""


func Resolve(world, actor: int, _target: int) -> void:
	world.Build(actor, tile, kind)
