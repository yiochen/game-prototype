extends SceneTree
## #96: the ticket's done-when with real touches: the bar fills beside Dishes and says what
## fills it, the Rush button starts a rush, and on the pier the 🔥 bubble leads in but
## nothing there starts one.
##   python3 tools/test_native.py --script tests/kitchen_rush_native_tests.gd --visible --resolution 390x844
const Session = preload("res://scripts/session.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Rush = preload("res://scripts/features/rush.gd")
const Help = preload("res://tests/pipes_helper.gd")
const COOK := "2,2"
const START := "2,3"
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
	while Time.get_ticks_msec() < end: await live(1)

func settled() -> void:
	await live(2)
	while app.transition.busy: await process_frame
	await wait(0.4)

func tap_at(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
		Input.parse_input_event(e)
		for i in 3: await process_frame
	await live(4)

func tap(control: Control) -> void: await tap_at(control.get_global_rect().get_center())

func screen(): return app.kitchen_ui
func grid(): return app.grid_screen
func rush() -> Dictionary: return Rush.of(app.session._state.kitchens[COOK])

## Steps until `test` holds, a frame at a time.
func until(test: Callable, what: String) -> void:
	for i in 2400:
		app.session.advance(0.05); app._refresh()
		if test.call(): return
	check(false, "never came: " + what)

func bubble(what: String): return grid()._bubbles.get("%s/%s" % [COOK, what])

func run() -> void:
	create_timer(90.0).timeout.connect(func(): printerr("FAIL: stopped after check %d" % count); quit(1))
	var asked := OS.get_environment("SUSHI_LOOP_TEST_SIZE").split_floats("x")
	root.size = Vector2i(390, 844) if DisplayServer.get_name() == "headless" or asked.size() < 2 else Vector2i(int(asked[0]), int(asked[1]))
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	for i in 3: await process_frame
	var s := Session.new_session(96)
	Help.build(s, COOK, "kitchen")
	s._state.kitchens[COOK] = Kitchen.create("W2in,N4in,S2out", {0: "salmon", 1: "rice"})
	s.command({"type": "kitchen_machine_place", "kitchen": COOK, "machine": "join", "tile": "3,3", "axis": "h"})
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5", "2,5", "2,6", 2]]:
		for i in range(1, points.size()): s.command({"type": "kitchen_draw", "kitchen": COOK, "from": points[i - 1], "to": points[i]})
	app.session = s
	app._refresh(); app._layout(); app._open_grid()
	await settled()

	# No pipe yet: + wins, even with a full bar.
	rush().energy = int(Rush.balance().dishes)
	await live()
	check(bubble("pipe") != null and bubble("rush") == null, "a kitchen with no pipe asks for one first")
	Help.link(s, COOK, 0, START)
	rush().energy = 0
	await live()
	check(bubble("pipe") == null and bubble("rush") == null, "a charging kitchen shows no bubble")

	# Charging, inside.
	app._enter_kitchen(COOK)
	await settled()
	var control = screen().rush
	check(control.visible and control.phase == "fill" and control.bar.value == 0.0, "the bar is empty")
	check(control.capsule.size.y >= 44.0 * screen().unit and not control.get_global_rect().intersects(screen().log_pill.get_global_rect()), "a full-size target clear of Dishes")
	check(screen().area.grow(0.5).encloses(control.get_global_rect()), "on screen")
	await tap(control)
	check(screen().tip_text() == "Send out dishes to fill it" and not Rush.running(rush()), "tapped early it says what fills it")
	until(func(): return screen()._sparks.size() == 1, "a dish's spark")
	check(int(rush().energy) == 1 and control.bar.value == 0.0, "the bar waits for the spark")
	await wait(1.2)
	check(screen()._sparks.is_empty() and absf(control.bar.value - Rush.level(rush())) < 0.001 and control.bar._fill.visible, "which fills it as it lands")

	# The last dish.
	rush().energy = int(Rush.balance().dishes) - 1
	await live()
	until(func(): return Rush.ready(rush()), "a full bar")
	check(control.phase == "fill", "the button waits for the last spark")
	await wait(1.0)
	check(control.phase == "ready" and control.button.is_visible_in_tree() and not control.capsule.visible, "then it is the Rush button")
	await tap(screen().build_pill)
	check(not control.visible, "Build hides it")
	await tap(screen().build_pill)
	check(control.phase == "ready" and control.visible, "Done brings it back")
	await tap(control.button)
	check(Rush.running(rush()) and control.phase == "on" and control.capsule.visible and screen().shout.visible, "a tap starts the rush")
	var tick := int(s._state.kitchens[COOK].tick)
	for i in 90: s.advance(0.05)
	await live()
	check(absi(int(s._state.kitchens[COOK].tick) - tick - 20) <= 1, "twice as fast")
	check(control.bar.value < 0.75 and control.bar.value > 0.65 and screen()._sparks.is_empty(), "the bar drains and no dish sparks")
	await tap(control)
	check(Rush.running(rush()) and screen().tip_text() != "Send out dishes to fill it", "a tap meanwhile does nothing")

	# Out on the pier it goes on, glowing.
	app._leave_kitchen()
	await settled()
	check(Rush.running(rush()) and grid()._art.hot == [COOK] and bubble("rush") == null, "leaving doesn't stop it: it glows on the pier")
	check(grid()._energy.phase == "on" and grid()._energy.word.text == "Rush!", "and its sheet says so")
	for i in 300: s.advance(0.05)
	await live()
	check(not Rush.running(rush()) and grid()._art.hot.is_empty() and grid()._energy.phase == "fill", "until it is over")

	# Full on the pier: the bubble, and no way to start one there.
	rush().energy = int(Rush.balance().dishes)
	await live()
	check(grid()._energy.phase == "ready" and grid()._energy.bar.value == 1.0, "the sheet shows it full")
	for node in grid()._sheet_body.find_children("*", "Button", true, false):
		check(node.is_queued_for_deletion() or not (node.text + node.accessibility_name).contains("Rush"), "with no Rush button")
	check(bubble("rush") != null, "the flame bubble is up")
	await wait(0.5)
	await tap(bubble("rush"))
	check(not Rush.running(rush()), "a tap on it starts nothing")
	await settled()
	check(screen().visible and screen().key == COOK and control.phase == "ready", "it goes in, to the button")
	await create_timer(0.3).timeout
	print("kitchen_rush_native_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)
