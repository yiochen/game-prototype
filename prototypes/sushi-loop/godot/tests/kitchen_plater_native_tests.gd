extends SceneTree
## #94: the ticket's done-when with real touches: a Plater dragged onto a dish line plates
## it, the first dish is announced and logged, its sheet sells better plates, and a catch
## opens an ingredient at every inlet.
##   python3 tools/test_native.py --script tests/kitchen_plater_native_tests.gd --visible --resolution 390x844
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

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e); await live(2)

func move(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = app.get_viewport_transform() * at
	Input.parse_input_event(e); await live(2)

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void: await tap_at(control.get_global_rect().get_center())

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.keycode = code; e.physical_keycode = code; e.pressed = down
		Input.parse_input_event(e); await live(2)

func screen(): return app.kitchen_ui

func state() -> Dictionary: return app.session.snapshot().kitchens[plot]

func book() -> Dictionary: return app.session.snapshot().recipe_book

func tile_point(k: String) -> Vector2:
	return screen().tile_base(k) - Vector2(0, screen().deck() * 0.5) + screen().get_global_rect().position

func hatch_point(id: int) -> Vector2:
	return screen().point_for(id) - Vector2(0, 0.3 * screen().cell) + screen().get_global_rect().position

func send(request: Dictionary) -> void:
	check(app.session.command(request.merged({"kitchen": plot})).ok, "set up %s" % [request])

func advance(steps: int) -> void:
	for i in steps:
		app.session.advance(0.05)
		if i % 4 == 0: app._refresh()
	await live(3)

func big_enough(control: Control) -> bool:
	return control.get_global_rect().size.x >= 43.9 * screen().unit and control.get_global_rect().size.y >= 43.9 * screen().unit

func run() -> void:
	root.size = Vector2i(390, 844)
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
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
	await live(2)
	while app.transition.busy: await process_frame
	send({"type": "kitchen_machine_place", "machine": "join", "tile": "3,3", "axis": "h"})
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5", "2,5", "2,6", 2]]:
		for i in range(1, points.size()): send({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]})
	send({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	session._state.coins = 5000
	await live()
	check(screen().log_pill.visible and screen().log_pill.text.ends_with("0"), "the pill counts no dishes yet")

	# Bought from its card onto the dish's last stretch.
	await tap(screen().build_pill)
	check(not screen().log_pill.visible, "Build has the bottom of the screen")
	var card: Control = screen().cards.plater.card
	for i in 8:
		if screen().shelf.get_global_rect().grow(0.5).encloses(card.get_global_rect()): break
		var middle: Vector2 = screen().shelf.get_global_rect().get_center()
		await touch(middle, true)
		for j in range(1, 6): await move(middle - Vector2(20.0 * j, 0) * screen().unit)
		await touch(middle - Vector2(100, 0) * screen().unit, false)
	var from := card.get_global_rect().get_center()
	await touch(from, true)
	for i in range(1, 7): await move(from.lerp(screen().tile_base("3,5") + screen().get_global_rect().position, i / 6.0))
	check(screen().drag.get("id", "") == "plater" and screen().drag.ok, "the Plater lifts off its card")
	await touch(screen().tile_base("3,5") + screen().get_global_rect().position, false)
	check(state().machines.has("3,5") and state().machines["3,5"].id == "plater" and state().machines["3,5"].level == 0, "it stands on the line with White plates")
	check(screen().plates_button.visible and screen().sell_button.visible and not screen().turn_button.visible, "Plates and Sell beside it, no Turn")
	check(big_enough(screen().plates_button) and not screen().plates_button.get_global_rect().intersects(screen().sell_button.get_global_rect()), "both can be tapped")
	await tap(screen().build_pill)

	# The first plated dish: a card, then the log.
	for i in 900:
		session.advance(0.05); app._refresh()
		if screen().news.visible: break
	check(screen().news.visible and book().plated == {"nigiri": 0} and book().plated_new == ["nigiri"], "Salmon nigiri is announced: %s" % [book()])
	check(not screen()._bursts.is_empty() or not screen()._shone.is_empty() or state().machines["3,5"].work == null, "in a burst of stars")
	await live()
	check(screen().log_pill.dot and screen().log_pill.text.ends_with("1"), "the pill counts it and has a new dot")
	await create_timer(0.4).timeout
	await tap(screen().news)
	check(screen().dish_log.visible and not screen().news.visible, "a tap on the card opens the log")
	check(book().plated_new.is_empty() and not screen().log_pill.dot, "looking clears the dot")
	check(screen().dish_log.entries.nigiri.name.text == "Salmon nigiri" and screen().dish_log.entries.unagi.name.text == "???", "made and unknown dishes")
	await create_timer(0.4).timeout
	check(big_enough(screen().dish_log.close_button), "its X is big enough")
	await tap(screen().dish_log.close_button)
	check(not screen().dish_log.visible, "X closes the log")
	await tap(screen().log_pill)
	check(screen().dish_log.visible, "the pill opens it")
	await tap_at(Vector2(195, 20) * screen().unit)
	check(not screen().dish_log.visible, "a tap on the veil closes it")
	await tap(screen().log_pill); await key(KEY_ESCAPE)
	check(not screen().dish_log.visible and screen().visible, "Escape closes only the log")

	# The sheet: locked by mastery, then by cash, then bought.
	await tap_at(tile_point("3,5"))
	check(screen().sheet_for == "3,5" and screen().plater_sheet.visible and not screen().log_pill.visible, "tapping the Plater opens its sheet")
	await create_timer(0.4).timeout
	var sheet = screen().plater_sheet
	check(sheet.buy_button.disabled and sheet.bar.visible, "Yellow waits for more dishes")
	check(big_enough(sheet.buy_button) and big_enough(sheet.close_button), "its controls are big enough")
	var before := int(session._state.coins)
	await tap(sheet.buy_button)
	check(screen().tip_text() == "Send out more dishes first." and int(session._state.coins) == before, "a tap says why: %s" % screen().tip_text())
	app.session.command({"type": "cheat_mastery"})
	session._state.coins = 500
	await live()
	check(sheet.buy_button.disabled and not sheet.bar.visible, "with mastery it is only short of cash")
	await tap(sheet.buy_button)
	check(screen().tip_text() == "Not enough cash", "and says so")
	session._state.coins = 1000
	await live()
	check(not sheet.buy_button.disabled, "with cash it can be bought")
	await tap(sheet.buy_button)
	check(state().machines["3,5"].level == 1 and int(session._state.coins) == 100, "Yellow for $900")
	check(not screen()._bursts.is_empty() and sheet.buy_button.text == "Red plate", "stars, and Red is next")
	await create_timer(0.3).timeout
	await tap(sheet.close_button)
	check(not sheet.visible and screen().log_pill.visible, "X closes the sheet")
	await tap_at(tile_point("3,5")); await tap_at(tile_point("5,5"))
	check(screen().sheet_for == "", "so does a tap elsewhere")
	await tap_at(tile_point("3,5"))
	check(screen().back() and screen().sheet_for == "" and screen().visible, "and Back")
	await advance(500)
	session.kitchen_events.clear()
	for i in 150: session.advance(0.05)
	var sent: Array = session.kitchen_events.get(plot, []).filter(func(e): return e.kind == "served")
	check(sent.size() >= 2 and sent.all(func(e): return e.level == 1 and e.value == 18), "the dish leaves on Yellow for $18: %s" % [sent.size()])
	await live()

	# Plates in Build leads to the same sheet; selling gives everything back.
	await tap(screen().build_pill); await tap_at(tile_point("3,5"))
	check(screen().sell_button.cost == "1,200", "Sell gives back the Plater and its Yellow plates")
	await tap(screen().plates_button)
	check(not screen().building and screen().sheet_for == "3,5", "Plates opens the sheet")
	await key(KEY_ESCAPE)
	check(screen().sheet_for == "", "Escape closes it")

	# A catch opens its ingredient everywhere.
	await tap_at(hatch_point(0))
	var eel: Control = screen().picker_buttons[screen().picker_items.find("eel")]
	check(screen().picker.visible and eel.locked and big_enough(eel), "Eel is a shape in the picker")
	check(screen().area.encloses(screen().picker.get_global_rect()), "the picker is on screen")
	await tap(eel)
	check(screen().tip_text() == "Catch it on a dive first" and state().connectors[0].item == "salmon", "it says where to get one")
	screen().back()
	app.session.command({"type": "discover_recipe", "recipe_id": "eel_roll"})
	await live()
	await tap_at(hatch_point(0))
	check(not eel.locked and eel.dot.visible, "caught, it is there with a new dot")
	await tap(eel)
	check(state().connectors[0].item == "eel" and book().new.is_empty(), "picked, and the dot is gone")
	await tap_at(hatch_point(0))
	check(not eel.dot.visible and eel.selected, "for good")
	await create_timer(0.6).timeout
	print("kitchen_plater_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
