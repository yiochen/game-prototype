extends SceneTree
## #94 review captures, in the order of design/plater-94-preview/review: a first dish, the
## reveal, the Plater's sheet, the dish log, the picker, Build, and a guest room's sales.
##   python3 tools/test_native.py --script tests/capture_kitchen_plater.gd --visible --resolution 390x844 --output review/94/phone
const Session = preload("res://scripts/session.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const LINE := "W1in,N5in,S4in,W5out,E2out"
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

func place(id: String, tile: String, axis := "") -> void: send({"type": "kitchen_machine_place", "machine": id, "tile": tile, "axis": axis})

## One dish, two doors: a junction shares it between an outlet with a Plater and one without.
func jump(topping := "salmon", before := "", after := [], level := 0) -> void:
	app.session._state.kitchens[PLOT] = Kitchen.create(LINE)
	app.session._state.coins = 1000000
	place("join", "3,2", "h")
	stroke([0, "0,1", "1,1", "1,2", "2,2"])
	stroke([1, "5,0", "5,1", "5,2", "4,2"])
	stroke(["3,2", "3,3", "3,4", "2,4", "1,4", "0,4", "0,5", 3])
	stroke(["3,4", "4,4", "5,4", "6,4", "6,3", "6,2", 4])
	if before != "": place(before, "1,1")
	for i in after.size(): place(after[i], ["2,4", "1,4"][i])
	for mid in app.session._state.kitchens[PLOT].machines:
		if app.session._state.kitchens[PLOT].machines[mid].id == "plater": app.session._state.kitchens[PLOT].machines[mid].level = level
	send({"type": "kitchen_set_inlet", "id": 0, "item": topping})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	app.session._state.coins = 648
	app._refresh()

func run_until(test: Callable) -> void:
	for i in 1200:
		app.session.advance(0.05); app._refresh()
		if test.call(): return
	printerr("never came")

func job(tile: String, at: float) -> bool:
	var machine: Dictionary = app.kitchen_ui.kitchen.machines[tile]
	return machine.work != null and app.kitchen_ui._into_work(machine) >= at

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
	jump("salmon", "", ["plater"])
	app._layout()
	app._enter_kitchen(PLOT)
	await settle(0.4)
	while app.transition.busy: await process_frame
	var ui = app.kitchen_ui
	jump("salmon", "", ["plater"])
	run_until(func(): return ui.news.visible)
	await settle(1.0)
	await capture("01-new-dish")
	ui.news.dismiss()
	run_until(func(): return job("2,4", 2.2))
	await settle(0.25)
	await capture("02-reveal")
	await settle(1.2)
	ui.open_plater("2,4")
	await settle(0.5)
	await capture("04-plater-sheet")
	session._state.coins = 2400
	send({"type": "cheat_mastery"})
	app._refresh(); await settle(0.7)
	await capture("05-can-buy")
	ui._buy_plate(1)
	await settle(0.3)
	await capture("06-bought-yellow")
	session._state.kitchens[PLOT].machines["2,4"].level = 4
	app._refresh(); await settle(1.0)
	await capture("07-black")
	ui.close_plater()
	jump("salmon", "", ["plater", "wasabi"])
	run_until(func(): return job("1,4", 1.0))
	await settle(0.2)
	await capture("08-plater-too-early")
	jump("salmon", "", ["wasabi", "plater"], 3)
	run_until(func(): return ui.news.visible)
	await settle(1.0)
	await capture("09-wasabi-then-plater")
	ui.news.dismiss()
	for i in 8: session._state.recipe_book.plated[Kitchen.balance().recipes.keys()[i]] = i % 5
	app._refresh()
	ui.open_log()
	await settle(0.5)
	await capture("10-dish-log")
	ui.close_log()
	send({"type": "discover_recipe", "recipe_id": "eel_roll"})
	app._refresh()
	ui._open_picker(0)
	await settle(0.2)
	await capture("12-inlet-picker")
	ui._close_picker()
	jump("eel", "sear", ["plater"], 2)
	run_until(func(): return ui.news.visible)
	await settle(0.2)
	await capture("13-eel-nigiri")
	ui.set_building(true); ui._scroll_shelf(999.0); ui.select("2,4")
	await settle(0.4)
	await capture("14-build")
	ui.set_building(false)
	# Plated dishes on a guest room's belt, and a sale of each kind.
	session._state.kitchens[PLOT].machines["2,4"].level = 2
	session._state.coins = 5000
	print("piped ", session.command({"type": "grid_link", "c": 2, "r": 2, "outlet": 0, "to": session.open_room()}))
	for i in 1500: session.advance(0.05)
	app._leave_kitchen()
	await settle(0.4)
	while app.transition.busy: await process_frame
	app._enter_room(session.open_room())
	await settle(0.4)
	while app.transition.busy: await process_frame
	var world = app.world
	world.sale_pops = [{"x": 1, "y": 3, "time": world.time, "price": 78, "level": 3}, {"x": 5, "y": 4, "time": world.time, "price": 3, "level": -1}, {"x": 3, "y": 5, "time": world.time, "price": 12, "level": 0}]
	await settle(0.5)
	await capture("03-sales")
	quit()
