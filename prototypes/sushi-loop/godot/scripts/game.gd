extends Control

const FloorPresentation = preload("res://scripts/floor_presentation.gd")
const FloorBook = preload("res://scripts/floor_book.gd")
## Room grid (#86): a plain stand-in screen until the real home screen (#88).
const GridScreen = preload("res://scripts/grid/grid_screen.gd")
const UiPlayground = preload("res://scripts/ui/ui_playground.gd")
const Cheats = preload("res://scripts/cheats.gd")
const CheatMenu = preload("res://scripts/cheat_menu.gd")
const GridRules = preload("res://scripts/grid/grid.gd")
var grid_screen: GridScreen
## ‹ Pier: in a guest room, back to the grid (#88).
var pier_button: UiHud
## The guest-room game's HUD in the shared kit (#88): the cash pill, Edit and the Editing cue.
## The legacy capsules above stay for the pre-#89 restaurant galleries.
var cash_pill: UiHud
var edit_pill: UiHud
var editing_pill: UiHud
var _hud_unit := 0.0
## Every shared widget (scripts/ui/), from DEV · UI playground or --ui-playground.
var ui_playground: UiPlayground
## Floating DEV menu, present only with the cheat flag on. Screens register providers.
var cheat_menu: CheatMenu
var floor_ui: FloorPresentation
var show_floor_gallery := false
const RecipePicker = preload("res://scripts/recipe_picker.gd")
var recipe_ui: RecipePicker
const StaffPresentation = preload("res://scripts/staff_presentation.gd")
var staff_ui: StaffPresentation
const ShopPresentation = preload("res://scripts/shop_presentation.gd")
var shop_ui: ShopPresentation
var show_shop_gallery := false
var pending_shop_receipt: Dictionary = {}

const Session = preload("res://scripts/session.gd")
const Persistence = preload("res://scripts/save_store.gd")
const RestaurantView = preload("res://scripts/restaurant_view.gd")
const Audio = preload("res://scripts/audio.gd")
const Typography = preload("res://scripts/typography.gd")
const EditorPresentation = preload("res://scripts/wood_editor_presentation.gd")
const UISkin = preload("res://scripts/ui_skin.gd")
const PerformanceOverlay = preload("res://scripts/performance_overlay.gd")
const ScreenLayout = preload("res://scripts/screen_layout.gd")
const Expansion = preload("res://scripts/expansion_book.gd")
const ClearancePresentation = preload("res://scripts/clearance_presentation.gd")
const ExpeditionPresentation = preload("res://scripts/expedition/expedition_presentation.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
const WorkshopPresentation = preload("res://scripts/workshop_presentation.gd")
const SceneTransition = preload("res://scripts/scene_transition.gd")
var workshop_ui: WorkshopPresentation
var transition: SceneTransition
var show_workshop_gallery := false
const Odometer = preload("res://scripts/odometer.gd")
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
## #61: the counter rolls instead of jumping, and collected cash flies to it.
var odometer: Odometer
var cash_flights: CashFlights
## Wallet money still flying to the counter; the counter shows it on landing.
var wallet_pending := 0
var tap_tip: Dictionary = {}
## #29: the while-away cue under the balance, and the new-stock dot on Edit/Shop.
var away_notice: AwayNotice
var edit_dot: UiDot
var shop_dot: UiDot
## Wall clock for time away; tests freeze it (>= 0) so background/resume adds no time.
static var frozen_clock := -1.0
var expedition_ui: ExpeditionPresentation
var show_expedition_gallery := false
var clearance_ui: ClearancePresentation
var clearance_toast: Label
var clearance_toast_seconds := 0.0
var floor_unlock_notice := false
var show_clearance_gallery := false
var show_exhibition_gallery := false
var dock_unlock_pending := false
var clearance_targets: Dictionary = {}
const INK := Color("233d58")
const CREAM := Color("fff3db")
var session: Session
var store: Persistence
var world: RestaurantView
var world_clip: Control
var audio: Audio
var show_gallery := false
var show_editor_gallery := false
var show_staff_gallery := false
var show_chef_gallery := false
var editor_ui: EditorPresentation
var pointer_start := Vector2.ZERO
var gesture_kind := ""
var gesture_dragged := false
var gesture_object := ""
var gesture_item: Dictionary = {}
var armed_item: Dictionary = {}
var gesture_cell := Vector2i.ZERO
var tap_object := ""
var gesture_grab_offset := Vector2.ZERO # Pointer offset from the object's ground root, in tiles.
var gesture_started_in_tray := false
const LONG_PRESS_SECONDS := 0.4
const DRAG_SLOP_PIXELS := 10.0
const PICKUP_LIFT_PIXELS := 12.0
var long_press_candidate: Dictionary = {}
var long_press_elapsed := 0.0
var gesture_lifted := false
var previous_selection := ""
var selection_tween: Tween
var simulation_enabled := true
## A settling run (#87) worked a budget each frame while the rooms stay frozen:
## {job, kind: "resume" | "credit", seconds}. Empty when none is running.
var away_settling: Dictionary = {}
## The DEV Away report's Check: the full simulation at the normal step, a budget a frame.
var away_check: Dictionary = {}
var money: Label
var editing_cue: Label
var coin: TextureRect
var coin_panel: Panel
var editing_panel: Panel
var editing_icon: TextureRect
var shop: Button
var edit: Button
var gallery_buttons: Array[Button] = []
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
	show_floor_gallery = "--floor-gallery" in OS.get_cmdline_user_args()
	show_shop_gallery = "--shop-gallery" in OS.get_cmdline_user_args()
	show_workshop_gallery = "--workshop-gallery" in OS.get_cmdline_user_args()
	show_exhibition_gallery = "--exhibition-gallery" in OS.get_cmdline_user_args()
	show_expedition_gallery = "--expedition-gallery" in OS.get_cmdline_user_args()
	show_clearance_gallery = show_exhibition_gallery or "--clearance-gallery" in OS.get_cmdline_user_args()
	show_staff_gallery="--staff-gallery" in OS.get_cmdline_user_args()
	show_chef_gallery="--chef-gallery" in OS.get_cmdline_user_args()
	show_gallery = show_gallery or "--gallery" in OS.get_cmdline_user_args() or show_staff_gallery or show_chef_gallery or show_shop_gallery or show_clearance_gallery or show_expedition_gallery or show_workshop_gallery
	show_editor_gallery = show_editor_gallery or show_floor_gallery or "--editor-gallery" in OS.get_cmdline_user_args()
	store = Persistence.new()
	# A new game is one guest room (#89); galleries keep the legacy restaurant.
	session = Session.new_room_session(int(Time.get_unix_time_from_system()) % 2147483647) if not show_gallery and not show_editor_gallery else Session.new_session(int(Time.get_unix_time_from_system()) % 2147483647)
	if not show_gallery and not show_editor_gallery:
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
	audio.set_muted(show_gallery or show_editor_gallery or save_blocked)
	add_child(audio)
	world = RestaurantView.new()
	world.focus_mode = Control.FOCUS_ALL;world.accessibility_name = "Pan restaurant"
	world.show_gallery = show_gallery and not show_clearance_gallery
	world_clip = Control.new()
	world_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_clip.clip_contents = true
	add_child(world_clip)
	world_clip.add_child(world)
	world.state = session.snapshot()
	coin_panel = Panel.new()
	coin_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin_panel)
	editing_panel = Panel.new()
	editing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(editing_panel)
	coin = TextureRect.new()
	coin.texture = UISkin.cash_icon()
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin)
	money = Label.new()
	money.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	money.add_theme_font_override("font", body_font)
	money.add_theme_color_override("font_color", INK)
	money.add_theme_constant_override("shadow_offset_x", 0)
	money.add_theme_constant_override("shadow_offset_y", 0)
	money.accessibility_name = "Coins"
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(money)
	# The label keeps layout, compact captions and accessibility; the odometer
	# draws the visible digits over it.
	money.self_modulate = Color(1, 1, 1, 0)
	odometer = Odometer.new(money)
	add_child(odometer)
	cash_flights = CashFlights.new()
	cash_flights.icon = UISkin.cash_icon()
	cash_flights.landed.connect(_on_cash_landed)
	add_child(cash_flights)
	away_notice = AwayNotice.new(UISkin.cash_icon(), body_font)
	away_notice.hold_seconds = float(Away.definition().notice_seconds)
	add_child(away_notice)
	editing_cue = Label.new()
	editing_cue.text = "Editing"
	editing_cue.add_theme_font_override("font", body_font)
	editing_cue.add_theme_color_override("font_color", INK)
	editing_cue.accessibility_name = "Editing restaurant"
	editing_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(editing_cue)
	editing_icon = TextureRect.new()
	editing_icon.texture = skin.icon_ink("edit")
	editing_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	editing_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	editing_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(editing_icon)
	shop = make_button("Shop", "shop", true)
	edit = make_button("Edit", "edit", false)
	edit_dot = UiDot.new(); edit.add_child(edit_dot)
	editor_ui = EditorPresentation.new()
	add_child(editor_ui)
	shop_dot = UiDot.new(); editor_ui.shop.add_child(shop_dot)
	editor_ui.command_requested.connect(_editor_command)
	editor_ui.item_pointer.connect(_inventory_pointer)
	editor_ui.item_armed.connect(_arm_item)
	editor_ui.belt_pointer.connect(_belt_pointer)
	editor_ui.recipes_requested.connect(_open_recipes)
	editor_ui.applicants_requested.connect(func():staff_ui.open_applicants())
	staff_ui = StaffPresentation.new()
	add_child(staff_ui)
	staff_ui.command_requested.connect(_staff_command)
	recipe_ui = RecipePicker.new()
	add_child(recipe_ui)
	recipe_ui.inspected.connect(_inspect_recipe)
	recipe_ui.prepared.connect(_prepare_recipe)
	recipe_ui.management_requested.connect(_manage_chef)
	recipe_ui.placement_requested.connect(_place_managed_chef)
	recipe_ui.closed.connect(_restore_chef_focus)
	shop_ui = ShopPresentation.new()
	add_child(shop_ui)
	shop_ui.purchase_requested.connect(_shop_purchase)
	shop_ui.closed.connect(_shop_closed)
	clearance_ui = ClearancePresentation.new();add_child(clearance_ui)
	clearance_ui.confirmed.connect(_confirm_clearance)
	clearance_ui.reveal_confirmed.connect(_confirm_reveal)
	clearance_ui.unlock_go_requested.connect(_enter_unlocked_submarine)
	clearance_ui.closed.connect(func():
		world.clearance_selected = "";_refresh()
		if get_viewport().gui_get_focus_owner() == null: world.grab_focus())
	clearance_toast = Label.new();clearance_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clearance_toast.add_theme_font_override("font",body_font);clearance_toast.add_theme_color_override("font_color",Color("765033"))
	clearance_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;clearance_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clearance_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;clearance_toast.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(clearance_toast);clearance_toast.hide()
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
	expedition_ui = ExpeditionPresentation.new(); add_child(expedition_ui)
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
	staff_ui.tray_source=editor_ui
	staff_ui.recipe_overlay=recipe_ui
	edit.pressed.connect(func(): _editor_command({"type": "set_mode", "mode": "edit"}))
	if show_editor_gallery:
		session.command({"type": "set_mode", "mode": "edit"})
		session.command({"type": "editor_layer", "layer": "layout"})
	if show_gallery:
		edit.hide()
		for mode in ["Normal", "Pressed", "Disabled"]:
			var button := make_button(mode, "shop", mode == "Disabled")
			if mode == "Pressed":
				button.toggle_mode = true
				button.button_pressed = true
			gallery_buttons.append(button)
	if show_staff_gallery:
		session=Session.new_session(81,{"starting_coins":1000})
		for button in gallery_buttons:button.hide()
	if save_blocked:
		_make_recovery()
	performance_overlay = PerformanceOverlay.new()
	add_child(performance_overlay)
	_make_cheat_menu()
	resized.connect(_layout)
	_layout()
	_refresh()
	if show_floor_gallery:
		var fixture:Dictionary=session.save_data()
		fixture.state.floor_styles.owned=FloorBook.definition().styles.map(func(entry):return entry.id)
		fixture.state.floor_styles.purchase_sequence=fixture.state.floor_styles.owned.size()-1
		session.restore(fixture)
		session.command({"type":"editor_layer","layer":"floor"});_refresh()
	if show_staff_gallery:staff_ui.open_applicants()
	if show_chef_gallery:
		for button in gallery_buttons:button.hide()
		session=Session.new_session(81,{"starting_coins":1240});_refresh();_open_recipes(str(session.snapshot().objects.filter(func(c):return c.kind=="chef")[0].id));recipe_ui.switch_tab("manage",false)
	if show_shop_gallery:
		for button in gallery_buttons: button.hide()
		session = Session.new_session(18,{"starting_coins":1240})
		session.command({"type":"set_mode","mode":"edit"})
		_refresh();_open_shop()
	if show_clearance_gallery:
		for button in gallery_buttons: button.hide()
		session = Session.new_session(19,{"starting_coins":640});clearance_ui.gallery = true
		if show_exhibition_gallery:
			session = Session.new_session(19,{"starting_coins":10000})
			for identity in ["armchair-west","dock-access","trash-8-5","trash-9-4","trash-10-6","trash-10-8","trash-10-9"]: session.command({"type":"clear_trash","id":identity})
			session.command({"type":"reveal_dock"});session.command({"type":"set_camera","x":4,"y":0})
			_refresh();_layout();clearance_ui.open_unlock(session.snapshot())
		else: _refresh();_layout();_open_clearance("dock-access")
	if show_workshop_gallery:
		# Shared Workshop presentation (#28): the same native room and cards as
		# gameplay, on a revealed dock with banked salvage and mixed levels.
		for button in gallery_buttons: button.hide()
		session = Session.new_session(28, {"starting_coins": 9180})
		for identity in ["armchair-west","dock-access","trash-8-5","trash-9-4","trash-10-6","trash-10-8","trash-10-9"]: session.command({"type":"clear_trash","id":identity})
		session.command({"type":"reveal_dock"});session.command({"type":"set_camera","x":4,"y":0})
		session._state.expedition.salvage = 2000
		for id in ["hull", "hull", "hull", "harpoon", "harpoon", "collector", "collector", "collector", "shield", "shield"]:
			session.command({"type": "workshop_upgrade", "id": id, "token": "gallery-%s-%d" % [id, session.snapshot().workshop.tracks.filter(func(t): return t.id == id)[0].level]})
		session._state.expedition.salvage = 420
		_refresh();_layout()
		workshop_ui.gallery = true
		workshop_ui.open(session.snapshot())
	if show_expedition_gallery:
		# Shared expedition presentation: a travelling run reopened behind Paused.
		for button in gallery_buttons: button.hide()
		session = Session.new_session(21)
		session.command({"type": "expedition_start", "now": 0.0, "seed": 21})
		for step in range(80): session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})
		_gallery_feature()
		_layout()
	if not show_gallery and not show_editor_gallery or show_expedition_gallery:
		var opening: Dictionary = session.snapshot()
		if opening.expedition.run != null or opening.expedition.result != null: expedition_ui.resume_suspended(opening)
		var result = opening.expedition.result
		if show_expedition_gallery and result is Dictionary and result.get("creature") is Dictionary and result.creature.get("first", false):
			expedition_ui.mode = "travel"; expedition_ui._open_award(result)
	if "--away-gallery" in OS.get_cmdline_user_args():
		# Shared while-away cue and new-stock dot over the starter restaurant.
		session = Session.new_session(29, {"starting_coins": 1240})
		session._state.shop.fresh = true
		away_notice.hold_seconds = 3600.0
		_refresh();_layout();away_notice.present(420)
	if not show_gallery and not show_editor_gallery:
		_resume_restaurant()
		save_now()

## The room grid is the home screen of a guest room game (#88); a legacy game reaches it
## from the cheat menu (or --grid at launch). It sits under the Workshop, the dive and the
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
	grid_screen.dock_requested.connect(func(destination: String):
		if not _room_game():
			grid_screen.hide(); world.visible = true
			_refresh()
		_open_landmark(destination))
	if ("--grid" in OS.get_cmdline_user_args() or _room_game()) and not show_gallery and not show_editor_gallery: _open_grid.call_deferred()
	pier_button = UiHud.new()
	pier_button.accessibility_name = "Back to the pier"
	pier_button.pressed.connect(_leave_room)
	pier_button.hide()
	add_child(pier_button)
	cash_pill = UiHud.new(); cash_pill.accessibility_name = "Cash"; cash_pill.hide(); add_child(cash_pill)
	edit_pill = UiHud.new(); edit_pill.accessibility_name = "Edit"; edit_pill.hide(); add_child(edit_pill)
	# A guest room has no Edit mode (#90): the pill shows and hides the build palette.
	edit_pill.pressed.connect(func(): audio.play_cue("click"); _editor_command({"type": "set_mode", "mode": "live" if _room_game() and world.state.get("mode", "live") == "edit" else "edit"}))
	editing_pill = UiHud.new(); editing_pill.accessibility_name = "Editing restaurant"; editing_pill.hide(); add_child(editing_pill)
	for pill in [cash_pill, edit_pill, editing_pill]: move_child(pill, pier_button.get_index())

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

## ‹ Pier or system Back in a room: back to the grid with that room still selected.
func _leave_room() -> void:
	if save_blocked or backgrounded or transition.busy or grid_screen.visible: return
	audio.play_cue("click")
	var key := session.open_room()
	transition.play(pier_button.get_global_rect().get_center(), func():
		_open_grid(key), func(): return grid_screen.plot_point(key))

## The guest-room game wears the shared kit HUD; galleries keep the legacy restaurant's.
func _kit_hud() -> bool:
	return cash_pill != null and _room_game() and not show_gallery and not show_editor_gallery

func _room_game() -> bool:
	return session != null and session._configuration.has("room")

func _toggle_grid() -> void:
	if grid_screen.visible: grid_screen.close_requested.emit()
	else: _open_grid()

func _open_grid(select := "") -> void:
	if save_blocked or backgrounded: return
	grid_screen.reduced_motion = world.reduced_motion
	grid_screen.open(session.snapshot(), select)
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
	if not Cheats.enabled() or show_gallery or show_editor_gallery: return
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
		if not _room_game() or grid_screen.visible: return []
		var room: Dictionary = world.state.get("room", {})
		return [
			{"section": "Room", "info": "Drops %d · notes %d of %d piles" % [int(room.get("drops", 0)), int(room.get("piles", 0)), int(room.get("piles_max", 6))]},
			{"section": "Room", "label": "DEV · Pipe plates in: %s" % ("on" if room.get("piped", false) else "off"), "keep_open": true, "action": func(): _grid_command({"type": "room_cheat_pipe"})},
			{"section": "Room", "label": "DEV · Fill notes", "action": func(): _grid_command({"type": "room_cheat_fill_notes"})},
			{"section": "Room", "label": "DEV · Fill room", "action": func(): _grid_command({"type": "room_cheat_fill"})},
		])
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

func _layout_hud(area: Rect2, unit: float) -> void:
	var top: float = area.position.y + (124 * unit if show_gallery and not show_clearance_gallery else 32 * unit)
	var left: float = area.position.x + 24 * unit
	if pier_button != null and _room_game():
		# ‹ Pier leads the room's HUD (#88), in kit px (a 390 px phone).
		var kit_unit := unit * 720.0 / 390.0
		pier_button.setup({"glyph": "back", "text": "Pier"}, kit_unit)
		pier_button.position = Vector2(area.position.x + 10.0 * kit_unit, top + 28 * unit - pier_button.size.y * 0.5)
		left = pier_button.position.x + pier_button.size.x + 6.0 * kit_unit
	coin_panel.position = Vector2(left, top)
	skin.apply_panel(coin_panel, "coin-panel", unit)
	coin_panel.size = Vector2(240, 100) * unit
	var coin_face := skin.face_rect("coin-panel", Rect2(coin_panel.position, coin_panel.size), unit)
	var coin_fit := UISkin.fit_rect(coin.texture.get_size(), Rect2(coin_face.position.x + 10 * unit, coin_face.get_center().y - 27 * unit, 54 * unit, 54 * unit))
	coin.position = coin_fit.position
	coin.size = coin_fit.size
	cash_flights.position = Vector2.ZERO
	cash_flights.size = size
	cash_flights.target = coin_fit.get_center()
	cash_flights.set_meta("unit", unit)
	var money_frame := Rect2(coin_face.position.x + 76 * unit, coin_face.position.y, coin_face.size.x - 90 * unit, coin_face.size.y)
	# A larger earned balance must stay inside its own capsule without covering
	# Editing or Live. Measure the actual typeface rather than counting digits.
	var balance_text := str(maxi(0, int(session.snapshot().get("coins", 0)) - wallet_pending))
	money.set_meta("full_balance", balance_text)
	money.text = balance_text
	money.accessibility_description = balance_text + " coins"
	var font_size := int(38 * unit)
	while font_size > maxi(8, int(20 * unit)) and body_font.get_string_size(money.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > money_frame.size.x:
		font_size -= 1
	if body_font.get_string_size(money.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > money_frame.size.x:
		# Preserve the full amount in the save and accessibility description;
		# extremely large earnings use a readable compact caption, not tiny text.
		var magnitude := mini(6, int((balance_text.length() - 1) / 3.0))
		var leading := balance_text.length() - magnitude * 3
		money.text = balance_text.substr(0, leading)
		var decimal := balance_text.substr(leading, 1)
		if not decimal.is_empty() and decimal != "0": money.text += "." + decimal
		money.text += ["", "K", "M", "B", "T", "Qa", "Qi"][magnitude]
	UISkin.layout_caption(money, money_frame, font_size)
	# The reserved earnings line under the balance, present even when empty.
	away_notice.place(Rect2(coin_panel.position + Vector2(18 * unit, coin_panel.size.y + 2 * unit), Vector2(320, 44) * unit), unit)
	editing_panel.position = Vector2(coin_panel.position.x + 256 * unit, top)
	skin.apply_panel(editing_panel, "control-wood", unit)
	editing_panel.size = Vector2(190, 100) * unit
	var editing_face := skin.face_rect("control-wood", Rect2(editing_panel.position, editing_panel.size), unit)
	var editing_font_size := maxi(8, int(28 * unit))
	var caption_width := UISkin.caption_ink(body_font, editing_cue.text, editing_font_size).size.x
	var editing_icon_size := UISkin.fit_rect(editing_icon.texture.get_size(), Rect2(Vector2.ZERO, Vector2.ONE * 30 * unit)).size
	var group_width := editing_icon_size.x + 10 * unit + caption_width
	var group_left := editing_face.get_center().x - group_width * 0.5
	editing_icon.position = Vector2(group_left, editing_face.get_center().y - editing_icon_size.y * 0.5)
	editing_icon.size = editing_icon_size
	UISkin.layout_caption(editing_cue, Rect2(group_left + editing_icon_size.x + 10 * unit, editing_face.position.y, caption_width, editing_face.size.y), editing_font_size)
	if _kit_hud(): _layout_kit_hud(area, unit, top)

## ‹ Pier, the cash pill and the away line at the left; Edit (or the Editing cue) at the right.
## In kit px: 44 px pills 10 px from the edges, as on the grid home.
func _layout_kit_hud(area: Rect2, unit: float, top: float) -> void:
	var k := unit * 720.0 / 390.0
	var centre_y := top + 28 * unit
	if not is_equal_approx(_hud_unit, k):
		_hud_unit = k
		cash_pill.setup({"icon": "currency/cash", "text": UiMotion.grouped(_shown_coins()), "status": true}, k)
		edit_pill.setup({"glyph": "edit", "text": "Build" if _room_game() else "Edit"}, k)
		editing_pill.setup({"glyph": "edit", "text": "Editing", "status": true}, k)
	# ‹ Pier's slot stays reserved while it hides for Edit, so the pill does not jump.
	var left := pier_button.position.x + pier_button.size.x + 6.0 * k
	cash_pill.position = Vector2(left, centre_y - cash_pill.size.y * 0.5)
	# Cash flies to the pill's coin (its first item, 8 kit px in).
	cash_flights.target = cash_pill.position + Vector2(8.0 + 17.0, 22.0) * k
	away_notice.place(Rect2(Vector2(cash_pill.position.x, cash_pill.position.y + cash_pill.size.y + 4.0 * k), Vector2(320, 44) * unit), unit)
	edit_pill.position = Vector2(area.end.x - 10.0 * k - edit_pill.size.x, centre_y - edit_pill.size.y * 0.5)
	# Editing sits beside the balance; the editor's Live owns the top-right corner.
	editing_pill.position = Vector2(cash_pill.position.x + cash_pill.size.x + 6.0 * k, centre_y - editing_pill.size.y * 0.5)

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

## Issue #22 gallery states: --expedition-feature=current|shield|portal|passage
## moves the gallery run onto that feature of its route (seed 22). Issues
## #23/#24 add encounter|reloading|hooked, pursuit (two seconds into the chase)
## and award (the recipe award after a first catch).
func _gallery_feature() -> void:
	var wanted := ""
	for arg in OS.get_cmdline_user_args(): if arg.begins_with("--expedition-feature="): wanted = arg.get_slice("=", 1)
	if wanted.is_empty(): return
	session = Session.new_session(22)
	session.command({"type": "expedition_start", "now": 0.0, "seed": 22})
	var run: Dictionary = session._state.expedition.run
	var path: Dictionary = ExpeditionBook.run_route(run)
	match wanted:
		"current":
			var crossing: Dictionary = path.spans.filter(func(span): return span.kind == "current")[0]
			run.y = float(crossing.y1) - 1.5; run.x = 5.5
		"shield":
			run.y = path.shields[0].y + 0.3; run.x = path.shields[0].x
		"portal":
			run.y = float(path.portals[0].y) + 3.5; run.x = float(path.portals[0].x) + 1.5
		"passage":
			run.y = float(path.portals[0].y) + 0.3; run.x = float(path.portals[0].x)
		"encounter", "reloading", "hooked", "pursuit", "award":
			# Issue #23: the open shooting window, a shot reloading, or the held hook.
			run.y = float(path.encounter_start) + 0.2; run.x = 5.5
	for step in range(30 if wanted == "passage" else 6): session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})
	if wanted in ["encounter", "reloading", "hooked", "pursuit", "award"]:
		for step in range(40): session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})
		var centre := ExpeditionBook.creature_centre(run).x
		run.x = centre + ((1.8 if centre < 5.5 else -1.8) if wanted == "reloading" else 0.0)
		if wanted != "encounter": session.command({"type": "expedition_fire"})
		var guard := 0
		while wanted in ["hooked", "pursuit", "award"] and run.encounter.state != "hooked" and guard < 60:
			session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0}); guard += 1
		if wanted == "reloading":
			for step in range(5): session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})
		if wanted == "pursuit":
			for step in range(40): session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})
		if wanted == "award":
			run.encounter.resistance = 0.1
			session.command({"type": "expedition_advance", "elapsed": 0.05, "now": 0.0})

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
	if clearance_ui != null:
		clearance_ui.layout(area)
	if tea_ui != null: tea_ui.layout(area)
	if expedition_ui != null:
		expedition_ui.safe_top = maxf(top_inset, world.diagnostic_header_height)
		expedition_ui.layout(scene_area)
	if workshop_ui != null: workshop_ui.layout(scene_area, maxf(top_inset, world.diagnostic_header_height))
	_layout_grid(scene_area, maxf(top_inset, world.diagnostic_header_height))
	_layout_hud(area, unit)
	_place_native_button(shop, Rect2(Vector2(area.position.x + (440 * unit if show_gallery else 34 * unit), area.position.y + (112 * unit if show_gallery else 145 * unit)), Vector2(224, 108) * unit), unit, 34, 48)
	_place_native_button(edit, Rect2(Vector2(area.end.x-190*unit,area.position.y+32*unit),Vector2(166,100)*unit),unit,32,38)
	for i in range(gallery_buttons.size()):
		var button: Button = gallery_buttons[i]
		_place_native_button(button, Rect2(Vector2(area.position.x + (38 + i * 220) * unit, area.end.y - 185 * unit), Vector2(206, 110) * unit), unit, 34, 38)
	# Editor controls share the same contained portrait and root input coordinates.
	editor_ui.size = size
	editor_ui.set_state(session.snapshot(), area)
	if recipe_ui != null: recipe_ui.layout(world.portrait, maxf(top_inset, world.diagnostic_header_height))
	if staff_ui != null:staff_ui.layout(world.portrait)
	if shop_ui != null:
		shop_ui.layout(world.portrait,maxf(top_inset,world.diagnostic_header_height))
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
	if clearance_toast_seconds > 0:
		clearance_toast_seconds -= delta
		if clearance_toast_seconds <= 0: clearance_toast.hide()
	# An Android resume must not turn the suspended frame into offline income.
	# Ordinary foreground frame delays still belong to the active session.
	if skip_resume_frame:
		skip_resume_frame = false
		return
	_advance_long_press(delta)
	_work_away_check()
	if not away_settling.is_empty():
		# The rooms stay as they were left until the settling run has its rate.
		_work_away_settling()
		world.time += delta
	elif not show_gallery and not show_editor_gallery and simulation_enabled and delta > float(Away.definition().away_threshold_seconds) and not Away.is_open(session._state):
		# A gap this long (a stall, a missed pause) counts as time away (#87).
		_begin_away_settling("credit", delta)
		world.time += delta
	elif not show_gallery and not show_editor_gallery and simulation_enabled:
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
	world.sale_pops = world.sale_pops.filter(func(pop: Dictionary): return world.time - float(pop.time) < 1.0)
	TipArt.expire(world)
	world.clearance_removals = world.clearance_removals.filter(func(item: Dictionary): return world.time-float(item.started) < .26)
	_hidden_refresh_elapsed += delta
	var hidden := grid_screen != null and grid_screen.visible and not transition.busy
	if not hidden or _frame_events or _hidden_refresh_elapsed >= REFRESH_HIDDEN_SECONDS:
		_hidden_refresh_elapsed = 0.0
		_refresh()
	_frame_events = false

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
			world.sale_pops.append({"x": event.x, "y": event.y, "time": world.time})
		if event.type == "tip": _present_tip_event(event)
	if refresh_view: _refresh()
	return events

func _refresh() -> void:
	var was_room: bool = not world.state.get("room", {}).is_empty()
	world.state = session.snapshot()
	# A guest room frames its side walls (#89): re-lay out when that changes.
	if was_room != not world.state.get("room", {}).is_empty(): world.update_layout()
	_clamp_camera()
	world.floor_visuals_active = not save_blocked and not shop_ui.visible and not recipe_ui.visible and not staff_ui.modal.visible and not clearance_ui.visible
	if dock_unlock_pending and not save_blocked and not backgrounded and not world.dock_revealing():
		dock_unlock_pending = false
		clearance_ui.open_unlock(world.state)
	if clearance_ui != null: clearance_ui.refresh(world.state)
	if workshop_ui != null:
		workshop_ui.reduced_motion = world.reduced_motion
		workshop_ui.interaction_blocked = save_blocked or backgrounded
		workshop_ui.refresh(world.state)
	if transition != null: transition.reduced_motion = world.reduced_motion
	if grid_screen != null and grid_screen.visible: grid_screen.refresh(world.state)
	if pier_button != null:
		pier_button.visible = _room_game() and not grid_screen.visible and not show_gallery
	world.prune_dish_flights()
	if recipe_ui != null: recipe_ui.refresh(world.state)
	odometer.reduced_motion = world.reduced_motion
	var coins_text := str(_shown_coins())
	if money.get_meta("full_balance", "") != coins_text:
		money.text = coins_text
		money.accessibility_description = "%s coins" % coins_text
		_layout_hud(world.hud_area(), world.portrait.size.x / 720.0)
	var kit := _kit_hud()
	for legacy in [coin_panel, coin, odometer]: legacy.visible = not kit
	var editing: bool = world.state.get("mode", "live") == "edit"
	editing_cue.visible = editing and not show_gallery and not kit
	editing_panel.visible = editing_cue.visible
	editing_icon.visible = editing_cue.visible
	shop.visible = show_gallery and not show_shop_gallery and not show_exhibition_gallery
	edit.visible = not show_gallery and not editing and not kit
	if cash_pill != null:
		var on_room := kit and not grid_screen.visible
		cash_pill.visible = on_room
		var room_build := _room_game()
		edit_pill.visible = on_room and (not editing or room_build)
		editing_pill.visible = on_room and editing and not room_build
		if room_build:
			var label := "Hide" if editing else "Build"
			if edit_pill.accessibility_name != label:
				edit_pill.accessibility_name = label
				edit_pill.setup({"glyph": "edit", "text": label}, _hud_unit)
				edit_pill.position.x = world.hud_area().end.x - 10.0 * _hud_unit - edit_pill.size.x
		if kit and cash_pill.amount != _shown_coins(): cash_pill.set_amount(_shown_coins())
	var fresh := bool(world.state.get("shop", {}).get("fresh", false))
	var hud_unit := world.portrait.size.x / 720.0
	edit_dot.shown(fresh)
	if edit_pill != null and edit_pill.dot != fresh: edit_pill.set_dot(fresh)
	edit_dot.place(edit.size.x, edit.size.y * 0.5, hud_unit)
	shop_dot.shown(fresh and not shop_ui.visible)
	shop_dot.place(editor_ui.shop.size.x, 28 * hud_unit, hud_unit)
	editor_ui.shop.accessibility_description = "New stock" if fresh else ""
	edit.accessibility_description = "New Shop stock" if fresh else ""
	if world.state.editor.layer == "floor": editor_ui.active_item = str(world.state.editor.get("floor_brush",""))
	editor_ui.reduced_motion = world.reduced_motion
	editor_ui.pickup_active = gesture_lifted
	editor_ui.set_state(world.state, world.hud_area())
	staff_ui.reduced_motion=world.reduced_motion
	staff_ui.interaction_blocked=save_blocked or backgrounded
	staff_ui.safe_top=maxf(_display_safe_top(),world.diagnostic_header_height)
	staff_ui.refresh(world.state)
	staff_ui.layout(world.portrait)
	var selected_id: String = str(world.state.get("editor", {}).get("selected_id", ""))
	if selected_id != previous_selection:
		previous_selection = selected_id
		if selection_tween != null and selection_tween.is_valid(): selection_tween.kill()
		world.editor_selection_alpha = 1.0 if world.reduced_motion else 0.0
		if not world.reduced_motion:
			selection_tween = create_tween()
			selection_tween.tween_property(world, "editor_selection_alpha", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var selected := _selected_object(world.state)
	editor_ui.set_selection(world.cell_base(float(selected.get("x", 0)), float(selected.get("y", 0))), editing and not selected.is_empty() and not gesture_lifted)
	var targets: Array = []
	for target: Dictionary in ([] if gesture_lifted else world.state.editor.get("belt_targets", [])):
		var center := world.cell_base(float(target.x), float(target.y))
		var bounds := Rect2(center - Vector2.ONE * world.cell * 0.5, Vector2.ONE * world.cell)
		if not _floor_drop(center): continue
		if editor_ui.blocked_rects().any(func(blocked: Rect2): return blocked.intersects(bounds)): continue
		var value := target.duplicate()
		value.bounds = bounds
		targets.append(value)
	editor_ui.set_belt_targets(targets)
	var customer_targets: Array = []
	if editing and world.state.editor.layer == "people" and not gesture_lifted:
		var physical_scale := maxf(0.001, get_viewport_transform().get_scale().x)
		var target_size := maxf(world.cell, 44.01 / physical_scale)
		for guest in world.state.customers:
			var center := world.cell_base(float(guest.x), float(guest.y))
			var bounds := Rect2(center - Vector2.ONE * target_size * 0.5, Vector2.ONE * target_size)
			if not _floor_drop(center) or not world.hud_area().encloses(bounds): continue
			if editor_ui.blocked_rects().any(func(blocked: Rect2): return blocked.intersects(bounds)): continue
			customer_targets.append({"id": guest.id, "name": ["Rosa", "Ellis", "Samir", "June"][int(guest.appearance)], "bounds": bounds})
	editor_ui.set_customer_targets(customer_targets)
	if shop_ui != null:
		shop_ui.reduced_motion = world.reduced_motion
		shop_ui.interaction_blocked = save_blocked or backgrounded
		shop_ui.refresh(world.state)
		if shop_ui.visible: editor_ui.hide()
	if _room_game() and (grid_screen.visible or show_gallery): editor_ui.hide()
	_sync_clearance_targets()
	_refresh_floor_ui()
	world.queue_redraw()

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
	if show_gallery or show_editor_gallery or session == null or store == null:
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
	if value.get("type") == "editor_shop":
		return _open_shop()
	if shop_ui != null and shop_ui.visible: return {"ok":false,"reason":"shop_open"}
	var result := dispatch(value)
	if result.get("ok", false):
		if value.type in ["set_mode", "editor_layer", "editor_remove", "editor_belt_end"]:
			armed_item.clear()
			editor_ui.active_item = ""
		if value.type == "set_mode":
			_cancel_gesture()
		audio.play_cue("click")
	else:
		editor_ui.reject(str(result.get("reason", "invalid_position")))
	_refresh()
	return result

func _staff_command(request: Dictionary) -> Dictionary:
	if save_blocked:return {"ok":false,"reason":"save_blocked"}
	var result:=dispatch(request)
	if result.get("ok",false):
		_refresh()
		if request.type=="staff_place" and not save_blocked:
			_open_recipes(str(request.inventory_id))
	else:editor_ui.reject(str(result.get("reason","invalid_position")))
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
	if item.get("kind") == "belt" and int(item.get("count", 0)) <= 0:
		editor_ui.reject("no_belt_tiles")
		return
	if item.kind == "chef":
		_open_recipes(str(item.id))
		return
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
	gesture_object = str(item.get("id", "")) if item.get("assigned", false) else ""

func _belt_pointer(target: Dictionary, event: InputEvent) -> void:
	if not event is InputEventScreenTouch or not event.pressed or pointer != -1 or save_blocked: return
	pointer = event.index
	pointer_start = last_screen_press
	previous_pointer = pointer_start
	gesture_dragged = false
	gesture_kind = "belt_path"
	gesture_cell = Vector2i(int(target.x), int(target.y))
	_arm_long_press(pointer_start)
	var object := _object_at(pointer_start)
	if not object.is_empty() and object.id == session.snapshot().editor.selected_id:
		gesture_kind = "object"
		gesture_object = object.id
		gesture_grab_offset = (_world_position(pointer_start) - world.cell_base(float(object.x), float(object.y))) / world.cell
	else:
		var hit := _belt_target_at(pointer_start, object)
		if not hit.is_empty(): gesture_cell = Vector2i(int(hit.x), int(hit.y))

func _belt_target_at(at: Vector2, object: Dictionary) -> Dictionary:
	var cell := _cell_at(at)
	var ground_target := {}
	for target: Dictionary in session.snapshot().editor.get("belt_targets", []):
		if not object.is_empty() and target.get("id", "") == object.id: return target
		if Vector2i(int(target.x), int(target.y)) == cell: ground_target = target
	return ground_target

func _pickup_allowed() -> bool:
	# A palette good is picked up while it can be bought (#90).
	if gesture_item.has("tile_price"): return true
	if gesture_item.has("price"): return not gesture_item.get("short", false) and not gesture_item.get("placed", false)
	return not gesture_item.is_empty() and gesture_item.get("available",true) and (int(gesture_item.get("count",0))>0 or gesture_item.get("assigned",false))

func _begin_inventory_pickup() -> void:
	if session.snapshot().mode=="edit" and not str(session.snapshot().editor.selected_id).is_empty():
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
	if clearance_ui != null and clearance_ui.visible: return
	if tea_ui != null and tea_ui.visible:
		return
	if expedition_ui != null and expedition_ui.visible: return
	if session == null or show_gallery or save_blocked or pointer != -1 or recipe_ui.visible or staff_ui.modal.visible or (shop_ui != null and shop_ui.visible): return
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
	var room_build := _room_game()
	if room_build and not _painting_floor():
		# Cash, the jar and tea requests take taps first in a guest room too.
		tap_tip = world.tip_target_at(_world_position(local))
		if not tap_tip.is_empty():
			tap_object = ""
			get_viewport().set_input_as_handled()
			return
	if session.snapshot().get("mode", "live") == "live" and not room_build:
		if not armed_item.is_empty() and armed_item.get("kind")=="chef":
			gesture_kind="inventory";gesture_item=armed_item.duplicate(true);gesture_object=str(armed_item.id) if armed_item.get("assigned",false) else ""
		else:
			# Cash, the jar and tea requests take taps first, even behind furniture.
			tap_tip = world.tip_target_at(_world_position(local))
			var hit := _object_at(local)
			tap_object = "" if not tap_tip.is_empty() else str(hit.id) if hit.get("kind") in ["chef","trash","landmark"] else ""
	if session.snapshot().get("mode", "live") == "edit" or room_build:
		var path_active: bool = not session.snapshot().editor.get("belt_path", []).is_empty()
		if _painting_floor():
			gesture_kind="floor_paint";tap_object="";_paint_floor_segment(local,local);get_viewport().set_input_as_handled();return
		# A guest room has no long press: tap a guest or piece first, then drag it (#90).
		if armed_item.is_empty() and not room_build: _arm_long_press(local)
		var hit := _object_at(local)
		if armed_item.is_empty() and hit.get("kind") in ["trash","landmark"]:
			tap_object = str(hit.id);get_viewport().set_input_as_handled();return
		var route_target := _belt_target_at(local, hit) if path_active else {}
		if path_active and armed_item.is_empty() and not route_target.is_empty() and str(hit.get("id", "")) != str(session.snapshot().editor.selected_id):
			gesture_kind = "belt_path"
			gesture_cell = Vector2i(int(route_target.x), int(route_target.y))
		elif not armed_item.is_empty():
			gesture_kind = "inventory"
			gesture_item = armed_item.duplicate(true)
			gesture_object = str(armed_item.id) if armed_item.get("assigned", false) else ""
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
				# A short release selects; an early drag pans. A stationary
				# hold picks up the rendered guest/object without a prior tap.
				tap_object = "" if path_active else str(object.get("id", ""))
				if path_active: _editor_command({"type": "editor_belt_end"})
				elif not selected.is_empty(): _editor_command({"type": "editor_select", "id": null})
	get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# A keyboard activation starts a new selection after a completed swipe.
	if pointer == -1 and event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]: gesture_dragged = false
	if workshop_ui != null and workshop_ui.visible: return
	if clearance_ui != null and clearance_ui.visible: return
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
			long_press_candidate.clear()
		if gesture_kind == "inventory_scroll":
			editor_ui.scroll_by(-change.x)
		elif gesture_kind in ["pan", "belt_path"] and gesture_dragged:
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
			elif gesture_kind == "inventory_pending" and not gesture_dragged and gesture_item.get("kind") == "belt":
				editor_ui.reject("no_belt_tiles")
			elif gesture_kind == "belt_path" and not gesture_dragged:
				if _floor_drop(local): _editor_command({"type": "editor_belt_extend", "x": gesture_cell.x, "y": gesture_cell.y})
			elif gesture_kind == "pan" and not gesture_dragged and not tap_tip.is_empty():
				_tip_tap(tap_tip)
			elif gesture_kind == "pan" and not gesture_dragged and not tap_object.is_empty():
				if not Expansion.patch(tap_object).is_empty(): _open_clearance(tap_object)
				elif tap_object.begins_with("landmark-"): _open_landmark("Workshop" if tap_object.ends_with("workshop") else "Submarine")
				elif session.snapshot().mode == "live" and not _room_game(): _open_recipes(tap_object)
				else: _editor_command({"type": "editor_select", "id": _room_tap_target(tap_object)})
			elif gesture_kind == "object" and not gesture_dragged and _room_game():
				var next := _room_tap_target(gesture_object)
				if next != gesture_object: _editor_command({"type": "editor_select", "id": next})
			elif gesture_kind == "object" and gesture_dragged:
				if _floor_drop(local):
					var coordinate := _placement_cell_at(local)
					_editor_command({"type": "editor_move", "id": gesture_object, "x": coordinate.x, "y": coordinate.y})
				else:
					editor_ui.reject("invalid_position")
			elif gesture_kind == "inventory":
				if gesture_started_in_tray and not gesture_dragged and gesture_item.get("kind") == "chef":
					armed_item.clear()
					editor_ui.active_item = ""
					editor_ui.inspect(gesture_item)
				elif _floor_drop(local):
					var coordinate := _cell_at(local)
					var value := {"type": "editor_move", "id": gesture_object, "x": coordinate.x, "y": coordinate.y} if not gesture_object.is_empty() else {"type": "editor_place", "inventory_id": gesture_item.id, "x": coordinate.x, "y": coordinate.y}
					if gesture_item.get("kind")=="chef" and value.type=="editor_place":value.type="staff_place"
					var result := _staff_command(value) if value.type=="staff_place" else _editor_command(value)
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

## A second tap on a selected seated guest selects their stool, so the stool
## can be turned, moved or sold under them (#90).
func _room_tap_target(identity: String) -> String:
	if not _room_game(): return identity
	var editor: Dictionary = session.snapshot().editor
	if identity != str(editor.get("selected_id", "")): return identity
	for guest in session.snapshot().customers:
		if guest.id == identity and str(guest.get("seat_id", "")) != "" and guest.phase in ["waiting", "eating"]: return str(guest.seat_id)
	return identity

func _floor_drop(at: Vector2) -> bool:
	if not world.hud_area().has_point(at) or at.y <= world.hud_area().position.y + 145 * editor_ui.unit:
		return false
	if (shop_ui != null and shop_ui.visible) or staff_ui.modal.visible or editor_ui.inspection.visible or (recovery != null and recovery.is_visible_in_tree()):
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
	# the real drop. A green ghost therefore includes aisle and guest checks,
	# rather than merely looking for an empty cell.
	var probe = Session.new()
	var candidate := {"type": "editor_move", "id": gesture_object, "x": coordinate.x, "y": coordinate.y} if not gesture_object.is_empty() else {"type": "editor_place", "inventory_id": gesture_item.id, "x": coordinate.x, "y": coordinate.y}
	if gesture_item.get("kind")=="chef" and candidate.type=="editor_place":candidate.type="staff_place"
	var valid: bool = _floor_drop(at) and probe.restore(session.save_data()) and probe.command(candidate).get("ok", false)
	var source: Dictionary = gesture_item if gesture_kind == "inventory" else _selected_object()
	world.editor_preview = {"x": coordinate.x, "y": coordinate.y, "valid": valid, "source": source}
	if gesture_lifted:
		var ground := _world_position(at) - gesture_grab_offset * world.cell
		var camera: Dictionary = session.snapshot().camera
		world.editor_preview.lifted_id = gesture_object
		world.editor_preview.visual_x = (ground.x - world.floor_origin.x) / world.cell + float(camera.x) - 0.5
		world.editor_preview.visual_y = (ground.y - world.floor_origin.y) / world.cell + float(camera.y) - 0.5
		world.editor_preview.lift_cells = PICKUP_LIFT_PIXELS / (world.cell * maxf(0.001, get_viewport_transform().get_scale().x))
		_refresh()
	world.queue_redraw()

func _arm_long_press(at: Vector2) -> void:
	if world.object_at(_world_position(at),true).get("kind") in ["trash","landmark"]: return
	long_press_candidate = world.object_at(_world_position(at), true).duplicate(true)
	long_press_elapsed = 0.0

func _advance_long_press(delta: float) -> void:
	if pointer == -1 or gesture_dragged or gesture_lifted or long_press_candidate.is_empty(): return
	if session.snapshot().get("mode") != "edit" or not _floor_drop(previous_pointer):
		long_press_candidate.clear()
		return
	long_press_elapsed += delta
	if long_press_elapsed < LONG_PRESS_SECONDS: return
	var object := long_press_candidate.duplicate(true)
	long_press_candidate.clear()
	if not _editor_command({"type":"editor_pickup", "id":object.id}).get("ok", false) or pointer == -1: return
	gesture_kind = "object"
	gesture_object = str(object.id)
	gesture_grab_offset = (_world_position(pointer_start) - world.cell_base(float(object.x), float(object.y))) / world.cell
	gesture_lifted = true
	tap_object = ""
	_update_preview(previous_pointer)

func _cancel_gesture() -> void:
	long_press_candidate.clear()
	long_press_elapsed = 0.0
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
	if clearance_ui != null: clearance_ui.cancel_interactions()
	if shop_ui != null: shop_ui.cancel_interactions()
	var buttons: Array = [shop, edit, recovery_retry, recovery_close, recovery_fresh]
	buttons.append_array(gallery_buttons)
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
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and clearance_ui != null and clearance_ui.visible:
			clearance_ui.dismiss();return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and shop_ui != null and shop_ui.visible:
			shop_ui.dismiss()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and staff_ui!=null and staff_ui.modal.visible:
			staff_ui.dismiss()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and recipe_ui != null and recipe_ui.visible:
			recipe_ui.dismiss()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and editor_ui != null and editor_ui.inspection.visible:
			editor_ui.close_inspection()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and _painting_floor():
			_floor_select("");return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and not session.snapshot().editor.get("belt_path", []).is_empty():
			_editor_command({"type": "editor_belt_end"})
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and _selected_object().get("kind") == "customer":
			_cancel_gesture()
			_editor_command({"type": "editor_select", "id": null})
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and grid_screen != null and grid_screen.visible and grid_screen.back(): return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and _room_game() and grid_screen != null and not grid_screen.visible and session.snapshot().get("mode", "live") != "edit":
			_leave_room();return
		_begin_away()
		save_now()
		if what == NOTIFICATION_WM_GO_BACK_REQUEST: get_tree().quit()

func _exit_tree() -> void:
	_begin_away()
	save_now()

## Closing or backgrounding the app starts its time away (a dive already has).
func _begin_away() -> void:
	if show_gallery or show_editor_gallery or session == null or save_blocked: return
	session.command({"type": "away_begin", "now": _wall_clock()})

## The restaurant is back on screen: credit its time away once. Waits while a
## dive or its results are still showing; they credit on their return. The
## credit comes from a settling run of the frozen rooms (#87), worked a budget
## a frame, so a large restaurant never stalls a frame.
func _resume_restaurant() -> void:
	if show_gallery or show_editor_gallery or session == null or save_blocked: return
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
	return (workshop_ui != null and workshop_ui.visible) or (expedition_ui != null and expedition_ui.visible)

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
	if clearance_ui != null and clearance_ui.visible: return
	if tea_ui != null and tea_ui.visible:
		if event.is_action_pressed("ui_cancel"): tea_ui.cancel();get_viewport().set_input_as_handled()
		return
	if expedition_ui != null and expedition_ui.visible: return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] and not show_gallery and not shop_ui.visible and not recipe_ui.visible and not staff_ui.modal.visible:
		var direction: Vector2 = {KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}[event.keycode]
		_pan(-direction*world.cell);get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and shop_ui != null and shop_ui.visible:
		shop_ui.dismiss();get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and staff_ui!=null and staff_ui.modal.visible:
		staff_ui.dismiss();get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and recipe_ui != null and recipe_ui.visible:
		recipe_ui.dismiss()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _painting_floor():
		_floor_select("");get_viewport().set_input_as_handled();return
	if event.is_action_pressed("ui_cancel") and session != null:
		if not session.snapshot().editor.get("belt_path", []).is_empty():
			_editor_command({"type": "editor_belt_end"})
			get_viewport().set_input_as_handled()
		elif _selected_object().get("kind") == "customer":
			_cancel_gesture()
			_editor_command({"type": "editor_select", "id": null})
			get_viewport().set_input_as_handled()

static func _valid_saved_session(data: Dictionary) -> bool:
	return Session.new().restore(data)

func _clamp_camera() -> void:
	if world == null or world.show_gallery or world.cell <= 0 or world.state.is_empty() or not world.state.get("expansion",{}).get("enabled",false): return
	var camera: Dictionary = world.state.camera
	var x := clampf(float(camera.x),0,maxf(0,float(world.state.floor.world_columns)-world.portrait.size.x/world.cell))
	var y := clampf(float(camera.y),0,maxf(0,float(world.state.floor.rows)-(minf(world.portrait.end.y,editor_ui.occlusion_top())-world.floor_origin.y)/world.cell if world.state.mode=="edit" and world.state.editor.layer=="floor" else float(world.state.floor.rows)-(world.portrait.size.y-world.sky_height)/world.cell))
	if not is_equal_approx(x,float(camera.x)) or not is_equal_approx(y,float(camera.y)):
		session.command({"type":"set_camera","x":x,"y":y});world.state = session.snapshot()

func _open_clearance(identity: String) -> void:
	if save_blocked or backgrounded or clearance_ui.visible: return
	var floor_data: Dictionary = session._configuration.floor
	var value := Expansion.patch(identity,floor_data)
	if value.is_empty() or not session._state.has("expansion") or identity in session._state.expansion.cleared: return
	if not Expansion.neighboring(session._state,floor_data,value):
		_show_clearance_notice("Clear trash beside the open floor first.");return
	_cancel_gesture();clearance_toast.hide();world.clearance_selected = identity
	clearance_ui.open(value,session.snapshot());_refresh()

func _show_clearance_notice(message: String) -> void:
	floor_unlock_notice = false
	clearance_toast.text = message
	clearance_toast.accessibility_name = message
	clearance_toast_seconds = 3.2
	clearance_toast.show()
	_layout_notice(world.hud_area())

func _confirm_clearance(identity: String) -> void:
	if save_blocked or backgrounded or clearance_ui.busy: return
	if show_clearance_gallery:
		clearance_ui.sample = "pressed";clearance_ui.layout(world.hud_area());return
	var result := dispatch({"type":"clear_trash","id":identity})
	if not result.get("ok",false): clearance_ui.refresh(session.snapshot());return
	if result.get("changed",false): world.clearance_removals.append({"patch":clearance_ui.patch.duplicate(true),"started":world.time})
	clearance_ui.finish_clear()
	_refresh()

func _confirm_reveal() -> void:
	if save_blocked or backgrounded or clearance_ui.busy: return
	var result := dispatch({"type":"reveal_dock"})
	if not result.get("ok",false): clearance_ui.refresh(session.snapshot());return
	if result.get("changed",false):
		world.dock_reveal_started = world.time;dock_unlock_pending = true
		clearance_ui.hold_for_reveal()
	else: clearance_ui.dismiss()
	# Recovery owns input while Retry makes this same accepted reveal durable.
	if not result.saved: clearance_ui.hide()
	_refresh()

func _enter_unlocked_submarine() -> void:
	if save_blocked or backgrounded or clearance_ui.busy or not clearance_ui.unlock_popup: return
	clearance_ui.dismiss()
	_open_landmark("Submarine")

func _open_landmark(destination: String) -> void:
	if save_blocked or backgrounded or clearance_ui.visible or world.dock_revealing(): return
	# In a guest room game the dock is a grid plot (#89): its buttons only show once it is cleared.
	if _room_game(): _open_dock(destination);return
	var expansion: Dictionary = session.snapshot().expansion
	if not expansion.dock_open:
		if not expansion.dock_ready: _show_clearance_notice("Clear all surrounding trash first.");return
		_cancel_gesture();clearance_toast.hide();clearance_ui.open_reveal(session.snapshot());_refresh();return
	var result := session.command({"type":"dock_access","destination":destination})
	if not result.get("ok",false):
		_show_clearance_notice("Clear all surrounding trash first.");return
	if destination == "Submarine":
		_cancel_gesture()
		var charge := ExpeditionBook.charge(session._state, Time.get_unix_time_from_system())
		var pending: Dictionary = session.snapshot().expedition
		if pending.run != null or pending.result != null: expedition_ui.resume_suspended(session.snapshot());return
		if not charge.ready:
			# Charging tap: local message with the actual time remaining.
			var seconds := int(ceil(float(charge.remaining)))
			_show_clearance_notice("Charging · ready in %d:%02d" % [seconds / 60, seconds % 60]);return
		clearance_toast.hide()
		transition.play(_landmark_point("Submarine"), func(): expedition_ui.open_prep(session.snapshot()), func(): return expedition_ui.get_global_rect().get_center())
		return
	_cancel_gesture();clearance_toast.hide()
	if destination == "Workshop": _enter_workshop();return
	clearance_ui.open_destination(destination,session.snapshot());_refresh()

func _open_dock(destination: String) -> void:
	_cancel_gesture()
	if destination == "Workshop": _enter_workshop();return
	var charge := ExpeditionBook.charge(session._state, Time.get_unix_time_from_system())
	var pending: Dictionary = session.snapshot().expedition
	if pending.run != null or pending.result != null: expedition_ui.resume_suspended(session.snapshot());return
	if not charge.ready:
		var seconds := int(ceil(float(charge.remaining)))
		_show_clearance_notice("Charging · ready in %d:%02d" % [seconds / 60, seconds % 60]);return
	transition.play(_landmark_point("Submarine"), func(): expedition_ui.open_prep(session.snapshot()), func(): return expedition_ui.get_global_rect().get_center())

## Back at the bar: recentre the starter restaurant floor.
## Screen point of a dock landmark (the iris closes or reopens on it).
func _landmark_point(destination: String) -> Vector2:
	if _room_game():
		var dock := grid_screen.dock_key()
		return grid_screen.plot_point(dock) if grid_screen.visible and dock != "" else get_viewport_rect().size * 0.5
	var scene: Dictionary = world.state.get("expansion", {})
	var dock_x := float(scene.get("offset_x", 0))
	var base: Vector2 = world.cell_base(7.5 + dock_x if destination == "Submarine" else 8.8 + dock_x, 7.2)
	return base - Vector2(0, world.cell * (0.3 if destination == "Submarine" else 1.2))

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
	session.command({"type": "set_camera", "x": 0.0, "y": 0.0})
	_clamp_camera();_refresh();world.grab_focus()
	_resume_restaurant()

func _sync_clearance_targets() -> void:
	if clearance_ui == null: return
	var visible_world: bool = not _painting_floor() and not show_gallery and not save_blocked and not backgrounded and not clearance_ui.visible and not shop_ui.visible and not recipe_ui.visible and not staff_ui.modal.visible
	var entries: Array = world.state.get("expansion",{}).get("patches",[]).duplicate()
	var scene: Dictionary = world.state.get("expansion",{})
	var dock_x := 7.0+float(scene.get("offset_x",0))
	if scene.get("enabled",false):
		if scene.dock_open:
			entries.append({"id":"landmark-submarine","name":"Open Submarine","x":dock_x,"y":6,"w":1.5,"h":3,"destination":"Submarine"})
			entries.append({"id":"landmark-workshop","name":"Open Workshop","x":dock_x+1.5,"y":6,"w":1.5,"h":3,"destination":"Workshop"})
		else: entries.append({"id":"landmark-submarine","name":"Inspect cover","x":dock_x,"y":6,"w":3,"h":3,"destination":"Submarine"})
	var keep := {}
	for entry in entries:
		var identity: String = str(entry.id);keep[identity] = true
		if not clearance_targets.has(identity):
			var button := Button.new();button.mouse_filter = Control.MOUSE_FILTER_IGNORE;button.focus_mode = Control.FOCUS_ALL
			for treatment in ["normal","hover","pressed","disabled","focus"]: button.add_theme_stylebox_override(treatment,StyleBoxEmpty.new())
			add_child(button);clearance_targets[identity] = button
			button.pressed.connect(func():
				if identity.begins_with("landmark-"): _open_landmark("Workshop" if identity.ends_with("workshop") else "Submarine")
				else: _open_clearance(identity))
		var target: Button = clearance_targets[identity]
		target.accessibility_name = str(entry.name) if entry.has("destination") else "Inspect %s, %s coins" % [entry.name,int(entry.price)]
		if not entry.has("destination") and not entry.available: target.accessibility_name = "Inspect %s. Clear trash beside the open floor first." % entry.name
		var bounds := Rect2(world.cell_base(float(entry.x)-.5,float(entry.y)-.5),Vector2(float(entry.w),float(entry.h))*world.cell)
		bounds = bounds.intersection(world.hud_area())
		var physical := maxf(.001,get_viewport_transform().get_scale().x)
		if not is_equal_approx(float(target.get_meta("clearance_scale",0.0)),physical):
			var focus := StyleBoxFlat.new();focus.bg_color = Color.TRANSPARENT;focus.border_color = Color("32636b");focus.set_border_width_all(maxi(1,int(3/physical)));focus.set_corner_radius_all(maxi(1,int(8/physical)))
			target.add_theme_stylebox_override("focus",focus);target.set_meta("clearance_scale",physical)
		target.visible = visible_world and (not entry.has("destination") or not world.dock_revealing()) and bounds.size.x*physical >= 44 and bounds.size.y*physical >= 44 and _floor_drop(bounds.get_center())
		target.position = bounds.position;target.size = bounds.size
	for identity in clearance_targets.keys():
		if not keep.has(identity): clearance_targets[identity].queue_free();clearance_targets.erase(identity)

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
	session = Session.new_room_session(int(Time.get_unix_time_from_system()) % 2147483647)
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
		audio.set_muted(show_gallery or show_editor_gallery)
		recovery.queue_free()
		recovery = null
		_refresh()
		_resume_shop_receipt()
		return
	var saved: Dictionary = store.load_session(_valid_saved_session)
	if saved.is_empty() and not store.last_error.is_empty():
		return
	if not saved.is_empty() and not session.restore(saved):
		return
	save_blocked = false
	save_error = ""
	audio.set_muted(show_gallery)
	recovery.queue_free()
	recovery = null
	_refresh()
	save_now()

func _open_recipes(identity: String) -> void:
	if save_blocked: return
	_cancel_gesture()
	staff_ui.note_viewed(identity)
	recipe_ui.layout(world.portrait, maxf(_display_safe_top(), world.diagnostic_header_height))
	recipe_ui.open(session.snapshot(), identity)

func _inspect_recipe(identity: String, recipe_id: String) -> void:
	dispatch({"type":"inspect_recipe", "chef_id":identity, "recipe_id":recipe_id})

func _prepare_recipe(identity: String, recipe_id: String) -> void:
	var result := dispatch({"type":"prepare_recipe", "chef_id":identity, "recipe_id":recipe_id})
	if not result.get("ok", false) or not result.saved: return
	recipe_ui.dismiss()
	if result.get("changed", false): world.recipe_shakes[identity] = world.time
	audio.play_cue("click")
	_refresh()

func _start_dish_flight(event: Dictionary, scene: Dictionary) -> void:
	var age := maxf(0,float(scene.elapsed)-float(event.get("taken_at",scene.elapsed)))
	if age >= world.DISH_FLIGHT_SECONDS: return
	if not scene.customers.any(func(guest): return guest.id == event.customer_id and guest.phase == "eating" and guest.meal_dish is Dictionary and guest.meal_dish.id == event.dish_id): return
	var source := world.dish_base(event.source_belt)
	var camera: Dictionary = world.state.camera
	var source_grid := (source-world.floor_origin)/world.cell+Vector2(float(camera.x),float(camera.y))
	world.dish_flights.append({"customer_id":event.customer_id,"dish_id":event.dish_id,"recipe_id":event.recipe_id,"source_grid":source_grid,"started":world.time-age})

func _manage_chef(request:Dictionary)->void:
	var result:=dispatch(request)
	if not result.get("ok",false):return
	if request.type=="fire_chef":staff_ui.viewed_chefs.erase(str(request.chef_id))
	if not result.saved:return
	_refresh()
	recipe_ui.management_result(request,result)
func _place_managed_chef(_identity:String)->void:
	if save_blocked:return
	recipe_ui.dismiss()
	_editor_command({"type":"set_mode","mode":"edit"})
	_editor_command({"type":"editor_layer","layer":"people"})
	# Placement is drag-only: People is open with the chef's photo to drag in.
	armed_item.clear();editor_ui.active_item="";_refresh()

func _restore_chef_focus()->void:
	for card in editor_ui.cards:
		if card.get_meta("entry",{}).get("id")==recipe_ui.chef_id and card.is_visible_in_tree():card.grab_focus();return
	if not editor_ui.cards.is_empty() and editor_ui.cards[0].is_visible_in_tree():editor_ui.cards[0].grab_focus()

func _open_shop() -> Dictionary:
	if save_blocked or session.snapshot().mode != "edit": return {"ok":false,"reason":"edit_required"}
	if recipe_ui.visible or staff_ui.modal.visible or editor_ui.inspection.visible: return {"ok":false,"reason":"modal_open"}
	if shop_ui.visible: return {"ok":true,"changed":false}
	_cancel_gesture()
	clearance_toast.hide();floor_unlock_notice=false
	shop_ui.interaction_blocked = false
	shop_ui.reduced_motion = world.reduced_motion
	if not shop_ui.open(session.snapshot()): return {"ok":false,"reason":"edit_required"}
	# Entering Shop acknowledges new stock.
	dispatch({"type": "shop_seen"}, false)
	audio.play_cue("click")
	_refresh()
	return {"ok":true}

func _shop_closed() -> void:
	_refresh()
	_layout_notice(world.hud_area())
	if is_instance_valid(shop_ui.focused_before) and shop_ui.focused_before.is_visible_in_tree():
		shop_ui.focused_before.call_deferred("grab_focus")
	elif editor_ui.shop.is_visible_in_tree(): editor_ui.shop.call_deferred("grab_focus")

func _shop_purchase(request: Dictionary, source: Rect2) -> Dictionary:
	if save_blocked or backgrounded or not shop_ui.visible: return {"ok":false,"reason":"shop_closed"}
	var result := dispatch(request)
	if result.get("ok",false):
		pending_shop_receipt = {"offer_id":request.offer_id,"source":source,"name":result.get("name","")}
		_refresh()
		if not save_blocked: _resume_shop_receipt()
	else: _refresh()
	return result

func _resume_shop_receipt() -> void:
	if pending_shop_receipt.is_empty(): return
	var receipt := pending_shop_receipt.duplicate()
	pending_shop_receipt.clear()
	if shop_ui.visible and not backgrounded:
		audio.play_cue("click")
		if str(receipt.offer_id) == "tip-jar-upgrade":
			_show_clearance_notice("Tip jar now holds $%d" % int(world.state.tips.jar.capacity))
			clearance_toast_seconds=2.2;_layout_notice(world.hud_area())
		elif str(receipt.offer_id).begins_with("floor:"):
			_show_clearance_notice(str(receipt.name)+" unlocked")
			floor_unlock_notice=true;clearance_toast_seconds=2.2;_layout_notice(world.hud_area())
		else: shop_ui.purchased(str(receipt.offer_id),receipt.source)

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
	for t:float in FloorBook.stroke_samples(first,last):
		var at:=start.lerp(finish,t)
		if not _floor_drop(at):continue
		var local:=(_world_position(at)-world.floor_origin)/world.cell+camera
		var coordinate:=Vector2i(floori(local.x),floori(local.y))
		if coordinate.x<0 or coordinate.x>=Expansion.columns(data) or coordinate.y<int(data.get("backdrop_rows",0)) or coordinate.y>=data.rows:continue
		if not seen.has(coordinate):
			seen[coordinate]=true;cells.append({"x":coordinate.x,"y":coordinate.y})
	if cells.is_empty():return
	var result:=dispatch({"type":"floor_paint","cells":cells},false)
	if result.get("blocked",false):_show_clearance_notice("Clear trash before painting here.")
	_refresh()

func _refresh_floor_ui() -> void:
	if floor_ui==null:return
	var camera_limits:=Vector2(maxf(0,float(world.state.floor.world_columns)-world.portrait.size.x/world.cell),maxf(0,float(world.state.floor.rows)-(editor_ui.occlusion_top()-world.floor_origin.y)/world.cell))
	var blocked:=save_blocked or backgrounded or shop_ui.visible or recipe_ui.visible or staff_ui.modal.visible or clearance_ui.visible
	floor_ui.refresh(world.state,world.hud_area(),editor_ui.tray.get_global_rect(),editor_ui.occlusion_top(),camera_limits,blocked)

func _layout_notice(area:Rect2) -> void:
	if clearance_toast == null:return
	var toast_unit := area.size.x/390.0
	clearance_toast.position = area.position+Vector2(area.size.x*.07,80*toast_unit)
	clearance_toast.size = Vector2(area.size.x*.86,64*toast_unit)
	clearance_toast.add_theme_font_size_override("font_size",maxi(1,int(13*toast_unit)))
	var toast_style = preload("res://scripts/maple_popup_skin.gd").flat(Color("fff4dc"),15*toast_unit)
	toast_style.shadow_color = Color("bc905d");toast_style.shadow_offset = Vector2(0,3)*toast_unit
	if floor_unlock_notice and shop_ui != null and shop_ui.visible:
		var shop_unit:float=shop_ui.unit
		clearance_toast.position=shop_ui.panel.get_global_rect().position+Vector2(230,20)*shop_unit
		clearance_toast.size=Vector2(312,56)*shop_unit
		clearance_toast.add_theme_font_size_override("font_size",maxi(1,int(22*shop_unit)))
	for side in [SIDE_LEFT,SIDE_RIGHT]: toast_style.set_content_margin(side,16*toast_unit)
	for side in [SIDE_TOP,SIDE_BOTTOM]: toast_style.set_content_margin(side,12*toast_unit)
	clearance_toast.add_theme_stylebox_override("normal",toast_style)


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
