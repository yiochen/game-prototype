extends Button
## .ui-close: the round cream close button (44 px) with its ✕. A press sinks it onto its
## lip and eases back (UiMotion.press).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
var unit := 1.0
var held := false
var sink := 0.0: set = _set_sink
var _down := false
var _box: UiBox
var _paint: Control

func _init() -> void:
	text = "Close"
	for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: add_theme_color_override(key, Color.TRANSPARENT)
	_box = UiBox.new(); add_child(_box)
	_paint = Control.new(); _paint.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_paint)
	_paint.draw.connect(_draw_mark)
	button_down.connect(func(): _down = true; UiMotion.press(self, "sink", true))
	button_up.connect(func(): _down = false; UiMotion.press(self, "sink", false))

func setup(props: Dictionary, scale_unit: float) -> void:
	unit = scale_unit; held = bool(props.get("pressed", false)); sink = 1.0 if held else 0.0
	size = Vector2(44.0, 44.0) * unit; custom_minimum_size = size
	_layout()

func _set_sink(value: float) -> void:
	var was_pressed := sink > 0.5
	sink = value
	if _box == null: return
	if (sink > 0.5) != was_pressed or _box.spec.is_empty(): _layout()
	else: _box.position.y = 2.0 * unit * sink; _paint.position = _box.position

func _layout() -> void:
	var pressed := sink > 0.5
	# The lip shadow keeps the face's bottom edge on it: 3 px at rest, 1 px sunk 2 px.
	_box.configure({"radius": 22.0, "fill": Color("fff6dd"), "fill_bottom": Color("ffe0a9"), "border": 1.0, "border_color": Color("dcaa70"),
		"insets": [[0, 1 if pressed else 2, 0, 0, Color("fffdf0")]], "shadows": [[0, 3.0 - 2.0 * clampf(sink, 0.0, 1.0), 0, 0, Color("bc824b")]]}, unit)
	_box.position = Vector2(0, 2.0 * unit * sink); _box.size = size
	_paint.position = _box.position; _paint.size = size; _paint.queue_redraw()

## The ✕: two 16 x 3 rounded bars crossed at the centre (ui-kit.css .ui-close::before/::after).
func _draw_mark() -> void:
	var c := size * 0.5
	for angle in [PI * 0.25, -PI * 0.25]:
		var along := Vector2.from_angle(angle) * 6.5 * unit
		_paint.draw_line(c - along, c + along, Color("633218"), 3.0 * unit, true)
		for end in [c - along, c + along]: _paint.draw_circle(end, 1.5 * unit, Color("633218"), true, -1.0, true)
