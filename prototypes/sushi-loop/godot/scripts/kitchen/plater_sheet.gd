extends Control
## The Plater's sheet (#94): what its last dish sells for on paper and on every plate, and
## the next plate to buy. The kitchen screen opens it, feeds it `show_state` and buys.
signal closed
signal buy_requested(level: int)
## The next plate can't be bought yet: why, and where to say it.
signal refused(why: String, at: Vector2)
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Pipes = preload("res://scripts/features/pipes.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiBar = preload("res://scripts/ui/ui_bar.gd")
const UiClose = preload("res://scripts/ui/ui_close.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")
const DishPicture = preload("res://scripts/kitchen/dish_picture.gd")
const PriceLine = preload("res://scripts/kitchen/price_line.gd")
## Kit px: the title row, a step of the ladder, the mastery line and the button.
const TOP := 71.0
const STEP := 100.0
const NEED := 50.0
const BUTTON := 52.0
const DEFAULT := "nigiri"

var unit := 1.0
var box: UiBox
var well: UiBox
var close_button: UiClose
var buy_button: GameButton
var bar: UiBar
## [{"level", "back", "picture", "name", "price"}], paper first.
var steps: Array = []
## Why the next plate can't be bought, or "".
var blocked := ""
var _title: Label
var _dish: Label
var _need: Label
var _finest: Label
var _state: Array = []
var _area := Rect2()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	box = UiBox.new(UiKit.sheet()); box.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(box)
	well = UiBox.new(UiKit.catalog()); box.add_child(well)
	_title = label(box, "Plater"); _dish = label(box, "", 800)
	close_button = UiClose.new(); close_button.accessibility_name = "Close"; box.add_child(close_button)
	close_button.pressed.connect(func(): closed.emit())
	for level in range(Kitchen.PAPER, Kitchen.balance().plates.size()):
		var back := UiBox.new({"radius": 12.0, "fill": Color("f3d9a8"), "border": 3.0, "border_color": Color("c9893f")}); well.add_child(back)
		var picture := DishPicture.new(); well.add_child(picture)
		var caption := label(well, "No plate" if level < 0 else Kitchen.plate_name(level), 850, HORIZONTAL_ALIGNMENT_CENTER)
		var price := PriceLine.new(); well.add_child(price)
		steps.append({"level": level, "back": back, "picture": picture, "name": caption, "price": price})
	_need = label(well, "", 850)
	bar = UiBar.new(); well.add_child(bar)
	_finest = label(well, "The finest plate there is", 850, HORIZONTAL_ALIGNMENT_CENTER)
	buy_button = GameButton.new(); buy_button.tone = GameButton.Tone.PRIMARY; buy_button.caption_px = 17.0; buy_button.radius = 999.0; buy_button.grain_width = 390.0
	buy_button.glyph = UiKit.glyph("upgrade")
	buy_button.cost_icon = UiKit.art("currency/cash")
	buy_button.pressed.connect(func(): buy_requested.emit(int(_state[1]) + 1))
	buy_button.gui_input.connect(func(event: InputEvent):
		if blocked != "" and event is InputEventScreenTouch and not event.pressed and Rect2(Vector2.ZERO, buy_button.size).has_point(event.position):
			refused.emit(blocked, buy_button.global_position + Vector2(buy_button.size.x * 0.5, 0) - global_position))
	well.add_child(buy_button)
	hide()

static func label(parent: Control, text_value: String, weight := 900, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new(); made.text = text_value; made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.horizontal_alignment = align; made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.add_theme_font_override("font", UiKit.font(weight)); made.add_theme_color_override("font_color", UiKit.INK)
	parent.add_child(made)
	return made

## Font, size and place of a label, in kit px.
static func place(node: Label, rect: Rect2, px: float, u: float) -> void:
	node.add_theme_font_size_override("font_size", maxi(8, roundi(px * u)))
	node.position = rect.position * u; node.size = rect.size * u

func use_art(art) -> void:
	for step in steps: step.picture.art = art

## The Plater as it is: rebuilt only when something it shows changed.
func show_state(kitchen: Dictionary, mid: String, pipes: Dictionary, cash: int) -> void:
	var machine: Dictionary = kitchen.machines[mid]
	var dish: String = machine.last if str(machine.get("last", "")) != "" else DEFAULT
	var level := int(machine.level)
	var mastery := Pipes.mastery_level(pipes) if not pipes.has("mastery_level") else int(pipes.mastery_level)
	var can := Kitchen.can_upgrade(kitchen, mid, mastery, cash)
	var part := -1.0
	if level + 1 < Kitchen.balance().plates.size():
		var needs := int(Kitchen.balance().plates[level + 1].mastery)
		if mastery < needs: part = float(pipes.mastery) / (needs * float(Grid.definition().mastery_step))
	var next := [dish, level, can.get("why", ""), part]
	if next == _state: return
	var taller: bool = _state.is_empty() or (part >= 0.0) != (_state[3] >= 0.0) or level != _state[1]
	var fuller: bool = part >= 0.0 and not taller
	_state = next
	blocked = can.get("why", "")
	_dish.text = str(Kitchen.balance().recipes[dish].name)
	for step in steps:
		step.back.visible = step.level == level
		step.picture.put(Kitchen.balance().recipes[dish].has, step.level)
		step.price.put([PriceLine.price(Kitchen.price_of(dish, step.level))], unit)
		step.name.accessibility_name = "%s, %d%s" % [step.name.text, Kitchen.price_of(dish, step.level), ", now" if step.level == level else ""]
	if level + 1 < Kitchen.balance().plates.size():
		var up: Dictionary = Kitchen.balance().plates[level + 1]
		buy_button.text = "%s plate" % up.name
		buy_button.cost = UiMotion.grouped(int(up.price))
		buy_button.accessibility_name = "Buy the %s plate for %d" % [up.name, int(up.price)]
		buy_button.disabled = blocked != ""
		buy_button.focus_mode = Control.FOCUS_ALL
		_need.text = "Send out more dishes to unlock %s" % up.name
	if taller: _layout()
	elif fuller: bar.set_value(part)

func open_sheet(still := false) -> void:
	_layout()
	show()
	if still: UiMotion.settle(box)
	else: UiMotion.rise(box, Vector2(0, 60.0 * unit))
	close_button.grab_focus(true)

func layout(area: Rect2, scale_unit: float) -> void:
	_area = area; unit = scale_unit
	position = Vector2.ZERO; size = get_parent().size
	_layout()

func _layout() -> void:
	if _state.is_empty() or _area.size == Vector2.ZERO: return
	var u := unit
	var w := _area.size.x / u
	var short: bool = _state[3] >= 0.0
	var last: bool = int(_state[1]) + 1 >= Kitchen.balance().plates.size()
	var inner := 12.0 + STEP + 12.0 + (NEED if short else 0.0) + (30.0 if last else BUTTON) + 12.0
	var h := TOP + inner + 10.0
	UiMotion.settle(box)
	box.configure(UiKit.sheet(), u)
	box.size = Vector2(w, h) * u
	box.position = Vector2(_area.position.x, _area.end.y - h * u)
	place(_title, Rect2(20, 14, 260, 28), 22.0, u)
	place(_dish, Rect2(20, 41, 260, 20), 14.0, u)
	close_button.setup({}, u); close_button.position = Vector2(w - 59.0, 17.0) * u
	well.configure(UiKit.catalog(), u)
	well.position = Vector2(8.0, TOP) * u; well.size = Vector2(w - 16.0, inner) * u
	var col := (w - 40.0) / steps.size()
	for i in steps.size():
		var step: Dictionary = steps[i]
		var x := 12.0 + i * col
		step.back.configure(step.back.spec, u)
		step.back.position = Vector2(x + 1.0, 12.0) * u; step.back.size = Vector2(col - 2.0, STEP) * u
		step.picture.position = Vector2(x + (col - 56.0) * 0.5, 16.0) * u; step.picture.size = Vector2(56.0, 56.0) * u
		place(step.name, Rect2(x - 4.0, 71.0, col + 8.0, 17.0), 12.0, u)
		step.price.position = Vector2(x, 87.0) * u; step.price.size = Vector2(col, 19.0) * u
		step.price.put(step.price.parts, u)
	var y := 12.0 + STEP + 12.0
	_need.visible = short; bar.visible = short
	if short:
		place(_need, Rect2(14.0, y - 3.0, w - 44.0, 20.0), 14.0, u)
		bar.setup({"kind": "mas", "value": _state[3], "w": w - 44.0}, u); bar.position = Vector2(14.0, y + 22.0) * u
		y += NEED
	_finest.visible = last; buy_button.visible = not last
	place(_finest, Rect2(12.0, y, w - 40.0, 28.0), 16.0, u)
	buy_button.position = Vector2(12.0, y) * u; buy_button.size = Vector2(w - 40.0, BUTTON) * u
	buy_button.fit(u)
