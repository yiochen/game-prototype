extends Control
## .ui-count: the red count badge (the new dot with a number) on a HUD capsule or tab.
## Decorative; the owning control carries the accessible count. set_value() animates: the
## badge pops in from 0, swells on a new number, and shrinks away at 0. It stays anchored at
## its right edge when the number gets wider.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
var value := 0
var unit := 1.0
var _box: UiBox
var _ink: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = UiBox.new(); add_child(_box)
	_ink = Control.new(); _ink.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_ink)
	_ink.draw.connect(_draw_ink)

func setup(count: int, scale_unit: float) -> void:
	value = count; unit = scale_unit
	var w := maxf(22.0, UiKit.text_width(str(value), 12.0 * unit) / unit + 10.0)
	size = Vector2(w, 22.0) * unit
	_box.configure({"radius": 11.0, "fill": UiKit.RED, "shadows": [[0, 2, 3, 0, Color("00000033")], [0, 0, 0, 2, Color("fff1d5")]]}, unit)
	_box.size = size; _ink.size = size; _ink.queue_redraw()
	pivot_offset = size * 0.5

func set_value(count: int) -> void:
	if count == value: return
	var was := value
	if count <= 0: value = 0; UiMotion.vanish(self); return  # keeps the old number while it shrinks
	var right := position.x + size.x
	setup(count, unit)
	position.x = right - size.x
	if was <= 0 or not visible: UiMotion.pop(self)
	else: UiMotion.bump(self, 1.3)

func _draw_ink() -> void:
	var t := str(value)
	UiKit.draw_text(_ink, t, (size.x - UiKit.text_width(t, 12.0 * unit)) * 0.5, size.y * 0.5, 12.0, unit, Color.WHITE)
