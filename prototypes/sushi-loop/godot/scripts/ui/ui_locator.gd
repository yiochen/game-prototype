extends Control
## The 5 x 4 pier map beside a pipe: this room dark, the room at its other end red.
## 38 x 30 kit px.
const SIZE := Vector2(38.0, 30.0)
var unit := 1.0
var me := ""
var to := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(from_key: String, to_key: String, scale_unit: float) -> void:
	me = from_key; to = to_key; unit = scale_unit
	size = SIZE * unit
	queue_redraw()

func _draw() -> void:
	for r in 4:
		for c in 5:
			var key := "%d,%d" % [c, r]
			var box := StyleBoxFlat.new()
			box.bg_color = Color("633b21") if key == me else (Color("ff624b") if key == to else Color("e1cba3"))
			box.set_corner_radius_all(int(maxf(1.0, 1.5 * unit))); box.anti_aliasing = true
			draw_style_box(box, Rect2(Vector2(c * 8.0, r * 8.0) * unit, Vector2(6.0, 6.0) * unit))
