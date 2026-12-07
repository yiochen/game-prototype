extends SceneTree
## Renders the shared widgets (UiPlayground.board) at 2 px per kit px, the scale of the
## HTML kit captured at deviceScaleFactor 2, for tools/compare_ui_kit.py.
##   python3 tools/test_native.py --script tests/capture_ui_kit.gd --visible --output review/ui-kit
const UiPlayground = preload("res://scripts/ui/ui_playground.gd")

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var destination := OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	var board := UiPlayground.board(2.0)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(board.size.ceil())
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(board)
	for i in range(6): await process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(destination.path_join("native.png"))
	print("captured native.png ", viewport.size)
	quit()
