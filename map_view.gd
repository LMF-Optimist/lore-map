extends TextureRect
## Draws the world as one image, one pixel per tile, and reports clicks.

signal tile_clicked(index: int)

const World := preload("res://world.gd")

const TERRAIN_COLOURS := [Color("2b4a6f"),
						  Color("a9b97a"),
						  Color("95895c"), 
						  Color("77726c")]

const NATION_COLOURS := [Color.BLACK,
						 Color("d1495b"),
						 Color("edae49"), 
						 Color("7b5ea7"), 
						 Color("00798c")]

var image := Image.create_empty(World.W, World.H, false, Image.FORMAT_RGBA8)


func _ready() -> void:
	texture = ImageTexture.create_from_image(image)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED


func draw_world(world: World, highlight: int) -> void:
	for i in World.W * World.H:
		var id := world.tile_owner[i]
		var colour: Color = TERRAIN_COLOURS[world.terrain[i]]
		if id != World.EMPTY:
			colour = colour.lerp(NATION_COLOURS[id], 0.75)
			if id == highlight:
				colour = colour.lightened(0.25)
			for n in world.neighbours(i):
				if world.tile_owner[n] != id:
					colour = colour.darkened(0.35)
					break
		image.set_pixel(i % World.W, i / World.W, colour)
	(texture as ImageTexture).update(image)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var zoom := minf(size.x / World.W, size.y / World.H)
		var offset := (size - Vector2(World.W, World.H) * zoom) / 2.0
		var p := Vector2i(((event.position - offset) / zoom).floor())
		if Rect2i(0, 0, World.W, World.H).has_point(p):
			tile_clicked.emit(p.y * World.W + p.x)
