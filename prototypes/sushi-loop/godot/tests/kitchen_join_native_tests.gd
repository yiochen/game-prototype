extends SceneTree
## #101: the ticket's done-when with real touches: a nigiri line with two inlets
## and one Join. Drag the Join from its card, tap belt into both ends and out of
## the middle, serve nigiri; then select, turn, move and sell; refusals; a ruined
## mix says so.
##   python3 tools/test_native.py --script tests/kitchen_join_native_tests.gd --visible --resolution 390x844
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

func card() -> Vector2: return screen().cards.join.card.get_global_rect().get_center()

func pick(id: int, item: String) -> void:
	await tap_at(hatch_point(id))
	await tap(screen().picker_buttons[screen().picker_items.find(item)])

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
	session._state.coins = 450
	app.session = session
	app._refresh(); app._layout()
	app._enter_kitchen(plot)
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)

	# The card: a tap says to drag; dragging places it and pays.
	await tap(screen().build_pill)
	check(screen().building and screen().cards.join.card.is_visible_in_tree(), "Build shows the Join's card")
	check(screen().cards.join.card.size.x * app.get_viewport_transform().get_scale().x >= 44.0, "a full-size target")
	await tap_at(card())
	check(state().machines.is_empty() and screen().tip_text() == "Drag the Join onto the floor", "a tap only says to drag it")
	await slide(card(), card() - Vector2(0, 40))
	check(screen().lift_layer.visible and not screen().ghost_layer.visible, "it lifts off the card")
	await touch(card() - Vector2(0, 40), false)
	check(state().machines.is_empty() and coins() == 450 and screen().drag.is_empty() and not screen().lift_layer.visible, "dropped off the floor, nothing changes")
	await slide(card(), floor_point("3,3"))
	check(screen().ghost_layer.visible and screen().drag.at == "3,3" and screen().drag.ok, "over the floor it shows where it would stand")
	await touch(floor_point("3,3"), false)
	check(state().machines.has("3,3") and coins() == 250, "dropped on the floor it is bought and placed")
	check(screen().active == "3,3" and screen().turn_button.visible and screen().sell_button.visible, "and selected, with Turn and Sell")
	check(screen().remove_button.disabled, "Remove is for belt")

	# Belt out of the middle, then into both ends, by taps.
	for k in ["3,4", "3,5", "2,5", "2,6"]:
		await tap_at(tile_point(k))
		check(screen().active == k, "belt on %s" % k)
	await tap_at(hatch_point(2))
	check(screen().tip_text() == "Runs into the outlet", "into the outlet")
	await tap_at(tile_point("0,2"))
	await tap_at(tile_point("1,2"))
	await tap_at(tile_point("2,2"))
	await tap_at(tile_point("2,3"))
	check(state().belts["2,3"].ins == ["N"] and screen().tip_text() == "Runs into the Join", "the west end takes belt from the north")
	await tap_at(tile_point("4,0"))
	for k in ["4,1", "4,2", "4,3"]: await tap_at(tile_point(k))
	check(state().belts["4,3"].ins == ["N"], "and the east end")
	check(Kitchen.loose_ends(state()).is_empty(), "the whole line runs: %s" % [Kitchen.loose_ends(state())])
	await tap(screen().build_pill)
	await pick(0, "salmon")
	await pick(1, "rice")
	for i in 600: app.session.advance(0.05)
	await live(3)
	check(int(state().served) > 0 and int(state().ruined) == 0 and int(app.session.snapshot().pipes.mastery) == int(state().served), "two inlets and one Join send nigiri (%d)" % int(state().served))

	# The cover waits up in its ring and comes down over the work.
	var highest := 0.0
	var lowest := 1.0
	for i in 60:
		app.session.advance(0.05)
		app._refresh()
		var up: float = screen()._cover_at(screen().kitchen, "3,3").y
		highest = maxf(highest, up); lowest = minf(lowest, up)
	check(highest > 0.25 and lowest < 0.05, "the cover drops and lifts: %.2f to %.2f" % [lowest, highest])

	# Move by dragging, unselected; the belt stays and the plates wait.
	await tap(screen().build_pill)
	await slide(tile_point("3,3"), tile_point("3,3") + Vector2(2.0, 2.0) * screen().cell)
	check(screen().drag.from == "3,3" and screen().drag.at == "5,5", "a drag picks it up without selecting first: %s" % [screen().drag])
	await touch(tile_point("3,3") + Vector2(2.0, 2.0) * screen().cell, false)
	check(state().machines.keys() == ["5,5"] and state().belts.has("3,3"), "it moved; its belt stayed")
	check(Kitchen.loose_ends(state()).has("2,3"), "leaving loose ends")
	await slide(tile_point("5,5"), tile_point("5,5") + Vector2(-2.0, -2.0) * screen().cell)
	check(screen().drag.at == "3,3", "on its way back")
	await touch(tile_point("3,3"), false, true)
	check(state().machines.has("5,5") and screen().drag.is_empty(), "an interrupted drag leaves it where it was")

	# Another machine is the only thing in the way.
	app.session._state.coins = 450
	await live(2)
	await slide(card(), floor_point("5,3"))
	await move(floor_point("4,5"))
	check(not screen().drag.ok and screen().ghost_layer.visible, "red over another machine")
	await touch(floor_point("4,5"), false)
	check(state().machines.size() == 1 and coins() == 450 and screen().tip_text() == "Another machine is in the way", "and refused")

	# Turn, then sell.
	await tap_at(tile_point("5,5"))
	check(screen().active == "5,5", "a tap on any of its tiles selects it")
	await tap(screen().turn_button)
	check(state().machines["5,5"].axis == "v", "Turn")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await live(2)
	check(screen().active == null and screen().building, "Back drops the selection first")
	await tap_at(tile_point("5,6"))
	check(screen().active == "5,5", "its end selects it too")
	await tap(screen().sell_button)
	check(state().machines.is_empty() and coins() == 650 and screen().active == null, "Sell pays back what it cost")

	# Too little cash; then a mix no dish has.
	app.session._state.coins = 150
	await live(2)
	check(screen().cards.join.chip.props.tone == "short", "the price goes red")
	await slide(card(), floor_point("3,3"))
	await touch(floor_point("3,3"), false)
	check(state().machines.is_empty() and screen().tip_text() == "Not enough cash", "and it stays on its card")
	app.session._state.coins = 200
	await live(2)
	await slide(card(), floor_point("3,3"))
	await touch(floor_point("3,3"), false)
	check(state().machines.has("3,3") and coins() == 0 and state().belts["2,3"].ins == ["N"], "back on its old belt")
	await tap(screen().build_pill)
	await pick(1, "tuna")
	var said := ""
	for i in 1200:
		app.session.advance(0.05)
		app._refresh()
		if screen().tip_text().begins_with("Ruined"): said = screen().tip_text(); break
	check(said == "Ruined: no dish has Salmon + Tuna", "a ruined mix is named: %s" % said)
	print("kitchen_join_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
