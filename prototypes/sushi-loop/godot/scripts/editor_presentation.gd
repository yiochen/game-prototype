extends Control
## Catalog-derived native editor controls, shared by the restaurant and gallery.
## The caller owns commands, persistence and pointer gestures.

signal command_requested(value: Dictionary)
signal item_pointer(item: Dictionary, event: InputEvent)
signal item_armed(item: Dictionary)

const Typography = preload("res://scripts/typography.gd")
const ArtBook = preload("res://scripts/art_book.gd")
const UISkin = preload("res://scripts/ui_skin.gd")
const SeatArt = preload("res://scripts/seat_art.gd")
const INK := Color("233d58")
const CREAM := Color("fff3db")
const DRAWER_HEIGHT := 272.0
const CATEGORY_HEIGHT := 120.0
const CARD_HEIGHT := 200.0
const DOCK_HEIGHT := 54.0
var state: Dictionary = {}
var area := Rect2()
var unit := 1.0
var live: Button
var layers: Dictionary = {}
var inventory_backing: ColorRect
var category_rail: Panel
var category_rod: Panel
var bottom_dock: Panel
var context_bubble: Panel
var context_pointer: TextureRect
var tray: Panel
var title: Label
var rail: Control
var cards: Array[Button] = []
var rotate: Button
var remove: Button
var rejection: Label
var rejection_seconds := 0.0
var active_item := ""
var current_signature := ""
var body: Font
var art = ArtBook.new()
var target_base := Vector2.ZERO
var selected_visible := false
var skin: UISkin
var reduced_motion := false

class ItemPreview extends Control:
	const RecipeArt = preload("res://scripts/recipe_art.gd")
	const GOODS_MANIFEST := "res://assets/ui/editor-goods/manifest.json"
	static var frame_bounds: Dictionary = {}
	static var goods: Dictionary = {}
	static var goods_texture: Texture2D
	static var goods_loaded := false
	var art
	var entry: Dictionary = {}
	var trim_goods := false
	func _load_goods() -> void:
		if goods_loaded: return
		goods_loaded = true
		if not FileAccess.file_exists(GOODS_MANIFEST): return
		var manifest = JSON.parse_string(FileAccess.get_file_as_string(GOODS_MANIFEST))
		if not manifest is Dictionary: return
		goods = manifest.get("sprites", {})
		var atlas_path := str(manifest.get("atlas", ""))
		if atlas_path.is_empty(): return
		if not atlas_path.begins_with("res://"):
			atlas_path = GOODS_MANIFEST.get_base_dir().path_join(atlas_path)
		goods_texture = load(atlas_path)
	func _draw() -> void:
		if entry.is_empty(): return
		var identity := str(entry.get("art_id", ""))
		if entry.get("kind") == "seat" and art != null and _draw_seat(): return
		_load_goods()
		if goods_texture != null and goods.has(identity):
			var region: Array = goods[identity].get("region", [])
			if region.size() == 4:
				var source := Rect2(float(region[0]), float(region[1]), float(region[2]), float(region[3]))
				if trim_goods:
					var occupied: Array = goods[identity].alpha_bounds
					source.position += Vector2(float(occupied[0]),float(occupied[1]))
					source.size = Vector2(float(occupied[2])-float(occupied[0]),float(occupied[3])-float(occupied[1]))
				draw_texture_rect_region(goods_texture, UISkin.fit_rect(source.size, Rect2(Vector2.ZERO, size)), source)
				return
		if art == null: return
		if identity.is_empty() or not art.objects.has(identity): return
		var clip := "idle" if identity == "plant-angular" else "running" if entry.kind == "belt" else "static"
		var data: Dictionary = art.frame_data(identity, clip, "S", 0.0)
		if data.is_empty(): return
		# Inventory and profile art uses one static representative frame. Fit its
		# occupied pixels rather than the production renderer's padded tile frame.
		# Scene registration and pose-to-pose scale remain owned by ArtBook.
		var source: Rect2 = data.region
		var key := "%s:%s" % [data.texture.resource_path, source]
		if not frame_bounds.has(key):
			var pixels: Image = data.texture.get_image()
			var can_crop := pixels != null
			if can_crop and pixels.is_compressed(): can_crop = pixels.decompress() == OK
			if can_crop:
				var occupied := pixels.get_region(Rect2i(source)).get_used_rect()
				frame_bounds[key] = Rect2(source.position + Vector2(occupied.position), Vector2(occupied.size)) if occupied.has_area() else source
			else:
				frame_bounds[key] = source
		source = frame_bounds[key]
		var target := UISkin.fit_rect(source.size, Rect2(Vector2.ZERO, size))
		draw_texture_rect_region(data.texture, target, source)

	## A seat good is composed from its kit layers, south pose (#109): every layer
	## shares one frame, so the picture fits the union of their painted pixels.
	func _draw_seat() -> bool:
		var piece := {"kind": "seat", "inventory_id": str(entry.get("inventory_id", entry.get("id", ""))), "x": 0, "y": 0, "facing": "south"}
		var layers: Array = SeatArt.layers(piece)
		if layers.is_empty(): return false
		layers.sort_custom(func(a, b): return float(a.depth) < float(b.depth))
		var parts: Array = []
		var union := Rect2()
		for layer in layers:
			var data: Dictionary = art.frame_data(str(layer.identity), "static", "S", 0.0)
			if data.is_empty(): continue
			var region: Rect2 = data.region
			var key := "%s:%s" % [data.texture.resource_path, region]
			if not frame_bounds.has(key):
				var pixels: Image = data.texture.get_image()
				var occupied := Rect2i(Vector2i.ZERO, Vector2i(region.size))
				if pixels != null and (not pixels.is_compressed() or pixels.decompress() == OK):
					occupied = pixels.get_region(Rect2i(region)).get_used_rect()
				frame_bounds[key] = Rect2(Vector2(occupied.position) / region.size, Vector2(occupied.size) / region.size)
			var trim: Rect2 = data.trim
			var painted: Rect2 = frame_bounds[key]
			var in_frame := Rect2(trim.position + painted.position * trim.size, painted.size * trim.size)
			union = in_frame if union.size == Vector2.ZERO else union.merge(in_frame)
			parts.append([data, trim])
		if parts.is_empty() or not union.has_area(): return false
		var frame: Vector2 = Vector2(parts[0][0].frame_size[0], parts[0][0].frame_size[1])
		var target := UISkin.fit_rect(union.size * frame, Rect2(Vector2.ZERO, size))
		var scale_factor := target.size / (union.size * frame)
		for part in parts:
			var trim: Rect2 = part[1]
			var at := target.position + (trim.position - union.position) * frame * scale_factor
			draw_texture_rect_region(part[0].texture, Rect2(at, trim.size * frame * scale_factor), part[0].region)
		return true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	body = Typography.body()
	art.reload()
	skin = UISkin.new()
	live = _button("Live", "control-green", "play", "Return to Live")
	_add_button_visual(live)
	live.pressed.connect(func(): command_requested.emit({"type": "set_mode", "mode": "live"}))
	inventory_backing = ColorRect.new()
	inventory_backing.color = CREAM
	inventory_backing.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(inventory_backing)
	category_rail = Panel.new()
	category_rail.accessibility_name = "Editor categories"
	category_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(category_rail)
	category_rod = Panel.new()
	category_rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	category_rail.add_child(category_rod)
	for key in ["layout", "floor", "belt"]:
		var name_text: String = str(key).capitalize()
		var button := _button(name_text, "tab-idle", "edit" if key == "belt" else str(key), name_text + " layer", category_rail)
		button.toggle_mode = true
		_add_button_visual(button)
		button.pressed.connect(func(): command_requested.emit({"type": "editor_toggle_tray"} if str(state.get("editor", {}).get("layer", "")) == key else {"type": "editor_layer", "layer": key}))
		layers[key] = button
	tray = Panel.new()
	add_child(tray)
	title = _label("")
	tray.add_child(title)
	rail = Control.new()
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.add_child(rail)
	bottom_dock = Panel.new()
	bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_dock)
	context_bubble = Panel.new()
	context_bubble.accessibility_name = "Selected object actions"
	add_child(context_bubble)
	context_pointer = TextureRect.new()
	context_pointer.texture = icon_texture("pointer")
	context_pointer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	context_pointer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	context_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context_bubble.add_child(context_pointer)
	rotate = _button("Rotate", "context-action", "rotate", "Rotate selected object", context_bubble)
	remove = _button("Sell", "context-action", "remove", "Sell the selected piece", context_bubble)
	for button in [rotate, remove]:
		button.set_meta("visual_stacked", true)
		_add_button_visual(button)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	rotate.pressed.connect(func(): command_requested.emit({"type": "editor_rotate", "id": state.editor.selected_id}))
	remove.pressed.connect(func(): command_requested.emit({"type": "editor_remove", "id": state.editor.selected_id}))
	remove.accessibility_description = "Sells it back for everything it cost."
	rotate.accessibility_description = "Turn this object one quarter turn clockwise."
	rejection = _label("")
	rejection.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rejection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rejection.add_theme_color_override("font_color", INK)
	rejection.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	add_child(rejection)
	rejection.hide()
	refresh_layout()

func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] or not is_node_ready(): return
	# A suspended window may never receive the held finger's release. Clear the
	# native press as well as its artwork so an orphan release cannot activate it.
	var buttons: Array = [live, rotate, remove]
	buttons.append_array(layers.values())
	for button: Button in buttons:
		if button == null or not button.has_meta("visual"): continue
		var was_disabled := button.disabled
		if not was_disabled:
			button.disabled = true
			button.disabled = false
		if button.toggle_mode:
			button.set_pressed_no_signal(str(button.get_meta("skin_role")) == "tab-active")
		var motion = button.get_meta("visual_tween") if button.has_meta("visual_tween") else null
		if motion is Tween and motion.is_valid(): motion.kill()
		button.set_meta("visual_pressed", false)
		var visual: Control = button.get_meta("visual")
		visual.scale = Vector2.ONE
		_refresh_button_layout(button)

func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", body)
	label.add_theme_color_override("font_color", INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func icon_texture(identity: String) -> Texture2D:
	return skin.icon_ink(identity)

func _button(value: String, role: String, icon_name: String, accessible: String, parent: Node = self) -> Button:
	var button := Button.new()
	button.text = value
	button.expand_icon = true
	button.accessibility_name = accessible
	button.add_theme_font_override("font", body)
	button.set_meta("skin_role", role)
	_style_button(button)
	if not icon_name.is_empty(): button.icon = icon_texture(icon_name)
	parent.add_child(button)
	return button

func _add_button_visual(button: Button) -> void:
	# Native buttons retain their labels, focus and stable touch bounds. Their
	# separate artwork can be inset or pressed without moving those bounds.
	button.self_modulate.a = 0.0
	var visual := Control.new()
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(visual)
	var surface := Panel.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(surface)
	var focus := Panel.new()
	focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(focus)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(icon)
	var caption := _label(button.text)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	visual.add_child(caption)
	button.set_meta("visual", visual)
	button.set_meta("visual_surface", surface)
	button.set_meta("visual_focus", focus)
	button.set_meta("visual_icon", icon)
	button.set_meta("visual_label", caption)
	button.button_down.connect(func(): _press_button_visual(button, true))
	button.button_up.connect(func(): _press_button_visual(button, false))
	button.mouse_entered.connect(func(): _refresh_button_visual(button))
	button.mouse_exited.connect(func(): _press_button_visual(button, false))
	button.focus_entered.connect(func(): _refresh_button_visual(button))
	button.focus_exited.connect(func(): _refresh_button_visual(button))
	_style_button(button)

func _press_button_visual(button: Button, pressed: bool) -> void:
	button.set_meta("visual_pressed", pressed)
	_refresh_button_layout(button)
	var visual: Control = button.get_meta("visual")
	var previous_tween = button.get_meta("visual_tween") if button.has_meta("visual_tween") else null
	if previous_tween is Tween and previous_tween.is_valid(): previous_tween.kill()
	var target := Vector2.ONE * (0.975 if pressed else 1.0)
	if reduced_motion or not is_visible_in_tree():
		visual.scale = target
		return
	var motion := create_tween()
	motion.tween_property(visual, "scale", target, 0.10 if pressed else 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	button.set_meta("visual_tween", motion)

func _refresh_button_layout(button: Button) -> void:
	if button.has_meta("visual_layout"):
		var layout: Dictionary = button.get_meta("visual_layout")
		_layout_button_visual(button, layout.bounds, layout.font_size, layout.icon_width)
	else:
		_refresh_button_visual(button)

func _refresh_button_visual(button: Button) -> void:
	if not button.has_meta("visual"): return
	var role := str(button.get_meta("skin_role"))
	var treatment := "disabled" if button.disabled else "pressed" if button.get_meta("visual_pressed", false) else "normal"
	if role in ["tab-idle", "tab-active", "context-action"] and not button.disabled: treatment = "normal"
	var surface: Panel = button.get_meta("visual_surface")
	skin.apply_panel(surface, role, unit, treatment)
	var focus: Panel = button.get_meta("visual_focus")
	focus.visible = button.has_focus()
	var focus_signature := "%0.6f:%s" % [unit, role in ["tab-idle", "tab-active"]]
	if focus.get_meta("skin_signature", "") != focus_signature:
		var focus_shadow := StyleBoxFlat.new()
		focus_shadow.bg_color = Color.TRANSPARENT
		focus_shadow.shadow_color = Color(0.78, 0.28, 0.15, 0.45)
		focus_shadow.shadow_size = maxi(1, int(4 * unit))
		focus_shadow.set_corner_radius_all(maxi(1, int((8 if role in ["tab-idle", "tab-active"] else 42) * unit)))
		focus.add_theme_stylebox_override("panel", focus_shadow)
		focus.set_meta("skin_signature", focus_signature)
	var icon: TextureRect = button.get_meta("visual_icon")
	icon.texture = button.icon
	var caption: Label = button.get_meta("visual_label")
	caption.text = button.text
	caption.add_theme_color_override("font_color", CREAM if role in ["tab-idle", "tab-active", "control-green"] else INK)
	var visual: Control = button.get_meta("visual")
	visual.modulate.a = 0.45 if button.disabled else 1.0

func _layout_button_visual(button: Button, bounds: Rect2, font_size: float, icon_width: float) -> void:
	button.set_meta("visual_layout", {"bounds": bounds, "font_size": font_size, "icon_width": icon_width})
	_refresh_button_visual(button)
	var visual: Control = button.get_meta("visual")
	visual.position = bounds.position * unit
	visual.size = bounds.size * unit
	visual.pivot_offset = visual.size * 0.5
	for key in ["visual_surface", "visual_focus"]:
		var panel: Control = button.get_meta(key)
		panel.position = Vector2.ZERO
		panel.size = visual.size
	var icon: TextureRect = button.get_meta("visual_icon")
	var caption: Label = button.get_meta("visual_label")
	var pixels := maxi(1, int(font_size * unit))
	caption.add_theme_font_size_override("font_size", pixels)
	caption.visible = not button.text.is_empty()
	var role := str(button.get_meta("skin_role"))
	var treatment := "disabled" if button.disabled else "pressed" if button.get_meta("visual_pressed", false) else "normal"
	if role in ["tab-idle", "tab-active", "context-action"] and not button.disabled: treatment = "normal"
	# A texture's transparent/shadow margin is not its visible front face.
	# Align the live glyphs and tight icon ink to that calibrated face, retaining
	# native dynamic text instead of baking words into a screenshot.
	var face := skin.face_rect(role, Rect2(Vector2.ZERO, visual.size), unit, treatment)
	if button.get_meta("visual_stacked", false):
		# The two actions share one generated capsule. Its visible face owns the
		# stack's vertical centre; the actions keep separate stable touch bounds.
		var bubble_face := skin.face_rect("context-bubble", Rect2(Vector2.ZERO, context_bubble.size), unit)
		face.position.y = bubble_face.position.y - button.position.y - visual.position.y
		face.size.y = bubble_face.size.y
		var ink := UISkin.caption_ink(body, button.text, pixels)
		var gap := 8 * unit
		icon.size = Vector2(icon_width, icon_width) * unit
		var stack_height := icon.size.y + gap + ink.size.y
		icon.position = Vector2(face.get_center().x - icon.size.x * 0.5, face.get_center().y - stack_height * 0.5)
		var text_target := Rect2(Vector2(face.position.x, icon.position.y + icon.size.y + gap), Vector2(face.size.x, ink.size.y))
		UISkin.layout_caption(caption, text_target, pixels)
	elif button.text.is_empty():
		icon.size = Vector2(icon_width, 32) * unit
		icon.position = face.get_center() - icon.size * 0.5
	else:
		var text_width := UISkin.caption_ink(body, button.text, pixels).size.x
		var gap := 8 * unit
		icon.size = UISkin.fit_rect(icon.texture.get_size(), Rect2(Vector2.ZERO, Vector2.ONE * icon_width * unit)).size
		var combined := minf(face.size.x - 16 * unit, text_width + icon.size.x + gap)
		icon.position = Vector2(face.position.x + (face.size.x - combined) * 0.5, face.get_center().y - icon.size.y * 0.5)
		var text_target := Rect2(Vector2(icon.position.x + icon.size.x + gap, face.position.y), Vector2(maxf(0.0, combined - icon.size.x - gap), face.size.y))
		UISkin.layout_caption(caption, text_target, pixels)

func _style_button(button: Button) -> void:
	var role: String = button.get_meta("skin_role")
	var signature := "%s:%0.6f:%s:%s" % [role, unit, button.toggle_mode and button.button_pressed, button.has_meta("visual")]
	if button.get_meta("skin_signature", "") == signature: return
	button.set_meta("skin_signature", signature)
	var tab := role in ["tab-idle", "tab-active"]
	var primary := role == "control-green"
	for kind in ["normal", "hover", "pressed", "disabled"]:
		var treatment: String = "selected" if kind == "pressed" and button.toggle_mode and button.button_pressed else kind
		# The inset artwork owns its material and corner minimums. The invisible
		# native target must not grow by the pill's radius plus its text height.
		button.add_theme_stylebox_override(kind, StyleBoxEmpty.new() if button.has_meta("visual") else skin.style(role, unit, treatment))
	for kind in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(kind, CREAM if tab or primary else INK)
	button.add_theme_color_override("font_disabled_color", Color("75838c"))
	button.add_theme_color_override("icon_disabled_color", Color("89959d"))
	button.add_theme_constant_override("h_separation", int(8 * unit))
	button.add_theme_constant_override("outline_size", 0)
	# The focus frame belongs to the same generated material family.
	var focus_role := "focus" if skin.manifest.styles.has("focus") else role
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new() if button.has_meta("visual") else skin.style(focus_role, unit, "pressed"))
	_refresh_button_visual(button)

var _presentation_signature: Array = []

func set_state(value: Dictionary, portrait: Rect2) -> void:
	state = value
	area = portrait
	visible = state.get("mode", "live") == "edit"
	if not is_node_ready(): return
	# Hidden controls still follow safe-area/layout changes. Camera motion and
	# the Live clock do not require rebuilding the hidden inventory dock.
	var presentation := [visible, area, reduced_motion]
	if visible: presentation.append_array([state.get("editor", {}), state.get("palette", {}), state.get("objects", []), active_item])
	if presentation == _presentation_signature: return
	_presentation_signature = presentation
	var signature := JSON.stringify([state.get("editor", {}).get("layer"), state.get("palette", {}), active_item])
	if signature != current_signature:
		current_signature = signature
		_rebuild_cards()
	refresh_layout()

## The palette's goods, or its floors on the Floor tab (#90).
func inventory_items() -> Array:
	var palette: Dictionary = state.get("palette", {})
	return palette.get("floors", []) if state.get("editor", {}).get("layer") == "floor" else palette.get("goods", [])

func _inventory_caption(item: Dictionary) -> String:
	# Short visual captions preserve complete saved names and accessible labels.
	match str(item.get("id", "")):
		"stool-plain": return "Stool"
		"plant-angular": return "Plant"
		"barrel-wood": return "Barrel"
		"crate-wood": return "Crate"
	return str(item.get("name", ""))

## Built by the wood dock (wood_editor_presentation.gd).
func _rebuild_cards() -> void:
	pass

## Shared sizing and skins; the wood dock places the rail, tray and tabs.
func refresh_layout() -> void:
	if not is_node_ready() or area.size.x <= 0: return
	unit = area.size.x / 720.0
	var inset_buttons: Array = [live, rotate, remove]
	inset_buttons.append_array(layers.values())
	for button: Button in inset_buttons:
		button.custom_minimum_size = Vector2(100, 100) * unit
	category_rail.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	category_rail.custom_minimum_size = Vector2.ZERO
	skin.apply_panel(context_bubble, "context-bubble", unit)
	rejection.add_theme_stylebox_override("normal", skin.style("toast-error", unit))
	var editor: Dictionary = state.get("editor", {})
	var layer: String = str(editor.get("layer", "layout"))
	var open: bool = bool(editor.get("tray_open", true))
	live.position = area.position + Vector2(area.size.x - 190 * unit, 30 * unit)
	live.size = Vector2(166, 100) * unit
	_layout_button_visual(live, Rect2(0, 0, 166, 100), 32, 32)
	tray.visible = open
	tray.accessibility_name = "%s palette" % layer.capitalize()
	title.visible = false
	for key in layers:
		var button: Button = layers[key]
		button.text = str(key).capitalize()
		button.set_meta("skin_role", "tab-active" if key == layer else "tab-idle")
		button.set_pressed_no_signal(key == layer)
		button.accessibility_description = "Selected, tray %s" % ("open" if open else "closed") if key == layer else "Switch to %s and open its tray" % key
	_layout_context()
	for button in [live, rotate, remove]: _style_button(button)
	rejection.position = Vector2(area.position.x + 60 * unit, area.position.y + 168 * unit)
	rejection.size = Vector2(600, 110) * unit
	rejection.add_theme_font_size_override("font_size", maxi(1, int(30 * unit)))

func _layout_context() -> void:
	# Both labeled actions have 100+ logical-pixel targets. The complete generated
	# capsule stays beside the selection and outside the fixed category drawer.
	var floor_bounds := Rect2(area.position + Vector2(0, 148 * unit), Vector2(area.size.x, maxf(0.0, occlusion_top() - area.position.y - 148 * unit)))
	var contextual := selected_visible and floor_bounds.has_point(target_base)
	context_bubble.visible = contextual
	rotate.visible = contextual
	remove.visible = contextual
	context_bubble.size = Vector2(304, 128) * unit
	context_pointer.position = Vector2(140, 104) * unit
	context_pointer.size = Vector2(24, 22) * unit
	var left := clampf(target_base.x - 152 * unit, area.position.x + 12 * unit, area.end.x - 316 * unit)
	var upper := area.position.y + 148 * unit
	var lower := maxf(upper, occlusion_top() - 168 * unit)
	var top := target_base.y - 236 * unit
	if top < upper and target_base.y + 80 * unit <= lower:
		top = target_base.y + 80 * unit
	context_bubble.position = Vector2(left, clampf(top, upper, lower))
	for index in range(2):
		var button: Button = [rotate, remove][index]
		button.position = Vector2(12 + index * 140, 8) * unit
		button.size = Vector2(140, 112) * unit
		button.add_theme_font_size_override("font_size", maxi(1, int(27 * unit)))
		button.add_theme_constant_override("icon_max_width", int(42 * unit))
		_layout_button_visual(button, Rect2(0, 0, 140, 112), 27, 42)

func occlusion_top() -> float:
	return category_rail.position.y if category_rail != null else area.end.y

func blocked_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	var controls: Array = [live, inventory_backing, tray, bottom_dock, category_rod, context_bubble]
	controls.append_array(layers.values())
	# Departing inventory cards fade briefly outside a newly narrowed final
	# page. Their visible rectangles still shield the restaurant while fading.
	if rail != null:
		controls.append_array(rail.get_children())
	for control in controls:
		if control != null and control.is_visible_in_tree():
			var bounds: Rect2 = control.get_global_rect()
			if control == context_bubble:
				bounds.size.y += 20 * unit
			result.append(bounds)
	return result

func _move_control(control: Control, target: Vector2) -> void:
	if control.has_meta("position_target") and control.get_meta("position_target") == target: return
	if control.has_meta("position_tween"):
		var previous_tween = control.get_meta("position_tween")
		if previous_tween is Tween and previous_tween.is_valid(): previous_tween.kill()
	var animate: bool = control.has_meta("position_target") and not reduced_motion and is_visible_in_tree()
	control.set_meta("position_target", target)
	if not animate:
		control.position = target
		return
	var motion := create_tween()
	if control == category_rail:
		motion.tween_method(_move_category_with_backing, control.position, target, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		motion.tween_property(control, "position", target, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	control.set_meta("position_tween", motion)

func _move_category_with_backing(position_value: Vector2) -> void:
	category_rail.position = position_value
	_update_inventory_backing()

func set_selection(base: Vector2, show: bool) -> void:
	if selected_visible == show and (not show or target_base.is_equal_approx(base)):
		target_base = base
		return
	target_base = base
	selected_visible = show
	refresh_layout()

func reject(reason: String) -> void:
	var messages := {"occupied": "That tile is occupied.", "entrance": "Keep the entrance clear.", "customer_busy": "A guest is using this space.", "not_enough_coins": "Not enough cash.", "placed_once": "There is only one of these.", "invalid_position": "Place pieces on the floor.", "no_turn": "There's no room to turn it here."}
	rejection.text = messages.get(reason, "This object cannot go there.")
	if reason == "no_customer_space": rejection.text = "No clear floor for this guest."
	elif reason == "seated_customer": rejection.text = "Guests can be moved, but cannot be turned or sold."
	rejection.accessibility_name = rejection.text
	rejection.show()
	rejection_seconds = 1.3

func _update_inventory_backing() -> void:
	if category_rail == null or category_rod == null or inventory_backing == null: return
	# Follow the real moving rail, including the exposed blank space while the
	# drawer opens or closes. That entire visible field shields world gestures.
	var top := category_rail.position.y + category_rod.position.y
	inventory_backing.position = Vector2(area.position.x, top)
	inventory_backing.size = Vector2(area.size.x, maxf(0.0, area.end.y - top))
	inventory_backing.show()

func _process(delta: float) -> void:
	_update_inventory_backing()
	if rejection_seconds > 0:
		rejection_seconds -= delta
		if rejection_seconds <= 0: rejection.hide()
