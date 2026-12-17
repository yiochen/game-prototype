extends SceneTree
## #108/#109 review captures: every seat kind placed round the loop, guests in a
## glass room and a booth, a guest in the bird cage, the selected glass room's
## reach and entrance overlay with a blocked side, the rails opened under chairs,
## a palette drag ghost, and the palette's seat cards.
##   python3 tools/test_native.py --script tests/capture_seats.gd --visible --resolution 390x844 --output review/109/phone

const Session = preload("res://scripts/session.gd")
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
	if not result.get("ok", false): printerr("refused %s: %s" % [request, result])
	app._refresh()
	return result

func run_room(seconds: float) -> void:
	for i in int(seconds * 20.0): app.session.advance(0.05)
	app._refresh()

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	var session := Session.new_session(109)
	session._state.coins = 100000
	for seat in session._objects().filter(func(o): return o.kind == "seat"): session.command({"type": "editor_remove", "id": seat.id})
	app.session = session
	app._refresh(); app._layout()
	app.grid_screen.enter_room_requested.emit("2,3")
	await settle(0.4)
	var glass := send({"type": "editor_place", "inventory_id": "glass-room", "x": 1, "y": 4, "facing": "south"})
	send({"type": "editor_place", "inventory_id": "bird-cage", "x": 4, "y": 4, "facing": "south"})
	send({"type": "editor_place", "inventory_id": "stool-plain", "x": 5, "y": 4, "facing": "south"})
	send({"type": "editor_place", "inventory_id": "booth", "x": 1, "y": 8, "facing": "south"})
	send({"type": "editor_place", "inventory_id": "stool-plain", "x": 5, "y": 8, "facing": "north"})
	send({"type": "editor_select", "id": null})
	run_room(70.0)
	await settle(1.5)
	await capture("01-seats-in-service")
	run_room(25.0)
	await settle(0.5)
	await capture("02-later")
	# The glass room selected, its left side blocked by a crate.
	send({"type": "editor_place", "inventory_id": "crate-wood", "x": 0, "y": 4, "facing": "south"})
	send({"type": "editor_select", "id": glass.id})
	await settle(0.5)
	await capture("03-glass-room-selected")
	send({"type": "editor_select", "id": null})
	send({"type": "set_mode", "mode": "edit"})
	await settle(0.5)
	await capture("04-palette")
	# A bird cage dragged under the loop: it turns to face the belt.
	var spot: Dictionary = session.best_placement("bird-cage", Vector2i(4, 8))
	var piece := {"kind": "seat", "inventory_id": "bird-cage", "x": spot.x, "y": spot.y, "facing": spot.facing}
	app.world.editor_preview = {"x": spot.x, "y": spot.y, "valid": session._editor_cell_rejection(piece).is_empty(), "source": {"id": "bird-cage", "kind": "seat"}, "facing": spot.facing, "piece": piece, "seat": session.seat_preview(piece)}
	app.world.queue_redraw()
	await settle(0.5)
	await capture("05-drag-ghost")
	quit(0)
