extends Control
## A CSS box (background, border, inset and outer box-shadows, rounded corners) drawn with
## ui_box.gdshader. The kit's surfaces (panel, sheet, catalog, chip, port, bar, tip, count
## badge, close button) are UiBoxes configured from UiKit presets. Lengths in the spec are
## kit pixels; `unit` turns them into this control's pixels. The box fills the control;
## outer shadows draw outside it. Shadows are listed back to front (last on top).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const SHADER := preload("res://scripts/ui/ui_box.gdshader")

var spec := {}
var unit := 1.0
var _face: ColorRect
var _shadows: Array[ColorRect] = []

func _init(box_spec := {}, scale_unit := 1.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	spec = box_spec; unit = scale_unit
	resized.connect(_layout)

func configure(box_spec: Dictionary, scale_unit: float) -> void:
	spec = box_spec; unit = scale_unit
	for rect in _shadows: rect.queue_free()
	_shadows.clear()
	if _face: _face.queue_free(); _face = null
	_layout()

func _ready() -> void: _layout()

static func _four(value, default := 0.0) -> Vector4:
	if value == null: return Vector4.ONE * default
	if value is Array: return Vector4(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
	return Vector4.ONE * float(value)

func _material() -> ShaderMaterial:
	var material := ShaderMaterial.new(); material.shader = SHADER; return material

func _rect() -> ColorRect:
	var rect := ColorRect.new(); rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; rect.material = _material(); rect.show_behind_parent = false
	return rect

func _layout() -> void:
	if not is_inside_tree() and _face == null and spec.is_empty(): return
	var radii := _four(spec.get("radius", 0.0)) * unit
	var list: Array = spec.get("shadows", [])
	while _shadows.size() < list.size():
		var rect := _rect(); add_child(rect); move_child(rect, _shadows.size()); _shadows.append(rect)
	for i in range(list.size()):
		var s: Array = list[i]
		var offset := Vector2(float(s[0]), float(s[1])) * unit
		var blur := float(s[2]) * unit
		var spread := float(s[3]) * unit
		var pad := absf(offset.x) + absf(offset.y) + blur * 1.6 + spread + 2.0
		var rect := _shadows[i]
		rect.position = -Vector2.ONE * pad; rect.size = size + Vector2.ONE * pad * 2
		var m: ShaderMaterial = rect.material
		m.set_shader_parameter("mode", 1)
		m.set_shader_parameter("rect_size", rect.size)
		m.set_shader_parameter("box", Vector4(pad, pad, size.x, size.y))
		m.set_shader_parameter("radii", radii)
		m.set_shader_parameter("shadow", Vector4(offset.x, offset.y, blur, spread))
		m.set_shader_parameter("shadow_color", s[4])
	if _face == null:
		# Behind any content already added to the box (its shadows stay behind the face).
		_face = _rect(); add_child(_face); move_child(_face, _shadows.size())
	_face.position = Vector2.ZERO; _face.size = size
	var m: ShaderMaterial = _face.material
	var borders := _four(spec.get("border", 0.0)) * unit
	var fill: Color = spec.get("fill", Color.TRANSPARENT)
	m.set_shader_parameter("mode", 0)
	m.set_shader_parameter("rect_size", size)
	m.set_shader_parameter("box", Vector4(0, 0, size.x, size.y))
	m.set_shader_parameter("radii", radii)
	m.set_shader_parameter("fill_top", fill)
	m.set_shader_parameter("fill_bottom", spec.get("fill_bottom", fill))
	m.set_shader_parameter("borders", borders)
	m.set_shader_parameter("border_color", spec.get("border_color", Color.TRANSPARENT))
	var texture_path: String = spec.get("texture", "")
	m.set_shader_parameter("use_texture", texture_path != "")
	if texture_path != "":
		var texture := UiKit.texture(texture_path)
		var width: float = float(spec.get("texture_width", 440.0)) * unit
		var tile := Vector2(width, width * texture.get_height() / texture.get_width())
		var padding_width := size.x - borders.x - borders.z
		m.set_shader_parameter("grain", texture)
		m.set_shader_parameter("texture_size", tile)
		# CSS `center top`: centred in the padding box, from its top edge.
		m.set_shader_parameter("texture_offset", Vector2(borders.x + (padding_width - tile.x) * 0.5, borders.y))
	var insets: Array = spec.get("insets", [])
	for i in range(2):
		var key := "inset_a" if i == 0 else "inset_b"
		if i < insets.size():
			var s: Array = insets[i]
			m.set_shader_parameter(key, Vector4(float(s[0]) * unit, float(s[1]) * unit, float(s[2]) * unit, float(s[3]) * unit))
			m.set_shader_parameter(key + "_color", s[4])
		else:
			m.set_shader_parameter(key + "_color", Color.TRANSPARENT)
