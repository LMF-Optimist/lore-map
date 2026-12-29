extends RefCounted
## One nation's draw pile and discard pile.

const STARTINGCARDS := {"expand": 6, "attack": 4, "farm": 2, "barracks": 2, "fort": 1, "port": 1}

var drawPile: Array = []
var discardPile: Array = []
var rng: RandomNumberGenerator


func _init(sharedRng: RandomNumberGenerator) -> void:
	rng = sharedRng
	for type in STARTINGCARDS:
		for i in STARTINGCARDS[type]:
			drawPile.append(type)
	Shuffle()


func Draw(count: int) -> Array:
	var drawn: Array = []
	for i in count:
		if drawPile.is_empty():
			drawPile = discardPile
			discardPile = []
			Shuffle()
		if drawPile.is_empty():
			break
		drawn.append(drawPile.pop_back())
	return drawn


func Discard(types: Array) -> void:
	discardPile.append_array(types)


func Shuffle() -> void:
	for i in range(drawPile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held = drawPile[i]
		drawPile[i] = drawPile[j]
		drawPile[j] = held
