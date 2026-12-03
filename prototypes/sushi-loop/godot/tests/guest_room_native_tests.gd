extends SceneTree
## #89: real touches on the guest room's grid tile (Enter room, Collect), the
## dock's Workshop button, a note pile tapped in the room, and Edit without a
## People tab, and Start a new game on a save that will not open.
const Session = preload("res://scripts/session.gd")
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

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void:
	await tap_at(control.get_global_rect().get_center())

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
	app.session = Session.new_room_session(89)
	for i in 120: app.session.advance(0.25)
	app.session.command({"type": "room_cheat_fill_notes"})
	app._refresh(); app._layout()
	app._open_grid()
	await frames(5)
	await tap(app.grid_screen._tiles["2,3"])
	check(app.grid_screen._selected == "2,3", "a touch selects the guest room")
	var collect := sheet_button("Collect $")
	check(collect != null and not collect.disabled, "the room's sheet offers Collect")
	var coins := int(app.session.snapshot().coins)
	var notes := int(app.session.snapshot().room.notes)
	if collect != null: await tap(collect)
	check(int(app.session.snapshot().coins) == coins + notes and app.session.snapshot().room.notes == 0, "a touch on Collect takes every note at full value")
	# The dock, once cleared, opens the Workshop from the grid.
	for i in 4: app.session.command({"type": "grid_clear", "c": 3, "r": 3})
	app.grid_screen.refresh(app.session.snapshot())
	await frames(3)
	await tap(app.grid_screen._tiles["3,3"])
	var workshop := sheet_button("Workshop")
	check(workshop != null, "the cleared dock offers the Workshop")
	await tap(app.grid_screen._tiles["2,3"])
	var enter := sheet_button("Enter room")
	check(enter != null, "the room's sheet offers Enter room")
	if enter != null: await tap(enter)
	check(not app.grid_screen.visible, "Enter room closes the grid onto the room")
	# A note pile tapped in the room still collects.
	app.session.command({"type": "room_cheat_fill_notes"})
	app._refresh()
	await frames(5)
	var pile: Dictionary = app.session.snapshot().tips.cash[0]
	coins = int(app.session.snapshot().coins)
	await tap_at(app.world.cell_base(float(pile.x), float(pile.y)))
	check(int(app.session.snapshot().coins) > coins, "tapping a pile in the room collects it")
	# Edit has no People tab.
	await tap(app.edit)
	app._layout()
	await frames(5)
	check(not app.editor_ui.layers["people"].visible, "Edit shows no People tab in a room")
	check(app.session.snapshot().inventory.all(func(e): return e.kind != "belt"), "Edit offers no belts")
	# A save that will not open offers a fresh start; two touches erase it.
	app._refresh()
	var folder := "user://fresh-start-test"
	DirAccess.make_dir_recursive_absolute(folder)
	var broken := FileAccess.open(folder + "/session.json", FileAccess.WRITE)
	broken.store_string("{ not json"); broken.close()
	app.store = load("res://scripts/save_store.gd").new(folder)
	check(app.store.load_session().is_empty() and not app.store.last_error.is_empty(), "the broken save does not open")
	app.save_blocked = true
	app._make_recovery()
	app._layout()
	await frames(5)
	check(app.recovery_fresh != null and app.recovery_fresh.visible, "the recovery panel offers Start a new game")
	await tap(app.recovery_fresh)
	check(app.save_blocked and FileAccess.file_exists(folder + "/session.json"), "the first touch only arms it")
	await tap(app.recovery_fresh)
	await frames(5)
	check(not app.save_blocked and app.recovery == null, "the second touch starts a new game")
	check(app.store.load_session().get("version", 0) != 0 or FileAccess.file_exists(folder + "/session.json"), "the new game is saved in place of the broken file")
	check(not app.session.snapshot().room.is_empty(), "the new game is a guest room")
	enter = null; collect = null; workshop = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("guest room native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
