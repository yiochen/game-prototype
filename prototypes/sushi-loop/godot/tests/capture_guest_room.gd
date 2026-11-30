extends SceneTree
## #89 review captures: a new game opens on the grid, the room earning, guests\n## walking in from and out to the street, Edit
## without belts or People, notes at the cap, a piped room dropping plates.
##   python3 tools/test_native.py --script tests/capture_guest_room.gd --visible --resolution 390x844 --output review/89/phone

const Session = preload("res://scripts/session.gd")
const Cheats = preload("res://scripts/cheats.gd")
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

func send(request: Dictionary) -> Dictionary:
	var result: Dictionary = app.session.command(request)
	app._refresh()
	app.grid_screen.refresh(app.session.snapshot())
	app.grid_screen.result(result)
	return result

func run_room(seconds: float) -> void:
	for i in int(seconds * 4.0): app.session.advance(0.25)
	app._refresh()

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.session = Session.new_room_session(89)
	run_room(30.0)
	app._refresh(); app._layout()
	app._open_grid()
	app.grid_screen._tap("2,3")
	await settle(0.4)
	await capture("00-grid-room-tile")
	app.grid_screen.enter_room_requested.emit()
	await settle(0.4)
	await capture("01-room")
	# A guest halfway in from the street, and one walking back out to it.
	for direction in ["enter", "exit"]:
		for i in 2400:
			app.session.advance(0.05)
			var walking: Array = app.session._customers().filter(func(c): return c.get("street_walk", {}).get("direction") == direction and float(c.street_walk.distance) > (0.7 if direction == "enter" else 1.2))
			if not walking.is_empty(): break
		app._refresh()
		await settle(0.2)
		await capture("01-street-%s" % direction)
	run_room(60.0)
	await settle(0.4)
	await capture("02-room-after-a-minute")
	send({"type": "set_mode", "mode": "edit"})
	await settle(0.4)
	await capture("03-edit")
	send({"type": "set_mode", "mode": "live"})
	send({"type": "room_cheat_fill_notes"})
	await settle(0.3)
	await capture("04-notes-full")
	send({"type": "room_cheat_pipe"})
	run_room(20.0)
	app._open_grid()
	app.grid_screen._tap("2,3")
	await settle(0.4)
	await capture("05-grid-piped-drops")
	quit()
