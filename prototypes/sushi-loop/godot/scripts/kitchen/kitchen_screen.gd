class_name KitchenScreen
extends Control
## A kitchen's room (#100, #101, #103), natively from the approved previews
## design/kitchen-100-preview/ (2026-12-19) and design/kitchen-101-preview/ (its
## machines and merged plates; 2026-12-25) and design/kitchen-103-preview/ (the Bin;
## 2026-12-25). Rules are
## scripts/features/kitchen.gd; every change is a session command.
##
## - The room: the 7x7 floor, the tiled back wall under the backdrop roof, stone
##   side and front walls, steel hatches whose top glass shows carets moving the
##   way plates go (out of inlets, into outlets), the boardwalk fading to night.
## - Belt: the #109 kit for straights, turns, starts and ends; junctions are the
##   kitchen kit body with each linked side's moving deck cut to its sector
##   (scripts/belt_junction.gd). A loose end shows a red warning bubble.
## - Build (the HUD's Build/Done): everything but belt and connectors fades. An
##   active head (an inlet or a belt tile) shows tinted ghosts of what it can lay
##   next: cyan builds a tile and moves the selection onto it, amber joins belt
##   already there, a shrinking cyan ring over an outlet runs into it. With
##   nothing active, every unconnected inlet shows its first tile. The sheet's
##   Remove takes up the active tile (the selection steps back to what fed it).
##   Belt is free. No Reverse (user, 2026-12-25).
## - Machines: drag the Join from its card onto the floor, or drag one standing
##   there to move it. The whole Join as it would stand shows cyan, or red over
##   another machine (the only refusal). Tapping one selects it: Turn and Sell
##   float beside it (a Bin only sells: it is the same from every side). Belt stays
##   where it was drawn.
## - A Bin is one can in place of its tile's belt, with a ramp over its rim on every
##   side a belt feeds: no ramp, no connection. A plate slides over the rim and drops
##   in, and the can bumps; the ramps belong to the belts and stay still.
## - A ruined plate is mush with fumes; the first time a mix is ruined a tip names it.
## - Outside Build: tap an inlet to pick what it sends, an outlet to switch
##   serving and clearing.
signal leave_requested
signal tapped

const Kitchen = preload("res://scripts/features/kitchen.gd")
const BeltJunction = preload("res://scripts/belt_junction.gd")
const RoomView = preload("res://scripts/restaurant_view.gd")
const SeatArt = preload("res://scripts/seat_art.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiTip = preload("res://scripts/ui/ui_tip.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const KitchenLayer = preload("res://scripts/kitchen/kitchen_layer.gd")
const TINT = preload("res://scripts/kitchen/tint.gdshader")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")

const N := 7
const WALL := 0.42
const STREET := 2.5
const NIGHT := Color("151b3c")
const DIM := 0.38
const CYAN := Color("6fe0ff")
const AMBER := Color("ffc24a")
## A plate rides this far above the floor (kit px of 128 per cell).
const DECK_PX := 57.3
const FACE := {"N": "S", "S": "N", "W": "E", "E": "W"}
const RUN := {"E": "S", "N": "E", "W": "N", "S": "W"}
const NAME := {"N": "north", "E": "east", "S": "south", "W": "west"}
const CORNER := {
	"south:east": ["belt-corner-n-e", "S"], "east:north": ["belt-corner-n-e", "E"], "north:west": ["belt-corner-n-e", "N"], "west:south": ["belt-corner-n-e", "W"],
	"west:north": ["belt-corner-e-n", "S"], "south:west": ["belt-corner-e-n", "E"], "east:south": ["belt-corner-e-n", "N"], "north:east": ["belt-corner-e-n", "W"]}
const SCREEN := {"N": Vector2(0, -1), "S": Vector2(0, 1), "E": Vector2(1, 0), "W": Vector2(-1, 0)}
const TAP_SLOP := 14.0
const DRAG_SLOP := 10.0
const RED := Color("d81f34")
## The Join's four outer posts: x side, y side, which end of the row they stand at.
const POSTS := {"h": [[-1, -1, -1], [-1, 1, -1], [1, -1, 1], [1, 1, 1]], "v": [[-1, -1, -1], [1, -1, -1], [-1, 1, 1], [1, 1, 1]]}
const RAIL_ORDER := {"N": 0.3, "W": 0.4, "E": 0.4, "S": 2.5}
## Heights on screen: the projection draws a unit of height as 0.7 of a cell.
const HEIGHT := 0.7
## Plate layer heights, the ring's corner and the cover's lift, from the Join's kit.
static var _join_kit: Dictionary = {}
## Seconds a plate takes from a Bin's rim to its bottom.
const DROP := 0.34
const BUMP := 0.26

## Runs a session command and returns its result (the game sets it).
var dispatch: Callable
var art  # the game's ArtBook (shared with the room view)
var key := ""
var kitchen: Dictionary = {}
var coins := 0
var building := false
## The active head while building: a tile key (String), an inlet id (int) or null.
var active: Variant = null
var picker_for := -1
var reduced_motion := false
var top_inset := 0.0
## The guest room's night-sky band over the safe area (same height, user 2026-12-19).
var sky_height := 0.0
var area := Rect2()
var unit := 1.0
var cell := 48.0
var origin := Vector2.ZERO
var _per_tick := 9
var _dim := 1.0
var _dimmer := 1.0
var _time := 0.0
var _departing: Array = []
var _dropping: Array = []         # plates going into a Bin: {on, tile, from, tick: when they set off}
var _event_tick := 0
var _rises: Array = []
var _glass: Dictionary = {}
var _press := Vector2.INF
var _finger := -1
## The machine under the finger, and from the finger to its middle.
var _grab := ""
var _grab_offset := Vector2.ZERO
## A machine being dragged: {"id", "from": its middle or "" for a new one, "axis",
## "at": the middle it would land on or "" off the floor, "ok"}. Empty when none is.
var drag: Dictionary = {}
var _drag_after: Dictionary = {}  # the kitchen as the drop would leave it
var _beat := 0.0                  # how far through this tick, 0..1
var _told: Dictionary = {}        # mixes a tip has already called ruined
## Where the drawing helpers paint: this screen, or a KitchenLayer.
var _canvas: CanvasItem
var ghost_layer: KitchenLayer
## Bins the active belt can run into, tinted amber over the scene: tile -> the sides
## its ramps would be on.
var joint_layer: KitchenLayer
var _joint_bins := {}
var lift_layer: KitchenLayer
var _tip_seconds := 0.0
var pier: UiHud
var cash: UiHud
var build_pill: UiHud
var tip: UiTip
var picker: UiBox
var picker_title: Label
var picker_buttons: Array = []
## What each picker button sends (an ingredient id, or null for nothing).
var picker_items: Array = []
var sheet: UiBox
var well: UiBox
var remove_button: GameButton
## The machines to buy: {id: {"card", "thumb", "name", "chip"}}.
var cards: Dictionary = {}
var turn_button: GameButton
var sell_button: GameButton

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_canvas = self
	joint_layer = KitchenLayer.new(); joint_layer.paint = _paint_joint_bins; add_child(joint_layer); joint_layer.hide()
	joint_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	joint_layer.material = ShaderMaterial.new(); joint_layer.material.shader = TINT
	joint_layer.material.set_shader_parameter("tint", AMBER)
	ghost_layer = KitchenLayer.new(); ghost_layer.paint = _paint_drop; add_child(ghost_layer); ghost_layer.hide()
	ghost_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ghost_layer.material = ShaderMaterial.new(); ghost_layer.material.shader = TINT
	pier = UiHud.new(); pier.accessibility_name = "Back to the pier"; add_child(pier)
	pier.pressed.connect(func(): tapped.emit(); leave_requested.emit())
	cash = UiHud.new(); cash.accessibility_name = "Cash"; add_child(cash)
	build_pill = UiHud.new(); build_pill.accessibility_name = "Build"; add_child(build_pill)
	build_pill.pressed.connect(func(): tapped.emit(); set_building(not building))
	sheet = UiBox.new(UiKit.sheet()); sheet.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(sheet)
	well = UiBox.new(UiKit.catalog()); well.mouse_filter = Control.MOUSE_FILTER_IGNORE; sheet.add_child(well)
	remove_button = _button("Remove", GameButton.Tone.SECONDARY, "trash")
	remove_button.accessibility_name = "Remove the selected belt tile"
	remove_button.pressed.connect(remove_active)
	sheet.add_child(remove_button)
	for id in Kitchen.balance().machines: _add_card(id)
	turn_button = _button("Turn", GameButton.Tone.SECONDARY)
	turn_button.accessibility_name = "Turn the selected machine"
	turn_button.pressed.connect(turn_active)
	sell_button = _button("Sell", GameButton.Tone.MAPLE)
	sell_button.cost_icon = UiKit.art("currency/cash")
	sell_button.pressed.connect(sell_active)
	for b in [turn_button, sell_button]: b.caption_px = 16.0; add_child(b); b.hide()
	picker = UiBox.new(UiKit.panel()); picker.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(picker)
	picker_title = Label.new(); picker_title.text = "This inlet sends"; picker_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; picker_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	picker_title.add_theme_font_override("font", UiKit.font(900)); picker_title.add_theme_color_override("font_color", UiKit.INK)
	picker.add_child(picker_title)
	for item in Kitchen.balance().ingredients.keys() + [null]:
		var b := _button(str(Kitchen.balance().ingredients[item].name) if item != null else "Nothing", GameButton.Tone.SECONDARY)
		b.pressed.connect(func(): _pick(item))
		picker.add_child(b)
		picker_buttons.append(b)
		picker_items.append(item)
	lift_layer = KitchenLayer.new(); lift_layer.paint = _paint_lift; add_child(lift_layer); lift_layer.hide()
	tip = UiTip.new(); tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(tip); tip.hide()
	hide()

func _button(text_value: String, tone: int, glyph_name := "") -> GameButton:
	var button := GameButton.new()
	button.text = text_value
	button.tone = tone
	button.caption_px = 17.0
	button.radius = 999.0
	button.grain_width = 390.0
	if glyph_name != "": button.glyph = UiKit.glyph(glyph_name)
	return button

## A machine's card: its picture, name and price. Dragged onto the floor to buy
## and place it; a tap only says so, and Enter places it at the first clear spot.
func _add_card(id: String) -> void:
	var spec: Dictionary = Kitchen.balance().machines[id]
	var card := Button.new()
	for treatment in ["normal", "hover", "pressed", "disabled", "hover_pressed"]: card.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	card.accessibility_name = "%s, %d" % [spec.name, int(spec.price)]
	card.accessibility_description = "Drag onto the floor to buy and place it."
	var thumb := KitchenLayer.new(); thumb.paint = _paint_machine.bind(id); card.add_child(thumb)
	var caption := Label.new(); caption.text = spec.name; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font", UiKit.font(850)); caption.add_theme_color_override("font_color", UiKit.INK)
	card.add_child(caption)
	var chip := UiChip.new(); card.add_child(chip)
	card.gui_input.connect(func(event: InputEvent): _card_input(id, event))
	sheet.add_child(card)
	cards[id] = {"card": card, "thumb": thumb, "name": caption, "chip": chip}

func _setup_chip(id: String) -> void:
	var price := Kitchen.machine_price(id)
	cards[id].chip.setup({"icon": "currency/cash", "text": UiMotion.grouped(price), "tone": "short" if coins < price else ""}, unit)

# ---------------------------------------------------------------- lifecycle

func open(plot: String, snapshot: Dictionary) -> void:
	key = plot
	building = false
	active = null
	picker_for = -1
	_end_drag()
	_departing.clear()
	_dropping.clear()
	_rises.clear()
	_dim = 1.0
	refresh(snapshot, [])
	show()
	grab_focus()

## The kitchen and cash as they are; `events` are the kitchen's events since the last call.
func refresh(snapshot: Dictionary, events: Array) -> void:
	kitchen = snapshot.get("kitchens", {}).get(key, {})
	coins = int(snapshot.get("coins", 0))
	_per_tick = maxi(1, roundi(float(Kitchen.balance().tick_seconds) / 0.05))
	if active is String and Kitchen.belt(kitchen, active) == null: active = null
	_beat = clampf(float(kitchen.get("steps", 0)) / float(_per_tick), 0.0, 1.0)
	for event in events:
		match str(event.get("kind", "")):
			"tick":
				_departing.clear()
				_event_tick = int(event.tick)
			"binned": _dropping.append({"on": event.on, "tile": event.tile, "from": event.from, "tick": _event_tick})
			"merged": if event.ruined: _tell_ruined(event)
			"served", "cleared":
				var c := Kitchen.connector(kitchen, int(event.connector))
				_departing.append({"tile": event.tile, "on": event.on, "side": str(c.get("wall", "S"))})
				if int(event.value) > 0: _rises.append({"at": _hatch_at(c), "amount": int(event.value), "t": _time})
	if cash.amount != coins: cash.set_amount(coins)
	_refresh_controls()
	queue_redraw()

## The first time a mix comes out ruined, say which.
func _tell_ruined(event: Dictionary) -> void:
	if not visible or not drag.is_empty(): return
	var mix := " + ".join(event.on.map(func(i): return str(Kitchen.balance().ingredients[i].name)))
	if _told.has(mix): return
	_told[mix] = true
	say("Ruined: no dish has " + mix, true, tile_base(event.tile) - Vector2(0, 0.9 * cell))

## Android Back: drop what is dragged where it was, close the picker, then the selection, then Build; false when there is nothing left to close.
func back() -> bool:
	if not drag.is_empty(): _end_drag(); return true
	if picker_for >= 0: _close_picker(); return true
	if building and active != null: select(null); return true
	if building: set_building(false); return true
	return false

func layout(scene: Rect2, inset: float, sky := 0.0) -> void:
	position = Vector2.ZERO
	size = get_parent().size if get_parent() is Control else scene.size
	area = scene
	top_inset = inset
	sky_height = sky
	unit = scene.size.x / 390.0
	cell = scene.size.x / (N + 2.0 * WALL)
	origin = scene.position + Vector2(WALL * cell, sky + 3.1 * cell)
	_glass.clear()
	var k := unit
	var hud_k := unit
	# The HUD row sits where the guest room's does: just under the sky.
	var centre_y := scene.position.y + maxf(sky, inset) + 60.0 * scene.size.x / 720.0
	pier.setup({"glyph": "back", "text": "Pier"}, hud_k)
	cash.setup({"icon": "currency/cash", "text": UiMotion.grouped(coins), "status": true}, hud_k)
	build_pill.setup({"glyph": "edit", "text": "Done" if building else "Build"}, hud_k)
	pier.position = Vector2(scene.position.x + 10.0 * hud_k, centre_y - pier.size.y * 0.5)
	cash.position = Vector2(pier.position.x + pier.size.x + 6.0 * hud_k, centre_y - cash.size.y * 0.5)
	build_pill.position = Vector2(scene.end.x - 10.0 * hud_k - build_pill.size.x, centre_y - build_pill.size.y * 0.5)
	# The build sheet: Remove and the machines to buy in the cream well, at the bottom.
	var sheet_h := 156.0 * k
	sheet.configure(UiKit.sheet(), k)
	sheet.size = Vector2(scene.size.x, sheet_h)
	sheet.position = Vector2(scene.position.x, scene.end.y - sheet_h)
	well.configure(UiKit.catalog(), k)
	well.position = Vector2(14.0, 14.0) * k
	well.size = Vector2(scene.size.x - 28.0 * k, sheet_h - 28.0 * k)
	remove_button.size = Vector2(124.0, 56.0) * k
	remove_button.position = well.position + Vector2(10.0 * k, (well.size.y - remove_button.size.y) * 0.5)
	remove_button.fit(k)
	var card_x := remove_button.position.x + remove_button.size.x + 8.0 * k
	for id in cards:
		var parts: Dictionary = cards[id]
		var card_w := (118.0 if int(Kitchen.balance().machines[id].size) > 1 else 84.0) * k
		parts.card.size = Vector2(card_w, well.size.y - 8.0 * k)
		parts.card.position = Vector2(card_x, well.position.y + 4.0 * k)
		parts.card.add_theme_stylebox_override("focus", PopupSkin.focus_ring(14.0 * k, k))
		parts.thumb.size = Vector2(card_w - 10.0 * k, 66.0 * k)
		parts.thumb.position = Vector2(5.0, 2.0) * k
		parts.thumb.queue_redraw()
		parts.name.add_theme_font_size_override("font_size", maxi(8, roundi(13.0 * k)))
		parts.name.size = Vector2(card_w, 18.0 * k)
		parts.name.position = Vector2(0, 69.0 * k)
		_setup_chip(id)
		parts.chip.position = Vector2((parts.card.size.x - parts.chip.size.x) * 0.5, 88.0 * k)
		card_x += card_w + 4.0 * k
	joint_layer.queue_redraw()
	lift_layer.size = Vector2(150.0, 91.0) * k
	lift_layer.queue_redraw()
	turn_button.size = Vector2(76.0, 46.0) * k
	sell_button.size = Vector2(128.0, 46.0) * k
	for b in [turn_button, sell_button]: b.fit(k)
	_layout_picker()
	_refresh_controls()

func _layout_picker() -> void:
	var k := unit
	picker.configure(UiKit.panel(), k)
	var cols := 3
	var bw := 104.0 * k
	var bh := 48.0 * k
	var rows := ceili(float(picker_buttons.size()) / cols)
	picker.size = Vector2(cols * bw + (cols + 1) * 8.0 * k, 40.0 * k + rows * (bh + 8.0 * k) + 8.0 * k)
	picker_title.position = Vector2.ZERO
	picker_title.size = Vector2(picker.size.x, 40.0 * k)
	picker_title.add_theme_font_size_override("font_size", maxi(8, roundi(15.0 * k)))
	for i in picker_buttons.size():
		var b: GameButton = picker_buttons[i]
		b.size = Vector2(bw, bh)
		b.position = Vector2(8.0 * k + (i % cols) * (bw + 8.0 * k), 40.0 * k + floori(i / float(cols)) * (bh + 8.0 * k))
		b.fit(k)

func set_building(on: bool) -> void:
	building = on
	active = null
	_end_drag()
	_close_picker()
	_refresh_controls()

func select(head: Variant) -> void:
	active = head
	_refresh_controls()

func _refresh_controls() -> void:
	sheet.visible = building
	var label := "Done" if building else "Build"
	if build_pill.label != label:
		build_pill.accessibility_name = label
		build_pill.setup({"glyph": "edit", "text": label}, area.size.x / 390.0 if area.size.x > 0.0 else 1.0)
		build_pill.position.x = area.end.x - 10.0 * area.size.x / 390.0 - build_pill.size.x
	var machine := _active_machine()
	remove_button.disabled = not active is String or not machine.is_empty()
	for id in cards:
		if (cards[id].chip.props.get("tone", "") == "short") != (coins < Kitchen.machine_price(id)): _setup_chip(id)
	_place_actions(machine)
	picker.visible = picker_for >= 0
	if picker_for >= 0:
		var c := Kitchen.connector(kitchen, picker_for)
		for i in picker_buttons.size(): picker_buttons[i].selected = c.get("item") == picker_items[i]

## The selected machine, or {}.
func _active_machine() -> Dictionary:
	return kitchen.get("machines", {}).get(active, {}) if active is String else {}

## Turn and Sell float above the selected machine, clear of the lit tiles beside
## its middle, or below it when that would reach the HUD.
func _place_actions(machine: Dictionary) -> void:
	var shown := building and drag.is_empty() and not machine.is_empty()
	turn_button.visible = shown and machine.axis != "o"
	sell_button.visible = shown
	if not shown: return
	var price := UiMotion.grouped(Kitchen.machine_price(machine.id))
	if sell_button.cost != price:
		sell_button.cost = price
		sell_button.accessibility_name = "Sell the selected machine for %s" % price
	var gap := 8.0 * unit
	var beside := turn_button.size.x + gap if turn_button.visible else 0.0
	var width := beside + sell_button.size.x
	var at := tile_base(active)
	var top := at.y - 2.05 * cell - 50.0 * unit
	if top < pier.position.y + pier.size.y + gap: top = at.y + 1.7 * cell
	turn_button.position = Vector2(clampf(at.x - width * 0.5, area.position.x + gap, area.end.x - gap - width), top)
	sell_button.position = Vector2(turn_button.position.x + beside, top)

# ---------------------------------------------------------------- geometry

func base(x: float, y: float) -> Vector2:
	return origin + Vector2((x + 0.5) * cell, (y + 0.5) * cell)

func tile_base(k: String) -> Vector2:
	var p := Kitchen.xy(k)
	return base(p.x, p.y)

func deck() -> float: return DECK_PX * cell / 128.0

func _south() -> float: return N - 0.5 + 0.13

func _hatch_at(c: Dictionary) -> Vector2:
	if c.is_empty(): return base(3, 3)
	var at := int(c.at)
	match str(c.wall):
		"N": return base(at, -0.5 - 0.36)
		"S": return base(at, _south())
		"W": return Vector2(origin.x - 0.2 * cell, base(0, at).y)
	return Vector2(origin.x + N * cell + 0.2 * cell, base(0, at).y)

## The screen point a head or target names.
func point_for(head: Variant) -> Vector2:
	if head is String: return tile_base(head)
	return _hatch_at(Kitchen.connector(kitchen, int(head)))

func _tile_at(p: Vector2) -> String:
	var x := floori((p.x - origin.x) / cell)
	var y := floori((p.y - origin.y) / cell)
	return Kitchen.key(x, y) if x >= 0 and y >= 0 and x < N and y < N else ""

## A tile's raised piece reaches DECK above its floor tile: a point names the raised tile first.
func _piece_tiles(p: Vector2) -> Array:
	var out: Array = []
	for k in [_tile_at(p + Vector2(0, deck())), _tile_at(p)]:
		if k != "" and not out.has(k): out.append(k)
	return out

func connector_at_point(p: Vector2) -> int:
	var best := -1
	var distance := INF
	for c in kitchen.get("connectors", []):
		var at := _hatch_at(c)
		var d := p - (at - Vector2(0, 0.3 * cell))
		if absf(d.x) < 0.5 * cell and absf(d.y) < 0.62 * cell and d.length_squared() < distance:
			distance = d.length_squared(); best = int(c.id)
	return best

# ---------------------------------------------------------------- ghosts

## What Build shows: the active head's ghosts, or every unconnected inlet's first tile.
func current_ghosts() -> Array:
	if not building or kitchen.is_empty() or not drag.is_empty(): return []
	var out: Array = []
	if active != null:
		for g in Kitchen.ghosts_of(kitchen, active): out.append(g.merged({"head": active}))
		return out
	for c in kitchen.connectors:
		if c.kind != "in": continue
		for g in Kitchen.ghosts_of(kitchen, int(c.id)):
			if g.kind == "build": out.append(g.merged({"head": int(c.id)}))
	return out

func _ghost_at(p: Vector2, hatch: int) -> Dictionary:
	var gs := current_ghosts()
	for k in _piece_tiles(p):
		for g in gs:
			if g.kind != "outlet" and g.to == k: return g
		if Kitchen.machine_at(kitchen, k) != "": break  # its raised body hides the tile behind
	for g in gs:
		if g.kind == "outlet" and hatch >= 0 and int(g.to) == hatch: return g
	return {}

func _belt_at(p: Vector2) -> String:
	for k in _piece_tiles(p):
		if kitchen.get("belts", {}).has(k): return k
	return ""

# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	# The project makes touches from the mouse, so touches are all there is.
	if event is InputEventScreenTouch:
		accept_event()
		if event.pressed:
			if _finger != -1: return
			_finger = event.index
			_press = event.position
			_grab = _machine_under(event.position)
			if _grab != "": _grab_offset = tile_base(_grab) - event.position
		elif event.index == _finger:
			_finger = -1
			if not drag.is_empty():
				if event.canceled: _end_drag()
				else: _drop()
			elif not event.canceled and event.position.distance_to(_press) < TAP_SLOP * unit: tap(event.position)
	elif event is InputEventScreenDrag and event.index == _finger:
		accept_event()
		if drag.is_empty() and _grab != "" and kitchen.machines.has(_grab) and event.position.distance_to(_press) > DRAG_SLOP * unit:
			var machine: Dictionary = kitchen.machines[_grab]
			_begin_drag(machine.id, _grab, machine.axis)
		if not drag.is_empty(): _aim(event.position + _grab_offset)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and tip != null:
		_finger = -1
		_end_drag()

# ---------------------------------------------------------------- dragging machines

## The machine a finger in Build picks up: whatever raised piece it is on.
func _machine_under(p: Vector2) -> String:
	if not building: return ""
	var tiles := _piece_tiles(p)
	return Kitchen.machine_at(kitchen, tiles[0]) if not tiles.is_empty() else ""

func _card_input(id: String, event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		cards[id].card.accept_event()
		_place_at_first_clear(id)
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	var at: Vector2 = get_global_transform().affine_inverse() * cards[id].card.get_global_transform() * event.position
	if event is InputEventScreenTouch and event.pressed:
		if _finger != -1: return
		_finger = event.index
		_press = at
		_grab = ""
		_close_picker()
	elif event.index != _finger: return
	elif event is InputEventScreenDrag:
		if drag.is_empty():
			if at.distance_to(_press) <= DRAG_SLOP * unit: return
			if coins < Kitchen.machine_price(id):
				_finger = -1
				say("Not enough cash", true, _above_sheet(at))
				return
			_begin_drag(id, "", Kitchen.axes_of(id)[0])
		_aim(at)
		lift_layer.visible = drag.at == ""
		lift_layer.position = at - lift_layer.size * Vector2(0.5, 0.7)
	else:
		_finger = -1
		if event.canceled: _end_drag()
		elif not drag.is_empty(): _drop()
		elif at.distance_to(_press) < TAP_SLOP * unit: say("Drag the %s onto the floor" % Kitchen.balance().machines[id].name, false, _above_sheet(at))

## Where a tip about the sheet points: just over the instruction above it.
func _above_sheet(at: Vector2) -> Vector2: return Vector2(at.x, sheet.position.y - 14.0 * unit)

func _begin_drag(id: String, from: String, axis: String) -> void:
	active = null
	_close_picker()
	drag = {"id": id, "from": from, "axis": axis, "at": "", "ok": false}
	_drag_after = {}
	lift_layer.queue_redraw()
	if tip.visible: _tip_seconds = 0.0; tip.dismiss()
	_refresh_controls()

func _end_drag() -> void:
	if drag.is_empty() and _drag_after.is_empty(): return
	drag = {}
	_drag_after = {}
	ghost_layer.hide()
	lift_layer.hide()
	_refresh_controls()

## Points the dragged machine at the floor: its middle snaps to the nearest tile
## that keeps it inside the walls. Off the floor it lets go of the room.
func _aim(p: Vector2) -> void:
	var f := (p - origin) / cell - Vector2(0.5, 0.5)
	var at := ""
	if f.x >= -1.2 and f.y >= -1.2 and f.x <= N + 0.2 and f.y <= N + 0.2:
		if drag.from == "" and drag.axis != "o":
			# A new one turns to suit the belt under it.
			drag.axis = Kitchen.best_axis(kitchen, _snapped(f, "h"))
			if drag.axis == "": drag.axis = "h"
		at = _snapped(f, drag.axis)
	if at == drag.at and drag.get("shown", "") == drag.axis: return
	drag.at = at
	drag.shown = drag.axis
	drag.ok = at != "" and Kitchen.fits(kitchen, at, drag.axis, drag.from)
	ghost_layer.visible = at != ""
	if at == "": return
	_drag_after = _after_drop()
	ghost_layer.queue_redraw()

static func _snapped(f: Vector2, axis: String) -> String:
	var margin := Vector2i(1 if axis == "h" else 0, 1 if axis == "v" else 0)
	return Kitchen.key(clampi(roundi(f.x), margin.x, N - 1 - margin.x), clampi(roundi(f.y), margin.y, N - 1 - margin.y))

## The kitchen as the drop would leave it, with no plates; where it does not
## fit, only the machine on bare belt.
func _after_drop() -> Dictionary:
	var after := {"tick": 0, "connectors": kitchen.connectors, "belts": {}, "plates": {}, "machines": {}}
	if drag.ok:
		after.belts = kitchen.belts.duplicate(true)
		after.machines = kitchen.machines.duplicate(true)
		if drag.from != "": Kitchen.move_machine(after, drag.from, drag.at, drag.axis)
		else: Kitchen.place_machine(after, drag.id, drag.at, drag.axis)
		after.machines[drag.at].work = null
	else:
		Kitchen.place_machine(after, drag.id, drag.at, drag.axis)
	return after

func _drop() -> void:
	var d := drag
	_end_drag()
	if d.at == "": return
	tapped.emit()
	if not d.ok:
		say("Another machine is in the way", true, tile_base(d.at))
		if d.from != "": select(d.from)
		return
	var result: Dictionary
	if d.from != "": result = _send({"type": "kitchen_machine_move", "kitchen": key, "tile": d.from, "to": d.at, "axis": d.axis})
	else: result = _send({"type": "kitchen_machine_place", "kitchen": key, "machine": d.id, "tile": d.at, "axis": d.axis})
	if not result.get("ok", false):
		say(str(result.get("why", "It can't go there")), true, tile_base(d.at))
		return
	if d.from == "": _rises.append({"at": tile_base(d.at), "amount": -Kitchen.machine_price(d.id), "t": _time})
	select(result.mid)

## From the keyboard: the first clear spot from the middle of the floor out.
func _place_at_first_clear(id: String) -> void:
	var spots: Array = []
	for y in N:
		for x in N: spots.append(Vector2i(x, y))
	spots.sort_custom(func(a, b): return (a - Vector2i(3, 3)).length_squared() < (b - Vector2i(3, 3)).length_squared())
	var axis: String = Kitchen.axes_of(id)[0]
	for p in spots:
		if not Kitchen.fits(kitchen, Kitchen.key(p.x, p.y), axis): continue
		_begin_drag(id, "", axis)
		drag.at = Kitchen.key(p.x, p.y)
		drag.ok = true
		_drop()
		return
	say("No room for another machine", true, _above_sheet(area.get_center()))

func turn_active() -> void:
	if _active_machine().is_empty(): return
	tapped.emit()
	var at := tile_base(active)
	var result := _send({"type": "kitchen_machine_turn", "kitchen": key, "tile": active})
	if result.get("ok", false): select(result.mid)
	else: say(str(result.get("why", "It can't turn here")), true, at)

func sell_active() -> void:
	if _active_machine().is_empty(): return
	tapped.emit()
	var at := tile_base(active)
	var result := _send({"type": "kitchen_machine_sell", "kitchen": key, "tile": active})
	if not result.get("ok", false): return
	_rises.append({"at": at, "amount": int(result.refund), "t": _time})
	select(null)

# ---------------------------------------------------------------- tapping

## One tap on the room, in this control's coordinates.
func tap(p: Vector2) -> void:
	_close_picker()
	var hatch := connector_at_point(p)
	if building:
		# A ghost first: it covers whatever is under it.
		var g := _ghost_at(p, hatch)
		if not g.is_empty(): _lay(g); return
		if hatch >= 0:
			var c := Kitchen.connector(kitchen, hatch)
			if c.kind != "in": _toggle(hatch)
			elif active is int and int(active) == hatch: select(null)
			else: select(hatch)
			return
		var piece := _belt_at(p)
		if piece != "" and Kitchen.machine_at(kitchen, piece) != "": piece = Kitchen.machine_at(kitchen, piece)
		if piece == "" or (active is String and active == piece): select(null)
		else: select(piece)
		return
	if hatch >= 0:
		tapped.emit()
		if Kitchen.connector(kitchen, hatch).kind == "in": _open_picker(hatch)
		else: _toggle(hatch)
		return

func _lay(g: Dictionary) -> void:
	tapped.emit()
	var result := _send({"type": "kitchen_draw", "kitchen": key, "from": g.head, "to": g.to})
	if not result.get("ok", false):
		say(str(result.get("why", "Can't lay belt there")), true, point_for(g.to))
		return
	if g.kind == "build": select(g.to)
	else:
		select(null)
		var told := "Runs into the outlet"
		if g.kind == "joint":
			var mid := Kitchen.machine_at(kitchen, g.to)
			told = "Joined" if mid == "" else "Runs into the %s" % Kitchen.balance().machines[kitchen.machines[mid].id].name
		say(told, false, point_for(g.to))

func _toggle(id: int) -> void:
	var result := _send({"type": "kitchen_toggle_outlet", "kitchen": key, "id": id})
	if result.get("ok", false):
		var h := _hatch_at(Kitchen.connector(kitchen, id))
		say("Serving" if result.mode == "serve" else "Clearing the line", result.mode != "serve", h - Vector2(0, 0.8 * cell))

func remove_active() -> void:
	if not active is String or not _active_machine().is_empty(): return
	tapped.emit()
	var back: Variant = Kitchen.feeder_of(kitchen, active)
	if _send({"type": "kitchen_erase", "kitchen": key, "tile": active}).get("ok", false): select(back)

func _open_picker(id: int) -> void:
	picker_for = id
	var c := Kitchen.connector(kitchen, id)
	var h := _hatch_at(c)
	# Beside the inlet, never over it: below a hatch in the top half, above one lower down.
	var below: bool = c.wall == "N" or (c.wall != "S" and int(c.at) <= 3)
	picker.position = Vector2(clampf(h.x - picker.size.x * 0.5, area.position.x + 8.0 * unit, area.end.x - 8.0 * unit - picker.size.x),
		h.y + 0.5 * cell if below else h.y - 1.2 * cell - picker.size.y)
	_refresh_controls()
	queue_redraw()

func _close_picker() -> void:
	if picker_for < 0: return
	picker_for = -1
	_refresh_controls()

func _pick(item: Variant) -> void:
	if picker_for < 0: return
	tapped.emit()
	_send({"type": "kitchen_set_inlet", "kitchen": key, "id": picker_for, "item": item})
	_close_picker()

## Sends a command; the game refreshes this screen with the kitchen it leaves.
func _send(request: Dictionary) -> Dictionary:
	if not dispatch.is_valid(): return {"ok": false, "reason": "no_session"}
	return dispatch.call(request)

func say(text_value: String, warn := false, at := Vector2.INF) -> void:
	if at == Vector2.INF: at = area.get_center()
	tip.setup({"text": text_value, "warn": warn, "below": false}, unit)
	tip.position = Vector2(clampf(at.x - tip.size.x * 0.5, area.position.x + 8.0 * unit, area.end.x - 8.0 * unit - tip.size.x), at.y - tip.size.y - 26.0 * unit)
	tip.accessibility_name = text_value
	_tip_seconds = 2.0
	tip.show(); tip.appear()

## The callout on screen ("" when none), for tests.
func tip_text() -> String:
	return tip._text if tip.visible and _tip_seconds > 0.0 else ""

func _process(delta: float) -> void:
	if not visible: return
	_time += delta
	_dim = move_toward(_dim, DIM if building else 1.0, delta * 4.0) if not reduced_motion else (DIM if building else 1.0)
	if _tip_seconds > 0.0:
		_tip_seconds -= delta
		if _tip_seconds <= 0.0: tip.dismiss()
	if ghost_layer.visible:
		ghost_layer.material.set_shader_parameter("tint", CYAN if drag.ok else RED)
		ghost_layer.material.set_shader_parameter("amount", (0.36 if drag.ok else 0.7) + 0.06 * sin(_time * 4.0))
	var bins := {}
	for g in current_ghosts():
		if g.kind != "joint" or not Kitchen.is_bin(kitchen, g.to): continue
		var from: String = Kitchen.connector(kitchen, int(g.head)).wall if not g.head is String else ""
		for s in Kitchen.SIDES:
			if g.head is String and Kitchen.step(g.to, s) == g.head: from = s
		bins[g.to] = kitchen.belts[g.to].ins + [from]
	if bins != _joint_bins:
		_joint_bins = bins
		joint_layer.visible = not bins.is_empty()
		joint_layer.queue_redraw()
	if joint_layer.visible: joint_layer.material.set_shader_parameter("amount", 0.42 + 0.1 * sin(_time * 4.0))
	queue_redraw()

# ---------------------------------------------------------------- drawing

func _seconds() -> float: return 0.0 if reduced_motion else _time

func _sprite(identity: String, at: Vector2, direction := "S", seconds := 0.0, tint := Color.WHITE) -> void:
	var drawn: Array = art.frame_draw(identity, "static", direction, seconds)
	if drawn.is_empty(): return
	var registered: Rect2 = art.registered_rect(identity, at, cell, "static", direction)
	var trim: Rect2 = drawn[2]
	var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
	_canvas.draw_texture_rect_region(drawn[0], target, drawn[1], Color(tint, tint.a * _dimmer), false)
	if _canvas != self: _canvas.held.append(drawn[0])

## A kit piece: "floor-S" is kitchen-floor facing S.
func _kit(id: String, at: Vector2, tint := Color.WHITE) -> void:
	_sprite("kitchen-" + id.left(id.length() - 2), at, id.right(1), 0.0, tint)

func _faded(fn: Callable) -> void:
	var keep := _dimmer
	_dimmer = _dim
	fn.call()
	_dimmer = keep

## A tile's drawing: [kit shape, direction, still] or ["junction"].
func shape_of(k: String, st: Dictionary) -> Array:
	var b := Kitchen.belt_view(st, k)
	var links := Kitchen.links_of(b)
	if links.size() >= 3: return ["junction"]
	var travel_in := ""
	var travel_out := ""
	var still := false
	if b.ins.size() == 1 and b.outs.size() == 1:
		travel_in = Kitchen.OPP[b.ins[0]]; travel_out = b.outs[0]
	elif links.size() == 2:
		travel_in = Kitchen.OPP[links[0]]; travel_out = links[1]; still = true
	elif b.ins.size() == 1: return ["belt-end-e", RUN[Kitchen.OPP[b.ins[0]]], false]
	elif b.outs.size() == 1: return ["belt-start-e", RUN[b.outs[0]], false]
	else: return ["belt-straight-e", "S", true]
	if travel_in == travel_out: return ["belt-straight-e", RUN[travel_out], still]
	if travel_in == Kitchen.OPP[travel_out]: return ["belt-straight-e", RUN[travel_out], true]
	var corner: Array = CORNER["%s:%s" % [NAME[travel_in], NAME[travel_out]]]
	return [corner[0], corner[1], still]

func _belt_tile(k: String, at: Vector2, seconds: float, st: Dictionary, tint := Color.WHITE) -> void:
	var shape := shape_of(k, st)
	if shape[0] == "junction":
		var b := Kitchen.belt_view(st, k)
		_sprite(BeltJunction.body_id(b.ins, b.outs), at, "S", 0.0, tint)
		BeltJunction.draw_decks(_canvas, art, at, cell, b.ins, b.outs, seconds, tint)
		BeltJunction.draw_corners(_canvas, art, at, cell, b.ins, b.outs, false, seconds, tint)
		BeltJunction.draw_seams(_canvas, at, cell, b.ins, b.outs, tint)
		for lip in BeltJunction.closed_lips(b.ins, b.outs): _sprite(str(lip[0]), at, str(lip[1]), 0.0, tint)
		BeltJunction.draw_corners(_canvas, art, at, cell, b.ins, b.outs, true, seconds, tint)
		return
	var parts := SeatArt.belt_parts(str(shape[0]), str(shape[1]))
	if parts.is_empty(): return
	var direction := str(shape[1])
	_sprite(str(parts.body), at, direction, 0.0, tint)
	_sprite(str(parts.deck), at, direction, 0.0 if shape[2] else seconds, tint)
	for part in parts.lips: _sprite(str(parts.lips[part]), at, direction, 0.0, tint)

## A plate and what is on it. One ingredient is its own plate sprite; more stack in
## draw order, each lifted by what is under it; a set no recipe allows is mush.
func _plate(on: Array, at: Vector2, alpha := 1.0) -> void:
	var p := at - Vector2(0, deck())
	var tint := Color(1, 1, 1, alpha)
	if on.size() == 1:
		_kit("plate-%s-S" % on[0], p, tint)
	elif Kitchen.ruined(on):
		_kit("plate-ruined-S", p, tint)
		_fumes(p, alpha)
	else:
		_kit("stack-plate-S", p, tint)
		var up := 0.0
		for item in on:
			_kit("stack-%s-S" % item, p - Vector2(0, up * HEIGHT * cell), tint)
			up += float(join_kit().heights[item])

## Three wavy wisps rising off a ruined plate.
func _fumes(p: Vector2, alpha: float) -> void:
	var t := _seconds()
	for i in 3:
		var f := fmod(t * 0.55 + i / 3.0, 1.0)
		var a := alpha * _dimmer * sin(f * PI)
		var line := PackedVector2Array()
		for j in 9: line.append(p + Vector2((i - 1) * 0.12 + sin(j * 0.9 + t * 3.0 + i * 2.0) * 0.03, -0.12 - f * 0.34 - j * 0.022) * cell)
		_canvas.draw_polyline(line, Color(Color("3b2a45"), a), 4.4 * unit, true)
		_canvas.draw_polyline(line, Color(Color("d3e05c"), a), 2.4 * unit, true)

static func join_kit() -> Dictionary:
	if _join_kit.is_empty(): _join_kit = JSON.parse_string(FileAccess.get_file_as_string("res://assets/kitchen/join.json"))
	return _join_kit

# ---------------------------------------------------------------- machines

func _machine_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	return _bin_items(st, mid, alpha) if Kitchen.is_bin(st, mid) else _join_items(st, mid, alpha)

## Runs `fn` with the canvas turned and scaled about a point.
func _about(pivot: Vector2, angle: float, grow: Vector2, fn: Callable) -> void:
	_canvas.draw_set_transform_matrix(Transform2D(angle, grow, 0.0, pivot) * Transform2D(0.0, -pivot))
	fn.call()
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Seconds since a plate set off for its Bin.
func _dropping_for(d: Dictionary) -> float:
	return (int(kitchen.tick) - int(d.tick) + _beat) * float(Kitchen.balance().tick_seconds)

## The ramps over a Bin's rim, back to front.
func _chutes(sides: Array, at: Vector2, tint := Color.WHITE) -> void:
	for s in ["N", "W", "E", "S"]:
		if sides.has(s): _kit("bin-chute-" + s, at, tint)

## A Bin: one can, which bumps as a plate lands in it, and its still ramps.
func _bin_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	var at := tile_base(mid)
	var bump := 0.0
	if not reduced_motion:
		for d in _dropping:
			if d.tile != mid: continue
			var e := (_dropping_for(d) - float(Kitchen.balance().tick_seconds) - DROP * 0.6) / BUMP
			if e > 0.0 and e < 1.0: bump = maxf(bump, sin(e * PI))
	return [[Kitchen.xy(mid).y, 1.0, func():
		_about(at + Vector2(0, 0.36 * cell), 0.0, Vector2(1.0 + 0.05 * bump, 1.0 - 0.06 * bump), func(): _kit("bin-S", at, Color(1, 1, 1, alpha)))
		_chutes(st.belts[mid].ins, at, Color(1, 1, 1, alpha))]]

## Plates on their way into a Bin: off the belt over the rim, then down, shrinking
## and fading as they sink (only fading under reduced motion).
func _dropping_items() -> Array:
	var slide := float(Kitchen.balance().tick_seconds)
	_dropping = _dropping.filter(func(d): return Kitchen.is_bin(kitchen, d.tile) and _dropping_for(d) < slide + DROP + BUMP)
	var out: Array = []
	for d in _dropping:
		var e := _dropping_for(d)
		var sunk := clampf((e - slide) / DROP, 0.0, 1.0)
		if sunk >= 1.0: continue
		var at := _plate_point(d.tile, d, _smooth(e / slide))
		var row := maxi(Kitchen.xy(d.tile).y, roundi((at.y - origin.y) / cell - 0.5))
		var g := sunk * sunk
		var turn := 0.0 if reduced_motion else g
		var p := at + Vector2(0, turn * 0.2 * cell)
		out.append([row, 2.0, func(): _faded(func():
			_about(p - Vector2(0, deck()), turn * 0.5, Vector2.ONE * (1.0 - 0.35 * turn), func(): _plate(d.on, p, 1.0 - g)))])
	return out

# ---------------------------------------------------------------- the Join

## A Join as draw items [row, order, draw], so plates pass between its pieces: a
## steel block under each belt tile, an amber rail on every side no belt uses, a
## post at each outer corner, and over the middle a ring with the cover inside.
func _join_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	var axis: String = st.machines[mid].axis
	var tint := Color(1, 1, 1, alpha)
	var m := Kitchen.xy(mid)
	var out: Array = []
	for k in Kitchen.block_of(mid, axis):
		var at := tile_base(k)
		var y := Kitchen.xy(k).y
		var links := Kitchen.links_of(Kitchen.belt_view(st, k))
		out.append([y, -0.5, func(): _kit("join-base-S", at, tint)])
		for s in Kitchen.SIDES:
			if links.has(s): continue
			out.append([y, RAIL_ORDER[s], func():
				if s == "S": _kit("join-skirt-S", at, tint)
				_kit("join-rail-" + s, at, tint)])
	var corner := float(join_kit().frameCorner)
	for post in POSTS[axis]:
		var end := m + (Vector2i(post[2], 0) if axis == "h" else Vector2i(0, post[2]))
		out.append([end.y, 0.5 if post[1] < 0 else 2.6, func(): _kit("join-post-back-S" if post[1] < 0 else "join-post-S", base(end.x + post[0] * corner, end.y + post[1] * corner), tint)])
	var middle := base(m.x, m.y)
	out.append([m.y, 1.0, func(): _kit("join-frame-back-S", middle, tint)])
	out.append([m.y, 3.0, func():
		var c := _cover_at(st, mid)
		_kit("join-cover-S", middle + Vector2(c.x, -c.y * HEIGHT) * cell, tint)])
	out.append([m.y, 3.2, func(): _kit("join-frame-front-S", middle, tint)])
	return out

static func _smooth(f: float) -> float:
	f = clampf(f, 0.0, 1.0)
	return f * f * (3.0 - 2.0 * f)

## Ticks into a Join's work, with this tick's fraction.
func _into_work(machine: Dictionary) -> float:
	return int(kitchen.tick) - int(machine.work.began) + _beat

## Where the cover is, in cells: x across, y up. It waits up in the ring, drops
## over the two plates once they meet, rattles while the Join works, and lifts
## off the merged plate.
func _cover_at(st: Dictionary, mid: String) -> Vector2:
	var up := float(join_kit().coverLift)
	var machine: Dictionary = st.machines[mid]
	if machine.work != null:
		var e := _into_work(machine)
		if reduced_motion: return Vector2(0, 0.0 if e > 0.95 else up)
		var busy := 1.0 if e > 1.0 else 0.0
		return Vector2(busy * sin(e * 23.0) * 0.012, up * (1.0 - _smooth((e - 0.55) / 0.4)) + busy * absf(sin(e * 9.0)) * 0.035)
	var plate: Variant = st.plates.get(mid)
	if plate != null and int(plate.get("made", -1)) == int(st.tick): return Vector2(0, up * _smooth(_beat / 0.6))
	return Vector2(0, up)

## The two plates sliding in under the cover.
func _work_items(mid: String) -> Array:
	var machine: Dictionary = kitchen.machines[mid]
	if machine.work == null: return []
	var e := _into_work(machine)
	if e > 1.0: return []
	var m := Kitchen.xy(mid)
	var far := 1.0 - 0.88 * _smooth(e / 0.9)
	var out: Array = []
	for i in 2:
		var p := Vector2(m) + Vector2(Kitchen.VEC[Kitchen.ENDS[machine.axis][i]]) * far
		var on: Array = machine.work.b if i == 1 else machine.work.a
		out.append([roundi(p.y), 2.0, func(): _faded(func(): _plate(on, base(p.x, p.y)))])
	return out

## A machine alone with its belt, back to front, on whichever canvas is current.
func _draw_machine(st: Dictionary, mid: String) -> void:
	var items := _machine_items(st, mid)
	for k in Kitchen.block_of(mid, st.machines[mid].axis):
		if Kitchen.is_bin(st, k): continue
		items.append([Kitchen.xy(k).y, 0.0, func(): _belt_tile(k, tile_base(k), 0.0, st)])
	_draw_items(items)

static func _draw_items(items: Array) -> void:
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for item in items: item[2].call()

## Runs `fn` with the drawing helpers pointed at a layer.
func _on_layer(layer: KitchenLayer, fn: Callable) -> void:
	if art == null: return
	var keep := [cell, origin, _dimmer]
	_canvas = layer
	_dimmer = 1.0
	fn.call()
	_canvas = self
	cell = keep[0]; origin = keep[1]; _dimmer = keep[2]

func _paint_joint_bins(layer: KitchenLayer) -> void:
	_on_layer(layer, func():
		for k in _joint_bins:
			_kit("bin-S", tile_base(k))
			_chutes(_joint_bins[k], tile_base(k)))

## Where the dragged machine would stand, its belt as it would be.
func _paint_drop(layer: KitchenLayer) -> void:
	if drag.is_empty() or _drag_after.is_empty() or drag.at == "": return
	_on_layer(layer, func(): _draw_machine(_drag_after, drag.at))

func _paint_lift(layer: KitchenLayer) -> void: _paint_machine(layer, drag.get("id", "join"))

## A machine's picture, fitted to the layer: a Bin, or a level Join with belt
## running into both ends.
func _paint_machine(layer: KitchenLayer, id: String) -> void:
	_on_layer(layer, func():
		if id == "bin":
			cell = layer.size.y / 1.6
			_kit("bin-S", Vector2(layer.size.x * 0.5, layer.size.y * 0.5 + 0.24 * cell))
			return
		cell = minf(layer.size.x / 3.3, layer.size.y / 2.0)
		origin = Vector2(layer.size.x * 0.5, (layer.size.y - 2.0 * cell) * 0.5 + 1.42 * cell) - Vector2(3.5, 3.5) * cell
		var st := {"tick": 0, "plates": {}, "machines": {"3,3": {"id": "join", "axis": "h", "work": null}},
			"belts": {"2,3": {"ins": ["W"], "outs": []}, "3,3": {"ins": [], "outs": []}, "4,3": {"ins": ["E"], "outs": []}}}
		_draw_machine(st, "3,3"))

func _wall_point(k: String, side: String, f := 0.62) -> Vector2:
	return tile_base(k) + Vector2(Kitchen.VEC[side]) * f * cell

func _plate_point(k: String, p: Dictionary, q: float) -> Vector2:
	var to := tile_base(k)
	var from_value := str(p.get("from", k))
	var from := _wall_point(k, from_value.trim_prefix("wall:")) if from_value.begins_with("wall:") else tile_base(from_value)
	return from.lerp(to, q)

func _draw() -> void:
	if kitchen.is_empty() or art == null: return
	art.begin_frame()
	var t := _seconds()
	var q := _beat
	var eased := q * q * (3.0 - 2.0 * q)
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	_faded(func():
		for y in range(N - 1, N + ceili(STREET) + 1):
			for x in range(-1, N + 1): _kit("boardwalk-S", base(x, y)))
	var fade_top := origin.y + (N + STREET - 1.1) * cell
	var fade_end := origin.y + (N + STREET + 0.2) * cell
	var steps := 8
	for i in steps:
		var a := (i + 1.0) / steps
		draw_rect(Rect2(area.position.x, lerpf(fade_top, fade_end, i / float(steps)), area.size.x, (fade_end - fade_top) / steps + 1.0), Color(NIGHT, a))
	draw_rect(Rect2(area.position.x, fade_end, area.size.x, maxf(0.0, size.y - fade_end)), NIGHT)
	_faded(func():
		for y in N:
			for x in N: _kit("floor-S", base(x, y))
		for x in range(-1, N + 1):
			_sprite("backdrop-wall", base(x, -0.5))
			_kit("north-wall-S", base(x, -0.5)))
	var items: Array = []
	var loose := Kitchen.loose_ends(kitchen)
	for k in kitchen.belts:
		if Kitchen.is_bin(kitchen, k) and drag.get("from", "") != k: continue
		var p := Kitchen.xy(k)
		items.append([p.y, 0.0, func(): _belt_tile(k, base(p.x, p.y), t, kitchen)])
	for mid in kitchen.machines:
		items.append_array(_machine_items(kitchen, mid, 0.3 if drag.get("from", "") == mid else 1.0))
		items.append_array(_work_items(mid))
		if not building or not drag.is_empty(): continue
		# An end no belt feeds asks for one.
		for s in Kitchen.ENDS[kitchen.machines[mid].axis]:
			var k := Kitchen.step(mid, s)
			if not kitchen.belts[k].ins.is_empty(): continue
			var top := tile_base(k) - Vector2(0.33 * cell, deck() + 0.33 * cell)
			items.append([Kitchen.xy(k).y, 2.2, func(): _drift(Rect2(top, Vector2(0.66, 0.66) * cell), Kitchen.OPP[s], t)])
	var pulse := 0.62 + 0.18 * sin(_time * 4.0)
	for g in current_ghosts():
		if g.kind == "outlet":
			var c := Kitchen.connector(kitchen, int(g.to))
			items.append([_hatch_row(c), 4.6, func(): _beckon(_hatch_at(c), t)])
			continue
		items.append([Kitchen.xy(g.to).y, 1.5, func(): _ghost(g, pulse)])
	for k in kitchen.plates:
		var p: Dictionary = kitchen.plates[k]
		var at := _plate_point(k, p, eased)
		var row := roundi((at.y - origin.y) / cell - 0.5)
		items.append([row, 2.0, func(): _faded(func(): _plate(p.on, at))])
	items.append_array(_dropping_items())
	for d in _departing:
		var from := tile_base(d.tile)
		var to := _wall_point(d.tile, d.side, 0.75)
		var at := from.lerp(to, eased)
		if q < 1.0: items.append([Kitchen.xy(d.tile).y, 2.0, func(): _faded(func(): _plate(d.on, at, 1.0 - q * 0.6))])
	var west_x := origin.x - WALL * cell / 2.0
	var east_x := origin.x + N * cell + WALL * cell / 2.0
	for y in N:
		for x in [west_x, east_x]:
			var at := Vector2(x, base(0, y).y)
			items.append([y, 4.0, func(): _faded(func(): _kit("wall-E" if y % 2 else "wall-post-E", at))])
	var south_hatches := {}
	for c in kitchen.connectors:
		if c.wall == "S": south_hatches[int(c.at)] = true
	for x in N:
		if not south_hatches.has(x): items.append([N, 4.0, func(): _faded(func(): _kit("wall-S" if x % 2 else "wall-post-S", base(x, _south())))])
	items.append([N, 4.0, func(): _faded(func():
		_kit("corner-S", Vector2(west_x, base(0, _south()).y))
		_kit("corner-S", Vector2(east_x, base(0, _south()).y)))])
	for c in kitchen.connectors:
		items.append([_hatch_row(c), 4.5, func(): _hatch(c, t)])
		# A side hatch's metal lip lies on the floor: the belt runs over it.
		if c.wall in ["W", "E"]: items.append([_hatch_row(c), -1.0, func(): _kit("hatch-lip-%s" % FACE[c.wall], _hatch_at(c))])
	_draw_items(items)
	if active is String: _selected(tile_base(active), str(_active_machine().get("axis", "")))
	for k in loose:
		if building and active is String and k == active: continue
		var b := tile_base(k)
		var bob := sin(_time * 3.0 + b.x) * 2.0 * unit
		var bubble := UiKit.art("bubbles/bubble-alert")
		var warn := UiKit.art("bubbles/warning")
		var top := b.y - (1.55 if kitchen.machines.has(k) else 1.25) * cell + bob
		if bubble != null: draw_texture_rect(bubble, Rect2(b.x - 15.0 * unit, top - 16.0 * unit, 30.0 * unit, 32.0 * unit), false)
		if warn != null: draw_texture_rect(warn, Rect2(b.x - 9.0 * unit, top - 12.0 * unit, 18.0 * unit, 18.0 * unit), false)
	_draw_rises()
	if building and drag.is_empty():
		var text_value := "tap an inlet or your belt" if active == null else "tap a lit tile to lay belt"
		if not _active_machine().is_empty() and (Kitchen.is_bin(kitchen, active) or not kitchen.belts[active].outs.is_empty()): text_value = "drag to move it"
		var width := UiKit.text_width(text_value, 15.0 * unit)
		var y := sheet.position.y - 20.0 * unit
		draw_rect(Rect2(area.get_center().x - width * 0.5 - 14.0 * unit, y - 14.0 * unit, width + 28.0 * unit, 28.0 * unit), Color(NIGHT, 0.6))
		UiKit.draw_text(self, text_value, area.get_center().x - width * 0.5, y, 15.0, unit, UiKit.CREAM)
	RoomView.draw_night_sky(self, Rect2(area.position, Vector2(area.size.x, sky_height)))
	art.end_frame()

static func _hatch_row(c: Dictionary) -> int:
	return -1 if c.wall == "N" else (N if c.wall == "S" else int(c.at))

func _hatch(c: Dictionary, t: float) -> void:
	var at := _hatch_at(c)
	var kind := "in" if c.kind == "in" else ("out" if c.mode == "serve" else "clear")
	var id := "hatch-%s-%s" % [kind, FACE[c.wall]]
	_kit(id, at)
	if c.kind == "in" and c.item != null: _plate([c.item], at + Vector2(0, deck() - 0.24 * cell))
	_carets(c, id, at, t)
	if picker_for == int(c.id) or (active is int and int(active) == int(c.id)): _ring(at, CYAN)

func _ellipse(centre: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 49: points.append(centre + Vector2(cos(i * TAU / 48.0) * radii.x, sin(i * TAU / 48.0) * radii.y))
	draw_polyline(points, Color(color, color.a * 0.35), width * 3.0, true)
	draw_polyline(points, color, width, true)

func _ring(at: Vector2, color: Color) -> void:
	_ellipse(at - Vector2(0, 0.25 * cell), Vector2(0.55, 0.42) * cell, color, 3.0 * unit)

## An outlet the active tile can run into: a steady ring and one closing in on it.
func _beckon(at: Vector2, t: float) -> void:
	var f := fmod(t * 0.9, 1.0)
	var centre := at - Vector2(0, 0.25 * cell)
	_ellipse(centre, Vector2(0.55, 0.42) * cell, CYAN, 3.0 * unit)
	var k := 1.0 + 1.1 * (1.0 - f) * (1.0 - f)
	_ellipse(centre, Vector2(0.55, 0.42) * cell * k, Color(CYAN, minf(1.0, f * 3.0) * (1.0 - f * 0.3)), 2.5 * unit)

## The tile as it would be after the tap, tinted: cyan to build, amber to join.
func _ghost(g: Dictionary, pulse: float) -> void:
	if Kitchen.is_bin(kitchen, g.to): return  # joint_layer draws it
	var hypothetical := kitchen.duplicate()
	hypothetical.belts = kitchen.belts.duplicate(true)
	if not Kitchen.draw(hypothetical, g.head, g.to).ok: return
	var color: Color = AMBER if g.kind == "joint" else CYAN
	var tint := Color(0.45 + color.r * 1.1, 0.45 + color.g * 1.1, 0.45 + color.b * 1.1, pulse)
	_belt_tile(g.to, tile_base(g.to), 0.0, hypothetical, tint)

## The active tile: a cyan outline round the whole belt piece, over the scene; a
## machine's goes round all three tiles.
func _selected(at: Vector2, axis := "") -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width_all(maxi(2, roundi(3.0 * unit)))
	box.border_color = Color(CYAN, 0.8 + 0.2 * sin(_time * 4.0))
	box.set_corner_radius_all(roundi(8.0 * unit))
	box.shadow_color = Color(CYAN, 0.45)
	box.shadow_size = roundi(6.0 * unit)
	var half := Vector2(1.5 if axis == "h" else 0.5, 1.5 if axis == "v" else 0.5) * cell
	var top := at.y - deck() - half.y
	draw_style_box(box, Rect2(at.x - half.x, top, half.x * 2.0, at.y + half.y - top))

## The glass on a hatch's top, found once per sprite from its pixels (the first band of
## bright, saturated rows from the top), as a rect relative to the hatch's root.
func glass_of(id: String, direction: String) -> Rect2:
	var cache_key := id + direction
	if _glass.has(cache_key): return _glass[cache_key]
	var identity := "kitchen-" + id.left(id.length() - 2)
	var drawn: Array = art.frame_draw(identity, "static", direction, 0.0)
	var box := Rect2()
	if not drawn.is_empty():
		var image: Image = (drawn[0] as Texture2D).get_image()
		if image != null and image.is_compressed(): image.decompress()
		if image != null:
			var region: Rect2 = drawn[1]
			var picture := image.get_region(Rect2i(region))
			var x0 := 1 << 30; var y0 := -1; var x1 := -1; var y1 := -1
			for y in picture.get_height():
				var n := 0; var a := 1 << 30; var b := -1
				for x in range(0, picture.get_width(), 2):
					var c := picture.get_pixel(x, y)
					var hi := maxf(c.r, maxf(c.g, c.b)); var lo := minf(c.r, minf(c.g, c.b))
					if c.a > 0.78 and hi > 0.59 and hi - lo > 0.31: n += 1; a = mini(a, x); b = maxi(b, x)
				if n > 3:
					if y0 < 0: y0 = y
					y1 = y; x0 = mini(x0, a); x1 = maxi(x1, b)
				elif y0 >= 0: break
			if x1 >= 0:
				var registered: Rect2 = art.registered_rect(identity, Vector2.ZERO, cell, "static", direction)
				var trim: Rect2 = drawn[2]
				var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
				var s := target.size / Vector2(picture.get_size())
				box = Rect2(target.position + Vector2(x0, y0) * s, Vector2(x1 + 1 - x0, y1 + 1 - y0) * s)
	_glass[cache_key] = box
	return box

## Carets drift across a hatch's top glass the way plates go, clipped to the glass.
func _carets(c: Dictionary, id: String, at: Vector2, t: float) -> void:
	var box := glass_of(id, FACE[c.wall])
	if box.size == Vector2.ZERO: return
	var into: String = FACE[c.wall]
	var direction: String = into if c.kind == "in" else Kitchen.OPP[into]
	_drift(Rect2(at + box.position, box.size), direction, t)

## Two carets drifting across a box toward a side, clipped to it.
func _drift(rect: Rect2, direction: String, t: float) -> void:
	var d: Vector2 = SCREEN[direction]
	var centre := rect.get_center()
	var along := rect.size.x if d.x != 0.0 else rect.size.y
	var across := rect.size.y if d.x != 0.0 else rect.size.x
	var w := minf(across * 0.22, along * 0.28)
	var span := along / 2.0 + w
	var clip := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 2:
		var f := fmod(t * 0.7 + i / 2.0, 1.0)
		var o := (f - 0.5) * span * 2.0
		var p := centre + d * o
		var side := Vector2(-d.y, d.x)
		var line := PackedVector2Array([p - d * w - side * w * 1.4, p + d * w * 0.5, p - d * w + side * w * 1.4])
		var color := Color(1, 1, 1, 0.9 * sin(f * PI))
		for piece in Geometry2D.intersect_polyline_with_polygon(line, clip):
			if piece.size() >= 2: draw_polyline(piece, color, maxf(2.0 * unit, w * 0.55), true)

func _draw_rises() -> void:
	var keep: Array = []
	for r in _rises:
		var age := _time - float(r.t)
		if age > 1.0: continue
		keep.append(r)
		var a := clampf(age / 0.2, 0.0, 1.0) * (1.0 - clampf((age - 0.2) / 0.8, 0.0, 1.0))
		var at: Vector2 = r.at - Vector2(0, 1.1 * cell + (age * 40.0 - 6.0) * unit)
		var text_value := ("+%s" if int(r.amount) > 0 else "−%s") % UiMotion.grouped(absi(int(r.amount)))
		var icon := UiKit.art("currency/cash")
		var width := UiKit.text_width(text_value, 18.0 * unit) + 26.0 * unit
		if icon != null: draw_texture_rect(icon, Rect2(at.x - width * 0.5, at.y - 9.0 * unit, 22.0 * unit, 18.0 * unit), false, Color(1, 1, 1, a))
		UiKit.draw_text(self, text_value, at.x - width * 0.5 + 26.0 * unit, at.y, 18.0, unit, Color(Color("2e7d32") if int(r.amount) > 0 else UiKit.CREAM, a))
	_rises = keep
