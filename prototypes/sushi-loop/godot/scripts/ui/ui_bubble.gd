extends Button
## .ui-bubble: a tappable world bubble in the #62 tea bubble's family: the cream bubble with
## its walnut outline and a centred tail, colour art in the round part; "alert" is red-rimmed.
## A 44 px target around a 40 x 43 face.
##   setup({"art": "bubbles/anchor"}, unit)      setup({"art": "bubbles/warning", "alert": true}, unit)
## A press sinks it onto a tighter shadow and eases back; appear() pops it in over the world,
## collect() shrinks it away (UiMotion), set_alert() swaps the rim with a swell.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const SHADOW := preload("res://scripts/ui/ui_drop_shadow.gdshader")
var unit := 1.0
var held := false
## 0 at rest, 1 pressed; eased by UiMotion.press.
var sink := 0.0: set = _set_sink
var _down := false
var _bubble: Texture2D
var _art: Texture2D
var _shadow: TextureRect
var _paint: Control

func _init() -> void:
	# Downscaled kit art is filtered through its mipmaps, as a browser filters an <img>.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	# The text is the accessible name only: clipped, so a long name never widens the 44 px target.
	clip_text = true
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]: add_theme_color_override(key, Color.TRANSPARENT)
	_shadow = TextureRect.new(); _shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _shadow.stretch_mode = TextureRect.STRETCH_SCALE
	var material := ShaderMaterial.new(); material.shader = SHADOW; _shadow.material = material
	add_child(_shadow)
	_paint = Control.new(); _paint.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_paint)
	_paint.draw.connect(_draw_face)
	button_down.connect(func(): _down = true; UiMotion.press(self, "sink", true))
	button_up.connect(func(): _down = false; UiMotion.press(self, "sink", false))

func setup(props: Dictionary, scale_unit: float) -> void:
	unit = scale_unit
	_bubble = UiKit.art("bubbles/bubble-alert" if props.get("alert", false) else "bubbles/bubble")
	_art = UiKit.art(props.art) if props.has("art") else null
	held = bool(props.get("pressed", false))
	sink = 1.0 if held else 0.0
	text = str(props.get("name", ""))
	size = Vector2(44.0, 44.0) * unit
	custom_minimum_size = size
	pivot_offset = Vector2(22.0, 44.0) * unit
	_layout()

func set_alert(on: bool) -> void:
	_bubble = UiKit.art("bubbles/bubble-alert" if on else "bubbles/bubble"); _layout(); UiMotion.bump(self, 1.12)

func appear() -> void:
	disabled = false; UiMotion.pop(self); pivot_offset = Vector2(22.0, 44.0) * unit

## Tapped and taken: shrink into its tail, then hide.
func collect() -> void:
	disabled = true; UiMotion.vanish(self); pivot_offset = Vector2(22.0, 44.0) * unit

func _set_sink(value: float) -> void:
	sink = value
	if _paint: _layout()

func _face() -> Rect2:
	# 40 x 43 face centred in the 44 px target; the square art is contained in it.
	var lift := 2.0 * sink
	var face := Rect2(Vector2(2.0, 0.5 + lift), Vector2(40.0, 43.0))
	var side := minf(face.size.x, face.size.y)
	return Rect2((face.get_center() - Vector2.ONE * side * 0.5) * unit, Vector2.ONE * side * unit)

func _layout() -> void:
	var art := _face()
	var pad := 8.0 * unit
	_shadow.texture = _bubble
	_shadow.position = art.position + Vector2(0, (3.0 - 2.0 * sink) * unit) - Vector2.ONE * pad
	_shadow.size = art.size + Vector2.ONE * pad * 2.0
	var m: ShaderMaterial = _shadow.material
	m.set_shader_parameter("rect_size", _shadow.size)
	m.set_shader_parameter("pad", pad)
	m.set_shader_parameter("sigma", (1.5 - 0.5 * clampf(sink, 0.0, 1.0)) * unit)
	m.set_shader_parameter("shadow_color", Color(0, 0, 0, 0.267))
	_paint.size = size
	_paint.queue_redraw()

func _draw_face() -> void:
	var art := _face()
	_paint.draw_texture_rect(_bubble, art, false)
	if _art:
		var center := Vector2(22.0, 22.0 + 2.0 * sink) * unit
		_paint.draw_texture_rect(_art, Rect2(center - Vector2(13.0, 16.0) * unit, Vector2.ONE * 26.0 * unit), false)
