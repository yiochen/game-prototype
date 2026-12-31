extends Control
const FloorPattern = preload("res://scripts/floor_pattern.gd")
var floor_visuals_active := true
## Shared scene/gallery renderer for the approved Faceted #33 asset library.
## Ground cells are square; every full sprite uses its authored 128px root/pitch.

const ArtBook = preload("res://scripts/art_book.gd")
const Typography = preload("res://scripts/typography.gd")
const GroundShadows = preload("res://scripts/ground_shadows.gd")
const TipArt = preload("res://scripts/tip_art.gd")
const ShipArt = preload("res://scripts/ship_art.gd")
const SeatArt = preload("res://scripts/seat_art.gd")
const Seats = preload("res://scripts/features/seats.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
## The Belt tab (room belts, 2026-12-24): the kitchen's build colours and fade.
const BELT_CYAN := Color("6fe0ff")
const BELT_AMBER := Color("ffc24a")
const BELT_DIM := 0.38
const BELT_DECK_PX := 57.3
const BELT_SCREEN := {"N": Vector2(0, -1), "S": Vector2(0, 1), "E": Vector2(1, 0), "W": Vector2(-1, 0)}
## A rail a chair reaches sinks in this long (#109); reduced motion: at once.
const RAIL_SINK_SECONDS := 0.28
## The cyan of reach (#109): reached belt tiles, reach bars and faint tiles.
const REACH := Color("46d6ff")
## "No tint given": a seat then shows its own activity tint.
const NO_TINT := Color(-1, -1, -1, -1)
## Dock ship (#28): hull 1.11 cells tall, centred 0.23 cells above its ground point.
const INK := Color("253b3b")
const NIGHT := Color("103d4b")
const PAPER := Color("ffefcf")
const DIRECTIONS := {"north": Vector2.UP, "south": Vector2.DOWN, "east": Vector2.RIGHT, "west": Vector2.LEFT}
const BeltJunction = preload("res://scripts/belt_junction.gd")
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
var time := 0.0
var sale_pops: Array = []
## #61 presentation-only tip effects (tosses, jar flights, popups, reactions).
var tip_effects: Array = []
const DISH_FLIGHT_SECONDS := 0.34
var dish_flights: Array = []
var meal_attachments: Dictionary = {}
const PlateArt = preload("res://scripts/kitchen/plate_art.gd")
const RecipeArt = preload("res://scripts/recipe_art.gd")
var reduced_motion := false
var editor_preview: Dictionary = {}
var editor_selection_alpha := 1.0
## The Belt tab's active head: a room tile key, a connector id, or null.
var belt_head: Variant = null
var _belt_dim := false
var _belt_glass: Dictionary = {}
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
## Each rail's sink, `belt id|part` -> [0 up .. 1 sunk, view time it was set].
var _rail_sink: Dictionary = {}
## Belt ids the shown seat overlay reaches, tinted cyan while it shows (#109).
var _reached_belts: Dictionary = {}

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
	# A guest room (#89) shows its side walls too: 7 tiles plus a wall strip each side.
	cell = width / (float(floor_data.get("columns", 7)) + 2.0 * ROOM_WALL)
	# Full-width scenery begins below a quiet, fixed camera-clearance strip.
	var unit := width / 720.0
	sky_height = maxf(80.0 * unit, safe_top + maxf(12.0 * unit, diagnostic_header_height))
	floor_origin = portrait.position + Vector2(ROOM_WALL * cell, sky_height)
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
## A side wall sorts this far below its row's line, and so do the hatches in it:
## a hatch draws over its own row's wall, under the next row's (as in the kitchen).
const ROOM_SIDE_DEPTH := 0.45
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
			result.append(_room_piece("room-wall" if y % 2 else "room-wall-post", _room_slot(wall, y), top + y + ROOM_SIDE_DEPTH, 6, "E"))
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
		var depth: float = top - 1.0 if hatch.wall == "N" else threshold if hatch.wall == "S" else top + at + ROOM_SIDE_DEPTH
		result.append(_room_piece("room-hatch-%s" % hatch.kind, position, depth, 7, ROOM_FACE[hatch.wall]))
		# A side hatch's metal lip lies on the floor: the belt runs over it.
		if hatch.wall in ["W", "E"]: result.append(_room_piece("room-hatch-lip", position, top + at, 0, ROOM_FACE[hatch.wall]))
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
	draw_night_sky(self, Rect2(portrait.position, Vector2(portrait.size.x, sky_height)), sky_texture)

## The night sky over the safe area, shared by every room (guest room, kitchen,
## workshop): the opaque generated sky cropped uniformly, never its stars flattened.
static func draw_night_sky(canvas: CanvasItem, target: Rect2, texture: Texture2D = null) -> void:
	if texture == null: texture = load("res://assets/ui/night-sky.png")
	if texture == null or target.size.y <= 0.0: return
	var dimensions := texture.get_size()
	var scale_value := maxf(target.size.x / dimensions.x, target.size.y / dimensions.y)
	var source_size := target.size / scale_value
	canvas.draw_texture_rect_region(texture, target, Rect2((dimensions - source_size) * 0.5, source_size))

func cell_base(x: float, y: float) -> Vector2:
	var camera: Dictionary = state.get("camera", {"x": 0.0, "y": 0.0})
	return floor_origin + Vector2(x + 0.5 - float(camera.x), y + 0.5 - float(camera.y)) * cell

func sprite(identity: String, base: Vector2, clip := "static", direction := "S", seconds := 0.0, tile_pixels := -1.0, tint := Color.WHITE) -> void:
	if _capture_hits and painting_floor():
		tint.a *= .65 if identity.begins_with("garbage-") else .28
	elif _belt_dim and not identity.begins_with("room-hatch-"):
		tint.a *= BELT_DIM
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
	if native_composition_enabled and _native_world_layer != null:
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
	var still := [size, cell, floor_origin, portrait, state.camera, state.floor, state.get("room", {}).get("door", {}), state.get("floor_styles", {}).get("painted", {}), _is_room()]
	_still(still, _room_floor, "_floor_ops")
	# The Belt tab fades all but the belt and its hatches, as the kitchen does.
	if belt_building(): draw_rect(portrait, Color(ROOM_NIGHT, 1.0 - BELT_DIM))
	_room_items()

func _room_floor() -> void:
	if _is_room(): _room_ground()
	else: _op(draw_rect.bind(portrait, Color("e9cda3")))
	var camera: Dictionary = state.camera
	var rows := int(state.floor.rows)
	var columns := int(state.floor.world_columns)
	# Tile borders are part of the approved native art, not a realistic floor texture.
	var painted: Dictionary = state.get("floor_styles",{}).get("painted",{})
	for y in range(int(state.floor.get("backdrop_rows", 3)), rows):
		for x in range(columns):
			var base := cell_base(x, y)
			if not portrait.intersects(Rect2(base - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)):
				continue
			var pattern: String = "cream" if painted.is_empty() else painted.get("%s,%s"%[x,y],"cream")
			if pattern == "cream": sprite("floor-cream", base)
			else: _op(draw_texture_rect.bind(FloorPattern.texture(pattern),Rect2(base-Vector2.ONE*cell*.5,Vector2.ONE*cell),false))
	for piece in backdrop_plan():
		sprite(piece.key, piece.base)

func _room_items() -> void:
	_reached_belts = {}
	for chair in _overlay_seat().get("view", {}).get("chairs", []):
		for reach in chair.reach:
			if reach.belt_id != "": _reached_belts[reach.belt_id] = true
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
	if belt_building(): _belt_overlay()
	_seat_overlay()
	if _is_room(): _still([cell, floor_origin, state.camera, _room_top()], _room_glow, "_glow_ops")
	_draw_dish_flights()
	_customer_selection_overlay()
	# Thought/reaction art is a final feedback layer, following the same saved
	# visual offset as its customer while remaining readable above furniture.
	for customer in state.get("customers", []):
		_feedback_at(customer, cell_base(float(customer.x), float(customer.y)), cell)
	for pop in sale_pops:
		var age := time - float(pop.time)
		if age < 0.0: continue
		_sale_pop(pop, age)
	TipArt.draw_overlay(self)

## A sale over its guest. A plated dish's is the big gold one with a star (#94); one that
## sold for little stays small and pale.
func _sale_pop(pop: Dictionary, age: float) -> void:
	var plated := int(pop.get("level", -1)) >= 0
	var life := 1.5 if plated else 0.9
	if age >= life: return
	var unit := portrait.size.x / 390.0
	var f := age / life
	var up := 0.0 if reduced_motion else 34.0 * f if not plated else 12.0 * minf(1.0, f / 0.14) + 28.0 * maxf(0.0, (f - 0.7) / 0.3)
	var grow := 1.0 if reduced_motion or not plated else lerpf(0.6, 1.15, f / 0.14) if f < 0.14 else lerpf(1.15, 1.0, minf(1.0, (f - 0.14) / 0.2))
	var fade := minf(1.0, f / 0.1) * (1.0 - clampf((f - 0.7) / 0.3, 0.0, 1.0))
	var px := (25.0 if plated else 17.0 if int(pop.price) >= 10 else 14.0) * grow
	var words := "+" + str(int(pop.price))
	var note := UiKit.art("currency/cash")
	var side := Vector2(note.get_width(), note.get_height()) * (px * unit / note.get_height())
	var wide := UiKit.text_width(words, px * unit)
	var star := px * 0.75 * unit if plated else 0.0
	var at := cell_base(float(pop.x), float(pop.y)) - Vector2((side.x + wide + star) * 0.5 + 2.0 * unit, cell * 1.25 + up * unit)
	at.x = clampf(at.x, portrait.position.x + 6.0 * unit, portrait.end.x - side.x - wide - star - 10.0 * unit)
	draw_texture_rect(note, Rect2(at - Vector2(0, side.y * 0.5), side), false, Color(1, 1, 1, fade))
	var x := at.x + side.x + 3.0 * unit
	var rim := Color(Color("592c10"), fade)
	draw_string_outline(UiKit.font(900), Vector2(x, at.y + px * 0.36 * unit), words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * unit), roundi(5.0 * unit), rim)
	draw_string(UiKit.font(900), Vector2(x, at.y + px * 0.36 * unit), words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * unit), Color(Color("ffe27a") if plated else Color("d9f7c9") if int(pop.price) >= 10 else Color("dfe5dc"), fade))
	if plated: PlateArt.star(self, Vector2(x + wide + star * 0.7, at.y - px * 0.25 * unit), star * 0.6, Color(1, 1, 1, fade))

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
		_belt_dim = _capture_hits and belt_building() and item.kind != "belt"
		_current_owner = str(item.get("owner_id", ""))
		if item.kind in ["belt", "dish", "seat", "customer", "seat_layer"]:
			_current_owner = str(item.value.get("id", ""))
		match item.kind:
			"belt": _belt(item.value)
			"dish": _dish(item.value)
			"sprite":
				sprite(item.key, item.base, item.get("clip", "static"), item.get("direction", "S"), float(item.get("seconds",0.0 if reduced_motion else float(state.elapsed))), -1.0, item.get("tint",Color.WHITE))
			"seat": _seat_at(item.value, cell_base(float(item.value.x), float(item.value.y)), cell)
			"seat_layer":
				# One shadow per chair, not one per layer.
				_shadow_kind = ""
				for caster in item.get("casters", []):
					if (_cast_shadows or _collect_ground_shadows) and not _record_only: _ground_shadows.add_caster(caster[0], caster[1], cell, str(FACING.get(caster[2], "S")))
				sprite(item.key, item.base, "static", item.direction, 0.0, -1.0, item.tint)
			"customer": _customer(item.value)
			"cash":
				# Cash is tapped through its own hit test, never sprite picking,
				# so a pile neither selects nor hides the furniture behind it.
				if not _record_only and not _collect_ground_shadows:
					_capture_hits = false
					TipArt.draw_pile(self, item.value)
					_capture_hits = true
	_capture_hits = false
	_belt_dim = false
	_current_owner = ""
	if _keeps_hits(): _hit_signature = _geometry_signature()

## Taps are resolved on the on-screen view (_ensure_sprite_hits). Its native-pixel copy
## only draws: it keeps no pick records and never hashes the state to stamp them.
func _keeps_hits() -> bool:
	return not _native_world_clone

func _lifted_item(item: Dictionary) -> bool:
	var identity := str(editor_preview.get("lifted_id", ""))
	if identity.is_empty(): return false
	var value: Dictionary = item.get("value", {})
	if str(value.get("id", item.get("owner_id", ""))) == identity: return true
	return item.kind == "customer" and value.get("seat_id") == identity and (value.get("phase") in ["waiting", "eating"] or value.get("visual_phase") == "stand-up")

func _geometry_signature() -> Array:
	return [state.hash(), floor_visuals_active, editor_preview.hash(), portrait, floor_origin, cell, size, reduced_motion, time, art.revision]

func _ensure_sprite_hits() -> void:
	if _hit_signature == _geometry_signature(): return
	if state.is_empty():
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

## #61 Live tap targets, tested before sprite picking so furniture or guests
## in front never make cash, the jar or a tea request unreachable. Cash first
## (front rows first), then the jar, then a guest asking for tea.
func tip_target_at(point: Vector2) -> Dictionary:
	if state.is_empty() or not hud_area().has_point(point): return {}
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
	if not hud_area().has_point(point) or not Rect2(Vector2.ZERO, size).has_point(point): return {}
	_ensure_sprite_hits()
	for index in range(_hit_records.size() - 1, -1, -1):
		var item: Dictionary = _hit_records[index]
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
			if str(object.get("id", "")) != identity: continue
			# A seat's back can draw over its guest (#109): the guest sitting
			# in it under the point still comes first.
			if object.kind == "seat":
				var guest := _seated_hit(point, index, identity)
				if not guest.is_empty(): return guest
			return object
		for guest in state.get("customers", []):
			if guest.id != identity: continue
			# Any guest is picked with a tap (#90); a second tap on a seated
			# guest moves to their stool (game.gd).
			var selected: Dictionary = guest.duplicate(true)
			selected.kind = "customer"
			return selected
		return {}
	return {}

## A guest sitting in `seat_id` whose sprite has ink at `point`, below hit record `above`.
func _seated_hit(point: Vector2, above: int, seat_id: String) -> Dictionary:
	var sitting := {}
	for guest in state.get("customers", []):
		if str(guest.get("seat_id", "")) == seat_id and guest.phase in ["waiting", "eating"]: sitting[str(guest.id)] = guest
	if sitting.is_empty(): return {}
	for index in range(above - 1, -1, -1):
		var item: Dictionary = _hit_records[index]
		if not sitting.has(str(item.owner_id)): continue
		var bounds: Rect2 = item.rect
		if not bounds.has_area() or not bounds.has_point(point): continue
		var uv := (point - bounds.position) / bounds.size
		var source: Rect2 = item.region
		if not art.frame_has_ink(item, source.position + uv * source.size): continue
		var selected: Dictionary = sitting[str(item.owner_id)].duplicate(true)
		selected.kind = "customer"
		return selected
	return {}

## There is no Edit mode (#90): selections and ghosts always draw.
func _building() -> bool:
	return true

func _editor_ground() -> void:
	if not _building() or editor_preview.has("lifted_id"): return
	var identity := str(state.get("editor", {}).get("selected_id", ""))
	var selectable: Array = state.get("objects", []).duplicate()
	selectable.append_array(state.get("customers", []))
	for object in selectable:
		if str(object.id) != identity: continue
		var rect := Rect2(cell_base(float(object.x), float(object.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)
		# A seat's marker spans its whole footprint (#109).
		for tile in object.get("tiles", []): rect = rect.merge(Rect2(cell_base(float(tile.x), float(tile.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell))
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

func _editor_ghost() -> void:
	if not _building() or editor_preview.is_empty(): return
	var base := cell_base(float(editor_preview.x), float(editor_preview.y))
	var color := Color("66b87a") if editor_preview.get("valid", false) else Color("ce6254")
	var piece: Dictionary = editor_preview.get("piece", {})
	var tiles: Array = Seats.tiles(piece) if not piece.is_empty() else [Vector2i(int(editor_preview.x), int(editor_preview.y))]
	for tile in tiles:
		var footprint := Rect2(cell_base(float(tile.x), float(tile.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell)
		draw_rect(footprint, Color(color, 0.32))
		draw_rect(footprint.grow(-1.5 * _native_screen_pixel_scale), color, false, 3.0 * _native_screen_pixel_scale, true)
	var object: Dictionary = editor_preview.get("source", {})
	if not piece.is_empty():
		_seat_ghost(piece, object, color)
		return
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

## A seat being placed or moved, drawn whole where it would stand, guests and all.
func _seat_ghost(piece: Dictionary, object: Dictionary, _color: Color) -> void:
	var lifted := editor_preview.has("lifted_id")
	var tint := Color(1, 1, 1, 0.9 if lifted else 0.85 if editor_preview.get("valid", false) else 0.45)
	var origin := Vector2(float(piece.x), float(piece.y))
	if lifted:
		origin = Vector2(float(editor_preview.visual_x), float(editor_preview.visual_y)) - Vector2(0, float(editor_preview.lift_cells))
	var shown := piece.duplicate()
	if lifted: shown.merge({"x": object.get("x", piece.x), "y": object.get("y", piece.y), "facing": object.get("facing", piece.facing)}, true)
	var base := cell_base(origin.x, origin.y)
	_seat_at(shown, base, cell, tint)
	if not lifted: return
	var chairs := Seats.chairs(shown)
	for guest in state.get("customers", []):
		if guest.seat_id != object.get("id") or not (guest.phase in ["waiting", "eating"] or guest.visual_phase == "stand-up"): continue
		var index := int(guest.get("chair", 0))
		var at: Vector2 = Vector2(chairs[index].cell) - Vector2(float(shown.x), float(shown.y)) if index < chairs.size() else Vector2.ZERO
		_customer_at(guest, base + at * cell, cell, tint)

## The seat whose reach and entrances show (#109): the one being placed or moved,
## else the selected one. {view, valid} or {}.
func _overlay_seat() -> Dictionary:
	if editor_preview.has("seat"):
		if editor_preview.has("lifted_id") and not editor_preview.get("valid", false) and editor_preview.seat.is_empty(): return {}
		return {"view": editor_preview.seat, "valid": editor_preview.get("valid", false)}
	if not editor_preview.is_empty(): return {}
	var identity := str(state.get("editor", {}).get("selected_id", ""))
	if identity.is_empty(): return {}
	for object in state.get("objects", []):
		if str(object.id) == identity and object.kind == "seat" and object.has("chairs"): return {"view": object, "valid": true}
	return {}

## Reach (a bright bar on each belt edge a chair takes plates over, a faint
## dashed tile where a reach side meets floor) and a red badge over a chair
## nobody can get into. Entrances are not drawn (user, 2026-12-16). The approved preview's overlay (design/seats-109-preview/).
func _seat_overlay() -> void:
	var shown := _overlay_seat()
	if shown.is_empty(): return
	var view: Dictionary = shown.view
	var px := _native_screen_pixel_scale
	var belts := {}
	for object in state.get("objects", []):
		if object.kind == "belt": belts[Vector2i(int(object.x), int(object.y))] = true
	var floor_data: Dictionary = state.get("floor", {})
	var inside := func(x: int, y: int) -> bool:
		return x >= 0 and x < int(floor_data.get("columns", 7)) and y >= int(floor_data.get("backdrop_rows", 3)) and y < int(floor_data.get("rows", 10))
	for chair in view.get("chairs", []):
		for reach in chair.reach:
			var cell_at := Vector2i(int(reach.x), int(reach.y))
			var base := cell_base(float(reach.x), float(reach.y))
			if belts.has(cell_at):
				var toward: Vector2 = Vector2(Seats.SIDES[Seats.OPPOSITE[reach.side]])
				var edge := base + toward * cell * 0.46
				var across := Vector2(-toward.y, toward.x) * cell * 0.36
				draw_line(edge - across, edge + across, Color(REACH, 0.45), 9.0 * px, true)
				draw_line(edge - across, edge + across, Color("bff3ff"), 4.0 * px, true)
			elif inside.call(cell_at.x, cell_at.y):
				var tile := Rect2(base - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-3.0 * px)
				draw_rect(tile, Color(REACH, 0.08))
				_dashed_rect(tile, Color(REACH, 0.75), 2.5 * px)
		if not chair.get("way_in", true): _no_entry(cell_base(float(chair.x), float(chair.y)))
	if shown.valid and not editor_preview.has("seat"): return
	for tile in view.get("tiles", []):
		var rect := Rect2(cell_base(float(tile.x), float(tile.y)) - Vector2.ONE * cell * 0.5, Vector2.ONE * cell).grow(-2.0 * px)
		var good: bool = shown.valid
		draw_rect(rect, Color("fff1d3", 0.18) if good else Color("ff5f48", 0.34))
		draw_rect(rect, Color("fff1d3", 0.9) if good else Color("b84432"), false, 2.5 * px, true)

func _dashed_rect(rect: Rect2, color: Color, width: float) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position]
	for i in 4: draw_dashed_line(corners[i], corners[i + 1], color, width, 5.0 * _native_screen_pixel_scale, false, true)

## A red no-entry badge over a chair nobody can get into.
func _no_entry(base: Vector2) -> void:
	var px := _native_screen_pixel_scale
	var centre := base - Vector2(0, 0.95 * cell)
	var r := 0.2 * cell
	draw_circle(centre, r + 2.5 * px, Color("fff1d3"))
	draw_circle(centre, r, Color("d94a35"))
	draw_rect(Rect2(centre - Vector2(r * 0.6, r * 0.18), Vector2(r * 1.2, r * 0.36)), Color("fff1d3"))

func render_plan() -> Array:
	# Sort by ground depth, never by image height. All connected deck modules
	# at the same depth precede every plate, preventing neighboring rail overlap.
	var result := _decor_plan()
	for object in state.get("objects", []):
		match object.kind:
			"belt":
				result.append({"kind": "belt", "value": object, "depth": float(object.y), "priority": 1})
				if object.get("dish") != null:
					var following := _belt_next(object)
					result.append({"kind": "dish", "value": object, "depth": maxf(float(object.y), float(following.get("y", object.y))), "priority": 3})
			"seat":
				result.append_array(_seat_items(object))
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
	var seats := {}
	for object in state.get("objects", []):
		if object.kind == "seat": seats[str(object.id)] = object
	for customer in state.get("customers", []):
		result.append({"kind": "customer", "value": customer, "depth": _customer_depth(customer, seats), "priority": 2})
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

## A seat's kit layers as depth items (#109): each sorts on its own row, so a
## guest in a chair draws between the bench and its back. One item carries the
## seat's ground-shadow casters.
func _seat_items(seat: Dictionary, tint := NO_TINT) -> Array:
	var layers := SeatArt.layers(seat)
	var colour := activity_tint(seat) if tint == NO_TINT else tint
	var centre := Seats.centre(seat)
	var base := cell_base(centre.x, centre.y)
	if layers.is_empty():
		return [{"kind": "seat", "value": seat, "depth": float(seat.y), "priority": 0}]
	var items: Array = []
	for layer in layers:
		items.append({"kind": "seat_layer", "value": seat, "key": layer.identity, "direction": layer.direction, "base": base, "depth": float(layer.depth), "priority": 0, "tint": colour})
	var casters: Array = []
	for chair in Seats.chairs(seat):
		casters.append(["stool-wood" if SeatArt.piece(seat) == "stool" else "seat-box", cell_base(float(chair.cell.x), float(chair.cell.y)), Seats.FACING_OF.get(chair.faces, "south")])
	items[0].casters = casters
	return items

## Where a guest sorts: on their chair's layer once sitting in their seat
## (#109), else their own row.
func _customer_depth(customer: Dictionary, seats: Dictionary) -> float:
	var own := float(customer.y) + float(customer.get("render_offset_y", 0))
	var seat: Dictionary = seats.get(str(customer.get("seat_id", "")), {})
	if seat.is_empty() or customer.get("doorway", false): return own
	var sitting: bool = customer.get("phase") in ["waiting", "eating"] or customer.get("visual_phase") in ["stand-up", "sit-down"]
	if not sitting: return own
	var chairs := Seats.chairs(seat)
	var index := int(customer.get("chair", 0))
	if index >= chairs.size(): return own
	var at: Vector2i = chairs[index].cell
	if Vector2(float(customer.x), float(customer.y)).distance_to(Vector2(at)) >= 0.6: return own
	return SeatArt.chair_depth(seat, index)

func _prop(key: String, x: float, y: float, clip := "static", direction := "S") -> Dictionary:
	return {"kind": "sprite", "key": key, "base": cell_base(x, y), "clip": clip, "direction": direction, "depth": y, "priority": 0}

func _decor_plan() -> Array:
	return [] if state.is_empty() else _room_plan()

func backdrop_plan() -> Array:
	# The game's backdrop gives the blue roof; the kit's shoji wall covers its body.
	# The registered baseline is exactly the bottom of row three.
	var result: Array = []
	if state.is_empty(): return result
	for column in range(-1, 8):
		result.append({"key": "backdrop-wall", "x": column, "width": 1, "base": cell_base(column, 2.5)})
		result.append({"key": "room-north-wall", "x": column, "width": 1, "base": cell_base(column, 2.5)})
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

const SIDE_NAME := {"N": "north", "E": "east", "S": "south", "W": "west"}
const SIDE_OPP := {"N": "S", "E": "W", "S": "N", "W": "E"}

## A room belt tile's drawing from its links (room belts, the #100 rules):
## [kit shape, direction, still]; a junction draws its own way (`joint`).
static func link_shape(ins: Array, outs: Array) -> Array:
	var links: Array = ins + outs
	if links.size() >= 3: return ["belt-straight-e", "S", false]
	var travel_in := ""
	var travel_out := ""
	var still := false
	if ins.size() == 1 and outs.size() == 1:
		travel_in = SIDE_NAME[SIDE_OPP[ins[0]]]; travel_out = SIDE_NAME[outs[0]]
	elif links.size() == 2:
		travel_in = SIDE_NAME[SIDE_OPP[links[0]]]; travel_out = SIDE_NAME[links[1]]; still = true
	elif ins.size() == 1: return ["belt-end-e", BELT_FACING[SIDE_NAME[SIDE_OPP[ins[0]]]], false]
	elif outs.size() == 1: return ["belt-start-e", BELT_FACING[SIDE_NAME[outs[0]]], false]
	else: return ["belt-straight-e", "S", true]
	if travel_in == travel_out or DIRECTIONS[travel_in] == -DIRECTIONS[travel_out]: return ["belt-straight-e", BELT_FACING[travel_out], still or travel_in != travel_out]
	var corner: Array = CORNER_FACING[travel_in + ":" + travel_out]
	return [corner[0], corner[1], still]

func _belt_shape(belt: Dictionary) -> Array:
	if belt.has("ins"): return link_shape(belt.ins, belt.get("outs", []))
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

func _belt(belt: Dictionary, tint := Color.WHITE) -> void:
	var shape := _belt_shape(belt)
	var base := cell_base(float(belt.x), float(belt.y))
	var seconds := 0.0 if reduced_motion else float(state.elapsed)
	var parts := SeatArt.belt_parts(str(shape[0]), str(shape[1]))
	if parts.is_empty():
		sprite(str(shape[0]), base, "running", str(shape[1]), seconds, -1.0, tint)
		return
	# #109 kit: a static body, the moving deck and the rails. The catalog belt's
	# shadow proxy stands for the whole tile.
	if (_cast_shadows or _collect_ground_shadows) and not _record_only: _ground_shadows.add_caster(str(shape[0]), base, cell, str(shape[1]))
	var kind := _shadow_kind
	_shadow_kind = ""
	if _reached_belts.has(str(belt.get("id", ""))):
		# A tile the shown seat takes plates from glows cyan.
		var pulse := 0.0 if reduced_motion else 0.12 * sin(time * 4.0)
		tint *= Color(0.62 - pulse, 1.3 + pulse, 1.75 + pulse)
	if belt.get("joint") is Dictionary:
		# A chute joins the loop here (#100): the junction body, each way's moving deck.
		var joint: Dictionary = belt.joint
		sprite(BeltJunction.body_id(joint.ins, joint.outs), base, "static", "S", 0.0, -1.0, tint)
		if not _record_only and not _collect_ground_shadows:
			BeltJunction.draw_decks(self, art, base, cell, joint.ins, joint.outs, seconds, tint)
			BeltJunction.draw_corners(self, art, base, cell, joint.ins, joint.outs, false, seconds, tint)
			BeltJunction.draw_seams(self, base, cell, joint.ins, joint.outs, tint)
		# A closed side a chair reaches opens like a straight belt's: its notch
		# shows and the lip over it sinks away.
		var opened_sides: Array = belt.get("open_rails", [])
		for lip in BeltJunction.closed_lips(joint.ins, joint.outs):
			var height := _sink("%s|%s" % [belt.get("id", ""), lip[2]], 1.0 if str(lip[3]) != "" and opened_sides.has(lip[2]) else 0.0)
			if height > 0.0: sprite(str(lip[3]), base, "static", str(lip[1]), 0.0, -1.0, tint)
			if height < 1.0: sprite(str(lip[0]), base, "static", str(lip[1]), 0.0, -1.0, Color(tint, tint.a * (1.0 - height)))
		if not _record_only and not _collect_ground_shadows: BeltJunction.draw_corners(self, art, base, cell, joint.ins, joint.outs, true, seconds, tint)
		_shadow_kind = kind
		return
	var direction := str(shape[1])
	sprite(str(parts.body), base, "static", direction, 0.0, -1.0, tint)
	sprite(str(parts.deck), base, "static", direction, 0.0 if shape.size() > 2 and shape[2] else seconds, -1.0, tint)
	# A reached edge shows its notch; the lip over it sinks away. A corner's
	# outer arc draws whole while both of its halves stand.
	var lips: Dictionary = parts.lips
	var notches: Dictionary = parts.notches
	var opened: Array = belt.get("open_rails", [])
	var arc := ""
	for part in lips:
		if "+" in str(part) and Array(str(part).split("+")).all(func(half): return lips.has(half)): arc = str(part)
	var sunk := {}
	for part in lips:
		if part != arc: sunk[part] = _sink("%s|%s" % [belt.get("id", ""), part], 1.0 if notches.has(part) and opened.has(part) else 0.0)
	for part in notches:
		if float(sunk.get(part, 0.0)) > 0.0: sprite(str(notches[part]), base, "static", direction, 0.0, -1.0, tint)
	var halves: Array = Array(arc.split("+")) if arc != "" else []
	var whole := arc != "" and halves.all(func(half): return float(sunk.get(half, 0.0)) <= 0.0)
	for part in lips:
		if part == arc or (whole and part in halves): continue
		var height := float(sunk.get(part, 0.0))
		if height < 1.0: sprite(str(lips[part]), base, "static", direction, 0.0, -1.0, Color(tint, tint.a * (1.0 - height)))
	if whole: sprite(str(lips[arc]), base, "static", direction, 0.0, -1.0, tint)
	_shadow_kind = kind

## Moves a rail toward up (0) or sunk (1) at its sink speed; returns its height.
func _sink(key: String, want: float) -> float:
	var record: Variant = _rail_sink.get(key)
	if record == null or reduced_motion or _record_only:
		_rail_sink[key] = [want, time]
		return want
	var height := move_toward(float(record[0]), want, maxf(0.0, time - float(record[1])) / RAIL_SINK_SECONDS)
	_rail_sink[key] = [height, time]
	return height

func dish_base(belt: Dictionary) -> Vector2:
	if belt.has("ins"):
		# One tile a tick (#100 rules): from where the plate came to its tile, eased.
		var q := clampf(float(belt.get("travel_progress", 1.0)), 0.0, 1.0)
		var eased := q * q * (3.0 - 2.0 * q)
		var from := Vector2(float(belt.get("from_x", belt.x)), float(belt.get("from_y", belt.y)))
		var at := from.lerp(Vector2(float(belt.x), float(belt.y)), eased)
		return cell_base(at.x, at.y) + art.socket("belt-straight-e", "deck", "S") * cell / art.cell_size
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

func _seat_at(seat: Dictionary, base: Vector2, pitch: float, tint := NO_TINT) -> void:
	var colour := activity_tint(seat) if tint == NO_TINT else tint
	var layers := SeatArt.layers(seat)
	if layers.is_empty():
		sprite("stool-wood", base, "static", str(FACING.get(seat.get("facing", "south"), "S")), 0.0, pitch, colour)
		return
	# `base` is the seat's top-left tile; its layers stand on the footprint centre.
	var centre := Seats.centre(seat) - Vector2(float(seat.x), float(seat.y))
	layers.sort_custom(func(a, b): return float(a.depth) < float(b.depth))
	for layer in layers: sprite(str(layer.identity), base + centre * pitch, "static", str(layer.direction), 0.0, pitch, colour)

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

## The preference bubble asking for a kitchen's plate (#93): the authored bubble with its
## nigiri painted out and the plate in its place. It grows from and shrinks into its tail.
func _plate_bubble(customer: Dictionary, feedback: Dictionary, base: Vector2, pitch: float) -> void:
	var grow := 1.0
	if not reduced_motion and str(feedback.clip).ends_with("appear"): grow = smoothstep(0.0, 0.25, float(feedback.seconds))
	elif str(feedback.clip).ends_with("fade"): grow = 0.0 if reduced_motion else 1.0 - smoothstep(0.0, 0.3, float(feedback.seconds))
	if grow <= 0.01: return
	var side := pitch * grow
	sprite("bubble-preference", base, "idle", "S", 0.0, side)
	var px: float = side / art.cell_size
	var face := base - Vector2(0, 56.0) * px
	if not _record_only:
		var patch := PackedVector2Array()
		for i in 32: patch.append(face + Vector2(cos(i * TAU / 32.0) * 24.0, sin(i * TAU / 32.0) * 16.0 - 1.0) * px)
		draw_colored_polygon(patch, Color("fbf4e2"))
	_draw_recipe_centered(str(customer.preferred_recipe_id), face + Vector2(0, 3.0) * px, side * 0.62)

func _feedback_at(customer: Dictionary, base: Vector2, pitch: float) -> void:
	var feedback := customer_feedback(customer)
	if feedback.is_empty():
		return
	var bubble_base: Vector2 = base + customer_pose_offset(customer, pitch) + BUBBLE_ATTACHMENT * pitch / art.cell_size
	if feedback.object == "tea-ask":
		TipArt.draw_tea_ask(self, bubble_base, pitch, float(feedback.timer), str(customer.get("id", "")))
		return
	if feedback.object == "bubble-preference" and _is_plate(str(customer.get("preferred_recipe_id", ""))): _plate_bubble(customer, feedback, bubble_base, pitch)
	else: sprite(feedback.object, bubble_base, feedback.clip, "S", 0.0 if reduced_motion else float(feedback.seconds), pitch)
	if float(feedback.timer) >= 0.0:
		var center: Vector2 = bubble_base + Vector2(37, -84) * pitch / art.cell_size
		var radius := pitch * 0.115
		var stroke := maxf(1.4 * _native_screen_pixel_scale, pitch * 0.032)
		draw_circle(center, radius + stroke, Color("fff5dc"))
		draw_arc(center, radius, 0, TAU, 36, Color("c5ccbc"), stroke, true)
		var progress := float(feedback.timer)
		if progress > 0.001:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 36, Color("3c8d7b") if progress > 0.25 else Color("bf8147"), stroke, true)

## A dish's art: the content's recipe, or a white plate's sizes for a kitchen's plate (#93).
func _recipe(identity: String) -> Dictionary:
	return state.get("recipes", {}).get(identity, {"tier": "White", "food_cell": 2})

func _is_plate(identity: String) -> bool:
	return not state.get("recipes", {}).has(identity) and Kitchen.is_dish(identity)

func _draw_recipe(identity: String, bounds: Rect2, tint := Color.WHITE) -> void:
	if _collect_ground_shadows: return
	if _is_plate(identity):
		# The kitchen draws its plates at one cell; a belt dish here is 0.76 of one.
		var pitch := bounds.size.x / 0.76
		var at := bounds.position + RecipeArt.plate_center(_recipe(identity)) * bounds.size.x
		var level := Kitchen.level_of(identity)
		for layer in PlateArt.layers(art, Kitchen.plate_of(identity), level):
			sprite(str(layer[0]), at - Vector2(0, float(layer[1]) * pitch), "static", "S", 0.0, pitch * float(layer[2]), tint)
		if level >= 0 and not _record_only: PlateArt.glints(self, at, pitch, level, time, at.x * 0.003, tint.a, reduced_motion)
		return
	var recipe: Dictionary = state.get("recipes", {}).get(identity, {"tier":"White", "food_cell":3 if identity == "cucumber_maki" else 2})
	if painting_floor(): tint.a *= .28
	if _capture_hits and _keeps_hits():
		# A plate selects its owning chef, belt or guest, like any attachment.
		for layer in RecipeArt.dish_layers(recipe, bounds):
			_hit_records.append(layer.merged({"owner_id": _current_owner, "art_id": DISHES.get(identity, "dish-" + identity), "clip": "static", "direction": "S", "frame": 0, "frames": 1, "tint": tint}))
	if not _record_only: RecipeArt.draw_dish(self, recipe, bounds, false, tint)

func _actor_recipe(actor: Dictionary, base: Vector2, pitch: float, recipe: String, loading: bool, identity := "") -> void:
	if _collect_ground_shadows: return
	if identity.is_empty(): identity = str(actor.get("art_id", "customer-rosa"))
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
		var recipe := _recipe(str(guest.meal_dish.recipe_id))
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
		var recipe := _recipe(str(flight.recipe_id))
		var edge := lerpf(cell*0.76,cell*landing.z/RecipeArt.plate_visible_width(recipe),t)
		_draw_recipe_centered(str(flight.recipe_id),center,edge)

func painting_floor() -> bool:
	return floor_visuals_active and state.get("mode")=="edit" and state.get("editor",{}).get("layer")=="floor" and not str(state.get("editor",{}).get("floor_brush","")).is_empty()


# ---------------------------------------------------------------- Belt tab (room belts, 2026-12-24)
## The room's belt is built like the #100 kitchen's: tap an inlet or a belt
## tile, then a lit tile to lay belt (cyan) or join belt (amber). Points here are
## this view's own coordinates; tiles are room tiles ("x,y" from the room's top row).

func belt_building() -> bool:
	return _is_room() and state.get("mode") == "edit" and state.get("editor", {}).get("layer") == "belt"

func belt_line() -> Dictionary:
	return state.get("room", {}).get("line", {})

func belt_tile_base(k: String) -> Vector2:
	var p := Kitchen.xy(k)
	return cell_base(p.x, p.y + _room_top())

func _belt_deck() -> float: return BELT_DECK_PX * cell / 128.0

## Where a hatch stands, as the room plan draws it.
func belt_hatch_base(c: Dictionary) -> Vector2:
	var at := int(c.get("at", 3))
	var top := _room_top()
	match str(c.get("wall", "W")):
		"N": return cell_base(at, top - 0.86)
		"S":
			var slot := _room_slot("S", at)
			return cell_base(slot.x, slot.y)
		"W": return cell_base(-0.7, top + at)
	return cell_base(6.7, top + at)

## The point a head or target names.
func belt_point(head: Variant) -> Vector2:
	if head is String: return belt_tile_base(head)
	return belt_hatch_base(Kitchen.connector(belt_line(), int(head)))

func _belt_tile_at(p: Vector2) -> String:
	var camera: Dictionary = state.get("camera", {"x": 0.0, "y": 0.0})
	var c := (p - floor_origin) / cell + Vector2(float(camera.x), float(camera.y))
	var x := floori(c.x)
	var y := floori(c.y - _room_top())
	return Kitchen.key(x, y) if x >= 0 and y >= 0 and x < 7 and y < 7 else ""

## A tile's raised piece reaches the deck above its floor tile: a point names the raised tile first.
func belt_tiles_at(p: Vector2) -> Array:
	var out: Array = []
	for k in [_belt_tile_at(p + Vector2(0, _belt_deck())), _belt_tile_at(p)]:
		if k != "" and not out.has(k): out.append(k)
	return out

func belt_connector_at(p: Vector2) -> int:
	var best := -1
	var distance := INF
	for c in belt_line().get("connectors", []):
		var d := p - (belt_hatch_base(c) - Vector2(0, 0.3 * cell))
		if absf(d.x) < 0.5 * cell and absf(d.y) < 0.62 * cell and d.length_squared() < distance:
			distance = d.length_squared(); best = int(c.id)
	return best

## The active head's ghosts, or every unconnected inlet's first tile.
func belt_ghosts() -> Array:
	var line := belt_line()
	if line.is_empty(): return []
	var out: Array = []
	if belt_head != null:
		for g in Kitchen.ghosts_of(line, belt_head): out.append(g.merged({"head": belt_head}))
		return out
	for c in line.connectors:
		if c.kind != "in": continue
		for g in Kitchen.ghosts_of(line, int(c.id)):
			if g.kind == "build": out.append(g.merged({"head": int(c.id)}))
	return out

func belt_ghost_at(p: Vector2, hatch: int) -> Dictionary:
	var gs := belt_ghosts()
	for k in belt_tiles_at(p):
		for g in gs:
			if g.kind != "outlet" and g.to == k: return g
	for g in gs:
		if g.kind == "outlet" and hatch >= 0 and int(g.to) == hatch: return g
	return {}

func belt_at(p: Vector2) -> String:
	for k in belt_tiles_at(p):
		if belt_line().get("belts", {}).has(k): return k
	return ""

func _belt_unit() -> float: return portrait.size.x / 720.0

func _belt_overlay() -> void:
	var line := belt_line()
	if line.is_empty(): return
	var t := 0.0 if reduced_motion else time
	var u := _belt_unit()
	for c in line.connectors:
		_belt_carets(c, t)
		if belt_head is int and int(belt_head) == int(c.id): _belt_ellipse(belt_hatch_base(c) - Vector2(0, 0.25 * cell), Vector2(0.55, 0.42) * cell, BELT_CYAN, 3.0 * u)
	var pulse := 0.62 + 0.18 * sin(time * 4.0)
	for g in belt_ghosts():
		if g.kind == "outlet": _belt_beckon(belt_hatch_base(Kitchen.connector(line, int(g.to))), t)
		else: _belt_ghost(g, pulse)
	if belt_head is String: _belt_selected(belt_tile_base(belt_head))
	for k in Kitchen.loose_ends(line):
		if belt_head is String and k == belt_head: continue
		var b := belt_tile_base(k)
		var bob := sin(time * 3.0 + b.x) * 2.0 * u
		var bubble := UiKit.art("bubbles/bubble-alert")
		var warn := UiKit.art("bubbles/warning")
		var top := b.y - 1.25 * cell + bob
		if bubble != null: draw_texture_rect(bubble, Rect2(b.x - 15.0 * u, top - 16.0 * u, 30.0 * u, 32.0 * u), false)
		if warn != null: draw_texture_rect(warn, Rect2(b.x - 9.0 * u, top - 12.0 * u, 18.0 * u, 18.0 * u), false)

## The tile as it would be after the tap, tinted: cyan to build, amber to join.
func _belt_ghost(g: Dictionary, pulse: float) -> void:
	var line := belt_line()
	var hypothetical := line.duplicate()
	hypothetical.belts = line.belts.duplicate(true)
	hypothetical.plates = {}
	if not Kitchen.draw(hypothetical, g.head, g.to).ok: return
	var links: Dictionary = hypothetical.belts[g.to]
	var p := Kitchen.xy(g.to)
	var view := {"id": "ghost-" + str(g.to), "x": p.x, "y": p.y + _room_top(), "ins": links.ins, "outs": links.outs}
	if links.ins.size() + links.outs.size() >= 3: view.joint = {"ins": links.ins, "outs": links.outs}
	var color: Color = BELT_AMBER if g.kind == "joint" else BELT_CYAN
	var kind := _shadow_kind
	_shadow_kind = ""
	_belt(view, Color(0.45 + color.r * 1.1, 0.45 + color.g * 1.1, 0.45 + color.b * 1.1, pulse))
	_shadow_kind = kind

## The active tile: a cyan outline round the whole belt piece.
func _belt_selected(at: Vector2) -> void:
	var u := _belt_unit()
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width_all(maxi(2, roundi(3.0 * u)))
	box.border_color = Color(BELT_CYAN, 0.8 + 0.2 * sin(time * 4.0))
	box.set_corner_radius_all(roundi(8.0 * u))
	box.shadow_color = Color(BELT_CYAN, 0.45)
	box.shadow_size = roundi(6.0 * u)
	var top := at.y - _belt_deck() - cell * 0.5
	draw_style_box(box, Rect2(at.x - cell * 0.5, top, cell, at.y + cell * 0.5 - top))

func _belt_ellipse(centre: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 49: points.append(centre + Vector2(cos(i * TAU / 48.0) * radii.x, sin(i * TAU / 48.0) * radii.y))
	draw_polyline(points, Color(color, color.a * 0.35), width * 3.0, true)
	draw_polyline(points, color, width, true)

## An outlet the active tile can run into: a steady ring and one closing in on it.
func _belt_beckon(at: Vector2, t: float) -> void:
	var u := _belt_unit()
	var f := fmod(t * 0.9, 1.0)
	var centre := at - Vector2(0, 0.25 * cell)
	_belt_ellipse(centre, Vector2(0.55, 0.42) * cell, BELT_CYAN, 3.0 * u)
	var k := 1.0 + 1.1 * (1.0 - f) * (1.0 - f)
	_belt_ellipse(centre, Vector2(0.55, 0.42) * cell * k, Color(BELT_CYAN, minf(1.0, f * 3.0) * (1.0 - f * 0.3)), 2.5 * u)

## The glass on a hatch's top, found once per sprite from its pixels (the first
## band of bright, saturated rows from the top), relative to the hatch's root.
func belt_glass(identity: String, direction: String) -> Rect2:
	var cache_key := "%s|%s|%s" % [identity, direction, cell]
	if _belt_glass.has(cache_key): return _belt_glass[cache_key]
	var drawn: Array = art.frame_draw(identity, "static", direction, 0.0)
	var box := Rect2()
	if not drawn.is_empty():
		var image: Image = (drawn[0] as Texture2D).get_image()
		if image != null and image.is_compressed(): image.decompress()
		if image != null:
			var region: Rect2 = drawn[1]
			var picture := image.get_region(Rect2i(region))
			var x0 := 1 << 30; var y0 := -1; var x1 := -1; var y1 := -1
			for y in picture.get_height():
				var n := 0; var a := 1 << 30; var b := -1
				for x in range(0, picture.get_width(), 2):
					var c := picture.get_pixel(x, y)
					var hi := maxf(c.r, maxf(c.g, c.b)); var lo := minf(c.r, minf(c.g, c.b))
					if c.a > 0.78 and hi > 0.59 and hi - lo > 0.31: n += 1; a = mini(a, x); b = maxi(b, x)
				if n > 3:
					if y0 < 0: y0 = y
					y1 = y; x0 = mini(x0, a); x1 = maxi(x1, b)
				elif y0 >= 0: break
			if x1 >= 0:
				var registered: Rect2 = art.registered_rect(identity, Vector2.ZERO, cell, "static", direction)
				var trim: Rect2 = drawn[2]
				var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
				var scale_by := target.size / Vector2(picture.get_size())
				box = Rect2(target.position + Vector2(x0, y0) * scale_by, Vector2(x1 + 1 - x0, y1 + 1 - y0) * scale_by)
	_belt_glass[cache_key] = box
	return box

## Carets drift across a hatch's top glass the way plates go, clipped to the glass.
func _belt_carets(c: Dictionary, t: float) -> void:
	var face: String = ROOM_FACE[str(c.wall)]
	var box := belt_glass("room-hatch-%s" % c.kind, face)
	if box.size == Vector2.ZERO: return
	var direction: String = face if c.kind == "in" else Kitchen.OPP[face]
	var d: Vector2 = BELT_SCREEN[direction]
	var rect := Rect2(belt_hatch_base(c) + box.position, box.size)
	var centre := rect.get_center()
	var along := rect.size.x if d.x != 0.0 else rect.size.y
	var across := rect.size.y if d.x != 0.0 else rect.size.x
	var w := minf(across * 0.22, along * 0.28)
	var span := along / 2.0 + w
	var clip := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 2:
		var f := fmod(t * 0.7 + i / 2.0, 1.0)
		var p := centre + d * (f - 0.5) * span * 2.0
		var side := Vector2(-d.y, d.x)
		var line := PackedVector2Array([p - d * w - side * w * 1.4, p + d * w * 0.5, p - d * w + side * w * 1.4])
		var color := Color(1, 1, 1, 0.9 * sin(f * PI))
		for piece in Geometry2D.intersect_polyline_with_polygon(line, clip):
			if piece.size() >= 2: draw_polyline(piece, color, maxf(2.0 * _belt_unit(), w * 0.55), true)
