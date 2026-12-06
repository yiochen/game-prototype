extends SceneTree
## #88: real touches on the grid home. One tap selects a plot and opens its sheet; a second
## keeps it; a double tap enters a room through the iris; ‹ Pier and system Back return with
## the room still selected; the sea closes the sheet; Back closes the menu, then the sheet.
## Bubbles collect; a disabled action explains itself; + Pipe lights the rooms it can reach.
## The game refreshes the screen every frame; a refresh must not rebuild its buttons.
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
var app
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func frames(n := 3) -> void:
	for i in n: await process_frame

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e); await frames()

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void:
	await tap_at(control.get_global_rect().get_center())

func grid():
	return app.grid_screen

## Every frame, as the game does.
func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func settled() -> void:
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)

func plot(key: String) -> Dictionary:
	return app.session.snapshot().grid.plots.filter(func(p): return p.key == key)[0]

func run() -> void:
	root.size = Vector2i(390, 844)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_room_session(88)
	app.session.command({"type": "cheat_cash", "amount": 5000})
	for i in 120: app.session.advance(0.25)
	app.session.command({"type": "room_cheat_fill_notes"})
	app._refresh(); app._layout()
	app._open_grid()
	await live(5)
	check(grid().visible and not app.world.visible, "a guest room game opens on the grid, the room hidden behind it")

	# Per-frame refresh keeps the plot targets and the bubbles.
	var tile: Button = grid()._tiles["2,3"]
	var notes_bubble = grid().bubble("2,3", "notes")
	await live(10)
	check(is_instance_valid(tile) and grid()._tiles["2,3"] == tile and grid().bubble("2,3", "notes") == notes_bubble, "per-frame refresh keeps the plot targets and bubbles")
	check(notes_bubble != null and notes_bubble.size.x >= 44.0 * 390.0 / 390.0 - 0.5, "the notes bubble is its own 44 px target")
	for key in grid()._tiles:
		var t: Button = grid()._tiles[key]
		check(t.size.x >= 44.0 and t.size.y >= 44.0, "plot %s is at least 44 px" % key)
		if t.size.x < 44.0: break

	# HUD.
	check(grid()._cash.amount == int(app.session.snapshot().coins), "the cash pill shows the balance")
	check(grid()._menu_button.size.x >= 44.0 and grid()._menu_button.size.y >= 44.0, "☰ is at least 44 px")

	# One tap selects and opens the sheet; a second keeps it.
	var taps := [0]
	grid().tapped.connect(func(): taps[0] += 1)
	await tap(tile)
	await live(3)
	check(grid()._selected == "2,3" and grid()._sheet.visible, "a touch on a room selects it and opens its sheet")
	check(taps[0] == 1, "a tap reports once, for the click sound")
	check(grid().sheet_button("Enter") != null and grid().sheet_button("Collect notes") != null, "the guest room's sheet offers Enter and Collect")
	await wait(0.5)
	await tap(tile)
	await live(3)
	check(grid()._selected == "2,3" and grid()._sheet.visible and app.session.open_room() == "2,3" and grid().visible, "a second, later tap keeps the sheet")

	# The sea closes the sheet.
	await tap_at(Vector2(195, 780))
	await live(3)
	check(grid()._selected == "", "a touch on the sea closes the sheet")

	# A bubble collects its room's notes, which fly to the cash pill.
	var coins := int(app.session.snapshot().coins)
	var notes := int(app.session.snapshot().rooms["2,3"].notes)
	await tap(notes_bubble)
	await live(3)
	check(notes > 0 and int(app.session.snapshot().coins) == coins + notes, "a touch on 💵 collects the notes ($%d)" % notes)
	check(grid()._cash.amount < coins + notes, "the balance waits for the notes to land")
	await wait(1.2); await live(3)
	check(grid()._cash.amount == coins + notes, "then rolls up to the new balance")
	check(grid().bubble("2,3", "notes") == null, "the bubble is gone")

	# The dock under trash: Clear one, from its sheet, with a real touch.
	await tap(grid()._tiles["3,3"])
	await live(3)
	var before: int = plot("3,3").pieces.size()
	var clear = grid().sheet_button("Clear one")
	check(clear != null and not clear.disabled, "the trash sheet offers Clear one")
	if clear: await tap(clear)
	await live(3)
	check(plot("3,3").pieces.size() == before - 1, "a touch on Clear one clears a piece")

	# A locked plot that can't open explains itself on a tap.
	await tap(grid()._tiles["0,0"])
	await live(3)
	var open = grid().sheet_button("Open")
	check(open != null and open.disabled, "a far locked plot's Open is disabled")
	if open: await tap(open)
	check(grid().tip_text() == "Open a plot next to the pier first", "a tap on it says why (%s)" % grid().tip_text())

	# Back closes the sheet; the menu opens and Back closes it first.
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await live(2)
	check(grid()._selected == "" and grid().visible, "system Back closes the sheet and stays on the grid")
	await tap(grid()._menu_button)
	await live(3)
	check(grid()._menu_open and grid()._menu.visible, "☰ opens the menu")
	check(grid()._variety_line != null and grid()._variety_line.text.ends_with("of dish"), "the menu shows Variety as kinds of dish")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await live(2)
	check(not grid()._menu_open, "system Back closes the menu")
	await tap(grid()._menu_button); await live(2)
	await tap(grid()._tiles["2,3"]); await live(2)
	check(not grid()._menu_open and grid()._selected == "", "a touch outside the menu closes it without selecting the plot under it")
	await tap(grid()._menu_button); await live(2)
	await tap(grid()._menu_close); await wait(0.3)
	check(not grid()._menu_open and not grid()._menu.visible, "the round X closes the menu")

	# + Pipe lights the rooms a pipe can reach; a tap on one links it.
	for i in 4: app.session.command({"type": "grid_clear", "c": 3, "r": 3})
	app.session.command({"type": "cheat_cash", "amount": 100000})
	for dish in Grid.CHEAT_DISHES: app.session.command({"type": "grid_cheat_make", "dish": dish})
	app.session.command({"type": "grid_open", "c": 1, "r": 3})
	while plot("1,3").state == "trash": app.session.command({"type": "grid_clear", "c": 1, "r": 3})
	app.session.command({"type": "grid_build", "c": 1, "r": 3, "kind": "kitchen"})
	await live(3)
	await tap(grid()._tiles["1,3"]); await live(3)
	var pipe = grid().sheet_button("Add a pipe from outlet 1")
	check(pipe != null, "a kitchen's free outlet offers + Pipe")
	if pipe: await tap(pipe)
	await live(3)
	check(grid()._linking.get("from") == "1,3" and "2,3" in grid()._art.targets, "+ Pipe lights the guest room it can reach")
	var cancel_link = grid().sheet_button("Cancel")
	check(cancel_link != null and cancel_link.is_visible_in_tree(), "link mode shows Cancel in the sheet")
	cancel_link = null
	await tap(grid()._tiles["2,3"]); await live(3)
	check(plot("1,3").outs[0].to == "2,3" and grid()._linking.is_empty(), "a touch on the lit room pipes into it")

	# A double tap enters the room through the iris; ‹ Pier returns with it selected.
	await tap(grid()._tiles["2,3"])
	await tap(grid()._tiles["2,3"])
	check(app.transition.busy, "a double tap on a room plays the iris")
	await settled()
	check(not grid().visible and app.world.visible and app.session.open_room() == "2,3", "and opens the room")
	check(app.pier_button.visible and app.pier_button.size.y >= 44.0, "‹ Pier shows in the room, 44 px tall")
	await tap(app.pier_button)
	await settled()
	check(grid().visible and grid()._selected == "2,3", "‹ Pier returns to the grid with the room still selected")
	await tap_at(Vector2(195, 780)); await live(2)
	await tap(grid()._tiles["2,3"]); await live(2)
	var enter = grid().sheet_button("Enter")
	if enter: await tap(enter)
	await settled()
	check(not grid().visible, "Enter on the sheet opens the room")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settled()
	check(grid().visible and grid()._selected == "2,3", "system Back in a room returns to the grid, room selected")

	# Arrow keys move the selection.
	var key := InputEventKey.new(); key.keycode = KEY_LEFT; key.pressed = true
	Input.parse_input_event(key); await live(2)
	check(grid()._selected == "1,3", "← moves the selection")

	tile = null; notes_bubble = null; clear = null; open = null; pipe = null; enter = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("grid screen native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
