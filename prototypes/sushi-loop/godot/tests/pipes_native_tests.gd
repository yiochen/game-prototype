extends SceneTree
## #93: real touches through link mode. The + bubble and a tap on a green room lay a pipe;
## Change, Cancel, a free switch back, Remove pipe; the refusals say why; Back leaves link
## mode first; the outlet tags inside a kitchen and a guest room lead back to it.
##   python3 tools/test_native.py --script tests/pipes_native_tests.gd --visible --resolution 390x844
const Session = preload("res://scripts/session.gd")
const Help = preload("res://tests/pipes_helper.gd")
const COOK := "2,2"
const START := "2,3"
const NEXT := "1,2"
const FAR := "3,2"
var app
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame

func settled() -> void:
	await live(2)
	while app.transition.busy: await process_frame
	await wait(0.4); await live(3)

func tap_at(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
		Input.parse_input_event(e)
		for i in 3: await process_frame
	await live(4)

func tap(control: Control) -> void: await tap_at(control.get_global_rect().get_center())

func back() -> void:
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await live(4)

func grid(): return app.grid_screen
func room(key: String) -> Control: return grid()._tiles[key]
func coins() -> int: return int(app.session.snapshot().coins)
func outs(key: String) -> Array:
	return app.session.snapshot().grid.plots.filter(func(p): return p.key == key)[0].outs.map(func(o): return str(o.to))

func press(name: String) -> void:
	var button: Control = null
	for node in grid()._sheet_body.find_children("*", "Button", true, false):
		if node.is_queued_for_deletion(): continue
		if node.text == name or node.accessibility_name.begins_with(name): button = node
	check(button != null and button.is_visible_in_tree(), "the sheet has %s" % name)
	if button == null: return
	check(minf(button.size.x, button.size.y) >= 44.0 * grid()._unit - 0.5, "%s is at least 44 px" % name)
	await tap(button)

func run() -> void:
	# A script error would leave the run waiting for ever: say how far it got.
	create_timer(90.0).timeout.connect(func(): printerr("FAIL: stopped after check %d" % count); quit(1))
	# A headless display ignores the resolution asked for.
	var asked := OS.get_environment("SUSHI_LOOP_TEST_SIZE").split_floats("x")
	root.size = Vector2i(390, 844) if DisplayServer.get_name() == "headless" or asked.size() < 2 else Vector2i(int(asked[0]), int(asked[1]))
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	for i in 3: await process_frame
	var s := Session.new_session(93)
	Help.build(s, COOK, "kitchen"); Help.build(s, NEXT, "guest"); Help.build(s, FAR, "guest")
	s._state.coins = 200
	app.session = s
	app._refresh(); app._layout(); app._open_grid()
	await wait(0.5); await live(3)

	# The + bubble starts link mode; the green rooms show their price; a tap lays the pipe.
	var plus: Control = grid().bubble(COOK, "pipe")
	check(plus != null and plus.text == "No pipe yet: add one", "a kitchen with no pipe has a + bubble")
	if plus != null: await tap(plus)
	check(grid()._linking == {"from": COOK, "outlet": 0}, "+ starts link mode for its first outlet")
	var lit: Array = grid()._art.targets.duplicate(); lit.sort()
	check(lit == [NEXT, START, FAR] and grid()._art.tags[START].text == "60", "the guest rooms are lit, with the price: %s" % [grid()._art.tags])
	await tap(room(COOK))
	check(grid().tip_text() == "Pick another room" and not grid()._linking.is_empty(), "its own room is refused")
	await tap(room("0,0"))
	check(grid().tip_text() == "Pipes run into guest rooms" and grid()._selected == COOK, "a locked plot is refused")
	await tap(room(START))
	check(outs(COOK) == [START, ""] and coins() == 140 and grid()._linking.is_empty(), "a tap on a green room pays and lays the pipe")
	check(grid()._art.pipes.size() == 1 and grid()._art.pipes[0].path.size() >= 4, "the pipe is on the map")

	# Change: a room paid for before is free again; the one it goes to now just ends the choice.
	await press("Change where outlet 1 goes")
	check(grid()._art.tags[START].text == "Now" and not START in grid()._art.targets, "where it goes now is marked")
	await tap(room(START))
	check(grid()._linking.is_empty() and coins() == 140, "tapping it leaves things as they are")
	await press("Change where outlet 1 goes")
	await tap(room(NEXT))
	check(outs(COOK) == [NEXT, ""] and coins() == 80, "switched to another room")
	await press("Change where outlet 1 goes")
	check(grid()._art.tags[START].text == "Free", "the paid room is free")
	await tap(room(START))
	check(outs(COOK) == [START, ""] and coins() == 80, "and costs nothing")
	s._state.coins = 10; await live(3)
	await press("Add a pipe from outlet 2")
	check(grid()._art.tags[FAR].tone == "short" and not FAR in grid()._art.targets, "a price out of reach is red")
	await tap(room(FAR))
	check(grid().tip_text() == "Not enough cash" and outs(COOK) == [START, ""], "and says so")
	await press("Cancel")
	check(grid()._linking.is_empty() and grid()._selected == COOK, "Cancel returns to the room's sheet")
	await press("Add a pipe from outlet 2")
	await back()
	check(grid()._linking.is_empty() and grid()._selected == COOK and grid().visible, "Back leaves link mode first")
	await press("Change where outlet 1 goes")
	await press("Remove pipe")
	check(outs(COOK) == ["", ""] and grid()._linking.is_empty(), "Remove pipe takes it out")

	# The tags inside a kitchen.
	s._state.coins = 1000; Help.link(s, COOK, 0, START)
	app._enter_kitchen(COOK)
	await settled()
	var tags: Array = app.kitchen_ui.outlet_tags
	check(tags.size() == 2 and tags.all(func(t): return t.is_visible_in_tree() and minf(t.size.x, t.size.y) >= 44.0), "each outlet has a tag, 44 px")
	check(tags.map(func(t): return t.target) == [START, ""] and tags[1].text == "+ Pipe", "showing where it goes, or + Pipe")
	check(tags.all(func(t): return app.kitchen_ui.get_global_rect().encloses(t.get_global_rect())) and not tags[0].get_global_rect().intersects(tags[1].get_global_rect()), "on screen and apart")
	await tap(app.kitchen_ui.build_pill)
	check(tags.all(func(t): return not t.visible), "gone while building")
	await tap(app.kitchen_ui.build_pill)
	await tap(tags[1])
	await settled()
	check(grid().visible and grid()._linking == {"from": COOK, "outlet": 1}, "a tag leads to link mode on the pier")
	var sheet: Rect2 = grid()._sheet.get_global_rect()
	check(absf(sheet.end.y - grid().size.y) < 1.0, "with its sheet at the bottom of the screen")
	await tap(room(NEXT))
	check(outs(COOK) == [START, NEXT], "and lays outlet 2's pipe")

	# The tag inside a guest room; then a chained room.
	app._enter_room(START)
	await settled()
	var tag: Control = app.outlet_tags[0]
	check(tag.is_visible_in_tree() and tag.text == "+ Pipe" and minf(tag.size.x, tag.size.y) >= 44.0, "a guest room's outlet has a tag")
	check(app.world.hud_area().grow(1.0).encloses(tag.get_global_rect()), "on screen: %s" % tag.get_global_rect())
	await tap(app.edit_pill)
	check(not tag.visible, "gone while building")
	await tap(app.edit_pill)
	await live(3)
	await tap(tag)
	await settled()
	check(grid()._linking == {"from": START, "outlet": 0}, "it leads to link mode too")
	await tap(room(FAR))
	check(outs(START)[0] == FAR, "one guest room pipes into the next")

	# Plates ride, and one with no room is lost where the player can see it.
	check(Help.line(s, COOK, 0, 3, "salmon"), "a line to outlet 1")
	await back(); await wait(0.3)
	var rode := false
	var lost := false
	for i in 6000:
		s.advance(0.05)
		rode = rode or not s._state.pipes.riding.is_empty()
		if not s.pipe_events.is_empty(): lost = true; break
	await process_frame
	check(rode and lost and not grid()._art._falls.is_empty(), "a lost plate hops out at the full room")
	await live(3)
	check(int(app.session.snapshot().pipes.mastery) == 0, "loose salmon is no dish, so mastery waits (#94)")
	plus = null; tag = null; tags = []
	app.queue_free(); app = null
	for i in 10: await process_frame
	print("pipes_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
