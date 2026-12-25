extends "res://scripts/editor_presentation.gd"
## The build palette (#90): the approved HTML dock, with native controls,
## accessible labels and clipped goods. #28 (user, 2026-11-08): the categories
## use the game's one tab control, the same as the Workshop tray: maple segments
## with the selected one in cream, on a continuous maple band, over a beige catalog.
const FloorPattern = preload("res://scripts/floor_pattern.gd")
const WoodSkin = preload("res://scripts/wood_skin.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const GameButton = preload("res://scripts/game_button.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const WOOD_INK := Color("592c10")
const TAB_CREAM := Color("fff1d3")
var wood = WoodSkin.new()
var backdrop: Control
var scroll_offsets: Dictionary = {}
var header_height := 78.0
var safe_height := 42.0
var wood_font: Font
var pickup_active := false
var keyboard_navigation := false
## The dock stays in the tree so a selected piece keeps Turn and Sell while
## the palette is hidden.
var palette_open := false
var _palette_signature := ""
## The Belt tab's sheet (room belts, 2026-12-24): Remove takes up the active
## tile; the hint says what a tap does. No Reverse (user, 2026-12-25).
var belt_remove: GameButton
var belt_hint: Label
var _belt_head := false

func set_state(value: Dictionary, portrait: Rect2) -> void:
	super.set_state(value, portrait)
	if not is_node_ready(): return
	# No Edit mode (#90): "edit" only means the palette is out.
	palette_open = value.get("mode", "live") == "edit"
	visible = true
	live.hide()
	category_rail.visible = palette_open
	tray.visible = palette_open
	if backdrop != null: backdrop.visible = palette_open
	var signature := JSON.stringify([palette_open, value.get("editor", {}).get("layer"), value.palette, active_item])
	if signature != _palette_signature:
		_palette_signature = signature
		_rebuild_cards()
	refresh_layout()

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
			var bounds := Rect2(16*u,ui.header_height*u,size.x-32*u,249.0*u)
			draw_style_box(catalog,bounds)
			PopupSkin.layout_inner_shadow(shade,bounds,36*u,u)
		shade.visible = opened

func _ready() -> void:
	super._ready()
	wood_font = Typography.body()
	wood_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):800}
	backdrop = Backdrop.new()
	backdrop.owner_ui = self
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.clip_contents = true
	add_child(backdrop)
	backdrop.shade = PopupSkin.inner_shadow(backdrop)
	move_child(backdrop,0)
	belt_remove = _belt_button("Remove", "trash", "Remove the selected belt tile", "remove")
	belt_hint = Label.new()
	belt_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	belt_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	belt_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	belt_hint.add_theme_font_override("font", UiKit.font(900))
	belt_hint.add_theme_color_override("font_color", UiKit.CREAM)
	add_child(belt_hint)
	rail.clip_contents = true
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	rail.gui_input.connect(func(event: InputEvent):
		_tray_input(event)
		if event is InputEventScreenTouch and event.pressed: item_pointer.emit({},event))
	refresh_layout()

func _belt_button(text_value: String, glyph_name: String, accessible: String, tool: String) -> GameButton:
	var button := GameButton.new()
	button.text = text_value
	button.tone = GameButton.Tone.SECONDARY
	button.caption_px = 17.0
	button.radius = 999.0
	button.grain_width = 390.0
	button.accessibility_name = accessible
	if glyph_name != "": button.glyph = UiKit.glyph(glyph_name)
	button.pressed.connect(func(): command_requested.emit({"type": "belt_tool", "tool": tool}))
	tray.add_child(button)
	return button

## What the active Belt-tab head allows: Remove a tile.
func set_belt_tools(remove_on: bool, has_head: bool) -> void:
	if belt_remove == null: return
	belt_remove.disabled = not remove_on
	_belt_head = has_head
	var text_value := "tap a lit tile to lay belt" if has_head else "tap an inlet or your belt"
	if belt_hint.text != text_value:
		belt_hint.text = text_value
		refresh_layout()

## A short word about a Belt-tab tap, in the palette's toast.
func say(text_value: String, _warn := false) -> void:
	rejection.text = text_value
	rejection.accessibility_name = text_value
	rejection.show()
	rejection_seconds = 1.3

func _layout_context() -> void:
	super._layout_context()
	if pickup_active:
		for control in [context_bubble, context_pointer, rotate, remove]: control.hide()
		return
	_room_context()

func _is_wood_button(button: Button) -> bool:
	return button in layers.values()

func _refresh_button_visual(button: Button) -> void:
	if not _is_wood_button(button) or not button.has_meta("visual"):
		super._refresh_button_visual(button)
		return
	var selected := button.button_pressed
	var pressed: bool = button.get_meta("visual_pressed",false)
	var surface: Panel = button.get_meta("visual_surface")
	surface.custom_minimum_size = Vector2.ZERO
	# The same face as GameButton's MAPLE/selected/WALNUT tones (one tab control, #28).
	var colors: Dictionary = GameButton.SELECTED if selected else GameButton.PALETTE[GameButton.Tone.MAPLE]
	surface.add_theme_stylebox_override("panel",GameButton.face_style(colors,28*unit,unit,pressed,not selected))
	# Unselected maple tabs carry the shared wood grain (the cream tab stays plain).
	var grain := _tab_grain(button,surface)
	grain.visible = not selected
	var icon: TextureRect = button.get_meta("visual_icon")
	icon.texture = wood.icon("edit" if button.text == "Belt" else button.text.to_lower())
	icon.modulate = WOOD_INK
	var caption: Label = button.get_meta("visual_label")
	caption.text = button.text
	caption.add_theme_color_override("font_color",WOOD_INK)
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
	var pixels := maxi(1,int(26*unit))
	var font := caption.get_theme_font("font")
	var width := UISkin.caption_ink(font,caption.text,pixels).size.x
	var total := width+39*unit
	icon.size = Vector2(30,30)*unit
	icon.position = Vector2((button.size.x-total)/2,face.get_center().y-15*unit)
	UISkin.layout_caption(caption,Rect2(icon.position.x+39*unit,face.position.y,width,face.size.y),pixels)
	if button.get_meta("visual_pressed",false):
		icon.position.y += 2*unit
		caption.position.y += 2*unit

func _rebuild_cards() -> void:
	for card in cards:
		rail.remove_child(card)
		card.queue_free()
	cards.clear()
	var layer := str(state.get("editor",{}).get("layer","layout"))
	# The Belt tab sells nothing: belt is free and drawn on the room.
	if layer == "belt": return
	for item: Dictionary in inventory_items():
		var card := _button("","slot-paper","",str(item.name),rail)
		card.toggle_mode = true
		card.set_meta("entry",item)
		card.button_pressed = active_item == str(item.id)
		card.disabled = item.get("placed",false) or (item.get("short",false) and layer != "floor")
		var preview: Control
		if layer == "floor":
			var sample := FloorPattern.new();sample.entry=item;preview=sample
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
		# The palette's price tag is the kit chip: red while short, "Placed" for a one-off.
		var tag := UiChip.new()
		card.add_child(tag)
		card.accessibility_description = "%s. Drag onto the floor to buy and place it." % _price_text(item) if layer == "layout" else "%s a tile. Tap to paint with it." % _price_text(item)
		card.set_meta("preview",preview)
		card.set_meta("name_label",caption)
		card.set_meta("price_chip",tag)
		card.gui_input.connect(func(event: InputEvent):
			_tray_input(event)
			item_pointer.emit(item,event)
			if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				item_armed.emit(item)
				get_viewport().set_input_as_handled()
			if event is InputEventKey and event.pressed and event.keycode in [KEY_HOME,KEY_END]:
				(cards[0] if event.keycode == KEY_HOME else cards[-1]).grab_focus()
				get_viewport().set_input_as_handled())
		card.focus_entered.connect(func(): reveal_card(card))
		cards.append(card)
	if not scroll_offsets.has(layer):
		scroll_offsets[layer] = float(state.get("editor",{}).get("scrolls",{}).get(layer,0))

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
	var width := 152.0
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
	var width := 152.0
	var offset := float(scroll_offsets.get(layer,0))
	var left := index*(width+10)
	if left < offset: scroll_by((left-offset)*unit)
	elif left+width>offset+688: scroll_by((left+width-offset-688)*unit)
	commit_scroll()

func _layout_goods(layer: String) -> void:
	if rail == null: return
	var width := 152.0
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
		preview.modulate.a = 0.4 if card.disabled else 1.0
		var caption: Label = card.get_meta("name_label")
		caption.visible = layer != "floor"
		if wood_font != null: caption.add_theme_font_override("font",wood_font)
		UISkin.layout_caption(caption,Rect2(0,154*unit,width*unit,30*unit),maxi(1,int(25*unit)))
		var item: Dictionary = card.get_meta("entry")
		var tag: UiChip = card.get_meta("price_chip")
		var k := unit*720.0/390.0
		tag.setup({"text": "Placed", "tone": "ok"} if item.get("placed",false) else {"text": _price_text(item), "icon": "currency/cash", "tone": "short" if item.get("short",false) else ""}, k)
		tag.position = Vector2((width*unit-tag.size.x)*0.5, (150 if layer == "floor" else 104)*unit)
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
	# The good it was bought as: its goods id, else its art, else a plain stool.
	var refund := 0
	var bought := {}
	for good in state.palette.goods:
		if good.id == str(piece.get("inventory_id", "")): bought = good
	for good in state.palette.goods:
		if bought.is_empty() and (good.art_id == str(piece.get("art_id", "")) or (piece.kind == "seat" and good.id == "stool-plain")): bought = good
	if not bought.is_empty(): refund = int(bought.price)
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
	if not palette_open: return area.end.y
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
	var goods_height := 249.0 if opened else 0.0
	category_rail.position = Vector2(area.position.x,area.end.y-(header_height+goods_height+safe_height)*unit)
	category_rail.size = Vector2(area.size.x,header_height*unit)
	category_rod.hide()
	bottom_dock.hide()
	tray.custom_minimum_size = Vector2.ZERO
	tray.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	tray.position = category_rail.position+Vector2(0,header_height*unit)
	tray.size = Vector2(area.size.x,goods_height*unit)
	rail.position = Vector2(16*unit,0)
	rail.size = Vector2(688*unit,249*unit if opened else 0.0)
	_layout_goods(layer)
	var x := 14.0
	# A guest room has a third tab for its belt (room belts, 2026-12-24).
	var tabs: Array = ["layout","floor","belt"] if not state.get("room", {}).is_empty() else ["layout","floor"]
	layers["belt"].visible = tabs.has("belt")
	var on_belt := layer == "belt" and palette_open
	for button in [belt_remove]:
		button.visible = on_belt and opened
		button.size = Vector2(300, 100) * unit
		button.fit(unit * 720.0 / 390.0)
	belt_remove.position = Vector2(360 - 150, 74) * unit
	belt_hint.visible = on_belt
	belt_hint.add_theme_font_size_override("font_size", maxi(8, roundi(28.0 * unit)))
	var hint_box := StyleBoxFlat.new(); hint_box.bg_color = Color(Color("151b3c"), 0.6); hint_box.set_corner_radius_all(roundi(26.0 * unit))
	hint_box.content_margin_left = 26.0 * unit; hint_box.content_margin_right = 26.0 * unit
	belt_hint.add_theme_stylebox_override("normal", hint_box)
	belt_hint.size = Vector2.ZERO
	var hint_width := UiKit.text_width(belt_hint.text, 28.0 * unit) + 52.0 * unit
	belt_hint.size = Vector2(hint_width, 52.0 * unit)
	belt_hint.position = Vector2(area.get_center().x - hint_width * 0.5, category_rail.position.y - 70.0 * unit)
	for key in tabs:
		var button: Button = layers[key]
		var width := (692.0 - 10.0 * (tabs.size() - 1)) / tabs.size()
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
	# A hidden palette leaves only the selection's Turn and Sell.
	for control in [category_rail, tray, rail, backdrop]:
		if control != null: control.visible = palette_open

func _update_inventory_backing() -> void:
	if inventory_backing == null or category_rail == null: return
	inventory_backing.visible = palette_open
	inventory_backing.color = Color.TRANSPARENT
	inventory_backing.position = category_rail.position
	inventory_backing.size = Vector2(area.size.x,area.end.y-category_rail.position.y)

