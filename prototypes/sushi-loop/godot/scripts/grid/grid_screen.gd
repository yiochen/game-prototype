extends Control
## A plain stand-in grid screen for verifying the room grid rules (#86).
## No approved art: flat panels and default buttons only. The real home screen
## is #88. Reads the session snapshot's `grid` and asks for commands; the game
## sends them through dispatch() and calls refresh() with the new snapshot.
signal command_requested(request: Dictionary)
signal close_requested
## A tile was tapped (for the click sound).
signal tapped
## A guest room's Enter button (#89; every guest room since #87), with its plot key.
signal enter_room_requested(room: String)
## The dock's Workshop or Submarine button (#89: the dock moved to the grid).
signal dock_requested(destination: String)
const GridRules = preload("res://scripts/grid/grid.gd")

const KIND_COLORS := {"guest": Color("d9774f"), "kitchen": Color("5f8fb3"), "dock": Color("6f9f6a")}
const STATE_COLORS := {"locked": Color("3b3f4a"), "trash": Color("8a7a5c"), "empty": Color("c9b79a")}
const PIER := Color("2a2f3a")
const INK := Color("fff4e0")

var _grid: Dictionary = {}
## The open guest room's readout (snapshot.room, #89); {} in a legacy game.
var _room: Dictionary = {}
## Every guest room's readout by plot key (snapshot.rooms, #87); {} in a legacy game.
var _rooms: Dictionary = {}
## What the board's buttons depend on; numbers alone update labels in place.
var _structure: Array = []
## The selected room's live lines in the sheet, updated in place.
var _sheet_readout: Label
var _sheet_collect: Button
var _coins := 0
var _selected := ""
## While choosing where a pipe goes: {"from": key, "outlet": index}.
var _linking: Dictionary = {}
var _message := ""
var _unit := 1.0
var _tiles: Dictionary = {}
var _header: Label
var _back: Button
var _board: Control
var _pipes: Control
var _sheet: VBoxContainer
var _sheet_panel: PanelContainer
var _notice: Label

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_header = _label("", 18)
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_header)
	_back = _button("Back", func(): close_requested.emit())
	add_child(_back)
	_board = Control.new()
	add_child(_board)
	_pipes = Control.new()
	_pipes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pipes.draw.connect(_draw_pipes)
	add_child(_pipes)
	_sheet_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1f2430")
	box.set_corner_radius_all(10)
	box.set_content_margin_all(10)
	_sheet_panel.add_theme_stylebox_override("panel", box)
	add_child(_sheet_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet_panel.add_child(scroll)
	_sheet = VBoxContainer.new()
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_sheet)
	_notice = _label("", 15)
	_notice.add_theme_color_override("font_color", Color("ffb3a0"))
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_notice)

func open(snapshot: Dictionary) -> void:
	_selected = ""
	_linking = {}
	_message = ""
	show()
	refresh(snapshot)

## The game calls this every frame. Rebuilding frees the tile buttons, which would
## drop a press in progress, so only a changed grid rebuilds; cash alone updates the header.
func refresh(snapshot: Dictionary) -> void:
	var grid: Dictionary = snapshot.get("grid", {})
	var coins := int(snapshot.get("coins", 0))
	var room := _readout(snapshot.get("room", {}))
	var rooms: Dictionary = snapshot.get("rooms", {})
	var structure := [grid, room.get("in", 0), room.get("out", 0)]
	for key in rooms:
		var r: Dictionary = rooms[key]
		structure.append([key, r.open, int(r.notes) > 0, int(r.piles) >= int(r.piles_max), int(r.drops) > 0])
	var changed := structure != _structure or _tiles.is_empty()
	_structure = structure
	_room = room
	_rooms = rooms
	_grid = grid
	_coins = coins
	if not visible: return
	if changed: _rebuild()
	else: _update_numbers()

## Cash a minute, totals and notes change every few frames: labels only.
func _update_numbers() -> void:
	_header.text = _header_text()
	for p in _grid.get("plots", []):
		if _tiles.has(p.key) and is_instance_valid(_tiles[p.key]): _tiles[p.key].text = _tile_text(p)
	if is_instance_valid(_sheet_readout) and _rooms.has(_selected): _sheet_readout.text = _room_lines(_rooms[_selected])
	if is_instance_valid(_sheet_collect) and _rooms.has(_selected): _sheet_collect.text = "Collect $%d" % int(_rooms[_selected].notes)

## The outcome of the last command: a refusal is explained under the board.
func result(outcome: Dictionary) -> void:
	_message = "" if outcome.get("ok", false) else describe(outcome)
	if outcome.get("ok", false) and not _linking.is_empty(): _linking = {}
	if visible: _rebuild()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible: _rebuild()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("141821"))

# ---------------------------------------------------------------- layout

func _rebuild() -> void:
	if _grid.is_empty(): return
	_unit = clampf(minf(size.x / 390.0, size.y / 700.0), 0.6, 2.5)
	var pad := 12.0 * _unit
	var view := _grid
	_header.text = _header_text()
	_header.add_theme_font_size_override("font_size", int(16 * _unit))
	_back.add_theme_font_size_override("font_size", int(16 * _unit))
	_back.size = Vector2(80, 40) * _unit
	_back.position = Vector2(size.x - pad - _back.size.x, pad)
	_header.position = Vector2(pad, pad)
	_header.size = Vector2(size.x - 3 * pad - _back.size.x, 40 * _unit)
	var columns := int(view.columns)
	var rows := int(view.rows)
	var top := pad + 52 * _unit
	var width := size.x - 2 * pad
	var gap := 8.0 * _unit
	var tile := minf((width - gap * (columns - 1)) / columns, (size.y * 0.5 - top) / (rows + 0.4))
	var board_width := tile * columns + gap * (columns - 1)
	_board.position = Vector2((size.x - board_width) * 0.5, top)
	_board.size = Vector2(board_width, tile * rows + gap * (rows - 1) + tile * 0.4)
	for child in _board.get_children(): child.queue_free()
	_tiles.clear()
	for p in view.plots:
		var button := _tile(p)
		button.position = Vector2(int(p.c) * (tile + gap), int(p.r) * (tile + gap))
		button.size = Vector2(tile, tile)
		_board.add_child(button)
		_tiles[p.key] = button
	var sea := _label("~ the sea ~", 13)
	sea.add_theme_font_size_override("font_size", int(13 * _unit))
	sea.add_theme_color_override("font_color", Color("6fa8d6"))
	sea.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sea.position = Vector2(0, rows * (tile + gap))
	sea.size = Vector2(board_width, tile * 0.4)
	_board.add_child(sea)
	_pipes.position = _board.position
	_pipes.size = _board.size
	_pipes.queue_redraw()
	var below := _board.position.y + _board.size.y + gap
	_notice.text = _message
	_notice.add_theme_font_size_override("font_size", int(14 * _unit))
	_notice.position = Vector2(pad, below)
	_notice.size = Vector2(width, 22 * _unit)
	# A locked plot's sheet already gives its reason.
	var selected := _plot(_selected)
	_notice.visible = _message != "" and not (selected.get("state") == "locked" and _message == describe(selected.open))
	var sheet_top := below + (26 * _unit if _notice.visible else 0.0)
	_sheet_panel.position = Vector2(pad, sheet_top)
	_sheet_panel.size = Vector2(width, size.y - sheet_top - pad)
	_fill_sheet()
	queue_redraw()

## Only what the tile shows, so the board rebuilds when that changes, not every frame.
static func _readout(room: Dictionary) -> Dictionary:
	if room.is_empty(): return {}
	var ins := 0
	var outs := 0
	for hatch in room.hatches:
		if hatch.kind == "in": ins += 1
		else: outs += 1
	return {"per_minute": int(room.per_minute), "notes": int(room.notes), "piles": int(room.piles), "piles_max": int(room.piles_max),
		"signal": bool(room.signal), "drops": int(room.drops), "in": ins, "out": outs}

## The guest room on screen behind the grid (#87: any guest room can be).
func _is_open_room(p: Dictionary) -> bool:
	return bool(_rooms.get(str(p.get("key", "")), {}).get("open", false))

## A guest room with rules (#87): every guest room of a guest room game.
func _is_room(p: Dictionary) -> bool:
	return _rooms.has(str(p.get("key", "")))

## A room's live numbers for the sheet.
func _room_lines(r: Dictionary) -> String:
	return "Earning $%d a minute · $%d since the app opened. Notes waiting: $%d in %d of %d piles%s." % [int(r.per_minute), int(r.total), int(r.notes), int(r.piles), int(r.piles_max), " (full: guests stop tipping)" if int(r.piles) >= int(r.piles_max) else ""]

func _header_text() -> String:
	return "Cash %d   ·   Variety %d / %d needed   ·   Plots opened %d (next %d)" % [_coins, int(_grid.variety_now), int(_grid.variety_needed), int(_grid.opened), int(_grid.open_price)]

func _tile_text(p: Dictionary) -> String:
	var lines: Array[String] = []
	match p.state:
		"locked": lines.append("Locked" if not p.open.ok else "Open %d" % int(p.open.cost))
		"trash": lines.append("Trash ×%d\nnext %d" % [p.pieces.size(), int(p.next_price)])
		"empty": lines.append("Empty")
		"room": lines.append(str(p.name).replace("Guest room", "Guests") + ("  ◉" if _is_open_room(p) else ""))
	if _is_room(p):
		# Tile readout (#87), a stand-in for #88's bubbles: cash a minute and the total since the app opened.
		var r: Dictionary = _rooms[p.key]
		lines.append("$%d/min · $%d%s" % [int(r.per_minute), int(r.total), "  ⚠" if r.signal else ""])
		lines.append("notes $%d · in %d/%d" % [int(r.notes), p.inbound.size(), int(p.shape.in)])
	elif p.state == "room" and p.kind == "guest": lines.append("in %d/%d · out %d" % [p.inbound.size(), int(p.shape.in), int(p.shape.out)])
	else: lines.append("in %d · out %d" % [int(p.shape.in), int(p.shape.out)])
	if not _linking.is_empty() and p.state == "room" and p.kind == "guest" and p.key != _linking.from:
		var cost := _pipe_cost(_linking.from, p.key)
		lines.append("pipe %s" % ("free" if cost == 0 else str(cost)))
	return "\n".join(lines)

func _tile(p: Dictionary) -> Button:
	var button := Button.new()
	button.clip_text = true
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override("font_size", int(11 * _unit))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	var color: Color = KIND_COLORS.get(p.get("kind"), STATE_COLORS.get(p.state, PIER))
	if not _linking.is_empty() and p.state == "room" and p.kind == "guest" and p.key != _linking.from: color = color.lightened(0.25)
	button.text = _tile_text(p)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(8 * _unit))
	if p.key == _selected:
		style.border_color = Color("ffe27a")
		style.set_border_width_all(int(3 * _unit))
	if p.state == "locked" and p.open.ok:
		style.border_color = Color("9fe07a")
		style.set_border_width_all(int(2 * _unit))
	var hover: StyleBoxFlat = style.duplicate()
	hover.bg_color = color.lightened(0.12)
	var pressed: StyleBoxFlat = style.duplicate()
	pressed.bg_color = color.darkened(0.3)
	pressed.content_margin_top = 4 * _unit
	for state in ["normal", "focus"]: button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.pressed.connect(_tap.bind(str(p.key)))
	return button

## Pipes as lines between tile centres, coloured by outlet.
func _draw_pipes() -> void:
	for p in _grid.get("plots", []):
		if p.state != "room": continue
		for i in p.get("outs", []).size():
			var to: String = p.outs[i].to
			if to == "" or not _tiles.has(to) or not _tiles.has(p.key): continue
			var a: Control = _tiles[p.key]
			var b: Control = _tiles[to]
			var offset := Vector2((i - 0.5) * 10.0 * _unit, 0)
			var from_point := a.position + a.size * Vector2(0.5, 0.85) + offset
			var to_point := b.position + b.size * Vector2(0.5, 0.15) + offset
			_pipes.draw_line(from_point, to_point, Color("ffe27a"), 3.0 * _unit, true)
			_pipes.draw_circle(to_point, 5.0 * _unit, Color("ffe27a"))

# ---------------------------------------------------------------- sheet

func _fill_sheet() -> void:
	for child in _sheet.get_children(): child.queue_free()
	_sheet_readout = null
	_sheet_collect = null
	var p := _plot(_selected)
	if not _linking.is_empty():
		_sheet.add_child(_text("Pick a guest room for %s, outlet %d. Pipes cost %d a plot, paid once." % [_plot(_linking.from).name, int(_linking.outlet) + 1, int(GridRules.definition().pipe_per_plot)]))
		_row([_button("Cancel", _cancel_link)])
	elif p.is_empty():
		_sheet.add_child(_text("Tap a plot. Green outline: can open now. Gold lines are pipes."))
	else:
		_sheet.add_child(_text(_title(p), 17))
		match p.state:
			"locked":
				_sheet.add_child(_text("Opens a plot of %d–%d pieces of trash." % [int(GridRules.definition().trash.min), int(GridRules.definition().trash.max)] if p.open.ok else describe(p.open)))
				_row([_action("Open for %d" % int(p.open.get("cost", _grid.open_price)), {"type": "grid_open"}, p)])
			"trash":
				var prices := []
				for piece in p.pieces: prices.append(str(int(piece.price)))
				_sheet.add_child(_text("Trash left: %s" % ", ".join(prices) + ("  (the dock is under it)" if p.becomes == "dock" else "")))
				_row([_action("Clear one for %d" % int(p.next_price), {"type": "grid_clear"}, p)])
			"empty":
				_row([_action("Build guest room (%d)" % int(GridRules.definition().build.guest.price), {"type": "grid_build", "kind": "guest"}, p),
					_action("Build kitchen (%d)" % int(GridRules.definition().build.kitchen.price), {"type": "grid_build", "kind": "kitchen"}, p)])
			"room":
				_sheet.add_child(_text("Spent %d · demolish refunds %d" % [int(p.spent), int(p.refund)]))
				if _is_room(p):
					var r: Dictionary = _rooms[p.key]
					if _is_open_room(p): _sheet.add_child(_text("On screen behind the grid."))
					_sheet_readout = _text(_room_lines(r))
					_sheet.add_child(_sheet_readout)
					if int(r.drops) > 0: _sheet.add_child(_text("%sPlates dropped at a full inlet: %d" % ["⚠ " if r.signal else "", int(r.drops)]))
					var key := str(p.key)
					_sheet_collect = _button("Collect $%d" % int(r.notes), func(): command_requested.emit({"type": "room_collect", "room": key}))
					_sheet_collect.disabled = int(r.notes) <= 0
					_row([_button("Enter room", func(): enter_room_requested.emit(key)), _sheet_collect])
				if p.kind == "dock" and not _room.is_empty():
					_row([_button("Workshop", func(): dock_requested.emit("Workshop")), _button("Submarine", func(): dock_requested.emit("Submarine"))])
				if p.kind == "guest":
					var from_names := []
					for pipe in p.inbound: from_names.append(_plot(pipe[0]).name)
					_sheet.add_child(_text("Inlets: %d of %d used%s" % [p.inbound.size(), int(p.shape.in), (" (from %s)" % ", ".join(from_names)) if not from_names.is_empty() else " · eats market plates"]))
				for i in p.outs.size():
					var to: String = p.outs[i].to
					var buttons := [_label_box("Outlet %d → %s" % [i + 1, _plot(to).name if to != "" else "nothing"]),
						_button("Pipe to…", _start_link.bind(str(p.key), i))]
					if to != "": buttons.append(_action("Remove pipe", {"type": "grid_link", "outlet": i, "to": ""}, p))
					_row(buttons)
				if p.kind != "dock" and not _is_open_room(p): _row([_action("Demolish (+%d)" % int(p.refund), {"type": "grid_demolish"}, p)])
				elif p.kind == "dock": _sheet.add_child(_text("The dock stays: it holds the submarine."))
				else: _sheet.add_child(_text("Enter another room to demolish this one."))

func _cancel_link() -> void:
	_linking = {}
	_rebuild()

func _start_link(from: String, outlet: int) -> void:
	_linking = {"from": from, "outlet": outlet}
	_message = ""
	_rebuild()

func _tap(plot_key: String) -> void:
	tapped.emit()
	if not _linking.is_empty():
		var from := GridRules.cell(_linking.from)
		command_requested.emit({"type": "grid_link", "c": from.x, "r": from.y, "outlet": int(_linking.outlet), "to": plot_key})
		return
	_selected = "" if _selected == plot_key else plot_key
	_message = ""
	_rebuild()

func _action(caption: String, request: Dictionary, p: Dictionary) -> Button:
	var full := request.duplicate()
	full.merge({"c": int(p.c), "r": int(p.r)}, true)
	return _button(caption, func(): command_requested.emit(full))

# ---------------------------------------------------------------- text

static func describe(outcome: Dictionary) -> String:
	match str(outcome.get("reason", "")):
		"off_grid": return "That's off the pier."
		"already_open": return "Already open."
		"not_beside_open": return "Open a plot next to the restaurant first."
		"needs_variety": return "Needs %d kind%s of dish made (now %d)." % [int(outcome.needed), "" if int(outcome.needed) == 1 else "s", int(outcome.now)]
		"cash": return "Not enough cash: costs %d." % int(outcome.cost)
		"nothing_to_clear": return "Nothing to clear."
		"not_buildable": return "That can't be built."
		"not_empty": return "Clear the plot first."
		"nothing_to_demolish": return "Nothing to demolish."
		"dock_stays": return "The dock stays: it holds the submarine."
		"no_cash": return "No notes to collect."
		"no_outlet": return "No such outlet."
		"self_link": return "A room can't pipe to itself."
		"not_guest_room": return "Pipes run into guest rooms."
		"no_free_inlet": return "%s has no free inlet." % str(outcome.get("room", "That room"))
		"save_blocked": return "Saving is blocked."
	return "Can't do that (%s)." % str(outcome.get("reason", "?"))

func _title(p: Dictionary) -> String:
	var name: String = p.get("name", {"locked": "Locked plot", "trash": "Plot under trash", "empty": "Empty plot"}.get(p.state, "Plot"))
	return "%s  (%d,%d) · %d in, %d out" % [name, int(p.c), int(p.r), int(p.shape.in), int(p.shape.out)]

func _plot(plot_key: String) -> Dictionary:
	for p in _grid.get("plots", []):
		if p.key == plot_key: return p
	return {}

func _pipe_cost(from: String, to: String) -> int:
	if to in _plot(from).get("paid", []): return 0
	var a := GridRules.cell(from)
	var b := GridRules.cell(to)
	return int(GridRules.definition().pipe_per_plot) * (absi(a.x - b.x) + absi(a.y - b.y))

func _row(controls: Array) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", int(8 * _unit))
	row.add_theme_constant_override("v_separation", int(6 * _unit))
	for control in controls: row.add_child(control)
	_sheet.add_child(row)

func _text(value: String, font := 14) -> Label:
	var label := _label(value, font)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 100
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _label_box(value: String) -> Label:
	var label := _label(value, 14)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _label(value: String, font: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", int(font * _unit))
	return label

func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.add_theme_font_size_override("font_size", int(14 * _unit))
	button.custom_minimum_size = Vector2(0, 40 * _unit)
	button.pressed.connect(action)
	return button
