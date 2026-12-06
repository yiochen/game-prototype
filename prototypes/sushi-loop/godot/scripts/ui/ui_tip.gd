extends Control
## .ui-tip: a short walnut note with a caret (red for a warning; caret on top with "below").
##   setup({"text": "Not in this preview"}, unit)
##   setup({"text": "Open a plot next to the pier first", "warn": true}, unit)
## Its size is the note; the caret draws just outside it. appear() pops it out of its caret,
## dismiss() shrinks it back (UiMotion).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
var unit := 1.0
var _text := ""
var _below := false
var _color := Color("6e3016")
var _box: UiBox
var _paint: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = UiBox.new(); add_child(_box)
	_paint = Control.new(); _paint.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_paint)
	_paint.draw.connect(_draw_content)

func setup(props: Dictionary, scale_unit: float) -> void:
	unit = scale_unit
	_text = str(props.get("text", ""))
	_below = bool(props.get("below", false))
	_color = UiKit.SHORT if props.get("warn", false) else Color("6e3016")
	var box := UiKit.line_box(14.0)
	var line := box.x + box.y
	size = Vector2(28.0 + UiKit.text_width(_text, 14.0 * unit) / unit, 16.0 + line) * unit
	_box.configure({"radius": 17.0, "fill": _color, "shadows": [[0, 4, 10, 0, Color("3a1a0844")]]}, unit)
	_box.size = size; _paint.size = size
	_paint.queue_redraw()

func appear() -> void:
	UiMotion.pop(self); pivot_offset = Vector2(size.x * 0.5, 0.0 if _below else size.y)

func dismiss() -> void:
	UiMotion.vanish(self); pivot_offset = Vector2(size.x * 0.5, 0.0 if _below else size.y)

func _draw_content() -> void:
	var cx := size.x * 0.5
	var points := PackedVector2Array([Vector2(cx - 7.0 * unit, size.y), Vector2(cx + 7.0 * unit, size.y), Vector2(cx, size.y + 7.0 * unit)]) if not _below \
		else PackedVector2Array([Vector2(cx - 7.0 * unit, 0), Vector2(cx, -7.0 * unit), Vector2(cx + 7.0 * unit, 0)])
	_paint.draw_colored_polygon(points, _color)
	UiKit.draw_text(_paint, _text, 14.0 * unit, size.y * 0.5, 14.0, unit, UiKit.CREAM)
