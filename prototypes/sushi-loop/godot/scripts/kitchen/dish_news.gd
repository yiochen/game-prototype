extends Button
## "New dish!" (#94): a card for the first time a Plater finishes a dish, with what the
## plate did to its price. It puts itself away in the Dishes pill; a tap opens the log.
## `away` says the card has gone in.
signal away
const Kitchen = preload("res://scripts/features/kitchen.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const PopupSkin = preload("res://scripts/maple_popup_skin.gd")
const DishPicture = preload("res://scripts/kitchen/dish_picture.gd")
const PriceLine = preload("res://scripts/kitchen/price_line.gd")
const PlaterSheet = preload("res://scripts/kitchen/plater_sheet.gd")
const STAY := 3.4
const FLY := 0.38
const HEIGHT := 112.0

var unit := 1.0
var picture: DishPicture
var reduced_motion := false
var _box: UiBox
var _small: Label
var _name: Label
var _jump: PriceLine
var _left := 0.0
## Where the pill it goes into is, in the parent's px.
var pill := Rect2()

func _init() -> void:
	for treatment in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: add_theme_stylebox_override(treatment, StyleBoxEmpty.new())
	_box = UiBox.new(UiKit.panel()); add_child(_box)
	picture = DishPicture.new(); picture.with_rays(); add_child(picture)
	_small = PlaterSheet.label(self, "New dish!"); _small.add_theme_color_override("font_color", Color("c23d24"))
	_name = PlaterSheet.label(self, "")
	_jump = PriceLine.new(); _jump.centred = false; add_child(_jump)
	hide()

func tell(dish: String, level: int) -> void:
	_name.text = str(Kitchen.balance().recipes[dish].name)
	picture.reduced_motion = reduced_motion
	picture.put(Kitchen.balance().recipes[dish].has, level)
	_jump.put([PriceLine.price(Kitchen.price_of(dish), 15.0, 14.0, Color(UiKit.INK, 0.65)).merged({"struck": true}),
		{"text": "›", "px": 15.0, "color": UiKit.INK}, PriceLine.price(Kitchen.price_of(dish, level), 24.0, 22.0, Color("2c6b34"))], unit)
	accessibility_name = "New dish: %s, %d instead of %d" % [_name.text, Kitchen.price_of(dish, level), Kitchen.price_of(dish)]
	_left = STAY
	_layout()
	UiMotion.settle(self)
	if reduced_motion: show()
	else: UiMotion.pop(self)

func layout(area: Rect2, top: float, scale_unit: float) -> void:
	unit = scale_unit
	set_meta("place", [area, top])
	if visible and _left > 0.0: UiMotion.settle(self); _layout()

func _layout() -> void:
	var u := unit
	var at: Array = get_meta("place", [Rect2(), 0.0])
	var words := maxf(UiKit.text_width(_name.text, 20.0 * u) / u + 4.0, 120.0)
	size = Vector2(16.0 + 88.0 + 14.0 + words + 22.0, HEIGHT) * u
	position = Vector2(at[0].get_center().x - size.x * 0.5, at[1])
	add_theme_stylebox_override("focus", PopupSkin.focus_ring(25.0 * u, u))
	_box.configure(UiKit.panel(), u); _box.size = size
	picture.position = Vector2(16.0, 12.0) * u; picture.size = Vector2(88.0, 88.0) * u
	PlaterSheet.place(_small, Rect2(118.0, 16.0, words, 20.0), 14.0, u)
	PlaterSheet.place(_name, Rect2(118.0, 35.0, words + 8.0, 26.0), 20.0, u)
	_jump.position = Vector2(118.0, 63.0) * u; _jump.size = Vector2(words, 33.0) * u
	_jump.put(_jump.parts, u)

func dismiss() -> void:
	_left = 0.0
	UiMotion.settle(self)
	hide()

func _process(delta: float) -> void:
	if not visible or _left <= 0.0 or not is_visible_in_tree(): return
	_left -= delta
	if _left <= 0.0: _put_away()

func _put_away() -> void:
	if reduced_motion or pill.size == Vector2.ZERO: dismiss(); away.emit(); return
	pivot_offset = size * 0.5
	var tween := create_tween()
	set_meta("ui_motion", tween)
	tween.tween_property(self, "position", pill.get_center() - size * 0.5, FLY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(self, "scale", Vector2.ONE * 0.15, FLY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(self, "modulate:a", 0.4, FLY)
	tween.tween_callback(func(): dismiss(); away.emit())
