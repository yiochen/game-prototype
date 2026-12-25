class_name KitchenScreen
extends Control
## A kitchen's room (#100), natively from the approved preview
## design/kitchen-100-preview/ (app.js; approved 2026-12-19). Rules are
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
var _rises: Array = []
var _glass: Dictionary = {}
var _press := Vector2.INF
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

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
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

# ---------------------------------------------------------------- lifecycle

func open(plot: String, snapshot: Dictionary) -> void:
	key = plot
	building = false
	active = null
	picker_for = -1
	_departing.clear()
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
	for event in events:
		match str(event.get("kind", "")):
			"tick": _departing.clear()
			"served", "cleared":
				var c := Kitchen.connector(kitchen, int(event.connector))
				_departing.append({"tile": event.tile, "item": event.item, "side": str(c.get("wall", "S"))})
				if event.kind == "served": _rises.append({"at": _hatch_at(c), "amount": int(event.value), "t": _time})
	if cash.amount != coins: cash.set_amount(coins)
	_refresh_controls()
	queue_redraw()

## Android Back: close the picker, then the selection, then Build; false when there is nothing left to close.
func back() -> bool:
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
	# The build sheet: two tools in the cream well, at the bottom.
	var sheet_h := 128.0 * k
	sheet.configure(UiKit.sheet(), k)
	sheet.size = Vector2(scene.size.x, sheet_h)
	sheet.position = Vector2(scene.position.x, scene.end.y - sheet_h)
	well.configure(UiKit.catalog(), k)
	well.position = Vector2(14.0, 14.0) * k
	well.size = Vector2(scene.size.x - 28.0 * k, sheet_h - 28.0 * k)
	var w := (well.size.x - 36.0 * k) * 0.5
	remove_button.size = Vector2(w, 56.0 * k)
	remove_button.position = well.position + (well.size - remove_button.size) * 0.5
	remove_button.fit(k)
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
	remove_button.disabled = not active is String
	picker.visible = picker_for >= 0
	if picker_for >= 0:
		var c := Kitchen.connector(kitchen, picker_for)
		for i in picker_buttons.size(): picker_buttons[i].selected = c.get("item") == picker_items[i]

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
	if not building or kitchen.is_empty(): return []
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
	for g in gs:
		if g.kind == "outlet" and hatch >= 0 and int(g.to) == hatch: return g
	return {}

func _belt_at(p: Vector2) -> String:
	for k in _piece_tiles(p):
		if kitchen.get("belts", {}).has(k): return k
	return ""

# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	var down := false
	var up := false
	var at := Vector2.ZERO
	if event is InputEventScreenTouch:
		down = event.pressed; up = not event.pressed; at = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed; up = not event.pressed; at = event.position
	else:
		return
	accept_event()
	if down: _press = at
	elif up:
		if _press != Vector2.INF and at.distance_to(_press) < TAP_SLOP * unit: tap(at)
		_press = Vector2.INF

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
		say("Joined" if g.kind == "joint" else "Runs into the outlet", false, point_for(g.to))

func _toggle(id: int) -> void:
	var result := _send({"type": "kitchen_toggle_outlet", "kitchen": key, "id": id})
	if result.get("ok", false):
		var h := _hatch_at(Kitchen.connector(kitchen, id))
		say("Serving" if result.mode == "serve" else "Clearing the line", result.mode != "serve", h - Vector2(0, 0.8 * cell))

func remove_active() -> void:
	if not active is String: return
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
	queue_redraw()

# ---------------------------------------------------------------- drawing

func _seconds() -> float: return 0.0 if reduced_motion else _time

func _sprite(identity: String, at: Vector2, direction := "S", seconds := 0.0, tint := Color.WHITE) -> void:
	var drawn: Array = art.frame_draw(identity, "static", direction, seconds)
	if drawn.is_empty(): return
	var registered: Rect2 = art.registered_rect(identity, at, cell, "static", direction)
	var trim: Rect2 = drawn[2]
	var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
	draw_texture_rect_region(drawn[0], target, drawn[1], Color(tint, tint.a * _dimmer), false)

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
	var b: Dictionary = st.belts[k]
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
		var b: Dictionary = st.belts[k]
		_sprite(BeltJunction.body_id(b.ins, b.outs), at, "S", 0.0, tint)
		BeltJunction.draw_decks(self, art, at, cell, b.ins, b.outs, seconds, tint)
		BeltJunction.draw_corners(self, art, at, cell, b.ins, b.outs, false, seconds, tint)
		BeltJunction.draw_seams(self, at, cell, b.ins, b.outs, tint)
		for lip in BeltJunction.closed_lips(b.ins, b.outs): _sprite(str(lip[0]), at, str(lip[1]), 0.0, tint)
		BeltJunction.draw_corners(self, art, at, cell, b.ins, b.outs, true, seconds, tint)
		return
	var parts := SeatArt.belt_parts(str(shape[0]), str(shape[1]))
	if parts.is_empty(): return
	var direction := str(shape[1])
	_sprite(str(parts.body), at, direction, 0.0, tint)
	_sprite(str(parts.deck), at, direction, 0.0 if shape[2] else seconds, tint)
	for part in parts.lips: _sprite(str(parts.lips[part]), at, direction, 0.0, tint)

func _plate(item: String, at: Vector2, alpha := 1.0) -> void:
	_kit("plate-%s-S" % item, at - Vector2(0, deck()), Color(1, 1, 1, alpha))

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
	var q := clampf(float(kitchen.get("steps", 0)) / float(_per_tick), 0.0, 1.0)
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
		var p := Kitchen.xy(k)
		items.append([p.y, 0.0, func(): _belt_tile(k, base(p.x, p.y), t, kitchen)])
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
		items.append([row, 2.0, func(): _faded(func(): _plate(str(p.item), at))])
	for d in _departing:
		var from := tile_base(d.tile)
		var to := _wall_point(d.tile, d.side, 0.75)
		var at := from.lerp(to, eased)
		if q < 1.0: items.append([Kitchen.xy(d.tile).y, 2.0, func(): _faded(func(): _plate(str(d.item), at, 1.0 - q * 0.6))])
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
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for item in items: item[2].call()
	if active is String: _selected(tile_base(active))
	for k in loose:
		if building and active is String and k == active: continue
		var b := tile_base(k)
		var bob := sin(_time * 3.0 + b.x) * 2.0 * unit
		var bubble := UiKit.art("bubbles/bubble-alert")
		var warn := UiKit.art("bubbles/warning")
		var top := b.y - 1.25 * cell + bob
		if bubble != null: draw_texture_rect(bubble, Rect2(b.x - 15.0 * unit, top - 16.0 * unit, 30.0 * unit, 32.0 * unit), false)
		if warn != null: draw_texture_rect(warn, Rect2(b.x - 9.0 * unit, top - 12.0 * unit, 18.0 * unit, 18.0 * unit), false)
	_draw_rises()
	if building:
		var text_value := "tap an inlet or your belt" if active == null else "tap a lit tile to lay belt"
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
	if c.kind == "in" and c.item != null: _plate(str(c.item), at + Vector2(0, deck() - 0.24 * cell))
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
	var hypothetical := kitchen.duplicate()
	hypothetical.belts = kitchen.belts.duplicate(true)
	if not Kitchen.draw(hypothetical, g.head, g.to).ok: return
	var color: Color = AMBER if g.kind == "joint" else CYAN
	var tint := Color(0.45 + color.r * 1.1, 0.45 + color.g * 1.1, 0.45 + color.b * 1.1, pulse)
	_belt_tile(g.to, tile_base(g.to), 0.0, hypothetical, tint)

## The active tile: a cyan outline round the whole belt piece, over the scene.
func _selected(at: Vector2) -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width_all(maxi(2, roundi(3.0 * unit)))
	box.border_color = Color(CYAN, 0.8 + 0.2 * sin(_time * 4.0))
	box.set_corner_radius_all(roundi(8.0 * unit))
	box.shadow_color = Color(CYAN, 0.45)
	box.shadow_size = roundi(6.0 * unit)
	var top := at.y - deck() - cell * 0.5
	draw_style_box(box, Rect2(at.x - cell * 0.5, top, cell, at.y + cell * 0.5 - top))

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
	var d: Vector2 = SCREEN[direction]
	var rect := Rect2(at + box.position, box.size)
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
		var text_value := "+%d" % int(r.amount)
		var icon := UiKit.art("currency/cash")
		var width := UiKit.text_width(text_value, 18.0 * unit) + 26.0 * unit
		if icon != null: draw_texture_rect(icon, Rect2(at.x - width * 0.5, at.y - 9.0 * unit, 22.0 * unit, 18.0 * unit), false, Color(1, 1, 1, a))
		UiKit.draw_text(self, text_value, at.x - width * 0.5 + 26.0 * unit, at.y, 18.0, unit, Color(Color("2e7d32"), a))
	_rises = keep
