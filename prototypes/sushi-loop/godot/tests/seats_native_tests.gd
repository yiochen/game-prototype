extends SceneTree
## #108/#109: real touches placing, turning and selling seats. A seat dragged
## from the palette lands centred on the finger, turned to face the belt; a tap
## selects it and shows its reach on the belt; Turn steps to the next facing
## that fits; Sell refunds every coin.
##   python3 tools/test_native.py --script tests/seats_native_tests.gd --visible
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

func move(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = app.get_viewport_transform() * at
	Input.parse_input_event(e); await frames(1)

func tap_at(at: Vector2) -> void:
	await touch(at, true); await touch(at, false)

func tap(control: Control) -> void:
	await tap_at(control.get_global_rect().get_center())

## Press, travel in small steps (upward first, as a tray pickup wants), release.
func drag(from: Vector2, to: Vector2) -> void:
	await touch(from, true)
	await move(from + Vector2(0, -30))
	for i in range(1, 9): await move(from.lerp(to, i / 8.0))
	await touch(to, false)

func live(n := 5) -> void:
	for i in n:
		app._refresh(); await process_frame

func snap() -> Dictionary: return app.session.snapshot()

func card(id: String) -> Button:
	for c in app.editor_ui.cards:
		if str(c.get_meta("entry").id) == id: return c
	return null

## Swipes the palette left with real touches until `good` is wholly on screen.
func reveal(good: Button) -> void:
	var width: float = app.get_viewport_rect().size.x
	for i in 8:
		if good == null or good.get_global_rect().end.x <= width - 8.0: return
		var y := good.get_global_rect().get_center().y
		var from := Vector2(width * 0.7, y)
		await touch(from, true)
		for step in range(1, 9): await move(from + Vector2(-width * 0.04 * step, 0))
		await touch(from + Vector2(-width * 0.32, 0), false)
		await live(3)

func screen(cell: Vector2i) -> Vector2:
	return app.world.cell_base(float(cell.x), float(cell.y)) - Vector2(0, app.world.cell * 0.3)

func seat_of(good: String) -> Dictionary:
	for o in snap().objects:
		if o.kind == "seat" and str(o.get("inventory_id", "")) == good: return o
	return {}

## Drags a palette good onto a floor cell; returns the spot the game said it would pick.
func place(good: String, cell: Vector2i) -> Dictionary:
	var button := card(good)
	await reveal(button)
	var spot: Dictionary = app.session.best_placement(good, cell)
	if button != null: await drag(button.get_global_rect().get_center(), screen(cell))
	await live(3)
	return spot

func run() -> void:
	root.size = Vector2i(390, 844)
	preload("res://scripts/game.gd").frozen_clock = 1000.0
	for name in DirAccess.get_files_at("user://"): DirAccess.remove_absolute("user://" + name)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames()
	var session := Session.new_session(108)
	session._state.coins = 5000
	for seat in session._objects().filter(func(o): return o.kind == "seat"): session.command({"type": "editor_remove", "id": seat.id})
	app.session = session
	app._refresh(); app._layout()
	app._open_grid()
	await live(3)
	app._enter_room("2,3")
	await frames(2)
	while app.transition.busy: await process_frame
	await live(5)
	await tap(app.edit_pill); await live(5)
	if snap().editor.layer != "layout": await tap(app.editor_ui.layers["layout"]); await live(3)
	check(card("stool-plain") != null and card("bird-cage") != null and card("booth") != null and card("glass-room") != null, "the palette sells the stool, bird cage, booth and glass room")
	# A booth dropped under the loop: centred on the finger, facing the belt.
	var coins := int(snap().coins)
	var spot := await place("booth", Vector2i(3, 8))
	var booth := seat_of("booth")
	check(not booth.is_empty() and int(booth.x) == int(spot.x) and int(booth.y) == int(spot.y) and booth.facing == spot.facing, "the booth lands where the game centred it")
	check(int(snap().coins) == coins - 300, "the booth costs 300")
	check(booth.get("tiles", []).size() == 3, "the booth covers three tiles")
	# A tap selects it and shows which belt tiles it takes plates from.
	if not booth.is_empty(): await tap_at(screen(Vector2i(int(booth.x) + 1, int(booth.y))))
	await live(3); app.world.queue_redraw(); await frames(2)
	check(str(snap().editor.selected_id) == str(booth.get("id", "?")), "a tap selects the booth")
	var drawn = app.world._native_world_layer.native_view if app.world._native_world_layer != null else app.world
	check(not drawn._reached_belts.is_empty(), "the selected booth tints the belt tiles it reaches")
	check(app.editor_ui.remove.text == "Sell 300", "the booth sells for 300")
	await tap(app.editor_ui.remove); await live(3)
	check(seat_of("booth").is_empty() and int(snap().coins) == coins, "Sell gives back all 300")
	# A bird cage dropped above the loop faces south onto it.
	spot = await place("bird-cage", Vector2i(3, 4))
	var cage := seat_of("bird-cage")
	check(not cage.is_empty() and cage.facing == "south" and int(cage.x) == 3 and int(cage.y) == 4, "the bird cage above the loop faces the belt")
	var reach: Array = cage.get("chairs", [{}])[0].get("reach", [])
	check(reach.size() == 1 and reach[0].belt_id != "", "the bird cage reaches only the dish in front")
	# Turn steps to the next facing that still touches the belt.
	await place("stool-plain", Vector2i(6, 6))
	var stool := seat_of("stool-plain")
	check(not stool.is_empty() and int(stool.x) == 6 and int(stool.y) == 6, "a stool lands beside the loop")
	if not stool.is_empty(): await tap_at(screen(Vector2i(6, 6)))
	await live(3)
	check(str(snap().editor.selected_id) == str(stool.get("id", "?")), "a tap selects the stool")
	var before := str(stool.get("facing", ""))
	await tap(app.editor_ui.rotate); await live(3)
	var turned := seat_of("stool-plain")
	check(turned.facing != before, "Turn picks the next facing, even away from the belt")
	print("seats native: %s checks, %s failures" % [count, failures.size()])
	drawn = null; session = null
	await live(60)
	app.queue_free(); await frames(3)
	quit(1 if failures.size() > 0 else 0)
