extends Control
## The kitchen's rush control (#96, design/rush-96-preview/): one place and size, three looks.
##   "fill"   a HUD capsule whose bar charges with each dish sent out
##   "ready"  the red Rush button, glowing
##   "on"     the capsule again, its bar draining while the rush lasts
## Whatever is showing emits `pressed`; the screen decides what a tap does.
signal pressed
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiBar = preload("res://scripts/ui/ui_bar.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")
const SIZE := Vector2(206.0, 48.0)
const HOT := Color("c23d1a")
const NAMES := {"fill": "Rush: send out dishes to fill it", "ready": "Start the rush", "on": "Rush on"}
const CATCH := 0.22

var unit := 1.0
var phase := ""
var level := 0.0
var reduced_motion := false
var capsule: UiHud
var button: GameButton
var bar: UiBar
var _glow: Control
var _face: Control    # the capsule's flame and word
var _hot_face: Control  # the button's
var _time := 0.0
var _caught := CATCH    # seconds since a spark landed

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow = _painter(self, _draw_glow)
	capsule = UiHud.new(); add_child(capsule)
	capsule.pressed.connect(func(): pressed.emit())
	_face = _painter(capsule, _draw_face)
	bar = UiBar.new(); capsule.add_child(bar)
	button = GameButton.new()
	button.tone = GameButton.Tone.PRIMARY
	button.text = "Rush"
	button.captioned = false
	button.radius = 999.0
	button.accessibility_name = NAMES.ready
	button.pressed.connect(func(): pressed.emit())
	add_child(button)
	_hot_face = _painter(button.visual, _draw_hot_face)

func _painter(parent: Control, paint: Callable) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.draw.connect(paint)
	parent.add_child(layer)
	return layer

func fit(scale_unit: float) -> void:
	unit = scale_unit
	size = SIZE * unit
	capsule.setup({"w": SIZE.x, "h": SIZE.y, "name": "Rush"}, unit)
	button.size = size
	button.fit(unit)
	for layer in [_glow, _face, _hot_face]: layer.size = size; layer.queue_redraw()
	_place_bar()

## The bar takes what the word leaves of the capsule.
func _place_bar() -> void:
	var left := 47.0 + UiKit.text_width(_word(), 18.0 * unit) / unit + 7.0
	bar.setup({"kind": "heat", "value": level, "w": SIZE.x - 18.0 - left, "h": 14.0}, unit)
	bar.position = Vector2(left, 17.5) * unit

func _word() -> String: return "Rush!" if phase == "on" else "Rush"

## Forget the last look, so the next one shows without a flourish.
func reset() -> void: phase = ""

func show_state(next: String, full: float) -> void:
	if next != phase:
		var was := phase
		phase = next
		level = full
		capsule.visible = next != "ready"
		button.visible = next == "ready"
		_glow.visible = next == "ready"
		capsule.accessibility_name = NAMES[next]
		_place_bar()
		_face.queue_redraw()
		if next == "ready" and was != "" and not reduced_motion: UiMotion.bump(self, 1.12)
	elif absf(full - level) > 0.0005:
		level = full
		if next == "on" or reduced_motion: bar.put(full)
		else: bar.set_value(full)

## Where a spark lands, from this control's corner: the flame.
func flame_point() -> Vector2: return Vector2(28.0, 24.0) * unit

## A spark landed: the flame swells.
func catch_spark() -> void: _caught = 0.0

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_time += delta
	if _caught < CATCH: _caught += delta; _face.queue_redraw()
	if reduced_motion: return
	match phase:
		"on": _face.queue_redraw()
		"ready": _hot_face.queue_redraw(); _glow.queue_redraw()

## The flame licking about its foot: `beat` seconds each way.
func _flame(layer: Control, center: Vector2, side: float, beat: float) -> void:
	var grow := Vector2.ONE
	var turn := 0.0
	if beat > 0.0 and not reduced_motion:
		var f := 0.5 - 0.5 * cos(_time / beat * PI)
		grow = Vector2(1.0, 0.94).lerp(Vector2(1.04, 1.1), f)
		turn = deg_to_rad(lerpf(-3.0, 3.0, f))
	if _caught < CATCH and not reduced_motion: grow *= 1.0 + 0.35 * sin(_caught / CATCH * PI)
	var foot := center + Vector2(0, side * 0.4)
	layer.draw_set_transform(foot * unit, turn, grow)
	var art := UiKit.art("bubbles/flame") if phase != "fill" else UiKit.faded_art("bubbles/flame")
	layer.draw_texture_rect(art, Rect2(Vector2(-side * 0.5, -side * 0.9) * unit, Vector2(side, side) * unit), false, Color(1, 1, 1, 0.8 if phase == "fill" else 1.0))
	layer.draw_set_transform(Vector2.ZERO)

func _draw_face() -> void:
	_flame(_face, Vector2(25.0, 24.5), 30.0, 0.18 if phase == "on" else 0.0)
	UiKit.draw_text(_face, _word(), 47.0 * unit, 24.5 * unit, 18.0, unit, HOT if phase == "on" else UiKit.INK)

func _draw_hot_face() -> void:
	var words := UiKit.text_width("Rush", 21.0 * unit) / unit
	var left := (SIZE.x - 36.0 - 8.0 - words) * 0.5
	_flame(_hot_face, Vector2(left + 18.0, 19.0), 36.0, 0.45)
	UiKit.draw_text(_hot_face, "Rush", (left + 44.0) * unit, 22.0 * unit, 21.0, unit, Color("fff9ed"))

func _draw_glow() -> void:
	var f := 1.0 if reduced_motion else 0.725 - 0.275 * cos(_time / 0.7 * PI)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(Color("ffd15a"), f)
	ring.set_corner_radius_all(roundi(30.0 * unit))
	ring.shadow_color = Color(Color("ff9a2e"), 0.55 * f)
	ring.shadow_size = roundi(17.0 * unit)
	_glow.draw_style_box(ring, Rect2(Vector2.ZERO, SIZE * unit).grow(5.0 * unit))
