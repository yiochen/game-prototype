extends Control
## .ui-chip: a fact on a catalog (an icon, glyph or port, then a short text).
##   setup({"icon": "currency/cash", "text": "9/min"}, unit)
##   setup({"glyph": "warning", "text": "Plates dropped", "tone": "short"}, unit)   short | ok
##   setup({"port": "in", "text": "2 in"}, unit)
## update({"text": "10/min"}) changes a live chip (any setup key) and swells it (UiMotion.bump).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const TONES := {"": [Color("f6e2bd"), Color("633b21")], "short": [Color("fbd9cf"), Color("b84432")], "ok": [Color("d9efd2"), Color("2c6b34")]}
var unit := 1.0
var props := {}
var _text := ""
var _icon: Texture2D
var _glyph: Texture2D
var _port := ""
var _ink := Color.BLACK
var _box: UiBox
var _port_box: UiBox
var _paint: Control

func _init() -> void:
	# Downscaled kit art is filtered through its mipmaps, as a browser filters an <img>.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = UiBox.new(); add_child(_box)
	_paint = Control.new(); _paint.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_paint)
	_paint.draw.connect(_draw_content)

func update(changes: Dictionary) -> void:
	var next := props.duplicate(); next.merge(changes, true)
	setup(next, unit)
	UiMotion.bump(self, 1.08)

func setup(chip_props: Dictionary, scale_unit: float) -> void:
	props = chip_props; unit = scale_unit
	_text = str(props.get("text", ""))
	_icon = UiKit.art(props.icon) if props.has("icon") else null
	_glyph = UiKit.glyph(props.glyph) if props.has("glyph") else null
	_port = str(props.get("port", ""))
	var tone: Array = TONES[str(props.get("tone", ""))]
	_ink = tone[1]
	var w := 10.0 + _lead() + (5.0 if _lead() > 0.0 else 0.0) + UiKit.text_width(_text, 14.0 * unit) / unit + 10.0
	size = Vector2(w, 30.0) * unit
	_box.configure({"radius": 15.0, "fill": tone[0], "insets": [[0, 1, 2, 0, Color("80542e30")]]}, unit)
	_box.size = size; _paint.size = size
	if _port != "":
		if _port_box == null: _port_box = UiBox.new(); add_child(_port_box); move_child(_port_box, 1)
		_port_box.show()
		_port_box.configure(UiKit.port(_port == "in"), unit)
		_port_box.position = Vector2(10.0, 8.0) * unit; _port_box.size = Vector2(14.0, 14.0) * unit
	elif _port_box: _port_box.hide()
	_paint.queue_redraw()

func _lead() -> float:
	if _icon: return 20.0 * _icon.get_width() / _icon.get_height()
	if _glyph: return 18.0
	if _port != "": return 14.0
	return 0.0

func _draw_content() -> void:
	var x := 10.0 * unit
	var cy := 15.0 * unit
	if _icon:
		var w := _lead() * unit
		_paint.draw_texture_rect(_icon, Rect2(Vector2(x, cy - 10.0 * unit), Vector2(w, 20.0 * unit)), false)
	elif _glyph:
		_paint.draw_texture_rect(_glyph, Rect2(Vector2(x, cy - 9.0 * unit), Vector2.ONE * 18.0 * unit), false, _ink)
	if _lead() > 0.0: x += (_lead() + 5.0) * unit
	UiKit.draw_text(_paint, _text, x, cy, 14.0, unit, _ink)
