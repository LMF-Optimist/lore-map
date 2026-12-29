extends RefCounted


var title := ""
var description := ""
var tile := -1


## Return "" if the drop is allowed, otherwise the reason it isn't.
func Check(_world, _actor: int, _target: int) -> String:
	return ""


## Runs when time advances.
func Resolve(_world, _actor: int, _target: int) -> void:
	pass
