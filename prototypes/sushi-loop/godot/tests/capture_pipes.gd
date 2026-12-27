extends SceneTree
## #93 review captures: the pier with a kitchen piped into two chained guest rooms, link
## mode, a room losing plates, the menu, and the outlet tags inside a kitchen and a room.
##   python3 tools/test_native.py --script tests/capture_pipes.gd --visible --resolution 390x844 --output review/93/phone
const Session = preload("res://scripts/session.gd")
const Help = preload("res://tests/pipes_helper.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const COOK := "2,2"
const COOK_2 := "1,3"
const START := "2,3"
const NEXT := "1,2"
const FAR := "3,2"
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

func moved() -> void:
	await settle(0.3)
	while app.transition.busy: await process_frame
	await settle(0.4)

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	var s := Session.new_session(93)
	app.session = s
	app._refresh(); app._layout()
	Help.build(s, COOK, "kitchen")
	Help.build(s, NEXT, "guest")
	Help.build(s, FAR, "guest")
	app._open_grid()
	await settle(0.6)
	await capture("01-no-pipe-yet")
	app.grid_screen._select(COOK)
	await settle(0.5)
	await capture("02-kitchen-sheet")
	app.grid_screen.start_link(COOK, 0)
	await settle(0.5)
	await capture("03-link-mode")
	app.grid_screen._link_to(START)
	await settle(0.3)
	await capture("04-laying")
	print("lines ", Help.line(s, COOK, 0, 3, "salmon"), " ", Help.line(s, COOK, 2, 4, "tuna"))
	print(Help.link(s, COOK, 1, NEXT))
	print("outlet ", Help.open_outlet(s, START), " ", Help.link(s, START, 0, FAR))
	for key in s.room_keys(): s.command({"type": "room_cheat_fill", "room": key})
	for i in 2400: s.advance(0.05)
	s._state.coins = 1240
	app._refresh()
	app.grid_screen._deselect()
	app.simulation_enabled = true
	await settle(1.5)
	await capture("05-running")
	for i in 400:
		if not s.pipe_events.is_empty() or not app.grid_screen._art._falls.is_empty(): break
		await process_frame
	await settle(0.25)
	await capture("06-plate-lost")
	app.grid_screen._select(START)
	await settle(0.6)
	await capture("07-room-sheet")
	app.grid_screen.start_link(START, 0)
	await settle(0.5)
	await capture("08-change")
	s._state.coins = 10
	app._refresh()
	app.grid_screen.start_link(COOK, 0)
	await settle(0.5)
	await capture("09-short-of-cash")
	app.grid_screen._end_link(); app.grid_screen._deselect(); app.grid_screen._open_menu()
	await settle(0.5)
	await capture("10-menu")
	app.grid_screen._close_menu()
	app._enter_kitchen(COOK)
	await moved()
	await capture("11-in-kitchen")
	app._leave_kitchen(1)
	await moved()
	await capture("12-link-from-kitchen")
	app.grid_screen._end_link()
	app._enter_room(START)
	await moved()
	await settle(1.5)
	await capture("13-in-room")
	# A guest asking for a kitchen's dish.
	for c in s._customers():
		if c.phase in ["waiting", "eating"]:
			c.phase = "waiting"; c.preference_phase = "active"; c.preference_phase_elapsed = 1.5
			c.preferred_recipe_id = "rice+salmon"; c.meal_dish = null
	app.simulation_enabled = false
	app._refresh()
	await capture("14-asking")
	app.queue_free(); app = null
	await settle(0.3)
	quit(0)
