extends SceneTree
## #86: real touches on the stand-in grid screen. The game refreshes the screen every
## frame; a refresh must not rebuild the tiles, or a press is lost mid-tap.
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

func tap(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	await touch(at, true); await touch(at, false)

func run() -> void:
	root.size = Vector2i(390, 844)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_session(86, {"starting_coins": 2000})
	app._refresh(); app._layout()
	app._open_grid()
	await frames()
	var tile: Control = app.grid_screen._tiles["2,3"]
	await frames(10)
	check(is_instance_valid(tile) and app.grid_screen._tiles["2,3"] == tile, "per-frame refresh keeps the tile buttons")
	var taps := [0]
	app.grid_screen.tapped.connect(func(): taps[0] += 1)
	await tap(tile)
	check(app.grid_screen._selected == "2,3", "a touch on a room selects it")
	check(taps[0] == 1, "a tap reports once, for the click sound")
	await tap(app.grid_screen._tiles["3,3"])
	check(app.grid_screen._selected == "3,3", "a touch on the dock plot selects it")
	var before: int = app.session.snapshot().grid.plots.filter(func(p): return p.key == "3,3")[0].pieces.size()
	var clear: Button = null
	for row in app.grid_screen._sheet.get_children():
		for child in row.get_children():
			if child is Button and str(child.text).begins_with("Clear one"): clear = child
	check(clear != null, "the sheet offers Clear one")
	if clear != null: await tap(clear)
	var after: int = app.session.snapshot().grid.plots.filter(func(p): return p.key == "3,3")[0].pieces.size()
	check(after == before - 1, "a touch on Clear one clears a piece")
	await tap(app.grid_screen._back)
	check(not app.grid_screen.visible, "Back closes the grid")
	tile = null; clear = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("grid screen native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
