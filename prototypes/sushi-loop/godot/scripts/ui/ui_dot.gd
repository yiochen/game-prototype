extends Control
## The one red "something new here" dot (.dot in ui-kit.css): #ff5f48, 14 kit px, inside a
## 2 px cream ring, so it reads on wood, cream and sea alike. HUD capsules, GameButton tabs,
## Edit and Shop all use it. `shown(on)` pops it in or shrinks it away; plain `visible` sets
## it without motion. Decorative only; the owning control carries the accessible state.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const RING := Color("fff1d5")
var unit := 1.0
var _on := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	# Setting `visible` directly (no motion) keeps shown() in step.
	visibility_changed.connect(func(): _on = visible)

## The ring box is 18 kit px; `centre` is where the dot's middle goes, in the parent's px.
func setup(scale_unit: float, centre := Vector2.ZERO) -> void:
	unit = scale_unit
	size = Vector2.ONE * 18.0 * unit
	position = centre - size * 0.5
	pivot_offset = size * 0.5
	queue_redraw()

## Inside the top-right corner of a face `face_width` wide with corner `radius` (GameButton tabs,
## Edit, Shop): the ring box sits 14 px down and inset by the corner.
func place(face_width: float, radius: float, scale_unit: float) -> void:
	setup(scale_unit, Vector2(face_width - minf(radius, 36.0 * scale_unit) + 7.0 * scale_unit, 23.0 * scale_unit))

## Animate to shown or hidden; repeated calls with the same value do nothing.
func shown(on: bool) -> void:
	if on == _on: return
	_on = on
	if on: UiMotion.pop(self)
	else: UiMotion.vanish(self)

func is_shown() -> bool: return _on

func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, 9.0 * unit, RING, true, -1.0, true)
	draw_circle(c, 7.0 * unit, UiKit.RED, true, -1.0, true)
