extends SceneTree
## The rendered, registered atlas silhouette is the editor's selection surface.
## Run through tools/test_native.py; gesture probes use isolated real save data.
const World = preload("res://scripts/restaurant_view.gd")
const ArtBook = preload("res://scripts/art_book.gd")
const Session = preload("res://scripts/session.gd")
const APP = preload("res://main.tscn")
var checks := 0
var failures: Array[String] = []
var images: Dictionary = {}
var probes: Dictionary = {}

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	if not str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")).begins_with("SushiLoopTicketsTest-"):
		printerr("Run sprite_picking_tests.gd through tools/test_native.py for isolated save storage.")
		quit(1)
		return
	var requested := OS.get_environment("SUSHI_LOOP_TEST_SIZE").split("x")
	root.size = Vector2i(int(requested[0]), int(requested[1])) if requested.size() == 2 else Vector2i(720, 1280)
	var world = World.new()
	root.add_child(world)
	world.size = Vector2(720, 1280)
	var room = Session.new_session(41)
	room.command({"type": "room_enter", "room": "2,3"})
	world.state = room.snapshot()
	world.state.customers = []
	world.state.mode = "edit"
	world.update_layout()
	_test_mask_frames_and_cache()
	_test_extrusion_and_rotation(world)
	_test_painter_order_and_blockers(world)
	_test_camera_and_clips(world)
	world.queue_free()
	await _frames()
	await _test_app_gestures()
	var destination := OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	if not destination.is_empty():
		DirAccess.make_dir_recursive_absolute(destination)
		var report := FileAccess.open(destination.path_join("sprite-probes.json"), FileAccess.WRITE)
		report.store_string(JSON.stringify(probes, "  ") + "\n")
	images.clear()
	await create_timer(0.1).timeout
	print("Sprite picking probes: " + JSON.stringify(probes))
	if failures.is_empty():
		print("PASS: %s sprite picking checks" % checks)
		quit(0)
	else:
		for failure in failures: printerr("FAIL: " + failure)
		printerr("%s of %s sprite picking checks failed" % [failures.size(), checks])
		quit(1)

func _expect(value: bool, message: String) -> void:
	checks += 1
	if not value: failures.append(message)

func _object(state: Dictionary, identity: String) -> Dictionary:
	for object in state.objects:
		if str(object.id) == identity: return object
	return {}

func _fixture(world, objects: Array, customers: Array = []) -> void:
	world.state.objects = objects.duplicate(true)
	world.state.customers = customers.duplicate(true)
	world.state.camera = {"x": 0.0, "y": 0.0}
	world.state.elapsed = 0.0
	world.editor_preview.clear()
	world.update_layout()

func _image(record: Dictionary) -> Image:
	var texture: Texture2D = record.texture
	var identity := texture.get_instance_id()
	if not images.has(identity):
		var pixels := texture.get_image()
		if pixels.is_compressed(): pixels.decompress()
		images[identity] = pixels
	return images[identity]

func _alpha(record: Dictionary, point: Vector2) -> float:
	var bounds: Rect2 = record.rect
	if not bounds.has_point(point): return 0.0
	var region: Rect2 = record.region
	var pixel := Vector2i((point - bounds.position) / bounds.size * region.size + region.position)
	var pixels := _image(record)
	if pixel.x < 0 or pixel.y < 0 or pixel.x >= pixels.get_width() or pixel.y >= pixels.get_height(): return 0.0
	return pixels.get_pixelv(pixel).a * float(record.tint.a)

func _raw_owner(world, point: Vector2) -> String:
	# Independent source-image alpha oracle; does not call ArtBook's BitMap API.
	var records: Array = world.sprite_hits()
	for index in range(records.size() - 1, -1, -1):
		var record: Dictionary = records[index]
		if _alpha(record, point) > 0.1: return str(record.owner_id)
	return ""

func _record(world, owner: String, art_id: String) -> Dictionary:
	for record in world.sprite_hits():
		# A seat draws as several kit layers (#109): match its identity prefix.
		if str(record.owner_id) == owner and str(record.art_id).begins_with(art_id): return record
	return {}

func _point(world, owner: String, art_id := "", above := INF, app = null) -> Vector2:
	for record in world.sprite_hits():
		if str(record.owner_id) != owner or (not art_id.is_empty() and str(record.art_id) != art_id): continue
		var region: Rect2 = record.region
		var bounds: Rect2 = record.rect
		var pixels := _image(record)
		for y in range(2, int(region.size.y), 5):
			for x in range(2, int(region.size.x), 5):
				var pixel := Vector2i(region.position) + Vector2i(x, y)
				if pixels.get_pixelv(pixel).a < 0.8: continue
				var point := bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) / region.size * bounds.size
				if point.y >= above or not world.portrait.has_point(point): continue
				if app != null and not app._floor_drop(point): continue
				if _raw_owner(world, point) == owner: return point
	return Vector2(INF, INF)

func _overlap(world, back: Dictionary, front: Dictionary, front_opaque: bool) -> Vector2:
	if back.is_empty() or front.is_empty(): return Vector2(INF, INF)
	var shared: Rect2 = back.rect.intersection(front.rect).intersection(world.portrait)
	for y in range(int(shared.position.y) + 1, int(shared.end.y), 2):
		for x in range(int(shared.position.x) + 1, int(shared.end.x), 2):
			var point := Vector2(x, y)
			if _alpha(back, point) < 0.8: continue
			var front_alpha := _alpha(front, point)
			if (front_alpha < 0.8 if front_opaque else front_alpha > 0.02): continue
			var expected: String = str(front.owner_id) if front_opaque else str(back.owner_id)
			if _raw_owner(world, point) == expected: return point
	return Vector2(INF, INF)

func _test_mask_frames_and_cache() -> void:
	var art = ArtBook.new()
	var path := "fixture:animated-alpha.png"
	var pixels := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	pixels.fill(Color(1, 1, 1, 0.02))
	pixels.set_pixel(1, 1, Color.WHITE)
	pixels.set_pixel(7, 3, Color.WHITE)
	var texture := ImageTexture.create_from_image(pixels)
	art.sources[path] = texture
	art.objects.fixture = {"frameSize": [4, 4], "root": [2, 2], "clips": {"move": {"fps": 2, "loop": true, "frames": 2, "directions": {"S": {"image": "animated-alpha.png", "_directory": "fixture:", "rects": [[0, 0, 4, 4], [4, 0, 4, 4]]}}}}}
	var first: Dictionary = art.frame_data("fixture", "move", "S", 0.0)
	var second: Dictionary = art.frame_data("fixture", "move", "S", 0.6)
	var looped: Dictionary = art.frame_data("fixture", "move", "S", 1.1)
	_expect(first.frame == 0 and second.frame == 1 and looped.frame == 0 and first.region != second.region, "Animated picking resolves the current atlas region and wraps with the rendered clip")
	_expect(art.frame_has_ink(first, Vector2(1.5, 1.5)) and not art.frame_has_ink(first, Vector2(0.5, 0.5)) and not art.frame_has_ink(first, Vector2(-1, 1)) and not art.frame_has_ink(first, Vector2(8, 1)), "Alpha masks reject transparent padding, sub-threshold alpha and out-of-atlas coordinates")
	_expect(not art.frame_has_ink(second, second.region.position + Vector2(1.5, 1.5)) and art.frame_has_ink(second, second.region.position + Vector2(3.5, 3.5)), "Animation frames sample atlas offsets rather than reusing the first frame's silhouette")
	var mask: BitMap = art.alpha_masks[path].mask
	art.frame_has_ink(first, Vector2(1.5, 1.5))
	_expect(art.alpha_masks.size() == 1 and art.alpha_masks[path].mask == mask, "Repeated queries reuse one compact mask for the loaded atlas")
	var replacement := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	replacement.fill(Color.TRANSPARENT)
	replacement.set_pixel(2, 2, Color.WHITE)
	art.sources[path] = ImageTexture.create_from_image(replacement)
	var reloaded: Dictionary = art.frame_data("fixture", "move", "S", 0.0)
	_expect(not art.frame_has_ink(reloaded, Vector2(1.5, 1.5)) and art.frame_has_ink(reloaded, Vector2(2.5, 2.5)) and art.alpha_masks[path].mask != mask, "Replacing a texture at the same path invalidates its old alpha mask")
	art.source_bytes[path] = 8 * 4 * 4
	art.begin_frame()
	art.end_frame()
	_expect(art.sources.size() == 1, "Atlases within the budget stay resident after frames that do not draw them")
	art.budget_bytes = 0
	art.begin_frame()
	art.end_frame()
	_expect(art.sources.is_empty() and art.alpha_masks.is_empty(), "Atlas eviction releases its CPU alpha mask with the texture")
	art.budget_bytes = art.CACHE_BUDGET_BYTES
	art.sources[path] = texture
	art.packs[path] = {"4,0,4,4": [Rect2(2, 1, 2, 3), Rect2(0.25, 0.25, 0.5, 0.75)]}
	art._clips.clear()
	var packed: Dictionary = art.frame_data("fixture", "move", "S", 0.6)
	_expect(packed.region == Rect2(2, 1, 2, 3) and art.trimmed_rect(packed, Rect2(10, 20, 40, 40)) == Rect2(20, 30, 20, 30), "Packed frames draw their cropped region at the trimmed place inside the registered frame")
	_expect(art.frame_data("fixture", "move", "S", 0.0).trim == Rect2(0, 0, 1, 1), "Unpacked frames keep the whole registered frame")
	art.reload()
	_expect(art.alpha_masks.is_empty(), "Catalog reload cannot retain stale hit masks")

func _test_extrusion_and_rotation(world) -> void:
	var base: Vector2 = world.cell_base(3, 5)
	var plant := {"id": "plant", "kind": "decor", "art_id": "plant-angular", "x": 3, "y": 5, "facing": "east"}
	_fixture(world, [plant])
	var leaf := _point(world, "plant", "plant-angular", base.y - world.cell * 0.5)
	_expect(leaf.is_finite() and world.object_at(leaf).get("id") == "plant", "A leaf above a plant's ground cell selects its actual owner")
	_expect(leaf.is_finite() and floori((leaf.y - world.floor_origin.y) / world.cell) < 5, "The leaf probe really lies in a different screen tile from its ground anchor")
	probes.plant_leaf = str(leaf)
	var east := _record(world, "plant", "plant-angular")
	world.state.objects[0].facing = "west"
	var west := _record(world, "plant", "plant-angular")
	_expect(east.direction == "E" and west.direction == "W" and east.source_path != west.source_path, "Rotating a prop immediately replaces its directional hit frame before drawing")
	var changed := Vector2(INF, INF)
	var old_bounds: Rect2 = east.rect
	for y in range(int(old_bounds.position.y) + 1, int(old_bounds.end.y), 2):
		for x in range(int(old_bounds.position.x) + 1, int(old_bounds.end.x), 2):
			var point := Vector2(x, y)
			if world.portrait.has_point(point) and _alpha(east, point) > 0.8 and _alpha(west, point) < 0.02 and _raw_owner(world, point).is_empty(): changed = point; break
		if changed.is_finite(): break
	_expect(changed.is_finite() and world.object_at(changed).is_empty(), "A rotated plant no longer selects opaque pixels belonging only to its old facing")
	probes.plant_old_leaf_now_gap = str(changed)
	var gap := Vector2(INF, INF)
	var bounds: Rect2 = west.rect
	for y in range(int(bounds.position.y) + 1, int(bounds.end.y), 3):
		for x in range(int(bounds.position.x) + 1, int(bounds.end.x), 3):
			var candidate := Vector2(x, y)
			if world.portrait.has_point(candidate) and _alpha(west, candidate) < 0.02 and _raw_owner(world, candidate).is_empty(): gap = candidate; break
		if gap.is_finite(): break
	_expect(gap.is_finite() and world.object_at(gap).is_empty(), "Transparent padding inside a registered plant rectangle cannot select the ground-tile owner")
	probes.plant_transparent_padding = str(gap)

func _test_painter_order_and_blockers(world) -> void:
	var seat := {"id": "back-seat", "kind": "seat", "x": 3, "y": 5, "facing": "south"}
	var barrel := {"id": "front-barrel", "kind": "decor", "art_id": "barrel-wood", "x": 3, "y": 6, "facing": "south"}
	_fixture(world, [barrel, seat]) # Intentionally reverse state order.
	var back := _record(world, "back-seat", "seat-stool-seat")
	var front := _record(world, "front-barrel", "barrel-wood")
	var opaque := _overlap(world, back, front, true)
	var clear := _overlap(world, back, front, false)
	_expect(opaque.is_finite() and world.object_at(opaque).get("id") == "front-barrel", "Painter-depth order selects the front barrel over an opaque overlapping stool regardless of state order")
	_expect(clear.is_finite() and world.object_at(clear).get("id") == "back-seat", "Transparent pixels of a front sprite fall through to the visible owned object behind it")
	probes.overlap_front = str(opaque)
	probes.overlap_transparent = str(clear)
	var visitor := {"id": "visitor", "art_id": "customer-rosa", "x": 3, "y": 5, "facing": "south", "phase": "waiting", "visual_phase": "seated-wait-empty", "render_offset_y": 0.0, "elapsed": 0.0, "preference_phase": "active", "preferred_recipe": "salmon_nigiri", "restless": false}
	_fixture(world, [seat], [visitor])
	back = _record(world, "back-seat", "seat-stool-seat")
	front = _record(world, "visitor", "customer-rosa")
	opaque = _overlap(world, back, front, true)
	_expect(opaque.is_finite() and world.object_at(opaque).get("id") == "visitor", "An opaque guest's body picks the guest (#90), not the stool hidden behind it")
	probes.guest_blocker = str(opaque)
	_expect(not world.sprite_hits().any(func(record):return str(record.art_id).begins_with("wall-")), "The approved edge-to-edge room has no perimeter wall intercepting scene selection")

func _test_camera_and_clips(world) -> void:
	var plant := {"id": "plant", "kind": "decor", "art_id": "plant-angular", "x": 3, "y": 5, "facing": "east"}
	_fixture(world, [plant])
	var point := _point(world, "plant")
	world.state.camera = {"x": 0.35, "y": 0.25}
	var shifted: Vector2 = point - Vector2(0.35, 0.25) * world.cell
	_expect(world.object_at(shifted).get("id") == "plant", "A camera change invalidates hit geometry immediately without waiting for a rendered frame")
	world.size = Vector2(1280, 720)
	world.update_layout()
	var narrow := _point(world, "plant")
	_expect(narrow.is_finite() and world.object_at(narrow).get("id") == "plant", "Landscape resizing rebuilds the sprite's registered hit rectangle at the new tile pitch")
	_expect(world.object_at(Vector2(world.portrait.position.x - 1, narrow.y)).is_empty() and world.object_at(Vector2(world.portrait.end.x + 1, narrow.y)).is_empty() and world.object_at(Vector2(-1, narrow.y)).is_empty(), "Letterbox and Control bounds cannot select extruded off-portrait sprite pixels")

func _test_app_gestures() -> void:
	var app = APP.instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await _frames()
	app.session = Session.new_session(41, {"starting_coins": 5000})
	app.session.command({"type": "room_enter", "room": "2,3"})
	app.grid_screen.hide(); app.world.visible = true
	app._editor_command({"type": "set_mode", "mode": "edit"})
	var placed: Dictionary = app._editor_command({"type": "editor_place", "inventory_id": "plant-angular", "x": 2, "y": 4})
	_expect(placed.get("ok", false), "The leaf-drag regression buys a plant through the public palette: %s" % placed)
	var plant_id := ""
	for object in app.session.snapshot().objects:
		if object.get("inventory_id") == "plant-angular" and int(object.x) == 2 and int(object.y) == 4: plant_id = str(object.id)
	app._editor_command({"type": "editor_select", "id": null})
	app._refresh()
	app._layout()
	await _frames()
	var ground: Vector2 = app.world.cell_base(2, 4)
	var leaf := _point(app.world, plant_id, "plant-angular", ground.y - app.world.cell * 0.5, app)
	_expect(leaf.is_finite() and app._object_at(leaf).get("id") == plant_id, "The actual app controller delegates a visible raised leaf to renderer picking")
	if not leaf.is_finite():
		app.queue_free()
		await _frames()
		return
	var saved_position: Vector2 = app.world.position
	var saved_scale: Vector2 = app.world.scale
	app.world.position += Vector2(7, 11)
	app.world.scale = Vector2(0.85, 0.9)
	var transformed: Vector2 = app.get_global_transform().affine_inverse() * app.world.get_global_transform() * leaf
	_expect(app._object_at(transformed).get("id") == plant_id, "Root-to-world conversion honors the actual translated and scaled CanvasItem transform")
	app.world.position = saved_position
	app.world.scale = saved_scale
	await _capture(app, "01-leaf-before-selection")
	await _touch(app, leaf, true)
	await _touch(app, leaf, false)
	await _capture(app, "02-leaf-selected")
	_expect(app.session.snapshot().editor.selected_id == plant_id, "A short tap on the visible leaf selects the actual plant")
	leaf = _point(app.world, plant_id, "plant-angular", ground.y - app.world.cell * 0.5, app)
	var finish: Vector2 = leaf + Vector2(app.world.cell, 0)
	await _touch(app, leaf, true)
	_expect(app.gesture_kind == "object" and app.gesture_grab_offset.y < -0.5, "Beginning a selected leaf drag captures its above-ground grab offset in tile units")
	await _drag(app, leaf, finish)
	await _capture(app, "03-leaf-drag-preview")
	_expect(app.world.editor_preview.get("x") == 3 and app.world.editor_preview.get("y") == 4 and app.world.editor_preview.get("valid", false), "The leaf-drag preview moves the ground root by one tile without snapping it to the pointer's upper tile")
	await _touch(app, finish, false)
	await _capture(app, "04-leaf-moved-one-tile")
	var plant := _object(app.session.snapshot(), plant_id)
	_expect(int(plant.x) == 3 and int(plant.y) == 4 and app.session.snapshot().editor.selected_id == plant_id and app.gesture_grab_offset.is_zero_approx(), "Releasing the leaf drag commits exactly one ground tile and clears the gesture offset")
	var snapshot: Dictionary = app.session.save_data()
	var beige: Vector2 = app.editor_ui.inventory_backing.get_global_rect().end - Vector2(3, 80) * app.editor_ui.unit
	await _touch(app, beige, true)
	await _drag(app, beige, beige + Vector2(app.world.cell, 0))
	await _touch(app, beige + Vector2(app.world.cell, 0), false)
	_expect(app.session.save_data() == snapshot and app.pointer == -1 and app.armed_item.is_empty(), "The cream palette backdrop retains native input ownership and cannot pick or drag sprites behind it")
	var empty: Vector2 = app.world.cell_base(6, 3)
	_expect(app.world.object_at(empty).is_empty(), "The deselection probe lands on an actually empty rendered floor pixel")
	await _touch(app, empty, true)
	await _touch(app, empty, false)
	_expect(str(app.session.snapshot().editor.selected_id).is_empty(), "An empty floor tap deselects rather than selecting an object's invisible ground rectangle")
	probes.native_leaf_source = str(leaf)
	probes.native_leaf_destination = str(finish)
	probes.native_canvas_size = str(app.size)
	app.queue_free()
	await _frames()

func _capture(app, name: String) -> void:
	var destination := OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	if destination.is_empty() or DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(destination)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image.save_png(destination.path_join(name + ".png")) == OK, "The actual native %s view exports review pixels" % name)

func _frames(count := 3) -> void:
	for index in range(count): await process_frame

func _touch(app, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = app.get_viewport_transform() * point
	event.index = 29
	event.pressed = down
	Input.parse_input_event(event)
	await _frames(2)

func _drag(app, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = app.get_viewport_transform() * to
	event.relative = app.get_viewport_transform().basis_xform(to - from)
	event.index = 29
	Input.parse_input_event(event)
	await _frames(2)
