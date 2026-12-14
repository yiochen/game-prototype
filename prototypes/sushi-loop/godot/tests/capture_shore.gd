extends SceneTree
## #97 review captures of the shore on the native grid home: a new game with the Workshop
## lights-off and the submarine submerged, the locked Workshop's sheet, the unlock (lights on,
## then the submarine surfacing), the lit Workshop's sheet, Expedition charged, and after a
## quick trip the charge bar in the sheet and the tag under the submarine.
##   python3 tools/test_native.py --script tests/capture_shore.gd --visible --resolution 390x844 --output review/97/phone
const Session = preload("res://scripts/session.gd")
var app
var destination := ""

func _initialize() -> void: call_deferred("run")

func settle(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		app._refresh(); await process_frame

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
	app.session = Session.new_session(97)
	app._refresh(); app._layout()
	app._open_grid()
	await settle(1.0)
	await capture("00-new-game")
	app.grid_screen.select_key("workshop")
	await settle(0.6)
	await capture("01-workshop-locked-sheet")
	var unlock = app.grid_screen.sheet_button("Unlock for 100")
	unlock.pressed.emit()
	unlock = null
	await settle(0.55)
	await capture("02-unlock-lights")
	await settle(1.1)
	await capture("03-unlock-surfacing")
	await settle(1.6)
	await capture("04-open")
	app.grid_screen.select_key("workshop")
	await settle(0.6)
	await capture("05-workshop-open-sheet")
	app.grid_screen.select_key("sub")
	await settle(0.6)
	await capture("06-expedition-charged")
	app.grid_screen._trip(Vector2(200, 400))
	await settle(1.2)
	await capture("07-expedition-charging")
	app.grid_screen.back()
	await settle(0.6)
	await capture("08-charging-tag")
	app.queue_free(); app = null
	await process_frame
	quit(0)
