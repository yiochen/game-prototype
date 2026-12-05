extends SceneTree
## #87: real touches on the grid with several guest rooms. Every guest room
## tile shows its cash a minute and total, and its sheet enters or collects
## that room. Numbers change every frame; the buttons must survive it.
const Session = preload("res://scripts/session.gd")
const Rooms = preload("res://tests/rooms_helper.gd")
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

func sheet_button(prefix: String) -> Button:
	for row in app.grid_screen._sheet.get_children():
		for child in row.get_children():
			if child is Button and str(child.text).begins_with(prefix): return child
	return null

func run() -> void:
	root.size = Vector2i(390, 844)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_room_session(87)
	Rooms.build(app.session, 2, true)
	for i in 480: app.session.advance(0.25)
	var start: String = app.session.open_room()
	var other: String = app.session.room_keys().filter(func(key): return key != start)[0]
	app.session.command({"type": "room_cheat_fill_notes", "room": other})
	app._refresh(); app._layout()
	app._open_grid()
	await frames(5)
	var rooms: Dictionary = app.session.snapshot().rooms
	for key in [start, other]:
		var text: String = app.grid_screen._tiles[key].text
		check(text.contains("$%d/min · $%d" % [int(rooms[key].per_minute), int(rooms[key].total)]), "tile %s shows cash a minute and total: %s" % [key, text.replace("\n", " | ")])
	check(int(rooms[other].total) > 0, "the room off screen earned: $%d" % int(rooms[other].total))
	await tap(app.grid_screen._tiles[other])
	check(app.grid_screen._selected == other, "a touch selects the other room")
	var collect := sheet_button("Collect $")
	var enter := sheet_button("Enter room")
	check(collect != null and not collect.disabled and enter != null, "its sheet offers Collect and Enter room")
	check(sheet_button("Demolish") != null, "a room that is not open can be demolished")
	# The numbers move on while the sheet is open: labels update, buttons stay.
	for i in 40: app.session.advance(0.25)
	for i in 5:
		app.grid_screen.refresh(app.session.snapshot())
		await process_frame
	check(is_instance_valid(collect) and sheet_button("Collect $") == collect, "a refresh with new numbers keeps the sheet's buttons")
	var tile: Button = app.grid_screen._tiles[other]
	var now: Dictionary = app.session.snapshot().rooms[other]
	check(tile.text.contains("$%d/min · $%d" % [int(now.per_minute), int(now.total)]), "the tile's numbers update in place")
	var coins := int(app.session.snapshot().coins)
	var notes := int(app.session.snapshot().rooms[other].notes)
	if collect != null: await tap(collect)
	check(notes > 0 and int(app.session.snapshot().coins) == coins + notes and int(app.session.snapshot().rooms[other].notes) == 0, "a touch on Collect takes that room's notes ($%d)" % notes)
	check(int(app.session.snapshot().rooms[start].notes) == int(rooms[start].notes), "the open room's notes stay")
	enter = sheet_button("Enter room")
	if enter != null: await tap(enter)
	check(not app.grid_screen.visible and app.session.open_room() == other, "a touch on Enter room opens that room")
	check(app.world.state.get("open_room") == other and app.world.state.rooms[other].open, "the restaurant behind the grid is that room")
	app._open_grid()
	await frames(5)
	await tap(app.grid_screen._tiles[start])
	check(sheet_button("Demolish") != null and sheet_button("Enter room") != null, "the first room is now an ordinary closed room")
	await tap(app.grid_screen._tiles[other])
	check(sheet_button("Demolish") == null, "the open room cannot be demolished")
	collect = null; enter = null; tile = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("room grid native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
