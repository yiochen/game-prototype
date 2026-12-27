extends SceneTree
## #100: real touches in a kitchen. Enter from the grid sheet through the iris;
## Build; tap the inlet's ghost, then ghosts tile by tile to the outlet and its
## ring; a joint; the inlet picker; dishes go down the pipe; Remove steps back;
## tapping an outlet leads to link mode; Back closes Build, then leaves for the grid.
##   python3 tools/test_native.py --script tests/kitchen_native_tests.gd --visible --resolution 390x844
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const PLOT := "2,0"
var app
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func frames(n := 3) -> void:
	for i in n: await process_frame

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func settled() -> void:
	await frames(2)
	while app.transition.busy: await process_frame
	await live(3)

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e); await frames()

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)
	await live(2)

func tap(control: Control) -> void:
	await tap_at(control.get_global_rect().get_center())

func screen():
	return app.kitchen_ui

func state() -> Dictionary:
	return app.session.snapshot().kitchens[PLOT]

## A tile's raised piece centre, where a player taps it.
func tile_point(k: String) -> Vector2:
	return screen().tile_base(k) - Vector2(0, screen().deck() * 0.5) + screen().get_global_rect().position

func run() -> void:
	root.size = Vector2i(390, 844)
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	var session := Session.new_session(100)
	session._state.coins = 5000
	session._state.grid.plots[PLOT] = {"state": "empty"}
	var at := Grid.cell(PLOT)
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "a kitchen on 2,0 (1 in, 2 out)")
	check(session.command({"type": "grid_link", "c": at.x, "r": at.y, "outlet": 0, "to": "2,3"}).ok, "outlet 1 is piped into the guest room")
	app.session = session
	app._refresh(); app._layout()
	app._open_grid(PLOT)
	await live(5)
	# Enter from the sheet.
	var enter: Control = null
	for b in app.grid_screen.find_children("*", "Button", true, false):
		if b.text == "Enter" and b.is_visible_in_tree(): enter = b
	check(enter != null, "the kitchen's sheet has Enter")
	if enter != null: await tap(enter)
	await settled()
	check(screen().visible and screen().key == PLOT, "Enter opens the kitchen through the iris")

	# Build: the inlet ghost lays the mouth tile and makes it active.
	await tap(screen().build_pill)
	check(screen().building and screen().sheet.visible, "Build opens the sheet")
	check(screen().current_ghosts().size() == 1, "the unconnected inlet shows its first tile")
	var line := [Kitchen.key(0, 2), Kitchen.key(1, 2), Kitchen.key(2, 2), Kitchen.key(3, 2), Kitchen.key(4, 2), Kitchen.key(5, 2), Kitchen.key(6, 2), Kitchen.key(6, 3), Kitchen.key(6, 4)]
	for k in line:
		await tap_at(tile_point(k))
		check(state().belts.has(k) and screen().active == k, "tapping the ghost on %s builds it and moves the selection" % k)
	var outlet := -1
	for g in screen().current_ghosts():
		if g.kind == "outlet": outlet = int(g.to)
	check(outlet >= 0, "the tile at the outlet's mouth shows the outlet ring")
	var hatch: Vector2 = screen().point_for(outlet) - Vector2(0, 0.3 * screen().cell) + screen().get_global_rect().position
	await tap_at(hatch)
	check(Kitchen.loose_ends(state()).is_empty() and screen().active == null, "the ring runs the line into the outlet; the selection clears")
	check(screen().tip_text() == "Runs into the outlet", "and says so")

	# A joint: a branch off the line back into it.
	await tap_at(tile_point(Kitchen.key(3, 2)))
	check(screen().active == Kitchen.key(3, 2), "tapping belt makes it active")
	await tap_at(tile_point(Kitchen.key(3, 3)))
	await tap_at(tile_point(Kitchen.key(4, 3)))
	var joint_ghost: Array = screen().current_ghosts().filter(func(g): return g.kind == "joint")
	check(not joint_ghost.is_empty(), "belt beside the active tile is a joint ghost")
	await tap_at(tile_point(Kitchen.key(4, 2)))
	check(Kitchen.is_junction(state(), Kitchen.key(4, 2)) and screen().tip_text() == "Joined", "tapping the joint makes a junction")

	# Remove steps back to what fed it.
	await tap_at(tile_point(Kitchen.key(4, 3)))
	check(screen().active == Kitchen.key(4, 3), "select the branch end")
	await tap(screen().remove_button)
	check(not state().belts.has(Kitchen.key(4, 3)) and screen().active == Kitchen.key(3, 3), "Remove erases it and selects its feeder")
	await tap(screen().remove_button)
	check(not state().belts.has(Kitchen.key(3, 3)) and screen().active == Kitchen.key(3, 2), "and again")

	# Done; the inlet picker; serving pays.
	await tap(screen().build_pill)
	check(not screen().building and not screen().sheet.visible, "Done closes Build")
	var inlet_point: Vector2 = screen().point_for(0) - Vector2(0, 0.3 * screen().cell) + screen().get_global_rect().position
	await tap_at(inlet_point)
	check(screen().picker.visible and screen().picker_for == 0, "tapping the inlet opens its picker")
	var salmon: Control = screen().picker_buttons[screen().picker_items.find("salmon")]
	await tap(salmon)
	check(state().connectors[0].item == "salmon" and not screen().picker.visible, "picking salmon sets the inlet")
	for i in 400: app.session.advance(0.05)
	await live(3)
	check(int(state().served) > 0 and int(app.session.snapshot().pipes.mastery) == int(state().served), "the line sends its dishes down the pipe (%d)" % int(state().served))
	await tap_at(screen().point_for(outlet) - Vector2(0, 0.3 * screen().cell) + screen().get_global_rect().position)
	await settled()
	check(app.grid_screen.visible and app.grid_screen._linking == {"from": PLOT, "outlet": Kitchen.outlet_index(state(), outlet)}, "tapping an outlet chooses where its pipe goes, on the pier")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await live(3)
	check(app.grid_screen._linking.is_empty() and app.grid_screen._selected == PLOT, "Back leaves link mode first")
	app._enter_kitchen(PLOT)
	await settled()

	# Back: Build closes first, then the kitchen.
	await tap(screen().build_pill)
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await live(2)
	check(screen().visible and not screen().building, "Back closes Build first")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settled()
	check(not screen().visible and app.grid_screen.visible, "Back again leaves for the grid")
	print("kitchen_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
