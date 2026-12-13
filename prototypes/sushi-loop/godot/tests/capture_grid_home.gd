extends SceneTree
## #88 review captures of the native grid home, set up like the approved preview's mid-game
## state: three guest rooms (one with notes, one with dropped plates), a kitchen piped into a
## room, the shore Workshop unlocked (#97), a plot under trash and an empty plot. Captures the home, a guest room's
## sheet, a locked plot's sheet, the ☰ menu, pipe linking and an entered room with ‹ Pier.
##   python3 tools/test_native.py --script tests/capture_grid_home.gd --visible --resolution 390x844 --output review/88/phone
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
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
	return result

## Open, clear and build `kind` on `key`.
func build(key: String, kind: String) -> void:
	var cell := Grid.cell(key)
	send({"type": "grid_open", "c": cell.x, "r": cell.y})
	while app.session.snapshot().grid.plots.filter(func(p): return p.key == key)[0].state == "trash":
		send({"type": "grid_clear", "c": cell.x, "r": cell.y})
	if kind != "": send({"type": "grid_build", "c": cell.x, "r": cell.y, "kind": kind})


func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.session = Session.new_session(88)
	app._refresh(); app._layout()
	send({"type": "cheat_cash", "amount": 1000000})
	for dish in Grid.CHEAT_DISHES: send({"type": "grid_cheat_make", "dish": dish})
	send({"type": "grid_unlock_workshop"})
	build("1,3", "kitchen")
	build("1,2", "guest")
	build("2,2", "kitchen")
	build("3,2", "")
	var cell := Grid.cell("2,1")
	send({"type": "grid_open", "c": cell.x, "r": cell.y})
	send({"type": "grid_link", "c": 1, "r": 3, "outlet": 0, "to": "1,2"})
	send({"type": "grid_link", "c": 2, "r": 2, "outlet": 0, "to": "2,3"})
	for key in app.session.room_keys(): send({"type": "room_cheat_fill", "room": key})
	send({"type": "room_cheat_fill_notes", "room": "2,3"})
	app.session._state.expedition.salvage = 86
	# Coins like the preview's: spend down to 12,400.
	app.session._state.coins = 12400
	app._open_grid()
	await settle(1.0)
	await capture("00-home")
	app.grid_screen._select("1,2")
	await settle(0.6)
	await capture("01-guest-sheet")
	app.grid_screen._select("2,0")
	await settle(0.6)
	await capture("02-locked-sheet")
	app.grid_screen._select("2,1")
	await settle(0.6)
	await capture("03-trash-sheet")
	app.grid_screen._select("sub")
	await settle(0.6)
	await capture("04-sub-sheet")
	app.grid_screen._select("1,3")
	await settle(0.4)
	app.grid_screen._linking = {"from": "1,3", "outlet": 0}
	app.session.command({"type": "grid_link", "c": 1, "r": 3, "outlet": 0, "to": ""})
	app._refresh()
	await settle(0.6)
	await capture("05-pipe-choice")
	app.grid_screen._linking = {}
	app.grid_screen._deselect()
	app.grid_screen._open_menu()
	await settle(0.6)
	await capture("06-menu")
	app.grid_screen._close_menu()
	app._enter_room("2,3")
	await settle(1.6)
	await capture("07-room-with-pier")
	app._leave_room()
	await settle(1.6)
	await capture("08-back-on-pier")
	app.queue_free(); app = null
	await settle(0.3)
	quit(0)
