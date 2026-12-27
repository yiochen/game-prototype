extends "res://scripts/game_button.gd"
## The pill beside an outlet hatch inside a room (#93): the green port, then where its
## pipe goes on the pier map with ✎, or "+ Pipe" when none is there. A tap leads to link mode.
##   place(outlet index, room key, target key or "", hatch point, side, bounds, unit)
const UiBox = preload("res://scripts/ui/ui_box.gd")
const Locator = preload("res://scripts/ui/ui_locator.gd")
const PORT := 14.0
const GAP := 7.0
const HEIGHT := 46.0
var outlet := 0
var from_key := ""
var target := ""
var _port: UiBox
var _map: Locator

func _init() -> void:
	super()
	tone = Tone.SECONDARY
	caption_px = 16.0
	radius = 999.0
	_port = UiBox.new(); visual.add_child(_port)
	_map = Locator.new(); visual.add_child(_map)

## `side` is the hatch's wall: the pill hangs inward from a side wall, and above a north
## or south one. It stays inside `bounds`.
func place(index: int, me: String, to: String, at: Vector2, side: String, bounds: Rect2, scale_unit: float) -> void:
	outlet = index; from_key = me; target = to
	text = "+ Pipe" if to == "" else ""
	glyph = null if to == "" else UiKit.glyph("edit")
	accessibility_name = "Outlet %d: %s" % [index + 1, "add a pipe" if to == "" else "change where its pipe goes"]
	var content := PORT + GAP + (UiKit.text_width("+ Pipe", 16.0 * scale_unit) / scale_unit if to == "" else Locator.SIZE.x + GAP + 16.0)
	size = Vector2(content + 26.0, HEIGHT) * scale_unit
	fit(scale_unit)
	var gap := 6.0 * scale_unit
	var place_at := at - size * 0.5
	match side:
		"W": place_at.x = at.x + gap
		"E": place_at.x = at.x - size.x - gap
		"N": place_at.y = at.y + gap
		"S": place_at.y = at.y - size.y - gap
	position = place_at.clamp(bounds.position + Vector2.ONE * gap, bounds.end - size - Vector2.ONE * gap)

func _layout_content(ink: Color) -> void:
	super(ink)
	if _port == null: return
	var middle := surface.size.y * 0.5
	var x := 13.0 * unit
	_port.configure(UiKit.port(false), unit)
	_port.size = Vector2.ONE * PORT * unit
	_port.position = Vector2(x, middle - _port.size.y * 0.5)
	x += (PORT + GAP) * unit
	_map.visible = target != ""
	if target == "":
		caption.position.x = x
		return
	_map.setup(from_key, target, unit)
	_map.position = Vector2(x, middle - _map.size.y * 0.5)
	x += _map.size.x + GAP * unit
	glyph_image.size = Vector2.ONE * 16.0 * unit
	glyph_image.position = Vector2(x, middle - 8.0 * unit)
