extends SceneTree
## #101 review captures: a nigiri line with one Join, ruined plates, the build
## sheet, and a Join dragged in, selected, turned and refused.
##   python3 tools/test_native.py --script tests/capture_kitchen_join.gd --visible --resolution 390x844 --output review/101/phone
const Session = preload("res://scripts/session.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const PLOT := "2,2"
var app
var destination := ""

func _initialize() -> void: call_deferred("run")

func settle(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(destination.path_join(name + ".png"))
	print("captured " + name)

func send(request: Dictionary) -> void:
	var result: Dictionary = app.session.command(request.merged({"kitchen": PLOT}))
	if not result.ok: printerr("refused: ", request, " ", result)

func stroke(points: Array) -> void:
	for i in range(1, points.size()): send({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]})

func place(tile: String) -> void: send({"type": "kitchen_machine_place", "machine": "join", "tile": tile, "axis": "h"})

func run_until(done: Callable) -> void:
	for i in 2000:
		if done.call(): break
		app.session.advance(0.05)
	app._refresh()

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	var session := Session.new_session(100)
	session._state.coins = 100000
	app.session = session
	session._state.grid.plots[PLOT] = {"state": "empty"}
	session.command({"type": "grid_build", "c": 2, "r": 2, "kind": "kitchen"})
	session._state.coins = 1200
	# W1in,N5in,S4in,E2out,W5out: salmon and rice into one Join, out of the west door.
	place("3,3")
	stroke([0, "0,1", "1,1", "2,1", "2,2", "2,3"])
	stroke([1, "5,0", "5,1", "4,1", "4,2", "4,3"])
	stroke(["3,3", "3,4", "3,5", "2,5", "1,5", "0,5", 4])
	send({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	app._refresh(); app._layout()
	app._enter_kitchen(PLOT)
	await settle(0.4)
	while app.transition.busy: await process_frame
	var line := func(): return session._state.kitchens[PLOT]
	run_until(func(): return int(line.call().served) >= 3 and line.call().machines["3,3"].work != null and int(line.call().machines["3,3"].work.left) == 3 and int(line.call().steps) == 4)
	await settle(0.3)
	await capture("01-nigiri-line")
	run_until(func(): return line.call().machines["3,3"].work != null and int(line.call().machines["3,3"].work.left) == 1)
	await settle(0.1)
	await capture("02-join-working")
	app.kitchen_ui.set_building(true)
	await settle(0.6)
	await capture("03-build-sheet")
	app.kitchen_ui.select("3,3")
	await settle(0.4)
	await capture("04-selected")
	app.kitchen_ui._begin_drag("join", "", "h")
	app.kitchen_ui._aim(app.kitchen_ui.base(5, 5))
	await settle(0.4)
	await capture("05-drag-in")
	app.kitchen_ui._aim(app.kitchen_ui.base(4, 4))
	app.kitchen_ui._aim(app.kitchen_ui.base(4, 3))
	await settle(0.4)
	await capture("06-in-the-way")
	app.kitchen_ui._end_drag()
	app.kitchen_ui.select("3,3")
	app.kitchen_ui.turn_active()
	await settle(0.4)
	await capture("07-turned")
	app.kitchen_ui.turn_active()
	app.kitchen_ui.set_building(false)
	# The line again, tuna for the rice: every plate is ruined.
	stroke(["2,2", "2,3"])
	stroke(["4,2", "4,3"])
	stroke(["3,3", "3,4", "3,5"])
	send({"type": "kitchen_set_inlet", "id": 1, "item": "tuna"})
	run_until(func(): return int(line.call().ruined) >= 4 and line.call().plates.has("2,5"))
	await settle(0.4)
	await capture("08-ruined")
	quit(0)
