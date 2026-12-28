extends Control
## The turn loop and the interface.

const World := preload("res://world.gd")
const MapView := preload("res://map_view.gd")
const CARD_NAMES := {"expand": "Expand", "attack": "Attack"}

var world: World
var map: MapView
var current := 1          # nation whose hand is being played
var hand: Array = []
var queued: Array = []    # cards waiting for the end of the round
var targeting := -1       # position in hand of an Attack waiting for a target
var resolving := false
var step_timer := 0.0
var events_shown := 0
var notes := {}           # year -> text
var note_year := 1        # the year the notes box is about

var title: Label
var name_edit: LineEdit
var stats: Label
var hand_box: HBoxContainer
var hint: Label
var undo_button: Button
var next_button: Button
var chronicle: RichTextLabel
var notes_edit: TextEdit
var notes_label: Label


func _ready() -> void:
	world = World.new(randi())
	_build_interface()
	_show_new_events()
	_start_turn(1)


func _build_interface() -> void:
	var columns := HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(columns)

	map = MapView.new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.tile_clicked.connect(_on_tile_clicked)
	columns.add_child(map)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 380
	columns.add_child(panel)

	title = _label(panel)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Nation name"
	name_edit.text_changed.connect(_on_name_changed)
	panel.add_child(name_edit)
	stats = _label(panel)
	hand_box = HBoxContainer.new()
	panel.add_child(hand_box)
	hint = _label(panel)
	undo_button = _button(panel, "Undo this nation's cards", _on_undo)
	next_button = _button(panel, "", _on_next)

	_label(panel).text = "Chronicle"
	chronicle = RichTextLabel.new()
	chronicle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chronicle.scroll_following = true
	chronicle.selection_enabled = true
	panel.add_child(chronicle)

	notes_label = _label(panel)
	notes_label.text = "Your notes on year 1"
	notes_edit = TextEdit.new()
	notes_edit.custom_minimum_size.y = 140
	notes_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	panel.add_child(notes_edit)
	_button(panel, "Export to Markdown", _on_export)


func _label(parent: Node) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


# ---------- turns ----------

func _start_turn(id: int) -> void:
	current = id
	targeting = -1
	hand = []
	for i in 2:
		hand.append({"type": "expand" if world.rng.randf() < 0.6 else "attack", "used": false})
	name_edit.text = world.nations[id].name
	name_edit.editable = true
	hint.text = "Play any of these cards, or skip them."
	_refresh()


func _refresh() -> void:
	var nation: Dictionary = world.nations[current]
	title.text = "Year %d: %s to play" % [world.year, nation.name]
	title.add_theme_color_override("font_color", MapView.NATION_COLOURS[current])
	stats.text = "Troops: %d    Lands: %d" % [int(nation.troops), nation.tiles]

	for child in hand_box.get_children():
		child.queue_free()
	for i in hand.size():
		var button := _button(hand_box, CARD_NAMES[hand[i].type], _on_card.bind(i))
		button.custom_minimum_size = Vector2(110, 60)
		button.disabled = hand[i].used or resolving

	var is_last := _next_living(current) == -1
	next_button.text = "Advance time" if is_last else "Next nation"
	next_button.disabled = resolving
	undo_button.disabled = resolving
	map.draw_world(world, 0 if resolving else current)


func _next_living(after: int) -> int:
	for id in range(after + 1, world.nations.size()):
		if world.is_alive(id):
			return id
	return -1


func _on_card(index: int) -> void:
	targeting = -1
	if hand[index].type == "expand":
		_queue_card(index, World.EMPTY)
		hint.text = "%s will expand." % world.nations[current].name
	else:
		targeting = index
		hint.text = "Click a neighbouring nation on the map."


func _queue_card(index: int, target: int) -> void:
	hand[index].used = true
	queued.append({"nation": current, "type": hand[index].type, "target": target})
	_refresh()


func _on_tile_clicked(tile: int) -> void:
	if resolving or targeting < 0:
		return
	var target := world.tile_owner[tile]
	if target == World.EMPTY or target == current:
		hint.text = "Click another nation's land."
	elif not world.share_border(current, target):
		hint.text = "%s does not share a border." % world.nations[target].name
	else:
		hint.text = "%s will attack %s." % [world.nations[current].name, world.nations[target].name]
		var index := targeting
		targeting = -1
		_queue_card(index, target)


func _on_undo() -> void:
	queued = queued.filter(func(card): return card.nation != current)
	for card in hand:
		card.used = false
	targeting = -1
	hint.text = "Cards returned to hand."
	_refresh()


func _on_next() -> void:
	var next := _next_living(current)
	if next != -1:
		_start_turn(next)
		return
	resolving = true
	targeting = -1
	hand = []
	name_edit.editable = false
	hint.text = "Time passes..."
	world.start_resolution(queued)
	queued = []
	_refresh()


func _process(delta: float) -> void:
	if not resolving:
		return
	step_timer += delta
	if step_timer < 0.05:
		return
	step_timer = 0.0
	var still_going := world.step()
	map.draw_world(world, 0)
	if not still_going:
		_finish_round()


func _finish_round() -> void:
	resolving = false
	_show_new_events()
	notes[note_year] = notes_edit.text
	note_year = world.year  # write about what you just watched
	notes_edit.text = notes.get(note_year, "")
	notes_label.text = "Your notes on year %d" % note_year
	world.end_year()
	for id in range(1, world.nations.size()):
		if world.is_alive(id):
			_start_turn(id)
			return


# ---------- history ----------

func _show_new_events() -> void:
	while events_shown < world.events.size():
		var e: Dictionary = world.events[events_shown]
		chronicle.add_text("Year %d: %s\n" % [e.year, world.describe(e)])
		events_shown += 1


func _redraw_chronicle() -> void:
	chronicle.clear()
	events_shown = 0
	_show_new_events()


func _on_name_changed(text: String) -> void:
	if text.strip_edges() == "":
		return
	world.nations[current].name = text.strip_edges()
	title.text = "Year %d: %s to play" % [world.year, text.strip_edges()]
	_redraw_chronicle()


func _on_export() -> void:
	notes[note_year] = notes_edit.text
	var file := FileAccess.open("user://chronicle.md", FileAccess.WRITE)
	if file == null:
		hint.text = "Could not write the file."
		return
	file.store_line("# Chronicle")
	for year in range(1, world.year + 1):
		file.store_line("\n## Year %d\n" % year)
		for e in world.events:
			if e.year == year:
				file.store_line("- " + world.describe(e))
		var note: String = notes.get(year, "")
		if note.strip_edges() != "":
			file.store_line("\n**Notes:** " + note)
	file.close()
	OS.shell_open(ProjectSettings.globalize_path("user://"))
	hint.text = "Saved chronicle.md"
