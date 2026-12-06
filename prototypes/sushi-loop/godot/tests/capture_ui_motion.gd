extends SceneTree
## Motion strips of the UI playground: for each demo, the card at a few moments after one of
## its state buttons (or a tap on the widget), side by side, into motion.png.
##   python3 tools/test_native.py --script tests/capture_ui_motion.gd --visible --resolution 390x844 --output review/ui-kit/motion
const Cheats = preload("res://scripts/cheats.gd")
const TIMES := [0.0, 0.04, 0.08, 0.14, 0.24, 0.5]
const SHOTS := [["hud-cash", "+1,250"], ["hud-trophy", "+1"], ["hud-trophy", "Clear"], ["btn-maple-dot", ""], ["btn-maple-dot", "Toggle dot"],
	["count-2", "+10"], ["dot", "Toggle"], ["panel", "Open"], ["chip-cash", "+1/min"], ["bar-rep", "+15%"], ["tip", "Show / hide"], ["bubble-cash", ""]]
var app
var pg

func _initialize() -> void: call_deferred("run")

func grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e)

func run() -> void:
	var out := OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(out)
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate(); app.simulation_enabled = false
	root.add_child(app)
	for i in 5: await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.ui_playground.open(); pg = app.ui_playground
	for i in 5: await process_frame
	var rows: Array[Image] = []
	for shot in SHOTS:
		var widget: Control = pg.demos[shot[0]]
		var card: Control = widget.get_parent().get_parent()
		pg._scroll.ensure_control_visible(card)
		for i in 4: await process_frame
		var target: Control = widget
		for button in pg.controls[shot[0]]:
			if button.text == shot[1]: target = button
		var at := target.get_global_rect().get_center()
		var start := Time.get_ticks_msec()
		touch(at, true); await process_frame; touch(at, false)
		var frames: Array[Image] = []
		for t in TIMES:
			while (Time.get_ticks_msec() - start) / 1000.0 < t: await process_frame
			var image := await grab()
			var vt: Transform2D = app.get_viewport_transform()
			var r: Rect2 = (vt * card.get_global_rect()).grow(6).intersection(Rect2(Vector2.ZERO, Vector2(image.get_size())))
			var part := image.get_region(Rect2i(r)); part.convert(Image.FORMAT_RGBA8); frames.append(part)
		var w := 0; var h := 0
		for f in frames: w += f.get_width() + 6; h = maxi(h, f.get_height())
		var row := Image.create(w, h, false, Image.FORMAT_RGBA8); row.fill(Color("111a24"))
		var x := 0
		for f in frames: row.blit_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), Vector2i(x, 0)); x += f.get_width() + 6
		rows.append(row)
		await create_timer(1.0).timeout
	var W := 0; var H := 0
	for r in rows: W = maxi(W, r.get_width()); H += r.get_height() + 10
	var sheet := Image.create(W, H, false, Image.FORMAT_RGBA8); sheet.fill(Color("111a24"))
	var y := 0
	for r in rows: sheet.blit_rect(r, Rect2i(Vector2i.ZERO, r.get_size()), Vector2i(0, y)); y += r.get_height() + 10
	sheet.save_png(out.path_join("motion.png"))
	print("captured motion.png ", sheet.get_size())
	pg = null; app.queue_free(); app = null
	for i in 10: await process_frame
	quit()
