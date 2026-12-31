extends Control
## .ui-bar: a progress bar (reputation in blue, mastery in gold, a rush's heat in orange).
##   setup({"kind": "rep", "value": 0.52, "w": 200}, unit)      "h" (12) makes a thicker one
## set_value(v) eases the fill to its new length, put(v) sets it at once (a bar that moves every frame); set_kind() swaps the colour.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const FILLS := {"rep": [Color("7cc8f0"), Color("3b93cc")], "mas": [Color("ffd15a"), Color("e3a21a")], "heat": [Color("ffb347"), Color("f2602a")]}
var value := 0.0
var kind := "rep"
var unit := 1.0
var _h := 12.0
var _track: UiBox
var _fill: UiBox

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track = UiBox.new(); add_child(_track)
	_fill = UiBox.new(); add_child(_fill)

func setup(props: Dictionary, scale_unit: float) -> void:
	unit = scale_unit
	_h = float(props.get("h", 12.0))
	size = Vector2(float(props.get("w", 200.0)), _h) * unit
	_track.configure({"radius": _h * 0.5, "fill": Color("e9d3ab"), "insets": [[0, 1, 2, 0, Color("80542e40")]]}, unit)
	_track.size = size
	set_kind(str(props.get("kind", "rep")))
	value = clampf(float(props.get("value", 0.0)), 0.0, 1.0)
	_show(value)

func set_kind(next: String) -> void:
	kind = next
	var colors: Array = FILLS[kind]
	_fill.configure({"radius": _h * 0.5, "fill": colors[0], "fill_bottom": colors[1]}, unit)

func set_value(next: float) -> void:
	var from := value
	value = clampf(next, 0.0, 1.0)
	UiMotion.count(self, from, value, _show)

func put(next: float) -> void:
	value = clampf(next, 0.0, 1.0)
	_show(value)

func _show(v: float) -> void:
	_fill.size = Vector2(size.x * v, size.y)
	_fill.visible = v > 0.0
