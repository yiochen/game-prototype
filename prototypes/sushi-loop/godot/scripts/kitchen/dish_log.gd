extends Control
## The dish log (#94): every dish a Plater has finished on the best plate it has been on,
## and a silhouette for the rest. "Dive" marks one whose ingredient is still to be caught.
signal closed
const Kitchen = preload("res://scripts/features/kitchen.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiClose = preload("res://scripts/ui/ui_close.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const DishPicture = preload("res://scripts/kitchen/dish_picture.gd")
const PriceLine = preload("res://scripts/kitchen/price_line.gd")
const PlaterSheet = preload("res://scripts/kitchen/plater_sheet.gd")
const VEIL := Color("0d1230a8")
const UNKNOWN := Color("8f6b45")
const COLUMNS := 3
## A dish's row in kit px: its picture, name, price and the gap after them.
const ROW := 134.0
const PICTURE := 92.0

var unit := 1.0
var panel: UiBox
var close_button: UiClose
## {recipe id: {"picture", "name", "price"}}
var entries: Dictionary = {}
var _well: UiBox
var _title: Label
var _made: Label
var _press := -1
var _area := Rect2()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	panel = UiBox.new(UiKit.panel()); panel.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(panel)
	_well = UiBox.new(UiKit.catalog()); panel.add_child(_well)
	_title = PlaterSheet.label(panel, "Dishes"); _made = PlaterSheet.label(panel, "", 800)
	close_button = UiClose.new(); close_button.accessibility_name = "Close"; panel.add_child(close_button)
	close_button.pressed.connect(func(): closed.emit())
	for id in Kitchen.balance().recipes:
		var picture := DishPicture.new(); _well.add_child(picture)
		var caption := PlaterSheet.label(_well, "", 850, HORIZONTAL_ALIGNMENT_CENTER)
		var price := PriceLine.new(); _well.add_child(price)
		entries[id] = {"picture": picture, "name": caption, "price": price}
	hide()

func use_art(art) -> void:
	for id in entries: entries[id].picture.art = art

func open_log(plated: Dictionary, caught: Array, still := false) -> void:
	_made.text = "%d of %d made" % [plated.size(), entries.size()]
	for id in entries:
		var entry: Dictionary = entries[id]
		var recipe: Dictionary = Kitchen.balance().recipes[id]
		var known := plated.has(id)
		var level := int(plated.get(id, Kitchen.PAPER))
		entry.picture.put(recipe.has, level, not known)
		entry.name.text = str(recipe.name) if known else "???"
		entry.name.add_theme_color_override("font_color", UiKit.INK if known else UNKNOWN)
		var dive: bool = recipe.has.any(func(token):
			var item := Kitchen.item_of(token)
			return Kitchen.catch_of(item) != "" and not Kitchen.unlocked(item, caught))
		var line: Array = []
		if known: line = [PriceLine.price(Kitchen.price_of(id, level), 15.0, 14.0)]
		elif dive: line = [{"text": "Dive", "px": 12.0, "icon": 14.0, "glyph": "anchor", "color": UNKNOWN}]
		entry.price.put(line, unit)
		entry.name.accessibility_name = "%s, %d on a %s plate" % [entry.name.text, Kitchen.price_of(id, level), Kitchen.plate_name(level)] if known else "Not made yet" + (", needs a catch from a dive" if dive else "")
	_layout()
	show()
	if not still: UiMotion.pop(panel)
	close_button.grab_focus(true)

func layout(area: Rect2, scale_unit: float) -> void:
	_area = area; unit = scale_unit
	position = Vector2.ZERO; size = get_parent().size
	_layout()

func _layout() -> void:
	if _area.size == Vector2.ZERO: return
	var u := unit
	var rows := ceili(entries.size() / float(COLUMNS))
	# A short screen gets smaller pictures, never smaller words.
	var row := clampf((_area.size.y / u - 116.0) / rows, ROW - 46.0, ROW)
	var side := PICTURE - (ROW - row)
	var inner := rows * row + 14.0
	var h := 68.0 + inner + 13.0
	UiMotion.settle(panel)
	panel.configure(UiKit.panel(), u)
	panel.size = Vector2(366.0, h) * u
	panel.position = _area.position + (_area.size - panel.size) * 0.5
	PlaterSheet.place(_title, Rect2(23, 14, 240, 28), 22.0, u)
	PlaterSheet.place(_made, Rect2(23, 41, 240, 20), 14.0, u)
	close_button.setup({}, u); close_button.position = Vector2(366.0 - 61.0, 17.0) * u
	_well.configure(UiKit.catalog(), u)
	_well.position = Vector2(11.0, 72.0) * u; _well.size = Vector2(344.0, inner) * u
	var col := 332.0 / COLUMNS
	var ids := entries.keys()
	for i in ids.size():
		var entry: Dictionary = entries[ids[i]]
		var at := Vector2(6.0 + (i % COLUMNS) * col, 12.0 + floori(i / float(COLUMNS)) * row)
		entry.picture.position = (at + Vector2((col - side) * 0.5, 0)) * u; entry.picture.size = Vector2(side, side) * u
		PlaterSheet.place(entry.name, Rect2(at + Vector2(0, side), Vector2(col, 18.0)), 13.0, u)
		entry.price.position = (at + Vector2(0, side + 17.0)) * u; entry.price.size = Vector2(col, 21.0) * u
		entry.price.put(entry.price.parts, u)
	queue_redraw()

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), VEIL)

## A tap on the veil closes the log.
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch: return
	accept_event()
	if event.pressed: _press = event.index
	elif event.index == _press:
		_press = -1
		if not event.canceled: closed.emit()
