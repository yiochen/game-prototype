extends Control

const FloorPresentation = preload("res://scripts/floor_presentation.gd")
const BuildPalette = preload("res://scripts/features/build_palette.gd")
## Room grid (#86): a plain stand-in screen until the real home screen (#88).
const GridScreen = preload("res://scripts/grid/grid_screen.gd")
const UiOutletTag = preload("res://scripts/ui/ui_outlet_tag.gd")
const KitchenScreenScript = preload("res://scripts/kitchen/kitchen_screen.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const UiPlayground = preload("res://scripts/ui/ui_playground.gd")
const Cheats = preload("res://scripts/cheats.gd")
const CheatMenu = preload("res://scripts/cheat_menu.gd")
const GridRules = preload("res://scripts/grid/grid.gd")
## The Belt tab's active head: a room tile key, an inlet's connector id, or null.
var belt_head: Variant = null
var grid_screen: GridScreen
## ‹ Pier: in a guest room, back to the grid (#88).
var pier_button: UiHud
## The open room's outlet tags, in outlet order (#93).
var outlet_tags: Array = []
## The room's HUD in the shared kit (#88): the cash pill and Build/Hide.
var cash_pill: UiHud
var edit_pill: UiHud
var _hud_unit := 0.0
## Every shared widget (scripts/ui/), from DEV · UI playground or --ui-playground.
var ui_playground: UiPlayground
## Floating DEV menu, present only with the cheat flag on. Screens register providers.
var cheat_menu: CheatMenu
var floor_ui: FloorPresentation

const Session = preload("res://scripts/session.gd")
const Persistence = preload("res://scripts/save_store.gd")
const RestaurantView = preload("res://scripts/restaurant_view.gd")
const Audio = preload("res://scripts/audio.gd")
const Typography = preload("res://scripts/typography.gd")
const EditorPresentation = preload("res://scripts/wood_editor_presentation.gd")
const UISkin = preload("res://scripts/ui_skin.gd")
const PerformanceOverlay = preload("res://scripts/performance_overlay.gd")
const ScreenLayout = preload("res://scripts/screen_layout.gd")
const ExpeditionPresentation = preload("res://scripts/expedition/expedition_presentation.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
const WorkshopPresentation = preload("res://scripts/workshop_presentation.gd")
const SceneTransition = preload("res://scripts/scene_transition.gd")
var workshop_ui: WorkshopPresentation
## A kitchen's room (#100), over the grid.
var kitchen_ui: KitchenScreenScript
var transition: SceneTransition
const CashFlights = preload("res://scripts/cash_flights.gd")
const AwayNotice = preload("res://scripts/away_notice.gd")
const UiDot = preload("res://scripts/ui/ui_dot.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const Away = preload("res://scripts/features/away.gd")
const TipArt = preload("res://scripts/tip_art.gd")
const Tips = preload("res://scripts/features/tips.gd")
const TeaPour = preload("res://scripts/tea_pour.gd")
## #62: the pour sheet over the live restaurant.
var tea_ui: TeaPour
const GUEST_NAMES := ["Rosa", "Ellis", "Samir", "June"]
## #61: collected cash flies to the cash pill, which rolls up on landing.
var cash_flights: CashFlights
## Wallet money still flying to the counter; the counter shows it on landing.
var wallet_pending := 0
var tap_tip: Dictionary = {}
## #29: the while-away cue under the balance.
var away_notice: AwayNotice
## Wall clock for time away; tests freeze it (>= 0) so background/resume adds no time.
static var frozen_clock := -1.0
var expedition_ui: ExpeditionPresentation
## A short notice over the room ("Charging · ready in 4:00").
var notice_toast: Label
var notice_toast_seconds := 0.0
const INK := Color("233d58")
const CREAM := Color("fff3db")
var session: Session
var store: Persistence
var world: RestaurantView
var world_clip: Control
var audio: Audio
var editor_ui: EditorPresentation
var pointer_start := Vector2.ZERO
var gesture_kind := ""
var gesture_dragged := false
var gesture_object := ""
var gesture_item: Dictionary = {}
var armed_item: Dictionary = {}
var tap_object := ""
var gesture_grab_offset := Vector2.ZERO # Pointer offset from the object's ground root, in tiles.
var gesture_started_in_tray := false
const DRAG_SLOP_PIXELS := 10.0
const PICKUP_LIFT_PIXELS := 12.0
var gesture_lifted := false
var previous_selection := ""
var selection_tween: Tween
var simulation_enabled := true
## A settling run (#87) worked a budget each frame while the rooms stay frozen:
## {job, kind: "resume" | "credit", seconds}. Empty when none is running.
var away_settling: Dictionary = {}
## The DEV Away report's Check: the full simulation at the normal step, a budget a frame.
var away_check: Dictionary = {}
var autosave_elapsed := 0.0
## Under the grid home the restaurant is off screen: the per-frame snapshot and refresh
## (about 2.5 ms on a Pixel 10 Pro) run at REFRESH_HIDDEN_SECONDS, or at once on an event.
const REFRESH_HIDDEN_SECONDS := 0.1
var _hidden_refresh_elapsed := 0.0
var _frame_events := false
var pointer := -1
var previous_pointer := Vector2.ZERO
var last_screen_press := Vector2.ZERO
var backgrounded := false
var skip_resume_frame := false
var save_error := ""
var body_font: Font
var display_font: Font
var save_blocked := false
var pending_edit_save := false
var recovery: Panel
var recovery_title: Label
var recovery_message: Label
var recovery_retry: Button
var recovery_close: Button
## Erases the saves and starts a new game; the first press arms it.
var recovery_fresh: Button
var _clear_armed := false
var performance_overlay: PerformanceOverlay
var skin: UISkin

func _ready() -> void:
	# Godot defaults to quitting on Android Back before modal UI can own it.
	get_tree().quit_on_go_back = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	store = Persistence.new()
	# A new game is one guest room (#89).
	session = Session.new_session(int(Time.get_unix_time_from_system()) % 2147483647)
	var saved: Dictionary = store.load_session(_valid_saved_session)
	if not saved.is_empty():
		if not session.restore(saved):
			save_error = "The saved restaurant could not be restored."
	elif not store.last_error.is_empty():
		save_error = store.last_error
		save_blocked = true
	body_font = Typography.body()
	display_font = Typography.heading()
	skin = UISkin.new()
	audio = Audio.new()
	audio.set_muted(save_blocked)
	add_child(audio)
	world = RestaurantView.new()
	world.focus_mode = Control.FOCUS_ALL;world.accessibility_name = "Pan restaurant"
	world_clip = Control.new()
	world_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_clip.clip_contents = true
	add_child(world_clip)
	world_clip.add_child(world)
	world.state = session.snapshot()
	cash_flights = CashFlights.new()
	cash_flights.icon = UISkin.cash_icon()
	cash_flights.landed.connect(_on_cash_landed)
	add_child(cash_flights)
	away_notice = AwayNotice.new(UISkin.cash_icon(), body_font)
	away_notice.hold_seconds = float(Away.definition().notice_seconds)
	add_child(away_notice)
	editor_ui = EditorPresentation.new()
	add_child(editor_ui)
	editor_ui.command_requested.connect(_editor_command)
	editor_ui.item_pointer.connect(_inventory_pointer)
	editor_ui.item_armed.connect(_arm_item)
	notice_toast = Label.new();notice_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_toast.add_theme_font_override("font",body_font);notice_toast.add_theme_color_override("font_color",Color("765033"))
	notice_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;notice_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;notice_toast.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(notice_toast);notice_toast.hide()
	floor_ui = FloorPresentation.new();add_child(floor_ui)
	floor_ui.brush_exited.connect(func(): _floor_select(""))
	floor_ui.pan_requested.connect(func(direction:Vector2):
		if not save_blocked and not backgrounded: _pan(-direction*world.cell))
	tea_ui = TeaPour.new(); add_child(tea_ui)
	tea_ui.cancelled.connect(func(id: String):
		dispatch({"type": "tea_pour_cancel", "customer_id": id});_refresh())
	tea_ui.finished.connect(_tea_finished)
	tea_ui.closed.connect(func(id: String, grade: Dictionary):
		# The guest sips: happy for a good pour, surprised by a spill, otherwise no bubble.
		if grade.id in ["ideal", "good", "overflow"]: world.tip_effects.append({"kind": "tea_ack", "customer_id": id, "grade": grade.id, "start": world.time}))
	expedition_ui = ExpeditionPresentation.new(); expedition_ui.dish_art = world.art; add_child(expedition_ui)
	expedition_ui.commander = func(request: Dictionary) -> Dictionary: return session.command(request)
	expedition_ui.state_provider = func() -> Dictionary: return ExpeditionBook.snapshot(session._state, session._store)
	expedition_ui.save_requested.connect(func(): save_now())
	expedition_ui.cue_requested.connect(func(cue: String): audio.play_cue(cue))
	expedition_ui.returned_to_restaurant.connect(_return_from_expedition)
	# #28: the Workshop room, and the one scene transition every switch uses.
	workshop_ui = WorkshopPresentation.new(); add_child(workshop_ui)
	workshop_ui.upgrade_requested.connect(_workshop_upgrade)
	workshop_ui.close_requested.connect(_leave_workshop)
	transition = SceneTransition.new(); add_child(transition)
	_make_grid_screen()
	_make_ui_playground()
	expedition_ui.leave_with = func(from: Vector2, work: Callable): transition.play(from, work, func(): return _landmark_point("Submarine"))
	if save_blocked:
		_make_recovery()
	performance_overlay = PerformanceOverlay.new()
	add_child(performance_overlay)
	_make_cheat_menu()
	resized.connect(_layout)
	_layout()
	_refresh()
	var opening: Dictionary = session.snapshot()
	if opening.expedition.run != null or opening.expedition.result != null: expedition_ui.resume_suspended(opening)
	_resume_restaurant()
	save_now()

## The room grid is the home screen (#88). It sits under the Workshop, the dive and the
## iris, so those open over it and close back onto it.
func _make_grid_screen() -> void:
	grid_screen = GridScreen.new()
	add_child(grid_screen)
	move_child(grid_screen, expedition_ui.get_index())
	grid_screen.command_requested.connect(_grid_command)
	grid_screen.tapped.connect(func(): audio.play_cue("click"))
	grid_screen.close_requested.connect(func():
		grid_screen.hide()
		world.visible = true
		_refresh()
		world.grab_focus())
	grid_screen.enter_room_requested.connect(_enter_room)
	grid_screen.enter_kitchen_requested.connect(_enter_kitchen)
	kitchen_ui = KitchenScreenScript.new()
	kitchen_ui.art = world.art
	kitchen_ui.dispatch = _kitchen_command
	kitchen_ui.tapped.connect(func(): audio.play_cue("click"))
	kitchen_ui.leave_requested.connect(_leave_kitchen)
	kitchen_ui.pipe_requested.connect(func(outlet: int): _leave_kitchen(outlet))
	add_child(kitchen_ui)
	move_child(kitchen_ui, grid_screen.get_index() + 1)
	grid_screen.dock_requested.connect(_open_landmark)
	_open_grid.call_deferred()
	pier_button = UiHud.new()
	pier_button.accessibility_name = "Back to the pier"
	pier_button.pressed.connect(func(): _leave_room())
	pier_button.hide()
	add_child(pier_button)
	cash_pill = UiHud.new(); cash_pill.accessibility_name = "Cash"; cash_pill.hide(); add_child(cash_pill)
	edit_pill = UiHud.new(); edit_pill.accessibility_name = "Build"; edit_pill.hide(); add_child(edit_pill)
	# There is no Edit mode (#90): the pill shows and hides the build palette.
	edit_pill.pressed.connect(func(): audio.play_cue("click"); _editor_command({"type": "set_mode", "mode": "live" if world.state.get("mode", "live") == "edit" else "edit"}))
	for pill in [cash_pill, edit_pill]: move_child(pill, pier_button.get_index())

## Enter a guest room from the grid (#87: any guest room): the iris closes on its plot,
## the room behind the grid is swapped in (its presentation-only effects start fresh)
## and the iris reopens on the room.
func _enter_room(key: String) -> void:
	if save_blocked or backgrounded or transition.busy: return
	transition.play(grid_screen.plot_point(key), func():
		var result := dispatch({"type": "room_enter", "room": key})
		if not result.get("ok", false):
			grid_screen.result(result)
			return
		world.dish_flights.clear()
		world.sale_pops.clear()
		world.tip_effects.clear()
		grid_screen.hide()
		world.visible = true
		_refresh()
		world.update_layout()
		world.grab_focus(), func(): return world.get_global_rect().get_center() if world.portrait.size == Vector2.ZERO else world.portrait.get_center())

## Enter a kitchen from the grid (#100): the iris closes on its plot and reopens on the kitchen.
func _enter_kitchen(key: String) -> void:
	if save_blocked or backgrounded or transition.busy or kitchen_ui.visible: return
	if not session.snapshot().get("kitchens", {}).has(key): return
	transition.play(grid_screen.plot_point(key), func():
		session.kitchen_events.erase(key)
		kitchen_ui.reduced_motion = world.reduced_motion
		kitchen_ui.open(key, session.snapshot())
		_refresh(), func(): return kitchen_ui.area.get_center())

## ‹ Pier or Back in a kitchen: back to the grid with the kitchen selected. From an
## outlet's tag (#93), choosing where that outlet's pipe goes.
func _leave_kitchen(outlet := -1) -> void:
	if save_blocked or backgrounded or transition.busy or not kitchen_ui.visible: return
	var key := kitchen_ui.key
	transition.play(kitchen_ui.pier.get_global_rect().get_center(), func():
		kitchen_ui.hide()
		_open_grid(key, outlet), func(): return grid_screen.plot_point(key))

## A kitchen screen command: run, refresh the screen, save.
func _kitchen_command(request: Dictionary) -> Dictionary:
	if save_blocked or backgrounded: return {"ok": false, "reason": "blocked"}
	var result := dispatch(request)
	_refresh()
	return result

## ‹ Pier or system Back in a room: back to the grid with that room still selected, or
## from an outlet's tag choosing where its pipe goes.
func _leave_room(outlet := -1) -> void:
	if save_blocked or backgrounded or transition.busy or grid_screen.visible: return
	audio.play_cue("click")
	var key := session.open_room()
	transition.play(pier_button.get_global_rect().get_center(), func():
		_open_grid(key, outlet), func(): return grid_screen.plot_point(key))

func _toggle_grid() -> void:
	if grid_screen.visible: grid_screen.close_requested.emit()
	else: _open_grid()

func _open_grid(select := "", outlet := -1) -> void:
	if save_blocked or backgrounded: return
	grid_screen.reduced_motion = world.reduced_motion
	session.pipe_events.clear()
	grid_screen.open(session.snapshot(), select)
	if outlet >= 0: grid_screen.start_link(select, outlet)
	world.visible = false
	_refresh()

func _grid_command(request: Dictionary) -> void:
	if save_blocked or backgrounded: return
	var result := dispatch(request)
	if result.get("ok", false): audio.play_cue("click")
	_refresh()
	grid_screen.refresh(world.state)
	grid_screen.result(result)

func _make_ui_playground() -> void:
	var asked := "--ui-playground" in OS.get_cmdline_user_args()
	if not Cheats.enabled() and not asked: return
	ui_playground = UiPlayground.new(); add_child(ui_playground)
	ui_playground.close_requested.connect(func(): ui_playground.hide())
	if asked: ui_playground.call_deferred("open")

func _layout_grid(area: Rect2, top_inset: float) -> void:
	if ui_playground != null:
		ui_playground.position = area.position; ui_playground.size = area.size
		ui_playground.top_inset = top_inset
	if grid_screen != null:
		grid_screen.position = area.position; grid_screen.size = area.size
		grid_screen.top_inset = top_inset
	if cheat_menu != null: cheat_menu.layout(Rect2(area.position + Vector2(0, top_inset), Vector2(area.size.x, area.size.y - top_inset)))

func _make_cheat_menu() -> void:
	if not Cheats.enabled(): return
	cheat_menu = CheatMenu.new()
	add_child(cheat_menu)
	cheat_menu.register("game", func(): return [
		{"section": "Game", "label": "+1000 cash", "action": func(): _grid_command({"type": "cheat_cash", "amount": 1000})},
		{"section": "Game", "label": "Close room grid" if grid_screen.visible else "Open room grid", "action": _toggle_grid},
		{"section": "Game", "label": "DEV · UI playground", "action": func(): ui_playground.open()},
		# Time away (#87): a settling run of the rooms credits sale cash for the time.
		{"section": "Game", "label": "DEV · Away 30 min", "action": func(): _begin_away_settling("credit", 1800.0)},
		{"section": "Game", "label": "DEV · Away 2 h", "action": func(): _begin_away_settling("credit", 7200.0)},
		{"section": "Game", "info": _away_report_text()},
		{"section": "Game", "label": "DEV · Away report: Check", "keep_open": true, "action": _start_away_check},
		# Old saves from earlier builds must never trap a tester: erase and restart.
		{"section": "Game", "label": "DEV · Tap again to erase all saved data" if _clear_armed else "DEV · Clear saved data", "keep_open": not _clear_armed,
			"action": func(): if _clear_armed: start_fresh() else: _clear_armed = true},
	])
	# Guest room (#89): stand-ins for a kitchen's pipe and for tips piling up.
	cheat_menu.register("room", func():
		if grid_screen.visible: return []
		var room: Dictionary = world.state.get("room", {})
		return [
			{"section": "Room", "info": "Drops %d · notes %d of %d piles" % [int(room.get("drops", 0)), int(room.get("piles", 0)), int(room.get("piles_max", 6))]},
			{"section": "Room", "label": "DEV · Fill notes", "action": func(): _grid_command({"type": "room_cheat_fill_notes"})},
			{"section": "Room", "label": "DEV · Fill room", "action": func(): _grid_command({"type": "room_cheat_fill"})},
		])
	# Kitchens (#94): what the Plater and the catches wait for.
	cheat_menu.register("kitchen", func():
		if not kitchen_ui.visible: return []
		var entries := [{"section": "Kitchen", "label": "DEV · Mastery up", "keep_open": true, "action": func(): _kitchen_command({"type": "cheat_mastery"})},
			{"section": "Kitchen", "label": "DEV · Fill Rush", "keep_open": true, "action": func(): _kitchen_command({"type": "kitchen_cheat_rush", "kitchen": kitchen_ui.key})}]
		for id in ExpeditionBook.creatures():
			if id in world.state.get("caught", []): continue
			entries.append({"section": "Kitchen", "label": "DEV · Catch %s" % ExpeditionBook.species(id).name, "keep_open": true,
				"action": func(): _kitchen_command({"type": "discover_recipe", "recipe_id": str(ExpeditionBook.species(id).recipe)})})
		return entries)
	cheat_menu.register("grid", func():
		if not grid_screen.visible: return []
		var made: Array = world.state.get("grid", {}).get("made", {}).keys().filter(func(dish): return world.state.grid.made[dish])
		var entries := [{"section": "Room grid", "info": "Stands in for #87 kitchens finishing dishes. Made: %s" % (", ".join(made) if not made.is_empty() else "none")}]
		var rooms: Dictionary = world.state.get("rooms", {})
		for key in rooms:
			entries.append({"section": "Room grid", "label": "DEV · Fill %s" % rooms[key].name, "keep_open": true, "action": func(): _grid_command({"type": "room_cheat_fill", "room": key})})
		for dish in GridRules.CHEAT_DISHES:
			if dish in made: continue
			entries.append({"section": "Room grid", "label": "Make %s" % dish, "keep_open": true, "action": func(): _grid_command({"type": "grid_cheat_make", "dish": dish})})
		return entries)

func make_button(text: String, icon_name: String, disabled := false) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = skin.icon_ink(icon_name)
	button.expand_icon = true
	button.disabled = disabled
	button.accessibility_name = text
	button.add_theme_font_override("font", body_font)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_hover_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_color_override("font_disabled_color", Color("75828b"))
	button.add_theme_color_override("icon_disabled_color", Color("8e9ba5"))
	# Native text remains available to accessibility and focus. Its own draw is
	# hidden so generated padding and font line-box reserves cannot offset ink.
	button.self_modulate.a = 0.0
	var visual := Control.new()
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(visual)
	for key in ["visual_surface", "visual_focus"]:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		visual.add_child(panel)
		button.set_meta(key, panel)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(icon)
	button.set_meta("visual_icon", icon)
	var caption := Label.new()
	caption.add_theme_font_override("font", body_font)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(caption)
	button.set_meta("visual_label", caption)
	button.set_meta("visual", visual)
	button.button_down.connect(func(): _style_native_button(button, float(button.get_meta("skin_unit", 1.0)), true))
	button.button_up.connect(func(): _style_native_button(button, float(button.get_meta("skin_unit", 1.0)), false))
	button.mouse_exited.connect(func(): _style_native_button(button, float(button.get_meta("skin_unit", 1.0)), false))
	button.focus_entered.connect(func(): _style_native_button(button, float(button.get_meta("skin_unit", 1.0))))
	button.focus_exited.connect(func(): _style_native_button(button, float(button.get_meta("skin_unit", 1.0)), false))
	button.toggled.connect(func(_pressed: bool): _style_native_button(button, float(button.get_meta("skin_unit", 1.0))))
	_style_native_button(button, 1.0)
	add_child(button)
	button.pressed.connect(func(): audio.play_cue("click"))
	return button

func _style_native_button(button: Button, unit: float, held = null) -> void:
	button.set_meta("skin_unit", unit)
	if held is bool: button.set_meta("visual_pressed", held)
	var role := str(button.get_meta("skin_role", "control-wood"))
	for kind in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.custom_minimum_size = Vector2(100, 100) * unit
	for kind in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(kind, CREAM if role == "control-green" else INK)
	button.add_theme_constant_override("h_separation", int(10 * unit))
	button.add_theme_constant_override("outline_size", 0)
	var treatment := "disabled" if button.disabled else "pressed" if button.get_meta("visual_pressed", false) or (button.toggle_mode and button.button_pressed) else "normal"
	var visual: Control = button.get_meta("visual")
	visual.size = button.size
	visual.modulate.a = 0.45 if button.disabled else 1.0
	var surface: Panel = button.get_meta("visual_surface")
	skin.apply_panel(surface, role, unit, treatment)
	surface.size = visual.size
	var focus_panel: Panel = button.get_meta("visual_focus")
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.shadow_color = Color(0.78, 0.28, 0.15, 0.6)
	focus.shadow_size = maxi(2, int(6 * unit))
	focus.set_corner_radius_all(maxi(1, int(42 * unit)))
	focus_panel.add_theme_stylebox_override("panel", focus)
	focus_panel.size = visual.size
	focus_panel.visible = button.has_focus()
	var face := skin.face_rect(role, Rect2(Vector2.ZERO, visual.size), unit, treatment)
	var icon: TextureRect = button.get_meta("visual_icon")
	icon.texture = button.icon
	var icon_width := float(button.get_theme_constant("icon_max_width"))
	var fitted_icon := UISkin.fit_rect(icon.texture.get_size(), Rect2(Vector2.ZERO, Vector2.ONE * icon_width)).size
	var caption: Label = button.get_meta("visual_label")
	caption.text = button.text
	caption.add_theme_color_override("font_color", CREAM if role == "control-green" else INK)
	var font_size := button.get_theme_font_size("font_size")
	var available_width := maxf(0.0, face.size.x - fitted_icon.x - 26 * unit)
	while font_size > maxi(8, int(20 * unit)) and UISkin.caption_ink(body_font, button.text, font_size).size.x > available_width:
		font_size -= 1
	var text_width := UISkin.caption_ink(body_font, button.text, font_size).size.x
	var group_width := fitted_icon.x + 10 * unit + text_width
	var left := face.get_center().x - group_width * 0.5
	icon.position = Vector2(left, face.get_center().y - fitted_icon.y * 0.5)
	icon.size = fitted_icon
	UISkin.layout_caption(caption, Rect2(left + fitted_icon.x + 10 * unit, face.position.y, text_width, face.size.y), font_size)

## ‹ Pier, the cash pill and the away line at the left; Build/Hide at the right.
## In kit px: 44 px pills 10 px from the edges, as on the grid home (#88).
func _layout_hud(area: Rect2, unit: float) -> void:
	var top: float = area.position.y + 32 * unit
	var k := unit * 720.0 / 390.0
	var centre_y := top + 28 * unit
	pier_button.setup({"glyph": "back", "text": "Pier"}, k)
	pier_button.position = Vector2(area.position.x + 10.0 * k, centre_y - pier_button.size.y * 0.5)
	cash_flights.position = Vector2.ZERO
	cash_flights.size = size
	cash_flights.set_meta("unit", unit)
	if not is_equal_approx(_hud_unit, k):
		_hud_unit = k
		cash_pill.setup({"icon": "currency/cash", "text": UiMotion.grouped(_shown_coins()), "status": true}, k)
	edit_pill.setup({"glyph": "edit", "text": "Hide" if world.state.get("mode", "live") == "edit" else "Build"}, k)
	# ‹ Pier's slot stays reserved, so the pill does not jump.
	var left := pier_button.position.x + pier_button.size.x + 6.0 * k
	cash_pill.position = Vector2(left, centre_y - cash_pill.size.y * 0.5)
	# Cash flies to the pill's coin (its first item, 8 kit px in).
	cash_flights.target = cash_pill.position + Vector2(8.0 + 17.0, 22.0) * k
	away_notice.place(Rect2(Vector2(cash_pill.position.x, cash_pill.position.y + cash_pill.size.y + 4.0 * k), Vector2(320, 44) * unit), unit)
	edit_pill.position = Vector2(area.end.x - 10.0 * k - edit_pill.size.x, centre_y - edit_pill.size.y * 0.5)

func _place_native_button(button: Button, bounds: Rect2, unit: float, font_size: float, icon_width: float) -> void:
	# Lower the previous viewport's native minimum before assigning the new
	# rectangle; Control would otherwise clamp a phone pill to its old size.
	button.custom_minimum_size = Vector2(100, 100) * unit
	button.add_theme_font_size_override("font_size", maxi(1, int(font_size * unit)))
	button.add_theme_constant_override("icon_max_width", maxi(1, int(icon_width * unit)))
	button.position = bounds.position
	button.size = bounds.size
	_style_native_button(button, unit)

func _display_safe_top() -> float:
	if OS.get_name() not in ["Android", "iOS"]: return 0.0
	return ScreenLayout.top_inset(Rect2(DisplayServer.get_display_safe_area()), DisplayServer.get_display_cutouts(), get_viewport_transform(), float(get_window().size.y))

func _layout() -> void:
	_layout_for_safe_top(_display_safe_top())

func _layout_for_safe_top(top_inset: float) -> void:
	if world == null:
		return
	world.size = size
	world.state = session.snapshot()
	world.diagnostic_header_height = maxf(38.0 / maxf(0.01, get_viewport_transform().get_scale().y), 38.0 * minf(size.x, size.y * 9.0 / 16.0) / 390.0)
	world.safe_top = top_inset
	world.update_layout()
	_clamp_camera()
	var scene_area: Rect2 = world.portrait
	if performance_overlay != null:
		performance_overlay.place(scene_area, top_inset, world.sky_height)
	# Keep world coordinates identical to the root's input coordinates while the
	# containing control clips adjoining floor in a wide native window.
	world_clip.position = scene_area.position
	world_clip.size = scene_area.size
	world.position = -scene_area.position
	var area: Rect2 = world.hud_area()
	var unit: float = area.size.x / 720.0
	if tea_ui != null: tea_ui.layout(area)
	if expedition_ui != null:
		expedition_ui.safe_top = maxf(top_inset, world.diagnostic_header_height)
		expedition_ui.layout(scene_area)
	if workshop_ui != null: workshop_ui.layout(scene_area, maxf(top_inset, world.diagnostic_header_height), world.sky_height)
	_layout_grid(scene_area, maxf(top_inset, world.diagnostic_header_height))
	if kitchen_ui != null: kitchen_ui.layout(scene_area, maxf(top_inset, world.diagnostic_header_height), world.sky_height)
	_layout_hud(area, unit)
	# Editor controls share the same contained portrait and root input coordinates.
	editor_ui.size = size
	editor_ui.set_state(session.snapshot(), area)
	_layout_notice(area)
	if recovery != null:
		recovery.add_theme_stylebox_override("panel", skin.style("container-modal", unit))
		recovery.position = area.position + Vector2(34 * unit, area.size.y * 0.28)
		recovery.size = Vector2(652, 680 if pending_edit_save else 810) * unit
		recovery_title.position = Vector2(32, 32) * unit
		recovery_title.size = Vector2(588, 120) * unit
		recovery_title.add_theme_font_size_override("font_size", int(44 * unit))
		recovery_message.position = Vector2(32, 170) * unit
		recovery_message.size.x = 588 * unit
		recovery_message.add_theme_font_size_override("font_size", int(36 * unit))
		recovery_message.size = Vector2(588, 300) * unit
		_place_native_button(recovery_retry, Rect2(Vector2(32, 500) * unit, Vector2(288, 110) * unit), unit, 34, 44)
		_place_native_button(recovery_close, Rect2(Vector2(344, 500) * unit, Vector2(276, 110) * unit), unit, 34, 44)
		if recovery_fresh != null and recovery_fresh.visible: _place_native_button(recovery_fresh, Rect2(Vector2(32, 640) * unit, Vector2(588, 110) * unit), unit, 34, 44)

func _process(delta: float) -> void:
	if store != null:
		var completed: Dictionary = store.poll_autosave()
		if not completed.is_empty(): save_error = completed.error
	if session == null or backgrounded or save_blocked:
		return
	if notice_toast_seconds > 0:
		notice_toast_seconds -= delta
		if notice_toast_seconds <= 0: notice_toast.hide()
	# An Android resume must not turn the suspended frame into offline income.
	# Ordinary foreground frame delays still belong to the active session.
	if skip_resume_frame:
		skip_resume_frame = false
		return
	_work_away_check()
	if not away_settling.is_empty():
		# The rooms stay as they were left until the settling run has its rate.
		_work_away_settling()
		world.time += delta
	elif simulation_enabled and delta > float(Away.definition().away_threshold_seconds) and not Away.is_open(session._state):
		# A gap this long (a stall, a missed pause) counts as time away (#87).
		_begin_away_settling("credit", delta)
		world.time += delta
	elif simulation_enabled:
		var events: Array = advance_time(delta, false, int(Away.definition().max_steps_per_frame))
		_frame_events = not events.is_empty()
		autosave_elapsed += delta
		if not events.is_empty() or autosave_elapsed >= 3.0:
			store.request_autosave(session.save_data())
			autosave_elapsed = 0.0
	else:
		world.time += delta
	if tea_ui.visible:
		tea_ui.reduced_motion = world.reduced_motion
		tea_ui.update(delta, audio)
	else: audio.set_pour(0.0)
	if grid_screen != null: grid_screen.set_covered(_restaurant_covered())
	world.covered = _restaurant_covered()
	if expedition_ui != null and expedition_ui.visible:
		expedition_ui.reduced_motion = world.reduced_motion
		expedition_ui.update({"expedition": ExpeditionBook.snapshot(session._state, session._store)}, delta)
	audio.set_scene(_music_scene())
	world.sale_pops = world.sale_pops.filter(func(pop: Dictionary): return world.time - float(pop.time) < 1.5)
	TipArt.expire(world)
	_hidden_refresh_elapsed += delta
	var hidden := grid_screen != null and grid_screen.visible and not transition.busy
	if not hidden or _frame_events or _hidden_refresh_elapsed >= REFRESH_HIDDEN_SECONDS:
		_hidden_refresh_elapsed = 0.0
		_refresh()
	_frame_events = false
	if hidden and not _restaurant_covered():
		grid_screen.ride(session.pipe_traffic(), session.pipe_events)
	session.pipe_events.clear()

## `max_steps` > 0 caps the service steps this call runs (a frame's budget, #87).
func advance_time(elapsed: float, refresh_view := true, max_steps := 0) -> Array:
	if save_blocked:
		return []
	world.time += elapsed
	var events: Array = session.advance(elapsed, max_steps)
	var ending_scene: Dictionary = {}
	# Service keeps running behind the full-screen Workshop room, but its sound
	# effects belong to the restaurant on screen (#29).
	var audible := not _restaurant_covered()
	for event in events:
		if audible: audio.play_cue(str(event.type))
		if event.type == "eating_started" and not world.reduced_motion:
			if ending_scene.is_empty(): ending_scene = session.snapshot()
			_start_dish_flight(event,ending_scene)
		if event.type == "sale":
			world.sale_pops.append({"x": event.x, "y": event.y, "time": world.time, "price": int(event.price), "level": Kitchen.level_of(str(event.recipe_id))})
		if event.type == "tip": _present_tip_event(event)
	if refresh_view: _refresh()
	return events

func _refresh() -> void:
	world.state = session.snapshot()
	_clamp_camera()
	world.floor_visuals_active = not save_blocked
	if workshop_ui != null:
		workshop_ui.reduced_motion = world.reduced_motion
		workshop_ui.interaction_blocked = save_blocked or backgrounded
		workshop_ui.refresh(world.state)
	if transition != null: transition.reduced_motion = world.reduced_motion
	if grid_screen != null and grid_screen.visible: grid_screen.refresh(world.state)
	if kitchen_ui != null and kitchen_ui.visible:
		kitchen_ui.refresh(world.state, session.kitchen_events.get(kitchen_ui.key, []))
		session.kitchen_events.erase(kitchen_ui.key)
	var on_room := grid_screen != null and not grid_screen.visible
	world.prune_dish_flights()
	var editing: bool = world.state.get("mode", "live") == "edit"
	if cash_pill != null:
		pier_button.visible = on_room
		cash_pill.visible = on_room
		edit_pill.visible = on_room
		var label := "Hide" if editing else "Build"
		if edit_pill.accessibility_name != label:
			edit_pill.accessibility_name = label
			edit_pill.setup({"glyph": "edit", "text": label}, _hud_unit)
			edit_pill.position.x = world.hud_area().end.x - 10.0 * _hud_unit - edit_pill.size.x
		if cash_pill.amount != _shown_coins(): cash_pill.set_amount(_shown_coins())
	if world.state.editor.layer == "floor": editor_ui.active_item = str(world.state.editor.get("floor_brush",""))
	_settle_belt_head()
	editor_ui.reduced_motion = world.reduced_motion
	editor_ui.pickup_active = gesture_lifted
	editor_ui.set_state(world.state, world.hud_area())
	var selected_id: String = str(world.state.get("editor", {}).get("selected_id", ""))
	if selected_id != previous_selection:
		previous_selection = selected_id
		if selection_tween != null and selection_tween.is_valid(): selection_tween.kill()
		world.editor_selection_alpha = 1.0 if world.reduced_motion else 0.0
		if not world.reduced_motion:
			selection_tween = create_tween()
			selection_tween.tween_property(world, "editor_selection_alpha", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var selected := _selected_object(world.state)
	editor_ui.set_selection(world.cell_base(float(selected.get("x", 0)), float(selected.get("y", 0))), not selected.is_empty() and not gesture_lifted)
	if not on_room: editor_ui.hide()
	_refresh_outlet_tags(on_room and not editing and session.has_rooms() and not (kitchen_ui != null and kitchen_ui.visible))
	_refresh_floor_ui()
	world.queue_redraw()

## A tag beside each of the open room's outlets (#93), on the hatch as the camera moves;
## out of the way while building.
func _refresh_outlet_tags(shown: bool) -> void:
	var outlets: Array = []
	var outs: Array = []
	if shown:
		outlets = world.belt_line().get("connectors", []).filter(func(c): return c.kind == "out")
		for p in world.state.grid.plots:
			if p.key == session.open_room(): outs = p.get("outs", [])
	while outlet_tags.size() < outlets.size():
		var tag := UiOutletTag.new()
		var index := outlet_tags.size()
		tag.pressed.connect(func(): _leave_room(index))
		add_child(tag); move_child(tag, pier_button.get_index())
		outlet_tags.append(tag)
	for i in outlet_tags.size():
		var tag: UiOutletTag = outlet_tags[i]
		tag.visible = i < outlets.size() and i < outs.size()
		if not tag.visible: continue
		var c: Dictionary = outlets[i]
		var inward := {"W": Vector2(0.5, 0), "E": Vector2(-0.5, 0), "N": Vector2(0, 0.75), "S": Vector2(0, -0.45)}
		var at: Vector2 = world.belt_hatch_base(c) + (inward[c.wall] - Vector2(0, 0.25)) * world.cell + world.position + world_clip.position
		var state := [session.open_room(), str(outs[i].to), at, _hud_unit]
		if tag.get_meta("state", []) == state: continue
		tag.set_meta("state", state)
		tag.place(i, session.open_room(), str(outs[i].to), at, c.wall, world.hud_area(), _hud_unit)

## The one path for a player's command: refuse while an accepted change is
## waiting to be saved, run the command (all or nothing), then make an
## accepted change durable once. `result.saved` is false if saving failed, in
## which case further changes stay blocked until Retry succeeds.
func dispatch(request: Dictionary, save_unchanged := true) -> Dictionary:
	if save_blocked: return {"ok": false, "reason": "save_blocked"}
	var result: Dictionary = session.command(request)
	if not result.get("ok", false): return result
	for pile in result.get("cash_collected", []):
		_fly_cash(world.cell_base(float(pile.x), float(pile.y)), int(pile.amount), 1 + Tips.tier(int(pile.amount)) * 2)
	for event in result.get("events", []): _present_tip_event(event)
	result.saved = true
	if (save_unchanged or result.get("changed", false)) and not save_now():
		result.saved = false
		_block_edit_save()
	return result

func save_now() -> bool:
	if save_blocked:
		return false
	if session == null or store == null:
		return true
	var success: bool = store.save_session(session.save_data())
	save_error = "" if success else store.last_error
	return success

func _selected_object(scene: Dictionary = {}) -> Dictionary:
	if scene.is_empty(): scene = session.snapshot()
	var identity: String = str(scene.get("editor", {}).get("selected_id", ""))
	for object in scene.objects:
		if str(object.id) == identity: return object
	for customer in scene.customers:
		if str(customer.id) == identity:
			var selected: Dictionary = customer.duplicate(true)
			selected.kind = "customer"
			return selected
	return {}

func _editor_command(value: Dictionary) -> Dictionary:
	if save_blocked: return {"ok": false, "reason": "save_blocked"}
	if value.type == "belt_tool": return _belt_tool(str(value.get("tool", "")))
	var result := dispatch(value)
	if result.get("ok", false):
		if value.type in ["set_mode", "editor_layer", "editor_remove"]:
			armed_item.clear()
			editor_ui.active_item = ""
		if value.type in ["set_mode", "editor_layer"]: belt_head = null
		if value.type == "set_mode":
			_cancel_gesture()
		audio.play_cue("click")
	else:
		editor_ui.reject(str(result.get("reason", "invalid_position")))
	_refresh()
	return result

func _block_edit_save() -> void:
	# The accepted edit remains in memory. Stop further mutations until the
	# same pending restaurant can be durably written; never reload old data
	# over the unsaved arrangement merely because Retry was pressed.
	pending_edit_save = true
	save_blocked = true
	audio.set_muted(true)
	_cancel_gesture()
	if recovery == null: _make_recovery()
	_layout()

func _arm_item(item: Dictionary) -> void:
	if gesture_dragged: return
	if item.get("kind")=="floor":
		_floor_select(str(item.get("style_id",item.id)));return
	# Goods are placed only by dragging them onto the floor (user, 2026-11-08):
	# a tap no longer arms an item for a later tap on a tile.

func _inventory_pointer(item: Dictionary, event: InputEvent) -> void:
	if not event is InputEventScreenTouch or not event.pressed or pointer != -1: return
	# Defer arming, selection and placement until direction is owned.
	pointer = event.index
	pointer_start = last_screen_press
	previous_pointer = pointer_start
	gesture_kind = "inventory_pending"
	gesture_started_in_tray = true
	gesture_item = item.duplicate(true)
	gesture_dragged = false
	gesture_object = ""

func _pickup_allowed() -> bool:
	# A palette good is picked up while it can be bought (#90).
	if gesture_item.has("tile_price"): return true
	return gesture_item.has("price") and not gesture_item.get("short", false) and not gesture_item.get("placed", false)

func _begin_inventory_pickup() -> void:
	if not str(session.snapshot().editor.selected_id).is_empty():
		_editor_command({"type":"editor_select","id":null})
	armed_item = gesture_item.duplicate(true)
	editor_ui.active_item = str(gesture_item.id)
	_refresh()

func _cell_at(position_value: Vector2) -> Vector2i:
	var camera: Dictionary = session.snapshot().camera
	var coordinate := (_world_position(position_value) - world.floor_origin) / world.cell + Vector2(float(camera.x), float(camera.y))
	return Vector2i(floori(coordinate.x), floori(coordinate.y))

func _world_position(position_value: Vector2) -> Vector2:
	return world.get_global_transform().affine_inverse() * get_global_transform() * position_value

func _placement_cell_at(position_value: Vector2) -> Vector2i:
	if gesture_kind != "object": return _cell_at(position_value)
	var ground := _world_position(position_value) - gesture_grab_offset * world.cell
	var camera: Dictionary = session.snapshot().camera
	var coordinate := (ground - world.floor_origin) / world.cell + Vector2(float(camera.x), float(camera.y))
	return Vector2i(floori(coordinate.x), floori(coordinate.y))

func _object_at(position_value: Vector2) -> Dictionary:
	return world.object_at(_world_position(position_value))

func _unhandled_input(event: InputEvent) -> void:
	if workshop_ui != null and workshop_ui.visible: return
	if tea_ui != null and tea_ui.visible:
		return
	if expedition_ui != null and expedition_ui.visible: return
	if session == null or save_blocked or pointer != -1: return
	if not event is InputEventScreenTouch or not event.pressed: return
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if not world.hud_area().has_point(local): return
	pointer = event.index
	pointer_start = local
	previous_pointer = local
	gesture_dragged = false
	gesture_grab_offset = Vector2.ZERO
	gesture_kind = "pan"
	gesture_started_in_tray = false
	if _painting_floor():
		gesture_kind="floor_paint";tap_object="";_paint_floor_segment(local,local);get_viewport().set_input_as_handled();return
	# The Belt tab: a tap builds, a drag pans (room belts, 2026-12-24).
	if world.belt_building():
		gesture_kind = "belt"; tap_object = ""; get_viewport().set_input_as_handled(); return
	# Cash, the jar and tea requests take taps first, even behind furniture.
	tap_tip = world.tip_target_at(_world_position(local))
	if not tap_tip.is_empty():
		tap_object = ""
		get_viewport().set_input_as_handled()
		return
	# Tap a guest or piece first, then drag it (#90). There is no long press.
	if not armed_item.is_empty():
		gesture_kind = "inventory"
		gesture_item = armed_item.duplicate(true)
		gesture_object = ""
	else:
		var object := _object_at(local)
		var selected: String = str(session.snapshot().editor.selected_id)
		if not object.is_empty() and str(object.id) == selected:
			gesture_kind = "object"
			gesture_object = str(object.id)
			# Grabbing a head, shelf top or other raised part must not snap its
			# ground root to the finger's tile when dragging begins.
			gesture_grab_offset = (_world_position(local) - world.cell_base(float(object.x), float(object.y))) / world.cell
		else:
			# A short release selects; a drag pans.
			tap_object = str(object.get("id", ""))
			if not selected.is_empty(): _editor_command({"type": "editor_select", "id": null})
	get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# A keyboard activation starts a new selection after a completed swipe.
	if pointer == -1 and event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]: gesture_dragged = false
	if workshop_ui != null and workshop_ui.visible: return
	if tea_ui != null and tea_ui.visible: return
	if expedition_ui != null and expedition_ui.visible: return
	var inverse := get_global_transform_with_canvas().affine_inverse()
	if event is InputEventScreenTouch and event.pressed:
		last_screen_press = inverse * event.position
	if pointer == -1 or session == null: return
	if event is InputEventScreenDrag and event.index == pointer:
		var local: Vector2 = inverse * event.position
		var change := local - previous_pointer
		var last := previous_pointer
		previous_pointer = local
		if gesture_kind == "floor_paint":
			_paint_floor_segment(last,local);get_viewport().set_input_as_handled();return
		var displacement := local-pointer_start
		var threshold := DRAG_SLOP_PIXELS/maxf(0.001,get_viewport_transform().get_scale().x)
		if gesture_kind == "inventory_pending" and displacement.length() >= threshold:
			if gesture_item.get("kind")=="floor" or absf(displacement.x)>absf(displacement.y)*1.3:
				gesture_kind = "inventory_scroll"
			elif displacement.y<0 and absf(displacement.y)>absf(displacement.x)*1.3:
				gesture_kind = "inventory" if _pickup_allowed() else "inventory_cancel"
				if gesture_kind == "inventory": _begin_inventory_pickup()
			elif displacement.y>threshold:
				gesture_kind = "inventory_cancel"
		if not gesture_dragged and displacement.length() >= threshold:
			gesture_dragged = true
		if gesture_kind == "inventory_scroll":
			editor_ui.scroll_by(-change.x)
		elif gesture_kind in ["pan", "belt"] and gesture_dragged:
			_pan(change)
		elif (gesture_dragged or gesture_lifted) and gesture_kind in ["inventory","object"]:
			if gesture_kind == "object": gesture_lifted = true
			_update_preview(local)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and event.index == pointer:
		var local: Vector2 = inverse * event.position
		if not event.canceled:
			if gesture_kind == "inventory_scroll":
				editor_ui.commit_scroll()
			elif gesture_kind == "inventory_pending" and not gesture_dragged and _pickup_allowed():
				_arm_item(gesture_item)
			elif gesture_kind == "belt" and not gesture_dragged:
				belt_tap(_world_position(local))
			elif gesture_kind == "pan" and not gesture_dragged and not tap_tip.is_empty():
				_tip_tap(tap_tip)
			elif gesture_kind == "pan" and not gesture_dragged and not tap_object.is_empty():
				if _is_belt(tap_object):
					# Belt is not a piece to select: say where it is edited, only while building.
					if session.snapshot().mode == "edit": editor_ui.say("Edit belt in the Belt tab")
				else: _editor_command({"type": "editor_select", "id": _room_tap_target(tap_object)})
			elif gesture_kind == "object" and not gesture_dragged:
				var next := _room_tap_target(gesture_object)
				if next != gesture_object: _editor_command({"type": "editor_select", "id": next})
			elif gesture_kind == "object" and gesture_dragged:
				if _floor_drop(local):
					var coordinate := _placement_cell_at(local)
					_editor_command({"type": "editor_move", "id": gesture_object, "x": coordinate.x, "y": coordinate.y})
				else:
					editor_ui.reject("invalid_position")
			elif gesture_kind == "inventory":
				if _floor_drop(local):
					# A seat lands centred on the finger, turned to the belt (#109).
					var spot: Dictionary = session.best_placement(str(gesture_item.id), _cell_at(local))
					var result := _editor_command({"type": "editor_place", "inventory_id": gesture_item.id, "x": spot.x, "y": spot.y, "facing": spot.facing})
					if result.get("ok", false):
						armed_item.clear()
						editor_ui.active_item = ""
				elif gesture_dragged:
					editor_ui.reject("invalid_position")
				# The drag owned the item only while held; nothing stays armed.
				armed_item.clear()
				editor_ui.active_item = ""
		_cancel_gesture()
		save_now()
		_refresh()
		get_viewport().set_input_as_handled()

func _is_belt(identity: String) -> bool:
	return session.snapshot().objects.any(func(o): return str(o.id) == identity and o.kind == "belt")

## A second tap on a selected seated guest selects their stool, so the stool
## can be turned, moved or sold under them (#90).
func _room_tap_target(identity: String) -> String:
	var editor: Dictionary = session.snapshot().editor
	if identity != str(editor.get("selected_id", "")): return identity
	for guest in session.snapshot().customers:
		if guest.id == identity and str(guest.get("seat_id", "")) != "" and guest.phase in ["waiting", "eating"]: return str(guest.seat_id)
	return identity

func _floor_drop(at: Vector2) -> bool:
	if not world.hud_area().has_point(at) or at.y <= world.hud_area().position.y + 145 * editor_ui.unit:
		return false
	if recovery != null and recovery.is_visible_in_tree():
		return false
	if floor_ui != null:
		for blocked:Rect2 in floor_ui.blocked_rects():
			if blocked.has_point(at):return false
	for blocked: Rect2 in editor_ui.blocked_rects():
		if blocked.has_point(at): return false
	return true

func _update_preview(at: Vector2) -> void:
	var coordinate := _placement_cell_at(at)
	# Ask an isolated session through the same public save/command boundary as
	# the real drop. A green ghost therefore includes the guest checks,
	# rather than merely looking for an empty cell.
	var probe = Session.new()
	var candidate := {"type": "editor_move", "id": gesture_object, "x": coordinate.x, "y": coordinate.y}
	var source: Dictionary = gesture_item if gesture_kind == "inventory" else _selected_object()
	if gesture_object.is_empty():
		var spot: Dictionary = session.best_placement(str(gesture_item.id), _cell_at(at))
		candidate = {"type": "editor_place", "inventory_id": gesture_item.id, "x": spot.x, "y": spot.y, "facing": spot.facing}
		coordinate = Vector2i(int(spot.x), int(spot.y))
	var result: Dictionary = probe.command(candidate) if _floor_drop(at) and probe.restore(session.save_data()) else {}
	var valid: bool = result.get("ok", false)
	var facing := str(candidate.get("facing", source.get("facing", "south")))
	world.editor_preview = {"x": coordinate.x, "y": coordinate.y, "valid": valid, "source": source, "facing": facing}
	# A seat shows its reach and entrances where it would stand (#109).
	if source.get("kind") == "seat":
		var piece := {"kind": "seat", "inventory_id": str(source.id) if gesture_kind == "inventory" else str(source.get("inventory_id", "stool-plain")), "x": coordinate.x, "y": coordinate.y, "facing": facing}
		var placed: Array = probe.snapshot().get("objects", []).filter(func(o): return o.id == str(result.get("id", ""))) if valid else []
		world.editor_preview.seat = placed[0] if not placed.is_empty() else session.seat_preview(piece)
		world.editor_preview.piece = piece
	if gesture_lifted:
		var ground := _world_position(at) - gesture_grab_offset * world.cell
		var camera: Dictionary = session.snapshot().camera
		world.editor_preview.lifted_id = gesture_object
		world.editor_preview.visual_x = (ground.x - world.floor_origin.x) / world.cell + float(camera.x) - 0.5
		world.editor_preview.visual_y = (ground.y - world.floor_origin.y) / world.cell + float(camera.y) - 0.5
		world.editor_preview.lift_cells = PICKUP_LIFT_PIXELS / (world.cell * maxf(0.001, get_viewport_transform().get_scale().x))
		_refresh()
	world.queue_redraw()

func _cancel_gesture() -> void:
	gesture_lifted = false
	if editor_ui != null: editor_ui.pickup_active = false
	pointer = -1
	gesture_kind = ""
	gesture_object = ""
	gesture_item.clear()
	gesture_grab_offset = Vector2.ZERO
	tap_object = ""
	tap_tip = {}
	gesture_started_in_tray = false
	world.editor_preview.clear()
	if floor_ui != null: floor_ui.cancel()
	world.queue_redraw()

func _pan(change: Vector2) -> void:
	var scene: Dictionary = session.snapshot()
	var camera: Dictionary = scene.camera
	var floor_data: Dictionary = scene.floor
	var visible_columns := world.portrait.size.x/world.cell
	var limit := maxf(0.0, float(floor_data.world_columns) - visible_columns)
	var x := clampf(float(camera.x) - change.x / world.cell, 0.0, limit)
	var visible_bottom := minf(world.portrait.end.y,editor_ui.occlusion_top()) if session.snapshot().mode=="edit" and session.snapshot().editor.layer=="floor" else world.portrait.end.y
	# Include the rendered floor origin so the final tile can reach the rail.
	var floor_bottom := world.floor_origin.y + float(floor_data.rows) * world.cell
	var vertical_limit := maxf(0.0, (floor_bottom - visible_bottom) / world.cell)
	var y := clampf(float(camera.y) - change.y / world.cell, 0.0, vertical_limit)
	session.command({"type": "set_camera", "x": x, "y": y})
	_refresh()

func _cancel_native_button_presses() -> void:
	var buttons: Array = [recovery_retry, recovery_close, recovery_fresh]
	for candidate in buttons:
		if not is_instance_valid(candidate) or not candidate.has_meta("visual"): continue
		var button: Button = candidate
		var was_disabled := button.disabled
		var was_pressed := button.button_pressed
		# Cancel BaseButton's actual press ownership as well as its decoration;
		# an orphan release after returning must not activate Edit or Retry.
		if not was_disabled:
			button.disabled = true
			button.disabled = false
		if button.toggle_mode: button.set_pressed_no_signal(was_pressed)
		_style_native_button(button, float(button.get_meta("skin_unit", 1.0)), false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		backgrounded = true
		if tea_ui != null: tea_ui.interrupt()
		if expedition_ui != null: expedition_ui.suspend()
		_cancel_native_button_presses()
		if is_instance_valid(world): _cancel_gesture()
		_begin_away()
		save_now()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if tea_ui != null: tea_ui.interrupt()
		_cancel_native_button_presses()
		if is_instance_valid(world): _cancel_gesture()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		backgrounded = false
		skip_resume_frame = true
		if is_instance_valid(world): _layout()
		_resume_restaurant()
	elif what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST]:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and ui_playground != null and ui_playground.visible:
			ui_playground.hide();return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and expedition_ui != null and expedition_ui.back():
			save_now();return
		if expedition_ui != null: expedition_ui.suspend()
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and workshop_ui != null and workshop_ui.visible:
			workshop_ui.leave();return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and tea_ui != null and tea_ui.visible:
			tea_ui.cancel();return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and _painting_floor():
			_floor_select("");return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and _selected_object().get("kind") == "customer":
			_cancel_gesture()
			_editor_command({"type": "editor_select", "id": null})
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and kitchen_ui != null and kitchen_ui.visible:
			if not kitchen_ui.back(): _leave_kitchen()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and grid_screen != null and grid_screen.visible and grid_screen.back(): return
		# Back hides the build palette, then leaves the room for the pier.
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and grid_screen != null and not grid_screen.visible and session.snapshot().get("mode", "live") == "edit":
			_editor_command({"type": "set_mode", "mode": "live"});return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and grid_screen != null and not grid_screen.visible:
			_leave_room();return
		_begin_away()
		save_now()
		if what == NOTIFICATION_WM_GO_BACK_REQUEST: get_tree().quit()

func _exit_tree() -> void:
	_begin_away()
	save_now()

## Closing or backgrounding the app starts its time away (a dive already has).
func _begin_away() -> void:
	if session == null or save_blocked: return
	session.command({"type": "away_begin", "now": _wall_clock()})

## The restaurant is back on screen: credit its time away once. Waits while a
## dive or its results are still showing; they credit on their return. The
## credit comes from a settling run of the frozen rooms (#87), worked a budget
## a frame, so a large restaurant never stalls a frame.
func _resume_restaurant() -> void:
	if session == null or save_blocked: return
	var pending: Dictionary = session.snapshot().expedition
	if pending.run != null or pending.result != null: return
	if not Away.is_open(session._state) or not away_settling.is_empty(): return
	if Away.pending_seconds(session._state, _wall_clock()) <= 0.0:
		dispatch({"type": "away_resume", "now": _wall_clock(), "rate": 0.0}, false)
		return
	_begin_away_settling("resume", 0.0)

## kind "resume" closes the open interval; "credit" credits `seconds` at once
## (a long frame gap, the DEV Away cheats).
func _begin_away_settling(kind: String, seconds: float) -> void:
	if not away_settling.is_empty(): return
	away_settling = {"job": session.settle_begin(), "kind": kind, "seconds": seconds}
	_work_away_settling()

func _work_away_settling() -> void:
	if away_settling.is_empty() or save_blocked: return
	var job: Dictionary = away_settling.job
	if not session.settle_work(job, float(Away.definition().settle_budget_ms)): return
	var settling := away_settling
	away_settling = {}
	var request := {"rate": job.rate, "ms": job.ms, "wall_ms": job.wall_ms, "base": job.base}
	if settling.kind == "resume":
		request.merge({"type": "away_resume", "now": _wall_clock()})
	else:
		request.merge({"type": "away_credit", "seconds": float(settling.seconds)})
	var result := dispatch(request, false)
	_present_away(int(result.get("amount", 0)))
	if cheat_menu != null: cheat_menu.refresh()

## DEV · Away report: the last credit, how it was worked out, and the Check.
func _away_report_text() -> String:
	if not away_settling.is_empty(): return "DEV · Away report: settling…"
	var report: Dictionary = session.away_report if session != null else {}
	if report.is_empty(): return "DEV · Away report: no credit yet"
	var text := "DEV · Away report: +$%d = $%.1f/min × %.1f min · settle %d ms (%d ms wall)" % [int(report.amount), float(report.rate), float(report.minutes), int(report.ms), int(report.wall_ms)]
	if not away_check.is_empty(): text += " · checking %d%%" % int(100.0 * float(away_check.job.done_steps) / maxf(1.0, float(away_check.job.warm_steps + away_check.job.measure_steps)))
	elif report.get("check") is Dictionary:
		var check: Dictionary = report.check
		text += " · full sim $%d (%+.1f%%, %d ms)" % [int(check.amount), 100.0 * (float(report.amount) - float(check.amount)) / maxf(1.0, float(check.amount)), int(check.ms)]
	return text

## DEV · Away report's Check: replays the credited time away at the normal step
## on a copy of the rooms as they were credited, and shows the true sales.
func _start_away_check() -> void:
	var report: Dictionary = session.away_report
	if report.is_empty() or not away_check.is_empty() or not report.has("base"): return
	var job := session.settle_begin({"from": report.base, "step": 0.0, "minutes": float(report.minutes), "measure": float(report.minutes)})
	away_check = {"job": job, "report": report}

func _work_away_check() -> void:
	if away_check.is_empty(): return
	var job: Dictionary = away_check.job
	if not session.settle_work(job, 12.0): return
	away_check.report.check = {"amount": int(job.cash), "ms": job.ms}
	away_check = {}
	if cheat_menu != null: cheat_menu.refresh()

## Each scene has its own music; a dive has one track for the route and one for the creature.
func _music_scene() -> String:
	if expedition_ui != null and expedition_ui.visible: return expedition_ui.music_scene()
	if workshop_ui != null and workshop_ui.visible: return "workshop"
	return "restaurant"

## A full-screen scene (Workshop room, expedition) hides the restaurant.
func _restaurant_covered() -> bool:
	return (workshop_ui != null and workshop_ui.visible) or (expedition_ui != null and expedition_ui.visible) or (kitchen_ui != null and kitchen_ui.visible)

func _wall_clock() -> float:
	return frozen_clock if frozen_clock >= 0.0 else Time.get_unix_time_from_system()

## The cue appears first; the balance rolls up a beat later on its odometer.
func _present_away(amount: int) -> void:
	if amount <= 0: return
	away_notice.reduced_motion = world.reduced_motion
	away_notice.present(amount)
	if world.reduced_motion:
		_refresh();return
	wallet_pending += amount
	get_tree().create_timer(0.55).timeout.connect(func():
		wallet_pending = maxi(0, wallet_pending - amount)
		audio.play_cue("coin")
		_refresh())

func _unhandled_key_input(event: InputEvent) -> void:
	if workshop_ui != null and workshop_ui.visible: return
	if tea_ui != null and tea_ui.visible:
		if event.is_action_pressed("ui_cancel"): tea_ui.cancel();get_viewport().set_input_as_handled()
		return
	if expedition_ui != null and expedition_ui.visible: return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		var direction: Vector2 = {KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}[event.keycode]
		_pan(-direction*world.cell);get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and _painting_floor():
		_floor_select("");get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and session != null and _selected_object().get("kind") == "customer":
		_cancel_gesture()
		_editor_command({"type": "editor_select", "id": null})
		get_viewport().set_input_as_handled()

static func _valid_saved_session(data: Dictionary) -> bool:
	return Session.new().restore(data)

func _clamp_camera() -> void:
	if world == null or world.cell <= 0 or world.state.is_empty(): return
	var camera: Dictionary = world.state.camera
	var x := clampf(float(camera.x),0,maxf(0,float(world.state.floor.world_columns)-world.portrait.size.x/world.cell))
	var y := clampf(float(camera.y),0,maxf(0,float(world.state.floor.rows)-(minf(world.portrait.end.y,editor_ui.occlusion_top())-world.floor_origin.y)/world.cell if world.state.mode=="edit" and world.state.editor.layer=="floor" else float(world.state.floor.rows)-(world.portrait.size.y-world.sky_height)/world.cell))
	if not is_equal_approx(x,float(camera.x)) or not is_equal_approx(y,float(camera.y)):
		session.command({"type":"set_camera","x":x,"y":y});world.state = session.snapshot()

func _show_notice(message: String) -> void:
	notice_toast.text = message
	notice_toast.accessibility_name = message
	notice_toast_seconds = 3.2
	notice_toast.show()
	_layout_notice(world.hud_area())

## The shore Workshop and the submarine (#97): the grid screen offers them once unlocked.
func _open_landmark(destination: String) -> void:
	if save_blocked or backgrounded: return
	_open_dock(destination)

func _open_dock(destination: String) -> void:
	_cancel_gesture()
	if destination == "Workshop": _enter_workshop();return
	var charge := ExpeditionBook.charge(session._state, Time.get_unix_time_from_system())
	var pending: Dictionary = session.snapshot().expedition
	if pending.run != null or pending.result != null: expedition_ui.resume_suspended(session.snapshot());return
	if not charge.ready:
		var seconds := int(ceil(float(charge.remaining)))
		_show_notice("Charging · ready in %d:%02d" % [seconds / 60, seconds % 60]);return
	transition.play(_landmark_point("Submarine"), func(): expedition_ui.open_prep(session.snapshot()), func(): return expedition_ui.get_global_rect().get_center())

## Screen point of the submarine or the Workshop on the shore (the iris closes or reopens on it).
func _landmark_point(destination: String) -> Vector2:
	if not grid_screen.visible: return get_viewport_rect().size * 0.5
	return grid_screen.plot_point("workshop" if destination == "Workshop" else "sub")

func _enter_workshop() -> void:
	if workshop_ui.visible or transition.busy: return
	audio.play_cue("click")
	transition.play(_landmark_point("Workshop"), func():
		workshop_ui.interaction_blocked = save_blocked or backgrounded
		workshop_ui.reduced_motion = world.reduced_motion
		workshop_ui.open(session.snapshot())
		_refresh(), func(): return workshop_ui.hero.get_global_rect().get_center() - get_global_rect().position)

func _leave_workshop(from: Vector2) -> void:
	if not workshop_ui.visible or transition.busy: return
	transition.play(from, func():
		# Leaving acknowledges the NEW tags.
		dispatch({"type": "workshop_seen"})
		workshop_ui.hide()
		_refresh()
		world.grab_focus(), func(): return _landmark_point("Workshop"))

func _workshop_upgrade(request: Dictionary) -> void:
	if save_blocked or backgrounded or not workshop_ui.visible: return
	var result := dispatch(request)
	_refresh()
	if result.get("ok", false) and result.get("changed", false):
		audio.play_cue("click")
		workshop_ui.upgraded(result)

func _return_from_expedition() -> void:
	# The dive returns to the grid with the submarine selected (#97).
	if grid_screen.visible: grid_screen.select_key("sub")
	session.command({"type": "set_camera", "x": 0.0, "y": 0.0})
	_clamp_camera();_refresh();world.grab_focus()
	_resume_restaurant()

func _make_recovery() -> void:
	recovery = Panel.new()
	recovery.accessibility_name = "Saved restaurant needs attention"
	# Startup recovery is created before the first world layout. Use the same
	# positive base scale as new buttons; _layout calibrates it before drawing.
	recovery.add_theme_stylebox_override("panel", skin.style("container-modal"))
	add_child(recovery)
	recovery_title = Label.new()
	recovery_title.text = "Your edit needs saving" if pending_edit_save else "Saved restaurant\nneeds attention"
	recovery_title.add_theme_font_override("font", display_font)
	recovery_title.add_theme_color_override("font_color", INK)
	recovery.add_child(recovery_title)
	recovery_message = Label.new()
	# Establish wrap width before assigning long text. A zero-width Label can
	# cache a many-line minimum and retain that inflated height after layout.
	recovery_message.size = Vector2(588, 300)
	recovery_message.add_theme_font_override("font", body_font)
	recovery_message.add_theme_font_size_override("font_size", 36)
	recovery_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recovery_message.text = "Your changes are still here. Storage could not be updated. Retry to save this arrangement. Closing keeps the last successfully saved restaurant." if pending_edit_save else "Your restaurant could not be opened. Your save files have been kept. You can try opening them again, or start a new game."
	recovery_message.add_theme_color_override("font_color", INK)
	recovery.add_child(recovery_message)
	recovery_retry = make_button("Retry", "retry")
	recovery_close = make_button("Close", "close")
	recovery_retry.set_meta("skin_role", "control-green")
	recovery_retry.set_meta("skin_unit", -1.0)
	for kind in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		recovery_retry.add_theme_color_override(kind, CREAM)
	recovery_retry.reparent(recovery)
	recovery_close.reparent(recovery)
	recovery_retry.pressed.connect(_retry_restore)
	recovery_close.pressed.connect(func(): get_tree().quit())
	# A save that will not open must not leave Close as the only way out.
	recovery_fresh = make_button("Start a new game", "remove")
	recovery_fresh.accessibility_name = "Erase saved data and start a new game"
	recovery_fresh.reparent(recovery)
	recovery_fresh.visible = not pending_edit_save
	recovery_fresh.pressed.connect(func():
		if _clear_armed: start_fresh()
		else:
			_clear_armed = true
			recovery_fresh.text = "Tap again to erase saves")

## Erases every save file and starts a new game. The real app reloads its scene
## so no screen keeps old state; tests that host the game in place get a new
## session instead.
func start_fresh() -> void:
	_clear_armed = false
	save_blocked = true
	if not store.clear_session():
		save_error = store.last_error
		return
	if get_tree().current_scene == self:
		get_tree().reload_current_scene()
		return
	session = Session.new_session(int(Time.get_unix_time_from_system()) % 2147483647)
	save_blocked = false
	save_error = ""
	pending_edit_save = false
	audio.set_muted(false)
	if recovery != null:
		recovery.queue_free()
		recovery = null
	_refresh()
	_layout()
	save_now()

func _retry_restore() -> void:
	if pending_edit_save:
		save_blocked = false
		if not save_now():
			save_blocked = true
			return
		pending_edit_save = false
		audio.set_muted(false)
		recovery.queue_free()
		recovery = null
		_refresh()
		return
	var saved: Dictionary = store.load_session(_valid_saved_session)
	if saved.is_empty() and not store.last_error.is_empty():
		return
	if not saved.is_empty() and not session.restore(saved):
		return
	save_blocked = false
	save_error = ""
	audio.set_muted(false)
	recovery.queue_free()
	recovery = null
	_refresh()
	save_now()

func _start_dish_flight(event: Dictionary, scene: Dictionary) -> void:
	var age := maxf(0,float(scene.elapsed)-float(event.get("taken_at",scene.elapsed)))
	if age >= world.DISH_FLIGHT_SECONDS: return
	if not scene.customers.any(func(guest): return guest.id == event.customer_id and guest.phase == "eating" and guest.meal_dish is Dictionary and guest.meal_dish.id == event.dish_id): return
	var source := world.dish_base(event.source_belt)
	var camera: Dictionary = world.state.camera
	var source_grid := (source-world.floor_origin)/world.cell+Vector2(float(camera.x),float(camera.y))
	world.dish_flights.append({"customer_id":event.customer_id,"dish_id":event.dish_id,"recipe_id":event.recipe_id,"source_grid":source_grid,"started":world.time-age})

func _painting_floor() -> bool:
	return world != null and world.state.get("mode")=="edit" and world.state.get("editor",{}).get("layer")=="floor" and not str(world.state.get("editor",{}).get("floor_brush","")).is_empty()

func _floor_select(id: String) -> void:
	if save_blocked: return
	var focused:=get_viewport().gui_get_focus_owner()
	var restore_focus:bool=focused is Button and focused in editor_ui.cards
	_cancel_gesture()
	var result := dispatch({"type":"floor_select","style_id":id})
	if result.get("ok",false):
		armed_item.clear();editor_ui.active_item=id
	_refresh()
	if restore_focus and id!="":
		for card in editor_ui.cards:
			if card.get_meta("entry").id==id:card.call_deferred("grab_focus");break

func _paint_floor_segment(start: Vector2, finish: Vector2) -> void:
	if save_blocked or not _painting_floor(): return
	var scene:Dictionary=session.snapshot()
	var data:Dictionary=scene.floor
	var camera:Vector2=Vector2(float(scene.camera.x),float(scene.camera.y))
	var cells: Array=[]
	var seen: Dictionary={}
	var first:=(_world_position(start)-world.floor_origin)/world.cell+camera
	var last:=(_world_position(finish)-world.floor_origin)/world.cell+camera
	for t:float in BuildPalette.stroke_samples(first,last):
		var at:=start.lerp(finish,t)
		if not _floor_drop(at):continue
		var local:=(_world_position(at)-world.floor_origin)/world.cell+camera
		var coordinate:=Vector2i(floori(local.x),floori(local.y))
		if coordinate.x<0 or coordinate.x>=int(data.columns) or coordinate.y<int(data.get("backdrop_rows",0)) or coordinate.y>=data.rows:continue
		if not seen.has(coordinate):
			seen[coordinate]=true;cells.append({"x":coordinate.x,"y":coordinate.y})
	if cells.is_empty():return
	var result:=dispatch({"type":"floor_paint","cells":cells},false)
	_refresh()

func _refresh_floor_ui() -> void:
	if floor_ui==null:return
	var camera_limits:=Vector2(maxf(0,float(world.state.floor.world_columns)-world.portrait.size.x/world.cell),maxf(0,float(world.state.floor.rows)-(editor_ui.occlusion_top()-world.floor_origin.y)/world.cell))
	var blocked:=save_blocked or backgrounded
	floor_ui.refresh(world.state,world.hud_area(),editor_ui.tray.get_global_rect(),editor_ui.occlusion_top(),camera_limits,blocked)

func _layout_notice(area:Rect2) -> void:
	if notice_toast == null:return
	var toast_unit := area.size.x/390.0
	notice_toast.position = area.position+Vector2(area.size.x*.07,80*toast_unit)
	notice_toast.size = Vector2(area.size.x*.86,64*toast_unit)
	notice_toast.add_theme_font_size_override("font_size",maxi(1,int(13*toast_unit)))
	var toast_style = preload("res://scripts/maple_popup_skin.gd").flat(Color("fff4dc"),15*toast_unit)
	toast_style.shadow_color = Color("bc905d");toast_style.shadow_offset = Vector2(0,3)*toast_unit
	for side in [SIDE_LEFT,SIDE_RIGHT]: toast_style.set_content_margin(side,16*toast_unit)
	for side in [SIDE_TOP,SIDE_BOTTOM]: toast_style.set_content_margin(side,12*toast_unit)
	notice_toast.add_theme_stylebox_override("normal",toast_style)


# ---------------------------------------------------------------- tips (#61)

func _shown_coins() -> int:
	return maxi(0, int(world.state.get("coins", 0)) - wallet_pending)

func _on_cash_landed(amount: int) -> void:
	wallet_pending = maxi(0, wallet_pending - amount)
	audio.play_cue("coin")
	_refresh()

## Cash credited in the saved state flies from a world point to the counter.
func _fly_cash(world_point: Vector2, amount: int, notes: int) -> void:
	if amount <= 0: return
	if world.reduced_motion:
		_refresh()
		return
	wallet_pending += amount
	var from: Vector2 = get_global_transform().affine_inverse() * world.get_global_transform() * world_point
	cash_flights.launch(from, amount, notes, world.cell * 0.4)

func _tip_tap(target: Dictionary) -> void:
	match target.get("kind"):
		"cash":
			var result := dispatch({"type": "collect_cash", "x": target.x, "y": target.y})
			if not result.get("ok", false): return
			for pile in result.piles:
				_fly_cash(world.cell_base(float(pile.x), float(pile.y)) - Vector2(0, world.cell * 0.1), int(pile.amount), 1 + Tips.tier(int(pile.amount)) * 2)
			world.tip_effects.append({"kind": "gain", "x": target.x, "y": target.y, "amount": int(result.amount), "start": world.time})
		"jar":
			var result := dispatch({"type": "collect_jar"})
			if not result.get("ok", false): return
			_fly_cash(world.cell_base(float(result.x), float(result.y)) - Vector2(0, world.cell * 0.8), int(result.amount), mini(6, 2 + int(result.amount) / 40))
			world.tip_effects.append({"kind": "gain", "x": result.x, "y": result.y, "amount": int(result.amount), "lift": 1.6, "start": world.time})
			world.tip_effects.append({"kind": "jar_bounce", "start": world.time})
		"tea":
			# Tapping the bubble dismisses it and opens the pour; the restaurant keeps running.
			var opened := dispatch({"type": "tea_pour_open", "customer_id": target.customer_id})
			if opened.get("ok", false):
				var guest: Dictionary = {}
				for customer in session.snapshot().customers:
					if customer.id == target.customer_id: guest = customer
				_cancel_gesture()
				tea_ui.open(str(target.customer_id), str(opened.cup), GUEST_NAMES[clampi(int(guest.get("appearance", 0)), 0, GUEST_NAMES.size() - 1)])
				tea_ui.layout(world.hud_area())
				audio.play_cue("click")
	_refresh()

func _tea_finished(id: String, grade: Dictionary) -> void:
	dispatch({"type": "tea_pour_finish", "customer_id": id, "grade": grade.id, "fill": grade.fill})
	audio.set_pour(0.0)
	audio.play_cue({"ideal": "tea_ideal", "good": "tea_good", "overflow": "tea_splash"}.get(grade.id, "tea_soft"))
	_refresh()

func _present_tip_event(event: Dictionary) -> void:
	TipArt.expire(world)
	match event.type:
		"tip":
			var from := {"x": float(event.from_x), "y": float(event.from_y)}
			match event.destination:
				"floor":
					world.tip_effects.append({"kind": "toss", "from": from, "to": {"x": event.x, "y": event.y}, "tier": Tips.tier(int(event.amount)), "start": world.time})
				"jar":
					# Flights started together are staggered; their popups merge.
					var delay := 0.12 * world.tip_effects.filter(func(e): return e.kind == "jar_flight" and TipArt.effect_age(world, e) < 0.0).size()
					world.tip_effects.append({"kind": "jar_flight", "from": from, "to": {"x": event.x, "y": event.y}, "tier": Tips.tier(int(event.accepted)), "start": world.time, "delay": delay})
					world.tip_effects.append({"kind": "jar_bounce", "start": world.time, "delay": delay + TipArt.JAR_FLIGHT_SECONDS})
					var merged := false
					for effect in world.tip_effects:
						if effect.kind == "gain" and effect.get("jar", false) and TipArt.effect_age(world, effect) < 0.3:
							effect.amount = int(effect.amount) + int(event.accepted)
							merged = true
					if not merged:
						world.tip_effects.append({"kind": "gain", "jar": true, "x": event.x, "y": event.y, "amount": int(event.accepted), "lift": 1.6, "start": world.time, "delay": delay + TipArt.JAR_FLIGHT_SECONDS})
					world.tip_effects.append({"kind": "hint", "start": world.time})
				"lost":
					world.tip_effects.append({"kind": "lost", "x": from.x, "y": from.y, "start": world.time})


# ---------------------------------------------------------------- Belt tab (room belts, 2026-12-24)
## The active head stays on what still exists: a tile taken up elsewhere drops it.
func _settle_belt_head() -> void:
	var line: Dictionary = world.belt_line() if world.belt_building() else {}
	if line.is_empty(): belt_head = null
	elif belt_head is String and not line.belts.has(belt_head): belt_head = null
	world.belt_head = belt_head
	editor_ui.set_belt_tools(belt_head is String, belt_head != null)

func _select_belt(head: Variant) -> void:
	belt_head = head
	_refresh()

## One tap on the room in the Belt tab, in the room view's coordinates: the kitchen's rules.
func belt_tap(p: Vector2) -> void:
	var hatch: int = world.belt_connector_at(p)
	var line: Dictionary = world.belt_line()
	var g: Dictionary = world.belt_ghost_at(p, hatch)
	if not g.is_empty():
		var result := _editor_command({"type": "editor_belt_draw", "from": g.head, "to": g.to})
		if not result.get("ok", false):
			editor_ui.say(str(result.get("why", "Belt can't go there")), true)
			return
		if g.kind == "build": _select_belt(g.to)
		else:
			_select_belt(null)
			editor_ui.say("Joined" if g.kind == "joint" else "Runs into the outlet", false)
		return
	if hatch >= 0:
		if Kitchen.connector(line, hatch).kind == "in": _select_belt(null if belt_head is int and int(belt_head) == hatch else hatch)
		else: editor_ui.say("Tap Done to pipe this outlet", false)
		return
	var piece: String = world.belt_at(p)
	if piece != "":
		_select_belt(null if belt_head is String and belt_head == piece else piece)
		return
	# A piece on the tapped floor: say why belt cannot go there.
	var tile: Array = world.belt_tiles_at(p)
	if not tile.is_empty():
		var why: String = session.belt_blocked(str(tile[-1]))
		if why != "":
			editor_ui.say(why, true)
			return
	_select_belt(null)

func _belt_tool(tool: String) -> Dictionary:
	if not belt_head is String: return {"ok": false, "reason": "no_belt"}
	var head: String = belt_head
	var result := {"ok": false}
	if tool == "remove":
		var back: Variant = Kitchen.feeder_of(world.belt_line(), head)
		result = dispatch({"type": "editor_belt_erase", "tile": head})
		if result.get("ok", false): belt_head = back
	if result.get("ok", false): audio.play_cue("click")
	_refresh()
	return result
