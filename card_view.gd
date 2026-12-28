extends Control
## One card in the hand. Drag it onto the map to play it.

const TITLES := {"expand": "Expand", "attack": "Attack"}
const DESCRIPTIONS := {"expand": "Drop on your land to settle.", "attack": "Drop on a neighbour to invade."}
const CARDSIZE := Vector2(130, 180)

var index := 0
var cardType := ""
var face: PanelContainer


func Setup(newIndex: int, newType: String) -> void:
	index = newIndex
	cardType = newType
	custom_minimum_size = CARDSIZE

	face = PanelContainer.new()
	face.custom_minimum_size = CARDSIZE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(face)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(box)

	var artPath := "res://ui/card_%s.png" % cardType
	if ResourceLoader.exists(artPath):
		var art := TextureRect.new()
		art.texture = load(artPath)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size.y = 90
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(art)

	for text in [TITLES[cardType], DESCRIPTIONS[cardType]]:
		var label := Label.new()
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)

	mouse_entered.connect(Lift.bind(-12.0))
	mouse_exited.connect(Lift.bind(0.0))


func Lift(height: float) -> void:
	create_tween().tween_property(face, "position:y", height, 0.1)


func _get_drag_data(_atPosition: Vector2) -> Variant:
	var preview := face.duplicate() as Control
	preview.scale = Vector2(0.6, 0.6)
	preview.modulate.a = 0.8
	set_drag_preview(preview)
	return {"card": index}
