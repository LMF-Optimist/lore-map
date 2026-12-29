extends Control
## Draws the world as one image, one pixel per tile, and reports clicks.

signal tileClicked(index: int)
signal cardDropped(index: int, tile: int)


const Buildings := preload("res://buildings.gd")
const World := preload("res://world.gd")

const TERRAINCOLOURS := [Color("2b4a6f"),
						  Color("a9b97a"),
						  Color("95895c"), 
						  Color("77726c")]

const NATIONCOLOURS := [Color.BLACK,
						 Color("d1495b"),
						 Color("edae49"), 
						 Color("7b5ea7"), 
						 Color("00798c")]


var image := Image.create_empty(World.W, World.H, false, Image.FORMAT_RGBA8)
var mapTexture: ImageTexture
var zoom := 1.0
var pan := Vector2.ZERO
var shownWorld: World


func _ready() -> void:
	mapTexture = ImageTexture.create_from_image(image)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	resized.connect(ClampPan)
	

func DrawWorld(world: World, highlight: int) -> void:
	shownWorld = world
	for i in World.W * World.H:
		var id := world.tileOwner[i]
		var colour: Color = TERRAINCOLOURS[world.terrain[i]]
		if id != World.EMPTY:
			var strength := 0.55 if world.terrain[i] == World.WATER else 0.75
			colour = colour.lerp(world.nations[id].colour, strength)
			if id == highlight:
				colour = colour.lightened(0.25)
			for n in world.Neighbours(i):
				if world.tileOwner[n] != id:
					colour = colour.darkened(0.35)
					break
		image.set_pixel(i % World.W, i / World.W, colour)
	mapTexture.update(image)
	queue_redraw()


func TileSize() -> float:
	return minf(size.x / World.W, size.y / World.H) * zoom


func MapOrigin() -> Vector2:
	return (size - Vector2(World.W, World.H) * TileSize()) / 2.0 + pan


func _draw() -> void:
	draw_texture_rect(mapTexture, Rect2(MapOrigin(), Vector2(World.W, World.H) * TileSize()), false)
	if shownWorld == null:
		return
	for tile in shownWorld.buildings:
		var i: int = tile
		var centre := MapOrigin() + (Vector2(i % World.W, i / World.W) + Vector2(0.5, 0.5)) * TileSize()
		var half := maxf(5.0, TileSize() * 1.5)
		draw_rect(Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0), Color.WHITE)
		draw_string(ThemeDB.fallback_font, centre + Vector2(-half * 0.5, half * 0.6),
			Buildings.BUILDINGS[shownWorld.buildings[i]].letter, HORIZONTAL_ALIGNMENT_LEFT, -1, int(half * 1.6), Color.BLACK)


func ZoomAt(point: Vector2, factor: float) -> void:
	var before := (point - MapOrigin()) / TileSize()
	zoom = clampf(zoom * factor, 0.1, 20.0)
	pan += point - (MapOrigin() + before * TileSize())
	ClampPan()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			ZoomAt(event.position, 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			ZoomAt(event.position, 1.0 / 1.15)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var p := Vector2i(((event.position - MapOrigin()) / TileSize()).floor())
			if Rect2i(0, 0, World.W, World.H).has_point(p):
				tileClicked.emit(p.y * World.W + p.x)
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		pan += event.relative
		ClampPan()


func TileAt(point: Vector2) -> int:
	var p := Vector2i(((point - MapOrigin()) / TileSize()).floor())
	if Rect2i(0, 0, World.W, World.H).has_point(p):
		return p.y * World.W + p.x
	return -1


func _can_drop_data(atPosition: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("card") and TileAt(atPosition) >= 0


func _drop_data(atPosition: Vector2, data: Variant) -> void:
	cardDropped.emit(data["card"], TileAt(atPosition))


func ClampPan() -> void:
	var mapSize := Vector2(World.W, World.H) * TileSize()
	var limit := ((mapSize - size) / 2.0).max(Vector2.ZERO)
	pan = pan.clamp(-limit, limit)
	queue_redraw()
