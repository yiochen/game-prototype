extends Control
## A dish or an ingredient drawn alone (#94): on paper, on a plate with its glints, or as the
## silhouette of one not known yet; `rays` turn behind it. The Plater's sheet, the dish log,
## the inlet picker and the dive's catch award share it. It repaints only when it changes.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const PlateArt = preload("res://scripts/kitchen/plate_art.gd")
const TINT = preload("res://scripts/kitchen/tint.gdshader")
const RAYS = preload("res://assets/kitchen/rays.png")
## On cream, so an opaque colour: its layers overlap.
const SHADOW := Color("d4ba95")
## Seconds for the rays to turn once.
const TURN := 14.0
var art
var on: Array = []
var level := Kitchen.PAPER
var dark := false
## Cells across the picture, and how far down it the plate's middle is. A close-up of one
## ingredient uses CLOSE.
var cells := 0.84
var middle := 0.548
const CLOSE := [0.36, 0.72]
var reduced_motion := false
var _rays: TextureRect
var _held: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(_layout)
	set_process(false)

func close_up() -> void:
	cells = CLOSE[0]; middle = CLOSE[1]; clip_contents = true

func with_rays() -> void:
	_rays = TextureRect.new(); _rays.texture = RAYS; _rays.show_behind_parent = true; _rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rays.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_rays)
	set_process(true)
	_layout()

func put(dish: Array, plate := Kitchen.PAPER, unknown := false, shadow := SHADOW) -> void:
	if dish == on and plate == level and unknown == dark: return
	on = dish; level = plate; dark = unknown
	material = null
	if dark:
		material = ShaderMaterial.new(); material.shader = TINT
		material.set_shader_parameter("tint", Color(shadow, 1.0)); material.set_shader_parameter("amount", 1.0)
	self_modulate.a = shadow.a if dark else 1.0
	queue_redraw()

func _layout() -> void:
	if _rays != null:
		# The rays reach a little past the picture (style.css `.rays::before` inset -6px of 88).
		_rays.size = size * 1.137; _rays.position = (size - _rays.size) * 0.5; _rays.pivot_offset = _rays.size * 0.5
	queue_redraw()

func _process(delta: float) -> void:
	if _rays != null and is_visible_in_tree() and not reduced_motion: _rays.rotation = fposmod(_rays.rotation + delta * TAU / TURN, TAU)

func _draw() -> void:
	_held.clear()
	if art == null or on.is_empty() or size.x <= 0.0: return
	var cell := size.x / cells
	var at := Vector2(size.x * 0.5, size.y * middle)
	if dark:
		var close := clip_contents
		var grow := 1.0 if close else 1.7
		var up := 0.0
		if not close: at.y += 0.08 * cell
		for token in on:
			_layer("kitchen-stack-%s" % token, at - Vector2(0, up * PlateArt.HEIGHT * cell), cell * grow)
			up += float(PlateArt.kit().heights[token]) * grow
		return
	for layer in PlateArt.layers(art, on, level): _layer(layer[0], at - Vector2(0, float(layer[1]) * cell), cell * float(layer[2]))
	if level >= 0: PlateArt.glints(self, at, cell, level, 0.0, 0.06)

func _layer(identity: String, at: Vector2, pitch: float) -> void:
	var drawn: Array = art.frame_draw(identity, "static", "S", 0.0)
	if drawn.is_empty(): return
	var registered: Rect2 = art.registered_rect(identity, at, pitch, "static", "S")
	var trim: Rect2 = drawn[2]
	draw_texture_rect_region(drawn[0], Rect2(registered.position + trim.position * registered.size, trim.size * registered.size), drawn[1], Color.WHITE, false)
	_held.append(drawn[0])
