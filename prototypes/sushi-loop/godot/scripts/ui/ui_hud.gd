extends Button
## .ui-hud: the HUD capsule (money pills, Edit, icon-only HUD buttons) on the approved
## wood-editor hud-cream art, nine-sliced through its plain middle. `h` is the control height
## in kit px (78 logical art units); the art's gutter and lip draw outside it.
##   setup({"icon": "currency/cash", "text": "12,400"}, unit)          a status pill
##   setup({"glyph": "edit", "text": "Edit"}, unit)                     a button
##   setup({"glyph": "trophy", "icon_only": true, "count": 2}, unit)    an icon-only button
##   setup({"w": 150, "status": true, "name": "Hull"}, unit)             a fixed-width capsule that
##                                                                      holds the caller's own children
## A pill that only shows a value sets "status": true (no input, no focus).
## Live changes animate (UiMotion): set_amount() ticks the number and swells the capsule,
## set_count() and set_dot() pop the badge and the UiDot in and out, a press sinks and eases back.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const Wood = preload("res://scripts/wood_skin.gd")
const UiCount = preload("res://scripts/ui/ui_count.gd")
const UiDot = preload("res://scripts/ui/ui_dot.gd")
static var _wood: Wood

var unit := 1.0
var h := 44.0
var icon_art: Texture2D
var glyph_art: Texture2D
var label := ""
var icon_only := false
## A fixed width in kit px (0: fit the content).
var fixed_w := 0.0
var dot := false
var held := false  # a pressed look forced from outside (galleries)
var amount := 0
## 0 at rest, 1 sunk; eased by UiMotion.press.
var sink := 0.0: set = _set_sink
var _down := false
var _count: UiCount
var _dot: UiDot

func _init() -> void:
	# Downscaled kit art is filtered through its mipmaps, as a browser filters an <img>.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _wood == null: _wood = Wood.new()
	for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(key, Color.TRANSPARENT)
	button_down.connect(func(): _down = true; UiMotion.press(self, "sink", true))
	button_up.connect(func(): _down = false; UiMotion.press(self, "sink", false))
	_count = UiCount.new(); _count.hide(); add_child(_count)
	_dot = UiDot.new(); add_child(_dot)

func setup(props: Dictionary, scale_unit: float) -> void:
	unit = scale_unit
	h = float(props.get("h", 44.0))
	icon_art = UiKit.art(props.icon) if props.has("icon") else null
	glyph_art = UiKit.glyph(props.glyph) if props.has("glyph") else null
	label = str(props.get("text", ""))
	icon_only = bool(props.get("icon_only", false))
	fixed_w = float(props.get("w", 0.0))
	dot = bool(props.get("dot", false))
	held = bool(props.get("pressed", false))
	sink = 1.0 if held else 0.0
	amount = label.replace(",", "").to_int() if label.replace(",", "").is_valid_int() else 0
	text = label if label != "" else str(props.get("name", props.get("glyph", "")))
	if props.get("status", false):
		mouse_filter = Control.MOUSE_FILTER_IGNORE; focus_mode = Control.FOCUS_NONE
	var count := int(props.get("count", 0))
	_count.setup(count, unit); _count.visible = count > 0
	_dot.visible = dot
	_layout()

func _layout() -> void:
	size = Vector2(_width(), h) * unit
	custom_minimum_size = size
	_count.position = Vector2(size.x + 6.0 * unit - _count.size.x, -6.0 * unit)
	_dot.setup(unit, Vector2(size.x - 5.0 * unit, 5.0 * unit))
	queue_redraw()

## A status pill's number: ticks from the shown value to `value` and swells the capsule.
func set_amount(value: int) -> void:
	var from := amount
	amount = value
	UiMotion.bump(self, 1.06)
	UiMotion.count(self, from, value, func(v: float): label = UiMotion.grouped(int(round(v))); text = label; _layout())

## A status pill's number without motion, for a caller that animates the pill itself.
func show_amount(value: int) -> void:
	if value == amount: return
	amount = value; label = UiMotion.grouped(value); text = label; _layout()

## The count badge: pops in from 0, swells on a change, shrinks away at 0.
func set_count(value: int) -> void: _count.set_value(value)
func count() -> int: return _count.value

## The new dot (UiDot), popping in or shrinking away.
func set_dot(on: bool) -> void:
	dot = on; _dot.shown(on)

func _set_sink(value: float) -> void:
	sink = value; queue_redraw()

func _items() -> Array:
	# [kind, kit width, margin] in flex order; gap 6 between items.
	var items := []
	if icon_art: items.append(["icon", 34.0 * icon_art.get_width() / icon_art.get_height(), -2.0])
	if glyph_art: items.append(["glyph", 24.0, 0.0])
	if label != "" and not icon_only: items.append(["text", UiKit.text_width(label, 18.0 * unit) / unit, 0.0])
	return items

func _width() -> float:
	if fixed_w > 0.0: return fixed_w
	var minimum := h * 1.34
	if icon_only: return minimum
	var used := 0.0
	var items := _items()
	for i in range(items.size()): used += items[i][1] + items[i][2] * 2.0 + (6.0 if i > 0 else 0.0)
	return maxf(minimum, 8.0 + used + 14.0)

func _draw() -> void:
	var k := h / 78.0
	var style := _wood.style("hud-cream-pressed" if sink > 0.5 else "hud-cream-normal", k * unit)
	style.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var shift := 4.0 * k * unit * sink
	var cy := (3.0 * k + (h - 3.0 * k) * 0.5) * unit + shift
	if icon_only:
		var g := 24.0 * unit
		draw_texture_rect(glyph_art, Rect2(Vector2((size.x - g) * 0.5, cy - g * 0.5), Vector2(g, g)), false, UiKit.WALNUT)
	else:
		var items := _items()
		var used := 0.0
		for i in range(items.size()): used += items[i][1] + items[i][2] * 2.0 + (6.0 if i > 0 else 0.0)
		var x := (8.0 + maxf(0.0, (size.x / unit - 22.0 - used) * 0.5)) * unit
		for item in items:
			var w: float = item[1] * unit
			x += item[2] * unit
			match item[0]:
				"icon": draw_texture_rect(icon_art, Rect2(Vector2(x, cy - 17.0 * unit), Vector2(w, 34.0 * unit)), false)
				"glyph": draw_texture_rect(glyph_art, Rect2(Vector2(x, cy - 12.0 * unit), Vector2(w, w)), false, UiKit.INK)
				"text": UiKit.draw_text(self, label, x, cy, 18.0, unit, UiKit.INK)
			x += w + item[2] * unit + 6.0 * unit
