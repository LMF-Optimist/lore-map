extends Control
## The turn loop and the interface.

const World := preload("res://world.gd")
const MapView := preload("res://map_view.gd")
const CARDNAMES := {"expand": "Expand", "attack": "Attack"}
const CARDVIEW := preload("res://card_view.gd")

var world: World
var map: MapView
var current := 1          # nation whose hand is being played
var placing := true		  # true = placing a new nation, false = playing cards
var hand: Array = []
var queued: Array = []    # cards waiting for the end of the round
var targeting := -1       # position in hand of an Attack waiting for a target
var resolving := false
var stepTimer := 0.0
var eventsShown := 0
var notes := {}           # year -> text
var noteYear := 0         # the year the notes box is about

var title: Label
var nameEdit: LineEdit
var stats: Label
var handBox: HBoxContainer
var hint: Label
var undoButton: Button
var nextButton: Button
var chronicle: RichTextLabel
var notesEdit: TextEdit
var notesLabel: Label


func _ready() -> void:
	world = World.new(randi())
	BuildInterface()
	nameEdit.editable = false
	undoButton.disabled = true
	nextButton.disabled = true
	nextButton.text = "Next nation"
	ChooseMap()


func ChooseMap() -> void:
	var dialog := FileDialog.new()
	dialog.title = "Choose a greyscale map (cancel for random)"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = ["*.png ; PNG image", "*.jpg ; JPEG image", "*.jpeg ; JPEG image"]
	dialog.use_native_dialog = true
	dialog.file_selected.connect(OnMapChosen)
	dialog.canceled.connect(StartWorld.bind(null))
	add_child(dialog)
	dialog.popup_centered(Vector2i(800, 600))


func OnMapChosen(path: String) -> void:
	StartWorld(Image.load_from_file(path))


func StartWorld(heightMap: Image) -> void:
	world = World.new(randi(), heightMap)
	map.DrawWorld(world, 0)
	PromptPlacement()


func PromptPlacement() -> void:
	var id := world.nations.size()
	title.text = "Place %s" % World.STARTNAMES[id-1]
	title.add_theme_color_override("font_color", MapView.NATIONCOLOURS[id])
	hint.text = "Click on land to found your nation."


func PlaceNation(tile: int) -> void:
	if not world.FoundNation(tile):
		hint.text = "Cannot place a nation there."
		return
	ShowNewEvents()
	map.DrawWorld(world, 0)
	if world.nations.size() <= World.STARTNAMES.size():
		PromptPlacement()
	else:
		placing = false
		StartTurn(1)


func BuildInterface() -> void:
	var columns := HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(columns)

	map = MapView.new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.tileClicked.connect(OnTileClicked)
	map.cardDropped.connect(OnCardDropped)
	columns.add_child(map)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 380
	columns.add_child(panel)

	title = MakeLabel(panel)
	nameEdit = LineEdit.new()
	nameEdit.placeholder_text = "Nation name"
	nameEdit.text_changed.connect(OnNameChanged)
	panel.add_child(nameEdit)
	stats = MakeLabel(panel)
	handBox = HBoxContainer.new()
	panel.add_child(handBox)
	hint = MakeLabel(panel)
	undoButton = MakeButton(panel, "Undo this nation's cards", OnUndo)
	nextButton = MakeButton(panel, "", OnNext)

	MakeLabel(panel).text = "Chronicle"
	chronicle = RichTextLabel.new()
	chronicle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chronicle.scroll_following = true
	chronicle.selection_enabled = true
	panel.add_child(chronicle)

	notesLabel = MakeLabel(panel)
	notesLabel.text = "Your notes on year 0"
	notesEdit = TextEdit.new()
	notesEdit.custom_minimum_size.y = 140
	notesEdit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	panel.add_child(notesEdit)
	MakeButton(panel, "Export to Markdown", OnExport)


func MakeLabel(parent: Node) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func MakeButton(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


# ---------- turns ----------

func StartTurn(id: int) -> void:
	current = id
	targeting = -1
	hand = []
	for i in 2:
		hand.append({"type": "expand" if world.rng.randf() < 0.6 else "attack", "used": false})
	nameEdit.text = world.nations[id].name
	nameEdit.editable = true
	hint.text = "Play any of these cards, or skip them."
	Refresh()


func Refresh() -> void:
	var nation: Dictionary = world.nations[current]
	title.text = "Year %d: %s to play" % [world.year, nation.name]
	title.add_theme_color_override("font_color", MapView.NATIONCOLOURS[current])
	stats.text = "Troops: %d    Lands: %d" % [int(nation.troops), nation.tiles]

	for child in handBox.get_children():
		child.queue_free()
	handBox.custom_minimum_size.y = 195
	for i in hand.size():
		if hand[i].used or resolving:
			continue
		var card := CARDVIEW.new()
		card.Setup(i, hand[i].type)
		handBox.add_child(card)

	var isLast := NextLiving(current) == -1
	nextButton.text = "Advance time" if isLast else "Next nation"
	nextButton.disabled = resolving
	undoButton.disabled = resolving
	map.DrawWorld(world, 0 if resolving else current)


func NextLiving(after: int) -> int:
	for id in range(after + 1, world.nations.size()):
		if world.IsAlive(id):
			return id
	return -1


func QueueCard(index: int, target: int) -> void:
	hand[index].used = true
	queued.append({"nation": current, "type": hand[index].type, "target": target})
	Refresh()


func OnTileClicked(tile: int) -> void:
	if world != null and placing:
		PlaceNation(tile)


func OnCardDropped(index: int, tile: int) -> void:
	var target := world.tileOwner[tile]
	var nation: Dictionary = world.nations[current]
	if hand[index].type == "expand":
		if target != current:
			hint.text = "Drop Expand on %s's own land." % nation.name
			return
		hint.text = "%s will expand." % nation.name
		QueueCard(index, World.EMPTY)
	elif target == World.EMPTY or target == current:
		hint.text = "Drop Attack on another nation."
	elif not world.ShareBorder(current, target):
		hint.text = "%s does not share a border." % world.nations[target].name
	else:
		hint.text = "%s will attack %s." % [nation.name, world.nations[target].name]
		QueueCard(index, target)

func OnUndo() -> void:
	queued = queued.filter(func(card): return card.nation != current)
	for card in hand:
		card.used = false
	targeting = -1
	hint.text = "Cards returned to hand."
	Refresh()


func OnNext() -> void:
	var next := NextLiving(current)
	if next != -1:
		StartTurn(next)
		return
	resolving = true
	targeting = -1
	hand = []
	nameEdit.editable = false
	hint.text = "Time passes..."
	world.StartResolution(queued)
	queued = []
	Refresh()


func _process(delta: float) -> void:
	if not resolving:
		return
	stepTimer += delta
	if stepTimer < 0.05:
		return
	stepTimer = 0.0
	var stillGoing := world.Step()
	map.DrawWorld(world, 0)
	if not stillGoing:
		FinishRound()


func FinishRound() -> void:
	resolving = false
	ShowNewEvents()
	notes[noteYear] = notesEdit.text
	noteYear = world.year  # write about what you just watched
	notesEdit.text = notes.get(noteYear, "")
	notesLabel.text = "Your notes on year %d" % noteYear
	world.EndPeriod()
	for id in range(1, world.nations.size()):
		if world.IsAlive(id):
			StartTurn(id)
			return


# ---------- history ----------

func ShowNewEvents() -> void:
	while eventsShown < world.events.size():
		var e: Dictionary = world.events[eventsShown]
		chronicle.add_text("Year %d: %s\n" % [e.year, world.Describe(e)])
		eventsShown += 1


func RedrawChronicle() -> void:
	chronicle.clear()
	eventsShown = 0
	ShowNewEvents()


func OnNameChanged(text: String) -> void:
	if text.strip_edges() == "":
		return
	world.nations[current].name = text.strip_edges()
	title.text = "Year %d: %s to play" % [world.year, text.strip_edges()]
	RedrawChronicle()


func OnExport() -> void:
	notes[noteYear] = notesEdit.text
	var file := FileAccess.open("user://chronicle.md", FileAccess.WRITE)
	if file == null:
		hint.text = "Could not write the file."
		return
	file.store_line("# Chronicle")
	for year in range(0, world.year + 1, world.timePeriod):
		file.store_line("\n## Year %d\n" % year)
		for e in world.events:
			if e.year == year:
				file.store_line("- " + world.Describe(e))
		var note: String = notes.get(year, "")
		if note.strip_edges() != "":
			file.store_line("\n**Notes:** " + note)
	file.close()
	OS.shell_open(ProjectSettings.globalize_path("user://"))
	hint.text = "Saved chronicle.md"
