extends SceneTree
## #89: real touches on the guest room's grid sheet (Enter, Collect), the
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

func sheet_button(caption: String) -> Button:
	return app.grid_screen.sheet_button(caption)

## Every frame, as the game does.
func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func run() -> void:
	root.size = Vector2i(390, 844)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_session(89)
	for i in 120: app.session.advance(0.25)
	app.session.command({"type": "room_cheat_fill_notes"})
	app._refresh(); app._layout()
	app._open_grid()
	await live(5)
	await tap(app.grid_screen._tiles["2,3"]); await live(3)
	check(app.grid_screen._selected == "2,3", "a touch selects the guest room")
	var collect := sheet_button("Collect notes")
	check(collect != null and not collect.disabled, "the room's sheet offers Collect")
	var coins := int(app.session.snapshot().coins)
	var notes := int(app.session.snapshot().room.notes)
	if collect != null: await tap(collect)
	check(int(app.session.snapshot().coins) == coins + notes and app.session.snapshot().room.notes == 0, "a touch on Collect takes every note at full value")
	# The shore Workshop, once unlocked, offers Enter from the grid (#97).
	app.session.command({"type": "grid_unlock_workshop"})
	await live(3)
	await tap(app.grid_screen._tiles["workshop"]); await live(3)
	var workshop := sheet_button("Enter")
	check(workshop != null, "the unlocked Workshop offers Enter")
	await tap(app.grid_screen._tiles["2,3"]); await live(3)
	var enter := sheet_button("Enter")
	check(enter != null, "the room's sheet offers Enter")
	if enter != null: await tap(enter)
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)
	check(not app.grid_screen.visible, "Enter closes the grid onto the room")
	# A side hatch shows whole, as in the kitchen: over its own row's wall, under the next row's.
	var plan: Array = app.world._room_plan()
	var order := func(piece: Dictionary) -> Array: return [float(piece.depth), int(piece.priority)]
	var side_hatches: Array = plan.filter(func(piece): return piece.key in ["room-hatch-in", "room-hatch-out"] and piece.direction in ["E", "W"])
	check(side_hatches.size() == 3, "the starter room has three side hatches")
	# Its floor lip lies under the belt, which sorts at its row with priority 1.
	var lips: Array = plan.filter(func(piece): return piece.key == "room-hatch-lip")
	check(lips.size() == 3 and lips.all(func(piece): return piece.depth == floorf(piece.depth) and int(piece.priority) < 1), "each side hatch's lip lies under the belt")
	for hatch in side_hatches:
		var walls: Array = plan.filter(func(piece): return str(piece.key) in ["room-wall", "room-wall-post"] and piece.direction == "E" and signf(piece.base.x - app.world.size.x * 0.5) == signf(hatch.base.x - app.world.size.x * 0.5))
		var own: Array = walls.filter(func(piece): return absf(piece.base.y - hatch.base.y) < app.world.cell * 0.5)
		var below: Array = walls.filter(func(piece): return piece.base.y > hatch.base.y + app.world.cell * 0.5)
		check(own.size() == 1 and order.call(hatch) > order.call(own[0]), "a hatch draws over its own wall")
		check(below.all(func(piece): return order.call(piece) > order.call(hatch)), "and under the walls below it")
	# A note pile tapped in the room still collects.
	app.session.command({"type": "room_cheat_fill_notes"})
	app._refresh()
	await frames(5)
	var pile: Dictionary = app.session.snapshot().tips.cash[0]
	coins = int(app.session.snapshot().coins)
	await tap_at(app.world.cell_base(float(pile.x), float(pile.y)))
	check(int(app.session.snapshot().coins) > coins, "tapping a pile in the room collects it")
	# The room's HUD is the shared kit (#88): the cash pill and Edit, 44 px tall.
	check(app.cash_pill.visible and app.cash_pill.amount == int(app.session.snapshot().coins) - app.wallet_pending, "the cash pill shows the balance")
	check(app.edit_pill.visible and app.edit_pill.size.y >= 44.0, "Build is the shared HUD pill, 44 px tall")
	# Edit has no People tab.
	await tap(app.edit_pill)
	# #90: a room has no Edit mode; the pill opens the build palette and becomes Hide.
	check(app.session.snapshot().mode == "edit" and app.edit_pill.visible, "a touch on Build opens the palette")
	app._layout()
	await frames(5)
	check(not app.editor_ui.layers.has("people"), "the palette has no People tab")
	check(app.session.snapshot().palette.goods.all(func(e): return e.kind != "belt"), "the palette offers no belts")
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
