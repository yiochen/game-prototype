extends SceneTree
## #103 review captures: a ruined branch running into a Bin beside a served line,
## a plate dropping in, the stuck branch, and a Bin dragged, refused, selected and joined.
##   python3 tools/test_native.py --script tests/capture_kitchen_bin.gd --visible --resolution 390x844 --output review/103/phone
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

func place(tile: String, id := "join") -> void: send({"type": "kitchen_machine_place", "machine": id, "tile": tile, "axis": "h" if id == "join" else "o"})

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
	# W1in,N5in,S4in,E2out,W5out: nigiri splits; half is served out of the west door,
	# half meets egg in a second Join and is ruined.
	place("3,2")
	place("4,4")
	stroke([0, "0,1", "1,1", "1,2", "2,2"])
	stroke([1, "5,0", "5,1", "4,1", "4,2"])
	stroke(["3,2", "3,3", "3,4"])
	stroke(["3,3", "2,3", "1,3", "1,4", "0,4", "0,5", 4])
	stroke([2, "4,6", "5,6", "6,6", "6,5", "6,4", "5,4"])
	stroke(["4,4", "4,5", "3,5", "2,5"])
	send({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	send({"type": "kitchen_set_inlet", "id": 2, "item": "egg"})
	app._refresh(); app._layout()
	app._enter_kitchen(PLOT)
	await settle(0.4)
	while app.transition.busy: await process_frame
	var line := func(): return session._state.kitchens[PLOT]
	for i in 900: app.session.advance(0.05)
	app._refresh()
	await settle(2.5)
	await capture("01-stuck")
	var ui = app.kitchen_ui
	ui.set_building(true)
	await settle(0.6)
	await capture("02-build-sheet")
	ui._begin_drag("bin", "", "o")
	ui._aim(ui.base(4, 4))
	await settle(0.3)
	await capture("03-in-the-way")
	ui._aim(ui.base(2, 5))
	await settle(0.3)
	await capture("04-drag-in")
	ui._drop()
	await settle(1.3)
	await capture("05-selected")
	ui.set_building(false)
	await settle(0.5)
	var into := func(from: float):
		for i in 400:
			app.session.advance(0.05); app._refresh()
			if ui._dropping.any(func(d): return ui._dropping_for(d) >= from and ui._dropping_for(d) < from + 0.06): return
	into.call(0.25); await settle(0.1); await capture("06-over-the-rim")
	into.call(0.6); await settle(0.1); await capture("07-dropping")
	into.call(0.8); await settle(0.1); await capture("08-bump")
	# A Bin on bare floor, belt about to run into it.
	send({"type": "kitchen_machine_move", "tile": "2,5", "to": "1,5", "axis": "o"})
	ui.set_building(true)
	ui.select("2,5")
	await settle(0.6)
	await capture("09-belt-into-bin")
	# Four belts end beside one Bin; the south one only stops there.
	app.session._state.kitchens[PLOT].machines.clear()
	var line2: Dictionary = app.session._state.kitchens[PLOT]
	line2.belts.clear(); line2.plates.clear()
	place("3,3", "bin")
	stroke([0, "0,1", "0,2", "0,3", "1,3", "2,3", "3,3"])
	stroke([1, "5,0", "4,0", "3,0", "3,1", "3,2", "3,3"])
	stroke([2, "4,6", "5,6", "5,5", "5,4", "5,3", "4,3", "3,3"])
	stroke(["4,6", "3,6", "3,5", "3,4"])
	ui.set_building(false)
	for i in 300: app.session.advance(0.05)
	app._refresh()
	await settle(0.8)
	await capture("10-connected-and-not")
	quit(0)
