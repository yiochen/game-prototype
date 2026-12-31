extends Control
## The room grid as the home screen (#88), from the approved preview
## (design/room-grid-88-preview/): the pier and its plots over the open sea (GridArt), a HUD
## of cash, salvage and ☰, a 44 px bubble per thing a room wants, and a sheet for the
## selected plot. Every control is a shared widget (scripts/ui/, GameButton).
## Taps: one tap selects a plot and opens its sheet; a second tap keeps it; a double tap on
## a room enters it (the game plays the iris); tapping the sea or a street closes the
## sheet. The shore (#97, design/dock-97-preview/) has two more targets off the grid: the
## Workshop (locked until one unlock lights it and raises the submarine) and the submarine
## (Dive or Quick trip, on one charge; ⚓ shows it is charged and opens the sheet). Back closes the menu, the pipe choice, then the sheet. Arrow keys move the
## selection. A kitchen's rush (#96) only shows here: its bar in the sheet, 🔥 once it is full
## (a tap goes in, where the Rush button is) and embers while it lasts. Reads the session snapshot's `grid`, `rooms`, cash and salvage, and asks
## for commands; the game sends them through dispatch() and calls refresh() each frame.
signal command_requested(request: Dictionary)
signal close_requested
## A plot or button was tapped (for the click sound).
signal tapped
## Enter a guest room (single Enter, or a double tap), with its plot key.
signal enter_room_requested(room: String)
## Enter on a kitchen plot (#100).
signal enter_kitchen_requested(kitchen: String)
## The submarine's Dive or the Workshop, by the game's landmark names ("Submarine", "Workshop").
signal dock_requested(destination: String)
const GridRules = preload("res://scripts/grid/grid.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
const UiBar = preload("res://scripts/ui/ui_bar.gd")
const GridArt = preload("res://scripts/grid/grid_art.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const UiBubble = preload("res://scripts/ui/ui_bubble.gd")
const UiTip = preload("res://scripts/ui/ui_tip.gd")
const UiClose = preload("res://scripts/ui/ui_close.gd")
const Locator = preload("res://scripts/ui/ui_locator.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")
const ROUNDED = preload("res://scripts/grid/rounded.gdshader")
const DOUBLE_TAP_MS := 400
const KINDS := {"guest": "Guest room", "kitchen": "Kitchen"}
## The shore sheets' titles (user, 2026-12-13).
const SHORE_TITLES := {"workshop": "Workshop", "sub": "Expedition"}
## The unlock plays for this long before the submarine can be tapped (lights, then surfacing).
const UNLOCK_SECONDS := GridArt.LIGHTS_SECONDS + GridArt.EMERGE_SECONDS

## Room above the HUD for the status bar and camera cutout (physical px; the game sets it).
var top_inset := 0.0: set = _set_top_inset
var reduced_motion := false: set = _set_reduced
var _grid: Dictionary = {}
var _rooms: Dictionary = {}
var _coins := 0
var _salvage := 0
## Cash and salvage flying to the HUD: held back from the shown balance until they land.
var _flying_cash := 0
var _flying_salvage := 0
## The submarine's charge ({ready, remaining, fraction}) and whether a dive is in progress
## or its results are waiting (then the quick trip waits too).
var _charge := {"ready": true, "remaining": 0.0, "fraction": 1.0}
var _dive_pending := false
## The Workshop as shown: "locked", "opening" (the unlock playing) or "open".
var _workshop := "locked"
var _unlocking := false
var _opening_left := 0.0
var _selected := ""
## Link mode, while choosing where a pipe goes: {"from": key, "outlet": index}.
var _linking: Dictionary = {}
## The outlet whose row takes the focus back when link mode ends, or -1.
var _refocus := -1
var _mastery := -1
var _mastery_part := 0.0
var _mastery_bar: UiBar
## Tips told once while the app is open: a dropped plate, the first dish sent.
var _told := {}
var _more := false
var _menu_open := false
var _unit := 1.0
var _built_for := Vector2.ZERO
var _last_tap := {"key": "", "ms": -100000}
## What the bubbles and the sheet depend on; numbers alone update in place.
var _structure: Array = []
var _sheet_for: Array = []

var _art: GridArt
## The plots' tap targets by key: transparent buttons over each plot and its building.
var _tiles: Dictionary = {}
## The bubbles by "key/kind".
var _bubbles: Dictionary = {}
var _bubble_layer: Control
var _cash: UiHud
var _salvage_pill: UiHud
var _menu_button: UiHud
var _sheet: UiBox
var _catalog: UiBox
## The sheet's content (its buttons are found here by tests).
var _sheet_body: Control
var _sheet_open := false
var _rate_chip: UiChip
var _collect: GameButton
## The selected kitchen's rush bar: {phase, flame, word, bar, width}, or {} (#96).
var _energy: Dictionary = {}
## The submarine sheet's charge meter while charging, and its time label.
var _meter: UiBar
var _meter_time: Label
## The charge tag under the submarine on the map.
var _charge_tag: UiChip
var _menu_shield: Control
var _menu: UiBox
var _menu_close: UiClose
var _variety_line: Label
var _variety_note: Label
var _tip: UiTip
var _tip_seconds := 0.0
var _down_at := Vector2.INF
var _flights: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_art = GridArt.new(); add_child(_art)
	for r in GridArt.ROWS:
		for c in GridArt.COLS:
			var key := "%d,%d" % [c, r]
			var tile := Button.new()
			tile.focus_mode = Control.FOCUS_ALL
			for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: tile.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
			var focus := StyleBoxFlat.new(); focus.bg_color = Color.TRANSPARENT; focus.draw_center = false
			focus.border_color = UiKit.FOCUS; focus.set_border_width_all(3); focus.set_corner_radius_all(10)
			tile.add_theme_stylebox_override("focus", focus)
			tile.pressed.connect(_tap.bind(key))
			tile.focus_entered.connect(_focused.bind(key))
			add_child(tile)
			_tiles[key] = tile
	for key in GridArt.SHORE:
		var tile := Button.new()
		tile.focus_mode = Control.FOCUS_ALL
		for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: tile.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
		var focus := StyleBoxFlat.new(); focus.bg_color = Color.TRANSPARENT; focus.draw_center = false
		focus.border_color = UiKit.FOCUS; focus.set_border_width_all(3); focus.set_corner_radius_all(12)
		tile.add_theme_stylebox_override("focus", focus)
		tile.pressed.connect(_tap.bind(key))
		tile.focus_entered.connect(_focused.bind(key))
		add_child(tile)
		_tiles[key] = tile
	_charge_tag = UiChip.new(); _charge_tag.hide(); add_child(_charge_tag)
	_bubble_layer = Control.new(); _bubble_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_bubble_layer)
	_cash = UiHud.new(); add_child(_cash)
	_salvage_pill = UiHud.new(); add_child(_salvage_pill)
	_menu_button = UiHud.new(); add_child(_menu_button)
	_menu_button.pressed.connect(_toggle_menu)
	_sheet = UiBox.new(UiKit.sheet()); _sheet.mouse_filter = Control.MOUSE_FILTER_STOP; _sheet.hide(); add_child(_sheet)
	var grab := UiBox.new({"radius": 3.0, "fill": Color("c98f4fb3")}); grab.name = "Grab"; _sheet.add_child(grab)
	_catalog = UiBox.new(UiKit.catalog()); _sheet.add_child(_catalog)
	_sheet_body = Control.new(); _sheet_body.mouse_filter = Control.MOUSE_FILTER_IGNORE; _catalog.add_child(_sheet_body)
	_menu_shield = ColorRect.new(); _menu_shield.color = Color(0, 0, 0, 0.44); _menu_shield.mouse_filter = Control.MOUSE_FILTER_STOP; _menu_shield.hide(); add_child(_menu_shield)
	_menu_shield.gui_input.connect(func(event: InputEvent): if event is InputEventScreenTouch and not event.pressed: _close_menu())
	_menu = UiBox.new(UiKit.panel()); _menu.mouse_filter = Control.MOUSE_FILTER_STOP; _menu.hide(); add_child(_menu)
	_menu_close = UiClose.new(); _menu_close.accessibility_name = "Close menu"; _menu_close.pressed.connect(_close_menu); _menu.add_child(_menu_close)
	_tip = UiTip.new(); _tip.hide(); add_child(_tip)

func _set_top_inset(value: float) -> void:
	if is_equal_approx(top_inset, value): return
	top_inset = value; _built_for = Vector2.ZERO
	if visible: _layout()

func _set_reduced(value: bool) -> void:
	reduced_motion = value
	if _art: _art.reduced_motion = value

func open(snapshot: Dictionary, select := "") -> void:
	_linking = {}; _more = false; _menu_open = false
	_selected = select
	_sheet_for = []
	show()
	_built_for = Vector2.ZERO
	refresh(snapshot)
	if select != "" and _tiles.has(select): _tiles[select].grab_focus(true)

## The game calls this every frame. Numbers update in place; the bubbles and the sheet
## rebuild only when what they show changes, so a press in progress is never lost.
func refresh(snapshot: Dictionary) -> void:
	_grid = snapshot.get("grid", {})
	_rooms = snapshot.get("rooms", {})
	_coins = int(snapshot.get("coins", 0))
	var pipes: Dictionary = snapshot.get("pipes", {})
	var before := _mastery
	_mastery = int(pipes.get("mastery", 0))
	_mastery_part = float(pipes.get("mastery_part", 0.0))
	var expedition: Dictionary = snapshot.get("expedition", {})
	_salvage = int(expedition.get("salvage", 0))
	if expedition.has("charge"): _charge = ExpeditionBook.charge({"expedition": expedition}, Time.get_unix_time_from_system())
	_dive_pending = expedition.get("run") != null or expedition.get("result") != null
	if not visible or _grid.is_empty(): return
	_follow_workshop(str(_grid.get("workshop", "locked")))
	if _built_for != size: _layout()
	var structure := _structure_of()
	if structure != _structure:
		_structure = structure
		var by_key := {}
		var links := []
		for p in _grid.plots:
			by_key[p.key] = p
			for out in p.get("outs", []):
				if str(out.to) != "": links.append({"from": p.key, "outlet": p.outs.find(out), "to": str(out.to), "inlet": int(out.inlet)})
		_art.set_plots(by_key, links)
		_art.hot = _grid.plots.filter(func(p): return _rush_phase(p) == "on").map(func(p): return p.key)
		_place_tiles()
		_sync_bubbles()
	_show_link()
	var sheet_key := _sheet_key()
	if sheet_key != _sheet_for:
		_sheet_for = sheet_key
		_fill_sheet()
		_give_back_focus()
	_update_numbers()
	if before == 0 and _mastery > 0 and _linking.is_empty() and not _menu_open and not _told.has("mastery"):
		_told.mastery = true
		say("Dishes sent down a pipe raise Mastery", false, _menu_button.position + _menu_button.size * Vector2(0.5, 1.0))

## The plates in the pipes now, every frame, and the plates full rooms have lost since the
## last call (`drops`: {from, outlet, to}).
func ride(traffic: Dictionary, drops: Array) -> void:
	_art.ride(traffic.riding, float(traffic.clock))
	for drop in drops:
		_art.fall(str(drop.from), int(drop.outlet))
		if _told.has("drop") or _selected != "" or _menu_open: continue
		_told.drop = true
		say("Full: plates lost", true, Vector2(_art.centre(drop.to).x, _art.roof(drop.to) - 4.0 * _unit))

func _structure_of() -> Array:
	var structure := []
	for p in _grid.plots:
		structure.append([p.key, p.state, p.get("kind", ""), p.get("pieces", []).size(), p.get("outs", []), p.get("inbound", []), _rush_phase(p)])
	for key in _rooms:
		var r: Dictionary = _rooms[key]
		structure.append([key, int(r.notes) > 0, r.losing.is_empty()])
	structure.append([_workshop, bool(_charge.ready), _dive_pending, _linking.is_empty()])
	return structure

static func _rush_phase(p: Dictionary) -> String: return str(p.get("rush", {}).get("phase", ""))

func _sheet_key() -> Array:
	var p := _plot(_selected)
	var r: Dictionary = _rooms.get(_selected, {})
	var key := [_selected, _linking, _more, size, p.get("state"), p.get("kind"), p.get("pieces", []).size(), p.get("outs", []), p.get("inbound", []),
		int(r.get("notes", 0)) > 0, r.get("losing", []), bool(r.get("open", false))]
	if not _linking.is_empty(): key.append(_link_targets().is_empty())
	if p.get("state") == "locked": key.append([p.open, _grid.variety_now, _grid.variety_needed])
	if p.get("state") == "trash": key.append(p.next_price)
	if p.get("state") == "empty": key.append(p.get("build", {}))
	if _selected in GridArt.SHORE: key.append([_workshop, bool(_charge.ready), _dive_pending, _salvage, _coins >= int(_grid.get("unlock_price", 0))])
	return key

## The HUD balance, the sheet's rate and Collect: labels only.
func _update_numbers() -> void:
	var shown := _coins - _flying_cash
	if _cash.amount != shown: _cash.set_amount(shown); _cash.accessibility_name = "Cash %s" % UiMotion.grouped(shown)
	var shown_salvage := _salvage - _flying_salvage
	if _salvage_pill.amount != shown_salvage: _salvage_pill.set_amount(shown_salvage); _salvage_pill.accessibility_name = "Salvage %d" % shown_salvage
	_update_charge()
	var r: Dictionary = _rooms.get(_selected, {})
	if is_instance_valid(_mastery_bar) and _menu_open and absf(_mastery_bar.value - _mastery_part) > 0.001: _mastery_bar.set_value(_mastery_part)
	if is_instance_valid(_rate_chip):
		var rate := "%d/min" % (int(r.per_minute) if not r.is_empty() else int(_plot(_selected).get("sent_per_minute", 0)))
		if _rate_chip.props.get("text") != rate: _rate_chip.update({"text": rate})
	if is_instance_valid(_collect) and not r.is_empty():
		var notes := UiMotion.grouped(int(r.notes))
		if _collect.cost != notes: _collect.cost = notes
	if not _energy.is_empty(): _show_energy(_plot(_selected).get("rush", {}))

var _last_ok := false

## The outcome of the last command: a refusal is explained in a tip over the sheet.
func result(outcome: Dictionary) -> void:
	_last_ok = bool(outcome.get("ok", false))
	if outcome.get("ok", false):
		if not _linking.is_empty():
			if _asked_link != "": _art.lay(str(_linking.from), int(_linking.outlet))
			_end_link()
		_asked_link = ""
		return
	_asked_link = ""
	say(describe(outcome), true)

## The Workshop or the dive covers the screen: the pier stops animating behind it.
func set_covered(covered: bool) -> void:
	if covered == not is_processing(): return
	set_process(not covered)
	_art.set_process(not covered)

func _process(delta: float) -> void:
	if not visible: return
	if _tip.visible and _tip_seconds > 0.0:
		_tip_seconds -= delta
		if _tip_seconds <= 0.0: _tip.dismiss()
	if _workshop == "opening":
		_opening_left -= delta
		if _opening_left <= 0.0: _set_workshop("open")
	# Bubbles bob over their roofs.
	var t := Time.get_ticks_msec() / 1000.0
	var i := 0
	for id in _bubbles:
		var bubble: UiBubble = _bubbles[id]
		if not is_instance_valid(bubble): continue
		var rest: Vector2 = bubble.get_meta("rest")
		var swing := 0.0 if reduced_motion else 0.5 - 0.5 * cos(fposmod((t + (0.7 if i % 2 else 0.0)) / 1.6, 2.0) * PI)
		bubble.position = rest - Vector2(0, 4.0 * _unit * swing)
		i += 1

# ---------------------------------------------------------------- layout

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible and not _grid.is_empty(): _layout()

## The preview's layout(): kit px from a 390 px phone width; the pier fills the width
## less 8 px each side; the HUD sits under the safe area, the pier under the HUD.
func _layout() -> void:
	_built_for = size
	_unit = size.x / 390.0
	var u := _unit
	var hud_y := maxf(top_inset, 44.0 * u) + 6.0 * u
	var k := (size.x - 16.0 * u) / GridArt.UNITS_W
	_art.size = size; _art.unit = u; _art.k = k
	_art.pier = Vector2(8.0 * u, hud_y + 52.0 * u + 1.4 * k)
	_art.reduced_motion = reduced_motion
	_cash.setup({"icon": "currency/cash", "text": UiMotion.grouped(_coins - _flying_cash), "status": true}, u)
	_salvage_pill.setup({"icon": "currency/salvage", "text": str(_salvage), "status": true}, u)
	_menu_button.setup({"glyph": "menu", "icon_only": true, "name": "Menu"}, u)
	_cash.position = Vector2(10.0 * u, hud_y)
	_salvage_pill.position = Vector2(_cash.position.x + _cash.size.x + 5.0 * u, hud_y)
	_menu_button.position = Vector2(size.x - 10.0 * u - _menu_button.size.x, hud_y)
	_menu_shield.position = Vector2.ZERO; _menu_shield.size = size
	_place_tiles()
	_sync_bubbles(true)
	_sheet_for = []
	if _menu_open: _build_menu()

func _place_tiles() -> void:
	var k := _art.k
	for p in _grid.get("plots", []):
		var tile: Button = _tiles[p.key]
		var lift := GridArt.height_of(p) * 0.7 * k
		tile.position = Vector2(_art.plot_left(int(p.c)), _art.plot_top(int(p.r)) - lift)
		tile.size = Vector2(GridArt.PLOT * k, GridArt.PLOT * k + lift)
		tile.accessibility_name = _plot_label(p) + _link_label(p.key)
		tile.set_pressed_no_signal(p.key == _selected)
	# The shore: each piece's tap area, at least 48 px each way about its centre. The
	# submerged submarine has no target until it has surfaced.
	for key in GridArt.SHORE:
		var tile: Button = _tiles[key]
		var hit := _shore_hit(key)
		tile.position = hit.position; tile.size = hit.size
		tile.visible = key == "workshop" or _workshop == "open"
		tile.accessibility_name = "%s, on the shore" % ("Submarine" if key == "sub" else "Workshop")
		tile.set_pressed_no_signal(key == _selected)
	var sub := _art.shore_root("sub")
	_charge_tag.position = Vector2(sub.x - _charge_tag.size.x * 0.5, sub.y + 0.55 * _art.k)
	_link_focus()

## Arrow keys move focus (and so the selection) the way _next_key says, including down to the
## shore, so Godot's own focus search never picks a neighbour by geometry.
func _link_focus() -> void:
	var sides := {SIDE_LEFT: Vector2i(-1, 0), SIDE_RIGHT: Vector2i(1, 0), SIDE_TOP: Vector2i(0, -1), SIDE_BOTTOM: Vector2i(0, 1)}
	for key in _tiles:
		var tile: Button = _tiles[key]
		for side in sides:
			var next := _next_key(key, sides[side])
			tile.set_focus_neighbor(side, tile.get_path_to(_tiles[next]) if _tiles[next].visible else NodePath("."))

func _shore_hit(key: String) -> Rect2:
	var box := _art.shore_box(key)
	var grown := Vector2(maxf(48.0 * _unit, box.size.x), maxf(48.0 * _unit, box.size.y))
	return Rect2(box.get_center() - grown * 0.5, grown)

func _plot_label(p: Dictionary) -> String:
	var where := "row %d, column %d" % [int(p.r) + 1, int(p.c) + 1]
	if p.state == "room": return "%s, %s" % [KINDS.get(str(p.kind), "Room"), where]
	return "%s, %s" % [{"locked": "Locked plot", "trash": "Plot under trash", "empty": "Empty plot"}.get(str(p.state), "Plot"), where]

# ---------------------------------------------------------------- bubbles

## 💵 notes waiting and ⚠ plates dropped on each guest room, and + on a kitchen with no
## pipe yet (#93) or 🔥 on one whose rush is ready (#96), each its own 44 px target. None while choosing where a pipe goes.
func _wanted_bubbles() -> Array:
	var list := []
	if not _linking.is_empty(): return list
	# ⚓ on the surfaced, charged submarine: it opens Expedition (Dive or Quick trip).
	if _workshop == "open" and _charge.ready and not _dive_pending:
		list.append({"id": "sub/trip", "art": "bubbles/anchor", "name": "Expedition ready", "alert": false, "key": "sub", "index": 0, "of": 1})
	for p in _grid.get("plots", []):
		if p.state != "room": continue
		if p.kind == "kitchen" and not p.outs.is_empty() and p.outs.all(func(out): return str(out.to) == ""):
			list.append({"id": "%s/pipe" % p.key, "art": "bubbles/plus", "name": "No pipe yet: add one", "alert": false, "key": p.key, "index": 0, "of": 1})
		elif _rush_phase(p) == "ready":
			list.append({"id": "%s/rush" % p.key, "art": "bubbles/flame", "name": "Rush ready: go in", "alert": false, "key": p.key, "index": 0, "of": 1})
		if not _rooms.has(p.key): continue
		var r: Dictionary = _rooms[p.key]
		var here := []
		if int(r.notes) > 0: here.append({"id": "%s/notes" % p.key, "art": "bubbles/cash", "name": "Collect notes", "alert": false})
		if not r.losing.is_empty(): here.append({"id": "%s/drops" % p.key, "art": "bubbles/warning", "name": "Plates dropped", "alert": true})
		for i in here.size():
			here[i].key = p.key; here[i].index = i; here[i].of = here.size()
			list.append(here[i])
	return list

func _sync_bubbles(relayout := false) -> void:
	var wanted := {}
	for b in _wanted_bubbles(): wanted[b.id] = b
	for id in _bubbles.keys():
		if not wanted.has(id):
			var gone: UiBubble = _bubbles[id]
			_bubbles.erase(id)
			if is_instance_valid(gone):
				if gone.disabled: gone.queue_free()
				else:
					gone.collect()
					get_tree().create_timer(0.3).timeout.connect(gone.queue_free)
	for id in wanted:
		var b: Dictionary = wanted[id]
		var bubble: UiBubble = _bubbles.get(id)
		var fresh := bubble == null
		if fresh:
			bubble = UiBubble.new()
			bubble.pressed.connect(_bubble_tapped.bind(id))
			_bubble_layer.add_child(bubble)
			_bubbles[id] = bubble
		if not fresh and not relayout:
			# A room built above, or a second bubble beside it, moves this one.
			bubble.set_meta("rest", _bubble_rest(b))
		if fresh or relayout:
			bubble.setup({"art": b.art, "alert": b.alert, "name": b.name}, _unit)
			var rest := _bubble_rest(b)
			bubble.set_meta("rest", rest); bubble.position = rest
		if fresh and not relayout: bubble.appear()
	_bubble_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _bubble_rest(b: Dictionary) -> Vector2:
	if b.key in GridArt.SHORE:
		# Over the submarine's periscope, clear of its tap target.
		var hit := _shore_hit(b.key)
		return Vector2(hit.get_center().x - 22.0 * _unit, minf(_art.shore_root(b.key).y - 1.66 * _art.k, hit.position.y) - 47.0 * _unit)
	var x: float = _art.centre(b.key).x - 22.0 * _unit + (b.index - (b.of - 1) / 2.0) * 40.0 * _unit
	# Under another room it sits lower, clear of that room's middle.
	var at := GridRules.cell(b.key)
	var under: bool = at.y > 0 and _plot(GridRules.key(at.x, at.y - 1)).get("state") == "room"
	return Vector2(x, _art.roof(b.key) - (21.0 if under else 47.0) * _unit)

func _bubble_tapped(id: String) -> void:
	var key := id.get_slice("/", 0)
	var what := id.get_slice("/", 1)
	tapped.emit()
	if what == "notes":
		var bubble: UiBubble = _bubbles[id]
		bubble.collect()
		_collect_notes(key, bubble.get_global_rect().get_center() - get_global_rect().position)
	elif what == "drops":
		_select(key)
		say("Full: plates lost", true, Vector2(_art.centre(key).x, _art.roof(key) - 4.0 * _unit))
	elif what == "pipe":
		start_link(key, 0)
	elif what == "rush":
		_select(key)
		_enter(key)
	elif what == "trip":
		# ⚓ only opens Expedition (user, 2026-12-13): a one-tap trip would hide the dive.
		_select(key)

## The quick trip: salvage only, on the charge. The salvage flies to its pill.
func _trip(from: Vector2) -> void:
	var gain := int(ExpeditionBook.definition().trip_salvage)
	_flying_salvage += gain
	_last_ok = false
	command_requested.emit({"type": "expedition_trip", "now": Time.get_unix_time_from_system()})
	if not _last_ok: _flying_salvage = maxi(0, _flying_salvage - gain); return
	_fly(UiKit.art("currency/salvage"), from, _salvage_pill.position + _salvage_pill.size * Vector2(0.2, 0.5), func(): _flying_salvage = maxi(0, _flying_salvage - gain))

## Collect a room's notes; they fly to the cash pill and the balance rolls when they land.
func _collect_notes(key: String, from: Vector2) -> void:
	var notes := int(_rooms.get(key, {}).get("notes", 0))
	if notes <= 0: return
	_flying_cash += notes
	command_requested.emit({"type": "room_collect", "room": key})
	_fly(UiKit.art("currency/cash"), from, _cash.position + _cash.size * Vector2(0.2, 0.5), func(): _flying_cash = maxi(0, _flying_cash - notes))

func _fly(art: Texture2D, from: Vector2, to: Vector2, landed: Callable) -> void:
	if reduced_motion or not is_inside_tree(): landed.call(); return
	var note := TextureRect.new(); note.texture = art; note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; note.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	note.size = Vector2(30, 30) * _unit; note.position = from - note.size * 0.5; note.pivot_offset = note.size * 0.5
	add_child(note)
	var tween := note.create_tween()
	tween.tween_property(note, "position", to - note.size * 0.5, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(note, "scale", Vector2.ONE * 0.8, 0.65)
	tween.tween_callback(func(): note.queue_free(); landed.call())

# ---------------------------------------------------------------- taps

func _tap(key: String) -> void:
	tapped.emit()
	if not _linking.is_empty():
		_link_to(key); return
	var now := Time.get_ticks_msec()
	var double: bool = _last_tap.key == key and now - int(_last_tap.ms) < DOUBLE_TAP_MS
	_last_tap = {"key": key, "ms": now}
	var p := _plot(key)
	if double and (p.get("state") == "room" or key in GridArt.SHORE):
		_select(key)
		_enter(key); return
	_select(key)

func _focused(key: String) -> void:
	if _linking.is_empty() and key != _selected: _select(key)

func _select(key: String) -> void:
	if key != _selected: _more = false
	_selected = key
	for k in _tiles: _tiles[k].set_pressed_no_signal(k == key)
	_art.selected = key

func _enter(key: String) -> void:
	if key == "sub":
		if _workshop == "open": dock_requested.emit("Submarine")
		return
	if key == "workshop":
		if _workshop == "open": dock_requested.emit("Workshop")
		return
	var p := _plot(key)
	match str(p.get("kind", "")):
		"guest":
			if _rooms.has(key): enter_room_requested.emit(key)
		"kitchen": enter_kitchen_requested.emit(key)

## Where the iris closes when entering a plot, or reopens on returning to it (screen px).
func plot_point(key: String) -> Vector2:
	if key in GridArt.SHORE: return get_global_rect().position + _art.shore_box(key).get_center()
	return get_global_rect().position + _art.centre(key) - Vector2(0, _art.k)

## Select a plot or shore piece (the game selects the submarine when a dive returns).
func select_key(key: String) -> void:
	if not _tiles.has(key): return
	_select(key)
	if _tiles[key].visible: _tiles[key].grab_focus()

## The Workshop as shown ("locked", "opening", "open"), for the game and tests.
func workshop_phase() -> String:
	return _workshop

## Follows the saved Workshop: an unlock asked from this screen plays (lights, then the
## submarine surfacing, with the sheet closed so both are in view); otherwise it just shows.
func _follow_workshop(saved: String) -> void:
	if saved == "open" and _workshop == "locked" and _unlocking and not reduced_motion:
		_unlocking = false
		_deselect()
		_opening_left = UNLOCK_SECONDS
		_set_workshop("opening")
	elif saved == "locked" or _workshop != "opening":
		_unlocking = false
		_set_workshop(saved)

func _set_workshop(phase: String) -> void:
	if phase == _workshop and _art.workshop == phase: return
	_workshop = phase
	_art.workshop = phase
	_structure = []
	if not _grid.is_empty(): _place_tiles()

## Taps on the sea or a street close the sheet (not a drag).
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch: return
	if event.pressed: _down_at = event.position; return
	if _down_at.distance_to(event.position) < 10.0 * _unit and (_selected != "" or not _linking.is_empty()):
		if not _linking.is_empty(): _end_link()
		else: _deselect()
		accept_event()
	_down_at = Vector2.INF

func _deselect() -> void:
	var key := _selected
	_select("")
	if _tiles.has(key) and _tiles[key].has_focus(): _tiles[key].release_focus()

## System Back and Escape: the menu, the pipe choice, the ⋯ row, then the sheet. False when
## there is nothing left to close (the grid is home).
func back() -> bool:
	if _menu_open: _close_menu(); return true
	if not _linking.is_empty(): _end_link(); return true
	if _selected != "": _deselect(); return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event.is_action_pressed("ui_cancel"):
		if back(): get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or _menu_open: return
	var step = {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1)}.get(event.keycode)
	if step == null: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not focus in _tiles.values() and focus != self: return
	var next := _next_key(_selected if _selected != "" else "2,3", step)
	if _linking.is_empty(): _select(next)
	_tiles[next].grab_focus()
	get_viewport().set_input_as_handled()

## Arrow keys: down from the shore row reaches the submarine (once surfaced) or the
## Workshop; left and right move between them; up returns to the row.
func _next_key(from_key: String, step: Vector2i) -> String:
	var surfaced := _workshop == "open"
	if from_key in GridArt.SHORE:
		if step.y < 0: return "3,%d" % (GridArt.ROWS - 1) if from_key == "sub" else "4,%d" % (GridArt.ROWS - 1)
		if step.x < 0 and from_key == "workshop" and surfaced: return "sub"
		if step.x > 0 and from_key == "sub": return "workshop"
		return from_key
	var from := GridRules.cell(from_key)
	if step.y > 0 and from.y == GridArt.ROWS - 1: return "sub" if surfaced and from.x <= 3 else "workshop"
	return "%d,%d" % [clampi(from.x + step.x, 0, GridArt.COLS - 1), clampi(from.y + step.y, 0, GridArt.ROWS - 1)]

# ---------------------------------------------------------------- pipes

## Choose where an outlet's pipe goes: the rooms it can reach turn green with their price.
func start_link(from: String, outlet: int) -> void:
	if outlet < 0 or outlet >= _plot(from).get("outs", []).size(): return
	_select(from)
	_linking = {"from": from, "outlet": outlet}
	_show_link()

func _end_link() -> void:
	if _linking.is_empty(): return
	_refocus = int(_linking.outlet)
	_linking = {}
	_show_link()

## After link mode, the outlet's row has the focus again (with no ring unless keys are in use).
func _give_back_focus() -> void:
	if _refocus < 0 or not _linking.is_empty(): return
	for node in _sheet_body.find_children("*", "Button", true, false):
		if node.get_meta("outlet", -1) == _refocus and not node.is_queued_for_deletion(): node.grab_focus(true)
	_refocus = -1

## Everything the map shows of the selection and link mode.
func _show_link() -> void:
	_art.selected = _selected
	var tags := {}
	var targets := []
	if not _linking.is_empty():
		for p in _grid.plots:
			if p.state != "room": continue
			var option := _link_option(p.key)
			if option.ok: targets.append(p.key)
			match str(option.get("reason", "")):
				"": tags[p.key] = {"text": UiMotion.grouped(option.cost) if option.cost > 0 else "Free", "tone": "can", "cash": option.cost > 0}
				"cash": tags[p.key] = {"text": UiMotion.grouped(option.cost), "tone": "short", "cash": true}
				"no_free_inlet": tags[p.key] = {"text": "Full", "tone": "", "cash": false}
				"current": tags[p.key] = {"text": "Now", "tone": "now", "cash": false}
	_art.tags = tags
	_art.targets = targets
	_art.linking = _linking

func _link_targets() -> Array:
	if _linking.is_empty(): return []
	return _grid.plots.filter(func(p): return _link_option(p.key).ok).map(func(p): return p.key)

## Whether the chosen outlet's pipe can go to `key`: {ok, cost} or {ok: false, reason}.
func _link_option(key: String) -> Dictionary:
	var p := _plot(key)
	if key == _linking.from: return {"ok": false, "reason": "self_link"}
	if p.get("state") != "room" or p.kind != "guest": return {"ok": false, "reason": "not_guest_room"}
	if str(_plot(_linking.from).outs[int(_linking.outlet)].to) == key: return {"ok": false, "reason": "current"}
	if p.inbound.size() >= int(p.shape["in"]): return {"ok": false, "reason": "no_free_inlet"}
	var cost := _pipe_cost(_linking.from, key)
	if _coins < cost: return {"ok": false, "reason": "cash", "cost": cost}
	return {"ok": true, "cost": cost}

## What a plot's button says of link mode.
func _link_label(key: String) -> String:
	if _linking.is_empty(): return ""
	var option := _link_option(key)
	if option.ok: return ", pipe here %s" % ("for %d" % option.cost if option.cost > 0 else "free")
	match str(option.reason):
		"cash": return ", %d, not enough cash" % option.cost
		"no_free_inlet": return ", no free inlet"
		"current": return ", piped here now"
	return ""

var _asked_link := ""

func _link_to(key: String) -> void:
	var option := _link_option(key)
	if option.ok:
		_asked_link = key
		_send_link(key)
		return
	if option.reason == "current": _end_link(); return
	var told := {"self_link": "Pick another room", "no_free_inlet": "No free inlet", "cash": "Not enough cash"}
	var at := _art.shore_box(key).get_center() if key in GridArt.SHORE else _art.centre(key)
	say(told.get(option.reason, "Pipes run into guest rooms"), option.reason != "self_link", at - Vector2(0, 2.0 * _art.k))

func _send_link(to: String) -> void:
	var from := GridRules.cell(_linking.from)
	command_requested.emit({"type": "grid_link", "c": from.x, "r": from.y, "outlet": int(_linking.outlet), "to": to})

func _pipe_cost(from: String, to: String) -> int:
	return 0 if to in _plot(from).get("paid", []) else GridRules.pipe_cost(from, to)

# ---------------------------------------------------------------- sheet

func _fill_sheet() -> void:
	for child in _sheet_body.get_children(): child.queue_free()
	_rate_chip = null; _energy = {}; _collect = null; _meter = null; _meter_time = null
	var p := _plot(_selected)
	if p.is_empty() and not _selected in GridArt.SHORE:
		_close_sheet(); return
	var u := _unit
	var width := size.x / u - 16.0 - 24.0   # the catalog's content width, kit px
	var y := 0.0
	if _selected in GridArt.SHORE:
		y = _fill_shore(_selected, width)
	elif not _linking.is_empty():
		var port := UiBox.new(UiKit.port(false), u)
		port.position = Vector2(2.0, 11.0) * u; port.size = Vector2(14.0, 14.0) * u; _sheet_body.add_child(port)
		_sheet_body.add_child(_dish_icon(Vector2(24.0, 3.0)))
		var line := _label("No room can take this pipe" if _link_targets().is_empty() else "Tap a green room", 16.0, 900, Color("5a3418"))
		line.position = Vector2(62.0, 0) * u; line.size = Vector2(width - 62.0, 36.0) * u; line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_sheet_body.add_child(line)
		y = 46.0
		var piped: bool = str(p.outs[int(_linking.outlet)].to) != ""
		var cancel := _button("Cancel", GameButton.Tone.SECONDARY, width - (168.0 if piped else 0.0))
		cancel.position = Vector2(0, y) * u; cancel.pressed.connect(func(): tapped.emit(); _end_link())
		_sheet_body.add_child(cancel)
		if piped:
			var remove := _button("Remove pipe", GameButton.Tone.LINK, 160.0, "trash")
			remove.position = Vector2(width - 160.0, y) * u; remove.pressed.connect(func(): tapped.emit(); _send_link(""))
			_sheet_body.add_child(remove)
		y += 52.0
	else:
		y = _fill_plot(p, width)
	_open_sheet(y)

## The selected plot's head (picture or animated thumbnail, chips, ⋯), its pipe rows and
## its actions. Returns the content height in kit px.
func _fill_plot(p: Dictionary, width: float) -> float:
	var u := _unit
	var room: bool = p.state == "room"
	var picture: Control = _header(str(p.kind)) if room else _thumbnail(p)
	_sheet_body.add_child(picture)
	var chips := _chips(p)
	var more: GameButton = null
	if room:
		more = _button("", GameButton.Tone.LINK, 44.0, "more")
		more.accessibility_name = "More: demolish"
		more.pressed.connect(func(): tapped.emit(); _more = not _more)
	var chip_left := picture.size.x / u + 12.0
	var chip_room := width - chip_left - (48.0 if more else 0.0)
	var cx := 0.0
	var cy := 0.0
	for chip in chips:
		if cx > 0.0 and cx + chip.size.x / u > chip_room: cx = 0.0; cy += 36.0
		chip.position = Vector2(chip_left + cx, cy) * u
		cx += chip.size.x / u + 6.0
		_sheet_body.add_child(chip)
	var chips_h := cy + 30.0
	if p.has("rush"):
		var row := _energy_row(p.rush, chip_room)
		row.position = Vector2(chip_left, chips_h + 6.0) * u
		_sheet_body.add_child(row)
		chips.append(row)
		chips_h += 36.0
	var head_h := maxf(picture.size.y / u, chips_h)
	picture.position.y = (head_h - picture.size.y / u) * 0.5 * u
	if chips_h < head_h:
		for chip in chips: chip.position.y += (head_h - chips_h) * 0.5 * u
	if more:
		more.position = Vector2(width - 44.0, (head_h - 52.0) * 0.5) * u
		_sheet_body.add_child(more)
	var y := head_h
	if room:
		y = _fill_pipes(p, width, y + 10.0) - 6.0
	var actions := _actions(p)
	if not actions.is_empty():
		y += 10.0
		var widths := 0.0
		for action in actions: widths += float(action.get_meta("kit_width"))
		var stretch := maxf(0.0, width - widths - 8.0 * (actions.size() - 1))
		var x := 0.0
		for action in actions:
			var w := float(action.get_meta("kit_width")) + (stretch if action.get_meta("grow", false) else 0.0)
			action.size = Vector2(w, 52.0) * u; action.fit(u)
			action.position = Vector2(x, y) * u
			x += w + 8.0
			_sheet_body.add_child(action)
		y += 52.0
	if _more and more:
		y += 6.0
		var demolish := _button("Demolish", GameButton.Tone.LINK, 0.0)
		demolish.cost = UiMotion.grouped(int(p.refund)); demolish.cost_icon = UiKit.art("currency/cash")
		demolish.accessibility_name = "Demolish, refunds %d" % int(p.refund)
		var blocked := bool(_rooms.get(p.key, {}).get("open", false))
		_guard(demolish, "Enter another room first" if blocked else "", func(): _command({"type": "grid_demolish"}, p))
		demolish.size = Vector2(width, 48.0) * u; demolish.fit(u)
		demolish.position = Vector2(0, y) * u
		_sheet_body.add_child(demolish)
		y += 48.0
	return y

## A shore sheet (#97): its title, its picture, a line of what it does and its actions.
##   Workshop, locked: Unlock · $price (lights it and raises the submarine).
##   Workshop, open: salvage, then Enter.
##   Expedition: Dive and Quick trip · salvage; while charging a progress bar takes their
##   place at the same height, so the sheet doesn't jump when the charge completes.
func _fill_shore(key: String, width: float) -> float:
	var u := _unit
	var title := _label(SHORE_TITLES[key], 18.0, 900, Color("5a3418"))
	title.position = Vector2.ZERO; title.size = Vector2(width, 22.0) * u
	_sheet_body.add_child(title)
	var y := 30.0
	var picture := _shore_thumb("sub" if key == "sub" else ("workshop-on" if _workshop != "locked" else "workshop-off"))
	picture.position = Vector2(0, y) * u
	_sheet_body.add_child(picture)
	var chips := []
	var line := ""
	if key == "workshop" and _workshop == "locked":
		chips.append({"glyph": "anchor", "text": "Submarine below"})
		line = "Fix up the Workshop to light it and raise the submarine."
	elif key == "workshop":
		chips.append({"icon": "currency/salvage", "text": str(_salvage)})
		line = "Spend salvage on the submarine's equipment and power-ups."
	else:
		line = "Either one uses the submarine's charge."
	var cx := 114.0 + 12.0
	for props in chips:
		var chip := UiChip.new(); chip.setup(props, u)
		chip.position = Vector2(cx, y + (76.0 - chip.size.y / u) * 0.5) * u
		cx += chip.size.x / u + 6.0
		_sheet_body.add_child(chip)
	y += 76.0 + 8.0
	var note := _label(line, 13.0, 700, Color("6b4325"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size = Vector2(width - 4.0, 0) * u
	note.position = Vector2(2.0, y) * u
	_sheet_body.add_child(note)
	y += note.get_minimum_size().y / u + 10.0
	var cash := UiKit.art("currency/cash")
	var actions := []
	match key:
		"workshop":
			if _workshop == "locked":
				var price := int(_grid.get("unlock_price", 0))
				var unlock := _button("Unlock", GameButton.Tone.PRIMARY, width)
				unlock.cost = UiMotion.grouped(price); unlock.cost_icon = cash
				unlock.accessibility_name = "Unlock for %d" % price
				_guard(unlock, "" if _coins >= price else "Not enough cash", func():
					tapped.emit(); _unlocking = true
					command_requested.emit({"type": "grid_unlock_workshop"}))
				actions.append(unlock)
			else:
				var enter := _button("Enter", GameButton.Tone.PRIMARY, width)
				_guard(enter, "" if _workshop == "open" else "The lights are coming on", func(): tapped.emit(); _enter("workshop"))
				actions.append(enter)
		"sub":
			if not _charge.ready:
				var meter := Control.new(); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
				meter.position = Vector2(0, y) * u; meter.size = Vector2(width, 52.0) * u
				meter.accessibility_name = "Submarine charging"
				var glyph := TextureRect.new(); glyph.texture = UiKit.glyph("anchor"); glyph.modulate = Color("5a3418")
				glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
				glyph.position = Vector2(4.0, 6.0) * u; glyph.size = Vector2(18.0, 18.0) * u
				meter.add_child(glyph)
				var label := _label("Charging", 15.0, 900, Color("5a3418"))
				label.position = Vector2(28.0, 4.0) * u; label.size = Vector2(140.0, 22.0) * u; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				meter.add_child(label)
				_meter_time = _label(_clock(_charge.remaining), 15.0, 900, Color("5a3418"))
				_meter_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _meter_time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				_meter_time.position = Vector2(width - 4.0 - 80.0, 4.0) * u; _meter_time.size = Vector2(80.0, 22.0) * u
				meter.add_child(_meter_time)
				_meter = UiBar.new(); _meter.setup({"kind": "rep", "value": float(_charge.fraction), "w": width - 8.0}, u)
				_meter.position = Vector2(4.0, 32.0) * u
				meter.add_child(_meter)
				_sheet_body.add_child(meter)
				return y + 52.0
			var dive := _button("Dive", GameButton.Tone.PRIMARY, 120.0); dive.set_meta("grow", true)
			dive.pressed.connect(func(): tapped.emit(); dock_requested.emit("Submarine"))
			actions.append(dive)
			var gain := int(ExpeditionBook.definition().trip_salvage)
			var trip := _button("Quick trip", GameButton.Tone.SECONDARY, 160.0)
			trip.cost = str(gain); trip.cost_icon = UiKit.art("currency/salvage")
			trip.accessibility_name = "Quick trip for %d salvage" % gain
			_guard(trip, "Finish the dive first" if _dive_pending else "", func():
				tapped.emit(); _trip(_button_top(trip) + Vector2(0, 26.0 * _unit)))
			actions.append(trip)
	var widths := 0.0
	for action in actions: widths += float(action.get_meta("kit_width"))
	var stretch := maxf(0.0, width - widths - 8.0 * (actions.size() - 1))
	var x := 0.0
	for action in actions:
		var w := float(action.get_meta("kit_width")) + (stretch if action.get_meta("grow", false) else 0.0)
		action.size = Vector2(w, 52.0) * u; action.fit(u)
		action.position = Vector2(x, y) * u
		x += w + 8.0
		_sheet_body.add_child(action)
	return y + 52.0

## The charge as m:ss.
static func _clock(seconds: float) -> String:
	if not is_finite(seconds): return "–:––"
	var s := int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [s / 60, s % 60]

## The charge meter in the sheet and the tag under the submarine, every frame.
func _update_charge() -> void:
	var charging: bool = _workshop == "open" and not _charge.ready and not _dive_pending
	if charging:
		var text := _clock(_charge.remaining)
		if not _charge_tag.visible or _charge_tag.props.get("text") != text:
			_charge_tag.setup({"glyph": "anchor", "text": text}, _unit)
			_charge_tag.accessibility_name = "Submarine charging, %s left" % text
			var sub := _art.shore_root("sub")
			_charge_tag.position = Vector2(sub.x - _charge_tag.size.x * 0.5, sub.y + 0.55 * _art.k)
		_charge_tag.show()
	else: _charge_tag.hide()
	if is_instance_valid(_meter_time):
		var left := _clock(_charge.remaining)
		if _meter_time.text != left: _meter_time.text = left
	if is_instance_valid(_meter) and absf(_meter.value - float(_charge.fraction)) > 0.004: _meter.set_value(float(_charge.fraction))

## A shore piece's picture for its sheet (the preview's .thumb.pic.shore): the art over the
## sea's blue, the Workshop cropped round its deck, the submarine whole.
func _shore_thumb(art: String) -> Control:
	var u := _unit
	var holder := UiBox.new({"radius": 14.0, "shadows": [[0, 2, 6, 0, Color("57311640")]], "fill": Color("45b8dc"), "fill_bottom": Color("2275bb")}, u)
	holder.size = Vector2(114.0, 76.0) * u
	var picture := ShoreThumb.new()
	picture.texture = GridArt.texture(art)
	# Kit px: the Workshop covers the box (centred, 55% down) at 1.15x; the submarine is contained at 1.3x.
	picture.drawn = Rect2(-8.55, -29.7, 131.1, 131.1) if art != "sub" else Rect2(7.6, -11.4, 98.8, 98.8)
	picture.unit = u
	picture.size = holder.size
	var material := ShaderMaterial.new(); material.shader = ROUNDED
	material.set_shader_parameter("size", holder.size); material.set_shader_parameter("radius", 14.0 * u)
	picture.material = material
	holder.add_child(picture)
	return holder

func _chips(p: Dictionary) -> Array:
	var u := _unit
	var chips := []
	var add := func(props: Dictionary) -> UiChip:
		var chip := UiChip.new(); chip.setup(props, u); chips.append(chip); return chip
	if p.state != "room":
		add.call({"port": "in", "text": "%d in" % int(p.shape.in)})
		add.call({"port": "out", "text": "%d out" % int(p.shape.out)})
	match str(p.state):
		"locked":
			var trash: Dictionary = GridRules.definition().trash
			add.call({"glyph": "trash", "text": "%d–%d" % [int(trash.min), int(trash.max)]})
			var now := int(_grid.variety_now)
			var need := int(_grid.variety_needed)
			add.call({"glyph": "dish", "text": "%d / %d" % [now, need], "tone": "short" if now < need else "ok"})
		"trash":
			add.call({"glyph": "trash", "text": str(p.pieces.size())})
		"room":
			var r: Dictionary = _rooms.get(p.key, {})
			match str(p.kind):
				"guest":
					if not r.is_empty():
						_rate_chip = add.call({"icon": "currency/cash", "text": "%d/min" % int(r.per_minute)})
						add.call({"glyph": "stool", "text": str(int(r.seats))})
						if not r.losing.is_empty(): add.call({"glyph": "warning", "text": "Dropping plates", "tone": "short"})
				"kitchen":
					_rate_chip = add.call({"glyph": "dish", "text": "%d/min" % int(p.get("sent_per_minute", 0))})
	return chips

## The kitchen's rush bar in its sheet: the one inside, only to look at (#96).
func _energy_row(rush: Dictionary, width: float) -> Control:
	var u := _unit
	var row := Control.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size = Vector2(width, 30.0) * u
	var flame := TextureRect.new(); flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; flame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	flame.position = Vector2(0, 2.0) * u; flame.size = Vector2(26.0, 26.0) * u
	row.add_child(flame)
	var word := _label("", 14.0, 900, Color("592c10"))
	word.position = Vector2(34.0, 0) * u; word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(word)
	var bar := UiBar.new(); row.add_child(bar)
	_energy = {"phase": "", "row": row, "flame": flame, "word": word, "bar": bar, "width": width}
	_show_energy(rush)
	return row

func _show_energy(rush: Dictionary) -> void:
	if rush.is_empty(): return
	var bar: UiBar = _energy.bar
	if _energy.phase == rush.phase:
		if absf(bar.value - float(rush.level)) > 0.001: bar.put(float(rush.level))
		return
	var u := _unit
	_energy.phase = rush.phase
	var words: String = {"fill": "", "ready": "Rush ready", "on": "Rush!"}[rush.phase]
	var taken := UiKit.text_width(words, 14.0 * u) / u + 8.0 if words != "" else 0.0
	_energy.word.text = words
	_energy.word.size = Vector2(taken, 30.0) * u
	_energy.flame.texture = UiKit.faded_art("bubbles/flame") if rush.phase == "fill" else UiKit.art("bubbles/flame")
	_energy.flame.modulate.a = 0.75 if rush.phase == "fill" else 1.0
	_energy.row.accessibility_name = {"fill": "Rush charging", "ready": "Rush ready inside", "on": "Rush on"}[rush.phase]
	bar.setup({"kind": "heat", "value": float(rush.level), "w": float(_energy.width) - 34.0 - taken}, u)
	bar.position = Vector2(34.0 + taken, 9.0) * u

## A room's pipes from kit `y` down: its inlets in use, two to a row (or the market's
## nigiri when none is), then every outlet. A pipe carries many dishes, so each row shows
## the one covered dish, never which. Returns the y after the last row and its 6 px gap.
func _fill_pipes(p: Dictionary, width: float, y: float) -> float:
	var u := _unit
	var half := (width - 6.0) * 0.5
	if p.kind == "guest":
		var losing: Array = _rooms.get(p.key, {}).get("losing", [])
		if p.inbound.is_empty():
			var row := _pipe_row("", width, 44.0)
			row.add_child(_dish_icon(Vector2(10.0, 7.0)))
			_row_text(row, "Market nigiri", 48.0)
			row.position = Vector2(0, y) * u
			y += 50.0
		for i in p.inbound.size():
			var from := str(p.inbound[i][0])
			var lost := losing.has(int(p.inbound[i][2]))
			var row := _pipe_row("in", half, 44.0, false, lost)
			row.accessibility_name = "Inlet %d, from %s%s" % [int(p.inbound[i][2]) + 1, _plot_label(_plot(from)), ", dropping plates" if lost else ""]
			row.add_child(_dish_icon(Vector2(32.0, 7.0)))
			if lost: row.add_child(_glyph("warning", Rect2(68.0, 13.0, 18.0, 18.0), Color("b84432")))
			var map := Locator.new(); map.setup(p.key, from, u)
			map.position = Vector2(half - 48.0, 7.0) * u; row.add_child(map)
			row.position = Vector2((half + 6.0) * (i % 2), y) * u
			if i % 2 == 1 or i == p.inbound.size() - 1: y += 50.0
	for i in p.outs.size():
		var to := str(p.outs[i].to)
		var row := _pipe_row("out", width, 46.0, to == "")
		_row_text(row, "Out %d" % (i + 1), 32.0)
		row.add_child(_dish_icon(Vector2(84.0, 8.0)))
		var action := _button("+ Pipe" if to == "" else "Change", GameButton.Tone.LINK, 92.0)
		action.caption_px = 16.0
		action.size = Vector2(92.0, 46.0) * u; action.fit(u)
		action.position = Vector2(width - 92.0, 0) * u
		action.accessibility_name = "Add a pipe from outlet %d" % (i + 1) if to == "" else "Change where outlet %d goes, now %s" % [i + 1, _plot_label(_plot(to))]
		action.set_meta("outlet", i)
		action.pressed.connect(func(): tapped.emit(); start_link(p.key, i))
		row.add_child(action)
		if to != "":
			var map := Locator.new(); map.setup(p.key, to, u)
			map.position = Vector2(width - 92.0 - 42.0, 8.0) * u; row.add_child(map)
		row.position = Vector2(0, y) * u
		y += 52.0
	return y

func _pipe_row(port: String, width: float, height: float, empty := false, lost := false) -> Control:
	var u := _unit
	var row := PipeRow.new(empty, u)
	row.lost = lost
	row.size = Vector2(width, height) * u
	if port != "":
		var box := UiBox.new(UiKit.port(port == "in"), u)
		box.position = Vector2(10.0, height * 0.5 - 7.0) * u; box.size = Vector2(14.0, 14.0) * u
		row.add_child(box)
	_sheet_body.add_child(row)
	return row

func _row_text(row: Control, text: String, x: float) -> void:
	var label := _label(text, 16.0, 900, UiKit.WALNUT)
	label.position = Vector2(x * _unit, 0); label.size = Vector2(row.size.x - x * _unit, row.size.y); label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)

## The covered dish, 30 kit px, at kit `at`.
func _dish_icon(at: Vector2) -> TextureRect:
	return _picture(UiKit.art("bubbles/covered-dish"), Rect2(at, Vector2(30.0, 30.0)))

func _glyph(name: String, box: Rect2, color: Color) -> TextureRect:
	var image := _picture(UiKit.glyph(name), box)
	image.modulate = color
	return image

func _picture(art: Texture2D, box: Rect2) -> TextureRect:
	var image := TextureRect.new(); image.texture = art; image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.position = box.position * _unit; image.size = box.size * _unit
	return image

## The plot's buttons (kit widths in meta "kit_width"; "grow" takes the spare width).
func _actions(p: Dictionary) -> Array:
	var cash := UiKit.art("currency/cash")
	var list := []
	match str(p.state):
		"locked":
			var price := int(p.open.get("cost", _grid.open_price))
			var open := _button("Open", GameButton.Tone.PRIMARY, 160.0)
			open.cost = UiMotion.grouped(price); open.cost_icon = cash; open.set_meta("grow", true)
			open.accessibility_name = "Open for %d" % price
			_guard(open, "" if p.open.ok else _open_reason(p.open), func(): _command({"type": "grid_open"}, p))
			list.append(open)
		"trash":
			var clear := _button("Clear one", GameButton.Tone.MAPLE, 180.0)
			clear.cost = UiMotion.grouped(int(p.next_price)); clear.cost_icon = cash; clear.set_meta("grow", true)
			clear.accessibility_name = "Clear one for %d" % int(p.next_price)
			_guard(clear, "" if _coins >= int(p.next_price) else "Not enough cash", func(): _command({"type": "grid_clear"}, p))
			list.append(clear)
		"empty":
			for kind in ["guest", "kitchen"]:
				var price := int(GridRules.definition().build[kind].price)
				var build := _button(KINDS[kind], GameButton.Tone.MAPLE, 150.0)
				build.verb = KINDS[kind]; build.cost = UiMotion.grouped(price); build.cost_icon = cash; build.set_meta("grow", true)
				build.accessibility_name = "Build a %s for %d" % [KINDS[kind].to_lower(), price]
				var ok: Dictionary = p.get("build", {}).get(kind, {"ok": true})
				_guard(build, "" if ok.get("ok", true) else describe(ok), func(): _command({"type": "grid_build", "kind": kind}, p))
				list.append(build)
		"room":
			match str(p.kind):
				"guest":
					var enter := _button("Enter", GameButton.Tone.PRIMARY, 120.0); enter.set_meta("grow", true)
					_guard(enter, "" if _rooms.has(p.key) else "This room has no guests yet", func(): tapped.emit(); _enter(p.key))
					list.append(enter)
					if _rooms.has(p.key):
						var notes := int(_rooms[p.key].notes)
						_collect = _button("Collect", GameButton.Tone.SECONDARY, 150.0)
						_collect.cost = UiMotion.grouped(notes); _collect.cost_icon = cash
						_collect.accessibility_name = "Collect notes"
						var key := str(p.key)
						var collect := _collect
						_guard(_collect, "", func():
							if int(_rooms.get(key, {}).get("notes", 0)) <= 0: say("No notes to collect", false, _button_top(collect)); return
							tapped.emit(); _collect_notes(key, collect.get_global_rect().get_center() - get_global_rect().position))
						list.append(_collect)
				"kitchen":
					var enter := _button("Enter", GameButton.Tone.PRIMARY, 120.0); enter.set_meta("grow", true)
					_guard(enter, "", func(): tapped.emit(); _enter(p.key))
					list.append(enter)
	return list

func _open_reason(open: Dictionary) -> String:
	if open.get("reason") == "needs_variety":
		var n := int(open.needed) - int(open.now)
		return "Make %d more kind%s of dish" % [n, "" if n == 1 else "s"]
	if open.get("reason") == "not_beside_open": return "Open a plot next to the pier first"
	return describe(open)

## A button that looks disabled when `blocked` is a reason; a tap on it then explains why.
func _guard(button: GameButton, blocked: String, action: Callable) -> void:
	button.disabled = blocked != ""
	if blocked == "":
		if action.is_valid(): button.pressed.connect(action)
		return
	button.gui_input.connect(func(event: InputEvent):
		if event is InputEventScreenTouch and not event.pressed and Rect2(Vector2.ZERO, button.size).has_point(event.position):
			say(blocked, true, _button_top(button)))

func _button_top(button: Control) -> Vector2:
	var rect := button.get_global_rect()
	return Vector2(rect.get_center().x, rect.position.y) - get_global_rect().position

func _command(request: Dictionary, p: Dictionary) -> void:
	tapped.emit()
	var full := request.duplicate()
	full.merge({"c": int(p.c), "r": int(p.r)}, true)
	command_requested.emit(full)

func _button(caption: String, tone: int, kit_width: float, glyph_name := "") -> GameButton:
	var button: GameButton = GameButton.new()
	button.text = caption
	button.tone = tone
	button.caption_px = 17.0
	button.radius = 999.0
	button.grain_width = 390.0
	if glyph_name != "": button.glyph = UiKit.glyph(glyph_name)
	if caption == "": button.captioned = false
	button.set_meta("kit_width", kit_width)
	button.size = Vector2(kit_width, 52.0) * _unit
	button.fit(_unit)
	return button

## A room's ImageGen header picture (the preview's .thumb.pic: 114 x 76, radius 14).
func _header(kind: String) -> Control:
	var u := _unit
	var holder := UiBox.new({"radius": 14.0, "shadows": [[0, 2, 6, 0, Color("57311640")]], "fill": Color("633b21")}, u)
	holder.size = Vector2(114.0, 76.0) * u
	var picture := TextureRect.new()
	picture.texture = GridArt.texture("header-" + kind)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size = holder.size
	var material := ShaderMaterial.new(); material.shader = ROUNDED
	material.set_shader_parameter("size", holder.size); material.set_shader_parameter("radius", 14.0 * u)
	picture.material = material
	holder.add_child(picture)
	return holder

## A plot's animated thumbnail: its lot, with plates flowing in at the top and out below.
func _thumbnail(p: Dictionary) -> Control:
	var thumb := FlowThumb.new()
	thumb.unit = _unit; thumb.piece = GridArt.piece_for(p); thumb.ins = int(p.shape.in); thumb.outs = int(p.shape.out)
	thumb.reduced_motion = reduced_motion
	thumb.size = Vector2(88.0, 88.0) * _unit
	thumb.accessibility_name = "%d in, %d out" % [thumb.ins, thumb.outs]
	return thumb

func _open_sheet(content_h: float) -> void:
	var u := _unit
	var catalog_h := content_h + 12.0 + 14.0
	var height := 8.0 + 5.0 + 7.0 + catalog_h + 10.0
	var grab: UiBox = _sheet.get_node("Grab")
	grab.size = Vector2(40.0, 5.0) * u; grab.position = Vector2((size.x - 40.0 * u) * 0.5, 8.0 * u)
	_catalog.position = Vector2(8.0, 20.0) * u
	_catalog.size = Vector2(size.x - 16.0 * u, catalog_h * u)
	_sheet_body.position = Vector2(12.0, 12.0) * u
	_sheet.size = Vector2(size.x, height * u)
	var rest := Vector2(0, size.y - _sheet.size.y)
	if _sheet_open and _sheet.visible:
		# Refilled while still rising (a tag leads straight to link mode): the new height wins.
		UiMotion.settle(_sheet)
		_sheet.position = rest
		return
	_sheet_open = true
	_sheet.position = rest
	_sheet.modulate.a = 1.0
	if reduced_motion: _sheet.show()
	else: UiMotion.rise(_sheet, Vector2(0, _sheet.size.y))

func _close_sheet() -> void:
	if not _sheet_open: return
	_sheet_open = false
	if reduced_motion or not is_inside_tree(): _sheet.hide(); return
	var tween := _sheet.create_tween()
	_sheet.set_meta("ui_motion", tween)
	tween.tween_property(_sheet, "position:y", size.y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(func(): if not _sheet_open: _sheet.hide())

# ---------------------------------------------------------------- menu

func _toggle_menu() -> void:
	tapped.emit()
	if _menu_open: _close_menu()
	else: _open_menu()

func _open_menu() -> void:
	_menu_open = true
	_build_menu()
	_menu_shield.show(); _menu.show()
	if not reduced_motion: UiMotion.pop(_menu)
	_menu_close.grab_focus()

func _close_menu() -> void:
	if not _menu_open: return
	_menu_open = false
	_menu_shield.hide()
	if reduced_motion: _menu.hide()
	else: UiMotion.vanish(_menu)
	_menu_button.grab_focus()

## ☰: the goals in words (Variety as kinds of dish, with what the next plot needs).
func _build_menu() -> void:
	var u := _unit
	for child in _menu.get_children():
		if child != _menu_close and child.has_meta("menu"): child.queue_free()
	var width := minf(340.0, size.x / u - 20.0)
	_menu_close.setup({}, u)
	var head := _label("Menu", 20.0, 900, UiKit.INK); head.set_meta("menu", true)
	head.position = Vector2(18.0, 10.0) * u; head.size = Vector2(200.0, 44.0) * u; head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu.add_child(head)
	_menu_close.position = Vector2(width - 10.0 - 44.0, 10.0) * u
	var catalog := UiBox.new(UiKit.catalog(), u); catalog.set_meta("menu", true)
	catalog.position = Vector2(10.0, 62.0) * u
	_menu.add_child(catalog)
	var inner := width - 20.0 - 24.0
	var title := _label("GOALS", 13.0, 900, Color("a16635")); title.position = Vector2(12.0, 12.0) * u
	catalog.add_child(title)
	var glyph := TextureRect.new(); glyph.texture = UiKit.glyph("dish"); glyph.modulate = UiKit.WALNUT
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.position = Vector2(16.0, 40.0) * u; glyph.size = Vector2(24.0, 24.0) * u
	catalog.add_child(glyph)
	var name := _label("Variety", 16.0, 900, UiKit.INK); name.position = Vector2(48.0, 40.0) * u; name.size = Vector2(120.0, 24.0) * u
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	catalog.add_child(name)
	var now := int(_grid.get("variety_now", 0))
	var need := int(_grid.get("variety_needed", 0))
	_variety_line = _label("%d kind%s of dish" % [now, "" if now == 1 else "s"], 15.0, 900, UiKit.INK)
	_variety_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _variety_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_variety_line.position = Vector2(12.0 + inner - 180.0, 40.0) * u; _variety_line.size = Vector2(180.0, 24.0) * u
	catalog.add_child(_variety_line)
	_variety_note = _label("Every different dish your kitchens make. %s" % ("The next plot needs %d." % need if now < need else "Enough for the next plot."), 13.0, 700, Color("7a5232"))
	_variety_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_variety_note.position = Vector2(16.0, 70.0) * u; _variety_note.size = Vector2(inner - 4.0, 0) * u
	catalog.add_child(_variety_note)
	var catalog_h := 70.0 + _variety_note.get_minimum_size().y / u + 14.0
	# Mastery: a bar with no numbers (#93).
	catalog.add_child(_glyph("knife", Rect2(16.0, catalog_h + 2.0, 24.0, 24.0), UiKit.WALNUT))
	var mastery := _label("Mastery", 16.0, 900, UiKit.INK); mastery.position = Vector2(48.0, catalog_h + 2.0) * u; mastery.size = Vector2(120.0, 24.0) * u
	mastery.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	catalog.add_child(mastery)
	_mastery_bar = UiBar.new(); _mastery_bar.setup({"kind": "mas", "value": _mastery_part, "w": inner - 8.0}, u)
	_mastery_bar.position = Vector2(16.0, catalog_h + 34.0) * u; _mastery_bar.accessibility_name = "Mastery"
	catalog.add_child(_mastery_bar)
	var mastery_note := _label("Every dish a kitchen sends down a pipe raises it.", 13.0, 700, Color("7a5232"))
	mastery_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mastery_note.position = Vector2(16.0, catalog_h + 54.0) * u; mastery_note.size = Vector2(inner - 4.0, 0) * u
	catalog.add_child(mastery_note)
	catalog_h += 54.0 + mastery_note.get_minimum_size().y / u + 14.0
	catalog.size = Vector2(width - 20.0, catalog_h) * u
	_menu.size = Vector2(width, 62.0 + catalog_h + 12.0) * u
	_menu.position = Vector2(size.x - 10.0 * u - _menu.size.x, _menu_button.position.y + 52.0 * u)
	_menu.pivot_offset = Vector2(_menu.size.x - 24.0 * u, 0)

# ---------------------------------------------------------------- tips

## A short note in a tip near `at` (screen-local px), above it unless there's no room.
func say(text: String, warn := false, at := Vector2.INF) -> void:
	if at == Vector2.INF:
		at = Vector2(size.x * 0.5, (_sheet.position.y if _sheet_open else size.y - 60.0 * _unit) - 8.0 * _unit)
	var below := at.y < _menu_button.position.y + 100.0 * _unit
	_tip.setup({"text": text, "warn": warn, "below": below}, _unit)
	_tip.position = Vector2(clampf(at.x - _tip.size.x * 0.5, 8.0 * _unit, size.x - 8.0 * _unit - _tip.size.x), at.y + 12.0 * _unit if below else at.y - _tip.size.y - 10.0 * _unit)
	_tip.accessibility_name = text
	_tip_seconds = 3.0
	_tip.show(); _tip.appear()

## The text of the tip on screen ("" when none), for tests.
func tip_text() -> String:
	return _tip._text if _tip.visible and _tip_seconds > 0.0 else ""

# ---------------------------------------------------------------- text

static func describe(outcome: Dictionary) -> String:
	match str(outcome.get("reason", "")):
		"off_grid": return "That's off the pier"
		"already_open": return "Already open"
		"not_beside_open": return "Open a plot next to the pier first"
		"needs_variety": return "Needs %d kind%s of dish (now %d)" % [int(outcome.needed), "" if int(outcome.needed) == 1 else "s", int(outcome.now)]
		"cash": return "Not enough cash"
		"nothing_to_clear": return "Nothing to clear"
		"not_buildable": return "That can't be built"
		"not_empty": return "Clear the plot first"
		"nothing_to_demolish": return "Nothing to demolish"
		"workshop_locked": return "Unlock the Workshop first"
		"charging": return "The submarine is charging"
		"expedition_active", "results_pending": return "Finish the dive first"
		"open_room": return "Enter another room first"
		"no_cash": return "No notes to collect"
		"no_outlet": return "No such outlet"
		"self_link": return "A room can't pipe to itself"
		"not_guest_room": return "Pipes run into guest rooms"
		"no_free_inlet": return "That room has no free inlet"
		"save_blocked": return "Saving is blocked"
	return "Can't do that"

func _plot(plot_key: String) -> Dictionary:
	for p in _grid.get("plots", []):
		if p.key == plot_key: return p
	return {}

func _label(value: String, kit_px: float, weight: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiKit.font(weight))
	label.add_theme_font_size_override("font_size", maxi(1, int(round(kit_px * _unit))))
	label.add_theme_color_override("font_color", color)
	return label

## The tests' handle on a sheet button by its caption (or accessible name).
func sheet_button(caption: String) -> GameButton:
	for node in _sheet_body.find_children("*", "Button", true, false):
		if node is GameButton and (node.text == caption or node.accessibility_name == caption): return node
	return null

func bubble(key: String, kind: String) -> UiBubble:
	return _bubbles.get("%s/%s" % [key, kind])

# ---------------------------------------------------------------- small drawings

## A shore picture inside its rounded box: the art drawn at `drawn` (kit px), clipped by the
## rounded shader on this control.
class ShoreThumb extends Control:
	var texture: Texture2D
	var drawn := Rect2()
	var unit := 1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		# The shader rounds this control's own rect: draw through a full-size region so UV
		# spans the control, mapping the art's visible part onto it.
		var scale := float(texture.get_width()) / (drawn.size.x * unit)
		var src := Rect2(-drawn.position * unit * scale, size * scale)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), src)

## A pipe row's cream band: dashed when the outlet is free, pink while its inlet loses plates.
class PipeRow extends Control:
	var empty := false
	var lost := false
	var unit := 1.0
	func _init(is_empty: bool, scale_unit: float) -> void:
		empty = is_empty; unit = scale_unit; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(int(12.0 * unit)); style.anti_aliasing = true
		if not empty:
			style.bg_color = Color("fbd9cf") if lost else Color("f6e4c2"); draw_style_box(style, Rect2(Vector2.ZERO, size)); return
		# A dashed 2 px outline (the preview's .pipe-row.empty).
		var r := 12.0 * unit
		var inset := Rect2(Vector2.ONE * unit, size - Vector2.ONE * 2.0 * unit)
		var points := PackedVector2Array()
		var corners := [[inset.position + Vector2(r, r), PI, 1.5 * PI], [Vector2(inset.end.x - r, inset.position.y + r), 1.5 * PI, 2.0 * PI],
			[inset.end - Vector2(r, r), 0.0, 0.5 * PI], [Vector2(inset.position.x + r, inset.end.y - r), 0.5 * PI, PI]]
		for corner in corners:
			for i in 7: points.append(corner[0] + Vector2.from_angle(lerpf(corner[1], corner[2], i / 6.0)) * (r - unit))
		points.append(points[0])
		var dash := 6.0 * unit
		var gap := 4.0 * unit
		var carry := 0.0
		var drawing := true
		for i in range(1, points.size()):
			var a := points[i - 1]; var b := points[i]
			var leg := a.distance_to(b)
			var at := 0.0
			while at < leg:
				var run := minf((dash if drawing else gap) - carry, leg - at)
				if drawing: draw_line(a.lerp(b, at / leg), a.lerp(b, (at + run) / leg), Color("e1bc85"), 2.0 * unit, true)
				at += run; carry += run
				if carry >= (dash if drawing else gap) - 0.001: carry = 0.0; drawing = not drawing

## A plot's animated in/out thumbnail (the preview's .flow): the lot clipped to a rounded
## square, blue inlets on top with plates dropping in, green outlets below sending plates out.
class FlowThumb extends Control:
	const GridArt = preload("res://scripts/grid/grid_art.gd")
	var unit := 1.0
	var piece := "lot-locked"
	var ins := 0
	var outs := 0
	var reduced_motion := false
	var _time := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		clip_contents = false
	func _process(delta: float) -> void:
		if reduced_motion: return
		_time += delta; queue_redraw()
	func _draw() -> void:
		var u := unit
		var lot := Rect2(Vector2(10, 10) * u, Vector2(68, 68) * u)
		var back := StyleBoxFlat.new(); back.bg_color = Color("6f4423"); back.set_corner_radius_all(int(8 * u)); back.anti_aliasing = true
		draw_style_box(back, lot)
		# The lot art: 105 px wide, at -18, -62 inside the lot box (the preview's .flow .lot img),
		# drawn through a region that keeps it inside the box.
		var art := GridArt.texture(piece)
		var scale := 105.0 * u / art.get_width()
		var origin := lot.position + Vector2(-18, -62) * u
		var src := Rect2((lot.position - origin) / scale, lot.size / scale)
		draw_texture_rect_region(art, lot, src)
		for i in ins:
			var x := 88.0 * (i + 1) / (ins + 1) * u
			_port(Vector2(x, 6.0 * u), true)
			_plate(x, 1.4, i * 0.25, true)
		for i in outs:
			var x := 88.0 * (i + 1) / (outs + 1) * u
			_port(Vector2(x, size.y - 14.0 * u), false)
			_plate(x, 1.4, 0.5 + i * 0.25, false)
	func _port(at: Vector2, inlet: bool) -> void:
		var u := unit
		var box := StyleBoxFlat.new(); box.bg_color = Color("6fb8ff") if inlet else Color("6fe08c"); box.set_corner_radius_all(int(3 * u)); box.anti_aliasing = true
		draw_style_box(box, Rect2(at - Vector2(6, 0) * u, Vector2(12, 8) * u))
		draw_rect(Rect2(at + Vector2(-6, 6) * u, Vector2(12, 2) * u), Color("3d84cf") if inlet else Color("3aa95a"))
	func _plate(x: float, period: float, delay: float, inlet: bool) -> void:
		if reduced_motion: return
		var u := unit
		var t := fposmod((_time - delay) / period, 1.0)
		var y: float
		var alpha: float
		if inlet:
			y = -12.0 * u + 26.0 * u * minf(t / 0.8, 1.0) + maxf(0.0, t - 0.8) * 20.0 * u
			alpha = clampf(t / 0.25, 0.0, 1.0) * (1.0 - clampf((t - 0.8) / 0.2, 0.0, 1.0))
		else:
			y = size.y + 12.0 * u - 26.0 * u * (1.0 - t)
			alpha = clampf(t / 0.2, 0.0, 1.0) * (1.0 - clampf((t - 0.75) / 0.25, 0.0, 1.0))
		draw_circle(Vector2(x, y + 5.0 * u), 5.0 * u, Color(1, 1, 1, alpha))
		draw_arc(Vector2(x, y + 5.0 * u), 5.0 * u, 0, TAU, 20, Color(0.94, 0.54, 0.36, alpha), 2.0 * u, true)
