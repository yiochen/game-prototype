extends SceneTree
## #87 review captures: several guest rooms earning on the grid, another room's
## sheet, entering it, and the DEV away report after a credit and its Check.
##   python3 tools/test_native.py --script tests/capture_rooms.gd --visible --resolution 390x844 --output review/87/phone
const Session = preload("res://scripts/session.gd")
const Cheats = preload("res://scripts/cheats.gd")
const Rooms = preload("res://tests/rooms_helper.gd")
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
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	app.store = preload("res://scripts/save_store.gd").new("user://capture-rooms")
	app.save_blocked = false
	if app.recovery != null: app.recovery.queue_free(); app.recovery = null
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.session = Session.new_room_session(87)
	Rooms.build(app.session, 3, true)
	for i in 1440: app.session.advance(0.25)
	app.session.command({"type": "room_cheat_fill_notes", "room": "1,3"})
	app._refresh(); app._layout()
	app._open_grid()
	await settle(0.4)
	await capture("00-grid-three-rooms")
	app.grid_screen._tap("1,3")
	await settle(0.4)
	await capture("01-other-room-sheet")
	app._enter_room("1,3")
	app.simulation_enabled = true
	await settle(1.5)
	await capture("02-entered-room")
	app.simulation_enabled = false
	app._begin_away_settling("credit", 1800.0)
	while not app.away_settling.is_empty(): await process_frame
	await settle(0.3)
	await capture("03-away-credit")
	app._start_away_check()
	while not app.away_check.is_empty(): await process_frame
	app.cheat_menu.open()
	await settle(0.4)
	await capture("04-dev-away-report")
	print("report ", app._away_report_text())
	app.queue_free(); app = null
	await settle(0.3)
	quit(0)
