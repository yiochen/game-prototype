extends SceneTree
## The UI playground in the running game, page by page.
##   python3 tools/test_native.py --script tests/capture_ui_playground.gd --visible --resolution 390x844 --output review/ui-kit/playground
const Cheats = preload("res://scripts/cheats.gd")
var app

func _initialize() -> void: call_deferred("run")

func capture(name: String) -> void:
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT").path_join(name + ".png"))
	print("captured " + name)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT"))
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	for i in range(5): await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.ui_playground.open()
	var scroll: ScrollContainer = app.ui_playground._scroll
	var page := 0
	while true:
		await capture("page-%d" % page)
		var before := scroll.scroll_vertical
		scroll.scroll_vertical += int(scroll.size.y * 0.85)
		await process_frame
		if scroll.scroll_vertical == before or page > 8: break
		page += 1
	quit()
