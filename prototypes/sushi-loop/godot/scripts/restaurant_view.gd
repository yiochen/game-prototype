extends Control
const FloorPattern = preload("res://scripts/floor_pattern.gd")
var floor_visuals_active := true
## Shared scene/gallery renderer for the approved Faceted #33 asset library.
## Ground cells are square; every full sprite uses its authored 128px root/pitch.

const Doorway = preload("res://scripts/doorway.gd")
const EntranceCurtain = preload("res://scripts/entrance_curtain.gd")
const ArtBook = preload("res://scripts/art_book.gd")
const Typography = preload("res://scripts/typography.gd")
const GroundShadows = preload("res://scripts/ground_shadows.gd")
const Expansion = preload("res://scripts/expansion_book.gd")
const TipArt = preload("res://scripts/tip_art.gd")
const ShipArt = preload("res://scripts/ship_art.gd")
## Dock ship (#28): hull 1.11 cells tall, centred 0.23 cells above its ground point.
const DOCK_HULL_CELLS := 1.11
const DOCK_HULL_LIFT := 0.23
var clearance_selected := ""
var clearance_removals: Array = []
var dock_reveal_started := -1.0
const INK := Color("253b3b")
const NIGHT := Color("103d4b")
const PAPER := Color("ffefcf")
const LOCKED_TRASH_TINT := Color(0.58,0.58,0.58,1.0)
const COVER_FADE_SECONDS := .18
const DIRECTIONS := {"north": Vector2.UP, "south": Vector2.DOWN, "east": Vector2.RIGHT, "west": Vector2.LEFT}
const BELT_FACING := {"east": "S", "north": "E", "west": "N", "south": "W"}
const CORNER_FACING := {
	"south:east": ["belt-corner-n-e", "S"], "east:north": ["belt-corner-n-e", "E"],
	"north:west": ["belt-corner-n-e", "N"], "west:south": ["belt-corner-n-e", "W"],
	"west:north": ["belt-corner-e-n", "S"], "south:west": ["belt-corner-e-n", "E"],
	"east:south": ["belt-corner-e-n", "N"], "north:east": ["belt-corner-e-n", "W"],
}
const FACING := {"north": "N", "east": "E", "south": "S", "west": "W"}
const CUSTOMERS := ["customer-rosa", "customer-ellis", "customer-samir", "customer-june"]
const BUBBLE_ATTACHMENT := Vector2(0, -172) # Fixed C125 head clearance, logical pixels.
const INACTIVE_TINT := Color(0.56, 0.62, 0.65, 0.82)
const DISHES := {"salmon_nigiri": "dish-salmon", "cucumber_maki": "dish-cucumber", "eel_nigiri": "dish-eel"}
var native_composition_enabled := true
var _native_world_clone := false
# Native pixels per source Control pixel, for fixed editor-marker sizes.
var _native_screen_pixel_scale := 1.0
var _native_world_layer: Node
var _native_world_controller: Node
var art = ArtBook.new()
var state: Dictionary = {}
var portrait := Rect2()
var floor_origin := Vector2.ZERO
var safe_top := 0.0
var sky_height := 0.0
var diagnostic_header_height := 0.0
var sky_texture: Texture2D
var cell := 76.0
var show_gallery := false
var time := 0.0
var sale_pops: Array = []
## #61 presentation-only tip effects (tosses, jar flights, popups, reactions).
var tip_effects: Array = []
var recipe_shakes: Dictionary = {}
const DISH_FLIGHT_SECONDS := 0.34
var dish_flights: Array = []
var meal_attachments: Dictionary = {}
const RecipeArt = preload("res://scripts/recipe_art.gd")
var reduced_motion := false
var editor_preview: Dictionary = {}
var editor_selection_alpha := 1.0
var font: Font
var heading: Font
var _hit_records: Array[Dictionary] = []
var _hit_signature: Array = []
var _capture_hits := false
var _record_only := false
## Belt links are linear scans of every object. State cannot change within one
## draw or picking pass, so each belt resolves its links once per pass.
var _belt_links: Dictionary = {}
var _belt_links_active := false
var _current_owner := ""
var ground_shadows_enabled := true
var _collect_ground_shadows := false
## Set while the one item pass also hands shadow casters to the ground shadows.
var _cast_shadows := false
## The game sets this while a full-screen scene (Workshop, dive) hides the room.
var covered := false
## Phone frame cost (#88): the floor, street and backdrop, and the lantern glow, are the same
## every frame until what they depend on changes. Their draw commands are recorded once and
## replayed; `_ops` collects them while a section records.
var _ops: Variant = null
var _floor_ops: Array = []
var _floor_key: Array = []
var _glow_ops: Array = []
var _glow_key: Array = []
var _shadow_kind := ""
var _ground_shadows: Node

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	font = Typography.body()
	heading = Typography.heading()
	sky_texture = load("res://assets/ui/night-sky.png")
	if not _native_world_clone:
		art.reload()
	if not native_composition_enabled:
		_ground_shadows = GroundShadows.new()
		add_child(_ground_shadows)
	if native_composition_enabled:
		var helper_path: String = get_script().resource_path.get_base_dir().path_join("native_world_layer.gd")
		_native_world_layer = load(helper_path).new()
		add_child(_native_world_layer)
		_native_world_layer.initialize(self)

func _process(_delta: float) -> void:
	if native_composition_enabled and _native_world_layer != null:
		_native_world_layer.sync()

func update_layout() -> void:
	var physical := maxf(.001,get_viewport_transform().get_scale().x)
	var width := minf(size.x,maxf(320.0/physical,size.y * 9.0 / 16.0))
	portrait = Rect2((size.x - width) * 0.5, 0, width, size.y)
	var floor_data: Dictionary = state.get("floor", {})
	cell = width / float(floor_data.get("viewport_columns", floor_data.get("columns", 7)))
	# A guest room (#89) shows its side walls too: 7 tiles plus a wall strip each side.
	if _is_room(): cell = width / (float(floor_data.get("columns", 7)) + 2.0 * ROOM_WALL)
	# Full-width scenery begins below a quiet, fixed camera-clearance strip.
	var unit := width / 720.0
	sky_height = 0.0 if show_gallery else maxf(80.0 * unit, safe_top + maxf(12.0 * unit, diagnostic_header_height))
	floor_origin = portrait.position + Vector2(ROOM_WALL * cell if _is_room() else 0.0, sky_height)
	if state.get("expansion",{}).get("enabled",false): cell = maxf(cell,(portrait.size.y-sky_height)/float(floor_data.rows))
	queue_redraw()

# ---------------------------------------------------------------- guest room (#89)
## The approved preview's layout (design/guest-room-89-preview/app.js), in floor
## cells: side walls in a strip ROOM_WALL tiles wide, the south wall just below
## the floor, a boardwalk street STREET tiles deep fading into the night.
const ROOM_WALL := 0.42
const ROOM_SOUTH := 0.13
const ROOM_STREET := 2.5
const ROOM_NIGHT := Color("151b3c")
## Kit pieces face into the room from each wall.
const ROOM_FACE := {"N": "S", "S": "N", "W": "E", "E": "W"}
## Street dressing: [sprite, x, rows below the floor's last row + 1].
const ROOM_STREET_PROPS := [["room-street-lantern", 0.1, 0.25], ["room-street-lantern", 5.9, 0.25],
	["room-street-lantern", 1.6, 1.45], ["room-street-lantern", 4.6, 1.45], ["room-planter", 0.15, 1.5], ["room-bench", 5.65, 1.5]]

func _is_room() -> bool:
	return not state.get("room", {}).is_empty()

func _room_top() -> float:
	return float(state.floor.get("backdrop_rows", 3))

## The row just past the room's floor, where the street starts.
func _room_bottom() -> float:
	return _room_top() + 7.0

func _room_door() -> Dictionary:
	return state.room.get("door", {})

func _room_slot(wall: String, at: int) -> Vector2:
	var top := _room_top()
	match wall:
		"N": return Vector2(at, top - 0.5)
		"S": return Vector2(at, _room_bottom() - 0.5 + ROOM_SOUTH)
		"W": return Vector2(-0.5 - ROOM_WALL * 0.5, top + at)
		_: return Vector2(6.5 + ROOM_WALL * 0.5, top + at)

## The street under everything, then the night it fades into.
func _room_ground() -> void:
	_op(draw_rect.bind(Rect2(Vector2.ZERO, size), ROOM_NIGHT))
	var bottom := _room_bottom()
	for y in range(int(bottom) - 1, int(ceil(bottom + ROOM_STREET)) + 1):
		for x in range(-1, 8): sprite("room-boardwalk", cell_base(x, y))
	var fade_top := cell_base(0, bottom + ROOM_STREET - 1.6).y
	var fade_end := cell_base(0, bottom + ROOM_STREET - 0.3).y
	var clear := Color(ROOM_NIGHT, 0.0)
	_op(draw_polygon.bind(PackedVector2Array([Vector2(0, fade_top), Vector2(size.x, fade_top), Vector2(size.x, fade_end), Vector2(0, fade_end)]),
		PackedColorArray([clear, clear, ROOM_NIGHT, ROOM_NIGHT])))
	_op(draw_rect.bind(Rect2(0, fade_end, size.x, maxf(0.0, size.y - fade_end)), ROOM_NIGHT))

## Draw now, and keep the command when a still section is recording.
func _op(command: Callable) -> void:
	command.call()
	if _ops != null: _ops.append(command)

## Draws a still section from its recorded commands while `key` holds, else records it anew.
func _still(key: Array, section: Callable, store: String) -> void:
	var recorded: Array = get(store)
	if key == get(store.replace("_ops", "_key")) and not recorded.is_empty():
		for command: Callable in recorded: command.call()
		return
	_ops = []
	section.call()
	set(store, _ops)
	set(store.replace("_ops", "_key"), key)
	_ops = null

## Walls, door, hatches and street props, depth-sorted with everything else.
func _room_plan() -> Array:
	var result: Array = []
	var top := _room_top()
	var bottom := _room_bottom()
	var door := _room_door()
	# The south wall sorts on its own line, the door's threshold: guests inside
	# stay behind it, and a guest on the door step or the street draws in front.
	var threshold := _room_slot("S", 0).y
	var hatches: Array = state.room.get("hatches", [])
	var is_door := func(wall: String, at: int) -> bool: return door.get("wall") == wall and int(door.get("at", -1)) == at
	for y in 7:
		for wall in ["W", "E"]:
			if is_door.call(wall, y): continue
			result.append(_room_piece("room-wall" if y % 2 else "room-wall-post", _room_slot(wall, y), top + y + 0.45, 6, "E"))
	var south_hatch := {}
	for hatch in hatches:
		if hatch.wall == "S": south_hatch[int(hatch.at)] = true
	for x in 7:
		if is_door.call("S", x) or south_hatch.has(x): continue
		result.append(_room_piece("room-wall" if x % 2 else "room-wall-post", _room_slot("S", x), threshold, 6))
	for wall in ["W", "E"]: result.append(_room_piece("room-corner", Vector2(_room_slot(wall, 0).x, _room_slot("S", 0).y), threshold, 6))
	if not door.is_empty():
		var at := int(door.at)
		var slot := _room_slot(door.wall, at)
		var depth: float = top - 0.6 if door.wall == "N" else threshold if door.wall == "S" else top + at
		result.append(_room_piece("room-door", slot, depth, 7, ROOM_FACE[door.wall]))
		var across: bool = door.wall in ["N", "S"]
		for side in [-1.0, 1.0]:
			var lantern := slot + (Vector2(0.8 * side, 0.1) if across else Vector2(0.0, 0.8 * side))
			var prop := _prop("lantern-gold", lantern.x, lantern.y, "static")
			prop.depth = depth + (0.0 if across else 0.8 * side)
			prop.priority = 8
			result.append(prop)
	for hatch in hatches:
		var at := int(hatch.at)
		var position: Vector2
		match hatch.wall:
			"N": position = Vector2(at, top - 0.86)
			"S": position = _room_slot("S", at)
			"W": position = Vector2(-0.7, top + at)
			_: position = Vector2(6.7, top + at)
		var depth: float = top - 1.0 if hatch.wall == "N" else threshold if hatch.wall == "S" else top + at
		result.append(_room_piece("room-hatch-%s" % hatch.kind, position, depth, 7, ROOM_FACE[hatch.wall]))
	for entry in ROOM_STREET_PROPS:
		var x := float(entry[1])
		var row := bottom + float(entry[2])
		if door.get("wall") == "S" and absf(x - float(door.at)) < 1.1 and row < bottom + 1.0: continue
		result.append(_room_piece(str(entry[0]), Vector2(x, row), row, 1))
	return result

func _room_piece(key: String, at: Vector2, depth: float, priority := 6, direction := "S") -> Dictionary:
	return {"kind": "sprite", "key": key, "base": cell_base(at.x, at.y), "clip": "static", "direction": direction, "depth": depth, "priority": priority}

## Warm light round the street lanterns, kept off the room itself.
func _room_glow() -> void:
	var limit := cell_base(0, _room_bottom() - 0.5 + ROOM_SOUTH + 0.15).y
	var floor_limit := cell_base(0, _room_bottom() + ROOM_STREET - 0.9).y
	# Every ring of every lantern in one triangle list: one server call when replayed.
	var all_points := PackedVector2Array()
	var all_indices := PackedInt32Array()
	for entry in ROOM_STREET_PROPS:
		if entry[0] != "room-street-lantern": continue
		var centre := cell_base(float(entry[1]), _room_bottom() + float(entry[2]))
		var radius := cell * 1.3
		for ring in 6:
			var r := radius * (1.0 - float(ring) / 6.0)
			var points := PackedVector2Array()
			for i in 24:
				var p := centre + Vector2.from_angle(TAU * i / 24.0) * r
				points.append(Vector2(p.x, clampf(p.y, limit, floor_limit)))
			var offset := all_points.size()
			for index in Geometry2D.triangulate_polygon(points): all_indices.append(index + offset)
			all_points.append_array(points)
	if all_points.is_empty(): return
	var colors := PackedColorArray(); colors.resize(all_points.size()); colors.fill(Color(1.0, 0.63, 0.24, 0.035))
	_op(RenderingServer.canvas_item_add_triangle_array.bind(get_canvas_item(), all_indices, all_points, colors))

func hud_area() -> Rect2:
	return Rect2(portrait.position + Vector2(0, sky_height), portrait.size - Vector2(0, sky_height))

func _sky() -> void:
	if sky_height <= 0.0 or sky_texture == null: return
	var target := Rect2(portrait.position, Vector2(portrait.size.x, sky_height))
	# Crop the opaque generated sky uniformly; never flatten its stars/facets.
	var dimensions := sky_texture.get_size()
	var scale_value := maxf(target.size.x / dimensions.x, target.size.y / dimensions.y)
	var source_size := target.size / scale_value
	draw_texture_rect_region(sky_texture, target, Rect2((dimensions - source_size) * 0.5, source_size))

func cell_base(x: float, y: float) -> Vector2:
	var camera: Dictionary = state.get("camera", {"x": 0.0, "y": 0.0})
	return floor_origin + Vector2(x + 0.5 - float(camera.x), y + 0.5 - float(camera.y)) * cell

func sprite(identity: String, base: Vector2, clip := "static", direction := "S", seconds := 0.0, tile_pixels := -1.0, tint := Color.WHITE) -> void:
	if _capture_hits and painting_floor():
		tint.a *= .65 if identity.begins_with("garbage-") else .28
	var pitch := cell if tile_pixels < 0.0 else tile_pixels
	var registered: Rect2 = art.registered_rect(identity,base,pitch,clip,direction)
	if not registered.intersects(portrait): return
	if _cast_shadows and _shadow_kind in ["belt", "seat", "chef", "customer", "board", "sprite"] and not identity.begins_with("dish-") and not identity.begins_with("wall-") and art.objects.has(identity):
		_ground_shadows.add_caster(identity, base, pitch, direction)
	if _collect_ground_shadows:
		# Shadow proxies need neither an animation atlas lookup nor a sprite rect.
		if _shadow_kind in ["belt", "seat", "chef", "customer", "board", "sprite"] and not identity.begins_with("dish-") and not identity.begins_with("wall-") and art.objects.has(identity):
			_ground_shadows.add_caster(identity, base, pitch, direction)
		return
	if not (_capture_hits and _keeps_hits()):
		# Nothing records this sprite for picking: draw it without frame_data's dictionary.
		if _record_only: return
		var drawn := art.frame_draw(identity, clip, direction, seconds)
		if drawn.is_empty(): return
		var trim: Rect2 = drawn[2]
		var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
		var lean_texture: Texture2D = drawn[0]
		if _native_world_clone: lean_texture = _native_world_controller.native_sprite_texture(identity, lean_texture)
		draw_texture_rect_region(lean_texture, target, drawn[1], tint, false)
		if _ops != null: _ops.append(draw_texture_rect_region.bind(lean_texture, target, drawn[1], tint, false))
		return
	var data: Dictionary = art.frame_data(identity, clip, direction, seconds)
	if not data.is_empty():
		var destination: Rect2 = art.trimmed_rect(data, registered)
		if _capture_hits:
			_hit_records.append({"owner_id": _current_owner, "art_id": identity, "clip": clip, "direction": direction, "frame": data.frame, "frames": data.frames, "texture": data.texture, "source_path": data.source_path, "region": data.region, "rect": destination, "tint": tint})
		if not _record_only:
			var draw_texture: Texture2D = data.texture
			if _native_world_clone:
				draw_texture = _native_world_controller.native_sprite_texture(identity, draw_texture)
			draw_texture_rect_region(draw_texture, destination, data.region, tint, false)
			if _ops != null: _ops.append(draw_texture_rect_region.bind(draw_texture, destination, data.region, tint, false))

func caption(text: String, at: Vector2, pixels: int = 30, color := INK, use_heading := false) -> void:
	draw_string(heading if use_heading else font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, pixels), color)

func _draw() -> void:
	if font == null:
		return
	if native_composition_enabled and not show_gallery and _native_world_layer != null:
		# Visuals use the identical world pass in the native viewport. Picking
		# remains the original pass at actual screen-space roots and rectangles.
		draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
		# Picking resolves lazily through _ensure_sprite_hits on actual input;
		# rebuilding a second full sprite pass here costs every idle frame.
		return
	if _native_world_clone:
		_native_world_controller.begin_native_frame()
	art.begin_frame()
	_hit_records.clear()
	_hit_signature.clear()
	_begin_belt_links()
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	if show_gallery:
		_gallery()
	else:
		_room()
		_sky()
	_end_belt_links()
	art.end_frame()
	if _native_world_clone:
		_native_world_controller.end_native_frame()

func _room() -> void:
	if state.is_empty():
		return
	# The floor, street and backdrop: recorded, and replayed until their inputs change.
	var still := [size, cell, floor_origin, portrait, state.camera, state.floor, state.get("room", {}).get("door", {}), state.get("floor_styles", {}).get("painted", {}), state.get("expansion", {}).get("enabled", false), _is_room()]
	if not state.get("expansion", {}).get("enabled", false): still.append(state.get("expansion", {}))
	_still(still, _room_floor, "_floor_ops")
	if not clearance_selected.is_empty():
		var selected := Expansion.patch(clearance_selected,state.floor)
		if not selected.is_empty():
			var top := cell_base(float(selected.x)-0.5,float(selected.y)-0.5)
			draw_rect(Rect2(top,Vector2(float(selected.w),float(selected.h))*cell),Color(.80,.90,.62,.55))
	_room_items()

func _room_floor() -> void:
	if _is_room(): _room_ground()
	else: _op(draw_rect.bind(portrait, Color("e9cda3")))
	var camera: Dictionary = state.camera
	var rows := int(state.floor.rows)
	var columns := int(state.floor.world_columns)
	# One continuous authored floor extends into the adjoining restaurant. Tile
	# borders are part of the approved native art, not a realistic floor texture.
	var expanded: bool = state.get("expansion",{}).get("enabled",false)
	var usable_state := {"expansion":state.get("expansion",{})}
	var painted: Dictionary = state.get("floor_styles",{}).get("painted",{})
	for y in range(int(state.floor.get("backdrop_rows", 3)), rows):
		for x in range(columns):
			var base := cell_base(x, y)
			if not portrait.intersects(Rect2(base - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)):
				continue
			# Clearance availability is indicated on the object, never its tile.
			var tint := Color.WHITE if expanded or Expansion.usable(usable_state,state.floor,Vector2i(x,y)) else Color("e8e3d9")
			var identity := "floor-cream" if expanded or _is_room() else ("floor-blue-wave" if y == rows - 1 else "floor-cream")
			var pattern: String = "cream" if painted.is_empty() else painted.get("%s,%s"%[x,y],"cream")
			if pattern == "cream": sprite(identity, base, "static", "S", 0.0, -1.0, tint)
			else: _op(draw_texture_rect.bind(FloorPattern.texture(pattern),Rect2(base-Vector2.ONE*cell*.5,Vector2.ONE*cell),false))
	for piece in backdrop_plan():
		sprite(piece.key, piece.base)

func _room_items() -> void:
	var items := render_plan()
	if ground_shadows_enabled and _ground_shadows != null and not painting_floor():
		var floor_start := cell_base(0, float(state.floor.get("backdrop_rows", 3)) - 0.5).y
		# One item pass both draws and hands the casters over: the receiver texture is drawn
		# first and filled when its viewport renders, after this pass has finished.
		_ground_shadows.begin(size, cell, floor_start)
		draw_texture_rect(_ground_shadows.texture(), Rect2(Vector2.ZERO, Vector2(_ground_shadows.viewport.size) / GroundShadows.RESOLUTION), false)
		_cast_shadows = true
	elif _ground_shadows != null:
		_ground_shadows.set_active(false)
	_editor_ground()
	_render_room_items(items)
	if _cast_shadows:
		_cast_shadows = false
		_ground_shadows.finish()
	_editor_ghost()
	if _is_room(): _still([cell, floor_origin, state.camera, _room_top()], _room_glow, "_glow_ops")
	_draw_dish_flights()
	_belt_target_overlay()
	_customer_selection_overlay()
	# Thought/reaction art is a final feedback layer, following the same saved
	# visual offset as its customer while remaining readable above furniture.
	for customer in state.get("customers", []):
		_feedback_at(customer, cell_base(float(customer.x), float(customer.y)), cell)
	for pop in sale_pops:
		var age := time - float(pop.time)
		if age >= 0.0 and age < 0.9:
			# Sales show the cash note rising above the guest with the same
			# timing and quiet fade as the earlier coin.
			var t := 0.0 if reduced_motion else age / 0.9
			var grow := minf(1.0, 0.3 + 3.0 * t)
			sprite("cash-pop", cell_base(float(pop.x), float(pop.y)) - Vector2(0, cell * (1.1 + 0.3 * t)), "static", "S", 0.0, cell * 0.75 * grow, Color(1, 1, 1, 1.0 - age / 0.9))
	TipArt.draw_overlay(self)

func _render_room_items(items: Array = []) -> void:
	# Rendering and picking share this exact pass, including sprite frame,
	# attachment geometry and painter order. Other decorative/editor layers
	# never enter its ownership records.
	_hit_records.clear()
	_capture_hits = true
	if items.is_empty(): items = render_plan()
	for item in items:
		if _lifted_item(item): continue
		_shadow_kind = str(item.kind)
		_current_owner = str(item.get("owner_id", ""))
		if item.kind in ["belt", "dish", "chef", "seat", "board", "customer"]:
			_current_owner = str(item.value.get("id", ""))
		match item.kind:
			"belt": _belt(item.value)
			"dish": _dish(item.value)
			"sprite":
				sprite(item.key, item.base, item.get("clip", "static"), item.get("direction", "S"), float(item.get("seconds",0.0 if reduced_motion else float(state.elapsed))), -1.0, item.get("tint",Color.WHITE))
				if item.key == "workshop-hut": _hut_outline(item)
			"chef": _chef(item.value)
			"seat": _seat_at(item.value, cell_base(float(item.value.x), float(item.value.y)), cell)
			"board": _board(item.value)
			"customer": _customer(item.value)
			"curtain": EntranceCurtain.draw_front(self, item.base)
			"ship": _dock_ship(item)
			"cash":
				# Cash is tapped through its own hit test, never sprite picking,
				# so a pile neither selects nor hides the furniture behind it.
				if not _record_only and not _collect_ground_shadows:
					_capture_hits = false
					TipArt.draw_pile(self, item.value)
					_capture_hits = true
	_capture_hits = false
	_current_owner = ""
	if _keeps_hits(): _hit_signature = _geometry_signature()

## Taps are resolved on the on-screen view (_ensure_sprite_hits). Its native-pixel copy
## only draws: it keeps no pick records and never hashes the state to stamp them.
func _keeps_hits() -> bool:
	return not _native_world_clone

## Landmarks are interactable in Live once the dock is open: they carry the
## approved cyan outline (baked), like tip piles. Edit mode shows them plain.
func landmarks_interactable() -> bool:
	return state.get("mode") == "live" and state.get("expansion", {}).get("dock_open", false) and not dock_revealing()

func _dock_ship(item: Dictionary) -> void:
	var hull_px := cell * DOCK_HULL_CELLS
	var centre: Vector2 = item.base - Vector2(0, cell * DOCK_HULL_LIFT)
	var tiers: Dictionary = state.get("workshop", {}).get("gear", {}).get("tiers", {})
	if _collect_ground_shadows or _record_only:
		pass
	elif landmarks_interactable(): ShipArt.draw_dock(self, centre, hull_px, tiers)
	else:
		draw_set_transform(centre + Vector2(0, hull_px * .42), 0, Vector2(1, .32))
		draw_circle(Vector2.ZERO, hull_px * .42, Color(.24, .14, .05, .16))
		draw_set_transform(Vector2.ZERO)
		ShipArt.draw(self, centre, hull_px, tiers)
	if _capture_hits and _keeps_hits():
		# Picked by its pixels, like every sprite: the composed dock image has the ship's silhouette.
		var placed := ShipArt.dock(centre, hull_px, tiers)
		var tex: Texture2D = placed[0]
		_hit_records.append({"owner_id": str(item.owner_id), "art_id": "submarine-yellow", "clip": "static", "direction": "S", "frame": 0, "frames": 1,
			"texture": tex, "source_path": tex.resource_path, "region": Rect2(Vector2.ZERO, tex.get_size()), "rect": placed[1], "tint": Color.WHITE})

func _hut_outline(item: Dictionary) -> void:
	if _collect_ground_shadows or _record_only or not landmarks_interactable(): return
	var registered: Rect2 = art.registered_rect(item.key, item.base, cell, item.get("clip", "static"), "S")
	var tex := ShipArt.texture("hut-outline.png")
	var pad := float(ShipArt.layout().hut_outline_pad) * registered.size.x / 384.0
	draw_texture_rect(tex, Rect2(registered.position - Vector2(pad, pad), registered.size + Vector2(pad, pad) * 2), false)

func _lifted_item(item: Dictionary) -> bool:
	var identity := str(editor_preview.get("lifted_id", ""))
	if identity.is_empty(): return false
	var value: Dictionary = item.get("value", {})
	if str(value.get("id", item.get("owner_id", ""))) == identity: return true
	return item.kind == "customer" and value.get("seat_id") == identity and (value.get("phase") in ["waiting", "eating"] or value.get("visual_phase") == "stand-up")

func _geometry_signature() -> Array:
	return [state.hash(), floor_visuals_active, editor_preview.hash(), portrait, floor_origin, cell, size, reduced_motion, show_gallery, time, art.revision]

func _ensure_sprite_hits() -> void:
	if _hit_signature == _geometry_signature(): return
	if show_gallery or state.is_empty():
		_hit_records.clear()
		_hit_signature = _geometry_signature()
		return
	# Headless tests do not receive CanvasItem._draw. Input can also arrive
	# after camera/layout/state changed but before the next rendered frame.
	# Resolve the same item pass without invoking any drawing primitives.
	_record_only = true
	_begin_belt_links()
	_render_room_items()
	_end_belt_links()
	_record_only = false

func sprite_hits() -> Array[Dictionary]:
	_ensure_sprite_hits()
	return _hit_records.duplicate(true)

func _curtain_hides_hit(item: Dictionary, point: Vector2) -> bool:
	if not Doorway.enabled(state.get("floor", {})): return false
	for guest in state.get("customers", []):
		if guest.id == item.owner_id and float(guest.y) + float(guest.get("render_offset_y", 0)) < float(state.floor.entrance.y) + Doorway.CURTAIN_OFFSET:
			return EntranceCurtain.covers(self, point, cell_base(4.5, 2.5))
	return false

## #61 Live tap targets, tested before sprite picking so furniture or guests
## in front never make cash, the jar or a tea request unreachable. Cash first
## (front rows first), then the jar, then a guest asking for tea.
func tip_target_at(point: Vector2) -> Dictionary:
	if show_gallery or state.is_empty() or not hud_area().has_point(point): return {}
	# The tea bubble itself draws over everything, so it is tested first.
	for customer in state.get("customers", []):
		if customer.get("tea_phase") != "requested": continue
		if tea_bubble_centre(customer).distance_to(point) <= maxf(cell * TipArt.TEA_RIM_CELLS * 1.4, 24.0 / maxf(.001, get_viewport_transform().get_scale().x)):
			return {"kind": "tea", "customer_id": str(customer.id)}
	var tips: Dictionary = state.get("tips", {})
	var piles: Array = tips.get("cash", []).duplicate()
	piles.sort_custom(func(a, b): return int(a.y) > int(b.y))
	for pile in piles:
		var base := cell_base(float(pile.x), float(pile.y))
		if Rect2(base - Vector2(0.5, 0.72) * cell, Vector2(1.0, 1.0) * cell).has_point(point):
			return {"kind": "cash", "x": int(pile.x), "y": int(pile.y)}
	var jar: Dictionary = tips.get("jar", {})
	if jar.get("placed", false) and int(jar.get("balance", 0)) > 0:
		var base := cell_base(float(jar.x), float(jar.y))
		if Rect2(base - Vector2(0.45, 1.5) * cell, Vector2(0.9, 1.95) * cell).has_point(point): return {"kind": "jar"}
	for customer in state.get("customers", []):
		if customer.get("tea_phase") != "requested": continue
		var base := cell_base(float(customer.x) + float(customer.get("render_offset_x", 0)), float(customer.y) + float(customer.get("render_offset_y", 0)))
		if Rect2(base - Vector2(0.5, 2.0) * cell, Vector2(1.0, 2.3) * cell).has_point(point): return {"kind": "tea", "customer_id": str(customer.id)}
	return {}

## Centre of a guest's tea request bubble, matching _feedback_at and TipArt.draw_tea_ask.
func tea_bubble_centre(customer: Dictionary) -> Vector2:
	var base := cell_base(float(customer.x), float(customer.y))
	return base + customer_pose_offset(customer, cell) + BUBBLE_ATTACHMENT * cell / art.cell_size + TipArt.TEA_FACE_CELLS * cell

func object_at(point: Vector2, pickup := false) -> Dictionary:
	if show_gallery or not hud_area().has_point(point) or not Rect2(Vector2.ZERO, size).has_point(point): return {}
	_ensure_sprite_hits()
	for index in range(_hit_records.size() - 1, -1, -1):
		var item: Dictionary = _hit_records[index]
		if _curtain_hides_hit(item, point): continue
		var bounds: Rect2 = item.rect
		if not bounds.has_area() or not bounds.has_point(point) or float(item.tint.a) <= ArtBook.PICK_ALPHA: continue
		var uv := (point - bounds.position) / bounds.size
		var source: Rect2 = item.region
		if not art.frame_has_ink(item, source.position + uv * source.size): continue
		# An opaque guest or fixed room prop blocks furniture behind it. Only
		# sprites explicitly registered to an owned object can select that object.
		var identity := str(item.owner_id)
		if identity.is_empty(): return {}
		for object in state.get("objects", []):
			if str(object.get("id", "")) == identity: return object
		for trash in state.get("expansion",{}).get("patches",[]):
			if str(trash.id) == identity:
				var selected: Dictionary = trash.duplicate(true)
				selected.kind = "trash"
				return selected
		if identity in ["landmark-submarine","landmark-workshop"]: return {"id":identity,"kind":"landmark","destination":"Workshop" if identity.ends_with("workshop") else "Submarine"}
		for guest in state.get("customers", []):
			if guest.id != identity: continue
			if state.get("mode") != "edit" and not _is_room(): return {}
			# A guest room picks any guest with a tap (#90); a second tap on a
			# seated guest moves to their stool (game.gd).
			if pickup or state.editor.layer == "people" or _is_room():
				var selected: Dictionary = guest.duplicate(true)
				selected.kind = "customer"
				return selected
			if state.editor.layer == "layout" and (guest.phase in ["waiting", "eating"] or guest.visual_phase == "stand-up"):
				for seat in state.objects:
					if seat.id == guest.get("seat_id", ""): return seat
		return {}
	return {}

## A guest room builds without Edit mode (#90): selections and ghosts always draw.
func _building() -> bool:
	return state.get("mode", "live") == "edit" or _is_room()

func _editor_ground() -> void:
	if not _building() or editor_preview.has("lifted_id"): return
	for target: Dictionary in state.get("editor", {}).get("belt_targets", []):
		if target.x < 0 or target.y < 0 or target.x >= Expansion.columns(state.floor) or target.y >= state.floor.rows: continue
		var bounds := Rect2(cell_base(float(target.x), float(target.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-3 * _native_screen_pixel_scale)
		var tone := Color("cea04c") if target.kind == "close" else Color("587e59") if target.valid else Color("7c8790")
		draw_rect(bounds, Color(tone, 0.25 if target.valid else 0.12))
		draw_rect(bounds, Color(tone, 0.95 if target.valid else 0.4), false, 2 * _native_screen_pixel_scale)
	var identity := str(state.get("editor", {}).get("selected_id", ""))
	var selectable: Array = state.get("objects", []).duplicate()
	selectable.append_array(state.get("customers", []))
	for object in selectable:
		if str(object.id) != identity: continue
		var rect := Rect2(cell_base(float(object.x), float(object.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)
		draw_rect(rect, Color(Color("bfd4af"), 0.48 * editor_selection_alpha))
		# The approved B marker keeps the tile readable under the object: pale
		# sage fill and four navy brackets, with open edges between the corners.
		var inset := rect.grow(-2.0 * _native_screen_pixel_scale)
		var arm := cell * 0.20
		var thickness := maxf(2.0 * _native_screen_pixel_scale, cell * 0.04)
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			var point: Vector2 = inset.position + inset.size * corner
			var across := Vector2(-1.0 if corner.x > 0.0 else 1.0, 0.0) * arm
			var down := Vector2(0.0, -1.0 if corner.y > 0.0 else 1.0) * arm
			draw_polyline(PackedVector2Array([point + across, point, point + down]), Color(Color("233d58"), editor_selection_alpha), thickness, true)

func _customer_selection_overlay() -> void:
	if not _building(): return
	for guest in state.get("customers", []):
		if guest.id != state.get("editor", {}).get("selected_id", ""): continue
		# Raised furniture may cover the floor marker behind a standing guest.
		# Repeat its approved open corners in the foreground to keep the exact
		# floor anchor legible without adding a panel over the person's body.
		var bounds := Rect2(cell_base(float(guest.x), float(guest.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-2 * _native_screen_pixel_scale)
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			var point: Vector2 = bounds.position + bounds.size * corner
			var across := Vector2(-1 if corner.x > 0 else 1, 0) * cell * 0.2
			var down := Vector2(0, -1 if corner.y > 0 else 1) * cell * 0.2
			var line := PackedVector2Array([point + across, point, point + down])
			draw_polyline(line, Color(PAPER, editor_selection_alpha), 5 * _native_screen_pixel_scale, true)
			draw_polyline(line, Color(Color("233d58"), editor_selection_alpha), 2 * _native_screen_pixel_scale, true)

func _belt_target_overlay() -> void:
	# Keep grid targets legible over the raised fronts of the real furniture.
	if not _building() or editor_preview.has("lifted_id") or state.get("editor", {}).get("belt_path", []).is_empty(): return
	for target: Dictionary in state.editor.get("belt_targets", []):
		if target.x < 0 or target.y < 0 or target.x >= Expansion.columns(state.floor) or target.y >= state.floor.rows: continue
		var bounds := Rect2(cell_base(float(target.x), float(target.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-3 * _native_screen_pixel_scale)
		var tone := Color("b77c27") if target.kind == "close" else Color("426d47") if target.valid else Color("7c8790")
		draw_rect(bounds, Color(PAPER, 0.8 if target.valid else 0.3), false, 4 * _native_screen_pixel_scale)
		draw_rect(bounds, Color(tone, 1.0 if target.valid else 0.55), false, 2 * _native_screen_pixel_scale)
	for object in state.objects:
		if object.id != state.editor.selected_id: continue
		var bounds := Rect2(cell_base(float(object.x), float(object.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-2 * _native_screen_pixel_scale)
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			var point: Vector2 = bounds.position + bounds.size * corner
			var across := Vector2(-1 if corner.x > 0 else 1, 0) * cell * 0.2
			var down := Vector2(0, -1 if corner.y > 0 else 1) * cell * 0.2
			draw_polyline(PackedVector2Array([point + across, point, point + down]), INK, 2 * _native_screen_pixel_scale, true)

func _editor_ghost() -> void:
	if not _building() or editor_preview.is_empty(): return
	var base := cell_base(float(editor_preview.x), float(editor_preview.y))
	var color := Color("66b87a") if editor_preview.get("valid", false) else Color("ce6254")
	var footprint := Rect2(base - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)
	draw_rect(footprint, Color(color, 0.32))
	draw_rect(footprint.grow(-1.5 * _native_screen_pixel_scale), color, false, 3.0 * _native_screen_pixel_scale, true)
	var object: Dictionary = editor_preview.get("source", {})
	var tint := Color(1, 1, 1, 0.9 if editor_preview.has("lifted_id") else 0.65)
	if editor_preview.has("lifted_id"):
		base = cell_base(float(editor_preview.visual_x), float(editor_preview.visual_y)) - Vector2(0, float(editor_preview.lift_cells) * cell)
	if object.get("kind") == "customer":
		var lifted := object.duplicate(true)
		lifted.phase = "standing"
		lifted.visual_phase = "stand"
		# Preserve passing offsets as well as the pointer-to-root grab offset.
		_customer_at(lifted, base, cell, tint)
		return
	if object.get("kind") == "chef":
		_chef_at(object, base, cell)
		_board_at(object, base, cell)
		return
	var identity := str(object.get("art_id", ""))
	var clip := "static"
	var direction := str(FACING.get(object.get("facing", "south"), "S"))
	if object.get("kind") == "belt":
		identity = belt_clip(object)
		clip = "running"
		direction = belt_direction(object)
	elif object.get("kind") == "seat": identity = "stool-wood"
	elif identity == "plant-angular": clip = "idle"
	if not identity.is_empty(): sprite(identity, base, clip, direction, 0.0 if reduced_motion else float(state.elapsed), -1.0, tint)
	if object.get("kind") == "seat":
		for guest in state.get("customers", []):
			if guest.seat_id == object.get("id") and (guest.phase in ["waiting", "eating"] or guest.visual_phase == "stand-up"):
				_customer_at(guest, base, cell, tint)
	elif object.get("kind") == "belt" and object.get("dish") is Dictionary:
		_draw_recipe_centered(str(object.dish.recipe_id), base + dish_base(object) - cell_base(float(object.x), float(object.y)), cell*0.76, tint)

func render_plan() -> Array:
	# Sort by ground depth, never by image height. All connected deck modules
	# at the same depth precede every plate, preventing neighboring rail overlap.
	var result := _decor_plan()
	if Doorway.enabled(state.get("floor", {})):
		result.append({"kind": "curtain", "base": cell_base(4.5, 2.5), "depth": float(state.floor.entrance.y) + Doorway.CURTAIN_OFFSET, "priority": 1})
	for object in state.get("objects", []):
		match object.kind:
			"belt":
				result.append({"kind": "belt", "value": object, "depth": float(object.y), "priority": 1})
				if object.get("dish") != null:
					var following := _belt_next(object)
					result.append({"kind": "dish", "value": object, "depth": maxf(float(object.y), float(following.get("y", object.y))), "priority": 3})
			"seat":
				result.append({"kind": "seat", "value": object, "depth": float(object.y), "priority": 0})
			"decor":
				var prop := _prop(str(object.get("art_id", "plant-angular")), float(object.x), float(object.y), "idle" if object.get("art_id") == "plant-angular" else "static", str(FACING.get(object.get("facing", "south"), "S")))
				prop["owner_id"] = str(object.get("id", ""))
				if object.get("art_id") == "tip-jar":
					# One south view; its fill follows the jar's balance.
					prop.clip = TipArt.jar_clip(state.get("tips", {}).get("jar", {}))
					prop.direction = "S"
					var squash := TipArt.jar_squash(self)
					prop.base -= Vector2(0, cell * 0.6 * (squash.x - 1.0))
				result.append(prop)
			"chef":
				result.append({"kind": "chef", "value": object, "depth": float(object.y), "priority": 2})
				result.append({"kind": "board", "value": object, "depth": float(object.y) + 0.4, "priority": 4})
	for customer in state.get("customers", []):
		result.append({"kind": "customer", "value": customer, "depth": float(customer.y) + float(customer.get("render_offset_y", 0)), "priority": 2})
	# Floor cash sorts with its row, so furniture and guests in front hide it.
	for pile in state.get("tips", {}).get("cash", []):
		result.append({"kind": "cash", "value": pile, "depth": float(pile.y), "priority": 5})
	# sort_custom is not stable: ties fall back to build order so overlapping
	# pieces (a door cut into its wall) always draw the same way.
	for i in result.size(): result[i].order = i
	result.sort_custom(func(a: Dictionary, b: Dictionary):
		if not is_equal_approx(float(a.depth), float(b.depth)):
			return float(a.depth) < float(b.depth)
		if int(a.get("priority", 0)) != int(b.get("priority", 0)):
			return int(a.get("priority", 0)) < int(b.get("priority", 0))
		return int(a.order) < int(b.order))
	return result

func _prop(key: String, x: float, y: float, clip := "static", direction := "S") -> Dictionary:
	return {"kind": "sprite", "key": key, "base": cell_base(x, y), "clip": clip, "direction": direction, "depth": y, "priority": 0}

func dock_reveal_duration() -> float:
	var clip := art.clip_data("dock-cover","uncover")
	return float(clip.get("frames",12))/float(clip.get("fps",12))

func dock_revealing() -> bool:
	return state.get("expansion",{}).get("dock_open",false) and not reduced_motion and dock_reveal_started >= 0.0 and time < dock_reveal_started+dock_reveal_duration()+COVER_FADE_SECONDS

func dock_cover_seconds() -> float:
	# Loaded saves show the completed pose. Only the accepted final clearance
	# starts the transient presentation clock; it never enters restaurant saves.
	if reduced_motion or dock_reveal_started < 0.0: return dock_reveal_duration()
	return maxf(0.0,time-dock_reveal_started)

func _decor_plan() -> Array:
	if state.is_empty():
		return []
	var result: Array = []
	if _is_room(): return _room_plan()
	if not state.get("expansion",{}).get("enabled",false): return result
	var dock_x := float(state.expansion.offset_x)
	# These are permanent layers. Openings in the cloth reveal the actual
	# deck and its objects before access unlocks, rather than empty floor.
	var deck := _prop("dock-floor",8.0+dock_x,7.0);deck.depth = -1.0;result.append(deck)
	# The ImageGen ship (#28) replaces the registered 3D sprite; it shows the Workshop gear.
	result.append({"kind": "ship", "key": "submarine-yellow", "base": cell_base(7.5 + dock_x, 7.2), "depth": 7.2, "priority": 0, "owner_id": "landmark-submarine"})
	var hut := _prop("workshop-hut",8.8+dock_x,7.2);hut.owner_id = "landmark-workshop";result.append(hut)
	for trash in state.expansion.patches:
		var entry := _prop(str(trash.art_id),float(trash.x)+float(trash.w)/2.0-0.5,float(trash.y)+float(trash.h)/2.0-0.5,"clearance-static",str(trash.facing))
		entry.owner_id = str(trash.id)
		if not trash.available: entry.tint = LOCKED_TRASH_TINT
		result.append(entry)
	if not reduced_motion:
		for removal in clearance_removals:
			var progress := clampf((time-float(removal.started))/.26,0,1)
			if progress >= 1: continue
			var trash: Dictionary = removal.patch
			var entry := _prop(str(trash.art_id),float(trash.x)+float(trash.w)/2.0-.5,float(trash.y)+float(trash.h)/2.0-.5,"clearance-static",str(trash.facing))
			var eased := 1-pow(1-progress,3)
			entry.base.y -= cell*.18*eased
			entry.tint = Color(1,1,1,1-eased)
			result.append(entry)
	var cover := _prop("dock-cover",8.0+dock_x,7.8)
	if state.expansion.dock_open:
		if not dock_revealing(): return result
		var seconds := dock_cover_seconds()
		cover.clip = "uncover" if seconds < dock_reveal_duration() else "uncovered"
		cover.seconds = seconds
		if seconds >= dock_reveal_duration(): cover.tint = Color(1,1,1,1-clampf((seconds-dock_reveal_duration())/COVER_FADE_SECONDS,0,1))
	else:
		cover.owner_id = "landmark-submarine"
		if not state.expansion.dock_ready: cover.tint = LOCKED_TRASH_TINT
	result.append(cover)
	return result

func backdrop_plan() -> Array:
	# Backdrop coordinates are projected tile edges, independent of the guest's
	# arrival cell. The registered baseline is exactly the bottom of row three.
	var result: Array = []
	if state.is_empty(): return result
	if _is_room():
		# The game's backdrop gives the blue roof; the kit's shoji wall covers its body.
		for column in range(-1, 8):
			result.append({"key": "backdrop-wall", "x": column, "width": 1, "base": cell_base(column, 2.5)})
			result.append({"key": "room-north-wall", "x": column, "width": 1, "base": cell_base(column, 2.5)})
		return result
	var x := 0
	while x < int(state.floor.world_columns):
		var gate := x == 3
		var width := 4 if gate else 1
		result.append({"key": "backdrop-entrance" if gate else "backdrop-wall", "x": x, "width": width, "base": cell_base(float(x) + float(width) / 2.0 - 0.5, 2.5)})
		x += width
	return result

func _has_belt(at: Vector2) -> bool:
	for object in state.get("objects", []):
		if object.kind == "belt" and Vector2(float(object.x), float(object.y)).is_equal_approx(at):
			return true
	return false

func _begin_belt_links() -> void:
	_belt_links.clear()
	_belt_links_active = true

func _end_belt_links() -> void:
	_belt_links.clear()
	_belt_links_active = false

func _belt_link(belt: Dictionary, outgoing: bool) -> Dictionary:
	if not _belt_links_active: return _find_belt_next(belt) if outgoing else _find_belt_input(belt)
	var key := "%s|%s|%s|%s|%s|%s" % [outgoing, belt.get("id"), belt.get("x"), belt.get("y"), belt.get("facing"), belt.get("next_id")]
	if not _belt_links.has(key): _belt_links[key] = _find_belt_next(belt) if outgoing else _find_belt_input(belt)
	return _belt_links[key]

func _belt_next(belt: Dictionary) -> Dictionary:
	return _belt_link(belt, true)

func _belt_input(belt: Dictionary) -> Dictionary:
	return _belt_link(belt, false)

func _find_belt_next(belt: Dictionary) -> Dictionary:
	for tile in state.get("objects", []):
		if tile.kind != "belt": continue
		if belt.has("next_id"):
			if tile.id == belt.next_id: return tile
		elif Vector2(float(tile.x - belt.x), float(tile.y - belt.y)) == DIRECTIONS[belt.facing]: return tile
	return {}

func _find_belt_input(belt: Dictionary) -> Dictionary:
	for tile in state.get("objects", []):
		if tile.kind != "belt" or tile.id == belt.id: continue
		if tile.has("next_id"):
			if tile.next_id == belt.id: return tile
		elif Vector2(float(belt.x - tile.x), float(belt.y - tile.y)) == DIRECTIONS[tile.facing]: return tile
	return {}

func _belt_shape(belt: Dictionary) -> Array:
	if not belt.has("x") or not belt.has("y"): return ["belt-start-e", BELT_FACING.get(belt.get("facing", "east"), "S")]
	var previous := _belt_input(belt)
	var following := _belt_next(belt)
	if previous.is_empty(): return ["belt-start-e", BELT_FACING[belt.facing]]
	var flow: String = str(previous.facing)
	if following.is_empty(): return ["belt-end-e", BELT_FACING[flow]]
	return CORNER_FACING.get(flow + ":" + str(belt.facing), ["belt-straight-e", BELT_FACING[belt.facing]])

func belt_clip(belt: Dictionary) -> String:
	return str(_belt_shape(belt)[0])

func belt_direction(belt: Dictionary) -> String:
	return str(_belt_shape(belt)[1])

func _belt(belt: Dictionary) -> void:
	var shape := _belt_shape(belt)
	sprite(str(shape[0]), cell_base(float(belt.x), float(belt.y)), "running", str(shape[1]), 0.0 if reduced_motion else float(state.elapsed))

func dish_base(belt: Dictionary) -> Vector2:
	var following := _belt_next(belt)
	var offset := belt_path_point(belt, 0.5)
	if not following.is_empty():
		var own_length := belt_path_length(belt)
		var next_length := belt_path_length(following)
		var distance := float(belt.get("travel_progress", 0.0)) * (own_length + next_length) * 0.5
		if distance <= own_length * 0.5:
			offset = belt_path_point(belt, 0.5 + distance / own_length)
		else:
			offset = Vector2(float(following.x - belt.x), float(following.y - belt.y)) + belt_path_point(following, (distance - own_length * 0.5) / next_length)
	var shape := _belt_shape(belt)
	return cell_base(float(belt.x), float(belt.y)) + offset * cell + art.socket(str(shape[0]), "deck", str(shape[1])) * cell / art.cell_size

func belt_path_length(belt: Dictionary) -> float:
	return PI * 0.25 if belt_clip(belt).begins_with("belt-corner-") else 1.0

func belt_path_point(belt: Dictionary, progress: float) -> Vector2:
	var outgoing: Vector2 = DIRECTIONS[belt.facing]
	var previous := _belt_input(belt)
	var incoming: Vector2 = DIRECTIONS[previous.facing] if not previous.is_empty() else outgoing
	if _belt_next(belt).is_empty(): outgoing = incoming
	if incoming == outgoing: return outgoing * (progress - 0.5)
	var start := -incoming * 0.5
	var end := outgoing * 0.5
	var center := start + end
	var radius := start - center
	return center + radius.rotated(radius.angle_to(end - center) * progress)

func _dish(belt: Dictionary) -> void:
	var base := dish_base(belt)
	_draw_recipe_centered(str(belt.dish.recipe_id),base,cell*0.76)

func activity_tint(object: Dictionary) -> Color:
	return Color.WHITE if object.get("active", true) else INACTIVE_TINT

func chef_clip(chef: Dictionary) -> String:
	if not chef.get("active", true):
		return "idle"
	var clip := str(chef.get("visual_phase", "hold" if chef.get("held_dish") != null else "work"))
	if chef.get("art_id", "chef-lena") == "chef-omar" and chef.get("recipe_id") == "cucumber_maki" and clip in ["hold", "load"]:
		return clip + "-cucumber"
	return clip

func _chef(chef: Dictionary) -> void:
	_chef_at(chef, cell_base(float(chef.x), float(chef.y)), cell)

func _chef_at(chef: Dictionary, base: Vector2, pitch: float) -> void:
	var clip := chef_clip(chef)
	var composed: bool = chef.get("held_dish") is Dictionary and str(chef.get("recipe_id")) != "salmon_nigiri" and not (chef.get("art_id") == "chef-omar" and chef.get("recipe_id") == "cucumber_maki")
	# Existing native clips contain their original food. Other recipe choices
	# reuse the same character's empty-handed pose plus the shared dish layers.
	if composed and clip in ["hold", "load"]: clip = "idle"
	var seconds := 0.0 if reduced_motion else float(chef.get("visual_elapsed", state.get("elapsed", time)))
	sprite(str(chef.get("art_id", "chef-lena")), base, clip, str(FACING.get(chef.get("facing", "south"), "S")), seconds, pitch, activity_tint(chef))
	if composed and chef.get("active", true):
		_actor_recipe(chef, base, pitch, str(chef.recipe_id), true)
	if not _record_only and chef.get("held_dish") != null and not clip.begins_with("load") and chef.get("active", true):
		var center := base - Vector2(pitch * 0.42, pitch * 1.25)
		draw_circle(center, pitch * 0.10, PAPER)
		draw_arc(center, pitch * 0.10, 0, TAU, 24, INK, 1.4 * _native_screen_pixel_scale, true)
		draw_line(center, center - Vector2(0, pitch * 0.05), INK, 1.4 * _native_screen_pixel_scale, true)

func _seat_at(seat: Dictionary, base: Vector2, pitch: float) -> void:
	sprite("stool-wood", base, "static", str(FACING.get(seat.get("facing", "south"), "S")), 0.0, pitch, activity_tint(seat))

func _board(chef: Dictionary) -> void:
	_board_at(chef, cell_base(float(chef.x), float(chef.y)), cell)

func _board_at(chef: Dictionary, base: Vector2, pitch: float) -> void:
	# Front placement and blank face are modeled in the source. This fixture
	# stays in the chef's cell and always faces the player.
	var tint := activity_tint(chef)
	var age: float = time-float(recipe_shakes.get(str(chef.get("id", "")), -10.0))
	if not reduced_motion and age >= 0.0 and age < 0.3: base.x += sin(age*TAU*16.0)*pitch*0.035*(1.0-age/0.3)
	sprite("chef-blackboard", base, "idle", "S", 0.0, pitch, tint)
	var face: Vector2 = base + art.socket("chef-blackboard", "display_face") * pitch / art.cell_size
	if not str(chef.get("recipe_id", "")).is_empty():
		_draw_recipe_centered(str(chef.recipe_id),face,pitch*0.40,tint)

func _customer(customer: Dictionary) -> void:
	_customer_at(customer, cell_base(float(customer.x), float(customer.y)), cell)

func customer_pose_offset(customer: Dictionary, pitch: float) -> Vector2:
	var result := Vector2(float(customer.get("render_offset_x", 0)), float(customer.get("render_offset_y", 0))) * pitch
	var happy := float(customer.get("happy_elapsed", 100.0))
	if not customer.get("doorway", false) and not reduced_motion and customer.get("preference_phase") == "satisfied" and happy >= 0.0 and happy < 0.55:
		result.y -= sin(PI * happy / 0.55) * pitch * 0.14
	return result

func _customer_at(customer: Dictionary, base: Vector2, pitch: float, tint := Color.WHITE) -> void:
	var light := float(customer.get("door_light", 1.0))
	tint *= Color(light, light, light, float(customer.get("door_alpha", 1.0)))
	var identity: String = CUSTOMERS[posmod(int(customer.get("appearance", 0)), CUSTOMERS.size())]
	var direction := str(FACING.get(str(customer.get("facing", "south")), "S"))
	var seconds := 0.0 if reduced_motion else float(customer.get("visual_elapsed", state.get("elapsed", time)))
	# Sit/stand actions retain their native wood-stool support calibration.
	# Passing and brief happiness move only the visual instance, never its cell.
	var meal: Dictionary = customer.meal_dish if customer.get("meal_dish") is Dictionary else {}
	var awaiting_dish := _guest_awaiting_dish(str(customer.get("id","")))
	var composed: bool = customer.get("phase") == "eating" and not meal.is_empty() and not meal.get("recipe_id") in ["salmon_nigiri", "cucumber_maki"]
	sprite(identity, base + customer_pose_offset(customer, pitch), "seated-wait-empty" if composed or awaiting_dish else customer_clip(customer), direction, seconds, pitch, tint)
	if composed and not awaiting_dish: _actor_recipe(customer, base + customer_pose_offset(customer, pitch), pitch, str(meal.recipe_id), false, identity)
	# Off-stool poses use the authored empty hands. The unfinished meal stays
	# in session state and becomes visible again in the seated eating clip.

func customer_clip(customer: Dictionary) -> String:
	var phase := str(customer.get("phase", "waiting"))
	var fallback := "stand" if phase == "entrance_wait" else "eat" if phase == "eating" else "seated-wait" if phase == "waiting" else "walk"
	var clip := str(customer.get("visual_phase", fallback))
	if customer.get("restless", false) and phase == "waiting" and clip in ["seated-wait", "seated-wait-empty", "restless"]:
		return "restless"
	if clip == "seated-wait":
		return "seated-wait-empty"
	if clip == "eat" and customer.get("meal_dish") is Dictionary and customer.meal_dish.get("recipe_id") == "salmon_nigiri":
		return "eat-salmon"
	return clip

func customer_feedback(customer: Dictionary) -> Dictionary:
	if customer.get("doorway", false): return {}
	if customer.get("layout_pending", false) and state.get("mode") == "edit" and not _is_room(): return {}
	if customer.get("phase") == "standing" and customer.get("navigation_mode") != "wander":
		return {"object": "bubble-puzzled", "clip": "idle" if reduced_motion or float(customer.get("standing_elapsed", 0)) >= 1.0 else "appear", "seconds": 0.0 if reduced_motion else float(customer.get("standing_elapsed", 0)), "timer": -1.0}
	if customer.get("phase") == "entrance_wait":
		if reduced_motion: return {"object": "bubble-puzzled", "clip": "idle", "seconds": 0.0, "timer": -1.0}
		var waited := maxf(0.0, float(customer.get("entrance_wait_elapsed", 0.0)))
		var duration := maxf(1.0, float(customer.get("entrance_wait_total", 4.0)))
		var fading := waited >= duration - 1.0
		return {"object": "bubble-puzzled", "clip": "fade" if fading else "appear" if waited < 1.0 else "idle", "seconds": waited - (duration - 1.0) if fading else waited if waited < 1.0 else waited - 1.0, "timer": -1.0}
	if customer.get("navigation_mode") == "wander" and customer.get("phase") in ["walking", "leaving", "standing"]:
		if reduced_motion: return {"object": "bubble-panic", "clip": "idle", "seconds": 0.0, "timer": -1.0}
		var scared := maxf(0.0, float(customer.get("wander_elapsed", 0.0)))
		return {"object": "bubble-panic", "clip": "appear" if scared < 1.0 else "idle", "seconds": scared if scared < 1.0 else scared - 1.0, "timer": -1.0}
	var thanks := TipArt.tea_ack(self, customer)
	if thanks >= 0.0 and TipArt.tea_ack_grade(self, customer) == "overflow":
		return {"object": "bubble-puzzled", "clip": "idle" if reduced_motion or thanks >= 1.0 else "appear", "seconds": 0.0 if reduced_motion else thanks if thanks < 1.0 else thanks - 1.0, "timer": -1.0}
	if thanks >= 0.0:
		var clip := "happy-smile-transition" if thanks < 1.0 else "happy-smile-fade" if thanks >= TipArt.TEA_ACK_SECONDS - 1.0 else "happy-smile-idle"
		return {"object": "bubble-happy", "clip": clip, "seconds": thanks if thanks < 1.0 else thanks - (TipArt.TEA_ACK_SECONDS - 1.0) if clip == "happy-smile-fade" else thanks - 1.0, "timer": -1.0}
	var phase := str(customer.get("preference_phase", "pending"))
	var prefix := "cucumber-" if customer.get("preferred_recipe_id") == "cucumber_maki" else ""
	var age := maxf(0.0, float(customer.get("preference_phase_elapsed", float(customer.get("preference_total", 0)) - float(customer.get("preference_remaining", 0)))))
	if phase == "active":
		return {"object": "bubble-preference", "clip": prefix + ("appear" if age < 1.0 else "idle"), "seconds": age if age < 1.0 else age - 1.0, "timer": clampf(float(customer.get("preference_progress", 1)), 0, 1)}
	if phase == "expired" and age < 1.0:
		return {"object": "bubble-preference", "clip": prefix + "fade", "seconds": age, "timer": -1.0}
	if phase == "satisfied":
		var happy := maxf(0.0, float(customer.get("happy_elapsed", 0)))
		var duration := float(customer.get("happy_duration", 2.2))
		if happy >= duration:
			return {}
		var clip := "happy-smile-transition" if happy < 1.0 else "happy-smile-fade" if happy >= duration - 1.0 else "happy-smile-idle"
		return {"object": "bubble-happy", "clip": clip, "seconds": happy if happy < 1.0 else happy - (duration - 1.0) if clip == "happy-smile-fade" else happy - 1.0, "timer": -1.0}
	if customer.get("tea_phase") == "requested":
		return {"object": "tea-ask", "clip": "static", "seconds": 0.0, "timer": clampf(float(customer.get("tea_progress", 1)), 0, 1)}
	return {}

func _feedback_at(customer: Dictionary, base: Vector2, pitch: float) -> void:
	var feedback := customer_feedback(customer)
	if feedback.is_empty():
		return
	var bubble_base: Vector2 = base + customer_pose_offset(customer, pitch) + BUBBLE_ATTACHMENT * pitch / art.cell_size
	if feedback.object == "tea-ask":
		TipArt.draw_tea_ask(self, bubble_base, pitch, float(feedback.timer), str(customer.get("id", "")))
		return
	sprite(feedback.object, bubble_base, feedback.clip, "S", 0.0 if reduced_motion else float(feedback.seconds), pitch)
	if float(feedback.timer) >= 0.0:
		var center: Vector2 = bubble_base + Vector2(37, -84) * pitch / art.cell_size
		var radius := pitch * 0.115
		var stroke := maxf(1.4 * _native_screen_pixel_scale, pitch * 0.032)
		draw_circle(center, radius + stroke, Color("fff5dc"))
		draw_arc(center, radius, 0, TAU, 36, Color("c5ccbc"), stroke, true)
		var progress := float(feedback.timer)
		if progress > 0.001:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 36, Color("3c8d7b") if progress > 0.25 else Color("bf8147"), stroke, true)

func gallery_customers() -> Array:
	var base := {"id": "review-guest", "appearance": 0, "phase": "waiting", "visual_phase": "seated-wait", "visual_elapsed": time, "facing": "south", "meal_dish": null, "preference_phase": "pending", "preferred_recipe_id": "salmon_nigiri", "preference_total": 8.0, "preference_remaining": 8.0, "preference_progress": 1.0, "preference_phase_elapsed": 0.0, "restless": false}
	var result: Array = []
	for index in range(7):
		result.append(base.duplicate(true))
	result[1].merge({"preference_phase": "active", "preferred_recipe_id": "cucumber_maki", "preference_phase_elapsed": 2.0 + fmod(time, 6.0), "preference_progress": 0.75 - fmod(time, 6.0) / 8.0}, true)
	result[2].merge({"phase": "eating", "visual_phase": "eat", "meal_dish": {"recipe_id": "salmon_nigiri"}, "preference_phase": "satisfied", "happy_elapsed": fmod(time, 2.2), "happy_duration": 2.2}, true)
	result[3].merge({"preference_phase": "expired", "preference_phase_elapsed": fmod(time, 3.0)}, true)
	result[4].merge({"preference_phase": "expired", "preference_phase_elapsed": 5.0, "restless": true}, true)
	result[5].merge({"phase": "entrance_wait", "visual_phase": "stand", "seat_id": "", "entrance_wait_elapsed": fmod(time, 4.0), "entrance_wait_total": 4.0}, true)
	result[6].merge({"phase": "walking", "visual_phase": "walk", "navigation_mode": "wander", "wander_elapsed": time}, true)
	return result

func _gallery() -> void:
	var unit := portrait.size.x / 720.0
	var left := portrait.position.x + 36.0 * unit
	caption("Shared components", Vector2(left, 58 * unit), int(40 * unit), PAPER, true)
	caption("Customer visits · preferences and reactions", Vector2(left, 101 * unit), int(22 * unit), Color("a9d6d0"))
	var panel := Rect2(left, 240 * unit, portrait.size.x - 72 * unit, minf(940 * unit, portrait.size.y - 475 * unit))
	draw_style_box(_paper_style(), panel)
	var row_unit := panel.size.y / 940.0
	var pitch := minf(92 * unit, 92 * row_unit)
	caption("One guest, seven moments", panel.position + Vector2(24 * unit, 30 * row_unit), int(27 * unit), INK, true)
	var guests := gallery_customers()
	var labels := ["Waiting", "Preference", "Happy", "Expired", "Restless", "Entrance wait", "Trapped", "Inactive"]
	for index in range(8):
		var column := index % 3
		var row := index / 3
		var base := panel.position + Vector2((112 + column * 212) * unit, (260 + row * 280) * row_unit)
		if index < 7:
			_gallery_tile(base, pitch)
			if index < 5: _seat_at({"facing": "south", "active": true}, base, pitch)
			_customer_at(guests[index], base, pitch)
			_feedback_at(guests[index], base, pitch)
		else:
			var chef_base := base - Vector2(pitch * 0.5, 0)
			var seat_base := base + Vector2(pitch * 0.5, 0)
			_gallery_tile(chef_base, pitch)
			_gallery_tile(seat_base, pitch)
			var chef := {"art_id": "chef-lena", "recipe_id": "salmon_nigiri", "facing": "south", "active": false, "visual_phase": "idle", "visual_elapsed": time}
			_chef_at(chef, chef_base, pitch)
			_board_at(chef, chef_base, pitch)
			_seat_at({"facing": "south", "active": false}, seat_base, pitch)
		caption(labels[index], panel.position + Vector2((57 + column * 212) * unit, (330 + row * 280) * row_unit), int(25 * unit))
	var service_pitch := pitch * 0.4
	var start := panel.position + Vector2(468 * unit, 820 * row_unit)
	for index in range(4):
		var base := start + Vector2(float(index) * service_pitch, 0)
		_gallery_tile(base, service_pitch)
		var identity: String = ["belt-start-e", "belt-straight-e", "belt-straight-e", "belt-end-e"][index]
		sprite(identity, base, "running", "S", 0.0 if reduced_motion else time, service_pitch)
	for index in range(2):
		var progress := fmod((0.0 if reduced_motion else time * 0.7) + float(index) * 1.5, 3.0)
		var at: Vector2 = start + Vector2(progress * service_pitch, 0) + art.socket("belt-straight-e", "deck") * service_pitch / art.cell_size
		sprite("dish-salmon" if index == 0 else "dish-cucumber", at, "static", "S", 0.0, service_pitch)
	caption("Service", panel.position + Vector2(481 * unit, 890 * row_unit), int(25 * unit))

func _gallery_tile(base: Vector2, pitch: float) -> void:
	sprite("floor-cream", base, "static", "S", 0.0, pitch)

func _paper_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = Color("513d32")
	style.set_border_width_all(4)
	style.set_corner_radius_all(18)
	style.shadow_color = Color(0, 0, 0, 0.2)
	style.shadow_size = 10
	return style

func _draw_recipe(identity: String, bounds: Rect2, tint := Color.WHITE) -> void:
	if _collect_ground_shadows: return
	var recipe: Dictionary = state.get("recipes", {}).get(identity, {"tier":"White", "food_cell":3 if identity == "cucumber_maki" else 2})
	if painting_floor(): tint.a *= .28
	if _capture_hits and _keeps_hits():
		# A plate selects its owning chef, belt or guest, like any attachment.
		for layer in RecipeArt.dish_layers(recipe, bounds):
			_hit_records.append(layer.merged({"owner_id": _current_owner, "art_id": DISHES.get(identity, "dish-" + identity), "clip": "static", "direction": "S", "frame": 0, "frames": 1, "tint": tint}))
	if not _record_only: RecipeArt.draw_dish(self, recipe, bounds, false, tint)

func _actor_recipe(actor: Dictionary, base: Vector2, pitch: float, recipe: String, loading: bool, identity := "") -> void:
	if _collect_ground_shadows: return
	if identity.is_empty(): identity = str(actor.get("art_id", "chef-lena"))
	var facing := str(actor.get("facing", "south"))
	var direction := str(FACING.get(facing, "S"))
	var hands := (art.socket(identity,"hand_left",direction)+art.socket(identity,"hand_right",direction))*0.5
	var center: Vector2 = base+hands*pitch/art.cell_size
	if loading and actor.get("visual_phase") == "load":
		var seconds := float(actor.get("loading_elapsed", 0))
		var t := clampf(seconds / maxf(0.001,float(state.get("loading_seconds", 1.0))),0,1)
		center = center.lerp(base+DIRECTIONS.get(facing,Vector2.UP)*pitch-Vector2(0,pitch*0.38), t)
	_draw_recipe(recipe,Rect2(center-Vector2(pitch*0.27,pitch*0.40),Vector2.ONE*pitch*0.54))

func _draw_recipe_centered(identity: String, center: Vector2, edge: float, tint := Color.WHITE) -> void:
	var recipe: Dictionary = state.get("recipes",{}).get(identity,{"tier":"White","food_cell":2})
	_draw_recipe(identity,Rect2(center-RecipeArt.plate_center(recipe)*edge,Vector2.ONE*edge),tint)

func prune_dish_flights() -> void:
	if reduced_motion:
		dish_flights.clear()
		return
	dish_flights = dish_flights.filter(func(flight): return time-float(flight.started)<DISH_FLIGHT_SECONDS and state.get("customers",[]).any(func(guest): return guest.id == flight.customer_id and guest.phase == "eating" and guest.meal_dish is Dictionary and guest.meal_dish.id == flight.dish_id))

func _guest_awaiting_dish(identity: String) -> bool:
	return not reduced_motion and dish_flights.any(func(flight): return flight.customer_id == identity and time-float(flight.started)>=0 and time-float(flight.started)<DISH_FLIGHT_SECONDS)

func _meal_landing(guest: Dictionary) -> Vector3:
	if meal_attachments.is_empty(): meal_attachments = JSON.parse_string(FileAccess.get_file_as_string("res://content/meal_attachments.json"))
	var identity: String = CUSTOMERS[posmod(int(guest.get("appearance",0)),CUSTOMERS.size())]
	var clip := "eat-salmon" if guest.meal_dish.recipe_id == "salmon_nigiri" else "eat"
	var direction := str(FACING.get(str(guest.get("facing","south")),"S"))
	# Higher-tier meals use the composed empty-hands pose and its static socket.
	if not guest.meal_dish.recipe_id in ["salmon_nigiri", "cucumber_maki"]:
		var recipe: Dictionary = state.recipes[guest.meal_dish.recipe_id]
		var hands: Vector2 = (art.socket(identity,"hand_left",direction)+art.socket(identity,"hand_right",direction))*0.5/art.cell_size
		var center: Vector2 = hands-Vector2(0.27,0.40)+RecipeArt.plate_center(recipe)*0.54
		return Vector3(center.x,center.y,0.54*RecipeArt.plate_visible_width(recipe))
	var frames: Array = meal_attachments.actors[identity][clip][direction]
	var index := posmod(int(floor(float(guest.get("visual_elapsed",0))*12)),frames.size())
	var value: Array = frames[index]
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

func _draw_dish_flights() -> void:
	if reduced_motion or _record_only or _collect_ground_shadows: return
	var camera: Dictionary = state.get("camera",{})
	for flight in dish_flights:
		var progress := (time-float(flight.started))/DISH_FLIGHT_SECONDS
		if progress<0 or progress>=1: continue
		var matches: Array = state.get("customers",[]).filter(func(guest): return guest.id == flight.customer_id and guest.phase == "eating" and guest.meal_dish is Dictionary and guest.meal_dish.id == flight.dish_id)
		if matches.is_empty(): continue
		var guest: Dictionary = matches[0]
		var source: Vector2 = floor_origin+(Vector2(flight.source_grid)-Vector2(float(camera.get("x",0)),float(camera.get("y",0))))*cell
		var landing := _meal_landing(guest)
		var target := cell_base(float(guest.x),float(guest.y))+customer_pose_offset(guest,cell)+Vector2(landing.x,landing.y)*cell
		var arc := minf(cell*0.42,maxf(cell*0.22,source.distance_to(target)*0.3))
		var control := (source+target)*0.5-Vector2(0,arc)
		var t := 1.0-pow(1.0-progress,2.0)
		var center: Vector2 = source*(1.0-t)*(1.0-t)+control*2.0*(1.0-t)*t+target*t*t
		var recipe: Dictionary = state.recipes[flight.recipe_id]
		var edge := lerpf(cell*0.76,cell*landing.z/RecipeArt.plate_visible_width(recipe),t)
		_draw_recipe_centered(str(flight.recipe_id),center,edge)

func painting_floor() -> bool:
	return floor_visuals_active and state.get("mode")=="edit" and state.get("editor",{}).get("layer")=="floor" and not str(state.get("editor",{}).get("floor_brush","")).is_empty()
