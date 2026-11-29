extends SceneTree
## #86 review captures of the plain stand-in grid screen and the floating DEV menu: the start, the dock
## cleared, a refused open (variety), a kitchen piped into the start room, and
## link mode. Drives the real buttons' commands through the game.
##   python3 tools/test_native.py --script tests/capture_grid.gd --visible --resolution 390x844 --output review/86/phone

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

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.session = Session.new_session(86, {"starting_coins": 2000})
	app._refresh(); app._layout()
	await settle(0.4)
	await capture("00-restaurant-dev-handle")
	app.cheat_menu.open()
	await settle(0.3)
	await capture("01-restaurant-dev-menu")
	app.cheat_menu.close()
	app._open_grid()
	await settle(0.3)
	await capture("02-start")
	for i in 4: send({"type": "grid_clear", "c": 3, "r": 3})
	send({"type": "grid_open", "c": 2, "r": 2})
	while app.session.snapshot().grid.plots[12].state == "trash": send({"type": "grid_clear", "c": 2, "r": 2})
	send({"type": "grid_build", "c": 2, "r": 2, "kind": "kitchen"})
	app.grid_screen._tap("1,3")
	send({"type": "grid_open", "c": 1, "r": 3})
	await settle(0.3)
	await capture("03-dock-kitchen-variety-refused")
	app.grid_screen._tap("1,3")
	app.grid_screen._tap("2,2")
	send({"type": "grid_link", "c": 2, "r": 2, "outlet": 0, "to": "2,3"})
	await settle(0.3)
	await capture("04-kitchen-piped")
	app.cheat_menu.open()
	await settle(0.3)
	await capture("05-grid-dev-menu")
	app.cheat_menu.close()
	send({"type": "grid_cheat_serve", "dish": "nigiri"})
	app.grid_screen._start_link("2,2", 1)
	await settle(0.3)
	await capture("06-link-mode")
	quit()
