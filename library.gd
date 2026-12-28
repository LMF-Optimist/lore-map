extends RefCounted


const CARDS := {
	"expand": preload("res://cards/expand.gd"),
	"attack": preload("res://cards/attack.gd"),
}


static func Make(id: String):
	return CARDS[id].new()
