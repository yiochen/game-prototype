class_name KitchenScreen
extends Control
## A kitchen's room (#100, #101, #103-#106), natively from the approved previews
## design/kitchen-100-preview/ (2026-12-19) and design/kitchen-101-preview/ (its
## machines and merged plates; 2026-12-25) and design/kitchen-103-preview/ (the Bin;
## 2026-12-25) and design/kitchen-104-preview/ (the stations Wasabi, Roe, Sear and
## Press; 2026-12-26). Rules are scripts/features/kitchen.gd; every change is a session command.
##
## - The room: the 7x7 floor, the tiled back wall under the backdrop roof, stone
##   side and front walls, steel hatches whose top glass shows carets moving the
##   way plates go (out of inlets, into outlets), the boardwalk fading to night.
## - Belt: the #109 kit for straights, turns, starts and ends; junctions are the
##   kitchen kit body with each linked side's moving deck cut to its sector
##   (scripts/belt_junction.gd). A loose end shows a red warning bubble.
## - Build (the HUD's Build/Done): everything but belt and connectors fades. An
##   active head (an inlet or a belt tile) shows tinted ghosts of what it can lay
##   next: cyan builds a tile and moves the selection onto it, amber joins belt
##   already there, a shrinking cyan ring over an outlet runs into it. With
##   nothing active, every unconnected inlet shows its first tile. The sheet's
##   Remove takes up the active tile (the selection steps back to what fed it).
##   Belt is free. No Reverse (user, 2026-12-25).
## - Machines: drag the Join from its card onto the floor, or drag one standing
##   there to move it. The whole Join as it would stand shows cyan, or red over
##   another machine (the only refusal). Tapping one selects it: Turn and Sell
##   float beside it (a Bin only sells: it is the same from every side). Belt stays
##   where it was drawn.
## - A Bin is one can in place of its tile's belt, with a ramp over its rim on every
##   side a belt feeds: no ramp, no connection. A plate slides over the rim and drops
##   in, and the can bumps; the ramps belong to the belts and stay still.
## - A station's work tile is the Join's steel block, rails and posts; its body stands on
##   its own floor beside it and its tool hangs over the plate. The flame, the falling
##   roe and the tools' motion are drawn here; the plate changes part way through.
## - The machines to buy scroll sideways beside Remove: a sideways swipe scrolls, a drag
##   up lifts one.
## - A ruined plate is mush with fumes; the first time a mix is ruined a tip names it.
## - Outside Build: tap an inlet to pick what it sends. Each outlet has a tag (#93)
##   showing where its pipe goes; the tag or the outlet leads to link mode on the pier.
##   An outlet with no pipe throws its plates away.
## - The Plater (#94, design/plater-94-preview/, approved 2026-12-27) is the last touch: its
##   dome puts a dish on a coloured plate in a burst of stars. Tapped outside Build it
##   opens its sheet (plater_sheet.gd); a dish plated for the first time gets a card
##   (dish_news.gd) that flies into the Dishes pill, which opens the log (dish_log.gd).
## - The rush (#96, design/rush-96-preview/, approved 2026-12-31): the control beside Dishes
##   (rush_control.gd) charges as a spark flies in from each dish sent out, and full it is
##   the red Rush button. A rush glows in from the screen's edges, embers rise and moving
##   plates leave hot streaks. It hides behind Build and the Plater's sheet.
signal leave_requested
## An outlet's tag (#93): choose where its pipe goes, on the pier.
signal pipe_requested(outlet: int)
signal tapped

const Kitchen = preload("res://scripts/features/kitchen.gd")
const BeltJunction = preload("res://scripts/belt_junction.gd")
const RoomView = preload("res://scripts/restaurant_view.gd")
const SeatArt = preload("res://scripts/seat_art.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiTip = preload("res://scripts/ui/ui_tip.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const PlateArt = preload("res://scripts/kitchen/plate_art.gd")
const UiOutletTag = preload("res://scripts/ui/ui_outlet_tag.gd")
const PlaterSheet = preload("res://scripts/kitchen/plater_sheet.gd")
const DishLog = preload("res://scripts/kitchen/dish_log.gd")
const DishNews = preload("res://scripts/kitchen/dish_news.gd")
const PickerCard = preload("res://scripts/kitchen/picker_card.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
const KitchenLayer = preload("res://scripts/kitchen/kitchen_layer.gd")
const TINT = preload("res://scripts/kitchen/tint.gdshader")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")
const RushControl = preload("res://scripts/kitchen/rush_control.gd")
const Rush = preload("res://scripts/features/rush.gd")

const N := 7
const WALL := 0.42
const STREET := 2.5
const NIGHT := Color("151b3c")
const DIM := 0.38
const CYAN := Color("6fe0ff")
const AMBER := Color("ffc24a")
## A plate rides this far above the floor (kit px of 128 per cell).
const DECK_PX := 57.3
const FACE := {"N": "S", "S": "N", "W": "E", "E": "W"}
const RUN := {"E": "S", "N": "E", "W": "N", "S": "W"}
const NAME := {"N": "north", "E": "east", "S": "south", "W": "west"}
const CORNER := {
	"south:east": ["belt-corner-n-e", "S"], "east:north": ["belt-corner-n-e", "E"], "north:west": ["belt-corner-n-e", "N"], "west:south": ["belt-corner-n-e", "W"],
	"west:north": ["belt-corner-e-n", "S"], "south:west": ["belt-corner-e-n", "E"], "east:south": ["belt-corner-e-n", "N"], "north:east": ["belt-corner-e-n", "W"]}
const SCREEN := {"N": Vector2(0, -1), "S": Vector2(0, 1), "E": Vector2(1, 0), "W": Vector2(-1, 0)}
const TAP_SLOP := 14.0
const DRAG_SLOP := 10.0
const RED := Color("d81f34")
## The Join's four outer posts: x side, y side, which end of the row they stand at.
const POSTS := {"h": [[-1, -1, -1], [-1, 1, -1], [1, -1, 1], [1, 1, 1]], "v": [[-1, -1, -1], [1, -1, -1], [-1, 1, 1], [1, 1, 1]]}
const RAIL_ORDER := {"N": 0.3, "W": 0.4, "E": 0.4, "S": 2.5}
## Heights on screen: the projection draws a unit of height as 0.7 of a cell.
const HEIGHT := PlateArt.HEIGHT
## Seconds a plate takes from a Bin's rim to its bottom.
const DROP := 0.34
const BUMP := 0.26
## The Press's kit direction for each way round.
const PRESS_WAY := {"ES": "S", "NE": "E", "WN": "N", "SW": "W"}
## How far up a tool waits, from where it is modelled, in cells.
const REST := {"plater": 0.3, "wasabi": 0.2, "press": 0.12}
## When a station's plate changes, in ticks into the job.
const SWAP := {"plater": 1.7, "wasabi": 1.7, "roe": 2.0, "press": 1.5, "sear": 1.9}
## How far a station reaches up, in cells, for its outline and buttons.
const HIGH := {"plater": 0.75, "wasabi": 0.75, "roe": 0.6, "sear": 0.7, "press": 0.85}
## A station's picture: its way round, belt in and out, then the box round its own tile
## in cells (left, right, up, down).
const PICTURE := {"plater": ["o", "W", "E", -0.6, 0.6, 1.62, 0.55], "wasabi": ["o", "W", "E", -0.6, 0.6, 1.62, 0.55], "sear": ["E", "W", "S", -0.6, 1.6, 1.62, 0.55],
	"roe": ["E", "W", "S", -0.6, 1.6, 1.42, 0.55], "press": ["NE", "W", "S", -0.6, 1.6, 2.45, 0.55]}
## A card in the build sheet and the gap after it, in kit px.
const CARD := 80.0
const CARD_GAP := 4.0
## A lifted machine's picture, in kit px.
const LIFT := {"join": Vector2(150.0, 91.0), "bin": Vector2(150.0, 91.0), "plater": Vector2(56.0, 101.0)}
## The Plater's burst: how long it lasts, when it starts (ticks into the job) and its gold.
const BURST := 1.1
const REVEAL := 2.15
const GOLDS := [Color("fff3c4"), Color("ffe27a"), Color("ffd15a"), Color("ffe27a"), Color("ffc83a")]
## Seconds a dish's spark takes to the rush bar, and "Rush!" stays up.
const SPARK := 0.62
const SHOUT := 1.3
## The glow a rush casts in from the screen's edges: from the edge, part way, and clear.
const HEAT := [[0.0, Color(1.0, 0.408, 0.094, 0.5)], [0.45, Color(1.0, 0.549, 0.157, 0.2)], [1.0, Color(1.0, 0.667, 0.235, 0.0)]]
static var _glow: GradientTexture2D
static var _shine: GradientTexture2D

## Runs a session command and returns its result (the game sets it).
var dispatch: Callable
var art  # the game's ArtBook (shared with the room view)
var key := ""
var kitchen: Dictionary = {}
var coins := 0
var building := false
## The active head while building: a tile key (String), an inlet id (int) or null.
var active: Variant = null
var picker_for := -1
var reduced_motion := false
var top_inset := 0.0
## The guest room's night-sky band over the safe area (same height, user 2026-12-19).
var sky_height := 0.0
var area := Rect2()
var unit := 1.0
var cell := 48.0
var origin := Vector2.ZERO
var _per_tick := 9
var _dim := 1.0
var _dimmer := 1.0
var _time := 0.0
var _departing: Array = []
var _dropping: Array = []         # plates going into a Bin: {on, tile, from, tick: when they set off}
var _event_tick := 0
var _rises: Array = []
var _bursts: Array = []           # {tile, level, t: when it started}
var _shone: Dictionary = {}       # Plater tile -> the job whose burst has played
var plater_sheet: PlaterSheet
## The Plater whose sheet is open, or "".
var sheet_for := ""
var log_pill: UiHud
var rush: RushControl
var sparks_layer: KitchenLayer
var shout: Label
var _sparks: Array = []           # dishes' sparks on their way to the bar: {from, t}
var _heat := 0.0                  # how hot the room looks, 0..1
var dish_log: DishLog
var news: DishNews
var plates_button: GameButton
var _book: Dictionary = {}        # the recipe book: dishes plated, new marks
var _caught: Array = []           # species caught so far
var _pipes: Dictionary = {}       # the mastery the sheet shows
var _glass: Dictionary = {}
var _press := Vector2.INF
var _finger := -1
## The machine under the finger, and from the finger to its middle.
var _grab := ""
var _grab_offset := Vector2.ZERO
## A machine being dragged: {"id", "from": its middle or "" for a new one, "axis",
## "at": the middle it would land on or "" off the floor, "ok"}. Empty when none is.
var drag: Dictionary = {}
var _drag_after: Dictionary = {}  # the kitchen as the drop would leave it
var _beat := 0.0                  # how far through this tick, 0..1
var _told: Dictionary = {}        # mixes a tip has already called ruined
## Where the drawing helpers paint: this screen, or a KitchenLayer.
var _canvas: CanvasItem
var ghost_layer: KitchenLayer
## Bins the active belt can run into, tinted amber over the scene: tile -> the sides
## its ramps would be on.
var joint_layer: KitchenLayer
var _joint_bins := {}
var lift_layer: KitchenLayer
var _tip_seconds := 0.0
var pier: UiHud
var cash: UiHud
var build_pill: UiHud
var tip: UiTip
var picker: UiBox
var picker_title: Label
var picker_buttons: Array = []
## What each picker button sends (an ingredient id, or null for nothing).
var picker_items: Array = []
var sheet: UiBox
var well: UiBox
var remove_button: Button
## The window the machines' cards scroll in, how far they have, and whether the finger
## on them is scrolling.
var shelf: Control
var shelf_at := 0.0
var _swiping := false
var _swipe_from := 0.0
## The machines to buy: {id: {"card", "thumb", "name", "chip"}}.
var cards: Dictionary = {}
## An outlet's tag each, in outlet order (#93).
var outlet_tags: Array = []
var _outs: Array = []
var turn_button: GameButton
var sell_button: GameButton

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_canvas = self
	joint_layer = KitchenLayer.new(); joint_layer.paint = _paint_joint_bins; add_child(joint_layer); joint_layer.hide()
	joint_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	joint_layer.material = ShaderMaterial.new(); joint_layer.material.shader = TINT
	joint_layer.material.set_shader_parameter("tint", AMBER)
	ghost_layer = KitchenLayer.new(); ghost_layer.paint = _paint_drop; add_child(ghost_layer); ghost_layer.hide()
	ghost_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ghost_layer.material = ShaderMaterial.new(); ghost_layer.material.shader = TINT
	pier = UiHud.new(); pier.accessibility_name = "Back to the pier"; add_child(pier)
	pier.pressed.connect(func(): tapped.emit(); leave_requested.emit())
	cash = UiHud.new(); cash.accessibility_name = "Cash"; add_child(cash)
	build_pill = UiHud.new(); build_pill.accessibility_name = "Build"; add_child(build_pill)
	build_pill.pressed.connect(func(): tapped.emit(); set_building(not building))
	sheet = UiBox.new(UiKit.sheet()); sheet.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(sheet)
	well = UiBox.new(UiKit.catalog()); well.mouse_filter = Control.MOUSE_FILTER_IGNORE; sheet.add_child(well)
	shelf = Control.new(); shelf.clip_contents = true; shelf.mouse_filter = Control.MOUSE_FILTER_STOP; sheet.add_child(shelf)
	shelf.gui_input.connect(func(event: InputEvent): _card_input("", event))
	var remove := _card("Remove", _paint_trash)
	remove_button = remove.card
	remove_button.accessibility_name = "Remove the selected belt tile"
	remove_button.pressed.connect(remove_active)
	sheet.add_child(remove_button)
	cards[""] = remove
	for id in Kitchen.balance().machines: _add_card(id)
	turn_button = _button("Turn", GameButton.Tone.SECONDARY)
	turn_button.accessibility_name = "Turn the selected machine"
	turn_button.pressed.connect(turn_active)
	sell_button = _button("Sell", GameButton.Tone.MAPLE)
	sell_button.cost_icon = UiKit.art("currency/cash")
	sell_button.pressed.connect(sell_active)
	plates_button = _button("Plates", GameButton.Tone.SECONDARY, "upgrade")
	plates_button.accessibility_name = "See the selected Plater's plates"
	plates_button.pressed.connect(func():
		var mid: String = active
		tapped.emit()
		set_building(false)
		open_plater(mid))
	for b in [turn_button, plates_button, sell_button]: b.caption_px = 16.0; add_child(b); b.hide()
	picker = UiBox.new(UiKit.panel()); picker.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(picker)
	picker_title = Label.new(); picker_title.text = "This inlet sends"; picker_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; picker_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	picker_title.add_theme_font_override("font", UiKit.font(900)); picker_title.add_theme_color_override("font_color", UiKit.INK)
	picker.add_child(picker_title)
	for item in Kitchen.inlet_items() + [null]:
		var b := PickerCard.new(item)
		b.pressed.connect(func(): _pick(item))
		picker.add_child(b)
		picker_buttons.append(b)
		picker_items.append(item)
	log_pill = UiHud.new(); add_child(log_pill); log_pill.hide()
	log_pill.pressed.connect(func(): tapped.emit(); open_log())
	rush = RushControl.new(); add_child(rush); rush.hide()
	rush.pressed.connect(tap_rush)
	plater_sheet = PlaterSheet.new(); add_child(plater_sheet)
	plater_sheet.closed.connect(func(): tapped.emit(); close_plater())
	plater_sheet.buy_requested.connect(_buy_plate)
	plater_sheet.refused.connect(func(why: String, at: Vector2): say(why, true, at))
	news = DishNews.new(); add_child(news)
	news.pressed.connect(func(): tapped.emit(); open_log())
	news.away.connect(func(): if log_pill.visible and not reduced_motion: UiMotion.bump(log_pill, 1.12))
	lift_layer = KitchenLayer.new(); lift_layer.paint = _paint_lift; add_child(lift_layer); lift_layer.hide()
	sparks_layer = KitchenLayer.new(); sparks_layer.paint = _paint_sparks; add_child(sparks_layer)
	sparks_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	shout = Label.new(); shout.text = "Rush!"; shout.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(shout); shout.hide()
	shout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; shout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shout.add_theme_font_override("font", UiKit.font(1000))
	for ink in [["font_color", Color("ffd84a")], ["font_outline_color", Color("592c10")], ["font_shadow_color", Color("592c10")]]: shout.add_theme_color_override(ink[0], ink[1])
	tip = UiTip.new(); tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(tip); tip.hide()
	dish_log = DishLog.new(); add_child(dish_log)
	dish_log.closed.connect(func(): tapped.emit(); close_log())
	hide()

func _button(text_value: String, tone: int, glyph_name := "") -> GameButton:
	var button := GameButton.new()
	button.text = text_value
	button.tone = tone
	button.caption_px = 17.0
	button.radius = 999.0
	button.grain_width = 390.0
	if glyph_name != "": button.glyph = UiKit.glyph(glyph_name)
	return button

## A card in the build sheet: a picture over its name.
func _card(text_value: String, paint: Callable) -> Dictionary:
	var card := Button.new()
	for treatment in ["normal", "hover", "pressed", "disabled", "hover_pressed"]: card.add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	var thumb := KitchenLayer.new(); thumb.paint = paint; card.add_child(thumb)
	var caption := Label.new(); caption.text = text_value; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font", UiKit.font(850)); caption.add_theme_color_override("font_color", UiKit.INK)
	card.add_child(caption)
	return {"card": card, "thumb": thumb, "name": caption}

## A machine's card: its picture, name and price. Dragged onto the floor to buy
## and place it; a tap only says so, and Enter places it at the first clear spot.
func _add_card(id: String) -> void:
	var spec: Dictionary = Kitchen.balance().machines[id]
	var parts := _card(spec.name, _paint_machine.bind(id))
	var card: Button = parts.card
	card.accessibility_name = "%s, %d" % [spec.name, int(spec.price)]
	card.accessibility_description = "Drag onto the floor to buy and place it."
	parts.chip = UiChip.new(); card.add_child(parts.chip)
	card.gui_input.connect(func(event: InputEvent): _card_input(id, event))
	card.focus_entered.connect(func(): _show_card(id))
	shelf.add_child(card)
	cards[id] = parts

func _machine_ids() -> Array: return Kitchen.balance().machines.keys()

func _paint_trash(layer: KitchenLayer) -> void:
	var glyph := UiKit.glyph("trash")
	var side := 40.0 * unit
	if glyph != null: layer.draw_texture_rect(glyph, Rect2((layer.size - Vector2(side, side)) * 0.5, Vector2(side, side)), false, UiKit.INK)

func _setup_chip(id: String) -> void:
	var price := Kitchen.machine_price(id)
	cards[id].chip.setup({"icon": "currency/cash", "text": UiMotion.grouped(price), "tone": "short" if coins < price else ""}, unit)

# ---------------------------------------------------------------- lifecycle

func open(plot: String, snapshot: Dictionary) -> void:
	key = plot
	building = false
	active = null
	picker_for = -1
	_end_drag()
	_departing.clear()
	_dropping.clear()
	_rises.clear()
	_bursts.clear()
	_shone.clear()
	sheet_for = ""
	plater_sheet.hide()
	dish_log.hide()
	news.dismiss()
	for pictured in [plater_sheet, dish_log]: pictured.use_art(art)
	news.picture.art = art
	for b in picker_buttons: b.picture.art = art
	_dim = 1.0
	_sparks.clear()
	sparks_layer.queue_redraw()
	shout.hide()
	rush.reduced_motion = reduced_motion
	rush.reset()
	refresh(snapshot, [])
	_heat = 1.0 if _rushing() else 0.0
	show()
	grab_focus()

## The kitchen and cash as they are; `events` are the kitchen's events since the last call.
func refresh(snapshot: Dictionary, events: Array) -> void:
	kitchen = snapshot.get("kitchens", {}).get(key, {})
	coins = int(snapshot.get("coins", 0))
	_book = snapshot.get("recipe_book", {})
	_caught = snapshot.get("caught", [])
	_pipes = snapshot.get("pipes", {})
	_outs = []
	for p in snapshot.get("grid", {}).get("plots", []):
		if p.key == key: _outs = p.get("outs", [])
	_per_tick = maxi(1, roundi(float(Kitchen.balance().tick_seconds) / 0.05))
	if active is String and Kitchen.belt(kitchen, active) == null: active = null
	if sheet_for != "" and not kitchen.get("machines", {}).has(sheet_for): close_plater()
	_beat = clampf(float(kitchen.get("steps", 0)) / float(_per_tick), 0.0, 1.0)
	for event in events:
		match str(event.get("kind", "")):
			"tick":
				_departing.clear()
				_event_tick = int(event.tick)
			"binned": _dropping.append({"on": event.on, "level": int(event.get("level", Kitchen.PAPER)), "tile": event.tile, "from": event.from, "tick": _event_tick})
			"merged", "worked":
				if event.ruined: _tell_ruined(event)
				if event.get("first", false): _tell_new(event)
			"served", "cleared":
				var c := Kitchen.connector(kitchen, int(event.connector))
				if event.get("charged", false): _throw_spark(c)
				_departing.append({"tile": event.tile, "on": event.on, "level": int(event.get("level", Kitchen.PAPER)), "side": str(c.get("wall", "S"))})
	if cash.amount != coins: cash.set_amount(coins)
	if sheet_for != "": plater_sheet.show_state(kitchen, sheet_for, _pipes, coins)
	_refresh_controls()
	queue_redraw()

## The first time a mix comes out ruined, say which.
func _tell_ruined(event: Dictionary) -> void:
	if not visible or not drag.is_empty(): return
	var mix := " + ".join(event.on.map(Kitchen.name_of))
	if _told.has(mix): return
	_told[mix] = true
	say("Ruined: no dish has " + mix, true, tile_base(event.tile) - Vector2(0, 0.9 * cell))

## A dish's first time on a plate.
func _tell_new(event: Dictionary) -> void:
	if not visible: return
	news.reduced_motion = reduced_motion
	news.layout(area, _news_top(), unit)
	news.tell(str(event.dish), int(event.level))

## Over the Dishes pill, or up by the HUD while Build or a sheet has the bottom.
func _news_top() -> float:
	if building or sheet_for != "": return pier.position.y + pier.size.y + 18.0 * unit
	return minf(area.position.y + 640.0 * unit, log_pill.position.y - (DishNews.HEIGHT + 16.0) * unit)

# ---------------------------------------------------------------- the Plater's sheet and the log

func open_plater(mid: String) -> void:
	_close_picker()
	sheet_for = mid
	plater_sheet.show_state(kitchen, mid, _pipes, coins)
	plater_sheet.open_sheet(reduced_motion)
	news.layout(area, _news_top(), unit)
	_refresh_controls()

func close_plater() -> void:
	if sheet_for == "": return
	sheet_for = ""
	plater_sheet.hide()
	if visible: grab_focus(true)
	_refresh_controls()

func _buy_plate(level: int) -> void:
	if sheet_for == "": return
	tapped.emit()
	var mid := sheet_for
	var result := _send({"type": "kitchen_plater_upgrade", "kitchen": key, "tile": mid, "level": level})
	if not result.get("ok", false):
		if result.has("why"): say(str(result.why), true, Vector2(area.get_center().x, plater_sheet.box.position.y + 40.0 * unit))
		return
	_rises.append({"at": tile_base(mid), "amount": -int(result.price), "t": _time})
	_bursts.append({"tile": mid, "level": level, "t": _time})

# ---------------------------------------------------------------- the rush (#96)

func _rushing() -> bool: return kitchen.has("rush") and Rush.running(kitchen.rush)

## The bar counts a dish once its spark lands, so the button waits for the last one.
func _show_rush() -> void:
	if not kitchen.has("rush"): return
	if not rush.visible: _sparks.clear()
	var phase := Rush.phase(kitchen.rush)
	if phase == "on": rush.show_state("on", Rush.level(kitchen.rush))
	elif phase == "ready" and _sparks.is_empty(): rush.show_state("ready", 1.0)
	else: rush.show_state("fill", maxf(0.0, Rush.level(kitchen.rush) - _sparks.size() / float(Rush.balance().dishes)))

func tap_rush() -> void:
	match rush.phase:
		"fill": say("Send out dishes to fill it", false, rush.position + Vector2(rush.size.x * 0.5, 14.0 * unit))
		"ready":
			tapped.emit()
			_close_picker()
			if _send({"type": "kitchen_rush", "kitchen": key}).get("ok", false): _shout()

func _shout() -> void:
	shout.show()
	shout.modulate.a = 1.0
	shout.scale = Vector2.ONE
	shout.rotation = 0.0
	var tween := shout.create_tween()
	if shout.has_meta("tween") and shout.get_meta("tween").is_valid(): shout.get_meta("tween").kill()
	shout.set_meta("tween", tween)
	if reduced_motion: tween.tween_interval(SHOUT * 0.8)
	else:
		shout.modulate.a = 0.0
		shout.scale = Vector2.ONE * 0.4
		shout.rotation = deg_to_rad(-8.0)
		tween.tween_property(shout, "scale", Vector2.ONE * 1.15, SHOUT * 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(shout, "modulate:a", 1.0, SHOUT * 0.16)
		tween.parallel().tween_property(shout, "rotation", deg_to_rad(-4.0), SHOUT * 0.16)
		tween.tween_property(shout, "scale", Vector2.ONE, SHOUT * 0.1)
		tween.tween_property(shout, "scale", Vector2.ONE * 1.03, SHOUT * 0.49)
		tween.tween_property(shout, "scale", Vector2.ONE * 1.3, SHOUT * 0.25)
	tween.parallel().tween_property(shout, "modulate:a", 0.0, SHOUT * 0.25)
	tween.tween_callback(shout.hide)

## A dish sent out throws a spark from its outlet to the bar.
func _throw_spark(c: Dictionary) -> void:
	if visible and rush.visible and not reduced_motion: _sparks.append({"from": _hatch_at(c) - Vector2(0, 0.3 * cell), "t": _time})

func _land_sparks() -> void:
	if _sparks.is_empty(): return
	var flying := _sparks.size()
	_sparks = _sparks.filter(func(s): return _time - float(s.t) < SPARK)
	if _sparks.size() < flying:
		rush.catch_spark()
		_show_rush()
	sparks_layer.queue_redraw()

func _paint_sparks(layer: KitchenLayer) -> void:
	var to := rush.position + rush.flame_point()
	var flame := UiKit.art("bubbles/flame")
	for s in _sparks:
		var f := pow(clampf((_time - float(s.t)) / SPARK, 0.0, 1.0), 1.7)
		var from: Vector2 = s.from
		var over := Vector2((from.x + to.x) * 0.5 + (to.x - from.x) * 0.15, minf(from.y, to.y) - 40.0 * unit)
		var at := _curve(from, over, to, f)
		var side := 26.0 * unit * (0.6 + 0.7 * sin(f * PI))
		layer.draw_texture_rect(_warm(), Rect2(at - Vector2.ONE * side, Vector2.ONE * side * 2.0), false)
		layer.draw_texture_rect(flame, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false)

## Hot streaks behind a plate that moves during a rush.
func _streaks(k: String, p: Dictionary, at: Vector2) -> void:
	if _heat < 0.05 or reduced_motion or str(p.get("from", k)) == k: return
	var way := _plate_point(k, p, 1.0) - _plate_point(k, p, 0.0)
	if way.length() < 1.0: return
	var d := way.normalized()
	for line in [[-0.17, 0.42, 2.5], [0.0, 0.6, 3.5], [0.17, 0.42, 2.5]]:
		var head := at - Vector2(0, deck()) - d * Vector2(0.2, 0.16) * cell + Vector2(d.y, d.x) * float(line[0]) * cell
		var shade := _heat * _dimmer
		_canvas.draw_polyline_colors(PackedVector2Array([head, head - d * float(line[1]) * cell]),
			PackedColorArray([Color(1.0, 0.84, 0.353, 0.95 * shade), Color(1.0, 0.43, 0.118, 0.0)]), float(line[2]) * unit, true)

## The room during a rush: a warm glow in from the screen's edges, and embers rising through it.
func _draw_heat() -> void:
	if _heat < 0.02: return
	var strength := _heat * (0.85 if reduced_motion else 0.85 + 0.15 * sin(_time * 7.0))
	var box := area
	for band in [[box.position, Vector2(0, box.size.y), Vector2(70, 0)], [Vector2(box.end.x, box.position.y), Vector2(0, box.size.y), Vector2(-70, 0)],
			[Vector2(box.position.x, box.end.y), Vector2(box.size.x, 0), Vector2(0, -190)], [box.position, Vector2(box.size.x, 0), Vector2(0, 60)]]:
		var into: Vector2 = band[2] * unit
		for i in 2:
			var a: Vector2 = band[0] + into * float(HEAT[i][0])
			var b: Vector2 = band[0] + into * float(HEAT[i + 1][0])
			var near := Color(HEAT[i][1], HEAT[i][1].a * strength)
			var far := Color(HEAT[i + 1][1], HEAT[i + 1][1].a * strength)
			draw_polygon(PackedVector2Array([a, a + band[1], b + band[1], b]), PackedColorArray([near, near, far, far]))
	if reduced_motion: return
	for i in 26:
		var f := fmod(_time * (0.22 + 0.2 * _chance(i, 1)) + _chance(i, 2), 1.0)
		var at := Vector2(_chance(i, 3) * box.size.x + sin(_time * 2.0 + i) * 10.0 * unit, box.size.y + 10.0 * unit - f * box.size.y * (0.55 + 0.45 * _chance(i, 4)))
		draw_circle(box.position + at, (1.6 + 2.4 * _chance(i, 5)) * (1.0 - f * 0.5) * unit, Color(Color("ffb53c") if i % 3 else Color("ff6a2a"), _heat * sin(f * PI)), true, -1.0, true)

static func _chance(i: int, n: int) -> float: return fposmod(sin(i * 12.9898 + n * 78.233) * 43758.5453, 1.0)

func open_log() -> void:
	_close_picker()
	news.dismiss()
	dish_log.open_log(_book.get("plated", {}), _caught, reduced_motion)
	if not _book.get("plated_new", []).is_empty(): _send({"type": "dish_log_seen"})

func close_log() -> void:
	if not dish_log.visible: return
	dish_log.hide()
	if visible: grab_focus(true)

## Android Back and Escape: close the log, drop what is dragged where it was, close the
## Plater's sheet, the picker, then the selection, then Build; false when there is nothing left to close.
func back() -> bool:
	if dish_log.visible: close_log(); return true
	if sheet_for != "": close_plater(); return true
	if not drag.is_empty(): _end_drag(); return true
	if picker_for >= 0: _close_picker(); return true
	if building and active != null: select(null); return true
	if building: set_building(false); return true
	return false

func layout(scene: Rect2, inset: float, sky := 0.0) -> void:
	position = Vector2.ZERO
	size = get_parent().size if get_parent() is Control else scene.size
	area = scene
	top_inset = inset
	sky_height = sky
	unit = scene.size.x / 390.0
	cell = scene.size.x / (N + 2.0 * WALL)
	origin = scene.position + Vector2(WALL * cell, sky + 3.1 * cell)
	_glass.clear()
	var k := unit
	var hud_k := unit
	# The HUD row sits where the guest room's does: just under the sky.
	var centre_y := scene.position.y + maxf(sky, inset) + 60.0 * scene.size.x / 720.0
	pier.setup({"glyph": "back", "text": "Pier"}, hud_k)
	cash.setup({"icon": "currency/cash", "text": UiMotion.grouped(coins), "status": true}, hud_k)
	build_pill.setup({"glyph": "edit", "text": "Done" if building else "Build"}, hud_k)
	pier.position = Vector2(scene.position.x + 10.0 * hud_k, centre_y - pier.size.y * 0.5)
	cash.position = Vector2(pier.position.x + pier.size.x + 6.0 * hud_k, centre_y - cash.size.y * 0.5)
	build_pill.position = Vector2(scene.end.x - 10.0 * hud_k - build_pill.size.x, centre_y - build_pill.size.y * 0.5)
	# The build sheet: Remove and the machines to buy in the cream well, at the bottom.
	var sheet_h := 156.0 * k
	sheet.configure(UiKit.sheet(), k)
	sheet.size = Vector2(scene.size.x, sheet_h)
	sheet.position = Vector2(scene.position.x, scene.end.y - sheet_h)
	well.configure(UiKit.catalog(), k)
	well.position = Vector2(14.0, 14.0) * k
	well.size = Vector2(scene.size.x - 28.0 * k, sheet_h - 28.0 * k)
	_layout_card(cards[""], well.position + Vector2(4.0, 4.0) * k, 68.0 * k)
	var shelf_x := remove_button.position.x + remove_button.size.x + 2.0 * k
	shelf.position = Vector2(shelf_x, well.position.y + 4.0 * k)
	shelf.size = Vector2(well.position.x + well.size.x - 4.0 * k - shelf_x, well.size.y - 8.0 * k)
	for id in _machine_ids():
		_layout_card(cards[id], Vector2.ZERO, CARD * k)
		_setup_chip(id)
		cards[id].chip.position = Vector2((CARD * k - cards[id].chip.size.x) * 0.5, 88.0 * k)
	_scroll_shelf(shelf_at)
	joint_layer.queue_redraw()
	turn_button.size = Vector2(76.0, 46.0) * k
	plates_button.size = Vector2(104.0, 46.0) * k
	sell_button.size = Vector2(128.0, 46.0) * k
	for b in [turn_button, plates_button, sell_button]: b.fit(k)
	rush.fit(k)
	rush.position = Vector2(scene.end.x - (14.0 + RushControl.SIZE.x) * k, scene.end.y - (36.0 + RushControl.SIZE.y) * k)
	shout.add_theme_font_size_override("font_size", roundi(84.0 * k))
	shout.add_theme_constant_override("outline_size", roundi(24.0 * k))
	shout.add_theme_constant_override("shadow_outline_size", roundi(24.0 * k))
	shout.add_theme_constant_override("shadow_offset_x", 0)
	shout.add_theme_constant_override("shadow_offset_y", roundi(5.0 * k))
	shout.size = Vector2(scene.size.x, 90.0 * k)
	shout.position = scene.position + Vector2(0, 300.0 * k)
	shout.pivot_offset = shout.size * 0.5
	log_pill.set_meta("count", -1)
	_place_log_pill()
	plater_sheet.layout(scene, k)
	dish_log.layout(scene, k)
	news.layout(scene, _news_top(), k)
	_layout_picker()
	_refresh_controls()

func _layout_card(parts: Dictionary, at: Vector2, width: float) -> void:
	var k := unit
	parts.card.size = Vector2(width, well.size.y - 8.0 * k)
	parts.card.position = at
	parts.card.add_theme_stylebox_override("focus", PopupSkin.focus_ring(14.0 * k, k))
	parts.thumb.size = Vector2(width - 4.0 * k, 66.0 * k)
	parts.thumb.position = Vector2(2.0, 2.0) * k
	parts.thumb.queue_redraw()
	parts.name.add_theme_font_size_override("font_size", maxi(8, roundi(13.0 * k)))
	parts.name.size = Vector2(width, 18.0 * k)
	parts.name.position = Vector2(0, 69.0 * k)

## Scrolls the machines to an offset in kit px, kept within the row.
func _scroll_shelf(to: float) -> void:
	var ids := _machine_ids()
	shelf_at = clampf(to, 0.0, maxf(0.0, ids.size() * (CARD + CARD_GAP) - CARD_GAP - shelf.size.x / unit))
	for i in ids.size(): cards[ids[i]].card.position.x = (i * (CARD + CARD_GAP) - shelf_at) * unit

## Brings a card that takes the keyboard focus fully into view.
func _show_card(id: String) -> void:
	if _finger != -1 or shelf.size.x <= 0.0: return
	var left := _machine_ids().find(id) * (CARD + CARD_GAP)
	if left < shelf_at: _scroll_shelf(left)
	elif left + CARD > shelf_at + shelf.size.x / unit: _scroll_shelf(left + CARD - shelf.size.x / unit)

func _layout_picker() -> void:
	var k := unit
	picker.configure(UiKit.panel(), k)
	var cols := 4
	var step: Vector2 = (PickerCard.SIZE + Vector2(6.0, 6.0)) * k
	var rows := ceili(float(picker_buttons.size()) / cols)
	picker.size = Vector2(cols * step.x + 18.0 * k, 38.0 * k + rows * step.y + 7.0 * k)
	picker_title.position = Vector2(0, 8.0 * k)
	picker_title.size = Vector2(picker.size.x, 24.0 * k)
	picker_title.add_theme_font_size_override("font_size", maxi(8, roundi(15.0 * k)))
	for i in picker_buttons.size():
		picker_buttons[i].fit(k)
		picker_buttons[i].position = Vector2(12.0 * k + (i % cols) * step.x, 38.0 * k + floori(i / float(cols)) * step.y)

## "Dishes N", at the bottom beside the rush control.
func _place_log_pill() -> void:
	var made: int = _book.get("plated", {}).size()
	if int(log_pill.get_meta("count", -1)) != made:
		log_pill.set_meta("count", made)
		log_pill.setup({"glyph": "book", "text": "Dishes  %d" % made, "h": 48.0, "dot": not _book.get("plated_new", []).is_empty()}, unit)
		log_pill.accessibility_name = "Dish log, %d made" % made
		log_pill.position = Vector2(area.position.x + 14.0 * unit, area.end.y - 36.0 * unit - log_pill.size.y)
		news.pill = Rect2(log_pill.position, log_pill.size)
	log_pill.set_dot(not _book.get("plated_new", []).is_empty())

func set_building(on: bool) -> void:
	building = on
	active = null
	close_plater()
	_scroll_shelf(0.0)
	_end_drag()
	_close_picker()
	news.layout(area, _news_top(), unit)
	_refresh_controls()

func select(head: Variant) -> void:
	active = head
	_refresh_controls()

func _refresh_controls() -> void:
	sheet.visible = building
	_place_log_pill()
	log_pill.visible = not building and sheet_for == ""
	rush.visible = log_pill.visible
	_show_rush()
	var label := "Done" if building else "Build"
	if build_pill.label != label:
		build_pill.accessibility_name = label
		build_pill.setup({"glyph": "edit", "text": label}, area.size.x / 390.0 if area.size.x > 0.0 else 1.0)
		build_pill.position.x = area.end.x - 10.0 * area.size.x / 390.0 - build_pill.size.x
	var machine := _active_machine()
	remove_button.disabled = not active is String or not machine.is_empty()
	remove_button.modulate.a = 0.4 if remove_button.disabled else 1.0
	for id in _machine_ids():
		if (cards[id].chip.props.get("tone", "") == "short") != (coins < Kitchen.machine_price(id)): _setup_chip(id)
	_place_actions(machine)
	_place_outlet_tags()
	picker.visible = picker_for >= 0
	if picker_for >= 0:
		var c := Kitchen.connector(kitchen, picker_for)
		for i in picker_buttons.size():
			var item: Variant = picker_items[i]
			picker_buttons[i].put(item != null and not Kitchen.unlocked(item, _caught), c.get("item") == item, item != null and _new_catches().has(Kitchen.catch_of(item)))

## The species whose ingredient no picker has shown yet.
func _new_catches() -> Array:
	var fresh: Array = _book.get("new", [])
	return [] if fresh.is_empty() else _caught.filter(func(id): return fresh.has(str(ExpeditionBook.species(id).recipe)))

## One tag per outlet, over its hatch; out of the way while building.
func _place_outlet_tags() -> void:
	var outlets: Array = kitchen.get("connectors", []).filter(func(c): return c.kind == "out")
	while outlet_tags.size() < outlets.size():
		var tag := UiOutletTag.new()
		var index := outlet_tags.size()
		tag.pressed.connect(func(): _pipe_from(index))
		add_child(tag); move_child(tag, sheet.get_index())
		outlet_tags.append(tag)
	for i in outlet_tags.size():
		var tag: UiOutletTag = outlet_tags[i]
		tag.visible = i < outlets.size() and i < _outs.size() and not building and sheet_for == ""
		if not tag.visible: continue
		var c: Dictionary = outlets[i]
		var state := [key, str(_outs[i].to), area, cell, int(c.id)]
		if tag.get_meta("state", []) == state: continue
		tag.set_meta("state", state)
		var hatch := _hatch_at(c) - Vector2(0, 0.25 * cell)
		var inward := {"W": Vector2(0.5, 0), "E": Vector2(-0.5, 0), "N": Vector2(0, 0.75), "S": Vector2(0, -0.45)}
		tag.place(i, key, str(_outs[i].to), hatch + inward[c.wall] * cell, c.wall, area, unit)

func _pipe_from(outlet: int) -> void:
	tapped.emit()
	pipe_requested.emit(outlet)

## The selected machine, or {}.
func _active_machine() -> Dictionary:
	return kitchen.get("machines", {}).get(active, {}) if active is String else {}

## Turn and Sell float above the selected machine, clear of the lit tiles beside
## its middle, or below it when that would reach the HUD.
func _place_actions(machine: Dictionary) -> void:
	var shown := building and drag.is_empty() and not machine.is_empty()
	turn_button.visible = shown and machine.axis != "o"
	sell_button.visible = shown
	plates_button.visible = shown and machine.id == "plater" and int(machine.level) + 1 < Kitchen.balance().plates.size()
	if not shown: return
	var price := UiMotion.grouped(Kitchen.worth_of(machine))
	if sell_button.cost != price:
		sell_button.cost = price
		sell_button.accessibility_name = "Sell the selected machine for %s" % price
	var gap := 8.0 * unit
	var first: GameButton = plates_button if plates_button.visible else turn_button
	var beside := first.size.x + gap if first.visible else 0.0
	var width := beside + sell_button.size.x
	var at := tile_base(active)
	var block := _block_rect(active, machine.axis)
	var top := minf(at.y - 2.05 * cell, block.position.y - (float(HIGH.get(machine.id, 0.0)) + 0.1) * cell) - 50.0 * unit
	if top < pier.position.y + pier.size.y + gap: top = block.end.y + 1.2 * cell
	first.position = Vector2(clampf(at.x - width * 0.5, area.position.x + gap, area.end.x - gap - width), top)
	sell_button.position = Vector2(first.position.x + beside, top)

# ---------------------------------------------------------------- geometry

func base(x: float, y: float) -> Vector2:
	return origin + Vector2((x + 0.5) * cell, (y + 0.5) * cell)

func tile_base(k: String) -> Vector2:
	var p := Kitchen.xy(k)
	return base(p.x, p.y)

## The floor a machine covers, on screen.
func _block_rect(mid: String, axis: String) -> Rect2:
	var half := Vector2(0.5, 0.5) * cell
	var out := Rect2(tile_base(mid) - half, half * 2.0)
	for k in Kitchen.block_of(mid, axis): out = out.merge(Rect2(tile_base(k) - half, half * 2.0))
	return out

func deck() -> float: return DECK_PX * cell / 128.0

func _south() -> float: return N - 0.5 + 0.13

func _hatch_at(c: Dictionary) -> Vector2:
	if c.is_empty(): return base(3, 3)
	var at := int(c.at)
	match str(c.wall):
		"N": return base(at, -0.5 - 0.36)
		"S": return base(at, _south())
		"W": return Vector2(origin.x - 0.2 * cell, base(0, at).y)
	return Vector2(origin.x + N * cell + 0.2 * cell, base(0, at).y)

## The screen point a head or target names.
func point_for(head: Variant) -> Vector2:
	if head is String: return tile_base(head)
	return _hatch_at(Kitchen.connector(kitchen, int(head)))

func _tile_at(p: Vector2) -> String:
	var x := floori((p.x - origin.x) / cell)
	var y := floori((p.y - origin.y) / cell)
	return Kitchen.key(x, y) if x >= 0 and y >= 0 and x < N and y < N else ""

## A tile's raised piece reaches DECK above its floor tile: a point names the raised tile first.
func _piece_tiles(p: Vector2) -> Array:
	var out: Array = []
	for k in [_tile_at(p + Vector2(0, deck())), _tile_at(p)]:
		if k != "" and not out.has(k): out.append(k)
	return out

func connector_at_point(p: Vector2) -> int:
	var best := -1
	var distance := INF
	for c in kitchen.get("connectors", []):
		var at := _hatch_at(c)
		var d := p - (at - Vector2(0, 0.3 * cell))
		if absf(d.x) < 0.5 * cell and absf(d.y) < 0.62 * cell and d.length_squared() < distance:
			distance = d.length_squared(); best = int(c.id)
	return best

# ---------------------------------------------------------------- ghosts

## What Build shows: the active head's ghosts, or every unconnected inlet's first tile.
func current_ghosts() -> Array:
	if not building or kitchen.is_empty() or not drag.is_empty(): return []
	var out: Array = []
	if active != null:
		for g in Kitchen.ghosts_of(kitchen, active): out.append(g.merged({"head": active}))
		return out
	for c in kitchen.connectors:
		if c.kind != "in": continue
		for g in Kitchen.ghosts_of(kitchen, int(c.id)):
			if g.kind == "build": out.append(g.merged({"head": int(c.id)}))
	return out

func _ghost_at(p: Vector2, hatch: int) -> Dictionary:
	var gs := current_ghosts()
	for k in _piece_tiles(p):
		for g in gs:
			if g.kind != "outlet" and g.to == k: return g
		if Kitchen.machine_at(kitchen, k) != "": break  # its raised body hides the tile behind
	for g in gs:
		if g.kind == "outlet" and hatch >= 0 and int(g.to) == hatch: return g
	return {}

## The belt or machine a point is on, as a tile.
func _belt_at(p: Vector2) -> String:
	for k in _piece_tiles(p):
		if kitchen.get("belts", {}).has(k) or Kitchen.machine_at(kitchen, k) != "": return k
	return ""

# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	# The project makes touches from the mouse, so touches are all there is.
	if event is InputEventScreenTouch:
		accept_event()
		if event.pressed:
			if _finger != -1: return
			_finger = event.index
			_press = event.position
			_grab = _machine_under(event.position)
			if _grab != "": _grab_offset = tile_base(_grab) - event.position
		elif event.index == _finger:
			_finger = -1
			if not drag.is_empty():
				if event.canceled: _end_drag()
				else: _drop()
			elif not event.canceled and event.position.distance_to(_press) < TAP_SLOP * unit: tap(event.position)
	elif event is InputEventScreenDrag and event.index == _finger:
		accept_event()
		if drag.is_empty() and _grab != "" and kitchen.machines.has(_grab) and event.position.distance_to(_press) > DRAG_SLOP * unit:
			var machine: Dictionary = kitchen.machines[_grab]
			_begin_drag(machine.id, _grab, machine.axis)
		if not drag.is_empty(): _aim(event.position + _grab_offset)

## Escape closes what is open, as Android Back does.
func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		if not back(): leave_requested.emit()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and tip != null:
		_finger = -1
		_swiping = false
		_end_drag()

# ---------------------------------------------------------------- dragging machines

## The machine a finger in Build picks up: whatever raised piece it is on.
func _machine_under(p: Vector2) -> String:
	if not building: return ""
	var tiles := _piece_tiles(p)
	return Kitchen.machine_at(kitchen, tiles[0]) if not tiles.is_empty() else ""

## A finger on the machines' row: `id` is the card it is on ("" between them).
func _card_input(id: String, event: InputEvent) -> void:
	var control: Control = cards[id].card if id != "" else shelf
	if id != "" and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		control.accept_event()
		_place_at_first_clear(id)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		control.accept_event()
		_scroll_shelf(shelf_at + (-40.0 if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 40.0))
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	control.accept_event()
	var at: Vector2 = get_global_transform().affine_inverse() * control.get_global_transform() * event.position
	if event is InputEventScreenTouch and event.pressed:
		if _finger != -1: return
		_finger = event.index
		_press = at
		_grab = ""
		_swiping = false
		_close_picker()
	elif event.index != _finger: return
	elif event is InputEventScreenDrag:
		if _swiping:
			_scroll_shelf(_swipe_from - (at.x - _press.x) / unit)
			return
		if drag.is_empty():
			var way := at - _press
			if way.length() <= DRAG_SLOP * unit: return
			if id == "" or absf(way.x) > absf(way.y):
				# Sideways scrolls the row, from here so it doesn't jump by the slop.
				_swiping = true
				_press = at
				_swipe_from = shelf_at
				return
			if coins < Kitchen.machine_price(id):
				_finger = -1
				say("Not enough cash", true, _above_sheet(at))
				return
			_begin_drag(id, "", Kitchen.axes_of(id)[0])
		_aim(at)
		lift_layer.visible = drag.at == ""
		lift_layer.position = at - lift_layer.size * Vector2(0.5, 0.7)
	else:
		_finger = -1
		var swiped := _swiping
		_swiping = false
		if event.canceled: _end_drag()
		elif not drag.is_empty(): _drop()
		elif not swiped and id != "" and at.distance_to(_press) < TAP_SLOP * unit: say("Drag the %s onto the floor" % Kitchen.machine_name(id), false, _above_sheet(at))

## Where a tip about the sheet points: just over the instruction above it.
func _above_sheet(at: Vector2) -> Vector2: return Vector2(at.x, sheet.position.y - 14.0 * unit)

func _begin_drag(id: String, from: String, axis: String) -> void:
	active = null
	_close_picker()
	drag = {"id": id, "from": from, "axis": axis, "at": "", "ok": false}
	_drag_after = {}
	lift_layer.size = LIFT.get(id, Vector2(110.0, 110.0)) * unit
	lift_layer.queue_redraw()
	if tip.visible: _tip_seconds = 0.0; tip.dismiss()
	_refresh_controls()

func _end_drag() -> void:
	if drag.is_empty() and _drag_after.is_empty(): return
	drag = {}
	_drag_after = {}
	ghost_layer.hide()
	lift_layer.hide()
	_refresh_controls()

## Points the dragged machine at the floor: its middle snaps to the nearest tile
## that keeps it inside the walls. Off the floor it lets go of the room.
func _aim(p: Vector2) -> void:
	var f := (p - origin) / cell - Vector2(0.5, 0.5)
	var at := ""
	if f.x >= -1.2 and f.y >= -1.2 and f.x <= N + 0.2 and f.y <= N + 0.2:
		var axes := Kitchen.axes_of(drag.id)
		if axes.size() > 1: drag.axis = _axis_at(f, axes)
		at = _snapped(f, drag.axis)
	if at == drag.at and drag.get("shown", "") == drag.axis: return
	drag.at = at
	drag.shown = drag.axis
	drag.ok = at != "" and Kitchen.fits(kitchen, at, drag.axis, drag.from)
	ghost_layer.visible = at != ""
	if at == "": return
	_drag_after = _after_drop()
	ghost_layer.queue_redraw()

## The way round a dragged machine would stand. A new one turns to suit the belt under
## it. So does a station moved to another tile, keeping its way round when that suits as
## well: its body would take up belt otherwise. A moved Join keeps its way round.
func _axis_at(f: Vector2, axes: Array) -> String:
	var now: String = kitchen.machines[drag.from].axis if drag.from != "" else ""
	var tile := _snapped(f, "h" if axes.has("h") else "o")
	if now != "" and (drag.id == "join" or tile == drag.from): return now
	var best := Kitchen.best_axis(kitchen, drag.id, tile, now, drag.from)
	if best != "": return best
	for axis in axes:
		if axes.has("h") or _snapped(f, axis) == tile: return axis
	return axes[0]

## The nearest own tile that keeps the whole block inside the walls.
static func _snapped(f: Vector2, axis: String) -> String:
	var low := Vector2i.ZERO
	var high := Vector2i.ZERO
	for k in Kitchen.block_of("3,3", axis):
		var d := Kitchen.xy(k) - Vector2i(3, 3)
		low = low.min(d); high = high.max(d)
	return Kitchen.key(clampi(roundi(f.x), -low.x, N - 1 - high.x), clampi(roundi(f.y), -low.y, N - 1 - high.y))

## The kitchen as the drop would leave it, with no plates; where it does not
## fit, only the machine on bare belt.
func _after_drop() -> Dictionary:
	var after := {"tick": 0, "connectors": kitchen.connectors, "belts": {}, "plates": {}, "machines": {}}
	if drag.ok:
		after.belts = kitchen.belts.duplicate(true)
		after.machines = kitchen.machines.duplicate(true)
		if drag.from != "": Kitchen.move_machine(after, drag.from, drag.at, drag.axis)
		else: Kitchen.place_machine(after, drag.id, drag.at, drag.axis)
		after.machines[drag.at].work = null
	else:
		Kitchen.place_machine(after, drag.id, drag.at, drag.axis)
	return after

func _drop() -> void:
	var d := drag
	_end_drag()
	if d.at == "": return
	tapped.emit()
	if not d.ok:
		say("Another machine is in the way", true, tile_base(d.at))
		if d.from != "": select(d.from)
		return
	var result: Dictionary
	if d.from != "": result = _send({"type": "kitchen_machine_move", "kitchen": key, "tile": d.from, "to": d.at, "axis": d.axis})
	else: result = _send({"type": "kitchen_machine_place", "kitchen": key, "machine": d.id, "tile": d.at, "axis": d.axis})
	if not result.get("ok", false):
		say(str(result.get("why", "It can't go there")), true, tile_base(d.at))
		return
	if d.from == "": _rises.append({"at": tile_base(d.at), "amount": -Kitchen.machine_price(d.id), "t": _time})
	select(result.mid)

## From the keyboard: the first clear spot from the middle of the floor out.
func _place_at_first_clear(id: String) -> void:
	var spots: Array = []
	for y in N:
		for x in N: spots.append(Vector2i(x, y))
	spots.sort_custom(func(a, b): return (a - Vector2i(3, 3)).length_squared() < (b - Vector2i(3, 3)).length_squared())
	for p in spots:
		var axis := Kitchen.best_axis(kitchen, id, Kitchen.key(p.x, p.y))
		if axis == "": continue
		_begin_drag(id, "", axis)
		drag.at = Kitchen.key(p.x, p.y)
		drag.ok = true
		_drop()
		return
	say("No room for another machine", true, _above_sheet(area.get_center()))

func turn_active() -> void:
	if _active_machine().is_empty(): return
	tapped.emit()
	var at := tile_base(active)
	var result := _send({"type": "kitchen_machine_turn", "kitchen": key, "tile": active})
	if result.get("ok", false): select(result.mid)
	else: say(str(result.get("why", "It can't turn here")), true, at)

func sell_active() -> void:
	if _active_machine().is_empty(): return
	tapped.emit()
	var at := tile_base(active)
	var result := _send({"type": "kitchen_machine_sell", "kitchen": key, "tile": active})
	if not result.get("ok", false): return
	_rises.append({"at": at, "amount": int(result.refund), "t": _time})
	select(null)

# ---------------------------------------------------------------- tapping

## One tap on the room, in this control's coordinates.
func tap(p: Vector2) -> void:
	_close_picker()
	var hatch := connector_at_point(p)
	if building:
		# A ghost first: it covers whatever is under it.
		var g := _ghost_at(p, hatch)
		if not g.is_empty(): _lay(g); return
		if hatch >= 0:
			var c := Kitchen.connector(kitchen, hatch)
			if c.kind != "in": select(null)
			elif active is int and int(active) == hatch: select(null)
			else: select(hatch)
			return
		var piece := _belt_at(p)
		if piece != "" and Kitchen.machine_at(kitchen, piece) != "": piece = Kitchen.machine_at(kitchen, piece)
		if piece == "" or (active is String and active == piece): select(null)
		else: select(piece)
		return
	if hatch >= 0:
		if Kitchen.connector(kitchen, hatch).kind == "in":
			tapped.emit()
			_open_picker(hatch)
		else: _pipe_from(Kitchen.outlet_index(kitchen, hatch))
		return
	var piece := _belt_at(p)
	var mid := Kitchen.machine_at(kitchen, piece) if piece != "" else ""
	if mid != "" and kitchen.machines[mid].id == "plater":
		tapped.emit()
		open_plater(mid)
	else: close_plater()

func _lay(g: Dictionary) -> void:
	tapped.emit()
	var result := _send({"type": "kitchen_draw", "kitchen": key, "from": g.head, "to": g.to})
	if not result.get("ok", false):
		say(str(result.get("why", "Can't lay belt there")), true, point_for(g.to))
		return
	if g.kind == "build": select(g.to)
	else:
		select(null)
		var told := "Runs into the outlet"
		if g.kind == "joint":
			var mid := Kitchen.machine_at(kitchen, g.to)
			told = "Joined" if mid == "" else "Runs into the %s" % Kitchen.machine_name(kitchen.machines[mid].id)
		say(told, false, point_for(g.to))

func remove_active() -> void:
	if not active is String or not _active_machine().is_empty(): return
	tapped.emit()
	var back: Variant = Kitchen.feeder_of(kitchen, active)
	if _send({"type": "kitchen_erase", "kitchen": key, "tile": active}).get("ok", false): select(back)

func _open_picker(id: int) -> void:
	close_plater()
	picker_for = id
	var c := Kitchen.connector(kitchen, id)
	var h := _hatch_at(c)
	# Beside the inlet, never over it: below a hatch in the top half, above one lower down.
	var below: bool = c.wall == "N" or (c.wall != "S" and int(c.at) <= 3)
	picker.position = Vector2(clampf(h.x - picker.size.x * 0.5, area.position.x + 8.0 * unit, area.end.x - 8.0 * unit - picker.size.x),
		h.y + 0.5 * cell if below else h.y - 1.2 * cell - picker.size.y)
	_refresh_controls()
	queue_redraw()

func _close_picker() -> void:
	if picker_for < 0: return
	picker_for = -1
	_refresh_controls()
	if not _new_catches().is_empty(): _send({"type": "ingredients_seen"})

func _pick(item: Variant) -> void:
	if picker_for < 0: return
	if item != null and not Kitchen.unlocked(item, _caught):
		var card: PickerCard = picker_buttons[picker_items.find(item)]
		say("Catch it on a dive first", false, picker.position + card.position + Vector2(card.size.x * 0.5, 0))
		return
	tapped.emit()
	_send({"type": "kitchen_set_inlet", "kitchen": key, "id": picker_for, "item": item})
	_close_picker()

## Sends a command; the game refreshes this screen with the kitchen it leaves.
func _send(request: Dictionary) -> Dictionary:
	if not dispatch.is_valid(): return {"ok": false, "reason": "no_session"}
	return dispatch.call(request)

func say(text_value: String, warn := false, at := Vector2.INF) -> void:
	if at == Vector2.INF: at = area.get_center()
	tip.setup({"text": text_value, "warn": warn, "below": false}, unit)
	tip.position = Vector2(clampf(at.x - tip.size.x * 0.5, area.position.x + 8.0 * unit, area.end.x - 8.0 * unit - tip.size.x), at.y - tip.size.y - 26.0 * unit)
	tip.accessibility_name = text_value
	_tip_seconds = 2.0
	tip.show(); tip.appear()

## The callout on screen ("" when none), for tests.
func tip_text() -> String:
	return tip._text if tip.visible and _tip_seconds > 0.0 else ""

func _process(delta: float) -> void:
	if not visible: return
	_time += delta
	_dim = move_toward(_dim, DIM if building else 1.0, delta * 4.0) if not reduced_motion else (DIM if building else 1.0)
	if _tip_seconds > 0.0:
		_tip_seconds -= delta
		if _tip_seconds <= 0.0: tip.dismiss()
	if ghost_layer.visible:
		ghost_layer.material.set_shader_parameter("tint", CYAN if drag.ok else RED)
		ghost_layer.material.set_shader_parameter("amount", (0.36 if drag.ok else 0.7) + 0.06 * sin(_time * 4.0))
	var bins := {}
	for g in current_ghosts():
		if g.kind != "joint" or not Kitchen.is_bin(kitchen, g.to): continue
		var from: String = Kitchen.connector(kitchen, int(g.head)).wall if not g.head is String else ""
		for s in Kitchen.SIDES:
			if g.head is String and Kitchen.step(g.to, s) == g.head: from = s
		bins[g.to] = kitchen.belts[g.to].ins + [from]
	if bins != _joint_bins:
		_joint_bins = bins
		joint_layer.visible = not bins.is_empty()
		joint_layer.queue_redraw()
	if joint_layer.visible: joint_layer.material.set_shader_parameter("amount", 0.42 + 0.1 * sin(_time * 4.0))
	for mid in kitchen.get("machines", {}):
		var machine: Dictionary = kitchen.machines[mid]
		if machine.work == null or machine.id != "plater" or _into_work(machine) <= REVEAL: continue
		if _shone.get(mid, -1) == int(machine.work.began): continue
		_shone[mid] = int(machine.work.began)
		_bursts.append({"tile": mid, "level": int(machine.work.level), "t": _time})
	_bursts = _bursts.filter(func(b): return _time - float(b.t) < BURST)
	_heat = lerpf(_heat, 1.0 if _rushing() else 0.0, minf(1.0, delta * 7.0))
	_land_sparks()
	queue_redraw()

# ---------------------------------------------------------------- drawing

func _seconds() -> float: return 0.0 if reduced_motion else _time

func _sprite(identity: String, at: Vector2, direction := "S", seconds := 0.0, tint := Color.WHITE, grow := 1.0) -> void:
	var drawn: Array = art.frame_draw(identity, "static", direction, seconds)
	if drawn.is_empty(): return
	var registered: Rect2 = art.registered_rect(identity, at, cell * grow, "static", direction)
	var trim: Rect2 = drawn[2]
	var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
	_canvas.draw_texture_rect_region(drawn[0], target, drawn[1], Color(tint, tint.a * _dimmer), false)
	if _canvas != self: _canvas.held.append(drawn[0])

## A kit piece: "floor-S" is kitchen-floor facing S.
func _kit(id: String, at: Vector2, tint := Color.WHITE) -> void:
	_sprite("kitchen-" + id.left(id.length() - 2), at, id.right(1), 0.0, tint)

func _faded(fn: Callable) -> void:
	var keep := _dimmer
	_dimmer = _dim
	fn.call()
	_dimmer = keep

## A tile's drawing: [kit shape, direction, still] or ["junction"].
func shape_of(k: String, st: Dictionary) -> Array:
	var b := Kitchen.belt_view(st, k)
	var links := Kitchen.links_of(b)
	if links.size() >= 3: return ["junction"]
	var travel_in := ""
	var travel_out := ""
	var still := false
	if b.ins.size() == 1 and b.outs.size() == 1:
		travel_in = Kitchen.OPP[b.ins[0]]; travel_out = b.outs[0]
	elif links.size() == 2:
		travel_in = Kitchen.OPP[links[0]]; travel_out = links[1]; still = true
	elif b.ins.size() == 1: return ["belt-end-e", RUN[Kitchen.OPP[b.ins[0]]], false]
	elif b.outs.size() == 1: return ["belt-start-e", RUN[b.outs[0]], false]
	else: return ["belt-straight-e", "S", true]
	if travel_in == travel_out: return ["belt-straight-e", RUN[travel_out], still]
	if travel_in == Kitchen.OPP[travel_out]: return ["belt-straight-e", RUN[travel_out], true]
	var corner: Array = CORNER["%s:%s" % [NAME[travel_in], NAME[travel_out]]]
	return [corner[0], corner[1], still]

func _belt_tile(k: String, at: Vector2, seconds: float, st: Dictionary, tint := Color.WHITE) -> void:
	var shape := shape_of(k, st)
	if shape[0] == "junction":
		var b := Kitchen.belt_view(st, k)
		_sprite(BeltJunction.body_id(b.ins, b.outs), at, "S", 0.0, tint)
		BeltJunction.draw_decks(_canvas, art, at, cell, b.ins, b.outs, seconds, tint)
		BeltJunction.draw_corners(_canvas, art, at, cell, b.ins, b.outs, false, seconds, tint)
		BeltJunction.draw_seams(_canvas, at, cell, b.ins, b.outs, tint)
		for lip in BeltJunction.closed_lips(b.ins, b.outs): _sprite(str(lip[0]), at, str(lip[1]), 0.0, tint)
		BeltJunction.draw_corners(_canvas, art, at, cell, b.ins, b.outs, true, seconds, tint)
		return
	var parts := SeatArt.belt_parts(str(shape[0]), str(shape[1]))
	if parts.is_empty(): return
	var direction := str(shape[1])
	_sprite(str(parts.body), at, direction, 0.0, tint)
	_sprite(str(parts.deck), at, direction, 0.0 if shape[2] else seconds, tint)
	for part in parts.lips: _sprite(str(parts.lips[part]), at, direction, 0.0, tint)

## Food on its paper, or on a plate of `level`, with its glints (PlateArt). A set no
## recipe allows is mush.
func _plate(on: Array, at: Vector2, alpha := 1.0, level := Kitchen.PAPER) -> void:
	var p := at - Vector2(0, deck())
	var tint := Color(1, 1, 1, alpha)
	if Kitchen.ruined(on):
		_kit("plate-ruined-S", p, tint)
		_fumes(p, alpha)
		return
	for layer in PlateArt.layers(art, on, level): _sprite(layer[0], p - Vector2(0, float(layer[1]) * cell), "S", 0.0, tint, layer[2])
	if level >= 0: PlateArt.glints(_canvas, p, cell, level, _seconds(), p.x / unit * 0.003, alpha * _dimmer, reduced_motion)

## The plate on a tile. One a station is working on changes part way through, the
## Sear's little by little.
func _tile_plate(k: String, p: Dictionary, at: Vector2) -> void:
	var machine: Dictionary = kitchen.machines.get(k, {})
	if not Kitchen.is_station(kitchen, k) or machine.work == null: _plate(p.on, at, 1.0, int(p.get("level", Kitchen.PAPER))); return
	var e := _into_work(machine)
	if machine.id != "sear" or Kitchen.ruined(machine.work.on):
		if e < float(SWAP[machine.id]): _plate(machine.work.was, at)
		else: _plate(machine.work.on, at, 1.0, int(machine.work.get("level", Kitchen.PAPER)))
		return
	_plate(machine.work.was, at)
	if e > 1.2: _plate(machine.work.on, at, _smooth((e - 1.2) / 1.3))

## Three wavy wisps rising off a ruined plate.
func _fumes(p: Vector2, alpha: float) -> void:
	var t := _seconds()
	for i in 3:
		var f := fmod(t * 0.55 + i / 3.0, 1.0)
		var a := alpha * _dimmer * sin(f * PI)
		var line := PackedVector2Array()
		for j in 9: line.append(p + Vector2((i - 1) * 0.12 + sin(j * 0.9 + t * 3.0 + i * 2.0) * 0.03, -0.12 - f * 0.34 - j * 0.022) * cell)
		_canvas.draw_polyline(line, Color(Color("3b2a45"), a), 4.4 * unit, true)
		_canvas.draw_polyline(line, Color(Color("d3e05c"), a), 2.4 * unit, true)

static func join_kit() -> Dictionary: return PlateArt.kit()

# ---------------------------------------------------------------- machines

func _machine_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	match str(st.machines[mid].id):
		"bin": return _bin_items(st, mid, alpha)
		"join": return _join_items(st, mid, alpha)
	return _station_items(st, mid, alpha)

## Runs `fn` with the canvas turned and scaled about a point.
func _about(pivot: Vector2, angle: float, grow: Vector2, fn: Callable) -> void:
	_canvas.draw_set_transform_matrix(Transform2D(angle, grow, 0.0, pivot) * Transform2D(0.0, -pivot))
	fn.call()
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

## Seconds since a plate set off for its Bin.
func _dropping_for(d: Dictionary) -> float:
	return (int(kitchen.tick) - int(d.tick) + _beat) * float(Kitchen.balance().tick_seconds)

## The ramps over a Bin's rim, back to front.
func _chutes(sides: Array, at: Vector2, tint := Color.WHITE) -> void:
	for s in ["N", "W", "E", "S"]:
		if sides.has(s): _kit("bin-chute-" + s, at, tint)

## A Bin: one can, which bumps as a plate lands in it, and its still ramps.
func _bin_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	var at := tile_base(mid)
	var bump := 0.0
	if not reduced_motion:
		for d in _dropping:
			if d.tile != mid: continue
			var e := (_dropping_for(d) - float(Kitchen.balance().tick_seconds) - DROP * 0.6) / BUMP
			if e > 0.0 and e < 1.0: bump = maxf(bump, sin(e * PI))
	return [[Kitchen.xy(mid).y, 1.0, func():
		_about(at + Vector2(0, 0.36 * cell), 0.0, Vector2(1.0 + 0.05 * bump, 1.0 - 0.06 * bump), func(): _kit("bin-S", at, Color(1, 1, 1, alpha)))
		_chutes(st.belts[mid].ins, at, Color(1, 1, 1, alpha))]]

## Plates on their way into a Bin: off the belt over the rim, then down, shrinking
## and fading as they sink (only fading under reduced motion).
func _dropping_items() -> Array:
	var slide := float(Kitchen.balance().tick_seconds)
	_dropping = _dropping.filter(func(d): return Kitchen.is_bin(kitchen, d.tile) and _dropping_for(d) < slide + DROP + BUMP)
	var out: Array = []
	for d in _dropping:
		var e := _dropping_for(d)
		var sunk := clampf((e - slide) / DROP, 0.0, 1.0)
		if sunk >= 1.0: continue
		var at := _plate_point(d.tile, d, _smooth(e / slide))
		var row := maxi(Kitchen.xy(d.tile).y, roundi((at.y - origin.y) / cell - 0.5))
		var g := sunk * sunk
		var turn := 0.0 if reduced_motion else g
		var p := at + Vector2(0, turn * 0.2 * cell)
		out.append([row, 2.0, func(): _faded(func():
			_about(p - Vector2(0, deck()), turn * 0.5, Vector2.ONE * (1.0 - 0.35 * turn), func(): _plate(d.on, p, 1.0 - g, d.level)))])
	return out

# ---------------------------------------------------------------- the stations

## A station as draw items. Its work tile is built of the Join's pieces: the steel block,
## amber rails on the open sides no belt uses, posts at the corners clear of the body. The
## body stands on its own floor and what works on the plate hangs over it.
func _station_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	var machine: Dictionary = st.machines[mid]
	var id: String = machine.id
	var axis: String = machine.axis
	var tint := Color(1, 1, 1, alpha)
	var m := Kitchen.xy(mid)
	var at := tile_base(mid)
	var links := Kitchen.links_of(st.belts[mid])
	var free := Kitchen.free_sides(axis)
	var body := Kitchen.body_of(mid, axis)
	var out: Array = [[m.y, -0.5, func(): _kit("join-base-S", at, tint)]]
	for s in free:
		if links.has(s): continue
		out.append([m.y, RAIL_ORDER[s], func():
			if s == "S": _kit("join-skirt-S", at, tint)
			_kit("join-rail-" + s, at, tint)])
	if id == "wasabi":
		out.append([m.y, 1.0, func(): _kit("join-frame-back-S", at, tint)])
		out.append([m.y, 2.9, func(): _kit("wasabi-bar-S", at, tint)])
		out.append([m.y, 3.0, func(): _kit("wasabi-tool-S", at - Vector2(0, _tool_up(st, mid) * HEIGHT * cell), tint)])
		out.append([m.y, 3.2, func(): _kit("join-frame-front-S", at, tint)])
		return out
	if id == "plater":
		out.append([m.y, 1.0, func(): _kit("join-frame-back-S", at, tint)])
		out.append([m.y, 3.0, func(): _kit("plater-dome-%s-S" % Kitchen.balance().plates[int(machine.level)].id, at - Vector2(0, _tool_up(st, mid) * HEIGHT * cell), tint)])
		out.append([m.y, 3.2, func(): _kit("join-frame-front-S", at, tint)])
		return out
	var corner := float(join_kit().frameCorner)
	for v in ["N", "S"]:
		for h in ["W", "E"]:
			if not free.has(v) or not free.has(h): continue
			var post := base(m.x + corner * Kitchen.VEC[h].x, m.y + corner * Kitchen.VEC[v].y)
			out.append([m.y, 0.5 if v == "N" else 2.6, func(): _kit("join-post-back-S" if v == "N" else "join-post-S", post, tint)])
	var front := m.y
	for k in body: front = maxi(front, Kitchen.xy(k).y)
	if id == "press":
		var way: String = PRESS_WAY[axis]
		out.append([Kitchen.xy(body[0]).y, 1.0, func(): _kit("press-side-a-" + way, tile_base(body[0]), tint)])
		out.append([Kitchen.xy(body[1]).y, 1.05, func(): _kit("press-side-b-" + way, tile_base(body[1]), tint)])
		out.append([Kitchen.xy(body[2]).y, 1.1, func(): _kit("press-tower-S", tile_base(body[2]), tint)])
		out.append([front, 3.3, func(): _kit("press-tool-S", at - Vector2(0, _tool_up(st, mid) * HEIGHT * cell), tint)])
		out.append([front, 3.4, func(): _kit("press-arm-" + way, at, tint)])
		return out
	out.append([Kitchen.xy(body[0]).y, 1.0, func(): _kit(id + "-body-S", tile_base(body[0]), tint)])
	out.append([front, 3.4, func(): _kit("%s-arm-%s" % [id, axis], at, tint)])
	if machine.work == null: return out
	if id == "sear": out.append([front, 3.3, func(): _flame(at, _into_work(machine), alpha)])
	elif not reduced_motion: out.append([front, 3.5, func(): _pour(at, axis, _into_work(machine), alpha)])
	return out

## How far up a tool is, in cells from where it is modelled. The plate slides in over the
## first tick; then the Wasabi dabs it, and the Press falls, holds and lifts.
func _tool_up(st: Dictionary, mid: String) -> float:
	var machine: Dictionary = st.machines[mid]
	var rest: float = REST[machine.id]
	if machine.work == null: return rest
	var e := _into_work(machine)
	if machine.id == "plater":
		if reduced_motion: return 0.0 if e >= 1.0 and e < 2.3 else rest
		# Down over the food, a rattle, then up off the plate.
		return rest * (1.0 - _smooth((e - 0.75) / 0.5) + _smooth((e - 2.05) / 0.6)) + (absf(sin(e * 12.0)) * 0.025 if e > 1.3 and e < 2.0 else 0.0)
	var low := 0.03 if machine.id == "wasabi" else -0.18
	if reduced_motion: return low if e >= 1.0 and e < 2.6 else rest
	if e < 1.0: return rest
	if machine.id == "wasabi": return minf(rest, rest * (1.0 - _smooth((e - 1.0) / 0.6) + _smooth((e - 2.0) / 0.8)) + low)
	var down := clampf((e - 1.0) / 0.45, 0.0, 1.0)
	return rest - (rest - low) * (down * down - _smooth((e - 2.2) / 0.75))

## The reveal: gold light and stars flying out as the dome lifts off the plate (only the
## light under reduced motion). `f` runs 0 to 1.
func _burst(p: Vector2, level: int, f: float) -> void:
	if _shine == null:
		_shine = GradientTexture2D.new(); _shine.width = 64; _shine.height = 64
		_shine.fill = GradientTexture2D.FILL_RADIAL; _shine.fill_from = Vector2(0.5, 0.5); _shine.fill_to = Vector2(1.0, 0.5)
		_shine.gradient = Gradient.new(); _shine.gradient.colors = PackedColorArray([Color(1.0, 0.941, 0.706, 0.95), Color(1.0, 0.843, 0.353, 0.0)])
	var reach := Vector2(0.75, 0.75) * cell
	_canvas.draw_texture_rect(_shine, Rect2(p - reach, reach * 2.0), false, Color(1, 1, 1, _dimmer * (1.0 - f)))
	if reduced_motion: return
	var out := 1.0 - pow(1.0 - f, 3.0)
	var n := 7 + level
	for i in n:
		var odd := i % 2 == 1
		var r := (0.35 + (0.62 + 0.07 * level) * out * (0.75 if odd else 1.0)) * cell
		var at := p + Vector2.from_angle(i * TAU / n + 0.3) * Vector2(r, r * 0.85)
		PlateArt.star(_canvas, at, (0.13 if odd else 0.2 + 0.015 * level) * cell * (1.0 - f * 0.6), Color(Color.WHITE if odd else GOLDS[level], _dimmer * minf(1.0, 2.2 * (1.0 - f))), f * 1.4 + i)

## The light round a flame.
static func _warm() -> GradientTexture2D:
	if _glow == null:
		_glow = GradientTexture2D.new(); _glow.width = 64; _glow.height = 64
		_glow.fill = GradientTexture2D.FILL_RADIAL; _glow.fill_from = Vector2(0.5, 0.5); _glow.fill_to = Vector2(1.0, 0.5)
		_glow.gradient = Gradient.new(); _glow.gradient.colors = PackedColorArray([Color(1.0, 0.745, 0.275, 0.75), Color(1.0, 0.47, 0.12, 0.0)])
	return _glow

## The Sear's flame: tongues from the burner down onto the plate, and their glow.
func _flame(at: Vector2, e: float, alpha: float) -> void:
	if e < 1.0: return
	var on := _smooth((e - 1.0) / 0.25) * (1.0 - _smooth((e - 2.6) / 0.3))
	if on <= 0.02: return
	var shade := alpha * _dimmer * on
	var t := _seconds()
	var top := at.y - 1.15 * HEIGHT * cell
	var low := at.y - deck() - 0.02 * cell
	var reach := Vector2(0.42, 0.42) * cell
	_canvas.draw_texture_rect(_warm(), Rect2(Vector2(at.x, low) - reach, reach * 2.0), false, Color(1, 1, 1, shade))
	for tongue in [[Color("ff7a1f"), 0.075, 1.0], [Color("ffc23a"), 0.05, 0.86], [Color("fff3c0"), 0.026, 0.62]]:
		var w: float = tongue[1] * cell
		for i in range(-2, 3):
			var lick := 0.86 + 0.16 * sin(t * 21.0 + i * 1.9)
			var x := at.x + i * 0.05 * cell
			var tip_at := Vector2(at.x + i * 0.085 * cell + sin(t * 15.0 + i) * 0.012 * cell, top + (low - top + 0.06 * cell) * tongue[2] * lick * on)
			var bend := top + (tip_at.y - top) * 0.65
			var points := PackedVector2Array()
			for j in 7: points.append(_curve(Vector2(x - w * 0.5, top), Vector2(tip_at.x - w * 1.3, bend), tip_at, j / 6.0))
			for j in range(1, 7): points.append(_curve(tip_at, Vector2(tip_at.x + w * 1.3, bend), Vector2(x + w * 0.5, top), j / 6.0))
			if not Geometry2D.triangulate_polygon(points).is_empty(): _canvas.draw_colored_polygon(points, Color(tongue[0], shade))

static func _curve(a: Vector2, b: Vector2, c: Vector2, f: float) -> Vector2: return a.lerp(b, f).lerp(b.lerp(c, f), f)

## Roe rolling off the spout onto the plate.
func _pour(at: Vector2, side: String, e: float, alpha: float) -> void:
	if e < 1.0 or e > 2.75: return
	var d := Vector2(Kitchen.VEC[side])
	for i in 12:
		var f := (e - 1.0 - i * 0.1) / 0.5
		if f < 0.0 or f > 1.0: continue
		var spread := ((i * 7) % 5 - 2) * 0.026
		var up := 0.95 + 0.1 * f - 0.24 * f * f
		var p := at + (d * 0.32 * (1.0 - f) + Vector2(absf(d.y), absf(d.x)) * spread - Vector2(0, up * HEIGHT)) * cell
		_canvas.draw_circle(p, 0.036 * cell, Color(Color("f2541b"), alpha * _dimmer), true, -1.0, true)
		_canvas.draw_circle(p - Vector2(0.01, 0.012) * cell, 0.013 * cell, Color(Color("ffc08a"), alpha * _dimmer), true, -1.0, true)

# ---------------------------------------------------------------- the Join

## A Join as draw items [row, order, draw], so plates pass between its pieces: a
## steel block under each belt tile, an amber rail on every side no belt uses, a
## post at each outer corner, and over the middle a ring with the cover inside.
func _join_items(st: Dictionary, mid: String, alpha := 1.0) -> Array:
	var axis: String = st.machines[mid].axis
	var tint := Color(1, 1, 1, alpha)
	var m := Kitchen.xy(mid)
	var out: Array = []
	for k in Kitchen.block_of(mid, axis):
		var at := tile_base(k)
		var y := Kitchen.xy(k).y
		var links := Kitchen.links_of(Kitchen.belt_view(st, k))
		out.append([y, -0.5, func(): _kit("join-base-S", at, tint)])
		for s in Kitchen.SIDES:
			if links.has(s): continue
			out.append([y, RAIL_ORDER[s], func():
				if s == "S": _kit("join-skirt-S", at, tint)
				_kit("join-rail-" + s, at, tint)])
	var corner := float(join_kit().frameCorner)
	for post in POSTS[axis]:
		var end := m + (Vector2i(post[2], 0) if axis == "h" else Vector2i(0, post[2]))
		out.append([end.y, 0.5 if post[1] < 0 else 2.6, func(): _kit("join-post-back-S" if post[1] < 0 else "join-post-S", base(end.x + post[0] * corner, end.y + post[1] * corner), tint)])
	var middle := base(m.x, m.y)
	out.append([m.y, 1.0, func(): _kit("join-frame-back-S", middle, tint)])
	out.append([m.y, 3.0, func():
		var c := _cover_at(st, mid)
		_kit("join-cover-S", middle + Vector2(c.x, -c.y * HEIGHT) * cell, tint)])
	out.append([m.y, 3.2, func(): _kit("join-frame-front-S", middle, tint)])
	return out

static func _smooth(f: float) -> float:
	f = clampf(f, 0.0, 1.0)
	return f * f * (3.0 - 2.0 * f)

## Ticks into a machine's work, with this tick's fraction.
func _into_work(machine: Dictionary) -> float:
	return int(kitchen.tick) - int(machine.work.began) + _beat

## Where the cover is, in cells: x across, y up. It waits up in the ring, drops
## over the two plates once they meet, rattles while the Join works, and lifts
## off the merged plate.
func _cover_at(st: Dictionary, mid: String) -> Vector2:
	var up := float(join_kit().coverLift)
	var machine: Dictionary = st.machines[mid]
	if machine.work != null:
		var e := _into_work(machine)
		if reduced_motion: return Vector2(0, 0.0 if e > 0.95 else up)
		var busy := 1.0 if e > 1.0 else 0.0
		return Vector2(busy * sin(e * 23.0) * 0.012, up * (1.0 - _smooth((e - 0.55) / 0.4)) + busy * absf(sin(e * 9.0)) * 0.035)
	var plate: Variant = st.plates.get(mid)
	if plate != null and int(plate.get("made", -1)) == int(st.tick): return Vector2(0, up * _smooth(_beat / 0.6))
	return Vector2(0, up)

## The two plates sliding in under the cover.
func _work_items(mid: String) -> Array:
	var machine: Dictionary = kitchen.machines[mid]
	if machine.id != "join" or machine.work == null: return []
	var e := _into_work(machine)
	if e > 1.0: return []
	var m := Kitchen.xy(mid)
	var far := 1.0 - 0.88 * _smooth(e / 0.9)
	var out: Array = []
	for i in 2:
		var p := Vector2(m) + Vector2(Kitchen.VEC[Kitchen.ENDS[machine.axis][i]]) * far
		var on: Array = machine.work.b if i == 1 else machine.work.a
		out.append([roundi(p.y), 2.0, func(): _faded(func(): _plate(on, base(p.x, p.y)))])
	return out

## A machine alone with its belt, back to front, on whichever canvas is current.
func _draw_machine(st: Dictionary, mid: String) -> void:
	var items := _machine_items(st, mid)
	for k in Kitchen.block_of(mid, st.machines[mid].axis):
		if Kitchen.is_bin(st, k) or not st.belts.has(k): continue
		items.append([Kitchen.xy(k).y, 0.0, func(): _belt_tile(k, tile_base(k), 0.0, st)])
	_draw_items(items)

static func _draw_items(items: Array) -> void:
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for item in items: item[2].call()

## Runs `fn` with the drawing helpers pointed at a layer.
func _on_layer(layer: KitchenLayer, fn: Callable) -> void:
	if art == null: return
	var keep := [cell, origin, _dimmer]
	_canvas = layer
	_dimmer = 1.0
	fn.call()
	_canvas = self
	cell = keep[0]; origin = keep[1]; _dimmer = keep[2]

func _paint_joint_bins(layer: KitchenLayer) -> void:
	_on_layer(layer, func():
		for k in _joint_bins:
			_kit("bin-S", tile_base(k))
			_chutes(_joint_bins[k], tile_base(k)))

## Where the dragged machine would stand, its belt as it would be.
func _paint_drop(layer: KitchenLayer) -> void:
	if drag.is_empty() or _drag_after.is_empty() or drag.at == "": return
	_on_layer(layer, func(): _draw_machine(_drag_after, drag.at))

func _paint_lift(layer: KitchenLayer) -> void: _paint_machine(layer, drag.get("id", "join"))

## A machine's picture, fitted to the layer: a Bin, a level Join with belt running into
## both ends, or a station with belt running through it.
func _paint_machine(layer: KitchenLayer, id: String) -> void:
	_on_layer(layer, func():
		if id == "bin":
			cell = layer.size.y / 1.6
			_kit("bin-S", Vector2(layer.size.x * 0.5, layer.size.y * 0.5 + 0.24 * cell))
			return
		if PICTURE.has(id):
			var box: Array = PICTURE[id]
			cell = minf(layer.size.x / (box[4] - box[3]), layer.size.y / (box[5] + box[6]))
			origin = layer.size * 0.5 + Vector2(-(box[3] + box[4]) * 0.5, (box[5] - box[6]) * 0.5) * cell - Vector2(3.5, 3.5) * cell
			_draw_machine({"tick": 0, "plates": {}, "machines": {"3,3": {"id": id, "axis": box[0], "level": 0, "work": null}},
				"belts": {"3,3": {"ins": [box[1]], "outs": [box[2]]}}}, "3,3")
			return
		cell = minf(layer.size.x / 3.3, layer.size.y / 2.0)
		origin = Vector2(layer.size.x * 0.5, (layer.size.y - 2.0 * cell) * 0.5 + 1.42 * cell) - Vector2(3.5, 3.5) * cell
		var st := {"tick": 0, "plates": {}, "machines": {"3,3": {"id": "join", "axis": "h", "work": null}},
			"belts": {"2,3": {"ins": ["W"], "outs": []}, "3,3": {"ins": [], "outs": []}, "4,3": {"ins": ["E"], "outs": []}}}
		_draw_machine(st, "3,3"))

func _wall_point(k: String, side: String, f := 0.62) -> Vector2:
	return tile_base(k) + Vector2(Kitchen.VEC[side]) * f * cell

func _plate_point(k: String, p: Dictionary, q: float) -> Vector2:
	var to := tile_base(k)
	var from_value := str(p.get("from", k))
	var from := _wall_point(k, from_value.trim_prefix("wall:")) if from_value.begins_with("wall:") else tile_base(from_value)
	return from.lerp(to, q)

func _draw() -> void:
	if kitchen.is_empty() or art == null: return
	art.begin_frame()
	var t := _seconds()
	var q := _beat
	var eased := q * q * (3.0 - 2.0 * q)
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	_faded(func():
		for y in range(N - 1, N + ceili(STREET) + 1):
			for x in range(-1, N + 1): _kit("boardwalk-S", base(x, y)))
	var fade_top := origin.y + (N + STREET - 1.1) * cell
	var fade_end := origin.y + (N + STREET + 0.2) * cell
	var steps := 8
	for i in steps:
		var a := (i + 1.0) / steps
		draw_rect(Rect2(area.position.x, lerpf(fade_top, fade_end, i / float(steps)), area.size.x, (fade_end - fade_top) / steps + 1.0), Color(NIGHT, a))
	draw_rect(Rect2(area.position.x, fade_end, area.size.x, maxf(0.0, size.y - fade_end)), NIGHT)
	_faded(func():
		for y in N:
			for x in N: _kit("floor-S", base(x, y))
		for x in range(-1, N + 1):
			_sprite("backdrop-wall", base(x, -0.5))
			_kit("north-wall-S", base(x, -0.5)))
	var items: Array = []
	var loose := Kitchen.loose_ends(kitchen)
	for k in kitchen.belts:
		if Kitchen.is_bin(kitchen, k) and drag.get("from", "") != k: continue
		var p := Kitchen.xy(k)
		items.append([p.y, 0.0, func(): _belt_tile(k, base(p.x, p.y), t, kitchen)])
	for mid in kitchen.machines:
		items.append_array(_machine_items(kitchen, mid, 0.3 if drag.get("from", "") == mid else 1.0))
		items.append_array(_work_items(mid))
		if not building or not drag.is_empty(): continue
		# An end no belt feeds asks for one.
		for s in Kitchen.ends_of(kitchen.machines[mid].axis):
			var k := Kitchen.step(mid, s)
			if not kitchen.belts[k].ins.is_empty(): continue
			var top := tile_base(k) - Vector2(0.33 * cell, deck() + 0.33 * cell)
			items.append([Kitchen.xy(k).y, 2.2, func(): _drift(Rect2(top, Vector2(0.66, 0.66) * cell), Kitchen.OPP[s], t)])
	var pulse := 0.62 + 0.18 * sin(_time * 4.0)
	for g in current_ghosts():
		if g.kind == "outlet":
			var c := Kitchen.connector(kitchen, int(g.to))
			items.append([_hatch_row(c), 4.6, func(): _beckon(_hatch_at(c), t)])
			continue
		items.append([Kitchen.xy(g.to).y, 1.5, func(): _ghost(g, pulse)])
	for k in kitchen.plates:
		var p: Dictionary = kitchen.plates[k]
		var at := _plate_point(k, p, eased)
		var row := roundi((at.y - origin.y) / cell - 0.5)
		items.append([row, 2.0, func(): _faded(func():
			_streaks(k, p, at)
			_tile_plate(k, p, at))])
	items.append_array(_dropping_items())
	for d in _departing:
		var from := tile_base(d.tile)
		var to := _wall_point(d.tile, d.side, 0.75)
		var at := from.lerp(to, eased)
		if q < 1.0: items.append([Kitchen.xy(d.tile).y, 2.0, func(): _faded(func(): _plate(d.on, at, 1.0 - q * 0.6, d.level))])
	var west_x := origin.x - WALL * cell / 2.0
	var east_x := origin.x + N * cell + WALL * cell / 2.0
	for y in N:
		for x in [west_x, east_x]:
			var at := Vector2(x, base(0, y).y)
			items.append([y, 4.0, func(): _faded(func(): _kit("wall-E" if y % 2 else "wall-post-E", at))])
	var south_hatches := {}
	for c in kitchen.connectors:
		if c.wall == "S": south_hatches[int(c.at)] = true
	for x in N:
		if not south_hatches.has(x): items.append([N, 4.0, func(): _faded(func(): _kit("wall-S" if x % 2 else "wall-post-S", base(x, _south())))])
	items.append([N, 4.0, func(): _faded(func():
		_kit("corner-S", Vector2(west_x, base(0, _south()).y))
		_kit("corner-S", Vector2(east_x, base(0, _south()).y)))])
	for c in kitchen.connectors:
		items.append([_hatch_row(c), 4.5, func(): _hatch(c, t)])
		# A side hatch's metal lip lies on the floor: the belt runs over it.
		if c.wall in ["W", "E"]: items.append([_hatch_row(c), -1.0, func(): _kit("hatch-lip-%s" % FACE[c.wall], _hatch_at(c))])
	for b in _bursts:
		if kitchen.machines.has(b.tile): items.append([N, 9.0, func(): _faded(func(): _burst(tile_base(b.tile) - Vector2(0, deck()), b.level, (_time - float(b.t)) / BURST))])
	_draw_items(items)
	if active is String: _selected(active)
	for k in loose:
		if building and active is String and k == active: continue
		var b := tile_base(k)
		var bob := sin(_time * 3.0 + b.x) * 2.0 * unit
		var bubble := UiKit.art("bubbles/bubble-alert")
		var warn := UiKit.art("bubbles/warning")
		var top := b.y - (1.55 if kitchen.machines.has(k) else 1.25) * cell + bob
		if bubble != null: draw_texture_rect(bubble, Rect2(b.x - 15.0 * unit, top - 16.0 * unit, 30.0 * unit, 32.0 * unit), false)
		if warn != null: draw_texture_rect(warn, Rect2(b.x - 9.0 * unit, top - 12.0 * unit, 18.0 * unit, 18.0 * unit), false)
	_draw_rises()
	if building and drag.is_empty():
		var text_value := "tap an inlet or your belt" if active == null else "tap a lit tile to lay belt"
		if not _active_machine().is_empty() and (Kitchen.is_bin(kitchen, active) or not kitchen.belts[active].outs.is_empty()): text_value = "drag to move it"
		var width := UiKit.text_width(text_value, 15.0 * unit)
		var y := sheet.position.y - 20.0 * unit
		draw_rect(Rect2(area.get_center().x - width * 0.5 - 14.0 * unit, y - 14.0 * unit, width + 28.0 * unit, 28.0 * unit), Color(NIGHT, 0.6))
		UiKit.draw_text(self, text_value, area.get_center().x - width * 0.5, y, 15.0, unit, UiKit.CREAM)
	RoomView.draw_night_sky(self, Rect2(area.position, Vector2(area.size.x, sky_height)))
	_draw_heat()
	art.end_frame()

static func _hatch_row(c: Dictionary) -> int:
	return -1 if c.wall == "N" else (N if c.wall == "S" else int(c.at))

func _hatch(c: Dictionary, t: float) -> void:
	var at := _hatch_at(c)
	var kind := "in" if c.kind == "in" else ("out" if c.mode == "serve" else "clear")
	var id := "hatch-%s-%s" % [kind, FACE[c.wall]]
	_kit(id, at)
	if c.kind == "in" and c.item != null: _plate([c.item], at + Vector2(0, deck() - 0.24 * cell))
	_carets(c, id, at, t)
	if picker_for == int(c.id) or (active is int and int(active) == int(c.id)): _ring(at, CYAN)

func _ellipse(centre: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 49: points.append(centre + Vector2(cos(i * TAU / 48.0) * radii.x, sin(i * TAU / 48.0) * radii.y))
	draw_polyline(points, Color(color, color.a * 0.35), width * 3.0, true)
	draw_polyline(points, color, width, true)

func _ring(at: Vector2, color: Color) -> void:
	_ellipse(at - Vector2(0, 0.25 * cell), Vector2(0.55, 0.42) * cell, color, 3.0 * unit)

## An outlet the active tile can run into: a steady ring and one closing in on it.
func _beckon(at: Vector2, t: float) -> void:
	var f := fmod(t * 0.9, 1.0)
	var centre := at - Vector2(0, 0.25 * cell)
	_ellipse(centre, Vector2(0.55, 0.42) * cell, CYAN, 3.0 * unit)
	var k := 1.0 + 1.1 * (1.0 - f) * (1.0 - f)
	_ellipse(centre, Vector2(0.55, 0.42) * cell * k, Color(CYAN, minf(1.0, f * 3.0) * (1.0 - f * 0.3)), 2.5 * unit)

## The tile as it would be after the tap, tinted: cyan to build, amber to join.
func _ghost(g: Dictionary, pulse: float) -> void:
	if Kitchen.is_bin(kitchen, g.to): return  # joint_layer draws it
	var hypothetical := kitchen.duplicate()
	hypothetical.belts = kitchen.belts.duplicate(true)
	if not Kitchen.draw(hypothetical, g.head, g.to).ok: return
	var color: Color = AMBER if g.kind == "joint" else CYAN
	var tint := Color(0.45 + color.r * 1.1, 0.45 + color.g * 1.1, 0.45 + color.b * 1.1, pulse)
	_belt_tile(g.to, tile_base(g.to), 0.0, hypothetical, tint)

## The active tile: a cyan outline round the whole belt piece, over the scene; a
## machine's goes round everything it covers.
func _selected(k: String) -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width_all(maxi(2, roundi(3.0 * unit)))
	box.border_color = Color(CYAN, 0.8 + 0.2 * sin(_time * 4.0))
	box.set_corner_radius_all(roundi(8.0 * unit))
	box.shadow_color = Color(CYAN, 0.45)
	box.shadow_size = roundi(6.0 * unit)
	var machine: Dictionary = kitchen.machines.get(k, {})
	var floor_rect := _block_rect(k, str(machine.get("axis", "o")))
	draw_style_box(box, floor_rect.grow_side(SIDE_TOP, float(HIGH[machine.id]) * cell if HIGH.has(machine.get("id")) else deck()))

## The glass on a hatch's top, found once per sprite from its pixels (the first band of
## bright, saturated rows from the top), as a rect relative to the hatch's root.
func glass_of(id: String, direction: String) -> Rect2:
	var cache_key := id + direction
	if _glass.has(cache_key): return _glass[cache_key]
	var identity := "kitchen-" + id.left(id.length() - 2)
	var drawn: Array = art.frame_draw(identity, "static", direction, 0.0)
	var box := Rect2()
	if not drawn.is_empty():
		var image: Image = (drawn[0] as Texture2D).get_image()
		if image != null and image.is_compressed(): image.decompress()
		if image != null:
			var region: Rect2 = drawn[1]
			var picture := image.get_region(Rect2i(region))
			var x0 := 1 << 30; var y0 := -1; var x1 := -1; var y1 := -1
			for y in picture.get_height():
				var n := 0; var a := 1 << 30; var b := -1
				for x in range(0, picture.get_width(), 2):
					var c := picture.get_pixel(x, y)
					var hi := maxf(c.r, maxf(c.g, c.b)); var lo := minf(c.r, minf(c.g, c.b))
					if c.a > 0.78 and hi > 0.59 and hi - lo > 0.31: n += 1; a = mini(a, x); b = maxi(b, x)
				if n > 3:
					if y0 < 0: y0 = y
					y1 = y; x0 = mini(x0, a); x1 = maxi(x1, b)
				elif y0 >= 0: break
			if x1 >= 0:
				var registered: Rect2 = art.registered_rect(identity, Vector2.ZERO, cell, "static", direction)
				var trim: Rect2 = drawn[2]
				var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
				var s := target.size / Vector2(picture.get_size())
				box = Rect2(target.position + Vector2(x0, y0) * s, Vector2(x1 + 1 - x0, y1 + 1 - y0) * s)
	_glass[cache_key] = box
	return box

## Carets drift across a hatch's top glass the way plates go, clipped to the glass.
func _carets(c: Dictionary, id: String, at: Vector2, t: float) -> void:
	var box := glass_of(id, FACE[c.wall])
	if box.size == Vector2.ZERO: return
	var into: String = FACE[c.wall]
	var direction: String = into if c.kind == "in" else Kitchen.OPP[into]
	_drift(Rect2(at + box.position, box.size), direction, t)

## Two carets drifting across a box toward a side, clipped to it.
func _drift(rect: Rect2, direction: String, t: float) -> void:
	var d: Vector2 = SCREEN[direction]
	var centre := rect.get_center()
	var along := rect.size.x if d.x != 0.0 else rect.size.y
	var across := rect.size.y if d.x != 0.0 else rect.size.x
	var w := minf(across * 0.22, along * 0.28)
	var span := along / 2.0 + w
	var clip := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i in 2:
		var f := fmod(t * 0.7 + i / 2.0, 1.0)
		var o := (f - 0.5) * span * 2.0
		var p := centre + d * o
		var side := Vector2(-d.y, d.x)
		var line := PackedVector2Array([p - d * w - side * w * 1.4, p + d * w * 0.5, p - d * w + side * w * 1.4])
		var color := Color(1, 1, 1, 0.9 * sin(f * PI))
		for piece in Geometry2D.intersect_polyline_with_polygon(line, clip):
			if piece.size() >= 2: draw_polyline(piece, color, maxf(2.0 * unit, w * 0.55), true)

func _draw_rises() -> void:
	var keep: Array = []
	for r in _rises:
		var age := _time - float(r.t)
		if age > 1.0: continue
		keep.append(r)
		var a := clampf(age / 0.2, 0.0, 1.0) * (1.0 - clampf((age - 0.2) / 0.8, 0.0, 1.0))
		var at: Vector2 = r.at - Vector2(0, 1.1 * cell + (age * 40.0 - 6.0) * unit)
		var text_value := ("+%s" if int(r.amount) > 0 else "−%s") % UiMotion.grouped(absi(int(r.amount)))
		var icon := UiKit.art("currency/cash")
		var width := UiKit.text_width(text_value, 18.0 * unit) + 26.0 * unit
		if icon != null: draw_texture_rect(icon, Rect2(at.x - width * 0.5, at.y - 9.0 * unit, 22.0 * unit, 18.0 * unit), false, Color(1, 1, 1, a))
		UiKit.draw_text(self, text_value, at.x - width * 0.5 + 26.0 * unit, at.y, 18.0, unit, Color(Color("2e7d32") if int(r.amount) > 0 else UiKit.CREAM, a))
	_rises = keep
