extends SceneTree
## #104-#106 review captures: each station's dish running and its tool at work, the
## ruined orders, every way round, the scrolling build sheet, and a Press dragged,
## refused and selected.
##   python3 tools/test_native.py --script tests/capture_kitchen_stations.gd --visible --resolution 390x844 --output review/104/phone
const Session = preload("res://scripts/session.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const LINE := "W2in,N4in,E5in,S2out"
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

func empty() -> void:
	app.session._state.kitchens[PLOT] = Kitchen.create(LINE)
	app.session._state.coins = 1000000
	if app.kitchen_ui.visible: app.kitchen_ui._tip_seconds = 0.0; app.kitchen_ui.tip.hide()

func dish(topping: String, before := "", after := []) -> void:
	empty()
	place("join", "3,3", "h")
	stroke([0, "0,2", "1,2", "2,2", "2,3"])
	stroke([1, "4,0", "4,1", "4,2", "4,3"])
	stroke(["3,3", "3,4", "3,5", "2,5", "2,6", 3])
	if before != "": place(before, "1,2")
	for i in after.size(): place(after[i], ["3,5", "2,5"][i])
	send({"type": "kitchen_set_inlet", "id": 0, "item": topping})
	send({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	for i in 400: app.session.advance(0.05)
	app.session._state.coins = 4000
	app._refresh()
	app.kitchen_ui._rises.clear()

## Runs until a station is `at` ticks into a job.
func work(tile: String, at: float) -> void:
	for i in 400:
		app.session.advance(0.05); app._refresh()
		var machine: Dictionary = app.kitchen_ui.kitchen.machines[tile]
		if machine.work != null and absf(app.kitchen_ui._into_work(machine) - at) < 0.07: break
	await settle(0.15)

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
	dish("salmon", "sear")
	app._layout()
	app._enter_kitchen(PLOT)
	await settle(0.4)
	while app.transition.busy: await process_frame
	var ui = app.kitchen_ui
	await settle(2.5)
	await work("1,2", 1.8); await capture("01-seared-nigiri")
	dish("salmon", "", ["wasabi"]); await work("3,5", 1.8); await capture("02-wasabi-nigiri")
	dish("egg", "", ["roe"]); await work("3,5", 1.7); await capture("03-roe-tamago")
	dish("tuna", "", ["press"]); await work("3,5", 1.7); await capture("04-pressed-tuna-down")
	await work("3,5", 0.3); await capture("05-pressed-tuna-up")
	dish("salmon", "", ["sear"]); await work("3,5", 2.3); await capture("06-ruined-sear-late")
	dish("salmon", "", ["wasabi", "roe"]); await work("2,5", 2.4); await capture("07-ruined-two-add-ons")
	empty()
	var ids := ["sear", "roe"]
	for i in 2:
		var c := 1 + i * 3
		place(ids[i], "%d,1" % c, "N"); place(ids[i], "%d,2" % c, "S"); place(ids[i], "%d,5" % c, "E"); place(ids[i], "%d,6" % (c + 1), "W")
	app._refresh(); await settle(0.3); await capture("08-ways-sear-roe")
	empty()
	for spot in [["ES", "0,0"], ["SW", "4,0"], ["WN", "4,5"], ["NE", "0,5"]]: place("press", spot[1], spot[0])
	app._refresh(); await settle(0.3); await capture("09-ways-press")
	dish("tuna")
	ui.set_building(true)
	await settle(0.6); await capture("10-build-sheet")
	ui._scroll_shelf(9999.0)
	await settle(0.1); await capture("11-build-sheet-end")
	ui._begin_drag("press", "", "ES")
	ui._aim(ui.base(3, 5)); await settle(0.3); await capture("12-drag-press")
	ui._aim(ui.base(3, 3)); await settle(0.3); await capture("13-in-the-way")
	ui._aim(ui.base(3, 5)); ui._drop(); await settle(1.3); await capture("14-selected")
	ui._begin_drag("sear", "", "E"); ui.lift_layer.show(); ui.lift_layer.position = ui.base(4, 8)
	await settle(0.2); await capture("15-lifted")
	quit(0)
