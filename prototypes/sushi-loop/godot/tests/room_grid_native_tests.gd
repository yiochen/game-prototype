extends SceneTree
## #87/#88: real touches on the grid with several guest rooms. A guest room's
## sheet shows its cash a minute and enters or collects that room; ⋯ demolishes
## a closed one. Numbers change every frame; the buttons must survive it.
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

func sheet_button(caption: String) -> Button:
	return app.grid_screen.sheet_button(caption)

## Every frame, as the game does.
func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func settled() -> void:
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)

func rate_text() -> String:
	var chip = app.grid_screen._rate_chip
	return str(chip.props.get("text", "")) if chip != null else ""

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
	check(int(rooms[other].total) > 0, "the room off screen earned: $%d" % int(rooms[other].total))
	await tap(app.grid_screen._tiles[other])
	await live(3)
	check(app.grid_screen._selected == other, "a touch selects the other room")
	check(rate_text() == "%d/min" % int(rooms[other].per_minute), "its sheet shows cash a minute: %s" % rate_text())
	var collect := sheet_button("Collect notes")
	var enter := sheet_button("Enter")
	check(collect != null and not collect.disabled and enter != null, "its sheet offers Collect and Enter")
	var more := sheet_button("More: demolish")
	if more != null: await tap(more)
	await live(3)
	var demolish := sheet_button("Demolish")
	check(demolish != null and not demolish.disabled, "⋯ offers Demolish for a room that is not open")
	if more != null: await tap(sheet_button("More: demolish"))
	await live(3)
	collect = sheet_button("Collect notes")
	# The numbers move on while the sheet is open: labels update, buttons stay.
	for i in 40: app.session.advance(0.25)
	await live(5)
	check(is_instance_valid(collect) and sheet_button("Collect notes") == collect, "a refresh with new numbers keeps the sheet's buttons")
	var now: Dictionary = app.session.snapshot().rooms[other]
	check(rate_text() == "%d/min" % int(now.per_minute), "the rate updates in place")
	var coins := int(app.session.snapshot().coins)
	var notes := int(app.session.snapshot().rooms[other].notes)
	if collect != null: await tap(collect)
	await live(3)
	check(notes > 0 and int(app.session.snapshot().coins) == coins + notes and int(app.session.snapshot().rooms[other].notes) == 0, "a touch on Collect takes that room's notes ($%d)" % notes)
	check(int(app.session.snapshot().rooms[start].notes) == int(rooms[start].notes), "the open room's notes stay")
	enter = sheet_button("Enter")
	if enter != null: await tap(enter)
	await settled()
	check(not app.grid_screen.visible and app.session.open_room() == other, "a touch on Enter opens that room")
	check(app.world.state.get("open_room") == other and app.world.state.rooms[other].open, "the restaurant behind the grid is that room")
	app._open_grid()
	await live(5)
	await tap(app.grid_screen._tiles[start]); await live(3)
	await tap(sheet_button("More: demolish")); await live(3)
	demolish = sheet_button("Demolish")
	check(demolish != null and not demolish.disabled and sheet_button("Enter") != null, "the first room is now an ordinary closed room")
	await tap(app.grid_screen._tiles[other]); await live(3)
	await tap(sheet_button("More: demolish")); await live(3)
	demolish = sheet_button("Demolish")
	check(demolish != null and demolish.disabled, "the open room cannot be demolished")
	if demolish != null: await tap(demolish)
	check(app.grid_screen.tip_text() == "Enter another room first", "and a tap says why (%s)" % app.grid_screen.tip_text())
	more = null; demolish = null
	collect = null; enter = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("room grid native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
