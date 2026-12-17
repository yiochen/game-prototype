extends SceneTree
## #90: real touches on a guest room's build palette. No Edit mode: Build shows
## the palette while the room keeps running; a piece is bought as it is dragged
## onto the floor and sold back from Sell; a guest is tapped, then carried, and
## a second tap moves to their stool; floor paint costs its price a tile.
const Session = preload("res://scripts/session.gd")
var app
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func frames(n := 3) -> void:
	for i in n: await process_frame

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e); await frames()

func move(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = app.get_viewport_transform() * at
	Input.parse_input_event(e); await frames(1)

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void:
	await tap_at(control.get_global_rect().get_center())

## Press, travel in small steps (upward first, as a tray pickup wants), release.
func drag(from: Vector2, to: Vector2) -> void:
	await touch(from, true)
	await move(from + Vector2(0, -30))
	for i in range(1, 9): await move(from.lerp(to, i / 8.0))
	await touch(to, false)

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func snap() -> Dictionary: return app.session.snapshot()

func card(id: String) -> Button:
	for c in app.editor_ui.cards:
		if str(c.get_meta("entry").id) == id: return c
	return null

## Swipes the palette left with real touches until `good` is wholly on screen.
func reveal(good: Button) -> void:
	var width: float = app.get_viewport_rect().size.x
	for i in 8:
		if good == null or good.get_global_rect().end.x <= width - 8.0: return
		var y := good.get_global_rect().get_center().y
		var from := Vector2(width * 0.7, y)
		await touch(from, true)
		for step in range(1, 9): await move(from + Vector2(-width * 0.04 * step, 0))
		await touch(from + Vector2(-width * 0.32, 0), false)
		await live(3)

## A free floor cell where a crate may be placed, asked of a copy of the game.
func free_cell() -> Vector2i:
	for y in [6, 7, 5, 8, 4]:
		for x in [3, 2, 4, 1, 5]:
			var probe = Session.new(); probe.restore(app.session.save_data())
			if probe.command({"type": "editor_place", "inventory_id": "crate-wood", "x": x, "y": y}).get("ok", false): return Vector2i(x, y)
	return Vector2i(-1, -1)

func screen(cell: Vector2i) -> Vector2:
	return app.world.cell_base(float(cell.x), float(cell.y)) - Vector2(0, app.world.cell * 0.3)

func run() -> void:
	root.size = Vector2i(390, 844)
	preload("res://scripts/game.gd").frozen_clock = 1000.0
	# The suite shares one user folder: start without saves earlier scripts left.
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_session(90)
	app._refresh(); app._layout()
	app._open_grid()
	await live(3)
	app._enter_room("2,3")
	await frames(2)
	while app.transition.busy: await process_frame
	await live(5)
	check(not app.grid_screen.visible and snap().mode == "live", "the room opens without the palette")
	check(app.edit_pill.visible and app.edit_pill.accessibility_name == "Build" and app.pier_button.visible, "the HUD offers Build beside ‹ Pier")
	await tap(app.edit_pill); await live(5)
	check(snap().mode == "edit" and app.editor_ui.category_rail.visible and app.edit_pill.accessibility_name == "Hide", "Build shows the palette and becomes Hide")
	check(app.pier_button.visible, "‹ Pier stays while building")
	check(not app.editor_ui.layers.has("people"), "the palette has no Shop and no People tab")
	var elapsed := float(snap().elapsed)
	app.session.advance(1.0)
	check(float(snap().elapsed) > elapsed, "the room keeps running while the palette is out")
	if snap().editor.layer != "layout": await tap(app.editor_ui.layers["layout"]); await live(3)
	check(app.editor_ui.cards.size() == 8 and card("tip-jar") != null and card("booth") != null and card("belt-tile") == null, "the palette lists the eight goods, seats first, and no belt")
	var crate := card("crate-wood")
	await reveal(crate)
	check(crate != null and not crate.disabled and crate.has_meta("price_chip"), "the crate carries a price chip")
	# Buy on place.
	var cell := free_cell()
	var coins := int(snap().coins)
	if crate != null and cell.x >= 0: await drag(crate.get_global_rect().get_center(), screen(cell))
	await live(3)
	if int(snap().coins) == coins: print("DEBUG drag cell=", cell, " from=", crate.get_global_rect() if crate else null, " to=", screen(cell), " drop=", app._floor_drop(screen(cell)), " blocked=", app.editor_ui.blocked_rects(), " hud=", app.world.hud_area(), " away=", app.away_notice.visible)
	var placed := {}
	for o in snap().objects:
		if o.get("art_id") == "crate-wood": placed = o
	check(not placed.is_empty() and int(snap().coins) == coins - 90, "dragging the crate onto the floor buys it for 90")
	# Tap selects it; Sell refunds every coin.
	if not placed.is_empty(): await tap_at(screen(Vector2i(int(placed.x), int(placed.y))))
	await live(3)
	if str(snap().editor.selected_id) != str(placed.get("id", "?")): print("DEBUG selected=", snap().editor.selected_id, " placed=", placed, " hit=", app._object_at(screen(Vector2i(int(placed.get("x",0)), int(placed.get("y",0))))), " drop=", app._floor_drop(screen(Vector2i(int(placed.get("x",0)), int(placed.get("y",0))))))
	check(str(snap().editor.selected_id) == str(placed.get("id", "?")), "a tap selects the placed crate")
	check(app.editor_ui.context_bubble.visible and app.editor_ui.remove.text == "Sell 90" and app.editor_ui.rotate.text == "Turn", "the crate shows Turn and Sell 90")
	await tap(app.editor_ui.remove); await live(3)
	check(int(snap().coins) == coins and not snap().objects.any(func(o): return o.get("art_id") == "crate-wood"), "Sell gives back all 90")
	# The palette shows short goods in red and refuses them.
	app.session._state.coins = 50
	await live(3)
	var stool := card("stool-plain")
	check(stool != null and stool.disabled and stool.get_meta("price_chip").props.get("tone") == "short", "a good you cannot afford is short and cannot be picked up")
	app.session._state.coins = 600
	await live(3)
	# Hide; guests still select with a tap and a second tap moves to the stool.
	await tap(app.edit_pill); await live(5)
	check(snap().mode == "live" and not app.editor_ui.category_rail.visible and app.edit_pill.accessibility_name == "Build", "Hide puts the palette away")
	app.session.command({"type": "set_entrance_open", "open": true})
	var seated := {}
	for i in 400:
		app.session.advance(0.25)
		for g in snap().customers:
			if g.phase in ["waiting", "eating"] and str(g.seat_id) != "": seated = g
		if not seated.is_empty(): break
	await live(5)
	check(not seated.is_empty(), "a guest sits down")
	if not seated.is_empty():
		var at: Vector2 = app.world.cell_base(float(seated.x), float(seated.y)) - Vector2(0, app.world.cell * 0.55)
		await tap_at(at); await live(3)
		check(str(snap().editor.selected_id) == str(seated.id), "a tap selects the seated guest with the palette hidden")
		check(not app.editor_ui.context_bubble.visible, "a guest has no Turn or Sell")
		await tap_at(at); await live(3)
		check(str(snap().editor.selected_id) == str(seated.seat_id), "a second tap selects their stool")
		check(app.editor_ui.remove.text == "Sell 80", "the occupied stool can be sold")
	# Floor paint: Linen costs 5 a tile.
	app.session.command({"type": "editor_select", "id": null})
	await tap(app.edit_pill); await live(3)
	await tap(app.editor_ui.layers["floor"]); await live(3)
	var linen := card("linen")
	check(linen != null and linen.get_meta("price_chip").props.get("text") == "5/tile", "Linen is priced at 5 a tile")
	if linen != null: await tap(linen)
	await live(3)
	check(str(snap().editor.get("floor_brush", "")) == "linen", "a tap picks Linen as the brush")
	coins = int(snap().coins)
	var from := screen(Vector2i(0, 4)) + Vector2(0, app.world.cell * 0.3)
	await touch(from, true)
	for i in range(1, 6): await move(from + Vector2(app.world.cell * 0.5 * i, 0))
	await touch(from + Vector2(app.world.cell * 2.5, 0), false)
	await live(3)
	var tiles: int = snap().floor_styles.painted.values().count("linen")
	check(tiles > 0 and int(snap().coins) == coins - 5 * tiles, "a stroke paints tiles and pays 5 for each")
	# Every tile paints, including under the belt, a hatch and a stool.
	var under := {}
	for o in snap().objects:
		if str(o.id) in ["loop-2", "hatch-W3-0", "seat-1"]: under[str(o.id)] = Vector2i(int(o.x), int(o.y))
	for id in under:
		await tap_at(screen(under[id]) + Vector2(0, app.world.cell * 0.3)); await live(2)
		check(snap().floor_styles.painted.get("%s,%s" % [under[id].x, under[id].y], "") == "linen", "a tap paints the tile under %s" % id)
	print("build palette native: %s checks, %s failures" % [count, failures.size()])
	quit(1 if failures.size() > 0 else 0)
