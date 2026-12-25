extends SceneTree
## #100 review captures: the starter guest room's chutes meeting the loop at
## junctions, and a kitchen with a built line in service and in Build.
##   python3 tools/test_native.py --script tests/capture_kitchen.gd --visible --resolution 390x844 --output review/100/phone

const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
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
	session.command({"type": "room_cheat_pipe"})
	app.session = session
	app._refresh(); app._layout()
	app.grid_screen.enter_room_requested.emit("2,3")
	await settle(0.5)
	for i in 200: session.advance(0.05)
	app._refresh()
	await settle(0.6)
	await capture("01-starter-joints")
	# A kitchen on 2,2 (3 in, 2 out), the preview's showcase-style line.
	var plot := "2,2"
	session._state.grid.plots[plot] = {"state": "empty"}
	session.command({"type": "grid_build", "c": 2, "r": 2, "kind": "kitchen"})
	var K := func(x, y): return Kitchen.key(x, y)
	var draw := func(points: Array):
		for i in range(1, points.size()): session.command({"type": "kitchen_draw", "kitchen": plot, "from": points[i - 1], "to": points[i]})
	# W1in,N5in,S4in,E2out,W5out
	draw.call([0, K.call(0, 1), K.call(1, 1), K.call(2, 1), K.call(3, 1), K.call(4, 1), K.call(5, 1), K.call(6, 1), K.call(6, 2), 3])
	draw.call([1, K.call(5, 0), K.call(5, 1)])
	draw.call([2, K.call(4, 6), K.call(4, 5), K.call(3, 5), K.call(2, 5), K.call(1, 5), K.call(0, 5), 4])
	draw.call([K.call(2, 5), K.call(2, 4), K.call(2, 3)])
	for id in [0, 1, 2]: session.command({"type": "kitchen_set_inlet", "kitchen": plot, "id": id, "item": ["salmon", "tuna", "rice"][id]})
	print("kitchen built: ", session.snapshot().kitchens.has(plot))
	app._leave_room()
	await settle(0.3)
	while app.transition.busy: await process_frame
	app._enter_kitchen(plot)
	await settle(0.3)
	while app.transition.busy: await process_frame
	await settle(0.5)
	print("kitchen open: ", app.kitchen_ui.visible, " ", app.kitchen_ui.key)
	for i in 60:
		session.advance(0.05); app._refresh(); await process_frame
	await capture("02-kitchen")
	app.kitchen_ui.set_building(true)
	app.kitchen_ui.select(K.call(2, 3))
	await settle(0.8)
	await capture("03-kitchen-build")
	app.kitchen_ui.select(K.call(6, 1))
	await settle(0.5)
	await capture("04-kitchen-build-outlet")
	app.kitchen_ui.set_building(false)
	app.kitchen_ui._open_picker(0)
	await settle(0.5)
	await capture("05-kitchen-picker")
	quit(0)
