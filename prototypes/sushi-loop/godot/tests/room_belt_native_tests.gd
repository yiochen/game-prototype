extends SceneTree
## Room belts (2026-12-24): real touches on the guest room's Belt tab. A tap on
## the belt selects it, a tap on a ghost lays belt, a tap on the outlet's ring
## runs the belt into it, and Remove takes the tile up and selects its feeder.
## There is no Reverse (user, 2026-12-25). Belt never goes under a piece.
##   python3 tools/test_native.py --script tests/room_belt_native_tests.gd --visible --resolution 390x844 --output /tmp/belt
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

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func line() -> Dictionary: return app.session.snapshot().room.line

## A room tile's raised deck, where a finger lands on the piece.
func tile(k: String) -> Vector2:
	return app.world.belt_tile_base(k) - Vector2(0, app.world.cell * 0.3)

func hatch(id: int) -> Vector2:
	return app.world.belt_hatch_base(line().connectors[id]) - Vector2(0, app.world.cell * 0.3)

func capture(name: String) -> void:
	var output := OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	if output.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(name))

func run() -> void:
	root.size = Vector2i(390, 844)
	preload("res://scripts/game.gd").frozen_clock = 1000.0
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	app.session = Session.new_session(124)
	app._refresh(); app._layout()
	app._open_grid()
	await live(3)
	app._enter_room("2,3")
	await frames(2)
	while app.transition.busy: await process_frame
	await live(5)
	# Belt is no piece to select: with Build closed a tap on it does nothing.
	check(app._object_at(tile("5,3")).get("kind") == "belt", "the finger lands on belt")
	await tap_at(tile("5,3")); await live(3)
	check(not app.editor_ui.rejection.visible and app.session.snapshot().editor.selected_id == "", "a tap on belt with Build closed says nothing")
	await tap(app.edit_pill); await live(5)
	await tap_at(tile("5,3")); await live(3)
	check(app.editor_ui.rejection.visible and app.editor_ui.rejection.text == "Edit belt in the Belt tab", "in the other tabs it points to the Belt tab: %s" % app.editor_ui.rejection.text)
	var belt_tab: Button = app.editor_ui.layers["belt"]
	check(belt_tab.visible, "a guest room's palette has a Belt tab")
	await tap(belt_tab); await live(5)
	check(app.session.snapshot().editor.layer == "belt", "tapping Belt opens the Belt tab")
	check(app.world.belt_building(), "the room view is building belt")
	check(app.editor_ui.belt_remove.visible and app.editor_ui.belt_remove.disabled, "Remove shows, off until a tile is selected")
	check(app.editor_ui.belt_hint.visible and app.editor_ui.belt_hint.text == "tap an inlet or your belt", "the hint says what to tap")
	await capture("belt-tab.png")
	# Select a loop tile, lay belt west of it, run it into the outlet W3.
	await tap_at(tile("1,3")); await live(3)
	check(app.belt_head == "1,3", "a tap on the belt selects that tile: %s" % [app.belt_head])
	check(not app.editor_ui.belt_remove.disabled, "Remove turns on")
	check(app.world.belt_ghosts().any(func(g): return g.to == "0,3" and g.kind == "build"), "a cyan ghost waits on the free tile to the west")
	await capture("belt-selected.png")
	await tap_at(tile("0,3")); await live(3)
	check(line().belts.has("0,3") and app.belt_head == "0,3", "a tap on the ghost lays belt and selects it")
	check(app.world.belt_ghosts().any(func(g): return g.kind == "outlet"), "the outlet W3 beckons")
	await capture("belt-outlet-ghost.png")
	await tap_at(hatch(1)); await live(3)
	check(line().belts["0,3"].outs == ["W"] and app.belt_head == null, "a tap on the outlet runs the belt into it")
	# Remove takes it up and selects the tile that fed it.
	await tap_at(tile("0,3")); await live(3)
	await tap(app.editor_ui.belt_remove); await live(3)
	check(not line().belts.has("0,3") and app.belt_head == "1,3", "Remove takes the tile up and selects its feeder")
	# Belt never goes under a stool: seat-1 stands at room (1,1).
	await tap_at(tile("1,2")); await live(3)
	var to_seat: Array = app.world.belt_ghosts().filter(func(g): return g.to == "1,1")
	if not to_seat.is_empty(): await tap_at(tile("1,1")); await live(3)
	check(not line().belts.has("1,1"), "belt never goes under a piece")
	check(app.editor_ui.get("belt_reverse") == null, "the Belt tab has no Reverse")
	# Leaving the tab drops the head; the room plays on.
	await tap(app.editor_ui.layers["layout"]); await live(3)
	check(app.belt_head == null and not app.world.belt_building(), "Layout leaves the Belt tab")
	print("room belt native: %s checks, %s failures" % [count, failures.size()])
	await live(30)
	app.queue_free(); await frames(3)
	quit(1 if failures.size() > 0 else 0)
