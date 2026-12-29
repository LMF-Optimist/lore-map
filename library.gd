extends RefCounted


const Buildings := preload("res://buildings.gd")
const BuildingCard := preload("res://cards/building.gd")

const CARDS := {
	"expand": preload("res://cards/expand.gd"),
	"attack": preload("res://cards/attack.gd"),
	
}


static func Make(id: String):
	if Buildings.BUILDINGS.has(id):
		return BuildingCard.new(id)
	return CARDS[id].new()
