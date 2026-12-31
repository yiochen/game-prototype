extends SceneTree
## #96 review captures, in the order of design/rush-96-preview/review.
##   python3 tools/test_native.py --script tests/capture_kitchen_rush.gd --visible --resolution 390x844 --output review/96/phone
const Session = preload("res://scripts/session.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Rush = preload("res://scripts/features/rush.gd")
const Help = preload("res://tests/pipes_helper.gd")
const COOK := "2,2"
const START := "2,3"
const OTHER := "1,2"
var app
var destination := ""

func _initialize() -> void: call_deferred("run")

## Real time passes and the rooms run with it.
func play(seconds: float) -> void:
	var last := Time.get_ticks_msec()
	var end := last + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		var now := Time.get_ticks_msec()
		app.session.advance((now - last) / 1000.0, 6)
		last = now
		app._refresh()

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(destination.path_join(name + ".png"))
	print("captured " + name)

func rush() -> Dictionary: return Rush.of(app.session._state.kitchens[COOK])

func moved() -> void:
	await process_frame
	while app.transition.busy: await process_frame
	await play(0.4)

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	var s := Session.new_session(96)
	Help.build(s, COOK, "kitchen"); Help.build(s, OTHER, "guest")
	s._state.kitchens[COOK] = Kitchen.create("W2in,N4in,E4in,S2out", {0: "salmon", 1: "rice"})
	for placed in [["join", "3,3", "h"], ["plater", "3,5", ""]]: s.command({"type": "kitchen_machine_place", "kitchen": COOK, "machine": placed[0], "tile": placed[1], "axis": placed[2]})
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5", "2,5", "2,6", 3]]:
		for i in range(1, points.size()): s.command({"type": "kitchen_draw", "kitchen": COOK, "from": points[i - 1], "to": points[i]})
	s._state.recipe_book.plated["rice+salmon"] = 0
	Help.link(s, COOK, 0, START)
	s._state.coins = 1290
	var dishes := int(Rush.balance().dishes)
	for i in 800: s.advance(0.05)
	app.session = s
	app._refresh(); app._layout(); app._open_grid()
	await moved()
	rush().energy = dishes - 6
	app._enter_kitchen(COOK)
	await moved()
	var ui = app.kitchen_ui
	while ui._sparks.is_empty(): await play(0.03)
	await play(0.3)
	await capture("01-filling")
	await play(1.0)
	rush().energy = dishes
	await play(1.2)
	await capture("02-ready")
	ui.rush.button.pressed.emit()
	await play(0.45)
	await capture("03-start")
	await play(2.5)
	await capture("04-rush")
	app._leave_kitchen()
	await moved()
	await play(0.6)
	await capture("05-rush-from-pier")
	rush().left = 0.0
	rush().energy = 14
	await play(0.5)
	await capture("06-sheet-charging")
	rush().energy = dishes
	await play(0.7)
	await capture("07-sheet-ready")
	app.grid_screen._deselect()
	await play(0.6)
	await capture("08-bubble")
	quit(0)
