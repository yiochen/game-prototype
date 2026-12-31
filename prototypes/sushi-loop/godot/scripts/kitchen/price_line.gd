extends Control
## A row of small text with the cash note: "💵 12", or "💵 ~3~ › 💵 12" (#94).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
## [{"text", "px", "icon" (its height in kit px, 0 none), "color", "struck", "glyph"}] in kit px.
var parts: Array = []
var unit := 1.0
var centred := true

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func price(cash: int, px := 14.0, icon := 12.0, color := UiKit.INK) -> Dictionary:
	return {"text": UiMotion.grouped(cash), "px": px, "icon": icon, "color": color}

func put(next: Array, scale_unit: float) -> void:
	if next == parts and scale_unit == unit: return
	parts = next; unit = scale_unit
	accessibility_name = " ".join(parts.map(func(p): return p.text))
	queue_redraw()

func width() -> float:
	var total := 0.0
	for p in parts: total += _icon_width(p) + UiKit.text_width(p.text, p.px * unit)
	return total + maxf(0.0, parts.size() - 1) * 6.0 * unit

func _picture(p: Dictionary) -> Texture2D: return UiKit.glyph(p.glyph) if p.has("glyph") else UiKit.art("currency/cash")

func _icon_width(p: Dictionary) -> float:
	if float(p.get("icon", 0.0)) <= 0.0: return 0.0
	var side := _picture(p).get_size()
	return (float(p.icon) * side.x / side.y + 2.0) * unit

func _draw() -> void:
	var x := (size.x - width()) * 0.5 if centred else 0.0
	var y := size.y * 0.5
	for p in parts:
		var color: Color = p.get("color", UiKit.INK)
		var icon := _icon_width(p)
		if icon > 0.0:
			var h: float = p.icon * unit
			draw_texture_rect(_picture(p), Rect2(x, y - h * 0.5, icon - 2.0 * unit, h), false, color if p.has("glyph") else Color(1, 1, 1, color.a))
			x += icon
		UiKit.draw_text(self, p.text, x, y, p.px, unit, color)
		var w := UiKit.text_width(p.text, p.px * unit)
		if p.get("struck", false): draw_line(Vector2(x - icon, y), Vector2(x + w, y), color, maxf(1.0, 1.5 * unit), true)
		x += w + 6.0 * unit
