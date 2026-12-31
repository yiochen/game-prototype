extends SceneTree
## #104-#106: the tickets' done-when with real touches: each new dish built by dragging
## its station onto a running line, a ruined one put right by moving the Sear, and the
## machines' row scrolled by a swipe.
##   python3 tools/test_native.py --script tests/kitchen_station_native_tests.gd --visible --resolution 390x844
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
var app
var plot := ""
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func frames(n := 3) -> void:
	for i in n: await process_frame

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func touch(at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down; e.canceled = canceled
	Input.parse_input_event(e); await live(2)

func move(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = app.get_viewport_transform() * at
	Input.parse_input_event(e); await live(2)

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void: await tap_at(control.get_global_rect().get_center())

func screen(): return app.kitchen_ui

func state() -> Dictionary: return app.session.snapshot().kitchens[plot]

func coins() -> int: return int(app.session.snapshot().coins)

## A tile's raised piece centre, where a player taps it.
func tile_point(k: String) -> Vector2:
	return screen().tile_base(k) - Vector2(0, screen().deck() * 0.5) + screen().get_global_rect().position

func floor_point(k: String) -> Vector2: return screen().tile_base(k) + screen().get_global_rect().position

func hatch_point(id: int) -> Vector2:
	return screen().point_for(id) - Vector2(0, 0.3 * screen().cell) + screen().get_global_rect().position

## A finger from one point to another in steps, still down at the end.
func slide(from: Vector2, to: Vector2) -> void:
	await touch(from, true)
	for i in range(1, 7): await move(from.lerp(to, i / 6.0))

func card(id: String) -> Vector2: return screen().cards[id].card.get_global_rect().get_center()

## Swipes the row until a card is wholly in its window.
func show_card(id: String) -> void:
	for i in 8:
		var window: Rect2 = screen().shelf.get_global_rect()
		var box: Rect2 = screen().cards[id].card.get_global_rect()
		if window.grow(0.5).encloses(box): return
		var way := -100.0 if box.end.x > window.end.x else 100.0
		await slide(window.get_center(), window.get_center() + Vector2(way * screen().unit, 3.0))
		await touch(window.get_center() + Vector2(way * screen().unit, 3.0), false)
	check(false, "card %s comes into view" % id)

## Drags a card onto a floor tile.
func buy(id: String, k: String) -> void:
	await show_card(id)
	await slide(card(id), floor_point(k))
	await touch(floor_point(k), false)

func send(request: Dictionary) -> void:
	check(app.session.command(request.merged({"kitchen": plot})).ok, "set up %s" % [request])

## Topping and rice into a Join at 3,3 and out of S2, running; Build open.
func dish(topping: String) -> void:
	app.kitchen_ui.set_building(false)
	app.session._state.kitchens[plot] = Kitchen.create("W2in,N4in,S2out")
	app.session._state.coins = 10000
	send({"type": "kitchen_machine_place", "machine": "join", "tile": "3,3", "axis": "h"})
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5", "2,5", "2,6", 2]]:
		for i in range(1, points.size()): send({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]})
	send({"type": "kitchen_set_inlet", "id": 0, "item": topping})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	for i in 300: app.session.advance(0.05)
	app.session._state.coins = 10000  # the guest room earns meanwhile
	await live(3)
	await tap(screen().build_pill)

## What reaches the outlet once the line has settled: sent, or thrown away when ruined.
func served() -> Array:
	for i in 500: app.session.advance(0.05)
	app.session.kitchen_events.clear()
	for i in 150: app.session.advance(0.05)
	var out: Array = app.session.kitchen_events.get(plot, []).filter(func(e): return e.kind in ["served", "cleared"]).map(func(e): return [Kitchen.recipe_of(e.on), e.value])
	await live(3)
	return out

func run() -> void:
	root.size = Vector2i(390, 844)
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	var session := Session.new_session(100)
	for r in Grid.rows():
		for c in Grid.columns():
			if plot == "" and Grid.shape(c, r) == {"in": 2, "out": 1}: plot = Grid.key(c, r)
	var at := Grid.cell(plot)
	session._state.coins = 5000
	session._state.grid.plots[plot] = {"state": "empty"}
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "a kitchen: W2in,N4in,S2out")
	check(session.command({"type": "grid_link", "c": at.x, "r": at.y, "outlet": 0, "to": "2,3"}).ok, "piped into the guest room")
	app.session = session
	app._refresh(); app._layout()
	app._enter_kitchen(plot)
	await frames(2)
	while app.transition.busy: await process_frame

	# The row: a sideways swipe scrolls and lifts nothing; Remove stays put.
	await dish("salmon")
	var row: Rect2 = screen().shelf.get_global_rect()
	var remove_at: Vector2 = screen().remove_button.global_position
	check(screen().well.get_global_rect().encloses(row), "the row is inside the well")
	check(row.end.x < screen().cards.press.card.global_position.x and screen().cards.wasabi.card.global_position.x < row.end.x - 8.0, "the Wasabi peeks in, the Press waits off the row")
	await slide(card("bin"), card("bin") + Vector2(-140, -4) * screen().unit)
	check(screen().shelf_at > 90.0 and screen().drag.is_empty(), "scrolled %.0f, nothing lifted" % screen().shelf_at)
	await move(card("bin") + Vector2(-600, -90) * screen().unit)
	check(screen().drag.is_empty() and row.grow(1.0).encloses(screen().cards.press.card.get_global_rect()), "to its end and no further, still only scrolling")
	await touch(row.get_center(), false)
	check(state().machines.size() == 1 and screen().tip_text() == "" and screen().remove_button.global_position == remove_at, "a swipe buys nothing and says nothing")
	await tap_at(card("press"))
	check(screen().tip_text() == "Drag the Press onto the floor", "a tap says to drag it")
	await slide(card("press"), card("press") + Vector2(0, -60) * screen().unit)
	check(screen().drag.get("id", "") == "press", "a drag up lifts it")
	await touch(card("press"), true, true); await touch(card("press"), false, true)
	check(screen().drag.is_empty() and state().machines.size() == 1, "a cancelled touch puts it back")
	screen().cards.join.card.grab_focus(); await live(2)
	check(row.grow(1.0).encloses(screen().cards.join.card.get_global_rect()), "keyboard focus scrolls to its card")

	# #104: each add-on dish.
	await buy("wasabi", "3,4")
	check(state().machines.has("3,4") and coins() == 10000 - 500, "bought Wasabi")
	check(screen().sell_button.visible and not screen().turn_button.visible, "one tile: Sell, no Turn")
	var got := await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["spicy", 6]), "Wasabi nigiri: %s" % [got])
	await buy("roe", "2,5")
	check(state().machines["2,5"].id == "roe" and Kitchen.loose_ends(state()).is_empty(), "Roe on the same line, turned to suit it")
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["", 0]), "both ruin it: %s" % [got])
	await tap(screen().build_pill); await tap(screen().build_pill)
	await tap_at(tile_point("3,4"))
	check(screen().active == "3,4", "tapped Wasabi")
	await tap(screen().sell_button)
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["deluxe", 9]), "Roe nigiri: %s" % [got])
	await dish("egg")
	await buy("roe", "2,5")
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["jewel", 8]), "Roe tamago: %s" % [got])
	var body: String = Kitchen.body_of("2,5", state().machines["2,5"].axis)[0]
	screen().select(null)
	await tap_at(tile_point(body))
	check(screen().active == "2,5" and screen().turn_button.visible, "a tap on its body selects it")
	var way: String = state().machines["2,5"].axis
	await tap(screen().turn_button)
	check(state().machines["2,5"].axis != way and screen().active == "2,5", "Turn, on its work tile")

	# #105: the wrong place ruins it; the right one makes Seared nigiri.
	await dish("salmon")
	await buy("sear", "3,4")
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["", 0]), "searing after the Join ruins it: %s" % [got])
	await slide(tile_point("3,4"), tile_point("1,2"))
	check(screen().drag.at == "1,2" and screen().drag.ok and screen().ghost_layer.visible, "carried to the salmon line")
	await touch(tile_point("1,2"), false)
	check(state().machines.has("1,2") and state().belts["1,2"].outs == ["E"] and Kitchen.loose_ends(state()).is_empty(), "set down without cutting either line")
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["seared", 7]), "Seared nigiri: %s" % [got])

	# #106: the Press on the corner of the dish line.
	await dish("tuna")
	await show_card("press")
	await slide(card("press"), floor_point("3,3"))
	check(screen().drag.at != "" and not screen().drag.ok, "red over the Join")
	await move(floor_point("3,5"))
	check(screen().drag.ok and screen().drag.axis == "ES", "turned to suit the corner")
	await touch(floor_point("3,5"), false)
	check(state().machines["3,5"].id == "press" and state().belts["3,5"].ins == ["N"] and state().belts["3,5"].outs == ["W"], "belt turns through it")
	check(coins() == 10000 - 2200 and screen().turn_button.visible, "bought and selected")
	var actions: Rect2 = screen().turn_button.get_global_rect().merge(screen().sell_button.get_global_rect())
	check(screen().area.encloses(actions) and not actions.intersects(screen().sheet.get_global_rect()), "Turn and Sell are on screen, clear of the sheet")
	got = await served()
	check(got.size() >= 2 and got.all(func(e): return e == ["oshi", 12]), "Pressed tuna: %s" % [got])

	# An inlet never offers an add-on.
	await tap(screen().build_pill)
	await tap_at(hatch_point(0))
	check(screen().picker.visible and screen().picker_items == ["salmon", "tuna", "rice", "egg", "eel", "squid", "budai", null], "the picker: %s" % [screen().picker_items])
	await create_timer(0.6).timeout  # let the last click sound end before quitting
	print("kitchen_station_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
