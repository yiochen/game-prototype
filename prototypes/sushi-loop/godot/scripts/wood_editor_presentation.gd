extends "res://scripts/editor_presentation.gd"
## Approved HTML dock, with native controls, accessible labels and clipped goods.
## #28 (user, 2026-11-08): the categories use the game's one tab control, the
## same as the Workshop tray: maple segments with the selected one in cream, on a
## continuous maple band, over a beige goods catalog; Shop stays a separate
## walnut action. This replaces the connected-tab caps (wood-dock amendment).
const FloorPattern = preload("res://scripts/floor_pattern.gd")
const WoodSkin = preload("res://scripts/wood_skin.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const GameButton = preload("res://scripts/game_button.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const WOOD_INK := Color("592c10")
const TAB_CREAM := Color("fff1d3")
signal recipes_requested(chef_id: String)
signal applicants_requested
var applicants: Button
var roster_count: Label
var people_header_height := 0.0
signal belt_pointer(target: Dictionary, event: InputEvent)
var wood = WoodSkin.new()
var backdrop: Control
var scroll_offsets: Dictionary = {}
var header_height := 78.0
var safe_height := 42.0
var wood_font: Font
var path_count: Label
var path_exit: Button
var path_targets: Array[Button] = []
var customer_targets: Array[Button] = []
var pickup_active := false
var keyboard_navigation := false
## A guest room (#90): this dock is its build palette. It stays in the tree so
## a selected piece keeps Turn and Sell while the palette is hidden.
var room_game := false
var palette_open := false
var _palette_signature := ""

class NewChefDot extends Control:
	func _draw() -> void:
		draw_circle(size*.5,size.x*.5,Color("fff4da"))
		draw_circle(size*.5,size.x*.5-2.0,Color("e34c3c"))

func set_state(value: Dictionary, portrait: Rect2) -> void:
	super.set_state(value, portrait)
	if not is_node_ready(): return
	# The People tray is the only roster. Mode changes always restore Edit's
	# navigation; there is no alternate Live-only visibility state to inherit.
	for control in [category_rail, live, shop]: control.show()
	for button in layers.values(): button.show()
	# A guest room has no chefs (#89), so no People tab.
	if not value.get("room", {}).is_empty(): layers["people"].hide()
	room_game = value.has("palette")
	if not room_game: return
	# No Edit mode in a guest room (#90): "edit" only means the palette is out.
	palette_open = value.get("mode", "live") == "edit"
	visible = true
	for control in [live, shop]: control.hide()
	category_rail.visible = palette_open
	tray.visible = palette_open
	if backdrop != null: backdrop.visible = palette_open
	var signature := JSON.stringify([palette_open, value.get("editor", {}).get("layer"), value.palette, active_item])
	if signature != _palette_signature:
		_palette_signature = signature
		_rebuild_cards()
	refresh_layout()

class PhotoFrame extends Control:
	const PhotoArt = preload("res://scripts/recipe_art.gd")
	func _draw() -> void:
		PhotoArt.draw_photo(self, Rect2(Vector2.ZERO, size))


class AssignedStamp extends Control:
	const PhotoArt = preload("res://scripts/recipe_art.gd")
	func _draw() -> void:
		PhotoArt.draw_assigned_stamp(self,Rect2(Vector2.ZERO,size))

class PhotoPortrait extends Control:
	const PhotoArt = preload("res://scripts/recipe_art.gd")
	var entry: Dictionary = {}
	func _draw() -> void:
		PhotoArt.draw_photo_headshot(self,str(entry.get("art_id","chef-lena")),Rect2(Vector2.ZERO,size))

class Backdrop extends Control:
	var owner_ui
	var shade: ColorRect
	func _draw() -> void:
		var ui = owner_ui
		var u: float = ui.unit
		var layer := str(ui.state.get("editor",{}).get("layer","layout"))
		var opened := bool(ui.state.get("editor",{}).get("tray_open",true))
		# One continuous maple band holds the tabs and the goods (shared tab control, #28).
		ui.wood.style("board",u).draw(get_canvas_item(),Rect2(0,0,size.x,size.y))
		if opened:
			var catalog := StyleBoxFlat.new(); catalog.bg_color = TAB_CREAM; catalog.set_corner_radius_all(int(36*u))
			var bounds := Rect2(16*u,ui.header_height*u,size.x-32*u,(249.0+ui.people_header_height)*u)
			draw_style_box(catalog,bounds)
			PopupSkin.layout_inner_shadow(shade,bounds,36*u,u)
		shade.visible = opened

func _ready() -> void:
	super._ready()
	wood_font = Typography.body()
	wood_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):800}
	applicants = Button.new()
	applicants.text = "Applicants"
	applicants.accessibility_name = "Browse applicants"
	applicants.add_theme_font_override("font", wood_font)
	tray.add_child(applicants)
	applicants.pressed.connect(func(): applicants_requested.emit())
	roster_count = _label("")
	roster_count.add_theme_font_override("font", wood_font)
	tray.add_child(roster_count)
	backdrop = Backdrop.new()
	backdrop.owner_ui = self
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.clip_contents = true
	add_child(backdrop)
	backdrop.shade = PopupSkin.inner_shadow(backdrop)
	move_child(backdrop,0)
	rail.clip_contents = true
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	rail.gui_input.connect(func(event: InputEvent):
		_tray_input(event)
		if event is InputEventScreenTouch and event.pressed: item_pointer.emit({},event))
	path_count = _label("")
	path_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	path_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	context_bubble.add_child(path_count)
	path_exit = _button("Inventory", "context-action", "close", "Exit conveyor path to inventory", context_bubble)
	path_exit.set_meta("visual_stacked", true)
	_add_button_visual(path_exit)
	path_exit.pressed.connect(func(): command_requested.emit({"type": "editor_belt_end"}))
	path_exit.accessibility_description = "Keep every accepted edit and return to inventory."
	for index in range(4):
		var target := Button.new()
		target.mouse_filter = Control.MOUSE_FILTER_STOP
		for treatment in ["normal", "hover", "pressed", "disabled"]: target.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color.TRANSPARENT
		focus.border_color = INK
		focus.set_border_width_all(3)
		target.add_theme_stylebox_override("focus", focus)
		target.gui_input.connect(func(event: InputEvent):
			var value: Dictionary = target.get_meta("target", {})
			if event is InputEventScreenTouch: belt_pointer.emit(value, event)
			if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				command_requested.emit({"type": "editor_belt_extend", "x": value.x, "y": value.y})
				get_viewport().set_input_as_handled())
		add_child(target)
		target.hide()
		path_targets.append(target)
	refresh_layout()

func set_belt_targets(targets: Array) -> void:
	for index in range(path_targets.size()):
		var button := path_targets[index]
		button.visible = index < targets.size() and visible
		if not button.visible: continue
		var target: Dictionary = targets[index]
		button.set_meta("target", target)
		button.position = target.bounds.position
		button.size = target.bounds.size
		button.accessibility_name = ("Close conveyor loop" if target.kind == "close" else "Reuse conveyor" if target.kind == "reuse" else "Place conveyor") + " at column %s, row %s" % [int(target.x) + 1, int(target.y) + 1]
		button.accessibility_description = "No belt tiles left. Existing belts and Inventory remain available." if target.reason == "no_belt_tiles" else "Uses one inventory tile." if target.valid and target.kind == "new" else "Uses no inventory tiles." if target.valid else "This neighboring cell is unavailable."

func set_customer_targets(targets: Array) -> void:
	while customer_targets.size() < targets.size():
		var button := Button.new()
		# Touch continues through the registered sprite-pixel picker. These
		# floor anchors also expose selection to keyboard/accessibility users.
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.toggle_mode = true
		for treatment in ["normal", "hover", "pressed", "disabled"]: button.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color.TRANSPARENT
		focus.border_color = INK
		focus.set_border_width_all(2)
		button.add_theme_stylebox_override("focus", focus)
		button.pressed.connect(func(): command_requested.emit({"type": "editor_select", "id": button.get_meta("customer_id")}))
		add_child(button)
		customer_targets.append(button)
	for index in range(customer_targets.size()):
		var button := customer_targets[index]
		button.visible = index < targets.size() and visible
		if not button.visible: continue
		var target: Dictionary = targets[index]
		button.set_meta("customer_id", target.id)
		button.position = target.bounds.position
		button.size = target.bounds.size
		button.button_pressed = state.editor.selected_id == target.id
		button.accessibility_name = "Select %s to move" % target.name
		button.accessibility_description = "Select, then drag the guest to clear floor or a free seat. Their visit and unfinished meal are preserved."

func _layout_context() -> void:
	super._layout_context()
	if path_exit == null: return
	if pickup_active:
		for control in [context_bubble, context_pointer, rotate, remove, path_exit, path_count]: control.hide()
		return
	var active: bool = not state.get("editor", {}).get("belt_path", []).is_empty()
	path_exit.visible = active
	path_count.visible = active
	context_pointer.visible = not active
	if not active:
		if state.get("customers", []).any(func(guest): return guest.id == state.get("editor", {}).get("selected_id", "")):
			context_bubble.hide()
			rotate.hide()
			remove.hide()
			return
		context_bubble.accessibility_name = "Selected object actions"
		rotate.accessibility_name = "Rotate selected object"
		remove.accessibility_name = "Return selected object to inventory"
		if room_game: _room_context()
		return
	context_bubble.show()
	rotate.show()
	remove.show()
	context_bubble.accessibility_name = "Conveyor path controls"
	context_bubble.position = Vector2(area.position.x + 18 * unit, occlusion_top() - 142 * unit)
	context_bubble.size = Vector2(684, 128) * unit
	var remaining := 0
	for item in state.get("inventory", []):
		if item.id == "belt-tile": remaining = int(item.count)
	path_count.text = "Belt tiles\n%s left" % remaining
	path_count.accessibility_name = "%s belt tiles remaining" % remaining
	path_count.position = Vector2(12, 14) * unit
	path_count.size = Vector2(148, 100) * unit
	path_count.add_theme_font_size_override("font_size", maxi(1, int(27 * unit)))
	for index in range(3):
		var button: Button = [rotate, remove, path_exit][index]
		button.position = Vector2(166 + 166 * index, 8) * unit
		button.size = Vector2(166, 112) * unit
		_layout_button_visual(button, Rect2(0, 0, 166, 112), 27, 32 if button == path_exit else 42)
	rotate.accessibility_name = "Rotate latest conveyor tile"
	remove.accessibility_name = "Return latest conveyor tile to inventory"

func _notification(what: int) -> void:
	super._notification(what)
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and applicants != null:
		applicants.disabled = true
		applicants.disabled = false
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and path_exit != null:
		path_exit.disabled = true
		path_exit.disabled = false
		_press_button_visual(path_exit, false)

func _is_wood_button(button: Button) -> bool:
	return button == shop or button in layers.values()

func _refresh_button_visual(button: Button) -> void:
	if not _is_wood_button(button) or not button.has_meta("visual"):
		super._refresh_button_visual(button)
		return
	var selected := button != shop and button.button_pressed
	var pressed: bool = button.get_meta("visual_pressed",false)
	var surface: Panel = button.get_meta("visual_surface")
	surface.custom_minimum_size = Vector2.ZERO
	# The same face as GameButton's MAPLE/selected/WALNUT tones (one tab control, #28).
	var colors: Dictionary = GameButton.PALETTE[GameButton.Tone.WALNUT] if button == shop else GameButton.SELECTED if selected else GameButton.PALETTE[GameButton.Tone.MAPLE]
	surface.add_theme_stylebox_override("panel",GameButton.face_style(colors,28*unit,unit,pressed,button != shop and not selected))
	# Unselected maple tabs carry the shared wood grain (the cream tab and walnut Shop stay plain).
	var grain := _tab_grain(button,surface)
	grain.visible = button != shop and not selected
	var icon: TextureRect = button.get_meta("visual_icon")
	icon.texture = wood.icon("shop" if button == shop else button.text.to_lower())
	icon.modulate = CREAM if button == shop else WOOD_INK
	var caption: Label = button.get_meta("visual_label")
	caption.text = button.text
	caption.add_theme_color_override("font_color",CREAM if button == shop else WOOD_INK)
	if wood_font != null: caption.add_theme_font_override("font",wood_font)
	var focus: Panel = button.get_meta("visual_focus")
	var outline := StyleBoxFlat.new()
	outline.bg_color = Color.TRANSPARENT
	outline.border_color = WOOD_INK
	outline.set_border_width_all(maxi(1,int(2*unit)))
	outline.set_corner_radius_all(int(12*unit))
	focus.add_theme_stylebox_override("panel",outline)
	focus.visible = button.has_focus()

func _tab_grain(button: Button, surface: Panel) -> TextureRect:
	if not button.has_meta("visual_grain"): button.set_meta("visual_grain",GameButton.grain_face(surface))
	return button.get_meta("visual_grain")

func _press_button_visual(button: Button, pressed: bool) -> void:
	if not _is_wood_button(button):
		super._press_button_visual(button,pressed)
		return
	button.set_meta("visual_pressed",pressed)
	_refresh_button_layout(button)

func _layout_button_visual(button: Button, bounds: Rect2, font_size: float, icon_width: float) -> void:
	if not _is_wood_button(button):
		super._layout_button_visual(button,bounds,font_size,icon_width)
		return
	button.set_meta("visual_layout",{"bounds":bounds,"font_size":font_size,"icon_width":icon_width})
	_refresh_button_visual(button)
	var visual: Control = button.get_meta("visual")
	visual.position = Vector2.ZERO
	visual.size = button.size
	visual.scale = Vector2.ONE
	var surface: Panel = button.get_meta("visual_surface")
	# Capsule inside the header band (shared tab control).
	var face := Rect2(0,14*unit,button.size.x,(header_height-26)*unit)
	surface.position = face.position + Vector2(0,2*unit if button.get_meta("visual_pressed",false) else 0)
	surface.size = face.size
	var grain := _tab_grain(button,surface)
	GameButton.layout_grain(grain,surface.size,28*unit,unit,button.get_meta("visual_pressed",false))
	var focus: Panel = button.get_meta("visual_focus")
	focus.position = face.position
	focus.size = face.size
	var icon: TextureRect = button.get_meta("visual_icon")
	var caption: Label = button.get_meta("visual_label")
	var pixels := maxi(1,int((25 if button == shop else 26)*unit))
	var font := caption.get_theme_font("font")
	var width := UISkin.caption_ink(font,caption.text,pixels).size.x
	var total := width+39*unit
	icon.size = Vector2(30,30)*unit
	icon.position = Vector2((button.size.x-total)/2,face.get_center().y-15*unit)
	UISkin.layout_caption(caption,Rect2(icon.position.x+39*unit,face.position.y,width,face.size.y),pixels)
	if button.get_meta("visual_pressed",false):
		icon.position.y += 2*unit
		caption.position.y += 2*unit

func inventory_items() -> Array:
	if state.has("palette"): return state.palette.floors if state.get("editor",{}).get("layer")=="floor" else state.palette.goods
	if state.get("editor",{}).get("layer")=="floor": return state.get("floor_styles",{}).get("entries",[])
	return super.inventory_items()

func _rebuild_cards() -> void:
	for card in cards:
		rail.remove_child(card)
		card.queue_free()
	cards.clear()
	var layer := str(state.get("editor",{}).get("layer","layout"))
	for item: Dictionary in inventory_items():
		var card := _button("","slot-paper","",str(item.name),rail)
		card.toggle_mode = true
		card.set_meta("entry",item)
		card.button_pressed = active_item == str(item.id)
		card.disabled = not item.get("available",true) or (int(item.get("count",0))<=0 and not item.get("assigned",false))
		if item.has("price") or item.has("tile_price"): card.disabled = item.get("placed",false) or (item.get("short",false) and layer != "floor")
		card.accessibility_description = "Unlimited painting. Swipe sideways to browse; tap to select a brush." if layer == "floor" else "Assigned. Inspect or drag upward to move." if item.get("assigned",false) else "%s available. Swipe sideways to browse; drag upward or select then tap a free floor tile." % int(item.get("count",0))
		if layer == "people":
			var photo := PhotoFrame.new()
			photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(photo)
			card.set_meta("photo_frame", photo)
		var preview: Control
		if layer == "floor":
			var sample := FloorPattern.new();sample.entry=item;preview=sample
		elif layer == "people":
			var profile := PhotoPortrait.new()
			profile.entry = item
			preview = profile
		else:
			var goods := ItemPreview.new()
			goods.trim_goods = true
			goods.art = art
			goods.entry = item
			preview = goods
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(preview)
		var caption := _label(_inventory_caption(item))
		caption.add_theme_color_override("font_color",WOOD_INK)
		card.add_child(caption)
		var badge := Panel.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(badge)
		var stock := _label(str(int(item.get("count",0))) if layer == "layout" else "Placed" if item.get("assigned",false) else "Current" if layer == "floor" else "Ready")
		card.add_child(stock)
		if item.has("price") or item.has("tile_price"):
			# The palette's price tag is the kit chip: red while short, "Placed" for a one-off.
			var tag := UiChip.new()
			card.add_child(tag)
			card.set_meta("price_chip",tag)
			card.accessibility_description = "%s. Drag onto the floor to buy and place it." % _price_text(item) if layer == "layout" else "%s a tile. Tap to paint with it." % _price_text(item)
		card.set_meta("preview",preview)
		card.set_meta("name_label",caption)
		card.set_meta("stock_badge",badge)
		card.set_meta("stock",stock)
		if layer == "people":
			var assigned := AssignedStamp.new()
			assigned.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(assigned)
			var stamp_text := _label("Assigned")
			stamp_text.add_theme_color_override("font_color",Color("b83d2d"))
			assigned.add_child(stamp_text)
			card.set_meta("assigned_stamp",assigned)
			card.set_meta("assigned_text",stamp_text)
			var unread:=NewChefDot.new();unread.mouse_filter=Control.MOUSE_FILTER_IGNORE;card.add_child(unread);card.set_meta("new_dot",unread)
		card.gui_input.connect(func(event: InputEvent):
			_tray_input(event)
			item_pointer.emit(item,event)
			if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				item_armed.emit(item)
				get_viewport().set_input_as_handled()
			if event is InputEventKey and event.pressed and event.keycode in [KEY_HOME,KEY_END]:
				(cards[0] if event.keycode == KEY_HOME else cards[-1]).grab_focus()
				get_viewport().set_input_as_handled())
		card.focus_entered.connect(func():
			reveal_card(card)
			_update_photo_focus())
		card.focus_exited.connect(func(): _update_photo_focus())
		cards.append(card)
	if not scroll_offsets.has(layer):
		scroll_offsets[layer] = float(state.get("editor",{}).get("scrolls",{}).get(layer,int(state.get("editor",{}).get("pages",{}).get(layer,0))*648))

func _tray_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
		scroll_by(100*unit*(-1 if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT] else 1))
		commit_scroll()
		get_viewport().set_input_as_handled()

func _move_control(control: Control, target: Vector2) -> void:
	# The dock is one joined surface; category changes must not split its pieces.
	control.position = target

func scroll_by(delta: float) -> void:
	var layer := str(state.get("editor",{}).get("layer","layout"))
	var width := 204.0 if layer == "people" else 152.0
	var maximum := maxf(0,(cards.size()*width+maxi(0,cards.size()-1)*10)-688)
	scroll_offsets[layer] = clampf(float(scroll_offsets.get(layer,0))+delta/unit,0,maximum)
	_layout_goods(layer)

func commit_scroll() -> void:
	var layer := str(state.get("editor",{}).get("layer","layout"))
	command_requested.emit({"type":"editor_scroll","offset":float(scroll_offsets.get(layer,0))})

func reveal_card(card: Button) -> void:
	var index := cards.find(card)
	if index<0: return
	var layer := str(state.get("editor",{}).get("layer","layout"))
	var width := 204.0 if layer == "people" else 152.0
	var offset := float(scroll_offsets.get(layer,0))
	var left := index*(width+10)
	if left < offset: scroll_by((left-offset)*unit)
	elif left+width>offset+688: scroll_by((left+width-offset-688)*unit)
	commit_scroll()

func _layout_goods(layer: String) -> void:
	if rail == null: return
	var width := 204.0 if layer == "people" else 152.0
	var content := cards.size()*width+maxi(0,cards.size()-1)*10
	var offset := clampf(float(scroll_offsets.get(layer,0)),0,maxf(0,content-688))
	var start := maxf(0,(688-content)/2) if layer != "layout" else 0.0
	for i in range(cards.size()):
		var card: Button = cards[i]
		card.position = Vector2(start+i*(width+10)-offset,35)*unit
		card.custom_minimum_size = Vector2.ZERO
		card.size = Vector2(width,190 if layer == "floor" else 214)*unit
		if card.get_meta("wood_unit",-1.0) != unit:
			card.set_meta("wood_unit",unit)
			for treatment in ["normal","hover","pressed","disabled","hover_pressed"]: card.add_theme_stylebox_override(treatment,StyleBoxEmpty.new())
			var outline := StyleBoxFlat.new()
			outline.bg_color = Color.TRANSPARENT
			outline.border_color = WOOD_INK
			if layer == "floor":
				outline.bg_color = Color(1,.97,.86,.53)
				outline.set_corner_radius_all(maxi(1,int(20*unit)))
			outline.set_border_width_all(maxi(1,int(2*unit)))
			# Goods show their armed state by lifting (as the HTML dock); only Floor
			# thumbnails keep a selected backing. Keyboard focus is the shared ring.
			card.add_theme_stylebox_override("focus",PopupSkin.focus_ring(20*unit,unit))
			card.add_theme_stylebox_override("pressed",outline if layer == "floor" else StyleBoxEmpty.new())
		var preview: Control = card.get_meta("preview")
		preview.position = Vector2(12,8)*unit
		if card.button_pressed: preview.position.y -= 4*unit
		preview.size = Vector2(width-24,126)*unit
		if layer == "floor":
			preview.position = Vector2(13,32)*unit
			preview.size = Vector2(width-26,width-26)*unit
			preview.selected = card.button_pressed
			preview.queue_redraw()
		if layer == "people":
			var photo: Control = card.get_meta("photo_frame")
			photo.position = Vector2.ZERO
			photo.size = card.size
			photo.modulate = Color(1.0, 0.96, 0.88) if card.button_pressed else Color.WHITE
			photo.queue_redraw()
			preview.position = Vector2(22, 8)*unit
			preview.size = Vector2(160, 142)*unit
		preview.modulate.a = 0.4 if card.disabled else 1.0
		var caption: Label = card.get_meta("name_label")
		caption.visible = layer != "floor"
		caption.add_theme_color_override("font_color",Color("b83d2d") if layer == "people" and keyboard_navigation and card.has_focus() else WOOD_INK)
		if wood_font != null: caption.add_theme_font_override("font",wood_font)
		UISkin.layout_caption(caption,Rect2(0,154*unit,width*unit,30*unit),maxi(1,int(25*unit)))
		var badge: Panel = card.get_meta("stock_badge")
		badge.visible = layer == "layout"
		badge.position = Vector2(width-46,101)*unit
		badge.size = Vector2(42,42)*unit
		badge.add_theme_stylebox_override("panel",wood.style("quantity-badge",unit))
		badge.modulate.a = 0.7 if card.disabled else 1.0
		var stock: Label = card.get_meta("stock")
		stock.visible = layer == "layout"
		if layer == "people":
			var assigned: Control = card.get_meta("assigned_stamp")
			assigned.visible = bool(card.get_meta("entry").get("assigned",false))
			assigned.position = Vector2(44,182)*unit
			assigned.size = Vector2(116,26)*unit
			assigned.pivot_offset = assigned.size*0.5
			assigned.rotation = -0.04
			assigned.queue_redraw()
			var unread:Control=card.get_meta("new_dot");unread.visible=bool(card.get_meta("entry").get("staff_new",false));unread.position=Vector2(width-24,3)*unit;unread.size=Vector2(22,22)*unit;unread.queue_redraw()
			var stamp_text: Label = card.get_meta("assigned_text")
			if wood_font != null: stamp_text.add_theme_font_override("font",wood_font)
			UISkin.layout_caption(stamp_text,Rect2(Vector2.ZERO,assigned.size),maxi(1,int(18*unit)))
		stock.add_theme_color_override("font_color",CREAM if layer == "layout" else WOOD_INK)
		if wood_font != null: stock.add_theme_font_override("font",wood_font)
		UISkin.layout_caption(stock,Rect2(badge.position,badge.size) if layer == "layout" else Rect2(0,185*unit,width*unit,24*unit),maxi(1,int((24 if layer == "layout" else 19)*unit)))
		stock.modulate.a = 0.7 if card.disabled and layer == "layout" else 1.0
		if card.has_meta("price_chip"):
			var item: Dictionary = card.get_meta("entry")
			var tag: UiChip = card.get_meta("price_chip")
			badge.hide(); stock.hide()
			var k := unit*720.0/390.0
			var placed: bool = item.get("placed",false)
			tag.setup({"text": "Placed", "tone": "ok"} if placed else {"text": _price_text(item), "icon": "currency/cash", "tone": "short" if item.get("short",false) else ""}, k)
			tag.position = Vector2((width*unit-tag.size.x)*0.5, (150 if layer == "floor" else 104)*unit)
			tag.modulate.a = 1.0
		card.focus_neighbor_left = cards[maxi(0,i-1)].get_path()
		card.focus_neighbor_right = cards[mini(cards.size()-1,i+1)].get_path()

## A selected piece shows Turn and Sell with its refund (#90); a guest shows neither.
func _room_context() -> void:
	var selected := str(state.get("editor", {}).get("selected_id", ""))
	var piece := {}
	for object in state.get("objects", []):
		if str(object.id) == selected: piece = object
	if piece.is_empty():
		context_bubble.hide()
		return
	var refund := 0
	for good in state.palette.goods:
		if good.art_id == str(piece.get("art_id", "")) or (good.kind == "seat" and piece.kind == "seat") or good.id == str(piece.get("inventory_id", "")): refund = int(good.price)
	rotate.text = "Turn"
	remove.text = "Sell %s" % refund
	rotate.accessibility_name = "Turn the selected piece"
	remove.accessibility_name = "Sell the selected piece for %s coins" % refund
	remove.accessibility_description = "Sells it back for everything it cost."
	for button in [rotate, remove]: _refresh_button_visual(button)

func _price_text(item: Dictionary) -> String:
	var price := int(item.get("tile_price", item.get("price", 0)))
	if item.has("tile_price"): return "Free" if price == 0 else "%s/tile" % price
	return str(price)

func occlusion_top() -> float:
	if room_game and not palette_open: return area.end.y
	return super.occlusion_top()

func refresh_layout() -> void:
	if not is_node_ready() or area.size.x<=0: return
	super.refresh_layout()
	var physical_axes := get_viewport_transform().get_scale() * get_global_transform().get_scale()
	var physical_scale := maxf(0.001,minf(physical_axes.x,physical_axes.y))
	header_height = maxf(100,44.01/physical_scale/unit+24)
	safe_height = 42
	if OS.get_name() in ["Android","iOS"]:
		var bottom := maxf(0,float(get_window().size.y)-Rect2(DisplayServer.get_display_safe_area()).end.y)
		safe_height = maxf(42,bottom/physical_scale/unit+8)
	var opened := bool(state.get("editor",{}).get("tray_open",true))
	var layer := str(state.get("editor",{}).get("layer","layout"))
	people_header_height = maxf(104,44.01/physical_scale/unit+16) if layer == "people" else 0.0
	var goods_height := 249.0 + people_header_height if opened else 0.0
	category_rail.position = Vector2(area.position.x,area.end.y-(header_height+goods_height+safe_height)*unit)
	category_rail.size = Vector2(area.size.x,header_height*unit)
	category_rod.hide()
	bottom_dock.hide()
	previous.hide()
	next.hide()
	tray.custom_minimum_size = Vector2.ZERO
	tray.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	tray.position = category_rail.position+Vector2(0,header_height*unit)
	tray.size = Vector2(area.size.x,goods_height*unit)
	rail.position = Vector2(16*unit,people_header_height*unit)
	rail.size = Vector2(688*unit,249*unit if opened else 0.0)
	_layout_goods(layer)
	_layout_people_actions(layer)
	var x := 14.0
	# A guest room has no chefs (#89): People leaves the rail and the rest widen.
	var no_people: bool = not state.get("room", {}).is_empty()
	layers["people"].visible = not no_people
	var weights: Array = [0.0,1.6,1.3,1.1] if no_people else [1.08,1.36,1.0,0.92]
	var total := 0.0
	for weight in weights: total += float(weight)
	for i in range(4):
		var button: Button = layers[["people","layout","floor"][i]] if i<3 else shop
		if weights[i] == 0.0: continue
		var width: float = (662.0 + (10.0 if no_people else 0.0))*weights[i]/total
		button.custom_minimum_size = Vector2.ZERO
		button.position = Vector2(x,0)*unit
		button.size = Vector2(width,header_height)*unit
		_layout_button_visual(button,Rect2(0,0,width,header_height),26,30)
		x += width+10
	_update_inventory_backing()
	if backdrop != null:
		backdrop.position = category_rail.position
		backdrop.size = Vector2(area.size.x,(header_height+goods_height+safe_height)*unit)
		backdrop.queue_redraw()
	_layout_context()
	if room_game:
		# A hidden palette leaves only the selection's Turn and Sell.
		for control in [category_rail, tray, rail, backdrop]:
			if control != null: control.visible = palette_open

func _layout_people_actions(layer: String) -> void:
	if applicants == null: return
	applicants.visible = layer == "people"
	roster_count.visible = applicants.visible
	if not applicants.visible: return
	var roster: Dictionary = state.get("staff", {})
	var count := int(roster.get("count", 0))
	var capacity := int(roster.get("capacity", 4))
	roster_count.text = "%s / %s chefs" % [count, capacity]
	roster_count.add_theme_color_override("font_color", WOOD_INK)
	UISkin.layout_caption(roster_count, Rect2(20*unit,0,330*unit,people_header_height*unit),maxi(1,int(27*unit)))
	roster_count.position.x = 20*unit
	applicants.custom_minimum_size = Vector2.ZERO
	applicants.position = Vector2(468,8)*unit
	applicants.size = Vector2(232,people_header_height-16)*unit
	applicants.add_theme_font_size_override("font_size",maxi(1,int(27*unit)))
	for treatment in ["normal","hover","pressed","disabled"]:
		applicants.add_theme_stylebox_override(treatment,wood.style("hud-cream-pressed" if treatment == "pressed" else "hud-cream-normal",unit))
	for treatment in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		applicants.add_theme_color_override(treatment,WOOD_INK)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = WOOD_INK
	focus.set_border_width_all(maxi(1,int(2*unit)))
	focus.set_corner_radius_all(int(24*unit))
	applicants.add_theme_stylebox_override("focus",focus)

func _update_inventory_backing() -> void:
	if inventory_backing == null or category_rail == null: return
	inventory_backing.visible = not room_game or palette_open
	inventory_backing.color = Color.TRANSPARENT
	inventory_backing.position = category_rail.position
	inventory_backing.size = Vector2(area.size.x,area.end.y-category_rail.position.y)

# Tapping a People photo opens the same native recipe picker as a chef in-scene.
func inspect(item: Dictionary) -> void:
	recipes_requested.emit(str(item.id))

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_TAB,KEY_LEFT,KEY_RIGHT,KEY_HOME,KEY_END]:
		keyboard_navigation = true
		_update_photo_focus()
	elif (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		keyboard_navigation = false
		_update_photo_focus()

func _update_photo_focus() -> void:
	if str(state.get("editor",{}).get("layer","layout")) != "people": return
	for card in cards:
		var caption: Label = card.get_meta("name_label")
		caption.add_theme_color_override("font_color",Color("b83d2d") if keyboard_navigation and card.has_focus() else WOOD_INK)
