extends SceneTree
## #103: the ticket's done-when with real touches: a stuck ruined branch cleared by
## a Bin dragged onto its end; then refusals, moving, tapping belt into it, selling.
##   python3 tools/test_native.py --script tests/kitchen_bin_native_tests.gd --visible --resolution 390x844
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

func card() -> Vector2: return screen().cards.bin.card.get_global_rect().get_center()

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
	# Salmon and tuna into one Join: a ruined branch that just stops at 3,5.
	var send := func(request: Dictionary): check(session.command(request.merged({"kitchen": plot})).ok, "set up %s" % [request])
	send.call({"type": "kitchen_machine_place", "machine": "join", "tile": "3,3", "axis": "h"})
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5"]]:
		for i in range(1, points.size()): send.call({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]})
	send.call({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	send.call({"type": "kitchen_set_inlet", "id": 1, "item": "tuna"})
	for i in 600: session.advance(0.05)
	session._state.coins = 200
	app.session = session
	app._refresh(); app._layout()
	app._enter_kitchen(plot)
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)
	check(Kitchen.loose_ends(state()) == ["3,5"] and state().plates.has("3,5"), "stuck")

	# The cards all fit in the sheet, at a full touch size.
	await tap(screen().build_pill)
	var well: Rect2 = screen().well.get_global_rect()
	var parts: Array = [screen().remove_button, screen().cards.join.card, screen().cards.bin.card]
	for i in parts.size():
		var box: Rect2 = parts[i].get_global_rect()
		check(well.encloses(box) and box.size.x * app.get_viewport_transform().get_scale().x >= 44.0, "card %d is inside the well: %s in %s" % [i, box, well])
		if i > 0: check(not box.intersects(parts[i - 1].get_global_rect()), "and clear of the one before")
	await tap_at(card())
	check(state().machines.size() == 1 and screen().tip_text() == "Drag the Bin onto the floor", "a tap only says to drag it")

	# Refused on the Join, then dropped on the stuck end.
	await slide(card(), floor_point("3,3"))
	check(screen().drag.at == "3,3" and not screen().drag.ok and screen().ghost_layer.visible, "red over the Join")
	await move(floor_point("3,5"))
	check(screen().drag.at == "3,5" and screen().drag.ok, "clear on the belt's end")
	await touch(floor_point("3,5"), false)
	check(state().machines.has("3,5") and state().machines["3,5"].id == "bin" and coins() == 120, "bought and placed")
	check(state().belts["3,5"].ins == ["N"] and Kitchen.loose_ends(state()).is_empty(), "already linked")
	check(screen().active == "3,5" and screen().sell_button.visible and not screen().turn_button.visible, "selected: Sell, no Turn")
	check(screen().remove_button.disabled, "Remove is for belt")
	await tap(screen().build_pill)
	# The guest room earns meanwhile, so what the kitchen pays is its own count.
	var seen := false
	var bumped := 0
	for i in 400:
		app.session.advance(0.05)
		await live(1)
		if not screen()._dropping.is_empty(): seen = true
		if state().plates.has("3,5"): bumped += 1
	check(seen and bumped == 0 and int(state().earned) == 0, "plates drop in, none waits there, nothing is paid")

	# Belt tapped into a Bin on bare floor.
	await tap(screen().build_pill)
	await slide(tile_point("3,5"), tile_point("3,5") + Vector2(2.0, 0.0) * screen().cell)
	check(screen().drag.from == "3,5" and screen().drag.at == "5,5", "a drag picks it up: %s" % [screen().drag])
	await touch(tile_point("5,5"), false)
	check(state().machines.has("5,5") and Kitchen.loose_ends(state()) == ["3,5"], "moved; its belt stayed as a loose end")
	await tap_at(floor_point("0,5"))
	check(screen().active == null, "let go")
	await tap_at(tile_point("3,5"))
	await tap_at(tile_point("4,5"))
	await live(2)
	check(screen().joint_layer.visible and screen()._joint_bins == {"5,5": ["W"]}, "the Bin lights up with the ramp it would get: %s" % [screen()._joint_bins])
	await tap_at(tile_point("5,5"))
	check(state().belts["5,5"].ins == ["W"] and screen().tip_text() == "Runs into the Bin", "tapped belt runs into it: %s" % screen().tip_text())
	await tap_at(tile_point("5,5"))
	check(screen().active == "5,5" and screen().current_ghosts().is_empty(), "a tap selects it; nothing leads out")
	var had := coins()
	await tap(screen().sell_button)
	check(not state().machines.has("5,5") and coins() == had + 80, "Sell pays back what it cost")

	# Too little cash.
	app.session._state.coins = 79
	await live(2)
	check(screen().cards.bin.chip.props.tone == "short", "the price goes red")
	await slide(card(), floor_point("5,1"))
	await touch(floor_point("5,1"), false)
	check(state().machines.size() == 1 and screen().tip_text() == "Not enough cash", "and it stays on its card")
	app.session._state.coins = 80
	await live(2)
	screen().cards.bin.card.grab_focus()
	var enter := InputEventKey.new(); enter.keycode = KEY_ENTER; enter.pressed = true
	Input.parse_input_event(enter); await live(3)
	check(state().machines.size() == 2 and coins() == 0, "Enter places one at the first clear spot")
	await create_timer(0.6).timeout  # let the last click sound end before quitting
	print("kitchen_bin_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
