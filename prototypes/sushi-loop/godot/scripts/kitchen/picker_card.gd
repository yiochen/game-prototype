extends Button
## One thing an inlet can send (#94): its picture over its name. One not caught yet is a
## dark shape called "???"; one just caught carries the new dot.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiDot = preload("res://scripts/ui/ui_dot.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const DishPicture = preload("res://scripts/kitchen/dish_picture.gd")
const PlaterSheet = preload("res://scripts/kitchen/plater_sheet.gd")
const SIZE := Vector2(58.0, 72.0)
var unit := 1.0
## An ingredient id, or null for nothing.
var item: Variant = null
var locked := false
var selected := false
var picture: DishPicture
var dot: UiDot
var _box: UiBox
var _name: Label
var _none: Label

func _init(sends: Variant = null) -> void:
	item = sends
	for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	_box = UiBox.new(); add_child(_box)
	picture = DishPicture.new(); picture.close_up(); add_child(picture)
	_name = PlaterSheet.label(self, "", 850, HORIZONTAL_ALIGNMENT_CENTER)
	_none = PlaterSheet.label(self, "∅", 850, HORIZONTAL_ALIGNMENT_CENTER); _none.add_theme_color_override("font_color", Color("a37a55"))
	dot = UiDot.new(); add_child(dot)
	put(false, false, false)

func put(unknown: bool, on: bool, fresh: bool) -> void:
	dot.visible = fresh
	if _name.text != "" and unknown == locked and on == selected: return
	locked = unknown; selected = on
	_name.text = "Nothing" if item == null else "???" if locked else str(Kitchen.balance().ingredients[item].name)
	accessibility_name = "Unknown ingredient. Catch it on a dive" if locked else _name.text
	_name.add_theme_color_override("font_color", Color("a37a55") if locked else UiKit.INK)
	_none.visible = item == null; picture.visible = item != null
	if item != null: picture.put([item], Kitchen.PAPER, locked, Color(Color.BLACK, 0.3))
	_restyle()

func fit(scale_unit: float) -> void:
	unit = scale_unit
	size = SIZE * unit; custom_minimum_size = size
	picture.position = Vector2(6.0, 5.0) * unit; picture.size = Vector2(46.0, 46.0) * unit
	PlaterSheet.place(_none, Rect2(6.0, 5.0, 46.0, 46.0), 24.0, unit)
	PlaterSheet.place(_name, Rect2(-2.0, 52.0, 62.0, 16.0), 12.0, unit)
	dot.setup(unit, Vector2(50.0, 8.0) * unit)
	add_theme_stylebox_override("focus", PopupSkin.focus_ring(14.0 * unit, unit))
	_restyle()

func _restyle() -> void:
	_box.size = size
	var spec := {"radius": 14.0, "fill": UiKit.CREAM, "insets": [[0, 2, 4, 0, Color("80542e24")]]}
	if selected: spec = {"radius": 14.0, "fill": Color("f3d9a8"), "border": 3.0, "border_color": Color("c9893f")}
	_box.configure(spec, unit)
