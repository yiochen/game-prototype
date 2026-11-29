extends Control
## A floating debug menu, shown only when the cheat flag is on (scripts/cheats.gd).
## A small round DEV button floats over every screen: drag it out of the way,
## tap it to open a list of cheats. Screens don't own buttons here. They register a
## provider that is asked, each time the menu opens, for the cheats that fit what is
## on screen right now. A provider that has nothing to offer returns [].
##
##   menu.register("grid", func(): return [{"section": "Room grid", "label": "Serve nigiri", "action": serve}])
##
## An entry is {"section", "label", "action": Callable} or {"section", "info": text}.
## The menu closes after an action unless the entry sets "keep_open": true.
## Cheats are ordinary commands: rules never read the flag.

const INK := Color("fff4e0")
const DRAG_THRESHOLD := 10.0

var _providers: Dictionary = {}
var _order: Array[String] = []
var _handle: PanelContainer
var _handle_label: Label
var _panel: PanelContainer
var _list: VBoxContainer
var _unit := 1.0
## The handle's centre as a fraction of the menu's area, so it survives resizing.
var _anchor := Vector2(0.92, 0.62)
var _press := Vector2.ZERO
var _pressed := false
var _dragging := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	var frame := _box(Color(0.08, 0.09, 0.12), 12)
	frame.border_color = Color("c0392b")
	frame.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", frame)
	_panel.hide()
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_handle = PanelContainer.new()
	_handle.add_theme_stylebox_override("panel", _box(Color("c0392b"), 100))
	_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	_handle.gui_input.connect(_handle_input)
	_handle.tooltip_text = "Cheats"
	_handle_label = Label.new()
	_handle_label.text = "DEV"
	_handle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_handle_label.add_theme_color_override("font_color", INK)
	_handle.add_child(_handle_label)
	add_child(_handle)

## Adds or replaces a provider. Providers are asked in the order they were first registered.
func register(id: String, provider: Callable) -> void:
	if not _providers.has(id): _order.append(id)
	_providers[id] = provider

func unregister(id: String) -> void:
	_providers.erase(id)
	_order.erase(id)

func is_open() -> bool:
	return _panel.visible

func open() -> void:
	_fill()
	_panel.show()
	_place()

func close() -> void:
	_panel.hide()

## Rebuilds the list if open, e.g. after a cheat changed what is offered.
func refresh() -> void:
	if _panel.visible:
		_fill()
		_place()

## The menu covers `area`; the handle stays inside it.
func layout(area: Rect2) -> void:
	position = area.position
	size = area.size
	_unit = clampf(minf(area.size.x / 390.0, area.size.y / 700.0), 0.6, 2.5)
	_handle_label.add_theme_font_size_override("font_size", int(13 * _unit))
	_handle.size = Vector2(48, 48) * _unit
	_place()

func _place() -> void:
	var half := _handle.size * 0.5
	var centre := (_anchor * size).clamp(half, size - half)
	_handle.position = centre - half
	if not _panel.visible: return
	var margin := 8 * _unit
	var width := minf(size.x - 2 * margin, 300 * _unit)
	var height := minf(size.y - 2 * margin, _list.get_combined_minimum_size().y + 24 * _unit)
	_panel.size = Vector2(width, height)
	# Opens beside the handle on whichever side has room, else above or below it.
	var x := centre.x - half.x - margin - width
	if x < margin: x = centre.x + half.x + margin
	var y := centre.y - height * 0.5
	if x + width > size.x - margin:
		x = clampf(centre.x - width * 0.5, margin, size.x - width - margin)
		y = centre.y - half.y - margin - height if centre.y > size.y * 0.5 else centre.y + half.y + margin
	_panel.position = Vector2(x, clampf(y, margin, size.y - height - margin))

func _handle_input(event: InputEvent) -> void:
	var pointer_down: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch
	var down: bool = pointer_down and event.pressed
	if down:
		_pressed = true
		_dragging = false
		_press = event.position
		_handle.accept_event()
	elif pointer_down and not down and _pressed:
		_pressed = false
		_handle.accept_event()
		if not _dragging:
			if _panel.visible: close()
			else: open()
	elif _pressed and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		var moved: Vector2 = (event as InputEventMouseMotion).position - _press if event is InputEventMouseMotion else (event as InputEventScreenDrag).position - _press
		if not _dragging and moved.length() < DRAG_THRESHOLD * _unit: return
		_dragging = true
		var centre := _handle.position + _handle.size * 0.5 + moved
		_anchor = (centre / size).clamp(Vector2.ZERO, Vector2.ONE)
		_place()
		_handle.accept_event()

func _fill() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var section := ""
	var any := false
	for id in _order:
		var entries: Variant = _providers[id].call()
		if not entries is Array: continue
		for entry in entries:
			if not entry is Dictionary: continue
			any = true
			if str(entry.get("section", "")) != section:
				section = str(entry.get("section", ""))
				var heading := _label(section, 12, Color("ffb36b"))
				_list.add_child(heading)
			if entry.has("info"):
				var info := _label(str(entry.info), 12, Color("c8c1b4"))
				info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				info.custom_minimum_size.x = 100
				_list.add_child(info)
			else:
				_list.add_child(_button(entry))
	if not any: _list.add_child(_label("No cheats for this screen.", 13, INK))

func _button(entry: Dictionary) -> Button:
	var button := Button.new()
	button.text = str(entry.get("label", "?"))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", int(14 * _unit))
	button.custom_minimum_size = Vector2(0, 40 * _unit)
	button.pressed.connect(func():
		if not entry.get("keep_open", false): close()
		var action: Callable = entry.get("action", Callable())
		if action.is_valid(): action.call()
		refresh())
	return button

func _label(text: String, font: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", int(font * _unit))
	return label

func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(8)
	return box
